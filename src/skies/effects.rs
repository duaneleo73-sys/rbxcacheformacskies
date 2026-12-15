//! HLSL sources for each sky effect.

use super::gif;
use anyhow::Result;
use std::collections::BTreeMap;
use std::path::Path;

const PIXEL: &str = include_str!("hlsl/pixel.hlsl");
const VERTEX: &str = include_str!("hlsl/vertex.hlsl");
/// The classic sky, drawn when a game has no Atmosphere; see [`classic_pixel_source`].
const CLASSIC_PIXEL: &str = include_str!("hlsl/classic_pixel.hlsl");
const CLASSIC_VERTEX: &str = include_str!("hlsl/classic_vertex.hlsl");

pub struct EffectSrc {
    pub functions: String,
    pub pixel: String,
    /// `None` leaves Roblox's vertex shader in place.
    pub vertex: Option<&'static str>,
    pub defaults: BTreeMap<&'static str, f32>,
}

/// The storm's sheets of rain under a grey overcast, slower and blurred, without the lightning.
pub fn rain() -> EffectSrc {
    EffectSrc {
        functions: include_str!("hlsl/rain_functions.hlsl").to_string(),
        pixel: include_str!("hlsl/rain_effect.hlsl").to_string(),
        vertex: None,
        // RAIN and SLANT match the storm's. SOFT draws the streaks blurred and always easing in or out.
        defaults: map(&[("RAIN", 2.8), ("SPEED", 0.5), ("SLANT", 0.34), ("SOFT", 1.0), ("DARK", 1.0), ("MIST", 1.0)]),
    }
}

/// Heavy wind-driven rain, dark cloud and lightning.
pub fn storm() -> EffectSrc {
    EffectSrc {
        functions: include_str!("hlsl/rain_functions.hlsl").to_string(),
        pixel: include_str!("hlsl/storm_effect.hlsl").to_string(),
        vertex: None,
        defaults: map(&[("RAIN", 2.8), ("LIGHTNING", 1.0), ("SPEED", 1.0), ("SLANT", 0.34), ("SOFT", 0.0)]),
    }
}

pub fn snow() -> EffectSrc {
    EffectSrc {
        functions: include_str!("hlsl/snow_functions.hlsl").to_string(),
        pixel: include_str!("hlsl/snow_effect.hlsl").to_string(),
        vertex: None,
        defaults: map(&[("AMOUNT", 1.0), ("SPEED", 1.0), ("DENSITY", 0.45), ("SLANT", 0.14)]),
    }
}

pub fn aurora() -> EffectSrc {
    EffectSrc {
        functions: include_str!("hlsl/aurora_functions.hlsl").to_string(),
        pixel: include_str!("hlsl/aurora_effect.hlsl").to_string(),
        vertex: None,
        // SPEED is how far the curtains sway. It replaced a fast ripple, so it is larger than it was.
        defaults: map(&[("SPEED", 0.9), ("TOP", 62.0), ("DIM", 0.08), ("GLOW", 0.75), ("STARS", 0.8)]),
    }
}

/// Looking up into a cherry tree in bloom, with more round the horizon, and petals on the air.
pub fn sakura() -> EffectSrc {
    EffectSrc {
        functions: include_str!("hlsl/sakura_functions.hlsl").to_string(),
        pixel: include_str!("hlsl/sakura_effect.hlsl").to_string(),
        vertex: None,
        // PETALS is the share of places that have a petal in them; TREES scales the trees.
        // LEVEL brings the whole sky down to an ordinary sky's brightness.
        // GLIDE scales how far the petals glide down the sky each time the clock runs up, and
        // SWAYS is how many times they swing side to side on the way.
        defaults: map(&[("PETALS", 0.70), ("SPEED", 1.0), ("GLIDE", 1.0), ("SWAYS", 0.8), ("TREES", 1.0), ("LEVEL", 0.58)]),
    }
}

