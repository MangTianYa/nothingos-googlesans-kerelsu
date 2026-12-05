#!/system/bin/sh
# Shared diagnostic helpers sourced by boot-completed.sh and action.sh

MODDIR="${MODDIR:-/data/adb/modules/nothing_google_sans}"
LOGFILE="$MODDIR/service.log"
MARKER="nothing-google-sans-module"

log_msg() {
    echo "$1"
    if [ -w "$LOGFILE" ] || { [ ! -e "$LOGFILE" ] && [ -w "$MODDIR" ]; }; then
        echo "$1" >> "$LOGFILE" 2>/dev/null
    fi
}

init_log() {
    if [ -f "$LOGFILE" ]; then
        SIZE="$(wc -c < "$LOGFILE" 2>/dev/null || echo 0)"
        if [ "$SIZE" -gt 102400 ] 2>/dev/null; then
            : > "$LOGFILE" 2>/dev/null
        fi
    fi
    log_msg "========================================="
    log_msg "[$(date '+%Y-%m-%d %H:%M:%S' 2>/dev/null || echo boot)] Nothing OS Google Sans (Flex)"
}

file_sum() {
    [ -f "$1" ] || return 0
    if command -v md5sum >/dev/null 2>&1; then
        md5sum "$1" 2>/dev/null | cut -d' ' -f1
    else
        cksum "$1" 2>/dev/null | cut -d' ' -f1-2
    fi
}

selinux_con() {
    ls -Z "$1" 2>/dev/null | awk '{for (i=1;i<=NF;i++) if ($i ~ /^u:object_r:/) {print $i; exit}}'
}

# Print the non-comment <family|family-list ... name="sans-serif" ...> block of a font config.
sans_serif_block() {
    [ -f "$1" ] || return 0
    awk '
    { buf = buf $0 "\n" }
    END {
        gsub(/\r/, "", buf)
        # Strip XML comments so commented fallback/legacy blocks cannot cause false positives
        while (match(buf, /<!--/)) {
            pre = substr(buf, 1, RSTART - 1)
            rest = substr(buf, RSTART + 4)
            cend = index(rest, "-->")
            if (cend == 0) { buf = pre; break }
            buf = pre substr(rest, cend + 3)
        }
        n = split(buf, lines, "\n")
        in_blk = 0
        end_tag = ""
        for (i = 1; i <= n; i++) {
            l = lines[i]
            if (!in_blk && l ~ /<(family|family-list)([ \t][^>]*)?[ \t]name=("sans-serif"|'\''sans-serif'\'')([ \t>]|$)/) {
                in_blk = 1
                end_tag = (l ~ /<family-list/) ? "</family-list>" : "</family>"
            }
            if (in_blk) {
                print l
                if (index(l, end_tag) > 0) break
            }
        }
    }' "$1" 2>/dev/null
}

verify_patched_xml() {
    _xml="$1"
    _name="$2"
    if [ ! -f "$_xml" ]; then
        log_msg "${_name}: not present on this device"
        return 0
    fi
    if grep -q "$MARKER" "$_xml" 2>/dev/null; then
        log_msg "${_name}: module marker present ($(grep -o "$MARKER v[0-9A-Za-z._-]*" "$_xml" 2>/dev/null | head -n1))"
    else
        log_msg "${_name}: NO module marker (stock or patched by an older module version)"
    fi
    _ss="$(sans_serif_block "$_xml")"
    if [ -z "$_ss" ]; then
        log_msg "${_name}: WARNING - no <family name=\"sans-serif\"> block found"
    elif echo "$_ss" | grep -q 'Roboto-Regular.ttf' && echo "$_ss" | grep -q 'supportedAxes="wght"'; then
        log_msg "${_name} sans-serif: OK (Roboto-Regular.ttf + supportedAxes=wght)"
    else
        log_msg "${_name} sans-serif: NOT REPLACED - still references stock fonts"
    fi
    if grep -q 'postScriptName="GoogleSans-Regular"' "$_xml" 2>/dev/null \
        && grep -q 'postScriptName="RobotoFB-Regular"' "$_xml" 2>/dev/null; then
        log_msg "${_name} fallbacks: GoogleSans + RobotoFB present"
    else
        log_msg "${_name} fallbacks: MISSING GoogleSans/RobotoFB"
    fi
    if grep -q 'weight="0"' "$_xml" 2>/dev/null; then
        log_msg "${_name}: WARNING - invalid weight=\"0\" alias detected"
    fi
    _con="$(selinux_con "$_xml")"
    [ -n "$_con" ] && log_msg "${_name} SELinux context: $_con"
}

