#!/bin/sh
# Make the release zip dist/AutoTool-v<version>.zip: mods/autotool.kpf + installers + INSTALL.txt + LICENSE.
# Packs src/ fresh (no art/model regeneration), version comes from src/modinfo.json.
set -e
cd "$(dirname "$0")"
VER=$(python3 -c 'import json; print(json.load(open("src/modinfo.json"))["version"])')
mkdir -p build dist
rm -f build/autotool.kpf
python3 tools_pack.py build/autotool.kpf
STAGE=dist/AutoTool-v$VER
rm -rf "$STAGE" "$STAGE.zip"
mkdir -p "$STAGE/mods"
cp build/autotool.kpf "$STAGE/mods/"
cp -r release/INSTALL.txt release/INSTALL.bat release/UNINSTALL.bat release/install_linux.sh release/uninstall_linux.sh release/installer LICENSE "$STAGE/"
rm -rf "$STAGE/installer/__pycache__"
(cd "$STAGE" && python3 -m zipfile -c "../AutoTool-v$VER.zip" INSTALL.txt INSTALL.bat UNINSTALL.bat install_linux.sh uninstall_linux.sh installer LICENSE mods)
rm -rf "$STAGE"
python3 -m zipfile -l "dist/AutoTool-v$VER.zip"
echo "Release: $PWD/dist/AutoTool-v$VER.zip"
