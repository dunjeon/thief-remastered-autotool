#!/bin/sh
# Build mods/autotool.kpf (a stored zip) and optionally install it.
#   ./build.sh          -> build/autotool.kpf
#   ./build.sh install  -> also copy into the game's mods folder
set -e
cd "$(dirname "$0")"
GAME="${THIEF_DIR:-$HOME/.local/share/Steam/steamapps/common/Thief The Dark Project Remastered}"
mkdir -p build
rm -f build/autotool.kpf
python3 tools_pack.py build/autotool.kpf
unzip -l build/autotool.kpf
if [ "$1" = install ]; then
	cp build/autotool.kpf "$GAME/mods/autotool.kpf"
	echo "Installed to $GAME/mods/autotool.kpf"
fi