/// A city at night round the horizon: windows and neon that come and go, in a very light rain.
pub fn neo_tokyo() -> EffectSrc {
    EffectSrc {
        // The city draws its rain with the rain's own functions (its own copy of them, so that the
        // rain sky is left as it is). The glyphs are the characters on its signs. The holograms over
        // the roofs, the spiral railways round the towers, the street below with its traffic, and the
        // overcast and searchlights use the city's helpers.
        functions: [
            include_str!("hlsl/neotokyo_rain.hlsl"),
            include_str!("hlsl/neotokyo_glyphs.hlsl"),
            include_str!("hlsl/neotokyo_functions.hlsl"),
            include_str!("hlsl/neotokyo_holograms.hlsl"),
            include_str!("hlsl/neotokyo_spiral.hlsl"),
            include_str!("hlsl/neotokyo_street.hlsl"),
            include_str!("hlsl/neotokyo_atmosphere.hlsl"),
        ]
        .concat(),
        pixel: include_str!("hlsl/neotokyo_effect.hlsl").to_string(),
        vertex: None,
        // RAIN, SPEED, SLANT and SOFT are the rain's (see `rain`), turned well down: a drizzle
        // that falls nearly straight. NEON is how bright the signs burn; LEVEL scales the whole sky.
        defaults: map(&[("RAIN", 0.45), ("SPEED", 0.4), ("SLANT", 0.10), ("SOFT", 1.0), ("NEON", 1.0), ("LEVEL", 1.0)]),
    }
}

/// A clear blue night full of stars, with now and then a shooting star.
pub fn shooting_stars() -> EffectSrc {
    EffectSrc {
        functions: include_str!("hlsl/stars_functions.hlsl").to_string(),
        pixel: include_str!("hlsl/stars_effect.hlsl").to_string(),
        vertex: None,
        // STARS scales the stars, MILKY the band of the galaxy, METEORS how many shooting stars
        // there are, and LEVEL the whole sky.
        defaults: map(&[("STARS", 1.0), ("MILKY", 1.0), ("METEORS", 1.0), ("LEVEL", 1.0)]),
    }
}

/// Paper lanterns rising into a night sky over a still lake that gives them back.
pub fn lanterns() -> EffectSrc {
    EffectSrc {
        functions: include_str!("hlsl/lanterns_functions.hlsl").to_string(),
        pixel: include_str!("hlsl/lanterns_effect.hlsl").to_string(),
        vertex: None,
        // LANTERNS scales how many there are; LEVEL the whole sky.
        defaults: map(&[("LANTERNS", 1.0), ("LEVEL", 1.0)]),
    }
}

/// The sun low over the sea, clouds lit from beneath, the sea glittering toward the sun.
pub fn sunset_ocean() -> EffectSrc {
    EffectSrc {
        functions: include_str!("hlsl/sunset_functions.hlsl").to_string(),
        pixel: include_str!("hlsl/sunset_effect.hlsl").to_string(),
        vertex: None,
        // SUN scales the sun's disc and the glints off the sea, CLOUDS the clouds, LEVEL the whole sky.
        defaults: map(&[("SUN", 1.0), ("CLOUDS", 1.0), ("LEVEL", 0.9)]),
    }
}

/// A striped neon sun behind wireframe mountains over a glowing grid.
pub fn synthwave() -> EffectSrc {
    EffectSrc {
        functions: include_str!("hlsl/synthwave_functions.hlsl").to_string(),
        pixel: include_str!("hlsl/synthwave_effect.hlsl").to_string(),
        vertex: None,
        // SIZE scales the sun, GRID how close the grid's lines are, LEVEL the whole sky.
        defaults: map(&[("SIZE", 1.0), ("GRID", 1.0), ("LEVEL", 0.9)]),
    }
}

/// A huge red moon over bare trees, fog low on the ground and bats.
pub fn blood_moon() -> EffectSrc {
    EffectSrc {
        functions: include_str!("hlsl/bloodmoon_functions.hlsl").to_string(),
        pixel: include_str!("hlsl/bloodmoon_effect.hlsl").to_string(),
        vertex: None,
        // SIZE scales the moon, CLOUDS the cloud, FOG the fog, LEVEL the whole sky.
        defaults: map(&[("SIZE", 1.0), ("CLOUDS", 1.0), ("FOG", 1.0), ("LEVEL", 1.0)]),
    }
}

