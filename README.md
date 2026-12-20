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
- **Mode 3 — Local Web Darkroom UI** (`scripts/studio_ui.py`)
  - Zero Node/npm dependencies (Python stdlib HTTP server + single-file HTML/CSS/JS).
  - Interactive draggable **Before / After split slider**, platform/border/LUT selectors, tone/crop/grain/vignette sliders, safe-zone overlay, one-click export, and `recipe.json` saving.
- **Tiered Input Formats**: Native Pillow (`JPG/PNG/WEBP/TIFF`), automatic `darktable-cli` → `rawpy` → macOS `sips` fallback for camera RAW (`.RW2`, `.RAF`, `.DNG`, `.ARW`, `.CR2`, `.CR3`, `.NEF`) and `HEIC`.

## Quick Install

```bash
git clone https://github.com/wakilibaraka/social-darkroom.git ~/Developer/social-darkroom
cd ~/Developer/social-darkroom
./install.sh
```

`install.sh` symlinks `social-darkroom` into your AI agent skill directories (`~/.agents/skills`, `~/.gemini/config/skills`, `~/.claude/skills`, `~/.codex/skills` when present) and checks required dependencies (`python3`, `Pillow`, `ffmpeg`, `ffprobe`).

### Optional: Enhanced 16-bit RAW Decoding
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
