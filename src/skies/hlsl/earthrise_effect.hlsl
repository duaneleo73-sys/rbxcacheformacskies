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
    float3 centre = Place(0.0, 0.18, 2.3);
    float3 axis_x;
    float3 axis_y;
    float radius = 0.50 * SIZE;
    float2 m = Across(n, centre, axis_x, axis_y) / radius;
    float front = step(0.0, dot(n, centre));
    float3 sun = normalize(float3(-0.80, 0.55, -0.25));
    float3 sky = float3(0.003, 0.004, 0.010);
#if !ENV
    sky += StarField(n, 110.0, 0.07, 0.25, sway);
    sky += StarField(n, 260.0, 0.12, 0.30, sway) * 0.5;
#endif

    // The globe, turned a little by the clock so the clouds and land slowly change.
    float rr = dot(m, m);
    float depth = sqrt(saturate(1.0 - rr));
    float3 N = float3(m, depth);
    float turn = 0.6 + (0.10 * sin(sway * 0.5));
    float3 W = float3((cos(turn) * N.x) + (sin(turn) * N.z), N.y, (-sin(turn) * N.x) + (cos(turn) * N.z));
    float land = smoothstep(0.50, 0.56, Fbm3((W * 2.2) + 3.0, 0.0));
    float dry = smoothstep(0.45, 0.65, Noise3((W * 4.0) + 9.0));
    float3 ground = lerp(float3(0.10, 0.30, 0.10), float3(0.50, 0.40, 0.22), dry);
    float ice = smoothstep(0.82, 0.90, abs(W.y));
    float3 sea = lerp(float3(0.02, 0.09, 0.32), float3(0.05, 0.22, 0.52), saturate(dot(N, sun)));
    float3 surface = lerp(sea, ground, land);
    float cloud = smoothstep(0.52, 0.76, Fbm3((W * 3.0) + float3(0.0, 0.0, 5.0), t));
    surface = lerp(surface, float3(0.95, 0.97, 1.0), saturate(cloud + (ice * 0.9)));
    float lit = smoothstep(-0.10, 0.35, dot(N, sun));
    float3 planet = surface * (0.04 + (0.96 * lit));
    // The lights of cities on the dark side, on the land and not under cloud.
    float cities = smoothstep(0.70, 0.78, Noise3(W * 38.0)) * land * (1.0 - cloud) * (1.0 - lit);
    planet += float3(1.0, 0.75, 0.35) * cities * 0.9;
    // The edge of the atmosphere, brightest where the sun shines along it.
    float limb = pow(1.0 - depth, 2.6);
    planet += float3(0.35, 0.60, 1.0) * limb * (0.12 + (1.1 * saturate(dot(N, sun) + 0.3)));
    float disc = Fill(sqrt(rr) - 1.0, pixel / radius) * front;
    sky = lerp(sky, planet, disc);
    float out_of = max(sqrt(rr) - 1.0, 0.0);
    float toward_sun = saturate((dot(normalize(float3(m, 0.0) + 1e-5), float3(sun.xy, 0.0) / max(length(sun.xy), 1e-4)) * 0.5) + 0.5);
    sky += float3(0.30, 0.55, 1.0) * exp(-out_of / 0.05) * (0.10 + (0.60 * toward_sun)) * front * step(1.0, sqrt(rr));

    // The sun, just past the rim: a blaze of light and a long streak across the sky.
    float3 sun_dir = normalize(centre + (axis_x * sun.x * (radius * 1.12)) + (axis_y * sun.y * (radius * 1.12)));
    float angle = acos(clamp(dot(n, sun_dir), -1.0, 1.0));
    float3 sx;
    float3 sy;
    float2 sm = Across(n, sun_dir, sx, sy);
    float flare = (exp(-abs(sm.y) / 0.006) * exp(-abs(sm.x) / 0.16)) * 0.55;
    float3 blaze = (float3(1.0, 0.95, 0.85) * (exp(-angle / 0.014) * 3.5)) + (float3(1.0, 0.80, 0.55) * (exp(-angle / 0.12) * 0.55)) + (float3(1.0, 0.85, 0.65) * flare);
    sky += blaze * (0.9 + (0.1 * sin(sway * 2.0))) * (1.0 - (0.85 * disc));
    sky = 1.0 - exp(-sky * 1.3);
    return sky * LEVEL;
