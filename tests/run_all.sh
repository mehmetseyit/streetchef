#!/usr/bin/env bash
# Runs every test side by side, without a window and without touching your own save game.
#   tests/run_all.sh            GODOT=/path/to/godot tests/run_all.sh
cd "$(dirname "$0")/.." || exit 1
godot="${GODOT:-godot}"; tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
start() { # name, script, [part, [event]]
	mkdir -p "$tmp/$1"
	PART="$3" EVENT="$4" SEED="${SEED:-11}" XDG_DATA_HOME="$tmp/$1" timeout 150 "$godot" --headless --fixed-fps 20 --audio-driver Dummy --path . -s "tests/$2.gd" > "$tmp/$1.log" 2>&1 &
}
start languages test_locales; start rules test_rules; start people test_people; start talks test_moods talks
start temper test_moods temper; start shows test_moods shows
start morning test_day 0; start lunch test_day 1; start afternoon test_day 2; start night test_day 3
start rainy_lunch test_day 1 cozy_rain; start festival test_day 2 sunny_festival
start kitchen_morning test_kitchen 0; MENU=start start kitchen_lunch test_kitchen 1
wait
echo "All done after $SECONDS seconds"
status=0
for name in languages rules people talks temper shows morning lunch afternoon night rainy_lunch festival kitchen_morning kitchen_lunch; do
	echo "== $name"; grep -E "^(TEST|INFO)\||SCRIPT ERROR|^ERROR|^ +at: .*\.gd" "$tmp/$name.log" | sort -u | sed 's/^TEST|//'
	grep -q "^RESULT|fails=0" "$tmp/$name.log" && ! grep -q "SCRIPT ERROR" "$tmp/$name.log" || { status=1; echo "FAILED: $name"; }
done
exit $status