check_font_status() {
    log_msg "--- Environment ---"
    NOS_VER="$(getprop ro.nothing.version.id)"
    [ -z "$NOS_VER" ] && NOS_VER="$(getprop ro.build.display.id)"
    log_msg "Android: $(getprop ro.build.version.release) (SDK $(getprop ro.build.version.sdk))"
    log_msg "Device: $(getprop ro.product.model) / ${NOS_VER:-unknown}"

    if [ -e "/data/adb/metamodule" ]; then
        log_msg "Metamodule: $(readlink -f /data/adb/metamodule 2>/dev/null || echo present)"
    else
        log_msg "Metamodule: NOT FOUND (/data/adb/metamodule missing)"
    fi

    OVERLAY_MOUNTS="$(awk '$5 ~ /^\/(system|product)\/(fonts|etc)(\/|$)/ || ($5 ~ /^\/(system|product)$/ && $0 ~ /(ksu|overlay|worker|magisk|hybrid|apatch|modules|loop)/)' /proc/self/mountinfo 2>/dev/null | head -n 6)"
    if [ -n "$OVERLAY_MOUNTS" ]; then
        log_msg "Module overlay mounts on /system or /product:"
        echo "$OVERLAY_MOUNTS" | while IFS= read -r line; do log_msg "  $line"; done
    else
        log_msg "Module overlay mounts: none detected in /proc/self/mountinfo"
    fi

    log_msg "--- System Font Scaling & Weight ---"
    NT_FONT_ID="$(getprop persist.sys.ntfont)"
    FONT_SCALE="$(settings get system font_scale 2>/dev/null)"
    FONT_WEIGHT="$(settings get secure font_weight_adjustment 2>/dev/null)"
    THEME_PKGS="$(settings get secure theme_customization_overlay_packages 2>/dev/null)"
    log_msg "persist.sys.ntfont: ${NT_FONT_ID:-unset} (1=Roboto/font_fallback, 2=Geist/ntfonts)"
    log_msg "font_scale: ${FONT_SCALE:-default (1.0)}"
    log_msg "font_weight_adjustment: ${FONT_WEIGHT:-default (0)}"
    log_msg "theme_customization_overlay_packages: ${THEME_PKGS:-none}"

    log_msg "--- Overlay Verification (content checksum, not size) ---"
    MODID="$(basename "$MODDIR")"
    MOD_TTF="$MODDIR/system/fonts/Roboto-Regular.ttf"
    if [ ! -s "$MOD_TTF" ] && [ -e "/data/adb/metamodule" ]; then
        MOD_TTF="/data/adb/metamodule/mnt/$MODID/system/fonts/Roboto-Regular.ttf"
    fi
    MOD_SUM="$(file_sum "$MOD_TTF")"
    SYS_SUM="$(file_sum /system/fonts/Roboto-Regular.ttf)"
    if [ -n "$MOD_SUM" ] && [ "$MOD_SUM" = "$SYS_SUM" ]; then
        log_msg "Roboto-Regular.ttf: OVERLAY ACTIVE (checksum $SYS_SUM)"
    else
        log_msg "Roboto-Regular.ttf: OVERLAY INACTIVE (system=${SYS_SUM:-missing}, module=${MOD_SUM:-missing})"
        if [ -e "/data/adb/metamodule" ]; then
            if [ -d "/data/adb/metamodule/mnt/$MODID" ]; then
                log_msg "Hint: content present in metamodule image but overlay inactive (check disable/skip_mount or mount errors)"
            else
                log_msg "Hint: no content dir in metamodule image (/data/adb/metamodule/mnt/$MODID); if using meta-overlayfs, reinstall this module"
            fi
        fi
    fi

    log_msg "--- Patched XML Verification ---"
    verify_patched_xml /system/etc/font_fallback.xml font_fallback.xml
    [ -f "/system/etc/ntfonts.xml" ] && verify_patched_xml /system/etc/ntfonts.xml ntfonts.xml

    if [ -f "/product/etc/fonts_customization.xml" ]; then
        if grep -q "$MARKER" /product/etc/fonts_customization.xml 2>/dev/null; then
            log_msg "fonts_customization.xml: PATCHED"
        else
            log_msg "fonts_customization.xml: NOT PATCHED (OEM families stay stock)"
        fi
    fi

    log_msg "--- OTA Staleness ---"
    CUR_FP="$(getprop ro.build.fingerprint)"
    OLD_FP="$(head -n1 "$MODDIR/.build_fingerprint" 2>/dev/null)"
    if [ -z "$OLD_FP" ]; then
        log_msg "No recorded build fingerprint (module installed by an older version)"
    elif [ "$OLD_FP" = "$CUR_FP" ]; then
        log_msg "Build fingerprint matches the one this module patched against"
    else
        log_msg "WARNING: system was updated since install (OTA). The patched XML is a stale copy."
        log_msg "  installed against: $OLD_FP"
        log_msg "  current build:     $CUR_FP"
        log_msg "  Reinstall this module to re-patch the new font config."
    fi

    if [ -f "/data/fonts/config/config.xml" ]; then
        if grep -qE 'name="(sans-serif(|-condensed|-thin|-light|-regular|-medium|-black|-regular-fixed)|roboto(|-flex)|inter(|-[^"]*)|geist(|-[^"]*fixed|-thin|-light|-regular|-medium|-semibold|-bold|-black))"|Roboto([-.]|Flex|Static|Condensed)|Inter[-.VD]|Geist[-.]' /data/fonts/config/config.xml 2>/dev/null; then
            log_msg "WARNING: /data/fonts/config/config.xml overrides sans-serif/Roboto/Inter/Geist!"
        else
            log_msg "UpdatableFontDir (/data/fonts): no sans-serif conflict (GMS GoogleSans/Emoji only)"
        fi
    fi

    if command -v cmd >/dev/null 2>&1; then
        log_msg "--- FontManagerService (cmd font status) ---"
        cmd font status 2>/dev/null | while IFS= read -r line; do
            log_msg "  $line"
        done

        log_msg "--- sans-serif FontConfig (cmd font dump sans-serif) ---"
        cmd font dump sans-serif 2>/dev/null | head -n 20 | while IFS= read -r line; do
            log_msg "  $line"
        done
    fi

    log_msg "Log saved to: $LOGFILE"
    log_msg "========================================="
}