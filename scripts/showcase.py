#!/usr/bin/env python3
"""Build 5x4 visual QA review sheets and Before_After_Showcase.jpg from batch_meta.json."""

import argparse
import json
import math
import os
import sys
from PIL import Image, ImageDraw

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, SCRIPT_DIR)
import grade
import media_io


def build_review_sheets(recs, out_dir):
    per_sheet = 20
    cols, rows = 5, 4
    cell_w, cell_h = 330, 440
    pad, hdr_h = 16, 46
    f_hdr = media_io.get_font(20)
    f_lbl = media_io.get_font(11)
    saved = []

    num_sheets = max(1, math.ceil(len(recs) / per_sheet))
    for s in range(num_sheets):
        batch = recs[s * per_sheet : (s + 1) * per_sheet]
        canvas = Image.new("RGB", (cols * cell_w + pad * 2, hdr_h + rows * cell_h + pad * 2), (24, 25, 30))
        draw = ImageDraw.Draw(canvas)
        draw.text((pad, 12), f"Visual QA Review {s + 1}/{num_sheets} ({len(batch)} exports)", fill=(245, 245, 250), font=f_hdr)
        for i, rec in enumerate(batch):
            r, c = divmod(i, cols)
            x0 = pad + c * cell_w
            y0 = hdr_h + pad + r * cell_h
            draw.rectangle([x0 + 4, y0 + 4, x0 + cell_w - 4, y0 + cell_h - 4], fill=(38, 40, 48))
            with Image.open(rec["output"]) as im:
                im = im.convert("RGB")
                im.thumbnail((cell_w - 20, cell_h - 58), Image.Resampling.LANCZOS)
                canvas.paste(im, (x0 + (cell_w - im.width) // 2, y0 + 8))
            draw.rectangle([x0 + 6, y0 + cell_h - 46, x0 + cell_w - 6, y0 + cell_h - 6], fill=(14, 15, 19))
            lbl1 = f"{rec.get('num', i+1):02d} {rec.get('slug', os.path.basename(rec['output']))[:26]}"
            lbl2 = f"{rec.get('platform', '')} | {rec.get('look', '')} | {rec.get('width', '')}x{rec.get('height', '')}"
            draw.text((x0 + 10, y0 + cell_h - 42), lbl1, fill=(245, 245, 250), font=f_lbl)
            draw.text((x0 + 10, y0 + cell_h - 24), lbl2, fill=(255, 215, 125), font=f_lbl)
        out_path = os.path.join(out_dir, f"review_{s + 1:02d}.jpg")
        canvas.save(out_path, "JPEG", quality=88)
        saved.append(out_path)
    return saved


def build_showcase(recs, out_path, count=12):
    if len(recs) <= count:
        picks = recs
    else:
        step = len(recs) / count
        picks = [recs[int(i * step)] for i in range(count)]

    pair_cols = 2
    pair_rows = max(1, math.ceil(len(picks) / pair_cols))
    thumb_w, thumb_h, gap = 300, 375, 8
    pair_w = thumb_w * 2 + gap + 20
    pair_h = thumb_h + 64
    pad, hdr_h = 26, 84
    canvas = Image.new("RGB", (pair_cols * pair_w + pad * (pair_cols + 1), hdr_h + pair_rows * pair_h + pad * (pair_rows + 1)), (18, 19, 23))
    draw = ImageDraw.Draw(canvas)
    f_title = media_io.get_font(26)
    f_sub = media_io.get_font(14)
    f_lbl = media_io.get_font(12)
    f_tag = media_io.get_font(11)

    draw.text((pad, 18), "social-darkroom | Before & After Showcase", fill=(245, 246, 250), font=f_title)
    draw.text((pad, 52), "Left: Original camera frame (EXIF-oriented)   •   Right: Graded social-ready sRGB export", fill=(185, 190, 200), font=f_sub)

    for i, rec in enumerate(picks):
        r, c = divmod(i, pair_cols)
        x0 = pad + c * (pair_w + pad)
        y0 = hdr_h + pad + r * (pair_h + pad)
        draw.rectangle([x0, y0, x0 + pair_w, y0 + pair_h], fill=(28, 30, 36))

        orig_im = media_io.load_image_rgb(rec["input"])
        orig_im.thumbnail((thumb_w, thumb_h), Image.Resampling.LANCZOS)
        canvas.paste(orig_im, (x0 + 10 + (thumb_w - orig_im.width) // 2, y0 + 10 + (thumb_h - orig_im.height) // 2))
        draw.rectangle([x0 + 14, y0 + 14, x0 + 78, y0 + 34], fill=(0, 0, 0))
        draw.text((x0 + 21, y0 + 18), "BEFORE", fill=(220, 220, 225), font=f_tag)

        with Image.open(rec["output"]) as aft_im:
            aft_im = aft_im.convert("RGB")
            aft_im.thumbnail((thumb_w, thumb_h), Image.Resampling.LANCZOS)
            ax = x0 + 10 + thumb_w + gap + (thumb_w - aft_im.width) // 2
            ay = y0 + 10 + (thumb_h - aft_im.height) // 2
            canvas.paste(aft_im, (ax, ay))
        draw.rectangle([x0 + 14 + thumb_w + gap, y0 + 14, x0 + 70 + thumb_w + gap, y0 + 34], fill=(242, 184, 75))
        draw.text((x0 + 21 + thumb_w + gap, y0 + 18), "AFTER", fill=(18, 18, 22), font=f_tag)

        look_label = grade.LOOKS.get(rec.get("look", ""), {}).get("label", rec.get("look", ""))
        lut_note = rec.get("lut", "none")
        draw.text((x0 + 12, y0 + thumb_h + 18), f"{rec.get('slug', os.path.basename(rec['output']))[:42]}  ({rec.get('platform', '')})", fill=(242, 242, 248), font=f_lbl)
        draw.text((x0 + 12, y0 + thumb_h + 39), f"Look: {look_label}  •  LUT: {lut_note}", fill=(160, 210, 255), font=f_tag)

    os.makedirs(os.path.dirname(os.path.abspath(out_path)), exist_ok=True)
    canvas.save(out_path, "JPEG", quality=90)
    return out_path


def main():
    ap = argparse.ArgumentParser(description="Generate QA review sheets and Before_After_Showcase.jpg")
    ap.add_argument("--meta", required=True, help="Path to batch_meta.json from grade.py")
    ap.add_argument("--out-dir", required=True, help="Output directory for review sheets and showcase")
    ap.add_argument("--showcase-count", type=int, default=12, help="Number of pairs in Before_After_Showcase.jpg")
    args = ap.parse_args()

    with open(args.meta, encoding="utf-8") as f:
        recs = json.load(f)
    os.makedirs(args.out_dir, exist_ok=True)
    sheets = build_review_sheets(recs, args.out_dir)
    showcase = build_showcase(recs, os.path.join(args.out_dir, "Before_After_Showcase.jpg"), count=args.showcase_count)
    print(f"Saved {len(sheets)} review sheet(s) and {showcase}")


if __name__ == "__main__":
    main()
