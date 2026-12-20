#!/usr/bin/env python3
"""Core multi-platform photo grading CLI for social-darkroom.

Supports:
  - 8 built-in looks (Clean Editorial + open-source film & cinematic .cube LUTs)
  - 11 platform presets (Instagram, Facebook, WhatsApp/Telegram HD, X, Threads)
  - Single photo, folder batch, or declarative JSON recipe mode
  - JPG/PNG/WEBP/TIFF + HEIC + camera RAW (via media_io.py)
  - Authentic sRGB ICC embedding, 2x grading resolution, Lanczos downscale + light sharpening
"""

import argparse
import io
import json
import os
import shutil
import subprocess
import sys
import tempfile
from PIL import Image, ImageFilter

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
DEFAULT_LUT_DIR = os.path.normpath(os.path.join(SCRIPT_DIR, "..", "resources", "luts"))
sys.path.insert(0, SCRIPT_DIR)
import media_io

LOOKS = {
    "editorial": {
        "lut": None, "lut_strength": 0.0,
        "gamma": 1.03, "brightness": 0.01, "contrast": 1.05, "saturation": 1.04,
        "warmth": 0.015, "shadow_lift": False, "highlight_rolloff": True,
        "grain": 0, "vignette": 0.0, "label": "Clean Editorial",
    },
    "portra400": {
        "lut": "kodak_portra_400.cube", "lut_strength": 0.48,
        "gamma": 1.04, "brightness": 0.01, "contrast": 1.02, "saturation": 1.03,
        "warmth": 0.02, "shadow_lift": True, "highlight_rolloff": True,
        "grain": 3, "vignette": 0.0, "label": "Kodak Portra 400",
    },
    "fuji400h": {
        "lut": "fuji_400h.cube", "lut_strength": 0.48,
        "gamma": 1.03, "brightness": 0.01, "contrast": 1.03, "saturation": 1.02,
        "warmth": -0.005, "shadow_lift": True, "highlight_rolloff": True,
        "grain": 3, "vignette": 0.0, "label": "Fuji 400H",
    },
    "classic_chrome": {
        "lut": "fuji_xtrans_iii_classic_chrome.cube", "lut_strength": 0.52,
        "gamma": 1.00, "brightness": 0.0, "contrast": 1.05, "saturation": 0.96,
        "warmth": 0.0, "shadow_lift": False, "highlight_rolloff": True,
        "grain": 3, "vignette": 0.10, "label": "Fuji Classic Chrome",
    },
    "kodachrome64": {
        "lut": "kodak_kodachrome_64.cube", "lut_strength": 0.46,
        "gamma": 1.00, "brightness": 0.0, "contrast": 1.06, "saturation": 1.04,
        "warmth": 0.018, "shadow_lift": False, "highlight_rolloff": True,
        "grain": 3, "vignette": 0.08, "label": "Kodachrome 64",
    },
    "slay_portrait": {
        "lut": "slay-05-portrait.cube", "lut_strength": 0.45,
        "gamma": 1.03, "brightness": 0.01, "contrast": 1.03, "saturation": 1.02,
        "warmth": 0.015, "shadow_lift": True, "highlight_rolloff": True,
        "grain": 2, "vignette": 0.08, "label": "Slay Portrait",
    },
    "moody_amber": {
        "lut": "slay-01-amber.cube", "lut_strength": 0.50,
        "gamma": 0.96, "brightness": -0.01, "contrast": 1.08, "saturation": 1.00,
        "warmth": 0.025, "shadow_lift": False, "highlight_rolloff": True,
        "grain": 4, "vignette": 0.22, "label": "Moody Amber",
    },
    "moody_chrome": {
        "lut": "fuji_xtrans_iii_classic_chrome.cube", "lut_strength": 0.58,
        "gamma": 0.96, "brightness": -0.01, "contrast": 1.08, "saturation": 0.92,
        "warmth": -0.01, "shadow_lift": False, "highlight_rolloff": True,
        "grain": 4, "vignette": 0.22, "label": "Moody Chrome",
    },
}

