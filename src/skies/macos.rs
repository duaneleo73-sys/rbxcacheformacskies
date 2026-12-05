//! What is particular to macOS: where Roblox lives, and where the sky shaders come from.
//!
//! Roblox draws with Metal on a Mac, and its sky shaders are Metal libraries (`MTLB`) inside
//! `shaders_metal_osx.pack`. Apple's compiler for them, `metal`, only comes with Xcode, which a
//! player should not have to install, so rbxcache does not compile anything on a Mac. The sky
//! shaders are compiled ahead of time when a release is made (see `tools/skies_metal.py`) and
//! attached to the release as one small zip per sky; this module fetches the zip for the sky
//! being applied and unpacks it into the shader cache, where the pack builder finds the
//! shaders by the same hash of their HLSL that Windows names its compiled shaders by.
//!
//! The code here is plain file and network work, so it is built everywhere and tested anywhere.

// Windows never fetches a Metal bundle, so most of this is unused there.
#![cfg_attr(windows, allow(dead_code))]

use anyhow::{bail, Context, Result};
use std::fmt;
use std::io::Read;
use std::path::{Path, PathBuf};
use std::time::Duration;

/// Where releases are published.
const REPO: &str = "duaneleo73-sys/rbxcacheformacskies";

/// A compiled sky shader that the shader cache does not have.
#[derive(Debug)]
pub struct Missing {
    /// The name its HLSL hashes to.
    pub key: String,
}

impl fmt::Display for Missing {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        write!(f, "the prebuilt Metal shader {} is not in the shader cache", self.key)
    }
}

impl std::error::Error for Missing {}

/// Whether `error` is, or was caused by, a [`Missing`] shader.
pub fn is_missing(error: &anyhow::Error) -> bool {
    error.downcast_ref::<Missing>().is_some()
}

/// The file a sky's prebuilt shaders come in.
pub fn bundle_name(effect_key: &str) -> String {
    format!("rbxcache-skies-metal-{}-{effect_key}.zip", env!("CARGO_PKG_VERSION"))
}

fn bundle_url(effect_key: &str) -> String {
    format!("https://github.com/{REPO}/releases/download/v{}/{}", env!("CARGO_PKG_VERSION"), bundle_name(effect_key))
}

/// Where downloaded bundles are kept. A bundle put here by hand is used as it is, so a Mac
/// that cannot reach GitHub can still apply a sky.
pub fn bundle_dir() -> Result<PathBuf> {
    let dir = super::install::store_dir()?.join("bundles");
    std::fs::create_dir_all(&dir).with_context(|| format!("creating {}", dir.display()))?;
    Ok(dir)
}

/// Makes sure the prebuilt shaders for the sky `effect_key` are in the shader cache: takes the
/// bundle from the bundles folder, or downloads it first, and unpacks it. Returns a line for
/// the log.
pub fn fetch_bundle(effect_key: &str) -> Result<String> {
    let name = bundle_name(effect_key);
    let zip = bundle_dir()?.join(&name);
    let mut note = String::new();
    if !zip.is_file() {
        download(&bundle_url(effect_key), &zip)?;
        note = format!("downloaded {name}");
    }
    let cache = super::pack::cache_dir().context("the shader cache folder could not be made")?;
    let count = unpack(&zip, &cache)?;
    Ok(format!("{note}{}{count} prebuilt shaders for {effect_key} unpacked", if note.is_empty() { "" } else { "; " }))
}

/// Downloads `url` to `target`, through a partial file so a broken download is never kept.
fn download(url: &str, target: &Path) -> Result<()> {
    const LIMIT: u64 = 256 << 20;
    let response = match ureq::get(url).set("User-Agent", "rbxcache").timeout(Duration::from_secs(300)).call() {
        Ok(response) => response,
        Err(ureq::Error::Status(404, _)) => bail!(
            "no prebuilt Metal skies were found at {url}. They are attached to each rbxcache release; if this build is not a release, \
             download the sky's zip from the release page and put it in {}",
            target.parent().map(|p| p.display().to_string()).unwrap_or_default()
        ),
        Err(e) => return Err(e).with_context(|| format!("downloading {url}")),
    };
    let partial = target.with_extension("part");
    let mut file = std::fs::File::create(&partial).with_context(|| format!("writing {}", partial.display()))?;
    let copied = std::io::copy(&mut response.into_reader().take(LIMIT + 1), &mut file).with_context(|| format!("downloading {url}"))?;
    drop(file);
    if copied > LIMIT {
        let _ = std::fs::remove_file(&partial);
        bail!("{url} is larger than expected");
    }
    std::fs::rename(&partial, target).with_context(|| format!("saving {}", target.display()))
}

/// Unpacks a bundle's shaders into the shader cache, and returns how many there were. A zip is
/// opened with the system's `unzip`, which every Mac has.
fn unpack(zip: &Path, cache: &Path) -> Result<usize> {
    let listing = std::process::Command::new("/usr/bin/unzip").arg("-Z1").arg(zip).output().context("running /usr/bin/unzip")?;
    if !listing.status.success() {
        // A bundle that cannot be read is dropped, so the next try downloads it afresh.
        let _ = std::fs::remove_file(zip);
        bail!("{} is not a readable zip ({})", zip.display(), String::from_utf8_lossy(&listing.stderr).trim());
    }
    let names: Vec<String> = String::from_utf8_lossy(&listing.stdout).lines().map(str::to_string).collect();
    // Only plain shader files, straight into the cache: nothing with a path in it.
    let shaders = names.iter().filter(|n| is_shader_file(n)).count();
    if shaders == 0 {
        bail!("{} holds no shaders", zip.display());
    }
    let done = std::process::Command::new("/usr/bin/unzip")
        .args(["-o", "-q", "-j"])
        .arg(zip)
        .arg("*.mtlb")
        .arg("-d")
        .arg(cache)
        .output()
        .context("running /usr/bin/unzip")?;
    if !done.status.success() {
        bail!("unpacking {} failed ({})", zip.display(), String::from_utf8_lossy(&done.stderr).trim());
    }
    Ok(shaders)
}

