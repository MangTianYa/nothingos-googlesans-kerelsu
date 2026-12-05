# POSIX awk XML patcher for Android font_fallback.xml, fonts.xml, ntfonts.xml and fonts_customization.xml
# Modes (-v mode=...):
#   fallback : /system/etc/font_fallback.xml (Android 15+ supportedAxes="wght")
#   legacy   : /system/etc/fonts.xml (explicit 100..900 weight/style entries)
#   oem      : /product/etc/fonts_customization.xml (Nothing OS / OEM customization)
#
# Optional variables:
#   -v main_font="Roboto-Regular.ttf"
#   -v cyrl_font="DroidSans.ttf"
#   -v fallback_font="RobotoStatic-Regular.ttf"
#   -v extra_families="comma,separated,family,names"
#   -v link_list_out="/path/to/link_fonts.list"
#   -v module_ver="1.0.3"
#
# Exits non-zero (and writes nothing to stdout) when the input schema is not
# recognised or the produced document is not well-formed.

BEGIN {
    if (mode == "") mode = "fallback"
    if (main_font == "") main_font = "Roboto-Regular.ttf"
    if (main_ps_name == "") main_ps_name = "Roboto-Regular"
    if (cyrl_font == "") cyrl_font = "DroidSans.ttf"
    if (fallback_font == "") fallback_font = "RobotoStatic-Regular.ttf"
    if (module_ver == "") module_ver = "0"
    gsub(/[^0-9A-Za-z._-]/, "", module_ver)
    gsub(/--+/, "-", module_ver)
    if (module_ver == "") module_ver = "0"
    CR = sprintf("%c", 13)
    MARKER = "nothing-google-sans-module"
    n_extra = split(extra_families, tmp_extra, ",")
    for (i = 1; i <= n_extra; i++) {
        gsub(/^[ \t\n]+|[ \t\n]+$/, "", tmp_extra[i])
        if (tmp_extra[i] != "") extra_map[tolower(tmp_extra[i])] = 1
    }
    split("sans-serif sans-serif-condensed roboto roboto-condensed roboto-flex inter geist nothing-sans google-sans google-sans-text product-sans", tmp_base, " ")
    for (i in tmp_base) ui_base[tmp_base[i]] = 1
    buf = ""
}

{ buf = buf $0 "\n" }

function fail(msg) {
    print "patch_xml.awk: " msg > "/dev/stderr"
    exit 1
}

# Length of the XML token starting at p (which must point at '<').
# Handles comments, CDATA and '>' inside quoted attribute values.
function token_len(b, p,    chunk, win, blen, off, gt, i, ch, q, e) {
    if (substr(b, p, 4) == "<!--") {
        e = index(substr(b, p + 4), "-->")
        return (e == 0) ? 0 : 4 + e + 2
    }
    if (substr(b, p, 9) == "<![CDATA[") {
        e = index(substr(b, p + 9), "]]>")
        return (e == 0) ? 0 : 9 + e + 2
    }
    blen = length(b) - p + 1
    win = 4096
    while (1) {
        if (win > blen) win = blen
        chunk = substr(b, p, win)
        off = 0
        while (1) {
            gt = index(substr(chunk, off + 1), ">")
            if (gt == 0) break
            gt += off
            q = ""
            for (i = 2; i < gt; i++) {
                ch = substr(chunk, i, 1)
                if (q != "") {
                    if (ch == q) q = ""
                } else if (ch == "\"" || ch == "'") {
                    q = ch
                }
            }
            if (q == "") return gt
            off = gt
        }
        if (win >= blen) return 0
        win *= 2
    }
}

function elem_name(tag,    s) {
    s = substr(tag, 2)
    if (match(s, /[ \t\n\/>]/)) return substr(s, 1, RSTART - 1)
    return s
}

