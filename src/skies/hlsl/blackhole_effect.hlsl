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
    float3 hole = Place(PI, 0.30, 2.3);
    float3 axis_x;
    float3 axis_y;
    float2 m = Across(n, hole, axis_x, axis_y);
    float front = step(0.0, dot(n, hole));
    float r = length(m);
    float shadow = 0.070 * SIZE;     // radius of the black disc
    float bend = 1.8 * shadow;       // where the light bends round into a ring

    // The stars behind, seen through the bend: each point of sky is read from where its light
    // really came from, which is pushed out from the hole and flipped inside the ring.
    float2 source = m * (1.0 - ((bend * bend) / max(r * r, 1e-6)));
    float3 seen = lerp(n, normalize(hole + (axis_x * source.x) + (axis_y * source.y)), front * (1.0 - smoothstep(0.55, 0.80, r)));
    float3 sky = float3(0.004, 0.004, 0.010);
    sky += float3(0.12, 0.05, 0.18) * pow(Fbm3(seen * 2.5, t * 0.5), 3.0) * 0.6;
#if !ENV
    sky += StarField(seen, 110.0, 0.06, 0.25, sway);
    sky += StarField(seen, 260.0, 0.10, 0.30, sway) * 0.5;
#endif
    // Light piles up where it is bent: a glow just outside the ring.
    sky += float3(1.0, 0.55, 0.25) * 0.10 * exp(-abs(r - bend) / (0.5 * shadow)) * front;

    // The gas: a thin disc seen almost edge on, hot and white near the hole and orange far from it.
    float tilt = 0.14;
    float rho = sqrt((m.x * m.x) + ((m.y / tilt) * (m.y / tilt)));
    float swirl = atan2(m.y / tilt, m.x);
    float knots = 0.45 + (1.10 * Noise2(float2((swirl * 5.0) + (3.0 * t), (rho / shadow) * 3.5 - (2.0 * t))));
    float beam = 1.0 - (0.85 * clamp(m.x / (3.0 * shadow), -1.0, 1.0));   // the near side is brighter
    float inner = 1.5 * shadow;
    float band = smoothstep(inner, inner + (0.4 * shadow), rho) * (1.0 - smoothstep(4.5 * shadow, 6.0 * shadow, rho)) * exp(-(rho - inner) / (2.2 * shadow));
    float seen_band = (r > shadow) ? 1.0 : step(m.y, 0.0);   // the far half hides behind the hole
    float3 hot = lerp(float3(1.0, 0.95, 0.80), float3(1.0, 0.42, 0.10), saturate((rho - inner) / (3.0 * shadow)));
    float light = band * knots * beam * seen_band * DISK * 3.0;
    // The far side of the disc, lifted over the top and under the bottom of the hole.
    float arc_swirl = atan2(m.y, m.x);
    float arc_knots = 0.65 + (0.70 * Noise2(float2((arc_swirl * 4.0) - (3.0 * t), 7.0 + (2.0 * t))));
    float arc = exp(-pow((r - (1.22 * shadow)) / (0.22 * shadow), 2.0)) * (0.30 + (0.70 * abs(m.y) / max(r, 1e-6)));
    float3 arc_color = lerp(float3(1.0, 0.90, 0.70), float3(1.0, 0.50, 0.15), 0.4);
    sky = lerp(sky, float3(0.0, 0.0, 0.0), Fill(r - shadow, pixel) * front);
    sky += (hot * light * front) + (arc_color * arc * arc_knots * beam * DISK * 1.6 * front);
    // The thin ring of light the hole traps.
    sky += float3(1.0, 0.97, 0.90) * exp(-pow((r - (1.06 * shadow)) / (0.035 * shadow), 2.0)) * 0.9 * front;
    sky = 1.0 - exp(-sky * 1.3);
    return sky * LEVEL;
