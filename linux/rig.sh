#!/usr/bin/env bash
# R.A.T.S. Test Rig for Linux: puts BepInEx and Keel into Sea Power under Steam Proton, checks and undoes it.
#   ./rig.sh status     what is installed, what is missing
#   ./rig.sh install    BepInEx 5.4.23.2 (official zip, hash checked) + Keel's starter file
#   ./rig.sh restore    takes both out again (your BepInEx folder is moved aside, not deleted)
# Subscribe to Keel on the Workshop and start the game once before "install".
# Steam's launch option cannot be set from outside while Steam runs; the script prints the line to paste.
set -euo pipefail

APPID=1286220
KEEL_ID=3835527459
BEPINEX_VER=5.4.23.2
BEPINEX_ZIP="BepInEx_win_x64_${BEPINEX_VER}.zip"
BEPINEX_URL="https://github.com/BepInEx/BepInEx/releases/download/v${BEPINEX_VER}/${BEPINEX_ZIP}"
# the same pin KeelSetup.exe checks on Windows
BEPINEX_SHA256=f752ce4e838f4c305b9da1404b6745f2cff23b8bfd494f79f0c84d0a01f59b46
LAUNCH_OPTION='WINEDLLOVERRIDES="winhttp=n,b" %command%'

say()  { printf '%-14s %s\n' "$1" "$2"; }
die()  { echo "rig: $*" >&2; exit 1; }

[ "$(id -u)" -ne 0 ] || die "run as your own user, not root: Steam's files belong to you"

# Steam lives in one of these, depending on the distro and on Flatpak
steam_roots() {
    for d in "$HOME/.steam/steam" "$HOME/.local/share/Steam" "$HOME/.var/app/com.valvesoftware.Steam/.local/share/Steam"; do
        [ -f "$d/steamapps/libraryfolders.vdf" ] && readlink -f "$d"
    done | sort -u
}

# every library folder Steam knows, from libraryfolders.vdf ("path" lines)
libraries() {
    local root
    for root in $(steam_roots); do
        echo "$root"
        sed -n 's/^[[:space:]]*"path"[[:space:]]*"\(.*\)"[[:space:]]*$/\1/p' "$root/steamapps/libraryfolders.vdf"
    done | sort -u
}

find_game() {
    local lib
    while IFS= read -r lib; do
        if [ -f "$lib/steamapps/common/Sea Power/Sea Power.exe" ]; then
            GAME="$lib/steamapps/common/Sea Power"
            return 0
        fi
    done < <(libraries)
    return 1
}

find_keel() {
    local lib
    while IFS= read -r lib; do
        local d="$lib/steamapps/workshop/content/$APPID/$KEEL_ID"
        if [ -f "$d/copy-to-BepInEx-plugins/SeaPowerKeel.Stub.dll" ]; then KEEL="$d"; return 0; fi
    done < <(libraries)
    return 1
}