/// A stormy night: heavy cloud rolling over, the moon glowing through it and sheet lightning
/// flickering inside.
pub fn moon_storm() -> EffectSrc {
    EffectSrc {
        functions: include_str!("hlsl/moonstorm_functions.hlsl").to_string(),
        pixel: include_str!("hlsl/moonstorm_effect.hlsl").to_string(),
        vertex: None,
        // SIZE scales the moon, CLOUDS how much of the sky the cloud covers, LIGHTNING the
        // flashes, LEVEL the whole sky.
        defaults: map(&[("SIZE", 1.0), ("CLOUDS", 1.0), ("LIGHTNING", 1.0), ("LEVEL", 1.0)]),
    }
}

/// A volcano erupting on the horizon: lava on the cone, a boiling ash column, embers in a smoky sky.
pub fn volcano() -> EffectSrc {
    EffectSrc {
        functions: include_str!("hlsl/volcano_functions.hlsl").to_string(),
        pixel: include_str!("hlsl/volcano_effect.hlsl").to_string(),
        vertex: None,
        // SIZE scales the cone, ERUPTION the column of ash, EMBERS the sparks, LEVEL the whole sky.
        defaults: map(&[("SIZE", 1.0), ("ERUPTION", 1.0), ("EMBERS", 1.0), ("LEVEL", 1.0)]),
    }
}

/// An annular solar eclipse: a ring of fire round a black moon in a dim amber sky.
pub fn eclipse() -> EffectSrc {
    EffectSrc {
        functions: include_str!("hlsl/eclipse_functions.hlsl").to_string(),
        pixel: include_str!("hlsl/eclipse_effect.hlsl").to_string(),
        vertex: None,
        // SIZE scales the sun and moon, CORONA the glow round them, LEVEL the whole sky.
        defaults: map(&[("SIZE", 1.0), ("CORONA", 1.0), ("LEVEL", 1.0)]),
    }
}

/// A cold winter dusk: a low pale sun over snowy mountains and pines, cirrus and diamond dust.
pub fn winter() -> EffectSrc {
    EffectSrc {
        functions: include_str!("hlsl/winter_functions.hlsl").to_string(),
        pixel: include_str!("hlsl/winter_effect.hlsl").to_string(),
        vertex: None,
        // SPARKLE is the glints in the air, TREES how many pines stand along the ridge, LEVEL the whole sky.
        defaults: map(&[("SPARKLE", 1.0), ("TREES", 1.0), ("LEVEL", 1.0)]),
    }
}

/// A black hole bending the stars, with a glowing ring of gas.
pub fn black_hole() -> EffectSrc {
    EffectSrc {
        functions: include_str!("hlsl/blackhole_functions.hlsl").to_string(),
        pixel: include_str!("hlsl/blackhole_effect.hlsl").to_string(),
        vertex: None,
        // SIZE scales the hole, DISK the glow of the gas round it, LEVEL the whole sky.
        defaults: map(&[("SIZE", 1.0), ("DISK", 1.0), ("LEVEL", 1.0)]),
    }
}

/// A nebula of glowing gas with dark dust lanes and bright stars.
pub fn nebula() -> EffectSrc {
    EffectSrc {
        functions: include_str!("hlsl/nebula_functions.hlsl").to_string(),
        pixel: include_str!("hlsl/nebula_effect.hlsl").to_string(),
        vertex: None,
        // NEBULA is how bright the gas is, STARS the stars, LEVEL the whole sky.
        defaults: map(&[("NEBULA", 1.0), ("STARS", 1.0), ("LEVEL", 1.0)]),
    }
}

/// A giant ringed planet and its moons in the stars.
pub fn ringed_planet() -> EffectSrc {
    EffectSrc {
        functions: include_str!("hlsl/ringedplanet_functions.hlsl").to_string(),
        pixel: include_str!("hlsl/ringedplanet_effect.hlsl").to_string(),
        vertex: None,
        // SIZE scales the planet and its rings, LEVEL the whole sky.
        defaults: map(&[("SIZE", 1.0), ("LEVEL", 1.0)]),
    }
}

