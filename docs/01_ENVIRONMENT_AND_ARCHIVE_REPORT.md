# 01 — Development Environment Inspection & Mandatory V7 Source Inspection Report

**Project:** Hablox v1 — Classic Habbo Hotel (2005–2006) Native Roblox Recreation  
**Branch:** `arena/41cd6fa9-hablox-v1` (base commit `4e21dbb`)  
**Date:** 2026-11-28  
**Phase:** Phase 0B Completed — Toolchain Built & V7 Decompiled Source Inspected

---

## 1. Development Environment Inspection & Installed Toolchain

### 1.1 Host & Verified Capabilities

| Capability | Status | Verified Details |
|---|---|---|
| Host OS / Hardware | Verified | Linux `6.1.158+` (`x86_64`), 2 vCPU, 3.8 GiB RAM, 20 GiB free disk |
| VCS & CLI | Verified | `git 2.39.5`, `gh 2.23.0`, `curl`, `wget`, `unzip`/`zip`, `gcc`/`g++ 12.2.0`, `make 4.3` |
| Scripting & Imaging | Verified | `python3 3.11.2`, `node v22.22.3`, `npm 10.9.8`, ImageMagick `convert 6.9.11-60` |
| **Official Luau VM** | **Installed & Verified** | Built from `github.com/luau-lang/luau` → `.tools/bin/luau` (supports require-by-string, strict types, native Luau VM execution) |
| **Official Luau Typechecker** | **Installed & Verified** | Built from `github.com/luau-lang/luau` → `.tools/bin/luau-analyze` (strict static analysis) |
| **Roblox Place Builder** | **Built (`tools/build_rbxlx.py`)** | Generates standard Rojo `default.project.json` AND directly builds a Studio-openable `.rbxlx` XML place file |
| Roblox Studio GUI / Clients | **Unavailable (Manual)** | Headless Linux sandbox cannot launch Roblox Studio or multi-client sessions; developer runs live visual & cloud-service tests using the generated `.rbxlx` or `rojo serve` |
| GitHub Release Asset CDN | Blocked (`objects.githubusercontent.com`) | Precompiled GitHub release zips redirect to `objects.githubusercontent.com` (blocked by egress policy); building official `luau`/`luau-analyze` directly from `github.com/luau-lang/luau` solved this cleanly |

---

## 2. Mandatory V7 Source Inspection Report (`Quackster/habbo_src/release7`)

Per developer authorization, `https://github.com/Quackster/habbo_src/tree/master/release7` (the Lingo decompilation of the Release 7 Shockwave client matching the `h4bbo.net` V7 archive) was acquired via sparse git checkout into `source_archive/habbo_src/release7/` (gitignored, preserved read-only).

### 2.1 Archive Integrity & Scope Summary

- **Source Repository:** `https://github.com/Quackster/habbo_src` (branch `master`, path `release7/`)
- **Total Cast Directories Inspected:** **55**
- **Total Decompiled Lingo Script Files:** **389** (`1,811,935` bytes)
- **What IS Present:** Complete decompiled Lingo client architecture (`fuse_client`, `habbo`, `hh_room`, `hh_room_private`, `hh_furni_items`, `hh_shared`, `hh_interface`, `hh_navigator`, `hh_messenger`, `hh_cat_code`, `hh_purse`, `hh_club`, `hh_games`, `hh_photo`, `hh_registrat`, all 18 regional `hh_entry_*` casts, and 16 public room casts including `hh_room_pool`, `hh_room_terrace`, `hh_room_park`, `hh_room_lobby`, `hh_room_floorlobbies`, `hh_room_picnic`, `hh_room_bar`, `hh_room_cinema`, `hh_room_disco`, `hh_room_gamehall`, `hh_room_hallway`, `hh_room_space_cafe`, `hh_room_theater*`).
- **What IS NOT Present in the Text Decompilation (Missing Resources Register):**
  1. Binary Shockwave `.cct`/`.dcr` bitmap members (`BITD`, `CLUT` palettes, `CASt` `regPoint` binary blobs) — only decompiled `.ls` Lingo scripts exist in `Quackster/habbo_src`.
  2. External plain-text gamedata files (`external_variables.txt`, `external_texts.txt`, `figuredata.txt`) and `.room` / `.props` / `.window` field text members.
  3. Emulator SQL/flat-file item catalog & database dumps.
  - **Engineering Resolution:** Every core algorithm, formula, coordinate convention, depth offset, animation cadence, figure string format, wall shading rule, and UI window behavior is extracted **directly** from the verified V7 Lingo scripts below. For visual graphics, our engine is strictly **asset-manifest driven** (`AssetManifest.luau`) and ships with crisp pixel-exact built-in isometric tile/wall/avatar/furniture rendering for immediate visual fidelity + Studio playtesting, while supporting zero-code drop-in replacement with cleared/original `≤1024×1024` pixel-art sprite atlases (`rbxassetid://...`) whenever uploaded.

