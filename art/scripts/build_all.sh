#!/usr/bin/env bash
# Rebuild .blend + .glb files from the modelling scripts.
#   ./build_all.sh              everything
#   ./build_all.sh town chef    only the named assets
#   NO_AO=1 ./build_all.sh town much faster preview without baked shading
cd "$(dirname "$0")"
CAST="chef traveler businessman tourist student ped_man ped_woman"
build() {
  case "$1" in kitchen|cart|town) set -- "$1.py" ;; *) set -- characters.py -- "$1" ;; esac
  blender -b -t 3 --factory-startup -P "$@" 2>&1 | grep -E "^\[|Error|line "
}
export -f build
printf '%s\n' ${@:-town kitchen cart $CAST} | xargs -P 4 -I{} bash -c 'build {}'
