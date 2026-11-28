# Milestone 1 Completion & Verification Report — Foundation and Engine

**Project:** Hablox v1 — Classic Habbo Hotel (2005–2006) Native Roblox Recreation  
**Branch:** `arena/41cd6fa9-hablox-v1`  
**Date:** 2026-11-28  
**Milestone Status:** **Implemented & Automated-Verified** *(Live Roblox Studio visual playtest pending manual Studio launch by developer)*

---

## 1. Summary of What Was Completed

### Phase 0B — Toolchain & V7 Source Inspection
- Built official Roblox **`luau`** VM and **`luau-analyze`** strict typechecker from `github.com/luau-lang/luau` (`.tools/bin/`).
- Acquired and inspected all **389 decompiled Lingo scripts across 55 cast directories** (`1,811,935` bytes) from `Quackster/habbo_src/release7`.
- Extracted exact verified Shockwave V7 constants and rules directly into `src/shared/Config/Constants.luau` and `docs/01_ENVIRONMENT_AND_ARCHIVE_REPORT.md` (projection math, heightmap encoding `'x'`/`'y'`/`'A'..'H'`/`'0'..'9'`, `500 ms` walk cadence, `pFlipList = [0,1,2,3,2,1,0,7]`, exact 25-digit figure part order `["hr","hd","lg","sh","ch"]`, Ink 41 `#EEEEEE` white clamp, `-16 RGB` left wall shading, avatar shadow transparency `0.84`).

### Milestone 1 — Foundation and Engine
- **Project Scaffold & Build Pipeline:**
  - `default.project.json` (Rojo 7 layout), `selene.toml`, `stylua.toml`, `.gitignore`.
  - `tools/build_rbxlx.py` (compiles `src/` directly into Studio-openable `workspace_processed/hablox-v1-m1.rbxlx`).
  - `tools/verify_m1.py` (single-command CI verifier: strict typecheck + syntax check + Luau test suite + `.rbxlx` build + full DataModel `require()` resolution check).
