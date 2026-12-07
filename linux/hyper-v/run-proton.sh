#!/bin/sh
# Invoke the pinned Steam Linux Runtime with the same verb Steam gives Proton.
set -eu
tool=$(dirname "$(readlink -f "$0")")
exec "$tool/SteamLinuxRuntime_4/_v2-entry-point" --verb="$1" -- \
    sh -c 'export LD_LIBRARY_PATH=/usr/lib/wsl/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}; exec "$@"' \
    sh "$tool/proton" "$@"
