#!/usr/bin/env python3
"""Birthday's look for Discord (Sunbird): prints birthday.theme.css.in. Run by build.sh.

Discord is one more panel of the shell (docs/DESIGN_SYSTEM.md): words on black, in an opening torn in the flesh.
Which token takes which ink is decided here, by its name; the rules for the elements are in rules.css, the flesh is
the font of guts_font.py, and the inks themselves come from the shell (apply-app-theme.py: write_discord).
"""
import re
import sys


# The first pattern that fits a token's name gives its ink.
TOKENS = [
    # Status. No green here: who is there shines, who is not is dark.
    (r"(status-(online|positive)|voice-(connected|speaking)|status-speaking|feedback-positive|success)"
     r"(?!.*background)", "pale"),
    (r"status-idle|status-warning|feedback-warning|badge-warning-background|notice-text-warning|warning-text", "fat"),
    (r"status-(dnd|danger)|feedback-critical|voice-disconnected|notice-text-critical|toast-critical-border|"
     r"critical-(primary|secondary)-(text|icon)|critical-(icon|text)|error", "urgent"),
    (r"status-(offline|invisible)", "faint"),
    # Filled blocks and what is written on them.
    (r"(badge|button-filled|control-(primary|critical-primary|connected)).*(text|icon)|"
     r"switch-thumb-.*selected|checkbox-icon|radio-thumb|send-button-icon", "pale"),
    (r"badge-(notification|critical|primary)?-?background|background-feedback-notification", "deeper"),
    (r"(control-(primary|critical-primary|connected)|button-filled-brand|button-danger)-background-(hover|active)",
     "deeper"),
    (r"(control-(primary|critical-primary|connected)|button-filled-brand|button-danger).*background", "deep"),
    (r"control-.*background-(hover|active)|togglebutton.*background", "hover"),
    (r"control-.*background", "none"),
    (r"(switch|checkbox|radio|slider|progressbar).*(selected|indicator|foreground)", "blood"),
    (r"(switch|checkbox|radio).*background|(slider|progressbar)-track", "raised"),
    (r"switch-thumb", "hush"),
    # Lines.
    (r"border-(focus|active)|border.*(selected|reacted)|input-border-(active|hover)", "blood"),
    (r"app-frame-border|(control|icon-only|primary|secondary).*border|chat-border", "none"),
    (r"border|spine|divider", "dusk"),
    # What a pointer does.
    (r"scrollbar.*track", "none"),
    (r"scrollbar.*thumb", "dusk"),
    (r"(mention|highlight|reacted).*background.*|background.*(selected|active|strong|pressed|focus)|"
     r"(pressed|active)-bg", "chosen"),
    (r"background.*hover|hover.*background|background-(mod|modifier)|interactive.*background", "hover"),
    # Words.
    (r"placeholder|markdown-syntax|interactive-muted|(text|icon)-muted", "faint"),
    (r"(link|brand)(?!.*background)|mention-foreground", "blood"),
    (r"(text|icon|header|interactive).*(strong|primary|hover|active|selected)|text-code|input-text", "pale"),
    (r"text-(normal|default)$", "rose"),
    (r"header-secondary|text-subtle|channels-default|chat-text-muted|channel-icon|icon|-text|text-", "hush"),
    # Grounds: open to the flesh, but for what lies over other words.
    (r"scrim", "scrim"),
    (r"floating|overlay|modal|surface|blur-fallback|toast|notice|card|profile|bubble|popout|menu|tooltip|"
     r"embed|spoiler|code|tile|image|alt$", "raised"),
    (r"background|bg|fill", "none"),
]


def ink_of(token):
    for pattern, ink in TOKENS:
        if re.search(pattern, token):
            return ink
    return "hush"


def guts(where, half, name, text, a, b):
    """One tissue of one half of the flesh, as text beside an element."""
    at = "left: %dpx; bottom: %dpx;" % (a, b) if half == "low" else "right: %dpx; top: %dpx;" % (a, b)
    return ("%s { content: \"%s\"; color: $%s; font-family: \"Birthday Guts\"; font-size: 100px; font-weight: 400;"
            " line-height: 100px; position: absolute; %s width: 2700px; height: 100px; }"
            % (where, text[half, name], {"flesh": "meat"}.get(name, name), at))


def template(tokens, text, rules):
    out = ["""/**
 * @name Birthday
 * @description Words on black, in an opening torn in the guts of the shell. Written by Birthday.
 * @author birthday
 * @version 1.0.0
 * @mode dark
 */
"""]
    # The first one that is installed decides.
    for font in ("Birthday Words", "Gallant Raster Term"):
        for family in ("gg sans", "gg sans mono", "ABC Ginto Nord", "ABC Ginto Normal", "ABC Ginto Rounded"):
            out.append('@font-face { font-family: "%s"; src: local("%s"); }' % (family, font))
    out.append(":root {\n  --radius-scale: 0;")
    for name, ink in (("bg-tertiary", "none"), ("bg-secondary", "none"), ("bg-primary", "none"),
                      ("bg-elevated", "raised"), ("accent-color", "blood"), ("text-normal", "rose"),
                      ("ui-border-color", "dusk")):
        out.append("  --%s: $%s;" % (name, ink))
    out += ["  --%s: $%s;" % (t, ink_of(t)) for t in tokens]
    out.append("}")
    # A row of the flesh is written guts(half, tissue, left/bottom or right/top).
    out.append(re.sub(r"^(\S.*?) \{ guts\((\w+), (\w+), (-?\d+), (-?\d+)\) \}$",
                      lambda m: guts(m[1], m[2], m[3], text, int(m[4]), int(m[5])), rules, flags=re.M))
    return "\n".join(out) + "\n"


if __name__ == "__main__":
    # Run by build.sh.
    text = {tuple(l.split()[:2]): l.split()[2] for l in open(sys.argv[2]) if l.strip()}
    sys.stdout.write(template(open(sys.argv[1]).read().split(), text, open(sys.argv[3]).read()))
