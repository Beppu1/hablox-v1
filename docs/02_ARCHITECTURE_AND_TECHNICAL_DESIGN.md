# 02 — System Architecture & Technical Design Specification

**Project:** Hablox v1 — Classic Habbo Hotel (2005–2006) Native Roblox Recreation  
**Phase:** Phase 0 — Architecture & Technical Design  
**Status:** Proposed for Review (No game implementation started yet)

---

## 1. Historical Target Specification (2005–2006 / Shockwave V7–V11 Era)

### 1.1 Era Boundaries

The target identity is **Habbo Hotel circa 2005–2006** (Macromedia Shockwave client era, spanning V7 through V11).

| Version | Approximate Period | Defining Era Characteristics | Inclusion Policy |
|---|---|---|---|
| **V7** | Early 2005 | De-branded furniture, Ignore button, Room doorbell, Visible Badge dialog on avatar info card, moving-furniture placement shadow, standing on stacked furniture, 25-digit Shockwave figure format | **Core Baseline** (primary archive target) |
| **V8** | Mid 2005 | Entrance facing room, Hand controls (back/forward/close, no auto-close), room entry queue (with HC priority), HC dances (Duck Funk, Rollie, Pogo Mogo + HabHop), 100-friend cap, updated Purse | **Included** (authentic 2005 UX; differences from raw V7 logged in Discrepancy Register) |
| **V9** | Early–Mid 2006 | Expanded room layouts (up to 448 tiles), room capacity selector (10–50 in steps of 5), orange/dark-red Navigator fill icons, click-door-to-leave, hide-full-rooms filter | **Included** (authentic 2006 UX; logged in Discrepancy Register) |
| **V10–V11** | Mid–Late 2006 | Bugfix/security updates, recolored Area/Mode/Candy/Iced variants, classic public rooms (Rooftop, Cafe, Internet Cafe, Tropical Bar) | **Selective** (furniture variants & classic rooms supported by data model; Habbo Homes web portal out-of-scope for Roblox in-client) |
| **Post-2006 (V12+ / Flash / Modern)** | 2007+ | Trax (Mar 2007), Flash client V18+ UI redesign, Wired (2010), Marketplace, Duckets/Diamonds, Habbo 2020 Unity UI | **Explicitly Excluded** |

### 1.2 Visual & Interaction Identity

- **Projection:** Exact 2:1 dimetric pixel-art grid — **64×32 px** standard room scale (`b` / 1×) and **32×16 px** zoomed-out scale (`s` / 0.5×).
- **Room Geometry:** Classic bevelled floor slab (`8 px` thickness), classic olive-tan default tiles (`#989865` top, `#838357` left edge, `#6F6F49` right edge), thick left/right walls (`8 px` thick, `~115–118 px` wall height), recessed door alcove on the entry tile.
- **Avatars:** 64×110 px (`b`) / 32×55 px (`s`) pixel-art characters with crisp 1px dark outlines, 8 directions (`0–7`), 12 FPS animation cadence, independent head/body turning, modular 25-digit Shockwave clothing system (`hr`, `hd`, `ch`, `lg`, `sh` + `M`/`F`).
- **Interface Chrome:** Classic Shockwave floating draggable windows with 1px black outer borders, light grey-beige bevelled frames (`#ECECE6` / `#D6D6CE`), colored header bars (slate blue/teal/gold per window), pixel-crisp typography, bottom toolbar (Hotel View, Navigator, Console/Messenger, Catalogue, Hand/Inventory, Purse/Credits, Help/CFH), bottom chat bar (Say / Shout / Whisper), and classic upward-scrolling speech bubbles across the upper room viewport.

---

## 2. Rendering Strategy Evaluation & Architectural Decision

Per Section 3.1, all five Roblox rendering paradigms were researched against current (2025–2026) Roblox Engine documentation and limits.

### 2.1 Comparative Evaluation Matrix

