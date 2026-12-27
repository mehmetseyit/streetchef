#!/usr/bin/env bash
# Rebuild .blend + .glb files from the modelling scripts.
#   ./build_all.sh              everything
#   ./build_all.sh town cart    only the named assets
#   NO_AO=1 ./build_all.sh town much faster preview without baked shading
cd "$(dirname "$0")"
PEOPLE="people_body people_head people_gear people_food"
build() {
  case "$1" in kitchen|cart|town) set -- "$1.py" ;; people_*) set -- people.py -- "$1" ;; esac
  blender -b -t 3 --factory-startup -P "$@" 2>&1 | grep -E "^\[|Error|line "
}
export -f build
printf '%s\n' ${@:-town kitchen cart $PEOPLE} | xargs -P 4 -I{} bash -c 'build {}'
