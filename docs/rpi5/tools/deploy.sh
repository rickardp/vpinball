#!/bin/bash
# Copy a build to the cabinet (ssh host $HOST, default "arcade") at /userdata/system/vpinball,
# which Batocera's launcher reaches through the /usr/bin/vpinball symlink. Run from the repo root.
# usage: docs/rpi5/tools/deploy.sh [BGFX|GL]
set -euo pipefail
R=${1:-BGFX}; HOST=${HOST:-arcade}; B=build/rpi-$R; DST=/userdata/system/vpinball
test -x "$B/VPinballX_$R" || { echo "no build in $B (run docs/rpi5/tools/build.sh $R)"; exit 1; }
COPYFILE_DISABLE=1 tar czf - -C "$B" "VPinballX_$R" $(cd "$B" && ls | grep -E '\.so(\.|$)') assets plugins scripts $(cd "$B" && ls -d shaders-* 2>/dev/null) \
  | ssh "$HOST" "pkill -9 -x VPinballX_BGFX; pkill -9 -x VPinballX_GL; rm -rf $DST.new && mkdir -p $DST.new && tar xzf - -C $DST.new 2>/dev/null \
      && rm -rf $DST && mv $DST.new $DST && $DST/VPinballX_$R -v 2>/dev/null | tail -1"
