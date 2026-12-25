#!/usr/bin/env python3
"""Procedural offline survey-map app icon generator for Monsoon Lines.

Generates anti-aliased RGBA PNG icons in assets/icons/ using Pillow:
  - icon.png (512x512): legacy launcher icon & Godot project icon
  - icon_foreground.png (432x432): Android adaptive icon foreground (safe-zone centered)
  - icon_background.png (432x432): Android adaptive icon background (vellum + contours)
  - icon_monochrome.png (432x432): Android 13+ themed icon silhouette (alpha mask)

Usage:
    python3 tools/generate_icon.py
"""

from __future__ import annotations

import math
import os
from typing import Sequence

from PIL import Image, ImageDraw

OUT_DIR = os.path.join(
    os.path.dirname(os.path.dirname(os.path.abspath(__file__))),
    "assets",
    "icons",
)

# Exact tokens from src/view/palette.gd (SurveyPalette)
PAPER_BG = (239, 230, 210, 255)      # #EFE6D2
ELEV_0 = (231, 222, 200, 255)        # #E7DEC8
ELEV_1 = (221, 208, 180, 255)        # #DDD0B4
ELEV_2 = (208, 191, 155, 255)        # #D0BF9B
ELEV_3 = (191, 170, 129, 255)        # #BFAA81

INK_SOFT = (90, 75, 60, 255)         # #5A4B3C
INK_GRID = (90, 75, 60, 28)          # faint warm sepia ruling
INK_CONTOUR = (90, 75, 60, 96)       # crisp topographic contour line

P1_TERRA = (200, 90, 50, 255)        # #C85A32
P1_DARK = (142, 59, 29, 255)         # #8E3B1D
P1_LIGHT = (238, 212, 199, 255)      # #EED4C7

P2_INDIGO = (74, 63, 122, 255)       # #4A3F7A
P2_DARK = (47, 39, 82, 255)          # #2F2752
P2_LIGHT = (216, 212, 232, 255)      # #D8D4E8

WATER_DEEP = (22, 78, 115, 255)      # #164E73
WATER_SOLID = (36, 116, 156, 255)    # #24749C
WATER_WASH = (42, 127, 168, 122)     # #2A7FA8 translucent wash
WATER_WAVE = (234, 246, 250, 220)    # #EAF6FA highlight ripple

CROP_GREEN = (95, 141, 62, 255)      # #5F8D3E
CROP_DARK = (62, 98, 38, 255)        # #3E6226
CROP_GOLD = (212, 161, 42, 255)      # #D4A12A


def cubic_bezier(
    p0: tuple[float, float],
    p1: tuple[float, float],
    p2: tuple[float, float],
    p3: tuple[float, float],
    steps: int = 96,
) -> list[tuple[float, float]]:
    pts: list[tuple[float, float]] = []
    for i in range(steps + 1):
        t = i / steps
        mt = 1.0 - t
        x = (
            mt**3 * p0[0]
            + 3 * mt**2 * t * p1[0]
            + 3 * mt * t**2 * p2[0]
            + t**3 * p3[0]
        )
        y = (
            mt**3 * p0[1]
            + 3 * mt**2 * t * p1[1]
            + 3 * mt * t**2 * p2[1]
            + t**3 * p3[1]
        )
        pts.append((x, y))
    return pts


def offset_curve(
    pts: Sequence[tuple[float, float]],
    offset_fn,
) -> list[tuple[float, float]]:
    """Offset a polyline along its left normal by offset_fn(t)."""
    out: list[tuple[float, float]] = []
    n = len(pts)
    for i, (x, y) in enumerate(pts):
        x0, y0 = pts[max(0, i - 1)]
        x1, y1 = pts[min(n - 1, i + 1)]
        dx, dy = x1 - x0, y1 - y0
        length = math.hypot(dx, dy) or 1.0
        nx, ny = -dy / length, dx / length
        d = offset_fn(i / max(1, n - 1))
        out.append((x + nx * d, y + ny * d))
    return out


def ribbon_polygon(
    center: Sequence[tuple[float, float]],
    half_width_fn,
) -> list[tuple[float, float]]:
    left = offset_curve(center, lambda t: half_width_fn(t))
    right = offset_curve(center, lambda t: -half_width_fn(t))
    return left + list(reversed(right))


