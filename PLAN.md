# Social Darkroom — Hybrid Shooter Roadmap (`PLAN.md`)

> Written from the perspective of a **Lumix S5 II (`DC-S5M2`) hybrid photo + video shooter** who moves seamlessly between SD card, camera Real-Time LUTs, desktop darkroom grading, client review/projection, AI curation, and social publishing.

`Social Darkroom` v1.1.0 is already fast and usable end-to-end for stills (JPG/PNG/HEIC + basic RAW via system decoders), IG 3:4 Grid & Carousel simulation, Templates, Auto Enhance, Rotate/Straighten, 33-pt `.cube` LUT baking, and 2-way `recipe.json` agent handoff.

This roadmap focuses on what turns it from a great **social stills darkroom** into a cohesive **hybrid creator workstation** — without turning into bloated, sluggish legacy software.

---

## Milestone Overview

| Release | Focus | Headline Capability |
| :--- | :--- | :--- |
| **v1.2** | **Multi-Monitor, Projection & Ecosystem Polish** | Zero-chrome secondary display clean feed, client/gallery projection mode, SD-card auto-ingest, Real-Time LUT SD sync |
| **v1.3** | **Native RAW Develop Engine (`.RW2` first)** | `CIRAWFilter` 16-bit linear panel, highlight recovery, Dual Native ISO-aware denoise, XMP sidecars |
| **v1.4** | **Simple Hybrid Video Processing** | Unified photo+video filmstrip, V-Log → Rec.709 + `.cube` grading, 6K Open Gate reframe, frame grabs, VideoToolbox export |
| **v1.5** | **AI Harnessing & Agentic Workflows** | On-device Vision culling/burst scoring, local MCP server, natural-language grading, reference-to-LUT matching |
| **v2.0** | **Distribution & Pro Finishing** | Developer ID notarization, signed DMG, Homebrew Cask, Sparkle auto-update, plugin/LUT packs, full CI |

---

## 1. Multi-Monitor Support & Projection (`v1.2`)

Whether you're color-grading on a MacBook Pro connected to a calibrated 4K monitor, showing selects to a client on a TV/Sidecar iPad, or projecting a shoot review on a wall:

- **External Display Detection & Clean Feed**:
  - Live `NSScreen.screens` observer with a toolbar **Second Screen** toggle (`⌘⇧M`) and menu selector naming each attached display.
  - Zero-chrome fullscreen **Client / Loupe Window** on the secondary screen — all sliders, filmstrips, and histograms stay strictly on your primary display while the audience sees only the clean, color-managed frame.
- **Projection & Presentation Mode**:
  - **Blackout (`B`)** and **Freeze Frame (`F`)** toggles for clean pacing between sets or lighting talks.
  - **Optional Lower-Third Overlay (`I`)**: subtle title, index (`12 / 48`), or camera EXIF (`DC-S5M2 • 35mm • f/2.0 • 1/250s • ISO 640`) formatted for projector legibility.
  - **Live Before / After Projection**: mirror the split-compare divider or `Space` original toggle onto the external display so clients immediately feel the grade.
  - **Auto-Advance Slideshow**: configurable dwell timer (`3s`/`5s`/`8s`) with gentle crossfade over **Picks** or a chosen **Carousel deck**.
  - **Client Review Mirror**: subtle pick/reject/star feedback indicator (or companion iPhone/iPad remote view over local Bonjour).
- **Color Management & Soft-Proofing**:
  - Per-display ICC profile awareness (**Display P3** wide-gamut editing vs **sRGB** social soft-proofing toggle with out-of-gamut highlight warning).
  - **Projector Contrast / Dim UI Mode**: drops ambient chrome brightness to pure `#050506` so your laptop screen doesn't spill light in a dark projection room.

---

## 2. Full Native RAW Processing (`v1.3`)

Right now `.RW2` files lean on macOS decoders or CLI fallbacks (`darktable-cli` / `rawpy`). As an S5 II shooter who captures **RAW+JPEG** or **pure `.RW2`**, native non-destructive RAW control unlocks real latitude:

- **Apple `CIRAWFilter` 16-bit Linear Pipeline**:
  - Fast dual-stage loading: render the embedded full-size camera JPEG immediately for zero-lag culling, then asynchronously hydrate the 16-bit linear `CIRAWFilter` buffer in the background.
  - Keep CLI parity by writing the same RAW parameters into `recipe.json` so `scripts/grade.py` (`darktable-cli` / `rawpy`) honors exposure, WB, highlights, and shadows.
