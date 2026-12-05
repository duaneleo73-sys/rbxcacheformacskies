#if ENV
    float clock = 0.5;   // reflections get a still picture
#else
    float clock = saturate(TIME);
#endif
    float t = Ease(clock);
    float sway = t * TAU;
    float e = asin(clamp(n.y, -1.0, 1.0));  // elevation, in radians
    float phi = atan2(n.z, n.x);
    // How far one screen pixel turns the view, in radians: the width of a smooth edge.
    float pixel = max(length(fwidth(n)), 0.0002);
    float up = saturate(n.y);
    float3 sun = WinterSun();
    float angle = acos(clamp(dot(n, sun), -1.0, 1.0));
    float toward = saturate(dot(normalize(n.xz + 1e-5), normalize(sun.xz)));

    // Peach at the horizon, ice-blue above it, then deep blue overhead; rose on the sunward side.
    float3 sky = lerp(float3(0.93, 0.66, 0.60), float3(0.46, 0.55, 0.76), smoothstep(0.0, 0.22, up));
    sky = lerp(sky, float3(0.20, 0.28, 0.52), smoothstep(0.15, 0.65, up));
    sky = lerp(sky, float3(0.06, 0.09, 0.22), smoothstep(0.55, 1.0, up));
    sky = lerp(sky, float3(1.0, 0.72, 0.55), pow(toward, 3.0) * 0.55 * exp(-up / 0.30));

    // The sun: a pale disc in a soft glow.
    float radius = 0.035;
    float gap = max(angle - radius, 0.0);
    sky += float3(1.0, 0.80, 0.62) * ((0.55 * exp(-gap / 0.06)) + (0.20 * exp(-angle / 0.35)));
    sky = lerp(sky, float3(1.0, 0.94, 0.84), Fill(angle - radius, pixel) * step(0.0, dot(n, sun)));

    // Long streaks of cirrus, pink toward the sun and blue-grey away from it.
    float2 plane = n.xz / (abs(n.y) + 0.30);
    float2 drift = float2(0.10 * sin(sway * 0.5), 0.07 * cos(sway * 0.35));
    float cirrus = smoothstep(0.50, 0.80, Billow(float2(plane.x * 0.7, plane.y * 2.4) + drift, t)) * smoothstep(0.02, 0.12, up);
    float3 cirrus_color = lerp(float3(0.62, 0.66, 0.84), float3(1.0, 0.78, 0.66), pow(toward, 2.0));
    sky = lerp(sky, cirrus_color, cirrus * 0.55);

#if !ENV
    // Diamond dust: tiny glints in the cold air that flash on and off.
    float3 grid = n * 120.0;
    float3 box = floor(grid);
    float3 spot = box + 0.5 + ((float3(Hash3(box), Hash3(box + 7.1), Hash3(box + 13.7)) - 0.5) * 0.5);
    float glint = step(0.985 - (0.01 * SPARKLE), Hash3(box + 21.3)) * (1.0 - smoothstep(0.0, 0.2, length(grid - spot)));
    float flash = pow(0.5 + (0.5 * sin((sway * (2.0 + (3.0 * Hash3(box + 5.5)))) + (Hash3(box + 9.9) * TAU))), 6.0);
    sky += float3(0.85, 0.92, 1.0) * glint * flash * SPARKLE * smoothstep(-0.02, 0.10, e) * (1.0 - smoothstep(0.2, 0.7, e));
#endif

    // Snowy mountains: blue in the shadow, pink-white where the sun catches the tops.
    float far_ridge = 0.020 + (0.060 * Noise2(float2(phi * 3.0, 1.7))) + (0.020 * Noise2(float2(phi * 11.0, 5.3))) + (0.006 * Noise2(float2(phi * 40.0, 9.1)));
    float3 snow = lerp(float3(0.30, 0.36, 0.52), float3(0.95, 0.80, 0.78), pow(toward, 2.0) * 0.8);
    float3 range = lerp(float3(0.20, 0.25, 0.40), snow, pow(saturate(e / max(far_ridge, 0.01)), 2.0));
    sky = lerp(sky, range, Fill(e - far_ridge, pixel));
    float near_ridge = 0.010 + (0.030 * Noise2(float2(phi * 5.0, 12.3))) + (0.008 * Noise2(float2(phi * 23.0, 2.9)));
    sky = lerp(sky, float3(0.10, 0.14, 0.26), Fill(e - near_ridge, pixel));

    // A line of snowy pines along the near ridge.
    float cells = 72.0;
    float at = (phi / TAU) * cells;
    float place = floor(at);
    float lane = frac(at) - 0.5;
    float tall = 0.035 + (0.070 * Hash1(place + 3.3));
    float present = step(Hash1(place + 9.1), TREES * 0.75);
    float2 foot = float2(lane * (TAU / cells) * 1.2, e - near_ridge + 0.004);
    float tree = Fill(Pine(foot, tall), pixel) * present;
    sky = lerp(sky, float3(0.04, 0.06, 0.12), tree);

    // Cold mist on the horizon, and pale snow below it.
    sky = lerp(sky, float3(0.80, 0.84, 0.95), exp(-max(e, 0.0) / 0.04) * 0.35);
    sky = lerp(sky, float3(0.55, 0.62, 0.78), Fill(e, pixel));
    return sky * LEVEL;
