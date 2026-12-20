#!/usr/bin/env python3
"""Mode 1 Step 2: Organize ingested media into dual-view APFS structure:
  Photos/By_Time/
  Photos/By_Person_and_Group/{Individuals,Groups,Scenes_and_Event}/   (APFS clones or copy fallback)
  Photos/_Outtakes/
  Videos/<time_block>/   (when --copy-videos is set)
Plus manifest.csv, INDEX.md, and People_and_Groups_Key.jpg."""

import argparse
import collections
import csv
import datetime
import json
import math
import os
import re
import shutil
import subprocess
import sys
from PIL import Image, ImageDraw

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, SCRIPT_DIR)
import media_io

VALID_BUCKETS = {"Individuals", "Groups", "Scenes_and_Event"}


def sanitize(name):
    cleaned = re.sub(r"[^A-Za-z0-9_-]", "_", str(name)).strip("_")
    cleaned = re.sub(r"_+", "_", cleaned)
    if not cleaned:
        raise ValueError(f"Invalid name after sanitization: {name!r}")
    return cleaned


def fmt_bytes(b):
    return f"{b / 1e9:.2f} GB" if b >= 1e9 else f"{b / 1e6:.1f} MB"


def fmt_dur(sec):
    if sec is None:
        return ""
    s = int(round(sec))
    m, s = divmod(s, 60)
    return f"{m}:{s:02d}"


def try_clone_or_copy(src, dst):
    """Use APFS copy-on-write clone (cp -c -p) on macOS when supported, else shutil.copy2."""
    if sys.platform == "darwin":
        res = subprocess.run(["cp", "-c", "-p", src, dst], capture_output=True)
        if res.returncode == 0:
            return "apfs_clone"
    shutil.copy2(src, dst)
    return "copy"


def cluster_videos(videos, gap_minutes=20):
    if not videos:
        return []
    clusters = []
    cur = [videos[0]]
    for v in videos[1:]:
        ta = datetime.datetime.strptime(cur[-1]["capture_time"], "%Y-%m-%d %H:%M:%S")
        tb = datetime.datetime.strptime(v["capture_time"], "%Y-%m-%d %H:%M:%S")
        if (tb - ta).total_seconds() > gap_minutes * 60:
            clusters.append(cur)
            cur = [v]
        else:
            cur.append(v)
    clusters.append(cur)
    result = []
    for i, cl in enumerate(clusters, 1):
        t0 = cl[0]["capture_time"][11:16].replace(":", "")
        t1 = cl[-1]["capture_time"][11:16].replace(":", "")
        label = f"{i:02d}_{t0}" if t0 == t1 else f"{i:02d}_{t0}-{t1}"
        for v in cl:
            result.append((label, v))
    return result


