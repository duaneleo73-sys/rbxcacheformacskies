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
    float3 moon = MoonDirection();
    float angle = acos(clamp(dot(n, moon), -1.0, 1.0));
    float3 moonlight = float3(0.55, 0.62, 0.80);

    // The night: almost black overhead, a little paler and bluer low down.
    float haze = pow(1.0 - saturate(abs(n.y)), 4.0);
    float3 sky = lerp(float3(0.004, 0.006, 0.014), float3(0.030, 0.036, 0.052), haze);
#if !ENV
    // A few faint stars for the gaps in the cloud, dimmed near the moon.
    float3 grid = n * 150.0;
    float3 box = floor(grid);
    float3 centre = box + 0.5 + ((float3(Hash3(box), Hash3(box + 7.1), Hash3(box + 13.7)) - 0.5) * 0.5);
    float star = step(0.985, Hash3(box + 21.3)) * (1.0 - smoothstep(0.0, 0.15, length(grid - centre)));
    sky += star * 0.40 * smoothstep(0.08, 0.40, up) * saturate(angle / 0.7);
#endif

    // The moon: a pale disc with faint seas, a bright halo close round it and a wide, soft glow.
    float radius = 0.045 * SIZE;
    float3 axis_x = normalize(float3(-moon.z, 0.0, moon.x));
    float3 axis_y = cross(moon, axis_x);
    float2 m = float2(dot(n, axis_x), dot(n, axis_y)) / radius;
    float face = Fill(angle - radius, pixel) * step(0.0, dot(n, moon));
    float seas = (smoothstep(0.45, 0.75, Noise2((m * 2.4) + 3.0)) * 0.22) + (smoothstep(0.55, 0.8, Noise2((m * 6.5) + 9.0)) * 0.10);
    float3 disc = lerp(float3(1.0, 0.98, 0.90), float3(0.62, 0.64, 0.66), seas) * (0.75 + (0.25 * sqrt(saturate(1.0 - dot(m, m)))));
    float away = max(angle - radius, 0.0);
    sky += moonlight * 0.34 * exp(-away / 0.05);
    sky += moonlight * 0.10 * exp(-away / 0.22);
    sky += moonlight * 0.04 * exp(-angle / 0.60);
    sky = lerp(sky, disc, face);

    // The cloud deck, seen from below: it crowds together toward the horizon.
    float2 plane = n.xz / (abs(n.y) + 0.30);
    float2 drift = float2(0.12 * sin(sway * 0.5), 0.08 * cos(sway * 0.35));
    float2 deck = (plane * 0.95) + drift;
    float body = Billow(deck, t);
    // The moon lights the cloud from its side of the sky: look a step toward it, and where the
    // cloud thins that way the edge faces the light and is silvered.
    float2 toward = normalize(moon.xz + 1e-5);
    float lit = saturate(((body - Billow(deck + (toward * 0.10), t)) * 6.0) + 0.35);
    float low = 0.37 - (0.14 * (CLOUDS - 1.0));
    float thick = smoothstep(low, low + 0.22, body);
    // The rim: the thin, soft part of the cloud where the light shows through.
    float rim = thick * (1.0 - smoothstep(low + 0.10, low + 0.42, body));
    float closeness = exp(-angle / 0.55);
    float3 dark = float3(0.012, 0.014, 0.022);
    float3 silver = float3(0.34, 0.38, 0.46);
    float3 cloud = lerp(dark, silver, saturate(lit * (0.30 + (0.70 * closeness))));
    cloud += moonlight * rim * exp(-angle / 0.16) * 1.1;
    cloud += float3(0.02, 0.025, 0.035) * haze;

    float flash = 0.0;
#if !ENV
    // Sheet lightning inside the cloud. Where it strikes depends on where the camera is, so the
    // whole map does not flash at once, and each strike is in its own part of the sky.
    float2 place = floor(G[11].xz / 64.0);
    float seed = Hash2(place);
    float drive = Tempo(clock) * 1.34;
    float beat = floor(drive + seed);
    float age = frac(drive + seed);
    float pick = step(0.72, Hash1(beat + 4.2));
    float swell = sin(PI * saturate(age / 0.45));
    swell *= swell;
    flash = pick * swell * LIGHTNING * (0.40 + (0.60 * smoothstep(0.30, 0.90, clock)));
    float bearing = Hash1(beat + 8.3) * TAU;
    float3 strike = normalize(float3(cos(bearing), 0.45, sin(bearing)));
    float glow = pow(saturate(dot(n, strike)), 3.0);
    cloud += float3(0.55, 0.62, 0.90) * flash * (0.08 + (0.45 * glow)) * (0.30 + thick);
    sky += float3(0.30, 0.36, 0.55) * flash * 0.10 * glow * (1.0 - thick);
#endif
    sky = lerp(sky, cloud, thick * 0.96);

    // A thin, higher veil over the rest, catching a little of the moon.
    float veil = smoothstep(0.58, 0.88, Billow((plane * 2.4) + 40.0 - drift, t * 0.7)) * 0.30 * CLOUDS;
    sky = lerp(sky, float3(0.05, 0.06, 0.08) + (moonlight * 0.20 * exp(-angle / 0.30)), veil);

    // Below the horizon, dark ground under a low mist.
    sky = lerp(sky, float3(0.006, 0.007, 0.010), Fill(e, pixel));
    float mist = exp(-max(e + 0.01, 0.0) / 0.05) * 0.40;
    sky = lerp(sky, float3(0.050, 0.060, 0.080) + (moonlight * 0.10 * exp(-angle / 0.5)), saturate(mist));
    return sky * LEVEL;
