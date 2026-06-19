<!-- pass2-complete -->
# World Editing — Noggit & WMO

The most ambitious mod on the platform is changing the **world itself** — sculpting terrain, painting the
ground, scattering trees, dropping a building, carving an entirely new zone. Everything else in this course
edits *data* (a creature row, an item, a script). World editing edits *geometry*, and geometry lives in two
places at once: the **client** has to render it and the **server** has to collide and path against it. Get
one without the other and you ship a beautiful zone players fall straight through. This lesson is the full
map of the territory — every Noggit tool, the exact save-and-pack path, the critical re-extraction step
nearly everyone forgets, how to build a custom zone, and how to author a building — plus an honest read on
what's easy and what is genuinely hard.

⬇ Downloadable files for this lesson:
[15-world-editing-custom-zone.sql](files/15-world-editing-custom-zone.sql) ·
[15-world-editing-verify.lua](files/15-world-editing-verify.lua) ·
[15-world-editing-reextract.ps1](files/15-world-editing-reextract.ps1)

![World editing sends one Noggit edit to two destinations: the edited ADT tiles are packed into a client patch MPQ so players see the terrain, and they are also re-extracted into maps, vmaps and mmaps so the server has collision and NPC pathing](assets/15-world-editing.svg)

> **The one idea that makes this lesson click:** a world edit has **two outputs, not one.** Output A is the
> ADT geometry packed into a **client MPQ** so the player *sees* it. Output B is regenerated **maps / vmaps /
> mmaps** so the *server* can stand players on it and walk NPCs across it. They are produced from the same
> edited files but by different tools, and shipping only Output A is the single most common world-editing
> mistake. Read [Engine Setup](#01-engine) (where the extractor tools live) and [Packaging](#18-packaging)
> (how MPQs are built) first.

> ⚠️ **Reality check — this is the deep end.** World editing is the hardest discipline in the kit. Noggit
> can crash and corrupt ADTs, the toolchain is community-built, and a single zone is hundreds of tiles. None
> of that is a reason to avoid it — it's a reason to **work on copies, save often, start tiny, and verify
> server-side every time.** Do the "safe first project" below before you dream up a continent.

---

## What the world is made of

Before you touch a tool, learn the four file types a WoW world is built from. Everything in Noggit is just
editing these. (Formats are documented on the [WoWDev wiki](https://wowdev.wiki/).)

| Block | Full name | What it is | Why it matters / example |
|---|---|---|---|
| **ADT** | *Area Data Terrain* | One **terrain tile** — a square chunk of the world holding the heightmap, up to 4 texture layers per sub-chunk, placed M2/WMO references, water, area IDs, and holes. A map is a **64×64 grid** of ADTs; each ADT is **533.33 yards** square, subdivided into **16×16 = 256 chunks (MCNK)**. | This is the thing Noggit edits. Files are named `MapName_XX_YY.adt`. You only ship the tiles you changed. |
| **WMO** | *World Map Object* | A **building or large structure** you walk through and around — inns, towers, Stormwind, whole dungeons. Has its own model format, its own interior lighting, and **groups + portals** for occlusion culling. | A custom inn or keep is a WMO. Authored in Blender (below), placed in Noggit. |
| **M2** | *Model 2* (also "MDX") | A **small doodad / prop** — trees, rocks, barrels, campfires, mailboxes, also creatures. Lightweight, animated. | The trees and rocks you scatter across terrain are M2s placed as *doodads*. |
| **WDT** | *World Definition Table* | The **table of which ADT tiles exist** for a map (a 64×64 presence grid) plus global map flags. Every map has exactly one `.wdt`. | A new custom map needs a new WDT that says which tiles are present, or the client/server won't load any terrain. |
| **WDL** | *World Definition Low-res* | The **low-resolution far terrain** — the blurry mountains you see on the horizon before a tile streams in. | Optional but nice; without it, distant unloaded terrain shows as void/flat. |

> 💡 **Coordinate sanity:** WoW's server coordinates can feel backwards. The world is `17066.66` yards
> across (32 tiles × 533.33 each way from center). Tile index → world coord and back is easy to fumble;
> Noggit shows you live coordinates, and the included `.worldcheck` command (below) prints your exact Map /
> Zone / Area / X,Y,Z so you can copy real numbers into SQL instead of guessing.

> 📸 *Screenshot slot: a labelled diagram of one ADT showing its 16×16 chunk grid with a couple of textured chunks -> save as assets/shots/15-world-editing-adt-grid.png*

---

## Noggit — setting up against client data

**Noggit** (current community fork: **Noggit Red**) is *the* terrain/world editor for 3.3.5a. It reads your
client's data so it can show you the real, existing world to edit. Setup, once:

1. **Get Noggit Red** (see Tools below). It's a standalone Windows app — no install, just unzip and run.
2. **Point it at client data.** Noggit needs either your `World of Warcraft\Data` MPQs *or* an **extracted
   data folder** (a directory tree containing `World\`, `DBFilesClient\`, `tileset\`, etc.). Extracting is
   cleaner because Noggit writes loose `.adt` files you can grab directly. Use an MPQ tool (Ladik's MPQ
   Editor / `_HD-Tools`-style extractor) to pull `World\` and `DBFilesClient\` out.
3. **Add your project's listfile / DBCs.** Noggit reads `Map.dbc`, `AreaTable.dbc`, `WMOAreaTable.dbc`,
   `GroundEffectTexture.dbc`, etc. to know map names, zone names, and tileset options. Put your *edited* DBCs
   where Noggit reads them so custom maps/zones appear.
4. **Create / open a project**, pick a map from the list (e.g. *Eastern Kingdoms*), and Noggit streams in
   the ADT tiles around your camera. Now you can fly the camera and edit.

> ⚠️ **Always work on a COPY of your data.** Noggit overwrites `.adt` files in place when you save. Keep a
> pristine extracted set and a working set, and back up before big sessions — corrupt-on-save happens.

> 💡 **Version match matters.** Use a 3.3.5a-compatible Noggit and 3.3.5a client data. ADTs from later
> expansions (Cata+ split ADTs into `_tex`/`_obj` files) are **not** compatible with the WotLK single-file
> ADT format your server expects.

> 📸 *Screenshot slot: Noggit Red project-selection screen with a map list and the data path field -> save as assets/shots/15-world-editing-noggit-setup.png*

---

## The Noggit tool list — every brush, what it does, why

This is the working heart of the lesson: the complete set of editing modes. In Noggit you pick a **mode**
(usually a number key), then paint/click in the 3D view. Brush **radius**, **strength/speed**, and (where
relevant) **inner radius/falloff** are adjustable on every sculpt tool — hold the modifier keys shown to
tune live.

| Tool / mode | What it does | Why / example |
|---|---|---|
| **Raise / Lower** (sculpt) | Pushes terrain height up or down under the brush; hold to raise, modifier to lower. | The foundation of all shaping — pull up a hill, dig a valley or a lake bed. |
| **Flatten** | Drives terrain toward a target height (often the height you clicked, "lock" mode). | Make a buildable pad for a town, a flat road, a plateau. Essential before placing WMOs. |
| **Smooth / Blur** | Averages neighbouring vertices to remove jaggies. | Soften the harsh ridges Raise/Lower leaves so slopes look natural and don't trigger climb-hacks. |
| **Vertex shading / "tint"** (MCCV) | Paints per-vertex color tint onto the ground mesh. | Add subtle darkening under trees, warm tones near lava, fake ambient occlusion. |
| **Texture paint** | Paints ground textures (tilesets) onto chunks; **hard limit of 4 texture layers per chunk (MCNK)**, blended by alpha. | The look of the ground — grass over dirt over rock over a path. The 4-layer cap is a real constraint you must plan around. |
| **Texture swap / fill** | Replaces one tileset with another across a selection, or fills a chunk's base layer. | Re-theme an area (snowy → autumn) without repainting by hand. |
| **Ground-effect / detail doodads** | Sets the auto-scattered grass/flowers tied to a texture via `GroundEffectTexture.dbc`. | The little grass tufts that appear "for free" on a grass texture — themed per tileset. |
| **Object / doodad placement (M2)** | Place, move, rotate, scale, and clone M2 models (trees, rocks, props). | Scatter a forest, line a road with lamp-posts, drop a campfire. The bulk of "set dressing." |
| **WMO placement** | Place, move, rotate, scale, snap **WMO buildings** onto terrain. | Drop an inn, a tower, a bridge, a whole keep. Often the centerpiece of a build. |
| **Object snapping / paste-mode helpers** | Snap to ground, copy/paste with offsets, random rotation/scale on placement. | Scatter 50 trees that don't all look identical, or align a fence to the terrain. |
| **Water / liquid tool** | Add, remove, and set the height/type of liquid (water, lava, slime) per chunk. | Fill the lake you dug, set an ocean edge, pour lava into a volcano. |
| **Area-ID assignment** | Stamps each chunk with an `AreaTable.dbc` **Area ID**. | Controls the **zone/subzone name on screen, the music, the "Discovered: …" XP, and resting**. Paint it or your new zone is "Unknown." |
| **Holes** | Cuts a hole in the terrain mesh for a chunk's sub-quads (a 4×4 grid per chunk). | Make a cave entrance, a doorway down into a basement WMO, a pit — terrain that an interior is meant to replace. |
| **Impassable / map-chunk flags** | Flag chunks as impassable or tweak per-chunk flags. | Block players from leaving a playable area without an ugly invisible wall model. |
| **Selection / object inspector** | Click any placed M2/WMO to see and edit its exact position, rotation, scale, and unique ID. | Fine-tune that one tree that's floating, or read coordinates to reuse elsewhere. |
| **Light / sky (where supported)** | Edit `Light.dbc`-driven sky/fog params for the area. | Give your zone its own moody fog or sunset palette. (Often easier in DBC directly.) |
| **Save (Ctrl+S / Save all)** | Writes the modified ADTs back to disk. | Nothing is persisted until you save; Noggit can crash, so save often. |

> 💡 **Plan the 4-layer texture budget per chunk.** Because each MCNK chunk holds only **4** tilesets, decide
> your palette early (e.g. *grass, dirt, rock, snow*). A 5th texture on one chunk is impossible — you'll get
> a visible seam at the chunk boundary instead. Roads count as a layer.

> 💡 **Area IDs are how a place gets a name.** If you skip the Area-ID tool, your gorgeous new valley shows
> "Unknown" with no music. Paint the right `AreaTable.dbc` id (existing or your custom one) across every
> chunk of the zone. See [Custom zones](#15-world-editing) below for making a *new* Area ID.

> 📸 *Screenshot slot: Noggit texture-paint mode showing the 4-layer chunk palette and a painted dirt path -> save as assets/shots/15-world-editing-texpaint.png*

---

## Saving ADTs and packing the CLIENT patch

When you press save, Noggit writes the modified `MapName_XX_YY.adt` files (and updates the `.wdt` if tile
presence changed) back into your working data folder under `World\Maps\<MapName>\`. To get those edits in
front of a player:

1. **Locate the changed tiles.** Only the ADTs you touched (and any new WMO/M2 model files + their textures)
   need to ship. You do **not** repackage the whole client.
2. **Build them into a patch MPQ.** Put the files at the right internal path inside a patch archive:
   ```
   patch-MOD.MPQ
     └─ World\Maps\<MapName>\<MapName>_32_48.adt
     └─ World\Maps\<MapName>\<MapName>_32_49.adt
     └─ World\wmo\MyBuildings\inn.wmo            (if you added a custom WMO)
     └─ World\wmo\MyBuildings\inn_000.wmo        (WMO group files)
     └─ tileset\Generic\Custom\mygrass.blp       (any custom textures)
   ```
   Use your [Packaging](#18-packaging) build (e.g. `build.ps1`) or an MPQ editor. The internal folder
   structure **must** mirror the game's (`World\Maps\...`) exactly or the client won't find the edit.
3. **Name it so it overrides.** 3.3.5 loads patches alphabetically/by suffix; a `patch-4.MPQ` or
   `patch-MOD.MPQ` in the client's `Data\` folder layers on top of Blizzard's. (See
   [Packaging](#18-packaging) for the loading-order rules and the launcher delivery path.)
4. **Drop into the client's `Data\`** (or stage it for your launcher so every player auto-gets it).

> 💡 **Custom maps need their DBCs in the patch too.** If you made a new map/zone, your edited `Map.dbc`,
> `AreaTable.dbc`, `WMOAreaTable.dbc`, and `WorldMapArea.dbc`/`WorldMapContinent.dbc` (for the world map UI)
> must ship inside `DBFilesClient\` in the same MPQ. See [Texture & DBC basics](#02-texture) for how DBCs
> are edited and packed.

> 📸 *Screenshot slot: an MPQ editor showing the World\Maps tree inside patch-MOD.MPQ -> save as assets/shots/15-world-editing-mpq.png*

---

## ⚠️ The critical server step: re-extract vmaps + mmaps

This is the part that catches **everyone exactly once.** The client now renders your terrain beautifully —
but the **server has no idea your geometry changed.** The server doesn't read ADTs at runtime; at build time
it reads them through extractor tools into three folders it *does* use:

| Server data | Extractor tool | What it gives the server | Symptom if missing/stale |
|---|---|---|---|
| **maps/** | `mapextractor` | Heightmap grid — the basic terrain height the server expects you to stand on. | Players spawn at old height, or get stuck/teleported when terrain moved. |
| **vmaps/** | `vmap4extractor` **then** `vmap4assembler` | **Collision** geometry from WMOs and M2s — the solid surfaces. | Players **fall through** the new ground / clip through your new building. |
| **mmaps/** | `mmaps_generator` | **Navigation mesh** for NPC pathfinding (built *from* maps+vmaps). | NPCs **stand frozen** or can't chase/patrol on your terrain. |

The fix, every time you change terrain or placement:

1. **Make the extractors see your edited ADTs.** Put your modified `World\` data (loose, or via the MPQ) in
   the client folder the extractor tools point at — these are the **same tools from
   [Engine Setup](#01-engine)** you used to first build the server's data.
2. **Re-run, in order:** `mapextractor` → `vmap4extractor` → `vmap4assembler` → `mmaps_generator`. For one
   map you can restrict the run to a single map id (e.g. mmaps_generator accepts a map id argument) to save
   hours — a full re-extract of all maps is slow.
3. **Copy the regenerated `maps/`, `vmaps/`, `mmaps/`** into your server's data directory, overwriting the
   old ones for that map.
4. **Restart worldserver.**

> ⚠️ **Skip this and your zone "works" client-side but is broken server-side** — the #1 world-editing bug
> report. The terrain looks perfect, then you walk onto it and drop into the void, or your hand-placed guard
> never takes a step. Always do client *and* server.

> 💡 **AzerothCore vs TrinityCore:** the tool *names* are identical (`mapextractor`, `vmap4extractor`,
> `vmap4assembler`, `mmaps_generator`) and live in each core's `build/bin` after compiling. The flags differ
> slightly between cores and versions — run each with `--help`. On both cores, **mmaps generation is the
> slow step** and supports targeting a single map id; use that while iterating.

**Exact extractor invocations (single-map iteration).** Run these from inside a *copy* of the client whose
`Data\` contains your edited ADTs (or your `patch-MOD.MPQ`). The whole sequence is automated for one map in
the downloadable [15-world-editing-reextract.ps1](files/15-world-editing-reextract.ps1) — but here is what
each line does and the flags that actually matter:

| Order | Command (Windows `Release` build) | Key flags | Output | Notes |
|---|---|---|---|---|
| 1 | `mapextractor.exe -e 1 -f 1` | `-e 1` extract maps, `-f 1` force overwrite, `-i <dir>`/`-o <dir>` in/out | `maps\<MMMM>*.map` | No reliable per-map flag on most builds; it's the fast one, just run it whole. |
| 2 | `vmap4extractor.exe` | (none commonly needed; reads `Data\` beside it) | raw data in `Buildings\` (TC) / `vmaps\` temp | Pulls WMO + M2 collision out of the MPQs. |
| 3 | `vmap4assembler.exe Buildings vmaps` | `<srcDir> <destDir>` | `vmaps\<MMMM>*.vmtree` + `.vmtile` | TC names the temp dir `Buildings`; AC builds may use `vmaps_extracted` — check the tool's banner. |
| 4 | `mmaps_generator.exe 700` | trailing **map id** (some builds want `--mapId 700`), `--threads N` | `mmaps\<MMMM>*.mmtile` + `<MMMM>.mmap` | THE slow step. Always restrict to your map id while iterating. |

`<MMMM>` is the **4-digit zero-padded map id** in the output filenames — map `700` → files begin `0700`. That
naming is how you copy only the changed map's files into the server's `data\maps|vmaps|mmaps\` instead of all
of them.

> ⚠️ **A re-extract is NOT a `.reload`.** Collision and navmesh are read **once at worldserver startup**.
> There is no `.reload vmaps`. After copying the regenerated files you **must fully restart worldserver** —
> a `.server restart` or process restart, not any in-game reload command.

> 💡 **`vmap4extractor` needs the DBCs too.** It reads `Map.dbc`/`AreaTable.dbc` to know which maps exist, so
> for a **brand-new map** your edited DBCs must be in the client `Data\` (loose `DBFilesClient\` or inside the
> patch MPQ) *before* you extract — otherwise the tool silently skips your new map id. See
> [Texture & DBC basics](#02-texture).

**How to verify (do this, don't assume):** drop the included [15-world-editing-verify.lua](files/15-world-editing-verify.lua)
into your Eluna scripts ([Eluna basics](#05-lua)), `.reload eluna`, stand on your new terrain, and type
`.worldcheck`. It prints your live Map/Zone/Area/X,Y,Z, checks the *server's* ground height under your feet
(warns if there's no collision = you forgot vmaps), and summons a dummy NPC that tries to path to you (if it
can't move, your mmaps are missing). It's the fastest way to catch a half-shipped edit before a player does.

> 📸 *Screenshot slot: in-game chat output of .worldcheck showing Map/Zone/XYZ and a "collision OK" line -> save as assets/shots/15-world-editing-worldcheck.png*

---

## Custom zones — a new named area

There are two levels of "new," and they differ a lot in effort.

**Level 1 — a new ZONE on an existing map** (easy-ish). You're editing terrain that already exists (a corner
of the Eastern Kingdoms, say) and giving it its own name/music:

1. Add a row to **`AreaTable.dbc`** with a new Area ID, a `ZoneName`, parent/continent, flags, and an
   `AmbienceID`/`ZoneMusic` if you want sound. (DBC editing → [Texture & DBC basics](#02-texture).)
2. In Noggit, **paint that Area ID** across your chunks with the Area-ID tool.
3. Ship the edited `AreaTable.dbc` (and `WorldMapArea.dbc` if you want it on the world map) in your MPQ.

**Level 2 — a brand-new MAP / continent / instance** (hard). A separate world space, reached by teleport,
with its own coordinate grid:

| Step | File / action | What it does |
|---|---|---|
| New map id | Add a row to **`Map.dbc`** | Registers the map: internal directory name, display name, instance type (0 normal world, 1 instance/dungeon, 2 raid, 3 BG), expansion. |
| New zone id | Add a row to **`AreaTable.dbc`** | The zone name/music for the new map, linked to it. |
| Tile presence | Create the **`.wdt`** for `World\Maps\<NewMap>\<NewMap>.wdt` | Tells client + extractors which ADT tiles exist. Noggit can create a fresh empty map. |
| Terrain | Build **ADTs** in Noggit on the new map | The actual ground. Start with one or a few tiles. |
| World-map UI | `WorldMapArea.dbc` / `WorldMapContinent.dbc` (+ a map-overlay BLP) | Makes the in-game world map show your zone instead of a blank. (Optional but expected.) |
| Server glue | Run [15-world-editing-custom-zone.sql](files/15-world-editing-custom-zone.sql) | Adds a `.tele` target, a **graveyard** (so the dead don't respawn at 0,0,0), and an optional test NPC. |
| Collision | Re-extract maps/vmaps/mmaps for the new map id | Same critical step as above — even more important on a brand-new map. |

The SQL file walks through each row with placeholders for your map id, zone id, and a safe spawn coordinate;
read the coordinate off Noggit (or off `.worldcheck`) and paste it in.

**The DBC fields you actually fill (3.3.5a layouts).** DBC editors show columns by index, so here are the
ones that matter and what to put in them. Anything not listed can usually copy from a similar existing row.

`Map.dbc` — the fields that make a new map work:

| Column | Type | What to set | Why / example |
|---|---|---|---|
| `ID` | uint | Your new id, **high & unused (700+)** | Must match `World\Maps\<Directory>\` and every server reference. |
| `Directory` | string | `MyZone` (no spaces) | The folder name under `World\Maps\` where ADTs/WDT live. **Case-sensitive on Linux servers.** |
| `InstanceType` | int | `0` open world, `1` 5-man instance, `2` raid, `3` battleground, `4` arena | `1` makes it per-group private — pair with [Dungeons & Bosses](#12-dungeons-bosses). |
| `Flags` | bitmask | usually `0` | Bit values control e.g. "can change phases"; leave 0 unless you know you need one. |
| `MapName_lang` (16 cols) | string | Display name in the **enUS** slot | What `.tele`/loading screen show. Fill the enUS column; others optional. |
| `AreaTableID` | uint | `0` for a multi-zone map, or your zone id | The map's *default* area; per-chunk Area IDs (painted in Noggit) override it. |
| `ExpansionID` | int | `2` (WotLK) | Client gates content by expansion; `0`=vanilla,`1`=TBC,`2`=WotLK. |
| `LoadingScreenID` | uint | an existing `LoadingScreens.dbc` id, or `0` | Avoids a black/garbled load screen on a new continent. |

`AreaTable.dbc` — the fields that name and theme a zone:

| Column | Type | What to set | Why / example |
|---|---|---|---|
| `ID` | uint | Your zone id (high, e.g. 5000) | The value you **paint per-chunk** in Noggit and reference in `graveyard_zone`. |
| `ContinentID` | uint | your `Map.dbc` `ID` | Ties the area to its map. Wrong value = zone shows on the wrong map. |
| `ParentAreaID` | uint | `0` for a top-level zone, or a zone id for a **subzone** | A subzone (e.g. an inn inside a city) points at its parent zone. |
| `AreaBit` | int | a **unique** exploration bit | Drives the "Discovered: …" flag; duplicates make two areas share discovery state. |
| `Flags` | bitmask | e.g. `0x40` allow resting (sanctuary), `0x80` arena, `0x200` capital | Controls rest/PvP/sanctuary behavior — a value, made of OR-ed bits, not a single number. |
| `SoundProviderPref` | uint | a `SoundProviderPreferences.dbc` id | Ambient sound set (echoey cave vs open field). |
| `AmbienceID` | uint | a `SoundAmbience.dbc` id | Background day/night ambient loop. |
| `ZoneMusic` | uint | a `ZoneMusic.dbc` id | The zone's music. `0` = silence. |
| `AreaName_lang` (16 cols) | string | Name in the **enUS** slot | The on-screen zone/subzone label. Blank = "Unknown". |
| `ExplorationLevel` | int | a level (e.g. 70) | XP awarded for discovering the area. |

> 💡 **DBC = client AND server.** Both sides parse these DBCs. The **client** copy ships inside your patch
> MPQ (`DBFilesClient\`) so the player's game knows the names/music; the **server** copy goes in its
> `data\dbc\` folder so the worldserver agrees on map/area ids. Ship a new map's DBC to *only one* side and
> you get a mismatch — e.g. the client shows the zone but the server rejects the teleport, or vice-versa.

> 💡 **AC vs TC area columns:** the `.dbc` layouts are identical (both cores use the Blizzard 3.3.5a format).
> Where they diverge is the **server SQL** that references the zone — see the spawn-table note in the worked
> example below (AzerothCore's `creature` table uses `id1`, TrinityCore uses `id`).

> ⚠️ **Pick a high, unused Map.dbc id** (e.g. 700+) so you never collide with Blizzard's or another module's
> maps. The same goes for AreaTable and graveyard ids — clashes cause silent, maddening bugs.

> 💡 **Instance vs open world:** set `Map.dbc` `InstanceType` to `1` and your map becomes a private,
> per-group instance (great for a custom dungeon — pair with [Dungeons & Bosses](#12-dungeons-bosses)).
> Leave it `0` for a shared open-world zone.

---

## WMO authoring — custom buildings in WoW Blender Studio

A WMO is a building you walk through. They're authored in **Blender** with the **WoW Blender Studio** addon
(WMO import/export, WotLK target). The mental model:

| WMO concept | What it is | Why it matters |
|---|---|---|
| **Root + group files** | A WMO is one root `.wmo` plus numbered group files (`inn_000.wmo`, `inn_001.wmo`, …). | Each **group** is one room/section. Ship all of them together or the building loads with missing pieces. |
| **Groups (rooms)** | A self-contained chunk of the building's geometry. | The unit of culling and interior/exterior flags — split a big building into logical groups. |
| **Portals** | Invisible quads in doorways linking two groups. | **Occlusion culling**: the engine only renders the room you can see *through* a portal. Bad/missing portals = the whole interior renders at once (slow) or rooms pop in/out wrong. |
| **Materials / textures** | Per-face textures (BLP), with flags for two-sided, unlit, etc. | The look; also which faces are walls vs windows. |
| **Collision** | The solid geometry the server's vmaps read. | What makes the building solid. Authored as part of the mesh; flows into vmaps on re-extract. |
| **Doodad sets** | Named sets of M2s baked into the WMO (chairs, barrels). | Lets one building ship with its furniture and toggle variants. |
| **Liquid (WMO water)** | Water defined inside the WMO (a fountain, a flooded basement). | Interior liquid that moves with the building, separate from ADT water. |

Workflow:

1. **Model** the structure in Blender (walls, floors, roof). Keep it watertight where you want collision.
2. **Define groups** (split into rooms) and place **portals** in every doorway/opening between groups.
3. **Assign materials/textures**; mark exterior vs interior faces.
4. **Export to WMO** (WotLK target) → you get the root + group files.
5. **Place it in Noggit** with the WMO tool, on a flattened pad; ship the `.wmo` files + textures in your MPQ.
6. **Re-extract vmaps/mmaps** so the server knows the building is solid and NPCs can path around/through it.

> 💡 **Start with a "static" WMO — no interior, no portals.** A solid tower, a bridge, a statue: one group,
> no culling to get wrong. Multi-room interiors with correct portal culling are genuinely advanced; earn
> your way up to them. Many great custom servers reuse and re-skin Blizzard WMOs rather than modeling new
> ones — a totally valid shortcut.

> 📸 *Screenshot slot: WoW Blender Studio with a simple WMO showing group/portal panels -> save as assets/shots/15-world-editing-wbs.png*

---

## Tools

| Tool | Use | Link |
|---|---|---|
| **Noggit Red** | The 3.3.5 terrain/world editor — all the brushes above. | https://github.com/WowDevTools/Noggit3 (and the Noggit Red fork) |
| **WoW Blender Studio** | WMO + M2 modeling/import/export in Blender (WotLK target). | https://gitlab.com/skarnproject/blender-wow-studio |
| **Ladik's MPQ Editor** | Extract client data for Noggit; pack edited ADTs/WMOs into the patch. | (search "Ladik MPQ Editor") |
| **mapextractor / vmap4extractor / vmap4assembler / mmaps_generator** | Regenerate the **server** collision + pathing — the critical step. | Built with your core ([Engine Setup](#01-engine)) |
| **15-world-editing-reextract.ps1** | One-shot single-map re-extract + copy-to-server script (the four tools in order). | [download](files/15-world-editing-reextract.ps1) |
| **A DBC editor** (WDBX / DBC editor) | Edit `Map.dbc`, `AreaTable.dbc`, `WorldMapArea.dbc`, etc. | See [Texture & DBC basics](#02-texture) |
| **WoWDev wiki** | The file-format reference (ADT, WMO, M2, WDT, MCNK). | https://wowdev.wiki/ |
| **WoTLK Modding Wiki / Noggit docs** | Step-by-step community guides for ADT work. | https://wotlkdev.github.io/wiki/ |

---

## A safe first project

Do **not** start a continent. Build confidence with the full loop on something tiny:

1. In Noggit, fly to a **quiet, empty corner** of an existing zone (an unused field).
2. **Flatten** a small pad, **Smooth** the edges, **paint** a dirt path across the grass (2 layers — well
   under the 4-cap).
3. Place a few **trees and rocks** (M2 doodads), a **campfire**, and **one small static WMO hut**.
4. Add a little **water** if there's a dip; **paint the existing Area ID** back over your chunks so the name
   stays correct.
5. **Save** the ADT, **pack** it to `patch-MOD.MPQ` ([Packaging](#18-packaging)), and put it in the client.
6. **Re-extract** `maps/vmaps/mmaps` for that map and copy them to the server; **restart worldserver**.
7. Walk there in game. Run `.worldcheck` on the spot to confirm collision + pathing. You built a place. 🏕️

From there: bigger areas → a Level-1 custom named zone → eventually a Level-2 new map for a private starting
area or a custom dungeon (pair with [Dungeons & Bosses](#12-dungeons-bosses) and
[Phasing & Conditions](#13-phasing-conditions) to make it dynamic).

---

## Worked example — "Lakeside Rest", start to finish

This is the whole loop carried through once, with every command, file path, and SQL row, ending in a
specific in-game result. The scenario: add a small **named rest stop with a hut and a lake** to an empty
corner of **Elwynn Forest** (map id `0`, the existing Eastern Kingdoms world), with its own subzone name so
it reads "Lakeside Rest" and lets players rest. We stay on an *existing* map (Level-1 zone) so there's no new
WDT to fight — the cleanest possible end-to-end build.

**0. Set up the two copies.** Pristine extracted client at `C:\wow-335-pristine\`; working copy at
`C:\wow-335-editing\`. Noggit Red points at `C:\wow-335-editing\Data` (or its extracted `World\`). Edited
DBCs go in `C:\wow-335-editing\Data\DBFilesClient\`.

**1. Sculpt the terrain (Noggit).** Fly to an empty field around tile `Azeroth_32_48`. Then:
- `Flatten` a ~40-yard pad for the hut (lock to the clicked height).
- `Raise/Lower` a shallow bowl beside it for the lake; `Smooth` all the edges so no climb-hack-triggering
  cliffs remain.
- Texture-paint a **dirt** path over the **grass** (2 of the 4 layers).
- `Water` tool: fill the bowl, liquid type = water, set the surface height a hair below the rim.
- Place M2 doodads: a `campfire`, a handful of `trees` and `rocks` (use random-rotation paste so they don't
  clone-stamp).
- Place one **static WMO** hut on the flattened pad (snap to ground).

**2. Make the subzone name in `AreaTable.dbc`.** Open `C:\wow-335-editing\Data\DBFilesClient\AreaTable.dbc`
in a DBC editor. Copy an existing Elwynn subzone row, then change:
- `ID` = `5101` (unused)
- `ContinentID` = `0` (Eastern Kingdoms)
- `ParentAreaID` = `12` (Elwynn Forest) → makes it a *subzone* under Elwynn
- `AreaBit` = a free bit (let the editor pick the next unused)
- `Flags` = `0x40` (allow resting / sanctuary feel)
- `ZoneMusic` = an Elwynn-style `ZoneMusic.dbc` id
- `AreaName_lang[enUS]` = `Lakeside Rest`
Save. Copy this **same edited DBC to the server** at `C:\acore\data\dbc\AreaTable.dbc`.

**3. Paint the Area ID (Noggit).** Switch to the Area-ID tool, set the value to `5101`, and paint every
chunk of your build. `Ctrl+S` to save all. Noggit writes `Azeroth_32_48.adt` (and neighbours you touched)
plus your new `.wmo` group files.

**4. Pack the client patch.** Build `patch-MOD.MPQ` with this internal tree (see [Packaging](#18-packaging)):
```
patch-MOD.MPQ
  ├─ World\Maps\Azeroth\Azeroth_32_48.adt
  ├─ World\wmo\MyBuildings\hut.wmo
  ├─ World\wmo\MyBuildings\hut_000.wmo
  └─ DBFilesClient\AreaTable.dbc          (the edited copy from step 2)
```
Drop `patch-MOD.MPQ` into every player's `World of Warcraft\Data\` (or stage it in your launcher).

**5. Re-extract the server collision + pathing.** Edit and run
[15-world-editing-reextract.ps1](files/15-world-editing-reextract.ps1) with `$MAP_ID = 0`. It runs
`mapextractor` → `vmap4extractor` → `vmap4assembler` → `mmaps_generator 0`, then copies `0000*` files from
`C:\wow-335-editing\{maps,vmaps,mmaps}\` into `C:\acore\data\`. **Restart worldserver.**

**6. Add the server glue.** Apply [15-world-editing-custom-zone.sql](files/15-world-editing-custom-zone.sql)
against the **world** db with `@MAP_ID := 0`, `@ZONE_ID := 5101`, and the X/Y/Z you read off Noggit at the
hut door. This gives you `.tele lakesiderest`, a graveyard linked to zone `5101`, and a dummy NPC to prove
pathing.

**7. Verify.** `.reload eluna` (so [15-world-editing-verify.lua](files/15-world-editing-verify.lua) is live),
`.tele lakesiderest`, then `.worldcheck`.

**Expected in-game result:**
- The zone text fades in: **"Lakeside Rest"** with music; the rested icon appears (the `0x40` flag).
- You **stand on** the new terrain and **walk into** the hut without falling through (vmaps OK).
- `.worldcheck` prints `Map=0 Zone=12 Area=5101`, "collision OK", and the dummy NPC **walks to you** (mmaps OK).
- Dying near the lake respawns you at the new graveyard, not at the Stormwind default.

If any of those four fail, jump to the troubleshooting table — the failing symptom maps directly to the step
you skipped.

---

## Things to try

- **Carve a hidden grotto** — dig terrain, cut a **hole** for the entrance, drop a small interior WMO below,
  and add a graveyard so dying inside doesn't fling you to the surface.
- **Re-theme an existing zone** — swap tilesets and tint vertices to turn a green field autumn or snowy,
  without moving a single vertex.
- **A custom rest stop** — flatten a roadside pad, place an inn WMO, paint the Area ID to a "rested" zone,
  and spawn a flight master ([Mounts/Pets/Sounds](#10-mounts-pets-sounds)).
- **Make a Level-2 test island** — one ADT tile on a new Map.dbc id, reachable only by `.tele`, as your
  personal sandbox for everything else in the course.
- **Stress-test pathing** — spawn a patrolling guard ([Creatures](#04-creature) /
  [SmartAI](#08-smartai)) on your new terrain and confirm with `.worldcheck` that it actually walks.
- **Custom dungeon shell** — set a new map's `InstanceType` to 1, build a small WMO interior, and bind a
  boss to it.

---

## Troubleshooting — if it didn't work

| Symptom | Likely cause | Fix |
|---|---|---|
| Terrain looks perfect but I **fall through the ground** | `vmaps/` not regenerated (or wrong map's files copied) | Re-run `vmap4extractor` → `vmap4assembler`, copy `<MMMM>*.vmtree/.vmtile` to `data\vmaps\`, **restart** worldserver (not a reload). |
| I drop through but a guard standing there is solid | `maps/` (heightmap) is stale even though vmaps copied | Re-run `mapextractor -f 1`, copy the `<MMMM>*.map` files, restart. ADT water/holes also live in `maps`. |
| Hand-placed NPCs **stand frozen**, won't chase or patrol | `mmaps/` missing or generated before the new vmaps existed | Re-run `mmaps_generator <mapid>` **after** maps+vmaps are current, copy `<MMMM>*.mmtile` + `<MMMM>.mmap`, restart. |
| Client crashes / black screen entering the map | ADT/WDT present but **`Map.dbc` row missing** in the client patch, or wrong `Directory` name | Ship the edited `Map.dbc` in `DBFilesClient\` inside the same MPQ; ensure `Directory` exactly matches `World\Maps\<dir>\` (case-sensitive). |
| Zone reads **"Unknown"**, no music, no rest | Area ID not painted on the chunks, or `AreaTable.dbc` not in the patch | Paint the Area ID across every chunk in Noggit; ship the edited `AreaTable.dbc` client-side **and** copy it to `data\dbc\`. |
| `.tele` says invalid target / teleports nowhere | `custom-zone.sql` not applied, or applied to wrong db, or no `.reload game_tele` | Apply the SQL to the **world** db; then `.reload game_tele` (or restart). Verify the `map` column matches your `Map.dbc` id. |
| Edit shows for me but **not other players** | Patch only in your local `Data\`, not delivered | Stage `patch-MOD.MPQ` through the launcher so every client downloads it ([Packaging](#18-packaging)). |
| New map extracts nothing / `mmaps_generator` skips it | Extractor ran against client **without the new `Map.dbc`** | Put edited DBCs in the client `Data\` *before* extracting; the tools enumerate maps from `Map.dbc`. |
| Texture seam / a painted texture **vanishes at a chunk edge** | 5th texture on a chunk (4-layer MCNK cap exceeded) | Reduce that chunk to ≤4 tilesets; a road counts as a layer. Re-plan the palette. |
| Server **fails to start** after copy, log mentions vmap/mmap version | Extractor tools from a **different core/version** than the running server | Rebuild the tools from the *same* source as your worldserver and re-extract; version stamps must match. |
| Building renders but you **walk through its walls** | WMO collision not in vmaps (WMO added but vmaps not rebuilt), or mesh not watertight | Re-extract vmaps; in Blender ensure collision geometry is closed/manifold where you want solidity. |
| Distant terrain is **void/flat** until I get close | `.wdl` (low-res far terrain) not generated/shipped | Have Noggit generate the WDL for the map and include `World\Maps\<dir>\<dir>.wdl` in the patch. |

---

## Common mistakes & gotchas

- **Shipping only the client patch.** The single most common world-editing bug: terrain renders, then players
  fall through because `vmaps`/`mmaps` were never re-extracted. Client *and* server, every edit.
- **Expecting a `.reload` to pick up collision.** Maps/vmaps/mmaps load **once at worldserver startup**. There
  is no reload command for them — restart the process.
- **DBC on one side only.** A new map/zone needs the edited DBC in **both** the client patch (`DBFilesClient\`)
  and the server's `data\dbc\`. One side alone gives mismatch bugs (client sees it, server rejects, or vice
  versa).
- **Editing the pristine data.** Noggit overwrites `.adt` in place. Always work on a copy; keep a clean
  backup; save often (Noggit can crash and corrupt on save).
- **Wrong-expansion ADTs.** Cata+ split ADTs into `_tex0`/`_obj0` files. Those are **not** loadable by a 3.3.5a
  client or server. Use WotLK single-file ADTs only.
- **Exceeding 4 textures per MCNK chunk.** A 5th tileset on one chunk is impossible; you get a visible seam.
  Plan grass/dirt/rock/path early — roads count.
- **Low / colliding custom ids.** Re-using a Blizzard or module Map/Area/graveyard id causes silent, maddening
  bugs. Pick high, unused ranges (Map 700+, Area 5000+).
- **`Flags` is a bitmask, not a number.** `AreaTable.Flags` and `Map.Flags` are OR-ed bit values — set `0x40`
  for rest, don't type "the 40th option." Same for chunk impassable flags.
- **Forgetting the WMO group files.** A WMO is the root `.wmo` **plus** numbered `_000.wmo`, `_001.wmo`…; ship
  all of them or the building loads with holes.
- **Copying all extracted files instead of just the changed map.** Output names are 4-digit zero-padded
  (`0700*`); copy only that map's files so you don't clobber other maps with stale data — and so the copy is
  fast.
- **Case sensitivity on Linux servers.** `Map.dbc` `Directory`, folder names, and `.wmo`/`.blp` paths must
  match case exactly on Linux. Windows forgives this; your production Linux box won't.
- **Forgetting a graveyard on a new map.** Die there with no `graveyard_zone` link and you respawn at `0,0,0`
  or get stuck on a release loop. The `custom-zone.sql` adds one.

---

## FAQ

**Q: Do I have to re-extract the *entire* game every time I move one tree?**
A: No. Restrict `mmaps_generator` to your one map id (the slow step), and copy only that map's `<MMMM>*`
output files. A single-map iteration is minutes; the full set is hours. Use
[15-world-editing-reextract.ps1](files/15-world-editing-reextract.ps1).

**Q: Players still fall through even though I copied vmaps — what now?**
A: Three checks: (1) you copied to the worldserver's *actual* `data\vmaps\` (not a stale second copy); (2) you
**restarted** worldserver (collision isn't reloadable); (3) the files are for the right map id — confirm the
`<MMMM>` prefix matches. Then `.worldcheck` on the spot; it reports whether the server has ground there.

**Q: My zone shows "Unknown" with no music even though I painted the Area ID.**
A: The Area ID is correct *geometrically* but the **`AreaTable.dbc` row that names it** isn't reaching the
client. Make sure the edited `AreaTable.dbc` is inside `DBFilesClient\` in your patch MPQ (client) and copied
to `data\dbc\` (server). A blank `AreaName_lang[enUS]` also reads as "Unknown".

**Q: AzerothCore vs TrinityCore — what actually differs for world editing?**
A: The **extractor tools and DBC formats are identical**. The divergence is in the **server SQL**: AC's
`creature` spawn table uses `id1` (it supports multiple template ids per spawn), TC uses `id`. Graveyard and
`game_tele` tables match. When in doubt, `DESC creature;` on your db. The worked SQL notes this inline.

**Q: Can I edit the world without owning the full WoW client / extracting everything?**
A: Noggit needs real client data to show you the existing world, and the extractors need it to build server
collision. You don't need to extract *everything* — `World\` and `DBFilesClient\` are enough for Noggit — but
you do need a legitimate 3.3.5a client. There's no meaningful shortcut around having the data.

**Q: How do I make a custom *dungeon* instead of an open-world zone?**
A: Build the geometry the same way, but set `Map.dbc` `InstanceType = 1` so each group gets a private copy.
Then bind bosses/encounters and reset logic per [Dungeons & Bosses](#12-dungeons-bosses), and gate access with
[Phasing & Conditions](#13-phasing-conditions). The collision/pathing re-extract step is identical.

**Q: Do I need a `.wdl`? My distant terrain looks like void.**
A: Yes for a polished result. The WDL is the low-res "far mountains" the client shows before a tile streams in.
Have Noggit generate it for the map and ship `World\Maps\<dir>\<dir>.wdl` in the patch. It's optional for
function but expected for looks.

**Q: I changed terrain height — why are existing creatures floating or buried?**
A: Their spawn `position_z` is the old height. After moving terrain, update the `creature`/`gameobject`
`position_z` (or re-place them in Noggit's eyes via SQL). `.worldcheck` prints the new server ground Z under
your feet so you can fix the rows.

---

## Your world-editing checklist

- [ ] Working on a **copy** of extracted client data; pristine backup kept; saving often
- [ ] Noggit Red set up against **3.3.5a** data with my edited DBCs visible
- [ ] Terrain sculpted (raise/lower → flatten pads → **smooth**), textures within the **4-layer/chunk** cap
- [ ] M2 doodads + WMOs placed; water set; **Area IDs painted** so the zone has a name + music
- [ ] **Holes** cut where an interior/cave replaces terrain
- [ ] Edited ADTs (+ any custom WMO/M2/BLP/DBC) **packed into the patch MPQ** at the correct `World\…` path
- [ ] Patch in the client `Data\` (or staged for the launcher) — terrain **renders** in game
- [ ] **Re-extracted maps + vmaps + vmap4assembler + mmaps** for the edited map id, copied to the server, worldserver restarted
- [ ] For a **new map/zone:** Map.dbc + AreaTable.dbc + WDT (+ WorldMap DBCs) shipped; `custom-zone.sql` applied (tele + graveyard)
- [ ] **Verified in game with `.worldcheck`:** correct Map/Zone/XYZ, collision OK (no fall-through), an NPC can path

---

## ✅ You learned

- The world's **four building blocks** — **ADT** terrain tiles (64×64 grid, 16×16 chunks, 4 textures each),
  **WMO** buildings, **M2** doodads, and the **WDT/WDL** that say which tiles exist — and where each lives.
- The **complete Noggit tool list** — raise/lower, flatten, smooth, vertex tint, texture paint (and the hard
  4-layer cap), ground effects, M2 and WMO placement, water, **Area-ID assignment**, holes, impassable flags
  — each with what it does and why.
- The full **client pipeline**: save ADTs → pack into `patch-MOD.MPQ` under `World\Maps\` (with DBCs for
  custom maps) → deliver to players.
- The **critical server step**: re-extract **maps / vmaps / vmap4assembler / mmaps** or players fall through
  and NPCs freeze — identical tool names on AzerothCore and TrinityCore.
- How to build **custom zones** (Level 1: new Area ID; Level 2: new Map.dbc + AreaTable.dbc + WDT + server
  glue) and how to **author WMO buildings** (groups + portals) in WoW Blender Studio.
- A **safe first project** plus a **complete "Lakeside Rest" walkthrough** (sculpt → DBC → paint → pack →
  re-extract → SQL → verify) ending in a specific in-game result.
- The **exact extractor invocations** and flags, the `<MMMM>` zero-padded output naming, and the one-shot
  [re-extract script](files/15-world-editing-reextract.ps1) for fast single-map iteration.
- A full **troubleshooting table, common-mistakes list, and FAQ** for the ways world edits actually break —
  fall-through, frozen NPCs, "Unknown" zones, DBC-on-one-side, and `.reload`-won't-help collision.
- The **tools + links**, downloadable **SQL + Lua + PS1**, and a way to **verify** every edit with
  `.worldcheck`.

Next: [The Module Ecosystem](#16-modules) — bolt on huge, polished features in minutes.
