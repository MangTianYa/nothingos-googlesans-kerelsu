#!/system/bin/sh
# Regression tests for patch_xml.awk. Run: sh tests/run_tests.sh
# Uses real AOSP 15 font configs plus a representative Nothing OS OEM fixture.

HERE="$(cd "${0%/*}" && pwd)"
ROOT="$(cd "$HERE/.." && pwd)"
AWK_SCRIPT="$ROOT/patch_xml.awk"
AWK_BIN="${AWK_BIN:-awk}"
TMP="${TMPDIR:-/tmp}/ngs_tests.$$"
mkdir -p "$TMP" || exit 1
trap 'rm -rf "$TMP"' EXIT INT TERM

PASS=0
FAIL=0

ok() { PASS=$((PASS + 1)); }
no() { FAIL=$((FAIL + 1)); echo "  FAIL: $1"; }

check() {
    if [ "$2" = "0" ]; then ok; else no "$1"; fi
}

patch() {
    # patch <mode> <input> <output> [link_list]
    if [ -n "$4" ]; then
        "$AWK_BIN" -v mode="$1" -v module_ver="test" -v link_list_out="$4" \
            -f "$AWK_SCRIPT" "$2" > "$3" 2>"$3.err"
    else
        "$AWK_BIN" -v mode="$1" -v module_ver="test" \
            -f "$AWK_SCRIPT" "$2" > "$3" 2>"$3.err"
    fi
    return $?
}

echo "== fallback mode (AOSP 15 font_fallback.xml) =="
patch fallback "$HERE/font_fallback_aosp15.xml" "$TMP/fb1.xml" "$TMP/fb1.list"
check "awk exits 0" $?
[ -s "$TMP/fb1.xml" ]; check "output non-empty" $?
! cmp -s "$HERE/font_fallback_aosp15.xml" "$TMP/fb1.xml"; check "output differs from stock" $?
[ "$(grep -c 'nothing-google-sans-module' "$TMP/fb1.xml")" = "1" ]; check "exactly one module marker" $?
grep -q 'postScriptName="GoogleSans-Regular"' "$TMP/fb1.xml"; check "Cyrl/Grek fallback emitted" $?
grep -q 'postScriptName="RobotoFB-Regular"' "$TMP/fb1.xml"; check "RobotoFB safety net emitted" $?
grep -q 'NotoSansCJK-Regular.ttc' "$TMP/fb1.xml"; check "CJK chain preserved" $?
grep -q 'NotoColorEmoji.ttf' "$TMP/fb1.xml"; check "Emoji chain preserved" $?
grep -q 'DroidSansMono.ttf' "$TMP/fb1.xml"; check "monospace preserved" $?
grep -q '<family name="serif">' "$TMP/fb1.xml"; check "serif preserved" $?
grep -q 'supportedAxes="wght"' "$TMP/fb1.xml"; check "variable wght axis enabled" $?
grep -q 'tag="slnt" stylevalue="-10.0"' "$TMP/fb1.xml"; check "italic via slnt axis" $?
patch fallback "$TMP/fb1.xml" "$TMP/fb2.xml"
check "second pass exits 0" $?
cmp -s "$TMP/fb1.xml" "$TMP/fb2.xml"; check "idempotent" $?
ARAB_LINE="$(grep -n 'lang="und-Arab"' "$TMP/fb1.xml" | head -n1 | cut -d: -f1)"
GS_LINE="$(grep -n 'postScriptName="GoogleSans-Regular"' "$TMP/fb1.xml" | head -n1 | cut -d: -f1)"
[ -n "$ARAB_LINE" ] && [ -n "$GS_LINE" ] && [ "$GS_LINE" -gt "$ARAB_LINE" ]; check "Google Sans fallback after locale families" $?
SYM_LINE="$(grep -n 'NotoSansSymbols-Regular-Subsetted\.ttf' "$TMP/fb1.xml" | head -n1 | cut -d: -f1)"
[ -n "$SYM_LINE" ] && [ "$GS_LINE" -gt "$SYM_LINE" ]; check "Google Sans fallback is last resort" $?

echo "== legacy mode (AOSP 15 fonts.xml) =="
patch legacy "$HERE/fonts_aosp15.xml" "$TMP/lg1.xml"
check "awk exits 0" $?
[ -s "$TMP/lg1.xml" ]; check "output non-empty" $?
grep -q 'weight="900" style="italic"' "$TMP/lg1.xml"; check "explicit weight/style entries" $?
patch legacy "$TMP/lg1.xml" "$TMP/lg2.xml"
cmp -s "$TMP/lg1.xml" "$TMP/lg2.xml"; check "idempotent" $?

echo "== oem mode (Nothing OS style fixture) =="
patch oem "$HERE/fonts_customization_nothing.xml" "$TMP/oem1.xml" "$TMP/oem1.list"
check "awk exits 0" $?
grep -q 'name="google-sans"' "$TMP/oem1.xml"; check "google-sans family present" $?
grep -q 'GoogleSans-Regular.ttf' "$TMP/oem1.list"; check "google-sans font in link list" $?
grep -q 'customizationType="new-locale-family" lang="und-Arab" operation="append"' "$TMP/oem1.xml"; check "new-locale-family attributes preserved" $?
grep -q '<family-list customizationType="new-named-family" name="nothing-sans">' "$TMP/oem1.xml"; check "named family-list keeps its schema" $?
grep -q 'NothingSans-Regular.ttf' "$TMP/oem1.list"; check "family-list font in link list" $?
grep -q '<family customizationType="new-named-family" name="inter-display-bold">' "$TMP/oem1.xml"; check "display face keeps its own family" $?
grep -q 'name="inter-medium"' "$TMP/oem1.xml"; check "weight wrapper kept as family in oem mode" $?
grep -q 'tag="wght" stylevalue="500.0"' "$TMP/oem1.xml"; check "inter-medium pinned to wght 500" $?
grep -q 'GeistMono-Regular.ttf' "$TMP/oem1.xml"; check "geist-mono untouched" $?
grep -q 'NDot-Regular.ttf' "$TMP/oem1.xml"; check "ndot untouched" $?
grep -q 'RobotoSlab-Regular.ttf' "$TMP/oem1.xml"; check "roboto-slab untouched" $?
patch oem "$TMP/oem1.xml" "$TMP/oem2.xml"
cmp -s "$TMP/oem1.xml" "$TMP/oem2.xml"; check "idempotent" $?
[ "$(grep -c 'nothing-google-sans-module' "$TMP/oem2.xml")" = "1" ]; check "marker not duplicated on reinstall" $?

echo "== family-list (Android 16 style nested fallbacks) =="
cat > "$TMP/fl.xml" <<'EOF'
<?xml version="1.0" encoding="utf-8"?>
<familyset>
    <family name="sans-serif">
        <font supportedAxes="wght,ital">Roboto-Regular.ttf</font>
    </family>
    <family-list name="sans-serif-condensed">
        <family>
            <font weight="400" style="normal">RobotoCondensed-Regular.ttf</font>
        </family>
    </family-list>
    <family-list>
        <family>
            <font weight="400" style="normal">NotoSansSymbols-Regular.ttf</font>
        </family>
    </family-list>
</familyset>
EOF
patch fallback "$TMP/fl.xml" "$TMP/fl1.xml"
check "family-list accepted" $?
[ "$(grep -c '<family-list' "$TMP/fl1.xml")" = "2" ]; check "both family-list wrappers kept" $?
[ "$(grep -c '</family-list>' "$TMP/fl1.xml")" = "2" ]; check "family-list closing tags preserved" $?
grep -q '<family-list name="sans-serif-condensed">' "$TMP/fl1.xml"; check "named family-list target kept" $?
grep -q 'NotoSansSymbols-Regular.ttf' "$TMP/fl1.xml"; check "unnamed nested family preserved" $?
patch fallback "$TMP/fl1.xml" "$TMP/fl2.xml"
cmp -s "$TMP/fl1.xml" "$TMP/fl2.xml"; check "family-list idempotent" $?

echo "== upgrade from a pre-marker module build =="
if [ -f "$HERE/legacy_output_v102.xml" ]; then
    patch fallback "$HERE/legacy_output_v102.xml" "$TMP/up1.xml"
    check "old patched XML re-patched" $?
    [ "$(grep -c 'nothing-google-sans-module' "$TMP/up1.xml")" = "1" ]; check "single marker after upgrade" $?
    [ "$(grep -c 'postScriptName="RobotoFB-Regular"' "$TMP/up1.xml")" = "1" ]; check "no duplicated safety-net family" $?
    patch fallback "$TMP/up1.xml" "$TMP/up2.xml"
    cmp -s "$TMP/up1.xml" "$TMP/up2.xml"; check "upgrade output idempotent" $?
fi

echo "== hostile / malformed input =="
printf '<?xml version="1.0"?>\n<familyset>\n  <family name="sans-serif">\n    <font>Roboto-Regular.ttf</font>\n' > "$TMP/unclosed.xml"
patch fallback "$TMP/unclosed.xml" "$TMP/unclosed.out"
[ $? -ne 0 ]; check "unclosed family rejected" $?
[ ! -s "$TMP/unclosed.out" ]; check "nothing written on failure" $?

printf '<?xml version="1.0"?>\n<font-map>\n  <family name="sans-serif">\n    <font>Roboto-Regular.ttf</font>\n  </family>\n</font-map>\n' > "$TMP/badroot.xml"
patch fallback "$TMP/badroot.xml" "$TMP/badroot.out"
[ $? -ne 0 ]; check "unsupported root schema rejected" $?

printf '<?xml version="1.0"?>\n<familyset>\n  <family name="sans-serif" note="a > b">\n    <font supportedAxes="wght">Roboto-Regular.ttf</font>\n  </family>\n  <family>\n    <font>NotoSansSymbols-Regular.ttf</font>\n  </family>\n</familyset>\n' > "$TMP/gt.xml"
patch fallback "$TMP/gt.xml" "$TMP/gt.out"
check "greater-than inside attribute value accepted" $?
grep -q 'note="a > b"' "$TMP/gt.out"; check "attribute value intact" $?

printf '<?xml version="1.0"?>\n<familyset>\n  <family name="sans-serif">\n    <font>Roboto-Regular.ttf</font>\n  </family>\n  <family>\n    <font><![CDATA[Noto>Sans.ttf]]></font>\n  </family>\n</familyset>\n' > "$TMP/cdata.xml"
patch fallback "$TMP/cdata.xml" "$TMP/cdata.out"
check "CDATA section accepted" $?
grep -q '<!\[CDATA\[Noto>Sans.ttf\]\]>' "$TMP/cdata.out"; check "CDATA preserved verbatim" $?

printf '<?xml version="1.0"?>\r\n<familyset>\r\n  <family name="sans-serif">\r\n    <font>Roboto-Regular.ttf</font>\r\n  </family>\r\n  <family>\r\n    <font>NotoSansSymbols-Regular.ttf</font>\r\n  </family>\r\n</familyset>\r\n' > "$TMP/crlf.xml"
patch fallback "$TMP/crlf.xml" "$TMP/crlf.out"
check "CRLF input accepted" $?
! grep -q "$(printf '\r')" "$TMP/crlf.out"; check "no CR left in output" $?
grep -q 'Roboto-Regular.ttf' "$TMP/crlf.out"; check "CRLF: filenames not mangled" $?

printf '<familyset/>\n' > "$TMP/emptyroot.xml"
patch fallback "$TMP/emptyroot.xml" "$TMP/emptyroot.out"
[ $? -ne 0 ]; check "self-closed empty root rejected" $?

printf '<familyset>\n<family name="sans-serif"><font>Roboto-Regular.ttf</font></family>\n</familyset>\n<familyset>\n</familyset>\n' > "$TMP/tworoots.xml"
patch fallback "$TMP/tworoots.xml" "$TMP/tworoots.out"
[ $? -ne 0 ]; check "two root elements rejected" $?

printf '<familyset>\n<family name="sans-serif"><font>Roboto-Regular.ttf</font></family>\n</family>\n</familyset>\n' > "$TMP/stray.xml"
patch fallback "$TMP/stray.xml" "$TMP/stray.out"
[ $? -ne 0 ]; check "stray closing tag rejected" $?

echo
echo "== alias repair and schema rejection =="
printf '<familyset>\n  <family name="sans-serif-condensed">\n    <font>Roboto-Regular.ttf</font>\n  </family>\n  <family>\n    <font>NotoSansSymbols-Regular.ttf</font>\n  </family>\n</familyset>\n' > "$TMP/cond.xml"
patch fallback "$TMP/cond.xml" "$TMP/cond.out"
check "condensed-only config accepted" $?
grep -q '<alias name="sans-serif-condensed-medium" to="sans-serif-condensed" weight="500"/>' "$TMP/cond.out"; check "condensed-medium alias targets condensed" $?

printf '<fonts-modification>\n  <family customizationType="new-named-family" name="sans-serif">\n    <font>Roboto-Regular.ttf</font>\n  </family>\n</fonts-modification>\n' > "$TMP/ntf.xml"
patch fallback "$TMP/ntf.xml" "$TMP/ntf.out"
[ $? -ne 0 ]; check "fonts-modification rejected in fallback mode" $?
[ ! -s "$TMP/ntf.out" ]; check "nothing written for fonts-modification" $?

printf '<fonts-modification>\n  <family name="sans-serif">\n    <font>Roboto-Regular.ttf</font>\n  </family>\n</fonts-modification>\n' > "$TMP/noctype.xml"
patch oem "$TMP/noctype.xml" "$TMP/noctype.out"
[ $? -ne 0 ]; check "missing customizationType rejected" $?

printf '<familyset>\n  <family name="sans-serif" lang="und-Latn">\n    <font>Roboto-Regular.ttf</font>\n  </family>\n  <family>\n    <font>NotoSansSymbols-Regular.ttf</font>\n  </family>\n</familyset>\n' > "$TMP/namedlang.xml"
patch fallback "$TMP/namedlang.xml" "$TMP/namedlang.out"
[ $? -ne 0 ]; check "named family with lang rejected" $?

echo
echo "== Nothing OS -fixed weights, link_list, and edge cases =="
cat > "$TMP/ntfixed.xml" <<'EOF'
<familyset>
  <family name="sans-serif">
    <font supportedAxes="wght">Geist-Regular.ttf</font>
  </family>
  <family name="sans-serif-condensed">
    <font supportedAxes="wght,ital">Inter-Regular.ttf</font>
  </family>
  <family name="geist-light-fixed">
    <font weight="300" style="normal">Geist-Regular.ttf</font>
  </family>
  <family name="geist-medium-fixed">
    <font weight="500" style="normal">Geist-Regular.ttf</font>
  </family>
  <family name="sans-serif-regular-fixed">
    <font weight="400" style="normal">Roboto-Regular.ttf</font>
  </family>
  <family>
    <font weight="400" style="normal">NotoSansSymbols-Regular-Subsetted.ttf</font>
  </family>
  <alias name="inter-light-fixed" to="geist-light-fixed"/>
</familyset>
EOF
patch fallback "$TMP/ntfixed.xml" "$TMP/ntfixed1.xml" "$TMP/ntfixed.list"
check "Nothing fixed fixture accepted" $?
! grep -q 'weight="0"' "$TMP/ntfixed1.xml"; check "no invalid weight=0 aliases" $?
grep -q '<family name="geist-light-fixed">' "$TMP/ntfixed1.xml"; check "geist-light-fixed kept as family" $?
grep -q 'weight="300" style="normal"' "$TMP/ntfixed1.xml"; check "geist-light-fixed pinned to 300" $?
grep -q '<family name="geist-medium-fixed">' "$TMP/ntfixed1.xml"; check "geist-medium-fixed kept as family" $?
grep -q 'weight="500" style="normal"' "$TMP/ntfixed1.xml"; check "geist-medium-fixed pinned to 500" $?
grep -q 'Geist-Regular.ttf' "$TMP/ntfixed.list"; check "Geist-Regular.ttf recorded for symlink" $?
grep -q 'Inter-Regular.ttf' "$TMP/ntfixed.list"; check "Inter-Regular.ttf recorded for symlink" $?
patch fallback "$TMP/ntfixed1.xml" "$TMP/ntfixed2.xml"
cmp -s "$TMP/ntfixed1.xml" "$TMP/ntfixed2.xml"; check "ntfixed with trailing alias idempotent" $?

printf '<familyset>\n  <family note="foo name='\''evil'\''" name="sans-serif"><font>Roboto-Regular.ttf</font></family>\n  <family><font>NotoSansSymbols-Regular.ttf</font></family>\n</familyset>\n' > "$TMP/attr.xml"
patch fallback "$TMP/attr.xml" "$TMP/attr.out"
check "quoted attr containing fake name= accepted" $?
grep -q 'name="sans-serif"' "$TMP/attr.out"; check "real sans-serif name matched" $?

"$AWK_BIN" -v mode=fallback -v module_ver='1.0.4-->bad' -f "$AWK_SCRIPT" "$TMP/cond.xml" > "$TMP/ver.out" 2>/dev/null
check "module_ver sanitized safely" $?
grep -q 'nothing-google-sans-module v1.0.4-bad -->' "$TMP/ver.out"; check "comment injection stripped from module_ver" $?

printf '<familyset>\n  <family a=foo name="sans-serif"><font>Roboto-Regular.ttf</font></family>\n  <family><font>NotoSansSymbols-Regular.ttf</font></family>\n</familyset>\n' > "$TMP/unq.xml"
patch fallback "$TMP/unq.xml" "$TMP/unq.out"
check "unquoted attribute skipped safely" $?
grep -q 'Roboto-Regular.ttf' "$TMP/unq.out"; check "real sans-serif after unquoted attr matched" $?

printf '<fonts-modification>\n  <family customizationType="new-named-family" name="inter"><font weight="400" style="normal"><!-- note -->Inter-Regular.otf</font></family>\n</fonts-modification>\n' > "$TMP/fcmt.xml"
patch oem "$TMP/fcmt.xml" "$TMP/fcmt.out" "$TMP/fcmt.list"
check "comment before font filename handled" $?
grep -q 'Inter-Regular.otf' "$TMP/fcmt.list"; check "font extracted across inline comment" $?

echo
echo "passed: $PASS   failed: $FAIL"
[ "$FAIL" -eq 0 ] || exit 1
exit 0