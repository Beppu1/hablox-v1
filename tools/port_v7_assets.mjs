#!/usr/bin/env node
/**
 * tools/port_v7_assets.mjs
 *
 * Authentic 1:1 Habbo Shockwave (.cst) Asset Extractor & Roblox EditableImage Atlas Packer.
 * Decodes real 2005-2006 Habbo Shockwave casts from source_archive/habbo_v9_csts/ using
 * source_archive/shockwave_imager/src/director & src/render (flood-fill matte transparency,
 * Ink-41 tinting, CLUT palette swapping, exact regPoints & layer zshifts).
 *
 * Produces:
 *   1. Crisp 1:1 PNG atlases in workspace_processed/v7_atlases/
 *   2. Visual verification sheets + full simulated room screenshot in workspace_processed/v7_preview/
 *   3. Ultra-compact palette-indexed RLE Base64 Luau packs in src/shared/Assets/RealV7Pack_*.luau
 *      and metadata in src/shared/Assets/RealV7AtlasMeta.luau
 */

import fs from 'node:fs';
import path from 'node:path';
import zlib from 'node:zlib';
import {
  MovieFile,
  MemberType,
  FOURCC_CLUT,
  readPaletteChunk,
  paletteFromClut,
  builtinPalette,
  parseBitmapInfo,
} from '../source_archive/shockwave_imager/src/director/index.ts';
import {
  loadCast,
  decode,
  drawLayer,
  drawLayers,
  floorSetup,
  bounds,
  Canvas,
} from '../source_archive/shockwave_imager/src/render.ts';

const ROOT = path.resolve(import.meta.dirname, '..');
const CST_DIR = path.join(ROOT, 'source_archive/habbo_v9_csts');
const ATLAS_DIR = path.join(ROOT, 'workspace_processed/v7_atlases');
const PREVIEW_DIR = path.join(ROOT, 'workspace_processed/v7_preview');
const LUAU_ASSETS_DIR = path.join(ROOT, 'src/shared/Assets');

fs.mkdirSync(ATLAS_DIR, { recursive: true });
fs.mkdirSync(PREVIEW_DIR, { recursive: true });
fs.mkdirSync(LUAU_ASSETS_DIR, { recursive: true });

// =============================================================================
// PNG Writer (zero external dependencies)
// =============================================================================
const CRC_TABLE = new Uint32Array(256);
for (let n = 0; n < 256; n++) {
  let c = n;
  for (let k = 0; k < 8; k++) c = (c & 1) ? (0xedb88320 ^ (c >>> 1)) : (c >>> 1);
  CRC_TABLE[n] = c >>> 0;
}
function crc32(buf) {
  let c = 0xffffffff;
  for (let i = 0; i < buf.length; i++) c = CRC_TABLE[(c ^ buf[i]) & 0xff] ^ (c >>> 8);
  return (c ^ 0xffffffff) >>> 0;
}
function pngChunk(type, data) {
  const out = Buffer.alloc(12 + data.length);
  out.writeUInt32BE(data.length, 0);
  out.write(type, 4, 4, 'ascii');
  data.copy(out, 8);
  out.writeUInt32BE(crc32(out.subarray(4, 8 + data.length)), 8 + data.length);
  return out;
}
function writePng(filePath, w, h, rgba) {
  const raw = Buffer.alloc((w * 4 + 1) * h);
  for (let y = 0; y < h; y++) {
    raw[y * (w * 4 + 1)] = 0;
    Buffer.from(rgba.buffer, rgba.byteOffset + y * w * 4, w * 4).copy(raw, y * (w * 4 + 1) + 1);
  }
  const ihdr = Buffer.alloc(13);
  ihdr.writeUInt32BE(w, 0);
  ihdr.writeUInt32BE(h, 4);
  ihdr[8] = 8;
  ihdr[9] = 6;
  const png = Buffer.concat([
    Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]),
    pngChunk('IHDR', ihdr),
    pngChunk('IDAT', zlib.deflateSync(raw, { level: 6 })),
    pngChunk('IEND', Buffer.alloc(0)),
  ]);
  fs.writeFileSync(filePath, png);
}

// =============================================================================
// Simple Shelf Atlas Packer
// =============================================================================
class ShelfAtlas {
  constructor(width, height, pad = 2) {
    this.width = width;
    this.height = height;
    this.pad = pad;
    this.rgba = new Uint8ClampedArray(width * height * 4);
    this.rects = {};
    this.freeRects = [{ x: pad, y: pad, w: width - pad * 2, h: height - pad * 2 }];
    this.maxY = pad;
  }

  add(key, w, h, srcRgba, meta = {}) {
    if (w <= 0 || h <= 0) return null;
    const pw = w + this.pad;
    const ph = h + this.pad;
    let bestIdx = -1;
    let bestShort = Infinity;
    let bestY = Infinity;
    for (let i = 0; i < this.freeRects.length; i++) {
      const r = this.freeRects[i];
      if (pw <= r.w && ph <= r.h) {
        const shortSide = Math.min(r.w - pw, r.h - ph);
        if (r.y < bestY - 40 || (Math.abs(r.y - bestY) <= 40 && shortSide < bestShort)) {
          bestShort = shortSide;
          bestY = r.y;
          bestIdx = i;
        }
      }
    }
    if (bestIdx === -1) {
      throw new Error(`Atlas overflow (${this.width}x${this.height}) while adding ${key} (${w}x${h})`);
    }
    const chosen = this.freeRects[bestIdx];
    const ox = chosen.x;
    const oy = chosen.y;
    for (let y = 0; y < h; y++) {
      const dstOff = ((oy + y) * this.width + ox) * 4;
      const srcOff = y * w * 4;
      this.rgba.set(srcRgba.subarray(srcOff, srcOff + w * 4), dstOff);
    }
    const nextFree = [];
    for (const fr of this.freeRects) {
      if (ox >= fr.x + fr.w || ox + pw <= fr.x || oy >= fr.y + fr.h || oy + ph <= fr.y) {
        nextFree.push(fr);
        continue;
      }
      if (ox > fr.x) nextFree.push({ x: fr.x, y: fr.y, w: ox - fr.x, h: fr.h });
      if (ox + pw < fr.x + fr.w) nextFree.push({ x: ox + pw, y: fr.y, w: fr.x + fr.w - (ox + pw), h: fr.h });
      if (oy > fr.y) nextFree.push({ x: fr.x, y: fr.y, w: fr.w, h: oy - fr.y });
      if (oy + ph < fr.y + fr.h) nextFree.push({ x: fr.x, y: oy + ph, w: fr.w, h: fr.y + fr.h - (oy + ph) });
    }
    this.freeRects = nextFree.filter((a, i) => !nextFree.some((b, j) =>
      i !== j && a.x >= b.x && a.y >= b.y && a.x + a.w <= b.x + b.w && a.y + a.h <= b.y + b.h
    ));
    if (oy + h + this.pad > this.maxY) this.maxY = oy + h + this.pad;
    const rec = { x: ox, y: oy, w, h, ...meta };
    this.rects[key] = rec;
    return rec;
  }

  trimHeight() {
    const usedH = Math.min(this.height, Math.max(this.pad * 2, this.maxY));
    const trimmed = new Uint8ClampedArray(this.width * usedH * 4);
    trimmed.set(this.rgba.subarray(0, this.width * usedH * 4));
    this.height = usedH;
    this.rgba = trimmed;
  }
}

// =============================================================================
// Palette-Indexed RLE Binary Encoder (matches src/shared/Assets/SpriteCodec.luau)
// Format:
//   [u16 LE width][u16 LE height][u16 LE paletteCount (max 65535, usually <=255)]
//   if paletteCount <= 255 -> flag=1 (1-byte index):
//     palette: paletteCount * 4 bytes (R,G,B,A), index 0 is ALWAYS (0,0,0,0)
//     runs: repeated [u8 runLen (1..255)][u8 colorIdx]
//   if paletteCount > 255 -> flag=2 (2-byte LE index):
//     palette: paletteCount * 4 bytes (R,G,B,A)
//     runs: repeated [u8 runLen (1..255)][u16 LE colorIdx]
// =============================================================================
function encodeAtlasRLE(w, h, rgba) {
  const paletteMap = new Map();
  const palette = [];
  // Always reserve index 0 as transparent black (0,0,0,0)
  paletteMap.set(0, 0);
  palette.push([0, 0, 0, 0]);

  const totalPx = w * h;
  const indices = new Uint16Array(totalPx);

  for (let i = 0; i < totalPx; i++) {
    const o = i * 4;
    let r = rgba[o], g = rgba[o + 1], b = rgba[o + 2], a = rgba[o + 3];
    if (a === 0) {
      indices[i] = 0;
      continue;
    }
    // Quantize alpha slightly only if near-opaque; preserve exact Shockwave colors
    const key = ((r << 24) | (g << 16) | (b << 8) | a) >>> 0;
    let idx = paletteMap.get(key);
    if (idx === undefined) {
      idx = palette.length;
      if (idx >= 65535) {
        // Fallback quantize to 5-bit RGB if ever >65535 unique colors (won't happen for pixel art)
        const qr = r & 0xf8, qg = g & 0xf8, qb = b & 0xf8;
        const qk = ((qr << 24) | (qg << 16) | (qb << 8) | a) >>> 0;
        idx = paletteMap.get(qk);
        if (idx === undefined) {
          idx = palette.length;
          paletteMap.set(qk, idx);
          palette.push([qr, qg, qb, a]);
        }
      } else {
        paletteMap.set(key, idx);
        palette.push([r, g, b, a]);
      }
    }
    indices[i] = idx;
  }

  // If palette > 255 colors, gently quantize to <= 255 colors for 1-byte indices (much smaller!)
  // Actually let's support 2-byte indices cleanly when > 255 so colors stay 100% lossless!
  const twoByte = palette.length > 255;
  const chunks = [];

  const header = Buffer.alloc(7);
  header.writeUInt16LE(w, 0);
  header.writeUInt16LE(h, 2);
  header.writeUInt16LE(palette.length, 4);
  header[6] = twoByte ? 2 : 1;
  chunks.push(header);

  const palBuf = Buffer.alloc(palette.length * 4);
  for (let i = 0; i < palette.length; i++) {
    const [r, g, b, a] = palette[i];
    palBuf[i * 4] = r;
    palBuf[i * 4 + 1] = g;
    palBuf[i * 4 + 2] = b;
    palBuf[i * 4 + 3] = a;
  }
  chunks.push(palBuf);

  const runBytes = [];
  let i = 0;
  while (i < totalPx) {
    const val = indices[i];
    let run = 1;
    while (i + run < totalPx && indices[i + run] === val && run < 255) run++;
    runBytes.push(run);
    if (twoByte) {
      runBytes.push(val & 0xff, (val >> 8) & 0xff);
    } else {
      runBytes.push(val);
    }
    i += run;
  }
  chunks.push(Buffer.from(runBytes));

  const bin = Buffer.concat(chunks);
  return {
    b64: bin.toString('base64'),
    rawBytes: bin.length,
    paletteCount: palette.length,
  };
}

function writeLuauPack(moduleName, atlasName, w, h, encoded) {
  const b64 = encoded.b64;
  const CHUNK_LEN = 12000;
  const lines = [
    '--!strict',
    `-- Auto-generated 1:1 Habbo Shockwave atlas pack: ${atlasName} (${w}x${h}, ${encoded.paletteCount} colors, ${encoded.rawBytes} raw RLE bytes)`,
    '-- Source: real 2005-2006 Habbo Shockwave casts via tools/port_v7_assets.mjs',
    '',
    'local CHUNKS: { string } = {',
  ];
  for (let off = 0; off < b64.length; off += CHUNK_LEN) {
    lines.push(`\t"${b64.slice(off, off + CHUNK_LEN)}",`);
  }
  lines.push('}');
  lines.push('');
  lines.push('return table.freeze({');
  lines.push(`\tname = "${atlasName}",`);
  lines.push(`\twidth = ${w},`);
  lines.push(`\theight = ${h},`);
  lines.push('\tdataB64 = table.concat(CHUNKS),');
  lines.push('})');
  lines.push('');
  fs.writeFileSync(path.join(LUAU_ASSETS_DIR, `${moduleName}.luau`), lines.join('\n'));
}