| Criterion | A. Screen-Space `ScreenGui` (`ImageLabel` + `ResampleMode.Pixelated`) | B. `EditableImage` Software Blitter | C. World-Space 3D Parts + `Decal`/`SurfaceGui` + Telephoto Camera | D. World-Space `BillboardGui` Sprites | E. Hybrid (`ScreenGui` 2D Engine + Native `SoundService`/`TextChatService`) |
|---|---|---|---|---|---|
| **Pixel-Art Fidelity** | **Excellent** — Exact 1:1 integer pixels with `ResampleMode.Pixelated`, zero perspective distortion, zero 3D lighting tint | Excellent theoretically, but capped at 1024×1024 per image | **Poor** — No native orthographic camera in Roblox; low-FOV telephoto still has perspective/clipping artifacts and Decal compression blurs pixels | **Poor** — Distance scaling breaks exact integer pixel ratios | **Excellent** (inherits A) |
| **Depth Sorting** | **Deterministic** — Global 32-bit signed `ZIndex` driven directly by custom painter's-order topological sorter | Deterministic in software CPU loop, but slow in Luau for 1080p+ | Fragile — Z-fighting on coplanar layers (rugs, wall posters, chair back/front split around seated avatar) | **Very Poor** — BillboardGui depth sorting fails for multi-tile/interlocking furni + seated avatars | **Deterministic** (inherits A) |
| **Animation & Client Performance** | **High** — Native GPU batched UI quads; animating changes only `ImageRectOffset` / `ImageRectSize` | **Severe Bottleneck** — Roblox enforces a hard limit of updating **1 `EditableImage` per frame** plus strict dynamic client memory budgets (`CreateEditableImage` can return `nil` on low-end/mobile devices) | Moderate — High part/SurfaceGui overhead | Moderate | **High** (inherits A) |
| **Color Tinting (Ink 41) & Mirroring** | **Native** — `ImageColor3` multiplies greyscale sprite textures natively on GPU; horizontal mirroring via negative `ImageRectSize.X` | Manual per-pixel Luau buffer loops (CPU heavy) | Supported on SurfaceGui, awkward on Decals | Supported | **Native** (inherits A) |
| **Platform / Policy Constraints** | **Zero blockers** — Works on all published experiences & devices immediately | **High friction** — Requires 13+ ID-verified owner opt-in (`Allow Mesh / Image APIs`) and creator-owned asset permissions | None | None | **Zero blockers** |
| **Interaction / Hit-Testing** | **Exact** — Pure mathematical screen-to-iso diamond picking + pixel-exact sprite bounds matching classic Habbo | Exact | Raycasting diverges from 2D sprite overhang/silhouettes | Inconsistent | **Exact** (inherits A) |
| **Camera Consistency** | **Perfect** — Integer pixel stage panning (`math.round(camX), math.round(camY)`) | Perfect | Subject to FOV/aspect distortion | Subject to FOV/aspect distortion | **Perfect** (inherits A) |

### 2.2 Selected Architecture: **Screen-Space 2D Pixel-Exact `ScreenGui` Engine (Option A / E)**

**Decision Rationale:**
- Roblox's `ScreenGui` with `ZIndexBehavior = Enum.ZIndexBehavior.Global`, `IgnoreGuiInset = true`, and `ImageLabel.ResampleMode = Enum.ResamplerMode.Pixelated` is the **only** Roblox-native rendering path that guarantees crisp, unblurred, integer-aligned 2D pixel art across Desktop and Mobile without ID-verification/memory-budget blockers (`EditableImage`) or 3D camera/depth-sorting artifacts (`SurfaceGui`/`BillboardGui`).
- **3D World Disabled:** `Players.CharacterAutoLoads = false`, default Roblox CoreGui elements (`Backpack`, `Health`, `PlayerList`, `EmotesMenu`) disabled, default `TextChatService` window & input bar disabled (retaining only its mandatory compliant network/filtering backend), and a minimal empty `Workspace` with a black backdrop so zero GPU budget is wasted on unused 3D geometry.
- **Pixel-Exact Standards:**
  - All uploaded sprite sheets strictly `≤ 1024×1024` px (preventing Roblox automatic texture downscaling).
  - 2px transparent padding gutter around every atlas cell.
  - Strict integer coordinates (`math.round`) for stage origin, sprite placement, and sprite dimensions.
  - Integer zoom levels only: `1×` (native 64×32), `2×` (crisp pixel-doubled for high-DPI/4K monitors), and classic `s` zoom (32×16 dedicated small sprites). Never fractional CSS-like scaling that produces uneven pixel widths.
  - Horizontal mirroring for avatar directions `4, 5, 6` and mirrored furniture aliases using `ImageRectOffset = Vector2.new(x + w, y)` and `ImageRectSize = Vector2.new(-w, h)` (verified supported in Roblox `ImageLabel`).
  - Pooled `ImageLabel` allocation (`SpritePool.luau`) to prevent frame-time garbage collection spikes when rooms load or avatars walk.

---

## 3. Modular System Architecture (18 Core Systems)

Strict boundary rules:
- `src/shared/` — Pure deterministic Luau modules with **zero** client/server side effects (testable standalone in `lune`).
- `src/server/` — Authoritative simulation, validation, persistence, economy, cross-server coordination.
- `src/client/` — Presentation, input capture, prediction/interpolation, classic UI windows, audio.
- **No circular module dependencies.** Data flows unidirectionally: `Config/Registry -> Core Math/Models -> Services -> Controllers/Renderers`.

