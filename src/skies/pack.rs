//! Patch the sky entries of Roblox's shader pack with rebuilt shaders.
//!
//! Roblox's pack is the same `RBXS` file on every platform (`shaders_d3d11.pack` on Windows,
//! `shaders_metal_osx.pack` on macOS); only the compiled code inside differs: Direct3D bytecode
//! (`DXBC`) on Windows, Metal libraries (`MTLB`) on macOS. Everything here that reads and edits
//! the pack is therefore shared; only the step that turns a sky's HLSL into compiled code is
//! per platform.

#[cfg(windows)]
use super::d3d;
use super::effects::{self, EffectSrc};
use anyhow::{anyhow, bail, Result};
use md5::{Digest, Md5};
use std::collections::{HashMap, HashSet};
use std::path::PathBuf;
use std::sync::atomic::{AtomicUsize, Ordering};
use std::sync::Mutex;

const NAME_TABLE: usize = 84;
const NAME_SIZE: usize = 68;
const RECORD_SIZE: usize = 64;
const FEATURE_SIZE: usize = 65;

/// What compiled shader code starts with in this platform's pack.
#[cfg(windows)]
const CODE_MAGIC: &[u8] = b"DXBC";
#[cfg(not(windows))]
const CODE_MAGIC: &[u8] = b"MTLB";

/// The extension of this platform's compiled shaders in the shader cache.
#[cfg(windows)]
pub(super) const CODE_EXTENSION: &str = "dxbc";
#[cfg(not(windows))]
pub(super) const CODE_EXTENSION: &str = "mtlb";

struct SkyRecord {
    pos: usize,
    name: String,
    kind: u8,
    offset: usize,
    /// One of the classic sky's shaders (`Sky...`), drawn when a game has no Atmosphere,
    /// rather than the advanced sky's (`AdvSky...`).
    classic: bool,
}

/// Whether `name` is a sky shader, and if so whether it is the classic sky's.
pub(super) fn sky_family(name: &str) -> Option<bool> {
    if name.starts_with("AdvSky") {
        Some(false)
    } else if name == "SkyVS" || (name.starts_with("Sky") && name.ends_with("FS")) {
        Some(true)
    } else {
        None
    }
}

fn layout(data: &[u8]) -> Result<(Vec<String>, usize, usize)> {
    if data.len() < 20 {
        bail!("shader pack is too small");
    }
    let magic = &data[0..4];
    let variants = u16::from_le_bytes(data[6..8].try_into().unwrap());
    let flags = u16::from_le_bytes(data[8..10].try_into().unwrap()) as usize;
    let features = u16::from_le_bytes(data[10..12].try_into().unwrap()) as usize;
    let names = u16::from_le_bytes(data[12..14].try_into().unwrap()) as usize;
    let records = u16::from_le_bytes(data[14..16].try_into().unwrap()) as usize;
    if magic != b"RBXS" || variants != 1 {
        bail!("not a shader pack this build knows (magic {magic:?}, variants {variants})");
    }
    if NAME_TABLE + names * NAME_SIZE > data.len() {
        bail!("the shader pack is shorter than its tables say");
    }
    let mut name_list = Vec::with_capacity(names);
    for i in 0..names {
        let start = NAME_TABLE + i * NAME_SIZE;
        let raw = &data[start..start + 64];
        let end = raw.iter().position(|&b| b == 0).unwrap_or(64);
        name_list.push(String::from_utf8_lossy(&raw[..end]).into_owned());
    }
    let table = NAME_TABLE + names * NAME_SIZE + flags * 64 + features * FEATURE_SIZE;
    if table + records * RECORD_SIZE > data.len() {
        bail!("the shader pack is shorter than its tables say");
    }
    let first_blob = u32::from_le_bytes(data[table + 16..table + 20].try_into().unwrap()) as usize;
    if first_blob != table + records * RECORD_SIZE {
        bail!("the record table is not where this build expects it");
    }
    Ok((name_list, table, records))
}

fn sky_records(data: &[u8]) -> Result<Vec<SkyRecord>> {
    Ok(records_of(data)?.into_iter().filter_map(|(record, sky)| sky.then_some(record)).collect())
}

