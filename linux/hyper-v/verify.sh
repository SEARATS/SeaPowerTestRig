#!/usr/bin/env bash
# Run in a terminal on the VMConnect desktop to exercise the actual display.
set -euo pipefail
test -e /var/lib/rats/configured || { echo "Check journalctl -u rats-firstboot first"; exit 1; }
test -c /dev/dxg || { echo "GPU partition device /dev/dxg is missing"; exit 1; }
command -v steam
steam=$HOME/.steam/debian-installation
tool=$steam/compatibilitytools.d/GE-Proton11-16-x86_64
test -x "$tool/proton"
gl=$(GALLIUM_DRIVER=d3d12 "$tool/SteamLinuxRuntime_4/run" -- sh -ec \
    'export LD_LIBRARY_PATH=/usr/lib/wsl/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}; exec /run/host/usr/bin/glxinfo -B')
echo "$gl"
grep -Eiq 'OpenGL renderer string:.*D3D12.*(NVIDIA|Radeon|AMD)' <<< "$gl"
icd=$(find /usr/share/vulkan/icd.d /usr/local/share/vulkan/icd.d -iname '*dzn*.json' ! -iname '*i686*' ! -iname '*i386*' -print -quit 2>/dev/null || true)
[[ -n $icd ]] || { echo "The D3D12 Vulkan driver (Dozen) is missing"; exit 1; }
export VK_DRIVER_FILES="$icd"
summary=$(vulkaninfo --summary)
echo "$summary"
grep -Ei 'deviceName.*(NVIDIA|Radeon|AMD)' <<< "$summary" | grep -Eiv 'llvmpipe|lavapipe|basic render'
vkcube --wsi xcb --width 800 --height 600 --c 600
