#!/usr/bin/env bash
# First boot of the installed Ubuntu guest. Safe to rerun after a failed step.
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive
cd /opt/rats
state=/var/lib/rats
install -d "$state"
kernel=$(uname -r)
dpkg --add-architecture i386
apt-get -o Acquire::Retries=3 update
apt-get -o DPkg::Lock::Timeout=300 -o Acquire::Retries=3 install -y \
    steam-installer mesa-vulkan-drivers mesa-vulkan-drivers:i386 libgl1-mesa-dri:i386 \
    dkms build-essential "linux-headers-$kernel" linux-tools-virtual \
    curl ca-certificates git vulkan-tools mesa-utils unzip xauth x11-utils vim

chmod 0755 /opt/rats/start-steam.sh /opt/rats/steam-tools/zenity
runuser -u tester -- bash /opt/rats/install-steam.sh
usermod -aG video,render tester
if ! grep -qx 'AutomaticLogin=tester' /etc/gdm3/custom.conf; then
    sed -i '/^\[daemon\]/a AutomaticLoginEnable=true\nAutomaticLogin=tester' /etc/gdm3/custom.conf
fi
ln -sfn /opt/rats/rig.sh /usr/local/bin/rats-rig
runuser -u tester -- rats-rig --help > /dev/null
tar --no-same-owner -xzf driver.tar.gz -C /usr/lib
# NVIDIA loads its compiler from this absolute directory. Keep the package
# layout too: DXCore asks for the UMD under its Windows DriverStore basename.
for lib in /usr/lib/wsl/drivers/*/*.so*; do
    ln -sfn "$lib" "/usr/lib/wsl/lib/$(basename "$lib")"
done
printf '/usr/lib/wsl/lib\n' > /etc/ld.so.conf.d/rats-gpu.conf
ldconfig
bash /opt/rats/install-dxg.sh
bash /opt/rats/install-vulkan.sh
printf 'pci_hyperv\ndxgkrnl\n' > /etc/modules-load.d/rats-gpu.conf
# Permit the desktop user to open the paravirtual device.
echo 'KERNEL=="dxg", GROUP="render", MODE="0660"' > /etc/udev/rules.d/70-rats-dxg.rules
touch "$state/configured"
systemctl --no-block reboot