/// Every record in the pack, and whether it is one of the sky shaders.
fn records_of(data: &[u8]) -> Result<Vec<(SkyRecord, bool)>> {
    let (names, table, records) = layout(data)?;
    let mut out = Vec::with_capacity(records);
    for i in 0..records {
        let pos = table + i * RECORD_SIZE;
        let offset = u32::from_le_bytes(data[pos + 16..pos + 20].try_into().unwrap()) as usize;
        let size = u32::from_le_bytes(data[pos + 20..pos + 24].try_into().unwrap()) as usize;
        if offset.checked_add(size.max(12)).is_none_or(|end| end > data.len()) {
            bail!("record {i} points past the end of the pack");
        }
        let name_index = u16::from_le_bytes(data[pos + 30..pos + 32].try_into().unwrap()) as usize;
        let name = names.get(name_index).cloned().unwrap_or_default();
        let classic = sky_family(&name);
        out.push((SkyRecord { pos, name, kind: data[pos + 28], offset, classic: classic.unwrap_or(false) }, classic.is_some()));
    }
    Ok(out)
}

/// The distinct names of the pack's sky shaders.
#[cfg(test)]
pub(super) fn sky_names(data: &[u8]) -> Result<Vec<String>> {
    let mut names: Vec<String> = sky_records(data)?.into_iter().map(|r| r.name).collect();
    names.sort();
    names.dedup();
    Ok(names)
}

/// Whether the pack is one rbxcache rebuilt rather than Roblox's own. In Roblox's pack every
/// shader's code lies inside the file in its first stretch, before the last of the others ends;
/// a rebuild adds the new sky shaders after all of it.
pub fn is_rebuilt(data: &[u8]) -> Result<bool> {
    let records = records_of(data)?;
    let others_end = records.iter().filter(|(_, sky)| !sky).map(|(r, _)| r.offset).max().unwrap_or(0);
    Ok(records.iter().any(|(r, sky)| *sky && r.offset > others_end))
}

/// The HLSL for one sky shader of `effect`, and the target it is compiled for; `None` for a
/// shader the effect leaves as Roblox has it. `vertex` is whether it is a vertex shader and
/// `classic` whether it belongs to the classic sky.
pub(super) fn shader_source(name: &str, vertex: bool, classic: bool, effect: &EffectSrc) -> Option<(String, &'static str)> {
    Some(match (vertex, classic) {
        (true, true) => (effects::classic_vertex_source(effect), "vs_5_0"),
        (true, false) => (effects::vertex_source(effect)?, "vs_5_0"),
        (false, true) => (effects::classic_pixel_source(name, effect), "ps_5_0"),
        (false, false) => (effects::pixel_source(name, effect), "ps_5_0"),
    })
}

fn compile_shader(name: &str, kind: u8, classic: bool, effect: &EffectSrc) -> Result<Option<Vec<u8>>> {
    let started = std::time::Instant::now();
    let Some((source, target)) = shader_source(name, kind == b'v', classic, effect) else { return Ok(None) };
    let cached = cache_path(&source, target);
    if let Some(code) = cached.as_ref().and_then(|path| std::fs::read(path).ok()).filter(|code| code.starts_with(CODE_MAGIC)) {
        crate::log::write(&format!("reused {name} ({target}) from the shader cache: {} KB", code.len() / 1024));
        return Ok(Some(code));
    }
    let compiled = compile_source(&source, target);
    match &compiled {
        Ok(code) => crate::log::write(&format!(
            "compiled {name} ({target}): {} KB of HLSL -> {} KB in {} ms",
            source.len() / 1024,
            code.len() / 1024,
            started.elapsed().as_millis()
        )),
        Err(e) => crate::log::write(&format!("compile of {name} ({target}) FAILED after {} ms: {e:#}", started.elapsed().as_millis())),
    }
    let code = compiled?;
    if let Some(path) = cached {
        // Written beside it and renamed into place, so a half-written file is never read.
        let partial = path.with_extension("part");
        if std::fs::write(&partial, &code).is_ok() && std::fs::rename(&partial, &path).is_err() {
            let _ = std::fs::remove_file(&partial);
        }
    }
    Ok(Some(code))
}