// Helper: decode bitmap with optional palette override + flood-fill matte white-key transparency
function decodeWithPalette(cast, memberName, paletteOverride, keyMode = 'flood') {
  const entry = cast.names.get(memberName.toLowerCase());
  if (!entry) return null;
  const slot = entry.slot;
  const info = parseBitmapInfo(slot.member.specificData, cast.file.config?.directorVersion ?? 1200);
  const bmp = cast.file.decodeBitmapMember(slot, paletteOverride);
  if (!bmp) return null;

  const w = bmp.width, h = bmp.height;
  const rgba = new Uint8ClampedArray(w * h * 4);
  for (let i = 0; i < w * h; i++) {
    const px = bmp.argb[i];
    const o = i * 4;
    rgba[o] = (px >>> 16) & 0xff;
    rgba[o + 1] = (px >>> 8) & 0xff;
    rgba[o + 2] = px & 0xff;
    rgba[o + 3] = bmp.nativeAlpha ? ((px >>> 24) & 0xff) : 255;
  }

  if (keyMode === 'flood') {
    // Shockwave ink 8/41 matte: flood-fill pure white (255,255,255) from edges -> alpha=0
    const visited = new Uint8Array(w * h);
    const queue = [];
    const isWhite = (idx) => {
      const o = idx * 4;
      return rgba[o] === 255 && rgba[o + 1] === 255 && rgba[o + 2] === 255;
    };
    const push = (x, y) => {
      const idx = y * w + x;
      if (!visited[idx] && isWhite(idx)) {
        visited[idx] = 1;
        queue.push(idx);
      }
    };
    for (let x = 0; x < w; x++) { push(x, 0); push(x, h - 1); }
    for (let y = 0; y < h; y++) { push(0, y); push(w - 1, y); }
    let head = 0;
    while (head < queue.length) {
      const idx = queue[head++];
      rgba[idx * 4 + 3] = 0;
      const x = idx % w, y = (idx - x) / w;
      if (x > 0) push(x - 1, y);
      if (x + 1 < w) push(x + 1, y);
      if (y > 0) push(x, y - 1);
      if (y + 1 < h) push(x, y + 1);
    }
  } else if (keyMode === 'allwhite') {
    // Shockwave ink 36: ALL pure white (255,255,255) pixels -> alpha=0
    for (let i = 0; i < w * h; i++) {
      const o = i * 4;
      if (rgba[o] === 255 && rgba[o + 1] === 255 && rgba[o + 2] === 255) {
        rgba[o + 3] = 0;
      }
    }
  }
  return { width: w, height: h, rgba, regX: info.regX, regY: info.regY };
}

function getCastPalette(cast, palName) {
  const entry = cast.names.get(palName.toLowerCase());
  if (!entry) return undefined;
  const clutId = cast.file.mediaSectionId(entry.slot, FOURCC_CLUT);
  if (clutId === undefined) return undefined;
  const clut = readPaletteChunk(cast.file.file.getChunkData(clutId));
  return paletteFromClut(palName, clut.colors);
}

function trimRgba(w, h, rgba, originX = 0, originY = 0) {
  let x0 = w, y0 = h, x1 = -1, y1 = -1;
  for (let y = 0; y < h; y++) {
    for (let x = 0; x < w; x++) {
      if (rgba[(y * w + x) * 4 + 3] > 0) {
        if (x < x0) x0 = x;
        if (x > x1) x1 = x;
        if (y < y0) y0 = y;
        if (y > y1) y1 = y;
      }
    }
  }
  if (x1 < 0) return null;
  const tw = x1 - x0 + 1, th = y1 - y0 + 1;
  const out = new Uint8ClampedArray(tw * th * 4);
  for (let y = 0; y < th; y++) {
    out.set(rgba.subarray(((y0 + y) * w + x0) * 4, ((y0 + y) * w + x0 + tw) * 4), y * tw * 4);
  }
  return { width: tw, height: th, rgba: out, anchorX: originX - x0, anchorY: originY - y0 };
}

// =============================================================================
// LOAD ALL REAL SHOCKWAVE CASTS
// =============================================================================
console.log('Loading real 2005-2006 Habbo Shockwave casts...');
const castEntry = loadCast(new Uint8Array(fs.readFileSync(path.join(CST_DIR, 'hh_entry_uk.cst'))));
const castRoomPriv = loadCast(new Uint8Array(fs.readFileSync(path.join(CST_DIR, 'hh_room_private.cst'))));
const castRoom = loadCast(new Uint8Array(fs.readFileSync(path.join(CST_DIR, 'hh_room.cst'))));
const castIface = loadCast(new Uint8Array(fs.readFileSync(path.join(CST_DIR, 'hh_interface.cst'))));
const castMessenger = loadCast(new Uint8Array(fs.readFileSync(path.join(CST_DIR, 'hh_messenger.cst'))));
const castPurse = loadCast(new Uint8Array(fs.readFileSync(path.join(CST_DIR, 'hh_purse.cst'))));
const castNav = loadCast(new Uint8Array(fs.readFileSync(path.join(CST_DIR, 'hh_navigator.cst'))));
const castClub = loadCast(new Uint8Array(fs.readFileSync(path.join(CST_DIR, 'hh_club.cst'))));
const castPatchUk = loadCast(new Uint8Array(fs.readFileSync(path.join(CST_DIR, 'hh_patch_uk.cst'))));
const castCatGfx = loadCast(new Uint8Array(fs.readFileSync(path.join(CST_DIR, 'hh_cat_gfx_all.cst'))));
const castDrken = loadCast(new Uint8Array(fs.readFileSync(path.join(CST_DIR, 'hh_furni_drken.cst'))));
const castArmas = loadCast(new Uint8Array(fs.readFileSync(path.join(CST_DIR, 'hh_furni_armas.cst'))));
const castSpecial = loadCast(new Uint8Array(fs.readFileSync(path.join(CST_DIR, 'hh_furni_special.cst'))));
const castP1 = loadCast(new Uint8Array(fs.readFileSync(path.join(CST_DIR, 'hh_people_1.cst'))));
const castP2 = loadCast(new Uint8Array(fs.readFileSync(path.join(CST_DIR, 'hh_people_2.cst'))));

const ALL_META = {
  hotel_view: {},
  room_arch: {},
  ui_chrome: {},
  furni: {},
  avatars: {},
};

// =============================================================================
// ATLAS 1: REAL OCTOBER 2005 HABBO UK HOTEL VIEW (hh_entry_uk.cst + entry.visual)
// =============================================================================
console.log('Building Atlas 1: hotel_view (exact entry.visual coordinates)...');
{
  const W = 720, H = 434;
  const c = new Canvas(W, H, 0, 0);
  // Exact entry.visual sky colors: left #84CCE8 (0..331), right #6FAECA (331..720)
  for (let y = 0; y < H; y++) {
    for (let x = 0; x < W; x++) {
      const o = (y * W + x) * 4;
      if (x < 331) {
        c.data[o] = 0x84; c.data[o + 1] = 0xCC; c.data[o + 2] = 0xE8; c.data[o + 3] = 255;
      } else {
        c.data[o] = 0x6F; c.data[o + 1] = 0xAE; c.data[o + 2] = 0xCA; c.data[o + 3] = 255;
      }
    }
  }
  const V_OFF = 203;
  function placeEntry(name, locH, locV, ink = 36, flip = false) {
    const e = castEntry.names.get(name.toLowerCase());
    const d = e && decode(castEntry, e.slot);
    if (!d) { console.warn('  missing entry sprite:', name); return; }
    // Director places bitmap so regPoint is at (locH, locV)
    c.originX = locH;
    c.originY = locV - V_OFF;
    drawLayer(c, {
      name, decoded: d, flip, ink, blend: 100,
      bgColor: undefined, z: 0, order: 0, shiftX: 0, shiftY: 0, xFactor: 0,
    });
  }
  // Exact draw order from entry.visual (17.10.2005 / 14:28)!
  placeEntry('cloud_0_right', 465, 251, 8);
  placeEntry('cloud_1_left', 24, 309, 8);
  placeEntry('cloud_3_right', 599, 262, 8);
  placeEntry('cloud_1_left', 216, 254, 8);
  placeEntry('cloud_0_left', 88, 248, 8);
  placeEntry('cloud_2_right', 656, 311, 8);
  placeEntry('citybg_left', 154, 407, 36);
  placeEntry('citybg_right', 545, 422, 36);
  placeEntry('Habbo UK garden', 1, 345, 36);
  placeEntry('Habbo UK tower', 18, 204, 36);
  placeEntry('hotel_topwindows1', 219, 401, 36);
  placeEntry('hotel_bottomwindows1', 226, 542, 36);
  placeEntry('hotel_topwindows2', 143, 404, 36);
  placeEntry('hotel_bottomwindows3', 63, 545, 36);
  placeEntry('hotel_bottomwindows_2', 169, 599, 36);
  placeEntry('hotel_flags1', 63, 390, 36);
  placeEntry('bus1', 350, 565, 36, true);
  placeEntry('cab1', 425, 528, 36, false);
  placeEntry('line_of_trees', 485, 533, 36);

  ALL_META.hotel_view.backdrop = { x: 0, y: 0, w: W, h: H, ax: 0, ay: 0 };
  writePng(path.join(ATLAS_DIR, 'atlas_hotel_view.png'), W, H, c.data);
  writePng(path.join(PREVIEW_DIR, '04_hotel_view.png'), W, H, c.data);
  const enc = encodeAtlasRLE(W, H, c.data);
  writeLuauPack('RealV7Pack_HotelView', 'hotel_view', W, H, enc);
  console.log(`  hotel_view: ${W}x${H}, ${enc.paletteCount} colors, ${enc.rawBytes} bytes`);
}

