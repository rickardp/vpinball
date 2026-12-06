# Raspberry Pi 5: 60 fps

Goal: VPX standalone at a steady 60 fps on a Raspberry Pi 5 (V3D 7.1) for typical tables, **rendered at native
1080p (1080×1920 portrait, AAFactor 1.0) or more**. Measured on The Addams Family (Bally 1992) v2.3.2 and
Attack from Mars g5k 1.22.

Branch: `rpi5-60fps`, based on upstream `master`. The `upstream` remote is vpinball/vpinball.

**Renderer: BGFX on Vulkan (v3dv)** (decided 2026-12-06). It starts slower than the GL renderer, but it is
upstream's path, SPD13's mobile work targets it, and only Vulkan exposes V3D's packed f16 maths. The GL renderer
is kept as a reference number only.

## Baseline

TAF in attract mode, 1080×1920 portrait window, AAFactor 0.5 (540×960 rendered), SSR/AO/FXAA/sharpen/
anisotropic filtering off, ball-only PF reflection, MaxTexDimension 1024, no vsync. Settled value from 3 overlay samples
(`bin/vpx-bench` in the arcade repo).

| Date | Platform | Build | FPS | Frame |
|---|---|---|---|---|
| 2026-12-06 | Batocera 42, Mesa 25.1.9, sway | 10.8.1-5436 GL release | 25.5 | 39.2 ms |
| 2026-12-06 | Batocera 44, Mesa 26.2.5, labwc | 10.8.1-5436 GL release | 22.9 | 43.6 ms |
| 2026-12-06 | Batocera 44 | master c32fd976, GL renderer (GLES) | **25.3** | 39.5 ms |
| 2026-12-06 | Batocera 44 | master c32fd976, BGFX → Vulkan (v3dv) | 22.5 | 44.5 ms |
| 2026-12-06 | Batocera 44 + native rotation | master c32fd976, GL renderer (GLES) | 28.5 | 35.0 ms |
| 2026-12-06 | Batocera 44 + native rotation | master c32fd976, BGFX → Vulkan, SDL Wayland | 24.0 | 41.7 ms |
| 2026-12-06 | same, **AAFactor 1.0 (1080×1920 rendered): the baseline for the goal** | master c32fd976, BGFX → Vulkan | **9.0** | 111 ms |

At 1080p the frame is about 18 ms that doesn't depend on resolution plus 45 ms per million rendered pixels (from the 0.5 and 1.0
runs). Of the 111 ms, ~93 ms is per-pixel work. The binner (geometry) is only ~10% busy and the render queue 94%:
the fragment stage is the bottleneck. Reaching 16.7 ms needs pixel cost down ~6× and the fixed part roughly halved.

- BGFX can't use OpenGL on the Pi: V3D offers GL 3.1, and master removed BGFX's GLES backend, so BGFX
  falls back to Vulkan.
- **Native rotation** (arcade repo, Batocera launcher module): while a table runs, the output is switched to its unrotated
  1920×1080 mode, VPX runs as a native Wayland client (`SDL_VIDEO_DRIVER=wayland`) in a window covering the output,
  and VPX's window view mode turns the table itself (a landscape viewport gets +270°). The compositor then scans
  VPX's buffer out directly: labwc's GPU share went from ~9–14% to 0. Gain: Vulkan +7%, GL +13%.
- On Vulkan the GPU is only ~88% busy after the change, so something other than the GPU now limits it. Next suspect:
  per-frame fence/present waits in BGFX's Vulkan backend.
- Mesa 26.2.5 did not fix the spills: 10.8.1's prog 9 now compiles with 14 spills/48 fills (25.1.9: 7/16).
- 10.8.1 at AAFactor 1.0 (1080×1920): 11.3 fps on Batocera 42. On TAF the frame time is roughly
  24 ms fixed plus 31 ms per million rendered pixels.

## Where the time goes

- **GPU bound.** The V3D render queue is 98% busy (`/sys/devices/platform/axi/1002000000.v3d/gpu_stats`).
  VPX accounts for ~90% of render-queue time and sway's 270° rotate composite for ~10%
  (per-client `drm-engine-render` in `/proc/<pid>/fdinfo`). The binner is ~45% busy.
- The CPU is mostly idle. The main thread blocks in `dma_fence_default_wait`. The PinMAME thread uses about 60% of one core.
- Reflections, AO, FXAA, texture size: no measurable effect. `AAFactor` (pixel count): large effect.
- `V3D_DEBUG=perf`: five VPX fragment shaders fail register allocation at 4 threads. They fall back
  to 2 threads, and some spill (up to 7 spills/16 fills). No per-frame flush or tile-load warnings.

