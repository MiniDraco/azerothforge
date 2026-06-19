<!-- pass2-complete -->
# Custom Playable Races

The holy grail of "make your own WoW" is a new **playable race** that shows up on the character-creation
screen, has its own look, its own starting zone, and its own racial flavor. It is also the single most
*interconnected* thing you can build on 3.3.5a: it spans **client DBCs** (what the player sees and picks),
the **server world database** (what happens the instant they hit *Create*), and — for a genuinely new race
id — a **core code patch**. This lesson is the complete map: every file and table involved, what each column
controls, and two honest end-to-end routes.

![The race web: ChrRaces.dbc is the hub; client-side DBCs (CharSections, CharStartOutfit, CharBaseInfo, SkillRaceClassInfo, CreatureDisplayInfo) define what the player sees, while the server-side playercreateinfo tables define where they start, what gear, spells and action-bar buttons they get](assets/21-races.svg)

> **The one idea that makes races make sense:** a race has *two halves*. The **client half** (DBCs shipped
> in your [patch MPQ](#01-engine) and in `data/dbc/`) decides what players **see and can pick** on the
> character screen. The **server half** (the `playercreateinfo*` tables in the world DB) decides what
> actually **happens** when they click *Create* — where they spawn, with what gear, spells and action bars.
> Get only one half and you get a broken race: visible but uncreatable, or creatable but invisible.

> ⚠️ **Difficulty: high — but split in two.** **Route A** (re-theme an *existing* race slot) is genuinely
> achievable with no recompile and is how the *vast majority* of "custom race" servers actually do it.
> **Route B** (a brand-new race **id**) needs a community **core patch** to register the id and unlock the
> UI. Learn the DBC web on Route A first; only attempt Route B with a known-working patch for your core.

Read [Engine Setup](#01-engine) (where DBCs/MPQs live, how `build.ps1` ships them), [Textures](#02-texture)
and [Creatures](#04-creature) (models/`CreatureDisplayInfo`), and [Spells](#09-spells) (for racial spells)
before this one — races reuse all of it.

⬇ Downloadables for this lesson:
- [21-races-playercreateinfo.sql](files/21-races-playercreateinfo.sql) — a ready-to-edit Route A server setup
  (start location, items, spells, action bar) with AC/TC notes.
- [21-races-charsections-template.sql](files/21-races-charsections-template.sql) — the exact `CharSections.dbc`
  column order, `BaseSection`/`Flags` values, and a worked set of skin/face/hair rows to transcribe.
- [21-races-onlogin-firstlogin.lua](files/21-races-onlogin-firstlogin.lua) — an Eluna `OnLogin` that gives
  *only your race* a one-time first-login bonus (level/gold/welcome) without touching the global start level.

---

## Vocabulary first

- **DBC** — *DataBase Client* file. A flat binary table baked into the client, read from the MPQ. The race
  *look and pickability* lives in DBCs. The matching copies in the server's `data/dbc/` must agree with the
  client's, or you desync.
- **Race id** — a small integer the engine uses everywhere (1 = Human, 2 = Orc, …). 3.3.5a ships ids 1–11
  plus internal placeholders; the *hard part* of Route B is that the client only renders character-create
  for the ids it was compiled to know about.
- **Race mask / class mask** — a bitmask: `mask = 1 << (id - 1)`. Race 1 → `1`, race 2 → `2`, race 3 → `4`.
  Many server tables match by mask so one row can target several races/classes. `0` often means "all".
- **Faction (side)** — Alliance or Horde. Driven by a DBC field, not by your imagination; a race that
  belongs to no faction template can't be created.
- **DisplayID** — an id pointing at `CreatureDisplayInfo.dbc`, which points at the actual `.m2` model and
  `.blp` textures. Races store *male* and *female* display ids.

---

## What a race actually is — the full file/table reference

Every piece below participates. The first group is **client DBCs** (ship in the MPQ **and** `data/dbc/`);
the second is **server SQL** (world DB). Skip one and the race breaks in a specific, predictable way.

### Client DBCs

| DBC | What it controls | Why / example |
|---|---|---|
| `ChrRaces.dbc` | **The race itself** — the hub. Row id, internal name, **faction/side**, male & female **DisplayID**, `Name_Lang_*` (the screen name), intro movie, `BaseLanguage`, `CinematicSequenceID`, `TeamID`, `RaceFlags`. | Rename here and the create screen shows your name. Change DisplayIDs and the race uses new models. The first thing you edit on either route. |
| `CharSections.dbc` | The **customization art**: which skin tones, faces, hairstyles, hair colors, and facial-hair textures appear for this race+sex in the creator. Keyed by `RaceID`, `SexID`, `BaseSection` (0 skin, 1 face, 2 facial hair, 3 hair, …), `VariationIndex`, `ColorIndex`, plus the `.blp` texture paths. | This is *the* customizer. No rows = a race with no skin/face/hair options (blank or default). Add rows pointing at your `.blp`s to give real choices. |
| `CharStartOutfit.dbc` | The **starting outfit shown equipped** on the create screen and granted on creation (client view): race, class, sex → up to 24 item ids + display ids + inventory slots. | Controls the *look* of the freshly-made character (the visible gear). Pairs with the server `playercreateinfo_item` for what actually lands in bags. |
| `CharBaseInfo` (a DBC on 3.3.5; sometimes called `CharBaseInfo.dbc`) | The **allowed race × class pairs**. One row per valid combination (RaceId, ClassId). | If a (race,class) pair has no row, the client **greys out / hides** that class for the race. This is how you allow or forbid "Sunforged Mage". |
| `SkillRaceClassInfo.dbc` | Which **skills/spells a race+class learns** and at what level/flags: SkillId, RaceMask, ClassMask, Flags, MinLevel, SkillTier. | Governs racials, weapon skills, profession eligibility per combo. Wrong/missing rows = a race that can't train the right skills. |
| `ChrClasses.dbc` | The **classes** themselves (not race-specific) — referenced when wiring a race to classes. You usually don't edit it for a race, but `CharBaseInfo`/`SkillRaceClassInfo` link race → class via these ids. | You reference class ids (1 Warrior … 11 Druid) here; you rarely change this file for a race. |
| `CreatureDisplayInfo.dbc` (+ `CreatureModelData.dbc`) | The **model + textures** a DisplayID resolves to: the `.m2` path and skin `.blp`s. ChrRaces' DisplayIDs point here. | This is how a re-themed race gets a brand-new body. Covered in depth in [Creatures](#04-creature). |
| `FactionGroup.dbc` / faction templates | Which **side** the race fights for and who is friendly/hostile. | A race with a broken faction template can be created but behaves wrongly (guards attack it, etc.). |
| `CinematicSequences.dbc` | The **intro movie** played on first login (referenced by `ChrRaces.CinematicSequenceID`). | Optional; set to an existing sequence or `0` for none so creation doesn't error. |

> 💡 **The hub-and-spoke rule:** `ChrRaces.dbc` is the hub. Almost every other DBC keys off its **race id**.
> So whatever id you settle on (an existing one for Route A, a free one for Route B) must be used
> *consistently* across `CharSections`, `CharBaseInfo`, `SkillRaceClassInfo`, `CharStartOutfit`, and every
> server table below. One mismatched id is the #1 cause of "my race doesn't show / crashes on create".

### Server SQL (world database)

| Table | What it controls | Why / example |
|---|---|---|
| `playercreateinfo` | The **spawn**: `race, class, map, zone, position_x/y/z, orientation`. One row per allowed race×class. | The single most useful table on Route A — start your race anywhere (custom zone, a city, a tutorial island). |
| `playercreateinfo_item` | **Starting items granted by the server**: `race, class, itemid, amount`. `class = 0` = all classes of that race. | Hands out the hearthstone, food/water, and your custom starter gear ([Items](#03-item)). Server-authoritative — these actually enter the bags. |
| `playercreateinfo_spell_custom` *(AzerothCore)* / `playercreateinfo_spell` *(TrinityCore)* | **Starting spells/racials**: `racemask, classmask, Spell, Note`. AC's `_custom` table is *additive* on top of the engine's base grants. | Teach a custom racial from level 1 to every member of the race ([Spells](#09-spells)). **Name differs by core — see note.** |
| `playercreateinfo_action` | **Default action-bar buttons**: `race, class, button (0–119), action, type (0 spell / 128 item / 64 macro)`. | Pre-slot the racial/abilities so a fresh character isn't staring at an empty bar. |
| `playercreateinfo_cast_spell` *(TC; AC has it too)* | Spells **cast on the player at creation** (auras, summons) rather than learned. | Apply a starting buff, summon a starter pet, etc. Optional. |
| `playercreateinfo_skills` *(core-dependent)* | Extra **skills** granted at creation beyond the DBC defaults. | Give a race an unusual weapon/profession skill at start. Optional and fork-specific — check your schema. |

> ⚠️ **Core difference you WILL trip on:** the starting-spell table is named **`playercreateinfo_spell_custom`
> on AzerothCore** and **`playercreateinfo_spell` on TrinityCore** (3.3.5). The columns are the same shape
> (`racemask, classmask, Spell, Note`). The bundled SQL has both lines; uncomment the one for your core.

> ⚠️ **Server `data/dbc/` must match the client MPQ.** When you ship edited DBCs, copy the *same* files into
> the server's `data/dbc/` (or rebuild the extracted DBC set). If the client says "race 1 is Sunforged" and
> the server's DBC still says "Human" with different DisplayIDs, you get desyncs, invisible models, or
> create-time disconnects.

---

## Route A — re-theme an existing race slot (the practical path)

This is the realistic way to ship a "custom race" with **no core recompile**. You commandeer an existing
race id (say Human = 1), keep it registered with the engine, and change everything the player sees and gets.
Players still technically pick the slot that *was* Human, but it is named, looks, and starts however you
define.

> 💡 **Which slot to take?** Pick a race your server's theme can spare, and prefer one on the **faction** you
> want (Human/Dwarf/Gnome/Night Elf/Draenei = Alliance; Orc/Undead/Tauren/Troll/Blood Elf = Horde). The
> faction is baked into `ChrRaces`/faction templates, so re-theming Human keeps you Alliance unless you also
> rework faction data (harder).

### A1. Choose the id and rename it — `ChrRaces.dbc`

Open `ChrRaces.dbc` in a DBC editor (see Tools). Find the row for your chosen id and edit:

- `Name_Lang_enUS` (and the other `Name_Lang_*` you care about) → your race's display name, e.g. `Sunforged`.
- `MaleDisplayID` / `FemaleDisplayID` → the DisplayIDs for your new models (from A2). Leave as-is to keep the
  original body and only re-skin via `CharSections`.
- `ClientFileString` (the short internal token, e.g. `Human`) → you *can* leave this; some art/voice paths
  resolve through it, so changing it without providing matching assets can break sounds. Safe default: leave
  it and only change the visible `Name_Lang_*`.
- `CinematicSequenceID` → keep an existing valid value (or `0`) so first-login doesn't error.

> 📸 *Screenshot slot: ChrRaces.dbc open in a DBC editor with the Name_Lang and DisplayID columns highlighted
> on the row you're re-theming -> save as assets/shots/21-races-chrraces-edit.png*

### A2. New models & customization art — `CreatureDisplayInfo` + `CharSections.dbc`

- **Whole new body:** create new `CreatureDisplayInfo.dbc` rows pointing at your `.m2` + `.blp`, then put
  those DisplayIDs in `ChrRaces`. Full workflow in [Creatures](#04-creature) and [Textures](#02-texture).
- **Re-skin only (easier):** keep the original body, add/replace `CharSections.dbc` rows so the creator
  offers your custom skins/faces/hair textures. Each row = one option swatch (skin tone, face, hairstyle,
  hair color, facial hair) for a given `RaceID` + `SexID`, pointing at a `.blp`. Add rows for both sexes.

> 💡 **Minimum viable look:** even if you don't make new models, swapping a few `CharSections` skin/hair
> `.blp`s instantly makes the slot feel like a different race on the create screen. Start there.

> 📋 **Exact `CharSections.dbc` layout** (column order, `BaseSection` codes, `Flags` bits, and worked
> skin/face/hair rows you can transcribe) is in
> [21-races-charsections-template.sql](files/21-races-charsections-template.sql). The key gotcha lives there
> too: the **create-screen `Flags` bit `0x01`** must be set or the option won't be offered, and you must add
> rows for **both sexes**.

> 📸 *Screenshot slot: the character-creation screen showing the renamed race with its new skin/hair options
> -> save as assets/shots/21-races-create-screen.png*

### A3. The starting look — `CharStartOutfit.dbc`

For each (race, class, sex) you allow, set the item ids + slots so the freshly-created character appears
wearing your intended starter kit on the create screen. This is the *visual* outfit; the server grants the
*actual* items in A5.

### A4. Allowed classes & skills — `CharBaseInfo` + `SkillRaceClassInfo.dbc`

- In `CharBaseInfo`, ensure a row exists for every (yourRaceId, classId) you want selectable. Remove rows to
  forbid a class for the race; add rows to allow new ones (e.g. let your race be a Druid).
- In `SkillRaceClassInfo.dbc`, make sure the race+class combos have the skill rows they need (racials,
  weapon skills, professions). Copy the original race's rows and re-target the mask to your id if you changed
  it — for Route A you usually keep the original id, so existing rows already apply.

### A5. Start location, level, gear, spells, action bar — the SQL

This is the server half, and it's all in the `playercreateinfo*` tables. The full, commented, ready-to-edit
script is the download above; here is the core inline. (Replace ids with your own from [Items](#03-item) /
[Spells](#09-spells).)

```sql
-- Re-theme the Human slot (race 1), Warrior (class 1) -> "Sunforged"

-- 1) START LOCATION (Northshire, map 0, zone 9) + facing
DELETE FROM playercreateinfo WHERE race = 1 AND class = 1;
INSERT INTO playercreateinfo
  (race, class, map, zone, position_x, position_y, position_z, orientation)
VALUES
  (1, 1, 0, 9, -8949.95, -132.493, 83.5312, 0.0);

-- 2) STARTING ITEMS (class 0 = give to ALL classes of the race)
DELETE FROM playercreateinfo_item WHERE race = 1 AND class IN (0,1);
INSERT INTO playercreateinfo_item (race, class, itemid, amount) VALUES
  (1, 1, 50000, 1),   -- your custom Sunforged Blade
  (1, 0, 6948,  1),   -- Hearthstone
  (1, 0, 4540,  5),   -- bread x5
  (1, 0, 159,   5);   -- water x5

-- 3) STARTING SPELLS  -- AzerothCore table name:
DELETE FROM playercreateinfo_spell_custom WHERE racemask = 1 AND classmask IN (0,1);
INSERT INTO playercreateinfo_spell_custom (racemask, classmask, Spell, Note) VALUES
  (1, 0, 800600, 'Sunforged racial - Solar Ward (all classes)');
-- TrinityCore: use table playercreateinfo_spell with the same columns.

-- 4) DEFAULT ACTION BAR (slot 11 = rightmost of bar 1; type 0 = spell)
DELETE FROM playercreateinfo_action WHERE race = 1 AND class = 1;
INSERT INTO playercreateinfo_action (race, class, button, action, type) VALUES
  (1, 1, 11, 800600, 0);
```

- **Starting level** isn't in these tables — it's `StartPlayerLevel` in `worldserver.conf`
  ([Server Config & Rates](#30-server-config)). If you only want *this* race to start higher, you bump the
  global level or use a script ([Eluna](#05-lua)) to grant levels on first login for that race.
- `class = 0` in the item table = "all classes of this race" — saves you repeating rows.
- `racemask`/`classmask` are bitmasks (`1 << (id-1)`); race 1 → `1`, class 1 → `1`, `0` = all.

> ⚠️ The `playercreateinfo*` tables are read at **character creation / server start** — they are **not**
> hot-reloadable. After editing, **restart worldserver** and roll a **new** character. Existing characters
> are unaffected.

### A6. Ship it & verify

1. Rebuild your patch via [`build.ps1`](#01-engine) so the edited DBCs land in `patch-MOD.MPQ` **and** copy
   the same DBCs to the server's `data/dbc/`.
2. Apply the SQL to the world DB; restart worldserver.
3. On the client, open character creation — confirm the **renamed race**, your **skin/hair options**, and
   the **starter outfit** look right.
4. Create one; confirm you **spawn at the custom location**, have the **custom items** in bags, **know the
   racial**, and it's **on the action bar**.
5. As a GM, sanity-check with `.pinfo`, `.lookup spell <name>`, and `.lookup item <name>`
   ([Debugging](#19-debugging)).

> ✅ Route A done: a "custom race" with no compile. Players pick the old slot; it's yours in every visible
> and functional way.

---

## Route B — a brand-new race id (advanced, honestly scoped)

A *genuinely new* race id is the real deal — a new entry on the create screen, not a hijacked slot — but the
3.3.5a client only renders character-create for the race ids it was **compiled to know**. So Route B is
**DBCs + a core patch**. Without the patch, the client simply won't show the new id (or will crash entering
the create screen). This is doable, but plan for it as a *core project*, not a config tweak.

### What you must do, in order

1. **Pick a free race id.** Avoid 1–11 and known internal placeholders. Many community patches standardize on
   specific high ids — **use the id your chosen patch expects.**
2. **`ChrRaces.dbc`** — add a new row: id, `Name_Lang_*`, **faction/TeamID**, male/female DisplayIDs,
   `CinematicSequenceID`, `BaseLanguage`, flags. This is the new race's identity.
3. **`CharSections.dbc`** — add skin/face/hair/facial-hair rows for the new id, both sexes, pointing at your
   `.blp`s. No rows = no customization options.
4. **`CharBaseInfo`** — add a (newRaceId, classId) row for every class the race may be.
5. **`SkillRaceClassInfo.dbc`** — add skill/spell rows for each new race+class combo (racials, weapon skills,
   professions).
6. **`CharStartOutfit.dbc`** — add the starting-outfit rows for the new id per class+sex.
7. **`CreatureDisplayInfo.dbc`** (if new models) — rows resolving the DisplayIDs to your `.m2`/`.blp`.
8. **Server SQL** — `playercreateinfo` + `playercreateinfo_item` + `playercreateinfo_spell_custom`(AC) /
   `_spell`(TC) + `playercreateinfo_action` for the new id (same pattern as Route A, new id/masks).
9. **Apply a core patch/module** that **registers the new race id** with the engine and **unlocks the
   character-create UI** for it. This is the irreplaceable step — it edits C++ (race enums, faction masks,
   create-screen validation). On AzerothCore this is usually a community **module or source patch**; on
   TrinityCore, a source patch. See [Modules](#16-modules) and [C++ Core Modding](#20-cpp).
10. **Recompile the core**, ship all DBCs to the client MPQ **and** `data/dbc/`, apply the SQL, restart.

### AzerothCore vs TrinityCore for Route B

| Aspect | AzerothCore | TrinityCore |
|---|---|---|
| Starting-spell table | `playercreateinfo_spell_custom` (additive) | `playercreateinfo_spell` |
| Adding a race id | Community **module** or source patch; AC's module system makes it cleaner to isolate | Source patch directly into the core; no module layer |
| Recompile required | Yes (race ids are compiled in) | Yes |
| Community support | Larger pool of "custom race" threads/modules; check the AC forums/Discord | Fewer turnkey patches; more hand-rolled |
| Patchwork risk | A module that doesn't track your AC commit may not build — pin versions | Patches go stale against `master`; pin a commit |

### AzerothCore vs TrinityCore — full reference (both routes)

Even on Route A the two cores differ in table names and conventions. Exact differences for *this* topic:

| Area | AzerothCore (3.3.5) | TrinityCore (3.3.5) |
|---|---|---|
| World DB name | `acore_world` | `world` |
| Char DB name | `acore_characters` | `characters` |
| Starting-spell table | `playercreateinfo_spell_custom` (**additive** on top of engine grants) | `playercreateinfo_spell` |
| Cast-on-create table | `playercreateinfo_cast_spell` | `playercreateinfo_cast_spell` (present; column names match) |
| Starting items | `playercreateinfo_item` (`race, class, itemid, amount`) | `playercreateinfo_item` (same) |
| Action bar | `playercreateinfo_action` (`race, class, button, action, type`) | `playercreateinfo_action` (same) |
| Spawn table | `playercreateinfo` (`race, class, map, zone, position_x/y/z, orientation`) | `playercreateinfo` (same) |
| `class = 0` "all classes" shortcut in item/spell/action | Supported | Supported |
| Custom-spell home | `_custom` table keeps your additions separate from blizzlike data (clean upgrades) | Edits go into the same table as blizzlike rows — track them yourself |
| New-race id work | Community **module** (isolated) or source patch | Source patch into the core directly |
| Adding a SQL migration | Drop a `.sql` into the right `data/sql/custom/` dir so it auto-applies on `acore` updates | Apply manually or via your own migration tooling |
| GM verify commands | `.pinfo`, `.lookup spell`, `.lookup item`, `.modify` — identical | Same command set |

> 💡 **AC custom-table discipline pays off.** Because AzerothCore reads `playercreateinfo_spell_custom`
> *in addition* to its base grants, you can drop your race's racials there and never touch blizzlike data —
> which means a future `git pull` + DB update won't clobber your work. On TrinityCore your additions live in
> the same table as stock rows, so keep your `DELETE`/`INSERT` migration script handy to re-apply after
> updates.

> ⚠️ **Client UI is the wall.** Even with perfect DBCs and SQL, the *retail 3.3.5a client* won't draw a
> create-screen entry for an unknown id unless the **core's create validation is patched to accept it** (and,
> on some setups, a small client-side `GlueXML`/Lua/DBC nudge). Many "new race" projects also ship a tweaked
> `Glue` UI in the MPQ. Treat the **core patch as mandatory** and the **client-side UI bits as likely**.

> 💡 **Realistic advice:** do Route A first to internalize the DBC↔SQL web, then attempt Route B **only with
> a known-working patch for your exact core version**. Building the C++ side from scratch is a [C++](#20-cpp)
> project in its own right. Don't start Route B by writing the patch — start by finding one.

> 📸 *Screenshot slot: the create screen showing a brand-new race entry (Route B) alongside the originals
> -> save as assets/shots/21-races-newrace-ui.png*

---

## ChrRaces.dbc — the columns you'll actually touch

| Column | What it is | Example / note |
|---|---|---|
| `ID` | The race id (the hub key) | 1 (Human) … pick free for Route B |
| `Name_Lang_enUS` (+ other locales) | The screen name | `Sunforged` |
| `ClientFileString` | Internal token used in some asset/voice paths | `Human` — change cautiously |
| `MaleDisplayID` / `FemaleDisplayID` | DisplayIDs → `CreatureDisplayInfo` → model+textures | new ids for new bodies |
| `FactionID` / `TeamID` | The side (Alliance/Horde) and faction template | must be a valid faction |
| `BaseLanguage` | The racial language (Common/Orcish) | keep valid so chat works |
| `CinematicSequenceID` | First-login intro movie | existing id or `0` |
| `RaceFlags` | Misc engine flags | copy from a working race |
| `Expansion` / `RequiredExpansion` | Which expansion unlocks it | `2` (WotLK) for full availability |
| `MaleDisplayID` vs `FemaleDisplayID` | **Both** must point at valid `CreatureDisplayInfo` rows | a `0`/invalid female id = invisible/T-posing female chars |
| `FacialHairCustomization[0]`/`[1]` | The **facial-feature group** name token used by `CharSections` lookups (male, female) — e.g. `NORMAL`, `FEATURES` | mismatch with `CharSections` facial rows = no beard/markings options |
| `HairCustomization` | The **hair group** token the creator uses to resolve hair rows | wrong token = hair scroll empty even with rows present |
| `BarberShopCostMultiplier` | Float, scales barber recustomization cost | `1.0` is fine; cosmetic only |
| `MoreDisplayInfo`/`unk fields` | Engine-internal; **copy verbatim** from the slot you cloned | hand-editing these is the #1 cause of silent client crashes |
| `light` / `ModelType` (varies by build) | internal model-class hints | leave as the original slot's value |

> 💡 **Don't invent ChrRaces fields.** For Route A, the only fields you ever *change* are `Name_Lang_*`,
> optionally `MaleDisplayID`/`FemaleDisplayID`, and (cautiously) `ClientFileString`. **Copy every other
> column verbatim from the slot you took.** ChrRaces has several engine-internal/unknown fields that, if
> blanked or guessed, crash the client on the create screen with no error message.

---

## A complete worked example, start to finish — "Sunforged" (Route A)

This is the entire Route A pipeline carried through end to end: we re-theme the **Human slot (race id 1)**
into a custom race called **Sunforged**, give it a custom skin set, a signature racial, a custom starter
weapon, a unique spawn point, and a one-time first-login bonus. Follow it in order; the expected in-game
result is stated at each milestone.

**0. Prerequisites (from earlier lessons).** You already have a working build pipeline
([Engine Setup](#01-engine)), a custom item (say id `50000`, [Items](#03-item)) and a custom spell (say id
`800600`, [Spells](#09-spells)) created and present in BOTH the world DB and the client DBCs. Sanity check in
game: `.lookup item 50000` and `.lookup spell 800600` both return a hit.

**1. Extract the base DBCs.** With MPQEditor/CASCExplorer pull `ChrRaces.dbc`, `CharSections.dbc`,
`CharStartOutfit.dbc`, `CharBaseInfo.dbc`, `SkillRaceClassInfo.dbc` out of the client's `Data\` into a
working folder. Keep an untouched backup copy of each.

**2. Rename the slot — `ChrRaces.dbc`.** Open it in WDBX. Find row `ID = 1` (Human). Set
`Name_Lang_enUS = Sunforged` (and any other locales you ship). Leave `ClientFileString = Human` (so voice/art
paths still resolve), leave `MaleDisplayID`/`FemaleDisplayID` as-is for now (we re-skin, not re-model). Leave
**every other column untouched.** Save.
*Expected so far:* the create screen will show **Sunforged** where it said Human — but only after step 7
ships the DBC to both sides.

**3. Custom skins — `CharSections.dbc`.** Make 3 skin `.blp`s (see [Textures](#02-texture)) and drop them at,
e.g., `Character\Human\Male\HumanMaleSkin00_00.blp` … `_02.blp` (and the female equivalents). In WDBX add
`BaseSection = 0` rows for `RaceID = 1`, `SexID = 0`, one per skin tone (`VariationIndex` 0/1/2, `Flags = 1`),
then duplicate the whole block for `SexID = 1`. Use the exact column order in
[21-races-charsections-template.sql](files/21-races-charsections-template.sql). Save.
*Expected:* the create screen's **Skin** slider offers your three new tones for both sexes.

**4. Starter outfit look — `CharStartOutfit.dbc`.** Find the (race 1, class 1 Warrior, sex 0) row, set its
first item slot to your custom blade's **item display id** so the freshly-made character is shown holding it.
Repeat for sex 1. (This is purely the *visual* on the create screen; the server grants the real item in
step 6.)

**5. Allowed classes — `CharBaseInfo.dbc`.** Confirm a `(RaceId = 1, ClassId = 1)` row exists (it does, since
Human can be Warrior). If you wanted Sunforged to also be a Druid, you'd add `(1, 11)` here. No change needed
for this example.

**6. The server half — apply the SQL.** Run [21-races-playercreateinfo.sql](files/21-races-playercreateinfo.sql)
against the **world** DB (`acore_world` on AC, `world` on TC). It sets the Northshire spawn, grants the blade
+ hearthstone + bread/water, teaches racial `800600` to all classes of race 1, and pre-slots the racial on
the bar. **Pick the AC vs TC spell-table line** before running.

**7. Ship the DBCs to BOTH sides + build.** Put all five edited DBCs into your patch source and run
[`build.ps1`](#01-engine) so they pack into `patch-MOD.MPQ` (client) **and** stage into the server's
`data/dbc/`. This double-ship is mandatory — see the troubleshooting table for what happens if you skip one.

**8. First-login bonus (optional polish) — Eluna.** Drop
[21-races-onlogin-firstlogin.lua](files/21-races-onlogin-firstlogin.lua) into `lua_scripts/` and
`reload eluna`. Now only Sunforged characters get a one-time level-5 + 50s welcome the first time they log in,
without changing the global `StartPlayerLevel`.

**9. Restart + verify in game.**
- Restart **worldserver** (the `playercreateinfo*` tables are read at create/startup, not hot-reloaded).
- Launch the client; open character creation. *Expected:* race reads **Sunforged**; **Skin** slider shows
  your tones; the previewed character holds your blade.
- Create a Sunforged Warrior and enter the world. *Expected:* you spawn at **Northshire**, your bags hold the
  **Sunforged Blade + Hearthstone + 5 bread + 5 water**, you **know Solar Ward** (`800600`), it sits on the
  **rightmost slot of action bar 1**, and (if you added step 8) you're **level 5 with +50s**.
- As GM, confirm with `.pinfo`, `.lookup spell Solar`, `.lookup item 50000` ([Debugging](#19-debugging)).

That is a complete, shippable custom race with **zero core recompile**.

---

## Troubleshooting — if it didn't work

Symptom → likely cause → fix. The first column is what you actually *see*; work down to the row that matches.

| Symptom | Likely cause | Fix |
|---|---|---|
| **Disconnect / "World server is down" the instant you click *Create*** | Client DBC and server `data/dbc/` disagree (different name, DisplayID, or row count) | Ship the **exact same** edited DBCs to client MPQ **and** `data/dbc/`; rebuild with [`build.ps1`](#01-engine) |
| **Client crashes when you open the create screen** | A hand-edited/blanked engine-internal field in `ChrRaces.dbc`, or a Route-B id the core can't render | Re-clone the row from a working slot and only change `Name_Lang`/DisplayID; for a new id you **need the core patch** |
| **Race name still says "Human" in game** | DBC edited but not packed into the MPQ, or an old `patch-*.MPQ` overrides yours | Confirm `build.ps1` packed it; remember higher-letter patches win — name yours so it loads last |
| **Race shows but skin/face/hair sliders are empty** | No `CharSections` rows for that `RaceID`+`SexID`, or `Flags` lacks the create-screen bit (`0x01`) | Add `CharSections` rows for **both** sexes with `Flags = 1`; verify `BaseSection` values |
| **Female (or male) characters are invisible / T-posing** | `FemaleDisplayID` (or `Male`) is `0`/invalid, or `CharSections` rows exist for only one sex | Point both DisplayIDs at valid `CreatureDisplayInfo` rows; duplicate `CharSections` for the other sex |
| **Racial spell never learned** | Wrong spell table for the core, wrong `racemask`/`classmask`, or worldserver not restarted | AC = `playercreateinfo_spell_custom`, TC = `playercreateinfo_spell`; `mask = 1<<(id-1)`; restart |
| **Spawns in the wrong place (e.g. Northshire when you set elsewhere)** | `playercreateinfo` edited but worldserver not restarted, or a duplicate row for that race/class | These tables load at startup — **restart**; `DELETE` the old row before `INSERT` (the SQL does this) |
| **A class is greyed out / missing for the race** | No `CharBaseInfo` `(RaceId, ClassId)` row | Add the pair row in `CharBaseInfo.dbc`, ship to both sides |
| **Guards/quest-givers attack the new race** | Broken `FactionID`/`TeamID`/faction template on `ChrRaces` | Use the faction values of the slot you took; don't blank them |
| **Items don't appear in bags but the create-screen char held them** | You only set `CharStartOutfit.dbc` (visual) and forgot `playercreateinfo_item` (server-authoritative) | Add `playercreateinfo_item` rows; `class = 0` covers all classes |
| **Action bar is empty despite the SQL** | `button` index out of range or wrong `type`, or restart skipped | `button` 0–119; `type` 0=spell/128=item/64=macro; restart |
| **Route B: new id simply never appears** | DBCs/SQL done but no core patch, or id collides with an internal placeholder | Apply a known-good core patch + **recompile**; pick a truly free id |

---

## Common mistakes & gotchas

The traps people actually hit on this exact topic:

- **`playercreateinfo*` is NOT hot-reloadable.** `reload config`/`reload <table>` does nothing for these —
  they're read at **server start and at character creation**. You must **restart worldserver**. (DBC art and
  Eluna Lua are different: Lua reloads with `reload eluna`; DBC changes need a client reconnect/relaunch.)
- **Two halves, two copies.** Every DBC edit must land in **both** the client MPQ *and* the server's
  `data/dbc/`. Forgetting either is the single most common cause of create-time disconnects.
- **AC vs TC table name.** Starting spells live in `playercreateinfo_spell_custom` on **AzerothCore** and
  `playercreateinfo_spell` on **TrinityCore**. Same column shape, different name — using the wrong one
  silently grants nothing.
- **Mask vs value.** `racemask`/`classmask` columns are **bitmasks** (`1 << (id-1)`), but `playercreateinfo`,
  `playercreateinfo_item`, and `playercreateinfo_action` use the **raw race/class value** (`race`, `class`).
  Don't put `4` (mask for race 3) in a `race` column — put `3`.
- **`class = 0` is "all classes" only in the item/spell/action tables**, NOT in `playercreateinfo` (the spawn
  table needs a real class per row).
- **Both sexes, always.** A `CharSections`/`CharStartOutfit` block done for `SexID = 0` only gives a broken
  female creator. Duplicate every block for `SexID = 1`.
- **Don't guess ChrRaces internal fields.** Clone the whole row from the slot you took and change only
  name/DisplayID/ClientFileString. Blanked unknown fields crash the client.
- **`ClientFileString` drives art/voice paths.** Renaming it without supplying matching asset folders breaks
  emote sounds and some textures. Leave it on Route A.
- **Higher-letter patch MPQs win.** If an old `patch-Z.MPQ` contains the stock `ChrRaces.dbc`, it overrides
  your `patch-M.MPQ`. Name yours to load last, or remove the stale patch.
- **Route B is a recompile, not a config.** No amount of perfect DBC+SQL makes a new id appear without a
  C++ core patch + rebuild. Find a working patch for *your exact commit* before you start.
- **Custom id ranges.** Keep custom **item/spell** ids well above Blizzard's (e.g. items ≥ 50000, spells in a
  reserved band) so a future core/DB update doesn't collide. For race ids, only use a free id the patch
  reserves.
- **Signed vs unsigned.** Some forks read `playercreateinfo_item.amount < 0` as "equip into slot". For
  portability use positive amounts (lands in bags) and let `CharStartOutfit.dbc` handle the equipped look.

---

## FAQ

**Q: Do I really have to recompile for a custom race?**
A: Only for **Route B** (a brand-new race *id*). **Route A** — re-theming an existing slot (rename + new
skins/models/start/items/spells) — needs **no recompile** and is how the vast majority of "custom race"
servers actually ship. Do Route A unless you specifically need a new entry next to the originals.

**Q: Can I have a race that's both Alliance and Horde?**
A: Not from one slot — faction is baked into `ChrRaces`/faction templates per id. The practical trick is to
re-theme **one Alliance slot and one Horde slot** into a matched cosmetic pair (same name/skins), so the
"race" exists on both sides as two ids.

**Q: How do I make my race start at a higher level than everyone else?**
A: The `playercreateinfo*` tables don't carry level. Either bump the global `StartPlayerLevel` in
`worldserver.conf` ([Server Config & Rates](#30-server-config)) — affects everyone — or use an
[Eluna](#05-lua) `OnLogin` that checks `GetRace()` and grants levels only to your race on first login. The
bundled [21-races-onlogin-firstlogin.lua](files/21-races-onlogin-firstlogin.lua) does exactly this.

**Q: My DBC edits show on the create screen but the character is broken in-world (wrong name/invisible). Why?**
A: Classic "only edited one half." The **client MPQ** copy and the **server `data/dbc/`** copy must be
identical. The create screen reads the client copy; the world reads the server copy. Re-run `build.ps1` so
both get the same files.

**Q: Existing characters of that race didn't change after my edits. Bug?**
A: No — `playercreateinfo*` only affects characters **at creation**. Re-skins/renames from DBCs apply to all
characters of the id, but starting location/items/spells are granted once and only to **newly rolled**
characters. Roll a fresh one to test.

**Q: Where do I get a free race id and a core patch for Route B?**
A: Don't invent an id — use the one your chosen community patch/module reserves (they standardize on specific
high ids and patch the C++ create-validation to match). Find the patch for **your exact core commit** first
(AzerothCore module/source patch, or TrinityCore source patch), then build everything else around the id it
expects. See [Modules](#16-modules) and [C++ Core Modding](#20-cpp).

**Q: Can I give my race a totally new body model, or only re-skins?**
A: Both. Re-skin is easiest (swap `CharSections` `.blp`s). For a new body, create `CreatureDisplayInfo.dbc`
rows pointing at your `.m2` + textures and put those DisplayIDs in `ChrRaces.MaleDisplayID`/`FemaleDisplayID`.
The model authoring workflow is in [Creatures](#04-creature) and [Textures](#02-texture).

**Q: Why does the customizer let me scroll past the options and show a blank face?**
A: Mismatched `CharSections` counts — usually face `ColorIndex` values that don't line up with your skin
`VariationIndex` values, or a male/female block with different row counts. Keep the per-category counts and
the color-index pairing consistent across both sexes (see the template file's notes).

---

## Tools

| Tool | Use |
|---|---|
| **WoW DBC Editor / DBCUtil / WDBX** | open & edit `ChrRaces`, `CharSections`, `CharStartOutfit`, `CharBaseInfo`, `SkillRaceClassInfo`, `CreatureDisplayInfo` |
| **CASCExplorer / MPQEditor / Ladik's MPQ Editor** | extract base DBCs and pack your edits into `patch-MOD.MPQ` |
| **`build.ps1`** (this kit, [Engine](#01-engine)) | one-command: pack DBCs into the MPQ + stage `data/dbc/` |
| **HeidiSQL / MySQL Workbench** | apply the `playercreateinfo*` SQL and inspect results |
| **BLPConverter / Photoshop+BLP plugin** | make the skin/face/hair `.blp` textures for `CharSections` |
| **Blender + M2 import/export (WMV to preview)** | author/preview new race `.m2` models ([Creatures](#04-creature)) |
| **The core source tree** | the ground truth for race enums/validation on Route B ([C++](#20-cpp)) |

---

## Things to try

- **Skin-swap only:** re-theme a slot by changing *just* a few `CharSections` skin/hair `.blp`s + the
  `Name_Lang` in `ChrRaces`. Fastest possible "custom race".
- **Custom starter island:** point `playercreateinfo` at a [custom zone](#15-world-editing) so your race
  starts somewhere unique with a [questline](#06-story).
- **Signature racial:** make a [custom spell](#09-spells), grant it via `playercreateinfo_spell_custom`(AC)/
  `_spell`(TC), and pre-slot it with `playercreateinfo_action`.
- **Restrict/allow classes:** add or remove `CharBaseInfo` rows to make your race, say, the only one that can
  be a Druid.
- **First-login script:** an [Eluna](#05-lua) `OnLogin` that detects your race id and grants bonus
  level/gear/title ([Achievements & Titles](#23-achievements-titles-factions)) for new characters only.
- **Both factions:** re-theme one Alliance and one Horde slot into a matched pair so the "race" exists on
  both sides.
- **Custom racial that scales:** pair the racial from `playercreateinfo_spell_custom` with a
  [custom spell](#09-spells) that triggers an [Eluna](#05-lua) effect, then surface it on the create-screen
  bar via `playercreateinfo_action`.
- **Lore drop on creation:** give the race a unique intro via `CinematicSequenceID` or a first-login
  [story](#06-story) cutscene/quest in its [custom starter zone](#15-world-editing).

---

## Custom-race checklist
- [ ] Chosen the **id** (existing slot for Route A; free id + a known core patch for Route B)
- [ ] `ChrRaces.dbc`: name, DisplayIDs, valid faction & `CinematicSequenceID`
- [ ] `CharSections.dbc`: skin/face/hair rows for **both sexes** pointing at real `.blp`s
- [ ] `CharStartOutfit.dbc`: the visible starter outfit per class+sex
- [ ] `CharBaseInfo`: a row for every allowed (race, class) pair
- [ ] `SkillRaceClassInfo.dbc`: skill/spell rows for each race+class combo
- [ ] `CreatureDisplayInfo` (if new models) resolves the DisplayIDs to `.m2`/`.blp`
- [ ] `playercreateinfo`: start map/zone/x,y,z/orientation
- [ ] `playercreateinfo_item`: starter gear (use `class = 0` for all-class items)
- [ ] Starting spells in the **right table for your core** (AC `_spell_custom` / TC `_spell`)
- [ ] `playercreateinfo_action`: abilities pre-slotted on the bar
- [ ] **Same DBCs** shipped to client MPQ **and** server `data/dbc/`
- [ ] **Route B only:** core patch applied + **recompiled**; create-UI unlocked
- [ ] worldserver **restarted**; a **new** character rolled and fully verified

---

## ✅ You learned
- A race has **two halves**: client **DBCs** (what you see/pick) and server **`playercreateinfo*` SQL** (what
  happens on create) — and both must agree, with DBCs shipped to client **and** `data/dbc/`.
- The **full file/table reference**: `ChrRaces` (hub), `CharSections`, `CharStartOutfit`, `CharBaseInfo`,
  `SkillRaceClassInfo`, `ChrClasses`/`CreatureDisplayInfo`, plus `playercreateinfo`,
  `playercreateinfo_item`, `playercreateinfo_spell_custom`/`_spell`, and `playercreateinfo_action` — each
  with what it controls and why.
- **Route A** (re-theme an existing slot — no recompile, the practical path) **step by step**, and **Route B**
  (a brand-new race id — DBCs **plus** a core patch + recompile + UI unlock) **honestly scoped**.
- The **AzerothCore vs TrinityCore** differences (notably the starting-spell table name), the **race/class
  mask** math, the **tools**, and the exact **symptoms** of the common mistakes.

Next: [Custom Classes, Talents & Glyphs](#22-classes-talents) — tweak what classes *do* (and honestly scope
the whole-new-class dream).