### 2.2 Complete Directory & Technical Resource Inventory

| Cast Directory | Files | Bytes | Related Game System | Historical Relevance |
|---|---:|---:|---|---|
| `hh_room` | 79 | 403,955 | Room geometry, avatars (`Human Class EX`), furni (`Active/Passive/Item Object`), chat bubbles (`Balloon Manager`), trading (`Safe Trader`), hand (`Container Hand`), doorbell, ignore list, hiliter, 40+ interactive furni classes | **Core V7 (2005)** |
| `fuse_client` | 70 | 278,859 | Core engine APIs (windowing, sprites, visualizer, layout parser, networking, threads, timeouts) | **Core V7 (2005)** |
| `hh_shared` | 18 | 119,469 | `Figure System Class` (25-digit figure codec), `Human Template`, `Bodypart Template`, login, Hobba tools | **Core V7 (2005)** |
| `hh_cat_code` | 10 | 102,976 | Catalogue interface/handler, product preview, Plasto/Spaces/Trophies/Pets pages | **Core V7 (2005)** |
| `hh_registrat` | 3 | 81,976 | Registration & avatar look builder | **Core V7 (2005)** |
| `hh_room_pool` | 17 | 70,493 | Habbo Lido / Diving / Swimmers | **Core V7 Public Space** |
| `hh_navigator` | 4 | 70,141 | Navigator window, public/guest room lists, room creation | **Core V7 (2005)** |
| `hh_messenger` | 5 | 57,487 | Classic Console, buddy list, friend rendering, PMs | **Core V7 (2005)** |
| `hh_games` | 6 | 49,441 | Wobble Squabble / classic games | **Core V7 (2005)** |
| `hh_purse` | 4 | 32,486 | Credits Purse UI & transaction display | **Core V7 (2005)** |
| `hh_room_terrace` | 10 | 30,685 | Sun Terrace public space | **Core V7 Public Space** |
| `hh_paalu` | 13 | 26,109 | Wobble Squabble diving/balance game | **Core V7 Public Space** |
| `hh_entry_*` (18 locales) | 92 | 380,451 | Regional Hotel View entry screens (`uk`, `us`, `fi`, `ca`, etc.) | **Core V7 (2005)** |
| `hh_room_*` (other 14 spaces) | 28 | 28,238 | Lobby, Bar, Cinema, Disco, Hallway, Park, Picnic, Space Cafe, Theater, Floor Lobbies | **Core V7 Public Spaces** |
| `hh_kiosk_room` | 4 | 18,010 | Kiosk / Drink dispenser bots | **Core V7 (2005)** |
| `hh_photo` | 4 | 17,977 | Classic Habbo Camera | **Core V7 (2005)** |
| `hh_interface` | 3 | 8,977 | Shared dialog threads & interface controls | **Core V7 (2005)** |
| `hh_club` | 3 | 8,623 | Habbo Club subscription & perks | **Core V7 (2005)** |
| `hh_room_private` | 4 | 5,278 | `Private Room Engine Class` (wallpaper/floor tinting, wall doors) | **Core V7 (2005)** |
| `hh_furni_items` | 1 | 640 | `Item Data Class` | **Core V7 (2005)** |
| `habbo` | 3 | 324 | Main movie initialization & frame loop | **Core V7 (2005)** |
| `hh_patch_jp` | 6 | 16,683 | Regional JP patch | Locale-specific (exclude) |

### 2.3 Verified V7 Technical Specifications Extracted Directly From Lingo Source

Every parameter below was directly verified by inspecting the decompiled `.ls` scripts:

1. **Isometric Projection (`hh_room/Cast External ParentScript 7 - Room Geometry Class.ls`):**
   - `tLocH = ((tLocX - tLocY) * (pXFactor * 0.5)) + pXOffset`
   - `tLocV = ((tLocY + tLocX) * pYFactor * 0.5) + pYOffset - (tHeight * pHFactor)`
   - `tlocz = (1000 * (tLocX + tLocY + 1)) + pZOffset`
   - Standard large scale: `pXFactor = 64`, `pYFactor = 32`, `pHFactor = 32`; small scale: `32 / 16 / 16`.
