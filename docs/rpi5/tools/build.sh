#!/bin/bash
# Build VPinballX for Raspberry Pi 5 in an arm64 container. Run from the repo root.
# usage: docs/rpi5/tools/build.sh [GL|BGFX]   -> build/rpi-<renderer>/  (+ tarball in build/)
set -euo pipefail
R=${1:-BGFX}
docker build -q -t vpx-rpi5-build docs/rpi5/tools >/dev/null
docker run --rm -v "$PWD":/src -v vpx-rpi5-external:/src/external vpx-rpi5-build bash -c "
  set -e
  BUILD_TYPE=Release ./platforms/linux-aarch64/external.sh
  cmake -DRENDERER=$R -DPLATFORM=linux -DARCH=aarch64 -DCMAKE_BUILD_TYPE=Release -DBUILD_RPI=ON -B build/rpi-$R
  cmake --build build/rpi-$R -- -j\$(nproc)
"