/// A bundle's files are named by hash: 32 hex digits and `.mtlb`.
fn is_shader_file(name: &str) -> bool {
    let name = name.rsplit('/').next().unwrap_or(name);
    name.strip_suffix(".mtlb").is_some_and(|stem| stem.len() == 32 && stem.bytes().all(|b| b.is_ascii_digit() || (b'a'..=b'f').contains(&b)))
}

/// The `Roblox.app` bundles in the two folders applications are kept in, the one in the system
/// folder first. Only an app that has the Metal shader pack, in `Contents/Resources/shaders`,
/// is listed.
#[cfg_attr(not(target_os = "macos"), allow(dead_code))]
pub fn roblox_apps(system_apps: &Path, user_apps: &Path) -> Vec<PathBuf> {
    [system_apps, user_apps]
        .into_iter()
        .map(|root| root.join("Roblox.app"))
        .filter(|app| app.join("Contents").join("Resources").join("shaders").join(super::install::PACK_NAME).is_file())
        .collect()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn bundles_are_named_for_the_release_and_the_sky() {
        let name = bundle_name("neotokyo");
        assert!(name.starts_with("rbxcache-skies-metal-") && name.ends_with("-neotokyo.zip"));
        assert!(name.contains(env!("CARGO_PKG_VERSION")));
        assert!(bundle_url("aurora").starts_with(&format!("https://github.com/{REPO}/releases/download/v")));
    }

    #[test]
    fn only_hashed_shader_files_are_unpacked() {
        assert!(is_shader_file("0123456789abcdef0123456789abcdef.mtlb"));
        assert!(is_shader_file("sub/0123456789abcdef0123456789abcdef.mtlb"));
        assert!(!is_shader_file("0123456789abcdef0123456789abcdeg.mtlb"));
        assert!(!is_shader_file("short.mtlb"));
        assert!(!is_shader_file("0123456789abcdef0123456789abcdef.dxbc"));
        assert!(!is_shader_file("../../evil"));
    }

    #[test]
    fn a_missing_shader_is_recognised_through_added_context() {
        let error = anyhow::Error::new(Missing { key: "ab".into() }).context("while building");
        assert!(is_missing(&error));
        assert!(!is_missing(&anyhow::anyhow!("something else")));
    }

    #[test]
    fn roblox_is_found_in_either_applications_folder() {
        let root = std::env::temp_dir().join(format!("rbxcache-apps-{}", std::process::id()));
        let (system, user) = (root.join("system"), root.join("user"));
        let shaders = |apps: &Path| apps.join("Roblox.app/Contents/Resources/shaders");
        assert!(roblox_apps(&system, &user).is_empty());
        std::fs::create_dir_all(shaders(&user)).unwrap();
        assert!(roblox_apps(&system, &user).is_empty(), "no pack yet");
        std::fs::write(shaders(&user).join(crate::skies::install::PACK_NAME), b"x").unwrap();
        let found = roblox_apps(&system, &user);
        assert_eq!(found.len(), 1);
        assert!(found[0].ends_with("user/Roblox.app"));
        std::fs::create_dir_all(shaders(&system)).unwrap();
        std::fs::write(shaders(&system).join(crate::skies::install::PACK_NAME), b"x").unwrap();
        assert_eq!(roblox_apps(&system, &user).len(), 2);
        let _ = std::fs::remove_dir_all(&root);
    }

    /// A bundle is a zip of hashed files; unpacking puts the shaders in the cache and leaves
    /// anything else in it alone.
    #[cfg(unix)]
    #[test]
    fn a_bundle_unpacks_into_the_cache() {
        if !Path::new("/usr/bin/unzip").is_file() || !Path::new("/usr/bin/zip").is_file() {
            return;
        }
        let root = std::env::temp_dir().join(format!("rbxcache-bundle-{}", std::process::id()));
        let (src, cache) = (root.join("src"), root.join("cache"));
        std::fs::create_dir_all(&src).unwrap();
        std::fs::create_dir_all(&cache).unwrap();
        let good = "0123456789abcdef0123456789abcdef.mtlb";
        std::fs::write(src.join(good), b"MTLBxxxx").unwrap();
        std::fs::write(src.join("readme.txt"), b"not a shader").unwrap();
        let zip = root.join("bundle.zip");
        let made = std::process::Command::new("/usr/bin/zip").current_dir(&src).args(["-q"]).arg(&zip).arg(good).arg("readme.txt").status().unwrap();
        assert!(made.success());
        assert_eq!(unpack(&zip, &cache).unwrap(), 1);
        assert_eq!(std::fs::read(cache.join(good)).unwrap(), b"MTLBxxxx");
        assert!(!cache.join("readme.txt").exists());
        // A file that is not a zip is refused and dropped.
        let bad = root.join("bad.zip");
        std::fs::write(&bad, b"nope").unwrap();
        assert!(unpack(&bad, &cache).is_err());
        assert!(!bad.exists());
        let _ = std::fs::remove_dir_all(&root);
    }
}
