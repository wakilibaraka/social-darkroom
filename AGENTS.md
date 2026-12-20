# AGENTS.md

Contributor and AI-agent guide for **social-darkroom**. Read this before modifying code, scripts, assets, or documentation.

## Project Overview

`social-darkroom` is a dual-stack photography toolkit:

1. **Cross-agent AI Skill + Python CLI + Web Fallback UI** (`SKILL.md`, `scripts/`, `ui/`): read-only SD-card ingest, dual-view APFS clone organization, FFmpeg/Pillow 2×-resolution LUT color grading, visual QA showcase sheets, and a cross-platform `localhost` web darkroom.
2. **Native macOS App (`Social Darkroom.app`)** (`macos/`): Swift 6 + SwiftUI + Core Image/Metal app built on [`FluidGroup/Brightroom`](https://github.com/FluidGroup/Brightroom) (`6.3.1`, MIT). Provides real-time grading, live Instagram 3:4 Grid & Carousel simulators, Template presets, Auto Enhance, EXIF readout, 90° Rotate/Straighten, fast keyboard/mouse/touch culling, 33-pt `.cube` LUT baking, and Finder/Dock integration.

Both stacks share a **2-way `recipe.json` contract** and the `social-darkroom://` URL scheme so AI agents can curate/grade in headless mode and hand off straight into the interactive darkroom.

## Repository Map

```text
.
├── SKILL.md                     # Agent skill entrypoint (Mode 1/2/3 workflow)
├── README.md                    # Public overview, install, shortcuts, CLI examples
├── AGENTS.md                    # This file (architecture, rules, verification)
├── PLAN.md                      # Lumix S5 II hybrid photo+video roadmap
├── LICENSE                      # MIT License
├── install.sh                   # Symlinks skill into agent dirs & checks deps
├── assets/                      # Public brand artwork (no personal photos)
│   ├── app-icon.png             # 512px canonical raster icon
│   ├── logo-mark.svg            # Vector squircle aperture + RGB prism mark
│   └── logo-banner.svg          # 1200×300 README hero banner
├── references/                  # Domain reference specs for agents
│   ├── looks-and-luts.md        # Built-in look definitions & tuning guide
│   ├── platform-specs.md        # Social platform dimensions, borders, size caps
│   └── workflow-ingest.md       # SD-card ingest & dual-view archive rules
├── resources/
│   ├── LICENSES.md              # Third-party engine & LUT attribution
│   └── luts/*.cube              # 6 open-source 3D LUTs (also camera-ready)
├── scripts/                     # Python 3 CLI toolkit (stdlib + Pillow + FFmpeg)
│   ├── media_io.py              # Image/RAW/HEIC loader & metadata helpers
│   ├── ingest.py                # Read-only scan, time clusters, 5×4 contact sheets
│   ├── organize.py              # Dual-view APFS clone organizer + INDEX/manifest
│   ├── grade.py                 # 2× FFmpeg+Pillow LUT grader & recipe runner
│   ├── showcase.py              # QA review sheets & Before_After_Showcase.jpg
│   └── studio_ui.py             # Cross-platform localhost web darkroom fallback
├── ui/
│   └── index.html               # Web darkroom frontend (served by studio_ui.py)
└── macos/                       # Native macOS app (SwiftPM, macOS 15+)
    ├── Package.swift / .resolved
    ├── scripts/
    │   ├── build_app.sh         # Release build, icon, bundles, plist, ad-hoc sign
    │   └── generate_icon.py     # 2048px supersampled squircle AppIcon generator
    └── Sources/SocialDarkroom/
        ├── App/SocialDarkroomApp.swift   # App entry, AppInputMonitor, menus, --self-test
        ├── Models/DarkroomModels.swift   # GradeParameters, LookPreset, PlatformPreset, PhotoItem
        ├── Models/TemplatePreset.swift   # 8 built-in + persisted custom templates
        ├── Engine/DarkroomEngine.swift   # CI/Brightroom render, rotation, EXIF, auto-enhance, bake
        ├── Engine/LUTLibrary.swift       # .cube parser & CIColorCube builder
        ├── Engine/RecipeBridge.swift     # 2-way recipe.json & URL/CLI arg parser
        ├── Store/DarkroomStore.swift     # @Observable @MainActor state & smart folder scan
        └── Views/
            ├── BrandViews.swift          # BrandLogoView & AboutSocialDarkroomView
            ├── MainWorkspaceView.swift   # NavigationSplitView, toolbar, Share menu, sheets
            ├── FilmstripSidebarView.swift# Search, subfolder dropdown, filters, thumbnails
            ├── DarkroomCanvasView.swift  # Metal canvas, zoom/pan, split, reframe, empty state
            ├── InspectorPanelView.swift  # Histogram, EXIF, Templates, tone/LUT/geometry sliders
            ├── HistogramView.swift       # 8-bit sRGB RGB/Luma histogram w/ clipping dots
            └── SocialSimulatorsView.swift# IG 3:4 Profile Grid & Swipeable Carousel simulators
```

## Non-Negotiable Safety & Privacy Rules

- **Public repository privacy**: NEVER commit user photos, videos, local home paths (`/Users/<name>`), personal event names, or camera-original filenames. Run the privacy grep below before every commit.
- **Read-only source media**: NEVER modify camera SD cards (`/Volumes/...`) or overwrite original photos in `~/Pictures`. Always write exports to a separate directory (default `Social_Exports/`).
- **Keep the web fallback working**: Do not delete or break `scripts/studio_ui.py` or `ui/index.html`; they serve Linux/Windows users and quick headless sessions.
- **No unverified UI claims**: When editing SwiftUI views, icons, or SVGs, render or capture screenshots and visually inspect them before declaring the change complete.

## Build, Test & Verification Commands

```bash
# Native macOS app — build, bundle, ad-hoc sign, and install to /Applications
./macos/scripts/build_app.sh
# Build only (skip copying to /Applications)
./macos/scripts/build_app.sh --no-install

# Headless native app self-test (tests exports, histogram, EXIF, auto-enhance,
# rotation, straighten, templates, 33-pt .cube baking, and recipe roundtrip)
"/Applications/Social Darkroom.app/Contents/MacOS/SocialDarkroom" \
  --self-test /path/to/sample.jpg /tmp/sd_selftest

# Regenerate standalone brand PNG icon
python3 macos/scripts/generate_icon.py --png assets/app-icon.png --size 512

# Script syntax checks
python3 -m py_compile scripts/*.py macos/scripts/generate_icon.py
bash -n install.sh macos/scripts/build_app.sh

# Public-repo privacy audit (replace terms with any sensitive local names)
git grep -inE '/Users/[a-zA-Z0-9._-]+' -- ':!AGENTS.md'
```

## macOS Swift Architecture & Conventions

- **Swift 6 strict concurrency**: `DarkroomStore` and all SwiftUI views are `@MainActor`. CPU/GPU-heavy image work (`DarkroomEngine`, `scanFolder`, thumbnail loading) runs `nonisolated` or in `Task.detached` with explicit `MainActor.run` state updates. Always capture `[weak self, weak store]` cleanly inside `NSEvent` monitors.
- **Bare single-letter shortcuts**: Route ALL unmodified single-character keys (`p`, `x`, `u`, `1`–`4`, `a`, `z`, `\`, `g`, `c`, `[`, `]`) exclusively through `AppInputMonitor` in `SocialDarkroomApp.swift`, which checks `NSTextView` / `NSTextField` first responder status so typing in Search or Save Template never loses keystrokes. Do NOT add bare-key `.keyboardShortcut` modifiers on SwiftUI buttons.
- **Undo / Redo ownership**: Replace `.undoRedo` via `CommandGroup(replacing: .undoRedo)`. Wrap continuous slider drags and crop/reframe drags in undo grouping (`beginUndoGroup` / `endUndoGroup`) so a single drag produces one undo step.
- **Render pipeline order** (`DarkroomEngine.swift`):
  1. Load image honoring EXIF upright orientation.
  2. Apply `applyGeometryRotation` (90° CW quarter-turns + corner-safe inscribed straighten).
  3. Compute platform framing/crop/border layout (`computeLayout`).
  4. Run Brightroom/Core Image tone, color, LUT, fade, grain, and vignette stack.
  5. Apply pure `#FFFFFF` gallery borders *after* grading so borders stay clean white.
  6. Export with embedded **sRGB ICC profile**.
- **Histogram color space**: Always compute histograms from a downscaled **8-bit sRGB (`RGBA8`)** buffer with 99th-percentile normalization — `CIAreaHistogram` in `extendedLinearSRGB` compresses midtones and flatlines on typical photographs.
- **Backward-compatible `Codable`**: When adding fields to `GradeParameters` or `RecipeBridge` models, implement `init(from:)` using `decodeIfPresent` with sensible defaults so existing recipes and saved custom templates keep loading.
- **Metal shader bundles**: `macos/scripts/build_app.sh` MUST copy SwiftPM `*.bundle` directories into **both** `Contents/Resources/` and `Contents/MacOS/` so Brightroom's Metal shader libraries resolve reliably at runtime from `/Applications/`.
- **Smart `scanFolder` exclusions**: `DarkroomStore.scanFolder` intentionally skips `.photoslibrary`, `.photolibrary`, `Social_Exports`, `_Outtakes`, `_pipeline`, `Instagram_Ready`, `Photo Booth Library/Contents`, generated contact sheets, and sibling APFS `By_Person_and_Group` folders when `By_Time` exists beside them. Preserve this behavior so opening `~/Pictures` never floods the filmstrip with duplicates.
- **External events & Finder integration**: `Info.plist` registers `social-darkroom://` plus `CFBundleDocumentTypes` for folders, images/RAWs, and `.json` recipes. Keep `handlesExternalEvents(matching: Set(["*"]))` on the primary `WindowGroup` and handle both `url.isFileURL` and custom scheme URLs in `DarkroomStore.handleIncomingURL(_:)`.

## 2-Way `recipe.json` & URL Handoff Contract

Keep `macos/Sources/SocialDarkroom/Engine/RecipeBridge.swift` and `scripts/grade.py` aligned whenever modifying recipe fields:

- **Top-level keys**: `defaults` (`platform`, `border`, `look`), `items` (`[RecipeItem]`).
- **Per-item keys**: `input`, `folder`, `output_name`, `platform`, `border`, `look`, `lut`, `crop_x`, `crop_y`, `rotation`, `straighten`, `flag`, `carousel`, `overrides`.
- **Overrides**: `lut_strength`, `exposure_ev`, `contrast`, `highlights`, `shadows`, `temperature`, `tint`, `saturation`, `vibrance`, `clarity`, `fade`, `grain`, `vignette`, `gamma`.
- **URL scheme**:
  ```text
  social-darkroom://open?folder=/path/to/photos&recipe=/path/to/recipe.json
  ```

## UI & Icon Hygiene

- Keep `assets/app-icon.png`, `assets/logo-mark.svg`, and `assets/logo-banner.svg` abstract (camera aperture + RGB 3D-LUT prism + safelight amber). Never embed personal photos inside `assets/`.
- Keep `Info.plist` metadata in `macos/scripts/build_app.sh` consistent (`CFBundleShortVersionString`, `CFBundleVersion`, `LSApplicationCategoryType`, `NSHumanReadableCopyright`).
- Local builds are **ad-hoc signed** (`codesign --force --deep --sign -`); keep README honest about this until Developer ID notarization lands.