/// Compiled shaders are kept in rbxcache's data folder, named by a hash of their HLSL and
/// target, so building a sky again (after a Roblox update, or going back to one) skips the
/// compiler, which takes seconds a shader for the bigger skies. Any change to a sky's HLSL
/// changes the name, so a stale shader is never reused.
pub(super) fn cache_dir() -> Option<PathBuf> {
    let dir = crate::protection::data_dir().ok()?.join("shader-cache");
    std::fs::create_dir_all(&dir).ok()?;
    Some(dir)
}

/// The name a compiled shader is kept under: a hash of its target and source. A prebuilt
/// Metal bundle (see `macos.rs`) is made of files with these names.
pub(super) fn cache_key(source: &str, target: &str) -> String {
    let mut hasher = Md5::new();
    hasher.update(target.as_bytes());
    hasher.update([0u8]);
    hasher.update(source.as_bytes());
    hasher.finalize().iter().map(|b| format!("{b:02x}")).collect()
}

fn cache_path(source: &str, target: &str) -> Option<PathBuf> {
    Some(cache_dir()?.join(format!("{}.{CODE_EXTENSION}", cache_key(source, target))))
}

/// Keeps the shader cache under about 96 MB, dropping the shaders used longest ago first.
fn trim_cache() {
    let Some(dir) = cache_dir() else { return };
    let Ok(entries) = std::fs::read_dir(&dir) else { return };
    let mut files: Vec<(std::time::SystemTime, u64, PathBuf)> = entries
        .filter_map(|entry| {
            let entry = entry.ok()?;
            let meta = entry.metadata().ok()?;
            meta.is_file().then(|| (meta.modified().unwrap_or(std::time::UNIX_EPOCH), meta.len(), entry.path()))
        })
        .collect();
    let mut total: u64 = files.iter().map(|(_, size, _)| size).sum();
    if total <= 96 << 20 {
        return;
    }
    files.sort();
    for (_, size, path) in files {
        if total <= 64 << 20 {
            break;
        }
        if std::fs::remove_file(&path).is_ok() {
            total -= size;
        }
    }
}

/// The first argument a shader-compiling worker is started with: `rbxcache WORKER_FLAG <target>
/// <in.hlsl> <out.dxbc>`.
#[cfg(windows)]
pub const WORKER_FLAG: &str = "--sky-compile-worker";

/// Runs as a shader-compiling worker when started as one: compiles the HLSL file to the DXBC
/// file and exits. `None` when this process is not a worker.
#[cfg(windows)]
pub fn worker_main() -> Option<i32> {
    let args: Vec<std::ffi::OsString> = std::env::args_os().collect();
    if (args.len() != 5) || (args[1] != WORKER_FLAG) {
        return None;
    }
    let target = args[2].to_string_lossy().into_owned();
    let result = std::fs::read_to_string(&args[3])
        .map_err(anyhow::Error::from)
        .and_then(|source| d3d::compile(&source, "main", &target))
        .and_then(|code| std::fs::write(&args[4], code).map_err(anyhow::Error::from));
    Some(match result {
        Ok(()) => 0,
        Err(e) => {
            eprintln!("{e:#}");
            1
        }
    })
}

/// Compiles HLSL, in a worker process where one can be started and in this process otherwise.
#[cfg(windows)]
fn compile_source(source: &str, target: &str) -> Result<Vec<u8>> {
    #[cfg(not(test))]
    if let Some(result) = compile_in_worker(source, target) {
        return result;
    }
    d3d::compile(source, "main", target)
}

/// On macOS nothing is compiled here: Apple's Metal compiler comes with Xcode, which a player
/// should not need, so the sky shaders are compiled ahead of time and arrive as a prebuilt
/// bundle named by the same hash (see `macos.rs`). A shader that is not in the shader cache
/// is reported as missing, and the caller fetches the bundle and tries again.
#[cfg(not(windows))]
fn compile_source(source: &str, target: &str) -> Result<Vec<u8>> {
    Err(anyhow::Error::new(super::macos::Missing { key: cache_key(source, target) }))
}