- **Lumix S5 II–Aware Develop Panel**:
  - **Highlight Reconstruction & Extended Dynamic Range**: recover sky/skin detail cleanly before applying creative film LUTs.
  - **Dual Native ISO Awareness**: automatically read `ISO` and shooting profile from EXIF to suggest smart noise-reduction baselines around the S5 II's dual native steps (**ISO 100 / 640** for Standard, **ISO 640 / 4000** for V-Log).
  - **Lens Distortion & Chromatic Aberration**: leverage embedded Panasonic L-Mount lens profile metadata (`20–60mm`, `35mm`, `50mm`, `85mm`, Sigma Contemporary primes).
  - **True Raw White Balance**: Kelvin (`2000–12000K`) + Tint slider plus **WB Eyedropper (`W`)** sampling neutral gray pixels directly from linear sensor data.
  - **Luminance & Color Noise Reduction + Fine Detail**: separate luma/chroma sliders with a live 200% loupe preview.
  - **Camera Flat / V-Log Photo Curve Support**: optional neutral base curve to match stills shot alongside video.
- **Interoperability**:
  - Read/write standard `.xmp` sidecars alongside `recipe.json` so picks, ratings, crop, and basic develop edits round-trip cleanly with Lightroom, Darktable, or Capture One.

---

## 3. Simple Hybrid Video Processing (`v1.4`)

This isn't about rebuilding DaVinci Resolve — it's about making the **80% of quick hybrid social video tasks** effortless inside the exact same darkroom, using the **exact same LUTs and color science** as your stills.

- **Unified Hybrid Filmstrip**:
  - Filter toggle: `All | Photos | Videos` showing `.MP4` and `.MOV` clips right beside stills from the same shoot timeline.
  - Compact clip metadata badges directly from `AVAsset` / `ffprobe`: **`6K OG`**, **`4K60`**, **`10-bit`**, **`V-Log`**, duration, and fps.
- **Shared Color Science (Stills ↔ Video)**:
  - Apply the identical Core Image + Metal LUT/tone stack to video frames via `AVVideoComposition` + hardware-accelerated playback.
  - **Two-Stage LUT Stack** for Lumix hybrid shooters:
    1. *Input Transform*: **V-Log → Rec.709** (official/neutral conversion or bypass for **Real-Time LUT** baked clips).
    2. *Creative Look*: any built-in look, custom `.cube`, or saved Template — instantly matching your video Reels to your photo Carousel!
- **Essential Hybrid Tools (Zero Bloat)**:
  - **Fast Scrub & In/Out Trim**: waveform timeline strip with `I` / `O` trim points and optional fade-in/out.
  - **6K Open Gate (`3:2`) → Multi-Aspect Smart Reframe**: one shoot clip, instant reframed previews for **`9:16` (Reels/Stories)**, **`4:5` (IG Feed)**, and **`16:9` (YouTube)** with keyframeable/draggable horizontal pan (`crop_x`).
  - **Graded Frame Grab (`⌘⇧F`)**: pull any hero frame from a 6K/4K clip straight into the photo filmstrip with the current grade applied — perfect for Reel cover thumbnails or bonus carousel slides.
  - **Simple Audio Finishing**: integrated loudness normalization (**`-14 LUFS`** target for IG/YouTube), quick high-pass wind cut, and 1-click mute toggle.
  - **Slow-Motion Interpret**: 1-click conform for `59.94p`/`120p` clips into `24p`/`30p` smooth b-roll.
- **Hardware-Accelerated Export (`VideoToolbox`)**:
  - Social presets matching the photo specs: **IG Reels (`1080×1920`, H.264/HEVC)**, **IG Feed Video (`1080×1350`)**, **WhatsApp Video (`<16 MB` adaptive bitrate)**, **X / Threads (`1080p` crisp)**, and **ProRes 422 LT XML/clip handoff** when a piece deserves full editing in DaVinci Resolve or Final Cut Pro.

---

## 4. AI Harnessing & Agentic Workflows (`v1.5`)

Make AI work *for* the photographer's taste — privately on Apple Silicon first, with clean hooks for external coding/creative agents.

- **On-Device Private Vision / CoreML Pipeline** (zero cloud upload required):
  - **Sharpness & Focus Scoring**: rank soft frames vs tack-sharp keepers (especially valuable for fast lenses at `f/1.8` and S5 II **30 fps SH bursts**).
  - **Eye-Blink & Expression Check**: flag closed eyes in group portraits and automatically nominate the best frame inside each burst stack.
  - **Local Face & Group Clustering**: upgrade `organize.py`'s manual key step with private on-device embeddings for instant `By_Person_and_Group` sorting.
  - **Face-Safe & Saliency Auto-Crop**: automatically tune `crop_x` / `crop_y` so heads, hats, and main subjects stay cleanly centered in `4:5`, `3:4`, and `9:16` frames.
  - **Semantic Search**: search your shoot locally (*"golden hour portrait"*, *"wide architecture"*, *"smiling group"*).