Fewer threads means less latency hiding on the QPUs, and spills add TMU traffic. Both hit the
material shaders, and those run for every covered pixel, overdraw included.

## Starting points found (research 2026-12-06)

Nobody has published Pi 5 or V3D performance work for VPX. The usable prior art:

1. **[SPD13/vpinball-steam-frame](https://github.com/SPD13/vpinball-steam-frame)**. Tracks master and is GPU-bound
   mobile work (Adreno, BGFX/Vulkan), measured on TAF, among other tables. Too entangled with Steam Frame VR/controller
   code to base on, so we cherry-pick from it:
   - dynamic resolution driven by GPU time
   - half-size playfield reflection probe that skips parts that can't appear in it
   - simplified meshes (meshoptimizer LODs; upstream PR #4607, still open)
   - culling by screen tiles, light-map pruning
   - `docs/Performance on the Steam Frame.md`: per-pass GPU cost; TAF is geometry-heavy
2. **Upstream master** already has view culling (f585367c), GPU texture compression (da2565f3), the Vulkan
   precision fix (56b54251) and the Android RG11B10F render-target mapping (Pi candidate). Note that c29cecd4 turned
   SSR on by default: set `SSRefl=0` explicitly.
3. **[retroeki/vpinball](https://github.com/retroeki/vpinball)** `3f12893a`: quarter-res bloom kernel, half-res
   SSAO, baking steady lights and static primitives into the static prepass. Also a 78-item performance audit
   (`docs/Performance Audit - Vulkan and OpenGL.md`). AI-written and barely measured: use it as a list of ideas.
4. **[LegendsUnchained/vpx-standalone-alp4k](https://github.com/LegendsUnchained/vpx-standalone-alp4k)** (RK3588,
   Mali-G610): about 415 of 500 tables at 60 fps at 1920×1080 with AO, SSR, PF reflections, bloom, raytraced ball
   shadows and refraction off. Its fork-only `4kpVLMGIKeepPercent` thins the light-map layers of VPW (VLM) tables.
   Mali-G610 is much faster than V3D 7.1, but these are the settings that matter.
5. **[dynajoe/vpinball](https://github.com/dynajoe/vpinball)** `perf/*`: BGFX per-view GPU timing probe (`VPX_PERFPROBE`),
   useful for profiling.
6. **Recalbox** (GL, commit 23b0227): bug-fix patches only. One of them, 006, fixes the GL texture-cache
   deadlock (`CacheMode=1` hangs at "Loading Textures 45%" when `used_textures.xml` exists).
7. **[OpenH1/goath1#1154](https://github.com/OpenH1/goath1/pull/1154)** (Vulkan game reaching 60 fps on Pi 5, Mesa 26.2):
   on v3dv, draws in secondary command buffers and shaders that can discard get no early-Z. Scissoring
   additive light passes to their bounds was the biggest single gain.

## Platform

- **Batocera 44** (2026-11-14): glibc 2.43, Mesa 26.2.5. Mesa 26.2 has
  [!42072](https://gitlab.freedesktop.org/mesa/mesa/-/merge_requests/42072) (V3D 7.x payload-register liveness),
  which lowers register pressure from varyings. That is the spill problem above. Upstream's rpi CI build
  needs glibc 2.43, so it runs on Batocera 44 without bundled libs.
- Batocera 44 still doesn't select vpinball for bcm2712. We install our own build under `/userdata/system/vpinball`.
- Overclocking: `v3d_freq` 960 → 1200 MHz is at most +25% for fill-bound work. Use `v3d_freq`, not `gpu_freq`, on the Pi 5.

## Plan

1. **Measure master as-is** on Batocera 44: GL vs BGFX-Vulkan, same settings. Add an automated benchmark
   that reports frame time and per-pass GPU time, so every change gets a number.
2. **Settings floor**: AO, SSR, bloom, PF reflection, motion blur, FXAA off. Find the per-pass cost
   that remains.
3. **Shader cost on V3D**: rerun `V3D_DEBUG=perf` on Mesa 26.2. If it still spills, add V3D shader variants
   (mediump, fewer lights, no env-map lookup).
4. **Port SPD13's work**: dynamic resolution, reflection probe, simplified meshes, tile culling.
5. **Overdraw**: scissor or limit additive light maps/flashers to their bounds, and use early-Z friendly ordering.
6. Overclock only as the last step.
