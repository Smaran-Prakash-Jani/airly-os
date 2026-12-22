#!/bin/bash
# run.sh <name>: records the session with whichever parts are installed
export NAME=$1 HOME=/var/roothome XDG_RUNTIME_DIR=/tmp/rt LIBGL_ALWAYS_SOFTWARE=1 QT_FORCE_STDERR_LOGGING=1 SHELL=/bin/bash
export XDG_DATA_DIRS=/usr/local/share:/usr/share QT_PLUGIN_PATH=
mkdir -p -m700 $XDG_RUNTIME_DIR /out; rm -rf /var/roothome/.config /var/roothome/.cache /var/roothome/.local/share/k*
rm -f /usr/share/dbus-1/services/org.bluez.obex.service; kwriteconfig6 --file kdeglobals --group KDE --key AnimationDurationFactor 4
timeout 300 env KWIN_EFFECTS_FORCE_ANIMATIONS=1 LC_ALL=C.UTF-8 dbus-run-session -- kwin_wayland --virtual --width ${W:-1280} --height ${H:-800} --scale ${S:-1} --no-lockscreen --no-global-shortcuts --exit-with-session "/test/rec/session.sh" > /out/$NAME-kwin.log 2>&1
tail -5 /out/$NAME-kwin.log; test -e /out/$NAME.done
