#!/bin/bash
# Put a finished Linux or Windows build into a folder and an archive players can start at once.
#   tools/crossover/package_release.sh linux|windows BUILD_DIR OUT_DIR [DLL_DIR]
# BUILD_DIR: configured with -DNESRECOMP_BUILD_PROFILE=release -DNESRECOMP_BUILD_INPUT_PATHS=OFF (no paths of this computer inside).
# DLL_DIR (Windows): the compiler's runtime DLLs; SDL2.dll comes from the engine. No game files go in: the check at the end stops on any.
set -euo pipefail
KIND="$1"; BUILD="$(cd "$2" && pwd)"; mkdir -p "$3"; OUT="$(cd "$3" && pwd)"; DLL="${4:-}"
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
VERSION="$(sed -n 's/^set(NESRECOMP_GAME_VERSION "\([^"]*\)".*/\1/p' "$ROOT/CMakeLists.txt")"
grep -q '^NESRECOMP_BUILD_PROFILE:[^=]*=release$' "$BUILD/CMakeCache.txt" || { echo "not a release build: $BUILD" >&2; exit 1; }
grep -q "^NESRECOMP_GAME_VERSION:[^=]*=$VERSION\$" "$BUILD/CMakeCache.txt" || { echo "$BUILD is not version $VERSION" >&2; exit 1; }
case "$KIND" in linux) EXE=MegaManNESRemix; NAME="MegaManNESRemix-$VERSION-linux-x64";; windows) EXE=MegaManNESRemix.exe; NAME="MegaManNESRemix-$VERSION-windows-x64";; *) echo "linux or windows" >&2; exit 1;; esac
T="$OUT/$NAME"; [ ! -e "$T" ] || { echo "$T is there already" >&2; exit 1; }
mkdir -p "$T/mods" "$T/licenses" "$T/roms" "$T/mm9" "$T/mm10"
cp "$BUILD/$EXE" "$T/"; cp -R "$BUILD/assets" "$BUILD/shader-presets" "$T/"; cp -R "$BUILD/mods/packages" "$T/mods/packages"
echo "Put your six Mega Man .nes files (USA) here." > "$T/roms/PUT YOUR NES GAMES HERE.txt"
echo "Put your unpacked Mega Man 9 files here: the folder 'game' and, beside it, the folder 'dlc'." > "$T/mm9/PUT MEGA MAN 9 HERE.txt"
echo "Put your unpacked Mega Man 10 files here: the folder 'game' and, beside it, the folder 'dlc'." > "$T/mm10/PUT MEGA MAN 10 HERE.txt"

L="$T/licenses"; cp "$ROOT/LICENSE" "$L/MegaManNESRemix-LICENSE.txt"; cp "$ROOT/PERMISSIONS.md" "$L/"; cp "$ROOT/nesrecomp/LICENSE" "$L/NESRecomp-LICENSE.txt"
cp "$ROOT/recomp-ui/LICENSE" "$L/recomp-ui-LICENSE.txt"; cp "$ROOT/recomp-ui/src/third_party/imgui/LICENSE.txt" "$L/ImGui-LICENSE.txt"
for d in "$ROOT"/nesrecomp/lib/*/ "$ROOT"/nesrecomp/external/shared-cores/*/; do [ -f "$d/LICENSE" ] && cp "$d/LICENSE" "$L/$(basename "$d")-LICENSE.txt"; done

if [ "$KIND" = linux ]; then
    strip "$T/$EXE"
    cat > "$T/play.sh" <<'S'
#!/bin/sh
# Starts the game with the folders beside this file (or MM_ROMS, MM9_DIR, MM10_DIR).
here="$(cd "$(dirname "$0")" && pwd)"
roms="${MM_ROMS:-$here/roms}"; mm9="${MM9_DIR:-$here/mm9}"; mm10="${MM10_DIR:-$here/mm10}"
for f in "$roms"/*"Mega Man 6"*.nes "$roms"/*"Mega Man 6"*.NES; do
    [ -f "$f" ] && exec "$here/MegaManNESRemix" "$f" --mm-rom-dir "$roms" --mm9-dir "$mm9" --mm10-dir "$mm10" "$@"
done
echo "No Mega Man 6 file in $roms. Put your six .nes files there; the name must contain \"Mega Man 6\"." >&2
exit 1
S
    chmod +x "$T/play.sh" "$T/$EXE"
else
    cp "$ROOT/nesrecomp/runner/external/SDL2/lib/x64/SDL2.dll" "$T/"; cp "$ROOT/nesrecomp/runner/external/SDL2/COPYING.txt" "$L/SDL2-COPYING.txt"
    for f in libgcc_s_seh-1.dll 'libstdc++-6.dll' libwinpthread-1.dll; do cp "$DLL/$f" "$T/"; done
    { cat <<'S'
@echo off
rem Starts the game with the folders beside this file.
cd /d "%~dp0"
for %%f in ("roms\*Mega Man 6*.nes") do (
  start "" "MegaManNESRemix.exe" "%%f" --mm-rom-dir roms --mm9-dir mm9 --mm10-dir mm10
  exit /b
)
echo No Mega Man 6 file in the folder "roms". Put your six .nes files there.
echo The name must contain "Mega Man 6".
pause
S
    } | sed 's/$/\r/' > "$T/Play.bat"
fi
START=play.sh; [ "$KIND" = windows ] && START=Play.bat
{ cat <<S
Mega Man NES Remix $VERSION

1. Put your own copies of the six NES games (USA, .nes) in the folder "roms". The name of the sixth must contain "Mega Man 6".
2. Put your own unpacked Mega Man 9 and Mega Man 10 files (USA, WiiWare) in "mm9" and "mm10": the folder "game", and beside it "dlc"
   with all the downloads.
3. Start $START. If anything is missing, the game says what.

No game files are included, and none can be shared.
Saves and settings are kept in this folder.
S
  [ "$KIND" = linux ] && echo "Needs the libraries SDL2, FreeType and HarfBuzz (Debian and Ubuntu: libsdl2-2.0-0 libfreetype6 libharfbuzz0b)."
  cat <<S

Controls and help: https://github.com/visions85/MegaManNESRemix
Mega Man belongs to Capcom. This is a free fan project, not made, approved or supported by Capcom.
S
} > "$T/README.txt"
[ "$KIND" = windows ] && sed -i 's/$/\r/' "$T/README.txt"

BAD="$(find "$T" \( -iname '*.nes' -o -iname 'st??.bin' -o -iname '*.dol' -o -iname '*.brsar' -o -iname '*.wad' -o -iname '*.progress' -o -iname 'config.ini' \) -print)"
[ -z "$BAD" ] || { echo "must not be shared: $BAD" >&2; exit 1; }
if grep -rqaE "/home/[a-z]|/Users/[a-z]" "$T"; then echo "a path of this computer is inside:" >&2; grep -rlaE "/home/[a-z]|/Users/[a-z]" "$T" >&2; exit 1; fi
cd "$OUT"
if [ "$KIND" = linux ]; then tar --owner=0 --group=0 -czf "$NAME.tar.gz" "$NAME"; ls -la "$NAME.tar.gz"
else rm -f "$NAME.zip"; python3 -c "import shutil,sys; shutil.make_archive(sys.argv[1],'zip','.',sys.argv[1])" "$NAME"; ls -la "$NAME.zip"; fi
