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

    // Where things are: x is how far round from the volcano, in radians along the ground.
    float dphi = phi - VolcanoBearing();
    dphi -= TAU * round(dphi / TAU);
    float x = dphi * cos(clamp(e, -1.2, 1.2));
    float height = 0.17 * SIZE;     // the cone
    float rim = height * 0.97;      // the crater
    float2 vent = float2(x, e - rim);
    float away = length(vent);

    // The sky: brown smoke, glowing orange low down and dark overhead.
    float3 sky = lerp(float3(0.58, 0.26, 0.10), float3(0.30, 0.17, 0.11), smoothstep(0.0, 0.35, up));
    sky = lerp(sky, float3(0.12, 0.085, 0.07), smoothstep(0.25, 0.90, up));
    sky += float3(0.95, 0.38, 0.09) * 0.45 * exp(-away / 0.50);

    // A heavy deck of ash cloud, lit from underneath by the eruption.
    float2 plane = n.xz / (abs(n.y) + 0.30);
    float2 drift = float2(0.10 * sin(sway * 0.5), 0.07 * cos(sway * 0.35));
    float body = Billow((plane * 1.0) + drift, t);
    float thick = smoothstep(0.30, 0.62, body);
    float under = exp(-away / 0.55);
    float3 ash_cloud = lerp(float3(0.10, 0.075, 0.07), float3(0.78, 0.34, 0.11), saturate(under * (0.40 + (1.00 * (1.0 - body)))));
    sky = lerp(sky, ash_cloud, thick * 0.80);

    // The eruption plume: narrow at the vent, widening into a mushroom as it climbs, boiling
    // all the while, glowing orange where it is young and turning to brown-grey ash.
    float py = e - rim;
    float reach = 1.0 * ERUPTION;
    float climb = saturate(py / reach);
    float width = 0.050 + (0.40 * pow(climb, 0.60));
    float core = 1.0 - (abs(x) / width);
    float puff = Billow(float2(x * 6.0, py * 5.0) + float2(0.0, 3.0), t);
    float plume = saturate((core * 2.0) + ((puff - 0.45) * 1.4)) * smoothstep(0.0, 0.015, py) * (1.0 - smoothstep(0.80, 1.0, climb));
    float heat = exp(-max(py, 0.0) / (0.18 * ERUPTION));
    float3 ash = lerp(float3(0.30, 0.21, 0.16), float3(0.60, 0.38, 0.24), puff);
    float3 plume_color = lerp(ash, float3(1.0, 0.52, 0.14), saturate(heat * (0.7 + puff)));
    sky = lerp(sky, plume_color, plume * 0.95);

#if !ENV
    // Embers and flecks of ash all through the air, most of them near the plume. They flicker
    // on and off rather than travel.
    float3 grid = n * 70.0;
    float3 box = floor(grid);
    float3 centre = box + 0.5 + ((float3(Hash3(box), Hash3(box + 7.1), Hash3(box + 13.7)) - 0.5) * 0.6);
    float dot_size = 1.0 - smoothstep(0.0, 0.30, length(grid - centre));
    float near_column = exp(-abs(x) / 0.5);
    float flicker = 0.55 + (0.45 * sin((sway * (3.0 + (4.0 * Hash3(box + 5.5)))) + (Hash3(box + 9.9) * TAU)));
    float ember = step(0.965 - (0.040 * near_column * EMBERS), Hash3(box + 21.3));
    float fleck = step(0.975, Hash3(box + 33.7));
    float aloft = smoothstep(0.0, 0.03, e);
    sky *= 1.0 - (0.45 * fleck * dot_size * aloft);
    sky += float3(1.8, 0.80, 0.25) * ember * dot_size * flicker * aloft;
#endif

    // The cone, black against the glow, with rivers of lava running down it and a white-hot crater.
    float flank = max(abs(x) - 0.02, 0.0);
    float slope = height * pow(saturate(1.0 - (flank / 0.42)), 1.35);
    slope += 0.004 * (Noise2(float2(x * 45.0, 3.7)) - 0.5);
    float cone = Fill(e - slope, pixel);
    float hot = pow(saturate(e / rim), 2.2);
    float run = x / ((rim - e) + 0.03);   // the same along any line down from the crater
    float river = smoothstep(0.62, 0.90, Noise2(float2(run * 9.0, (e * 10.0) + 1.0)));
    float pulse = 0.75 + (0.25 * sin((sway * 2.0) + (x * 25.0)));
    float3 rock = float3(0.014, 0.008, 0.007);
    float3 cone_color = rock + (float3(1.0, 0.36, 0.07) * river * hot * pulse * 1.4);
    cone_color += float3(1.0, 0.60, 0.20) * exp(-length(vent * float2(1.0, 1.6)) / 0.022) * 1.2;
    sky = lerp(sky, cone_color, cone);
    return sky * LEVEL;
