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
    // The plane of the galaxy runs across the sky at a slant; its core is a point on it.
    float3 pole = normalize(float3(0.35, 0.80, -0.50));
    float3 core = normalize(Place(0.0, 0.55, 2.3) - (pole * dot(Place(0.0, 0.55, 2.3), pole)));
    float3 side = cross(pole, core);
    float b = asin(clamp(dot(n, pole), -1.0, 1.0));            // latitude in the galaxy
    float l = atan2(dot(n, side), dot(n, core));              // longitude, from the core
    float band = exp(-pow(b / 0.15, 2.0));
    float bulge = exp(-pow(l / 0.9, 2.0)) * exp(-pow(b / 0.30, 2.0));
    float mist = 0.35 + (1.30 * Fbm3(n * 6.0, t * 0.5));
    float dust = smoothstep(0.42, 0.70, Fbm3((n * 7.0) + float3(3.0, 1.0, 2.0), t * 0.4)) * exp(-pow((b - (0.02 * sin(l * 3.0))) / 0.07, 2.0));
    float glow = ((band * 0.7) + (bulge * 1.1)) * mist * (1.0 - (0.92 * dust)) * BAND;
    float3 sky = float3(0.003, 0.004, 0.009);
    sky += lerp(float3(0.55, 0.65, 1.0), float3(1.0, 0.76, 0.48), saturate(bulge * 1.6)) * glow * 0.65;
#if !ENV
    // Stars are thickest where the band is, and bright ones are scattered everywhere.
    float crowd = 0.05 + (0.28 * band * (1.0 - (0.7 * dust)));
    sky += StarField(n, 140.0, crowd, 0.25, sway) * STARS;
    sky += StarField(n, 320.0, crowd * 1.6, 0.30, sway) * 0.45 * STARS;
    sky += StarField(n, 60.0, 0.05, 0.20, sway) * 1.2 * STARS;
#endif
    // Airglow: a faint green band low in the sky that comes and goes.
    sky += float3(0.04, 0.16, 0.08) * exp(-max(e, 0.0) / 0.10) * (0.7 + (0.3 * sin(sway + (n.x * 6.0)))) * 0.6;
    sky = lerp(sky, float3(0.004, 0.005, 0.008), Fill(e, pixel));
    sky = 1.0 - exp(-sky * 1.5);
    return sky * LEVEL;
