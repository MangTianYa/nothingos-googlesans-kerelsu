#!/system/bin/sh

if ! mkdir /dev/.ngs_boot_diag_done 2>/dev/null; then
    [ -d /dev/.ngs_boot_diag_done ] && exit 0
fi

MODDIR="${0%/*}"
[ "$MODDIR" = "$0" ] && MODDIR="."
MODDIR="$(cd "$MODDIR" 2>/dev/null && pwd || echo "${MODDIR:-/data/adb/modules/nothing_google_sans}")"

. "$MODDIR/common.sh"
init_log
check_font_status
