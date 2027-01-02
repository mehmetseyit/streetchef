#!/usr/bin/env bash
# Rebuild .blend + .glb files from the modelling scripts, and the people.
#   ./build_all.sh              everything
#   ./build_all.sh town cart    only the named assets (town kitchen cart events show food people)
#   The pictures on the buttons: blender -b --factory-startup -P food_icons.py (after food)
#   The music for the dances: python3 dance_music.py
#   NO_AO=1 ./build_all.sh town much faster preview without baked shading
cd "$(dirname "$0")"
export PEOPLE_CACHE="${PEOPLE_CACHE:-/tmp/street_people}"
run() { blender -b -t 3 --factory-startup -P "$@" 2>&1 | grep -E "^\[|Error|line "; }
build() {
  if [ "$1" != people ]; then run "$1.py"; return; fi
  run people.py -- cage
  for part in body f m; do run people.py -- $part & done

  wait
  godot --headless --path ../.. --import > /dev/null 2>&1
  godot --headless --path ../.. -s tools/pack_people.gd 2>&1 | grep -E "^\[|ERROR"
}
export -f run build
printf '%s\n' ${@:-town kitchen cart events show food people} | xargs -P 4 -I{} bash -c 'build {}'
