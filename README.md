<p align="center">
  <img src="assets/logo-banner.svg" alt="Social Darkroom — Native macOS Metal Darkroom, Open-Source Film LUTs, and Cross-Agent AI Skill" width="100%">
</p>

<p align="center">
  <a href="#features">Features</a> •
  <a href="#native-macos-app-social-darkroomapp">Native macOS App</a> •
  <a href="#quick-install">Quick Install</a> •
  <a href="#cli-examples">CLI Examples</a> •
  <a href="PLAN.md">Roadmap (PLAN.md)</a> •
  <a href="AGENTS.md">Agent Guide (AGENTS.md)</a>
</p>

A native **macOS Metal darkroom app**, cross-agent **AI Skill**, standalone **CLI toolkit**, and lightweight **web fallback UI** for camera SD-card ingest, open-source film LUT color grading, visual QA, and social-media-ready photo exports.

Works natively on macOS and integrates seamlessly with **Antigravity**, **Claude Code**, **Codex**, **Cursor**, and any agent that reads `SKILL.md` — or directly from your terminal.

---

## Features

- **Native macOS App — `Social Darkroom.app` (`v1.1.0`)** (`macos/`)
  - Built on **[`FluidGroup/Brightroom`](https://github.com/FluidGroup/Brightroom)** (★3.6k, MIT, Core Image + Metal) with native SwiftUI darkroom controls, Liquid Glass surfaces, custom brand icon, **About** window, and Finder **Open With / Dock drop** support for folders, photos/RAWs, and `recipe.json` files.
  - **Live Social Simulators**: Instagram **3:4 Profile Grid** and **Swipeable Carousel** decks with crisp 4px gutters and pick/carousel badges.
  - **8 Built-in + Custom Template Presets**: `IG Editorial`, `IG Film 4:5`, `IG 3:4 Moody`, `Story 9:16`, `B&W Street`, `Portrait Glow`, `WhatsApp HD`, and `X / Threads` — apply to current photo or all Picks, and save your own custom templates.
  - **Fast Editing & Finishing**: 1-click histogram-driven **Auto Enhance**, **90° Rotate & corner-safe Straighten**, live **8-bit sRGB RGB/Luminance Histogram** with clipping indicators, **EXIF readout**, draggable **Before/After split**, hold-`Space` / Eye-button original preview, Copy/Paste Grade (`⌘⌥C`/`⌘⌥V`), and **Copy Graded Photo to Clipboard** (`⌘⇧C`).
  - **Smart Folder Scanning**: Instant `~/Pictures` scanning that skips `.photoslibrary`, `Social_Exports`, `_Outtakes`, `_pipeline`, and generated contact sheets while deduplicating sibling APFS dual-view clones, with search (`⌘F`) and subfolder filtering.
  - **Camera-Ready 33-pt `.cube` LUT Baker** & **2-Way `recipe.json` + `social-darkroom://` URL Handoff** with AI agents and the CLI.
- **Mode 1 — Ingest & Organize** (`scripts/ingest.py`, `scripts/organize.py`)
  - Read-only camera SD-card scan (JPG, PNG, HEIC, RAW + MP4/MOV).
  - Generates upright `5×4` contact sheets with sharpness hints and natural time clusters.
  - Dual-view **APFS clone** layout (`Photos/By_Time/` + `Photos/By_Person_and_Group/` at zero extra disk space on macOS), plus `_Outtakes/`, `Videos/`, `manifest.csv`, `INDEX.md`, and `People_and_Groups_Key.jpg`.
- **Mode 2 — Curate, Grade & Social Export** (`scripts/grade.py`, `scripts/showcase.py`)
  - **8 built-in looks**: `editorial`, `portra400`, `fuji400h`, `classic_chrome`, `kodachrome64`, `slay_portrait`, `moody_amber`, `moody_chrome`.
  - **11 platform presets**: `ig-feed` (4:5 `1080×1350`), `ig-grid` (3:4 `1080×1440`), `ig-crop`, `ig-story`, `fb-feed`, `fb-album`, `fb-story`, `fb-cover`, `whatsapp-hd` (`<1.45 MB` adaptive), `x-post`, and `threads`.
  - **2× resolution grading** via FFmpeg + Pillow Lanczos downscale, subtle sharpening, pure `#FFFFFF` gallery borders for mismatched orientations, and embedded **sRGB ICC profiles**.
  - Declarative JSON recipe batching + automatic `Before_After_Showcase.jpg` and QA sheets.
- **Cross-Platform Web Fallback** (`scripts/studio_ui.py`, `ui/index.html`)
  - Lightweight `localhost` darkroom studio included for Linux/Windows or quick browser sessions.
- **Tiered Input Formats**: Native Pillow (`JPG/PNG/WEBP/TIFF`), automatic `darktable-cli` → `rawpy` → macOS `sips` fallback for camera RAW (`.RW2`, `.RAF`, `.DNG`, `.ARW`, `.CR2`, `.CR3`, `.NEF`) and `HEIC`.

---

## Quick Install

```bash
git clone https://github.com/wakilibaraka/social-darkroom.git ~/Developer/social-darkroom
cd ~/Developer/social-darkroom
./install.sh
```

`install.sh` symlinks `social-darkroom` into your AI agent skill directories (`~/.agents/skills`, `~/.gemini/config/skills`, `~/.claude/skills`, `~/.codex/skills` when present) and checks required dependencies (`python3`, `Pillow`, `ffmpeg`, `ffprobe`).

### Optional: Enhanced 16-bit RAW Decoding (CLI)
- **Via Homebrew**: `brew install --cask darktable` (enables `darktable-cli`, automatically detected).
- **Via Python venv**: `./install.sh --install-raw` (installs `pillow` + `rawpy` inside `.venv/`).

---

## Native macOS App (`Social Darkroom.app`)

Build and install into `/Applications/Social Darkroom.app` (requires macOS 15+ and Xcode with Metal Toolchain):

```bash
./macos/scripts/build_app.sh
# Or during install:
./install.sh --build-mac-app
```

> **Note on signing:** Local builds are **ad-hoc signed** (`codesign --force --deep --sign -`). Developer ID signing, Apple notarization, a signed `.dmg`, and a Homebrew Cask are tracked in [PLAN.md](PLAN.md).

Open folders, individual photos, or AI-generated recipes from Finder (**Open With → Social Darkroom** / Dock drag-and-drop), the terminal, or any AI agent:

```bash
open "social-darkroom://open?folder=/path/to/photos&recipe=/path/to/recipe.json"
open -a "Social Darkroom" /path/to/photos
```

### Keyboard, Mouse & Touch Controls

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

---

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

# 5. Launch the cross-platform fallback web studio
python3 scripts/studio_ui.py --folder ./selected --export-dir ./social_exports
```

---

## In-Camera Lumix Real-Time LUTs

The 6 open-source `.cube` files in `resources/luts/` can be copied straight to the root of a **Lumix S5 II** SD card and loaded via **Photo Style → Real Time LUT → LUT Library** — or bake any graded look straight from `Social Darkroom.app` via **LUT → Bake 33-pt `.cube` LUT for Camera…** (`⌘⇧B`).

See [resources/LICENSES.md](resources/LICENSES.md) for upstream engine and LUT attribution.

---

## Documentation & Roadmap

- **[PLAN.md](PLAN.md)** — Roadmap written from a **Lumix S5 II hybrid photo + video** perspective: **multi-monitor & projection**, native **`.RW2` RAW processing**, simple **6K Open Gate / V-Log video processing**, **AI harnessing & MCP server**, SD-card auto-ingest, Real-Time LUT sync, and notarized distribution.
- **[AGENTS.md](AGENTS.md)** — Repository layout, Swift 6 / Python conventions, 2-way `recipe.json` contract, privacy rules, and verification commands for contributors and AI agents.
- **[SKILL.md](SKILL.md)** — Agentic workflow skill definition for Mode 1 (Ingest), Mode 2 (Grade & QA), and Mode 3 (Interactive Darkroom).

## License

Toolkit code and original brand assets are licensed under the [MIT License](LICENSE). Third-party engine and `.cube` LUT credits (`FluidGroup/Brightroom` MIT, `YahiaAngelo/Film-Luts` MIT, `slaycamera/luts` CC BY 4.0) are documented in [resources/LICENSES.md](resources/LICENSES.md).