- **Agentic & MCP Harness**:
  - **Built-in Local MCP Server** (or lightweight stdio bridge): expose safe, structured tools (`list_shoots`, `get_picks`, `read_exif`, `apply_grade`, `suggest_carousel`, `export_batch`, `bake_lut`) to Antigravity, Claude Code, Codex, and Cursor.
  - **Natural-Language Grading → `recipe.json`**: *"warm Kodak Portra look, lift backlit shadows slightly, crisp grain, 4:5 carousel"* translates directly into editable, undoable sliders inside the live app.
  - **Automated Carousel Sequencing**: score color harmony, shot variety (wide → medium → detail), and pacing to propose cohesive 10-slide decks right inside the Carousel Simulator.
  - **Reference-Image Grade Matching**: drop a film still or inspiring photo to approximate its palette, contrast curve, and warmth as a reusable Template + camera-ready 33-pt `.cube` LUT.
  - **Caption & Alt-Text Drafts**: generate concise accessibility alt text and platform-tuned captions directly from the selected Carousel deck.
  - **macOS App Intents / Shortcuts**: automate batch exports and LUT syncing from Finder Quick Actions or Raycast.

---

## 5. Lumix S5 II & Pro Hybrid Ecosystem Features

High-leverage additions tailored to real shoot days:

- **In-App SD-Card Auto-Ingest (`v1.2`)**:
  - Detect mounted `/Volumes/LUMIX` cards automatically, read dual-slot **RAW + JPEG + Video** pairs as unified items, verify checksums, and create the zero-space **APFS dual-view archive** (`By_Time/` + `By_Person_and_Group/`) directly from a native sheet.
- **2-Way Real-Time LUT Manager (`v1.2`)**:
  - Dedicated LUT drawer showing visual filmstrip thumbnails across all loaded `.cube` files, validating 33-point Panasonic compatibility, renaming/organizing slots, and **1-click syncing directly to the S5 II SD card** (plus importing LUTs you shot with back off the card).
- **EXIF Gallery Frames, Watermarks & Panorama Slicer (`v1.3`)**:
  - Optional subtle camera-border templates (`DC-S5M2 • 35mm • f/2.0 • 1/500s • ISO 100`) for portfolio posts.
  - Non-destructive PNG/SVG watermark placement presets (opacity, corner, safe margin).
  - **Seamless Panorama Carousel Slicer**: split wide 3:2/6K/panoramic frames into pixel-perfect swipeable 2-, 3-, or 4-slide `4:5` Instagram carousels.
- **In-App Before/After Showcase & Contact Sheet Export (`v1.2`)**:
  - Generate `Before_After_Showcase.jpg` and printable/shareable `5×4` client contact sheets natively without dropping to Python.
- **Tethered / Hot-Folder Preview (`v1.4`)**:
  - Watch a folder (via Lumix Tether / USB-C / Wi-Fi FTP) and pop incoming frames onto both the primary darkroom and secondary client monitor with your active Template LUT auto-applied.
- **Camera-Matched Profiles & Multi-Camera Support (`v2.0`)**:
  - Keep Lumix S5 II as the primary benchmark while extending RAW/LUT metadata presets cleanly to Fuji, Sony, Canon, Nikon, and Leica bodies.

---

## 6. Release Engineering & Quality Foundations (`v1.2`–`v2.0`)

- **Signing & Distribution**: Apple Developer ID code signing, notarized `.dmg`, **Homebrew Cask** (`brew install --cask social-darkroom`), and optional Sparkle auto-updates.
- **Automated Testing & CI**:
  - Convert `--self-test` assertions into an XCTest / Swift Testing target (`swift test`) covering `DarkroomEngine`, `RecipeBridge`, `LUTLibrary`, and `TemplatePreset`.
  - GitHub Actions macOS runner verifying `swift build`, Python `py_compile`, shell syntax, and privacy grep on every pull request.
- **Accessibility & Localization**:
  - Complete VoiceOver labels/hints for canvas tools, histogram clipping readout, and video timeline controls; respect Reduce Motion and Increase Contrast.
  - Localize UI strings via Swift String Catalogs (`Localizable.xcstrings`).

---

## Guiding Principles

1. **Speed over bloat**: Every feature must feel instantaneous on Apple Silicon — culling shouldn't stutter, and scrubbing shouldn't drop frames.
2. **One color pipeline**: Stills, video clips, exported JPEGs, and camera-ready `.cube` LUTs must match visually.
3. **Non-destructive & reversible**: Originals are sacred; every edit lives cleanly in `recipe.json` / `.xmp` sidecars.
4. **Human taste first, AI second**: AI accelerates sorting, matching, and repetitive prep — the photographer always keeps final visual sign-off.
