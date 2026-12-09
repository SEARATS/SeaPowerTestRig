#!/usr/bin/env bash
# Stage a persistent NetworkManager profile on the existing guest. It activates on the next boot.
set -euo pipefail
address=$1 gateway=$2 dns=$3 mac=$4
iface=
for item in /sys/class/net/*; do
    if [[ $(<"$item/address") == "$mac" ]]; then iface=${item##*/}; break; fi
done
[[ -n $iface ]] || { echo 'Could not match the Hyper-V adapter MAC in Ubuntu.' >&2; exit 1; }
profile=SeaPowerTestRig
if ! nmcli connection show id "$profile" >/dev/null 2>&1; then
    nmcli connection add type ethernet ifname "$iface" con-name "$profile" connection.autoconnect no
fi
nmcli connection modify id "$profile" connection.interface-name "$iface" 802-3-ethernet.mac-address "$mac" \
    ipv4.method manual ipv4.addresses "$address/24" ipv4.gateway "$gateway" ipv4.dns "$dns" \
    ipv6.method disabled connection.autoconnect-priority 999 connection.autoconnect yes
