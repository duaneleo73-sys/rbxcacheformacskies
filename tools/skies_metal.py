#!/usr/bin/env python3
"""Compile rbxcache's sky shaders for Roblox on macOS.

Roblox draws with Metal on a Mac, and the sky shaders in its shader pack are Metal libraries
(MTLB). Apple's compiler for them only comes with Xcode, so the skies are compiled here, when
a release is made, and shipped as one small zip per sky (see src/skies/macos.rs).

    rbxcache skies-dump build/hlsl
    python3 tools/skies_metal.py build/hlsl build/mtlb

`skies-dump` writes build/hlsl/<sky>/<hash>.<kind>.hlsl, the hash being the name the shader is
kept under in rbxcache's shader cache and the kind saying which of Roblox's shaders it stands in
for (adv_ps: the advanced sky's pixel shader, classic_ps and classic_vs: the classic sky's).
This turns each into build/mtlb/<sky>/<hash>.mtlb in three steps:

  1. DirectX Shader Compiler: HLSL to SPIR-V, with the stage inputs and outputs given the
     locations, and the buffers, texture and sampler the bindings, that Roblox's own Metal
     shaders have. Roblox made its shaders with SPIRV-Cross, so the entry point is `main0`.
  2. SPIRV-Cross: SPIR-V to Metal Shading Language.
  3. Apple's `metal` and `metallib` (Xcode): MSL to a Metal library.

Needs `dxc` (built with SPIR-V support), `spirv-cross` and Xcode's command line tools on the
PATH. Steps 1 and 2 need no Apple tools and step 3 needs nothing else, so the work can be split
across machines, as the release workflow does:

    python3 tools/skies_metal.py build/hlsl build/msl --msl-only    # anywhere
    python3 tools/skies_metal.py build/msl build/mtlb --from-msl    # on a Mac with Xcode

Roblox's Metal shaders were read for the interface below: every sky shader is `main0`, takes
its constants in buffer(0) (the engine's globals, `G`) and buffer(1) (the sky's own, `P`), the
sky texture in texture(0) and its sampler in sampler(0), and the vertex shader's attributes are
at 0 (position), 2 (colour) and 4 (uv). The advanced sky passes direction, uv and colour at
user(locn0..2); the classic sky uv, colour and direction.
"""
import argparse
import concurrent.futures
import os
import re
import shutil
import subprocess
import sys
import tempfile

# Where each stage input and output goes, by semantic, per kind of shader and struct.
LOCATIONS = {
    "adv_ps": [("SkyIn", {"TEXCOORD0": 0, "TEXCOORD1": 1, "TEXCOORD2": 2})],
    "classic_ps": [("SkyIn", {"TEXCOORD0": 0, "COLOR0": 1, "TEXCOORD1": 2})],
    "classic_vs": [
        ("VertexIn", {"POSITION": 0, "COLOR0": 2, "TEXCOORD0": 4}),
        ("VertexOut", {"TEXCOORD0": 0, "COLOR0": 1, "TEXCOORD1": 2}),
    ],
}

# What the Metal source must have for the pipeline Roblox builds to accept it.
EXPECTED = {
    # A shader may leave a buffer unused (a sky that draws nothing in the environment pass does
    # not read the engine's constants); the engine binds its buffers whether it does or not.
    "adv_ps": ["fragment main0_out main0(", "[[user(locn0)]]", "[[user(locn1)]]", "[[user(locn2)]]", "[[texture(0)]]", "[[sampler(0)]]"],
    "classic_ps": ["fragment main0_out main0(", "[[user(locn0)]]", "[[user(locn2)]]", "[[texture(0)]]", "[[sampler(0)]]"],
    "classic_vs": ["vertex main0_out main0(", "[[attribute(0)]]", "[[attribute(2)]]", "[[attribute(4)]]", "[[user(locn0)]]", "[[user(locn1)]]", "[[user(locn2)]]", "[[buffer(1)]]"],
}

MSL_VERSION = "20000"  # Metal 2.0: macOS 10.13 and later.


def with_locations(source, struct, mapping):
    found = re.search(r"struct\s+" + struct + r"\s*\{(.*?)\};", source, re.S)
    if not found:
        raise ValueError(f"no struct {struct}")
    lines = []
    for line in found.group(1).split("\n"):
        semantic = re.search(r":\s*([A-Za-z_0-9]+)\s*;", line)
        if semantic and semantic.group(1) in mapping:
            line = f"[[vk::location({mapping[semantic.group(1)]})]] " + line.lstrip()
        lines.append(line)
    return source[: found.start(1)] + "\n".join(lines) + source[found.end(1):]


def prepare(kind, source):
    for struct, mapping in LOCATIONS[kind]:
        source = with_locations(source, struct, mapping)
    # One Vulkan set; the bindings are told apart again for Metal below.
    for pattern, binding in [
        (r"cbuffer\s+CB0\s*:\s*register\(b0\)", "[[vk::binding(0,0)]] cbuffer CB0"),
        (r"cbuffer\s+CB1\s*:\s*register\(b1\)", "[[vk::binding(1,0)]] cbuffer CB1"),
        (r"Texture2D\s+DiffuseMapTexture\s*:\s*register\(t0\)", "[[vk::binding(2,0)]] Texture2D DiffuseMapTexture"),
        (r"SamplerState\s+DiffuseMapSampler\s*:\s*register\(s0\)", "[[vk::binding(3,0)]] SamplerState DiffuseMapSampler"),
    ]:
        source = re.sub(pattern, binding, source)
    return source


