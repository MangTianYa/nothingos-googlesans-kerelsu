#!/system/bin/sh
# Fallback boot-completion diagnostics for Magisk / APatch / older KernelSU
# (Skipped if KernelSU boot-completed.sh already ran on this boot.)

MODDIR="${0%/*}"
[ "$MODDIR" = "$0" ] && MODDIR="."
MODDIR="$(cd "$MODDIR" 2>/dev/null && pwd || echo "${MODDIR:-/data/adb/modules/nothing_google_sans}")"

COUNT=0
while [ "$(getprop sys.boot_completed)" != "1" ] && [ "$COUNT" -lt 45 ]; do
    sleep 2
    COUNT=$((COUNT + 1))
done
sleep 3

if ! mkdir /dev/.ngs_boot_diag_done 2>/dev/null; then
    [ -d /dev/.ngs_boot_diag_done ] && exit 0
fi

. "$MODDIR/common.sh"
init_log
check_font_status
