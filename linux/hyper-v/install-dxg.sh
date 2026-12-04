#!/usr/bin/env bash
# Package Microsoft's GPU-P guest driver for Ubuntu's generic kernel using DKMS.
set -euo pipefail
kernel=$(uname -r)
if modinfo -k "$kernel" dxgkrnl >/dev/null 2>&1; then exit 0; fi
revision=4ee82e228f384c4335f6b2048af72d6956f74c21
version=6.18-4ee82e2
src=/usr/src/dxgkrnl-$version
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
git -C "$work" init -q
git -C "$work" remote add origin https://github.com/microsoft/WSL2-Linux-Kernel.git
git -C "$work" sparse-checkout set --no-cone /drivers/hv/dxgkrnl /include/uapi/misc/d3dkmthk.h
git -C "$work" fetch --depth=1 --filter=blob:none origin "$revision"
git -C "$work" checkout -q --detach FETCH_HEAD
curl -fsSL --retry 3 https://raw.githubusercontent.com/staralt/dxgkrnl-dkms/02565c968e19af86d84fe074d9fba8f059af65a2/linux-msft-wsl-5.15.y/0001-Add-a-gpu-pv-support.patch -o "$work/gpu-p.patch"
git -C "$work" apply "$work/gpu-p.patch"
mkdir -p "$src"
cp -a "$work/drivers/hv/dxgkrnl/." "$src/"
cp -a "$work/include" "$src/"
sed -i 's/$(CONFIG_DXGKRNL)/m/' "$src/Makefile"
echo 'ccflags-y += -I$(src)/include -D_MAIN_KERNEL_ -include linux/vmalloc.h' >> "$src/Makefile"
cat > "$src/dkms.conf" <<EOF
PACKAGE_NAME="dxgkrnl"
PACKAGE_VERSION="$version"
BUILT_MODULE_NAME="dxgkrnl"
DEST_MODULE_LOCATION="/kernel/drivers/hv/dxgkrnl"
AUTOINSTALL="yes"
EOF
dkms install -m dxgkrnl -v "$version" -k "$kernel"
modinfo -k "$kernel" dxgkrnl >/dev/null