def main():
    ap = argparse.ArgumentParser(description="Organize photos/videos from inventory.json + classification.json")
    ap.add_argument("--inventory", required=True, help="Path to inventory.json from ingest.py")
    ap.add_argument("--classification", required=True, help="Path to classification.json")
    ap.add_argument("--dest", required=True, help="Destination root directory")
    ap.add_argument("--copy-videos", action="store_true", help="Also copy and time-bucket videos")
    ap.add_argument("--keep-camera-id", action="store_true", help="Append original camera filename stem")
    ap.add_argument("--video-gap-minutes", type=int, default=20, help="Gap threshold for video time folders")
    args = ap.parse_args()

    with open(args.inventory, encoding="utf-8") as f:
        inv = json.load(f)
    with open(args.classification, encoding="utf-8") as f:
        cls_list = json.load(f)

    inv_photos = {p["orig_name"]: p for p in inv["photos"]}
    cls_photos = {c["orig_name"]: c for c in cls_list}
    videos = inv.get("videos", [])

    if set(inv_photos.keys()) != set(cls_photos.keys()):
        missing = sorted(set(inv_photos.keys()) - set(cls_photos.keys()))
        extra = sorted(set(cls_photos.keys()) - set(inv_photos.keys()))
        raise ValueError(f"classification.json mismatch! missing={missing[:5]} extra={extra[:5]}")

    dest_root = os.path.abspath(args.dest)
    if os.path.exists(dest_root) and os.listdir(dest_root):
        raise SystemExit(f"ERROR: destination {dest_root} exists and is not empty.")

    by_time_root = os.path.join(dest_root, "Photos", "By_Time")
    by_pg_root = os.path.join(dest_root, "Photos", "By_Person_and_Group")
    outtakes_root = os.path.join(dest_root, "Photos", "_Outtakes")
    for d in (by_time_root, by_pg_root, outtakes_root):
        os.makedirs(d, exist_ok=True)

    used_in_folder = collections.defaultdict(set)
    manifest_rows = []
    usable_count = 0
    outtake_count = 0
    clone_modes = collections.Counter()
    total_photo_bytes = 0
    outtake_bytes = 0
    pg_thumbs = collections.defaultdict(list)
    by_time_stats = collections.defaultdict(lambda: {"count": 0, "bytes": 0, "times": []})
    pg_stats = collections.defaultdict(lambda: {"count": 0, "bytes": 0, "times": []})

    for p in inv["photos"]:
        c = cls_photos[p["orig_name"]]
        is_out = bool(c.get("is_outtake", False))
        slug = sanitize(c.get("content_slug", "photo")).lower()
        stem = os.path.splitext(p["orig_name"])[0]
        ext = p["ext"] if p["ext"] in (".JPG", ".JPEG", ".PNG", ".HEIC") else p["ext"]
        base = f"{p['time_hms']}_{slug}_{stem}" if args.keep_camera_id else f"{p['time_hms']}_{slug}"

        if is_out:
            t_key = ("_Outtakes",)
            pg_key = None
        else:
            bucket = c.get("person_group_bucket", "")
            if bucket not in VALID_BUCKETS:
                raise ValueError(f"Invalid person_group_bucket {bucket!r} for {p['orig_name']}")
            tf = sanitize(c["time_folder"])
            pb = sanitize(bucket)
            pf = sanitize(c["person_group_folder"])
            t_key = ("By_Time", tf)
            pg_key = ("By_Person_and_Group", pb, pf)

        candidate = f"{base}{ext}"
        seq = 2
        while candidate in used_in_folder[t_key] or (pg_key and candidate in used_in_folder[pg_key]):
            candidate = f"{base}_{seq:02d}{ext}"
            seq += 1
        used_in_folder[t_key].add(candidate)
        if pg_key:
            used_in_folder[pg_key].add(candidate)

        total_photo_bytes += p["size_bytes"]
        if is_out:
            dst = os.path.join(outtakes_root, candidate)
            shutil.copy2(p["src_path"], dst)
            assert os.stat(dst).st_size == p["size_bytes"]
            outtake_count += 1
            outtake_bytes += p["size_bytes"]
            rel_t = os.path.join("Photos", "_Outtakes", candidate)
            rel_pg = ""
        else:
            t_dir = os.path.join(by_time_root, t_key[1])
            pg_dir = os.path.join(by_pg_root, pg_key[1], pg_key[2])
            os.makedirs(t_dir, exist_ok=True)
            os.makedirs(pg_dir, exist_ok=True)
            t_dst = os.path.join(t_dir, candidate)
            pg_dst = os.path.join(pg_dir, candidate)
            shutil.copy2(p["src_path"], t_dst)
            assert os.stat(t_dst).st_size == p["size_bytes"]
            mode = try_clone_or_copy(t_dst, pg_dst)
            clone_modes[mode] += 1
            assert os.stat(pg_dst).st_size == p["size_bytes"]
            usable_count += 1
            rel_t = os.path.join("Photos", "By_Time", t_key[1], candidate)
            rel_pg = os.path.join("Photos", "By_Person_and_Group", pg_key[1], pg_key[2], candidate)
            pg_thumbs[(pg_key[1], pg_key[2])].append(t_dst)

            bs = by_time_stats[t_key[1]]
            bs["count"] += 1
            bs["bytes"] += p["size_bytes"]
            bs["times"].append(p["capture_time"][11:])

            ps = pg_stats[(pg_key[1], pg_key[2])]
            ps["count"] += 1
            ps["bytes"] += p["size_bytes"]
            ps["times"].append(p["capture_time"][11:])

        manifest_rows.append(
            {
                "media_type": "photo",
                "orig_filename": p["orig_name"],
                "capture_time": p["capture_time"],
                "duration_sec": "",
                "is_outtake": "true" if is_out else "false",
                "new_filename": candidate,
                "by_time_path": rel_t,
                "by_person_group_path": rel_pg,
                "notes": c.get("notes", ""),
            }
        )

    vid_stats = collections.defaultdict(lambda: {"count": 0, "bytes": 0, "times": [], "dur": 0.0})
    total_vid_bytes = 0
    if args.copy_videos and videos:
        videos_root = os.path.join(dest_root, "Videos")
        os.makedirs(videos_root, exist_ok=True)
        vid_seq = collections.Counter()
        for vf, v in cluster_videos(videos, gap_minutes=args.video_gap_minutes):
            vid_seq[vf] += 1
            stem = os.path.splitext(v["orig_name"])[0]
            new_name = (
                f"{v['time_hms']}_video_{vid_seq[vf]:02d}_{stem}{v['ext']}"
                if args.keep_camera_id
                else f"{v['time_hms']}_video_{vid_seq[vf]:02d}{v['ext']}"
            )
            v_dir = os.path.join(videos_root, vf)
            os.makedirs(v_dir, exist_ok=True)
            dst = os.path.join(v_dir, new_name)
            shutil.copy2(v["src_path"], dst)
            cap_ts = datetime.datetime.strptime(v["capture_time"], "%Y-%m-%d %H:%M:%S").timestamp()
            os.utime(dst, (cap_ts, cap_ts))
            assert os.stat(dst).st_size == v["size_bytes"]
            total_vid_bytes += v["size_bytes"]
            vs = vid_stats[vf]
            vs["count"] += 1
            vs["bytes"] += v["size_bytes"]
            vs["times"].append(v["capture_time"][11:])
            vs["dur"] += v.get("duration_sec") or 0.0
            manifest_rows.append(
                {
                    "media_type": "video",
                    "orig_filename": v["orig_name"],
                    "capture_time": v["capture_time"],
                    "duration_sec": f"{v['duration_sec']:.2f}" if v.get("duration_sec") is not None else "",
                    "is_outtake": "false",
                    "new_filename": new_name,
                    "by_time_path": os.path.join("Videos", vf, new_name),
                    "by_person_group_path": "",
                    "notes": "local_time_from_ffprobe_or_mtime",
                }
            )

    # manifest.csv
    manifest_path = os.path.join(dest_root, "manifest.csv")
    fields = [
        "media_type", "orig_filename", "capture_time", "duration_sec",
        "is_outtake", "new_filename", "by_time_path", "by_person_group_path", "notes",
    ]
    with open(manifest_path, "w", newline="", encoding="utf-8") as f:
        w = csv.DictWriter(f, fieldnames=fields)
        w.writeheader()
        w.writerows(manifest_rows)

    # People_and_Groups_Key.jpg
    sections = [
        ("Individuals", "Individuals — Solo People & Speakers", (255, 220, 120)),
        ("Groups", "Groups — Couples & Small Groups", (130, 215, 255)),
        ("Scenes_and_Event", "Scenes & Event — Wide Shots, Venue & Details", (160, 235, 165)),
    ]
    cols, cell_w, cell_h, pad, hdr_h, sec_h = 5, 340, 285, 24, 72, 46
    sec_items = {
        b: [(fld, pg_thumbs[(b, fld)]) for (bb, fld) in sorted(pg_thumbs) if bb == b]
        for b, _, _ in sections
    }
    total_h = hdr_h + pad
    for b, _, _ in sections:
        if sec_items[b]:
            total_h += sec_h + math.ceil(len(sec_items[b]) / cols) * cell_h + pad
    canvas = Image.new("RGB", (cols * cell_w + pad * 2, max(200, total_h)), (20, 21, 26))
    draw = ImageDraw.Draw(canvas)
    f_t, f_s, f_sec, f_l, f_c = [media_io.get_font(sz) for sz in (24, 13, 17, 12, 11)]
    draw.text((pad, 16), f"Media Archive — {inv.get('target_date', '')} | People & Groups Key", fill=(245, 245, 250), font=f_t)
    draw.text((pad, 48), f"{usable_count} usable photos ({outtake_count} outtakes)  •  Rename Person_* and Group_* folders using this key", fill=(185, 190, 200), font=f_s)
    y = hdr_h
    for b, title, accent in sections:
        items = sec_items[b]
        if not items:
            continue
        draw.rectangle([pad, y + 8, pad + 6, y + 32], fill=accent)
        draw.text((pad + 16, y + 10), f"{title} ({len(items)} folders, {sum(len(x[1]) for x in items)} photos)", fill=accent, font=f_sec)
        y += sec_h
        for i, (fld, paths) in enumerate(items):
            r, c = divmod(i, cols)
            x0, y0 = pad + c * cell_w, y + r * cell_h
            draw.rectangle([x0 + 4, y0 + 4, x0 + cell_w - 4, y0 + cell_h - 4], fill=(32, 34, 42))
            im = media_io.load_image_rgb(paths[len(paths) // 2])
            im.thumbnail((cell_w - 20, cell_h - 62), Image.Resampling.LANCZOS)
            canvas.paste(im, (x0 + (cell_w - im.width) // 2, y0 + 10 + (cell_h - 62 - im.height) // 2))
            draw.rectangle([x0 + 6, y0 + cell_h - 48, x0 + cell_w - 6, y0 + cell_h - 6], fill=(12, 13, 17))
            draw.text((x0 + 12, y0 + cell_h - 44), fld[:40] if len(fld) <= 40 else fld[:38] + "..", fill=(242, 242, 248), font=f_l)
            draw.text((x0 + 12, y0 + cell_h - 24), f"{len(paths)} photo{'s' if len(paths) != 1 else ''}", fill=accent, font=f_c)
        y += math.ceil(len(items) / cols) * cell_h + pad
    key_path = os.path.join(dest_root, "People_and_Groups_Key.jpg")
    canvas.save(key_path, "JPEG", quality=90)

    # INDEX.md
    lines = [
        f"# Media Archive — {inv.get('target_date', '')}",
        "",
        f"- **Photos**: {usable_count} usable + {outtake_count} outtakes ({fmt_bytes(total_photo_bytes)})",
        f"- **Mirror mode**: {dict(clone_modes)} (`apfs_clone` uses 0 extra disk space on macOS APFS)",
        f"- **Videos**: {sum(v['count'] for v in vid_stats.values())} clips ({fmt_bytes(total_vid_bytes)})" if vid_stats else "- **Videos**: not copied",
        "- **Key sheet**: `People_and_Groups_Key.jpg`",
        "- **Lookup table**: `manifest.csv`",
        "",
        "## Photos — By Time (`Photos/By_Time/`)",
        "| Folder | Time Range | Photos | Size |",
        "| :--- | :--- | ---: | ---: |",
    ]
    for tf, st in sorted(by_time_stats.items()):
        ts = sorted(st["times"])
        tr = ts[0][:5] if ts[0][:5] == ts[-1][:5] else f"{ts[0][:5]}–{ts[-1][:5]}"
        lines.append(f"| `{tf}` | {tr} | {st['count']} | {fmt_bytes(st['bytes'])} |")
    lines.append(f"| `_Outtakes` | *(unusable frames)* | {outtake_count} | {fmt_bytes(outtake_bytes)} |")

    for b, title, _ in sections:
        if not sec_items[b]:
            continue
        lines += ["", f"## {title} (`Photos/By_Person_and_Group/{b}/`)", "| Folder | Time Range | Photos | Size |", "| :--- | :--- | ---: | ---: |"]
        for (bb, fld), st in sorted(pg_stats.items()):
            if bb != b:
                continue
            ts = sorted(st["times"])
            tr = ts[0][:5] if ts[0][:5] == ts[-1][:5] else f"{ts[0][:5]}–{ts[-1][:5]}"
            lines.append(f"| `{fld}` | {tr} | {st['count']} | {fmt_bytes(st['bytes'])} |")

    if vid_stats:
        lines += ["", "## Videos — By Time (`Videos/`)", "| Folder | Time Range | Clips | Duration | Size |", "| :--- | :--- | ---: | ---: | ---: |"]
        for vf, st in sorted(vid_stats.items()):
            ts = sorted(st["times"])
            tr = ts[0][:5] if ts[0][:5] == ts[-1][:5] else f"{ts[0][:5]}–{ts[-1][:5]}"
            lines.append(f"| `{vf}` | {tr} | {st['count']} | {fmt_dur(st['dur'])} | {fmt_bytes(st['bytes'])} |")

    with open(os.path.join(dest_root, "INDEX.md"), "w", encoding="utf-8") as f:
        f.write("\n".join(lines) + "\n")

    print(f"Organized {usable_count} usable + {outtake_count} outtakes into {dest_root}")
    print(f"Mirror mode: {dict(clone_modes)} | Key: {key_path}")


if __name__ == "__main__":
    main()
