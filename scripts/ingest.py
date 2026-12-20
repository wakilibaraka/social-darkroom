#!/usr/bin/env python3
"""Mode 1 Step 1: Scan a camera SD card or photo folder, write inventory.json,
and render upright 5x4 labeled contact sheets for visual classification."""

import argparse
import datetime
import json
import math
import os
import sys
from PIL import Image, ImageDraw, ImageFilter, ImageStat

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, SCRIPT_DIR)
import media_io


def sharpness_score(im_upright):
    small = im_upright.copy()
    small.thumbnail((400, 400), Image.Resampling.BILINEAR)
    edges = small.convert("L").filter(ImageFilter.FIND_EDGES)
    return round(ImageStat.Stat(edges).stddev[0], 2)


def main():
    ap = argparse.ArgumentParser(description="Build media inventory and 5x4 contact sheets")
    ap.add_argument("--source", required=True, help="SD card DCIM directory or photo folder")
    ap.add_argument("--out", required=True, help="Working output directory for inventory.json and sheets/")
    ap.add_argument("--date", default=None, help="Filter to YYYY-MM-DD (capture date)")
    ap.add_argument("--today", action="store_true", help="Filter to today's local date")
    ap.add_argument("--camera", default=None, help="Filter EXIF camera model substring (case-insensitive)")
    ap.add_argument("--include-videos", action="store_true", help="Include video files in inventory.json")
    ap.add_argument("--gap-minutes", type=int, default=15, help="Gap threshold for natural time clusters")
    args = ap.parse_args()

    target_date = args.date
    if args.today:
        target_date = datetime.date.today().strftime("%Y-%m-%d")

    source = os.path.abspath(args.source)
    out_dir = os.path.abspath(args.out)
    sheets_dir = os.path.join(out_dir, "sheets")
    os.makedirs(sheets_dir, exist_ok=True)

    photos = []
    videos = []
    cam_filter = args.camera.lower() if args.camera else None

    for dp, _, fns in os.walk(source):
        for fn in sorted(fns):
            if fn.startswith("."):
                continue
            p = os.path.join(dp, fn)
            if not os.path.isfile(p):
                continue
            ext = os.path.splitext(fn)[1].upper()
            st = os.stat(p)
            if ext in media_io.PHOTO_EXTS:
                cap_dt, model, orient, size = media_io.read_photo_exif(p)
                if target_date and cap_dt.strftime("%Y-%m-%d") != target_date:
                    continue
                if cam_filter and cam_filter not in model.lower():
                    continue
                photos.append(
                    {
                        "orig_name": fn,
                        "src_path": p,
                        "ext": ext,
                        "size_bytes": st.st_size,
                        "capture_time": cap_dt.strftime("%Y-%m-%d %H:%M:%S"),
                        "time_hms": cap_dt.strftime("%H%M%S"),
                        "model": model,
                        "orientation": orient,
                        "dimensions": size,
                    }
                )
            elif args.include_videos and ext in media_io.VIDEO_EXTS:
                cap_dt, duration = media_io.read_video_metadata(p)
                if target_date and cap_dt.strftime("%Y-%m-%d") != target_date:
                    continue
                videos.append(
                    {
                        "orig_name": fn,
                        "src_path": p,
                        "ext": ext,
                        "size_bytes": st.st_size,
                        "capture_time": cap_dt.strftime("%Y-%m-%d %H:%M:%S"),
                        "time_hms": cap_dt.strftime("%H%M%S"),
                        "duration_sec": duration,
                    }
                )

    photos.sort(key=lambda x: (x["capture_time"], x["orig_name"]))
    videos.sort(key=lambda x: (x["capture_time"], x["orig_name"]))
    for idx, ph in enumerate(photos, 1):
        ph["index"] = idx
    for idx, vd in enumerate(videos, 1):
        vd["index"] = idx

    print(f"Found {len(photos)} photos and {len(videos)} videos in {source}")
    if not photos and not videos:
        print("No matching files found.", file=sys.stderr)
        sys.exit(1)

    cols, rows = 5, 4
    per_sheet = cols * rows
    cell_w, cell_h = 320, 260
    img_w, img_h = 312, 216
    cap_h = 36
    font = media_io.get_font(12)

    num_sheets = math.ceil(len(photos) / per_sheet)
    sharpness_list = []

    for s_idx in range(num_sheets):
        batch = photos[s_idx * per_sheet : (s_idx + 1) * per_sheet]
        sheet = Image.new("RGB", (cols * cell_w, rows * cell_h), (24, 24, 28))
        draw = ImageDraw.Draw(sheet)
        for i, ph in enumerate(batch):
            r, c = divmod(i, cols)
            x0, y0 = c * cell_w, r * cell_h
            im = media_io.load_image_rgb(ph["src_path"])
            score = sharpness_score(im)
            ph["sharpness"] = score
            sharpness_list.append((score, ph["index"], ph["orig_name"], ph["capture_time"]))
            im.thumbnail((img_w, img_h), Image.Resampling.BILINEAR)
            px = x0 + (cell_w - im.width) // 2
            py = y0 + 4 + (img_h - im.height) // 2
            sheet.paste(im, (px, py))

            draw.rectangle([x0 + 2, y0 + cell_h - cap_h, x0 + cell_w - 2, y0 + cell_h - 2], fill=(12, 12, 15))
            label = f"#{ph['index']:03d} {ph['orig_name'][:14]} {ph['capture_time'][11:]} s={score:.0f}"
            draw.text((x0 + 6, y0 + cell_h - cap_h + 10), label, fill=(235, 235, 240), font=font)

        out_path = os.path.join(sheets_dir, f"sheet_{s_idx + 1:02d}.jpg")
        sheet.save(out_path, "JPEG", quality=85)
        print(f"Saved {out_path} ({len(batch)} photos)")

    inv_path = os.path.join(out_dir, "inventory.json")
    with open(inv_path, "w", encoding="utf-8") as f:
        json.dump(
            {
                "source": source,
                "target_date": target_date or "all",
                "camera_filter": args.camera or "",
                "photos": photos,
                "videos": videos,
            },
            f,
            indent=2,
        )
    print(f"Saved {inv_path}")

    if photos:
        print(f"\nNatural time clusters (>{args.gap_minutes} min gap):")
        cur = [photos[0]]
        clusters = []
        for ph in photos[1:]:
            ta = datetime.datetime.strptime(cur[-1]["capture_time"], "%Y-%m-%d %H:%M:%S")
            tb = datetime.datetime.strptime(ph["capture_time"], "%Y-%m-%d %H:%M:%S")
            if (tb - ta).total_seconds() > args.gap_minutes * 60:
                clusters.append(cur)
                cur = [ph]
            else:
                cur.append(ph)
        clusters.append(cur)
        for i, cl in enumerate(clusters, 1):
            print(
                f"  Cluster {i:02d}: {cl[0]['capture_time'][11:]}–{cl[-1]['capture_time'][11:]} "
                f"({len(cl)} photos, #{cl[0]['index']:03d}..#{cl[-1]['index']:03d})"
            )

        print("\nLowest 15 sharpness scores (review visually before marking as outtakes):")
        for sc, idx, fn, ct in sorted(sharpness_list)[:15]:
            print(f"  #{idx:03d} {fn} {ct[11:]} s={sc:.2f}")

    if videos:
        print(f"\nVideos ({len(videos)}, local time):")
        for v in videos:
            print(f"  #{v['index']:02d} {v['capture_time'][11:]} {v['orig_name']:14s} {v['duration_sec']}s {v['size_bytes']/1e6:7.1f} MB")


if __name__ == "__main__":
    main()
