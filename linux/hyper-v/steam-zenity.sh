#!/bin/sh
# Steam pipes runtime pinning progress to an auto-closing Zenity dialog.
# On Ubuntu 26.04 the dialog can keep waiting after the producer has exited.
progress=false
setup=false
autoclose=false
nocancel=false
for argument do
    case "$argument" in
        --progress) progress=true ;;
        '--title=Steam setup') setup=true ;;
        --auto-close) autoclose=true ;;
        --no-cancel) nocancel=true ;;
    esac
done
if [ "$progress/$setup/$autoclose/$nocancel" = true/true/true/true ]; then
    exec cat >/dev/null
fi
exec /usr/bin/zenity "$@"