/// Compiles HLSL in a separate rbxcache process. d3dcompiler works partly one compile at a time
/// within a process, so shaders compiled side by side each in its own process finish far sooner
/// (measured on 18 Nov 2026: six at once about 3.7 times as fast as one after another, against
/// about 2 times for six threads). `None` when no worker could be run, so the caller compiles
/// in this process instead.
#[cfg(all(windows, not(test)))]
fn compile_in_worker(source: &str, target: &str) -> Option<Result<Vec<u8>>> {
    static NEXT: AtomicUsize = AtomicUsize::new(0);
    let exe = std::env::current_exe().ok()?;
    let dir = std::env::temp_dir().join("rbxcache-shaders");
    std::fs::create_dir_all(&dir).ok()?;
    let stamp = format!("{}-{}", std::process::id(), NEXT.fetch_add(1, Ordering::Relaxed));
    let input = dir.join(format!("{stamp}.hlsl"));
    let output = dir.join(format!("{stamp}.dxbc"));
    std::fs::write(&input, source).ok()?;
    let mut command = std::process::Command::new(exe);
    command.arg(WORKER_FLAG).arg(target).arg(&input).arg(&output);
    command.stdin(std::process::Stdio::null()).stdout(std::process::Stdio::null()).stderr(std::process::Stdio::piped());
    #[cfg(windows)]
    {
        use std::os::windows::process::CommandExt;
        // CREATE_NO_WINDOW: no console window flashes up for each worker.
        command.creation_flags(0x0800_0000);
    }
    let run = command.output();
    let code = std::fs::read(&output).ok();
    let _ = std::fs::remove_file(&input);
    let _ = std::fs::remove_file(&output);
    match run {
        Ok(done) if done.status.success() => code.filter(|code| code.starts_with(b"DXBC")).map(Ok),
        Ok(done) if done.status.code() == Some(1) => Some(Err(anyhow!("D3DCompile failed: {}", String::from_utf8_lossy(&done.stderr).trim()))),
        _ => None,
    }
}

/// A compiled shader, or `None` for one the effect leaves as Roblox has it.
type Compiled = Result<Option<Vec<u8>>>;

/// Where a compiled shader was put in the pack: its offset, its size and its digest.
type Placed = (usize, usize, [u8; 16]);

/// Turns one sky shader of an effect into compiled code (or `None` to leave it as Roblox has it).
/// The real one is [`compile_shader`]; a test can hand in another.
pub(super) type CompileFn = fn(&str, u8, bool, &EffectSrc) -> Compiled;

/// Compiles every shader in `jobs`, several at a time, and hands the results back in order.
fn compile_all(jobs: &[&SkyRecord], effect: &EffectSrc, compile: CompileFn) -> Vec<Compiled> {
    let next = AtomicUsize::new(0);
    let results: Vec<Mutex<Option<Compiled>>> = jobs.iter().map(|_| Mutex::new(None)).collect();
    // Each compile runs in its own worker process (see `compile_in_worker`) and peaks at about
    // 125 MB for the biggest sky, so up to a dozen at once, leaving two threads to the rest.
    let workers = std::thread::available_parallelism().map(|n| n.get().saturating_sub(2)).unwrap_or(4).clamp(1, 12).min(jobs.len().max(1));
    std::thread::scope(|scope| {
        for _ in 0..workers {
            scope.spawn(|| loop {
                let i = next.fetch_add(1, Ordering::Relaxed);
                let Some(record) = jobs.get(i) else { break };
                let result = compile(&record.name, record.kind, record.classic, effect);
                *results[i].lock().unwrap() = Some(result);
            });
        }
    });
    results.into_iter().map(|slot| slot.into_inner().unwrap().unwrap_or_else(|| Err(anyhow!("a sky shader was not compiled")))).collect()
}

/// Returns a new pack with the sky shaders rebuilt for `effect`.
pub fn rebuild(original: &[u8], effect: &EffectSrc) -> Result<Vec<u8>> {
    rebuild_with(original, effect, compile_shader)
}