/// A blue planet rising, with the sun blazing past its edge.
pub fn earthrise() -> EffectSrc {
    EffectSrc {
        functions: include_str!("hlsl/earthrise_functions.hlsl").to_string(),
        pixel: include_str!("hlsl/earthrise_effect.hlsl").to_string(),
        vertex: None,
        // SIZE scales the planet, LEVEL the whole sky.
        defaults: map(&[("SIZE", 1.0), ("LEVEL", 1.0)]),
    }
}

/// The Milky Way across a dark sky, with a golden core and dust lanes.
pub fn milky_way() -> EffectSrc {
    EffectSrc {
        functions: include_str!("hlsl/milkyway_functions.hlsl").to_string(),
        pixel: include_str!("hlsl/milkyway_effect.hlsl").to_string(),
        vertex: None,
        // BAND is how bright the galaxy is, STARS the stars, LEVEL the whole sky.
        defaults: map(&[("BAND", 1.0), ("STARS", 1.0), ("LEVEL", 1.0)]),
    }
}

/// A pulsar sweeping its beams across the wreckage of a star.
pub fn pulsar() -> EffectSrc {
    EffectSrc {
        functions: include_str!("hlsl/pulsar_functions.hlsl").to_string(),
        pixel: include_str!("hlsl/pulsar_effect.hlsl").to_string(),
        vertex: None,
        // REMNANT is how bright the wreckage is, BEAMS the beams, LEVEL the whole sky.
        defaults: map(&[("REMNANT", 1.0), ("BEAMS", 1.0), ("LEVEL", 1.0)]),
    }
}

/// A red sky at night: a huge red sun under dark crimson cloud, with rays of light.
pub fn crimson() -> EffectSrc {
    EffectSrc {
        functions: include_str!("hlsl/crimson_functions.hlsl").to_string(),
        pixel: include_str!("hlsl/crimson_effect.hlsl").to_string(),
        vertex: None,
        // SIZE scales the sun, CLOUDS how much of the sky the cloud covers, RAYS the rays of light, LEVEL the whole sky.
        defaults: map(&[("SIZE", 1.0), ("CLOUDS", 1.0), ("RAYS", 1.0), ("LEVEL", 1.0)]),
    }
}

/// Fireworks bursting over a city skyline at night.
pub fn fireworks() -> EffectSrc {
    EffectSrc {
        functions: include_str!("hlsl/fireworks_functions.hlsl").to_string(),
        pixel: include_str!("hlsl/fireworks_effect.hlsl").to_string(),
        vertex: None,
        // BURSTS scales how many there are, SIZE how wide they open, SMOKE the smoke they leave,
        // LEVEL the whole sky.
        defaults: map(&[("BURSTS", 1.0), ("SIZE", 1.0), ("SMOKE", 1.0), ("LEVEL", 1.0)]),
    }
}

/// Hot air balloons drifting over green hills in the light of sunrise.
pub fn hot_air_balloons() -> EffectSrc {
    EffectSrc {
        functions: include_str!("hlsl/balloons_functions.hlsl").to_string(),
        pixel: include_str!("hlsl/balloons_effect.hlsl").to_string(),
        vertex: None,
        // BALLOONS scales how many there are, SIZE how big, MIST the mist in the valleys, LEVEL
        // the whole sky.
        defaults: map(&[("BALLOONS", 1.0), ("SIZE", 1.0), ("MIST", 1.0), ("LEVEL", 1.0)]),
    }
}

/// An autumn field with red trees and leaves falling in the low sun.
pub fn autumn() -> EffectSrc {
    EffectSrc {
        functions: include_str!("hlsl/autumn_functions.hlsl").to_string(),
        pixel: include_str!("hlsl/autumn_effect.hlsl").to_string(),
        vertex: None,
        // LEAVES is the share of places that have a leaf in them and SPEED how fast they fall,
        // TREES scales the trees, LEVEL the whole sky.
        defaults: map(&[("LEAVES", 0.6), ("SPEED", 1.0), ("TREES", 1.0), ("LEVEL", 1.0)]),
    }
}

