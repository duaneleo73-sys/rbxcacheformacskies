//! Writes out the HLSL of every sky shader, for the step that compiles the Metal skies.
//!
//! `rbxcache skies-dump <folder>` writes, for each sky, a folder of files named
//! `<hash>.<kind>.hlsl`, the hash being the name the shader is kept under in the shader cache
//! and the kind (`adv_ps`, `classic_ps`, `classic_vs`) saying which of Roblox's shaders it
//! stands in for, which fixes the inputs and outputs it must have. `tools/skies_metal.py` turns
//! each into `<hash>.mtlb`, and a sky's files are zipped as its prebuilt bundle.

use super::{effect_source, pack, Effect};
use anyhow::{bail, Context, Result};
use std::path::Path;

/// The advanced sky's pixel shaders, the ones a game with an Atmosphere draws its sky with.
pub(super) const ADVANCED_PIXEL: [&str; 8] = [
    "AdvSkyFS",
    "AdvSkyLinearFS",
    "AdvSkyEnvFS",
    "AdvSkyLinearEnvFS",
    "AdvSkyRGBEFS",
    "AdvSkyRGBELinearFS",
    "AdvSkyRGBEEnvFS",
    "AdvSkyRGBELinearEnvFS",
];

/// The classic sky's pixel shaders, drawn by a game with no Atmosphere.
pub(super) const CLASSIC_PIXEL: [&str; 6] = ["SkyFS", "SkyLinearFS", "SkyLinearVColorFS", "SkyRGBEFS", "SkyRGBELinearFS", "SkyRGBELinearVColorFS"];

/// The classic sky's vertex shader, which every effect replaces.
pub(super) const CLASSIC_VERTEX: &str = "SkyVS";

/// Writes every sky's shaders into `dir`. Returns a summary.
pub fn dump(dir: &Path) -> Result<String> {
    let mut files = 0usize;
    for effect in Effect::OFFERED {
        let src = effect_source(effect, None)?;
        if src.vertex.is_some() {
            bail!("{} moves the sky's vertices, which the Metal skies cannot do yet", effect.label());
        }
        let folder = dir.join(effect.key());
        std::fs::create_dir_all(&folder).with_context(|| format!("creating {}", folder.display()))?;
        let mut write = |name: &str, vertex: bool, classic: bool, kind: &str| -> Result<()> {
            let Some((source, target)) = pack::shader_source(name, vertex, classic, &src) else { return Ok(()) };
            let path = folder.join(format!("{}.{kind}.hlsl", pack::cache_key(&source, target)));
            std::fs::write(&path, source).with_context(|| format!("writing {}", path.display()))?;
            files += 1;
            Ok(())
        };
        for name in ADVANCED_PIXEL {
            write(name, false, false, "adv_ps")?;
        }
        for name in CLASSIC_PIXEL {
            write(name, false, true, "classic_ps")?;
        }
        write(CLASSIC_VERTEX, true, true, "classic_vs")?;
    }
    Ok(format!("{files} shaders written under {}", dir.display()))
}

#[cfg(test)]
mod tests {
    use super::*;

    /// Every sky shader there is in Roblox's pack is either dumped or one the effects leave
    /// alone (the advanced sky's vertex shader).
    #[test]
    fn every_sky_shader_of_the_pack_is_covered() {
        let Some(path) = std::env::var_os("RBXCACHE_TEST_METAL_PACK") else { return };
        let data = std::fs::read(path).unwrap();
        let covered = |name: &str| ADVANCED_PIXEL.contains(&name) || CLASSIC_PIXEL.contains(&name) || name == CLASSIC_VERTEX || name == "AdvSkyVS";
        let names = pack::sky_names(&data).unwrap();
        assert!(!names.is_empty());
        for name in names {
            assert!(covered(&name), "{name} would be left as Roblox has it");
        }
    }

    /// Each sky has a file for every shader, and a file's name is the hash of what is in it.
    #[test]
    fn the_dump_names_each_shader_by_its_hash() {
        let dir = std::env::temp_dir().join(format!("rbxcache-dump-{}", std::process::id()));
        let summary = dump(&dir).unwrap();
        let per_sky = ADVANCED_PIXEL.len() + CLASSIC_PIXEL.len() + 1;
        assert!(summary.starts_with(&format!("{} shaders", per_sky * Effect::OFFERED.len())), "{summary}");
        let folder = dir.join("aurora");
        let mut count = 0;
        for entry in std::fs::read_dir(&folder).unwrap().flatten() {
            let name = entry.file_name().to_string_lossy().into_owned();
            let (key, rest) = name.split_once('.').unwrap();
            assert!(["adv_ps.hlsl", "classic_ps.hlsl", "classic_vs.hlsl"].contains(&rest), "{name}");
            let source = std::fs::read_to_string(entry.path()).unwrap();
            let target = if rest == "classic_vs.hlsl" { "vs_5_0" } else { "ps_5_0" };
            assert_eq!(pack::cache_key(&source, target), key);
            count += 1;
        }
        assert_eq!(count, per_sky);
        let _ = std::fs::remove_dir_all(&dir);
    }
}
