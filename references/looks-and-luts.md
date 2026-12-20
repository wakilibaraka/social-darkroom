# Looks, Open-Source LUTs & Per-Photo Tuning

## Built-In Looks (`--look`)

All LUTs are bundled in `resources/luts/` (MIT / CC BY 4.0 — see `resources/LICENSES.md`) and blended subtly so skin tones remain natural.

| Look | `.cube` LUT | Default Strength | Grain | Vignette | Best For |
| :--- | :--- | ---: | ---: | ---: | :--- |
| `editorial` | *(none — FFmpeg EQ/curves)* | — | 0 | 0.00 | Clean documentary, speakers, indoor events, banners |
| `portra400` | `kodak_portra_400.cube` | 48% | 3 | 0.00 | Warm portraits, families, golden skin tones, flowers |
| `fuji400h` | `fuji_400h.cube` | 48% | 3 | 0.00 | Bright airy daylight, outdoor candids, cool-green balance |
| `classic_chrome` | `fuji_xtrans_iii_classic_chrome.cube` | 52% | 3 | 0.10 | Architecture, street facades, muted documentary color |
| `kodachrome64` | `kodak_kodachrome_64.cube` | 46% | 3 | 0.08 | Rich classic reds/blues, sunny travel shots |
| `slay_portrait` | `slay-05-portrait.cube` | 45% | 2 | 0.08 | Soft modern portrait polish |
| `moody_amber` | `slay-01-amber.cube` | 50% | 4 | 0.22 | Rainy streets, fairy lights, warm moody interiors |
| `moody_chrome` | `fuji_xtrans_iii_classic_chrome.cube` | 58% | 4 | 0.22 | Wet cobblestones, minimalist details, dramatic contrast |

## Practical Per-Photo Overrides
- **Portrait crop (`crop_y`)**: For vertical `2:3 → 4:5` crops (which remove ~16.7% height), start at `0.20–0.30` so heads, hats, and headroom stay intact. Use `0.50` for architecture/details. Adjust toward `0.55–0.65` if bottom text or faces in the foreground get clipped.
- **Backlit / blown windows**: Keep `highlight_rolloff: true`; reduce `gamma` slightly (`0.95–0.98`) and `brightness` (`-0.015`) if white dresses, skies, or bouquets lose texture.
- **Underexposed candid**: Lift `gamma` (`1.35–1.60`) and `contrast` (`1.08–1.14`) so blacks stay rich instead of milky.
- **Strong LUTs**: Avoid `lut_strength > 0.65` on human portraits; stay in `0.38–0.55`.
- **Custom LUTs**: Pass `--lut /path/to/your.cube` (or `"lut"` in `recipe.json`) to grade with any third-party `.cube` LUT. `grade.py` copies it to a temp directory before calling `ffmpeg`, so spaces/colons in paths never fail.

## Recipe JSON Format (`scripts/grade.py --recipe`)

```json
{
  "defaults": {
    "platform": "ig-feed",
    "border": "auto"
  },
  "items": [
    {
      "input": "/path/to/photo1.JPG",
      "folder": "Carousel_01",
      "output_name": "01_alley.jpg",
      "look": "moody_amber",
      "crop_y": 0.55,
      "overrides": { "gamma": 1.02, "vignette": 0.16 }
    }
  ]
}
```
