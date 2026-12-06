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
    float3 p = n * 2.2;
    float3 warp = float3(Noise3((p * 1.2) + 5.0), Noise3((p * 1.2) + 11.0), Noise3((p * 1.2) + 17.0));
    p += (warp - 0.5) * 1.4;
    float gas = Fbm3(p, t);
    float cloud = Fbm3((p * 1.7) + 11.0, t * 0.8);
    float dust = smoothstep(0.45, 0.72, Fbm3((p * 2.2) + 3.0, t * 0.6));
    float hot = smoothstep(0.58, 0.85, gas);
    float3 sky = float3(0.006, 0.005, 0.014);
    sky += float3(0.95, 0.22, 0.45) * smoothstep(0.35, 0.80, gas) * 0.55 * NEBULA;
    sky += float3(0.25, 0.35, 0.95) * smoothstep(0.40, 0.85, cloud) * 0.50 * NEBULA;
    sky += float3(0.15, 0.85, 0.80) * smoothstep(0.50, 0.85, cloud * gas * 1.8) * 0.55 * NEBULA;
    sky += float3(1.0, 0.70, 0.25) * hot * hot * 0.45 * NEBULA;
    sky *= 1.0 - (0.85 * dust);
#if !ENV
    // The glow lights the stars inside it, so there are more of them where the gas is.
    float crowd = 0.04 + (0.10 * gas);
    sky += StarField(n, 120.0, crowd, 0.25, sway) * STARS;
    sky += StarField(n, 300.0, crowd * 1.5, 0.30, sway) * 0.5 * STARS;
    // A few bright stars with spikes.
    for (int star = 0; star < 3; star++)
    {
        float3 at = Place((star * 2.1) + 0.5, 0.25 + (0.35 * star), 2.3);
        float3 axis_x;
        float3 axis_y;
        float2 m = Across(n, at, axis_x, axis_y);
        float lit = step(0.0, dot(n, at)) * (0.8 + (0.2 * sin(sway + star)));
        sky += lerp(float3(0.7, 0.85, 1.0), float3(1.0, 0.85, 0.65), 0.5 * star) * Spiked(m, 0.012) * lit * STARS;
    }
#endif
    sky = 1.0 - exp(-sky * 2.0);
    return sky * LEVEL;