def run(cmd, what):
    done = subprocess.run(cmd, capture_output=True, text=True)
    if done.returncode != 0:
        raise RuntimeError(f"{what} failed:\n{(done.stderr or done.stdout)[:3000]}")
    return done


def to_msl(kind, source, tools, work):
    hlsl, spv = os.path.join(work, "s.hlsl"), os.path.join(work, "s.spv")
    with open(hlsl, "w") as f:
        f.write(prepare(kind, source))
    profile = "vs_6_0" if kind.endswith("vs") else "ps_6_0"
    run([tools["dxc"], "-T", profile, "-E", "main", "-spirv", "-fspv-target-env=vulkan1.0", "-O3", hlsl, "-Fo", spv], "dxc")
    cmd = [tools["spirv-cross"], spv, "--msl", "--msl-version", MSL_VERSION]
    # binding -> Metal buffer, texture, sampler index
    for binding, (buffer, texture, sampler) in {0: (0, 0, 0), 1: (1, 0, 0), 2: (0, 0, 0), 3: (0, 0, 0)}.items():
        cmd += ["--msl-resource-binding", "0", str(binding), str(buffer), str(texture), str(sampler)]
    msl = run(cmd, "spirv-cross").stdout
    for needle in EXPECTED[kind]:
        if needle not in msl:
            raise RuntimeError(f"the Metal source has no `{needle}`; Roblox's pipeline needs it")
    # Whatever it does bind has to be where the engine puts it.
    for what, allowed in (("buffer", {"0", "1"}), ("texture", {"0"}), ("sampler", {"0"})):
        stray = set(re.findall(r"\[\[" + what + r"\((\d+)\)\]\]", msl)) - allowed
        if stray:
            raise RuntimeError(f"the Metal source uses {what}({', '.join(sorted(stray))}), which Roblox does not bind")
    return msl


def to_library(msl, metal_flags, work):
    source, air, lib = (os.path.join(work, n) for n in ("s.metal", "s.air", "s.metallib"))
    with open(source, "w") as f:
        f.write(msl)
    xcrun = ["xcrun", "-sdk", "macosx"]
    run(xcrun + ["metal", "-c", "-std=macos-metal2.0", "-mmacosx-version-min=10.13", "-w"] + metal_flags + [source, "-o", air], "metal")
    run(xcrun + ["metallib", air, "-o", lib], "metallib")
    with open(lib, "rb") as f:
        data = f.read()
    if not data.startswith(b"MTLB") or b"main0" not in data:
        raise RuntimeError("the library is not a Metal library with a main0")
    return data


def build(job, out_root, tools, msl_only, from_msl, metal_flags):
    path, effect = job
    key = os.path.basename(path).split(".", 1)[0]
    out = os.path.join(out_root, effect)
    os.makedirs(out, exist_ok=True)
    with open(path) as f:
        source = f.read()
    with tempfile.TemporaryDirectory() as work:
        if from_msl:
            msl = source
        else:
            msl = to_msl(os.path.basename(path).split(".", 2)[1], source, tools, work)
        if msl_only:
            with open(os.path.join(out, key + ".metal"), "w") as f:
                f.write(msl)
            return
        with open(os.path.join(out, key + ".mtlb"), "wb") as f:
            f.write(to_library(msl, metal_flags, work))


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("hlsl", help="the folder `rbxcache skies-dump` wrote (with --from-msl, the folder --msl-only wrote)")
    parser.add_argument("out", help="where to write <sky>/<hash>.mtlb")
    parser.add_argument("--msl-only", action="store_true", help="stop at Metal Shading Language, which needs no Apple tools")
    parser.add_argument("--from-msl", action="store_true", help="start from the Metal Shading Language --msl-only wrote, which needs only Apple's tools")
    parser.add_argument("--precise", action="store_true", help="compile with strict floating point instead of Metal's default fast math")
    parser.add_argument("--jobs", type=int, default=os.cpu_count() or 2)
    args = parser.parse_args()

    if args.msl_only and args.from_msl:
        sys.exit("--msl-only and --from-msl are opposites")
    tools = {name: shutil.which(os.environ.get(name.upper().replace("-", "_"), name)) for name in ("dxc", "spirv-cross")}
    missing = [name for name, found in tools.items() if not found]
    if missing and not args.from_msl:
        sys.exit(f"needed on the PATH: {', '.join(missing)}")
    if not args.msl_only and not shutil.which("xcrun"):
        sys.exit("Apple's tools (xcrun) are needed to make Metal libraries; use --msl-only to check the translation without them")
    jobs = []
    for effect in sorted(os.listdir(args.hlsl)):
        folder = os.path.join(args.hlsl, effect)
        if os.path.isdir(folder):
            jobs += [(os.path.join(folder, name), effect) for name in sorted(os.listdir(folder)) if name.endswith(".metal" if args.from_msl else ".hlsl")]
    if not jobs:
        sys.exit(f"no {'.metal' if args.from_msl else '.hlsl'} files under {args.hlsl}")
    flags = ["-fno-fast-math"] if args.precise else []
    failed = 0
    with concurrent.futures.ThreadPoolExecutor(args.jobs) as pool:
        futures = {pool.submit(build, job, args.out, tools, args.msl_only, args.from_msl, flags): job for job in jobs}
        for future in concurrent.futures.as_completed(futures):
            path, effect = futures[future]
            try:
                future.result()
            except Exception as error:  # report every failure, not just the first
                failed += 1
                print(f"FAILED {effect}/{os.path.basename(path)}: {error}", file=sys.stderr)
    print(f"{len(jobs) - failed} of {len(jobs)} shaders {'translated' if args.msl_only else 'compiled'}")
    sys.exit(1 if failed else 0)


if __name__ == "__main__":
    main()