| # | System | Location | Primary Responsibility |
|---|---|---|---|
| 1 | Rendering Engine | `client/Render/RoomRenderer.luau`, `SpritePool.luau`, `CameraController.luau` | Stage management, integer zoom/pan, pooled `ImageLabel` lifecycle, 60 FPS visual loop |
| 2 | Isometric Coordinate Engine | `shared/Isometric/IsoCoord.luau` | Single source of truth for grid↔screen projection, Z-elevation, 8 directions, diamond hit-testing |
| 3 | Room Geometry Engine | `shared/Room/RoomGeometry.luau`, `HeightmapParser.luau` | Parses heightmaps (`x`, `0–9`, `a–z`), builds floor/wall/stair/door geometry descriptors |
| 4 | Tile Navigation Engine | `shared/Navigation/Pathfinder.luau`, `OccupancyGrid.luau` | A* pathfinding with diagonal corner rules, step-height limits, dynamic tile/furniture occupancy |
| 5 | Avatar Rendering Engine | `client/Avatar/AvatarView.luau`, `AvatarCompositor.luau` | Layered 2D `ImageLabel` compositing, Ink 41 `ImageColor3` tinting, mirroring, nameplates |
| 6 | Avatar Animation Engine | `client/Avatar/AvatarAnimator.luau` | 12 FPS state machine (`std`, `wlk`, `sit`, `lay`, `wav`, `spk`, `crr`, `drk`, `dance`, gestures) |
| 7 | Furniture Rendering Engine | `client/Furniture/FurnitureView.luau`, `FurnitureAnimator.luau` | Multi-layer sprites, rotation, state frames, shadows, wall-item anchoring, moving ghost preview |
| 8 | Furniture Interaction Engine | `server/Furniture/InteractionService.luau`, `shared/Furniture/InteractionRules.luau` | Seats, beds, gates, toggles, rollers, teleporters, vending machines, dice, stickies |
| 9 | Depth-Sorting Engine | `shared/Isometric/DepthSortEngine.luau` | Topological painter's-order sorting for multi-tile/stacked furni, chair backrest/front splits, avatars |
| 10 | Interface Framework | `client/UI/WindowManager.luau`, `ClassicTheme.luau`, `Toolbar.luau`, `Navigator.luau`, `Console.luau`, `Inventory.luau`, `Catalogue.luau`, `ChatOverlay.luau` | Classic draggable Z-ordered windows, focus management, pixel-crisp widgets, speech bubbles |
| 11 | Room Management System | `server/Room/RoomManager.luau`, `RoomState.luau`, `RoomPermissions.luau` | Room lifecycle, entry/exit, doorbell/password/queue, rights/bans/kicks, floor/wall updates |
| 12 | Inventory System | `server/Inventory/InventoryService.luau` | Server-authoritative item ownership (`itemInstanceId`), Hand pagination, pickup/drop atomic transitions |
| 13 | Economy System | `server/Economy/EconomyService.luau`, `CatalogueService.luau`, `TradeService.luau` | Credits ledger, catalogue purchasing, two-phase atomic trading, transaction audit log |
| 14 | Social System | `server/Social/FriendService.luau`, `MessengerService.luau`, `ChatService.luau`, `ProfileService.luau` | Friends (cap 100), Console PMs, `TextChatService` room/whisper routing, ignore list, badges, profiles |
| 15 | Networking System | `shared/Net/Remotes.luau`, `PacketSchemas.luau`, `server/Net/NetRouter.luau` | Typed RemoteEvent/RemoteFunction contracts, runtime schema validation, per-player rate limiting |
| 16 | Persistence System | `server/Persistence/DataStoreAdapter.luau`, `SessionLock.luau`, `Migrations.luau` | Versioned schemas, atomic session locking, retry/backoff, dirty-write coalescing, `BindToClose` flush |
| 17 | Security & Validation System | `server/Security/Validator.luau`, `RateLimiter.luau`, `AuditLogger.luau` | Zero-trust input validation, anti-duplication invariants, permission enforcement, exploit logging |
| 18 | Testing Infrastructure | `tests/` (Lune automated suite) + `src/shared/Testing/` (Studio diagnostics) | Unit, property-based, concurrency/trade-invariant, and live multi-client integration harnesses |

---

## 4. Isometric Coordinate & Depth-Sorting Engine Design

### 4.1 Canonical Coordinate System (`IsoCoord.luau`)

Every system (rendering, picking, pathfinding, placement, wall items, depth sorting) MUST call `IsoCoord.luau`. No duplicated math is permitted anywhere else.

- **Grid Space `(x, y, z)`:**
  - `(0, 0, 0)` = Top (North) corner of the room heightmap.
  - `+x` = East (down-right along top-right wall).
  - `+y` = South (down-left along top-left wall).
  - `+z` = Upward vertical elevation in tile height units (`0.0`, `0.5`, `1.0`, etc.).
- **Constants (Standard Scale `b`, `scale = 64`):**
  - `TILE_W = 64`, `TILE_H = 32` (`HALF_W = 32`, `HALF_H = 16`)
  - `Z_STEP = 32` pixels per `1.0` height unit (for Small Scale `s`, `scale = 32`: `TILE_W = 32`, `TILE_H = 16`, `Z_STEP = 16`).
- **Forward Projection (Tile Center → Stage Local Pixels):**
  ```
  stageX = (x - y) * (TILE_W / 2)
  stageY = (x + y) * (TILE_H / 2) - z * Z_STEP
  ```
- **Inverse Projection (Stage Pixels at Known Plane `z` → Fractional Grid):**
  ```
  adjustedY = stageY + z * Z_STEP
  x = (stageX / HALF_W + adjustedY / HALF_H) / 2
  y = (adjustedY / HALF_H - stageX / HALF_W) / 2
  ```
- **Multi-Elevation Picking Algorithm:**
  Because elevated tiles (`z > 0`) visually occlude lower tiles behind them, pointer picking iterates room tiles in **front-to-back** order (highest `x + y` first, breaking ties by highest `z`) — accelerated via a coarse screen-space bounding bucket — and selects the first walkable/valid tile whose diamond polygon at elevation `z(x, y)` contains `(stageX, stageY)`.
- **Eight Classic Directions (`0–7`):**

