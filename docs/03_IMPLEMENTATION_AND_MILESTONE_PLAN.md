# 03 — Six-Milestone Implementation Plan, Testing Strategy & Acceptance Criteria

**Project:** Hablox v1 — Classic Habbo Hotel (2005–2006) Native Roblox Recreation  
**Execution Policy:** Strict sequential progression. No milestone may begin until its dependencies pass automated and documented verification. Quality overrides speed.

---

## Pre-Milestone Gate (Phase 0B — Archive Acquisition & Toolchain Setup)

Before writing Milestone 1 game code:
1. **Receive Mandatory V7 Archive** from developer (or obtain explicit developer directive if proceeding with a clean-room asset manifest while awaiting archive delivery).
2. **Execute Archive Inspection Pipeline (`tools/archive_inspector.py`, `tools/cct_extractor.py`)** and complete all 10 deliverables of Section 2.6:
   - Archive inspection report, file/directory inventory, asset inventory, technical resource inventory, conversion strategy, historical compatibility report, asset-to-system mapping, licensing review, missing-resource register, and discrepancy register.
3. **Install Local Verification Toolchain** (from verified allowlisted hosts):
   - `rojo` (build/sync), `lune` (automated Luau test runner), `luau-analyze` (strict type checking), `selene` (linter), `stylua` (formatter), Python `Pillow` (pixel-exact sprite extraction & `≤1024×1024` atlas packing).

---

## Milestone 1 — Foundation and Engine

### Objective
Establish the complete Rojo project scaffold, modular architecture, pixel-exact 2D `ScreenGui` renderer, unified isometric coordinate & depth-sorting engines, tile navigation, camera panning, and basic avatar movement.

