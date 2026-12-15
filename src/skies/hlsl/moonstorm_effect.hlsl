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
    float3 axis_x;
    float3 axis_y;
    float2 m = Across(n, moon, axis_x, axis_y);
    float front = step(0.0, dot(n, moon));
    float angle = acos(clamp(dot(n, moon), -1.0, 1.0));
    float radius = 0.084 * SIZE;
    float away = max(angle - radius, 0.0);
    float3 moonlight = float3(0.75, 0.80, 0.90);

    // The night behind the cloud: navy, a little paler low down, with faint streaks of high cloud.
    float3 sky = lerp(float3(0.085, 0.100, 0.130), float3(0.030, 0.040, 0.068), smoothstep(0.0, 0.9, up));
    if (up > 0.08)
    {
        float wisp = smoothstep(0.52, 0.80, Fbm3((n * float3(1.3, 7.0, 1.3)) + 20.0, t * 0.5)) * smoothstep(0.10, 0.55, up);
        sky = lerp(sky, float3(0.16, 0.19, 0.25), wisp * 0.30);
    }
#if !ENV
    // A few faint stars for the gaps, dimmed near the moon.
    float3 grid = n * 150.0;
    float3 box = floor(grid);
    float3 spot = box + 0.5 + ((float3(Hash3(box), Hash3(box + 7.1), Hash3(box + 13.7)) - 0.5) * 0.5);
    float star = step(0.985, Hash3(box + 21.3)) * (1.0 - smoothstep(0.0, 0.15, length(grid - spot)));
    sky += star * 0.40 * smoothstep(0.08, 0.40, up) * saturate(angle / 0.7);
#endif

    // The moon: a bright disc with faint seas and a halo of light round it.
    sky += moonlight * ((0.55 * exp(-away / 0.045)) + (0.16 * exp(-away / 0.20)) + (0.06 * exp(-angle / 0.70)));
    float2 disc_at = m / radius;
    float3 face_at = float3(disc_at, sqrt(saturate(1.0 - dot(disc_at, disc_at))));
    float seas = 0.0;
    if (angle < radius * 1.2)
    {
        seas = smoothstep(0.45, 0.62, Fbm3((face_at * 2.2) + 5.0, 0.0));
    }
    float3 disc = float3(1.0, 0.99, 0.93) * (1.0 - (0.16 * seas)) * (0.88 + (0.12 * face_at.z));
    sky = lerp(sky, disc * 1.12, Fill(angle - radius, pixel) * front);

    // The cloud. Where it thins toward the moon the edge is silvered, so look a step that way: if
    // the cloud is thinner there, this edge faces the light.
    float d0 = Cloud(n, t);
    float3 toward = moon - (n * dot(n, moon));
    float low = 0.47 - (0.10 * (CLOUDS - 1.0));
    float d1 = d0;
    float grain = 0.0;
    if (d0 > low - 0.05)
    {
        d1 = Cloud(normalize(n + (normalize(toward + 1e-5) * 0.08)), t);
        grain = Noise3((n * float3(28.0, 34.0, 28.0)) + 5.0) - 0.5;
    }
    // A gap around the moon, so that it shines out between the clouds.
    float gap = 0.15 + (0.85 * smoothstep(radius * 1.1, radius * 2.8, angle));
    float thick = smoothstep(low, low + 0.045, d0) * gap;
    float core = smoothstep(low, low + 0.35, d0);
    float lit = saturate(0.45 + ((d0 - d1) * 7.0) + (grain * 0.45));
    lit *= lerp(1.0, lit, 0.5);
    float closeness = exp(-angle / 0.55);
    float3 dark = float3(0.014, 0.017, 0.023);
    float3 silver = float3(0.66, 0.68, 0.72);
    float3 cloud = lerp(dark, silver, saturate((saturate(lit * (0.30 + (0.70 * closeness))) * (1.0 - (0.55 * core))) + (0.06 * (1.0 - core))));
    // The moon shows through the thin parts and lights the whole bank near it.
    cloud += moonlight * (1.0 - core) * exp(-angle / 0.14) * 0.6;
    cloud += moonlight * exp(-angle / 0.30) * 0.05;
    // A thin bright rim along the edge of the cloud that faces the moon.
    float rim = smoothstep(low, low + 0.012, d0) * (1.0 - smoothstep(low + 0.02, low + 0.10, d0));
    cloud += moonlight * rim * saturate(lit * 1.5) * (0.20 + (0.80 * closeness)) * 0.55;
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
    float flash = pick * swell * LIGHTNING * (0.40 + (0.60 * smoothstep(0.30, 0.90, clock)));
    float bearing = Hash1(beat + 8.3) * TAU;
    float3 strike = normalize(float3(cos(bearing), 0.30, sin(bearing)));
    float glow = pow(saturate(dot(n, strike)), 3.0);
    cloud += float3(0.55, 0.62, 0.90) * flash * (0.10 + (0.55 * glow)) * (0.30 + core);
    sky += float3(0.30, 0.36, 0.55) * flash * 0.10 * glow * (1.0 - thick);
#endif
    // Low down the cloud sinks into darkness.
    cloud *= 0.25 + (0.75 * smoothstep(-0.02, 0.20, e));
    sky = lerp(sky, cloud, thick * 0.97);

    // Black below the horizon.
    sky = lerp(sky, float3(0.004, 0.005, 0.007), Fill(e, pixel));
    return sky * LEVEL;