| Dir | Compass | `(dx, dy)` | Screen Vector | Sprite Source |
|---|---|---|---|---|
| `0` | N | `(0, -1)` | Up-Right | Native `dir=0` |
| `1` | NE | `(+1, -1)` | Right | Native `dir=1` |
| `2` | E | `(+1, 0)` | Down-Right | Native `dir=2` |
| `3` | SE | `(+1, +1)` | Down (Facing Viewer) | Native `dir=3` |
| `4` | S | `(0, +1)` | Down-Left | **Mirrored** `dir=2` |
| `5` | SW | `(-1, +1)` | Left | **Mirrored** `dir=1` |
| `6` | W | `(-1, 0)` | Up-Left | **Mirrored** `dir=0` |
| `7` | NW | `(-1, -1)` | Up (Facing Away) | Native `dir=7` |

### 4.2 Pathfinding & Collision Rules (`Pathfinder.luau`)

- Classic Habbo 8-directional A* pathfinding with Chebyshev/octile heuristic.
- **Step-height constraints:** Configurable constants (`MAX_STEP_UP = 1.5`, `MAX_STEP_DOWN = 3.0` — to be verified against decompiled V7 Lingo once archive is received).
- **Diagonal corner rule:** Moving diagonally from `(x, y)` to `(x + dx, y + dy)` is permitted only if at least one (or both, matching V7 strict mode — verified against V7) orthogonal adjacent tiles `(x + dx, y)` and `(x, y + dy)` are passable, preventing avatars from clipping through solid diagonal walls/furniture corners.
- **Destination tile exception:** A seat or bed tile is walkable **only** when it is the final goal tile (avatars do not walk across chairs to reach tiles behind them, matching classic Habbo).
- **Server-authoritative ticks:** Server runs a 500 ms (2 tiles/sec classic Habbo walk cadence) movement tick advancing avatars tile-by-tile, broadcasting `(fromTile, toTile, targetZ, bodyDir, headDir)` while clients smoothly interpolate pixel positions over 500 ms at 60 FPS with 12 FPS walking sprite frames.

### 4.3 Unified Depth-Sorting Engine (`DepthSortEngine.luau`)

Roblox `ScreenGui` with `ZIndexBehavior = Enum.ZIndexBehavior.Global` gives us a 32-bit signed integer `ZIndex` space. We partition it into clean, non-overlapping bands:

| Band | ZIndex Range | Contents | Ordering Rule |
|---|---|---|---|
| 0 | `1 – 9,999` | Hotel View / Room Void Backdrop | Static |
| 1 | `10,000 – 19,999` | Floor Tiles & Floor Edges | `(x + y) * 100 + floorSubLayer` |
| 2 | `20,000 – 29,999` | Room Walls & Door Frame | Wall distance `(x + y)` + corner priority |
| 3 | `30,000 – 39,999` | Wall Furniture (Posters, Stickies, Lamps) | Wall side + position along wall + `subLayer` |
| 4 | `40,000 – 49,999` | Floor-Flat Furniture (Rugs, Doormats; `zHeight <= 0.05`) | `(x + y) * 100 + stackZ * 10 + layerIndex` |
| 5 | `50,000 – 499,999` | Dynamic 3D Entities (Avatars, Floor Furniture, Multi-Tile & Stacked Items) | **Topological Painter's-Order Sort** (see below) |
| 6 | `500,000 – 599,999` | Tile Hover Cursor, Furni Move Ghost, Name Labels, Speech Bubbles | Always above room scene |
| 7 | `600,000 – 999,999` | Classic Floating Windows, Toolbar, Context Menus, Modals | Managed by `WindowManager` |

