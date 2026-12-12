#!/usr/bin/bash
# Installs the build tools for the given parts, e.g. `install-build-deps.sh glass dock`.
#
# Each -devel package whose library is already installed is pinned to that library's exact
# version. Our parts are compiled against the very KDE and Qt builds the image ships, never against
# a newer update, which could stop a plugin or the dock from loading.
set -euo pipefail

here="$(dirname "$(realpath "$0")")"

# First the same update build.sh gives the image: every Fedora update but the kernel's. Fedora's
# update repo keeps only the newest build of each package, so when it moves past the base image
# (a new Qt, say) the old -devel builds are gone; after this the image and the -devel packages
# are the same builds again. Once the base image has caught up, this changes nothing.
dnf5 -y upgrade --exclude='kernel*,kmod-*,akmod*'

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