def draw_background_layer(size: int) -> Image.Image:
    """Warm vellum parchment base with separate alpha-composited contours and survey grid."""
    img = Image.new("RGBA", (size, size), PAPER_BG)

    # Top-left & bottom-right symmetric corner terrace hills leaving a clean center valley
    contour_layer = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    cd = ImageDraw.Draw(contour_layer)
    stroke_w = max(2, round(size * 0.005))

    for cx, cy in [(-size * 0.05, -size * 0.04), (size * 1.05, size * 1.04)]:
        for radius_frac, fill in [
            (0.66, ELEV_0),
            (0.51, ELEV_1),
            (0.37, ELEV_2),
            (0.24, ELEV_3),
        ]:
            r = size * radius_frac
            pts = []
            for k in range(120):
                ang = math.radians(k * 3.0)
                wobble = 1.0 + 0.045 * math.sin(ang * 3.0 + 0.6) + 0.025 * math.cos(ang * 5.0 - 0.3)
                pts.append((cx + math.cos(ang) * r * wobble, cy + math.sin(ang) * r * wobble))
            cd.polygon(pts, fill=fill)
            cd.line(pts + [pts[0]], fill=INK_CONTOUR, width=stroke_w)

    img = Image.alpha_composite(img, contour_layer)

    # Separate layer so faint sepia grid tints the terraces rather than erasing their alpha
    grid_layer = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    gd = ImageDraw.Draw(grid_layer)
    step = size / 8.0
    gw = max(1, round(size * 0.003))
    for i in range(1, 8):
        pos = round(i * step)
        gd.line([(pos, 0), (pos, size)], fill=INK_GRID, width=gw)
        gd.line([(0, pos), (size, pos)], fill=INK_GRID, width=gw)

    return Image.alpha_composite(img, grid_layer)


def draw_paddy_sprout(
    draw: ImageDraw.ImageDraw,
    cx: float,
    cy: float,
    scale: float,
    leaf_color: tuple[int, int, int, int],
    stem_color: tuple[int, int, int, int],
) -> None:
    """Crisp geometric paddy sprout with twin arching leaves and a golden grain."""
    stem_w = max(2, round(scale * 0.16))
    draw.line([(cx, cy + scale * 0.42), (cx, cy - scale * 0.22)], fill=stem_color, width=stem_w)
    # Rounded base anchor
    br = stem_w * 0.5
    draw.ellipse([cx - br, cy + scale * 0.42 - br, cx + br, cy + scale * 0.42 + br], fill=stem_color)

    left_pts = (
        cubic_bezier(
            (cx, cy + scale * 0.08),
            (cx - scale * 0.26, cy - scale * 0.08),
            (cx - scale * 0.54, cy - scale * 0.34),
            (cx - scale * 0.68, cy - scale * 0.18),
            steps=20,
        )
        + cubic_bezier(
            (cx - scale * 0.68, cy - scale * 0.18),
            (cx - scale * 0.48, cy - scale * 0.06),
            (cx - scale * 0.28, cy + scale * 0.24),
            (cx, cy + scale * 0.24),
            steps=20,
        )
    )
    draw.polygon(left_pts, fill=leaf_color)

    right_pts = (
        cubic_bezier(
            (cx, cy - scale * 0.06),
            (cx + scale * 0.26, cy - scale * 0.22),
            (cx + scale * 0.56, cy - scale * 0.48),
            (cx + scale * 0.70, cy - scale * 0.30),
            steps=20,
        )
        + cubic_bezier(
            (cx + scale * 0.70, cy - scale * 0.30),
            (cx + scale * 0.48, cy - scale * 0.18),
            (cx + scale * 0.28, cy + scale * 0.12),
            (cx, cy + scale * 0.12),
            steps=20,
        )
    )
    draw.polygon(right_pts, fill=leaf_color)

    gr = scale * 0.15
    draw.ellipse([cx - gr, cy - scale * 0.38 - gr, cx + gr, cy - scale * 0.38 + gr], fill=CROP_GOLD)


