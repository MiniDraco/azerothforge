# WoW 3.3.5a (Build 12340) Client File Formats — Implementation Reference

A byte-level reverse-engineering reference for the World of Warcraft **3.3.5a / build 12340 (Wrath of the Lich King)** client file formats, written for developers building an all-in-one modding tool (AzerothForge).

**Scope & conventions**

- All multi-byte integers are **little-endian** unless noted. WoW client formats are LE throughout.
- Chunked formats (M2 chunks in later versions, WMO, ADT, WDT, WDL) use a 4-byte **chunk magic written in reverse** on disk. The wiki documents them in human-readable order (e.g. `MVER`), but on disk you read `REVM`. Read the 4 bytes raw and compare; do not assume an order.
- `M2Array<T>` / "n/ofs pair" means two `uint32`: a **count** followed by an **offset** relative to the start of the containing data block (file start for M2/MD20, chunk-data start for some chunks).
- Struct tables use: **Offset | Size | Type | Field | Notes**. Offsets are within the struct/record unless stated.
- 3.3.5a M2 files are the **pre-Legion monolithic MD20** layout (magic `MD20`, *not* the chunked `MD21`). ADT in WotLK is **monolithic** (single `.adt` file per tile, no `_tex0`/`_obj0` split — that is Cataclysm+).
- Where a layout is genuinely uncertain for 3.3.5a specifically, it is flagged **[UNCERTAIN]**.

