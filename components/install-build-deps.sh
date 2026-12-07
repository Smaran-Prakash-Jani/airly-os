#!/usr/bin/bash
# Installs the build tools for the given parts, e.g. `install-build-deps.sh glass dock`.
#
# Each -devel package whose library is already installed is pinned to that library's exact
# version. Our parts are compiled against the very KDE and Qt builds the image ships, never against
# a newer update, which could stop a plugin or the dock from loading.
set -euo pipefail

here="$(dirname "$(realpath "$0")")"
packages=()
while read -r dep; do
    [[ -n "${dep}" ]] || continue
    library="${dep%-devel}"
    if [[ "${library}" != "${dep}" ]] && version="$(rpm -q --queryformat '%{VERSION}-%{RELEASE}' "${library}" 2>/dev/null)"; then
        packages+=("${dep}-${version}")
    else
        packages+=("${dep}")
    fi
done < <(for part in "$@"; do cat "${here}/${part}/build-deps.txt"; done | sort -u)

printf 'Installing: %s\n' "${packages[*]}"
dnf5 -y install --setopt=install_weak_deps=0 "${packages[@]}"
