#!/usr/bin/env bash
# Builds the Windows, Linux and macOS packages into build/.
# Needs Godot 4.8 with its export templates. Set GODOT if it is not on the PATH.
set -e
cd "$(dirname "$0")/.."
GODOT="${GODOT:-godot}"
mkdir -p build/windows build/linux build/macos
touch build/.gdignore
"$GODOT" --headless --path . --import >/dev/null 2>&1
for preset in Windows Linux macOS; do
	case "$preset" in
		Windows) out=build/windows/FPVAcademy.exe ;;
		Linux) out=build/linux/FPVAcademy.x86_64 ;;
		macOS) out=build/macos/FPVAcademy.zip ;;
	esac
	rm -f "$out"
	log="$("$GODOT" --headless --path . --export-release "$preset" "$out" 2>&1)" || true
	if [ ! -s "$out" ]; then
		echo "$log"
		echo "FAILED: $preset"
		exit 1
	fi
	echo "$preset: $out ($(du -h "$out" | cut -f1))"
done
