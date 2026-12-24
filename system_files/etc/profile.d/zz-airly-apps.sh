# shellcheck shell=sh
# After flatpak.sh: a login puts the Flatpak folders at the front again, ahead of the renamed copies
# of their entries (Photos instead of Gwenview; see /usr/libexec/airly/app-names), and the whole
# session takes that order over. So the copies go back to the front here.
case ":${XDG_DATA_DIRS:-}:" in
    (:/var/lib/airly/apps:*) ;;
    (*) export XDG_DATA_DIRS="/var/lib/airly/apps:${XDG_DATA_DIRS:-/usr/local/share:/usr/share}" ;;
esac