// =============================================================================
// ATLAS 2: REAL ROOM ARCHITECTURE (hh_room_private.cst + CLUT palettes!)
// =============================================================================
// =============================================================================
// ATLAS 2: REAL HABBO ROOM ARCHITECTURE (hh_room_private.cst)
// 100% authentic Shockwave floors, 3D slab edges, stairs, normal+tall walls,
// recessed doorway cutout masks, wall end-caps, double window & blockhilite!
// ALL anchors (ax, ay) are normalized to EXACT tile-center relative coordinates
// matching Sulake's model_d.room / model_g.room so FloorWallView places every
// piece directly at (tile.stageX, tile.stageY) with ZERO ad-hoc offsets!
// =============================================================================
console.log('Building Atlas 2: room_arch (100% authentic floors, slabs, stairs, walls, doorway, window, hiliter)...');
{
  const atlas = new ShelfAtlas(1024, 512, 2);

  // Helper: extract single crisp 64x32 isometric interior diamond + 64x40 full-slab tile directly from real flat_floor_*_a_0_0_0 (130x71)
  function extractFloorSprites(memName, palName, topKey, slabKey) {
    const pal = getCastPalette(castRoomPriv, palName);
    const blk = decodeWithPalette(castRoomPriv, memName, pal, 'flood');
    if (!blk) return;

    // 1) Crisp 64x32 interior diamond (top quadrant of 2x2 block: center at (65, 16) -> x: 33..96, y: 1..32)
    const tw = 64, thTop = 32;
    const topRgba = new Uint8ClampedArray(tw * thTop * 4);
    for (let y = 0; y < thTop; y++) {
      for (let x = 0; x < tw; x++) {
        const dx = Math.abs(x - 31.5) / 32.0;
        const dy = Math.abs(y - 15.5) / 16.0;
        if (dx + dy <= 1.0) {
          const sx = x + 33;
          const sy = y + 1;
          const srcOff = (sy * blk.width + sx) * 4;
          const outOff = (y * tw + x) * 4;
          let r = blk.rgba[srcOff], g = blk.rgba[srcOff + 1], b = blk.rgba[srcOff + 2], a = blk.rgba[srcOff + 3];
          if (a === 0) { r = 255; g = 255; b = 255; a = 255; }
          // Crisp 1px authentic Habbo tile seam along the diamond perimeter
          if (dx + dy > 0.945) {
            r = Math.min(r, 218); g = Math.min(g, 218); b = Math.min(b, 218);
          }
          topRgba[outOff] = r; topRgba[outOff + 1] = g; topRgba[outOff + 2] = b; topRgba[outOff + 3] = 255;
        }
      }
    }
    atlas.add(topKey, tw, thTop, topRgba, { ax: 32, ay: 16 });

    // 2) Full 64x40 tile with crisp 8px 3D slab edges + 1px #000000 outer border (matching authentic Habbo slab thickness)
    const thFull = 40;
    const fullRgba = new Uint8ClampedArray(tw * thFull * 4);
    fullRgba.set(topRgba, 0);
    for (let y = 16; y < thFull; y++) {
      for (let x = 0; x < tw; x++) {
        const dx = Math.abs(x - 31.5) / 32.0;
        const dy = Math.abs(y - 15.5) / 16.0;
        if (dx + dy <= 1.0) continue;
        const edgeY = x < 32 ? (16 + Math.floor(x / 2)) : (16 + Math.floor((63 - x) / 2));
        const depth = y - edgeY;
        if (depth >= 0 && depth < 8) {
          const outOff = (y * tw + x) * 4;
          const isBottomOutline = (depth === 7 || x === 0 || x === 63);
          const isCenterSeam = (x === 31 || x === 32);
          const shade = isBottomOutline ? 28 : (isCenterSeam ? 116 : (x < 32 ? 196 : 158));
          fullRgba[outOff] = shade; fullRgba[outOff + 1] = shade; fullRgba[outOff + 2] = shade; fullRgba[outOff + 3] = 255;
        }
      }
    }
    atlas.add(slabKey, tw, thFull, fullRgba, { ax: 32, ay: 16 });
  }

  // Extract all 3 real Shockwave floor patterns directly from hh_room_private.cst!
  extractFloorSprites('flat_floor_0_a_0_0_0', 'floor_basic',  'floor_top_plain',   'floor_tile');
  extractFloorSprites('flat_floor_1_a_0_0_0', 'floor_tiles2', 'floor_top_wood',    'floor_tile_wood');
  extractFloorSprites('flat_floor_2_a_0_0_0', 'floor_basic',  'floor_top_parquet', 'floor_tile_parquet');

  // Crisp independent left & right 8px slab edge strips (drawn ONLY on exposed perimeter / drop edges!)
  {
    const sw = 32, sh = 24;
    const leftSlab = new Uint8ClampedArray(sw * sh * 4);
    const rightSlab = new Uint8ClampedArray(sw * sh * 4);
    for (let x = 0; x < sw; x++) {
      const yL = Math.floor(x / 2);
      const yR = Math.floor((31 - x) / 2);
      for (let d = 0; d < 8; d++) {
        // Left exposed front slab (runs from (stageX-32, stageY) down-right to (stageX, stageY+16))
        const ly = yL + d;
        if (ly >= 0 && ly < sh) {
          const o = (ly * sw + x) * 4;
          const isBorder = (d === 7 || x === 0 || x === 31);
          const c = isBorder ? (d === 7 || x === 0 ? 28 : 112) : (d === 0 ? 156 : 196);
          leftSlab[o] = c; leftSlab[o + 1] = c; leftSlab[o + 2] = c; leftSlab[o + 3] = 255;
        }
        // Right exposed front slab (runs from (stageX, stageY+16) up-right to (stageX+32, stageY))
        const ry = yR + d;
        if (ry >= 0 && ry < sh) {
          const o = (ry * sw + x) * 4;
          const isBorder = (d === 7 || x === 31 || x === 0);
          const c = isBorder ? (d === 7 || x === 31 ? 28 : 112) : (d === 0 ? 128 : 158);
          rightSlab[o] = c; rightSlab[o + 1] = c; rightSlab[o + 2] = c; rightSlab[o + 3] = 255;
        }
      }
    }
    atlas.add('floor_slab_left', sw, sh, leftSlab, { ax: 32, ay: 0 });
    atlas.add('floor_slab_right', sw, sh, rightSlab, { ax: 0, ay: 0 });
  }

  // Real 4-step Shockwave isometric stairs extracted directly from flat_stair_0_a_0_0_0 (130x103)!
  // Single-tile-wide (64x64) stair section + exact horizontal mirror (Sulake flipH:1)
  {
    const stairPal = getCastPalette(castRoomPriv, 'floor_basic');
    const stairBlk = decodeWithPalette(castRoomPriv, 'flat_stair_0_a_0_0_0', stairPal, 'flood');
    if (stairBlk) {
      // Sample the clean 64x64 4-step riser from flat_stair_0_a_0_0_0 (steps run cleanly from top-left down-right)
      const stW = 64, stH = 56;
      const stL = new Uint8ClampedArray(stW * stH * 4);
      const stR = new Uint8ClampedArray(stW * stH * 4);
      // Crop the clean 1-tile 4-step flight directly from the real bitmap around x=16..79, y=16..71
      for (let y = 0; y < stH; y++) {
        for (let x = 0; x < stW; x++) {
          const sx = x + 16;
          const sy = y + 16;
          if (sx < 0 || sx >= stairBlk.width || sy < 0 || sy >= stairBlk.height) continue;
          const so = (sy * stairBlk.width + sx) * 4;
          const sa = stairBlk.rgba[so + 3];
          if (sa === 0) continue;
          const oL = (y * stW + x) * 4;
          stL[oL] = stairBlk.rgba[so]; stL[oL + 1] = stairBlk.rgba[so + 1]; stL[oL + 2] = stairBlk.rgba[so + 2]; stL[oL + 3] = sa;
          const oR = (y * stW + (stW - 1 - x)) * 4;
          stR[oR] = stairBlk.rgba[so]; stR[oR + 1] = stairBlk.rgba[so + 1]; stR[oR + 2] = stairBlk.rgba[so + 2]; stR[oR + 3] = sa;
        }
      }
      atlas.add('stair_left', stW, stH, stL, { ax: 32, ay: 32 });
      atlas.add('stair_right', stW, stH, stR, { ax: 32, ay: 32 });
    }
  }

  // 2. REAL Habbo walls using the ACTUAL patterned bitmaps (_0 plain, _1 stripe/tile, _3 ornament) + real CLUT palettes!
  // Includes BOTH standard (32x132/133) AND tall (32x164/165) walls for multi-level & public rooms!
  const wallWhitePal = getCastPalette(castRoomPriv, 'wall_white');
  const wallStripePal = getCastPalette(castRoomPriv, 'wall_vstripes1');
  const wallTilePal = getCastPalette(castRoomPriv, 'wall_tiles1');
  const wallOrnPal = getCastPalette(castRoomPriv, 'wall_ornament1');

  // Exact Sulake model_d.room tile-center relative anchors:
  //   Left normal (32x132): ax=32, ay=132 | Left tall (32x164): ax=32, ay=164
  //   Right normal (32x133): ax=0, ay=133 | Right tall (32x165): ax=0, ay=165
  const wallSpecs = [
    ['wall_left_solid',         'left_wallpart_0_a_0_0_0',   wallWhitePal,  32, 132],
    ['wall_right_solid',        'right_wallpart_0_a_0_2_0',  wallWhitePal,   0, 133],
    ['wall_left_stripe',        'left_wallpart_1_a_0_0_0',   wallStripePal, 32, 132],
    ['wall_right_stripe',       'right_wallpart_1_a_0_2_0',  wallStripePal,  0, 133],
    ['wall_left_tile',          'left_wallpart_1_a_0_0_0',   wallTilePal,   32, 132],
    ['wall_right_tile',         'right_wallpart_1_a_0_2_0',  wallTilePal,    0, 133],
    ['wall_left_ornament',      'left_wallpart_3_a_0_0_0',   wallOrnPal,    32, 132],
    ['wall_right_ornament',     'right_wallpart_3_a_0_2_0',  wallOrnPal,     0, 133],

    ['wall_left_solid_tall',    'left_wallpart2_0_a_0_0_0',  wallWhitePal,  32, 164],
    ['wall_right_solid_tall',   'right_wallpart2_0_a_0_2_0', wallWhitePal,   0, 165],
    ['wall_left_stripe_tall',   'left_wallpart2_1_a_0_0_0',  wallStripePal, 32, 164],
    ['wall_right_stripe_tall',  'right_wallpart2_1_a_0_2_0', wallStripePal,  0, 165],
    ['wall_left_tile_tall',     'left_wallpart2_1_a_0_0_0',  wallTilePal,   32, 164],
    ['wall_right_tile_tall',    'right_wallpart2_1_a_0_2_0', wallTilePal,    0, 165],
    ['wall_left_ornament_tall', 'left_wallpart2_3_a_0_0_0',  wallOrnPal,    32, 164],
    ['wall_right_ornament_tall','right_wallpart2_3_a_0_2_0', wallOrnPal,     0, 165],

    // Authentic recessed doorway cutout wall masks (model_d.room: exact top-left = stageX - 32, stageY - 132!)
    ['wall_left_door_solid',    'left_wallmask_0_a_0_0_0',   wallWhitePal,  32, 132],
    ['wall_left_door_stripe',   'left_wallmask_1_a_0_0_0',   wallStripePal, 32, 132],
    ['wall_left_door_tile',     'left_wallmask_1_a_0_0_0',   wallTilePal,   32, 132],
    ['wall_left_door_ornament', 'left_wallmask_3_a_0_0_0',   wallOrnPal,    32, 132],
  ];
  for (const [key, mem, pal, ax, ay] of wallSpecs) {
    const dec = decodeWithPalette(castRoomPriv, mem, pal, 'flood');
    if (dec) {
      atlas.add(key, dec.width, dec.height, dec.rgba, { ax, ay });
    }
  }

  // 3. Real wall end-caps (standard + tall), real recessed doorway + shadow mask, real yellow-gold tile hiliter!
  for (const [key, mem, mode, ax, ay] of [
    ['wall_end_left',       'left_wallend_0_b_0_0_0',   'flood',    39, 116],
    ['wall_end_right',      'right_wallend_0_b_0_2_0',  'flood',   -32, 117],
    ['wall_end_left_tall',  'left_wallend2_0_b_0_0_0',  'flood',    39, 148],
    ['wall_end_right_tall', 'right_wallend2_0_b_0_2_0', 'flood',   -32, 149],
    ['door_left_open',      'leftdoor_open',            'flood',    32, 101],
    ['door_left_mask',      'leftdoor_open_mask',       'flood',    32, 101],
    ['blockhilite',         'blockhilite',              'allwhite', 32,  16],
  ]) {
    const dec = decodeWithPalette(castRoomPriv, mem, undefined, mode);
    if (dec) {
      if (key === 'wall_end_left' || key === 'wall_end_left_tall') {
        for (let i = 0; i < dec.width * dec.height; i++) {
          const o = i * 4;
          if (dec.rgba[o + 3] > 0 && dec.rgba[o] > 220 && dec.rgba[o + 1] < 30 && dec.rgba[o + 2] > 220) {
            dec.rgba[o] = 178; dec.rgba[o + 1] = 178; dec.rgba[o + 2] = 178;
          }
        }
      }
      atlas.add(key, dec.width, dec.height, dec.rgba, { ax, ay });
    }
  }

  // 4. Composite authentic Habbo classic double window directly from window_double_a/b/c/d!
  {
    const wa = decodeWithPalette(castRoomPriv, 'window_double_a', undefined, 'flood');
    const wb = decodeWithPalette(castRoomPriv, 'window_double_b', undefined, 'flood');
    const wc = decodeWithPalette(castRoomPriv, 'window_double_c', undefined, 'flood');
    const wd = decodeWithPalette(castRoomPriv, 'window_double_d', undefined, 'flood');
    if (wa && wb && wc && wd) {
      const parts = [
        { d: wa, ox: 15, oy: 14 },
        { d: wb, ox: 0,  oy: 0 },
        { d: wc, ox: 32, oy: 16 },
        { d: wd, ox: 64, oy: 32 },
      ];
      let maxW = 0, maxH = 0;
      for (const p of parts) {
        maxW = Math.max(maxW, p.ox + p.d.width);
        maxH = Math.max(maxH, p.oy + p.d.height);
      }
      const winRgba = new Uint8ClampedArray(maxW * maxH * 4);
      for (const p of parts) {
        for (let y = 0; y < p.d.height; y++) {
          for (let x = 0; x < p.d.width; x++) {
            const so = (y * p.d.width + x) * 4;
            if (p.d.rgba[so + 3] === 0) continue;
            const doff = ((p.oy + y) * maxW + (p.ox + x)) * 4;
            winRgba[doff] = p.d.rgba[so];
            winRgba[doff + 1] = p.d.rgba[so + 1];
            winRgba[doff + 2] = p.d.rgba[so + 2];
            winRgba[doff + 3] = p.d.rgba[so + 3];
          }
        }
      }
      atlas.add('window_double', maxW, maxH, winRgba, { ax: 0, ay: 112 });
    }
  }

  atlas.trimHeight();
  ALL_META.room_arch = atlas.rects;
  writePng(path.join(ATLAS_DIR, 'atlas_room_arch.png'), atlas.width, atlas.height, atlas.rgba);
  const enc = encodeAtlasRLE(atlas.width, atlas.height, atlas.rgba);
  writeLuauPack('RealV7Pack_RoomArch', 'room_arch', atlas.width, atlas.height, enc);
  console.log(`  room_arch: ${atlas.width}x${atlas.height}, ${Object.keys(atlas.rects).length} sprites, ${enc.paletteCount} colors, ${enc.rawBytes} bytes`);
}

