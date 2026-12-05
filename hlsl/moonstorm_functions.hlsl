// Moonlit Storm: a night sky of heavy, dark cloud with the moon glowing through the gaps, the
// clouds silvered along the edges that face it and lit from inside by sheet lightning now and
// then. The sky clock swells and shrinks and the shader cannot tell which way it runs, so the
// cloud does not travel: it sways a little and boils, which looks right whichever way the
// clock goes.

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

// Where the moon hangs: fairly low, opposite the game's own sun, or to the north-east if there is none.
float3 MoonDirection()
{
    float3 lamp = -G[16].xyz;
    float bearing = (dot(lamp.xz, lamp.xz) > 1e-6) ? (atan2(lamp.z, lamp.x) + PI) : 2.3;
    float rise = 0.34;
    return float3(cos(bearing) * cos(rise), sin(rise), sin(bearing) * cos(rise));
}