function get_attr(tag, attr,    p, n, c, kstart, k, q, vstart) {
    n = length(tag)
    p = 2
    while (p <= n && substr(tag, p, 1) !~ /[ \t\n\/>]/) p++
    while (p <= n) {
        while (p <= n && substr(tag, p, 1) ~ /[ \t\n]/) p++
        c = substr(tag, p, 1)
        if (p > n || c == ">" || c == "/") break
        kstart = p
        while (p <= n && substr(tag, p, 1) !~ /[ \t\n=\/>]/) p++
        k = substr(tag, kstart, p - kstart)
        while (p <= n && substr(tag, p, 1) ~ /[ \t\n]/) p++
        if (substr(tag, p, 1) != "=") {
            p++
            continue
        }
        p++
        while (p <= n && substr(tag, p, 1) ~ /[ \t\n]/) p++
        q = substr(tag, p, 1)
        if (q != "\"" && q != "'") {
            while (p <= n && substr(tag, p, 1) !~ /[ \t\n\/>]/) p++
            continue
        }
        p++
        vstart = p
        while (p <= n && substr(tag, p, 1) != q) p++
        if (p > n) return ""
        if (k == attr) return substr(tag, vstart, p - vstart)
        p++
    }
    return ""
}

function is_excluded_name(lname) {
    if (lname == "") return 1
    if (lname ~ /(ndot|ntype|clock|mono|cursive|casual|smallcaps|emoji|symbol|slab|code|math|lettera)/) return 1
    if (lname ~ /^serif([-_]|$)/ || (lname ~ /[-_]serif([-_]|$)/ && lname !~ /^sans-serif/)) return 1
    return 0
}

function is_target_ui_family(lname) {
    if (is_excluded_name(lname)) return 0
    if (lname ~ /^sans-serif([-_].*)?$/) return 1
    if (lname ~ /^roboto([-_].*)?$/) return 1
    if (lname ~ /^inter([-_].*)?$/) return 1
    if (lname ~ /^geist([-_].*)?$/) return 1
    if (lname ~ /^google-sans([-_].*)?$/) return 1
    if (lname ~ /^product-sans([-_].*)?$/) return 1
    if (lname ~ /^nothing([-_](sans|ui|font|default|body|headline).*)?$/) return 1
    if (lname in extra_map) return 1
    return 0
}

function weight_for_subfamily(lname) {
    if (lname ~ /-(thin|hairline)$/) return 100
    if (lname ~ /-(extralight|ultralight)$/) return 200
    if (lname ~ /-(light)$/) return 300
    if (lname ~ /-(regular|normal)$/) return 400
    if (lname ~ /-(medium)$/) return 500
    if (lname ~ /-(semibold|demibold)$/) return 600
    if (lname ~ /-(bold)$/) return 700
    if (lname ~ /-(extrabold|ultrabold)$/) return 800
    if (lname ~ /-(black|heavy)$/) return 900
    return 0
}

# True only for "<known UI base>-<weight>" variable wrappers (not -fixed families),
# so display faces and -fixed families keep their own explicit weight definitions.
function is_weight_wrapper(lname,    base) {
    if (lname ~ /-fixed$/) return 0
    base = lname
    if (weight_for_subfamily(base) == 0) return 0
    sub(/-(thin|hairline|extralight|ultralight|light|regular|normal|medium|semibold|demibold|bold|extrabold|ultrabold|black|heavy)$/, "", base)
    return (base in ui_base)
}

function fixed_ui_weight(lname,    base, w) {
    if (lname !~ /-fixed$/) return 0
    base = lname
    sub(/-fixed$/, "", base)
    w = weight_for_subfamily(base)
    return (w > 0) ? w : 400
}

function read_font_text(b, sp,    n, ep, txt) {
    n = length(b)
    txt = ""
    while (sp <= n) {
        if (substr(b, sp, 4) == "<!--") {
            ep = index(substr(b, sp + 4), "-->")
            if (ep == 0) break
            sp += 4 + ep + 2
            continue
        }
        ep = index(substr(b, sp), "<")
        if (ep == 0) break
        txt = txt substr(b, sp, ep - 1)
        sp += ep - 1
        if (substr(b, sp, 4) != "<!--") break
    }
    gsub(/^[ \t\n]+|[ \t\n]+$/, "", txt)
    return txt
}

