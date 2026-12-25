#!/usr/bin/env python3
"""Color-vision deficiency (CVD) QA helper for Monsoon Lines screenshots.

Generates grayscale, protanopia, deuteranopia, tritanopia (Machado 2009 linear
RGB transforms at severity 1.0), and a 2x2 labeled contact sheet PNG.

Usage:
    python3 tools/cvd_check.py path/to/screenshot.png [--out-dir path/to/out]
"""

import argparse
import os
import sys
from PIL import Image, ImageDraw, ImageFont

# Machado, Oliveira & Fernandes (2009), severity = 1.0, applied in linear RGB.
CVD_MATRICES = {
    "protanopia": (
        (0.152286, 1.052583, -0.204868),
        (0.114503, 0.786281, 0.099216),
        (-0.003882, -0.048116, 1.051998),
    ),
    "deuteranopia": (
        (0.367322, 0.860646, -0.227968),
        (0.280085, 0.672501, 0.047413),
        (-0.011820, 0.042940, 0.968881),
    ),
    "tritanopia": (
        (1.255528, -0.076749, -0.178779),
        (-0.078411, 0.930809, 0.147602),
        (0.004733, 0.691367, 0.303900),
    ),
}


def _build_srgb_to_linear_lut() -> list[float]:
    lut = []
    for i in range(256):
        c = i / 255.0
        if c <= 0.04045:
            lut.append(c / 12.92)
        else:
            lut.append(((c + 0.055) / 1.055) ** 2.4)
    return lut


def _linear_to_srgb_u8(val: float) -> int:
    if val <= 0.0:
        return 0
    if val >= 1.0:
        return 255
    if val <= 0.0031308:
        s = val * 12.92
    else:
        s = 1.055 * (val ** (1.0 / 2.4)) - 0.055
    return max(0, min(255, int(round(s * 255.0))))


_SRGB_TO_LIN = _build_srgb_to_linear_lut()


def apply_matrix(img_rgb: Image.Image, mat: tuple[tuple[float, float, float], ...]) -> Image.Image:
    w, h = img_rgb.size
    src = img_rgb.tobytes()
    out = bytearray(len(src))
    (m00, m01, m02), (m10, m11, m12), (m20, m21, m22) = mat
    lut = _SRGB_TO_LIN
    cache: dict[int, int] = {}

    def to_u8(x: float) -> int:
        q = int(round(max(0.0, min(1.0, x)) * 4096.0))
        cached = cache.get(q)
        if cached is not None:
            return cached
        res = _linear_to_srgb_u8(q / 4096.0)
        cache[q] = res
        return res

    for i in range(0, len(src), 3):
        rl = lut[src[i]]
        gl = lut[src[i + 1]]
        bl = lut[src[i + 2]]
        out[i] = to_u8(m00 * rl + m01 * gl + m02 * bl)
        out[i + 1] = to_u8(m10 * rl + m11 * gl + m12 * bl)
        out[i + 2] = to_u8(m20 * rl + m21 * gl + m22 * bl)

    return Image.frombytes("RGB", (w, h), bytes(out))


def make_grayscale(img_rgb: Image.Image) -> Image.Image:
    return img_rgb.convert("L").convert("RGB")


def build_contact_sheet(panels: list[tuple[str, Image.Image]]) -> Image.Image:
    pad = 16
    label_h = 34
    pw, ph = panels[0][1].size
    # Cap individual panel size in contact sheet for fast viewing if very large
    max_pw = 540
    if pw > max_pw:
        scale = max_pw / float(pw)
        pw = int(round(pw * scale))
        ph = int(round(ph * scale))
        resized = [(lbl, im.resize((pw, ph), Image.Resampling.LANCZOS)) for lbl, im in panels]
    else:
        resized = panels

    sheet_w = pad * 3 + pw * 2
    sheet_h = pad * 3 + (ph + label_h) * 2
    sheet = Image.new("RGB", (sheet_w, sheet_h), (239, 230, 210))
    draw = ImageDraw.Draw(sheet)
    try:
        font = ImageFont.load_default(size=20)
    except TypeError:
        font = ImageFont.load_default()

    coords = [
        (pad, pad),
        (pad * 2 + pw, pad),
        (pad, pad * 2 + ph + label_h),
        (pad * 2 + pw, pad * 2 + ph + label_h),
    ]
    for (label, im), (x, y) in zip(resized, coords):
        draw.rectangle([x - 1, y - 1, x + pw, y + ph + label_h], outline=(90, 75, 60), width=1)
        draw.rectangle([x, y, x + pw, y + label_h], fill=(43, 36, 30))
        draw.text((x + 12, y + 6), label, fill=(239, 230, 210), font=font)
        sheet.paste(im, (x, y + label_h))
    return sheet


def process_image(input_path: str, out_dir: str | None = None) -> list[str]:
    if not os.path.isfile(input_path):
        raise FileNotFoundError(f"Input image not found: {input_path}")
    target_dir = out_dir or os.path.dirname(os.path.abspath(input_path))
    os.makedirs(target_dir, exist_ok=True)
    stem = os.path.splitext(os.path.basename(input_path))[0]

    img_rgb = Image.open(input_path).convert("RGB")
    gray = make_grayscale(img_rgb)
    prot = apply_matrix(img_rgb, CVD_MATRICES["protanopia"])
    deut = apply_matrix(img_rgb, CVD_MATRICES["deuteranopia"])
    trit = apply_matrix(img_rgb, CVD_MATRICES["tritanopia"])

    outputs = [
        (os.path.join(target_dir, f"{stem}_grayscale.png"), gray),
        (os.path.join(target_dir, f"{stem}_protanopia.png"), prot),
        (os.path.join(target_dir, f"{stem}_deuteranopia.png"), deut),
        (os.path.join(target_dir, f"{stem}_tritanopia.png"), trit),
    ]
    saved_paths: list[str] = []
    for path, im in outputs:
        im.save(path)
        saved_paths.append(path)

    sheet = build_contact_sheet([
        ("Grayscale (Luminance)", gray),
        ("Protanopia (No Red)", prot),
        ("Deuteranopia (No Green)", deut),
        ("Tritanopia (No Blue)", trit),
    ])
    sheet_path = os.path.join(target_dir, f"{stem}_cvd_sheet.png")
    sheet.save(sheet_path)
    saved_paths.append(sheet_path)
    return saved_paths


def main() -> int:
    parser = argparse.ArgumentParser(description="Generate CVD simulation variants and 2x2 contact sheet.")
    parser.add_argument("input", help="Path to input PNG screenshot")
    parser.add_argument("--out-dir", default=None, help="Output directory (defaults to input directory)")
    args = parser.parse_args()
    saved = process_image(args.input, args.out_dir)
    for p in saved:
        print(f"wrote {p}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
