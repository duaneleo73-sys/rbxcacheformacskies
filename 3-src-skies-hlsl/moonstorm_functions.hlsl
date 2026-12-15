// Moonlit Storm: a grim night. Towering cumulus clouds bank up from the horizon, big soft billows
// shaded dark in their hollows and silvered on the edges that face a large, bright moon, which
// glows through a gap between them. Overhead the sky is a deep navy with faint streaks of high
// cloud, and now and then sheet lightning flickers inside the clouds.
// The sky clock swells and shrinks and the shader cannot tell which way it runs, so the cloud does
// not travel: it sways a little and boils, which looks right whichever way the clock goes.

static const float TAU = 6.2831853;
static const float PI = 3.14159265;

float Hash1(float x) { return frac(sin(x * 127.1) * 43758.5453); }
float Hash2(float2 p) { return frac(sin(dot(p, float2(127.1, 311.7))) * 43758.5453); }
float Hash3(float3 p) { return frac(sin(dot(p, float3(127.1, 311.7, 74.7))) * 43758.5453); }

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

// The pace lightning keeps off the sky clock: steadier than the clock itself, which sits
// still for seconds at the top of a swell and again near zero.
float Tempo(float clock)
{
    float c = min(saturate(clock), 0.999);
    return (0.65 * asin(c)) + (0.175 * log((1.0 + c) / (1.0 - c))) + (0.2 * log(max(c, 0.0001)));
}

// How much of a shape covers a point, from its distance `d` (negative inside), a pixel `px` wide.
float Fill(float d, float px)
{
    return saturate(0.5 - (d / px));
}

// A frame in the tangent plane at `centre`: x across to the right, y up.
float2 Across(float3 n, float3 centre, out float3 axis_x, out float3 axis_y)
{
    axis_x = normalize(float3(-centre.z, 0.0, centre.x));
    axis_y = cross(axis_x, centre);
    return float2(dot(n, axis_x), dot(n, axis_y));
}

// Where the moon hangs: well up the sky, opposite the game's own sun, or to the north-east if there is none.
float3 MoonDirection()
{
    float3 lamp = -G[16].xyz;
    float bearing = (dot(lamp.xz, lamp.xz) > 1e-6) ? (atan2(lamp.z, lamp.x) + PI) : 2.3;
    float rise = 0.41;
    return float3(cos(bearing) * cos(rise), sin(rise), sin(bearing) * cos(rise));
}

// How much cloud there is in a direction, 0 to 1 and about 0.5 at the edge of a cloud. Big round
// lumps, a little taller than they are wide, with a finer layer of noise on top so that the edges
// bulge; the sky is thick with them low down and thins out as it climbs.
float Cloud(float3 n, float t)
{
    float e = asin(clamp(n.y, -1.0, 1.0));
    float3 q = n * float3(1.7, 2.3, 1.7);
    float3 bend = float3(Noise3((q * 0.9) + 3.0), Noise3((q * 0.9) + 11.0), Noise3((q * 0.9) + 19.0));
    q += (bend - 0.5) * 0.35;
    float mass = Fbm3(q, t);
    float fine = ((Noise3((q * 5.5) + 9.0) - 0.5) * 0.10) + ((Noise3((q * 11.0) + 3.0) - 0.5) * 0.04);
    float low = saturate(1.0 - ((e - 0.02) / 1.00));
    return (mass * 0.70) + fine + (low * 0.42);
}
