// Winter Dusk: a cold clear evening. The sky goes from deep blue overhead through pale ice-blue
// to peach and rose where a low, pale sun sinks behind snowy mountains and a line of pines, with
// thin streaks of cirrus and diamond dust glinting in the cold air.
// The sky clock swells and shrinks and the shader cannot tell which way it runs, so nothing here
// travels in one direction: clouds sway and boil, sparks flicker, glows breathe. That looks right
// whichever way the clock goes.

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

// A pine of height `h` standing at the origin of `p`: tiers of boughs, widest at the foot of each.
float Pine(float2 p, float h)
{
    float y = p.y / h;
    float tier = frac(y * 4.0);
    float w = (1.0 - y) * 0.32 * h * (0.55 + (0.45 * (1.0 - tier)));
    float d = abs(p.x) - w;
    return max(d, max(-p.y, p.y - h));
}

// Where the low winter sun sits: in the game's own direction round the horizon, just above it.
float3 WinterSun()
{
    float3 lamp = -G[16].xyz;
    float bearing = (dot(lamp.xz, lamp.xz) > 1e-6) ? atan2(lamp.z, lamp.x) : 2.3;
    float rise = 0.13;
    return float3(cos(bearing) * cos(rise), sin(rise), sin(bearing) * cos(rise));
}
