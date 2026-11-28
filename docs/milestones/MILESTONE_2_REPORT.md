# Milestone 2 Completion & Verification Report — Core Habbo Experience

**Project:** Hablox v1 (`Beppu1/hablox-v1`)
**Milestone:** 2 — Core Habbo Experience
**Date:** 2026-11-28
**Studio Artifact:** `workspace_processed/hablox-v1-m2.rbxlx` (327,344 bytes — 42 Luau scripts across 17 DataModel folders; gitignored build artifact, reproducible via `python3 tools/verify_m2.py`)

---

## 1. Executive Summary & Status Classification

Milestone 2 delivers the complete **Core Habbo Experience** on top of Milestone 1's pixel-exact 2D isometric engine: full 12 FPS multi-channel avatar animations, classic V7 25-digit look customization ("Change Your Look"), V7 badge chooser, classic bottom-right Info Stand (editable motto, self actions, player Whisper/Wave/Ignore), V7 shirt-tinted scrolling chat balloons backed by Roblox-compliant per-room `TextChatService` `TextChannel`s, classic Hotel View exterior, floating Z-ordered Shockwave desktop windows (`WindowManager`), classic Navigator (Public Spaces, Guest Rooms, Create Room), and V9 doorway-click room exit.

| Category | Status | Notes |
|---|---|---|
| Shared Pure-Luau M2 Systems (`AvatarAnimator`, `BadgeCatalog`, `ChatLogic`, `WindowLayoutLogic`, `RoomModels` public spaces, `PacketSchemas`) | **Implemented & Automated-Tested** | Zero strict `luau-analyze` errors; 100% covered in headless Luau VM test suite. |
| Server M2 Authority (`Validator`, `ChatService`, `RoomState`, `RoomManager`, `Main.server`) | **Implemented & Automated-Tested** | All pure-Luau logic verified headless; `TextChatService` per-room `TextChannel`s + `TextService:FilterStringAsync` wired in `Main.server.luau` (requires live Studio/Team Test run to validate live Roblox moderation service calls). |
| Client M2 Interface & Enhanced Avatar (`AvatarView`, `ClassicTheme`, `WindowManager`, `HotelView`, `NavigatorWindow`, `WardrobeWindow`, `BadgeWindow`, `InfoStand`, `RoomInfoWindow`, `ChatBubbles`, `Toolbar`, `RoomRenderer`, `RoomInputController`, `ClientNet`, `Main.client`) | **Implemented & Static-Verified; Requires Live Studio Verification** | All 42 scripts syntax-checked, 85/85 DataModel `require()` paths verified, cross-module symbol/method audit passed with 0 errors. Visual layout, dragging, multi-client chat bubbles, and `TextChatService` live delivery require manual execution in Roblox Studio (not available in Linux sandbox). |
| Licensed Shockwave Bitmap Sprite Atlases | **Deferred (Tracked as `HD-005` / `HD-007`)** | Built-in pixel-exact procedural geometry, layered avatars, and Hotel View work out of the box; `AssetManifest.luau` ready for drop-in `rbxassetid://` atlases in Milestone 5. |

---

## 2. Deliverables Implemented in Milestone 2

