#!/system/bin/sh
# KernelSU / Magisk installer script for Nothing OS Google Sans (Flex)

command -v ui_print >/dev/null 2>&1 || ui_print() { echo "$1"; }
command -v abort >/dev/null 2>&1 || abort() { echo "$1" >&2; exit 1; }
command -v set_perm >/dev/null 2>&1 || set_perm() {
    chown "${2}:${3}" "$1" 2>/dev/null
    chmod "$4" "$1" 2>/dev/null
    [ -n "$5" ] && chcon "$5" "$1" 2>/dev/null
}
command -v set_perm_recursive >/dev/null 2>&1 || set_perm_recursive() {
    find "$1" -type d 2>/dev/null | while IFS= read -r _d; do
        set_perm "$_d" "$2" "$3" "$4" "$6"
    done
    find "$1" -type f 2>/dev/null | while IFS= read -r _f; do
        set_perm "$_f" "$2" "$3" "$5" "$6"
    done
}

[ -n "$MODPATH" ] && [ -d "$MODPATH" ] || abort "! Invalid MODPATH: '${MODPATH:-empty}'"

MARKER="nothing-google-sans-module"
CYRL_FONT="DroidSans.ttf"
FALLBACK_FONT="RobotoStatic-Regular.ttf"
MAIN_FONT="Roboto-Regular.ttf"

ui_print "========================================="
ui_print " Nothing OS Google Sans (Flex) Installer "
ui_print "========================================="

if [ "$KSU" = "true" ]; then
    ui_print "- KernelSU: $KSU_VER ($KSU_VER_CODE)"
else
    ui_print "- Environment: Magisk / APatch / standard root"
fi

MOD_VER="$(grep '^version=' "$MODPATH/module.prop" 2>/dev/null | head -n1 | cut -d= -f2 | tr -d 'v' | tr -cd '0-9A-Za-z._-' | sed 's/--*/-/g')"
[ -n "$MOD_VER" ] || MOD_VER="0"

ANDROID_REL="$(getprop ro.build.version.release)"
ANDROID_SDK="$(getprop ro.build.version.sdk)"
DEVICE_MODEL="$(getprop ro.product.model)"
DEVICE_BRAND="$(getprop ro.product.brand)"
DEVICE_MANU="$(getprop ro.product.manufacturer)"
NOS_VER="$(getprop ro.nothing.version.id)"
BUILD_FP="$(getprop ro.build.fingerprint)"
[ -z "$NOS_VER" ] && NOS_VER="$(getprop ro.build.display.id)"

ui_print "- Device: ${DEVICE_MODEL:-unknown} | Android ${ANDROID_REL:-?} (SDK ${ANDROID_SDK:-?})"
ui_print "- Build: ${NOS_VER:-unknown}"

# Locate a usable POSIX awk. Kept as binary + subcommand so paths with spaces work.
AWK_CMD=""
AWK_SUB=""
if command -v awk >/dev/null 2>&1; then
    AWK_CMD="$(command -v awk)"
elif [ -x "/data/adb/ksu/bin/busybox" ]; then
    AWK_CMD="/data/adb/ksu/bin/busybox"
    AWK_SUB="awk"
elif [ -x "/data/adb/magisk/busybox" ]; then
    AWK_CMD="/data/adb/magisk/busybox"
    AWK_SUB="awk"
else
    abort "! Cannot find awk binary in installer environment."
fi

awk_run() {
    if [ -n "$AWK_SUB" ]; then
        "$AWK_CMD" "$AWK_SUB" "$@"
    else
        "$AWK_CMD" "$@"
    fi
}

AWK_SCRIPT="$MODPATH/patch_xml.awk"
[ -f "$AWK_SCRIPT" ] || abort "! Missing patch_xml.awk in module package."

# --- Device / ROM guard -------------------------------------------------------
IS_NOTHING=0
case "${DEVICE_BRAND}/${DEVICE_MANU}/${DEVICE_MODEL}" in
    *[Nn]othing*) IS_NOTHING=1 ;;
esac
[ -n "$(getprop ro.nothing.version.id)" ] && IS_NOTHING=1
[ -f "/system/etc/ntfonts.xml" ] && IS_NOTHING=1

if [ "$IS_NOTHING" -ne 1 ] && [ "$FORCE_INSTALL" != "1" ]; then
    ui_print "!"
    ui_print "! This module patches the font config of Nothing OS devices only."
    ui_print "! Detected: ${DEVICE_BRAND:-?} / ${DEVICE_MANU:-?} / ${DEVICE_MODEL:-?}"
    ui_print "! Other ROMs may use a different XML schema and fail to boot."
    ui_print "! Re-install with FORCE_INSTALL=1 to override at your own risk."
    abort "! Unsupported device."