// =============================================================================
// ATLAS 3: REAL HABBO UI CHROME, TOOLBAR ICONS, PURSE, CONSOLE, NAVIGATOR, CATALOG, HAND & INFOSTAND
// Decoded with exact Director CLUT palettes (interface palette, interface palette_messenger,
// messenger buttons palette, purse2_palette, purse_interface_palette, nav_ui_palette, catalogue_header_palette).
// =============================================================================
console.log('Building Atlas 3: ui_chrome (exact 1:1 palettes across all 8 UI casts)...');
{
  const atlas = new ShelfAtlas(1024, 1024, 2);
  const palIface = getCastPalette(castIface, 'interface palette');
  const palMessenger = getCastPalette(castMessenger, 'interface palette_messenger');
  const palMesButtons = getCastPalette(castPatchUk, 'messenger buttons palette');
  const palCatHdr = getCastPalette(castPatchUk, 'catalogue_header_palette');
  const palPurse2 = getCastPalette(castPurse, 'purse2_palette');
  const palPurse = getCastPalette(castPurse, 'purse palette');
  const palPurseIface = getCastPalette(castPurse, 'purse_interface_palette');
  const palNav = getCastPalette(castNav, 'nav_ui_palette');
  const palMac = builtinPalette(-1);

  // [cast, atlasKey, memberName, keyMode, paletteOverride]
  const uiList = [
    // Core Steel-Blue Window Chrome + Dotted Titlebar Grille + Buttons + Chat Field (hh_interface.cst)
    [castIface, 'win_tl', 'window.top.left', 'flood', palIface],
    [castIface, 'win_tm', 'window.top.middle', 'none', palIface],
    [castIface, 'win_tr', 'window.top.right', 'flood', palIface],
    [castIface, 'win_ml', 'window.middle.left', 'none', palIface],
    [castIface, 'win_mm', 'window.middle.middle', 'none', palIface],
    [castIface, 'win_mr', 'window.middle.right', 'none', palIface],
    [castIface, 'win_bl', 'window.bottom.left', 'flood', palIface],
    [castIface, 'win_bm', 'window.bottom.middle', 'none', palIface],
    [castIface, 'win_br', 'window.bottom.right', 'flood', palIface],
    [castIface, 'grid_tl', 'grid.top.left', 'flood', palIface],
    [castIface, 'grid_tm', 'grid.top.middle', 'none', palIface],
    [castIface, 'grid_tr', 'grid.top.right', 'flood', palIface],
    [castIface, 'btn_close_up', 'button.close.up', 'none', palIface],
    [castIface, 'btn_close_down', 'button.close.down', 'none', palIface],
    [castIface, 'field_l', 'field.left', 'flood', palIface],
    [castIface, 'field_m', 'field.middle', 'none', palIface],
    [castIface, 'field_r', 'field.right', 'flood', palIface],
    [castIface, 'dropdown_arrow', 'dropdown.arrowImage', 'none', palIface],
    [castIface, 'radio_on', 'button.radio.on', 'flood', palIface],
    [castIface, 'radio_off', 'button.radio.off', 'flood', palIface],
    [castIface, 'checkbox_on', 'button.checkbox.on', 'flood', palIface],
    [castIface, 'checkbox_off', 'button.checkbox.off', 'flood', palIface],
    // Real 9-slice inner content panel + 3-slice classic Habbo buttons + scrollbar + character part viewer
    [castIface, 'content_tl', 'content.top.left', 'flood', palIface],
    [castIface, 'content_tm', 'content.top.middle', 'none', palIface],
    [castIface, 'content_tr', 'content.top.right', 'flood', palIface],
    [castIface, 'content_ml', 'content.middle.left', 'none', palIface],
    [castIface, 'content_mr', 'content.middle.right', 'none', palIface],
    [castIface, 'content_bl', 'content.bottom.left', 'flood', palIface],
    [castIface, 'content_bm', 'content.bottom.middle', 'none', palIface],
    [castIface, 'content_br', 'content.bottom.right', 'flood', palIface],
    [castIface, 'btn_a_l', 'button.a.left.active', 'flood', palIface],
    [castIface, 'btn_a_m', 'button.a.middle.active', 'none', palIface],
    [castIface, 'btn_a_r', 'button.a.right.active', 'flood', palIface],
    [castIface, 'btn_a_l_dn', 'button.a.left.pressed', 'flood', palIface],
    [castIface, 'btn_a_m_dn', 'button.a.middle.pressed', 'none', palIface],
    [castIface, 'btn_e_l', 'button.e.left.active', 'flood', palIface],
    [castIface, 'btn_e_m', 'button.e.middle.active', 'none', palIface],
    [castIface, 'scroll_up', 'button.scroll.up.active', 'none', palIface],
    [castIface, 'scroll_down', 'button.scroll.down.active', 'none', palIface],
    [castIface, 'scroll_lift', 'button.scroll.lift.active', 'none', palIface],
    [castIface, 'char_part_viewer', 'char.part.viewer', 'flood', palIface],
    [castIface, 'char_btn_left', 'char.button.left.active', 'flood', palMac],
    [castIface, 'char_btn_right', 'char.button.right.active', 'flood', palMac],
    [castIface, 'shadow_tr', 'shadow.top.right', 'flood', palIface],
    [castIface, 'shadow_bl', 'shadow.bottom.left', 'flood', palIface],
    [castIface, 'shadow_br', 'shadow.bottom.right', 'flood', palIface],

    // Exact 54px Habbo V7 Bottom Bar + All 6 Iconic Isometric Icons + Drop Shadows (room_bar.window)
    [castIface, 'toolbar_bg', 'alapalkki_bg', 'none', palIface],
    [castIface, 'icon_hotel', 'building_icon', 'flood', palIface],
    [castIface, 'icon_hotel_sd', 'building_icon_sd', 'flood', undefined],
    [castIface, 'icon_nav', 'navigator.room.icon', 'flood', palIface],
    [castIface, 'icon_people', 'navigator.people.icon', 'flood', palIface],
    [castIface, 'icon_hand', 'hand_icon', 'flood', palIface],
    [castIface, 'icon_hand_sd', 'hand_icon_sd', 'flood', undefined],
    [castIface, 'icon_catalog', 'brochure_icon', 'flood', palIface],
    [castIface, 'icon_catalog_sd', 'brochure_icon_sd', 'flood', undefined],
    [castIface, 'icon_console', 'mes_lite_icon', 'flood', palIface],
    [castIface, 'icon_console_dark', 'mes_dark_icon', 'flood', palIface],
    [castIface, 'icon_console_sd', 'mes_icon_sd', 'flood', undefined],
    [castIface, 'icon_purse', 'credits_icon', 'flood', palIface],
    [castIface, 'icon_purse_sd', 'credits_icon_sd', 'flood', undefined],
    [castIface, 'icon_hc', 'club_icon', 'flood', undefined],
    [castIface, 'icon_help', 'help_icon', 'flood', palIface],
    [castIface, 'icon_help_sd', 'help_icon_sd', 'flood', undefined],

    // Badges & Club
    [castIface, 'badge_ADM', 'badge ADM', 'flood', undefined],
    [castIface, 'badge_HBA', 'badge HBA', 'flood', undefined],
    [castIface, 'badge_NWB', 'badge NWB', 'flood', undefined],
    [castClub, 'badge_HC1', 'badge HC1', 'flood', undefined],
    [castClub, 'badge_HC2', 'badge HC2', 'flood', undefined],
    [castIface, 'logo_hc', 'habboclub_logo', 'flood', undefined],

    // Classic Bottom-Right Floating Info Plate & Command Icons (info_stand.window: #palette: #systemMac)
    [castIface, 'info_plate', 'info_plate', 'flood', palMac],
    [castIface, 'info_name_bg', 'info_name_bg', 'flood', palMac],
    [castIface, 'info_stand_txt_bg', 'info_stand_txt_bg', 'flood', palMac],
    [castIface, 'act_move', 'move_button_icon', 'flood', palIface],
    [castIface, 'act_rotate', 'rotate_button_icon', 'flood', palIface],
    [castIface, 'act_wave', 'pick/wave_button_icon', 'flood', palIface],
    [castIface, 'act_dance', 'dance_button_icon', 'flood', palIface],
    [castIface, 'act_delete', 'delete_button_icon', 'flood', palIface],

    // Misc room/mod icons + Public Room Thumbnails
    [castIface, 'lock_doorbell', 'lock1', 'flood', palIface],
    [castIface, 'lock_password', 'lock2', 'flood', palIface],
    [castIface, 'alert_note', 'alert_note', 'flood', undefined],
    [castIface, 'mod_tool_icon', 'mod_tool_icon', 'flood', undefined],
    [castIface, 'thumb_welcome_lounge', 'thumb.welcome_lounge', 'none', undefined],
    [castIface, 'thumb_cafe_ole', 'thumb.cafe_ole', 'none', undefined],
    [castIface, 'thumb_club_massiva', 'thumb.club_massiva', 'none', undefined],
    [castIface, 'thumb_habbo_lido', 'thumb.habbo_lido', 'none', undefined],
    [castIface, 'thumb_theatredrome', 'thumb.theatredrome', 'none', undefined],

    // Real Yellow Habbo Console (hh_messenger.cst + hh_patch_uk.cst with EXACT palettes!)
    [castMessenger, 'console_screen_l', 'screen_left', 'flood', palMessenger],
    [castMessenger, 'console_screen_m', 'screen_mid', 'none', palMessenger],
    [castMessenger, 'console_screen_r', 'screen_right', 'flood', palMessenger],
    [castMessenger, 'console_buddy_head', 'mes_smallbuddy_head', 'flood', palMessenger],
    [castMessenger, 'console_search', 'messenger_magnifier', 'flood', palMessenger],
    [castMessenger, 'console_check_on', 'messenger_check_1', 'flood', palMessenger],
    [castMessenger, 'console_check_off', 'messenger_check_0', 'flood', palMessenger],
    [castMessenger, 'console_help', 'messenger_help_button', 'flood', palMessenger],
    [castIface, 'con_grid_tl', 'grid.top.left', 'flood', palMessenger],
    [castIface, 'con_grid_tm', 'grid.top.middle', 'none', palMessenger],
    [castIface, 'con_grid_tr', 'grid.top.right', 'flood', palMessenger],
    [castIface, 'con_close_up', 'button.close.up', 'none', palMessenger],
    [castIface, 'con_win_tl', 'window.top.left', 'flood', palMessenger],
    [castIface, 'con_win_tm', 'window.top.middle', 'none', palMessenger],
    [castIface, 'con_win_tr', 'window.top.right', 'flood', palMessenger],
    [castIface, 'con_win_ml', 'window.middle.left', 'none', palMessenger],
    [castIface, 'con_win_mr', 'window.middle.right', 'none', palMessenger],
    [castIface, 'con_win_bl', 'window.bottom.left', 'flood', palMessenger],
    [castIface, 'con_win_bm', 'window.bottom.middle', 'none', palMessenger],
    [castIface, 'con_win_br', 'window.bottom.right', 'flood', palMessenger],
    [castMessenger, 'con_dotted_line', 'meswhitedottedline', 'flood', palMessenger],
    [castPatchUk, 'mes_1_up', 'mes_1_up', 'none', palMesButtons],
    [castPatchUk, 'mes_1_down', 'mes_1_down', 'none', palMesButtons],
    [castPatchUk, 'mes_2_up', 'mes_2_up', 'none', palMesButtons],
    [castPatchUk, 'mes_2_down', 'mes_2_down', 'none', palMesButtons],
    [castPatchUk, 'mes_3_up', 'mes_3_up', 'none', palMesButtons],
    [castPatchUk, 'mes_3_down', 'mes_3_down', 'none', palMesButtons],
    [castPatchUk, 'mes_4_up', 'mes_4_up', 'none', palMesButtons],
    [castPatchUk, 'mes_4_down', 'mes_4_down', 'none', palMesButtons],

    // Real Shaped Leather Habbo Purse (hh_purse.cst with EXACT purse2_palette!)
    [castPurse, 'purse_top', 'purse_top', 'flood', palPurse2],
    [castPurse, 'purse_top2', 'purse_top2', 'flood', palPurse2],
    [castPurse, 'purse_a', 'purse_a', 'flood', palPurse2],
    [castPurse, 'purse_b', 'purse_b', 'none', palPurse2],
    [castPurse, 'purse_c', 'purse_c', 'flood', palPurse2],
    [castPurse, 'purse_grid1', 'purse_bg_grid1', 'flood', palPurse2],
    [castPurse, 'purse_grid2', 'purse_bg_grid2', 'none', palPurse2],
    [castPurse, 'purse_grid3', 'purse_bg_grid3', 'flood', palPurse2],
    [castPurse, 'purse_coin', 'purse_coin', 'flood', palPurse2],
    [castPurse, 'purse_coins', 'purse_coins', 'flood', palPurse2],
    [castPurse, 'purse_close', 'purse_close', 'none', palPurse2],
    [castPurse, 'purse_fly1', 'purse_fly1', 'flood', palPurse],
    [castPurse, 'purse_fly2', 'purse_fly2', 'flood', palPurse],
    [castPurse, 'purse_inforow1', 'purse_inforow1', 'flood', palPurseIface],
    [castPurse, 'purse_inforow2', 'purse_inforow2', 'none', palPurseIface],

    // Real V7 Hotel Navigator (hh_navigator.cst with nav_ui_palette!)
    [castNav, 'nav_ico_act_pr', 'nav_ico_act_pr', 'flood', palNav],
    [castNav, 'nav_ico_pr', 'nav_ico_pr', 'flood', palNav],
    [castNav, 'nav_ico_act_gr', 'nav_ico_act_gr', 'flood', palNav],
    [castNav, 'nav_ico_gr', 'nav_ico_gr', 'flood', palNav],
    [castNav, 'nav_ico_act_sr', 'nav_ico_act_sr', 'flood', palNav],
    [castNav, 'nav_ico_act_or', 'nav_ico_act_or', 'flood', palNav],
    [castNav, 'nav_ico_act_fv', 'nav_ico_act_fv', 'flood', palNav],
    [castNav, 'nav_ico_roomomatic', 'nav_ico_roomomatic', 'flood', undefined],
    [castNav, 'door_open', 'door_open', 'flood', undefined],
    [castNav, 'door_closed', 'door_closed', 'flood', undefined],
    [castNav, 'door_password', 'door_password', 'flood', undefined],

    // Real V7 Spiral-Bound Catalogue (hh_cat_gfx_all.cst + hh_patch_uk.cst!)
    [castCatGfx, 'cat_beam', 'catalog_bg_beam', 'flood', undefined],
    [castCatGfx, 'cat_beam_sd', 'catalog_bg_beam_sd', 'flood', undefined],
    [castCatGfx, 'cat_slot', 'catalog_bg_icon_slot', 'flood', undefined],
    [castCatGfx, 'cat_slot_sel', 'catalog_bg_icon_slot2', 'flood', undefined],
    [castCatGfx, 'cat_price_box', ' ctlg_price_box', 'flood', undefined],
    [castPatchUk, 'cat_hdr_frontpage', 'catal_fp_header', 'none', undefined],
    [castCatGfx, 'cat_fp_pic1', 'catal_fp_pic1', 'flood', undefined],
    [castCatGfx, 'cat_fp_pic3', 'catal_fp_pic3', 'flood', undefined],
    [castCatGfx, 'cat_fp_pic4', 'catal_fp_pic4', 'flood', undefined],
    [castCatGfx, 'cat_starburst', 'catalog_special_txtbg1', 'flood', undefined],
    [castCatGfx, 'cat_teaser_lodge', 'catalog_lodge_teaser1', 'flood', undefined],
    [castCatGfx, 'cat_teaser_mode', 'catalog_mode_teaser1', 'flood', undefined],
    [castCatGfx, 'cat_teaser_area', 'catalog_area_teaser1', 'flood', undefined],
    [castCatGfx, 'cat_teaser_iced', 'catalog_iced_teaser1', 'flood', undefined],
    [castCatGfx, 'cat_teaser_candy', 'catalog_candy_teaser1', 'flood', undefined],
    [castCatGfx, 'cat_teaser_extra', 'catalog_extra_teaser1', 'flood', undefined],
    [castPatchUk, 'cat_hdr_plasto', 'catalog_plasto_headline1', 'flood', palCatHdr],
    [castPatchUk, 'cat_hdr_mode', 'catalog_mode_headline1', 'flood', palCatHdr],
    [castPatchUk, 'cat_hdr_area', 'catalog_area_headline1', 'flood', palCatHdr],
    [castPatchUk, 'cat_hdr_iced', 'catalog_iced_headline1', 'flood', palCatHdr],
    [castPatchUk, 'cat_hdr_lodge', 'catalog_lodge_headline1', 'flood', palCatHdr],
    [castPatchUk, 'cat_hdr_candy', 'catalog_candy_headline1', 'flood', palCatHdr],
    [castPatchUk, 'cat_hdr_rares', 'catalog_rares_headline1', 'flood', palCatHdr],
    [castPatchUk, 'cat_hdr_extra', 'catalog_extra_headline1', 'flood', palCatHdr],
    [castPatchUk, 'cat_hdr_spaces', 'catalog_spaces_headline1', 'flood', palCatHdr],

    // Real V7 Guide pixel-art badge (badge_HC1 & badge_HC2 already extracted above in hh_club block!)
    [castIface, 'badge_SHA', 'badge sha', 'flood', palIface],

    // Real V7 Giant Hand + Chat Balloons (hh_room.cst)
    [castRoom, 'room_hand', 'room_hand_2', 'flood', undefined],
    [castRoom, 'balloon_left', 'balloon.left', 'flood', undefined],
    [castRoom, 'balloon_middle', 'balloon.middle', 'none', undefined],
    [castRoom, 'balloon_pulse', 'balloon.pulse', 'flood', undefined],

    // Real V7 Spinning Orange Avatar Selection Arrow (hh_interface.cst: puppet_hilite_h_0..3)
    [castIface, 'puppet_hilite_0', 'puppet_hilite_h_0', 'flood', undefined],
    [castIface, 'puppet_hilite_1', 'puppet_hilite_h_1', 'flood', undefined],
    [castIface, 'puppet_hilite_2', 'puppet_hilite_h_2', 'flood', undefined],
    [castIface, 'puppet_hilite_3', 'puppet_hilite_h_3', 'flood', undefined],

    // Real V7 Hotel View Yellow Corner Ribbon + Authentic Pixel Clouds (hh_entry_uk.cst)
    [castEntry, 'corner_element', 'corner_element', 'flood', undefined],
    [castEntry, 'cloud_0_left',  'cloud_0_left',  'flood', undefined],
    [castEntry, 'cloud_0_right', 'cloud_0_right', 'flood', undefined],
    [castEntry, 'cloud_1_left',  'cloud_1_left',  'flood', undefined],
    [castEntry, 'cloud_2_right', 'cloud_2_right', 'flood', undefined],
  ];
  for (const [cast, key, mem, mode, pal] of uiList) {
    const dec = decodeWithPalette(cast, mem, pal, mode);
    if (!dec) { console.warn('  missing UI:', mem); continue; }
    atlas.add(key, dec.width, dec.height, dec.rgba, { ax: dec.regX, ay: dec.regY });
    if (key === 'balloon_left' || key === 'btn_e_l') {
      // Exact horizontally mirrored right cap so chat balloons & model:5 pill buttons have 1:1 rounded Habbo corners on both ends!
      const flipped = new Uint8ClampedArray(dec.rgba.length);
      for (let y = 0; y < dec.height; y++) {
        for (let x = 0; x < dec.width; x++) {
          const src = (y * dec.width + (dec.width - 1 - x)) * 4;
          const dst = (y * dec.width + x) * 4;
          flipped[dst] = dec.rgba[src];
          flipped[dst + 1] = dec.rgba[src + 1];
          flipped[dst + 2] = dec.rgba[src + 2];
          flipped[dst + 3] = dec.rgba[src + 3];
        }
      }
      atlas.add(key === 'balloon_left' ? 'balloon_right' : 'btn_e_r', dec.width, dec.height, flipped, { ax: 0, ay: dec.regY });
    }
  }

  atlas.trimHeight();
  ALL_META.ui_chrome = atlas.rects;
  writePng(path.join(ATLAS_DIR, 'atlas_ui_chrome.png'), atlas.width, atlas.height, atlas.rgba);
  const enc = encodeAtlasRLE(atlas.width, atlas.height, atlas.rgba);
  writeLuauPack('RealV7Pack_UIChrome', 'ui_chrome', atlas.width, atlas.height, enc);
  console.log(`  ui_chrome: ${atlas.width}x${atlas.height}, ${Object.keys(atlas.rects).length} sprites, ${enc.paletteCount} colors, ${enc.rawBytes} bytes`);
}

