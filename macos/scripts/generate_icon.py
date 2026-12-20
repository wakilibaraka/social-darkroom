#!/usr/bin/env python3
"""Generate the Social Darkroom macOS AppIcon (.iconset) and standalone PNG mark.

Renders at 2048x2048 (2x supersampled) using only the Python standard library
and Pillow, then downscales with Lanczos for razor-sharp edges at every size
from 16x16 to 1024x1024.
"""
from __future__ import annotations

import argparse
import math
import os
import sys
from pathlib import Path
from typing import Tuple

from PIL import Image, ImageChops, ImageDraw, ImageFilter

ICONSET_SIZES = [
    (16, "icon_16x16.png"),
    (32, "icon_16x16@2x.png"),
    (32, "icon_32x32.png"),
    (64, "icon_32x32@2x.png"),
    (128, "icon_128x128.png"),
    (256, "icon_128x128@2x.png"),
    (256, "icon_256x256.png"),
    (512, "icon_256x256@2x.png"),
    (512, "icon_512x512.png"),
    (1024, "icon_512x512@2x.png"),
]


def superellipse_mask(size: int, inset: float, exponent: float = 5.0) -> Image.Image:
    """Create an anti-aliased macOS Big Sur / Sequoia squircle mask."""
    half = size / 2.0
    r = half - inset
    # Build polygon points along |x|^n + |y|^n = r^n for crisp speed + smoothness
    steps = 360
    pts = []
    for i in range(steps):
        theta = (2.0 * math.pi * i) / steps
        ct = math.cos(theta)
        st = math.sin(theta)
        x = half + math.copysign(abs(ct) ** (2.0 / exponent), ct) * r
        y = half + math.copysign(abs(st) ** (2.0 / exponent), st) * r
        pts.append((x, y))
    mask = Image.new("L", (size, size), 0)
    ImageDraw.Draw(mask).polygon(pts, fill=255)
    return mask