# Platform export presets
PLATFORMS = {
    "ig-feed": {"mode": "fixed", "w": 1080, "h": 1350, "border": "auto", "margin": 40, "quality": 92, "max_bytes": None, "label": "Instagram Feed 4:5 (1080×1350)"},
    "ig-grid": {"mode": "fixed", "w": 1080, "h": 1440, "border": "auto", "margin": 40, "quality": 92, "max_bytes": None, "label": "Instagram Grid 3:4 (1080×1440)"},
    "ig-crop": {"mode": "fixed", "w": 1080, "h": 1350, "border": "none", "margin": 0, "quality": 92, "max_bytes": None, "label": "Instagram 4:5 Full Crop (1080×1350)"},
    "ig-story": {"mode": "fixed", "w": 1080, "h": 1920, "border": "auto", "margin": 36, "quality": 92, "max_bytes": None, "label": "Instagram Story 9:16 (1080×1920)"},
    "fb-feed": {"mode": "fb_feed", "w": 1080, "h": 1350, "long_edge": 2048, "border": "none", "margin": 0, "quality": 92, "max_bytes": None, "label": "Facebook Feed (4:5 vert / 2048px horiz)"},
    "fb-album": {"mode": "native", "long_edge": 2048, "border": "none", "margin": 0, "quality": 92, "max_bytes": None, "label": "Facebook HD Album (2048px)"},
    "fb-story": {"mode": "fixed", "w": 1080, "h": 1920, "border": "auto", "margin": 36, "quality": 92, "max_bytes": None, "label": "Facebook Story 9:16 (1080×1920)"},
    "fb-cover": {"mode": "fixed", "w": 1640, "h": 624, "border": "none", "margin": 0, "quality": 92, "max_bytes": None, "label": "Facebook Cover (1640×624)"},
    "whatsapp-hd": {"mode": "native", "long_edge": 2048, "border": "none", "margin": 0, "quality": 88, "max_bytes": 1_450_000, "label": "WhatsApp / Telegram HD (2048px <1.45MB)"},
    "x-post": {"mode": "native", "long_edge": 2048, "border": "none", "margin": 0, "quality": 92, "max_bytes": None, "label": "X / Twitter (2048px native)"},
    "threads": {"mode": "fixed", "w": 1080, "h": 1440, "border": "auto", "margin": 40, "quality": 92, "max_bytes": None, "label": "Threads 3:4 (1080×1440)"},
}


def smart_crop(im, target_w, target_h, crop_x=0.5, crop_y=0.3):
    w, h = im.size
    target_ratio = target_w / target_h
    cur_ratio = w / h
    if cur_ratio > target_ratio:
        # wider than target -> crop horizontally
        new_w = max(1, int(round(h * target_ratio)))
        x0 = int(round(max(0.0, min(1.0, crop_x)) * (w - new_w)))
        return im.crop((x0, 0, x0 + new_w, h))
    new_h = max(1, int(round(w / target_ratio)))
    y0 = int(round(max(0.0, min(1.0, crop_y)) * (h - new_h)))
    return im.crop((0, y0, w, y0 + new_h))


def build_filter_graph(cfg, lut_basename=None):
    stages = [
        f"eq=gamma={cfg['gamma']:.3f}:brightness={cfg['brightness']:.3f}"
        f":contrast={cfg['contrast']:.3f}:saturation={cfg['saturation']:.3f}"
    ]

    pts = ["0/0"]
    if cfg.get("shadow_lift"):
        pts.extend(["0.08/0.11", "0.25/0.28"])
    else:
        pts.append("0.20/0.20")
    pts.append("0.55/0.55")
    if cfg.get("highlight_rolloff"):
        pts.extend(["0.85/0.83", "1/0.96"])
    else:
        pts.append("1/1")
    stages.append(f"curves=master='{' '.join(pts)}'")

    warmth = float(cfg.get("warmth", 0.0))
    if abs(warmth) > 0.001:
        rs = round(-warmth * 0.25, 4)
        bs = round(warmth * 0.25, 4)
        rm = round(warmth, 4)
        bm = round(-warmth, 4)
        rh = round(warmth * 0.8, 4)
        bh = round(-warmth * 0.8, 4)
        stages.append(f"colorbalance=rs={rs}:bs={bs}:rm={rm}:bm={bm}:rh={rh}:bh={bh}")

    pre_chain = ",".join(stages)
    strength = float(cfg.get("lut_strength", 0.0))

    post = []
    grain = int(cfg.get("grain", 0))
    if grain > 0:
        post.append(f"noise=alls={grain}:allf=t+u")
    vig = float(cfg.get("vignette", 0.0))
    if vig > 0:
        angle = 0.28 + vig * 1.15
        post.append(f"vignette=angle={angle:.3f}")
    post.append("unsharp=3:3:0.25:3:3:0.0")
    post_chain = ",".join(post)

    if lut_basename and strength > 0.01:
        s = max(0.0, min(1.0, strength))
        return (
            f"[0:v]{pre_chain},split=2[base][tolut];"
            f"[tolut]lut3d=file={lut_basename}:interp=tetrahedral[lutted];"
            f"[base][lutted]blend=all_expr='A*(1-{s:.3f})+B*{s:.3f}',"
            f"{post_chain}[outv]"
        )
    return f"[0:v]{pre_chain},{post_chain}[outv]"


