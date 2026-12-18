# Copyright (c) 2026 Online Tech Support LLC. SPDX-License-Identifier: MIT
#!/usr/bin/env python3
"""Generates NorthernLive launcher icons (adaptive + legacy + 512 store icon).

Run from the project root:  python3 tool/generate_icons.py
Requires Pillow.
"""
from __future__ import annotations

import math
import pathlib

from PIL import Image, ImageDraw, ImageFilter

ROOT = pathlib.Path(__file__).resolve().parent.parent
RES = ROOT / "android" / "app" / "src" / "main" / "res"
ASSETS = ROOT / "assets" / "icon"

S = 4  # supersample factor
SIZE = 1024
W = SIZE * S

NAVY = (7, 19, 31)
TEAL_DARK = (11, 107, 100)
TEAL = (51, 214, 196)
TEAL_LIGHT = (125, 240, 226)
WHITE = (255, 255, 255)


def lerp(a, b, t):
    return tuple(int(round(a[i] + (b[i] - a[i]) * t)) for i in range(3))


def gradient_background(size: int = W) -> Image.Image:
    """Diagonal navy -> teal gradient with a soft glow behind the mark."""
    small = 384
    base = Image.new("RGB", (small, small), NAVY)
    px = base.load()
    for y in range(small):
        ty = y / (small - 1)
        for x in range(small):
            tx = x / (small - 1)
            t = min(1.0, max(0.0, (tx * 0.55 + ty * 0.85) - 0.12))
            px[x, y] = lerp(NAVY, TEAL_DARK, t ** 1.15)
    base = base.resize((size, size), Image.BICUBIC)

    # soft radial glow centered slightly above center (computed small, then scaled)
    gsize = 384
    glow = Image.new("L", (gsize, gsize), 0)
    gd = ImageDraw.Draw(glow)
    cx, cy = gsize * 0.5, gsize * 0.46
    r = gsize * 0.55
    gd.ellipse((cx - r, cy - r, cx + r, cy + r), fill=110)
    glow = glow.filter(ImageFilter.GaussianBlur(gsize * 0.16)).resize((size, size), Image.BICUBIC)
    teal_layer = Image.new("RGB", (size, size), (18, 132, 121))
    return Image.composite(teal_layer, base, glow)


def draw_mark(draw: ImageDraw.ImageDraw, canvas: int, color=WHITE, arc_color=TEAL, scale=1.0):
    """Draws the play triangle flanked by broadcast arcs, centered in canvas.

    Art is kept inside the central 66% safe zone for adaptive icons.
    """
    cx = canvas / 2
    cy = canvas / 2
    safe = canvas * 0.66 * scale
    stroke = max(2, int(safe * 0.08))

    # Broadcast arcs: two per side, opening outward, flat clean ends.
    outer_r = safe * 0.54
    inner_r = safe * 0.37
    span = 42  # degrees each side of horizontal
    for r, width in ((outer_r, int(stroke * 0.78)), (inner_r, stroke)):
        box = (cx - r, cy - r, cx + r, cy + r)
        draw.arc(box, start=-span, end=span, fill=arc_color, width=width)
        draw.arc(box, start=180 - span, end=180 + span, fill=arc_color, width=width)


def mark_layer(size: int, color=WHITE, arc_color=TEAL, scale: float = 1.0) -> Image.Image:
    layer = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    draw = ImageDraw.Draw(layer)
    draw_mark(draw, size, color=color, arc_color=arc_color, scale=scale)

    # Play triangle, geometrically centered, corners rounded via blur+threshold.
    cx, cy = size / 2, size / 2
    safe = size * 0.66 * scale
    tri_w = safe * 0.33
    tri_h = safe * 0.43
    tx = cx - tri_w / 2 + safe * 0.032
    top = (tx, cy - tri_h / 2)
    right = (tx + tri_w, cy)
    bottom = (tx, cy + tri_h / 2)
    mask = Image.new("L", (size, size), 0)
    ImageDraw.Draw(mask).polygon([top, right, bottom], fill=255)
    mask = mask.filter(ImageFilter.GaussianBlur(max(1.0, tri_h * 0.10)))
    mask = mask.point(lambda v: 255 if v >= 140 else 0)
    fill = Image.new("RGBA", (size, size), color + (255,))
    fill.putalpha(mask)
    return Image.alpha_composite(layer, fill)


