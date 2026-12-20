"""Universal media loader and metadata utilities for social-darkroom.

Supports JPG/PNG/WEBP/TIFF natively via Pillow, HEIC/HEIF via pillow-heif or macOS sips,
and camera RAW (.RW2, .RAF, .DNG, .ARW, .CR2, .CR3, .NEF, .ORF, .PEF, .SRW) via:
  1. darktable-cli (if installed)
  2. rawpy (if importable)
  3. macOS sips fallback
"""

import datetime
import json
import os
import platform
import shutil
import subprocess
import tempfile
from PIL import Image, ImageCms, ImageFont, ImageOps

STANDARD_EXTS = {".JPG", ".JPEG", ".PNG", ".WEBP", ".TIF", ".TIFF"}
HEIC_EXTS = {".HEIC", ".HEIF"}
RAW_EXTS = {".RW2", ".RAF", ".DNG", ".ARW", ".CR2", ".CR3", ".NEF", ".ORF", ".PEF", ".SRW"}
PHOTO_EXTS = STANDARD_EXTS | HEIC_EXTS | RAW_EXTS
VIDEO_EXTS = {".MP4", ".MOV", ".M4V"}

MACOS_SRGB_ICC = "/System/Library/ColorSync/Profiles/sRGB Profile.icc"
FFMPEG_BIN = shutil.which("ffmpeg") or ("/opt/homebrew/bin/ffmpeg" if os.path.exists("/opt/homebrew/bin/ffmpeg") else "ffmpeg")
FFPROBE_BIN = shutil.which("ffprobe") or ("/opt/homebrew/bin/ffprobe" if os.path.exists("/opt/homebrew/bin/ffprobe") else "ffprobe")
DARKTABLE_CLI = shutil.which("darktable-cli")
SIPS_BIN = shutil.which("sips") or ("/usr/bin/sips" if os.path.exists("/usr/bin/sips") else None)

_RAWPY_AVAILABLE = None
_HEIF_REGISTERED = False


def has_rawpy():
    global _RAWPY_AVAILABLE
    if _RAWPY_AVAILABLE is None:
        try:
            import rawpy  # noqa: F401
            _RAWPY_AVAILABLE = True
        except Exception:
            _RAWPY_AVAILABLE = False
    return _RAWPY_AVAILABLE


def _ensure_heif():
    global _HEIF_REGISTERED
    if _HEIF_REGISTERED:
        return True
    try:
        import pillow_heif
        pillow_heif.register_heif_opener()
        _HEIF_REGISTERED = True
        return True
    except Exception:
        return False


def detect_backends():
    return {
        "pillow": True,
        "ffmpeg": bool(shutil.which("ffmpeg") or os.path.exists(FFMPEG_BIN)),
        "ffprobe": bool(shutil.which("ffprobe") or os.path.exists(FFPROBE_BIN)),
        "darktable_cli": bool(DARKTABLE_CLI),
        "rawpy": has_rawpy(),
        "sips": bool(SIPS_BIN),
        "pillow_heif": _ensure_heif(),
        "is_macos": platform.system() == "Darwin",
    }


def _sips_to_png(src_path, dst_png):
    if not SIPS_BIN:
        raise RuntimeError("sips is unavailable on this platform.")
    res = subprocess.run(
        [SIPS_BIN, "-s", "format", "png", src_path, "--out", dst_png],
        capture_output=True,
        text=True,
    )
    if res.returncode != 0 or not os.path.exists(dst_png):
        raise RuntimeError(f"sips failed for {src_path}: {res.stderr.strip()}")


def load_image_rgb(path):
    """Load any supported photo as an upright RGB PIL.Image."""
    ext = os.path.splitext(path)[1].upper()
    if ext in STANDARD_EXTS:
        with Image.open(path) as raw:
            return ImageOps.exif_transpose(raw).convert("RGB").copy()

    if ext in HEIC_EXTS:
        if _ensure_heif():
            with Image.open(path) as raw:
                return ImageOps.exif_transpose(raw).convert("RGB").copy()
        if SIPS_BIN:
            with tempfile.TemporaryDirectory() as tmp:
                out_png = os.path.join(tmp, "heic.png")
                _sips_to_png(path, out_png)
                with Image.open(out_png) as raw:
                    return ImageOps.exif_transpose(raw).convert("RGB").copy()
        raise RuntimeError(
            f"Cannot decode HEIC file {path}. Install pillow-heif or run on macOS (sips)."
        )

    if ext in RAW_EXTS:
        # 1. Preferred: darktable-cli for high-quality 16-bit scene-referred demosaicing
        if DARKTABLE_CLI:
            with tempfile.TemporaryDirectory() as tmp:
                out_png = os.path.join(tmp, "raw.png")
                res = subprocess.run(
                    [DARKTABLE_CLI, path, out_png, "--core", "--conf", "plugins/imageio/format/png/bpp=16"],
                    capture_output=True,
                    text=True,
                )
                if res.returncode == 0 and os.path.exists(out_png):
                    with Image.open(out_png) as raw:
                        return ImageOps.exif_transpose(raw).convert("RGB").copy()
        # 2. rawpy (LibRaw)
        if has_rawpy():
            import rawpy
            with rawpy.imread(path) as raw:
                rgb = raw.postprocess(use_camera_wb=True, no_auto_bright=False, output_bps=8)
                return Image.fromarray(rgb, mode="RGB")
        # 3. macOS sips fallback
        if SIPS_BIN:
            with tempfile.TemporaryDirectory() as tmp:
                out_png = os.path.join(tmp, "raw.png")
                _sips_to_png(path, out_png)
                with Image.open(out_png) as raw:
                    return ImageOps.exif_transpose(raw).convert("RGB").copy()
        raise RuntimeError(
            f"Cannot decode RAW file {path}. Install darktable-cli, rawpy, or run on macOS (sips)."
        )

    raise ValueError(f"Unsupported image format: {ext} ({path})")