def radial_gradient(
    size: int,
    center: Tuple[float, float],
    radius: float,
    inner_rgba: Tuple[int, int, int, int],
    outer_rgba: Tuple[int, int, int, int],
) -> Image.Image:
    """Generate a smooth radial gradient RGBA image."""
    # Render at quarter resolution and bicubic-upscale for speed + silky banding-free falloff
    q = max(64, size // 4)
    scale = q / size
    cx, cy = center[0] * scale, center[1] * scale
    rad = max(1.0, radius * scale)
    img = Image.new("RGBA", (q, q))
    px = img.load()
    ir, ig, ib, ia = inner_rgba
    or_, og, ob, oa = outer_rgba
    for y in range(q):
        dy = y - cy
        for x in range(q):
            dx = x - cx
            t = min(1.0, math.hypot(dx, dy) / rad)
            t = t * t * (3.0 - 2.0 * t)  # smoothstep
            px[x, y] = (
                int(ir + (or_ - ir) * t),
                int(ig + (og - ig) * t),
                int(ib + (ob - ib) * t),
                int(ia + (oa - ia) * t),
            )
    return img.resize((size, size), Image.Resampling.BICUBIC)


def linear_gradient(
    size: int,
    start_rgb: Tuple[int, int, int],
    end_rgb: Tuple[int, int, int],
    angle_deg: float = 135.0,
) -> Image.Image:
    """Generate a diagonal linear gradient RGB->RGBA image."""
    q = max(64, size // 4)
    rad = math.radians(angle_deg)
    dx, dy = math.cos(rad), math.sin(rad)
    img = Image.new("RGBA", (q, q))
    px = img.load()
    sr, sg, sb = start_rgb
    er, eg, eb = end_rgb
    denom = abs(dx) + abs(dy)
    for y in range(q):
        ny = (y / (q - 1)) - 0.5
        for x in range(q):
            nx = (x / (q - 1)) - 0.5
            t = 0.5 + (nx * dx + ny * dy) / denom
            t = max(0.0, min(1.0, t))
            px[x, y] = (
                int(sr + (er - sr) * t),
                int(sg + (eg - sg) * t),
                int(sb + (eb - sb) * t),
                255,
            )
    return img.resize((size, size), Image.Resampling.BICUBIC)


def draw_aperture_blades(canvas: Image.Image, cx: float, cy: float, outer_r: float, inner_r: float) -> None:
    """Draw 6 interlocking machined-metal camera aperture blades with bevel highlights."""
    size = canvas.width
    blade_layer = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    draw = ImageDraw.Draw(blade_layer)

    num_blades = 6
    base_colors = [
        (46, 53, 68, 255),
        (38, 44, 57, 255),
        (42, 49, 63, 255),
        (35, 41, 53, 255),
        (44, 51, 65, 255),
        (37, 43, 55, 255),
    ]

    for i in range(num_blades):
        a0 = math.radians(i * 60.0 - 18.0)
        a1 = math.radians(i * 60.0 + 52.0)
        a_inner0 = math.radians(i * 60.0 + 4.0)
        a_inner1 = math.radians(i * 60.0 + 64.0)

        # Curved sweeping blade polygon
        pts = []
        # Outer arc
        for s in range(13):
            a = a0 + (a1 - a0) * (s / 12.0)
            pts.append((cx + outer_r * math.cos(a), cy + outer_r * math.sin(a)))
        # Inner trailing edge back to opening
        pts.append((cx + (inner_r * 1.12) * math.cos(a_inner1), cy + (inner_r * 1.12) * math.sin(a_inner1)))
        pts.append((cx + inner_r * math.cos(a_inner0), cy + inner_r * math.sin(a_inner0)))

        draw.polygon(pts, fill=base_colors[i])

        # Subtle blade seam bevel line (warm-silver edge catching safelight)
        edge_start = (cx + inner_r * math.cos(a_inner0), cy + inner_r * math.sin(a_inner0))
        edge_end = (cx + outer_r * math.cos(a0), cy + outer_r * math.sin(a0))
        draw.line([edge_start, edge_end], fill=(108, 118, 138, 195), width=max(2, int(size * 0.0026)))

        # Faint inner shadow edge along overlapping blade
        trail_start = (cx + inner_r * math.cos(a_inner0), cy + inner_r * math.sin(a_inner0))
        trail_end = (cx + (inner_r * 1.12) * math.cos(a_inner1), cy + (inner_r * 1.12) * math.sin(a_inner1))
        draw.line([trail_start, trail_end], fill=(242, 184, 75, 110), width=max(2, int(size * 0.0022)))

    # Clip blades strictly inside outer_r circle
    circle_mask = Image.new("L", (size, size), 0)
    ImageDraw.Draw(circle_mask).ellipse(
        [cx - outer_r, cy - outer_r, cx + outer_r, cy + outer_r], fill=255
    )
    existing_alpha = blade_layer.split()[3]
    blade_layer.putalpha(ImageChops.multiply(existing_alpha, circle_mask))
    canvas.alpha_composite(blade_layer)


def draw_rgb_lut_prism(canvas: Image.Image, cx: float, cy: float, iris_r: float) -> None:
    """Draw the luminous RGB 3D-LUT prism core inside the aperture opening."""
    size = canvas.width
    prism = Image.new("RGBA", (size, size), (0, 0, 0, 0))

    # Deep darkroom glass backing
    glass_d = ImageDraw.Draw(prism)
    glass_d.ellipse(
        [cx - iris_r, cy - iris_r, cx + iris_r, cy + iris_r],
        fill=(14, 16, 22, 255),
    )

    # Three luminous additive-feeling RGB LUT lobes arranged in a tight triad
    lobe_offset = iris_r * 0.34
    lobe_r = iris_r * 0.62
    lobes = [
        (cx, cy - lobe_offset * 0.96, (255, 107, 94, 215)),   # Coral Red (warm film)
        (cx - lobe_offset * 0.90, cy + lobe_offset * 0.56, (82, 219, 146, 200)),  # Emerald Green
        (cx + lobe_offset * 0.90, cy + lobe_offset * 0.56, (88, 166, 255, 210)),  # Cobalt Blue
    ]

    glow = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    for lx, ly, col in lobes:
        g = radial_gradient(size, (lx, ly), lobe_r, col, (col[0], col[1], col[2], 0))
        glow = Image.alpha_composite(glow, g)

    # Screen-blend slightly brighter core inside the iris
    prism_rgb = Image.alpha_composite(prism, glow)

    # Clip strictly to hexagonal-softened iris circle
    iris_mask = Image.new("L", (size, size), 0)
    ImageDraw.Draw(iris_mask).ellipse(
        [cx - iris_r, cy - iris_r, cx + iris_r, cy + iris_r], fill=255
    )
    prism_rgb.putalpha(iris_mask)

    # Soft specular glass arc highlight on upper-left lens element
    spec = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    sd = ImageDraw.Draw(spec)
    sd.ellipse(
        [cx - iris_r * 0.72, cy - iris_r * 0.80, cx + iris_r * 0.18, cy - iris_r * 0.08],
        fill=(255, 255, 255, 42),
    )
    spec = spec.filter(ImageFilter.GaussianBlur(radius=size * 0.015))
    spec.putalpha(ImageChops.multiply(spec.split()[3], iris_mask))
    prism_rgb.alpha_composite(spec)

    # Darkroom gold pinhole ring at dead center
    pin_d = ImageDraw.Draw(prism_rgb)
    pr = iris_r * 0.25
    pin_d.ellipse(
        [cx - pr, cy - pr, cx + pr, cy + pr],
        fill=(18, 21, 28, 245),
        outline=(245, 194, 92, 255),
        width=max(2, int(size * 0.0085)),
    )
    # Tiny warm specular dot inside center pinhole
    dot_r = pr * 0.34
    pin_d.ellipse(
        [cx - dot_r, cy - dot_r, cx + dot_r, cy + dot_r],
        fill=(248, 204, 112, 215),
    )

    canvas.alpha_composite(prism_rgb)


def render_master_icon(size: int = 2048) -> Image.Image:
    """Render the Social Darkroom master app icon at `size x size`."""
    img = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    cx = cy = size / 2.0
    inset = size * 0.086  # Apple HIG macOS icon grid (~824/1024 active tile)

    # 1. Soft grounded ambient drop shadow under squircle
    tile_mask = superellipse_mask(size, inset, exponent=4.8)
    shadow = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    shadow_alpha = tile_mask.point(lambda a: int(a * 0.42))
    shadow_fill = Image.new("RGBA", (size, size), (4, 6, 10, 255))
    shadow_fill.putalpha(shadow_alpha)
    shadow.alpha_composite(shadow_fill)
    shadow = shadow.filter(ImageFilter.GaussianBlur(radius=size * 0.024))
    shadow_shifted = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    shadow_shifted.alpha_composite(shadow, (0, int(size * 0.016)))
    img.alpha_composite(shadow_shifted)

    # 2. Obsidian anodized-metal diagonal squircle base
    tile = linear_gradient(size, (38, 45, 61), (13, 16, 22), angle_deg=135.0)
    # Subtle warm darkroom safelight ambient glow from upper center
    warm_glow = radial_gradient(
        size,
        (cx, cy - size * 0.06),
        size * 0.46,
        (242, 184, 75, 40),
        (0, 0, 0, 0),
    )
    tile = Image.alpha_composite(tile, warm_glow)

    # Subtle 4:5 viewfinder corner crop ticks inside the tile (social aspect signature)
    ticks = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    td = ImageDraw.Draw(ticks)
    fw = size * 0.56
    fh = fw * 1.20  # balanced framing hint inside squircle
    x0, y0 = cx - fw / 2, cy - fh / 2
    x1, y1 = cx + fw / 2, cy + fh / 2
    tl = size * 0.052
    tw = max(2, int(size * 0.0085))
    tick_col = (242, 184, 75, 118)
    corners = [
        [(x0, y0 + tl), (x0, y0), (x0 + tl, y0)],
        [(x1 - tl, y0), (x1, y0), (x1, y0 + tl)],
        [(x0, y1 - tl), (x0, y1), (x0 + tl, y1)],
        [(x1 - tl, y1), (x1, y1), (x1, y1 - tl)],
    ]
    for path in corners:
        td.line(path, fill=tick_col, width=tw, joint="curve")
    tile = Image.alpha_composite(tile, ticks)

    # Fine outer rim + top specular bezel sheen clipped to squircle
    rim = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    rd = ImageDraw.Draw(rim)
    inner_edge = superellipse_mask(size, inset + size * 0.007, exponent=4.8)
    rim_alpha = ImageChops.subtract(tile_mask, inner_edge)
    rim_grad = linear_gradient(size, (150, 165, 192), (40, 46, 58), angle_deg=90.0)
    rim_grad.putalpha(rim_alpha.point(lambda a: int(a * 0.58)))
    tile = Image.alpha_composite(tile, rim_grad)

    # Apply squircle silhouette mask to tile
    tile.putalpha(tile_mask)
    img.alpha_composite(tile)

    # 3. Machined dark lens barrel ring + recessed well shadow
    barrel_r = size * 0.305
    well = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    wd = ImageDraw.Draw(well)
    wd.ellipse(
        [cx - barrel_r * 1.04, cy - barrel_r * 1.01, cx + barrel_r * 1.04, cy + barrel_r * 1.07],
        fill=(0, 0, 0, 145),
    )
    well = well.filter(ImageFilter.GaussianBlur(radius=size * 0.018))
    img.alpha_composite(well)

    barrel = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    bd = ImageDraw.Draw(barrel)
    bd.ellipse(
        [cx - barrel_r, cy - barrel_r, cx + barrel_r, cy + barrel_r],
        fill=(18, 21, 28, 255),
        outline=(68, 76, 94, 255),
        width=max(2, int(size * 0.007)),
    )
    img.alpha_composite(barrel)

    # 4. Warm darkroom safelight amber lens accent ring (gradient via masked ring)
    amber_outer = size * 0.284
    amber_inner = size * 0.258
    ring_mask = Image.new("L", (size, size), 0)
    rmd = ImageDraw.Draw(ring_mask)
    rmd.ellipse([cx - amber_outer, cy - amber_outer, cx + amber_outer, cy + amber_outer], fill=255)
    rmd.ellipse([cx - amber_inner, cy - amber_inner, cx + amber_inner, cy + amber_inner], fill=0)
    amber_grad = linear_gradient(size, (255, 214, 118), (218, 128, 42), angle_deg=135.0)
    amber_grad.putalpha(ring_mask)
    img.alpha_composite(amber_grad)

    # Subtle amber glow halo right around the ring
    halo = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    halo_fill = Image.new("RGBA", (size, size), (242, 178, 72, 255))
    halo_fill.putalpha(ring_mask.point(lambda a: int(a * 0.42)))
    halo.alpha_composite(halo_fill)
    halo = halo.filter(ImageFilter.GaussianBlur(radius=size * 0.014))
    img.alpha_composite(halo)

    # 5. Interlocking 6-blade aperture + glowing RGB 3D-LUT prism center
    draw_aperture_blades(img, cx, cy, outer_r=size * 0.246, inner_r=size * 0.148)
    draw_rgb_lut_prism(img, cx, cy, iris_r=size * 0.150)

    # Subtle crisp rim around the iris opening
    iris_rim = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    ir = size * 0.150
    ImageDraw.Draw(iris_rim).ellipse(
        [cx - ir, cy - ir, cx + ir, cy + ir],
        outline=(242, 192, 92, 175),
        width=max(2, int(size * 0.004)),
    )
    img.alpha_composite(iris_rim)

    return img


def main() -> int:
    parser = argparse.ArgumentParser(description="Generate Social Darkroom app icon assets.")
    parser.add_argument("--iconset", help="Output .iconset directory for macOS iconutil")
    parser.add_argument("--png", help="Output standalone PNG path")
    parser.add_argument("--size", type=int, default=512, help="Standalone PNG pixel size (default: 512)")
    args = parser.parse_args()

    if not args.iconset and not args.png:
        parser.error("Provide at least one of --iconset or --png")

    master = render_master_icon(2048)

    if args.iconset:
        iconset = Path(args.iconset)
        iconset.mkdir(parents=True, exist_ok=True)
        for px, filename in ICONSET_SIZES:
            out = iconset / filename
            master.resize((px, px), Image.Resampling.LANCZOS).save(out, "PNG")

    if args.png:
        out_png = Path(args.png)
        out_png.parent.mkdir(parents=True, exist_ok=True)
        master.resize((args.size, args.size), Image.Resampling.LANCZOS).save(out_png, "PNG")

    return 0


if __name__ == "__main__":
    raise SystemExit(main())
