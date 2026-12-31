#!/usr/bin/env bash
# Runs every headless suite in parallel. Usage: tests/run_all.sh [suite ...]
# Set JOBS to run fewer at a time, for instance while somebody uses the computer.
# Set GODOT to the Godot 4.8 executable if it is not on the PATH.
cd "$(dirname "$0")/.." || exit 1
GODOT="${GODOT:-godot}"
logs="$(mktemp -d)"
suites=("$@")
[ ${#suites[@]} -eq 0 ] && suites=(model flight contact input setup data design replay bando ultra link lan update lessons race random missions speed trace)
# Suites of maps that are not in every copy of the project; "## parts: a b" in the file splits one.
if [ $# -eq 0 ]; then
	for file in tests/suite_*.gd; do
		s="$(basename "$file" .gd)"; s="${s#suite_}"
		case " ${suites[*]} " in *" $s "*) ;; *) suites+=("$s") ;; esac
	done
fi
pids=()
names=()
# Leave some processors for the person at the computer.
limit=${JOBS:-$(( $(getconf _NPROCESSORS_ONLN) - 4 ))}; [ $limit -lt 2 ] && limit=2
start() { # name fps suite [arguments]
	while [ "$(jobs -rp | wc -l)" -ge $limit ]; do sleep 0.2; done
	"$GODOT" --headless --path . --fixed-fps "$2" --quit-after 400000 \
		res://tests/test_runner.tscn -- "${@:3}" >"$logs/$1" 2>&1 &
	pids+=($!)
	names+=("$1")
}
for s in "${suites[@]}"; do
	if [ "$s" = trace ]; then
		start trace30 30 trace
		start trace144 144 trace
	elif [ "$s" = lessons ]; then
		for part in 1 2 3 4 5 6; do start "lessons$part" 240 lessons "part=$part/6"; done
	elif [ "$s" = speed ]; then
		for part in 1 2 3 4 5; do start "speed$part" 240 speed "part=$part/5"; done
	elif [ "$s" = design ]; then
		for part in parts maps 1/3 2/3 3/3; do start "design_${part%/3}" 240 design "part=$part"; done
	elif [ "$s" = link ]; then
		for part in maps app; do start "link_$part" 240 link "part=$part"; done
	elif [ "$s" = lan ]; then
		for part in rooms app race; do start "lan_$part" 240 lan "part=$part"; done
	elif [ "$s" = replay ]; then
		for part in data film app; do start "replay_$part" 240 replay "part=$part"; done
	elif [ "$s" = random ]; then
		for map in data/maps/*.json own_sample; do m="$(basename "$map" .json)"; start "random_$m" 240 random "map=$m"; done
	elif [ "$s" = missions ]; then
		# One process per map and mission; those that are not allowed on a map end at once.
		for map in data/maps/*.json own_sample; do
			m="$(basename "$map" .json)"
			for id in $(grep -o '"id": "[a-z]*"' scripts/missions/missions.gd | cut -d'"' -f4); do
				start "missions_${m}_$id" 240 missions "map=$m" "only=$id"
			done
		done
	else
		parts="$(sed -n 's/^## parts: //p' "tests/suite_$s.gd" 2>/dev/null)"
		if [ -n "$parts" ]; then
			for part in $parts; do start "${s}_$part" 240 "$s" "part=$part"; done
		else
			start "$s" 240 "$s"
		fi
	fi
done
status=0
for i in "${!pids[@]}"; do
	wait "${pids[$i]}" || status=1
	grep -vE '^(Godot Engine|$)' "$logs/${names[$i]}"
	# A suite that never reports did not finish; script errors also count.
	grep -q '^RESULT' "$logs/${names[$i]}" || { echo "FAIL: ${names[$i]} did not finish"; status=1; }
	grep -q 'SCRIPT ERROR' "$logs/${names[$i]}" && status=1
done
if [ -f "$logs/trace30" ]; then
	if [ "$(grep TRACE "$logs/trace30")" = "$(grep TRACE "$logs/trace144")" ]; then
		echo "  [ok] same flight at 30 and 144 rendered FPS"
	else
		echo "  [FAIL] flight differs between 30 and 144 rendered FPS"
		status=1
	fi
fi
rm -rf "$logs"
[ $status -eq 0 ] && echo "ALL PASSED" || echo "SOME TESTS FAILED"
exit $status
