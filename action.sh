#!/system/bin/sh

MODDIR="${0%/*}"
[ "$MODDIR" = "$0" ] && MODDIR="."
MODDIR="$(cd "$MODDIR" 2>/dev/null && pwd || echo "${MODDIR:-/data/adb/modules/nothing_google_sans}")"

. "$MODDIR/common.sh"
init_log
check_font_status

echo ""
echo "[Tip] Font Size & Weight Adjustment on Nothing OS (Android 15+):"
echo "1. System UI: Settings -> Display -> Font and display size (adjust Font size & Bold text)."
echo "2. Custom granular weight delta via root shell:"
echo "   settings put secure font_weight_adjustment 150   # (range e.g. -200 to +500; 0=default, 300=Bold)"
echo "3. KernelSU App Profiles: keep 'Umount modules' OFF for apps if they fail to show Google Sans,"
echo "   though stock filenames (Roboto-Regular.ttf / DroidSans.ttf) prevent crashes even when umounted."
