# DLSS for Train Game: options and work (evaluated 2 December 2026)

Asked by the user while playing R93: "evaluate how we can move to DLSS and how much work it
will entail". Nothing has been changed or downloaded; this is the evaluation only.

## Where we are

- Engine: official Godot 4.7.2-stable (editor and export templates), Forward+, D3D12 and
  Vulkan. Stock Godot has FSR 1 and FSR 2.2 only; the DLSS proposal upstream
  (godotengine/godot-proposals#2239) has been open since 2021. FSR 2 is in the game since R90
  (Display & image, Upscaler / temporal AA), off by default.
- DLSS needs engine changes: an upscaler inside the renderer that gets colour, depth, motion
  vectors, jitter, exposure and a reset flag, on D3D12 and Vulkan resources, through NVIDIA's
  Streamline SDK. A GDExtension cannot do this in stock 4.7.2 (CompositorEffect runs at the
  internal resolution and cannot replace the upscale step). No add-on for stock 4.7 was found.

## What exists (checked on GitHub, 2 December 2026)

| | Base | Distance from 4.7.2-stable | Notes |
|---|---|---|---|
| NVIDIA-RTX/godot `nvidia-pt-dlss` | newer master (4.8-dev) | 309 commits ahead, 151 behind | NVIDIA's own; DLSS through Streamline (`drivers/streamline`), plus a path tracer; last push 3 Nov 2026; a `backport/nvidia-pt-dlss-4.6.3` branch exists, no 4.7 backport yet |
| shibisty/godot ("Mariner") | says 4.7.2-stable | 3,383 commits ahead, 151 behind, 300+ files | DLSS/DLAA on D3D12 and Vulkan, but also DDGI, audio reverb, Aftermath, editor changes; one unknown author, 0 stars; no export templates provided |
| Diginaat/godot | 4.8-beta (master) | — | DLSS, path tracing, PhysX; "vibe coded"; warns projects may not open in official Godot again |

All need NVIDIA's Streamline 2.10 runtime DLLs (`sl.interposer.dll`, `sl.common.dll`,
`sl.dlss.dll`, `nvngx_dlss.dll`), which may not be redistributed in our public repo: the user
downloads them from NVIDIA's GitHub release and accepts NVIDIA's licence (personal use is fine).

## Options

**A. Port NVIDIA's Streamline/DLSS driver onto our 4.7.2 and build our own export templates
(recommended if we do it).** Take `drivers/streamline` and only the renderer hooks DLSS needs
from `nvidia-pt-dlss` (not the path tracer), apply them to 4.7.2-stable, build
`template_release` and `template_debug` with D3D12 and Vulkan. DLSS is switched on at run
time from our code (viewport scaling mode), so the official 4.7.2 editor, the MCP bridge and
the native railcore library stay as they are; only exported builds use the custom templates.
- Port: separating DLSS from the path tracer in 309 commits, adapting to 4.7.2: 1-3 days,
  the uncertain part.
- Toolchain on this PC: MSVC (Visual Studio is installed), SCons, Godot's D3D12 dependencies
  (Agility SDK, Mesa NIR) via its own script: about an hour.
- Builds: two templates, 1-2 hours of full CPU each the first time (not while playing).
- Game side, half a day: a DLSS choice in Display & image (DLAA, Quality, Balanced,
  Performance), shown only when the runtime is present; TAA, MSAA and FXAA off under DLSS;
  a reset on camera cuts, jumps and floating-origin shifts (otherwise ghosting); tests.
- Packaging: export with the custom templates, copy the Streamline DLLs into the local build
  only (never pushed, like the BBC clank clips), checksums.
- Proof: shimmer (the frame-to-frame tool from R90), frame time on the benchmark, both
  renderers, exits, saves. Half a day.
- **Total about 3-5 working days**, plus a re-port and rebuild with every Godot upgrade.

**B. Switch to the shibisty fork.** Fastest on paper, but 3,383 commits and 300+ files of an
unknown author's changes to trust or review, many unrelated to DLSS. Not recommended.

**C. Switch to NVIDIA's branch or Diginaat.** Moves the whole project to an unreleased 4.8
master; every other system then has to be re-proved. Not recommended now.

**D. Wait** for an NVIDIA 4.7 backport (they made one for 4.6.3) or for upstream. No work, no date.

## What it would buy

Most of our frames are now limited by the CPU, not the graphics card: on the L022 wait at
Thiruvananthapuram Central R93 draws a 15.7 ms frame with the GPU busy 12.4 ms; the running
cab is 18.6 ms with the GPU at 16.6 ms. DLSS Quality renders at about two thirds of 4K, so it
would cut GPU time substantially but the frame rate only where the GPU is the limit (the
running cab, heavy stations, Epic settings). Its main gain for us is image quality: steadier
foliage and wires than TAA or FSR 2 at the same cost, which is the shimmer the user asked about.

A cheap first step before committing to A (about an hour, no downloads): measure the GPU time
at 67% render scale with FSR 2 on the benchmark, as a stand-in for DLSS Quality's saving, and
read NVIDIA's diff to firm up the port estimate.
