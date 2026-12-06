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
    float3 sun = Place(0.0, 0.15, 2.3);
    float3 axis_x;
    float3 axis_y;
    float2 m = Across(n, sun, axis_x, axis_y);
    float front = step(0.0, dot(n, sun));
    float angle = acos(clamp(dot(n, sun), -1.0, 1.0));
    float away = max(angle - (0.075 * SIZE), 0.0);

    // Red from the horizon to the zenith: scarlet low down, wine-dark overhead.
    float3 sky = lerp(float3(0.95, 0.16, 0.07), float3(0.55, 0.05, 0.10), smoothstep(0.0, 0.25, up));
    sky = lerp(sky, float3(0.20, 0.01, 0.07), smoothstep(0.15, 0.65, up));
    sky = lerp(sky, float3(0.05, 0.0, 0.03), smoothstep(0.55, 1.0, up));
    sky += float3(1.0, 0.35, 0.08) * ((0.70 * exp(-away / 0.08)) + (0.35 * exp(-angle / 0.45)));
#if !ENV
    // A few stars at the top of the sky where it is darkest.
    sky += StarField(n, 120.0, 0.05, 0.25, sway) * smoothstep(0.35, 0.85, up) * 0.6;
#endif

    // The sun: a great disc, white-hot at the heart and deep red-orange at the edge.
    float disc = Fill(angle - (0.075 * SIZE), pixel) * front;
    float heart = saturate(1.0 - (angle / (0.075 * SIZE)));
    sky = lerp(sky, lerp(float3(1.8, 0.55, 0.14), float3(3.2, 2.5, 1.6), heart * heart), disc);

    // Rays of light fanning out from the sun, shimmering a little.
    float fan = atan2(m.y, m.x);
    float rays = pow(Noise2(float2((fan * 9.0) + (sway * 0.25), 3.0)), 2.0) * pow(Noise2(float2((fan * 23.0) - (sway * 0.4), 8.0)), 1.5);
    float shaft = rays * exp(-angle / 0.80) * smoothstep(0.05, 0.20, angle) * front * RAYS;

    // Two decks of cloud. The low one is heavy and dark with its edges burning where the sun
    // catches them; a higher veil of red wisps lies over it.
    float2 plane = n.xz / (abs(n.y) + 0.30);
    float2 drift = float2(0.12 * sin(sway * 0.5), 0.08 * cos(sway * 0.35));
    float2 deck = (plane * 1.10) + drift;
    float body = Billow(deck, t);
    float2 toward = normalize(sun.xz + 1e-5);
    float lit = saturate(((body - Billow(deck + (toward * 0.10), t)) * 6.0) + 0.40);
    float low = 0.42 - (0.14 * (CLOUDS - 1.0));
    float thick = smoothstep(low, low + 0.22, body) * (1.0 - (0.85 * exp(-angle / 0.10)));
    float rim = thick * (1.0 - smoothstep(low + 0.10, low + 0.42, body));
    float closeness = exp(-angle / 0.60);
    float3 cloud = lerp(float3(0.10, 0.0, 0.03), float3(1.0, 0.38, 0.10), saturate(lit * (0.25 + (0.75 * closeness))));
    cloud += float3(1.0, 0.55, 0.15) * rim * exp(-angle / 0.25) * 1.0;
    sky += float3(1.0, 0.30, 0.08) * shaft * 0.5 * (1.0 - (0.6 * thick));
    sky = lerp(sky, cloud, thick * 0.92);
    float veil = smoothstep(0.55, 0.85, Billow((plane * 2.2) + 40.0 - drift, t * 0.7)) * 0.35 * CLOUDS;
    sky = lerp(sky, float3(0.70, 0.10, 0.12) + (float3(0.35, 0.20, 0.05) * exp(-angle / 0.40)), veil);

    // Dark red ground below the horizon.
    sky = lerp(sky, float3(0.10, 0.01, 0.02), Fill(e, pixel));
    sky = 1.0 - exp(-sky * 1.3);
    return sky * LEVEL;
