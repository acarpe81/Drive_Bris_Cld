#!/bin/sh
# Makes the download for the Steam Deck: the Linux version and the Windows one, which share the file with the city,
# so that the two can be compared there. Needs what README.md says under "Build it", and Godot's export templates.
set -e
cd "$(dirname "$0")/../.."
out=build/DriveBristol-SteamDeck
templates="${GODOT_TEMPLATES:-$HOME/.local/share/godot/export_templates/4.8.stable}"
# A picture taken out of a model that has since gone missing would be left out of the download without a word.
find assets people police_car ambulance fire_engine -name "*.import" | while read -r it; do
	[ -e "${it%.import}" ] || { echo "Missing: ${it%.import}. Delete godot/.godot and import again."; exit 1; }
done
rm -rf "$out" "$out.tar.xz"
mkdir -p "$out"
godot --headless --path . --export-release Linux "$out/DriveBristol.x86_64"
# Without the city inside it, Godot's Windows program is the same for every game.
cp "$templates/windows_release_x86_64.exe" "$out/DriveBristol.exe"
cp tools/deck/READ-ME.txt "$out/"
chmod 755 "$out/DriveBristol.x86_64"
XZ_OPT=-T0 tar -cJf "$out.tar.xz" -C build DriveBristol-SteamDeck # unlike a zip made for Windows, it keeps the program startable
ls -l "$out" "$out.tar.xz"