- **Shared Core (`src/shared/` — 14 strict Luau modules):**
  - `Config/Constants.luau`, `Config/RoomModels.luau` (`model_a`, `model_b`, `model_c`, `model_d` split-level stairs), `Config/AssetManifest.luau`.
  - `Isometric/IsoCoord.luau` (unified grid↔stage projection, exact diamond hit-test, multi-elevation front-to-back `pickTile`, 8 directions, V7 mirroring, footprint rotation).
  - `Isometric/DepthSortEngine.luau` (global ZIndex bands + 3D AABB topological painter's-order sorter with per-layer `zShift` and deterministic tie-breaking).
  - `Room/HeightmapParser.luau`, `Room/RoomGeometry.luau` (V7 heightmap decoding, exposed floor slabs, stair risers, wall & doorway cutout detection, stage bounds).
  - `Navigation/OccupancyGrid.luau`, `Navigation/Pathfinder.luau` (binary min-heap 8-dir A*, diagonal corner-cutting prevention, step-up/down limits, destination-only seats, multi-avatar door overlap).
  - `Avatar/FigureCodec.luau` (exact V7 25-digit codec & Ink 41 white clamp).
  - `Net/PacketSchemas.luau`, `Util/Signal.luau`, `Util/TableUtil.luau`, `Util/UUID.luau`.
- **Server Authority (`src/server/` — 5 Luau scripts):**
  - `Security/Validator.luau`, `Security/RateLimiter.luau`.
  - `Room/RoomState.luau`, `Room/RoomManager.luau`, `Main.server.luau` (disables `CharacterAutoLoads`, spawns 4 classic test rooms, runs authoritative 500 ms V7 walk ticks, validates & rate-limits all client requests).
- **Client 2D Pixel-Exact Engine (`src/client/` — 8 Luau scripts):**
  - `Render/SpritePool.luau` (`ResampleMode.Pixelated` enforced, zero-GC recycling, telemetry counters).
  - `Render/CameraController.luau` (integer pixel panning, auto-centering, crisp `1×`/`2×` integer zoom).
  - `Render/FloorWallView.luau` (supports uploaded atlases + pixel-exact built-in 2:1 dimetric tiles, bevelled slabs, stair risers, V7-shaded walls, doorway alcove, and V7 hover hiliter).
  - `Avatar/AvatarView.luau` (pixel-art 8-directional avatar with V7 shadow, 12 FPS 4-frame walk cycle, smooth 60 FPS interpolation, Ink 41 figure colors, nameplate).
  - `Render/RoomRenderer.luau`, `Input/RoomInputController.luau` (click-to-walk, drag-to-pan, zoom toggle, room switcher, live perf baseline HUD), `Net/ClientNet.luau`, `Main.client.luau`.

---

## 2. Verification Results & Defects Caught During Testing

All automated checks were executed via `python3 tools/verify_m1.py`:

| Verification Gate | Result | Evidence |
|---|---|---|
| Official `luau-analyze` (strict mode, 20 pure Luau files) | **PASS** | 0 type errors |
| Official `luau-analyze` syntax check (all 27 `src/` scripts) | **PASS** | 0 syntax errors |
| Automated Luau VM Test Suite (`tests/run_tests.luau`) | **PASS (20/20)** | 20 passed, 0 failed |
| Depth-Sort Performance Benchmark (150 entities) | **PASS** | **1.31–1.71 ms** per full topological solve |
| Studio `.rbxlx` Place Generation | **PASS** | `workspace_processed/hablox-v1-m1.rbxlx` (156,079 bytes, 27 scripts, valid XML) |
| Independent DataModel `require()` Graph Verification | **PASS** | **47/47** `require()` calls resolve cleanly in the built Roblox DataModel |

### Real Defects Caught & Corrected Before Sign-Off
1. **`Model D` Elevated Door Height Encoding (`src/shared/Config/RoomModels.luau`):**
   - *Caught by:* `RoomManager` automated simulation test (`expected z=2, got 0`).
   - *Root Cause:* Used V7 `'y'` (height 0, non-placeable) instead of V7 `'C'` (height 2, non-placeable) on `model_d`'s elevated doorway, which would have trapped avatars at the door behind a 2.0-unit step!
   - *Fix & Regression Guard:* Updated `model_d` doorway to `'C'` and added an automated invariant asserting every model's door tile matches `model.doorZ`, is non-placeable, and allows stepping directly into the room interior.
2. **Broken Relative `require` Path in `AvatarView.luau`:**
   - *Caught by:* Independent `.rbxlx` DataModel `require()` verifier.
   - *Root Cause:* `AvatarView.luau` referenced `script.Parent.SpritePool` instead of `script.Parent.Parent.Render.SpritePool`.
   - *Fix:* Corrected to `script.Parent.Parent.Render.SpritePool` and re-verified 47/47 DataModel references cleanly.

---

## 3. Remaining Limitations & Manual Studio Verification Checklist

Because this sandbox is headless Linux without Roblox Studio:
- **Live visual rendering & Roblox Play Solo** have **not** been visually observed inside Roblox Studio yet (`Requires Studio verification`).
- **Uploaded PNG Sprite Atlases (`AssetManifest.luau`)** are currently in `PROCEDURAL_FALLBACK` mode until cleared/original `≤1024×1024` sprite sheets are uploaded to Roblox.

### Developer Studio Verification Steps (Milestone 1)
1. Open `workspace_processed/hablox-v1-m1.rbxlx` in Roblox Studio (or run `rojo serve` against `default.project.json`).
2. Press **Play (F5)** (or **Test → Local Server → 2 Players**):
   - Confirm no default 3D Roblox character/CoreGui appears and `Model A` renders cleanly in pixel-exact 2:1 isometric projection.
   - Hover tiles to verify the cyan-white V7 hiliter tracks accurately; click tiles to walk smoothly along A* paths at 500 ms/tile.
   - Click **M-D** on the bottom bar to enter `Model D (Split-Level Stairs)`: verify raised `z=2` doorway, stairs risers, front-to-back tile picking, and climbing up/down stairs.
   - Test **Drag-to-Pan**, **Zoom: 1x/2x**, and **Center** buttons; check Output window for zero errors and verify the top-left HUD reports `60 FPS` and low Lua frame time.
