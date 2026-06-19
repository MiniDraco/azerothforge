<!-- pass2-complete -->
# Textures & BLP / MPQ Basics

Every pixel you have ever seen in World of Warcraft — a sword icon, a murloc's skin, the login screen,
the gold lettering on a tabard — is a **`.blp` file at a fixed path inside an MPQ archive.** This lesson
is the *complete* entry point to client-side art: what BLP is, how MPQs store and override files, how to
convert PNG ⇄ BLP, how to build your own `patch-<X>.MPQ`, and how the client decides which version of a
texture to actually show.

![From PNG to pixels: find the .blp path, extract to PNG, paint it, convert back to BLP, pack into a patch MPQ; the client reads patches top-down and the highest-letter patch with that path wins](assets/02-texture.svg)

> **The one idea behind everything:** a texture is a `.blp` at a *fixed internal path*. If your patch MPQ
> contains a `.blp` at that **same path** and your patch **loads later** than the original, **yours wins.**
> That single fact is the whole game. Everything below is the plumbing around it.

**What you'll build:** a recolored creature skin shipped as `patch-MOD.MPQ` (green murloc → blue), then the
optional *variant* that recolors only one special NPC.
**What you need:** wow.export + a BLP↔PNG tool + an MPQ editor + any image editor (all from
[Engine Setup](#01-engine) / *Install the Toolkit*).
**Time:** ~25 minutes for the global reskin; +20 for the variant.

⬇ Grab the drop-in layout to follow along: [02-texture-example.txt](files/02-texture-example.txt)

> 💡 This lesson is **100% client-side** until the optional variant at the end. No server, no SQL, no C++ —
> textures live in the *client's* `Data\` folder. That's why a reskin works even on a vanilla offline client.

---

## 1. What a BLP actually is

**BLP** ("Blizzard Picture") is Blizzard's own texture container. It is *not* a generic image format — it's
built so the GPU can read it with zero conversion: pre-compressed, with a full **mipmap** chain baked in.
3.3.5 uses the **BLP2** variant. Knowing the fields matters because the *wrong* settings render as a purple
checkerboard or a blurry mess.

| BLP field | What it controls | Why / example |
|---|---|---|
| **Magic** (`BLP2`) | identifies the format/version | WotLK is always `BLP2`; `BLP1` is vanilla/TBC-era |
| **Compression / type** | how pixels are stored | `0` = JPEG (rare), `1` = palette/uncompressed, `2` = DXT (most art) |
| **Alpha depth** | bits of transparency | `0` opaque, `1` cutout (DXT1), `4`/`8` smooth alpha (DXT3/DXT5) — icons need 8 |
| **Alpha type / encoding** | DXT variant of the alpha | picks DXT1 vs DXT3 vs DXT5 under the hood |
| **Has mipmaps** | whether the mip chain is stored | `1` for in-world art (no shimmer at distance); often `0` for UI |
| **Width × Height** | image size | **must be powers of two** (2,4,…256,512,1024); non-2ⁿ corrupts |
| **Mip offsets / sizes** | location of each smaller copy | 16 slots: 256→128→…→1; the GPU picks one by distance |
| **Palette** (palette type only) | 256-color table | legacy/UI; DXT art ignores it |

### The three DXT modes you'll choose between
| Mode | Alpha | Use it for | Example |
|---|---|---|---|
| **DXT1** | 1-bit (on/off) or none | opaque skins, terrain, fully-solid art | a creature body texture with no see-through bits |
| **DXT3** | 4-bit sharp alpha | hard-edged transparency | a chain-link fence, sharp cutouts |
| **DXT5** | 8-bit smooth alpha | **anything with soft edges** — icons, glows, UI | a spell icon with a feathered border |

> 💡 **Safe default:** when in doubt, export **DXT5**. It carries full alpha and never under-represents
> transparency. DXT1 is smaller but will hard-edge or drop your alpha.

> ⚠️ **Mipmaps are not optional for world art.** A `.blp` with no mip chain will *shimmer/sparkle* as you
> move. Always generate mips for textures that appear on models or terrain; UI elements drawn at fixed size
> can skip them.

### Why BLP instead of just shipping PNGs?
WoW never loads a PNG. The client expects exactly the BLP layout above so it can hand the bytes to the GPU
**without decoding**: DXT blocks are a format graphics cards understand natively, and the mip chain is
pre-built so there's nothing to compute at runtime. A PNG would have to be decompressed, re-compressed, and
mipped on the CPU every load — slow, and the 3.3.5 client simply doesn't have the code path. So PNG is only
ever your *editing* format; the build step's whole job is the PNG → BLP conversion.

### Texture sizes you'll actually use
| Asset | Typical size | DXT | Mips |
|---|---|---|---|
| Spell/item **icon** | 64×64 | DXT5 | no |
| Creature **skin** | 256×256 or 512×512 | DXT1 (opaque) / DXT5 (alpha) | yes |
| Player body skin | 256×256 | DXT1 | yes |
| **Loading screen** | 1024×768 (stored as 1024×1024) | DXT5 | no |
| Terrain **tile** | 256×256 | DXT1 | yes |
| UI frame / button | varies, but each dimension **must** be 2ⁿ | DXT5 | no |

> 💡 **Match the original's size when reskinning.** Going *bigger* than the source is the cheapest "HD" win,
> but it must still be a power of two and the model's UVs won't move — you're just adding detail inside the
> same layout.

---

## 2. What an MPQ is and how override works

**MPQ** ("Mo'PaQ", Mike O'Brien Pack) is Blizzard's archive format — a virtual filesystem. Each file inside
is keyed by an **internal path** like `Creature\Murloc\MurlocSkinGreen.blp`. The client doesn't care which
*archive* a file lives in; it cares about the **path** and the **load order**.

When the client needs `Creature\Murloc\MurlocSkinGreen.blp`, it walks every loaded MPQ in order and uses the
**first (highest-priority) one that contains that path.** Ship a patch that loads *later* with that same
path, and your file shadows the original. You never edit the base game files — you **override** them.

### The base MPQs in a 3.3.5a `Data\` folder
| Archive | Holds | Notes |
|---|---|---|
| `common.MPQ`, `common-2.MPQ` | core vanilla art, models, DBCs | the foundation |
| `expansion.MPQ` | TBC content | Outland, blood elves, etc. |
| `lichking.MPQ` | WotLK content | Northrend, DKs, etc. |
| `patch.MPQ`, `patch-2.MPQ`, `patch-3.MPQ` | official cumulative patches | **load after** the above |
| `Data\<locale>\` (e.g. `enUS`) | locale text + locale patches | `locale-enUS.MPQ`, `patch-enUS.MPQ`, … |

### Patch load order — the rule you'll exploit
Inside `Data\`, lettered patches load **alphabetically/by number, later wins.** Custom mods conventionally
use **high letters** so they sit on top:

| Pattern | Loads | Use for |
|---|---|---|
| `patch.MPQ` → `patch-3.MPQ` | first | official base patches — don't touch |
| `patch-4.MPQ` … `patch-9.MPQ` | after numbers | some custom servers' content |
| `patch-A.MPQ` … `patch-W.MPQ` | after numbers, alphabetical | spell packs, model packs (HD packs often use `patch-W`) |
| **`patch-Z.MPQ`** | **last** | **your mod — guaranteed to win every path conflict** |
| `Data\<locale>\patch-<locale>-Z.MPQ` | last, in locale | overrides that must beat locale patches (some DBCs/text) |

> 💡 **Pick the highest unused letter.** If an HD pack already uses `patch-W`, ship yours as `patch-X` or
> `patch-Z` so it loads *after* and overrides it where paths collide. Conflicts are resolved silently — the
> later patch just wins, no error.

> ⚠️ Some files (notably certain DBCs and locale text) are loaded from the **locale subfolder**
> (`Data\enUS\`). If a `DBFilesClient\*.dbc` override "won't take," put your patch in the locale folder as
> `patch-enUS-Z.MPQ` instead of (or in addition to) `Data\patch-Z.MPQ`. More on locale handling in
> [Localization](#35-localization).

### How a single file is found inside an MPQ (so the override makes sense)
An MPQ doesn't store filenames in a flat list it scans. It hashes your requested path into a **hash table**
that points at a **block table** entry holding the file's compressed offset and size. That's why lookups are
instant regardless of archive size — and why the *path string must match exactly*, including case folding and
backslashes. The client computes the same hash for `Creature\Murloc\MurlocSkinGreen.blp` every time; if your
patch hashes a file to that slot and loads later, the engine resolves the path to *your* bytes. Get one
character wrong and it hashes to a different slot — your file is simply never found, and the original wins.

| MPQ version | Used by | Notes |
|---|---|---|
| **v1** | WoW 3.3.5a (WotLK) | the version your patch **must** be — MPQ Editor's `new v1` |
| v2 | TBC-era large archives | not needed for custom WotLK patches |
| v3 / v4 | Cataclysm+ | newer clients only — a v3/v4 patch won't load in 3.3.5 |

> ⚠️ **Always create your patch as MPQ v1.** A v2+ archive may open in your editor but the 3.3.5 client will
> ignore or fail to read it. The packer script forces `v1` for you.

### The hidden internal files inside every MPQ
An MPQ stores a few special, parenthesized "files" alongside your art. You rarely edit them, but knowing they
exist explains two very common "my patch is fine but nothing loads" mysteries.

| Internal file | What it is | Why it matters to you |
|---|---|---|
| `(listfile)` | a plain-text list of every internal path in the archive | The client looks files up **by hash, not by name**, so the *game* doesn't strictly need it — but **your MPQ editor does** to display contents. Add files via the editor (or the packer script) and the listfile is maintained for you. Hand-built archives with a missing/stale listfile show "empty" in tools and are hard to debug. |
| `(attributes)` | optional CRC/timestamp metadata per file | Safe to ignore; some editors add it. Not required by 3.3.5. |
| `(signature)` | optional digital signature block | Official patches have one; your custom patch does **not** need it. |
| `(user data)` header | a small pre-archive header some MPQs carry | Leave default; the packer writes a plain v1 header. |

> 💡 **If MPQ Editor shows your archive as empty but the file size is large,** the `(listfile)` is missing or
> stale. Re-add the files through the editor (which rewrites the listfile) rather than copying blocks in
> raw. The `build.ps1` / `02-texture-pack-mpq.bat` path always writes a valid listfile, so prefer it.

> ⚠️ **There is no per-file "delete" in an override.** A patch can only *add or replace* a path — you cannot
> use a patch to make the client stop loading a base file. To "remove" art, replace it with a transparent /
> blank BLP at the same path.

📸 *Screenshot slot: your `World of Warcraft\Data` folder showing the base MPQs plus your `patch-Z.MPQ` → save as assets/shots/02-texture-datafolder.png*

---

## 3. Where textures actually live (the path map)

Textures are organized by **purpose** inside the archives. Knowing these top-level folders means you can
guess where almost anything lives — and where to mirror your override.

| Internal folder | Contains | Example path |
|---|---|---|
| `Creature\` | NPC/monster skins (per creature family) | `Creature\Murloc\MurlocSkinGreen.blp` |
| `Character\` | player race/gender body & face skins | `Character\Human\Male\HumanMaleSkin00_00.blp` |
| `Item\` | held/worn item textures & inventory skins | `Item\ObjectComponents\Weapon\Sword_2H_Claymore_A_01.blp` |
| `Interface\Icons\` | **all spell/item icons** | `Interface\Icons\INV_Sword_04.blp` |
| `Interface\` (rest) | UI frames, buttons, login screen, minimap art | `Interface\Glues\LoadingScreens\LoadingScreenWoW.blp` |
| `World\` | terrain, doodads, buildings, water | `World\Generic\PassiveDoodads\…\rock01.blp` |
| `Spells\` | spell visual textures (beams, glows) | `Spells\Fire_Nova.blp` |
| `Tileset\` | ground/terrain tiles per zone | `Tileset\Elwynn\ElwynnGrass.blp` |
| `Environments\` | sky, fog, sun/moon | `Environments\Stars\HellfireSky.blp` |
| **`DBFilesClient\`** | the client-side **DBC** tables (not textures, but ride in the same MPQ) | `DBFilesClient\CreatureDisplayInfo.dbc` |

> 💡 The single most useful tab in **wow.export** is **Textures**: search a keyword (`murloc`, `sword`,
> `loadingscreen`), preview, and **copy the full internal path**. That path is the target your override must
> match *exactly*, backslashes and all.

> ⚠️ **`DBFilesClient\` is how art connects to gameplay.** The textures themselves are dumb image files —
> what *uses* `MurlocSkinGreen.blp` is a row in `CreatureDisplayInfo.dbc` pointing at it. That's the bridge
> to the variant at the end of this lesson and to [Items](#03-item) and [Custom Creature](#04-creature).

---

## 4. The end-to-end reskin (global)

This is the canonical "hello world" of WoW art. Follow the example layout in
[02-texture-example.txt](files/02-texture-example.txt).

### Step 1 — Find the path
Open **wow.export → Textures**, search `murloc`, click a result, and copy the full path:
```
Creature\Murloc\MurlocSkinGreen.blp
```
> 💡 Not sure which texture a model uses? Load the model in wow.export's **Models** tab — it lists *every*
> texture the model references, with paths. The [WoTLK Modding Wiki](https://wotlkdev.github.io/wiki/) also
> documents path conventions.

📸 *Screenshot slot: wow.export Textures tab with "murloc" searched and a skin selected → save as assets/shots/02-texture-wowexport.png*

### Step 2 — Extract to PNG (your canvas)
You want the original as a starting point — correct size and UV layout.
- **wow.export:** select texture → **Export → PNG**, or
- **BLPConverter:** drag the `.blp` onto the exe → you get a `.png`.

The PNG looks like a flattened, stretched "skin" — that's the texture *unwrapped* so it maps onto the 3D
model. Paint inside the existing shapes and they'll land in the right place on the model.

### Step 3 — Repaint it
Open it in **GIMP / Photoshop / Krita**. Three rules keep it working:
1. **Keep the dimensions** (e.g. 256×256 — always a power of two).
2. **Paint inside the existing shapes** — the layout maps to the model.
3. **Save as PNG** (we convert to BLP next).

Fastest dramatic result: select all → **Hue −120°** → green becomes blue.

📸 *Screenshot slot: the extracted MurlocSkinGreen.png open in your editor → save as assets/shots/02-texture-canvas.png*

### Step 4 — Mirror the path in the ModKit
Put your PNG under `20-source/textures/`, mirroring the **exact** WoW path, with `.png`:
```
20-source/textures/Creature/Murloc/MurlocSkinGreen.png
```

### Step 5 — Convert PNG → BLP and pack
The ModKit's `build.ps1` automates this. To do it by hand (and understand each stage), use the standalone
helper [02-texture-convert.ps1](files/02-texture-convert.ps1):
```powershell
# preview the internal paths that will be packed
powershell -ExecutionPolicy Bypass -File 02-texture-convert.ps1 -Mode list   -In .\20-source\textures
# convert every PNG to BLP (DXT5)
powershell -ExecutionPolicy Bypass -File 02-texture-convert.ps1 -Mode png2blp -In .\20-source\textures -Format DXT5
```
Then pack the `.blp` files into a patch MPQ with [02-texture-pack-mpq.bat](files/02-texture-pack-mpq.bat)
(wraps MPQ Editor's CLI):
```bat
02-texture-pack-mpq.bat  "00-tools\MPQEditor\MPQEditor.exe"  .\20-source\textures  patch-Z.MPQ
```
…or just run the ModKit build, which does convert + pack + deploy in one shot:
```powershell
powershell -ExecutionPolicy Bypass -File build.ps1
```

![One command turns 20-source into a client MPQ and server files](assets/build-pipeline.svg)

> ⚠️ See **"no BLP tool set"**? Open `build.ps1` (or the helper) and point `$BlpConverter` at your BLP↔PNG
> exe (BLPConverter from `00-tools`), then run again.

### Step 6 — Deploy and see it
Drop `patch-Z.MPQ` into `World of Warcraft\Data\` and launch. Find a green murloc — it's **blue.** Because
every murloc shares that texture, they *all* change: this is a **global** reskin.

📸 *Screenshot slot: before/after of the murloc in game → save as assets/shots/02-texture-result.png*

> 💡 Use a **4GB-patched `Wow.exe`** (see [Engine Setup](#01-engine)). Large custom patches can push the
> 32-bit client past its default memory ceiling and crash on load without the LAA patch.

---

## 5. Make it a *variant* (only your NPC) — optional

A global reskin recolors everything sharing the texture. To give **one unique NPC** the skin, it needs its
own **DisplayID** in `CreatureDisplayInfo.dbc`, and the server must know that DisplayID exists.

1. Save the new skin under a **new** name (`MurlocSkinBlue.blp`) in your patch MPQ.
2. In **WDBX Editor**, open `CreatureDisplayInfo.dbc`, **duplicate** the murloc's row, point its
   `TextureVariation0` column at `MurlocSkinBlue`, and note the new **ID** (the DisplayID).
3. Put the edited `.dbc` in your patch MPQ at `DBFilesClient\CreatureDisplayInfo.dbc` (the ModKit places it
   in the client MPQ **and** the server deploy).
4. Server-side, point a creature at that DisplayID with
   [02-texture-displayid-variant.sql](files/02-texture-displayid-variant.sql).

### The DBC fields that matter for a reskin
These are the real column order in `CreatureDisplayInfo.dbc` (build 12340). WDBX shows them by name; some
exporters show only `Field_N` indices, so the index is given too.

| DBC / column (index) | Role | Why / example |
|---|---|---|
| `CreatureDisplayInfo.dbc` → `ID` (0) | the **DisplayID** | the number SQL/creatures reference; this is what you set to `600000` |
| `…ModelID` (1) | row id into `CreatureModelData.dbc` (which `.m2` model) | the shape; keep the murloc model, change only the skin |
| `…SoundID` (2) | row into `CreatureSoundData.dbc` | leave = source row's value so your variant keeps murloc sounds |
| `…ExtendedDisplayInfoID` (3) | for *equippable* player-style display (`CreatureDisplayInfoExtra`) | **0** for simple creatures; non-zero is for humanoid "NPC wearing gear" displays |
| `…CreatureModelScale` (4) | size multiplier baked into the display | `1.0` normal; bump to `1.2` to make your variant stand out |
| `…CreatureModelAlpha` (5) | 0–255 opacity | 255 = solid; lower it for a ghostly variant |
| `…TextureVariation0/1/2` (6/7/8) | the skin `.blp` **name stems** (no path, no extension) | set field 6 (`TextureVariation0`) to `MurlocSkinBlue`; the client builds `Creature\Murloc\` + name + `.blp` |
| `…PortraitTextureName` (9) | optional custom portrait BLP stem | usually blank — the game renders the model for the portrait |
| `…BloodLevel` / `BloodID` (10/11) | blood splatter set | leave at source value |
| `…NPCSoundID` (12) | row into `NPCSounds.dbc` (greeting/aggro VO) | leave at source value |
| `…ParticleColorID` (13) | tints model particle effects | 0 = default |
| `…CreatureGeosetData` (14) | bitmask toggling model geosets (helmets, fins, etc.) | 0 = the model's default geosets |
| `…ObjectEffectPackageID` (15) | attached visual effect package | 0 for a plain reskin |
| `CreatureModelData.dbc` → `ModelName` | the `.m2`/`.mdx` path | confirms which folder (`Creature\Murloc\`) the texture stems resolve under |
| `CreatureModelData.dbc` → `TextureVariationFolderName` (display style) | the family's skin folder convention | this is *why* `TextureVariation0` can be a bare stem — the folder comes from the model row |

> ⚠️ **`TextureVariation0` is a name, not a path.** Writing `Creature\Murloc\MurlocSkinBlue.blp` (with path or
> extension) makes the client build a *double* path and fail. Write exactly `MurlocSkinBlue`. The folder and
> `.blp` are supplied by the model's `CreatureModelData` row.

> 💡 **Editing a DBC needs the right Locale + Build in WDBX** (`enUS`, build `12340`). A wrong build can
> mis-parse columns so your row's fields land in the wrong place — the classic "I edited the skin but the
> *scale* changed" symptom.

### AzerothCore vs TrinityCore: pointing a creature at a DisplayID
| Core / version | Mechanism | Exact columns | Reload command |
|---|---|---|---|
| **AzerothCore (all)** | `creature_template_model` | `CreatureID`, `Idx`, `CreatureDisplayID`, `DisplayScale`, `Probability`, `VerifiedBuild` | `.reload creature_template_model` |
| **TrinityCore 3.3.5 (modern)** | `creature_template_model` (same schema) | identical to AC above | `.reload creature_template_model` |
| **Old TrinityCore (pre-2019)** | `creature_template.modelid1..4` | put the DisplayID in `modelid1`; `modelid2..4` = 0 or alt skins | `.reload creature_template` |

> 💡 Both cores read the **same** `CreatureDisplayInfo.dbc` on the client. The *only* difference is the
> server table you write the DisplayID into. The SQL file handles both.

> 💡 **`Idx` must be unique per `CreatureID`** and **`Probability` values are relative weights**, not
> percentages — one row at `Probability = 1` always wins; two rows at `1` and `3` pick the second 75% of the
> time. For a fixed variant use a single row with `Probability = 1`.

> ⚠️ **`.reload` is enough for these tables — no core restart.** What *does* need a client relaunch is the DBC
> change (the client only reads DBCs at startup). So: SQL change = `.reload`; DBC/BLP change = restart the
> game client. Mixing this up is the #1 "I changed it but nothing happened" trap.

> ⚠️ The client and server must agree on the **DisplayID number.** If the DBC says `600000` but the SQL says
> `600001`, the creature shows a question mark or the default skin. Edit the DBC first, *then* copy its ID
> into the SQL.

> 💡 **Custom ID ranges (avoid collisions with real Blizzard ids):** `CreatureDisplayInfo` ships up to
> ~30000, so custom DisplayIDs at **≥ 600000** are safe. `creature_template` Blizzard entries go up to
> ~60000; custom creatures conventionally start at **≥ 100000** (AC reserves some bands — check your fork's
> docs). `DisplayScale`/`Probability` are stored unsigned; never write a negative value.

This is the bridge to server-side content — exactly how custom items ([Items](#03-item)) and creatures
([Custom Creature](#04-creature)) wire art to gameplay.

### Worked example — "one blue murloc" carried all the way through
Section 4 already walked the *global* reskin end to end. Here is the harder *variant* path as one coherent
run with concrete ids, every command in order, and the exact in-game result. Full copy-paste version:
[02-texture-variant-walkthrough.txt](files/02-texture-variant-walkthrough.txt).

**Ids agreed up front (client and server must match):** new BLP `MurlocSkinBlue.blp`, new DisplayID `600000`,
new creature entry `190000`, source murloc to clone `1234`.

1. **Extract** `Creature\Murloc\MurlocSkinGreen.blp` → PNG (wow.export → Textures → Export PNG).
2. **Recolor** (Hue −120°), keep 256×256, save as a **new** name into the ModKit:
   `20-source/textures/Creature/Murloc/MurlocSkinBlue.png`.
3. **Convert** with mips: `02-texture-convert.ps1 -Mode png2blp -In .\20-source\textures -Format DXT5`.
4. **Edit the DBC** in WDBX (Locale `enUS`, Build `12340`): copy the green murloc's row, set the new row's
   `ID = 600000` and `TextureVariation0 = MurlocSkinBlue` (bare stem, no path), keep its `ModelID`. Save to
   `20-source/dbc/DBFilesClient/CreatureDisplayInfo.dbc`. **Ship the whole DBC**, not just your row — the
   client replaces the entire file, so it must still contain every original row plus yours.
5. **Pack** both into the client patch:
   `02-texture-pack-mpq.bat "00-tools\MPQEditor\MPQEditor.exe" .\20-source patch-Z.MPQ`, then copy
   `patch-Z.MPQ` → `World of Warcraft\Data\` (add `Data\enUS\patch-enUS-Z.MPQ` if the DBC won't take).
6. **Server**: run [02-texture-displayid-variant.sql](files/02-texture-displayid-variant.sql) with
   `@ENTRY=190000`, `@NEW_DISPLAY=600000`, `@SOURCE_ENTRY=1234`, then in-game:
   `.reload creature_template` and `.reload creature_template_model`.
7. **Restart the game client** (DBCs only load at startup), log in, run `.npc add 190000`.

**Expected result:** a single blue **"Cerulean Murloc"** spawns at your feet; every other murloc in the world
is still green. A green/grey/question-mark result means a DisplayID mismatch or the DBC didn't load — go to
*Troubleshooting* below, or see [Debugging](#19-debugging) for reading client error logs. To layer particle
or animation effects on top of the reskin, see [Animations & FX](#36-animations-fx).

---

## 6. Beyond reskins — other things you can do with textures

| Trick | What it does | Example |
|---|---|---|
| **Custom spell/item icons** | drop a 64×64 DXT5 BLP under `Interface\Icons\` | give a custom item ([Items](#03-item)) a unique icon |
| **Loading screens** | override `Interface\Glues\LoadingScreens\*.blp` | branded loading art for your realm |
| **Login/character screen** | override `Interface\Glues\…` BLPs | a custom logo on the menu ([UI & Addons](#17-ui-addons)) |
| **Minimap / map art** | override `Interface\WorldMap\` BLPs | custom zone maps for [World Editing](#15-world-editing) |
| **Tileset reskins** | recolor `Tileset\<zone>\*.blp` | turn a forest autumnal — affects whole zones |
| **HD texture packs** | bulk-replace base art at 2×/4× resolution | the "very HD" remaster route (often `patch-W`) |
| **Brand-new texture for a new model** | ship a `.blp` at a brand-new path the model references | full custom creature/item art |

> 💡 Icons are the easiest win after a reskin: a 64×64 DXT5 BLP at the right `Interface\Icons\` path gives any
> custom item or spell a one-of-a-kind look with zero modeling. Full step-by-step (no DBC, no SQL):
> [02-texture-custom-icon.txt](files/02-texture-custom-icon.txt).

---

## Tools

| Tool | What it does | Where to get it |
|---|---|---|
| **wow.export** | browse/preview/export textures, models, DBCs from MPQs; copy internal paths | github.com/Kruithne/wow.export |
| **BLPConverter** | batch BLP ⇄ PNG, choose DXT1/3/5; the workhorse converter | ModKit `00-tools\` / WoWDev community |
| **BLP2PNG / PNG2BLP** | simple drag-and-drop single-direction converters | ModKit `00-tools\` |
| **Ladik's MPQ Editor** | create/open/add-to MPQ archives; has a `/console` CLI | zezula.net |
| **WinMPQ** | classic GUI MPQ editor | older but reliable for v1 archives |
| **WDBX Editor** | edit `.dbc` tables (CreatureDisplayInfo, ItemDisplayInfo, …) | github.com/WowDevTools/WDBX-Editor |
| **GIMP / Photoshop / Krita / Paint.NET** | paint the PNG | gimp.org / etc. (Paint.NET has a BLP plugin) |
| **StormLib + mpyq** | read/extract MPQs from scripts (Linux/WSL) | github.com/ladislav-zezula/StormLib / `pip install mpyq` |
| **DXVK** | not a texture tool, but lets the old DX9 client push big HD packs smoothly | github.com/doitsujin/dxvk |

---

## Things to try

- **Bulk-extract a folder** of base art with [02-texture-extract-base.sh](files/02-texture-extract-base.sh)
  (Linux/WSL via StormLib/mpyq), convert all to PNG, and browse a whole creature family at once.
- **Swap DXT modes** on the *same* PNG: export it as DXT1 and DXT5, pack both at different paths, and compare
  the alpha edges in-game — you'll *see* why DXT5 is the safe default.
- **Break a texture on purpose:** ship a 200×200 (non-power-of-two) BLP and watch it corrupt — proves the 2ⁿ
  rule. The helper script even warns you before you do it.
- **Test load-order yourself:** put one blue murloc in `patch-Y.MPQ` and a red one at the *same path* in
  `patch-Z.MPQ`. The murloc is red, because `Z` loads last and wins.
- **Reskin a spell icon** for a custom item: drop a 64×64 DXT5 BLP under `Interface\Icons\` and reference it
  from your item ([Items](#03-item)).
- **Make a loading screen** for your realm by overriding `Interface\Glues\LoadingScreens\LoadingScreenWoW.blp`.
- **HD a single tile:** double-resolution one `Tileset\` BLP and walk the zone to see the difference up close.

---

## Troubleshooting / if it didn't work

| Symptom | Likely cause | Fix |
|---|---|---|
| Nothing changed in game | PNG/BLP internal path ≠ the real `.blp` path | recheck Step 1/4 — exact name, backslashes, case; copy the path straight from wow.export |
| Texture still original, path looks right | another patch with a **higher letter** already owns that path | bump your patch to a later letter (`patch-Z`); test with the load-order experiment |
| MPQ Editor shows the archive **empty** | missing/stale `(listfile)` (raw block copy) | re-add files through the editor or `02-texture-pack-mpq.bat`, which rebuilds the listfile |
| Purple/black checkerboard | missing BLP, wrong path, or **non-power-of-two** size | confirm it's in the MPQ at the right path and every dimension is 2ⁿ (64,128,256…) |
| Texture shimmers/sparkles at distance | no mipmap chain | re-export the BLP **with** mips (world/terrain art needs them) |
| Alpha edges hard/jagged or transparency dropped | exported **DXT1** | re-export **DXT5** (full 8-bit alpha) |
| Icon/UI looks slightly soft | shipped mips on a fixed-size UI element | re-export the icon **without** mips |
| DBC change ignored | client read it from the **locale** folder, not `Data\` | also ship `Data\enUS\patch-enUS-Z.MPQ`; restart the client |
| DBC edited but the **scale/blood** changed instead of the skin | wrong **Build/Locale** in WDBX mis-parsed columns | re-open the DBC as `enUS` / build `12340` and edit `TextureVariation0` only |
| Variant shows **default/green** skin | `MurlocSkinBlue.blp` not in the patch, or `TextureVariation0` written as a path | put the BLP in the MPQ; set the field to the bare stem `MurlocSkinBlue` |
| Variant shows a **question mark / grey** | DisplayID mismatch between DBC and SQL, or table not reloaded | make DBC `ID` == SQL `@NEW_DISPLAY`; `.reload creature_template_model` |
| SQL change had no effect | you `.reload`-ed but the **client** still has the old DBC | restart the game client — DBCs only load at startup |
| `.reload creature_template_model` errors "unknown table" | old TrinityCore without that table | use the `modelid1..4` fallback block in the SQL file |
| Client crashes loading a big pack | 32-bit client over its memory ceiling | apply the 4GB (LAA) patch to `Wow.exe`; consider DXVK |
| "no BLP tool set" | converter path not configured | point `$BlpConverter` at your converter exe in `build.ps1` / the helper |

---

## Common mistakes & gotchas
- **`.reload` (server) vs restart (client).** SQL tables reload live with `.reload`; **DBC and BLP changes
  require relaunching the game client.** This single confusion causes most "I changed it and nothing happened."
- **The client replaces the *entire* DBC, not your row.** Your `CreatureDisplayInfo.dbc` override must contain
  every original row **plus** your new one. Shipping a DBC with only your row wipes every other creature's display.
- **Client *and* server both need the DisplayID.** The DBC (client) defines the display; `creature_template_model`
  (server) points the creature at it. Edit one and not the other and you get a question mark or the default skin.
- **`TextureVariation0` is a name, not a path.** Write `MurlocSkinBlue`, never `Creature\Murloc\MurlocSkinBlue.blp`.
- **Path strings are hashed exactly** — wrong case, a forward slash, or a typo hashes to a different slot and
  your file is simply never found (the original silently wins). Use backslashes; copy paths from wow.export.
- **Power-of-two only.** 200×200 corrupts; 256×256 is fine. Going bigger for "HD" is fine as long as it stays 2ⁿ.
- **DXT1 silently kills alpha.** If anything is transparent or soft-edged, use DXT5.
- **MPQ must be v1** for 3.3.5 — a v2+ archive opens in your editor but the client ignores it.
- **Higher letter wins, silently.** If an HD pack uses `patch-W`, your `patch-V` loses with no error. Use `patch-Z`.
- **`Probability` is a relative weight, not a percent**, and `DisplayScale`/`Probability` are **unsigned** —
  never write a negative. For a fixed variant, one row at `Probability = 1`.
- **AC vs TC table:** modern AzerothCore *and* modern TrinityCore use `creature_template_model`; only very old
  TrinityCore uses `creature_template.modelid1..4`.
- **You can't "delete" a base file with a patch** — only add/replace. To hide art, override it with a blank/
  transparent BLP at the same path.
- **4GB-patch your `Wow.exe`** before shipping large packs, or it crashes on load ([Engine Setup](#01-engine)).

---

## FAQ

**Q: Do I need a server at all to change a texture?**
A: No. A plain reskin (Section 4) is 100% client-side — drop `patch-Z.MPQ` in `Data\` on *any* 3.3.5 client,
even offline. You only need a server for the *variant* path, where `creature_template_model` ties the new
DisplayID to a creature.

**Q: Will every player see my reskin, or just me?**
A: A client patch only affects *that* client. For everyone to see custom art you must distribute the patch MPQ
to every player (your launcher/updater) — the server cannot push textures. See [Packaging](#18-packaging).

**Q: My DBC edit works for me but not other players. Why?**
A: Same reason — DBCs are client files. Other players still have the base `CreatureDisplayInfo.dbc`, so they
see a question mark or default skin. Everyone needs your patch MPQ. The *server* never reads client DBCs.

**Q: Can I make the texture bigger than the original for an "HD" look?**
A: Yes — that's the cheapest HD win. Keep each dimension a power of two (e.g. 256→512) and paint inside the
same shapes; the model's UVs don't move, you're just adding detail in the same layout. Big bulk packs may
need the 4GB patch + DXVK.

**Q: How do I get a clean `CreatureDisplayInfo.dbc` to edit?**
A: Export it from wow.export (DBC tab) or extract it from `common.MPQ` with MPQ Editor, then open in WDBX as
`enUS` / build `12340`. Always edit a fresh copy and ship the whole file in your patch.

**Q: What DisplayID / creature entry numbers are safe to use?**
A: Custom DisplayIDs at **≥ 600000** avoid Blizzard's range (~30000 max). Custom `creature_template` entries
conventionally start at **≥ 100000** (some AzerothCore forks reserve bands — check your fork). Keep both well
above Blizzard ids so client patches and core updates never collide.

**Q: My icon shows as a grey "?" square. What's wrong?**
A: The BLP name/path under `Interface\Icons\` doesn't match the icon name the item/spell references (it's a
bare stem — no path, no `.blp`), or the icon isn't 64×64. See
[02-texture-custom-icon.txt](files/02-texture-custom-icon.txt) and [Items](#03-item).

**Q: Do I need DXVK?**
A: Not for textures themselves. DXVK helps the old DX9 client stay smooth under big HD packs and reduces
crash risk; it's optional ([Engine Setup](#01-engine)).

---

## ✅ Checklist
- [ ] I can explain BLP2: magic, DXT mode (1/3/5), alpha depth, **power-of-two** size, and **mipmaps**
- [ ] I understand MPQs are a virtual filesystem keyed by **internal path**, resolved by **load order**
- [ ] I know the base MPQs (`common`/`expansion`/`lichking`/`patch-*`) and that **higher-letter patches win**
- [ ] I named my mod `patch-Z.MPQ` (or the highest free letter) so it overrides everything
- [ ] I found a texture's exact path in **wow.export** and copied it backslash-for-backslash
- [ ] I extracted → painted → converted to **DXT5 with mips** → packed → deployed and saw it in game
- [ ] I know where art lives: `Creature\`, `Item\`, `Interface\Icons\`, `World\`, `Tileset\`, `DBFilesClient\`
- [ ] (Optional) I made a **DisplayID variant**: edited `CreatureDisplayInfo.dbc` + wrote `creature_template_model`
- [ ] I know the DBC override may need to ride in `Data\<locale>\patch-<locale>-Z.MPQ`

---

## ✅ You learned
- **BLP2** internals — DXT modes, alpha depth, the power-of-two rule, and why mipmaps matter — so your art
  renders correctly instead of as purple checkers or a shimmering mess.
- **MPQ** as a path-keyed virtual filesystem, and the **client patch load order** where the highest-letter
  patch with a given path wins — the mechanism behind *every* client mod.
- The full **find → extract → paint → convert → pack → deploy** loop, by hand and via `build.ps1`.
- The **path map** of where textures live, and the `DBFilesClient\` bridge from art to gameplay.
- **Global reskin vs DisplayID variant**, including the **AzerothCore vs TrinityCore** server tables.
- The complete **toolset** and a pile of **experiments** to cement it.

Next: [Items](#03-item) — wire a brand-new item to its own icon, model, and display. Related:
[Custom Creature](#04-creature), [UI & Addons](#17-ui-addons), [World Editing](#15-world-editing),
[Packaging](#18-packaging), [Localization](#35-localization), [Debugging](#19-debugging),
[Animations & FX](#36-animations-fx).

**Walkthrough downloads:** [02-texture-variant-walkthrough.txt](files/02-texture-variant-walkthrough.txt)
(the full blue-murloc variant) and [02-texture-custom-icon.txt](files/02-texture-custom-icon.txt) (a custom
spell/item icon with no DBC or SQL).
