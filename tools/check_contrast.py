#!/usr/bin/env python3
"""WCAG contrast for every text/background role pair, in BOTH light and dark mode (stdlib only).

Reads tokens/tokens.json (color = light tokens, dark = dark roles). Text >= 4.5, large text and
UI components >= 3.0. Prints a table and exits 1 on any failure.
Usage: python3 tools/check_contrast.py [--root DIR]
"""
import json
import pathlib
import sys

ROOT = pathlib.Path(sys.argv[sys.argv.index("--root") + 1]) if "--root" in sys.argv else pathlib.Path(__file__).resolve().parent.parent
TOK = json.loads((ROOT / "tokens/tokens.json").read_text(encoding="utf-8"))
LIGHT_TOKENS, DARK = TOK["color"], TOK["dark"]

# Role -> light token (must mirror WexPalette.light in lib/core/design/palette.dart).
LIGHT = {
    "bg": "paper", "surface": "surface", "surface2": "sunken", "line": "line", "text": "ink900",
    "muted": "muted", "disabled": "disabled", "primary": "navy600", "onPrimary": "surface", "primaryPressed": "navy700",
    "primarySoft": "navy50", "onPrimarySoft": "navy700", "accent": "sun500", "onAccent": "ink900",
    "accentSoft": "sun50", "accentInk": "sun700", "danger": "danger", "dangerBg": "dangerBg",
    "dangerText": "dangerText", "success": "success", "successBg": "successBg",
    "successText": "successText", "inverse": "ink900", "onInverse": "surface",
}
# Dark: inverse chips use primary / onPrimary (mirrors WexPalette.dark).
DARK_ROLES = {**{k: k for k in DARK}, "inverse": "primary", "onInverse": "onPrimary"}


def lum(h):
    h = h.lstrip("#")
    r, g, b = [int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)]
    f = lambda c: c / 12.92 if c <= 0.03928 else ((c + 0.055) / 1.055) ** 2.4
    return 0.2126 * f(r) + 0.7152 * f(g) + 0.0722 * f(b)


def ratio(a, b):
    la, lb = lum(a), lum(b)
    return (max(la, lb) + 0.05) / (min(la, lb) + 0.05)


# (foreground role, background role, minimum, where it is used)
ROLE_PAIRS = [
    ("text", "bg", 4.5, "body text"),
    ("text", "surface", 4.5, "body text on cards"),
    ("text", "surface2", 4.5, "text on image tiles / sunken"),
    ("muted", "bg", 4.5, "secondary text"),
    ("muted", "surface", 4.5, "secondary text on cards"),
    ("muted", "surface2", 4.5, "secondary text on sunken"),
    ("muted", "accentSoft", 4.5, "caption on the price-lock card"),
    ("primary", "bg", 4.5, "links / text buttons"),
    ("primary", "surface", 4.5, "links on cards / active nav"),
    ("onPrimary", "primary", 4.5, "primary button label"),
    ("onPrimary", "primaryPressed", 4.5, "primary button pressed"),
    ("onPrimary", "danger", 4.5, "icon on danger fill"),
    ("onPrimarySoft", "primarySoft", 4.5, "info toast / navy tag / review pill"),
    ("primary", "primarySoft", 4.5, "primary on its soft tint"),
    ("onAccent", "accent", 4.5, "amber CTA"),
    ("accentInk", "accentSoft", 4.5, "warning toast / limited-stock tag / offline banner"),
    ("dangerText", "dangerBg", 4.5, "error toast / danger tag"),
    ("successText", "successBg", 4.5, "success toast / success tag"),
    ("dangerText", "bg", 4.5, "field error text"),
    ("dangerText", "surface", 4.5, "field error text on cards"),
    ("danger", "surface", 4.5, "danger text on cards"),
    ("success", "surface", 4.5, "success text on cards"),
    ("onInverse", "inverse", 4.5, "selected chip / segment"),
    ("primary", "surface", 3.0, "focused field border (UI component)"),
    ("disabled", "surface", 1.0, "disabled (informational, exempt)"),
]
# Brand-fixed pairs (same in both modes): promo cards and the hero gradient.
FIXED_PAIRS = [
    ("surface", "navy600", 4.5, "brand symbol on navy"),
    ("surface", "navy700", 4.5, "navy promo / banner"),
    ("surface", "ink900", 4.5, "on-ink text"),
    ("onInkMuted", "ink900", 4.5, "muted on-ink text"),
    ("ink900", "sun500", 4.5, "sun promo / CTA"),
    ("navy100", "navy700", 4.5, "navy promo subtitle"),
    ("ink800", "sun500", 4.5, "sun promo subtitle"),
    ("surface", "ink800", 4.5, "sun promo badge"),
    ("muted", "sunken", 4.5, "paper promo subtitle"),
    ("ink900", "sunken", 4.5, "paper promo title"),
]

fail = 0
rows = []


def check(mode, fg_name, bg_name, fg, bg, mn, note):
    global fail
    r = ratio(fg, bg)
    ok = r >= mn
    fail += 0 if ok else 1
    rows.append((mode, f"{fg_name} on {bg_name}", r, mn, "PASS" if ok else "FAIL", note))


for fg, bg, mn, note in ROLE_PAIRS:
    check("light", fg, bg, LIGHT_TOKENS[LIGHT[fg]], LIGHT_TOKENS[LIGHT[bg]], mn, note)
for fg, bg, mn, note in ROLE_PAIRS:
    check("dark", fg, bg, DARK[DARK_ROLES[fg]], DARK[DARK_ROLES[bg]], mn, note)
for fg, bg, mn, note in FIXED_PAIRS:
    check("fixed", fg, bg, LIGHT_TOKENS[fg], LIGHT_TOKENS[bg], mn, note)

# The dark palette in the brief must stay exactly these values.
EXPECT = {"bg": "#070F1E", "surface": "#0D1A30", "surface2": "#13243F", "text": "#E8EEF8",
          "muted": "#9AA8C0", "primary": "#7EA0E6", "accent": "#F0A530"}
for k, v in EXPECT.items():
    if DARK.get(k, "").upper() != v:
        print(f"FAIL dark.{k} must be {v}, got {DARK.get(k)}")
        fail += 1

print(f"{'mode':6}{'pair':34}{'ratio':>7}  min  result  use")
for mode, pair, r, mn, res, note in rows:
    print(f"{mode:6}{pair:34}{r:7.2f}  {mn:<4} {res}    {note}")
print(f"\n{len(rows)} pairs, {fail} failing")
sys.exit(1 if fail else 0)
