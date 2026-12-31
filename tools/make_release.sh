#!/usr/bin/env bash
# Builds the packages of a release and update.json, which tells installed copies about it.
# Usage: tools/make_release.sh            (edit tools/release_notes.json first)
# With SKIP_EXPORT=1 it packs what export_all.sh built before. Publishes nothing: it prints
# the command that does. The names of the packages must stay the same from release to release.
set -euo pipefail
cd "$(dirname "$0")/.."
version="$(sed -n 's/^config\/version="\(.*\)"$/\1/p' project.godot)"
if [ "$(grep -cE "^application/(file_version|product_version)=\"$version\.0\"|^application/(short_version|version)=\"$version\"" export_presets.cfg)" != 4 ]; then
	echo "export_presets.cfg does not name version $version everywhere."; exit 1
fi
[ "${SKIP_EXPORT:-}" = 1 ] || tools/export_all.sh
out="build/release"
rm -rf "$out"; mkdir -p "$out/FPVAcademy"
"${GODOT:-godot}" --headless --path . --script res://tools/third_party.gd -- "$PWD/$out/THIRD_PARTY.txt" >/dev/null
[ -s "$out/THIRD_PARTY.txt" ] || { echo "The licences of the engine are missing."; exit 1; }
cp LICENSE.md "$out/LICENSE.txt"
cp build/windows/FPVAcademy.exe "$out/LICENSE.txt" "$out/THIRD_PARTY.txt" "$out/FPVAcademy/"
(cd "$out" && zip -qr FPVAcademy-Windows.zip FPVAcademy) &
(mkdir -p "$out/linux/FPVAcademy" && cp build/linux/FPVAcademy.x86_64 "$out/LICENSE.txt" "$out/THIRD_PARTY.txt" "$out/linux/FPVAcademy/" \
	&& chmod 755 "$out/linux/FPVAcademy/FPVAcademy.x86_64" && COPYFILE_DISABLE=1 tar -czf "$out/FPVAcademy-Linux.tar.gz" -C "$out/linux" FPVAcademy) &
cp build/macos/FPVAcademy.zip "$out/FPVAcademy-macOS.zip"
zip -qj "$out/FPVAcademy-macOS.zip" "$out/LICENSE.txt" "$out/THIRD_PARTY.txt"
for job in $(jobs -p); do wait "$job"; done
rm -r "$out/FPVAcademy" "$out/linux" "$out/LICENSE.txt" "$out/THIRD_PARTY.txt"
python3 - "$version" "$out" <<'P'
import hashlib, json, os, sys
version, out = sys.argv[1:]
names = {"windows": "FPVAcademy-Windows.zip", "linux": "FPVAcademy-Linux.tar.gz", "macos": "FPVAcademy-macOS.zip"}
files = {}
for system, name in names.items():
    path = os.path.join(out, name)
    with open(path, "rb") as f:
        files[system] = {"name": name, "size": os.path.getsize(path), "sha256": hashlib.file_digest(f, "sha256").hexdigest()}
notes = json.load(open("tools/release_notes.json", encoding="utf-8"))
json.dump({"version": version, "notes": notes, "files": files}, open(os.path.join(out, "update.json"), "w", encoding="utf-8"), ensure_ascii=False, indent="\t")
open(os.path.join(out, "notes.md"), "w", encoding="utf-8").write(notes["tr"] + "\n\n---\n\n" + notes["en"] + "\n")
P
ls -lh "$out"
echo
echo "To publish, from the clone of the public repository:"
echo "gh release create v$version $out/FPVAcademy-Windows.zip $out/FPVAcademy-Linux.tar.gz $out/FPVAcademy-macOS.zip $out/update.json --title \"FPV Academy $version\" --notes-file $out/notes.md"
