#!/bin/bash
# Runs inside the test session (kwin_wayland starts it).
export QT_QPA_PLATFORM=wayland XDG_CURRENT_DESKTOP=KDE KDE_FULL_SESSION=true KDE_SESSION_VERSION=6 XDG_SESSION_TYPE=wayland
O=/out/$NAME; mkdir -p $O
rec() { qdbus-qt6 org.kde.KWin /Rec org.airlyos.Rec.$1 "${@:2}"; }
dbus-update-activation-environment --all >/dev/null 2>&1
kglobalacceld >/dev/null 2>&1 & /usr/libexec/kglobalacceld >/dev/null 2>&1 &
for i in $(seq 40); do rec windows >/dev/null 2>&1 && break; sleep .25; done
plasmashell > $O/plasmashell.log 2>&1 &
sleep 9
airly-dock > $O/dock.log 2>&1 & sleep 3
qdbus-qt6 org.kde.KWin /Effects org.kde.kwin.Effects.loadedEffects > $O/effects.txt
if [ -n "$S" ]; then kscreen-doctor -o | head -20; kscreen-doctor output.1.scale.$S; sleep 3; fi
echo "SCALE ($NAME): $(rec scale)" | tee $O/scale.txt; [ -z "$S" ] || rec scale | grep -q "^$S" || { echo "wrong scale"; pkill -x kwin_wayland; exit 1; }
mkdir -p $HOME/d/{Music,Photos,Work,Letters}; touch $HOME/d/{a,b,c,d,e}.txt
dolphin --new-window $HOME/d > $O/dolphin.log 2>&1 & sleep 4
rec place dolphin 260 120 760 480; sleep 1
rec windows > $O/windows.txt
scene() { local n=$1 s=$2; shift 2; rec start; sleep .15; "$@"; sleep $s; echo "$n $(rec stop $O/$n) frames"; }
pkill plasma-welcome; sleep .5
scene full-in 5.5 rec fullScreen dolphin true
scene full-out 5.5 rec fullScreen dolphin false
scene fill-in 2 rec fill dolphin true;  sleep .5
scene fill-out 2 rec fill dolphin false; sleep .5
rec shot $O/rest-after-fill.png; sleep .5
scene minimise 2.5 rec minimise dolphin true; sleep .5
scene restore 2.5 rec minimise dolphin false; sleep .5
rec place dolphin 260 120 760 480; sleep .7; rec move 640 135; sleep .3
scene drag 2.5 rec drag 160 60 400 3; sleep .5
rec place dolphin 260 120 760 480; sleep .7; rec move 1022 602; sleep .3
rec shot $O/rest-after-drag.png; sleep .5
scene resize 2.5 rec drag 120 60 500 3; sleep .5
konsole > $O/konsole.log 2>&1 & sleep 4
rec place konsole 300 150 700 420; sleep 1
scene term-in 5.5 rec fullScreen konsole true
rec shot $O/full-screen.png; sleep .5
scene term-out 5.5 rec fullScreen konsole false
rec windows >> $O/windows.txt
# Launchpad: 40 apps that only note that they ran, then a new one is installed while it is running
A=$HOME/.local/share/applications; mkdir -p $A /tmp/ran; rm -f /tmp/ran/*
app() { printf '[Desktop Entry]\nType=Application\nName=000 %s\nIcon=%s\nExec=touch /tmp/ran/%s\n' "$1" "$2" "$1" > $A/zz-$1.desktop; }
for i in $(seq -w 0 39); do app T$i utilities-terminal; done; kbuildsycoca6 >/dev/null 2>&1; sleep 3
shown() { rec windows | grep -q "airly-dock.* 0,0 [0-9]*x\(800\|533\)"; }
want() { airly-dock --launchpad >/dev/null 2>&1 & for i in $(seq 30); do sleep .3; if shown; then [ $1 = open ] && break; else [ $1 = shut ] && break; fi; done; sleep 2; }
rec move 5 700; want open; want shut   # opened once, closed again
app T02b system-software-install; kbuildsycoca6 >/dev/null 2>&1; sleep 3
rec start; want open; scene_n=$(rec stop $O/launchpad); shown && echo "Launchpad is open"
rec move ${LX:-639} ${LY:-180}; sleep .5; rec start; rec press; sleep .1; rec release; sleep 4; rec stop $O/clicked; want open; rec start; sleep 1; rec move 9 690; sleep 1; rec stop $O/again
echo "LAUNCHPAD ($NAME): clicked the 4th icon, this ran: $(ls /tmp/ran)" | tee $O/launchpad.txt
kill %3 %4 2>/dev/null
qdbus-qt6 org.kde.KWin /KWin org.kde.KWin.killWindow >/dev/null 2>&1 &
touch /out/$NAME.done; sleep 1; pkill -x kwin_wayland