### 2.1 Shared Pure-Luau Modules (`src/shared/`)
- **`src/shared/Config/RoomModels.luau`** — Added 3 classic 2005–2006 Public Space models (`public_welcome_lounge`, `public_cafe`, `public_terrace`) alongside guest models (`model_a`..`model_d`), with `roomType`, `GuestModelIds`, `PublicModelIds`, and `isGuestModel()`.
- **`src/shared/Avatar/AvatarAnimator.luau`** — 12 FPS multi-channel animation state machine verified against V7 `Human Class EX.ls` & `Bodypart Class EX.ls`: posture (`std`, `wlk`, `sit`, `lay`, `dance` styles 1–4), waving (`wav`), speaking mouth-flap (`spk`) with exact V7 even-frame `eyeYFix = -1`, facial gestures (`sml`, `sad`, `agr`, `srp`), blinking, prolonged-idle `Zzz`, `clampHeadDirection()` (±1 ring wrap-around), and exact `getV7LayerOrder()` matching `arrangeParts()`.
- **`src/shared/Avatar/BadgeCatalog.luau`** — Starter classic badges (`NEW`, `HC1`, `HC2`, `GLD`) with colors, glyphs, titles, and descriptions.
- **`src/shared/Social/ChatLogic.luau`** — V7 shirt-tinted balloon RGB calculation (`computeBalloonRGB`, exact ×0.9 darkening when `R+G+B >= 600` from `Balloon Manager.ls`), `TextChatService` metadata encode/decode (`CHAT`/`SHOUT`/`WHISPER`), classic emoticon detection (`:)`, `:(`, `>:(`, `:o`, `o/`), colon commands (`:sit`, `:stand`, `:wave`, `:dance 1..4`), V7 `FloodBlocker`, and V7 `IgnoreList` (`Ignore List Class.ls`).
- **`src/shared/UI/WindowLayoutLogic.luau`** — Pure-Luau Z-order focus stack and viewport safe-area clamping math (reserving 46px bottom toolbar).
- **`src/shared/Net/PacketSchemas.luau`** — Extended with M2 avatar social fields (`motto`, `badgeCode`, `badgeVisible`, `ownedBadges`, `danceStyle`), room directory summaries, and M2 RemoteEvent names (`RequestLeaveRoom`, `RequestNavigatorList`, `RequestCreateRoom`, `RequestUpdateLook`, `RequestUpdateMotto`, `RequestSetBadge`, `RequestAvatarAction`, `RequestLookAt`, `LeftRoom`, `NavigatorList`, `AvatarUpdated`).

### 2.2 Server Authoritative Systems (`src/server/`)
- **`src/server/Security/Validator.luau`** — Zero-trust validators for 25-digit V7 figure strings, gender (`M`/`F`), bounded mottos (control-character stripped), badge codes, avatar actions (`wave`/`sit`/`stand`/`dance 1..4`), and guest room creation (name, description, modelId, 10–50 capacity).
- **`src/server/Social/ChatService.luau`** — Pure-Luau policy engine backing `TextChannel.ShouldDeliverCallback`: enforces room membership parity, private `WHISPER` delivery isolation (sender + target only), V7 `FloodBlocker` mute, once-per-`messageId` emoticon speak/wave triggers, and colon-command execution with bubble suppression.
- **`src/server/Room/RoomState.luau`** — Extended with M2 room metadata (`description`, `ownerUserId`, `ownerName`, `roomType`) and server-authoritative social state updates (`updateAvatarLook`, `updateAvatarMotto`, `setAvatarBadge`, `triggerAvatarAction`, `lookAtTile`, `emitAvatarSpeak`) broadcasting compact `AvatarUpdated` deltas.
- **`src/server/Room/RoomManager.luau`** — Provisions 3 Public Spaces (`Welcome Lounge`, `Cafe Ole`, `Sun Terrace`) + 4 starter Guest Rooms (`model_a`..`model_d`), defaults joiners into `Welcome Lounge`, supports dynamic Guest Room creation (rejecting public layouts), room leaving to Hotel View, badge ownership checks, per-action token-bucket rate limits, and injectable `onPlayerRoomChanged` + `filterPersistentText` hooks.
- **`src/server/Main.server.luau`** — Provisions per-room `TextChatService` `TextChannel`s (`HabloxRoomChannels/Room_<roomId>`), syncs `AddUserAsync` / `TextSource` cleanup on room changes, binds `ShouldDeliverCallback` to `ChatService`, and filters persisted non-chat UGC (mottos, room names, room descriptions) via `TextService:FilterStringAsync`.