fi

if [ ! -f "/system/etc/font_fallback.xml" ] && [ ! -f "/system/etc/fonts.xml" ]; then
    abort "! Neither /system/etc/font_fallback.xml nor /system/etc/fonts.xml exists on this device."
fi

if [ "$KSU" = "true" ] && [ ! -e "/data/adb/metamodule" ] && [ "$FORCE_INSTALL" != "1" ]; then
    ui_print "!"
    ui_print "! /data/adb/metamodule not found."
    ui_print "! Modern KernelSU needs a mount metamodule (e.g. meta-overlayfs) to"
    ui_print "! mount system/ and product/ overlays. Without it this module"
    ui_print "! installs but silently does nothing."
    ui_print "! Install the metamodule first, reboot, then install this module."
    ui_print "! Re-install with FORCE_INSTALL=1 to override."
    abort "! No mount metamodule present."
fi
if [ -e "/data/adb/metamodule" ]; then
    METAPATH="$(readlink -f /data/adb/metamodule 2>/dev/null)"
    ui_print "- Metamodule active: ${METAPATH:-present}"
fi

# --- Helpers ------------------------------------------------------------------
get_file_selinux_con() {
    _src="$1"
    _def="$2"
    _con=""
    if [ -e "$_src" ]; then
        _con="$(ls -Z "$_src" 2>/dev/null | awk_run '{for (i=1;i<=NF;i++) if ($i ~ /^u:object_r:/) {print $i; exit}}')"
    fi
    if [ -n "$_con" ]; then printf "%s" "$_con"; else printf "%s" "$_def"; fi
}

is_safe_ui_font_filename() {
    case "$1" in
        ''|*/*|.*) return 1 ;;
        *.ttf|*.otf|*.ttc) ;;
        *) return 1 ;;
    esac
    case "$1" in
        *Mono*|*mono*|*Serif*|*serif*|*Slab*|*slab*|*Code*|*code*|*Math*|*math*|\
        *Ndot*|*ndot*|*NDot*|*Dot*|*dot*|*NType*|*ntype*|*Clock*|*clock*|\
        *Emoji*|*emoji*|*Lettera*|*lettera*|*Symbol*|*symbol*|*Noto*|*noto*)
            return 1
            ;;
        *)
            return 0
            ;;
    esac
}

# Patch one XML. The awk script validates well-formedness itself and exits
# non-zero on an unknown schema; these checks catch a silent no-op as well.
patch_sys_xml() {
    _src="$1"
    _dst="$2"
    _mode="$3"
    _label="$4"
    _tmp="$MODPATH/.patch.tmp"
    _err="$MODPATH/.patch.err"
    _links="$MODPATH/.links.${_dst##*/}"

    ui_print "- Patching $_label..."
    rm -f "$_tmp" "$_err" "$_links"
    if ! awk_run -v mode="$_mode" -v module_ver="$MOD_VER" \
        -v main_font="$MAIN_FONT" -v cyrl_font="$CYRL_FONT" \
        -v fallback_font="$FALLBACK_FONT" -v link_list_out="$_links" \
        -f "$AWK_SCRIPT" "$_src" > "$_tmp" 2>"$_err"; then
        ui_print "! [ERR] $_label rejected: $(head -n1 "$_err" 2>/dev/null)"
        rm -f "$_tmp" "$_err" "$_links"
        return 1
    fi
    if [ ! -s "$_tmp" ]; then
        ui_print "! [ERR] $_label: patcher produced an empty file"
        rm -f "$_tmp" "$_err" "$_links"
        return 1
    fi
    if ! grep -q "$MARKER" "$_tmp" \
        || ! grep -qE '</(familyset|fonts-modification)[ \t]*>' "$_tmp"; then
        ui_print "! [ERR] $_label: patched output missing required content"
        rm -f "$_tmp" "$_err" "$_links"
        return 1
    fi
    if [ "$_mode" != "oem" ] && ! grep -q "$MAIN_FONT" "$_tmp"; then
        ui_print "! [ERR] $_label: $MAIN_FONT not referenced in output"
        rm -f "$_tmp" "$_err" "$_links"
        return 1
    fi
    if [ "$_mode" != "oem" ] \
        && { ! grep -q 'GoogleSans-Regular' "$_tmp" || ! grep -q 'RobotoFB-Regular' "$_tmp"; }; then
        ui_print "! [ERR] $_label: fallback families were not inserted"
        rm -f "$_tmp" "$_err" "$_links"
        return 1
    fi
    if [ "$(grep -c "$MARKER" "$_tmp")" != "1" ]; then
        ui_print "! [ERR] $_label: duplicate module markers in output"
        rm -f "$_tmp" "$_err" "$_links"
        return 1
    fi
    if cmp -s "$_src" "$_tmp" && ! grep -q "$MARKER" "$_src"; then
        ui_print "! [ERR] $_label: patcher left the file unchanged"
        rm -f "$_tmp" "$_err" "$_links"
        return 1
    fi
    mkdir -p "${_dst%/*}"
    mv -f "$_tmp" "$_dst"
    rm -f "$_err"
    return 0
}

