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
    float3 star = Place(PI, 0.35, 2.3);
    float3 axis_x;
    float3 axis_y;
    float2 m = Across(n, star, axis_x, axis_y);
    float front = step(0.0, dot(n, star));
    float r = length(m);
    float3 sky = float3(0.004, 0.004, 0.010);
    // The wreckage of the star that blew up: thin, bright filaments, cyan and magenta, around it.
    float3 q = n * 3.0;
    float web = Fbm3(q, t);
    float thread = pow(1.0 - abs((2.0 * web) - 1.0), 5.0);
    float thread2 = pow(1.0 - abs((2.0 * Fbm3((q * 1.8) + 5.0, t * 0.7)) - 1.0), 6.0);
    float reach = exp(-r / 0.55) * front;
    sky += float3(0.15, 0.75, 0.95) * thread * reach * 0.55 * REMNANT;
    sky += float3(0.90, 0.25, 0.65) * thread2 * reach * 0.45 * REMNANT;
    sky += float3(0.10, 0.20, 0.50) * pow(web, 3.0) * reach * 0.3 * REMNANT;
#if !ENV
    sky += StarField(n, 110.0, 0.06, 0.25, sway);
    sky += StarField(n, 260.0, 0.10, 0.30, sway) * 0.5;
#endif
    // Shells of light spreading out from it.
    float shell = exp(-pow((r - (0.12 + (0.50 * t))) / 0.010, 2.0)) + (0.6 * exp(-pow((r - (0.06 + (0.30 * t))) / 0.008, 2.0)));
    sky += float3(0.40, 0.75, 1.0) * shell * 0.22 * front;
    // The beams: two opposite, swinging across the sky as the star turns. Each is a thin cone.
    float angle = 0.6 + (0.9 * sin(sway * 0.5));
    float2 dir = float2(cos(angle), sin(angle));
    float along = dot(m, dir);
    float aside = (m.x * dir.y) - (m.y * dir.x);
    float spread = 0.008 + (0.075 * abs(along));
    float beam = exp(-pow(aside / spread, 2.0)) * exp(-abs(along) / 0.9) * smoothstep(0.005, 0.05, abs(along));
    sky += float3(0.55, 0.85, 1.0) * beam * BEAMS * front * 1.6;
    // The star itself.
    float pulse = 0.85 + (0.15 * sin(sway * 6.0));
    sky += (float3(0.85, 0.93, 1.0) * exp(-r / 0.010) * 2.4 * pulse * front) + (float3(0.45, 0.65, 1.0) * exp(-r / 0.07) * 0.9 * front);
    sky = 1.0 - exp(-sky * 1.3);
    return sky * LEVEL;
