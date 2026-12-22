#!/bin/bash
set -e
mkdir -p /var/roothome /var/log /var/cache /var/tmp /var/lib; export HOME=/var/roothome
cd /src
components/install-build-deps.sh glass wobble dock > /out/deps.log 2>&1 || { tail -20 /out/deps.log; exit 1; }
make() { cmake -S $1 -B /b/$(basename $1) -G Ninja -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX=/usr >/out/cmake.log && cmake --build /b/$(basename $1); }
dnf5 -y install dbus-daemon qt6-qttools >> /out/deps.log 2>&1
make test/rec
( [ $1 = old ] || for p in $(cat test/build.txt); do make $p || touch /out/broken; done ) > /out/build.log 2>&1 &
cp -a system_files/. /; for p in parts/*; do cp -a $p/. /; done
cmake --install /b/rec
wait; grep -E "error|FAILED" -A4 /out/build.log | head -60
set +e
if [ $1 != old ]; then [ -e /out/broken ] && exit 1; for p in $(cat test/build.txt); do cmake --install /b/$(basename $p); done; cp -a test/system_files/. /; grep -A2 Effect-slide /etc/xdg/kwinrc; fi
[ $1 = new150 ] && export S=1.5 W=1280 H=800 LX=640 LY=142
sed -i "s/^const slideTime = 650;/const slideTime = 2600;/; s/^const slideTime = 1100;/const slideTime = 4400;/" /usr/share/kwin/scripts/airly-fullscreen/contents/code/main.js; grep "^const slideTime" /usr/share/kwin/scripts/airly-fullscreen/contents/code/main.js
/test/rec/run.sh $1
chmod -R a+rwX /out
