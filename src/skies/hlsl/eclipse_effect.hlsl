#if ENV
    float clock = 0.5;   // reflections get a still picture
#else
    float clock = saturate(TIME);
#endif
    float t = Ease(clock);
    float sway = t * TAU;
    float e = asin(clamp(n.y, -1.0, 1.0));  // elevation, in radians
    // How far one screen pixel turns the view, in radians: the width of a smooth edge.
    float pixel = max(length(fwidth(n)), 0.0002);
    float up = saturate(n.y);
    float3 sun = SunDirection();
    float angle = acos(clamp(dot(n, sun), -1.0, 1.0));
    float front = step(0.0, dot(n, sun));
    float3 axis_x = normalize(float3(-sun.z, 0.0, sun.x));
    float3 axis_y = cross(sun, axis_x);
    float2 m = float2(dot(n, axis_x), dot(n, axis_y));   // across the sun, in radians

    // The dim, eerie light of an eclipse: amber round the whole horizon, teal above it, deep violet overhead.
    float3 sky = lerp(float3(0.36, 0.20, 0.11), float3(0.05, 0.09, 0.15), smoothstep(0.0, 0.18, up));
    sky = lerp(sky, float3(0.018, 0.028, 0.070), smoothstep(0.12, 0.80, up));
    sky += float3(0.40, 0.32, 0.22) * 0.25 * exp(-angle / 0.22);
#if !ENV
    // A few stars come out in the dimness, none near the sun.
    float3 grid = n * 150.0;
    float3 box = floor(grid);
    float3 spot = box + 0.5 + ((float3(Hash3(box), Hash3(box + 7.1), Hash3(box + 13.7)) - 0.5) * 0.5);
    float star = step(0.985, Hash3(box + 21.3)) * (1.0 - smoothstep(0.0, 0.15, length(grid - spot)));
    sky += star * 0.30 * smoothstep(0.25, 0.60, up) * smoothstep(0.4, 1.0, angle);
#endif

    // A thin veil of cloud, lit amber on the side toward the sun.
    float2 plane = n.xz / (abs(n.y) + 0.30);
    float2 drift = float2(0.10 * sin(sway * 0.5), 0.07 * cos(sway * 0.35));
    float veil = smoothstep(0.52, 0.85, Billow((plane * 1.6) + drift, t)) * 0.5;
    sky = lerp(sky, float3(0.10, 0.08, 0.09) + (float3(0.70, 0.42, 0.18) * exp(-angle / 0.35)), veil * 0.6);

    // The sun: a disc a little bigger than the moon in front of it. The moon is a hair off
    // centre, so the ring is thicker on one side than the other.
    float sun_radius = 0.056 * SIZE;
    float moon_radius = 0.050 * SIZE;
    float2 offset = float2(0.0016, 0.0009) * SIZE;
    float from_sun = length(m);
    float from_moon = length(m - offset);
    float sun_disc = Fill(from_sun - sun_radius, pixel) * front;
    float moon_disc = Fill(from_moon - moon_radius, pixel) * front;
    float ring = sun_disc * (1.0 - moon_disc);

    // The corona: a bright rim round the ring, soft streamers reaching out and a wide glow.
    float turn = atan2(m.y, m.x);
    float out_of = max(from_sun - sun_radius, 0.0);
    float streamers = 0.55 + (0.90 * Noise2(float2((turn * 7.0) + (sway * 0.3), from_sun * 24.0)));
    float corona = (0.55 * exp(-out_of / 0.020)) + (0.22 * exp(-out_of / 0.10) * streamers) + (0.08 * exp(-angle / 0.50));
    sky += float3(1.0, 0.66, 0.28) * corona * CORONA * front;

    // The moon, black with a trace of earthshine, then the ring itself with beads of light
    // running round it.
    sky = lerp(sky, float3(0.008, 0.008, 0.012), moon_disc);
    float edge = saturate((from_sun - (moon_radius - 0.002)) / ((sun_radius - moon_radius) + 0.002));
    float beads = smoothstep(0.78, 1.0, Noise2(float2((turn * 9.0) + (sway * 0.7), 4.0)));
    float3 fire = lerp(float3(1.0, 0.96, 0.80), float3(1.0, 0.62, 0.20), edge);
    fire = lerp(fire, float3(1.0, 1.0, 0.95), beads * 0.7);
    sky = lerp(sky, fire * (0.95 + (0.05 * sin(sway * 3.0))), ring);

    // Dark ground below the horizon.
    sky = lerp(sky, float3(0.030, 0.022, 0.022), Fill(e, pixel));
    return sky * LEVEL;