/// [`rebuild`] with the compiling done by `compile`.
pub(super) fn rebuild_with(original: &[u8], effect: &EffectSrc, compile: CompileFn) -> Result<Vec<u8>> {
    let mut data = original.to_vec();
    let records = sky_records(&data)?;
    // Each shader is built from its own name, which picks the variant; records that share a
    // name and a blob share the result. The distinct ones are compiled side by side, then
    // added to the pack in the order they first appear, so the pack comes out the same.
    let mut seen = HashSet::new();
    let jobs: Vec<&SkyRecord> = records.iter().filter(|record| seen.insert((record.offset, record.name.clone()))).collect();
    let compiled = compile_all(&jobs, effect, compile);
    trim_cache();
    let mut built: HashMap<(usize, String), Option<Placed>> = HashMap::new();
    for (record, code) in jobs.iter().zip(compiled) {
        let entry = match code? {
            None => None,
            Some(code) => {
                let mut prefix = data[record.offset..record.offset + 12].to_vec();
                prefix[0] |= 1; // may read globals
                let mut blob = prefix;
                blob.extend_from_slice(&code);
                let digest: [u8; 16] = Md5::digest(&blob).into();
                let offset = data.len();
                let size = blob.len();
                data.extend_from_slice(&blob);
                Some((offset, size, digest))
            }
        };
        built.insert((record.offset, record.name.clone()), entry);
    }

    let mut changed = 0usize;
    for record in &records {
        let Some(Some((offset, size, digest))) = built.get(&(record.offset, record.name.clone())).cloned() else { continue };
        data[record.pos..record.pos + 16].copy_from_slice(&digest);
        data[record.pos + 16..record.pos + 20].copy_from_slice(&(offset as u32).to_le_bytes());
        data[record.pos + 20..record.pos + 24].copy_from_slice(&(size as u32).to_le_bytes());
        changed += 1;
    }
    if changed == 0 {
        bail!("found no sky shader to change");
    }
    Ok(data)
}

#[cfg(test)]
mod tests {
    use super::*;

    /// A fake compile: a shader whose effect leaves it alone stays Roblox's, every other gets
    /// code that starts the way this platform's does.
    fn stand_in(name: &str, kind: u8, classic: bool, effect: &EffectSrc) -> Compiled {
        if shader_source(name, kind == b'v', classic, effect).is_none() {
            return Ok(None);
        }
        let mut code = CODE_MAGIC.to_vec();
        code.extend_from_slice(name.as_bytes());
        Ok(Some(code))
    }

    /// A small shader pack laid out like Roblox's: the header, the names, the record table and
    /// then each shader's blob (a 12-byte prefix and the code). Like Roblox's, it starts with
    /// a shader that is not a sky one and ends with one, so the sky shaders lie in between.
    fn synthetic_pack() -> Vec<u8> {
        let names = ["VoxelBufferCopyCS", "SkyVS", "SkyFS", "AdvSkyVS", "AdvSkyFS", "SmoothClusterFS"];
        let kinds = *b"cvpvpp";
        let mut data = vec![0u8; NAME_TABLE];
        data[0..4].copy_from_slice(b"RBXS");
        data[6..8].copy_from_slice(&1u16.to_le_bytes());
        data[12..14].copy_from_slice(&(names.len() as u16).to_le_bytes());
        data[14..16].copy_from_slice(&(names.len() as u16).to_le_bytes());
        for name in names {
            let mut entry = [0u8; NAME_SIZE];
            entry[..name.len()].copy_from_slice(name.as_bytes());
            data.extend_from_slice(&entry);
        }
        let table = data.len();
        let mut next = table + names.len() * RECORD_SIZE;
        let mut blobs = Vec::new();
        for (i, name) in names.iter().enumerate() {
            let mut record = [0u8; RECORD_SIZE];
            let blob: Vec<u8> = [vec![2u8, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0], CODE_MAGIC.to_vec(), name.as_bytes().to_vec()].concat();
            record[16..20].copy_from_slice(&(next as u32).to_le_bytes());
            record[20..24].copy_from_slice(&(blob.len() as u32).to_le_bytes());
            record[28] = kinds[i];
            record[30..32].copy_from_slice(&(i as u16).to_le_bytes());
            data.extend_from_slice(&record);
            next += blob.len();
            blobs.extend_from_slice(&blob);
        }
        data.extend_from_slice(&blobs);
        data
    }

