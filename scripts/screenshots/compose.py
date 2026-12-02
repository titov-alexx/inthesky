#!/usr/bin/env python3
"""Builds assets/hero-dark.jpg and assets/hero-light.jpg: three popover screenshots cut out of
their desktop and placed side by side on a calm background (the README picks one by colour scheme).

Usage: python3 scripts/screenshots/compose.py [output-dir]

Raw screenshots live in scripts/screenshots/raw/. Take them with a pure black wallpaper behind the
popover and its menu bar item (Cmd+Shift+4, then a region that includes both). The script finds each
popover as the non-black area below the menu bar and crops the menu bar along with it, so no crop
boxes are needed. Needs Pillow and numpy.
"""
import os
import sys
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))
RAW = os.path.join(HERE, "raw")
OUT_DIR = sys.argv[1] if len(sys.argv) > 1 else os.path.join(HERE, "..", "..", "assets")

SHOTS = ["flights-list.png", "detail-vueling.png", "space.png"]      # left to right
MENU_BAR = 31          # rows above this belong to the menu bar and are ignored
BLACK = 14             # luminance up to this counts as the black wallpaper
RADIUS = 14            # corner radius of each cut-out, in source pixels
PAD = 14               # black margin kept around the popover (1x pixels)
GAP = 44               # space between popovers (1x pixels)
MARGIN_X, MARGIN_Y = 110, 90
SCALE = 2              # render at 2x so the banner stays sharp on Retina screens

THEMES = {
    "dark": dict(
        corner_a=(62, 70, 88), corner_b=(15, 18, 24),            # slate, lighter top-left to deep bottom-right
        glow=(120, 140, 175), glow_alpha=0.22,
        rings=(255, 255, 255, 14), shadow=(0, 0, 0, 175), edge=(255, 255, 255, 46)),
    "light": dict(
        corner_a=(244, 246, 249), corner_b=(206, 213, 224),
        glow=(255, 255, 255), glow_alpha=0.65,
        rings=(40, 55, 80, 16), shadow=(20, 32, 56, 120), edge=(255, 255, 255, 60)),
}


def popover_box(img):
    lum = img.convert("L").crop((0, MENU_BAR, img.width, img.height)).point(lambda v: 255 if v > BLACK else 0)
    l, t, r, b = lum.getbbox()
    return (l, t + MENU_BAR, r, b + MENU_BAR)


def card_box(img):
    """Crop from the top of the screenshot (menu bar included) to just below the popover."""
    l, t, r, b = popover_box(img)
    return (max(0, l - PAD), 0, min(img.width, r + PAD), min(img.height, b + PAD))


def rounded(img, radius):
    mask = Image.new("L", img.size, 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, img.width - 1, img.height - 1), radius, fill=255)
    out = img.convert("RGBA")
    out.putalpha(mask)
    return out


def background(w, h, t):
    """Diagonal gradient, a soft light behind the middle, and a faint grain so the gradient doesn't band."""
    y, x = np.mgrid[0:h, 0:w].astype(np.float32)
    d = np.clip((x / w * 0.65 + y / h * 0.35), 0, 1)[..., None]
    a, b = np.array(t["corner_a"], np.float32), np.array(t["corner_b"], np.float32)
    img = a + (b - a) * d
    cx, cy = w / 2, h / 2
    r2 = ((x - cx) / (w * 0.30)) ** 2 + ((y - cy) / (h * 0.62)) ** 2
    glow = np.exp(-r2)[..., None] * t["glow_alpha"]
    img = img * (1 - glow) + np.array(t["glow"], np.float32) * glow
    img += np.random.default_rng(3).normal(0, 1.1, (h, w, 1)).astype(np.float32)
    return Image.fromarray(np.clip(img, 0, 255).astype(np.uint8)).convert("RGBA")


def rings(size, center, radii, color, width):
    layer = Image.new("RGBA", size, (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    cx, cy = center
    for r in radii:
        d.ellipse((cx - r, cy - r, cx + r, cy + r), outline=color, width=width)
    return layer


def build(cards, name, t):
    gap, mx, my = GAP * SCALE, MARGIN_X * SCALE, MARGIN_Y * SCALE
    width = mx * 2 + sum(c.width for c in cards) + gap * (len(cards) - 1)
    height = my * 2 + max(c.height for c in cards)
    canvas = background(width, height, t)
    radii = [int(height * f) for f in (0.42, 0.62, 0.82, 1.02)]
    canvas = Image.alpha_composite(canvas, rings(canvas.size, (width // 2, height // 2), radii, t["rings"], SCALE * 2))

    x = mx
    for c in cards:
        y = (height - c.height) // 2
        shadow = Image.new("RGBA", canvas.size, (0, 0, 0, 0))
        shadow.paste(t["shadow"], (x, y + 22 * SCALE), c.getchannel("A"))
        canvas = Image.alpha_composite(canvas, shadow.filter(ImageFilter.GaussianBlur(26 * SCALE)))
        canvas.alpha_composite(c, (x, y))
        edge = Image.new("RGBA", canvas.size, (0, 0, 0, 0))
        ImageDraw.Draw(edge).rounded_rectangle((x, y, x + c.width - 1, y + c.height - 1), RADIUS * SCALE,
                                               outline=t["edge"], width=SCALE)
        canvas = Image.alpha_composite(canvas, edge)
        x += c.width + gap

    path = os.path.join(OUT_DIR, f"hero-{name}.jpg")
    os.makedirs(OUT_DIR, exist_ok=True)
    canvas.convert("RGB").save(path, quality=92, optimize=True, progressive=True)
    print(f"wrote {os.path.normpath(path)} ({width}x{height})")


def main():
    cards = []
    for name in SHOTS:
        src = Image.open(os.path.join(RAW, name)).convert("RGB")
        img = src.crop(card_box(src))
        cards.append(rounded(img.resize((img.width * SCALE, img.height * SCALE), Image.LANCZOS), RADIUS * SCALE))
    for name, t in THEMES.items():
        build(cards, name, t)


main()