// =============================================================================
// ATLAS 4: ALL 38 REAL CLASSIC HABBO FURNITURE ITEMS (ALL ROTATIONS + STATES!)
// =============================================================================
console.log('Building Atlas 4: furni (38 classic 2005-2006 Habbo items across 8 lines)...');
{
  const atlas = new ShelfAtlas(1024, 1024, 2);

  // Exact classic 2005 Habbo part colors matching layer indices a,b,c,d!
  const FURNI_SPECS = [
    // defId, cast, shockwaveClass, partColors, allowedDirs, states
    ['plasto_chair_red',   castDrken,   'chair_plasto',           '#FFFFFF,#D63E3A,#FFFFFF,#D63E3A', [0, 2, 4, 6], [0]],
    ['plasto_chair_blue',  castDrken,   'chair_plasto',           '#FFFFFF,#4A92D6,#FFFFFF,#4A92D6', [0, 2, 4, 6], [0]],
    ['plasto_pod_green',   castDrken,   'chair_plasty',           '#FFFFFF,#62B848,#FFFFFF,#62B848', [0, 2, 4, 6], [0]],
    ['plasto_round_table', castDrken,   'table_plasto_round',     '#FFFFFF,#EEC234',                 [0],          [0]],

    ['mode_sofa',          castDrken,   'sofa_polyfon',           '#5C7890,#5C7890,#5C7890,#5C7890', [0, 2, 4, 6], [0]],
    ['mode_armchair',      castDrken,   'sofachair_polyfon',      '#5C7890,#5C7890',                 [0, 2, 4, 6], [0]],
    ['mode_coffee_table',  castDrken,   'table_polyfon_med',      '#7A8894',                         [0, 2],       [0]],
    ['mode_bar_desk',      castDrken,   'bardesk_polyfon',        '#7A8894,#7A8894',                 [0, 2, 4, 6], [0]],
    ['mode_hatch',         castDrken,   'divider_poly3',          '#7A8894,#7A8894,#7A8894',         [0, 2],       [0, 1]],
    ['mode_bed',           castDrken,   'bed_polyfon_one',        '#5C7890,#5C7890,#5C7890',         [0, 2],       [0]],

    ['area_sofa',          castDrken,   'sofa_silo',              '#90B490,#90B490,#90B490,#90B490', [0, 2, 4, 6], [0]],
    ['area_table',         castDrken,   'table_silo_small',       '#8B5A2B',                         [0],          [0]],
    ['area_bookcase',      castDrken,   'shelves_silo',           '#8B5A2B,#8B5A2B',                 [0, 2, 4, 6], [0]],

    ['iced_sofa',          castDrken,   'soft_sofa_norja',        '#E4EEF4,#E4EEF4,#E4EEF4,#E4EEF4', [0, 2, 4, 6], [0]],
    ['iced_coffee_table',  castDrken,   'table_norja_med',        '#D4E6F0',                         [0],          [0]],

    // Milestone 5: Classic LODGE line (hh_furni_armas.cst)
    ['lodge_chair',        castArmas,   'small_chair_armas',      '',                                [0, 2, 4, 6], [0]],
    ['lodge_bench',        castArmas,   'bench_armas',            '',                                [0, 2],       [0]],
    ['lodge_table',        castArmas,   'table_armas',            '',                                [0],          [0]],
    ['lodge_fireplace',    castArmas,   'fireplace_armas',        '',                                [0, 2],       [0, 1]],
    ['lodge_candle',       castArmas,   'lamp_armas',             '',                                [0],          [0, 1]],

    // Milestone 5: Classic CANDY line (hh_furni_drken.cst)
    ['candy_sofa',         castDrken,   'sofa_polyfon_girl',      '#F288B4,#F288B4,#F288B4,#F288B4', [0, 2],       [0]],
    ['candy_armchair',     castDrken,   'sofachair_polyfon_girl', '#F288B4,#F288B4',                 [0, 2],       [0]],
    ['candy_bed',          castDrken,   'bed_polyfon_girl_one',   '#F288B4,#F288B4,#F288B4',         [0, 2],       [0]],
    ['love_doormat',       castDrken,   'doormat_love',           '',                                [0],          [0]],

    // Milestone 5: Classic RARES & HABBO CLUB line (hh_furni_special.cst + hh_furni_drken.cst + hh_furni_armas.cst)
    ['throne',             castSpecial, 'throne',                 '',                                [2, 4],       [0]],
    ['club_sofa',          castSpecial, 'club_sofa',              '',                                [0, 2],       [0]],
    ['majestic_chair',     castSpecial, 'hc_chr',                 '',                                [0, 2],       [0]],
    ['dragon_lamp',        castDrken,   'rare_dragonlamp',        '#FFFFFF,#C82420,#C82420,#FFFFFF,#FFFFFF', [2, 4], [0, 1]],
    ['holo_boy',           castSpecial, 'hologram',               '',                                [0],          [0, 1]],
    ['cola_machine',       castSpecial, 'md_limukaappi',          '',                                [2, 4],       [0]],
    ['samovar',            castSpecial, 'samovar',                '',                                [0],          [0]],
    ['ice_cream_maker',    castDrken,   'rare_icecream',          '',                                [2, 4],       [0]],
    ['gold_trophy',        castArmas,   'prizetrophy',            '#F2C84B,#F2C84B,#F2C84B',         [0],          [0]],

    // Deco & Classic Extras
    ['classic_lamp',       castArmas,   'lamp_basic',             '#FFFFFF',                         [0],          [0, 1]],
    ['holodice',           castDrken,   'edice',                  '',                                [0],          [0, 1, 2, 3, 4, 5, 6]],
    ['red_tv',             castDrken,   'red_tv',                 '',                                [2, 4],       [0, 1]],
    ['yucca_plant',        castArmas,   'plant_yukka',            '',                                [0],          [0]],
    ['classic_rug_red',    castDrken,   'doormat_plain',          '#C62828',                         [0],          [0]],
  ];

  // Helper to composite stateful furni accurately (including lamp_basic, lodge_fireplace, lamp_armas, rare_dragonlamp, hologram, red_tv, divider_poly3, edice)
  function renderFurniExact(cast, cls, colors, dir, state) {
    const setup = floorSetup(cast, cls, { direction: dir, state: 0, colors });
    if (!setup) return null;
    let layers = setup.layersAt();

    // Override stateful frame layers directly from real cast members!
    if (cls === 'lamp_basic' && state === 1) {
      for (const [ltr, ink, blend] of [['b', 8, 100], ['c', 33, 85]]) {
        const memName = `lamp_basic_${ltr}_0_1_1_0_1`;
        const e = cast.names.get(memName);
        const d = e && decode(cast, e.slot);
        if (d) layers.push({ name: memName, decoded: d, flip: false, ink, blend, bgColor: undefined, z: 10, order: 10, shiftX: 0, shiftY: 0, xFactor: 64 });
      }
    } else if (cls === 'lamp_armas' && state === 1) {
      for (const [ltr, ink, blend] of [['b', 8, 100], ['c', 33, 85]]) {
        const memName = `lamp_armas_${ltr}_0_1_1_0_1`;
        const e = cast.names.get(memName);
        const d = e && decode(cast, e.slot);
        if (d) layers.push({ name: memName, decoded: d, flip: false, ink, blend, bgColor: undefined, z: 10, order: 10, shiftX: 0, shiftY: 0, xFactor: 64 });
      }
    } else if (cls === 'club_sofa') {
      // Composite authentic HC Club Sofa directly from club_sofa_{a,b,c,d} (avoiding md_sofa props alias!)
      layers = [];
      const sdE = cast.names.get(`club_sofa_sd_${dir}`) || cast.names.get('club_sofa_sd_2');
      if (sdE) {
        const sdD = decode(cast, sdE.slot);
        if (sdD) layers.push({ name: sdE.name, decoded: sdD, flip: false, ink: 8, blend: 20, bgColor: undefined, z: -200, order: 0, shiftX: 0, shiftY: 0, xFactor: 64 });
      }
      for (const [ltr, z] of [['a', 10], ['b', 20], ['c', 30], ['d', 40]]) {
        const memName = `club_sofa_${ltr}_0_2_1_${dir}_0`;
        const e = cast.names.get(memName);
        const d = e && decode(cast, e.slot);
        if (d) layers.push({ name: memName, decoded: d, flip: false, ink: 8, blend: 100, bgColor: undefined, z, order: z, shiftX: 0, shiftY: 0, xFactor: 64 });
      }
    } else if (cls === 'fireplace_armas' && state === 1) {
      const memName = `fireplace_armas_c_0_2_1_${dir}_2`;
      const e = cast.names.get(memName);
      const d = e && decode(cast, e.slot);
      if (d) {
        layers.push({ name: memName, decoded: d, flip: false, ink: 33, blend: 100, bgColor: undefined, z: 600, order: 600, shiftX: 0, shiftY: 0, xFactor: 64 });
      }
    } else if (cls === 'rare_dragonlamp') {
      // Classic 2005 Fire Dragon Lamp: crimson red dragon body (ink 41) + blazing flame on state 1!
      layers = layers.map(l => (l.ink === 41 ? { ...l, bgColor: 0xC82420 } : l));
      if (state === 1) {
        const fDir = (dir === 2) ? 2 : 4;
        for (const [ltr, fr, z] of [['f', 2, 20], ['g', 1, 21]]) {
          const memName = `rare_dragonlamp_${ltr}_0_1_1_${fDir}_${fr}`;
          const e = cast.names.get(memName) || cast.names.get(`rare_dragonlamp_${ltr}_0_1_1_4_${fr}`);
          const d = e && decode(cast, e.slot);
          if (d) layers.push({ name: memName, decoded: d, flip: false, ink: 33, blend: 100, bgColor: undefined, z, order: z, shiftX: 0, shiftY: 0, xFactor: 64 });
        }
      }
    } else if (cls === 'hologram' && state === 1) {
      for (const [ltr, ink, blend] of [['b', 33, 80], ['c', 33, 80]]) {
        const memName = `hologram_${ltr}_0_1_1_0_1`;
        const e = cast.names.get(memName);
        const d = e && decode(cast, e.slot);
        if (d) layers.push({ name: memName, decoded: d, flip: false, ink, blend, bgColor: undefined, z: 12, order: 12, shiftX: 0, shiftY: 0, xFactor: 64 });
      }
    } else if (cls === 'red_tv') {
      // State 0 = screen OFF (keep only layer a + shadow); State 1 = screen ON (layer b frame 1)
      if (state === 0) {
        layers = layers.filter(l => !l.name.includes('_b_'));
      } else {
        const memName = `red_tv_b_0_1_1_${dir}_1`;
        const e = cast.names.get(memName) || cast.names.get('red_tv_b_0_1_1_2_1');
        const d = e && decode(cast, e.slot);
        if (d) {
          layers = layers.map(l => l.name.includes('_b_') ? { ...l, name: memName, decoded: d, flip: e.flip } : l);
        }
      }
    } else if (cls === 'divider_poly3' && state === 1) {
      const e = cast.names.get(`divider_poly3_b_0_1_1_${dir}_1`) || cast.names.get('divider_poly3_b_0_1_1_0_1');
      const d = e && decode(cast, e.slot);
      if (d) {
        layers = layers.map(l => l.name.includes('_b_') ? { ...l, decoded: d, flip: e.flip } : l);
      }
    } else if (cls === 'edice' && state >= 1 && state <= 6) {
      const memName = `edice_b_0_1_1_0_${state}`;
      const e = cast.names.get(memName);
      const d = e && decode(cast, e.slot);
      if (d) {
        layers = layers.map(l => l.name.includes('_b_') ? { ...l, name: memName, decoded: d } : l);
      }
    }

    const b = bounds(layers);
    const cw = (b.maxX - b.minX) + 4;
    const ch = (b.maxY - b.minY) + 4;
    const ox = -b.minX + 2;
    const oy = -b.minY + 2;
    const canvas = new Canvas(cw, ch, ox, oy);
    drawLayers(canvas, layers);
    return trimRgba(cw, ch, canvas.data, ox, oy);
  }

  for (const [defId, cast, cls, cols, dirs, states] of FURNI_SPECS) {
    for (const dir of dirs) {
      for (const st of states) {
        const r = renderFurniExact(cast, cls, cols, dir, st);
        if (!r) {
          console.warn(`  FAILED furni: ${defId} (${cls}) dir=${dir} st=${st}`);
          continue;
        }
        // In Habbo Shockwave, tile origin (0,0) of a 64x32 tile is the TOP-LEFT corner of the tile bounding box;
        // Our IsoCoord.gridToStage returns the CENTER of the diamond = (+32, +16) from top-left!
        // Wait: in render.ts, floorSetup places layers relative to the tile's left-most/top reference (32px left of center, 16px above center? Let's verify exact offset in simulated room!).
        const key = `${defId}_${dir}_${st}`;
        atlas.add(key, r.width, r.height, r.rgba, { ax: r.anchorX, ay: r.anchorY });
      }
    }
  }

  atlas.trimHeight();
  ALL_META.furni = atlas.rects;
  writePng(path.join(ATLAS_DIR, 'atlas_furni.png'), atlas.width, atlas.height, atlas.rgba);
  writePng(path.join(PREVIEW_DIR, '01_furni_atlas.png'), atlas.width, atlas.height, atlas.rgba);
  const enc = encodeAtlasRLE(atlas.width, atlas.height, atlas.rgba);
  writeLuauPack('RealV7Pack_Furni', 'furni', atlas.width, atlas.height, enc);
  console.log(`  furni: ${atlas.width}x${atlas.height}, ${Object.keys(atlas.rects).length} sprites, ${enc.paletteCount} colors, ${enc.rawBytes} bytes`);
}

