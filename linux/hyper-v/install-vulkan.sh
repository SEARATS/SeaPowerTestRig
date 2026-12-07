#!/usr/bin/env bash
# Ubuntu ships Mesa's D3D12 OpenGL driver. Build the 64-bit Dozen Vulkan ICD
# separately when it is absent, leaving Ubuntu's graphics libraries in place.
set -euo pipefail
for manifest in /usr/{local/,}share/vulkan/icd.d/dzn_icd{,.x86_64}.json; do
    if [[ -r $manifest ]]; then exit 0; fi
done
export DEBIAN_FRONTEND=noninteractive
apt-get -o DPkg::Lock::Timeout=300 install -y --no-install-recommends \
    meson ninja-build pkg-config bison flex glslang-tools python3-mako python3-yaml \
    python3-packaging libdrm-dev libexpat1-dev libzstd-dev zlib1g-dev \
    libxcb1-dev libxcb-dri3-dev libxcb-present-dev libxcb-shm0-dev \
    libxcb-sync-dev libxcb-randr0-dev libxshmfence-dev libx11-xcb-dev libxrandr-dev \
    libwayland-dev wayland-protocols libdisplay-info-dev libudev-dev
work=/var/cache/rats/mesa
mkdir -p "$work"
cd "$work"
if [[ ! -f mesa-26.1.0/meson.build ]]; then
    curl -fL --retry 3 https://archive.mesa3d.org/mesa-26.1.0.tar.xz -o mesa.tar.xz
    echo 'a5095e6dc2986c78f0cef4c5555dc803e93b6bfe5670e991f9e8bd49395bae19  mesa.tar.xz' | sha256sum -c
    tar -xf mesa.tar.xz
fi
meson setup build mesa-26.1.0 --prefix=/usr/local --buildtype=release \
    -Dvulkan-drivers=microsoft-experimental -Dgallium-drivers= -Dplatforms=x11,wayland \
    -Dglx=disabled -Degl=disabled -Dgbm=disabled -Dllvm=disabled \
    -Dopengl=false -Dgles1=disabled -Dgles2=disabled -Dbuild-tests=false
meson compile -C build
meson install -C build
ldconfig
