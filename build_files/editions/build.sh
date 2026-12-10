#!/bin/bash
# Turns the Airly OS desktop into one of its editions. Called by build.sh near the end, with
# EDITION = kosmik | albye | ultra (the base edition, Airly OS, skips this).
#   kosmik  KosmiK Airly OS: security, penetration testing and bug bounties
#   albye   Albye Airly OS: the voice assistant, local and cloud models (to come)
#   ultra   Airly OS Ultra: KosmiK and Albye together, with the AI coding tools
set -euxo pipefail
edition="$1"
here="$(dirname "$0")"
case "${edition}" in
    kosmik) "${here}/kosmik/build.sh" ;;
    ultra) "${here}/kosmik/build.sh" ;;   # + albye/build.sh once Albye exists
    *) echo "unknown edition: ${edition}" >&2; exit 1 ;;
esac

case "${edition}" in
    kosmik) name="KosmiK Airly OS" variant="KosmiK" ;;
    albye) name="Albye Airly OS" variant="Albye" ;;
    ultra) name="Airly OS Ultra" variant="Ultra" ;;
esac
sed -i \
    -e "s|^NAME=.*|NAME=\"${name}\"|" \
    -e "s|^PRETTY_NAME=.*|PRETTY_NAME=\"${name} ${AIRLY_VERSION}\"|" \
    -e "s|^VARIANT=.*|VARIANT=\"${variant}\"|" \
    /usr/lib/os-release
echo "AIRLY_EDITION=${edition}" >>/usr/lib/os-release
