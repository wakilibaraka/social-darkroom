# Mode 1: Ingest & Dual-View Organization Guide

## Core Safety & Storage Rules
- **SD card is strictly read-only**: Never delete, move, or modify files on the source camera card.
- **Zero-space dual view on macOS APFS**: Copy each usable photo once from source into `Photos/By_Time/`, then mirror it into `Photos/By_Person_and_Group/` via `cp -c -p` (`organize.py` handles this automatically and falls back to normal copy on non-APFS filesystems).
- **Video timezone**: Camera `creation_time` metadata is UTC (`Z`), whereas photo EXIF `DateTimeOriginal` is local camera time. `media_io.read_video_metadata` converts video timestamps to local time automatically.

## `classification.json` Schema

Every photo listed in `inventory.json` must have a matching entry in `classification.json`:

```json
[
  {
    "orig_name": "IMG_0001.JPG",
    "is_outtake": false,
    "outtake_reason": "",
    "time_folder": "01_0937-1000_Arrival",
    "person_group_bucket": "Groups",
    "person_group_folder": "Group_01_Two_People_Entrance",
    "content_slug": "two_people_entrance",
    "notes": ""
  },
  {
    "orig_name": "IMG_0002.JPG",
    "is_outtake": true,
    "outtake_reason": "severe_defocus_accidental_shot",
    "time_folder": "_Outtakes",
    "person_group_bucket": "",
    "person_group_folder": "",
    "content_slug": "defocus_accidental",
    "notes": "severe_defocus_accidental_shot"
  }
]
```

Valid `person_group_bucket` values for usable photos: `Individuals`, `Groups`, `Scenes_and_Event`.

## Outtake Policy
Only put **obviously unusable** shots in `_Outtakes/` (severe motion blur, completely out-of-focus accidental presses, pitch-black/lens-cap frames, completely blocked frames). Keep usable burst variations and recoverable dark shots in the main folders.

## Cross-Time Deduplication Pass
Before running `organize.py`, inspect representative thumbnails of every proposed `Person_*` and `Group_*` folder side-by-side. Merge folders showing the same person or group captured at different times of day (e.g., morning stage + lunch + afternoon).