def read_photo_exif(path):
    """Return (capture_dt, model, orientation, size_tuple)."""
    fallback_dt = datetime.datetime.fromtimestamp(os.stat(path).st_mtime)
    ext = os.path.splitext(path)[1].upper()
    dto_str = ""
    model = ""
    orient = 1
    size = [0, 0]

    if ext in STANDARD_EXTS or (ext in HEIC_EXTS and _ensure_heif()):
        try:
            with Image.open(path) as im:
                size = list(im.size)
                exif = im.getexif()
                ex_ifd = exif.get_ifd(0x8769)
                dto_str = str(ex_ifd.get(36867) or exif.get(306) or "").strip()
                model = str(exif.get(272) or "").strip()
                orient = int(exif.get(274, 1) or 1)
        except Exception:
            pass
    elif SIPS_BIN:
        try:
            out = subprocess.check_output(
                [SIPS_BIN, "-g", "creation", "-g", "model", "-g", "pixelWidth", "-g", "pixelHeight", path],
                text=True,
                stderr=subprocess.DEVNULL,
            )
            info = {}
            for line in out.splitlines():
                if ":" in line:
                    k, v = line.split(":", 1)
                    info[k.strip()] = v.strip()
            if info.get("creation") and info["creation"] != "<nil>":
                dto_str = info["creation"]
            if info.get("model") and info["model"] != "<nil>":
                model = info["model"]
            if info.get("pixelWidth", "").isdigit() and info.get("pixelHeight", "").isdigit():
                size = [int(info["pixelWidth"]), int(info["pixelHeight"])]
        except Exception:
            pass

    cap_dt = fallback_dt
    if len(dto_str) >= 19:
        try:
            cap_dt = datetime.datetime.strptime(dto_str[:19], "%Y:%m:%d %H:%M:%S")
        except ValueError:
            pass
    return cap_dt, model, orient, size


def read_video_metadata(path):
    """Return (local_capture_dt, duration_sec) converting UTC creation_time to local timezone."""
    fallback_dt = datetime.datetime.fromtimestamp(os.stat(path).st_mtime).astimezone()
    duration = None
    cap_dt = fallback_dt
    try:
        out = subprocess.check_output(
            [
                FFPROBE_BIN,
                "-v", "quiet",
                "-show_entries", "format_tags=creation_time:format=duration",
                "-of", "json",
                path,
            ],
            text=True,
        )
        data = json.loads(out)
        fmt = data.get("format", {})
        if fmt.get("duration") is not None:
            duration = round(float(fmt["duration"]), 2)
        ct = fmt.get("tags", {}).get("creation_time")
        if ct:
            cap_dt = datetime.datetime.fromisoformat(ct.replace("Z", "+00:00")).astimezone()
    except Exception:
        pass
    return cap_dt, duration


def load_srgb_icc():
    """Load authentic sRGB ICC profile bytes (macOS ColorSync or Pillow ImageCms)."""
    if os.path.exists(MACOS_SRGB_ICC):
        with open(MACOS_SRGB_ICC, "rb") as f:
            return f.read()
    try:
        profile = ImageCms.createProfile("sRGB")
        return ImageCms.ImageCmsProfile(profile).tobytes()
    except Exception:
        return None


def get_font(size):
    candidates = [
        "/System/Library/Fonts/Menlo.ttc",
        "/System/Library/Fonts/Helvetica.ttc",
        "/Library/Fonts/Arial.ttf",
        "/usr/share/fonts/truetype/dejavu/DejaVuSansMono.ttf",
        "/usr/share/fonts/truetype/liberation/LiberationMono-Regular.ttf",
    ]
    for fp in candidates:
        if os.path.exists(fp):
            try:
                return ImageFont.truetype(fp, size)
            except Exception:
                pass
    return ImageFont.load_default()