restore_xml_perm() {
    [ -f "$2" ] || return
    _con="$(get_file_selinux_con "$1" "$3")"
    set_perm "$2" 0 0 0644 "$_con"
}

mkdir -p "$MODPATH/system/etc" "$MODPATH/system/fonts"
rm -f "$MODPATH"/.links.*

# 1. /system/etc/font_fallback.xml (Android 15+ primary font config)
PATCHED_FB=0
if [ -f "/system/etc/font_fallback.xml" ]; then
    if patch_sys_xml "/system/etc/font_fallback.xml" "$MODPATH/system/etc/font_fallback.xml" "fallback" "/system/etc/font_fallback.xml"; then
        PATCHED_FB=1
    else
        abort "! Failed to patch /system/etc/font_fallback.xml"
    fi
else
    ui_print "! /system/etc/font_fallback.xml not found; relying on fonts.xml"
fi

# 2. /system/etc/fonts.xml (legacy config still read by some apps)
if [ -f "/system/etc/fonts.xml" ]; then
    patch_sys_xml "/system/etc/fonts.xml" "$MODPATH/system/etc/fonts.xml" "legacy" "/system/etc/fonts.xml" \
        || ui_print "! [WARN] Skipped fonts.xml (see error above)"
fi

# 3. /system/etc/ntfonts.xml (Nothing OS DynamicFont map, persist.sys.ntfont=2)
if [ -f "/system/etc/ntfonts.xml" ]; then
    if ! patch_sys_xml "/system/etc/ntfonts.xml" "$MODPATH/system/etc/ntfonts.xml" "fallback" "/system/etc/ntfonts.xml"; then
        ui_print "! [WARN] ntfonts.xml uses an unsupported schema; NOT patched."
        ui_print "!        With persist.sys.ntfont=2 the stock Nothing font stays active."
    fi
fi

# 4. /product/etc/fonts_customization.xml (Nothing OS OEM families)
if [ -f "/product/etc/fonts_customization.xml" ]; then
    if patch_sys_xml "/product/etc/fonts_customization.xml" "$MODPATH/system/product/etc/fonts_customization.xml" "oem" "/product/etc/fonts_customization.xml"; then
        ui_print "- Patched OEM UI font families in fonts_customization.xml"
    else
        ui_print "! [WARN] fonts_customization.xml NOT patched; OEM families stay stock."
        rm -f "$MODPATH/system/product/etc/fonts_customization.xml"
        rmdir "$MODPATH/system/product/etc" 2>/dev/null
    fi
fi

if [ "$PATCHED_FB" -ne 1 ] && [ ! -f "$MODPATH/system/etc/fonts.xml" ]; then
    abort "! No usable font config could be patched; refusing to install."
fi

# 5. Permissions & SELinux contexts on regular files BEFORE symlinking
set_perm_recursive "$MODPATH/system" 0 0 0755 0644 u:object_r:system_file:s0

if [ -f "$MODPATH/system/etc/font_fallback.xml" ]; then
    FB_CON="$(get_file_selinux_con /system/etc/font_fallback.xml u:object_r:system_font_fallback_file:s0)"
    set_perm "$MODPATH/system/etc/font_fallback.xml" 0 0 0644 "$FB_CON"
    ui_print "- SELinux font_fallback.xml: $FB_CON"
fi

restore_xml_perm /system/etc/fonts.xml "$MODPATH/system/etc/fonts.xml" u:object_r:system_file:s0
restore_xml_perm /system/etc/ntfonts.xml "$MODPATH/system/etc/ntfonts.xml" u:object_r:system_file:s0
restore_xml_perm /product/etc/fonts_customization.xml "$MODPATH/system/product/etc/fonts_customization.xml" u:object_r:system_file:s0

