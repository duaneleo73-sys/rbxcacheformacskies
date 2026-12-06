// Crimson Sky: a red sky at night. A huge red sun sinks into the horizon under a heavy deck of
// dark crimson cloud whose edges burn orange where the sun catches them, with rays of light fanning
// out across the sky, the whole of it glowing red from the horizon to the zenith.
// The sky clock swells and shrinks and the shader cannot tell which way it runs, so the cloud does
// not travel: it sways and boils, and the rays shimmer, which looks right whichever way the clock goes.

static const float TAU = 6.2831853;
static const float PI = 3.14159265;

float Hash1(float x) { return frac(sin(x * 127.1) * 43758.5453); }
float Hash2(float2 p) { return frac(sin(dot(p, float2(127.1, 311.7))) * 43758.5453); }
float Hash3(float3 p) { return frac(sin(dot(p, float3(127.1, 311.7, 74.7))) * 43758.5453); }

float Noise2(float2 p)
{
    float2 cell = floor(p);
    float2 f = frac(p);
    f = f * f * (3.0 - (2.0 * f));
    return lerp(lerp(Hash2(cell), Hash2(cell + float2(1.0, 0.0)), f.x),
                lerp(Hash2(cell + float2(0.0, 1.0)), Hash2(cell + float2(1.0, 1.0)), f.x), f.y);
}

// Smooth noise through space, so that it has no seam anywhere on the sky.
float Noise3(float3 p)
{
    float3 cell = floor(p);
    float3 f = frac(p);
    f = f * f * (3.0 - (2.0 * f));
    float a = lerp(lerp(Hash3(cell), Hash3(cell + float3(1.0, 0.0, 0.0)), f.x),
                   lerp(Hash3(cell + float3(0.0, 1.0, 0.0)), Hash3(cell + float3(1.0, 1.0, 0.0)), f.x), f.y);
    float b = lerp(lerp(Hash3(cell + float3(0.0, 0.0, 1.0)), Hash3(cell + float3(1.0, 0.0, 1.0)), f.x),
                   lerp(Hash3(cell + float3(0.0, 1.0, 1.0)), Hash3(cell + float3(1.0, 1.0, 1.0)), f.x), f.y);
    return lerp(a, b, f.z);
}

// Four layers of that, 0 to 1 and mostly between 0.25 and 0.75; each layer drifts at its own pace
// as `t` (the eased sky clock) moves, so the shapes slowly boil instead of sliding.
float Fbm3(float3 p, float t)
{
    float sum = 0.0;
    float weight = 0.5;
    for (int octave = 0; octave < 4; octave++)
    {
        sum += weight * Noise3(p + float3(0.0, 0.0, t * (0.2 + (0.25 * octave))));
        p = (p * 2.03) + 7.3;
        weight *= 0.5;
    }
    return sum / 0.9375;
}

// The sky clock eased to a stop at both ends, so nothing driven by it jerks where it turns.
float Ease(float clock)
{
    float c = saturate(clock);
    return c * c * (3.0 - (2.0 * c));
}

// How much of a shape covers a point, from its distance `d` (negative inside), a pixel `px` wide.
float Fill(float d, float px)
{
    return saturate(0.5 - (d / px));
}

// Stars: the sky is cut into cells and `density` of them hold one, white-blue or gold, each
// twinkling at its own rate. `scale` is how many cells there are across a radian and `size` how
// big a star is, in cells.
float3 StarField(float3 n, float scale, float density, float size, float sway)
{
    float3 grid = n * scale;
    float3 box = floor(grid);
    float3 spot = box + 0.5 + ((float3(Hash3(box), Hash3(box + 7.1), Hash3(box + 13.7)) - 0.5) * 0.6);
    float held = step(1.0 - density, Hash3(box + 21.3));
    float disc = 1.0 - smoothstep(0.0, size, length(grid - spot));
    float twinkle = 0.75 + (0.25 * sin((sway * (2.0 + (3.0 * Hash3(box + 5.5)))) + (Hash3(box + 9.9) * TAU)));
    float3 tint = lerp(float3(0.65, 0.78, 1.0), float3(1.0, 0.85, 0.62), Hash3(box + 3.7));
    float bright = Hash3(box + 17.1);
    return tint * (held * disc * twinkle * (0.4 + (1.6 * bright * bright)));
}

// A frame in the tangent plane at `centre`: x across, y up, for the whole sky near a point.
float2 Across(float3 n, float3 centre, out float3 axis_x, out float3 axis_y)
{
    axis_x = normalize(float3(-centre.z, 0.0, centre.x));
    axis_y = cross(axis_x, centre);   // up, with x across to the right
    return float2(dot(n, axis_x), dot(n, axis_y));
}

// Where something hangs in the sky: round the horizon in the direction of the game's own sun
// (or `fallback` radians if there is none), `turn` radians further round, at elevation `rise`.
float3 Place(float turn, float rise, float fallback)
{
    float3 lamp = -G[16].xyz;
    float bearing = ((dot(lamp.xz, lamp.xz) > 1e-6) ? atan2(lamp.z, lamp.x) : fallback) + turn;
    return float3(cos(bearing) * cos(rise), sin(rise), sin(bearing) * cos(rise));
}

// Billowing cloud, 0 to 1 and mostly between 0.25 and 0.75. The ground it is read on is bent by
// a slowly changing warp and each layer of detail drifts at its own pace, so as `t` (the eased
// sky clock) moves the cloud boils and rolls instead of sliding.
float Billow(float2 p, float t)
{
    float2 warp = float2(Noise2((p * 0.6) + float2(t * 1.3, 4.1)), Noise2((p * 0.6) + float2(17.3, 9.2 - (t * 1.1))));
    p += (warp - 0.5) * 1.1;
    float sum = 0.0;
    float weight = 0.5;
    for (int octave = 0; octave < 5; octave++)
    {
        sum += weight * Noise2(p + float2(0.0, t * (0.15 + (0.20 * octave))));
        p = (p * 2.07) + 11.3;
        weight *= 0.5;
    }
    return sum / 0.96875;
}