def rounded_diamond_pts(cx: float, cy: float, rad: float, corner_ratio: float = 0.08) -> list[tuple[float, float]]:
    """Diamond polygon with subtle chamfered corners so edges stay crisp with zero miter spikes."""
    verts = [(cx, cy - rad), (cx + rad, cy), (cx, cy + rad), (cx - rad, cy)]
    out: list[tuple[float, float]] = []
    for i in range(4):
        p_prev = verts[(i - 1) % 4]
        p_curr = verts[i]
        p_next = verts[(i + 1) % 4]
        a = (
            p_curr[0] + (p_prev[0] - p_curr[0]) * corner_ratio,
            p_curr[1] + (p_prev[1] - p_curr[1]) * corner_ratio,
        )
        b = (
            p_curr[0] + (p_next[0] - p_curr[0]) * corner_ratio,
            p_curr[1] + (p_next[1] - p_curr[1]) * corner_ratio,
        )
        out.append(a)
        out.append(b)
    return out


def draw_foreground_emblem(
    size: int,
    safe_scale: float = 1.0,
    show_frame: bool = False,
    taper_river: bool = True,
) -> Image.Image:
    """Draws the iconic monsoon contour river + P1 terracotta diamond + P2 indigo circle."""
    canvas = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    d = ImageDraw.Draw(canvas)

    def pt(nx: float, ny: float) -> tuple[float, float]:
        return (
            size * (0.5 + (nx - 0.5) * safe_scale),
            size * (0.5 + (ny - 0.5) * safe_scale),
        )

    sc = size * safe_scale

    # River S-curve flowing diagonally down through the terraced valley
    if taper_river:
        river_center = cubic_bezier(
            pt(0.11, 0.16),
            pt(0.45, 0.14),
            pt(0.55, 0.86),
            pt(0.89, 0.84),
            steps=110,
        )
    else:
        # Full-bleed extension behind the rounded survey frame on standalone icon.png
        river_center = cubic_bezier(
            (-size * 0.04, size * 0.13),
            (size * 0.44, size * 0.12),
            (size * 0.56, size * 0.88),
            (size * 1.04, size * 0.87),
            steps=120,
        )

    def end_taper(t: float) -> float:
        if not taper_river:
            return 1.0
        return 0.72 + 0.28 * math.sin(math.pi * t)

    def draw_endcaps(draw_ctx: ImageDraw.ImageDraw, half_w_base: float, color: tuple[int, int, int, int]) -> None:
        if not taper_river:
            return
        for idx, t_val in ((0, 0.0), (-1, 1.0)):
            cx_e, cy_e = river_center[idx]
            r_e = sc * half_w_base * end_taper(t_val)
            draw_ctx.ellipse([cx_e - r_e, cy_e - r_e, cx_e + r_e, cy_e + r_e], fill=color)

    # Outer translucent watercolor wash
    wash_layer = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    wd = ImageDraw.Draw(wash_layer)
    outer_wash = ribbon_polygon(
        river_center,
        lambda t: sc * (0.105 + 0.025 * math.sin(math.pi * t)) * end_taper(t),
    )
    wd.polygon(outer_wash, fill=WATER_WASH)
    draw_endcaps(wd, 0.105, WATER_WASH)
    canvas = Image.alpha_composite(canvas, wash_layer)
    d = ImageDraw.Draw(canvas)

    # Ink topographic bank lines
    bank_w = max(2, round(sc * 0.011))
    bank_l = offset_curve(
        river_center,
        lambda t: sc * (0.125 + 0.020 * math.sin(math.pi * t)) * end_taper(t),
    )
    bank_r = offset_curve(
        river_center,
        lambda t: -sc * (0.125 + 0.020 * math.sin(math.pi * t)) * end_taper(t),
    )
    d.line(bank_l, fill=INK_SOFT, width=bank_w, joint="curve")
    d.line(bank_r, fill=INK_SOFT, width=bank_w, joint="curve")
    if taper_river:
        for ends in (bank_l, bank_r):
            for ex, ey in (ends[0], ends[-1]):
                rr = bank_w * 0.45
                d.ellipse([ex - rr, ey - rr, ex + rr, ey + rr], fill=INK_SOFT)

    # Main cerulean river channel + deep thalweg
    main_river = ribbon_polygon(
        river_center,
        lambda t: sc * (0.068 + 0.022 * math.sin(math.pi * t)) * end_taper(t),
    )
    d.polygon(main_river, fill=WATER_SOLID)
    draw_endcaps(d, 0.068, WATER_SOLID)

    deep_river = ribbon_polygon(
        river_center,
        lambda t: sc * (0.032 + 0.010 * math.sin(math.pi * t)) * end_taper(t),
    )
    d.polygon(deep_river, fill=WATER_DEEP)
    draw_endcaps(d, 0.032, WATER_DEEP)

    # Crisp highlight ripple dashes with rounded caps
    wave_w = max(2, round(sc * 0.011))
    for s_idx, e_idx, off in [(20, 52, 0.016), (58, 92, -0.018)]:
        seg = offset_curve(river_center[s_idx:e_idx], lambda t, o=off: sc * o)
        d.line(seg, fill=WATER_WAVE, width=wave_w, joint="curve")
        for ex, ey in (seg[0], seg[-1]):
            r = wave_w * 0.45
            d.ellipse([ex - r, ey - r, ex + r, ey + r], fill=WATER_WAVE)

    # Outer double-ruled survey border on standalone icon.png (drawn after river so river tucks cleanly)
    if show_frame:
        m1 = round(size * 0.052)
        m2 = round(size * 0.069)
        d.rounded_rectangle(
            [m1, m1, size - m1, size - m1],
            radius=round(size * 0.088),
            outline=(90, 75, 60, 190),
            width=max(2, round(size * 0.008)),
        )
        d.rounded_rectangle(
            [m2, m2, size - m2, size - m2],
            radius=round(size * 0.072),
            outline=(90, 75, 60, 115),
            width=max(2, round(size * 0.004)),
        )

    # Balanced P1/P2 double-encoded emblems with soft ground shadows
    p2_cx, p2_cy = pt(0.72, 0.28)
    p1_cx, p1_cy = pt(0.28, 0.72)
    r_p2 = sc * 0.172
    r_p1 = sc * 0.195
    sh = sc * 0.018

    # P2 Indigo double-ring circle
    shadow_layer = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    sd = ImageDraw.Draw(shadow_layer)
    sd.ellipse(
        [p2_cx - r_p2, p2_cy - r_p2 + sh, p2_cx + r_p2, p2_cy + r_p2 + sh],
        fill=(43, 36, 30, 56),
    )
    sd.polygon(rounded_diamond_pts(p1_cx, p1_cy + sh, r_p1), fill=(43, 36, 30, 58))
    canvas = Image.alpha_composite(canvas, shadow_layer)
    d = ImageDraw.Draw(canvas)

    d.ellipse(
        [p2_cx - r_p2, p2_cy - r_p2, p2_cx + r_p2, p2_cy + r_p2],
        fill=P2_DARK,
    )
    r_p2_mid = r_p2 * 0.90
    d.ellipse(
        [p2_cx - r_p2_mid, p2_cy - r_p2_mid, p2_cx + r_p2_mid, p2_cy + r_p2_mid],
        fill=P2_INDIGO,
    )
    r_p2_in = r_p2 * 0.69
    d.ellipse(
        [p2_cx - r_p2_in, p2_cy - r_p2_in, p2_cx + r_p2_in, p2_cy + r_p2_in],
        fill=P2_LIGHT,
    )
    draw_paddy_sprout(d, p2_cx, p2_cy + r_p2 * 0.07, r_p2 * 0.58, CROP_GREEN, CROP_DARK)

    # P1 Terracotta concentric rounded diamond (layered polygons = flawless sharp edges)
    d.polygon(rounded_diamond_pts(p1_cx, p1_cy, r_p1), fill=P1_DARK)
    d.polygon(rounded_diamond_pts(p1_cx, p1_cy, r_p1 * 0.90), fill=P1_TERRA)
    d.polygon(rounded_diamond_pts(p1_cx, p1_cy, r_p1 * 0.69), fill=P1_LIGHT)
    draw_paddy_sprout(d, p1_cx, p1_cy + r_p1 * 0.07, r_p1 * 0.52, CROP_GREEN, CROP_DARK)

    return canvas


