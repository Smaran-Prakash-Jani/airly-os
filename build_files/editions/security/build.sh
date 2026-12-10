#!/bin/bash
# Airly OS Security: the Airly desktop plus the tools for penetration testing and bug bounties.
# Fedora's own packages first, then the tools build-tools.sh compiled from pinned releases.
set -euxo pipefail
here="$(dirname "$0")"
dnf5 -y install --setopt=install_weak_deps=False $(grep -v '^#' "${here}/packages.txt")
cp -a /ctx/edition-tools/. /
cp -a "${here}/files/." /