### 2.3 Client Interface & Enhanced Avatar (`src/client/`)
- **`src/client/Avatar/AvatarView.luau`** — Upgraded with `AvatarAnimator`, 4 classic dances, waving left arm, speaking mouth-flap + `-1px` eye bob, facial gestures, blink, floating `Zzz`, independent head turning, V7 layer Z-ordering, yellow selection arrow, badge pip, stage hit-testing, and shirt RGB export.
- **`src/client/UI/ClassicTheme.luau` & `WindowManager.luau`** — Authentic 2005–2006 Habbo Shockwave palette (1px dark borders, bevel titlebars, warm silver bodies, gold active tabs) with draggable Z-stacked windows clamped inside the viewport.
- **`src/client/UI/HotelView.luau`** — Classic exterior skyline backdrop shown when outside any room, with live hotel stats and quick actions (`Enter Welcome Lounge`, `Hotel Navigator`, `Change Your Look`).
- **`src/client/UI/NavigatorWindow.luau`** — Three-tab classic Navigator (`Public Spaces`, `Guest Rooms`, `Create Room`) with occupancy fill badges, owner display, reload button, and room creation form.
- **`src/client/UI/WardrobeWindow.luau`** — Classic "Change Your Look" editor with rotatable live pixel preview, M/F toggle, Hair/Skin/Shirt/Pants/Shoes tabs, style arrows, V7 color swatches, Randomize, and Save Changes.
- **`src/client/UI/BadgeWindow.luau`** — Classic V7 Badge Chooser (`<`/`>` browse, emblem preview, Show/Hide toggle, Save).
- **`src/client/UI/InfoStand.luau`** — Classic bottom-right avatar inspection card with live mini-portrait, badge, inline motto editor (for self), self actions (`Wave`, `Sit`/`Stand`, `Dance 1-4`, `Change Look`, `My Badges`), and other-player actions (`Whisper`, `Wave`, `Ignore`/`Unignore`).
- **`src/client/UI/RoomInfoWindow.luau`** — Room details window with owner, description, occupancy count, and `Leave Room (Hotel View)`.
- **`src/client/UI/ChatBubbles.luau`** — Authentic V7 `Balloon Manager` (max 6 visible bubbles, 21px row pitch, 4000ms auto-scroll, smooth upward step, shirt-tinted background, `CHAT` plain / `SHOUT` bold / `WHISPER` italic, anchored to speaker's screen X).
- **`src/client/UI/Toolbar.luau`** — Classic 46px bottom bar with navigation buttons, Say/Shout mode toggle, active Whisper chip, chat TextBox, zoom toggle, and quick action buttons.
- **`src/client/Render/RoomRenderer.luau`, `Input/RoomInputController.luau`, `Net/ClientNet.luau`, `Main.client.luau`** — Wired end-to-end; suppresses default Roblox CoreGui and default `TextChatService` window/input bar so only classic Habbo UI renders.

---

## 3. Automated Verification Results (`python3 tools/verify_m2.py`)

All 6 automated verification gates passed on the final codebase:

1. **Strict `luau-analyze` Typecheck (25 files — all `src/shared/`, pure `src/server/`, and `tests/`):** `PASS` (0 errors).
2. **Luau Syntax Parse Check (all 42 scripts in `src/`):** `PASS` (0 syntax errors).
3. **Headless Luau VM Automated Test Suite (`tests/run_tests.luau`, 11 suites):** `PASS` — **24/24 passed, 0 failed**.
   - DepthSortEngine 150-entity benchmark: **1.265 ms** (well under 16.6 ms 60 FPS frame budget).
   - Verified doorway walkability invariant across **all 7 models** (4 guest + 3 public).
   - Verified `AvatarAnimator`, `ChatLogic`, `FloodBlocker`, `IgnoreList`, `WindowLayoutLogic`, `ChatService` (whisper privacy + colon commands + emotes), and `RoomManager` M2 end-to-end flows.
4. **Studio Place Build (`tools/build_rbxlx.py`):** `PASS` — built `workspace_processed/hablox-v1-m2.rbxlx` (327,344 bytes, 42 scripts across 17 folders).
5. **Independent DataModel `require()` Graph Verification:** `PASS` — **85/85 `require()` calls resolved cleanly** against the generated XML DataModel hierarchy.
6. **Cross-Module Symbol & Client Method Static Audit:** `PASS` — 0 unresolved `Constants.*`, `RemoteNames.*`, `ClassicTheme.*`, or `Main.client` method calls.

### Defects Caught & Fixed Pre-Delivery
- **Strict solver narrowing in `AvatarAnimator.setPosture()`** — Caught immediately by `luau-analyze`; fixed with explicit string comparison before union state transition.
- **Client-to-Shared & M1 Stage API alignment** — Caught during M2 verification audit (`CameraController` stage-frame model, `FloorWallView` constructor, `SpritePool` API, `FigureCodec.resolvePartRGB`, `BadgeCatalog` field names, `ChatLogic.computeBalloonRGB`, `IgnoreList.toggleIgnored`, `WindowLayoutLogic` method signatures, and `Constants.AVATAR_STD_*` / `BALLOON_*` constants). All resolved and guarded permanently by Gate 6 in `tools/verify_m2.py`.

---

## 4. Manual Roblox Studio Verification Checklist (Developer Action Required)

Because this Linux environment has no Roblox Studio GUI or multi-client runtime, please run the following manual checks in Roblox Studio with `workspace_processed/hablox-v1-m2.rbxlx`:

1. **Single-Client Playtest (F5):**
   - Confirm default Roblox 3D character, CoreGui HUD, and Roblox default chat window are hidden.
   - Confirm spawning into **Welcome Lounge** with crisp 2:1 isometric tiles, shaded walls, doorway cutout, and classic bottom toolbar.
   - Click yourself -> verify Info Stand opens; edit motto and save; test **Wave**, **Sit/Stand**, **Dance 1–4**.
   - Open **Look** (Wardrobe) -> change hair/skin/shirt/pants/shoes colors, rotate preview, save -> verify live room avatar updates immediately.
   - Open **Badges** -> browse `NEW`/`HC1`/`GLD`, toggle Hide/Show -> verify nameplate badge pip updates.
   - Open **Navigator** -> switch between **Public Spaces** (`Welcome Lounge`, `Cafe Ole`, `Sun Terrace`) and **Guest Rooms** (`Model A`–`Model D`); create a new Guest Room on the **Create Room** tab -> verify automatic entry into your new room.
   - Drag multiple floating windows (`Navigator`, `Look`, `Badges`, `Room Info`) -> verify clicking brings each window to the front and clamps cleanly above the bottom toolbar.
   - Click **Hotel** (or click the doorway tile while standing on it) -> verify clean transition to **Hotel View** and re-entry into **Welcome Lounge**.
2. **2-Client Local Server Test (Test tab -> Local Server -> 2 Players):**
   - Confirm both avatars appear in `Welcome Lounge` and see each other walk smoothly at 500ms/tile.
   - Send **Say**, **Shout**, and **Whisper** (via Info Stand -> Whisper) messages -> verify V7 shirt-tinted balloons scroll upward, Shout renders bold, Whisper delivers ONLY to sender and target (verify with 3rd player if desired), emoticons (`:)`, `:(`, `:o`, `o/`) animate face/wave, and colon commands (`:sit`, `:dance 2`) trigger animations without printing a chat balloon.
   - Click the other player -> test **Ignore** -> verify their subsequent chat balloons are suppressed locally until **Unignore** is clicked.
   - Verify persistent filtering (`TextService`) on mottos and custom room names/descriptions.

---

## 5. Historical Discrepancies Updated

- Added `HD-007` (procedural pixel-exact Hotel View & layered avatars pending licensed bitmap atlases) and `HD-008` (in-memory M2 rooms ahead of M4 DataStore/MemoryStore persistence) to `docs/HISTORICAL_DISCREPANCY_REGISTER.md`.

---

## 6. Readiness for Milestone 3

All Milestone 2 architecture, security boundaries, social systems, and classic UI foundations are implemented and verified across all 6 automated gates. Once you complete the manual Studio check (or whenever you give the go-ahead), we are ready to proceed to **Milestone 3 — Furniture and Room Building** (structured furni definitions, catalogue, inventory/Hand, placement, rotation, stacking, multi-tile footprints, sit/lay interactions, floor/wall customization, and room ownership controls).