def rounded_mask(size: int, radius_ratio: float = 0.225) -> Image.Image:
    mask = Image.new("L", (size, size), 0)
    d = ImageDraw.Draw(mask)
    r = int(size * radius_ratio)
    d.rounded_rectangle((0, 0, size - 1, size - 1), radius=r, fill=255)
    return mask


def circle_mask(size: int) -> Image.Image:
    mask = Image.new("L", (size, size), 0)
    d = ImageDraw.Draw(mask)
    d.ellipse((0, 0, size - 1, size - 1), fill=255)
    return mask


def build_full_icon(size: int, round_icon: bool = False) -> Image.Image:
    bg = gradient_background(size).convert("RGBA")
    # Slight darkening toward bottom for depth.
    shade = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    sd = ImageDraw.Draw(shade)
    for y in range(size):
        alpha = int(40 * (y / size) ** 2)
        sd.line((0, y, size, y), fill=(0, 0, 0, alpha))
    bg = Image.alpha_composite(bg, shade)
    # Foreground art slightly smaller than safe zone for legacy icon.
    fg = mark_layer(size, WHITE, TEAL, scale=0.86)
    full = Image.alpha_composite(bg, fg)
    mask = circle_mask(size) if round_icon else rounded_mask(size)
    out = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    out.paste(full, (0, 0), mask)
    return out


def main() -> None:
    ASSETS.mkdir(parents=True, exist_ok=True)

    # Adaptive background + foreground (full-bleed, mark in safe zone).
    background = gradient_background(W).convert("RGBA")
    background.resize((SIZE, SIZE), Image.LANCZOS).save(
        RES / "drawable-nodpi" / "ic_launcher_background.png", optimize=True
    ) if (RES / "drawable-nodpi").exists() else None
    (RES / "drawable-nodpi").mkdir(parents=True, exist_ok=True)
    background.resize((SIZE, SIZE), Image.LANCZOS).save(
        RES / "drawable-nodpi" / "ic_launcher_background.png", optimize=True
    )
    foreground = mark_layer(W, WHITE, TEAL, scale=0.92)
    foreground.resize((SIZE, SIZE), Image.LANCZOS).save(
        RES / "drawable-nodpi" / "ic_launcher_foreground.png", optimize=True
    )
    monochrome = mark_layer(W, WHITE, WHITE, scale=0.92)
    monochrome.resize((SIZE, SIZE), Image.LANCZOS).save(
        RES / "drawable-nodpi" / "ic_launcher_monochrome.png", optimize=True
    )

    # Legacy mipmap icons and round icons.
    densities = {
        "mdpi": 48,
        "hdpi": 72,
        "xhdpi": 96,
        "xxhdpi": 144,
        "xxxhdpi": 192,
    }
    for density, px in densities.items():
        folder = RES / f"mipmap-{density}"
        folder.mkdir(parents=True, exist_ok=True)
        build_full_icon(W).resize((px, px), Image.LANCZOS).save(
            folder / "ic_launcher.png", optimize=True
        )
        build_full_icon(W, round_icon=True).resize((px, px), Image.LANCZOS).save(
            folder / "ic_launcher_round.png", optimize=True
        )

    # 512 px store icon (full square art, no transparency needed).
    store = build_full_icon(W).resize((512, 512), Image.LANCZOS)
    store_bg = Image.new("RGB", (512, 512), NAVY)
    store_bg.paste(store, (0, 0), store)
    store_bg.save(ASSETS / "ic_launcher_512.png", optimize=True)

    # 1024 px source preview for docs.
    preview = build_full_icon(W).resize((1024, 1024), Image.LANCZOS)
    preview_bg = Image.new("RGB", (1024, 1024), NAVY)
    preview_bg.paste(preview, (0, 0), preview)
    preview_bg.save(ASSETS / "ic_launcher_1024.png", optimize=True)
    print("Icons written to", RES, "and", ASSETS)


if __name__ == "__main__":
    main()
