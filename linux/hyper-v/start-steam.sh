#!/bin/sh
# Scope the unattended setup dialog handler to Steam and its children.
PATH="/opt/rats/steam-tools:$PATH" exec /usr/games/steam "$@"
