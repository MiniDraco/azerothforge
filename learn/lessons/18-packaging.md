<!-- pass2-complete -->
# Packaging & Distribution

You've built content across the last seventeen lessons. Now comes the part that separates a hobby tinker
from a running server: **getting that content to players automatically, and applying it to the realm
cleanly, every single release.** No "download this RAR and extract it into your Data folder" forum posts,
no half-applied SQL that breaks the world DB at 2 a.m. This lesson is the *complete* pipeline — every
command, every file destination, every load-order rule, and a full release checklist — for shipping a
3.3.5a mod through the [Cheeky Launcher](#01-engine) on the client side and a disciplined deploy on the
server side.

⬇ **Downloadable files for this lesson:**
[18-packaging-publish.ps1](files/18-packaging-publish.ps1) (one-shot client release: build → manifest → upload) ·
[18-packaging-deploy.ps1](files/18-packaging-deploy.ps1) (apply the server-deploy folder: sql/lua/dbc) ·
[18-packaging-RELEASE-CHECKLIST.md](files/18-packaging-RELEASE-CHECKLIST.md) (copy into your repo per release) ·
[18-packaging-worked-example.ps1](files/18-packaging-worked-example.ps1) (the full "ship one custom sword" walkthrough, annotated) ·
[18-packaging-rollback.ps1](files/18-packaging-rollback.ps1) (un-ship a bad release — client + server)

![The build pipeline: 20-source flows through build.ps1 into a client patch-MOD.MPQ delivered automatically by the launcher manifest, and a server-deploy folder of sql/lua/dbc that you apply to the realm](assets/build-pipeline.svg)

> **The one idea behind everything here:** *every mod has two halves that travel two different roads.* The
> **client half** (anything a player's game must render — models, textures, DBC, addons) rides in
> `patch-MOD.MPQ` and is **delivered automatically** by the launcher's hash-diff manifest. The **server
> half** (SQL, Lua, server-side DBC) **never leaves your machine** as a download — *you* apply it to the
> realm. Mix these up and you get invisible NPCs, purple textures, or a client `#132` crash. Read
> [Engine Setup](#01-engine) first for where the build tool and launcher live.

> 💡 **One build, two outputs.** You author everything once under `20-source/`, run `build.ps1` once, and it
> sorts your work into the two roads for you: client content → `patch-MOD.MPQ`, server scripts →
> `30-build/server-deploy/`. You never hand-sort files. Your job is to *deliver* and *apply* the two
> outputs — that's this whole lesson.

---

## The two halves — what goes where

This split is the single most important mental model in WoW modding. Get it wrong and nothing works; get it
right and everything is mechanical. Here is the **exhaustive** map of what is client, what is server, and
why.

| Content type | Half | Where it ends up | Why |
|---|---|---|---|
| Textures (`.blp`) | **Client** | `patch-MOD.MPQ` → game `Data\` | the player's GPU renders pixels locally; the server has no idea what a texture looks like |
| Models (`.m2`, `.skin`, `.wmo`, `.adt`) | **Client** | `patch-MOD.MPQ` | geometry is drawn on the player's machine |
| Sounds (`.mp3`, `.wav`, `.ogg`) | **Client** | `patch-MOD.MPQ` | audio plays locally |
| AddOns (`Interface\AddOns\...`) | **Client** | `patch-MOD.MPQ` *or* loose via launcher | client-side Lua/XML UI ([UI & AddOns](#17-ui-addons)) |
| **DBC** (`.dbc` files) | **BOTH** | client copy in `patch-MOD.MPQ`; server copy in `data\dbc\` | DBC is the *shared dictionary* — display IDs, spell visuals, map/area defs. Both sides must agree or you get mismatch crashes (the **double-place rule**) |
| World SQL (creatures, items, quests, loot, gossip, smartAI) | **Server** | run against the **world DB** | the realm decides game logic; the client only renders the result ([Creatures](#04-creature), [Items](#03-item), [Story](#06-story)) |
| Eluna Lua (`.lua`) | **Server** | core's `lua_scripts\` | server-side scripting ([Eluna](#05-lua)) |
| C++ modules | **Server** | compiled into the worldserver | native server code ([Modules](#16-modules), [C++](#20-cpp)) |

> ⚠️ **The double-place rule is the #1 cause of "it works for me but crashes players."** A custom item
> with a new model needs its DBC row in *both* places: the client `patch-MOD.MPQ` (so the player's game can
> draw it) **and** the server's `data\dbc\` (so the realm knows the item is legal). `build.ps1` already
> copies every `.dbc` from `20-source/dbc/` into **both** the client patch *and* `server-deploy/dbc/` — so
> as long as you keep DBC sourced from `20-source/dbc/`, the two copies can never drift.

> 💡 **Why DBC is special.** Everything else is cleanly one-sided: a texture is purely visual (client), a
> creature stat block is purely logic (server). DBC straddles both because it defines *identifiers and
> visuals the engine looks up by ID* — e.g. `CreatureDisplayInfo.dbc` maps a display ID to a model path.
> The server hands the client a display ID; the client looks it up in its DBC. If their DBCs disagree, the
> client looks up an ID that doesn't exist and crashes.

---

## How `build.ps1` produces the two outputs

`build.ps1` (in the ModKit root) reads `20-source/` and writes `30-build/`. You edit its CONFIG block once
for your machine, then just run it. Here is exactly what each stage does:

| Stage | Reads from | Does | Writes to |
|---|---|---|---|
| 1. Textures | `20-source/textures/*.png` | converts PNG → BLP (or stages PNG + warns if no `$BlpConverter` set), preserving the WoW sub-path | `30-build/client-patch/` |
| 2. Pre-laid client files | `20-source/client/` | copies models/addons/etc. already in WoW-path layout | `30-build/client-patch/` |
| 3. DBC | `20-source/dbc/*.dbc` | copies each DBC to the client patch **and** `server-deploy/dbc/` **and** (optional) your dev server's `data\dbc\` | both halves (double-place) |
| 4. Pack MPQ | `30-build/client-patch/` | runs MPQEditor to pack everything into `patch-MOD.MPQ`, then copies it to your game `Data\` (local test) and the launcher's `patches\Data\` | `30-build/patch-MOD.MPQ`, game, launcher |
| 5. Server scripts | `20-source/sql/*.sql`, `20-source/lua/*.lua` | copies them verbatim | `server-deploy/sql/`, `server-deploy/lua/` |

The CONFIG block keys you set once:

| CONFIG key | What it does |
|---|---|
| `$MpqEditor` | path to `MPQEditor.exe` (reused from the `_HD-Tools` set) — packs the patch |
| `$BlpConverter` | PNG→BLP converter exe; blank = copy PNG as-is and warn (set it for real releases) |
| `$GameDataDir` | your local game `Data\` — build drops the MPQ here so you can test instantly (`""` to skip) |
| `$LauncherPatch` | the launcher's `patches\Data` staging folder — build pushes the MPQ here for players (`""` to skip) |
| `$ServerDbcDir` | your dev server's `data\dbc\` — build copies DBC there too (`""` to skip) |
| `$PatchName` | the patch filename (default `patch-MOD.MPQ`) |
| `$LocaleSubdir` | locale folder for locale-specific MPQs (e.g. `enUS`, `enGB`, `ruRU`); blank = build a **global** `Data\` patch that every locale loads. Set it only if you ship locale-specific DBC/Lua text |
| `$BlpFlag` | BLP encoding hint passed to the converter (`DXT1` for opaque icons, `DXT5` for icons with alpha, `RAW`/`A8R8G8B8` for crisp UI art) — wrong flag = blocky icon edges |
| `$KeepPrevMpq` | if `$true`, archives the prior `patch-MOD.MPQ` under a versioned folder before overwriting, so rollback always has a known-good MPQ (see [18-packaging-rollback.ps1](files/18-packaging-rollback.ps1)) |

> 📸 *Screenshot slot: a clean `build.ps1` run showing the green "Packed patch-MOD.MPQ" + "→ launcher patches\Data" lines → save as assets/shots/18-packaging-build-run.png*

---

## Client side: ship the MPQ through the launcher

The Cheeky Launcher is the delivery mechanism. On startup it fetches **`manifest.json`** from your patch
host, compares each listed file's **SHA-256 hash** against the player's local copy, and downloads only the
files whose hash differs. That's it — that's the entire auto-update system. Shipping a mod to every player
is therefore three steps.

### Step 1 — Build (stages the MPQ for the launcher)
Run `build.ps1`. Stage 4 copies `patch-MOD.MPQ` into the launcher's patch staging folder, by default:

```
WoW-Launcher\server-example\patches\Data\patch-MOD.MPQ
```

The `patches\` folder is laid out **as if it were the WoW root** — so an MPQ goes under `patches\Data\`, and
a loose addon would go under `patches\Interface\AddOns\...`. The manifest generator mirrors that sub-path
into the download `path` each player receives.

### Step 2 — Regenerate the manifest
From the launcher's `server-example/` folder, run the generator. Its signature is:

```
node generate-manifest.js <patchesDir> <publicBaseUrl> [clientVersion] [launcherVersion]
```

Concretely:

```powershell
node generate-manifest.js ./patches https://wowlauncher.cheekybugger.net/patches 1.5 1.0.0
```

Each argument, exhaustively:

| Argument | Required | What it does | Example |
|---|---|---|---|
| `<patchesDir>` | yes | folder to scan recursively; every file becomes a manifest entry | `./patches` |
| `<publicBaseUrl>` | yes | the public URL where that `patches/` folder is reachable; each file's `url` is built from it | `https://wowlauncher.cheekybugger.net/patches` |
| `[clientVersion]` | no (default `1.0`) | **your content version — BUMP IT EVERY RELEASE.** Shown to players; lets you track what's live | `1.5` |
| `[launcherVersion]` | no (default `1.0.0`) | the launcher .exe version; only bump when you ship a *new launcher* | `1.0.0` |

The generator walks `patchesDir`, hashes every file with SHA-256, records its size, and writes
`manifest.json`. The resulting manifest has exactly these fields:

| Manifest field | What it is |
|---|---|
| `clientVersion` | your content version (from the arg) |
| `launcherVersion` | launcher .exe version (from the arg) |
| `launcherUrl` | auto-derived download URL for the launcher installer/exe (so players can self-update the launcher) |
| `files[]` | one entry per file found under `patchesDir` |
| `files[].path` | where the file lands inside the player's WoW folder (e.g. `Data/patch-MOD.MPQ`) |
| `files[].size` | byte size (a quick sanity check; `0` means an empty/placeholder file) |
| `files[].sha256` | the hash the launcher compares — **this is what triggers (or skips) a download** |
| `files[].url` | the full public URL the launcher downloads from |

> 💡 **The hash is the whole trick.** Because the launcher compares hashes, an unchanged file is never
> re-downloaded — only the bytes that actually changed go over the wire. This is why you keep **one MPQ per
> release**: if all your content lives in `patch-MOD.MPQ`, a release changes exactly one hash and players
> download exactly one file.

### Step 3 — Upload
Upload the regenerated `manifest.json` **and** the new `patch-MOD.MPQ` (the whole `patches\` folder if in
doubt) to the host behind your `publicBaseUrl`. Order matters slightly: upload the **MPQ first, then the
manifest**, so a player who launches mid-upload never sees a manifest pointing at a file that isn't there
yet.

That's the loop. Players launch → the launcher reads the new manifest → sees `patch-MOD.MPQ`'s hash
changed → downloads just that one file into their `Data\` → Play. This is the same pipeline that ships the
HD packs and the spell pack from the [HD Remaster](#01-engine) work.

> The downloadable [18-packaging-publish.ps1](files/18-packaging-publish.ps1) does all three steps in
> one command (build → regenerate manifest → optional upload). Edit its CONFIG block once.

> 📸 *Screenshot slot: the Cheeky Launcher mid-download showing the patch-MOD.MPQ progress bar before the Play button enables → save as assets/shots/18-packaging-launcher-download.png*

### Patch-letter & load-order etiquette
WoW loads MPQs from the `Data\` folder in a defined order, and **later-loaded archives override earlier
ones**. The base game ships `patch.MPQ`, `patch-2.MPQ`, `patch-3.MPQ`, etc. Custom content must load
*after* those so it wins.

| Naming choice | Effect | Recommendation |
|---|---|---|
| `patch-MOD.MPQ` | letters load after numbers, so `-MOD` (or any letter) overrides numbered base patches | ✅ the ModKit default — clear, sorts late |
| `patch-4.MPQ` | the next free numbered slot | works, but collides if the base or another mod also uses `-4` |
| `patch-Z.MPQ` | loads near the very end of the alphabet | use when you must override *other* custom patches too |
| Two+ custom MPQs | each is a separate hash/download; harder to reason about overrides | ❌ avoid — keep **one MPQ per release** |

> ⚠️ **Don't split your content across many MPQs to "stay organized."** It defeats the hash-diff (more
> files to compare), muddies override order, and makes rollbacks harder. One `patch-MOD.MPQ` per release is
> the rule. Organize *inside* the MPQ with folders, not by spawning more archives.

---

## Server side: apply the deploy folder

The server half is the content players never download — it's the realm-side logic you apply by hand (or via
[18-packaging-deploy.ps1](files/18-packaging-deploy.ps1)). `build.ps1` collects it into
`30-build/server-deploy/` with three subfolders. Here is the **exhaustive** apply-and-reload map:

| Folder | Apply to | Reload / restart | No-restart? |
|---|---|---|---|
| `server-deploy/sql/` | run each `.sql` against the **world DB** (`acore_world` on AzerothCore, `world` on TrinityCore) | `.reload <table>` for each table you changed (e.g. `.reload creature_template`) | ✅ most tables hot-reload — no restart |
| `server-deploy/lua/` | copy each `.lua` into the core's **`lua_scripts/`** | `.reload eluna` | ✅ hot-reloads all Eluna scripts |
| `server-deploy/dbc/` | copy each `.dbc` into the core's **`data/dbc/`** | **RESTART worldserver** | ❌ DBC is read only at boot — there is **no** `.reload` for it |

### What `.reload` can and can't do
`.reload` re-reads a table from the world DB into the running server's memory, so you don't restart for most
content edits. Common targets after a deploy:

| Command | Reloads | Use after editing |
|---|---|---|
| `.reload creature_template` | creature stat/display blueprints | [Creatures](#04-creature) |
| `.reload item_template` | item blueprints | [Items](#03-item) |
| `.reload quest_template` | quest definitions | [Story](#06-story) |
| `.reload creature_loot_template` / `.reload gameobject_loot_template` | loot tables | [Vendors & Loot](#07-vendors-loot) |
| `.reload smart_scripts` | SmartAI scripts | [SmartAI](#08-smartai) |
| `.reload conditions` | conditions rows | [Phasing & Conditions](#13-phasing-conditions) |
| `.reload spell_*` (various) | spell-related tables | [Spells](#09-spells) |
| `.reload npc_vendor` | vendor item lists | [Vendors & Loot](#07-vendors-loot) |
| `.reload gossip_menu` / `.reload npc_text` | gossip menus & text | [Story](#06-story) |
| `.reload locales_*` | localized text tables (item/quest/creature names per locale) | [UI & AddOns](#17-ui-addons) |
| `.reload waypoint_data` | creature movement paths | [SmartAI](#08-smartai) |
| `.reload eluna` | all Eluna Lua scripts | [Eluna](#05-lua) |

> ⚠️ **`.reload` does NOT exist for everything.** New **spawn rows** (`creature`, `gameobject` placement)
> are loaded at startup on most cores — there's no reliable `.reload` for the spawn list, so either add
> spawns in-game (`.npc add`, `.gobject add`) or restart. And **DBC never hot-reloads** — adding a display
> ID or spell visual always needs a worldserver restart. When in doubt, a restart guarantees a clean load.

> 💡 **SQL order matters when scripts depend on each other.** If `02_quest.sql` references a creature
> created by `01_creature.sql`, they must run in that order. The deploy script applies files
> alphabetically, so prefix dependent files `01_`, `02_`, `03_` to control order.

### AzerothCore vs TrinityCore differences
The client half is **identical** for both cores (the MPQ + launcher don't care what core you run). The
server half differs only in names and paths:

| Thing | AzerothCore | TrinityCore |
|---|---|---|
| World DB name | `acore_world` | `world` (or your configured name) |
| Auth/char DB names | `acore_auth`, `acore_characters` | `auth`, `characters` |
| Eluna location | `lua_scripts/` (via **mod-eluna** module) | `lua_scripts/` (Eluna build) |
| `data/dbc/` path | identical — `<bindir>/data/dbc/` | identical — `<bindir>/data/dbc/` |
| `.reload` commands | same families | same families |
| Modules | C++ modules + re-compile | C++ scripts + re-compile |
| Apply SQL the "official" way | drop `.sql` into `modules/<mod>/data/sql/db-world/base/` and let the **DB updater** auto-apply on startup (or run by hand) | `sql/custom/world/` convention, run by hand or via your own loader; no per-module auto-updater |
| Eluna module name | **`mod-eluna`** (added to `modules/`, re-run CMake) | Eluna compiled in via the **`-DSCRIPTS`/Eluna fork** build flags |
| `item_template` cost/quality columns | `Quality`, `BuyPrice`, `SellPrice`, `BuyCount` | same names, same meanings (item_template is largely shared) |
| `npc_vendor` columns | `entry, slot, item, maxcount, incrtime, ExtendedCost` | `entry, slot, item, maxcount, incrtime, ExtendedCost` (matches on modern TC; **older TC builds used `creature_entry`** for the NPC column — check your DB version) |
| World DB updater table | `updates` / `updates_include` tracks applied `.sql` (don't re-run already-applied files) | `updates` table, same idea — both cores hash-track applied migrations |

> 💡 **The "applied SQL" gotcha across cores.** Both cores keep an `updates` table recording which `.sql`
> files they've run (by hash), so they won't double-apply a migration. When you hand-apply your
> `server-deploy/sql/`, you bypass that bookkeeping — which is fine for custom content, but means re-running a
> file *does* re-execute it. That's exactly why every ModKit `.sql` starts with a `DELETE ... WHERE
> entry = <id>` before its `INSERT`: re-running is idempotent and never duplicates rows.

> 📸 *Screenshot slot: the worldserver console after running .reload creature_template showing the "Reloading ... done" line → save as assets/shots/18-packaging-reload-console.png*

---

## Versioning & release hygiene

Treat your mod like a software product, because it is one.

- **Git your source, not your build.** Keep `20-source/` in git — it's the single source of truth. Add
  `30-build/` to `.gitignore`; it's disposable output that `build.ps1` regenerates every time. Never edit
  files in `30-build/` by hand — your changes vanish on the next build.
- **Bump `clientVersion` every release.** It's the human-readable label of what's live and what the
  manifest advertises. A predictable scheme (`1.4` → `1.5`, or `2026.06.06`) makes rollbacks and bug
  reports sane.
- **Only bump `launcherVersion` when the launcher .exe changes** — not for content. Content rides
  `clientVersion`.
- **Commit a filled-in release checklist** (below) per release. It's your paper trail: what shipped, in
  what order, and how to undo it.
- **Back up the world DB before applying SQL** to live ([Backups](#32-backups)). A bad migration is only
  survivable if you can restore.

> 💡 **The mental rhythm:** author in `20-source/` → commit → `build.ps1` → test on the **dev** realm →
> bump `clientVersion` + re-manifest + upload (client) → apply SQL/Lua/DBC to **live** (server) → verify on
> live → commit the checklist. Same dance every time; nothing drifts.

---

## Complete worked example — ship one custom sword, end to end

Abstract pipelines are easy to nod along to and hard to actually execute. Here is **one realistic release
carried all the way through** — a custom sword (entry `90010`) that has a new **icon** (client BLP), a new
**world model + display** (client model + DBC row), a **server `item_template` row**, and a **vendor** that
sells it. Every command in order, with the expected in-game result. The annotated full version is
[18-packaging-worked-example.ps1](files/18-packaging-worked-example.ps1).

**Step 0 — Author once under `20-source/`.** Lay each file in its WoW-path home so `build.ps1` can sort it:

```
20-source/textures/Interface/Icons/INV_Sword_Cheeky.png         # icon (client BLP)
20-source/client/Item/ObjectComponents/Weapon/Sword_Cheeky.m2   # world model (client)
20-source/dbc/ItemDisplayInfo.dbc                               # +1 row id 50000 (BOTH halves)
20-source/sql/01_item_cheeky.sql                               # item_template entry 90010 (server)
20-source/sql/02_vendor_cheeky.sql                            # npc_vendor row (server)
```

The new `ItemDisplayInfo.dbc` row `50000` points `ModelName=Sword_Cheeky.m2`,
`InventoryIcon=INV_Sword_Cheeky`. The SQL sets `item_template.displayid = 50000`. **That display ID is the
hinge of the double-place rule** — it must resolve in *both* the client DBC (to draw) and the server DBC (to
validate). Because the DBC is sourced from `20-source/dbc/`, `build.ps1` copies it to both halves and they
can't drift.

`01_item_cheeky.sql`:

```sql
-- entry 90010 is in a safe custom range (>= 90000); see Items lesson for ranges
DELETE FROM item_template WHERE entry = 90010;
INSERT INTO item_template (entry, class, subclass, name, displayid, Quality,
                           InventoryType, ItemLevel, RequiredLevel, bonding)
VALUES (90010, 2, 7, 'Cheeky Edge', 50000, 4, 13, 80, 70, 1);
-- class 2 = weapon, subclass 7 = 1H sword, InventoryType 13 = one-hand, Quality 4 = epic
```

`02_vendor_cheeky.sql` (AzerothCore column names shown; TrinityCore differs — see the cross-core table below):

```sql
DELETE FROM npc_vendor WHERE entry = 6740 AND item = 90010;  -- 6740 = an existing vendor NPC
INSERT INTO npc_vendor (entry, slot, item, maxcount, incrtime, ExtendedCost)
VALUES (6740, 0, 90010, 0, 0, 0);  -- maxcount 0 = unlimited stock, ExtendedCost 0 = pure gold
```

**Step 1 — Build (both halves at once).**

```powershell
Set-Location 'D:\WoW-ModKit'; .\build.ps1
```

Expected green output: `INV_Sword_Cheeky.png -> .blp`, `ItemDisplayInfo.dbc -> client-patch +
server-deploy/dbc + dev data\dbc`, `Packed patch-MOD.MPQ (1 file changed)`, `-> game Data\ ; -> launcher
patches\Data\`, and the two SQL files copied to `server-deploy/sql/`.

**Step 2 — Test on the DEV realm (never live first).** Apply the SQL to the dev world DB, then because the
DBC changed, **restart the dev worldserver** (DBC has no `.reload`), then in-game:

```
.reload item_template
.reload npc_vendor
.additem 90010
```

Expected in-game result: the sword appears in your bags with the **new icon** and, when equipped/inspected,
the **new model**. Talk to NPC `6740` → "Cheeky Edge" is in its vendor list. **This is the gate.** A purple
icon means the BLP didn't pack or the `InventoryIcon` path is wrong; a missing item means the SQL didn't
apply or `.reload` was skipped; a `#132` on inspect means the DBC/client model is missing on the client.
Fix it on dev — never ship a red dev test.

**Step 3 — Bump version + regenerate the manifest (client half).**

```powershell
Set-Location 'D:\WoW-Launcher\server-example'
node generate-manifest.js ./patches https://wowlauncher.cheekybugger.net/patches 1.6 1.0.0
```

Verify the bump took before you upload:

```powershell
$m = Get-Content .\patches\manifest.json -Raw | ConvertFrom-Json
$m.clientVersion                                                      # -> 1.6
($m.files | ? { $_.path -like '*patch-MOD.MPQ' }).sha256             # -> a NEW hash
($m.files | ? { $_.path -like '*patch-MOD.MPQ' }).size               # -> > 0
```

**Step 4 — Upload, MPQ first then manifest.** Upload `patches\Data\patch-MOD.MPQ`, **then**
`patches\manifest.json`. A player launching mid-upload must never read a manifest that points at an MPQ that
isn't there yet.

**Step 5 — Apply to LIVE (server half), after the client is uploaded.** Back up the live world DB first
(`mysqldump`), apply the same two SQL files, copy `server-deploy/dbc/` → live `data/dbc/`, **restart the
live worldserver** (DBC), and `.reload item_template` / `.reload npc_vendor` if you didn't restart for
another reason.

**Step 6 — Verify on LIVE.** A fresh launcher run downloads **exactly one file** (the new
`patch-MOD.MPQ`). Log in, `.additem 90010`, confirm icon + model, buy from the vendor, watch the worldserver
console ~5 minutes, then commit the filled-in checklist. If a release goes wrong at any point,
[18-packaging-rollback.ps1](files/18-packaging-rollback.ps1) un-ships it: re-point the manifest at the
previous MPQ (client) and restore the DB dump or delete the custom-id rows (server).

---

## Troubleshooting — if it didn't work

| Symptom | Likely cause | Fix |
|---|---|---|
| Launcher says "up to date" but the player doesn't have your change | manifest wasn't regenerated, or you uploaded the new MPQ but the **old** manifest | Re-run `generate-manifest.js`, confirm the patch entry's `sha256` changed, upload the manifest **last** |
| Launcher re-downloads the **whole** patch every launch | the MPQ's hash changes every build even with no content change (MPQ stores timestamps), **or** the host serves the file with a changing `Last-Modified`/byte order | This is normal-ish for MPQ — the hash is of the archive bytes; only rebuild/re-upload when content actually changed. Don't rebuild "just to be safe" before a release |
| Custom icon shows up **purple/black** in game | BLP not packed (no `$BlpConverter` set, so PNG was copied raw), or wrong `InventoryIcon` path/case in the DBC | Set `$BlpConverter` and rebuild; verify the icon path matches `Interface\Icons\<name>` exactly (no extension, case-insensitive but path must exist in the MPQ) |
| Client `#132` / fatal crash on seeing the item or NPC | **double-place rule broken** — DBC display ID exists on one side only, or the client model file is missing from the MPQ | Confirm the `.dbc` is in `20-source/dbc/` (so it lands in both halves) and the `.m2`/`.skin` are in `patch-MOD.MPQ`; restart the server after DBC changes |
| Item exists but is **invisible** / "Unknown Item" / red text | server `item_template` applied but `.reload item_template` skipped, or `displayid` points at a DBC row that doesn't exist on the **server** | `.reload item_template`; verify `server-deploy/dbc/` was copied to live `data/dbc/` and the server was **restarted** |
| SQL deploy errors: "Cannot add or update a child row" / "Unknown column" | dependency order wrong (vendor before item), or **AC vs TC column-name mismatch** (e.g. `npc_vendor.entry` vs older `creature_entry`) | Prefix files `01_`, `02_` so the item loads before the vendor; check the cross-core column table; back up and re-run |
| DBC change "won't apply" no matter how many `.reload`s you run | **DBC is read only at boot** — there is no `.reload` for it | Copy the DBC and **restart the worldserver**; nothing else loads it |
| New `creature`/`gameobject` **spawns** don't appear after deploy | spawn rows (`creature`, `gameobject` placement) load at startup, not via `.reload` | Use `.npc add` / `.gobject add` in-game, or restart the worldserver |
| Players on a **different locale** (enGB/ruRU) don't see your content | you built a locale-specific patch under `Data\enUS\` but they run enGB | Build a **global** `Data\patch-MOD.MPQ` (leave `$LocaleSubdir` blank) unless you specifically ship per-locale text |
| `node: command not found` when running the manifest generator | Node.js not installed or not on PATH | Install Node, reopen the shell so PATH refreshes, re-run from the launcher `server-example/` folder |
| Vendor sells the item but it costs the wrong amount / can't be bought | `ExtendedCost` points at a `ItemExtendedCost.dbc` row (honor/arena/token cost), not gold | Set `ExtendedCost = 0` for a pure-gold price; set `BuyPrice` on `item_template` for the gold amount |

---

## Common mistakes & gotchas

- **`.reload` vs restart vs recompile — know which you need.** SQL tables → `.reload <table>` (hot). Eluna
  Lua → `.reload eluna` (hot). **DBC → restart** (no reload exists). C++ modules → **recompile + restart**
  ([Modules](#16-modules), [C++](#20-cpp)). Reaching for the wrong one is the most common "why isn't my
  change live" confusion.
- **The double-place rule needs *both* client and server DBC.** A custom display ID only on the client → the
  server rejects the item as illegal; only on the server → the client looks up a missing ID and `#132`
  crashes. Always source DBC from `20-source/dbc/` so `build.ps1` places both copies.
- **AC vs TC column names differ in the deploy SQL, not the pipeline.** The MPQ/launcher half is identical
  across cores; only the *world-DB column names and DB names* differ. Writing `world.npc_vendor` syntax
  against `acore_world` (or vice-versa) is a frequent deploy failure — see the cross-core table.
- **Custom-id ranges save you from a wipe.** Keep custom `item_template`/`creature_template`/`quest_template`
  entries in a high range (e.g. `>= 90000`) and DBC ids above the Blizzard ceiling. Reusing a low id silently
  overwrites a Blizzard record and breaks vanilla content; you only notice weeks later ([Items](#03-item)).
- **`maxcount = 0` means *unlimited*, not *zero*, on `npc_vendor`.** Setting it to `0` is what you want for a
  normal vendor; a positive number is a limited daily stock with `incrtime` restock seconds.
- **`ExtendedCost` is a DBC id, not a copper amount.** `0` = pay with gold (`BuyPrice`). A non-zero value
  means honor/arena/token cost from `ItemExtendedCost.dbc` — set it by accident and the item "can't be
  bought for gold."
- **One MPQ per release.** Splitting content across many archives multiplies hashes, muddies override order,
  and makes rollback harder. Organize with *folders inside* the MPQ.
- **Upload order is load-bearing.** MPQ first, manifest last. The reverse exposes a window where the manifest
  advertises a file that 404s.
- **Don't rebuild "just to be safe" right before shipping.** Rebuilding changes the MPQ bytes (and hash) even
  with identical content, forcing every player to re-download. Build only when content changed.
- **Never edit `30-build/` by hand.** It's regenerated every run; your edits vanish. All authoring lives in
  `20-source/` ([Versioning & release hygiene](#18-packaging) above).
- **Locale matters for text-bearing content.** A patch under `Data\` is global; a patch under `Data\enUS\`
  only loads for enUS clients. If your DBC/Lua carries localized strings, decide locale scope deliberately.

---

## FAQ

**Q: Do players have to re-download the entire patch every release, or just the changed part?**
A: They download the **whole `patch-MOD.MPQ`** when its hash changes — the diff is *per file*, not per byte
inside a file. That's the reason for "one MPQ per release": a release changes exactly one file's hash, so
players download exactly one file. Unchanged files (other MPQs, the launcher exe) are skipped entirely.

**Q: I changed only server SQL, no client content. Do I need to re-build and re-manifest?**
A: No. If nothing in `patch-MOD.MPQ` changed, the client half is untouched — skip the manifest/upload
entirely and just apply the SQL + `.reload` on the server. Bumping `clientVersion` for a pure-server change
is optional (some admins still bump it as a release marker); re-uploading an unchanged MPQ is wasteful.

**Q: How do I roll back a release that broke live?**
A: Two halves, two rollbacks. **Client:** re-point the manifest at the previous `patch-MOD.MPQ` (keep it
archived — set `$KeepPrevMpq`) and re-upload; launchers pull the good MPQ back automatically. **Server:**
restore the pre-release `mysqldump`, or if you only *added* rows, `DELETE` them by their custom id range,
then `.reload`/restart. See [18-packaging-rollback.ps1](files/18-packaging-rollback.ps1).

**Q: Can players just drop `patch-MOD.MPQ` into `Data\` manually instead of using the launcher?**
A: Yes — the MPQ is a plain WoW patch archive, so a manual drop works for the **client** half. But they get
no auto-update: next release they're stale until they re-download by hand. The launcher exists precisely to
remove that error-prone step. The **server** half (SQL/DBC) is never something a player applies regardless.

**Q: What's the difference between `clientVersion` and `launcherVersion`, and when do I bump each?**
A: `clientVersion` is your **content** version — bump it every content release; it's what the manifest
advertises and what you cite in bug reports. `launcherVersion` is the **launcher .exe** version — bump it
*only* when you ship a new launcher build, which triggers players to self-update the launcher itself.

**Q: My custom item is invisible / shows "Unknown Item" only for players, but works for me. Why?**
A: Classic split-half failure. It works for you because your dev machine has the DBC/model locally; players
don't until the MPQ ships. Confirm `patch-MOD.MPQ` (with the DBC + model) was uploaded and the player's
launcher actually pulled it, and that the server's `data/dbc/` got the same DBC and was restarted. This is
the double-place rule biting on the client side.

**Q: Do AzerothCore and TrinityCore need different MPQs?**
A: No. The client half is **100% core-agnostic** — the same `patch-MOD.MPQ` and manifest serve both. Only
the **server-deploy SQL** differs (DB names + a few column names). One client release, core-specific server
SQL.

---

## The whole pipeline, one picture

```
20-source/ (your work, in git)
        │  build.ps1  (one command)
        ├──────────────► patch-MOD.MPQ ──► launcher manifest (hash diff) ──► players (auto-update)
        └──────────────► 30-build/server-deploy/
                             ├── sql/  ──► world DB        ──► .reload <table>
                             ├── lua/  ──► lua_scripts/    ──► .reload eluna
                             └── dbc/  ──► data/dbc/        ──► restart worldserver
```

Author once, build once, automatic client delivery, disciplined server deploy. That's a professional
content pipeline.

---

## Tools you'll use

| Tool | Use |
|---|---|
| **`build.ps1`** (ModKit root) | the one command that turns `20-source/` into both outputs |
| **MPQEditor** (`_HD-Tools`) | packs `30-build/client-patch/` into `patch-MOD.MPQ` (driven by `build.ps1`) |
| **`generate-manifest.js`** (launcher `server-example/`) | hashes the `patches/` folder → writes `manifest.json` |
| **Node.js** | runs `generate-manifest.js` (install it; it must be on PATH) |
| **The Cheeky Launcher** | reads the manifest, hash-diffs, downloads changed files for players |
| **MySQL client / HeidiSQL** | applies `server-deploy/sql/` to the world DB |
| **The worldserver console** | `.reload` tables / `.reload eluna` after a deploy |
| **git** | versions `20-source/`; ignores `30-build/` |
| **[18-packaging-publish.ps1](files/18-packaging-publish.ps1)** | one-shot client release wrapper |
| **[18-packaging-deploy.ps1](files/18-packaging-deploy.ps1)** | applies the server-deploy folder for you |

---

## Things to try
- **Do a no-op release** to learn the loop safely: change one texture, build, re-manifest, upload, and
  confirm the launcher downloads exactly *one* file (the new MPQ hash) and nothing else.
- **Inspect a manifest by hand.** Open `manifest.json` after a build and verify the patch entry's `sha256`
  changed and `size` is non-zero — that's the proof players will get the update.
- **Prefix your SQL** `01_`, `02_`, `03_` and confirm the deploy script applies them in order — then break
  the order on purpose and watch the dependency error, so you recognize it later.
- **Practice a rollback.** Keep the previous `patch-MOD.MPQ`; re-point the manifest at it and re-upload to
  prove you can un-ship a bad release in minutes.
- **Test the double-place rule.** Ship a custom DBC display ID to the *client only* (skip `data\dbc\`) on a
  dev realm and observe the mismatch, so you never forget the server copy on live.

---

## Release checklist
- [ ] All edits are under `20-source/` and committed to git; `30-build/` is gitignored
- [ ] DBC rows exist in `20-source/dbc/` (so client + server copies can't drift — double-place rule)
- [ ] `build.ps1` ran clean; `patch-MOD.MPQ` regenerated and staged into the launcher `patches\Data\`
- [ ] Tested the **whole** change on the **dev** realm (SQL `.reload`ed, Lua `.reload eluna`, DBC + restart)
- [ ] No `#132` crash, no purple/missing textures, no console errors on dev
- [ ] **Bumped `clientVersion`**; ran `generate-manifest.js`; `sha256` changed and `size` > 0 in the manifest
- [ ] Uploaded the new MPQ first, then `manifest.json`, to the patch host
- [ ] Applied `server-deploy/sql/` to the **live** world DB; `.reload`ed each changed table
- [ ] Copied `server-deploy/lua/` to live `lua_scripts/`; `.reload eluna`
- [ ] Copied `server-deploy/dbc/` to live `data/dbc/`; **restarted** the live worldserver
- [ ] Verified on live with a fresh launcher run; watched the console 5 min for new errors
- [ ] Backed up the world DB before the SQL; committed the filled-in release checklist

---

## ✅ You learned
- **The two halves:** client content rides `patch-MOD.MPQ` (auto-delivered by the launcher), server logic
  (SQL/Lua/DBC) is applied by you — and **DBC lives in both** (the double-place rule).
- **The client loop:** `build.ps1` stages the MPQ → `generate-manifest.js` hashes it into `manifest.json`
  → upload → the launcher hash-diffs and downloads only what changed. The full manifest schema and every
  `generate-manifest.js` argument.
- **Patch-letter & load-order etiquette:** later archives override earlier; `patch-MOD.MPQ` sorts late;
  **one MPQ per release** to keep the hash-diff clean.
- **The server deploy map:** `sql/` → world DB + `.reload`; `lua/` → `lua_scripts/` + `.reload eluna`;
  `dbc/` → `data/dbc/` + **restart** — plus which `.reload` commands match which content, and the
  **AzerothCore vs TrinityCore** differences.
- **Release hygiene:** git the source, treat `30-build/` as disposable, bump `clientVersion`, back up before
  SQL, and follow a full release checklist so nothing drifts.

Next: [Debugging & Troubleshooting](#19-debugging) — because something *will* break, and you'll fix it in
two minutes.