# 6. Symlinks for exactly the font filenames the patched XMLs reference.
# Weight/style/condensed variants are deliberately NOT linked: they keep their
# stock content so apps reading those files directly still get the right weight.
LINK_LIST="$MODPATH/.links.all"
rm -f "$LINK_LIST"
for l in "$MODPATH"/.links.*; do
    [ -f "$l" ] && cat "$l" >> "$LINK_LIST"
done
[ -f "$LINK_LIST" ] && sort -u "$LINK_LIST" > "$LINK_LIST.u" && mv -f "$LINK_LIST.u" "$LINK_LIST"

LINK_COUNT=0
make_font_link() {
    _name="$1"
    _dir="$2"
    _target="$3"
    [ -n "$_name" ] || return 0
    case "$_name" in
        "$MAIN_FONT"|"$CYRL_FONT"|"$FALLBACK_FONT") return 0 ;;
    esac
    is_safe_ui_font_filename "$_name" || return 0
    _link="$MODPATH/$_dir/$_name"
    if [ -e "$_link" ] || [ -L "$_link" ]; then return 0; fi
    mkdir -p "${_link%/*}"
    ln -sf "$_target" "$_link"
    chown -h 0:0 "$_link" 2>/dev/null
    chcon -h u:object_r:system_file:s0 "$_link" 2>/dev/null
    LINK_COUNT=$((LINK_COUNT + 1))
}

if [ -s "$LINK_LIST" ]; then
    while IFS= read -r fname; do
        [ -n "$fname" ] || continue
        make_font_link "$fname" "system/fonts" "$MAIN_FONT"
        if [ -d "/product/fonts" ]; then
            if [ -e "/product/fonts/$fname" ] || grep -qxF "$fname" "$MODPATH/.links.fonts_customization.xml" 2>/dev/null; then
                make_font_link "$fname" "system/product/fonts" "/system/fonts/$MAIN_FONT"
            fi
        fi
    done < "$LINK_LIST"
fi
ui_print "- Created $LINK_COUNT symlink(s) for font filenames referenced by the patched XML"

if [ -d "$MODPATH/system/product" ]; then
    PROD_DIR_CON="$(get_file_selinux_con /product/fonts u:object_r:system_file:s0)"
    find "$MODPATH/system/product" -type d 2>/dev/null | while IFS= read -r dir; do
        chown 0:0 "$dir" 2>/dev/null
        chmod 0755 "$dir" 2>/dev/null
        chcon "$PROD_DIR_CON" "$dir" 2>/dev/null
    done
fi

rmdir "$MODPATH/system/product/fonts" 2>/dev/null
rmdir "$MODPATH/system/product/etc" 2>/dev/null
rmdir "$MODPATH/system/product" 2>/dev/null

# 7. Record the build we patched against, so diagnostics can flag a stale OTA copy
printf '%s\n' "$BUILD_FP" > "$MODPATH/.build_fingerprint"
printf '%s\n' "$MOD_VER" > "$MODPATH/.patched_version"

if [ -f "/data/fonts/config/config.xml" ] && grep -qE 'name="(sans-serif(|-condensed|-thin|-light|-regular|-medium|-black|-regular-fixed)|roboto(|-flex)|inter(|-[^"]*)|geist(|-[^"]*fixed|-thin|-light|-regular|-medium|-semibold|-bold|-black))"|Roboto([-.]|Flex|Static|Condensed)|Inter[-.VD]|Geist[-.]' "/data/fonts/config/config.xml" 2>/dev/null; then
    ui_print "! [NOTE] /data/fonts/config/config.xml overrides sans-serif/Roboto/Inter/Geist."
    ui_print "! If stock font overrides persist after reboot, run 'cmd font clear' via root."
fi

rm -f "$AWK_SCRIPT" "$LINK_LIST" "$MODPATH"/.links.* "$MODPATH/.patch.tmp" "$MODPATH/.patch.err"

for script in common.sh boot-completed.sh service.sh action.sh; do
    [ -f "$MODPATH/$script" ] && chmod 0755 "$MODPATH/$script"
done

ui_print "- Google Sans Flex (wght 1..1000, wdth, slnt, opsz) configured."
ui_print "- Preserved NDot / NType, CJK, and Emoji fallback chains."
ui_print "- Reboot to apply the new system font."