// =============================================================================
// ATLAS 5: REAL HABBO V7/V9 LAYERED AVATAR PARTS (hh_people_1.cst + hh_people_2.cst)
// Stored in pure Shockwave Ink-41 grayscale/white base with flood-fill alpha=0
// so Roblox ImageLabel.ImageColor3 tints EVERY skin, hair, shirt, pants & shoe color!
// =============================================================================
console.log('Building Atlas 5: avatars (real hh_people_1 + hh_people_2 grayscale Ink-41 layers)...');
{
  const atlas = new ShelfAtlas(1024, 1024, 1);

  function findPerson(name) {
    const k = name.toLowerCase();
    if (castP2.names.has(k)) return [castP2, castP2.names.get(k)];
    if (castP1.names.has(k)) return [castP1, castP1.names.get(k)];
    return null;
  }

  function addPersonPart(act, part, model, dir, frame) {
    const key = `${act}_${part}_${model}_${dir}_${frame}`;
    if (atlas.rects[key]) return;

    const flipDir = (dir >= 4 && dir <= 6);
    const srcDir = flipDir ? (6 - dir) : dir;
    const memName = `h_${act}_${part}_${model}_${srcDir}_${frame}`;
    const found = findPerson(memName);
    if (!found) return;
    const [cast, entry] = found;
    const dec = decode(cast, entry.slot);
    if (!dec) return;

    // Render onto a clean 64x110 Shockwave avatar canvas (exact Human Class EX coordinates!)
    // In Shockwave Human Class EX: origin is (0, 100) so sprite draws at (-regX, 100 - regY)
    // When mirrored (dir 4..6), flip across X = 64 -> xFactor = 64!
    const cw = 96, ch = 128;
    const ox = 16, oy = 112;
    const c = new Canvas(cw, ch, ox, oy);
    const doFlip = (flipDir !== entry.flip);
    const ink = (part === 'ey') ? 36 : (part === 'sd' ? 8 : 41);
    const blend = (part === 'sd') ? 20 : 100;
    drawLayer(c, {
      name: memName,
      decoded: dec,
      flip: doFlip,
      ink,
      blend,
      bgColor: (ink === 41) ? 0xffffff : undefined,
      z: 0,
      order: 0,
      shiftX: 0,
      shiftY: 0,
      xFactor: 64,
    });
    // Trim tightly around non-transparent pixels while keeping exact anchor relative to tile center (ox + 32, oy - 16)!
    // In Shockwave, a 64px avatar's feet stand at x = ox + 32, y = oy - 10!
    const t = trimRgba(cw, ch, c.data, ox + 32, oy - 10);
    if (!t) return;
    atlas.add(key, t.width, t.height, t.rgba, { ax: t.anchorX, ay: t.anchorY });
  }

  const ALL_DIRS = [0, 1, 2, 3, 4, 5, 6, 7];
  const SIT_DIRS = [0, 2, 4, 6];
  const LAY_DIRS = [0, 2];

  // Shadows
  for (const d of [0]) addPersonPart('std', 'sd', '001', d, 0);
  for (const d of [0, 2]) addPersonPart('sit', 'sd', '001', d, 0);

  // Core body, arms, sleeves, head, face, eyes
  for (const d of ALL_DIRS) {
    // Stand
    for (const [part, mod] of [['bd','001'],['lh','001'],['rh','001'],['ls','001'],['rs','001'],['hd','001'],['hd','002'],['fc','001'],['ey','001'],['ey','002']]) {
      addPersonPart('std', part, mod, d, 0);
    }
    // Walk (4 frames: 0,1,2,3)
    for (let f = 0; f < 4; f++) {
      for (const [part, mod] of [['bd','001'],['lh','001'],['rh','001'],['ls','001'],['rs','001']]) {
        addPersonPart('wlk', part, mod, d, f);
      }
    }
    // Wave (2 frames on left arm/sleeve, plus right arm for mirrored dirs)
    for (let f = 0; f < 2; f++) {
      addPersonPart('wav', 'lh', '001', d, f);
      addPersonPart('wav', 'ls', '001', d, f);
    }
    // Speak (frame 1 on head/face)
    addPersonPart('spk', 'hd', '001', d, 1);
    addPersonPart('spk', 'hd', '002', d, 1);
    addPersonPart('spk', 'fc', '001', d, 1);
    // Expressions (blink + smile + sad + angry)
    addPersonPart('eyb', 'ey', '001', d, 0);
    addPersonPart('eyb', 'ey', '002', d, 0);
    addPersonPart('sml', 'fc', '001', d, 0);
    addPersonPart('sad', 'fc', '001', d, 0);
    addPersonPart('agr', 'fc', '001', d, 0);
    // Carried & sipping drink cup (hh_people_2.cst h_crr_ri_006_* & h_drk_ri_006_*)
    addPersonPart('crr', 'ri', '006', d, 0);
    addPersonPart('drk', 'ri', '006', d, 0);
  }
  // Sit (body/arms)
  for (const d of SIT_DIRS) {
    for (const [part, mod] of [['bd','001'],['lh','001'],['rh','001'],['ls','001'],['rs','001']]) {
      addPersonPart('sit', part, mod, d, 0);
    }
  }
  // Lay (body/arms/head/face/eyes)
  for (const d of LAY_DIRS) {
    for (const [part, mod] of [['bd','001'],['lh','001'],['rh','001'],['ls','001'],['rs','001'],['hd','001'],['hd','002'],['fc','001'],['ey','001'],['ey','002']]) {
      addPersonPart('lay', part, mod, d, 0);
    }
  }

  // Hairstyles: 4 classic male + 4 classic female
  const HAIR_MODELS = ['001', '002', '003', '004', '501', '502', '503', '504'];
  for (const mod of HAIR_MODELS) {
    for (const d of ALL_DIRS) addPersonPart('std', 'hr', mod, d, 0);
    for (const d of LAY_DIRS) addPersonPart('lay', 'hr', mod, d, 0);
  }

  // Shirts: 3 classic male + 3 classic female
  const SHIRT_MODELS = ['001', '002', '003', '200', '201', '202'];
  for (const mod of SHIRT_MODELS) {
    for (const d of ALL_DIRS) {
      addPersonPart('std', 'ch', mod, d, 0);
      for (let f = 0; f < 4; f++) addPersonPart('wlk', 'ch', mod, d, f);
    }
    for (const d of SIT_DIRS) addPersonPart('sit', 'ch', mod, d, 0);
    for (const d of LAY_DIRS) addPersonPart('lay', 'ch', mod, d, 0);
  }

  // Legs: 2 classic male + 2 classic female
  const LEG_MODELS = ['001', '002', '200', '201'];
  for (const mod of LEG_MODELS) {
    for (const d of ALL_DIRS) {
      addPersonPart('std', 'lg', mod, d, 0);
      for (let f = 0; f < 4; f++) addPersonPart('wlk', 'lg', mod, d, f);
    }
    for (const d of SIT_DIRS) addPersonPart('sit', 'lg', mod, d, 0);
    for (const d of LAY_DIRS) addPersonPart('lay', 'lg', mod, d, 0);
  }

  // Shoes: 2 classic
  const SHOE_MODELS = ['001', '002'];
  for (const mod of SHOE_MODELS) {
    for (const d of ALL_DIRS) {
      addPersonPart('std', 'sh', mod, d, 0);
      for (let f = 0; f < 4; f++) addPersonPart('wlk', 'sh', mod, d, f);
    }
    for (const d of SIT_DIRS) addPersonPart('sit', 'sh', mod, d, 0);
    for (const d of LAY_DIRS) addPersonPart('lay', 'sh', mod, d, 0);
  }

  atlas.trimHeight();
  ALL_META.avatars = atlas.rects;
  writePng(path.join(ATLAS_DIR, 'atlas_avatars.png'), atlas.width, atlas.height, atlas.rgba);
  writePng(path.join(PREVIEW_DIR, '02_avatars_atlas.png'), atlas.width, atlas.height, atlas.rgba);
  const enc = encodeAtlasRLE(atlas.width, atlas.height, atlas.rgba);
  writeLuauPack('RealV7Pack_Avatars', 'avatars', atlas.width, atlas.height, enc);
  console.log(`  avatars: ${atlas.width}x${atlas.height}, ${Object.keys(atlas.rects).length} sprites, ${enc.paletteCount} colors, ${enc.rawBytes} bytes`);
}

