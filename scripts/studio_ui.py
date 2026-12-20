#!/usr/bin/env python3
"""Lightweight local web darkroom UI for social-darkroom (Python stdlib only).

Usage:
  python3 scripts/studio_ui.py --folder /path/to/photos [--export-dir /path/to/out] [--port 8765]
"""

import argparse
import io
import json
import os
import sys
import threading
import urllib.parse
import webbrowser
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from PIL import Image

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
REPO_ROOT = os.path.normpath(os.path.join(SCRIPT_DIR, ".."))
UI_HTML_PATH = os.path.join(REPO_ROOT, "ui", "index.html")
sys.path.insert(0, SCRIPT_DIR)
import grade
import media_io


class DarkroomState:
    def __init__(self, folder, export_dir):
        self.folder = os.path.abspath(folder)
        self.export_dir = os.path.abspath(export_dir)
        os.makedirs(self.export_dir, exist_ok=True)
        self.srgb_icc = media_io.load_srgb_icc()
        self.photos = {}
        self.photo_list = []
        self.thumb_cache = {}
        self.orig_cache = {}
        self.cache_lock = threading.Lock()
        self.recipe_path = os.path.join(self.export_dir, "recipe.json")
        self.exported_files = set()
        self._scan()

    def _scan(self):
        for fn in sorted(os.listdir(self.folder)):
            if fn.startswith("."):
                continue
            full = os.path.join(self.folder, fn)
            if not os.path.isfile(full):
                continue
            ext = os.path.splitext(fn)[1].upper()
            if ext not in media_io.PHOTO_EXTS:
                continue
            self.photos[fn] = full
            self.photo_list.append({"name": fn, "ext": ext})

    def get_source_image(self, filename):
        path = self.photos[filename]
        with self.cache_lock:
            im = self.orig_cache.get(filename)
        if im is not None:
            return im
        im = media_io.load_image_rgb(path)
        # Cap in-memory base copy to 2400px long edge for fast interactive previews;
        # full exports still read from disk.
        preview_base = im.copy()
        preview_base.thumbnail((1600, 1600), Image.Resampling.LANCZOS)
        with self.cache_lock:
            if len(self.orig_cache) > 12:
                self.orig_cache.clear()
            self.orig_cache[filename] = preview_base
        return preview_base

    def get_thumb_bytes(self, filename):
        with self.cache_lock:
            cached = self.thumb_cache.get(filename)
        if cached:
            return cached
        im = media_io.load_image_rgb(self.photos[filename])
        im.thumbnail((220, 220), Image.Resampling.BILINEAR)
        buf = io.BytesIO()
        im.save(buf, "JPEG", quality=78)
        data = buf.getvalue()
        with self.cache_lock:
            self.thumb_cache[filename] = data
        return data

    def load_recipe_items(self):
        if os.path.exists(self.recipe_path):
            try:
                with open(self.recipe_path, encoding="utf-8") as f:
                    data = json.load(f)
                return data.get("items", []) if isinstance(data, dict) else []
            except Exception:
                pass
        return []

    def save_recipe(self, items):
        payload = {"defaults": {"platform": "ig-feed"}, "items": items}
        with open(self.recipe_path, "w", encoding="utf-8") as f:
            json.dump(payload, f, indent=2)
        return self.recipe_path