### Deliverables
- Rojo project (`default.project.json`), linting (`selene.toml`), formatting (`stylua.toml`), and automated `lune` test harness (`tests/run_tests.luau`).
- `IsoCoord.luau` (grid↔screen projection, inverse diamond picking across elevations, 8 directions).
- `HeightmapParser.luau` & `RoomGeometry.luau` (classic `model_a`–`model_d` test rooms including stairs/elevation).
- `DepthSortEngine.luau` (global ZIndex bands + topological 3D AABB painter's-order sorter).
- `OccupancyGrid.luau` & `Pathfinder.luau` (8-directional A* with diagonal corner rules and step-height limits).
- `SpritePool.luau`, `CameraController.luau`, `RoomRenderer.luau`, `FloorWallView.luau` (integer-scaled pixel-art rendering with `ResampleMode.Pixelated`).
- `AvatarSim.luau` (server-authoritative 500 ms tile-step loop) & initial `AvatarView.luau` (pixel-art avatar sprite rendering + smooth client interpolation).
- Asset ingestion foundation (`tools/atlas_packer.py` + `AssetManifest.luau`).
- Baseline performance instrumentation (frame time, active `ImageLabel` count, dirty-sort latency).

### Verification & Acceptance Criteria
- **Automated (Lune):**
  - Round-trip mathematical precision tests for `IsoCoord` across `(x, y, z)` and both scales (`64`, `32`).
  - Multi-elevation tile picking tests verifying elevated tiles occlude lower tiles behind them.
  - A* pathfinding tests covering obstacles, diagonal corner blocking, stairs, and unreachable destinations.
  - Topological depth-sort tests covering multi-tile overlapping entities and stacked elevations with deterministic ordering.
  - `luau-analyze` and `selene` pass with zero errors.
- **Manual Studio Verification:**
  - Player joins test place, sees a crisp pixel-exact isometric room (`model_a` + stair test room), clicks any walkable tile to walk smoothly along A* path, pans camera with integer pixel snapping, and renders pixel-art avatar with accurate depth behind walls/raised tiles.
  - Performance baseline logged (target: `< 4 ms` Lua frame script time at 60 FPS).

---

## Milestone 2 — Core Habbo Experience

### Objective
Build the authentic 2005–2006 avatar system, social communication, room transitions, and classic Shockwave floating window UI framework.

### Deliverables
- **Avatar System:** 25-digit V7 `FigureCodec.luau`, full layered `AvatarCompositor.luau` (Ink 41 `ImageColor3` tinting, mirroring for dirs `4–6`), 12 FPS `AvatarAnimator.luau` (`std`, `wlk`, `sit`, `lay`, `wav`, `spk`, `crr`/`drk`, `dance`, gestures, independent head turning), Wardrobe / Change Look UI, nameplates & Info Stand (bottom-right selected Habbo card with motto & visible badge).
- **Classic Interface Framework:** `ClassicTheme.luau`, `WindowManager.luau` (draggable, Z-ordered focus, minimize/close, screen bounds clamping), `HotelView.luau`, bottom `Toolbar.luau`, `NavigatorWindow.luau` (Public Spaces & Guest Rooms tabs, capacity bars), `RoomInfoWindow.luau`, `ChatBar.luau` (Say / Shout / Whisper).
- **Communication:** `TextChatService`-backed `ChatService.luau` (per-room `TextChannel`, whisper routing, ignore list enforcement) driving classic upward-scrolling `ChatBubbles.luau` (white normal, bold shout, grey italic whisper).
- **Room Lifecycle:** Room entry/exit, click-door-to-leave, public rooms & private rooms on server, multi-player synchronization of avatar appearance, movement, posture, actions, and chat.

### Verification & Acceptance Criteria
- **Automated (Lune):** 25-digit figure encode/decode/validation tests (valid, malformed, HC-gated), animation state transition tests, window Z-order & bounds tests, chat rate-limit & ignore-filter logic tests.
- **Manual Multi-Client Studio Verification (≥2 clients):** Multiple players enter the same room, customize looks, see synchronized outfits/directions/animations, speak/shout/whisper with classic rising speech bubbles filtered by `TextChatService`, navigate between public and private rooms, and manipulate classic UI windows without focus/input leaks.

---

## Milestone 3 — Furniture and Room Building

### Objective
Implement the complete data-driven furniture framework, catalogue, inventory ("The Hand"), placement/rotation/stacking/multi-tile engine, floor/wall customization, and persistent room building.

### Deliverables
- **Furniture Engine:** `FurnitureDefs.luau` (populated from V7 inventory/manifest), multi-layer `FurnitureView.luau` (with backrest/front `zShift` splits around seated avatars, shadows, wall-item anchoring), `FurnitureAnimator.luau`, `PlacementPreview.luau` (V7 moving-furniture shadow & validity indicator).
- **Placement & Interactions:** Server-authoritative `FurnitureService.luau` & `PlacementRules.luau` (placement, move, pickup, rotation, stacking, multi-tile footprints, wall placement, door/stairs protection) and `InteractionService.luau` (chairs/sofas sit, beds lay, gates/doors toggle walkability, lamps/toggles, vending machines giving hand items, dice, sticky notes, room teleporters).
- **Room Building & Persistence:** `InventoryWindow.luau` (classic Hand with V8 pagination & controls), `CatalogueWindow.luau` (categories, previews, buy flow), Floor & Wallpaper customization, Room Creation wizard (classic models `model_a`–`model_n`), Room Ownership & Rights validation, persistent `Room_<roomId>` saving/loading via `DataStoreAdapter.luau`.

### Verification & Acceptance Criteria
- **Automated (Lune):** Exhaustive `PlacementRules` tests (1×1, 2×1, 2×2, 3×1 rotations, stacking valid/invalid, height caps, door blocking, stair straddling, unauthorized actor rejection, seat/bed occupancy), room snapshot serialization round-trip tests.
- **Manual Studio Verification:** Player creates a room, purchases furniture, places/rotates/stacks multi-tile items and wall posters, sits on chairs (verifying backrest behind avatar and armrest in front), customizes floor & wallpaper, leaves and rejoins (including full server restart) with 100% faithful room state restoration.

---

## Milestone 4 — Multiplayer, Social and Economy

### Objective
Deliver production-grade cross-server multiplayer scaling, persistent profiles, secure economy & atomic trading, friends/console messaging, and room access controls.

### Deliverables
- **Persistence & Locking:** Versioned `Player_<userId>` & `Room_<roomId>` schemas, `SessionLock.luau` (atomic `UpdateAsync` locking + heartbeat + pre-teleport unlock + `BindToClose`), `Migrations.luau`, retry/backoff error handling.
- **Economy & Trading:** `EconomyService.luau` (credits ledger + transaction audit), `TradeService.luau` (two-phase same-server atomic trade with 3-second anti-scam confirmation, single-owner UUID conservation, disconnect rollback), `TradeWindow.luau`.
- **Social Systems:** `FriendService.luau` (requests, accept/decline/remove, 100-friend cap), `ConsoleWindow.luau` (classic Habbo Console with online presence, follow-to-room, cross-server PMs), `RoomPermissions.luau` (open/doorbell/password, rights list, kick/ban, V8 room queue).
- **Cross-Server Infrastructure:** `RoomDirectory.luau` (MemoryStoreHashMap with TTL + server-side cache), atomic `RoomHostLocks` (preventing split-brain rooms), `TeleportManager.luau` (`ReserveServer` + single-use MemoryStore arrival tokens), `MessagingBus.luau` (sharded topics for presence/PM alerts/doorbells).
- **Security Hardening:** Full remote input validation (`Validator.luau`), per-action token-bucket rate limiting (`RateLimiter.luau`), unauthorized-action audit logging.

### Verification & Acceptance Criteria
- **Automated (Lune):** Trade atomicity & anti-duplication fuzz tests (simultaneous accept/modify, disconnect mid-commit, duplicate item injection attempts, negative credits, rapid double-buy), session-lock contention simulation tests, validator fuzz tests on malformed packets.
- **Manual Multi-Server / Published Experience Verification:** Players persist profiles/credits/inventories across disconnects; two players complete and cancel trades with zero duplication; players discover and teleport into rooms hosted on separate Roblox server instances via Navigator and Console Follow; doorbell/password/rights/kicks enforce server authority; unauthorized client remote invocations are rejected and logged.

---

## Milestone 5 — Historical Fidelity and Content

### Objective
Elevate visual, acoustic, and content authenticity to convincingly recreate 2005–2006 Habbo Hotel.

### Deliverables
- Historically appropriate 2005–2006 furniture lines (Mode, Area, Iced, Candy, Lodge, Plasto, Rares/classics per verified V7 inventory & cleared asset manifest).
- Iconic classic public spaces (e.g., Welcome Lounge, Cafe, Lido/Hallway equivalents) with authentic room layouts, public furniture, and NPC/drink dispensers.
- Expanded 2005–2006 avatar wardrobe sets, badges, and classic dances/gestures.
- Classic sound effects (`SoundController.luau`: console message beep, doorbell chime, cash register/credits sound, furni placement click, camera/UI clicks).
- Visual polish pass: exact bevelled pixel borders, classic room loading transition, classic Hotel View atmosphere, extensible hooks for achievements, collectibles, and communities/groups.
- **Formal Visual Comparison Report** side-by-side against verified 2005–2006 historical references and the V7 archive.

### Verification & Acceptance Criteria
- Side-by-side historical fidelity checklist completed with every intentional deviation documented in `docs/HISTORICAL_DISCREPANCY_REGISTER.md`.
- Zero unintended post-2006 visual/feature regressions.
- Full end-to-end social gameplay loop verified across public and private rooms.

---

## Milestone 6 — Comprehensive Testing and Discrepancy Correction (Mandatory)

### Objective
Systematically stress-test every subsystem under normal, boundary, adversarial, and failure conditions; diagnose root causes; fix defects; and re-verify before final sign-off.

### Mandatory Test Matrix (All 25 Areas from Section 6)
1. Rendering fidelity (1× / 2× / `s` scales, no blur/UV bleed)
2. Isometric alignment (floor, walls, stairs, doors, wall items)
3. Movement (8-dir, interpolation, interruption)
4. Collision (walls, void, furniture, gates, avatars)
5. Pathfinding (long routes, dead ends, dynamic obstacle mid-walk)
6. Furniture positioning (all `regPoint` anchors, wall sides)
7. Rotation (all asymmetric footprints)
8. Stacking (deep stacks, unstackable blockers, chair/table mixes)
9. Depth sorting (crowded rooms, seated avatars on multi-tile sofas, stacked bars)
10. Avatar animations (simultaneous walk+carry+speak, sit+drink+wave, dances)
11. Interface interactions (window dragging, overlapping Z-focus, modal locks)
12. Chat (`TextChatService` filtering, say/shout/whisper, bubble overflow, ignore)
13. Inventory (large hands >200 items, rapid pickup/place)
14. Trading (normal, cancel, scam-edit reset, disconnect mid-trade, full-bag)
15. Currency (exact balance, insufficient funds, concurrent purchase spam)
16. Room permissions (owner vs rights vs visitor vs banned, doorbell timeout)
17. Persistence (DataStore throttle simulation, disconnect/reconnect, `BindToClose`)
18. Server transfers (teleport lock handoff, stale token rejection, full room queue)
19. Multiplayer synchronization (late-joiner snapshot parity, rapid join/leave)
20. Security (spoofed remotes, invalid types, NaN coords, privilege escalation)
21. Performance (50-avatar + 200-furni room frame time, network KB/s)
22. Memory consumption (pool stability across 20 consecutive room changes — zero leaks)
23. Failure recovery (simulated DataStore/MemoryStore errors, graceful UX)
24. Desktop compatibility (1280×720, 1920×1080, 2560×1440, 3840×2160)
25. Mobile compatibility (touch tap-vs-pan, safe-area window clamping, virtual keyboard)

### Deliverables
- Complete automated `lune` test report (pass/fail counts, coverage, timings).
- Complete Studio / multi-client / multi-server verification log.
- `docs/MILESTONE_6_DISCREPANCY_REPORT.md` documenting every defect found, root cause, fix commit, retest result, and any genuinely remaining limitations (zero concealment).