// =============================================================================
// WRITE src/shared/Assets/RealV7AtlasMeta.luau
// =============================================================================
{
  const lines = [
    '--!strict',
    '-- Auto-generated 1:1 Habbo Shockwave Atlas Sprite Rect & Anchor Metadata',
    '-- Every rect maps directly to ImageRectOffset (x, y), ImageRectSize (w, h), and tile/pivot anchor (ax, ay).',
    '',
    'export type SpriteRect = {',
    '\tread x: number,',
    '\tread y: number,',
    '\tread w: number,',
    '\tread h: number,',
    '\tread ax: number,',
    '\tread ay: number,',
    '}',
    '',
    'local function r(x: number, y: number, w: number, h: number, ax: number, ay: number): SpriteRect',
    '\treturn table.freeze({ x = x, y = y, w = w, h = h, ax = ax, ay = ay })',
    'end',
    '',
    'local function freezeAtlas(t: { [string]: SpriteRect }): { [string]: SpriteRect }',
    '\treturn table.freeze(t) :: any',
    'end',
    '',
    'local Atlases: { [string]: { [string]: SpriteRect } } = {',
  ];

  for (const [atlasName, map] of Object.entries(ALL_META)) {
    lines.push(`\t${atlasName} = freezeAtlas({`);
    for (const [k, v] of Object.entries(map)) {
      lines.push(`\t\t["${k}"] = r(${v.x}, ${v.y}, ${v.w}, ${v.h}, ${v.ax}, ${v.ay}),`);
    }
    lines.push('\t}),');
  }
  lines.push('}');
  lines.push('');
  lines.push('local RealV7AtlasMeta = {}');
  lines.push('RealV7AtlasMeta.Atlases = table.freeze(Atlases)');
  lines.push('');
  lines.push('function RealV7AtlasMeta.getRect(atlasName: string, spriteKey: string): SpriteRect?');
  lines.push('\tlocal a = Atlases[atlasName]');
  lines.push('\tif a == nil then');
  lines.push('\t\treturn nil');
  lines.push('\tend');
  lines.push('\treturn a[spriteKey]');
  lines.push('end');
  lines.push('');
  lines.push('return table.freeze(RealV7AtlasMeta)');
  lines.push('');

  fs.writeFileSync(path.join(LUAU_ASSETS_DIR, 'RealV7AtlasMeta.luau'), lines.join('\n'));
  console.log('Wrote src/shared/Assets/RealV7AtlasMeta.luau');
}

