#!/usr/bin/env python3
"""Generate every raster brand asset from the symbol spec (Navy). Needs Pillow (+raqm for Arabic text).

  python3 scripts/gen_brand_assets.py            # app + android + web (../wex-web) assets
Symbol (64-unit grid): squircle navy-600, white W polyline (13,19)(23,45)(32,27)(41,45)(51,19)
stroke 6.4 round caps/joins, amber dot at (51,19) r 5.4.
"""
import json, pathlib, sys
from PIL import Image, ImageDraw, ImageFont

ROOT = pathlib.Path(__file__).resolve().parent.parent
WEB = ROOT.parent / "wex-web"
C = json.loads((ROOT / "tokens/tokens.json").read_text())["color"]
NAVY, INK, SUN, PAPER, WHITE = C["navy600"], C["ink900"], C["sun500"], C["paper"], C["surface"]
SS = 4  # supersampling
W_PTS = [(13, 19), (23, 45), (32, 27), (41, 45), (51, 19)]
FONT = ROOT / "assets/fonts/IBMPlexSansArabic-Bold.ttf"


def hexrgb(h):
    h = h.lstrip("#")
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4))


def glyph(draw, k, ox, oy, stroke_col, dot_col, width=6.4):
    pts = [(ox + x * k, oy + y * k) for x, y in W_PTS]
    r = width * k / 2
    draw.line(pts, fill=stroke_col, width=int(round(width * k)), joint="curve")
    for p in (pts[0], pts[-1]):
        draw.ellipse([p[0] - r, p[1] - r, p[0] + r, p[1] + r], fill=stroke_col)
    if dot_col:
        d = 5.4 * k
        x, y = pts[-1]
        draw.ellipse([x - d, y - d, x + d, y + d], fill=dot_col)


