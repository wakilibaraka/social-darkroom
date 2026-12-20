---
name: social-darkroom
description: >-
  Ingest and organize camera SD-card photos and videos into dual-view Time + Person/Group
  folders (using zero-space APFS clones on macOS), and curate, color-grade with open-source
  film LUTs, visually review, and export photos for Instagram, Facebook, WhatsApp/Telegram HD,
  X, and Threads. Includes a lightweight local web darkroom UI for before/after sliders and live
  tweaks. Use whenever the user asks to copy, sort, categorize, edit, color-grade, or make photos
  ready for social media or sharing.
---

# social-darkroom

A modular, cross-agent photography workflow covering:
1. **Mode 1 — Ingest & Organize**: Camera SD card or folder → time-block folders + person/group folders (`cp -c` APFS clones on macOS) + `_Outtakes/` + `manifest.csv` + `INDEX.md` + `People_and_Groups_Key.jpg`.
2. **Mode 2 — Curate, Grade & Social Export**: Apply clean editorial adjustments, open-source `.cube` film LUTs, or moody cinematic grades, export to exact platform specs (sRGB ICC), and verify via visual QA sheets and `Before_After_Showcase.jpg`.
3. **Mode 3 — Local Web Darkroom UI**: Interactive `localhost` studio with draggable before/after split slider, live LUT/tone/crop controls, safe-zone overlay, and JSON recipe export.

## Prerequisites Check

Ensure `python3` (with `Pillow`) and `ffmpeg`/`ffprobe` are available. Run `./install.sh` to verify dependencies and detect RAW backends (`darktable-cli`, `rawpy`, or macOS `sips` fallback).

## Mode 1: Ingest & Organize

Read [references/workflow-ingest.md](./references/workflow-ingest.md) before running Mode 1.

1. **Inventory & contact sheets** (read-only on source SD card):
   ```bash
   python3 scripts/ingest.py --source <sd_or_folder> --out <work_dir> [--today | --date YYYY-MM-DD] [--camera MODEL] [--include-videos]
   ```
2. **Visual inspection**: View EVERY `sheet_XX.jpg` in `<work_dir>/sheets/` with your vision/file-read tool. Mark only obviously unusable frames (severe blur, pitch-black, blocked) as `is_outtake: true`. Build `<work_dir>/classification.json`.
3. **Cross-time deduplication**: Render side-by-side thumbnails of proposed `Person_*` and `Group_*` folders before finalizing so recurring people across different times of day land in one folder.
4. **Organize & generate sharing aids**:
   ```bash
   python3 scripts/organize.py --inventory <work_dir>/inventory.json --classification <work_dir>/classification.json --dest <dest_dir> [--copy-videos]
   ```
5. **Verify**: Confirm `usable + outtakes == source photo count`, byte sizes match source, and source SD card is untouched.

## Mode 2: Curate, Grade & Social Export

Consult:
- [references/platform-specs.md](./references/platform-specs.md) for exact dimensions, aspect ratios, borders, and file-size caps.
- [references/looks-and-luts.md](./references/looks-and-luts.md) for built-in looks, LUT blending strength, and portrait/backlit tuning.

1. **Single photo or folder**:
   ```bash
   python3 scripts/grade.py --input <file_or_dir> --output <out_file_or_dir> --platform ig-feed --look portra400 --crop-y 0.25
   ```
2. **Curated multi-photo / carousel batch** (recommended for events): Write a `recipe.json` with per-photo `input`, `folder`, `output_name`, `platform`, `look`, `crop_y`, and `overrides`, then run:
   ```bash
   python3 scripts/grade.py --recipe recipe.json --output <out_dir>
   ```
   This writes `<out_dir>/batch_meta.json`.
3. **Visual QA & Showcase (mandatory)**:
   ```bash
   python3 scripts/showcase.py --meta <out_dir>/batch_meta.json --out-dir <out_dir>
   ```
   Inspect `review_01.jpg`..`review_NN.jpg` and `Before_After_Showcase.jpg`. If ANY image has a clipped head/hat, dark face, blown highlights, or harsh contrast, adjust its `recipe.json` overrides (`crop_y`, `gamma`, `lut_strength`, `contrast`, `vignette`), re-run `grade.py` and `showcase.py`, and re-inspect.
4. **Validate exports**: Verify every output matches target dimensions, has an embedded sRGB ICC profile, stays under platform size limits (`whatsapp-hd` < 1.45 MB; IG/FB < 8 MB), and leaves original photos unmodified.

## Mode 3: Interactive Darkroom Web UI

Launch the local studio so the user can fine-tune crops, LUT strengths, and tones visually with a live before/after slider:
```bash
python3 scripts/studio_ui.py --folder <photo_dir> --export-dir <out_dir>
```
Exports save directly to `<out_dir>` and record exact parameters in `<out_dir>/recipe.json`, which an agent can replay via `scripts/grade.py --recipe`.
