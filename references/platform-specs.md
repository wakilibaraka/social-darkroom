# Social Platform Export Specifications

All exports from `scripts/grade.py` embed an authentic **sRGB ICC profile** to avoid washed-out or shifted colors after platform re-compression. Grading runs at `2×` target resolution through FFmpeg, then downscales via Lanczos with subtle post-resize sharpening (`UnsharpMask` radius `0.8`, percent `45`, threshold `3`).

| `--platform` | Output Dimensions | Ratio | Framing (`--border auto`) | Quality / Size Target | Notes |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `ig-feed` | `1080 × 1350` | `4:5` | Smart crop vertical; `#FFFFFF` border (`40px`) horizontal | q92, 4:4:4 (`<2 MB`) | Safest universal Instagram feed & API carousel spec |
| `ig-grid` | `1080 × 1440` | `3:4` | Smart crop vertical; `#FFFFFF` border (`40px`) horizontal | q92, 4:4:4 (`<2 MB`) | Matches Instagram's native 3:4 profile grid (in-app upload) |
| `ig-crop` | `1080 × 1350` | `4:5` | Edge-to-edge smart crop for both vertical & horizontal | q92, 4:4:4 (`<2 MB`) | Use when user prefers no white borders |
| `ig-story` | `1080 × 1920` | `9:16` | Smart crop vertical; `#FFFFFF` border (`36px`) horizontal | q92, 4:4:4 (`<2 MB`) | Keep text out of top ~14% and bottom ~20% UI zones |
| `fb-feed` | `1080 × 1350` (vert) / `2048px` wide (horiz) | `4:5` / native | No border | q92, 4:4:4 | Maximizes Facebook mobile feed space & crispness |
| `fb-album` | `2048px` long edge | native | No border | q92, 4:4:4 | High-res Facebook album upload |
| `fb-story` | `1080 × 1920` | `9:16` | Same as `ig-story` | q92, 4:4:4 | Full-screen Story format |
| `fb-cover` | `1640 × 624` | `~2.63:1` | Smart crop (`crop_y` / `crop_x`) | q92, 4:4:4 | 2× retina Facebook cover (`851×315` aspect) |
| `whatsapp-hd` | `2048px` long edge | native | No border | Adaptive q88→q76 (`<1.45 MB`) | Survives WhatsApp & Telegram HD compression cleanly |
| `x-post` | `2048px` long edge | native | No border | q92, 4:4:4 | Crisp upload for X / Twitter timelines |
| `threads` | `1080 × 1440` | `3:4` | Smart crop vertical; `#FFFFFF` border (`40px`) horizontal | q92, 4:4:4 | Tall mobile framing for Threads posts |

## Border Override
Pass `--border auto|white|none` to force white gallery borders on all shots or disable borders completely. White borders are always applied *after* color grading, grain, and vignette so they stay pure `#FFFFFF`.