    #[test]
    fn a_pack_is_read_and_its_sky_shaders_found() {
        let pack = synthetic_pack();
        assert_eq!(sky_names(&pack).unwrap(), ["AdvSkyFS", "AdvSkyVS", "SkyFS", "SkyVS"]);
        assert!(!is_rebuilt(&pack).unwrap());
        assert!(layout(&pack[..40]).is_err());
    }

    #[test]
    fn only_the_sky_records_are_rewritten() {
        let original = synthetic_pack();
        let edited = rebuild_with(&original, &effects::rain(), stand_in).unwrap();
        assert!(edited.len() > original.len());
        assert!(is_rebuilt(&edited).unwrap());
        assert!(edited[..NAME_TABLE] == original[..NAME_TABLE]);
        let before = records_of(&original).unwrap();
        let after = records_of(&edited).unwrap();
        let others_end = before.iter().map(|(r, _)| r.offset).max().unwrap();
        for ((old, sky), (new, _)) in before.iter().zip(&after) {
            let same = original[old.pos..old.pos + RECORD_SIZE] == edited[new.pos..new.pos + RECORD_SIZE];
            // No effect moves the advanced sky's vertices, so Roblox's stays.
            if !*sky || old.name == "AdvSkyVS" {
                assert!(same, "{} was changed", old.name);
            } else {
                assert!(!same, "{} was not changed", old.name);
                assert!(edited[new.offset + 12..new.offset + 16] == *CODE_MAGIC, "{} has other code", old.name);
                assert!(new.offset > others_end, "{} was not put after the others", old.name);
            }
        }
        // What Roblox kept in front of each shader's code is carried over, with the globals bit set.
        let old_vs = before.iter().find(|(r, _)| r.name == "SkyVS").unwrap().0.offset;
        let new_vs = after.iter().find(|(r, _)| r.name == "SkyVS").unwrap().0.offset;
        assert_eq!(edited[new_vs], 3);
        assert!(edited[new_vs + 1..new_vs + 12] == original[old_vs + 1..old_vs + 12]);
    }

    /// With Roblox's real pack at `RBXCACHE_TEST_METAL_PACK` (the Mac's `shaders_metal_osx.pack`,
    /// or Windows' `shaders_d3d11.pack`), every sky is rebuilt from it the same way.
    #[test]
    fn a_real_pack_is_rebuilt_for_every_sky_when_present() {
        let Some(path) = std::env::var_os("RBXCACHE_TEST_METAL_PACK") else { return };
        let original = std::fs::read(path).unwrap();
        assert!(!is_rebuilt(&original).unwrap());
        let before = records_of(&original).unwrap();
        for effect in super::super::Effect::OFFERED {
            let src = super::super::effect_source(effect, None).unwrap();
            let edited = rebuild_with(&original, &src, stand_in).unwrap_or_else(|e| panic!("{}: {e:#}", effect.label()));
            assert!(is_rebuilt(&edited).unwrap(), "{}", effect.label());
            let after = records_of(&edited).unwrap();
            let mut changed = 0;
            for ((old, sky), (new, _)) in before.iter().zip(&after) {
                if *sky && old.name != "AdvSkyVS" {
                    changed += 1;
                    assert!(edited[new.offset + 12..new.offset + 16] == *CODE_MAGIC, "{}", old.name);
                } else {
                    assert!(original[old.pos..old.pos + RECORD_SIZE] == edited[new.pos..new.pos + RECORD_SIZE], "{} was changed", old.name);
                }
            }
            assert_eq!(changed, 15, "{}: the six classic pixel shaders, SkyVS and the eight advanced pixel shaders", effect.label());
            // Everything of Roblox's own up to the first sky blob is untouched but for the record table.
            let table_end = after.last().map(|(r, _)| r.pos + RECORD_SIZE).unwrap();
            assert!(
                edited[table_end..before.iter().map(|(r, _)| r.offset).min().unwrap().max(table_end)]
                    == original[table_end..before.iter().map(|(r, _)| r.offset).min().unwrap().max(table_end)]
            );
        }
    }
}