2. **Heightmap Character Encoding (`Room Geometry Class.ls` `loadHeightMap`):**
   - `'x'` → Void tile (`200000` in heightmap & placemap).
   - `'y'` → Height `0`, unplaceable (`100000` in placemap — reserved/door tile).
   - `'A'..'H'` (ASCII `65..72`) → Height `0..7`, unplaceable (`100000` in placemap — stairs/non-placeable elevated tiles).
   - `'0'..'9'` → Floor height `0..9`, placeable (`0` in placemap).
3. **Avatar Geometry, Mirroring & Layer Order (`hh_room/Cast External ParentScript 12 - Human Class EX.ls`):**
   - Walk cadence: `pMoveTime = 500` ms per tile (exact 2 tiles/sec).
   - Mirror lookup: `pFlipList = [0, 1, 2, 3, 2, 1, 0, 7]` (directions `4, 5, 6` mirror `2, 1, 0`).
   - Canvas sizes: `#std = [64, 102, 32, -10]`, `#lay = [89, 102, 32, -8]`.
   - Shadow opacity: `pShadowSpr.blend = 16` (`ImageTransparency = 0.84`).
   - Bright white clamp: colors with `R + G + B > 238 * 3` clamp to `#EEEEEE` (preserving Ink 41 white-key transparency).
   - Sitting height offset: `pRestingHeight = sitHeight - 1.0`.
   - Dynamic layer ordering (`arrangeParts`): `sh`/`lg` swap on `sit`/`lay` except dirs `0, 6`; right arm (`ri`, `rh`, `rs`) moves behind body at `dir = 7` or when drinking at `dir = 0, 6`; left arm (`li`, `lh`, `ls`) moves forward at `dir = 3`.
4. **25-Digit Figure String Format (`hh_shared/Cast External ParentScript 32 - Figure System Class.ls`):**
   - Exact canonical part order: **`["hr", "hd", "lg", "sh", "ch"]`** (5 parts × (3-digit zero-padded setId + 2-digit zero-padded colorId) = 25 digits).
5. **Private Room Wall & Floor Shading (`hh_room_private/Cast External ParentScript 124 - Private Room Engine Class.ls`):**
   - Default wallpaper `"201"`, default floor `"203"`.
   - Left wall RGB = `RightWallRGB - RGB(16, 16, 16)` (exact classic lighting contrast!).
   - Floor sprites sit at `locZ - 1,000,000`, wall sprites at `locZ - 975`.
6. **Furniture Multi-Layer & Depth Rules (`hh_room/Cast External ParentScript 18 - Active Object Class.ls`):**
   - Layers named `a, b, c...` with per-layer `.props[#ink]`, `[#blend]`, `[#zshift][dir]`, `[#locshift][dir]`.
   - Depth in 64px scale (`pCorrectLocZ = 1`): `locZ = screenZ + (locH * 1000) + zShift + layerAdjust - 1`.
   - Shadows (`_sd`) at `zShift = -4000`, `blend = 20` (`ImageTransparency = 0.80`).
   - Ghost preview (`ghostObject`): `blend = 35` (`ImageTransparency = 0.65`), shadow hidden.
   - Roller slide cadence: `pSlideTimePerTile = 500` ms.
7. **Chat Bubbles (`hh_room/Cast External ParentScript 22 - Balloon Manager.ls`):**
   - 6 visible bubble slots (`pMaxBalloons = 6 + 1`), upward scroll step `3 px`, vertical spacing `21 px`, auto-scroll interval `4000 ms`.
   - Bubble tint derived directly from speaker's shirt (`ch`) color (darkened 10% if `R+G+B >= 600`).
   - Styles: `CHAT` = plain, `SHOUT` = bold, `WHISPER` = italic, sender name always bold + `:`.
   - Pulse indicator travels vertically from avatar head (`hd`) to newly spawned bubble.

### 2.4 Usage & Licensing Governance

- Decompiled V7 Lingo scripts in `source_archive/` are kept strictly out of Git (`.gitignore`) and used as **technical specification and historical reference** to faithfully re-engineer native Luau systems for Roblox.
- No copyrighted Sulake bitmap textures are shipped in this repository. All rendering uses our clean manifest-driven `AssetManifest.luau` with pixel-exact built-in procedural rendering and drop-in support for developer-cleared `≤1024×1024` sprite atlases.
