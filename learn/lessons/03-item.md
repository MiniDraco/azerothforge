<!-- pass2-complete -->
# Custom Item / Weapon

> **The one idea:** an item is two halves that meet at a single number called the **displayid**.
> `item_template` (a row in the *world* database) carries the name, stats, and that number; the number
> indexes a row in `ItemDisplayInfo.dbc` (client + server) that names the **model, texture, and icon**. Match
> the number on both sides and the item appears correctly. Everything else in this lesson is plumbing around
> that one fact.

This is where we cross from **client-side** repainting ([Textures](#02-texture)) into **server-side**
content. After Lesson 02 you can recolor what already exists; here you *add* something brand-new — a named,
custom-stat weapon that drops into your bag. You'll do it twice: first the **easy way** (pure SQL, five
minutes, no client edits at all), then the **custom-art way** (your own model/texture/icon through a DBC row
and an MPQ patch). By the end, items stop being magic and become a table you own.

![Two halves meet at one number: item_template carries a displayid that indexes ItemDisplayInfo.dbc, which points at a model, texture, and icon. Path A reuses an existing displayid (pure SQL); Path B authors a new DBC row plus an MPQ patch.](assets/03-item.svg)

**What you'll build:** a custom epic 1H sword (entry `90000`), plus a four-item starter pack (plate chest,
caster staff, food, bag) to see how the type ids change the result.
**What you need:** a dev server from [Engine Setup](#01-engine) (for the SQL); add WDBX Editor + the ModKit
`build.ps1` ([Packaging](#18-packaging)) for the custom-art pass.
**Time:** ~5 minutes for the easy win, ~30 for custom art.

⬇ Example files to follow along:
[03-item-easy.sql](files/03-item-easy.sql) ·
[03-item-full-reference.sql](files/03-item-full-reference.sql) ·
[03-item-id-reference.sql](files/03-item-id-reference.sql) ·
[03-item-pack.sql](files/03-item-pack.sql) ·
[03-item-custom-art.sql](files/03-item-custom-art.sql) ·
[03-item-worked-example.sql](files/03-item-worked-example.sql) ·
[03-item-flags-reference.sql](files/03-item-flags-reference.sql) ·
[03-item-test-commands.txt](files/03-item-test-commands.txt)

> 💡 Do all of this on the **dev server** from [Engine Setup](#01-engine). `.additem <entry>` puts the item in
> your bag instantly, and `.reload item_template` makes SQL edits live without a restart.

---

## The display chain, in full

Before any toggles, internalize the data flow — debugging items is 90% knowing which link is broken.

| Link | Lives where | Holds | Identified by |
|---|---|---|---|
| `item_template` row | **world DB** (server, SQL) | name, stats, class, quality, price, `displayid` | `entry` |
| `displayid` value | inside that row | a pointer, nothing more | the integer itself |
| `ItemDisplayInfo.dbc` row | **client MPQ *and* server `data/dbc/`** | model file, texture file, icon file | `ID` (== the displayid) |
| model | client files (MPQ) | the 3D mesh you see | `.m2` / `.mdx` filename |
| texture | client files (MPQ) | the skin painted on the model | `.blp` filename |
| inventory icon | client files (MPQ) | the bag square | `Interface\ICONS\*.blp` |

Read it left to right: the SQL row says *"my look is number 31779."* The client opens
`ItemDisplayInfo.dbc`, finds row `ID = 31779`, and that row says *"use this model, this texture, this icon."*
The server keeps its **own copy** of the same DBC so it agrees with the client about what equips where.

> ⚠️ The single most common item bug is a **displayid that doesn't exist** in `ItemDisplayInfo.dbc`, or a
> client/server DBC **mismatch**. If art is wrong or invisible, you are almost always looking at one of those
> two. SQL stats can be perfect and the look still break — they are separate halves.

---

## Pass A — The easy win: a custom item with existing art

You can make a powerful, named, custom-stat item **without touching the client at all** by reusing an
existing item's `displayid`. No DBC, no MPQ, no restart — just SQL. Honestly, *most* "custom gear" on private
servers is exactly this; players never know the model was borrowed.

### Step 1 — Pick a look (find a displayid to borrow)

Find an existing item whose model you like and note its **displayid**.

- In-game: `.lookup item <name>` then inspect, or
- On a Wowhead-style 3.3.5a item database (each item page lists its display id), or
- `SELECT entry, name, displayid FROM item_template WHERE name LIKE '%sword%';` straight from MySQL.

For this lesson we borrow **31779** (a clean 1H sword model).

> 💡 The `displayid` is **not** the item's `entry`. The entry identifies the *database row*; the displayid
> identifies the *look*. Many different items happily share one displayid — that's the whole point of reuse.

### Step 2 — Write the SQL

Open the ready-made [03-item-easy.sql](files/03-item-easy.sql) (the minimal version) or
[03-item-full-reference.sql](files/03-item-full-reference.sql) (every column annotated). The minimal core:

```sql
DELETE FROM item_template WHERE entry = 90000;
INSERT INTO item_template
  (entry, class, subclass, name, displayid, Quality, InventoryType, ItemLevel,
   RequiredLevel, stackable, bonding, Material, sheath,
   dmg_min1, dmg_max1, dmg_type1, delay,
   stat_type1, stat_value1, stat_type2, stat_value2)
VALUES
  (90000, 2, 7, 'Blade of the Cheeky Bugger', 31779, 4, 21, 80,
   1, 1, 1, 1, 3,
   120, 220, 0, 1800,
   3, 40, 7, 60);     -- +40 Agility, +60 Stamina
```

> 💡 Always `DELETE ... WHERE entry = …` before the `INSERT`. It makes the file **re-runnable** (idempotent) —
> you can apply it a hundred times while iterating and never hit a duplicate-key error.

### Step 3 — Apply it and reload

Run the `.sql` against your **world database**, then tell the running server to re-read the table:

```sql
-- AzerothCore  : acore_world
-- TrinityCore  : world   (sometimes tc_world)
-- e.g.  mysql -u acore -p acore_world < 03-item-easy.sql
```
```
.reload item_template      -- in the server console, or as an in-game GM
```

`.reload item_template` avoids a restart — the change is live immediately. You only need a restart for **DBC**
changes (Pass B), never for SQL.

### Step 4 — Test it

```
.additem 90000
```

It's in your bag — named, epic, with your stats and the sword model you chose. That's a complete custom item.
The full command set (stacks, item sets, lookups, model-checking) is in
[03-item-test-commands.txt](files/03-item-test-commands.txt).

> 📸 *Screenshot slot: the new item in your bag with its tooltip showing name + stats → save as assets/shots/03-item-bag.png*

### Want variety fast? — the starter pack

[03-item-pack.sql](files/03-item-pack.sql) inserts four items in four different classes (plate chest, caster
staff, stack of food, 16-slot bag) so you can watch how `class` / `subclass` / `InventoryType` / `Quality`
change the outcome. Apply it, `.reload item_template`, then `.additem 90010` through `90013`.

---

## The `item_template` columns that matter — the full reference

This is the table you'll edit forever, so here is the **complete working set** of columns, grouped. Anything
not listed can safely stay at its default. The annotated INSERT in
[03-item-full-reference.sql](files/03-item-full-reference.sql) sets every one of these inline.

### Identity & type

| Column | Why / example |
|---|---|
| `entry` | unique item id. Use **≥ 60000** to stay clear of Blizzard data; we use `90000`. |
| `name` | the bag/tooltip name: `'Blade of the Cheeky Bugger'`. |
| `class` | top-level type. `2` = Weapon, `4` = Armor, `0` = Consumable, `1` = Container, `3` = Gem. |
| `subclass` | sub-type *within* the class. With class `2`, `7` = 1H Sword, `10` = Staff. |
| `InventoryType` | which paper-doll slot. `21` = Main-Hand, `17` = Two-Hand, `5` = Chest, `18` = Bag. |
| `displayid` | the look (an `ItemDisplayInfo.ID`). The whole reason this lesson exists. |
| `Quality` | tooltip color: `0` grey … `4` epic (purple) … `7` heirloom. Cosmetic + sort order. |
| `Flags` | bitmask of behaviors — `8` Heroic tag, `134217728` account-bound, `1048576` Unique-Equipped, `65536` Readable, `2` Conjured. **Add bits to combine.** Full list in [03-item-flags-reference.sql](files/03-item-flags-reference.sql). |
| `FlagsExtra` | second bitmask, mostly **faction-locking**: `1` = Horde-only, `2` = Alliance-only. |
| `SoundOverrideSubclass` | override the swing/impact sound to a different subclass; `-1` = use the subclass default. |

### Power & stats

| Column | Why / example |
|---|---|
| `ItemLevel` | drives armor/stat budgets and the iLvl shown in tooltip. Set to your tier (e.g. `80`). |
| `dmg_min1` / `dmg_max1` | weapon damage range, `120`–`220`. The tooltip averages these. |
| `dmg_min2` / `dmg_max2` / `dmg_type2` | a **second damage line** of a different school (e.g. a weapon that does physical + fire). Rare; leave `0`. |
| `dmg_type1` | damage school: `0` Physical, `1` Holy, `2` Fire, `3` Nature, `4` Frost, `5` Shadow, `6` Arcane. |
| `delay` | swing speed in **milliseconds**: `1800` reads as 1.80 speed. DPS = avg dmg ÷ (delay/1000). |
| `ammo_type` | for ranged weapons: `2` = Arrow, `3` = Bullet; `0` for melee. |
| `RangedModRange` | ranged-weapon range modifier (percent). `0` for melee. |
| `armor` | armor value (armor pieces and shields). |
| `block` | shield block value (shields only). |
| `holy_res` / `fire_res` / `nature_res` / `frost_res` / `shadow_res` / `arcane_res` | the six **resistance** columns; set for resist gear (e.g. `frost_res 40`). |
| `RandomProperty` / `RandomSuffix` | enable "of the Bear"-style random enchant rolls — `RandomProperty > 0` picks from a suffix group; `RandomSuffix` forces one. Leave `0` for a fixed item. |
| `StatsCount` | how many `stat_typeN` slots are actually used — set it or the client may ignore stats. |
| `stat_type1..10` | which stat each slot grants — `3` Agility, `4` Strength, `7` Stamina, `27` Spell Power… |
| `stat_value1..10` | the amount for that slot: `40`, `60`, … |

Full id lists (every `class`/`subclass`/`InventoryType`/`Quality`/`stat_type`) are in
[03-item-id-reference.sql](files/03-item-id-reference.sql) — keep it open while building.

### Restrictions & gating

| Column | Why / example |
|---|---|
| `RequiredLevel` | min character level to equip/use. |
| `AllowableClass` | class **bitmask**: Warrior 1 + DK 32 + Paladin 2 = `35` for plate DPS; `-1` = all. |
| `AllowableRace` | race bitmask, same idea; `-1` = all. |
| `RequiredSkill` / `RequiredSkillRank` | gate behind a profession/skill line. |
| `RequiredReputationFaction` / `RequiredReputationRank` | gate behind reputation (`7` = exalted). See [Achievements/Titles/Factions](#23-achievements-titles-factions). |
| `requiredspell` | the player must know this spell to use the item. |
| `RequiredDisenchantSkill` | enchanting skill needed to disenchant it. |
| `maxcount` | max you may **own** (`0` = unlimited); pairs with `ItemLimitCategory` for shared caps. |

### Economy, binding & durability

| Column | Why / example |
|---|---|
| `bonding` | `0` none, `1` BoP, `2` BoE, `3` BoU(on-use), `4` quest, `5` BoA. Defines tradeability. |
| `BuyPrice` / `SellPrice` | vendor buy/sell cost in **copper**. `0` buy = not sold by vendors. |
| `BuyCount` | how many you get per vendor purchase (e.g. `5` arrows). |
| `stackable` | max stack size: `1` for gear, `20` for food, `200` for some reagents. |
| `MaxDurability` | durability points; `0` = indestructible. |
| `Duration` | seconds until the item self-destroys (`0` = permanent) — great for event tokens. |
| `ContainerSlots` | slot count for bags (class `1`). |
| `BagFamily` | restricts a bag/quiver to a content type — bitmask: `1` Arrows, `2` Bullets, `32` Herbs, `512` Gems, `1024` Mining, etc. `0` = normal bag. |
| `ItemLimitCategory` | shared "unique" cap group (e.g. only N of these gems equipped at once); references `ItemLimitCategory.dbc`. |
| `HolidayId` | only usable during a matching world event/holiday (`Holidays.dbc`). |

### Behavior & hooks

| Column | Why / example |
|---|---|
| `description` | yellow flavor text in the tooltip. |
| `spellid_1..5` + `spelltrigger_1..5` | **on-use / on-equip spells** — this is how a trinket "casts" or a potion heals. `spelltrigger` `0` on-use, `1` on-equip, `2` chance-on-hit, `6` learn-spell (recipes/mounts), `7` on-use (consumed). |
| `spellcharges_1..5` | uses before the spell is spent. `0` = infinite; a negative value (e.g. `-1`) consumes/destroys the item when it hits 0 (potions, scrolls). |
| `spellppmRate_1..5` | for `spelltrigger 2` (proc): **procs per minute**. `4.0` ≈ four procs/min scaled by weapon speed. Ignored unless trigger is chance-on-hit. |
| `spellcooldown_1..5` / `spellcategory_1..5` / `spellcategorycooldown_1..5` | on-use cooldown (ms), the shared-cooldown category, and that category's cooldown — how trinkets share a 2-min CD with potions, etc. |
| `startquest` | quest id this item begins when right-clicked. |
| `PageText` / `PageMaterial` / `LanguageID` | makes the item a **readable** book/letter. |
| `lockid` | `Lock.dbc` id for locked boxes & keys. |
| `itemset` | `ItemSet.dbc` id for set bonuses — see [Item Sets & Gems](#28-item-sets-gems). |
| `FoodType` | pet-food category for hunter pets: `1` Meat, `2` Fish, `3` Cheese, `4` Bread, `5` Fungus, `6` Fruit (food items, class `0`/subclass `5`). |
| `ScriptName` | a C++ item script name for advanced behavior — see [C++ Scripting](#20-cpp). |
| `sheath` | how a weapon sheathes on the body: `3` = 1H on hip, `1` = 2H on back. Cosmetic. |
| `Material` | impact/hit **sound** material (metal, cloth…). Cosmetic. |

> 💡 **On-use/on-equip spells are the real power-up.** Damage and stats are just numbers; the moment you wire
> a `spellid_N` you get trinkets, potions, lifesteal procs, and clickies. Build the spell first
> ([Custom Spells](#09-spells)), then point `spellid_1` at it with the right `spelltrigger`.

> 💡 **Bitmask columns trip everyone up.** `Flags`, `FlagsExtra`, `AllowableClass`, `AllowableRace`, and
> `BagFamily` are **bitmasks** — you *add* the bits you want, you don't pick one. `class`, `subclass`,
> `Quality`, `InventoryType`, `bonding`, and `spelltrigger` are **plain values** — pick exactly one. Confusing
> the two is the #1 reason a flag "doesn't work." Every flag bit, FlagsExtra bit, spelltrigger value, FoodType,
> and BagFamily bit is spelled out in [03-item-flags-reference.sql](files/03-item-flags-reference.sql).

---

## A complete worked example — a lifesteal, account-bound proc sword

The two passes above show the *mechanics*; this is the whole thing **in one go** — stats, an on-hit proc, and
account-binding — using a borrowed displayid so it needs no client edits and no restart. The ready-to-run file
is [03-item-worked-example.sql](files/03-item-worked-example.sql).

**Goal:** entry `90020`, an epic 1H sword called *Lifesteal Blade of the Cheeky Bugger* that has +40 Agi / +60
Sta / +25 Crit, leeches life ~4 times a minute on hit, and binds to your account so you can mail it to your own
alts.

**1 — (optional) build the proc spell.** We reuse a stock proc here so the file runs as-is. For a *custom*
leech, author the spell first ([Custom Spells](#09-spells)) and note its id — that's all `spellid_1` needs.

**2 — write the row.** The key fields beyond the easy-win sword:

```sql
DELETE FROM item_template WHERE entry = 90020;
INSERT INTO item_template
  (entry, class, subclass, name, displayid, Quality, Flags, InventoryType,
   ItemLevel, RequiredLevel, bonding, stackable, Material, sheath,
   dmg_min1, dmg_max1, dmg_type1, delay,
   StatsCount, stat_type1, stat_value1, stat_type2, stat_value2, stat_type3, stat_value3,
   spellid_1, spelltrigger_1, spellppmRate_1,
   SellPrice, MaxDurability, description)
VALUES
  (90020, 2, 7, 'Lifesteal Blade of the Cheeky Bugger', 31779, 4,
   134217728,            -- Flags: 134217728 = Account-bound bit
   21, 80, 1,
   5,                    -- bonding 5 = Bind-to-Account (must match the BoA flag)
   1, 1, 3,
   120, 220, 0, 1800,
   3, 3, 40, 7, 60, 32, 25,   -- StatsCount 3: +40 Agi, +60 Sta, +25 Crit
   18796, 2, 4.0,        -- proc spell, spelltrigger 2 = chance-on-hit, 4.0 procs/min
   50000, 105, 'It gives, but mostly it takes. Cheekily.');
```

> ⚠️ For BoA you set **two** things that must agree: the `Flags` account-bound bit (`134217728`) **and**
> `bonding = 5`. The flag drives the "Binds to account" tooltip line; `bonding` drives the actual mail/trade
> rules. Set only one and the item behaves inconsistently.

**3 — apply, reload, add:**

```sql
-- AzerothCore:  mysql -u acore   -p acore_world < 03-item-worked-example.sql
-- TrinityCore:  mysql -u trinity -p world       < 03-item-worked-example.sql
```
```
.reload item_template
.additem 90020
```

**4 — expected in-game result:**

- A **purple** *Lifesteal Blade of the Cheeky Bugger* in your bag.
- Tooltip: `120 - 220 Damage`, `Speed 1.80`, `+40 Agility`, `+60 Stamina`, `+25 Crit Rating`, a
  `Chance on hit:` line, `Binds to account`, and the yellow flavor text.
- Equip it, attack a **target dummy** (`/console showsheathe 1` to see the model drawn): the proc fires roughly
  4×/min and heals you.
- `.mail` or in-game mail it to **your own alt** → it can be received (BoA); try a different account and the
  mail bounces.

That single row exercises identity, stats, a bitmask flag, a value-typed `bonding`, and the spell-field family
— the four areas people most often get wrong. Once this works, every other item is a variation on it.

---

## Pass B — Custom art: your own model / texture / icon

When you want a *new look* rather than a borrowed one, you add a row to **`ItemDisplayInfo.dbc`** and point
your item's `displayid` at it. This is the same client-side override idea from [Textures](#02-texture), now
driving an item instead of repainting one.

### Step 1 — Get the art

Three escalating levels of effort — pick what you need:

| Approach | Effort | How |
|---|---|---|
| **Reskin** (recolor) | lowest | extract an existing weapon's `.blp` with wow.export, recolor the PNG, repack — the exact [Textures](#02-texture) loop. The model is unchanged; only the skin differs. |
| **New icon only** | low | paint a 64×64 PNG under `Interface\ICONS\`; the build converts it to `.blp`. Cheap way to make a borrowed model *feel* custom in the bag. |
| **New model** | high | author or port a model to WotLK `.m2` — see [Custom Creature & Model](#04-creature) for the modeling toolchain (it's the same `.m2` pipeline). |

### Step 2 — Add the `ItemDisplayInfo.dbc` row

Open **`ItemDisplayInfo.dbc`** in **WDBX Editor**, **duplicate** a similar existing row, and set:

| Field | Put | Why |
|---|---|---|
| `ID` | a new unused id (note it — **this is your displayid**) | the number your SQL will point at |
| `ModelName[0]` | weapon model base name, e.g. `Sword_1H_CheekyBugger_01.mdx` | the mesh the client loads |
| `ModelName[1]` | second model for **2H/dual** pieces (off-hand half) | leave default for a simple 1H |
| `ModelTexture[0]` | your texture name (no `.blp` extension) | the skin painted on the model |
| `ModelTexture[1]` | texture for the second model, if any | matches `ModelName[1]` |
| `InventoryIcon[0]` | icon name, e.g. `INV_Sword_Cheeky` | the bag square |
| `InventoryIcon[1]` | secondary icon (rarely used) | usually leave default |
| `GeosetGroup[0..2]` | which mesh sub-pieces show (armor geosets) | controls e.g. tabard/cloak/sleeve variants |
| `Flags` | display flags | leave as the duplicated row's value unless you know why |
| `SpellVisualID` | a glow/particle effect attached to the item | optional flair (fiery weapons, etc.) |
| `GroupSoundIndex` | which sound set the item uses | cosmetic |
| `HelmetGeosetVis[0..1]` | hides hair/facial geosets for helms | only relevant to head gear |

> ⚠️ For weapons the model field uses the `.mdx`/`.m2` **base name**, and `ModelTexture[0]` **must not be
> empty** or the client can crash on equip. Field meanings:
> [ItemDisplayInfo on wowdev.wiki](https://wowdev.wiki/DB/ItemDisplayInfo).

> 📸 *Screenshot slot: WDBX Editor showing the duplicated ItemDisplayInfo row with your new ID, model, texture, and icon filled in → save as assets/shots/03-item-wdbx.png*

### Step 3 — Lay the files in the ModKit

Mirror the **exact in-game paths** under `20-source/` so the build packs them where the client expects:

```
20-source/dbc/ItemDisplayInfo.dbc                              (your edited DBC)
20-source/client/Item/ObjectComponents/Weapon/Sword_1H_CheekyBugger_01.m2
20-source/textures/Item/ObjectComponents/Weapon/Sword_1H_CheekyBugger_01.png
20-source/textures/Interface/ICONS/INV_Sword_Cheeky.png
```

### Step 4 — Build + deploy

From the `WoW-ModKit` folder:

```powershell
powershell -ExecutionPolicy Bypass -File build.ps1
```

This packs the model, texture, and icon **and** the DBC into `patch-MOD.MPQ`, drops that into the client,
**and** copies `ItemDisplayInfo.dbc` to `server-deploy/dbc/`. Place that DBC in your server's `data/dbc/` and
**restart the worldserver** — DBC is read only at startup, so it needs a restart (unlike SQL). The packaging
mechanics live in [Packaging & MPQ](#18-packaging).

> ⚠️ The same `ItemDisplayInfo.dbc` row must exist in the **client MPQ** *and* the server's `data/dbc/`. If
> they disagree, client and server see different art and the item may show wrong or invisible. The build keeps
> both in sync from `20-source/dbc/` — never hand-edit only one side.

### Step 5 — Point your item at it

In your SQL, set `item_template.displayid` to the new `ItemDisplayInfo.ID`, then reload and re-add. The SQL
side is [03-item-custom-art.sql](files/03-item-custom-art.sql):

```sql
UPDATE item_template SET displayid = <your_new_ID> WHERE entry = 90000;
```
```
.reload item_template
.additem 90000
```

The DBC + model/texture/icon are built through the ModKit, **not** through SQL — SQL only ever carries the
pointer (`displayid`).

> 📸 *Screenshot slot: the item equipped on your character showing the new custom model + icon → save as assets/shots/03-item-ingame.png*

---

## Tools

| Tool | What it does | Where to get it |
|---|---|---|
| **HeidiSQL / MySQL Workbench** | run your `item_template` SQL, browse rows, find displayids | heidisql.com / mysql.com |
| **WDBX Editor** | open/edit/save `ItemDisplayInfo.dbc` and other DBCs | github.com/WowDevTools/WDBXEditor |
| **wow.export** | extract existing models, textures, and icons to reskin/borrow | github.com/Kruithne/wow.export |
| **BLPConverter / build.ps1** | convert PNG↔BLP for textures & icons; pack the MPQ | the ModKit, see [Packaging](#18-packaging) |
| **Ladik's MPQ Editor** | inspect what actually got packed into `patch-MOD.MPQ` | zezula.net |
| **Keira3 (AzerothCore)** | a web GUI editor for `item_template` (and most world tables) | github.com/azerothcore/Keira3 |
| **A Wowhead-style 3.3.5a DB** | look up existing items, their displayids, icons, model names | community LK databases |
| **In-game GM commands** | `.additem`, `.reload item_template`, `.lookup item` to test live | built into the core |

> 💡 **Keira3** is worth installing if SQL makes your eyes glaze — it's a form-based editor that writes the
> exact same `item_template` rows, with dropdowns for `class`/`subclass`/`Quality`. Great for learning which
> column is which, then graduate to raw SQL for batch work.

---

## Things to try

- **Borrow a flashy displayid.** Find a raid weapon's displayid and slap it on a level-1 trainer reward — see
  how cheap a "cool" item is when you reuse art.
- **Make a stat sandbox trinket.** Class `4`, subclass `0` (Misc), `InventoryType 12` (Trinket), with an
  on-use `spellid_1` pointing at a buff spell ([Custom Spells](#09-spells)). Now you have a clicky.
- **Build a set.** Give 2–3 pieces the same `itemset` id and define bonuses — see [Item Sets & Gems](#28-item-sets-gems).
- **Account-bound heirloom.** Set `Quality 7` and the BoA flag, then test mailing it between your own characters.
- **Self-destructing event token.** Set `Duration` to 3600 and watch it vanish after an hour — perfect for
  [Events & Triggers](#27-events-triggers).
- **Class/race lock it.** Compute an `AllowableClass` bitmask (e.g. `35`) and confirm other classes can't equip it.
- **Vendor it.** Add the item to an NPC's inventory and buy it — that's [Vendors & Loot](#07-vendors-loot).
- **Drop it.** Put it on a creature's loot table and farm it — also [Vendors & Loot](#07-vendors-loot).
- **Icon-only custom.** Keep a borrowed model but ship a custom `InventoryIcon[0]` — cheapest "feels custom."

---

## AzerothCore vs TrinityCore

| Topic | AzerothCore | TrinityCore |
|---|---|---|
| World DB name | `acore_world` | `world` (sometimes `tc_world`) |
| DB user (default) | `acore` | `trinity` |
| `item_template` schema | identical column names | identical column names — the SQL here runs on both |
| `item_template` overrides | optional `item_template_locale` for translations; some forks add a `_dbc` overlay | `item_template_locale`; TC also generates `item_template` partly from `Item-sparse.db2` on later branches (3.3.5 still pure SQL) |
| Reload command | `.reload item_template` | `.reload item_template` (same) |
| `.additem` / `.additemset` | identical | identical |
| DBC handling | client MPQ + server `data/dbc/` must match | same |
| DBC source folder | `data/dbc/` under the configured `DataDir` | `data/dbc/` under `DataDir` (same) |
| GUI helper | **Keira3** (official, maintained) | community editors / Keira3 forks (point Keira3 at the `world` DB) |
| On-use/proc spell system | reads `spellid_N` family directly; mod-based item systems available | reads `spellid_N` family directly; C++ `ScriptName` hooks / custom patches |
| Random enchants | `RandomProperty`/`RandomSuffix` + `item_enchantment_template` | same tables, same columns |
| Where the wiki lives | azerothcore.org/wiki/item_template | trinitycore.atlassian.net (Wiki → item_template) |

The big one to remember is the **world database name and DB user** — point your `mysql` command at the right
schema (`acore_world` vs `world`) with the right login (`acore` vs `trinity`). Every `item_template` column
name, the reload command, `.additem`, and DBC behavior are **identical** on both cores for 3.3.5a, so a `.sql`
file written for one applies unchanged to the other.

---

## If it didn't work

| You see | Likely cause | Fix |
|---|---|---|
| Item not appearing on `.additem` | table not reloaded / wrong DB | run `.reload item_template`; confirm you applied the SQL to the **world** DB (`acore_world` / `world`) |
| Red question-mark icon | icon `.blp` not in the MPQ | confirm the icon is packed under `Interface\ICONS\` and the name matches `InventoryIcon[0]` exactly |
| Invisible or wrong model | DBC mismatch | ensure the *same* `ItemDisplayInfo.dbc` row is in both the client MPQ and server `data/dbc/`, then **restart** the worldserver |
| Client crash on equip | empty `ModelTexture[0]` | the texture field must not be blank — set a valid texture name (no `.blp`) |
| Stats missing in tooltip | `StatsCount` too low / `0` | set `StatsCount` to the number of `stat_typeN` slots you filled |
| "You can't use that item" | class/race/level/skill gate | check `AllowableClass`, `AllowableRace`, `RequiredLevel`, `RequiredSkill` |
| On-use spell does nothing | `spelltrigger` wrong or spell missing | `spelltrigger 0` = on-use; make sure the `spellid_N` exists ([Spells](#09-spells)) |
| Proc never fires | `spelltrigger` not `2`, or `spellppmRate_N` is `0` | chance-on-hit needs `spelltrigger = 2` **and** `spellppmRate_N > 0` |
| Duplicate-key error on apply | re-running an `INSERT` | put a `DELETE FROM item_template WHERE entry = …` before it (idempotent) |
| `.additem` says "Item not found" | `entry` mismatch or SQL hit the wrong DB | confirm the `entry` you typed equals the row's `entry`, and you applied to the **world** DB |
| Flag has no effect (e.g. not account-bound) | treated a **bitmask** as a single value, or `Flags`/`bonding` disagree | add the correct bit (`134217728` for BoA) **and** set the matching `bonding` (`5` for BoA) |
| Tooltip shows wrong stats / odd numbers | edited a **value** column as if it were a mask, or `stat_value` on a `0`/none `stat_type` | each `stat_typeN` is a single id; pair it with a `stat_valueN`; set `StatsCount` to the count used |
| Wrong faction can use it | `FlagsExtra` not set | `FlagsExtra = 1` Horde-only, `2` Alliance-only |
| Negative number stored as huge value | column is **unsigned**; a `-1` you meant for "all" overflowed | `AllowableClass`/`AllowableRace` accept `-1` (signed) for "all"; don't put `-1` in unsigned columns like `displayid` |
| Custom model fine in bag but invisible when equipped | `ModelTexture[0]` blank, or model path wrong inside the MPQ | set a valid `ModelTexture[0]`; verify the `.m2` path in the MPQ matches `ModelName[0]` exactly |
| Works for you (GM) but not for players | you're a GM with elevated item access, or only client patch shipped | test on a non-GM account; make sure players have the **client MPQ**; SQL/DBC must be deployed to the live realm |

---

## Common mistakes & gotchas

The traps people actually hit on custom items, in rough order of frequency:

- **`.reload` vs restart.** SQL (`item_template`) goes live with `.reload item_template` — **no restart**. DBC
  (`ItemDisplayInfo.dbc`, Pass B) is read **only at startup** — you **must restart** the worldserver. Editing a
  DBC and reloading does nothing.
- **Client *and* server DBC, both.** For custom art the **same** `ItemDisplayInfo.dbc` row must live in the
  client MPQ **and** the server's `data/dbc/`. One side only = wrong/invisible model. The ModKit build keeps
  both in sync from `20-source/dbc/` — never hand-edit only one.
- **`displayid` ≠ `entry`.** `entry` is the row id you `.additem`; `displayid` is the look. Pointing `displayid`
  at an `entry` (or a non-existent `ItemDisplayInfo.ID`) gives a missing/invisible model.
- **Bitmask vs value.** `Flags`, `FlagsExtra`, `AllowableClass`, `AllowableRace`, `BagFamily` are **bitmasks**
  (add bits). `class`, `subclass`, `Quality`, `InventoryType`, `bonding`, `spelltrigger`, `stat_type` are
  **single values**. Adding values you shouldn't (or "picking one" from a mask) silently misbehaves.
- **`StatsCount` left at 0.** If you fill `stat_type1..N` but leave `StatsCount = 0`, the client may show **no
  stats**. Always set `StatsCount` to the number of filled slots.
- **BoA needs two fields.** Account-bound = `Flags` bit `134217728` **and** `bonding = 5`. Same for the tooltip
  vs the actual binding behavior — set both.
- **Custom-id range.** Use `entry >= 60000` (we use `90000+`) so a core/content update never collides with your
  items. Same caution for custom `ItemDisplayInfo.ID` — pick high, unused ids and write them down.
- **Signed vs unsigned.** `AllowableClass`/`AllowableRace` use `-1` for "all" (signed). Don't put `-1` in
  unsigned columns (`displayid`, `entry`) — it wraps to a huge number.
- **AC vs TC connection.** Wrong DB (`acore_world` vs `world`) or wrong user (`acore` vs `trinity`) is the
  silent killer — the SQL "succeeds" against the wrong schema and `.additem` finds nothing.
- **Icon path is literal.** The `InventoryIcon[0]` name must match a `.blp` under `Interface\ICONS\` exactly
  (no extension in the DBC field, `.blp` on disk). A mismatch = the red `?` icon.
- **Empty `ModelTexture[0]` crashes the client on equip** for custom weapon displays. Never leave it blank.
- **GM vs player testing.** A GM account can sometimes see/use things a normal player can't (and players need
  the client MPQ). Always do a final test on a vanilla account.

---

## FAQ

**Q: What's the difference between `entry` and `displayid`, really?**
`entry` is the primary key of the `item_template` row — the number you type in `.additem` and the number loot
tables and vendors reference. `displayid` is just a pointer **inside** that row to an `ItemDisplayInfo.dbc`
row, which holds the model/texture/icon. Hundreds of items can share one `displayid`; each item has its own
unique `entry`.

**Q: Do I ever need to restart the server for a normal (Pass A) custom item?**
No. Pure-SQL items go live with `.reload item_template`. You only restart for **DBC** changes (Pass B custom
art), because DBCs are loaded once at startup.

**Q: I changed the SQL but the tooltip in-game didn't update. Why?**
The client **caches** item data. After `.reload item_template`, re-acquire the item (`.additem` a fresh one) —
an existing copy in your bag may still show the old tooltip until relog. For art/DBC you must restart and the
player must have the updated MPQ.

**Q: Can I give an item an on-use ability without writing C++?**
Yes — point `spellid_1` at any existing or custom spell and set `spelltrigger_1` (`0` on-use, `1` on-equip,
`2` chance-on-hit). You only need C++ (`ScriptName`) for behavior a spell can't express. Build custom spells in
[Custom Spells](#09-spells).

**Q: How do I find a good `displayid` to borrow?**
`SELECT entry, name, displayid FROM item_template WHERE name LIKE '%sword%';` in the world DB, or look the item
up on a 3.3.5a Wowhead-style database (the item page lists its display id), or `.lookup item <name>` in-game and
inspect. The display id is the look; copy it into your row.

**Q: Will my custom item work for other players, or just me?**
Pure-SQL items (Pass A) work for everyone the moment the SQL is on the live realm and reloaded — no client files
needed. **Custom-art** items (Pass B) require every player to have your `patch-MOD.MPQ`; without it they see a
missing/default model even though stats are correct.

**Q: What's the safe id range for custom items so I don't collide with Blizzard or core updates?**
Use `entry >= 60000` (this lesson uses the `90000` block). Blizzard's 3.3.5a data stays well below that, and
AzerothCore/TrinityCore content patches won't reach into the high custom range. Keep a list of the ids you've
used.

**Q: My account-bound item won't mail to my alt. What's wrong?**
You probably set only one of the two BoA controls. Account-bound needs `Flags` bit `134217728` **and**
`bonding = 5`. Also confirm both characters are on the **same account** — BoA is per-account, not per-realm-wide.

---

## Checklist

- [ ] Picked or built a `displayid` and confirmed it exists in `ItemDisplayInfo.dbc`
- [ ] `item_template` row inserted with correct `class` / `subclass` / `InventoryType` / `Quality`
- [ ] `StatsCount` matches the number of `stat_typeN` slots used
- [ ] SQL applied to the **world** DB (`acore_world` / `world`) and `.reload item_template` run
- [ ] `.additem <entry>` shows the item with the right name, stats, and look
- [ ] (Custom art) new `ItemDisplayInfo.dbc` row built into **both** client MPQ and server `data/dbc/`
- [ ] (Custom art) worldserver **restarted** after the DBC change
- [ ] Model checked both **sheathed and drawn**, and the icon shows in the bag
- [ ] Binding / level / class gates behave as intended
- [ ] SQL file is **idempotent** (`DELETE` before `INSERT`) so it re-applies cleanly

---

## ✅ You learned

- An item = `item_template` (SQL) + a `displayid` → `ItemDisplayInfo.dbc` → model / texture / icon.
- The **5-minute Path A** (reuse a displayid, pure SQL) *and* the full **Path B** custom-art path (new DBC row
  + model/texture/icon + MPQ).
- The **complete `item_template` column reference** — identity, power, gating, economy, behavior — each with
  what it does and why, plus the full id tables for `class`/`subclass`/`InventoryType`/`Quality`/`stat_type`.
- That SQL reloads **live** but DBC changes need a **restart**, and that the DBC must match on client *and*
  server.
- A full **worked example** (a stat + on-hit-proc + account-bound sword in one row), the complete **bitmask
  reference** ([03-item-flags-reference.sql](files/03-item-flags-reference.sql)), **common mistakes**, and an **FAQ**.
- The real **tools**, a batch of **experiments to try**, the deeper AzerothCore vs TrinityCore differences, and
  a troubleshooting table.

Next: [Custom Creature & Model](#04-creature) — the full modeling pipeline, where DisplayIDs really come
alive. Then put your item in the world via [Vendors & Loot](#07-vendors-loot) and power it up with
[Custom Spells](#09-spells).
