#!/usr/bin/env bash
# Read-only probe, run as tester via SSH. Emit one status per sample.
set -eu
export LC_ALL=C
if systemctl is-failed --quiet rats-firstboot.service; then
    echo failed
elif [[ ! -f /var/lib/rats/configured ]]; then
    echo provisioning
else
    # SSH and the graphical session have separate environments. Only import
    # the two X11 settings we need, without evaluating shell text.
    while IFS='=' read -r key value; do
        case "$key" in DISPLAY|XAUTHORITY) export "$key=$value" ;; esac
    done < <(systemctl --user show-environment 2>/dev/null)
    windows=$(xwininfo -root -tree 2>/dev/null || true)
    while read -r id; do
        if xwininfo -id "$id" 2>/dev/null | grep -Fq 'Map State: IsViewable'; then
            echo ready
            exit 0
        fi
    done < <(awk '/"Sign in to Steam": \("steamwebhelper" "steam"\)/ {print $1}' <<< "$windows")
    if pgrep -u "$(id -u)" -x steam >/dev/null || [[ -s "$HOME/.steam/debian-installation/logs/bootstrap_log.txt" ]]; then
        echo steam
    else
        echo desktop
    fi
fi