**Why Topological Sorting Is Required for Band 5:**
A naive `(x + y + z)` formula breaks on multi-tile objects (`2×1` sofas, `3×1` bars, `2×2` beds) and on seated avatars surrounded by armrests.
Our `DepthSortEngine` represents every Band 5 renderable layer as a 3D bounding box `[minX, maxX) × [minY, maxY) × [minZ, maxZ)` plus a `layerZShift` (imported from Shockwave `.props`, allowing a chair's backrest layer and front armrest layer to sort separately around a seated avatar!):
- Entity **A** is behind Entity **B** (`A < B`) whenever their screen projections overlap and any separating axis satisfies:
  `A.maxX <= B.minX` **or** `A.maxY <= B.minY` **or** `A.maxZ <= B.minZ` (with `layerZShift` applied).
- Dirty-flagged Kahn/DFS topological sort assigns monotonically increasing integer ZIndices (`50,000 + order * 10 + layerOffset`), breaking non-overlapping ties deterministically by `(minX + minY, minZ, entityId)` so sprites never flicker between frames.

---

## 5. Avatar & Furniture System Designs

### 5.1 Modular Pixel-Art Avatar System

- **Classic V7 Figure Format:** 25-digit string (`5 sets × 5 digits` = 3-digit set ID + 2-digit color index for `hr`, `hd`, `ch`, `lg`, `sh`) + `gender` (`"M" | "F"`), parsed into a typed `AvatarFigure` struct and validated server-side against `FigureCatalog.luau` (including Club/HC outfit eligibility).
- **Layer Compositing (`AvatarCompositor.luau`):**
  - Each avatar owns a pooled container with up to 15 child `ImageLabel` layers:
    `sd` (shadow), `bd` (body), `lh` (left arm), `lg` (legs), `sh` (shoes), `ch` (shirt/chest), `ls` (left sleeve), `rh` (right arm), `rs` (right sleeve), `hd` (head), `fc` (face), `ey` (eyes), `hr` (hair), `hand` (carry/drink item), plus optional `fx`.
  - Draw order is looked up from `AvatarLayerOrder[direction][action]` (e.g., when facing away at `dir=7`, hair and back layers draw over face/eyes; when facing SE at `dir=3`, face/eyes/right arm draw over chest).
  - Colorable parts use neutral white/greyscale source sprites tinted at runtime via `ImageLabel.ImageColor3` (directly matching Shockwave Director Ink 41 multiplicative color blending without generating thousands of baked outfit textures!).
- **Animation State Machine (`AvatarAnimator.luau`):**
  - Runs at **12 FPS** (83.33 ms/frame, matching Shockwave client rate).
  - Supports orthogonal simultaneous channels:
    - **Posture channel:** `std` (idle), `wlk` (4-frame walk cycle), `sit` (seated offset), `lay` (horizontal bed offset), `dance` (HabHop + HC dances).
    - **Upper-body channel:** `wav` (wave), `crr` (carry drink), `drk` (sip drink).
    - **Head/Face channel:** `spk` (2-frame mouth lip-flap during chat), gestures (`sml`, `sad`, `agr`, `srp`), blinking, independent `headDir` clamped within `±1` of `bodyDir`.

### 5.2 Data-Driven Furniture System

No furniture item is hardcoded in rendering or placement logic. Every item is defined declaratively in `FurnitureDefinitions.luau`:

```luau
export type FurnitureLayerDef = {
    layerId: string,           -- "a", "b", "c", "sd" (shadow)
    atlasId: string,
    colorable: boolean,
    defaultColor: Color3?,
    zShift: number,            -- Splits backrest behind avatar / armrest in front
    alpha: number?,            -- e.g. shadow layer 0.25 transparency
    framesByState: { [number]: { SpriteFrame } },
}

export type FurnitureDefinition = {
    defId: string,             -- e.g. "chair_norja*2"
    className: string,         -- e.g. "chair_norja"
    displayName: string,
    description: string,
    placement: "floor" | "wall",
    footprintX: number,        -- Tile width at dir=0
    footprintY: number,        -- Tile length at dir=0
    stackHeight: number,       -- Z height added on top (e.g. 0.5, 1.0)
    allowedDirections: { number }, -- e.g. {0, 2, 4, 6}
    canWalk: boolean,
    canSit: boolean,
    canLay: boolean,
    canStackOnTop: boolean,
    canBeStacked: boolean,
    interactionType: string,   -- "none" | "toggle" | "seat" | "bed" | "gate" | "teleporter" | "vending" | "roller" | "dice" | "sticky"
    stateCount: number,
    cataloguePrice: number?,   -- Credits (nil if rare/unlisted)
    isTradeable: boolean,
    isRecyclable: boolean,
    eraTag: string,            -- "v7_2005" | "v8_2005" | "v9_2006" etc.
    layers: { FurnitureLayerDef },
}
```

**Multi-Tile Rotation & Stacking Rules:**
- Rotating a `W × L` item to `dir = 0` or `4` uses `(W, L)`; rotating to `dir = 2` or `6` swaps dimensions to `(L, W)`.
- **Placement Validation (Server-Authoritative):**
  1. Verify actor is room owner OR holds room rights (`hasRights`).
  2. Verify every covered footprint tile `(x..x+w-1, y..y+l-1)` is a valid non-void room tile, not the room door tile, and has uniform base height (no straddling stairs).
  3. Compute `topZ` across covered tiles: every topmost item beneath must have `canStackOnTop = true`, resulting `topZ + stackHeight <= MAX_STACK_HEIGHT` (e.g., `40.0` units), and no avatar occupies a non-walkable placement target.
  4. Atomically move `itemInstanceId` from player's inventory (or previous room tile) into `RoomState.floorItems`, update `OccupancyGrid`, mark `RoomState` dirty for persistence, and broadcast delta to room occupants.

---

## 6. Room Architecture Design

- **Room Models (`RoomModels.luau`):** Classic Shockwave guest room models (`model_a` through `model_n` + HC models) and public room models defined as canonical ASCII heightmaps (`x` = void, `0–9`/`a–z` = floor elevation) plus `(doorX, doorY, doorZ, doorDir)`.
- **Persistent Room Schema (`RoomRecord v1`):**
  - `schemaVersion`, `roomId`, `ownerUserId`, `name`, `description`, `category`, `modelId`, `accessMode` (`"open" | "doorbell" | "password"`), `passwordHash` (salted SHA-256, never plaintext), `maxUsers` (10–50), `floorPatternId`, `wallPatternId`, `showOwnerName`, `allowPets`, `rightsUserIds[]`, `bannedUsers { [userId]: expiresAt }`, `floorItems[]`, `wallItems[]`, `updatedAt`.
- **Entry & Exit Flow:**
  1. Player selects room in Navigator → server checks access mode (`open`, `doorbell` prompt to owner/rights-holders, `password` check, ban list, room capacity + V8 queue).
  2. If room is hosted on the current server instance → atomic in-process transition (`LeaveCurrentRoom` → `JoinTargetRoom`).
  3. If room is hosted on another server instance (or needs a new instance) → cross-server teleport handshake (Section 7).
  4. On entry, server sends compact `RoomSnapshot` (heightmap, floor/wall IDs, all placed items, all current avatars + positions + figures + badges + current actions) and spawns the player at `(doorX, doorY, doorZ)` facing `doorDir`.

---

## 7. Multiplayer & Cross-Server Architecture

Designed for **hundreds of concurrent players** across distributed Roblox server instances without overloading any single server or exceeding Roblox service quotas.

### 7.1 Multi-Server Topology

```
                     ┌────────────────────────────────────┐
                     │   Roblox Place: Hotel / Rooms      │
                     │  (Unified Place or Lobby + Room)   │
                     └─────────────────┬──────────────────┘
                                       │
        ┌──────────────────────────────┼──────────────────────────────┐
        ▼                              ▼                              ▼
┌───────────────┐            ┌──────────────────┐           ┌──────────────────┐
│ Lobby / Hotel │            │ Public Room      │           │ Private Room     │
│ View Instance │            │ Reserved Server  │           │ Host Server      │
│ (≤50 players) │            │ (1 public space, │           │ (1–5 rooms,      │
│               │            │  ≤50 players,    │           │  ≤50 players,    │
│ Navigator,    │            │  auto-overflow)  │           │  session-locked) │
│ Console,      │            └────────┬─────────┘           └────────┬─────────┘
│ Catalogue     │                     │                              │
└───────┬───────┘                     └──────────────┬───────────────┘
        │                                            │
        ▼                                            ▼
┌──────────────────────────────────────────────────────────────────────────────┐
│                        SHARED ROBLOX CLOUD BACKPLANE                         │
├───────────────────────────┬──────────────────────────┬───────────────────────┤
│     MemoryStoreService    │     MessagingService     │   DataStoreService    │
│  (Hot Ephemeral State)    │ (Best-Effort Signals)    │ (Durable Truth)       │
│ • RoomDirectory HashMap   │ • Friend online/offline  │ • Player_<userId>     │
│ • RoomHostLocks HashMap   │ • PM notification ping   │ • Room_<roomId>       │
│ • PlayerPresence HashMap  │ • Doorbell / Kick alert  │ • RoomIndex_<ownerId> │
│ • TeleportTokens HashMap  │ • Sharded topics (<1KB)  │ • TxAudit_<txId>      │
└───────────────────────────┴──────────────────────────┴───────────────────────┘
```

### 7.2 Cross-Server Room Discovery & Transfer Protocol

1. **Active Room Registration:** Every room host server refreshes its hosted rooms' entries in `MemoryStoreHashMap("RoomDirectory")` every **20 seconds** with a **60-second TTL** (so crashed servers self-expire automatically without stale ghost rooms!).
2. **Atomic Host Claiming (Preventing Split-Brain Rooms):**
   - Before hosting a private room `R`, a server executes `MemoryStoreHashMap("RoomHostLocks"):UpdateAsync(R, ...)` to atomically claim `R` with `(jobId, accessCode, expiresAt)`.
   - If another server already holds a valid non-expired lock for `R`, the requester does **not** spin up a duplicate instance — it teleports the player directly to the existing `accessCode`!
   - Combined with `DataStore` session locking on `Room_<roomId>`, a private room can **never** be simultaneously edited on two servers.
3. **Secure Teleport Handoff:**
   - Source server flushes and releases the player's `DataStore` session lock **before** calling `TeleportService:TeleportAsync` (with `ReservedServerAccessCode`), ensuring the destination server acquires a clean, up-to-date profile with zero item-duplication window.
   - Source server writes a 60-second single-use `TeleportToken` in `MemoryStoreService` (`userId`, `targetRoomId`, `authorizedAt`, `doorbellApproved`). Destination server verifies and consumes this token on `PlayerAdded` — **client `TeleportData` is never trusted for security or permissions**.
4. **Rate-Limit Budgeting (Verified 2025–2026 Roblox Quotas):**
   - `MemoryStoreService`: Quota `1000 + 120 × CCU` units/min. Navigator queries are cached per-server for **5–10 seconds** rather than hitting MemoryStore on every client click!
   - `MessagingService`: Payload cap `1 KB`; per-topic receive `(40 + 80 × servers)/min`. We shard presence/PM topics into `N` hash buckets (`pm_b0..pm_b15`) and treat `MessagingService` strictly as a wake-up doorbell backed by durable DataStore/MemoryStore state (so silent drops under load never lose a PM or friend request).
   - `TextChatService`: All live room chat and whispers MUST flow through Roblox `TextChatService` (`TextChannel:SendAsync` + `MessageReceived`) per mandatory 2025–2026 Roblox Community Standards. Persistent non-chat UGC (room titles, descriptions, player mottos, stickies) is filtered server-side via `TextService:FilterStringAsync` (`GetNonChatStringForBroadcastAsync` / `GetNonChatStringForUserAsync`).

---

## 8. Persistence, Economy Integrity & Security Architecture

### 8.1 Persistence & Session Locking (`Persistence/`)

- **Versioned Schemas:** Every DataStore document stores `schemaVersion: number` and passes through `Migrations.migrate(doc)` on load before entering runtime state.
- **Session Locking (`SessionLock.luau`):**
  - Uses `GlobalDataStore:UpdateAsync()` to atomically stamp `meta.sessionLock = { jobId = game.JobId, lockedAt = os.time() }`.
  - If another live server holds a fresh lock (`< 120s` old), the joining server retries with exponential backoff (up to 4 attempts) and optionally sends a `MessagingService` lock-release ping before failing safely into read-only error recovery (never overwriting another active session!).
  - Heartbeat refreshes the lock during autosave (every 90s) and releases `sessionLock = nil` cleanly on `PlayerRemoving`, pre-teleport flush, and `game:BindToClose()` (with budgeted parallel flush within Roblox's 30-second shutdown window).
- **Save Verification:** Every save checks `(ok, err)` explicitly, retries transient DataStore failures (`501/502/503/504`) with jittered exponential backoff, and tracks `dirtyVersion` vs `savedVersion` so unsaved mutations are never falsely marked clean.

### 8.2 Anti-Duplication & Atomic Economy Invariants

1. **Single-Owner Item Conservation Invariant:** Every furniture instance has a unique `itemInstanceId` (UUIDv4) and a single authoritative location: `ownerInventory` OR `roomId` OR `inEscrowTrade`. Moving an item between Inventory ↔ Room or Player A ↔ Player B is a single guarded server state transition.
2. **Catalogue Purchase Atomicity:** Server checks `CatalogueDefinitions[offerId]`, verifies `profile.credits >= price`, deducts credits, mints UUID item(s), writes transaction receipt, and triggers an immediate throttled save. Client only sends `offerId`.
3. **Two-Phase Atomic Trading (`TradeService.luau`):**
   - Both players must be in the **same room instance** on the **same server** (eliminating distributed two-phase commit failure modes!).
   - State machine: `Open → Modifying → BothAccepted → ConfirmCountdown (3s) → BothConfirmed → Executing → Completed`.
   - Any offer modification resets both `accepted` flags immediately (classic anti-scam protection).
   - During `Executing`, both profiles are locked in-memory, ownership of every offered `itemInstanceId` is re-verified, items swap atomically, an audit record is logged, and both profiles flush to DataStore with rollback if pre-commit verification fails.
   - Disconnect/room-leave at any pre-commit state cleanly cancels the trade and releases escrow.
4. **Input Validation & Throttling:**
   - Strict runtime validator on every remote boundary (`Validator.luau`): checks types, finite numbers (rejects `NaN`/`±inf`), string byte limits, enum membership, coordinate bounds.
   - Per-player token-bucket rate limiters (`RateLimiter.luau`) per action class (movement: 4/sec, chat: 2/sec, furni move: 5/sec, catalogue buy: 1/sec, navigator refresh: 1/3s).

---

## 9. Proposed Project Folder Structure

Rojo-compatible repository layout separating offline archive/asset pipelines, pure Luau shared code, server authority, client rendering/UI, and automated Lune tests:

```text
hablox-v1/
├── default.project.json              # Rojo project tree mapping -> Roblox DataModel
├── selene.toml                       # Luau static linter config
├── stylua.toml                       # Luau formatter config
├── .gitignore                        # Excludes source_archive/, workspace_processed/, *.rbxl
├── docs/
│   ├── 01_ENVIRONMENT_AND_ARCHIVE_REPORT.md
│   ├── 02_ARCHITECTURE_AND_TECHNICAL_DESIGN.md
│   ├── 03_IMPLEMENTATION_AND_MILESTONE_PLAN.md
│   ├── ASSET_INVENTORY.md            # Generated upon V7 archive inspection
│   ├── HISTORICAL_DISCREPANCY_REGISTER.md
│   └── milestones/                   # Per-milestone completion & test reports
├── source_archive/                   # [GITIGNORED] Unmodified V7 archive (raw + read-only extract)
├── workspace_processed/              # [GITIGNORED] Converted PNG sprites, atlases, extracted metadata
├── tools/
│   ├── archive_inspector.py          # Non-destructive ZIP + magic-header + CCT/DCR auditor
│   ├── cct_extractor.py              # Director Afterburner bitmap/palette/regPoint/STXT extractor
│   └── atlas_packer.py               # ≤1024x1024 lossless atlas packer + Luau manifest generator
├── src/
│   ├── shared/                       # ReplicatedStorage.Shared (pure Luau, Lune-testable)
│   │   ├── Config/                   # Constants, RoomModels, FigureDefs, FurnitureDefs, CatalogueDefs, AssetManifest
│   │   ├── Isometric/                # IsoCoord.luau, DepthSortEngine.luau
│   │   ├── Room/                     # HeightmapParser.luau, RoomGeometry.luau
│   │   ├── Navigation/               # OccupancyGrid.luau, Pathfinder.luau
│   │   ├── Avatar/                   # FigureCodec.luau (25-digit V7), AvatarLayerOrder.luau, AvatarTypes.luau
│   │   ├── Furniture/                # PlacementRules.luau, InteractionRules.luau, FurnitureTypes.luau
│   │   ├── Net/                      # Remotes.luau, PacketSchemas.luau
│   │   └── Util/                     # Signal.luau, UUID.luau, TableUtil.luau
│   ├── server/                       # ServerScriptService.Server
│   │   ├── Main.server.luau          # Bootstrap & BindToClose orchestration
│   │   ├── Security/                 # Validator.luau, RateLimiter.luau, AuditLogger.luau
│   │   ├── Persistence/              # DataStoreAdapter.luau, SessionLock.luau, Migrations.luau
│   │   ├── Multiplayer/              # RoomDirectory.luau, PresenceService.luau, TeleportManager.luau, MessagingBus.luau
│   │   ├── Room/                     # RoomManager.luau, RoomState.luau, RoomPermissions.luau, AvatarSim.luau
│   │   ├── Furniture/                # FurnitureService.luau, InteractionService.luau
│   │   ├── Inventory/                # InventoryService.luau
│   │   ├── Economy/                  # EconomyService.luau, CatalogueService.luau, TradeService.luau
│   │   └── Social/                   # ProfileService.luau, FriendService.luau, MessengerService.luau, ChatService.luau
│   └── client/                       # StarterPlayer.StarterPlayerScripts.Client
│       ├── Main.client.luau          # Disables 3D CoreGui/defaults, mounts 2D ScreenGui engine
│       ├── Net/                      # ClientNet.luau
│       ├── Render/                   # RoomRenderer.luau, CameraController.luau, SpritePool.luau, FloorWallView.luau
│       ├── Avatar/                   # AvatarView.luau, AvatarCompositor.luau, AvatarAnimator.luau
│       ├── Furniture/                # FurnitureView.luau, FurnitureAnimator.luau, PlacementPreview.luau
│       ├── Input/                    # RoomInputController.luau (click-to-walk, drag-pan, hover tile)
│       ├── Audio/                    # SoundController.luau
│       └── UI/                       # ClassicTheme.luau, WindowManager.luau, HotelView.luau, Toolbar.luau,
│                                     # NavigatorWindow.luau, ConsoleWindow.luau, InventoryWindow.luau,
│                                     # CatalogueWindow.luau, WardrobeWindow.luau, TradeWindow.luau,
│                                     # RoomInfoWindow.luau, InfoStand.luau, ChatBar.luau, ChatBubbles.luau
└── tests/                            # Automated Lune unit & integration test suite
    ├── run_tests.luau
    ├── test_iso_coord.luau
    ├── test_depth_sort.luau
    ├── test_pathfinder.luau
    ├── test_figure_codec.luau
    ├── test_furni_placement.luau
    ├── test_trade_economy.luau
    ├── test_persistence_lock.luau
    └── test_security_validation.luau
```

---

## 10. Technical Risks, Dependencies & Mitigations

| # | Risk | Severity | Impact | Mitigation |
|---|---|---|---|---|
| 1 | **Mandatory V7 Archive Unavailable via Direct Sandbox URL** | **Critical (Active Blocker)** | Blocks real asset inspection, V7 file inventory, and pixel-accurate extraction | Explicitly requested from developer; extraction toolchain designed and ready to run immediately on delivery |
| 2 | **Copyright / Licensing of Original Sulake Assets** | **High** | Publishing unlicensed Habbo sprites on Roblox risks DMCA/moderation | Separate `source_archive/` from shipped assets; tag every asset with licensing status; engine is manifest-driven so cleared or original 2005–2006-faithful sprite sheets drop in seamlessly |
| 3 | **Roblox Texture Auto-Downscaling (>1024×1024) & Filtering Blur** | **High** | Blurs crisp 1px pixel art or shifts UV coordinates | Hard enforce `≤ 1024×1024` atlas packer limit, 2px transparent gutters, `ResampleMode.Pixelated`, integer pixel positioning |
| 4 | **Multi-Tile & Seated-Avatar Depth-Sorting Glitches** | **High** | Avatars clip through sofas/bars or stacked items flicker | Topological painter's-order sorter with 3D bounding boxes + per-layer `zShift` (backrest vs armrest split) + automated unit tests on complex scenes |
| 5 | **GUI Instance Count in Dense Rooms (50 Avatars + 200 Furni)** | **Medium–High** | ~50×15 avatar layers + ~200×3 furni layers + ~400 tiles ≈ ~1,750 `ImageLabel`s; naive per-frame mutations cause FPS drops | `SpritePool` recycling, viewport culling of off-screen sprites, dirty-only updates (only mutate `ImageLabel`s whose state/frame/position actually changed!), static floor/wall layer caching |
| 6 | **Roblox Chat Compliance (`TextChatService` Mandate 2025–2026)** | **High** | Custom chat using `TextService:FilterStringAsync` violates ToS and risks experience takedown | Route ALL live room chat & whispers through `TextChatService` (`TextChannel:SendAsync` + `MessageReceived`) with custom classic Habbo UI; restrict `TextService:FilterStringAsync` strictly to persistent non-chat UGC |
| 7 | **Cross-Server Item Duplication / Split-Brain Rooms** | **High** | Players duplicating rares via rapid room teleports or simultaneous trades | Atomic `DataStore` session locking (`UpdateAsync`), pre-teleport flush+unlock, `MemoryStore` atomic room host locks, same-server two-phase trade commit, single-owner UUID conservation |
| 8 | **Mobile Touch Ergonomics on Classic 2005 Windows** | **Medium** | Classic tiny close buttons and drag-to-pan conflict with click-to-walk on phones | Distinguish tap vs drag threshold (`>8 px` = camera pan, `<=8 px` = tile click), responsive window clamping inside `SafeArea`, larger invisible touch hit-targets preserving classic visual size |
| 9 | **No Local Roblox Studio Execution in Sandbox** | **Medium** | Visual rendering and live cloud services cannot be auto-launched inside Linux sandbox | Install `lune` + `luau-analyze` + `selene` + `rojo` for exhaustive headless automated testing of all logic; provide structured Studio Verification Checklists for every milestone |