def make_handler(state):
    class Handler(BaseHTTPRequestHandler):
        def log_message(self, format, *args):
            pass  # keep terminal clean

        def _send_json(self, obj, status=200):
            body = json.dumps(obj).encode("utf-8")
            self.send_response(status)
            self.send_header("Content-Type", "application/json; charset=utf-8")
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)

        def _send_bytes(self, data, content_type, status=200):
            self.send_response(status)
            self.send_header("Content-Type", content_type)
            self.send_header("Content-Length", str(len(data)))
            self.send_header("Cache-Control", "no-store")
            self.end_headers()
            self.wfile.write(data)

        def _read_json(self):
            length = int(self.headers.get("Content-Length", "0"))
            raw = self.rfile.read(length) if length > 0 else b"{}"
            return json.loads(raw.decode("utf-8"))

        def do_GET(self):
            parsed = urllib.parse.urlparse(self.path)
            qs = urllib.parse.parse_qs(parsed.query)

            if parsed.path == "/":
                with open(UI_HTML_PATH, "rb") as f:
                    return self._send_bytes(f.read(), "text/html; charset=utf-8")

            if parsed.path == "/api/config":
                return self._send_json(
                    {
                        "folder": state.folder,
                        "export_dir": state.export_dir,
                        "photos": state.photo_list,
                        "exported": sorted(state.exported_files),
                        "looks": {k: {**v} for k, v in grade.LOOKS.items()},
                        "platforms": {k: {"label": v["label"], "mode": v["mode"], "w": v.get("w"), "h": v.get("h")} for k, v in grade.PLATFORMS.items()},
                        "backends": media_io.detect_backends(),
                    }
                )

            if parsed.path == "/api/thumb":
                fn = qs.get("file", [""])[0]
                if fn not in state.photos:
                    return self._send_json({"error": "Invalid file"}, 404)
                try:
                    return self._send_bytes(state.get_thumb_bytes(fn), "image/jpeg")
                except Exception as e:
                    return self._send_json({"error": str(e)}, 500)

            if parsed.path == "/api/original":
                fn = qs.get("file", [""])[0]
                if fn not in state.photos:
                    return self._send_json({"error": "Invalid file"}, 404)
                platform = qs.get("platform", ["ig-feed"])[0]
                if platform not in grade.PLATFORMS:
                    platform = "ig-feed"
                border = qs.get("border", ["auto"])[0]
                if border not in ("auto", "white", "none"):
                    border = "auto"
                crop_y = float(qs.get("crop_y", [0.3])[0])
                crop_x = float(qs.get("crop_x", [0.5])[0])
                try:
                    im = state.get_source_image(fn)
                    layout = grade.compute_layout(im, platform, border_mode=border, crop_x=crop_x, crop_y=crop_y, preview_max=900)
                    inner = layout["work"].resize((layout["inner_w"], layout["inner_h"]), Image.Resampling.LANCZOS)
                    if layout["use_border"]:
                        out = Image.new("RGB", (layout["out_w"], layout["out_h"]), (255, 255, 255))
                        out.paste(inner, ((layout["out_w"] - layout["inner_w"]) // 2, (layout["out_h"] - layout["inner_h"]) // 2))
                    else:
                        out = inner
                    buf = io.BytesIO()
                    out.save(buf, "JPEG", quality=84)
                    return self._send_bytes(buf.getvalue(), "image/jpeg")
                except Exception as e:
                    return self._send_json({"error": str(e)}, 500)

            return self._send_json({"error": "Not found"}, 404)

        def do_POST(self):
            parsed = urllib.parse.urlparse(self.path)
            try:
                body = self._read_json()
            except Exception:
                return self._send_json({"error": "Invalid JSON"}, 400)

            if parsed.path == "/api/preview":
                fn = body.get("file", "")
                if fn not in state.photos:
                    return self._send_json({"error": "Invalid file"}, 404)
                try:
                    overrides = {
                        "lut_strength": float(body["lut_strength"]) if body.get("lut_strength") is not None else None,
                        "gamma": float(body["gamma"]) if body.get("gamma") is not None else None,
                        "brightness": float(body["brightness"]) if body.get("brightness") is not None else None,
                        "contrast": float(body["contrast"]) if body.get("contrast") is not None else None,
                        "saturation": float(body["saturation"]) if body.get("saturation") is not None else None,
                        "warmth": float(body["warmth"]) if body.get("warmth") is not None else None,
                        "shadow_lift": bool(body["shadow_lift"]) if body.get("shadow_lift") is not None else None,
                        "highlight_rolloff": bool(body["highlight_rolloff"]) if body.get("highlight_rolloff") is not None else None,
                        "grain": int(body["grain"]) if body.get("grain") is not None else None,
                        "vignette": float(body["vignette"]) if body.get("vignette") is not None else None,
                    }
                    src_im = state.get_source_image(fn)
                    data, _ = grade.grade_photo_to_bytes(
                        state.photos[fn],
                        look=body.get("look", "editorial"),
                        platform=body.get("platform", "ig-feed"),
                        border=body.get("border", "auto"),
                        crop_x=float(body.get("crop_x", 0.5)),
                        crop_y=float(body.get("crop_y", 0.3)),
                        overrides=overrides,
                        srgb_icc=state.srgb_icc,
                        preview_max=900,
                        source_image=src_im,
                    )
                    return self._send_bytes(data, "image/jpeg")
                except Exception as e:
                    return self._send_json({"error": str(e)}, 500)

            if parsed.path == "/api/export":
                fn = body.get("file", "")
                if fn not in state.photos:
                    return self._send_json({"error": "Invalid file"}, 404)
                try:
                    platform = body.get("platform", "ig-feed")
                    look = body.get("look", "editorial")
                    border = body.get("border", "auto")
                    crop_x = float(body.get("crop_x", 0.5))
                    crop_y = float(body.get("crop_y", 0.3))
                    overrides = {
                        "lut_strength": float(body["lut_strength"]) if body.get("lut_strength") is not None else None,
                        "gamma": float(body["gamma"]) if body.get("gamma") is not None else None,
                        "brightness": float(body["brightness"]) if body.get("brightness") is not None else None,
                        "contrast": float(body["contrast"]) if body.get("contrast") is not None else None,
                        "saturation": float(body["saturation"]) if body.get("saturation") is not None else None,
                        "warmth": float(body["warmth"]) if body.get("warmth") is not None else None,
                        "shadow_lift": bool(body["shadow_lift"]) if body.get("shadow_lift") is not None else None,
                        "highlight_rolloff": bool(body["highlight_rolloff"]) if body.get("highlight_rolloff") is not None else None,
                        "grain": int(body["grain"]) if body.get("grain") is not None else None,
                        "vignette": float(body["vignette"]) if body.get("vignette") is not None else None,
                    }
                    stem = os.path.splitext(fn)[0]
                    out_name = f"{stem}_{platform}_{look}.jpg"
                    out_path = os.path.join(state.export_dir, out_name)
                    meta = grade.grade_photo(
                        state.photos[fn], out_path,
                        look=look, platform=platform, border=border,
                        crop_x=crop_x, crop_y=crop_y, overrides=overrides,
                        srgb_icc=state.srgb_icc,
                    )
                    state.exported_files.add(fn)
                    # Update recipe.json
                    items = [x for x in state.load_recipe_items() if not (x.get("input") == state.photos[fn] and x.get("platform") == platform)]
                    items.append({
                        "input": state.photos[fn],
                        "output_name": out_name,
                        "platform": platform,
                        "look": look,
                        "border": border,
                        "crop_x": crop_x,
                        "crop_y": crop_y,
                        "overrides": overrides,
                    })
                    state.save_recipe(items)
                    return self._send_json({"ok": True, "file": out_name, "path": out_path, "meta": meta})
                except Exception as e:
                    return self._send_json({"error": str(e)}, 500)

            if parsed.path == "/api/save-recipe":
                items = body.get("items", [])
                formatted = []
                for it in items:
                    fn = it.get("file", "")
                    if fn in state.photos:
                        formatted.append({
                            "input": state.photos[fn],
                            "platform": it.get("platform", "ig-feed"),
                            "look": it.get("look", "editorial"),
                            "border": it.get("border", "auto"),
                            "crop_x": float(it.get("crop_x", 0.5)),
                            "crop_y": float(it.get("crop_y", 0.3)),
                            "overrides": it.get("overrides", {}),
                        })
                rp = state.save_recipe(formatted)
                return self._send_json({"ok": True, "path": rp, "count": len(formatted)})

            return self._send_json({"error": "Not found"}, 404)

    return Handler


def main():
    ap = argparse.ArgumentParser(description="Launch local social-darkroom web UI")
    ap.add_argument("--folder", required=True, help="Folder of photos to inspect and grade")
    ap.add_argument("--export-dir", default=None, help="Export directory (default: <folder>/social_exports)")
    ap.add_argument("--port", type=int, default=8765, help="Local port (default: 8765)")
    ap.add_argument("--no-open", action="store_true", help="Do not auto-open browser")
    args = ap.parse_args()

    export_dir = args.export_dir or os.path.join(os.path.abspath(args.folder), "social_exports")
    state = DarkroomState(args.folder, export_dir)
    if not state.photo_list:
        raise SystemExit(f"No supported photos found in {args.folder}")

    server = ThreadingHTTPServer(("127.0.0.1", args.port), make_handler(state))
    url = f"http://127.0.0.1:{args.port}/"
    print(f"social-darkroom UI running at {url}")
    print(f"  Source: {state.folder} ({len(state.photo_list)} photos)")
    print(f"  Export: {state.export_dir}")
    print("  Press Ctrl+C to stop.")
    if not args.no_open:
        threading.Timer(0.6, lambda: webbrowser.open(url)).start()
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        print("\nStopped.")
    finally:
        server.server_close()


if __name__ == "__main__":
    main()
