# Milestone 3 Verification & Delivery Report — Furniture and Room Building

**Project:** Hablox v1 (`Beppu1/hablox-v1`)  
**Milestone:** Milestone 3 — Furniture and Room Building  
**Status:** **COMPLETE — ALL 6 AUTOMATED VERIFICATION GATES PASSED**  
**Place Artifact:** `workspace_processed/hablox-v1-m3.rbxlx` (`466,163` bytes, `50` scripts across `19` folders)

---

## 1. Delivered Scope & Features

### 1.1 Classic 2005–2006 Furniture Catalog & Room Styles (`src/shared/`)
- **`src/shared/Furniture/FurniCatalog.luau`**: 20 authentic classic furniture definitions across 5 iconic 2005–2006 lines (`Plasto`, `Mode`, `Area`, `Iced`, `Deco`), covering all 11 procedural isometric shapes (`chair`, `sofa`, `table`, `bed`, `rug`, `lamp`, `plant`, `divider`, `gate`, `tv`, `dice`), multi-tile footprints (`1x1`, `2x1`, `1x2`, `2x2`), directional constraints (`allowedDirs`, `nextAllowedDirection`), seating/laying/walking/stacking metadata, interactive state counts, and a 10-item `StarterHandItems` kit.
- **`src/shared/Config/RoomStyles.luau`**: 8 classic wallpapers (`201`–`308`, honoring V7's exact `-16 RGB` left-wall shading rule verified in `Private Room Engine Class.ls`) and 8 classic floor patterns (`203`, `101`–`118` across `solid`, `checker`, and `wood` plank patterns).
- **`src/shared/Furniture/FurniPlacement.luau`**: Pure-Luau server/client shared placement, rotation, and stacking validator (`getOrientedDimensions`, `getFootprintTiles`, `validatePlacement`), enforcing doorway protection, void/non-placeable tile rejection, avatar collision blocking (while permitting walkable rugs underneath), uniform surface elevation across multi-tile footprints (rejecting uneven stair spans), rug-on-furni prevention, non-stackable surface checks, and maximum stack height (`<= 10.0`).
- **`src/shared/Navigation/OccupancyGrid.luau`**: Dynamic `rebuildFurniture(placedItems)` and `getTileInteraction(x, y)` supporting walkable rugs, goal-only chairs/sofas (`kind = "seat"`) and beds (`kind = "lay"`), solid tables/dividers, and live open/closed `Mode Hatch` gates (`state == 1` opens pass-through pathing).
- **`src/shared/Net/PacketSchemas.luau`**: Added M3 RemoteEvent contracts (`RequestInventory`, `RequestCatalogAcquire`, `RequestPlaceFurni`, `RequestMoveFurni`, `RequestPickupFurni`, `RequestToggleFurni`, `RequestSetRoomStyle`, `InventorySnapshot`, `FurniPlaced`, `FurniUpdated`, `FurniRemoved`, `RoomStyleUpdated`) and `furni` lists inside `RoomSnapshotPacket`.

### 1.2 Server-Authoritative Room Building & Persistence Foundation (`src/server/`)
- **`src/server/Security/Validator.luau`**: Zero-trust validators for `itemId`, `defId`, tile/direction bounds, and wall/floor style IDs.
- **`src/server/Persistence/RoomConfigStore.luau`**: Schema-versioned room configuration serializer and storage adapter (`wallId`, `floorId`, placed/stacked `furni` records), wired in `Main.server.luau` to Roblox `DataStoreService` (`HabloxRoomConfigs_v1`) with graceful in-memory fallback when Studio API Services are disabled.
- **`src/server/Room/RoomState.luau`**: Full server-authoritative `placeFurni`, `moveFurni`, `pickupFurni`, `toggleFurniState` (lamps/TVs/gates/1–6 Holodice), `setRoomStyle`, `loadSavedLayout`, strict `canModifyRoom(userId)` ownership enforcement (Public Spaces read-only; player-owned Guest Rooms owner-only; starter sandbox rooms open for testing), and automatic **sit-on-chair / lay-on-bed arrival** snapping posture and facing direction when walking onto seats or beds.
- **`src/server/Room/RoomManager.luau`**: Per-player Hand inventory seeded with 10 starter items, Catalogue acquisition (`handleCatalogAcquireRequest`), ownership-enforced room building & style handlers with rate limiting (`furni`, `catalog`), automatic room-config persistence on every Guest Room edit, and pre-furnished classic `Welcome Lounge` and `Cafe Ole` Public Spaces.

### 1.3 Client Isometric Furniture Renderer, Ghost Preview & Classic UI (`src/client/`)
- **`src/client/Render/FloorWallView.luau`**: Live dynamic wallpaper and floor pattern rendering driven by `RoomStyles` (`solid`, `checker`, `wood`, vertical wallpaper stripes, and exact `-16 RGB` left-wall shading).
- **`src/client/Render/FurniView.luau`**: Pixel-exact 2D isometric procedural renderer for all 11 classic shapes at `1x`/`2x` integer zoom, with directional rotation, glowing lamp states, active CRT TV scanlines, open/closed Mode Hatch gate barriers, 1–6 Holodice pips, golden selection brackets, and tinted placement/move Ghost previews.
- **`src/client/Render/RoomRenderer.luau`**: Unified `DepthSortEngine` pass interleaving all placed/stacked furniture (`f:<id>`) and all avatars (`a:<uid>`) cleanly back-to-front (`rug zShift=-1 < chair/table zShift=0 < avatar zShift=1`), real-time placement/move Ghost validity preview via `FurniPlacement.validatePlacement`, furni screen hit-testing, and live room-style repaints.
- **`src/client/UI/HandWindow.luau`**: Classic V7 9-slot (3×3) paginated **My Hand** inventory window with preview card and `Place in Room` workflow.
- **`src/client/UI/CatalogWindow.luau`**: Classic 2005 **Habbo Catalogue** with all 5 furniture lines (`Plasto`, `Mode`, `Area`, `Iced`, `Deco`) plus the **Spaces** tab for live wallpaper & floor customization.
- **`src/client/UI/FurniStand.luau`**: Classic bottom-right **Furni Info & Action Stand** with owner-gated `Use / Roll / Open`, `Move`, `Rotate`, and `Pick Up` controls.
- **`src/client/UI/Toolbar.luau`, `RoomInputController.luau`, `ClientNet.luau`, `Main.client.luau`**: Added `Hand` and `Catalog` toolbar buttons, full Ghost keyboard/mouse controls (`Hover`, `R` rotate, `Click` confirm, `Esc`/Right-click cancel), double-click quick-toggle on interactive furni, and one-click walk-and-sit on seats/beds/rugs.

---

## 2. Automated Verification Results (`python3 tools/verify_m3.py`)

| Gate | Command / Check | Result |
|---|---|---|
| **Gate 1 — Strict Typecheck** | `.tools/bin/luau-analyze` across 29 shared, server & test files | **PASS (0 errors)** |
| **Gate 2 — Full Syntax Check** | `.tools/bin/luau-analyze --mode=nocheck` across all 50 scripts in `src/` | **PASS (50/50 scripts clean)** |
| **Gate 3 — Automated Test Suite** | `.tools/bin/luau tests/run_tests.luau` (15 suites covering M1 + M2 + M3) | **PASS (30/30 tests passed; 150-entity depth-sort: 1.321 ms)** |
| **Gate 4 — Studio Place Build** | `python3 tools/build_rbxlx.py default.project.json workspace_processed/hablox-v1-m3.rbxlx` | **PASS (`466,163` bytes, 50 scripts, 19 folders)** |
| **Gate 5 — DataModel Require Graph** | Independent XML audit of every `require()` in `hablox-v1-m3.rbxlx` | **PASS (115/115 `require()` calls resolved)** |
| **Gate 6 — Cross-Module Symbol Audit** | Static check of `Constants`, `RemoteNames`, `ClassicTheme`, and `Main.client.luau` method calls | **PASS (0 errors)** |

---

## 3. Manual Playtest Checklist for Roblox Studio (`workspace_processed/hablox-v1-m3.rbxlx`)
1. Press **Play** in Roblox Studio — confirm you spawn in the furnished **Welcome Lounge** with classic red rug, Mode sofa, coffee table, glowing lamp, plants, and Plasto chairs; click a chair or sofa to walk onto it and automatically sit facing the seat direction.
2. Open **Navigator** -> **Create Room**, create your own Guest Room (e.g. `Model A` or `Model D`), and verify you automatically enter it.
3. Click **Hand** on the toolbar -> browse paginated 3×3 slots -> select a table and click **Place in Room** -> verify the live green/red Ghost preview, press **`R`** to rotate, and click a valid floor tile to place.
4. Select a **Classic Lamp** from Hand and place it **on top of the table** (`z` stack), then click the placed lamp to open the **Furni Stand** and click **Turn On** (or double-click the lamp) to verify the glowing shade state.
5. Click **Catalog** -> acquire a **Holodice** or **Mode Hatch** into Hand, place and test rolling (`1..6`) and opening/closing the hatch (confirming walkability changes dynamically when open vs closed).
6. Open **Catalog** -> **Spaces** tab -> apply a classic Wallpaper (e.g., `#208 Royal Plum` or `#301 Vintage Stripes`) and Floor (`#104 Checkerboard Diner` or `#101 Classic Oak Wood`) and confirm the entire isometric room repaints instantly with V7 `-16 RGB` left-wall shading.
7. Verify Public Spaces (`Welcome Lounge`, `Cafe Ole`) reject furniture placement and wall/floor changes with a friendly notice.