**Primary sources** (cited inline): [wowdev.wiki](https://wowdev.wiki) (MPQ, BLP, M2, M2/.skin, WMO, ADT/v18, DBC pages), [WoWDBDefs](https://github.com/wowdev/WoWDBDefs) (canonical machine-readable DBC column definitions, build-ranged), Ladislav Zezula's [StormLib](https://github.com/ladislav-zezula/StormLib) and [zezula.net MPQ format](http://www.zezula.net/en/mpq/mpqformat.html) (MPQ canonical), TrinityCore DBC wiki ([trinitycore.info/files/DBC/335](https://trinitycore.info/files/DBC/335)), and the [skarndev](https://github.com/skarndev/WoW-010-editor-scripts-templates.) / [CucFlavius Zee](https://github.com/CucFlavius/Zee-010-Templates) 010-Editor binary templates.

---

## Table of Contents

1. [MPQ (v1) Archives](#1-mpq-v1-archives)
2. [BLP2 Textures](#2-blp2-textures)
3. [DBC Client Databases](#3-dbc-client-databases) (+ full 3.3.5a schemas)
4. [M2 Models (.m2 + .skin)](#4-m2-models-m2--skin)
5. [WMO World Map Objects](#5-wmo-world-map-objects)
6. [ADT Terrain Tiles](#6-adt-terrain-tiles)
7. [WDT / WDL](#7-wdt--wdl)
8. [How the Formats Interconnect](#8-how-the-formats-interconnect)

---

## 1. MPQ (v1) Archives

**Purpose.** MoPaQ ("Mike O'Brien Pack") is Blizzard's archive container. The 3.3.5a client ships all game data in MPQs under `Data/` and `Data/<locale>/` (e.g. `common.MPQ`, `common-2.MPQ`, `expansion.MPQ`, `lichking.MPQ`, `patch.MPQ`, `patch-2.MPQ`, `patch-3.MPQ`, locale `locale-enUS.MPQ`, `patch-enUS.MPQ`, ...). Higher-numbered patch archives **override** files of the same name in base archives — load order matters.

**Version.** WotLK uses **MPQ format version 1** (`wFormatVersion == 1`), the v2 header (the 44-byte header with `ArchiveSize64` / hi-block table), which extends the classic v0 32-byte header. (StormLib auto-handles both.) Sources: [wowdev.wiki/MPQ](https://wowdev.wiki/MPQ), [zezula.net MPQ format](http://www.zezula.net/en/mpq/mpqformat.html).

> **Canonical library:** Use **StormLib** ([github.com/ladislav-zezula/StormLib](https://github.com/ladislav-zezula/StormLib)) for all read/write. It handles hashing, encryption, sector tables, compression chains, `(listfile)`, `(attributes)`, and table rebuilds. Re-implement only if you must; the format below is what StormLib abstracts.

### 1.1 Archive header — `TMPQHeader`

The archive may be preceded by other data; find the header by scanning at 512-byte (0x200) boundaries for the magic. Source: [zezula.net](http://www.zezula.net/en/mpq/mpqformat.html).

| Offset | Size | Type | Field | Notes |
|---|---|---|---|---|
| 0x00 | 4 | char[4] | Magic | `'M','P','Q',0x1A` = `MPQ\x1A`. (`MPQ\x1B` = shunt/userdata header, rare; not used by retail WotLK MPQs) |
| 0x04 | 4 | uint32 | HeaderSize | Size of this header (0x20 for v0, 0x2C for v1) |
| 0x08 | 4 | uint32 | ArchiveSize | Size of whole archive in bytes (v1: may be unreliable; prefer computing from tables) |
| 0x0C | 2 | uint16 | FormatVersion | **1** for WotLK (0 = Classic/TBC) |
| 0x0E | 2 | uint16 | SectorSizeShift | Logical sector size = `512 << SectorSizeShift`. Typically 3 → 4096-byte sectors |
| 0x10 | 4 | uint32 | HashTablePos | Offset to hash table, relative to archive (header) start |
| 0x14 | 4 | uint32 | BlockTablePos | Offset to block table, relative to archive start |
| 0x18 | 4 | uint32 | HashTableSize | Number of **entries** in hash table (always power of two) |
| 0x1C | 4 | uint32 | BlockTableSize | Number of entries in block table |
| **v1 (format version ≥ 1) extension:** | | | | |
| 0x20 | 8 | uint64 | HiBlockTablePos | Offset to hi-block table (high 16 bits of file positions for >4 GB; usually 0 in WotLK) |
| 0x28 | 2 | uint16 | HashTablePosHi | High 16 bits of HashTablePos (0 in practice) |
| 0x2A | 2 | uint16 | BlockTablePosHi | High 16 bits of BlockTablePos (0 in practice) |

For 3.3.5a you can treat archives as effectively 32-bit (under 4 GB), so the v1 hi fields are zero.

### 1.2 Hash table — array of `TMPQHash` (16 bytes each)

Filenames are **not stored** in the archive. Each file is found by hashing its name three ways. The whole hash table is **encrypted** with the key `HashString("(hash table)", MPQ_HASH_FILE_KEY=0x300)`. Decrypt the entire table (size = `HashTableSize * 16` bytes) before use. Source: [zezula.net](http://www.zezula.net/en/mpq/mpqformat.html), [wowdev.wiki/MPQ](https://wowdev.wiki/MPQ).

| Offset | Size | Type | Field | Notes |
|---|---|---|---|---|
| 0x00 | 4 | uint32 | dwName1 | `HashString(filename, MPQ_HASH_NAME_A=0x100)` |
| 0x04 | 4 | uint32 | dwName2 | `HashString(filename, MPQ_HASH_NAME_B=0x200)` |
| 0x08 | 2 | uint16 | lcLocale | Locale (0 = neutral/default; 0x409 = enUS, etc.) |
| 0x0A | 2 | uint16 | wPlatform | Platform (0) |
| 0x0C | 4 | uint32 | dwBlockIndex | Index into block table, or sentinel |

Sentinel block-index values: `0xFFFFFFFF` = **HASH_ENTRY_EMPTY** (never used; stops a probe search), `0xFFFFFFFE` = **HASH_ENTRY_DELETED** (was used, now deleted; skip but keep probing).

### 1.3 Block table — array of `TMPQBlock` (16 bytes each)

Encrypted with key `HashString("(block table)", 0x300)`. Source: [zezula.net](http://www.zezula.net/en/mpq/mpqformat.html).

| Offset | Size | Type | Field | Notes |
|---|---|---|---|---|
| 0x00 | 4 | uint32 | dwFilePos | File data offset, relative to archive start (low 32 bits; combine with hi-block table for >4 GB) |
| 0x04 | 4 | uint32 | dwCSize | Compressed (stored) size in bytes |
| 0x08 | 4 | uint32 | dwFSize | Uncompressed (full) file size in bytes |
| 0x0C | 4 | uint32 | dwFlags | Bit flags, below |

**Block flags** (from StormLib `StormLib.h`):

| Value | Name | Meaning |
|---|---|---|
| 0x00000100 | MPQ_FILE_IMPLODE | Compressed with PKWARE DCL (old "implode") |
| 0x00000200 | MPQ_FILE_COMPRESS | Compressed with one or more methods (multi-method mask, see §1.6) |
| 0x00010000 | MPQ_FILE_ENCRYPTED | Sectors are encrypted with the file key |
| 0x00020000 | MPQ_FILE_KEY_V2 (a.k.a. FIX_KEY) | File key adjusted by file position & size |
| 0x00100000 | MPQ_FILE_PATCH_FILE | File is an incremental patch (rare in WotLK base data) |
| 0x01000000 | MPQ_FILE_SINGLE_UNIT | File stored as one block (no per-sector table) |
| 0x02000000 | MPQ_FILE_DELETE_MARKER | Deletion marker (file removed in a patch archive) |
| 0x04000000 | MPQ_FILE_SECTOR_CRC | Sector-checksum array appended after sectors |
| 0x80000000 | MPQ_FILE_EXISTS | Block entry is valid/in use |

### 1.4 Locating & extracting a file

1. Compute the three hashes of the (uppercased, backslash-separated) filename: `idx = HashString(name, 0)` (table offset), `n1 = HashString(name, 0x100)`, `n2 = HashString(name, 0x200)`.
2. Start at `i = idx & (HashTableSize - 1)`; linear-probe forward (wrapping). For each entry: if `dwBlockIndex == HASH_ENTRY_EMPTY` → not found; if `dwName1==n1 && dwName2==n2` and locale matches → hit.
3. Read `TMPQBlock` at `dwBlockIndex`. Seek to `archiveStart + dwFilePos`.
4. Read the **sector offset table** if multi-sector: a `uint32[numSectors+1]` of offsets (relative to file data start). Number of sectors = `ceil(dwFSize / sectorSize)`. If `MPQ_FILE_SINGLE_UNIT`, there is no sector table — the whole `dwCSize` is one unit.
5. If encrypted, derive the file key from `HashString(basename, 0x300)`; if `KEY_V2`, adjust: `key = (key + dwFilePos) ^ dwFSize`. The sector-offset table is encrypted with `key - 1`; sector *i* with `key + i`.
6. For each sector: if `MPQ_FILE_COMPRESS`, the first byte is the **compression mask**; decompress accordingly (§1.6). If `MPQ_FILE_IMPLODE`, decompress with PKWARE DCL (no mask byte). If a sector's stored size equals its uncompressed size, it is stored verbatim (skip decompression).

The `HashString` algorithm (Storm hash) uses a precomputed crypt table of 0x500 `uint32`. Pseudocode:

```c
uint32 HashString(const char* key, uint32 hashType) {
    uint32 seed1 = 0x7FED7FED, seed2 = 0xEEEEEEEE;
    for (; *key; ++key) {
        int ch = toupper((uint8)*key);
        if (ch == '/') ch = '\\';            // normalize separators
        seed1 = StormBuffer[(hashType<<8) + ch] ^ (seed1 + seed2);
        seed2 = ch + seed1 + seed2 + (seed2 << 5) + 3;
    }
    return seed1;
}
```

### 1.5 The `(listfile)` and `(attributes)`

Filenames live in a pseudo-file named **`(listfile)`** stored inside the archive (newline/`;`-separated paths). Without it, you only have hashes and cannot recover names — but you can still extract a known name. `(attributes)` holds optional CRC32/MD5/timestamps. Always write/update `(listfile)` when adding files so other tools can enumerate.

### 1.6 Compression methods used in WotLK

When `MPQ_FILE_COMPRESS` is set, each sector's first byte is an OR of method flags (StormLib `MPQ_COMPRESSION_*`). Decompress in the documented order (the byte tells you which were applied):

| Mask | Method | Notes |
|---|---|---|
| 0x01 | HUFFMANN | Huffman (mainly WAVE audio) |
| 0x02 | ZLIB | **Deflate / zlib — the dominant method in WoW MPQs** |
| 0x08 | PKWARE | PKWARE DCL "implode" (also via the IMPLODE flag without a mask byte) |
| 0x10 | BZIP2 | bzip2 (appears in some WotLK data) |
| 0x20 | SPARSE | Sparse/RLE-ish (Blizzard custom) |
| 0x40 | ADPCM_MONO | IMA ADPCM mono (audio) |
| 0x80 | ADPCM_STEREO | IMA ADPCM stereo (audio) |
| 0x12 | LZMA | (combined value seen; rare pre-Cata) |

For a modding tool, **zlib (0x02)** for general files is the safe, compatible choice when writing. Source: StormLib `SCompCompress` / `StormLib.h`.

### 1.7 Adding / writing files

Practical approach: open with `SFileOpenArchive`, `SFileCreateFile`/`SFileAddFileEx` (StormLib) with `MPQ_FILE_COMPRESS | MPQ_FILE_REPLACEEXISTING` and `MPQ_COMPRESSION_ZLIB`, then `SFileCompactArchive` and `SFileFlushArchive`. Manual writing requires: allocating/growing hash & block tables (resize to next power of two if full), compressing into sectors, building the sector-offset table, encrypting if desired, appending file data, and updating `(listfile)`. **For WoW patching, the common pattern is to create a new `patch-4.MPQ` (or higher letter/number) containing only your changed files** rather than rewriting base archives — the client's override order picks the newest.

---

## 2. BLP2 Textures

**Purpose.** BLP ("Blizzard Picture") is the texture format. Every in-game texture (creature skins, item icons, UI, terrain layers, character sections) is a `.blp`. WotLK uses **BLP2**. Source: [wowdev.wiki/BLP](https://wowdev.wiki/BLP), [warcraft.wiki.gg/wiki/BLP_files](https://warcraft.wiki.gg/wiki/BLP_files).

**Where it lives.** Inside MPQs, e.g. `Creature/<name>/<name>.blp`, `Interface/Icons/<icon>.blp`, `Tileset/...`, `Item/...`.

### 2.1 BLP2 header (148 bytes), then 256-entry palette region

| Offset | Size | Type | Field | Notes |
|---|---|---|---|---|
| 0x00 | 4 | char[4] | magic | `'BLP2'` |
| 0x04 | 4 | uint32 | type | 0 = JPEG (legacy, almost never in WotLK), **1 = "direct"/S3TC path** (normal) |
| 0x08 | 1 | uint8 | colorEncoding (compression) | 1 = uncompressed/palettized, **2 = DXTC (S3TC)**, 3 = uncompressed BGRA (ARGB8888) |
| 0x09 | 1 | uint8 | alphaSize (alpha bit depth) | 0, 1, 4, or 8 |
| 0x0A | 1 | uint8 | preferredFormat (alphaType) | DXT selector / format hint (see §2.2) |
| 0x0B | 1 | uint8 | hasMips | 0 or 1 (mipmaps present) |
| 0x0C | 4 | uint32 | width | Pixels (power of two) |
| 0x10 | 4 | uint32 | height | Pixels (power of two) |
| 0x14 | 64 | uint32[16] | mipOffsets | File offset of each mip's data (0 for unused levels) |
| 0x54 | 64 | uint32[16] | mipSizes | Byte size of each mip's data |
| 0x94 | 1024 | uint32[256] | palette | **BGRA** palette, present/meaningful only when `colorEncoding == 1`. Always physically present (header is effectively 148 + 1024 = 1172 / 0x494 bytes) |

Mip 0 is full size; each subsequent level halves W and H down to 1×1. Mip data begins at `mipOffsets[i]`.

### 2.2 Pixel formats by `colorEncoding` / `alphaSize` / `preferredFormat`

- **colorEncoding 1 (palettized, "RAW1"):** Pixel data = `width*height` bytes of palette indices (mip-by-mip). After the index block, an alpha block follows for the same pixels: `alphaSize==8` → 1 byte/pixel; `alphaSize==4` → 4 bits/pixel (packed); `alphaSize==1` → 1 bit/pixel; `alphaSize==0` → no alpha (opaque). Colors come from the 256-entry BGRA palette (use B,G,R; take A from the alpha block, not the palette's A).
- **colorEncoding 2 (DXTC / S3TC):** block-compressed. The exact DXT variant is chosen by `alphaSize` + `preferredFormat`:
  - `alphaSize 0` → **DXT1** (8 bytes / 4×4 block, 1-bit punch-through alpha at most).
  - `alphaSize 1` → **DXT1** with the 1-bit alpha endpoint convention.
  - `alphaSize 4 or 8` with `preferredFormat == 1` → **DXT3** (16 bytes/block; explicit 4-bit alpha).
  - `alphaSize 8` with `preferredFormat == 7` (and the common WotLK value) → **DXT5** (16 bytes/block; interpolated alpha).
  - Rule of thumb used by tools: `preferredFormat 0 → DXT1, 1 → DXT3, 7 → DXT5`. Source: [warcraft.wiki.gg/wiki/BLP_files](https://warcraft.wiki.gg/wiki/BLP_files), [wowdev.wiki/BLP](https://wowdev.wiki/BLP).
- **colorEncoding 3 (uncompressed BGRA, "RAW3"):** 4 bytes/pixel, B,G,R,A order. (Less common; used for some UI.)

### 2.3 Reading & writing programmatically (BLP ↔ PNG)

**Read → RGBA:** parse header; for each requested mip, decode per §2.2 into RGBA8888. For DXT, use any S3TC decoder (e.g. `squish`, `bcdec`, or `texture2ddecoder`). For palettized, map indices through the BGRA palette and merge the separate alpha block. Flip nothing — BLP is top-left origin like PNG.

**Write PNG → BLP2 (recommended defaults):**
- Resize to power-of-two if needed; generate the mip chain to 1×1.
- Choose encoding: opaque or simple textures → **DXT1** (`colorEncoding=2, alphaSize=0, preferredFormat=0`); textures with smooth alpha (most creature/item skins, icons with soft edges) → **DXT5** (`colorEncoding=2, alphaSize=8, preferredFormat=7`). UI elements needing crisp alpha sometimes use uncompressed BGRA (`colorEncoding=3`).
- Compress each mip with the chosen DXT (squish high-quality), write `mipOffsets`/`mipSizes` sequentially after the 1172-byte header region, set `hasMips=1`, `type=1`.
- For palettized output, median-cut to 256 colors, write the BGRA palette, then index + alpha blocks.

Existing libraries: **BLPConverter** (Blizzard-style CLI), **wow-blp** (Rust, docs.rs/wow-blp), Python's `python-blp`, .NET `SereniaBLPLib`. For an all-in-one tool, embedding `squish` + a small BLP2 (de)serializer covers virtually all WotLK textures.

---

## 3. DBC Client Databases

**Purpose.** `.dbc` ("DataBase Client") files are flat client-side tables: fixed-width records + a shared string block. They define creatures' display, spells, items' appearance, races, talents, achievements, factions, maps, areas, lighting, etc. The client and server must agree on these. Modders edit DBCs to add creatures, spells, items, custom content. Source: [wowdev.wiki/DBC](https://wowdev.wiki/DBC).

**Where they live.** Inside MPQs under `DBFilesClient\*.dbc`. Servers (TrinityCore/AzerothCore) load matching copies.

### 3.1 WDBC header (20 bytes)

| Offset | Size | Type | Field | Notes |
|---|---|---|---|---|
| 0x00 | 4 | char[4] | magic | `'WDBC'` |
| 0x04 | 4 | uint32 | recordCount | Number of records |
| 0x08 | 4 | uint32 | fieldCount | Number of 4-byte fields per record |
| 0x0C | 4 | uint32 | recordSize | Bytes per record (normally `fieldCount * 4`) |
| 0x10 | 4 | uint32 | stringBlockSize | Size in bytes of the trailing string block |

Layout: `[20-byte header][recordCount × recordSize bytes of records][stringBlockSize bytes of strings]`.

### 3.2 Record block & field types

Every field is **4 bytes** in WDBC. Logical types overlaid on those 4 bytes:
- **int32 / uint32** — direct value.
- **float** — IEEE 754.
- **string** — a `uint32` **byte-offset into the string block** (0 = empty string, points at the leading NUL). Strings are NUL-terminated UTF-8.
- **localized string ("loc" / `_lang`)** — occupies **17 fields**: 16 `uint32` string offsets (one per client locale: enUS, koKR, frFR, deDE, zhCN, zhTW, esES, esMX, ruRU, + 7 reserved) **plus 1 `uint32` flags field**. So one `_lang` column = 17 × 4 = 68 bytes. This is critical when counting `fieldCount`.
- **bool** — stored as uint32 (0/1) or packed into a flags int.
- **byte array packed in an int** — e.g. some color fields are BGRX packed into one uint32.

### 3.3 String block

A blob of NUL-terminated UTF-8 strings. Offset 0 is conventionally a single `\0` so that "0" means empty. When **writing**, deduplicate identical strings to keep the block small, recompute every offset, then set `stringBlockSize`.

### 3.4 Reading & writing

**Read:** parse header → slice records → for each field interpret per your schema; resolve string offsets against the string block. You need an external schema (column definitions) because the file itself carries no column names. Use [WoWDBDefs](https://github.com/wowdev/WoWDBDefs) `.dbd` files (build-ranged; pick the layout whose range includes `3.3.5.12340`).

**Write:** keep records fixed-width; rebuild the string block (collect all strings, assign offsets, NUL-terminate); update `recordCount`, `recordSize` (= `fieldCount*4`), `stringBlockSize`. Keep `fieldCount` consistent or the client/emulator will misread. Adding a row = append a record + add its strings.

> **Locale note for tooling:** Many WotLK private-server toolchains store a `_lang` localized string as the 16 locale offsets + flags. Some community tools and TrinityCore's loader collapse this and only populate the relevant locale slot. Match `fieldCount` to the real on-disk file you ship; the schemas below mark `_lang` columns explicitly.

### 3.5 Key 3.3.5a table schemas

Each schema lists fields **in on-disk order**. Types: `u32`=uint32, `i32`=int32, `f32`=float, `str`=string offset, `loc`=localized string (17 fields each), `[n]`=array. All verified against WoWDBDefs for a build range that includes **3.3.5.12340** unless flagged. The `$id$` field is the primary key (record ID).

#### CreatureDisplayInfo
Maps a "display id" to a model + textures + scale. Source: [WoWDBDefs CreatureDisplayInfo](https://github.com/wowdev/WoWDBDefs/blob/master/definitions/CreatureDisplayInfo.dbd), [wowdev.wiki/DB/CreatureDisplayInfo](https://wowdev.wiki/DB/CreatureDisplayInfo).

| # | Field | Type | Notes |
|---|---|---|---|
| 1 | ID | u32 | The "DisplayID" used by `creature_template.modelid*` |
| 2 | ModelID | u32 | FK → CreatureModelData.ID |
| 3 | SoundID | u32 | FK → SoundEntries (0 = use model default) |
| 4 | ExtendedDisplayInfoID | u32 | FK → CreatureDisplayInfoExtra (player-like NPCs: equipment/skin) |
| 5 | CreatureModelScale | f32 | Visual scale multiplier |
| 6 | CreatureModelAlpha | u32 | Opacity 0–255 |
| 7–9 | TextureVariation[3] | str | Skin texture filenames (replace `Creature\X\Texture` slots) |
| 10 | PortraitTextureName | str | Portrait override texture |
| 11 | SizeClass | u32 | |
| 12 | BloodID | u32 | FK → UnitBlood |
| 13 | NPCSoundID | u32 | FK → NPCSounds |
| 14 | ParticleColorID | u32 | FK → ParticleColor |
| 15 | CreatureGeosetData | u32 | Packed geoset selection bits |
| 16 | ObjectEffectPackageID | u32 | |

#### CreatureModelData
Points a model id to the actual `.m2`/`.mdx` file and physical/spatial params. Source: [WoWDBDefs CreatureModelData](https://github.com/wowdev/WoWDBDefs/blob/master/definitions/CreatureModelData.dbd) (range incl. 3.3.5.12340), [wowdev.wiki/DB/CreatureModelData](https://wowdev.wiki/DB/CreatureModelData).

| # | Field | Type | Notes |
|---|---|---|---|
| 1 | ID | u32 | |
| 2 | Flags | u32 | |
| 3 | ModelName | str | **Path to the model**, e.g. `Creature\Murloc\Murloc.mdx` (client maps `.mdx`→`.m2`) |
| 4 | SizeClass | u32 | |
| 5 | ModelScale | f32 | |
| 6 | BloodID | u32 | FK → UnitBloodLevels |
| 7 | FootprintTextureID | u32 | FK → FootprintTextures |
| 8 | FootprintTextureLength | f32 | |
| 9 | FootprintTextureWidth | f32 | |
| 10 | FootprintParticleScale | f32 | |
| 11 | FoleyMaterialID | u32 | |
| 12 | FootstepShakeSize | u32 | |
| 13 | DeathThudShakeSize | u32 | |
| 14 | SoundID | u32 | FK → CreatureSoundData |
| 15 | CollisionWidth | f32 | |
| 16 | CollisionHeight | f32 | |
| 17 | MountHeight | f32 | Rider Z offset when this is a mount |
| 18–23 | GeoBoxMin/Max XYZ | f32 ×6 | Bounding box (added in WotLK) |
| 24 | WorldEffectScale | f32 | |
| 25 | AttachedEffectScale | f32 | |
| 26 | MissileCollisionRadius | f32 | |
| 27 | MissileCollisionPush | f32 | |
| 28 | MissileCollisionRaise | f32 | |

#### ItemDisplayInfo
Visual appearance for items (models, textures, icon, geoset modifiers). Source: [WoWDBDefs ItemDisplayInfo](https://github.com/wowdev/WoWDBDefs/blob/master/definitions/ItemDisplayInfo.dbd) (range `3.0.1.8303-3.3.5.12340`), [wowdev.wiki/DB/ItemDisplayInfo](https://wowdev.wiki/DB/ItemDisplayInfo).

| # | Field | Type | Notes |
|---|---|---|---|
| 1 | ID | u32 | The "DisplayInfoID" used by `item_template.displayid` & Item.dbc |
| 2–3 | ModelName[2] | str ×2 | Left/right (e.g. weapons), or main model |
| 4–5 | ModelTexture[2] | str ×2 | Textures for the models above |
| 6–7 | InventoryIcon[2] | str ×2 | Icon name(s) under `Interface\Icons\` |
| 8–10 | GeosetGroup[3] | u32 ×3 | Geoset modifiers on the *character* model (e.g. gloves enable mesh part 401+value) |
| 11 | Flags | u32 | |
| 12 | SpellVisualID | u32 | FK → SpellVisual (enchant glow etc.) |
| 13 | GroupSoundIndex | u32 | |
| 14–15 | HelmetGeosetVis[2] | u32 ×2 | Hide hair/facial geosets for helmets (male/female) |
| 16–23 | Texture[8] | str ×8 | Armor textures applied to the body (arm upper/lower, hand, torso upper/lower, leg upper/lower, foot) |
| 24 | ItemVisual | u32 | FK → ItemVisuals (particle/enchant) |
| 25 | ParticleColorID | u32 | |

#### Item
Minimal client-side item table (gameplay stats live in the server DB / `item_template`). Source: [WoWDBDefs Item](https://github.com/wowdev/WoWDBDefs/blob/master/definitions/Item.dbd) (range `3.0.2.9056-3.3.5.12340`).

| # | Field | Type | Notes |
|---|---|---|---|
| 1 | ID | u32 | Item entry (matches server `item_template.entry`) |
| 2 | ClassID | u32 | Item class |
| 3 | SubclassID | u32 | Item subclass |
| 4 | SoundOverrideSubclassID | i32 | -1 = none |
| 5 | Material | u32 | FK → Material (pickup/sheath sound material) |
| 6 | DisplayInfoID | u32 | **FK → ItemDisplayInfo.ID** |
| 7 | InventoryType | u32 | Slot type |
| 8 | SheatheType | u32 | |

#### Spell
The big one. WotLK 3.3.5a `Spell.dbc` has **234 fields**, `recordSize` 936 bytes (`234 × 4`). Below are the modder-critical fields in on-disk order (full 234-field map is large; arrays are noted). Source: [WoWDBDefs Spell](https://github.com/wowdev/WoWDBDefs/blob/master/definitions/Spell.dbd), [trinitycore.info/files/DBC/335/spell](https://trinitycore.info/files/DBC/335/spell), [wowdev.wiki/DB/Spell](https://wowdev.wiki/DB/Spell).

Field order (3.3.5a):
1. `ID` u32
2. `Category` u32
3. `Dispel` u32
4. `Mechanic` u32
5. `Attributes` u32, then `AttributesEx` … `AttributesExG` (**7 more u32**, total 8 attribute masks). See [Spell.dbc/Attributes](https://wowdev.wiki/Spell.dbc/Attributes).
- `Stances` (u32) / `StancesNot` (u32), `Targets` u32, `TargetCreatureType` u32, `RequiresSpellFocus` u32, `FacingCasterFlags` u32.
- `CasterAuraState` u32, `TargetAuraState` u32, `CasterAuraStateNot` u32, `TargetAuraStateNot` u32, `CasterAuraSpell` u32, `TargetAuraSpell` u32, `ExcludeCasterAuraSpell` u32, `ExcludeTargetAuraSpell` u32.
- `CastingTimeIndex` u32 (→ SpellCastTimes.dbc), `RecoveryTime` u32, `CategoryRecoveryTime` u32, `InterruptFlags` u32, `AuraInterruptFlags` u32, `ChannelInterruptFlags` u32, `ProcFlags` u32, `ProcChance` u32, `ProcCharges` u32.
- `MaxLevel` u32, `BaseLevel` u32, `SpellLevel` u32, `DurationIndex` u32 (→ SpellDuration.dbc), `PowerType` u32, `ManaCost` u32, `ManaCostPerLevel` u32, `ManaPerSecond` u32, `ManaPerSecondPerLevel` u32, `RangeIndex` u32 (→ SpellRange.dbc), `Speed` f32, `ModalNextSpell` u32, `StackAmount` u32.
- `Totem[2]` u32, `Reagent[8]` i32, `ReagentCount[8]` i32.
- `EquippedItemClass` i32, `EquippedItemSubClassMask` i32, `EquippedItemInventoryTypeMask` i32.
- **Effect arrays (each [3], one per spell effect slot):** `Effect[3]` u32, `EffectDieSides[3]` i32, `EffectRealPointsPerLevel[3]` f32, `EffectBasePoints[3]` i32, `EffectMechanic[3]` u32, `ImplicitTargetA[3]` u32, `ImplicitTargetB[3]` u32, `EffectRadiusIndex[3]` u32, `EffectAura[3]` u32 (aura type), `EffectAuraPeriod[3]` u32, `EffectAmplitude[3]` f32, `EffectChainTargets[3]` u32, `EffectItemType[3]` u32, `EffectMiscValue[3]` i32, `EffectMiscValueB[3]` i32, `EffectTriggerSpell[3]` u32, `EffectPointsPerCombo[3]` f32, `EffectSpellClassMaskA/B/C[3]` u32 (flag masks).
- `SpellVisualID[2]` u32, `SpellIconID` u32 (**→ SpellIcon.dbc**), `ActiveIconID` u32 (→ SpellIcon.dbc), `SpellPriority` u32.
- `Name_lang` **loc**, `NameSubtext_lang` **loc**, `Description_lang` **loc**, `AuraDescription_lang` **loc** (each 17 fields).
- `ManaCostPct` u32, `StartRecoveryCategory` u32, `StartRecoveryTime` u32, `MaxTargetLevel` u32, `SpellClassSet` u32, `SpellClassMask[3]` u32, `MaxTargets` u32, `DefenseType` u32, `PreventionType` u32, `StanceBarOrder` u32, `EffectChainAmplitude[3]` f32, `MinFactionID` u32, `MinReputation` u32, `RequiredAuraVision` u32, `RequiredTotemCategoryID[2]` u32, `RequiredAreasID` i32, `SchoolMask` u32, `RuneCostID` u32, `SpellMissileID` u32, `PowerDisplayID` i32, `EffectBonusMultiplier[3]` f32, `SpellDescriptionVariableID` u32, `SpellDifficultyID` u32.

> Treat this as a guide to the **groups and ordering**; for production, generate your reader from the WoWDBDefs `Spell.dbd` 3.3.5 layout (234 fields) rather than transcribing by hand.

#### SpellIcon
Source: [WoWDBDefs SpellIcon](https://github.com/wowdev/WoWDBDefs/blob/master/definitions/SpellIcon.dbd) (range `3.0.1.8303-3.3.5.12340`).

| # | Field | Type | Notes |
|---|---|---|---|
| 1 | ID | u32 | |
| 2 | TextureFilename | str | e.g. `Interface\Icons\Spell_Holy_FlashHeal` (no extension) |

#### SkillLineAbility
Links spells to skill lines (spellbook/profession membership). Source: [WoWDBDefs SkillLineAbility](https://github.com/wowdev/WoWDBDefs/blob/master/definitions/SkillLineAbility.dbd) (range incl. 3.3.5.12340).

| # | Field | Type | Notes |
|---|---|---|---|
| 1 | ID | u32 | |
| 2 | SkillLine | u32 | FK → SkillLine.ID |
| 3 | Spell | u32 | FK → Spell.ID |
| 4 | RaceMask | u32 | |
| 5 | ClassMask | u32 | |
| 6 | ExcludeRace | u32 | |
| 7 | ExcludeClass | u32 | |
| 8 | MinSkillLineRank | u32 | |
| 9 | SupercededBySpell | u32 | Next-rank spell |
| 10 | AcquireMethod | u32 | 0=trained, 1=auto on level/learn, 2=auto |
| 11 | TrivialSkillLineRankHigh | u32 | |
| 12 | TrivialSkillLineRankLow | u32 | |
| 13–14 | CharacterPoints[2] | u32 ×2 | |

#### SkillLine
Source: [WoWDBDefs SkillLine](https://github.com/wowdev/WoWDBDefs/blob/master/definitions/SkillLine.dbd) (range incl. 3.3.5.12340).

| # | Field | Type | Notes |
|---|---|---|---|
| 1 | ID | u32 | |
| 2 | CategoryID | u32 | FK → SkillLineCategory |
| 3 | SkillCostsID | u32 | |
| 4 | DisplayName_lang | loc | |
| 5 | Description_lang | loc | |
| 6 | SpellIconID | u32 | FK → SpellIcon |
| 7 | AlternateVerb_lang | loc | |
| 8 | CanLink | u32 | |

#### ChrRaces
Source: [WoWDBDefs ChrRaces](https://github.com/wowdev/WoWDBDefs/blob/master/definitions/ChrRaces.dbd) (range incl. 3.3.5.12340).

| # | Field | Type | Notes |
|---|---|---|---|
| 1 | ID | u32 | Race id (1=Human, 2=Orc, …) |
| 2 | Flags | u32 | |
| 3 | FactionID | u32 | FK → Faction |
| 4 | ExplorationSoundID | u32 | |
| 5 | MaleDisplayID | u32 | FK → CreatureDisplayInfo |
| 6 | FemaleDisplayID | u32 | FK → CreatureDisplayInfo |
| 7 | ClientPrefix | str | e.g. `Hu`, `Or` |
| 8 | BaseLanguage | u32 | |
| 9 | CreatureType | u32 | |
| 10 | ResSicknessSpellID | u32 | |
| 11 | SplashSoundID | u32 | |
| 12 | ClientFileString | str | Model dir token, e.g. `Human` |
| 13 | CinematicSequenceID | u32 | |
| 14 | Alliance | u32 | 0=Alliance,1=Horde,... |
| 15 | Name_lang | loc | |
| 16 | Name_female_lang | loc | |
| 17 | Name_male_lang | loc | |
| 18–19 | FacialHairCustomization[2] | str ×2 | |
| 20 | HairCustomization | str | |
| 21 | Required_expansion | u32 | |

#### CharSections
Character customization texture sections (skin, face, hair, underwear, etc.). Source: [WoWDBDefs CharSections](https://github.com/wowdev/WoWDBDefs/blob/master/definitions/CharSections.dbd) (range incl. 3.3.5.12340), [wowdev.wiki/DB/CharSections](https://wowdev.wiki/DB/CharSections).

| # | Field | Type | Notes |
|---|---|---|---|
| 1 | ID | u32 | |
| 2 | RaceID | u32 | FK → ChrRaces |
| 3 | SexID | u32 | 0=male,1=female |
| 4 | BaseSection | u32 | Section type (0=base skin,1=face,2=facial hair,3=hair,4=underwear) |
| 5–7 | TextureName[3] | str ×3 | Up to 3 layered textures |
| 8 | Flags | u32 | |
| 9 | VariationIndex | u32 | Which skin/face/hair variation |
| 10 | ColorIndex | u32 | Which color |

#### Talent
Source: [WoWDBDefs Talent](https://github.com/wowdev/WoWDBDefs/blob/master/definitions/Talent.dbd) (range incl. 3.3.5.12340).

| # | Field | Type | Notes |
|---|---|---|---|
| 1 | ID | u32 | |
| 2 | TabID | u32 | FK → TalentTab |
| 3 | TierID | u32 | Row in the tree |
| 4 | ColumnIndex | u32 | Column |
| 5–13 | SpellRank[9] | u32 ×9 | Spell.ID for ranks 1..9 (0 if unused) |
| 14–16 | PrereqTalent[3] | u32 ×3 | Required talent(s) |
| 17–19 | PrereqRank[3] | u32 ×3 | Required rank(s) |
| 20 | Flags | u32 | |
| 21 | RequiredSpellID | u32 | |
| 22–23 | CategoryMask[2] | u32 ×2 | |

#### Achievement
Source: [WoWDBDefs Achievement](https://github.com/wowdev/WoWDBDefs/blob/master/definitions/Achievement.dbd) (range incl. 3.3.5.12340).

| # | Field | Type | Notes |
|---|---|---|---|
| 1 | ID | u32 | |
| 2 | Faction | i32 | -1 any, 0 Horde, 1 Alliance |
| 3 | Instance_ID | i32 | Map id or -1 |
| 4 | Supercedes | u32 | Previous tier achievement |
| 5 | Title_lang | loc | |
| 6 | Description_lang | loc | |
| 7 | Category | u32 | FK → Achievement_Category |
| 8 | Points | u32 | |
| 9 | Ui_order | u32 | |
| 10 | Flags | u32 | |
| 11 | IconID | u32 | FK → SpellIcon |
| 12 | Reward_lang | loc | |
| 13 | Minimum_criteria | u32 | |
| 14 | Shares_criteria | u32 | |

#### CharTitles
Source: [WoWDBDefs CharTitles](https://github.com/wowdev/WoWDBDefs/blob/master/definitions/CharTitles.dbd) (range incl. 3.3.5.12340).

| # | Field | Type | Notes |
|---|---|---|---|
| 1 | ID | u32 | |
| 2 | Condition_ID | u32 | (usually 0) |
| 3 | Name_lang | loc | Prefix form, may contain `%s` |
| 4 | Name1_lang | loc | Suffix form |
| 5 | Mask_ID | u32 | Bit index in the player's known-titles mask |

#### Faction
Source: [WoWDBDefs Faction](https://github.com/wowdev/WoWDBDefs/blob/master/definitions/Faction.dbd) (range incl. 3.3.5.12340).

| # | Field | Type | Notes |
|---|---|---|---|
| 1 | ID | u32 | |
| 2 | ReputationIndex | i32 | Slot in player's rep UI; -1 = not shown |
| 3–6 | ReputationRaceMask[4] | u32 ×4 | |
| 7–10 | ReputationClassMask[4] | u32 ×4 | |
| 11–14 | ReputationBase[4] | i32 ×4 | Starting rep per race/class group |
| 15–18 | ReputationFlags[4] | u32 ×4 | |
| 19 | ParentFactionID | u32 | FK → Faction (parent group) |
| 20–21 | ParentFactionMod[2] | f32 ×2 | |
| 22–23 | ParentFactionCap[2] | u32 ×2 | |
| 24 | Name_lang | loc | |
| 25 | Description_lang | loc | |

#### SoundEntries
Source: [WoWDBDefs SoundEntries](https://github.com/wowdev/WoWDBDefs/blob/master/definitions/SoundEntries.dbd) (range incl. 3.3.5.12340).

| # | Field | Type | Notes |
|---|---|---|---|
| 1 | ID | u32 | |
| 2 | SoundType | u32 | Category (0=unused,1=spell,2=ui,…) |
| 3 | Name | str | Internal name |
| 4–13 | File[10] | str ×10 | Up to 10 sound files (one chosen at random) |
| 14–23 | Freq[10] | u32 ×10 | Per-file playback weight |
| 24 | DirectoryBase | str | Path prefix, e.g. `Sound\Creature\Murloc\` |
| 25 | VolumeFloat | f32 | |
| 26 | Flags | u32 | |
| 27 | MinDistance | f32 | |
| 28 | DistanceCutoff | f32 | |
| 29 | EAXDef | u32 | |
| 30 | SoundEntriesAdvancedID | u32 | |

#### Map
Source: [WoWDBDefs Map](https://github.com/wowdev/WoWDBDefs/blob/master/definitions/Map.dbd) (range incl. 3.3.5.12340).

| # | Field | Type | Notes |
|---|---|---|---|
| 1 | ID | u32 | Map id (0=Azeroth, 1=Kalimdor, 571=Northrend, …) |
| 2 | Directory | str | World folder name (→ `World\Maps\<Directory>\<Directory>_XX_YY.adt`) |
| 3 | InstanceType | u32 | 0=normal,1=party,2=raid,3=PvP,4=arena |
| 4 | Flags | u32 | |
| 5 | PVP | u32 | |
| 6 | MapName_lang | loc | |
| 7 | AreaTableID | u32 | FK → AreaTable (default area) |
| 8 | MapDescription0_lang | loc | Horde |
| 9 | MapDescription1_lang | loc | Alliance |
| 10 | LoadingScreenID | u32 | FK → LoadingScreens |
| 11 | MinimapIconScale | f32 | |
| 12 | CorpseMapID | i32 | Where ghost runs back from |
| 13–14 | Corpse[2] | f32 ×2 | Corpse X,Y on that map |
| 15 | TimeOfDayOverride | i32 | |
| 16 | ExpansionID | u32 | 0=Vanilla,1=TBC,2=WotLK |
| 17 | RaidOffset | u32 | |
| 18 | MaxPlayers | u32 | |

#### AreaTable
Source: [WoWDBDefs AreaTable](https://github.com/wowdev/WoWDBDefs/blob/master/definitions/AreaTable.dbd) (range `3.0.1.8622-3.3.5.12340`).

| # | Field | Type | Notes |
|---|---|---|---|
| 1 | ID | u32 | Area/zone id |
| 2 | ContinentID | u32 | FK → Map |
| 3 | ParentAreaID | u32 | FK → AreaTable (0 if top-level zone) |
| 4 | AreaBit | u32 | Bit index in exploration mask |
| 5 | Flags | u32 | |
| 6 | SoundProviderPref | u32 | |
| 7 | SoundProviderPrefUnderwater | u32 | |
| 8 | AmbienceID | u32 | FK → SoundAmbience |
| 9 | ZoneMusic | u32 | FK → ZoneMusic |
| 10 | IntroSound | u32 | FK → ZoneIntroMusicTable |
| 11 | ExplorationLevel | i32 | XP level for discovery |
| 12 | AreaName_lang | loc | |
| 13 | FactionGroupMask | u32 | |
| 14–17 | LiquidTypeID[4] | u32 ×4 | FK → LiquidType (water/lava/etc. per slot) |
| 18 | MinElevation | f32 | |
| 19 | Ambient_multiplier | f32 | |
| 20 | LightID | u32 | FK → Light.dbc |

#### Light
Outdoor lighting/sky parameters anchored at a world position. Source: [WoWDBDefs Light](https://github.com/wowdev/WoWDBDefs/blob/master/definitions/Light.dbd), [wowdev.wiki/DB/Light](https://wowdev.wiki/DB/Light).

| # | Field | Type | Notes |
|---|---|---|---|
| 1 | ID | u32 | |
| 2 | ContinentID | u32 | FK → Map |
| 3–5 | GameCoords[3] | f32 ×3 | World X,Y,Z anchor (a global/default light if all zero) |
| 6 | GameFalloffStart | f32 | Inner radius |
| 7 | GameFalloffEnd | f32 | Outer radius (blend region) |
| 8–15 | LightParamsID[8] | u32 ×8 | FK → LightParams.dbc, one per weather/state slot (clear, clear-water, storm, storm-water, death, + reserved) |

> **[UNCERTAIN — Light coordinate encoding]:** WoWDBDefs normalizes the WotLK layout as `GameCoords[3]` floats + two float falloffs. Some older WotLK reverse-engineering notes describe the position as a single packed/integer coordinate and integer falloffs. The float[3] + float,float layout above matches the canonical WoWDBDefs 3.3.5 definition and the record width modern emulators use; verify against your actual `Light.dbc` field count if you hit a mismatch. The detailed color/sky data is in **LightParams.dbc**, **LightIntBand.dbc**, **LightFloatBand.dbc**, **LightSkybox.dbc** (these supersede the old `.lit` files).

---

## 4. M2 Models (.m2 + .skin)

**Purpose.** M2 (a.k.a. MDX in DBC strings) is the format for all animated/instanced models: creatures, characters, items, doodads, spell effects, small props. Source: [wowdev.wiki/M2](https://wowdev.wiki/M2), [wowdev.wiki/M2/.skin](https://wowdev.wiki/M2/.skin), 010 templates ([skarndev M2Template1.bt, SKINTemplate.bt](https://github.com/skarndev/WoW-010-editor-scripts-templates.)).

**Where it lives.** In MPQs under `Creature\`, `Item\`, `Character\`, `World\` etc. CreatureModelData.ModelName / ItemDisplayInfo.ModelName reference these (often with a `.mdx` extension the client rewrites to `.m2`).

**Version.** WotLK M2 = **MD20, version 264** (`0x108`). It is a **flat (non-chunked) header**: magic `MD20`, then a fixed header of n/ofs pairs whose offsets are **relative to file start**. The geometry's render data (submeshes, triangles, texture units) lives in **separate `.skin` files** (added in WotLK) — `<model>00.skin` … `<model>03.skin` for LOD levels. There is also a separate `.anim` per low-priority animation and `.phys`/`.bone` in later versions (not WotLK).

### 4.1 MD20 header (version 264)

`M2Array` = `{ uint32 count; uint32 offset; }`. Offsets relative to file start. Field order (from [skarndev M2Template1.bt](https://github.com/skarndev/WoW-010-editor-scripts-templates.) / [wowdev.wiki/M2](https://wowdev.wiki/M2)):

| Offset | Size | Type | Field | Notes |
|---|---|---|---|---|
| 0x00 | 4 | char[4] | magic | `'MD20'` |
| 0x04 | 4 | uint32 | version | **264** (0x108) for 3.3.5a |
| 0x08 | 8 | M2Array | name | Model name (count = length incl. NUL, offset → ASCII string) |
| 0x10 | 4 | uint32 | global_flags | Bit 0x8 = has blend-mode overrides, etc. |
| 0x14 | 8 | M2Array | global_sequences | uint32 timestamps |
| 0x1C | 8 | M2Array | animations | M2Sequence records |
| 0x24 | 8 | M2Array | animation_lookup | int16 |
| 0x2C | 8 | M2Array | bones | M2CompBone records |
| 0x34 | 8 | M2Array | key_bone_lookup | int16 (named bone → bone index) |
| 0x3C | 8 | M2Array | vertices | **M2Vertex records (see 4.2)** |
| 0x44 | 4 | uint32 | num_skin_profiles | **Number of .skin files** (LOD count); the skins themselves are external |
| 0x48 | 8 | M2Array | colors | M2Color (animated RGBA tracks) |
| 0x50 | 8 | M2Array | textures | **M2Texture records (see 4.3)** |
| 0x58 | 8 | M2Array | texture_weights | Transparency tracks |
| 0x60 | 8 | M2Array | texture_transforms | UV animation tracks |
| 0x68 | 8 | M2Array | replacable_texture_lookup | int16 (which textures are runtime-replaceable, e.g. skins) |
| 0x70 | 8 | M2Array | materials (render flags) | M2Material: `{ uint16 flags; uint16 blending_mode; }` |
| 0x78 | 8 | M2Array | bone_lookup_table | int16 |
| 0x80 | 8 | M2Array | texture_lookup_table | int16 |
| 0x88 | 8 | M2Array | tex_unit_lookup_table | int16 (a.k.a. texture units; legacy) |
| 0x90 | 8 | M2Array | transparency_lookup_table | int16 |
| 0x98 | 8 | M2Array | texture_transforms_lookup_table | int16 |
| 0xA0 | 28 | float[7] / boxes | bounding_box + bounding_sphere_radius | `Vector3 min, Vector3 max, float radius` |
| 0xBC | 28 | float[7] | collision_box + collision_sphere_radius | same shape |
| 0xD8 | 8 | M2Array | collision_triangles | uint16 indices |
| 0xE0 | 8 | M2Array | collision_vertices | Vector3 |
| 0xE8 | 8 | M2Array | collision_normals | Vector3 |
| 0xF0 | 8 | M2Array | attachments | M2Attachment |
| 0xF8 | 8 | M2Array | attachment_lookup_table | int16 |
| 0x100 | 8 | M2Array | events | M2Event |
| 0x108 | 8 | M2Array | lights | M2Light |
| 0x110 | 8 | M2Array | cameras | M2Camera |
| 0x118 | 8 | M2Array | camera_lookup_table | int16 |
| 0x120 | 8 | M2Array | ribbon_emitters | M2Ribbon |
| 0x128 | 8 | M2Array | particle_emitters | M2Particle |

> Note: the `bounding_box`/`bounding_sphere` then `collision_box`/`collision_sphere` block is the `float[14]`-ish region some sources label "TheFloats". Exact offsets above follow the standard MD20 v264 layout; if you autogenerate, trust the field *order*, since absolute offsets are derived by walking the struct.

### 4.2 M2Vertex (48 bytes) — confirmed

Source: [skarndev M2Template1.bt](https://github.com/skarndev/WoW-010-editor-scripts-templates.), [getMaNGOS M2/MDX](https://www.getmangos.eu/wiki/referenceinfo/clientfiles/m2-mdx-files-r20036/), [wowdev.wiki/M2](https://wowdev.wiki/M2).

| Offset | Size | Type | Field | Notes |
|---|---|---|---|---|
| 0x00 | 12 | float[3] | position | XYZ (WoW coords: +X north, +Y west, +Z up) |
| 0x0C | 4 | uint8[4] | bone_weights | Skinning weights (sum 255) |
| 0x10 | 4 | uint8[4] | bone_indices | Indices into bone_lookup_table |
| 0x14 | 12 | float[3] | normal | |
| 0x20 | 8 | float[2] | tex_coords | UV set 0 |
| 0x28 | 8 | float[2] | tex_coords2 / unused | Second UV (often 0,0) |

### 4.3 M2Texture (16 bytes)

| Offset | Size | Type | Field | Notes |
|---|---|---|---|---|
| 0x00 | 4 | uint32 | type | 0 = hardcoded filename (use `filename`); 1 = skin (creature skin, from CreatureDisplayInfo); 2 = object skin; 11–13 = monster/character variants, etc. |
| 0x04 | 4 | uint32 | flags | 0x1 = wrap X, 0x2 = wrap Y |
| 0x08 | 8 | M2Array | filename | char[] BLP path (only meaningful when type==0) |

When `type != 0`, the texture is supplied at runtime (e.g. CreatureDisplayInfo.TextureVariation, ItemDisplayInfo textures, character CharSections), not from the M2.

### 4.4 `.skin` file (LOD/render data)

Each `.skin` carries the renderable geometry for one LOD. Offsets in the `.skin` are **relative to the .skin file start**. Source: [skarndev SKINTemplate.bt](https://github.com/skarndev/WoW-010-editor-scripts-templates.), [wowdev.wiki/M2/.skin](https://wowdev.wiki/M2/.skin).

**.skin header (44 bytes):**

| Offset | Size | Type | Field | Notes |
|---|---|---|---|---|
| 0x00 | 8 | M2Array | vertices (indices) | uint16 — lookup into the M2's global vertex list |
| 0x08 | 8 | M2Array | indices (triangles) | uint16 — index into the *local* `vertices` array above; 3 per triangle |
| 0x10 | 8 | M2Array | bones (properties) | 4 × uint8 per local vertex — bone influence indices |
| 0x18 | 8 | M2Array | submeshes | **M2SkinSection (see below)** |
| 0x20 | 8 | M2Array | texture_units (batches) | **M2Batch (see below)** |
| 0x28 | 4 | uint32 | bone_count_max / LOD | Max bones per draw call (set ~256 in WotLK) |

> **WotLK note on the magic:** Some sources show a 4-byte `'SKIN'` magic at offset 0 followed by the arrays; others (and many WotLK files) begin directly with the array table as above. The 010 template treats the file as header-then-arrays. When parsing, check the first 4 bytes for `SKIN`; if present, skip it before the array table.

**Resolving a triangle to world vertices:** `globalVertexIndex = skin.vertices[ skin.indices[t] ]` → index into `m2.vertices`.

**M2SkinSection / submesh (48 bytes, 0x30):** Source: [skarndev SKINTemplate.bt](https://github.com/skarndev/WoW-010-editor-scripts-templates.).

| Offset | Size | Type | Field | Notes |
|---|---|---|---|---|
| 0x00 | 4 | uint32 | skinSectionId (ID) | **Geoset/mesh-part ID** (e.g. hair=0, gloves=401+, boots=501+) — drives DBC geoset enable/disable |
| 0x04 | 2 | uint16 | level / startVertex hi | (combine with startVertex for >64k) |
| 0x06 | 2 | uint16 | vertexStart (StartVertex) | First index into the .skin `vertices` array |
| 0x08 | 2 | uint16 | vertexCount (nVertices) | |
| 0x0A | 2 | uint16 | triangleStart (StartTriangle) | First index into the .skin `indices` array |
| 0x0C | 2 | uint16 | triangleCount (nTriangles) | (already in index units? — count of indices, /3 = tris; verify per file) |
| 0x0E | 2 | uint16 | boneCount (nBones) | |
| 0x10 | 2 | uint16 | boneComboIndex (StartBones) | Into bone_lookup_table |
| 0x12 | 2 | uint16 | boneInfluences (Unknown) | Max bones per vertex in this section |
| 0x14 | 2 | uint16 | centerBoneIndex (RootBone) | |
| 0x16 | 2 | (pad) | — | alignment |
| 0x18 | 12 | float[3] | centerPosition (Position) | |
| 0x24 | 12 | float[3] | sortCenterPosition (Floats[0..2]) | |
| 0x30? | 4 | float | sortRadius (Floats[3]) | (the four "Floats" = sort center XYZ + radius) |

> The submesh struct in the 010 template is `ID + 8×uint16 + Position[3] + Floats[4]` = 4 + 16 + 12 + 16 = 48 bytes. Field naming above maps the wowdev names onto that layout; if `triangleCount` looks like index-count vs triangle-count, divide by 3 to draw.

**M2Batch / texture unit (24 bytes):** Source: [skarndev SKINTemplate.bt](https://github.com/skarndev/WoW-010-editor-scripts-templates.), [wowdev.wiki/M2/.skin](https://wowdev.wiki/M2/.skin).

| Offset | Size | Type | Field | Notes |
|---|---|---|---|---|
| 0x00 | 1 | uint8 | flags | 0=animated, 0x10=static, etc. |
| 0x01 | 1 | uint8 | priorityPlane (flags2) | |
| 0x02 | 2 | uint16 | shaderId (order) | **On disk usually 0 in WotLK**; runtime shader is computed (see [M2/.skin/WotLK shader selection](https://wowdev.wiki/M2/.skin/WotLK_shader_selection)) |
| 0x04 | 2 | uint16 | skinSectionIndex (submesh) | Which submesh this batch draws |
| 0x06 | 2 | uint16 | geosetIndex (submesh2) | Usually same as submesh |
| 0x08 | 2 | int16 | colorIndex | Into M2 `colors`; -1 = none |
| 0x0A | 2 | uint16 | materialIndex (renderFlags) | Into M2 `materials` (flags+blend) |
| 0x0C | 2 | uint16 | materialLayer (texunit) | |
| 0x0E | 2 | uint16 | textureCount (d4) | # textures this unit uses (usually 1) |
| 0x10 | 2 | uint16 | textureComboIndex (textureid) | Into `texture_lookup_table` |
| 0x12 | 2 | uint16 | textureCoordComboIndex (texunit2) | Into `tex_unit_lookup_table` |
| 0x14 | 2 | uint16 | textureWeightComboIndex (transid) | Into `transparency_lookup_table` |
| 0x16 | 2 | uint16 | textureTransformComboIndex (texanimid) | Into `texture_transforms_lookup_table` |

### 4.5 Parsing/rendering a static mesh (minimum path)

1. Read MD20 header → load `vertices` (M2Vertex array) and `textures`.
2. Open `<model>00.skin`. Read its `vertices` (local→global lookup), `indices` (triangles), `submeshes`, `texture_units`.
3. For each submesh, gather triangles `[triangleStart, triangleStart+triangleCount)`; for each index get global vertex via the lookup; use `position`, `normal`, `tex_coords`.
4. For each texture_unit, resolve material (blend/flags via `materialIndex`) and texture (via `textureComboIndex` → `texture_lookup_table` → `textures[i]`; if `type==0` load its BLP, else use the runtime/DBC texture).
5. For a static render, ignore bones/animations; just transform by the placement matrix (from ADT MDDF or WMO MODD or your scene).

### 4.6 Writing M2

Editing existing M2 (e.g. retexture, scale, geoset tweaks) is far safer than authoring from scratch. To rewrite: keep all internal offsets self-consistent — every M2Array.offset must point to the correct file position after you move/resize any block. Recompute offsets after serializing each data block in order, then patch the header. Keep `version=264` and the `.skin` files in sync (vertex counts must match). Community pipelines often go MDX→M2 (e.g. MDXtoM2) or edit via tools like WoW Model Viewer / WMVx, Blender's WoW addons, or M2Mod.

---

## 5. WMO World Map Objects

**Purpose.** WMO = large static structures (buildings, caves, cities, instances' architecture, bridges). Split into a **root** file (`<name>.wmo`) describing materials, groups, lights, doodad sets, portals, and one **group** file per group (`<name>_000.wmo`, `<name>_001.wmo`, …) holding actual geometry. Source: [wowdev.wiki/WMO](https://wowdev.wiki/WMO), 010 templates ([skarndev WMO_group.bt, WoWWMO.bt](https://github.com/skarndev/WoW-010-editor-scripts-templates.)).

All WMO files are **chunked**: a sequence of `{ char[4] magic_reversed; uint32 size; byte data[size]; }`.

### 5.1 Root file chunks

**MVER** — `uint32 version` (17 for WotLK).

**MOHD — header (64 bytes):** Source: [skarndev WoWWMO.bt](https://github.com/skarndev/WoW-010-editor-scripts-templates.), [wowdev.wiki/WMO](https://wowdev.wiki/WMO).

| Offset | Size | Type | Field | Notes |
|---|---|---|---|---|
| 0x00 | 4 | uint32 | nTextures | # materials (MOMT entries) |
| 0x04 | 4 | uint32 | nGroups | # groups (MOGI entries / group files) |
| 0x08 | 4 | uint32 | nPortals | |
| 0x0C | 4 | uint32 | nLights | MOLT entries |
| 0x10 | 4 | uint32 | nModels | # M2 names imported (MODN) |
| 0x14 | 4 | uint32 | nDoodads | # doodad instances (MODD) |
| 0x18 | 4 | uint32 | nSets | # doodad sets (MODS) |
| 0x1C | 4 | uint32 (BGRA) | ambColor | Ambient color |
| 0x20 | 4 | uint32 | WMO_ID | FK → WMOAreaTable.WMOID |
| 0x24 | 12 | float[3] | bbox_min | Bounding box min |
| 0x30 | 12 | float[3] | bbox_max | Bounding box max |
| 0x3C | 4 | uint32 | flags / padding | |

**MOTX** — texture name blob (NUL-terminated BLP paths; MOMT offsets index into this).

**MOMT — materials** (one per nTextures, 64 bytes each): Source: [skarndev WoWWMO.bt](https://github.com/skarndev/WoW-010-editor-scripts-templates.).

| Offset | Size | Type | Field | Notes |
|---|---|---|---|---|
| 0x00 | 4 | uint32 | flags | UNLIT, UNFOGGED, TWOSIDED, etc. |
| 0x04 | 4 | uint32 | shader | Shader index |
| 0x08 | 4 | uint32 | blendMode | EGxBlend (opaque/alpha/add…) |
| 0x0C | 4 | uint32 | texture1 | **Offset into MOTX** for diffuse texture |
| 0x10 | 4 | uint32 (BGRA) | color1 (sidnColor) | |
| 0x14 | 4 | uint32 | flags1 | |
| 0x18 | 4 | uint32 | texture2 | Offset into MOTX (env/second) |
| 0x1C | 4 | uint32 (BGRA) | color2 (frameColor) | |
| 0x20 | 4 | uint32 | flags2 / groundType | |
| 0x24 | 12 | float[3] | unk (runtime) | (texture3/color3/diffColor region; mostly runtime) |
| 0x30 | 8 | uint32[2] | runtimeData | Texture pointers at runtime; 0 on disk |
| 0x38 | 8 | uint32[2] | nulls | Padding |

**MOGN** — group name blob (NUL-terminated; MOGI/MOGP nameOffset index into this).

**MOGI — group info** (one per group, 32 bytes): Source: [skarndev WoWWMO.bt](https://github.com/skarndev/WoW-010-editor-scripts-templates.).

| Offset | Size | Type | Field | Notes |
|---|---|---|---|---|
| 0x00 | 4 | uint32 | flags | Mirrors group flags (INTERIOR/EXTERIOR etc.) |
| 0x04 | 12 | float[3] | bbox_min | |
| 0x10 | 12 | float[3] | bbox_max | |
| 0x1C | 4 | int32 | nameOffset | Into MOGN (-1 = none) |

**Other root chunks:** **MOPV/MOPT/MOPR** (portals), **MOLT** (lights), **MODS** (doodad sets: 32 bytes — name[20], firstInstance u32, count u32, pad), **MODN** (doodad M2 filename blob), **MODD** (doodad instances: nameOffset(24-bit)+flags(8-bit), position float[3], rotation quaternion float[4], scale float, color BGRA — 40 bytes), **MFOG** (fog), **MCVP** (convex volume planes, optional).

### 5.2 Group file chunks (`<name>_NNN.wmo`)

**MVER** then a single **MOGP** chunk whose `size` spans the whole group; **the geometry subchunks (MOPY, MOVI, MOVT, MONR, MOTV, MOBA, …) are nested inside MOGP's data**.

**MOGP — group header** (then nested chunks). Source: [skarndev WMO_group.bt](https://github.com/skarndev/WoW-010-editor-scripts-templates.):

| Offset | Size | Type | Field | Notes |
|---|---|---|---|---|
| 0x00 | 4 | uint32 | nameOffset | Into MOGN |
| 0x04 | 4 | uint32 | descNameOffset | Into MOGN (descriptive) |
| 0x08 | 4 | uint32 | flags | See below |
| 0x0C | 12 | float[3] | bbox_min | |
| 0x18 | 12 | float[3] | bbox_max | |
| 0x24 | 2 | uint16 | moprIndex | Portal ref start |
| 0x26 | 2 | uint16 | numMOPRs | Portal ref count |
| 0x28 | 2 | uint16 | numBatchesA (trans) | Transition batches |
| 0x2A | 2 | uint16 | numBatchesB (int) | Interior batches |
| 0x2C | 4 | uint32 | numBatchesC (ext) | Exterior batches |
| 0x30 | 4 | uint8[4] | fogIndices | Into MFOG |
| 0x34 | 4 | uint32 | liquidType | FK → LiquidType |
| 0x38 | 4 | uint32 | wmoGroupID | FK → WMOAreaTable.WMOGroupID |
| 0x3C | 8 | uint32[2] | unk1, unk2 | flags2 + reserved |

**MOGP flags:** 0x1 hasBSP/MOBN, 0x4 hasVertexColors (MOCV), 0x8 EXTERIOR/outdoor, 0x40 noLocalLighting, 0x80 unreachable, 0x200 hasLights (MOLR), 0x800 hasDoodads (MODR), 0x1000 hasLiquid (MLIQ), 0x2000 INTERIOR/indoor.

Nested geometry subchunks (all are parallel arrays indexed together; counts derive from `size`):

| Chunk | Stride | Layout | Notes |
|---|---|---|---|
| **MOPY** | 2 | `{ uint8 flags; uint8 materialId; }` | One per triangle. flags 0x8=COLLISION-only/no-render, 0x20=render; materialId → MOMT (0xFF = collision-only) |
| **MOVI** | 6 | `uint16[3]` | Triangle vertex indices (into MOVT) |
| **MOVT** | 12 | `float[3]` | Vertex positions |
| **MONR** | 12 | `float[3]` | Vertex normals (parallel to MOVT) |
| **MOTV** | 8 | `float[2]` | UVs (parallel to MOVT) |
| **MOBA** | 24 | render batch (below) | Draw calls |
| MOCV | 4 | BGRA | Vertex colors (if flag 0x4) |
| MLIQ | — | liquid header + verts | If flag 0x1000 |
| MOBN/MOBR | — | BSP nodes/refs | Collision tree (if flag 0x1) |

**MOBA — render batch (24 bytes):** Source: [skarndev WMO_group.bt](https://github.com/skarndev/WoW-010-editor-scripts-templates.).

| Offset | Size | Type | Field | Notes |
|---|---|---|---|---|
| 0x00 | 12 | uint16[6] | box (bounding) | Int AABB for culling |
| 0x0C | 4 | uint32 | firstFace | First index in MOVI (in index units) |
| 0x10 | 2 | uint16 | nFaces | Number of indices (÷3 = triangles) |
| 0x12 | 2 | uint16 | firstVertex | Min MOVT index used |
| 0x14 | 2 | uint16 | lastVertex | Max MOVT index used |
| 0x16 | 1 | uint8 | unused (flag) | |
| 0x17 | 1 | uint8 | materialId | → MOMT |

### 5.3 Rendering a WMO (minimum path)

1. Parse root: MOMT (with MOTX names) → materials/textures; MOGI → per-group bounds & names; MODS/MODN/MODD → doodad placements (each spawns an M2).
2. For each group file: read MOGP header, then walk nested chunks to get MOVT/MONR/MOTV and MOVI/MOPY.
3. For each MOBA: draw `nFaces` indices starting at `firstFace` with material `materialId` (skip MOPY entries marked collision-only / materialId 0xFF if you want render-only).
4. Place groups in WMO-local space; the whole WMO is positioned by ADT MODF / WDT MODF.

---

## 6. ADT Terrain Tiles

**Purpose.** ADT files hold one **terrain tile** (533.333 × 533.333 yds) of a continent: heightmap, normals, texture layers + alpha blends, shadows, low-detail liquid, and placement of doodads (M2) and WMOs. A continent is a 64×64 grid of tiles: `World\Maps\<Dir>\<Dir>_<XX>_<YY>.adt`. **WotLK is monolithic** — one `.adt` per tile (the `_tex0`/`_obj0`/`_lod` split is Cataclysm+). Source: [wowdev.wiki/ADT/v18](https://wowdev.wiki/ADT/v18), 010 template ([skarndev WoWADT.bt](https://github.com/skarndev/WoW-010-editor-scripts-templates.)).

Chunked. Each tile contains a 16×16 grid of **MCNK** chunks (256 total), one per "cell" (33.33 yds).

### 6.1 Top-level chunks (in order)

- **MVER** — `uint32 version` = 18.
- **MHDR** — header of offsets (relative to **end of MHDR data**, i.e. file-pos of MHDR data + value):

| Field | Type | Notes |
|---|---|---|
| flags | uint32 | 0x1 = has MFBO; 0x2 = northrend (bigAlpha hint) |
| ofsMCIN | uint32 | → MCIN |
| ofsMTEX | uint32 | → MTEX |
| ofsMMDX | uint32 | → MMDX (M2 filename list) |
| ofsMMID | uint32 | → MMID (offsets into MMDX) |
| ofsMWMO | uint32 | → MWMO (WMO filename list) |
| ofsMWID | uint32 | → MWID (offsets into MWMO) |
| ofsMDDF | uint32 | → MDDF (doodad placements) |
| ofsMODF | uint32 | → MODF (WMO placements) |
| ofsMFBO | uint32 | → MFBO (flight box; if flag 0x1) |
| ofsMH2O | uint32 | → MH2O (liquid; WotLK) |
| ofsMTXF | uint32 | → MTXF (texture flags) |
| (pad) | uint32[4] | |

- **MCIN** — 256 entries (one per MCNK), 16 bytes each: `{ uint32 offset; uint32 size; uint32 flags; uint32 asyncId; }` — `offset`/`size` locate each MCNK in the file.
- **MTEX** — NUL-terminated list of texture (BLP) paths used by layers.
- **MMDX** — NUL-terminated M2 filename list; **MMID** — `uint32[]` offsets into MMDX.
- **MWMO** — NUL-terminated WMO filename list; **MWID** — `uint32[]` offsets into MWMO.

**MDDF — doodad (M2) placements** (36 bytes each): Source: [skarndev WoWADT.bt](https://github.com/skarndev/WoW-010-editor-scripts-templates.), [wowdev.wiki/ADT/v18](https://wowdev.wiki/ADT/v18).

| Offset | Size | Type | Field | Notes |
|---|---|---|---|---|
| 0x00 | 4 | uint32 | nameId | Index into MMID → MMDX (the .m2) |
| 0x04 | 4 | uint32 | uniqueId | Unique instance id |
| 0x08 | 12 | float[3] | position | World position |
| 0x14 | 12 | float[3] | rotation | Degrees (X,Y,Z) |
| 0x20 | 2 | uint16 | scale | /1024 → float scale (1024 = 1.0) |
| 0x22 | 2 | uint16 | flags | |

**MODF — WMO placements** (64 bytes each): Source: [skarndev WoWADT.bt](https://github.com/skarndev/WoW-010-editor-scripts-templates.), [wowdev.wiki/ADT/v18](https://wowdev.wiki/ADT/v18).

| Offset | Size | Type | Field | Notes |
|---|---|---|---|---|
| 0x00 | 4 | uint32 | nameId | Index into MWID → MWMO |
| 0x04 | 4 | uint32 | uniqueId | |
| 0x08 | 12 | float[3] | position | |
| 0x14 | 12 | float[3] | rotation | Degrees |
| 0x20 | 12 | float[3] | extent_lower | AABB min |
| 0x2C | 12 | float[3] | extent_upper | AABB max |
| 0x38 | 2 | uint16 | flags | |
| 0x3A | 2 | uint16 | doodadSet | Which MODS set |
| 0x3C | 2 | uint16 | nameSet | |
| 0x3E | 2 | uint16 | scale / pad | (0 = 1.0 in WotLK; scale used from Legion+) |

### 6.2 MCNK chunk (terrain cell)

Each MCNK begins with a **128-byte header**, then sub-chunks whose positions are given by header offsets (relative to the MCNK chunk's data start). Source: [wowdev.wiki/ADT/v18](https://wowdev.wiki/ADT/v18), [skarndev WoWADT.bt](https://github.com/skarndev/WoW-010-editor-scripts-templates.).

**MCNK header (128 bytes):**

| Offset | Size | Type | Field | Notes |
|---|---|---|---|---|
| 0x00 | 4 | uint32 | flags | 0x1 hasMCSH, 0x2 impass, 0x4 lq river, 0x8 lq ocean, 0x10 lq magma, 0x40 highResHoles |
| 0x04 | 4 | uint32 | indexX | Cell column (0–15) |
| 0x08 | 4 | uint32 | indexY | Cell row (0–15) |
| 0x0C | 4 | uint32 | nLayers | # MCLY texture layers (≤4) |
| 0x10 | 4 | uint32 | nDoodadRefs | # entries in MCRF for doodads |
| 0x14 | 4 | uint32 | ofsMCVT | → MCVT (heightmap) |
| 0x18 | 4 | uint32 | ofsMCNR | → MCNR (normals) |
| 0x1C | 4 | uint32 | ofsMCLY | → MCLY (layers) |
| 0x20 | 4 | uint32 | ofsMCRF | → MCRF (doodad+WMO refs) |
| 0x24 | 4 | uint32 | ofsMCAL | → MCAL (alpha maps) |
| 0x28 | 4 | uint32 | sizeMCAL | Size of MCAL data |
| 0x2C | 4 | uint32 | ofsMCSH | → MCSH (shadow map) |
| 0x30 | 4 | uint32 | sizeMCSH | |
| 0x34 | 4 | uint32 | areaId | FK → AreaTable |
| 0x38 | 4 | uint32 | nMapObjRefs | # WMO refs in MCRF |
| 0x3C | 4 | uint16/uint32 | holes | Low-res hole bitmap (which of 4×4 quads are holes) |
| 0x40 | 16 | uint16[8]/bytes | predTex / noEffectDoodad | Texture map & doodad disable bits |
| 0x50 | 4 | uint32 | ofsMCSE | → MCSE (sound emitters) |
| 0x54 | 4 | uint32 | nSndEmitters | |
| 0x58 | 4 | uint32 | ofsMCLQ | → MCLQ (legacy liquid; superseded by MH2O) |
| 0x5C | 4 | uint32 | sizeMCLQ | |
| 0x60 | 12 | float[3] | position | Cell world position (X,Y,Z) |
| 0x6C | 4 | uint32 | ofsMCCV | → MCCV (vertex colors; may be 0) |
| 0x70 | 4 | uint32 | ofsMCLV | (unused WotLK) |
| 0x74 | 4 | uint32 | unused | |

**MCVT — heightmap** (580 bytes): `float height[145]`. The 145 = a 9×9 grid (outer) interleaved with an 8×8 grid (inner), row-major: 9, then 8, then 9, … (17 rows). Heights are **relative to MCNK.position.z**. Source: [wowdev.wiki/ADT/v18#MCVT](https://wowdev.wiki/ADT/v18).

**MCNR — normals** (435 bytes used, often padded to 448): `int8 normal[145][3]`, each component -127..127 → normalize by /127; order (x,z,y) per wiki (axis convention — verify when lighting). Parallel to MCVT's 145 points.

**MCLY — texture layers** (16 bytes per layer, `nLayers` entries): Source: [wowdev.wiki/ADT/v18#MCLY](https://wowdev.wiki/ADT/v18), [skarndev WoWADT.bt](https://github.com/skarndev/WoW-010-editor-scripts-templates.).

| Offset | Size | Type | Field | Notes |
|---|---|---|---|---|
| 0x00 | 4 | uint32 | textureId | Index into MTEX |
| 0x04 | 4 | uint32 | flags | 0x100 use_alpha_map, 0x200 alpha_compressed, 0x40 animation, etc. |
| 0x08 | 4 | uint32 | offsetInMCAL | Byte offset into this MCNK's MCAL data for this layer's alpha map |
| 0x0C | 4 | uint32 | effectId | FK → GroundEffectTexture (detail doodads) |

Layer 0 is the base (no alpha); layers 1–3 blend over it via their alpha maps.

**MCAL — alpha maps.** One alpha map per layer that has `flag 0x100`. Two encodings: **uncompressed 4-bit** (2048 bytes = 64×64 nibbles, old) or **uncompressed 8-bit** (4096 bytes = 64×64, used when MHDR/MTXF "bigAlpha" set — common on Northrend) or **compressed** (RLE, when MCLY flag 0x200). Decode to a 64×64 (often upscaled to 64×64 or 63×63 effective) alpha mask per layer. **[UNCERTAIN — 4-bit vs 8-bit selection]:** the choice depends on MHDR flag 0x4 / MTXF / WDT MPHD flags; on Northrend tiles 8-bit (4096-byte) maps are typical, but always honor the per-layer 0x200 compression flag and the archive's bigAlpha flag rather than assuming.

**MCSH** — 64×64 1-bit shadow map (512 bytes) if MCNK flag 0x1.
**MCRF** — `uint32[nDoodadRefs + nMapObjRefs]`: first the indices into this tile's MDDF, then into MODF, for objects overlapping this cell.
**MCLQ / MH2O** — liquid. MCLQ is the legacy per-cell liquid; **WotLK primarily uses the tile-level MH2O chunk** (more flexible, multiple layers). MH2O has a 256-entry header (one per MCNK) pointing to per-cell instances with a liquid type, height range, a bitmask of which 8×8 sub-cells have liquid, and a vertex height/depth map.

### 6.3 Reading/writing ADT

To render: walk MCIN → each MCNK → MCVT heights + MCNR normals to build the 145-vertex cell mesh (skip holes per `holes` bitmap); apply layers 0..n with MCAL alphas over MTEX textures; spawn MDDF/MODF objects. To edit terrain (raise/lower, repaint), modify MCVT/MCLY/MCAL and keep MCIN offsets/sizes correct after re-serializing — every MCNK's size and the MCIN table must be rebuilt. Liquid edits touch MH2O. Common tools: **Noggit** (terrain editor), and libraries that wrap these chunks.

---

## 7. WDT / WDL

Source: [wowdev.wiki/WDT](https://wowdev.wiki/WDT), [wowdev.wiki/WDL/v18](https://wowdev.wiki/WDL), 010 templates ([skarndev WDTTemplate.bt, WDLTemplate.bt](https://github.com/skarndev/WoW-010-editor-scripts-templates.)).

**WDT (`<Dir>.wdt`)** — map definition: which of the 64×64 ADT tiles exist, and (for "global WMO" maps like instances) a single WMO placement.

- **MVER** — version 18.
- **MPHD** — `uint32 flags` + 7 `uint32` (flags include 0x1 = uses global WMO only, 0x2 = bigAlpha for MCAL, etc.) — relevant to ADT alpha decoding.
- **MAIN** — **64×64 array of 8-byte entries** `{ uint32 flags; uint32 asyncId; }`. `flags & 0x1` (has_adt) = that tile's `.adt` exists. This is the authoritative existence map for tiles.
- **MWMO / MODF** — present only for global-WMO maps (e.g. dungeons that are one big WMO); MODF is a single WMO placement (64-byte MODF like ADT's).

**WDL (`<Dir>.wdl`)** — low-resolution heightmap for the whole continent (distant terrain / world map). Chunks:

- **MVER** (18), **MWMO/MWID/MODF** (low-detail global WMO refs, optional), **MAOF** — 64×64 `uint32` offsets to per-tile **MARE** chunks (0 = no data).
- **MARE** — per existing tile: a 17×17 `int16` outer height grid + 16×16 `int16` inner grid (low-res heights), used to render the far horizon. Optionally **MAHO** (holes).

Use WDT MAIN to enumerate which ADTs to stream; use WDL for distant terrain LOD and the in-game world map silhouette.

---

## 8. How the Formats Interconnect

The "what model/texture does this entity use" question resolves through DBC chains that bottom out in binary M2 + BLP files. (Server tables like TrinityCore/AzerothCore `creature_template`/`item_template` are the gameplay layer; the **client visual chain is pure DBC + files**.)

**Creatures:**

```
creature_template.modelid1..4   (server DB)
        │  (a DisplayID)
        ▼
CreatureDisplayInfo.dbc[ID]
        │  ModelID ─────────────► CreatureModelData.dbc[ID].ModelName ──► World\...\Foo.mdx → Foo.m2  (+ Foo00.skin)
        │  TextureVariation[3] ──► Creature\Foo\FooSkin.blp  (fills M2 textures of type≠0)
        │  SoundID ─────────────► SoundEntries.dbc ──► Sound\...\*.wav (in MPQ)
        ▼
    rendered model
```
So: pick a DisplayID → CreatureDisplayInfo gives the **ModelID + skin BLPs + sound** → CreatureModelData gives the **.m2 path** → the M2 (+ its `.skin`) provides geometry; M2 textures whose `type==0` are baked filenames, while `type!=0` slots are filled by CreatureDisplayInfo.TextureVariation BLPs.

**Items (world/equipped appearance):**

```
item_template.displayid (server)  ==  Item.dbc[ID].DisplayInfoID
        ▼
ItemDisplayInfo.dbc[ID]
        ├─ ModelName[2]  ──► Item\...\*.m2   (held/world model: weapons, shields, helms)
        ├─ ModelTexture[2] ► *.blp           (textures for those models)
        ├─ Texture[8]    ──► armor textures composited onto the *character* M2 body
        ├─ GeosetGroup[3]──► enable mesh-part IDs in the character M2 (.skin submesh skinSectionId)
        ├─ HelmetGeosetVis[2] ► hide hair/face geosets
        └─ InventoryIcon ──► Interface\Icons\*.blp
```

**Spells (icon/visual):** `Spell.dbc.SpellIconID → SpellIcon.dbc.TextureFilename → Interface\Icons\*.blp`; `Spell.dbc` is gated into spellbooks via `SkillLineAbility.dbc (SkillLine, Spell)` → `SkillLine.dbc`.

**World:** `Map.dbc.Directory` → `World\Maps\<Dir>\<Dir>.wdt` (MAIN says which tiles exist) → each `<Dir>_XX_YY.adt`. ADT **MDDF** references (via MMID→MMDX) the **M2** doodads; ADT **MODF** references (via MWID→MWMO) the **WMO** buildings. ADT **MCLY.textureId** indexes **MTEX** → terrain **BLP**s; **MCNK.areaId → AreaTable.dbc** (which links **Light.dbc** for sky/lighting). WMO root **MOMT** textures come from **MOTX** BLPs; WMO **MODD** spawns **M2** doodads. **WDL** provides the low-res far view of the same continent.

**Container layer:** every file above (DBC, BLP, M2, .skin, WMO, ADT, WDT, WDL, sounds) is stored inside **MPQ** archives. A modding tool's pipeline is: locate the file in the right MPQ (hash lookup) → decompress the sectors → parse the format → edit → recompress → write back (usually into a new high-priority `patch-*.MPQ` so the override order picks it up) and update `(listfile)`.

---

### Appendix: confidence notes / known uncertainties for 3.3.5a

- **MPQ**: header (v1), hash/block layout, flags, and compression masks are confirmed against StormLib `StormLib.h` and zezula.net — high confidence.
- **BLP2**: header layout confirmed; the exact `preferredFormat` value → DXT3 vs DXT5 mapping has minor source disagreement (7 vs 8 for DXT5). Decode by `colorEncoding` + `alphaSize` first, treat `preferredFormat` as a tiebreaker — high confidence on the decode path.
- **DBC schemas**: all listed tables verified against WoWDBDefs build ranges that include `3.3.5.12340`. `Spell.dbc` (234 fields) is given by field groups rather than a hand-transcribed 234-row table — generate from `Spell.dbd` for production. `Light.dbc` coordinate encoding flagged uncertain (see that section).
- **M2 (MD20 v264)**: vertex struct (48B), header field order, texture struct confirmed via 010 templates + getMaNGOS + wowdev. The `.skin` submesh/batch field *names* are mapped from two sources; the submesh `triangleCount` may be expressed in index-units vs triangle-units depending on the parser — verify by dividing by 3 when drawing.
- **WMO**: root MOHD/MOMT/MOGI and group MOGP/MOPY/MOVI/MOVT/MONR/MOTV/MOBA confirmed via skarndev 010 templates + wowdev — high confidence. MOMT mid-section (texture3/colors) is partly runtime; treat the trailing fields as reserved.
- **ADT/v18**: MHDR/MCIN/MDDF/MODF/MCNK/MCVT/MCLY confirmed; MCAL 4-bit vs 8-bit selection depends on WDT MPHD/MHDR bigAlpha flags (flagged). MH2O (liquid) summarized, not fully enumerated.
- **WDT/WDL**: summarized per scope request.