# the launch option sits in localconfig.vdf of each Steam user; a line with the override is a good sign
launch_option_set() {
    local root
    for root in $(steam_roots); do
        grep -qs 'winhttp=n,b' "$root"/userdata/*/config/localconfig.vdf && return 0
    done
    return 1
}

unzip_to() {
    if command -v unzip >/dev/null; then unzip -oq "$1" -d "$2"
    elif command -v bsdtar >/dev/null; then bsdtar -xf "$1" -C "$2"
    elif command -v python3 >/dev/null; then python3 -I -m zipfile -e "$1" "$2"
    else die "need unzip, bsdtar or python3 to unpack BepInEx"; fi
}

cmd_status() {
    if find_game; then say "game" "$GAME"; else say "game" "NOT FOUND (installed through Steam?)"; fi
    if find_keel; then say "Keel item" "$KEEL"; else say "Keel item" "missing: subscribe on the Workshop, start the game once"; fi
    if [ -n "${GAME:-}" ]; then
        [ -f "$GAME/winhttp.dll" ] && [ -d "$GAME/BepInEx/core" ] && say "BepInEx" "yes" || say "BepInEx" "no"
        [ -f "$GAME/BepInEx/plugins/SeaPowerKeel.Stub.dll" ] && say "Keel starter" "yes" || say "Keel starter" "no"
        [ -f "$GAME/BepInEx/patchers/SeaPowerKeel.Patcher.dll" ] && say "Keel takeover" "yes" || say "Keel takeover" "not yet (Keel adds it at the first start)"
        [ -f "$GAME/BepInEx/LogOutput.log" ] && say "last log" "$(grep -c '^\[Error' "$GAME/BepInEx/LogOutput.log" || true) error line(s) in BepInEx/LogOutput.log"
    fi
    if launch_option_set; then say "launch option" "set"; else say "launch option" "NOT SET: Steam > Sea Power > Properties > Launch Options: $LAUNCH_OPTION"; fi
}

cmd_install() {
    find_game || die "Sea Power not found in any Steam library"
    find_keel || die "Keel not found: subscribe on the Workshop, start the game once, then run this again"
    if [ -d "$GAME/BepInEx/core" ] && [ -f "$GAME/winhttp.dll" ]; then
        say "BepInEx" "already there, kept"
    else
        # global, so the EXIT trap still sees it after the function returned
        RIG_TMP=$(mktemp -d)
        trap 'rm -rf "$RIG_TMP"' EXIT
        say "BepInEx" "downloading $BEPINEX_ZIP"
        curl -fsSL "$BEPINEX_URL" -o "$RIG_TMP/$BEPINEX_ZIP"
        echo "$BEPINEX_SHA256  $RIG_TMP/$BEPINEX_ZIP" | sha256sum -c --quiet - || die "BepInEx download does not match the pinned hash: nothing installed"
        ls -A "$GAME" | sort > "$RIG_TMP/before"
        unzip_to "$RIG_TMP/$BEPINEX_ZIP" "$GAME"
        # note which top-level files the zip added, so restore takes exactly those away again
        ls -A "$GAME" | sort | comm -13 "$RIG_TMP/before" - | grep -vx 'BepInEx' > "$GAME/BepInEx/rig-added-files.txt" || true
        say "BepInEx" "installed"
    fi
    mkdir -p "$GAME/BepInEx/plugins"
    cp -f "$KEEL/copy-to-BepInEx-plugins/SeaPowerKeel.Stub.dll" "$GAME/BepInEx/plugins/"
    say "Keel starter" "copied"
    echo
    echo "Then start the game from Steam, switch Keel on in Mods, restart once. Ctrl+Shift+K shows Keel's report."
}

cmd_restore() {
    find_game || die "Sea Power not found in any Steam library"
    rm -f "$GAME/BepInEx/plugins/SeaPowerKeel.Stub.dll" "$GAME/BepInEx/patchers/SeaPowerKeel.Patcher.dll"
    say "Keel" "starter and takeover removed"
    if [ -d "$GAME/BepInEx" ]; then
        # moved, not deleted: other mods' settings and logs may live in there
        local aside="$GAME/BepInEx.rig-off-$(date +%Y%m%d-%H%M%S)" f
        if [ -f "$GAME/BepInEx/rig-added-files.txt" ]; then
            while IFS= read -r f; do [ -n "$f" ] && rm -f "$GAME/$f"; done < "$GAME/BepInEx/rig-added-files.txt"
        else
            # BepInEx came from somewhere else: take only its loader files, never a file the game might own
            # changelog.txt is BepInEx's too: the game ships none
            rm -f "$GAME/winhttp.dll" "$GAME/doorstop_config.ini" "$GAME/.doorstop_version" "$GAME/changelog.txt"
        fi
        mv "$GAME/BepInEx" "$aside"
        say "BepInEx" "moved to $(basename "$aside")"
    fi
}

# Steam rewrites localconfig.vdf when it closes, so the option can only be written while Steam is not running
# by process name only: -f would also match any command line that merely mentions steamwebhelper
steam_running() { pgrep -x steam >/dev/null || pgrep -x steamwebhelper >/dev/null; }

set_launch_option() {
    local mode="$1"
    if steam_running; then
        echo "Steam is running: close it (Steam > Exit), then run this again, or do it by hand:"
        if [ "$mode" = set ]; then
            echo "  Steam > Sea Power > Properties > Launch Options: $LAUNCH_OPTION"
        else
            echo "  Steam > Sea Power > Properties > Launch Options: empty the box"
        fi
        return 1
    fi
    command -v python3 >/dev/null || die "python3 is needed to write Steam's settings"
    # shellcheck disable=SC2046
    python3 -I "$(dirname "$(readlink -f "$0")")/launch_option.py" "$mode" $(steam_roots)
}

case "${1:-status}" in
    status)  cmd_status ;;
    install) cmd_install; echo; set_launch_option set || true ;;
    restore) cmd_restore; set_launch_option unset || true ;;
    launch-option) set_launch_option set ;;
    *) die "usage: $0 status|install|restore|launch-option" ;;
esac
