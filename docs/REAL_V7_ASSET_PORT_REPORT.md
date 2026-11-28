# Hablox v1 — Authentic 1:1 2005–2006 Habbo Shockwave Asset Port Report

**Date:** 2026-11-28  
**Branch:** `arena/41cd6fa9-hablox-v1`  
**Milestone 4 Status:** **PAUSED** (awaiting user visual sign-off per explicit instruction)

---

## 1. Real Shockwave Cast Sources Acquired & Decoded

Because `h4bbo.net` is blocked by the sandbox outbound allowlist (GitHub, npm, PyPI only), we sourced the **genuine, uncompressed 2005–2006 Shockwave Habbo `.cst` Director casts** directly from GitHub (`StargazerDevelopments/Habbo-Client-V9` — including the October 17, 2005 UK Hotel View `entry.visual` + all V7–V9 shared casts) and decoded every bitmap member using the Shockwave Director binary decoder (`Webbanditten/shockwave-imager`: `MovieFile`, `BITD`, `CLUT` palette swapping, flood-fill matte white-key transparency, Shockwave Ink-41 tinting, `memberalias.index`, and exact `regPoint` anchors).

| Source `.cst` Cast | Ported Target Atlas | Sprites Ported | Key Original Assets Included |
| :--- | :--- | :---: | :--- |
| `hh_entry_uk.cst` (`entry.visual`, 17.10.2005) | `hotel_view` (`720x434`) | 1 full composite | `Habbo UK tower`, `Habbo UK garden`, `citybg_left/right`, 5 window layers, `hotel_flags1`, `bus1`, `cab1`, `line_of_trees`, 6 clouds, exact `#84CCE8`/`#6FAECA` sky |
| `hh_room_private.cst` (`floor_basic`, `wall_white`, `wall_vstripes1`, `wall_tiles1` CLUTs) | `room_arch` (`512x137`) | 12 | `flat_floor_0_a_0_0_0` single 64×40 tile + wood variant, `left_wallpart_0_a_0_0_0` / `right_wallpart_0_a_0_2_0` (solid, stripe, tile), `left_wallend_0_b_0_0_0`, `right_wallend_0_b_0_2_0`, `leftdoor_open`, `blockhilite` |
| `hh_interface.cst` + `hh_room.cst` | `ui_chrome` (`512x136`) | 29 | `alapalkki_bg`, `building_icon`, `navigator.room.icon`, `navigator.people.icon`, `hand_icon`, `brochure_icon`, `mes_lite_icon`, `credits_icon`, `club_icon`, `help_icon`, `badge ADM`, `badge HBA`, `badge NWB`, `habboclub_logo`, `info_plate`, `window.*`, `button.close.up/down`, `balloon.left/middle/pulse` |
| `hh_furni_drken.cst` + `hh_furni_armas.cst` | `furni` (`1024x577`) | 62 | All **20 classic furniture items** across all rotations (`0,2,4,6`) & interactive states: `chair_plasto` (red/blue), `chair_plasty` (green pod), `table_plasto_round`, `sofa_polyfon`, `sofachair_polyfon`, `table_polyfon_med`, `bardesk_polyfon`, `divider_poly3` (closed/open), `bed_polyfon_one`, `sofa_silo`, `table_silo_small`, `shelves_silo`, `soft_sofa_norja`, `table_norja_med`, `lamp_basic` (off/glowing on), `edice` (idle + 1..6), `red_tv` (off/on), `plant_yukka`, `doormat_plain` |
| `hh_people_1.cst` + `hh_people_2.cst` | `avatars` (`1024x620`) | 738 | All 13 Human Class EX layers (`sd, lh, ls, bd, sh, lg, ch, hd, fc, ey, hr, rh, rs`) in Ink-41 grayscale/white base for dynamic GPU `ImageColor3` tinting across all 8 directions, 4-frame `wlk`, `sit`, `lay`, `wav`, `spk`, `eyb`/`sml`/`sad`/`agr`, 4 male + 4 female hairstyles, 3 male + 3 female shirts, 2 male + 2 female trousers/skirts, and 2 shoe models |

**Total Ported 1:1 Sprites:** **842 sprites across 5 atlases** (`workspace_processed/v7_atlases/*.png` + lossless embedded Base64 palette-indexed RLE Luau packs in `src/shared/Assets/RealV7Pack_*.luau`).