def build_monochrome_icon(size: int) -> Image.Image:
    """Clean single-ink silhouette for Android 13+ themed launcher icons."""
    canvas = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    d = ImageDraw.Draw(canvas)
    safe = 0.62

    def pt(nx: float, ny: float) -> tuple[float, float]:
        return (
            size * (0.5 + (nx - 0.5) * safe),
            size * (0.5 + (ny - 0.5) * safe),
        )

    sc = size * safe
    white = (255, 255, 255, 255)

    river_center = cubic_bezier(
        pt(0.11, 0.16),
        pt(0.45, 0.14),
        pt(0.55, 0.86),
        pt(0.89, 0.84),
        steps=100,
    )

    def end_taper(t: float) -> float:
        return 0.72 + 0.28 * math.sin(math.pi * t)

    main_river = ribbon_polygon(
        river_center,
        lambda t: sc * (0.072 + 0.022 * math.sin(math.pi * t)) * end_taper(t),
    )
    d.polygon(main_river, fill=white)
    for idx, t_val in ((0, 0.0), (-1, 1.0)):
        cx_e, cy_e = river_center[idx]
        r_e = sc * 0.072 * end_taper(t_val)
        d.ellipse([cx_e - r_e, cy_e - r_e, cx_e + r_e, cy_e + r_e], fill=white)

    p2_cx, p2_cy = pt(0.72, 0.28)
    p1_cx, p1_cy = pt(0.28, 0.72)
    r_p2 = sc * 0.172
    r_p1 = sc * 0.195

    d.ellipse([p2_cx - r_p2, p2_cy - r_p2, p2_cx + r_p2, p2_cy + r_p2], fill=white)
    ri = r_p2 * 0.56
    d.ellipse([p2_cx - ri, p2_cy - ri, p2_cx + ri, p2_cy + ri], fill=(0, 0, 0, 0))

    d.polygon(rounded_diamond_pts(p1_cx, p1_cy, r_p1), fill=white)
    d.polygon(rounded_diamond_pts(p1_cx, p1_cy, r_p1 * 0.54), fill=(0, 0, 0, 0))

    return canvas