def compute_layout(im, platform, border_mode="auto", crop_x=0.5, crop_y=0.3, preview_max=None):
    spec = PLATFORMS[platform]
    w, h = im.size
    is_vert = h > w

    use_border = False
    if spec["mode"] == "fixed":
        out_w, out_h = spec["w"], spec["h"]
        b_mode = spec["border"] if border_mode == "auto" else border_mode
        if b_mode == "white":
            use_border = True
        elif b_mode == "auto":
            # Add gallery white border when orientation doesn't match target aspect nicely
            src_ratio = w / h
            dst_ratio = out_w / out_h
            use_border = (dst_ratio < 1.0 and src_ratio > 1.08) or (dst_ratio > 1.0 and src_ratio < 0.92)
        margin = spec.get("margin", 40) if use_border else 0
    elif spec["mode"] == "fb_feed":
        if is_vert:
            out_w, out_h, margin = 1080, 1350, 0
        else:
            scale = spec["long_edge"] / max(w, h)
            out_w, out_h, margin = int(round(w * scale)), int(round(h * scale)), 0
    else:  # native
        scale = min(1.0, spec["long_edge"] / max(w, h))
        out_w, out_h, margin = max(1, int(round(w * scale))), max(1, int(round(h * scale))), 0

    if use_border:
        avail_w = out_w - margin * 2
        avail_h = out_h - margin * 2
        scale = min(avail_w / w, avail_h / h)
        inner_w = max(1, int(round(w * scale)))
        inner_h = max(1, int(round(h * scale)))
        work_im = im
    else:
        inner_w, inner_h = out_w, out_h
        work_im = smart_crop(im, out_w, out_h, crop_x=crop_x, crop_y=crop_y) if spec["mode"] in ("fixed", "fb_feed") and (spec["mode"] == "fixed" or is_vert) else im

    if preview_max:
        p_scale = min(1.0, preview_max / max(out_w, out_h))
        out_w = max(1, int(round(out_w * p_scale)))
        out_h = max(1, int(round(out_h * p_scale)))
        inner_w = max(1, int(round(inner_w * p_scale)))
        inner_h = max(1, int(round(inner_h * p_scale)))
        grade_w, grade_h = inner_w, inner_h
    else:
        grade_w, grade_h = inner_w * 2, inner_h * 2
        if max(grade_w, grade_h) > 3200:
            cap = 3200 / max(grade_w, grade_h)
            grade_w, grade_h = int(round(grade_w * cap)), int(round(grade_h * cap))

    work_resized = work_im.resize((grade_w, grade_h), Image.Resampling.LANCZOS)
    return {
        "work": work_resized,
        "out_w": out_w,
        "out_h": out_h,
        "inner_w": inner_w,
        "inner_h": inner_h,
        "use_border": use_border,
        "is_vertical": is_vert,
        "quality": spec["quality"],
        "max_bytes": spec["max_bytes"],
    }


def encode_jpeg_bytes(im, quality=92, max_bytes=None, srgb_icc=None):
    q = quality
    while True:
        buf = io.BytesIO()
        kw = {"format": "JPEG", "quality": q, "subsampling": 0 if q >= 90 else 1, "optimize": True}
        if srgb_icc:
            kw["icc_profile"] = srgb_icc
        im.save(buf, **kw)
        data = buf.getvalue()
        if not max_bytes or len(data) <= max_bytes or q <= 76:
            return data, q
        q -= 3