/// A double rainbow arching over green country under a storm cloud.
pub fn rainbow() -> EffectSrc {
    EffectSrc {
        functions: include_str!("hlsl/rainbow_functions.hlsl").to_string(),
        pixel: include_str!("hlsl/rainbow_effect.hlsl").to_string(),
        vertex: None,
        // BOW scales the rainbow, SECOND the fainter one outside it, CLOUDS the clouds, LEVEL the
        // whole sky.
        defaults: map(&[("BOW", 1.0), ("SECOND", 1.0), ("CLOUDS", 1.0), ("LEVEL", 1.0)]),
    }
}

/// Lines of encouragement written across a sunset sky.
pub fn motivation() -> EffectSrc {
    EffectSrc {
        // The lines and their letters, then the sky.
        functions: [include_str!("hlsl/motivation_text.hlsl"), include_str!("hlsl/motivation_functions.hlsl")].concat(),
        pixel: include_str!("hlsl/motivation_effect.hlsl").to_string(),
        vertex: None,
        // WORDS is how bright the lines are, SIZE how big, CLOUDS the clouds, LEVEL the whole sky.
        defaults: map(&[("WORDS", 1.0), ("SIZE", 1.0), ("CLOUDS", 1.0), ("LEVEL", 1.0)]),
    }
}

pub fn gif(path: &Path) -> Result<EffectSrc> {
    gif::make(path)
}

fn map(pairs: &[(&'static str, f32)]) -> BTreeMap<&'static str, f32> {
    pairs.iter().copied().collect()
}

fn defines(defaults: &BTreeMap<&'static str, f32>, flags: &[(&str, i32)]) -> String {
    let mut out = String::new();
    for (key, value) in defaults {
        out.push_str(&format!("#define {key} {value}\n"));
    }
    for (key, value) in flags {
        out.push_str(&format!("#define {key} {value}\n"));
    }
    out
}

pub fn pixel_source(name: &str, effect: &EffectSrc) -> String {
    let text = PIXEL.replace("@FUNCTIONS@", &effect.functions).replace("@EFFECT@", &effect.pixel);
    let head = defines(
        &effect.defaults,
        &[
            ("RGBE", i32::from(name.contains("RGBE"))),
            ("LINEAR", i32::from(name.contains("Linear"))),
            ("ENV", i32::from(name.contains("Env"))),
            ("HAS_EFFECT", 1),
        ],
    );
    head + &text
}

pub fn vertex_source(effect: &EffectSrc) -> Option<String> {
    let move_body = effect.vertex?;
    Some(defines(&effect.defaults, &[]) + &VERTEX.replace("@MOVE@", move_body))
}

/// A pixel shader of the classic sky (`SkyFS`, `SkyLinearFS`, `SkyRGBEFS` and the rest), the
/// one a game without an Atmosphere draws its skybox with. Its gamma variants always use the
/// vertex colour; its linear ones only when the name says `VColor`.
pub fn classic_pixel_source(name: &str, effect: &EffectSrc) -> String {
    let linear = name.contains("Linear");
    let text = CLASSIC_PIXEL.replace("@FUNCTIONS@", &effect.functions).replace("@EFFECT@", &effect.pixel);
    let head = defines(
        &effect.defaults,
        &[
            ("RGBE", i32::from(name.contains("RGBE"))),
            ("LINEAR", i32::from(linear)),
            ("VCOLOR", i32::from(!linear || name.contains("VColor"))),
            ("ENV", 0),
            ("HAS_EFFECT", 1),
        ],
    );
    head + &text
}

/// The classic sky's vertex shader. It is always replaced: Roblox's own gives its pixel
/// shaders no direction to draw an effect by.
pub fn classic_vertex_source(effect: &EffectSrc) -> String {
    defines(&effect.defaults, &[]) + &CLASSIC_VERTEX.replace("@MOVE@", effect.vertex.unwrap_or("return position;"))
}