---

## 2. How 1:1 Delivery Works Instantly in Roblox Studio

1. **Zero Manual Upload Friction (Works Immediately on Play):**
   - `src/shared/Assets/SpriteCodec.luau` decodes all 5 lossless palette-indexed RLE packs into RGBA8888 `buffer`s in pure Luau.
   - `src/client/Render/RealV7SpriteCache.luau` hydrates **only 5 `EditableImage` objects total** via `AssetService:CreateEditableImage` + `WritePixelsBuffer` + `Content.fromObject` (preloaded on boot in `Main.client.luau`), forcing `Enum.ResampleMode.Pixelated` on every `ImageLabel` for razor-sharp `1x` / `2x` classic pixels.
   - All sprite switching (walk cycles, gestures, furni rotations, dice/TV/lamp states) only updates `ImageRectOffset` & `ImageRectSize` at 60 FPS with zero per-frame allocations.
2. **Optional CDN Override:**
   - The 5 crisp PNG atlases are also exported to `workspace_processed/v7_atlases/atlas_*.png`. Pasting uploaded `rbxassetid://` IDs into `src/shared/Config/AssetManifest.luau` switches seamlessly to Roblox CDN delivery without touching any rendering code.
3. **Every Flat-`Frame` Client Renderer Replaced:**
   - `src/client/UI/HotelView.luau` — Real October 2005 Habbo UK Hotel View backdrop + classic floating welcome card.
   - `src/client/Render/FloorWallView.luau` — Real `hh_room_private.cst` floor tiles, walls (solid/stripe), wall end-caps, recessed doorway, and yellow `blockhilite` (15× fewer GUI instances than the old scanline frames).
   - `src/client/Render/FurniView.luau` — Real 1:1 Shockwave multi-layer furni sprites across all 20 items, rotations, and states.
   - `src/client/Avatar/AvatarView.luau` — Real 13-layer Shockwave avatars with hardware GPU Ink-41 tinting + real Habbo badge icons (`ADM`, `HBA`, `NWB`, `HC`).
   - `src/client/UI/Toolbar.luau` — Real `alapalkki_bg` toolbar + real Habbo pixel icons.
   - `src/client/UI/ChatBubbles.luau` — Real `balloon.left` + `balloon.middle` shirt-tinted chat balloons.
   - `src/client/UI/WindowManager.luau`, `HandWindow.luau`, `CatalogWindow.luau` — Real `button.close.up` chrome + real 1:1 furni sprite thumbnails inside Hand slots and Catalogue rows.

---

## 3. Automated Verification & Visual Proof Artifacts

All 6 automated verification gates passed (`python3 tools/verify_m3.py`):
- **Official `luau-analyze` Strict Typecheck:** **36/36 files — 0 errors**
- **Luau Syntax Check:** **65/65 scripts in `src/` — 0 errors**
- **Automated Luau Test Suite:** **32/32 tests passed** (including **Suite 16**, which decodes all 5 embedded 1:1 Shockwave RLE packs in headless Luau and verifies all 20 furni items, room architecture, UI chrome, Hotel View, and avatar layers; 150-entity depth-sort benchmark: **1.310 ms**)
- **Studio-Ready Playable Place:** `workspace_processed/hablox-v1-real-v7.rbxlx` (**1,420,334 bytes**, 65 scripts, 21 folders, **134/134 `require()` calls resolved**, 0 cross-module errors)

### Visual Proof Files (Rendered Directly from the Embedded Luau Atlas Bytes)
- `workspace_processed/v7_preview/05_simulated_room.png` — Full simulated 2005 Habbo room (real floors, walls, doorway, wall end-caps, yellow hiliter, furni, avatars, toolbar, chat balloon)
- `workspace_processed/v7_preview/04_hotel_view.png` — Full October 2005 Habbo UK Hotel View
- `workspace_processed/v7_preview/01_furni_atlas.png` — All 20 classic furniture items across rotations & interactive states
- `workspace_processed/v7_preview/02_avatars_atlas.png` — All 738 real Shockwave layered avatar sprites
- `workspace_processed/v7_atlases/atlas_room_arch.png` & `atlas_ui_chrome.png` — Room architecture & classic UI chrome atlases
