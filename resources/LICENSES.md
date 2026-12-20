# Third-Party Engine & Open-Source LUT Licenses

This document attributes the third-party imaging engine and open-source `.cube` 3D LUT files used by `social-darkroom`. All `.cube` files in `resources/luts/` can also be copied directly onto a camera SD card (e.g., Lumix S5 II **Real-Time LUT**) for in-camera shooting.

## FluidGroup/Brightroom (MIT License)
- Repository: https://github.com/FluidGroup/Brightroom
- Used in: `macos/` (`Social Darkroom.app`, via SwiftPM `BrightroomParametric` `6.3.1+`)
- Role: Core Image + Metal non-destructive image processing pipeline.

## YahiaAngelo/Film-Luts (MIT License)
- Repository: https://github.com/YahiaAngelo/Film-Luts
- Bundled files:
  - `kodak_portra_400.cube`
  - `fuji_400h.cube`
  - `fuji_xtrans_iii_classic_chrome.cube`
  - `kodak_kodachrome_64.cube`
- Upstream origin: Derived from open-source G'MIC film emulation styles (Pat David / G'MIC community) and converted to 3D `.cube` format by YahiaAngelo.

## slaycamera/luts (CC BY 4.0)
- Repository: https://github.com/slaycamera/luts
- Bundled files:
  - `slay-01-amber.cube`
  - `slay-05-portrait.cube`
- License: Creative Commons Attribution 4.0 International — https://creativecommons.org/licenses/by/4.0/
