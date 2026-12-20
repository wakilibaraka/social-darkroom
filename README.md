# social-darkroom

A cross-agent **AI Skill**, standalone **CLI toolkit**, and lightweight **local web darkroom UI** for camera ingest, film LUT color grading, visual QA, and social-media-ready photo exports.

Works natively with **Antigravity**, **Claude Code**, **Codex**, **Cursor**, and any agent that reads `SKILL.md` — or directly from your terminal.

## Features

- **Mode 1 — Ingest & Organize** (`scripts/ingest.py`, `scripts/organize.py`)
  - Read-only camera SD card scan (supports JPG, PNG, HEIC, and RAW + MP4/MOV).
  - Generates upright `5×4` contact sheets with sharpness hints and natural time clusters.
  - Dual-view **APFS clone** layout (`Photos/By_Time/` + `Photos/By_Person_and_Group/` at zero extra disk space on macOS), plus `_Outtakes/`, `Videos/`, `manifest.csv`, `INDEX.md`, and `People_and_Groups_Key.jpg`.
- **Mode 2 — Curate, Grade & Social Export** (`scripts/grade.py`, `scripts/showcase.py`)
  - **8 built-in looks**: `editorial`, `portra400`, `fuji400h`, `classic_chrome`, `kodachrome64`, `slay_portrait`, `moody_amber`, `moody_chrome`.
  - **11 platform presets**: `ig-feed` (4:5 `1080×1350`), `ig-grid` (3:4 `1080×1440`), `ig-crop`, `ig-story`, `fb-feed`, `fb-album`, `fb-story`, `fb-cover`, `whatsapp-hd` (`<1.45 MB` adaptive), `x-post`, and `threads`.
  - **2× resolution grading** via FFmpeg + Pillow Lanczos downscale, subtle sharpening, pure `#FFFFFF` gallery borders for mismatched orientations, and embedded **sRGB ICC profiles**.
  - Declarative JSON recipe batching + automatic `Before_After_Showcase.jpg` and QA sheets.
