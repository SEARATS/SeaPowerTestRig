#!/usr/bin/env bash
# Run as the desktop user so all Steam files, downloads and settings belong to them.
set -euo pipefail
state=$HOME/.cache/rats
mkdir -p "$state"
# A local Proton build is available even before the first Steam account signs in.
version=GE-Proton11-16
tool=$version-x86_64
steam=$HOME/.steam/debian-installation
compat=$steam/compatibilitytools.d
mkdir -p "$steam"
# Seed the client with the same Valve bootstrap archive and checksum used by
# Ubuntu's steam-installer. Its normal launcher then handles client updates.
if [[ ! -f "$state/client-seeded" || ! -x "$steam/steam.sh" ]]; then
    curl -fL --retry 3 https://repo.steampowered.com/steam/archive/beta/steam_1.0.0.85.tar.gz -o "$state/steam.tar.gz"
    echo "7f2d374a2fb413ced5b8125151456219d918a255872b4bb77016cbccf38bb7f1  $state/steam.tar.gz" | sha256sum -c
    tar -xOzf "$state/steam.tar.gz" steam-launcher/bootstraplinux_ubuntu12_32.tar.xz |
        tar -xJf - -C "$steam"
    touch "$state/client-seeded"
fi
if [[ ! -f "$state/$version-installed" || ! -x "$compat/$tool/proton" ]]; then
    mkdir -p "$compat"
    archive="$state/$version.tar.gz"
    curl -fL --retry 3 "https://github.com/GloriousEggroll/proton-ge-custom/releases/download/$version/$version-x86_64.tar.gz" -o "$archive"
    echo "dc417e33fe61216e69bae03bea13cc0dba6296909c4ebfd8b165ce62f01cdf6d  $archive" | sha256sum -c
    tar -xzf "$archive" -C "$compat"
    test -x "$compat/$tool/proton"
    touch "$state/$version-installed"
    rm -f "$archive"
fi
# Keep Valve's runtime with this local tool. Steam may replace files in its
# managed depots, including the filesystem description used to start games.
runtime=$compat/$tool/SteamLinuxRuntime_4
if [[ ! -f "$state/runtime4-installed" || ! -x "$runtime/_v2-entry-point" ]]; then
    curl -fL --retry 3 https://repo.steampowered.com/steamrt4/images/4.0.20261021.265997/SteamLinuxRuntime_4.tar.xz -o "$state/steamrt4.tar.xz"
    echo "aa9dd1aab2173e65b631faae34b85e2c17fe323d941013154ddd2e1dce8a0910  $state/steamrt4.tar.xz" | sha256sum -c
    tar --no-same-owner -xJf "$state/steamrt4.tar.xz" -C "$compat/$tool"
    test -x "$runtime/_v2-entry-point"
    touch "$state/runtime4-installed"
    rm -f "$state/steamrt4.tar.xz"
fi
# Pressure-vessel constructs /usr from this manifest. DXCore and the vendor
# compiler open their drivers at /usr/lib/wsl even inside the game container.
tree=$runtime/steamrt4_platform_4.0.20261021.265997/usr-mtree.txt.gz
if ! zgrep -qxF './lib/wsl type=link link=/run/host/usr/lib/wsl' "$tree"; then
    { gzip -dc "$tree"; echo './lib/wsl type=link link=/run/host/usr/lib/wsl'; } | gzip -n > "$tree.new"
    mv "$tree.new" "$tree"
fi
install -m 0755 /opt/rats/run-proton.sh "$compat/$tool/run-proton.sh"
cat > "$compat/$tool/toolmanifest.vdf" <<'EOF'
"manifest"
{
    "version" "2"
    "commandline" "/run-proton.sh %verb%"
    "use_sessions" "1"
    "compatmanager_layer_name" "proton"
}
EOF
install -m 0644 /opt/rats/user_settings.py "$compat/$tool/user_settings.py"
mkdir -p "$steam/config" "$HOME/.local/share/rats"
if [[ ! -e "$steam/config/config.vdf" ]]; then
    # Set the per-game Proton selection in this fresh library before Steam starts.
    printf '"InstallConfigStore" { "Software" { "Valve" { "Steam" { "CompatToolMapping" { "1286220" { "name" "%s" "config" "" "priority" "250" } } } } } }\n' "$tool" \
        > "$steam/config/config.vdf"
fi
user_rig=$HOME/.local/share/rats
install -m 0755 /opt/rats/rig.sh "$user_rig/rig.sh"
curl -fL --retry 3 https://github.com/BepInEx/BepInEx/releases/download/v5.4.23.2/BepInEx_win_x64_5.4.23.2.zip -o "$state/bepinex.zip"
echo "f752ce4e838f4c305b9da1404b6745f2cff23b8bfd494f79f0c84d0a01f59b46  $state/bepinex.zip" | sha256sum -c
install -m 0644 "$state/bepinex.zip" "$user_rig/bepinex.zip"
mkdir -p "$HOME/.config/autostart" "$HOME/.config/gnome-initial-setup"
echo yes > "$HOME/.config/gnome-initial-setup-done"
touch "$HOME/.config/gnome-initial-setup/upgrade-26.04-done"
cat > "$HOME/.config/autostart/rats-steam.desktop" <<'EOF'
[Desktop Entry]
Type=Application
Name=Steam
Exec=/opt/rats/start-steam.sh
EOF

desktop=$(xdg-user-dir DESKTOP)
mkdir -p "$desktop" "$steam/steamapps"
if [[ ! "$desktop/SteamApps" -ef "$steam/steamapps" ]]; then
    ln -sT -- "$steam/steamapps" "$desktop/SteamApps"
fi
