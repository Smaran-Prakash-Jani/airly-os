#!/bin/bash
# Turns the Airly OS desktop into one of its editions. Called by build.sh near the end, with
# EDITION = security | ai | ultra (the base edition skips this). Ultra is Security and AI together.
set -euxo pipefail
edition="$1"
here="$(dirname "$0")"
case "${edition}" in
    security) "${here}/security/build.sh" ;;
    ultra) "${here}/security/build.sh" ;;   # + ai/build.sh once the AI edition exists
    *) echo "unknown edition: ${edition}" >&2; exit 1 ;;
esac

names=(security "Security") ; [[ "${edition}" == ultra ]] && names=(ultra "Ultra")
sed -i \
    -e "s|^NAME=.*|NAME=\"Airly OS ${names[1]}\"|" \
    -e "s|^PRETTY_NAME=.*|PRETTY_NAME=\"Airly OS ${names[1]} ${AIRLY_VERSION}\"|" \
    -e "s|^VARIANT=.*|VARIANT=\"${names[1]}\"|" \
    /usr/lib/os-release
echo "AIRLY_EDITION=${names[0]}" >>/usr/lib/os-release
