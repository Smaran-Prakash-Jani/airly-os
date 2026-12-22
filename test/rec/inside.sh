#!/bin/bash
set -e
mkdir -p /var/roothome /var/log /var/cache /var/tmp /var/lib; export HOME=/var/roothome
cd /src
components/install-build-deps.sh glass wobble dock > /out/deps.log 2>&1 || { tail -20 /out/deps.log; exit 1; }
make() { cmake -S $1 -B /b/$(basename $1) -G Ninja -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX=/usr >/out/cmake.log && cmake --build /b/$(basename $1); }
make test/rec
( for p in $(cat test/build.txt 2>/dev/null); do make $p || touch /out/broken; done ) > /out/build.log 2>&1 &
cp -a system_files/. /; for p in parts/*; do cp -a $p/. /; done
cmake --install /b/rec
wait; grep -E "error|FAILED" -A4 /out/build.log | head -60
set +e
/test/rec/run.sh old
if [ -s test/build.txt ] && [ ! -e /out/broken ]; then for p in $(cat test/build.txt); do cmake --install /b/$(basename $p); done; /test/rec/run.sh new; fi
chmod -R a+rwX /out