function block_only_ui_fonts(block,    p, n, lt, tl, t, fn, found) {
    found = 0
    p = 1
    n = length(block)
    while (p <= n) {
        lt = index(substr(block, p), "<")
        if (lt == 0) break
        p += lt - 1
        tl = token_len(block, p)
        if (tl == 0) return 0
        t = substr(block, p, tl)
        p += tl
        if (t ~ /^<!--/ || t ~ /^<!\[CDATA\[/) continue
        if (t ~ /^<font([ \t\n>])/ && substr(t, length(t) - 1, 2) != "/>") {
            fn = read_font_text(block, p)
            if (fn == "" || (fn != "Roboto-Regular.ttf" && fn != "Geist-Regular.ttf" && fn != "Inter-Regular.ttf" && fn != main_font)) return 0
            found = 1
        }
    }
    return found
}

function extract_first_font(block,    p, n, lt, tl, t, fname) {
    p = 1
    n = length(block)
    while (p <= n) {
        lt = index(substr(block, p), "<")
        if (lt == 0) break
        p += lt - 1
        tl = token_len(block, p)
        if (tl == 0) return ""
        t = substr(block, p, tl)
        p += tl
        if (t ~ /^<!--/ || t ~ /^<!\[CDATA\[/) continue
        if (t ~ /^<font([ \t\n>])/ && substr(t, length(t) - 1, 2) != "/>" && get_attr(t, "style") != "italic") {
            fname = read_font_text(block, p)
            if (fname ~ /\.(ttf|otf|ttc)$/) return fname
        }
    }
    return ""
}

# Reuse the original start tag verbatim so lang / variant / customizationType and
# any other attribute survive the rewrite.
function open_tag_of(tag,    t) {
    t = tag
    if (substr(t, length(t) - 1, 2) == "/>") t = substr(t, 1, length(t) - 2) ">"
    return t
}

function emit_var_family(open_tag, font_file, wdth_val,    out) {
    link_fonts[font_file] = 1
    out = open_tag "\n"
    out = out "    <font supportedAxes=\"wght\" postScriptName=\"" main_ps_name "\">\n"
    out = out "      " font_file "\n"
    out = out "      <axis tag=\"wdth\" stylevalue=\"" wdth_val "\"/>\n"
    out = out "    </font>\n"
    out = out "    <font style=\"italic\" supportedAxes=\"wght\" postScriptName=\"" main_ps_name "\">\n"
    out = out "      " font_file "\n"
    out = out "      <axis tag=\"wdth\" stylevalue=\"" wdth_val "\"/>\n"
    out = out "      <axis tag=\"slnt\" stylevalue=\"-10.0\"/>\n"
    out = out "    </font>\n"
    out = out "  </family>"
    return out
}

function emit_fixed_family(open_tag, font_file, wdth_val, fixed_w,    w_axis, slnt_axis, out) {
    link_fonts[font_file] = 1
    w_axis = (mode == "legacy") ? fixed_w : (fixed_w ".0")
    slnt_axis = (mode == "legacy") ? "-10" : "-10.0"
    out = open_tag "\n"
    out = out "    <font weight=\"" fixed_w "\" style=\"normal\" postScriptName=\"" main_ps_name "\">\n"
    out = out "      " font_file "\n"
    out = out "      <axis tag=\"wdth\" stylevalue=\"" wdth_val "\"/>\n"
    out = out "      <axis tag=\"wght\" stylevalue=\"" w_axis "\"/>\n"
    out = out "    </font>\n"
    out = out "    <font weight=\"" fixed_w "\" style=\"italic\" postScriptName=\"" main_ps_name "\">\n"
    out = out "      " font_file "\n"
    out = out "      <axis tag=\"wdth\" stylevalue=\"" wdth_val "\"/>\n"
    out = out "      <axis tag=\"wght\" stylevalue=\"" w_axis "\"/>\n"
    out = out "      <axis tag=\"slnt\" stylevalue=\"" slnt_axis "\"/>\n"
    out = out "    </font>\n"
    out = out "  </family>"
    return out
}

function emit_legacy_family(open_tag, font_file, wdth_val,    out, w) {
    link_fonts[font_file] = 1
    out = open_tag "\n"
    for (w = 100; w <= 900; w += 100) {
        out = out "    <font weight=\"" w "\" style=\"normal\" postScriptName=\"" main_ps_name "\">" font_file "\n"
        out = out "      <axis tag=\"wdth\" stylevalue=\"" wdth_val "\"/>\n"
        out = out "      <axis tag=\"wght\" stylevalue=\"" w "\"/>\n"
        out = out "    </font>\n"
    }
    for (w = 100; w <= 900; w += 100) {
        out = out "    <font weight=\"" w "\" style=\"italic\" postScriptName=\"" main_ps_name "\">" font_file "\n"
        out = out "      <axis tag=\"slnt\" stylevalue=\"-10\"/>\n"
        out = out "      <axis tag=\"wdth\" stylevalue=\"" wdth_val "\"/>\n"
        out = out "      <axis tag=\"wght\" stylevalue=\"" w "\"/>\n"
        out = out "    </font>\n"
    }
    out = out "  </family>"
    return out
}

# A <family-list> must contain one or more nested <family> elements.  Reuse the
# normal emitters for the inner family and keep the original wrapper attributes.
function emit_family_list(open_tag, inner) {
    return open_tag_of(open_tag) "\n" inner "\n</family-list>"
}

# Emit a target family in the current mode.  is_fl means the original element
# was <family-list>; the generated nested <family> keeps the document valid.
function emit_target_family(tag, is_fl, font_file, wdth_val, fixed_w,    inner) {
    if (is_fl) {
        if (mode == "legacy") {
            if (fixed_w > 0) inner = emit_fixed_family("  <family>", font_file, wdth_val, fixed_w)
            else inner = emit_legacy_family("  <family>", font_file, wdth_val)
        } else {
            if (fixed_w > 0) inner = emit_fixed_family("  <family>", font_file, wdth_val, fixed_w)
            else inner = emit_var_family("  <family>", font_file, wdth_val)
        }
        return emit_family_list(tag, inner)
    }
    if (mode == "legacy") {
        if (fixed_w > 0) return emit_fixed_family(open_tag_of(tag), font_file, wdth_val, fixed_w)
        return emit_legacy_family(open_tag_of(tag), font_file, wdth_val)
    }
    if (fixed_w > 0) return emit_fixed_family(open_tag_of(tag), font_file, wdth_val, fixed_w)
    return emit_var_family(open_tag_of(tag), font_file, wdth_val)
}

function emit_fallbacks(    out, w) {
    link_fonts[cyrl_font] = 1
    link_fonts[fallback_font] = 1
    if (mode == "fallback") {
        out = "  <family lang=\"und-Cyrl,und-Grek\">\n"
        out = out "    <font supportedAxes=\"wght\" postScriptName=\"GoogleSans-Regular\">" cyrl_font "</font>\n"
        out = out "  </family>\n"
        out = out "  <family>\n"
        out = out "    <font supportedAxes=\"wght,ital\" postScriptName=\"RobotoFB-Regular\">" fallback_font "</font>\n"
        out = out "  </family>\n"
        return out
    }
    out = "  <family lang=\"und-Cyrl,und-Grek\">\n"
    for (w = 400; w <= 700; w += 100) {
        if (w == 600) continue
        out = out "    <font weight=\"" w "\" style=\"normal\" postScriptName=\"GoogleSans-Regular\">" cyrl_font "\n"
        out = out "      <axis tag=\"wght\" stylevalue=\"" w "\"/>\n"
        out = out "    </font>\n"
    }
    for (w = 400; w <= 700; w += 100) {
        if (w == 600) continue
        out = out "    <font weight=\"" w "\" style=\"italic\" postScriptName=\"GoogleSans-Regular\">" cyrl_font "\n"
        out = out "      <axis tag=\"wght\" stylevalue=\"" w "\"/>\n"
        out = out "    </font>\n"
    }
    out = out "  </family>\n"
    out = out "  <family>\n"
    for (w = 400; w <= 700; w += 100) {
        if (w == 600) continue
        out = out "    <font weight=\"" w "\" style=\"normal\" postScriptName=\"RobotoFB-Regular\">" fallback_font "\n"
        out = out "      <axis tag=\"ital\" stylevalue=\"0\"/>\n"
        out = out "      <axis tag=\"wdth\" stylevalue=\"100\"/>\n"
        out = out "      <axis tag=\"wght\" stylevalue=\"" w "\"/>\n"
        out = out "    </font>\n"
    }
    for (w = 400; w <= 700; w += 100) {
        if (w == 600) continue
        out = out "    <font weight=\"" w "\" style=\"italic\" postScriptName=\"RobotoFB-Regular\">" fallback_font "\n"
        out = out "      <axis tag=\"ital\" stylevalue=\"1\"/>\n"
        out = out "      <axis tag=\"wdth\" stylevalue=\"100\"/>\n"
        out = out "      <axis tag=\"wght\" stylevalue=\"" w "\"/>\n"
        out = out "    </font>\n"
    }
    out = out "  </family>\n"
    return out
}

function is_prior_module_fallback(block) {
    if (index(block, "RobotoFB-Regular") > 0) return 1
    if (index(block, "GoogleSans-Regular") > 0 && get_attr(block, "lang") == "und-Cyrl,und-Grek") return 1
    return 0
}

function emit_missing_aliases(    out) {
    if (mode == "oem") return ""
    out = ""
    if ("sans-serif" in seen_family) {
        if (!("sans-serif-thin" in seen_alias)) out = out "  <alias name=\"sans-serif-thin\" to=\"sans-serif\" weight=\"100\"/>\n"
        if (!("sans-serif-light" in seen_alias)) out = out "  <alias name=\"sans-serif-light\" to=\"sans-serif\" weight=\"300\"/>\n"
        if (!("sans-serif-medium" in seen_alias)) out = out "  <alias name=\"sans-serif-medium\" to=\"sans-serif\" weight=\"500\"/>\n"
        if (!("sans-serif-black" in seen_alias)) out = out "  <alias name=\"sans-serif-black\" to=\"sans-serif\" weight=\"900\"/>\n"
    }
    if ("sans-serif-condensed" in seen_family) {
        if (!("sans-serif-condensed-light" in seen_alias)) out = out "  <alias name=\"sans-serif-condensed-light\" to=\"sans-serif-condensed\" weight=\"300\"/>\n"
        if (!("sans-serif-condensed-medium" in seen_alias)) out = out "  <alias name=\"sans-serif-condensed-medium\" to=\"sans-serif-condensed\" weight=\"500\"/>\n"
    }
    return out
}

# Well-formedness check of the produced document: one recognised root, every
# element properly nested and closed, at least one family, and schema rules
# that Android's FontListParser / FontCustomizationParser enforce later.
function validate(s,    p, n, lt, tl, tag, nm, sp, stack, roots, fams, self, root_name, cust, cname) {
    n = length(s)
    p = 1
    sp = 0
    roots = 0
    fams = 0
    root_name = ""
    while (p <= n) {
        lt = index(substr(s, p), "<")
        if (lt == 0) break
        p += lt - 1
        tl = token_len(s, p)
        if (tl == 0) return "unterminated tag at offset " p
        tag = substr(s, p, tl)
        p += tl
        if (tag ~ /^<!--/ || tag ~ /^<!\[CDATA\[/ || tag ~ /^<\?/ || tag ~ /^<!/) continue
        if (tag ~ /^<\//) {
            nm = substr(tag, 3)
            sub(/[ \t\n>].*$/, "", nm)
            if (sp == 0) return "stray closing tag </" nm ">"
            if (stack[sp] != nm) return "closing tag </" nm "> does not match open <" stack[sp] ">"
            sp--
            continue
        }
        nm = elem_name(tag)
        if (nm == "") return "empty element name at offset " p
        self = (substr(tag, length(tag) - 1, 2) == "/>")
        if (sp == 0) {
            roots++
            if (roots > 1) return "multiple root elements"
            if (nm != "familyset" && nm != "fonts-modification") return "unsupported root element <" nm ">"
            root_name = nm
        }

        # AOSP FontCustomizationParser requires every direct family / family-list
        # under <fonts-modification> to declare a supported customizationType.
        if (root_name == "fonts-modification" && sp == 1 &&
            (nm == "family" || nm == "family-list")) {
            cust = get_attr(tag, "customizationType")
            if (cust == "")
                return "customizationType is required for <" nm "> inside <fonts-modification>"
            if (nm == "family-list" && cust != "new-named-family")
                return "family-list only supports customizationType=\"new-named-family\""
            if (cust == "new-named-family") {
                cname = get_attr(tag, "name")
                if (cname == "")
                    return "new-named-family requires a name attribute"
                if (get_attr(tag, "lang") != "" || get_attr(tag, "variant") != "")
                    return "new-named-family must not have lang/variant"
            } else if (cust == "new-locale-family") {
                if (nm != "family")
                    return "new-locale-family must be a <family> element"
                if (get_attr(tag, "lang") == "")
                    return "new-locale-family requires a lang attribute"
                cname = get_attr(tag, "operation")
                if (cname != "append" && cname != "prepend" && cname != "replace")
                    return "new-locale-family requires operation=append|prepend|replace"
            } else {
                return "unknown customizationType=" cust
            }
        }

        # FontListParser.readNamedFamily rejects lang/variant/ignore on a named
        # <family> in a normal <familyset>.
        if (root_name == "familyset" && sp == 1 && nm == "family" &&
            get_attr(tag, "name") != "" &&
            (get_attr(tag, "lang") != "" || get_attr(tag, "variant") != "" ||
             get_attr(tag, "ignore") != ""))
            return "named <family> must not have lang/variant/ignore"

        # FontListParser.readNamedFamilyList rejects these attributes on any
        # nested <family> element of a <family-list>, in every schema.
        if (sp >= 1 && nm == "family" && stack[sp] == "family-list") {
            if (get_attr(tag, "name") != "" || get_attr(tag, "lang") != "" ||
                get_attr(tag, "variant") != "" || get_attr(tag, "ignore") != "")
                return "nested <family> inside <family-list> must not have name/lang/variant/ignore"
        }

        if (nm == "family" || nm == "family-list") fams++
        if (!self) {
            sp++
            stack[sp] = nm
        }
    }
    if (roots == 0) return "no <familyset> or <fonts-modification> root found"
    if (sp != 0) return "unclosed element <" stack[sp] ">"
    if (fams == 0) return "output contains no <family> elements"
    return ""
}

function ensure_nl() {
    if (substr(out, length(out), 1) != "\n") out = out "\n"
}

function strip_gap() {
    if (gap_added != "") out = substr(out, 1, length(out) - length(gap_added))
    gap_added = ""
}

function trim_one_nl(s) {
    if (substr(s, 1, 1) == "\n") return substr(s, 2)
    return s
}
END {
    gsub(CR, "", buf)
    pos = 1
    len = length(buf)
    fallbacks_inserted = 0
    root_name = ""
    out = ""
    gap = ""
    gap_added = ""

    while (pos <= len) {
        lt = index(substr(buf, pos), "<")
        if (lt == 0) {
            out = out substr(buf, pos)
            break
        }
        gap = ""
        gap_added = ""
        if (lt > 1) {
            gap = substr(buf, pos, lt - 1)
            gap_added = gap
            out = out gap
            pos += lt - 1
        }

        tl = token_len(buf, pos)
        if (tl == 0) fail("unterminated tag at offset " pos)
        tag = substr(buf, pos, tl)
        pos += tl

        if (tag ~ /^<!--/) {
            if (index(tag, MARKER) > 0) {
                strip_gap()
                continue
            }
            out = out tag
            continue
        }
        if (tag ~ /^<!\[CDATA\[/ || tag ~ /^<\?/ || tag ~ /^<!/) {
            out = out tag
            continue
        }

        self_close = (substr(tag, length(tag) - 1, 2) == "/>")

        if (tag ~ /^<\/(familyset|fonts-modification)[ \t\n]*>/) {
            strip_gap()
            if ((mode == "fallback" || mode == "legacy") && root_name == "familyset") {
                aliases = emit_missing_aliases()
                if (aliases != "") {
                    ensure_nl()
                    out = out aliases
                }
                if (!fallbacks_inserted) {
                    ensure_nl()
                    out = out emit_fallbacks()
                    fallbacks_inserted = 1
                }
            }
            ensure_nl()
            out = out "<!-- " MARKER " v" module_ver " -->\n"
            out = out tag
            continue
        }

        if (tag ~ /^<(familyset|fonts-modification)([ \t\n>])/) {
            root_name = elem_name(tag)
            out = out tag
            continue
        }

        if (tag ~ /^<alias([ \t\n>])/) {
            aname = get_attr(tag, "name")
            if (aname != "") seen_alias[aname] = 1
            out = out tag
            continue
        }

        if (tag ~ /^<family([ \t\n>])/ || tag ~ /^<family-list([ \t\n>])/) {
            is_fl = (tag ~ /^<family-list/)

            if (self_close) {
                block = tag
            } else {
                scan = pos
                fdepth = 1
                block_end = len + 1
                while (scan <= len && fdepth > 0) {
                    nlt = index(substr(buf, scan), "<")
                    if (nlt == 0) break
                    scan += nlt - 1
                    ntl = token_len(buf, scan)
                    if (ntl == 0) { scan = len + 1; break }
                    nt = substr(buf, scan, ntl)
                    scan += ntl
                    if (nt ~ /^<!--/ || nt ~ /^<!\[CDATA\[/ || nt ~ /^<\?/ || nt ~ /^<!/) continue
                    nself = (substr(nt, length(nt) - 1, 2) == "/>")
                    if (!nself) {
                        if (is_fl && nt ~ /^<family-list([ \t\n>])/) fdepth++
                        else if (is_fl && nt ~ /^<\/family-list[ \t\n]*>/) fdepth--
                        else if (!is_fl && nt ~ /^<family([ \t\n>])/) fdepth++
                        else if (!is_fl && nt ~ /^<\/family[ \t\n]*>/) fdepth--
                    }
                    if (fdepth == 0) {
                        block_end = scan
                        break
                    }
                }
                if (fdepth != 0) fail("unterminated <" (is_fl ? "family-list" : "family") "> block")
                block = substr(buf, pos - tl, block_end - (pos - tl))
                pos = block_end
            }

            fname = get_attr(tag, "name")
            lname = tolower(fname)
            if (lname != "") seen_family[lname] = 1

            if (is_prior_module_fallback(block)) {
                strip_gap()
                continue
            }

            if (fname != "" && is_target_ui_family(lname)) {
                wdth_val = (lname ~ /condensed/) ? "75.0" : "100.0"
                fixed_w = fixed_ui_weight(lname)
                if (fixed_w == 0) fixed_w = weight_for_subfamily(lname)
                orig_f = extract_first_font(block)
                if (orig_f != "" && mode != "oem" && fixed_w == 0 && !is_weight_wrapper(lname) &&
                    orig_f !~ /(Condensed|Bold|Medium|Light|Thin|Black|SemiBold|Extra|Heavy|Italic)/) {
                    link_fonts[orig_f] = 1
                }
                if (mode == "oem") {
                    if (orig_f == "") orig_f = main_font
                    out = out emit_target_family(tag, is_fl, orig_f, wdth_val, fixed_w)
                } else if (root_name == "familyset" && fixed_w == 0 && is_weight_wrapper(lname)) {
                    subw = weight_for_subfamily(lname)
                    target_base = (lname ~ /condensed/) ? "sans-serif-condensed" : "sans-serif"
                    seen_alias[fname] = 1
                    out = out "<alias name=\"" fname "\" to=\"" target_base "\" weight=\"" subw "\"/>"
                    continue
                } else if (mode == "legacy") {
                    leg_wdth = (wdth_val == "75.0" ? "75" : "100")
                    out = out emit_target_family(tag, is_fl, main_font, leg_wdth, fixed_w)
                } else {
                    out = out emit_target_family(tag, is_fl, main_font, wdth_val, fixed_w)
                }
                continue
            }

            if (fname == "" && root_name == "familyset" &&
                (mode == "fallback" || mode == "legacy")) {
                if (get_attr(tag, "lang") == "" && get_attr(tag, "variant") == "" && block_only_ui_fonts(block)) {
                    strip_gap()
                    continue
                }
            }

            out = out block
            continue
        }

        out = out tag
    }

    err = validate(out)
    if (err != "") fail(err)
    if (mode != "oem" && root_name != "familyset")
        fail("mode " mode " requires a <familyset> root; use oem mode for <fonts-modification>")
    if ((mode == "fallback" || mode == "legacy") && !fallbacks_inserted)
        fail("no insertion point for fallback families")

    printf "%s", out

    if (link_list_out != "") {
        for (f in link_fonts) printf "%s\n", f > link_list_out
        close(link_list_out)
    }
}