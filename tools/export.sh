#!/bin/sh
# Builds the Windows and Linux versions into build/ and zips them.
# Needs Godot 4.8 and its export templates. Usage: tools/export.sh v0.9
cd "$(dirname "$0")/.." || exit 1
version=${1:?which version?}
rm -rf build/linux build/windows build/Detection-*.zip
mkdir -p build/linux build/windows
touch build/.gdignore
godot --headless --path . --import >/dev/null 2>&1
for name in Linux Windows; do
	log=$(godot --headless --path . --export-release "$name" 2>&1) || { echo "$log"; exit 1; }
	echo "$log" | grep -E 'ERROR' && exit 1
done
for os in linux windows; do
	mkdir -p build/$os/licences && cp fonts/*.txt build/$os/licences/ || exit 1 # the fonts ask for it, and so does Godot
	godot --headless --path . -s tools/licences.gd -- "$PWD/build/$os/licences" >/dev/null || exit 1
	[ -s build/$os/licences/Godot-LICENSE.txt ] && [ -s build/$os/licences/Godot-third-party.txt ] || exit 1
	(cd build/$os && zip -q -9 -r "../Detection-$version-$os.zip" .) || exit 1
done
ls -la build/*.zip