// =============================================================================
// FULL SIMULATED 2005 HABBO ROOM PROOF COMPOSITE (rendered FROM our packed atlases!)
// Proves exact tile alignment, walls, doorway, hiliter, furni, avatars, balloons & toolbar!
// =============================================================================
console.log('Rendering 05_simulated_room.png directly from the packed atlases...');
{
  const roomW = 860, roomH = 560;
  const out = new Uint8ClampedArray(roomW * roomH * 4);
  // Classic Habbo pure black room backdrop
  for (let i = 0; i < roomW * roomH; i++) out[i * 4 + 3] = 255;

  // Load our freshly written atlas buffers in memory (same bytes Roblox decodes!)
  function readRawPngHelper(atlasName) {
    // Re-read from ATLAS_DIR? No, even better, read directly from the Luau Base64 RLE pack to prove round-trip!
    const packMap = {
      room_arch: 'RealV7Pack_RoomArch.luau',
      ui_chrome: 'RealV7Pack_UIChrome.luau',
      furni: 'RealV7Pack_Furni.luau',
      avatars: 'RealV7Pack_Avatars.luau',
    };
    const src = fs.readFileSync(path.join(LUAU_ASSETS_DIR, packMap[atlasName]), 'utf8');
    const chunks = [...src.matchAll(/\t"([A-Za-z0-9+/=]+)",/g)].map(m => m[1]);
    const bin = Buffer.from(chunks.join(''), 'base64');
    const w = bin.readUInt16LE(0), h = bin.readUInt16LE(2), palCount = bin.readUInt16LE(4), flag = bin[6];
    const palOff = 7;
    let pos = palOff + palCount * 4;
    const rgba = new Uint8ClampedArray(w * h * 4);
    let px = 0;
    while (px < w * h && pos < bin.length) {
      const run = bin[pos++];
      let idx;
      if (flag === 2) { idx = bin.readUInt16LE(pos); pos += 2; }
      else { idx = bin[pos++]; }
      const po = palOff + idx * 4;
      const r = bin[po], g = bin[po + 1], b = bin[po + 2], a = bin[po + 3];
      for (let k = 0; k < run && px < w * h; k++, px++) {
        const o = px * 4;
        rgba[o] = r; rgba[o + 1] = g; rgba[o + 2] = b; rgba[o + 3] = a;
      }
    }
    return { w, h, rgba };
  }

  const A = {
    room_arch: readRawPngHelper('room_arch'),
    ui_chrome: readRawPngHelper('ui_chrome'),
    furni: readRawPngHelper('furni'),
    avatars: readRawPngHelper('avatars'),
  };

  function blitSprite(atlasName, key, screenX, screenY, tintRgb = null, useAnchor = true) {
    const rec = ALL_META[atlasName][key];
    if (!rec) return;
    const src = A[atlasName];
    const dx0 = Math.round(screenX - (useAnchor ? rec.ax : 0));
    const dy0 = Math.round(screenY - (useAnchor ? rec.ay : 0));
    for (let y = 0; y < rec.h; y++) {
      const dy = dy0 + y;
      if (dy < 0 || dy >= roomH) continue;
      for (let x = 0; x < rec.w; x++) {
        const dx = dx0 + x;
        if (dx < 0 || dx >= roomW) continue;
        const so = ((rec.y + y) * src.w + (rec.x + x)) * 4;
        const sa = src.rgba[so + 3];
        if (sa === 0) continue;
        let sr = src.rgba[so], sg = src.rgba[so + 1], sb = src.rgba[so + 2];
        if (tintRgb) {
          sr = Math.round(sr * tintRgb[0] / 255);
          sg = Math.round(sg * tintRgb[1] / 255);
          sb = Math.round(sb * tintRgb[2] / 255);
        }
        const doff = (dy * roomW + dx) * 4;
        if (sa === 255) {
          out[doff] = sr; out[doff + 1] = sg; out[doff + 2] = sb; out[doff + 3] = 255;
        } else {
          const a = sa / 255, ia = 1 - a;
          out[doff] = Math.round(sr * a + out[doff] * ia);
          out[doff + 1] = Math.round(sg * a + out[doff + 1] * ia);
          out[doff + 2] = Math.round(sb * a + out[doff + 2] * ia);
        }
      }
    }
  }

  // Project (x, y, z) using exact Habbo V7 IsoCoord (64x32)!
  const OX = 420, OY = 210;
  const iso = (gx, gy, gz = 0) => [OX + (gx - gy) * 32, OY + (gx + gy) * 16 - gz * 32];

  // Classic Habbo V7 default wallpaper "201" (warm cream, left wall = right - 16) + floor "203" (olive-beige #989865)
  const wallRight = [232, 224, 198];
  const wallLeft = [216, 208, 182];
  const floorRgb = [152, 152, 102];

  // Draw walls on x=0 (left wall, y=0..6) and y=0 (right wall, x=0..6) using EXACT tile-center anchors!
  for (let y = 0; y < 7; y++) {
    const [sx, sy] = iso(0, y, 0);
    if (y === 2) {
      // Recessed Habbo doorway: doorway floor alcove strictly behind wall mask + door!
      const [dsx, dsy] = iso(-1, 2, 0);
      blitSprite('room_arch', 'floor_top_plain', dsx, dsy, [120, 120, 78]);
      blitSprite('room_arch', 'door_left_open', sx, sy);
      blitSprite('room_arch', 'wall_left_door_ornament', sx, sy, wallLeft);
    } else {
      blitSprite('room_arch', 'wall_left_ornament', sx, sy, wallLeft);
    }
  }
  {
    const [ex, ey] = iso(0, 6, 0);
    blitSprite('room_arch', 'wall_end_left', ex, ey);
  }
  for (let x = 0; x < 7; x++) {
    const [sx, sy] = iso(x, 0, 0);
    blitSprite('room_arch', 'wall_right_ornament', sx, sy, wallRight);
  }
  {
    const [wx, wy] = iso(3, 0, 0);
    blitSprite('room_arch', 'window_double', wx, wy);
    const [ex, ey] = iso(6, 0, 0);
    blitSprite('room_arch', 'wall_end_right', ex, ey);
  }
  // Draw 7x7 isometric room floor: crisp interior diamonds + exposed 3D slabs ONLY on perimeter edges!
  for (let y = 0; y < 7; y++) {
    for (let x = 0; x < 7; x++) {
      const [sx, sy] = iso(x, y, 0);
      blitSprite('room_arch', 'floor_top_plain', sx, sy, floorRgb);
      if (y === 6) blitSprite('room_arch', 'floor_slab_left', sx, sy, floorRgb);
      if (x === 6) blitSprite('room_arch', 'floor_slab_right', sx, sy, floorRgb);
    }
  }
  // Yellow Habbo tile hiliter on (3, 4)
  {
    const [hx, hy] = iso(3, 4, 0);
    blitSprite('room_arch', 'blockhilite', hx, hy, null, true);
  }

  // Place classic Habbo furni in back-to-front order!
  const furniScene = [
    ['yucca_plant_0_0', 0, 0],
    ['shelves_silo_2_0', 2, 0],
    ['mode_sofa_2_0', 4, 0],
    ['red_tv_4_1', 6, 1],
    ['classic_lamp_0_1', 0, 5],
    ['mode_coffee_table_0_0', 3, 2],
    ['plasto_chair_red_2_0', 2, 4],
    ['plasto_pod_green_4_0', 5, 4],
    ['holodice_0_6', 5, 2],
    ['plasto_round_table_0_0', 1, 5],
  ];
  for (const [k, gx, gy] of furniScene) {
    const [sx, sy] = iso(gx, gy, 0);
    // Shockwave furni origin is top-left of 64x32 diamond = (sx - 32, sy - 16)
    blitSprite('furni', k, sx - 32, sy - 16);
  }

  // Draw two real Habbo avatars (standing + waving + sitting!)
  function drawHabboFromAtlas(gx, gy, dir, act, frame, cfg) {
    const [sx, sy] = iso(gx, gy, 0);
    const parts = ['sd', 'lh', 'ls', 'bd', 'sh', 'lg', 'ch', 'hd', 'fc', 'ey', 'hr', 'rh', 'rs'];
    for (const p of parts) {
      let a = act;
      let f = (act === 'wlk') ? frame : 0;
      let d = dir;
      if (p === 'sd') { a = (act === 'sit') ? 'sit' : 'std'; d = (a === 'sit' && (dir === 2 || dir === 6)) ? 2 : 0; f = 0; }
      if (p === 'hd' || p === 'fc' || p === 'ey' || p === 'hr') { a = (act === 'lay') ? 'lay' : 'std'; f = 0; }
      if ((p === 'lh' || p === 'ls') && act === 'wav') { a = 'wav'; f = 1; }
      const mod = cfg.m[p];
      let k = `${a}_${p}_${mod}_${d}_${f}`;
      if (!ALL_META.avatars[k]) k = `std_${p}_${mod}_${d}_0`;
      if (!ALL_META.avatars[k]) continue;
      blitSprite('avatars', k, sx, sy + 12, p === 'ey' || p === 'sd' ? null : cfg.c[p]);
    }
  }
  drawHabboFromAtlas(2, 2, 2, 'wav', 0, {
    m: { sd:'001', bd:'001', hd:'001', fc:'001', ey:'001', hr:'001', ch:'001', ls:'001', rs:'001', lh:'001', rh:'001', lg:'001', sh:'001' },
    c: { bd:[255,203,152], hd:[255,203,152], fc:[255,203,152], lh:[255,203,152], rh:[255,203,152], hr:[66,46,30], ch:[204,68,68], ls:[204,68,68], rs:[204,68,68], lg:[78,128,188], sh:[45,45,45] }
  });
  drawHabboFromAtlas(4, 3, 4, 'std', 0, {
    m: { sd:'001', bd:'001', hd:'002', fc:'001', ey:'002', hr:'501', ch:'201', ls:'001', rs:'001', lh:'001', rh:'001', lg:'201', sh:'002' },
    c: { bd:[244,187,134], hd:[244,187,134], fc:[244,187,134], lh:[244,187,134], rh:[244,187,134], hr:[226,190,88], ch:[232,128,168], ls:[232,128,168], rs:[232,128,168], lg:[78,128,188], sh:[45,45,45] }
  });

  // Classic Habbo bottom toolbar using REAL alapalkki_bg + REAL Habbo toolbar icons!
  for (let x = 0; x < roomW; x++) blitSprite('ui_chrome', 'toolbar_bg', x, roomH - 46, null, false);
  const icons = ['icon_hotel', 'icon_nav', 'icon_hand', 'icon_catalog', 'icon_console', 'icon_purse', 'icon_hc', 'icon_help'];
  let ix = 16;
  for (const ic of icons) {
    const r = ALL_META.ui_chrome[ic];
    if (r) {
      blitSprite('ui_chrome', ic, ix, roomH - 23 - Math.floor(r.h / 2), null, false);
      ix += r.w + 18;
    }
  }
  // Classic Habbo chat balloon preview at top!
  blitSprite('ui_chrome', 'balloon_left', 260, 42, [242, 200, 200], false);
  for (let x = 0; x < 240; x++) blitSprite('ui_chrome', 'balloon_middle', 266 + x, 42, [242, 200, 200], false);
  blitSprite('ui_chrome', 'balloon_right', 506, 42, [242, 200, 200], false);

  writePng(path.join(PREVIEW_DIR, '05_simulated_room.png'), roomW, roomH, out);
  console.log('Wrote workspace_processed/v7_preview/05_simulated_room.png!');
}
