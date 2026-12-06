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
    float3 centre = Place(0.0, 0.38, 2.3);
    float3 axis_x;
    float3 axis_y;
    float radius = 0.30 * SIZE;
    float2 m = Across(n, centre, axis_x, axis_y) / radius;
    float front = step(0.0, dot(n, centre));
    // Tilt the planet's axis on the screen, and look at it from a little above the ring plane.
    float lean = -0.35;
    float2 pr = float2((cos(lean) * m.x) + (sin(lean) * m.y), (-sin(lean) * m.x) + (cos(lean) * m.y));
    float view = 0.30;
    float s = sin(view);
    float c = cos(view);
    float3 light = normalize(float3(-0.65, 0.35, 0.55));

    float3 sky = float3(0.004, 0.005, 0.012);
    sky += float3(0.10, 0.05, 0.16) * pow(Fbm3(n * 2.0, t * 0.4), 3.0) * 0.4;
#if !ENV
    sky += StarField(n, 110.0, 0.07, 0.25, sway);
    sky += StarField(n, 260.0, 0.12, 0.30, sway) * 0.5;
#endif

    // The ring: a flat disc in the planet's equator. A point on screen is a point of the plane
    // at (u across, v toward us), and it is in front of the planet when v is positive.
    float u = pr.x;
    float v = -pr.y / s;
    float rho = sqrt((u * u) + (v * v));
    float grain = 0.55 + (0.45 * sin(rho * 38.0)) * (0.6 + (0.4 * sin(rho * 9.0)));
    float gap = 1.0 - (0.95 * (1.0 - smoothstep(0.0, 0.035, abs(rho - 2.05))));
    float span = smoothstep(1.28, 1.32, rho) * (1.0 - smoothstep(2.43, 2.47, rho));
    float density = span * gap * (0.40 + (0.50 * grain));
    float3 ring_color = lerp(float3(0.62, 0.52, 0.40), float3(0.92, 0.82, 0.66), grain);
    // The planet's shadow lies across the part of the ring that is behind it, from the sun.
    float2 toward = float2(light.x, (-s * light.y) + (c * light.z));
    float along = ((u * toward.x) + (v * toward.y)) / max(length(toward), 1e-4);
    float aside = abs((u * toward.y) - (v * toward.x)) / max(length(toward), 1e-4);
    float shaded = (1.0 - (step(along, 0.0) * (1.0 - smoothstep(0.92, 1.05, aside)))) * 0.85 + 0.15;
    float ring_alpha = density * front * 0.95;
    float behind = step(0.0, pr.y);   // the far half of the ring, which the planet hides
    sky = lerp(sky, ring_color * shaded, ring_alpha * behind);

    // The planet: bands of cloud, lit from one side, with a thin bright edge of atmosphere.
    float rr = dot(pr, pr);
    float depth = sqrt(saturate(1.0 - rr));
    float3 N = float3(pr.x, pr.y, depth);
    float lat = (N.y * c) + (N.z * s);
    float lon = atan2(N.x, (N.z * c) - (N.y * s));
    float3 surface = Bands(lat, lon, t);
    float2 storm = float2(lon - 0.5, (lat + 0.35) * 2.2);
    surface = lerp(surface, float3(0.72, 0.30, 0.18), (1.0 - smoothstep(0.0, 0.35, length(storm))) * 0.7);
    float lit = smoothstep(-0.05, 0.50, dot(N, light));
    float3 planet = (surface * ((0.05 + (0.95 * lit)) * 1.05)) + (float3(0.45, 0.60, 0.95) * pow(1.0 - depth, 4.0) * (0.05 + (0.35 * lit)));
    float disc = Fill(sqrt(rr) - 1.0, pixel / radius) * front;
    sky = lerp(sky, planet, disc);
    sky += float3(0.50, 0.55, 0.80) * exp(-max(sqrt(rr) - 1.0, 0.0) / 0.03) * 0.10 * front * step(1.0, sqrt(rr));
    // The near half of the ring, across the face of the planet.
    sky = lerp(sky, ring_color * shaded, ring_alpha * (1.0 - behind));

    // Two small moons.
    for (int moon = 0; moon < 2; moon++)
    {
        float2 at = (moon == 0) ? float2(1.9, 1.15) : float2(-2.3, -0.55);
        float size = (moon == 0) ? 0.075 : 0.05;
        float2 q = (m - at) / size;
        float rq = length(q);
        float3 Nq = float3(q, sqrt(saturate(1.0 - dot(q, q))));
        float shade = (0.06 + (0.94 * saturate(dot(Nq, light)))) * (0.8 + (0.2 * Noise2(q * 4.0 + moon)));
        sky = lerp(sky, float3(0.72, 0.70, 0.66) * shade, Fill(rq - 1.0, pixel / (radius * size)) * front);
    }
    sky = 1.0 - exp(-sky * 1.2);
    return sky * LEVEL;