def render(size, bg=None, radius=18, glyph_scale=1.0, glyph_col=WHITE, dot=SUN, transparent_bg=False, pad=0):
    """Square image. bg=None -> transparent. radius in 64-grid units (0 = full bleed)."""
    big = size * SS
    img = Image.new("RGBA", (big, big), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    if bg:
        if radius > 0:
            d.rounded_rectangle([pad * SS, pad * SS, big - pad * SS - 1, big - pad * SS - 1], radius=radius / 64 * (big - 2 * pad * SS), fill=hexrgb(bg))
        else:
            d.rectangle([0, 0, big, big], fill=hexrgb(bg))
    k = big / 64 * glyph_scale
    off = (big - 64 * k) / 2
    glyph(d, k, off, off, hexrgb(glyph_col), hexrgb(dot) if dot else None)
    return img.resize((size, size), Image.LANCZOS)


def save(img, path, flatten=None):
    path = pathlib.Path(path)
    path.parent.mkdir(parents=True, exist_ok=True)
    if flatten:
        bg = Image.new("RGB", img.size, hexrgb(flatten))
        bg.paste(img, mask=img.split()[3])
        bg.save(path, optimize=True)
    else:
        img.save(path, optimize=True)
    print("wrote", path.relative_to(ROOT.parent))


def lockup(width, height, fg, bg=None, scale_sym=0.62):
    """Symbol + Arabic wordmark (RTL: symbol on the right)."""
    img = Image.new("RGBA", (width * SS, height * SS), hexrgb(bg) + (255,) if bg else (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    sh = int(height * SS * scale_sym)
    sym = render(sh // SS, bg=NAVY, radius=18)
    sym = sym.resize((sh, sh), Image.LANCZOS)
    font = ImageFont.truetype(str(FONT), int(height * SS * 0.42))
    text = "ويكس تكنولوجي"
    tw = d.textlength(text, font=font, features=["-kern"] if False else None, direction="rtl", language="ar")
    gap = int(height * SS * 0.14)
    total = sh + gap + tw
    x0 = (width * SS - total) / 2
    img.alpha_composite(sym, (int(x0 + tw + gap), int((height * SS - sh) / 2)))
    d.text((x0, height * SS / 2), text, font=font, fill=hexrgb(fg), anchor="lm", direction="rtl", language="ar")
    return img.resize((width, height), Image.LANCZOS)


def app():
    a = ROOT / "assets"
    full = render(1024, bg=NAVY, radius=0, glyph_scale=0.62)        # full-bleed launcher master
    save(full, a / "icon/app_icon.png")
    save(render(1024, bg=NAVY, radius=18, glyph_scale=0.78), a / "brand/app-icon-rounded-1024.png")
    save(full, a / "brand/app-icon-ios-1024.png", flatten=NAVY)      # no alpha
    save(render(1024, bg=None, glyph_scale=0.50), a / "brand/adaptive-foreground-1024.png")
    save(render(512, bg=NAVY, radius=18, glyph_scale=0.78), a / "brand/play-store-512.png")
    save(render(256, bg=None, glyph_scale=0.9, glyph_col=WHITE, dot=None), a / "brand/notification-glyph-256.png")
    save(lockup(1200, 320, INK), a / "brand/lockup-ink.png")
    save(lockup(1200, 320, WHITE), a / "brand/lockup-white.png")
    # Android resources
    res = ROOT / "android/app/src/main/res"
    dens = {"mdpi": 1, "hdpi": 1.5, "xhdpi": 2, "xxhdpi": 3, "xxxhdpi": 4}
    for n, m in dens.items():
        save(render(int(48 * m), bg=NAVY, radius=18, glyph_scale=0.78), res / f"mipmap-{n}/ic_launcher.png")
        save(render(int(108 * m), bg=None, glyph_scale=0.50), res / f"drawable-{n}/ic_launcher_foreground.png")
        save(render(int(24 * m), bg=None, glyph_scale=0.95, glyph_col=WHITE, dot=None), res / f"drawable-{n}/ic_stat_wex.png")
        save(render(int(96 * m), bg=None, glyph_scale=0.62), res / f"drawable-{n}/splash_icon.png")


def web():
    if not WEB.exists():
        print("wex-web not found; skipping web assets")
        return
    p = WEB / "public"
    for s, name in [(192, "icons/icon-192.png"), (512, "icons/icon-512.png"), (96, "icons/badge-96.png")]:
        save(render(s, bg=NAVY, radius=18, glyph_scale=0.78) if "badge" not in name else render(s, bg=None, glyph_scale=0.95, dot=None), p / name)
    save(render(180, bg=NAVY, radius=0, glyph_scale=0.62), p / "icons/apple-touch-icon.png", flatten=NAVY)
    save(render(512, bg=NAVY, radius=0, glyph_scale=0.5), p / "icons/maskable-512.png", flatten=NAVY)
    save(render(32, bg=NAVY, radius=18, glyph_scale=0.8), p / "favicon.png")
    save(render(512, bg=NAVY, radius=18, glyph_scale=0.8), p / "assets/icon-x.png")
    save(lockup(480, 128, INK), p / "assets/logo.png")
    save(lockup(480, 128, WHITE), p / "assets/logo-white.png")
    # admin PWA icons
    save(render(192, bg=INK, radius=18, glyph_scale=0.78), p / "admin/icons/admin-192.png")
    save(render(512, bg=INK, radius=18, glyph_scale=0.78), p / "admin/icons/admin-512.png")
    save(render(512, bg=INK, radius=0, glyph_scale=0.5), p / "admin/icons/admin-maskable-512.png", flatten=INK)
    save(render(180, bg=INK, radius=0, glyph_scale=0.62), p / "admin/icons/admin-apple-touch-180.png", flatten=INK)
    # Open Graph 1200x630: ink hero with lockup (the one allowed gradient is approximated by a flat ink here)
    og = Image.new("RGB", (1200, 630), hexrgb(INK))
    lk = lockup(900, 240, WHITE)
    og.paste(lk, ((1200 - 900) // 2, 150), lk)
    f = ImageFont.truetype(str(FONT), 40)
    d = ImageDraw.Draw(og)
    d.text((600, 440), "أجهزة مستوردة بأسعار واضحة", font=f, fill=hexrgb(C["navy100"]), anchor="mm", direction="rtl", language="ar")
    og.save(p / "og-share-1200x630.png", optimize=True)
    print("wrote og-share")
    # iOS startup images (portrait): paper background + symbol
    for w, h in [(1170, 2532), (1290, 2796), (750, 1334), (1125, 2436)]:
        im = Image.new("RGB", (w, h), hexrgb(PAPER))
        sym = render(int(w * 0.22), bg=NAVY, radius=18)
        im.paste(sym, ((w - sym.width) // 2, (h - sym.height) // 2), sym)
        pth = p / f"splash/ios-{w}x{h}.png"
        pth.parent.mkdir(parents=True, exist_ok=True)
        im.save(pth, optimize=True)
        print("wrote", pth.relative_to(ROOT.parent))


if __name__ == "__main__":
    app()
    web()