- **Mode 3 — Native macOS App (`Social Darkroom.app`)** (`macos/`)
  - Built on **[`FluidGroup/Brightroom`](https://github.com/FluidGroup/Brightroom)** (★3.6k, MIT, Core Image + Metal) with a native macOS SwiftUI darkroom interface and Liquid Glass materials.
  - Live **Instagram 3:4 Profile Grid** & **Swipeable Carousel Simulators**, **8 built-in + custom Template Presets** (Apply to Current or all Picks), **1-click Auto Enhance**, **90° Rotate & corner-safe Straighten**, live **RGB/Luminance Histogram** + **EXIF strip**, draggable **Before/After split** & hold-`Space` Original, **Copy/Paste Grade** (`⌘⌥C`/`⌘⌥V`), **Copy Graded Photo to Clipboard** (`⌘⇧C`), **Fast Keyboard Culling** (`P`/`X`/`U`, `1`–`4`), smart `~/Pictures` scanning (deduplicates APFS dual-view clones, skips packages/outtakes, search & subfolder filter), native **Share Menu / Drag-Out**, **33-pt `.cube` LUT Baker**, and 2-way `recipe.json` + `social-darkroom://` URL handoff with AI agents.
  - Cross-platform fallback web studio (`scripts/studio_ui.py`) still included for Linux/Windows or quick browser sessions.
- **Tiered Input Formats**: Native Pillow (`JPG/PNG/WEBP/TIFF`), automatic `darktable-cli` → `rawpy` → macOS `sips` fallback for camera RAW (`.RW2`, `.RAF`, `.DNG`, `.ARW`, `.CR2`, `.CR3`, `.NEF`) and `HEIC`.

## Quick Install

```bash
git clone https://github.com/wakilibaraka/social-darkroom.git ~/Developer/social-darkroom
cd ~/Developer/social-darkroom
./install.sh
```

`install.sh` symlinks `social-darkroom` into your AI agent skill directories (`~/.agents/skills`, `~/.gemini/config/skills`, `~/.claude/skills`, `~/.codex/skills` when present) and checks required dependencies (`python3`, `Pillow`, `ffmpeg`, `ffprobe`).

### Native macOS App (`Social Darkroom.app`)

Build and install into `/Applications/Social Darkroom.app` (requires Xcode with Metal Toolchain):

```bash
./macos/scripts/build_app.sh
# Or during install:
./install.sh --build-mac-app

# Open directly from any AI agent or terminal via URL scheme:
open "social-darkroom://open?folder=/path/to/photos&recipe=/path/to/recipe.json"
```

| Input | Action |
| :--- | :--- |
| `←` / `→` (`↑` / `↓` Grid) | Step previous / next photo, carousel slide, or grid row |
| `Return` | Open selected Grid / Carousel item in Darkroom |
| `Space` (hold) / Eye button | View original ungraded frame (keyboard, mouse, or touch) |
| `\` / `G` / `C` | Toggle Before/After split / Safe zone / Reframe crop mode |
| `Z` / `⌘+` / `⌘-` / `⌘0` | Toggle 200% loupe / Zoom in & out / Zoom to fit |
| `[` / `]` | Cycle previous / next film look |
| `⌘1` / `⌘2` / `⌘3` | Switch Darkroom / IG 3:4 Grid / Carousel Simulator |
| `P` / `X` / `U` & `1`–`4` | Pick / Reject / Clear flag & toggle Carousel 1–4 bucket |
| `⌘Z` / `⌘⇧Z` | Undo / Redo grade (grouped per slider drag or reframe) |
| `⌘⌥C` / `⌘⌥V` / `⌘⇧R` | Copy / Paste grade (add `⇧` for all Picks) / Reset grade |
| `A` / `⌘[` / `⌘]` | Auto Enhance (undoable) / Rotate 90° left or right |
| `⌘F` / `⌘⇧P` | Search photos / Open `~/Pictures` (smart deduplicated scan) |
| `⌘⇧B` / `⌘⇧C` / `⌘E` / `⌘⇧E` / `⌘/` | Bake `.cube` / Copy graded image / Export / Batch / Guide |
| Pinch / Double-click or tap | Smooth zoom (100%–400%) / Toggle 200% loupe or open Grid tile |
| Two-finger swipe / Drag | Flick prev/next photo or slide, pan zoomed photo, or drag crop in Reframe mode |
| Right-click / Drag pill | Context menu anywhere / non-blocking drag-out from HUD `Drag` pill |

### Optional: Enhanced 16-bit RAW Decoding (CLI)
- **Via Homebrew**: `brew install --cask darktable` (enables `darktable-cli`, automatically detected).
- **Via Python venv**: `./install.sh --install-raw` (installs `pillow` + `rawpy` inside `.venv/`).

## CLI Examples

```bash
# 1. Scan an SD card for today's shots & build contact sheets
python3 scripts/ingest.py --source /Volumes/SDCARD/DCIM --out ./work --today --include-videos

# 2. Grade a single portrait for Instagram Feed (4:5, sRGB, Kodak Portra 400)
python3 scripts/grade.py --input photo.JPG --output out.jpg --platform ig-feed --look portra400 --crop-y 0.25

# 3. Export a folder for WhatsApp/Telegram HD (<1.45 MB sRGB)
python3 scripts/grade.py --input ./selected --output ./wa_share --platform whatsapp-hd --look editorial

# 4. Run a curated carousel recipe JSON and generate a Before/After showcase
python3 scripts/grade.py --recipe recipe.json --output ./ig_ready
python3 scripts/showcase.py --meta ./ig_ready/batch_meta.json --out-dir ./ig_ready

# 5. Launch the interactive local Darkroom UI
python3 scripts/studio_ui.py --folder ./selected --export-dir ./social_exports
```

## Bonus: In-Camera Lumix Real-Time LUTs

The 6 open-source `.cube` files in `resources/luts/` can be copied straight to the root of a Lumix S5 II SD card and loaded via **Photo Style → Real Time LUT → LUT Library**. See [resources/LICENSES.md](resources/LICENSES.md) for attribution.

## License

Toolkit code is licensed under the [MIT License](LICENSE). Bundled `.cube` LUTs remain under their upstream open-source licenses (`YahiaAngelo/Film-Luts` MIT, `slaycamera/luts` CC BY 4.0).