def main() -> None:
    os.makedirs(OUT_DIR, exist_ok=True)
    ss = 2  # 2x supersampling for crisp anti-aliased contours

    # 1. Standalone 512x512 icon (full-bleed river + double-ruled survey border)
    bg_512 = draw_background_layer(512 * ss)
    fg_512 = draw_foreground_emblem(512 * ss, safe_scale=0.90, show_frame=True, taper_river=False)
    icon_512 = Image.alpha_composite(bg_512, fg_512).resize((512, 512), Image.Resampling.LANCZOS)
    icon_512.save(os.path.join(OUT_DIR, "icon.png"), "PNG", optimize=True)

    # 2. Adaptive background 432x432
    bg_432 = draw_background_layer(432 * ss).resize((432, 432), Image.Resampling.LANCZOS)
    bg_432.save(os.path.join(OUT_DIR, "icon_background.png"), "PNG", optimize=True)

    # 3. Adaptive foreground 432x432 (centered strictly inside Android 66% adaptive safe zone)
    fg_432 = draw_foreground_emblem(432 * ss, safe_scale=0.62, show_frame=False, taper_river=True).resize(
        (432, 432), Image.Resampling.LANCZOS
    )
    fg_432.save(os.path.join(OUT_DIR, "icon_foreground.png"), "PNG", optimize=True)

    # 4. Adaptive monochrome 432x432
    mono_432 = build_monochrome_icon(432 * ss).resize((432, 432), Image.Resampling.LANCZOS)
    mono_432.save(os.path.join(OUT_DIR, "icon_monochrome.png"), "PNG", optimize=True)

    for fname in ("icon.png", "icon_background.png", "icon_foreground.png", "icon_monochrome.png"):
        path = os.path.join(OUT_DIR, fname)
        with Image.open(path) as im:
            print(f"Wrote {path} ({im.size[0]}x{im.size[1]} {im.mode}, {os.path.getsize(path)} bytes)")


if __name__ == "__main__":
    main()