def grade_photo_to_bytes(
    input_path,
    look="editorial",
    platform="ig-feed",
    border="auto",
    crop_x=0.5,
    crop_y=0.3,
    custom_lut=None,
    overrides=None,
    srgb_icc=None,
    preview_max=None,
    source_image=None,
):
    if look not in LOOKS:
        raise ValueError(f"Unknown look {look!r}. Choose from: {sorted(LOOKS)}")
    if platform not in PLATFORMS:
        raise ValueError(f"Unknown platform {platform!r}. Choose from: {sorted(PLATFORMS)}")

    cfg = dict(LOOKS[look])
    if overrides:
        for k, v in overrides.items():
            if v is not None:
                cfg[k] = v

    if srgb_icc is None:
        srgb_icc = media_io.load_srgb_icc()

    im = source_image if source_image is not None else media_io.load_image_rgb(input_path)
    layout = compute_layout(im, platform, border_mode=border, crop_x=crop_x, crop_y=crop_y, preview_max=preview_max)

    lut_source = None
    lut_used_name = "none"
    if custom_lut:
        lut_source = os.path.abspath(custom_lut)
        lut_used_name = os.path.basename(lut_source)
    elif cfg.get("lut"):
        lut_source = os.path.join(DEFAULT_LUT_DIR, cfg["lut"])
        lut_used_name = cfg["lut"]

    with tempfile.TemporaryDirectory() as tmp:
        src_png = os.path.join(tmp, "src.png")
        out_png = os.path.join(tmp, "out.png")
        layout["work"].save(src_png, "PNG")

        lut_basename = None
        if lut_source and os.path.exists(lut_source) and float(cfg.get("lut_strength", 0.0)) > 0.01:
            # Copy LUT into temp working directory under a safe bare filename so spaces/colons never break ffmpeg lut3d
            lut_basename = "active.cube"
            shutil.copy2(lut_source, os.path.join(tmp, lut_basename))

        fgraph = build_filter_graph(cfg, lut_basename=lut_basename)
        cmd = [
            media_io.FFMPEG_BIN, "-v", "error",
            "-i", src_png,
            "-filter_complex", fgraph,
            "-map", "[outv]",
            "-frames:v", "1",
            "-y", out_png,
        ]
        res = subprocess.run(cmd, cwd=tmp, capture_output=True, text=True)
        if res.returncode != 0:
            raise RuntimeError(f"ffmpeg failed for {input_path}:\n{res.stderr}")

        with Image.open(out_png) as graded:
            graded = graded.convert("RGB")
            inner = graded.resize((layout["inner_w"], layout["inner_h"]), Image.Resampling.LANCZOS)
            inner = inner.filter(ImageFilter.UnsharpMask(radius=0.8, percent=45, threshold=3))
            if layout["use_border"]:
                final_im = Image.new("RGB", (layout["out_w"], layout["out_h"]), (255, 255, 255))
                final_im.paste(inner, ((layout["out_w"] - layout["inner_w"]) // 2, (layout["out_h"] - layout["inner_h"]) // 2))
            else:
                final_im = inner

    jpg_bytes, used_q = encode_jpeg_bytes(
        final_im,
        quality=84 if preview_max else layout["quality"],
        max_bytes=None if preview_max else layout["max_bytes"],
        srgb_icc=srgb_icc,
    )
    return jpg_bytes, {
        "is_vertical": layout["is_vertical"],
        "look": look,
        "platform": platform,
        "lut": lut_used_name if lut_basename else "none",
        "width": layout["out_w"],
        "height": layout["out_h"],
        "border": layout["use_border"],
        "quality": used_q,
        "size_bytes": len(jpg_bytes),
    }


def grade_photo(input_path, output_path, **kwargs):
    data, meta = grade_photo_to_bytes(input_path, **kwargs)
    os.makedirs(os.path.dirname(os.path.abspath(output_path)), exist_ok=True)
    with open(output_path, "wb") as f:
        f.write(data)
    meta["input"] = os.path.abspath(input_path)
    meta["output"] = os.path.abspath(output_path)
    return meta


def run_recipe(recipe_path, out_dir):
    with open(recipe_path, encoding="utf-8") as f:
        recipe = json.load(f)
    items = recipe.get("items", recipe if isinstance(recipe, list) else [])
    defaults = recipe.get("defaults", {}) if isinstance(recipe, dict) else {}
    srgb = media_io.load_srgb_icc()
    results = []
    for i, item in enumerate(items, 1):
        src = item["input"]
        subfolder = item.get("folder", "")
        out_name = item.get("output_name") or f"{i:02d}_{os.path.splitext(os.path.basename(src))[0]}.jpg"
        dst = os.path.join(out_dir, subfolder, out_name) if subfolder else os.path.join(out_dir, out_name)
        meta = grade_photo(
            src, dst,
            look=item.get("look", defaults.get("look", "editorial")),
            platform=item.get("platform", defaults.get("platform", "ig-feed")),
            border=item.get("border", defaults.get("border", "auto")),
            crop_x=item.get("crop_x", defaults.get("crop_x", 0.5)),
            crop_y=item.get("crop_y", defaults.get("crop_y", 0.3)),
            custom_lut=item.get("lut", defaults.get("lut")),
            overrides=item.get("overrides", {}),
            srgb_icc=srgb,
        )
        meta["folder"] = subfolder
        meta["num"] = i
        meta["slug"] = os.path.splitext(out_name)[0]
        results.append(meta)
        print(f"  [{i:02d}/{len(items)}] {os.path.basename(src)} -> {dst} ({meta['look']}, {meta['width']}x{meta['height']}, {meta['size_bytes']/1e3:.0f} KB)", flush=True)

    meta_path = os.path.join(out_dir, "batch_meta.json")
    os.makedirs(out_dir, exist_ok=True)
    with open(meta_path, "w", encoding="utf-8") as f:
        json.dump(results, f, indent=2)
    print(f"Saved {meta_path}")


def main():
    ap = argparse.ArgumentParser(description="Grade photos for Instagram, Facebook, WhatsApp/Telegram HD, X, and Threads")
    ap.add_argument("--input", help="Input photo file or directory")
    ap.add_argument("--output", required=True, help="Output file (single mode) or directory (folder/recipe mode)")
    ap.add_argument("--recipe", help="JSON recipe file for multi-photo / carousel batch grading")
    ap.add_argument("--look", default="editorial", choices=sorted(LOOKS))
    ap.add_argument("--platform", default="ig-feed", choices=sorted(PLATFORMS))
    ap.add_argument("--border", default="auto", choices=["auto", "white", "none"])
    ap.add_argument("--lut", default=None, help="Path to custom .cube LUT file")
    ap.add_argument("--crop-x", type=float, default=0.5)
    ap.add_argument("--crop-y", type=float, default=0.3)
    ap.add_argument("--strength", type=float, default=None)
    ap.add_argument("--gamma", type=float, default=None)
    ap.add_argument("--brightness", type=float, default=None)
    ap.add_argument("--contrast", type=float, default=None)
    ap.add_argument("--saturation", type=float, default=None)
    ap.add_argument("--warmth", type=float, default=None)
    ap.add_argument("--shadow-lift", action="store_true", default=None)
    ap.add_argument("--highlight-rolloff", action="store_true", default=None)
    ap.add_argument("--grain", type=int, default=None)
    ap.add_argument("--vignette", type=float, default=None)
    args = ap.parse_args()

    if args.recipe:
        run_recipe(args.recipe, args.output)
        return

    if not args.input:
        ap.error("Provide either --input or --recipe")

    overrides = {
        "lut_strength": args.strength,
        "gamma": args.gamma,
        "brightness": args.brightness,
        "contrast": args.contrast,
        "saturation": args.saturation,
        "warmth": args.warmth,
        "shadow_lift": args.shadow_lift,
        "highlight_rolloff": args.highlight_rolloff,
        "grain": args.grain,
        "vignette": args.vignette,
    }
    srgb = media_io.load_srgb_icc()

    if os.path.isdir(args.input):
        os.makedirs(args.output, exist_ok=True)
        files = sorted(
            f for f in os.listdir(args.input)
            if not f.startswith(".") and os.path.splitext(f)[1].upper() in media_io.PHOTO_EXTS
        )
        results = []
        for i, fn in enumerate(files, 1):
            src = os.path.join(args.input, fn)
            dst = os.path.join(args.output, os.path.splitext(fn)[0] + ".jpg")
            meta = grade_photo(
                src, dst, look=args.look, platform=args.platform, border=args.border,
                crop_x=args.crop_x, crop_y=args.crop_y, custom_lut=args.lut,
                overrides=overrides, srgb_icc=srgb,
            )
            meta["num"] = i
            meta["slug"] = os.path.splitext(fn)[0]
            results.append(meta)
            print(f"OK {fn} -> {os.path.basename(dst)} ({meta['width']}x{meta['height']}, {meta['size_bytes']/1e3:.0f} KB)")
        with open(os.path.join(args.output, "batch_meta.json"), "w", encoding="utf-8") as f:
            json.dump(results, f, indent=2)
    else:
        meta = grade_photo(
            args.input, args.output, look=args.look, platform=args.platform, border=args.border,
            crop_x=args.crop_x, crop_y=args.crop_y, custom_lut=args.lut,
            overrides=overrides, srgb_icc=srgb,
        )
        print(f"OK {meta['output']} ({meta['platform']}, {meta['look']}, lut={meta['lut']}, {meta['width']}x{meta['height']}, q={meta['quality']}, {meta['size_bytes']/1e3:.0f} KB)")


if __name__ == "__main__":
    main()
