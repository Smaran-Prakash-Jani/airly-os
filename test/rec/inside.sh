#!/bin/bash
set -e
cd /src; PARTS="glass wobble"; [ -d test/new ] || git config --global --add safe.directory /src
components/install-build-deps.sh glass wobble dock > /out/deps.log 2>&1 || { tail -20 /out/deps.log; exit 1; }
for p in test/rec $(cat test/build.txt 2>/dev/null); do
  cmake -S $p -B /b/$(basename $p) -G Ninja -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX=/usr >/out/cmake.log && cmake --build /b/$(basename $p)
done
cp -a system_files/. /; for p in parts/*; do cp -a $p/. /; done
DESTDIR= cmake --install /b/rec
set +e
/test/rec/run.sh old
if [ -s test/build.txt ]; then for p in $(cat test/build.txt); do cmake --install /b/$(basename $p); done; /test/rec/run.sh new; fi
chmod -R a+rwX /out
