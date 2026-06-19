<!-- pass2-complete -->
# Professions, Skills & Recipes

Crafting in 3.3.5 is **a spell system wearing a costume**. There is no separate "crafting engine": a recipe
is just a **spell** whose effect *creates an item* and whose cast *consumes reagents*, filed under a
**skill line** (the profession) and gated by a **required skill level**. Once you internalise that one fact,
every part of professions falls into place — adding a recipe, a gathering node, or an entire custom
profession is the same handful of moving parts wired together in different ways. This lesson lays out
**every** table, DBC, column, and id you need, each with what it does and a concrete why/example, then walks
a complete custom recipe and custom profession end to end.

> **The whole model in one line:** a profession is a **`SkillLine.dbc`** row; a recipe is a **`Spell.dbc`**
> row (Effect = *CreateItem*, with `Reagent[0..7]`) that **`SkillLineAbility.dbc`** ties to that skill line
> at a minimum skill level; players **learn** the recipe spell either from a **trainer** or by **using a
> pattern item** (`item_template` whose `spellid_1` *teaches* the craft spell).

![How a recipe is wired: SkillLine.dbc is the profession; SkillLineAbility.dbc links a craft Spell.dbc (Effect=CreateItem, Reagent[0..7], Totem tool) to that skill line at a minimum skill; the craft spell creates a result item_template; a recipe item_template teaches the craft spell; the player learns it from a trainer or by using the pattern](assets/24-professions.svg)

⬇ Downloadable examples (full, commented, ready to apply):
[custom recipe (plans → weapon)](files/24-professions-custom-recipe.sql) ·
[gathering node (mining vein)](files/24-professions-gathering-node.sql) ·
[whole custom profession + trainer](files/24-professions-custom-profession.sql) ·
[diagnostics & repair SQL](files/24-professions-troubleshooting.sql)

This lesson builds on the display→model pattern from [Items](#03-item), the spell anatomy from
[Spells](#09-spells), trainers/vendors from [Vendors & Loot](#07-vendors-loot), and gathering nodes reuse
[GameObjects](#11-gameobjects). Know where your databases and `dbc/` folder live from [Engine Setup](#01-engine).

> 💡 **Tip:** edit recipes in **Keira3** (web DB editor) for the SQL `item_template` rows, and a DBC editor
> (**WDBX**, **DBCUtil**, or Keira3's DBC tab) for `Spell.dbc` / `SkillLineAbility.dbc` / `SkillLine.dbc`.
> Knowing the raw fields below still makes you fast and lets you read Blizzard's own recipes to copy a
> working pattern.

---

## SQL vs DBC — what lives where (read this first)

The single biggest source of confusion with professions is that the pieces are split across **two storage
systems**. Get this map straight and nothing else is hard.

| Piece | Storage | Database / file | Hot-reload? |
|---|---|---|---|
| The profession (skill line) | **DBC** | `SkillLine.dbc` (client **and** server `dbc/`) | ❌ restart |
| Recipe ↔ skill link + min skill | **DBC** | `SkillLineAbility.dbc` (client + server) | ❌ restart |
| The craft spell (reagents → item) | **DBC** | `Spell.dbc` (client + server) | ❌ restart |
| Skill-up colour tiers (orange/grey) | **DBC** | `SkillLineAbility.dbc` (the *Trivial* fields) | ❌ restart |
| The result item (what you craft) | **SQL** | `item_template` (world DB) | ✅ `.reload item_template` |
| The recipe/pattern item | **SQL** | `item_template` (world DB) | ✅ `.reload item_template` |
| Who sells the pattern | **SQL** | `npc_vendor` (world DB) | ✅ `.reload npc_vendor` |
| Who trains the profession | **SQL** | `trainer` / `trainer_spell` (or `npc_trainer`) | ✅ reload |
| Gathering node (herb/ore/etc.) | **SQL** | `gameobject_template` + `gameobject_loot_template` | ✅ reload templates |
| Gathering-skill lock on the node | **DBC** | `Lock.dbc` (client + server) | ❌ restart |
| Skill caps & gain rates | **config** | `worldserver.conf` | restart (or `.reload config` partial) |

> ⚠️ **The golden rule of DBC edits:** every `.dbc` you change must be shipped to **two places** — the
> **client** (inside a `patch-Z.MPQ`, in `DBFilesClient\`) *and* the **server** (`<core>/data/dbc/`). If the
> server has the recipe but the client doesn't, the player's recipe window won't show it (or shows blanks).
> If the client has it but the server doesn't, the craft fails server-side. DBCs **load at startup only** —
> there is no `.reload` for them.

> 💡 **AzerothCore shortcut — `spell_dbc`:** modern AzerothCore can read **spell** overrides from a WORLD
> table called `spell_dbc`, letting you add/override the *craft spell* with plain SQL and no `Spell.dbc` edit
> on the server. The **client still needs** the `Spell.dbc` + `SkillLineAbility.dbc` rows to *display* the
> recipe, so it saves a server-side step, not a client one. TrinityCore has no such table — it always edits
> `Spell.dbc`. (See the optional `spell_dbc` block in the custom-recipe download.)

---

## The profession itself — `SkillLine.dbc`

A profession (Blacksmithing, Herbalism, your custom "Runeforging") is one row in `SkillLine.dbc`. The fields
that matter:

| Field | What it does | Why / example |
|---|---|---|
| `ID` | the skill-line id every other piece references | Blacksmithing = **164**; you reuse this number in `SkillLineAbility.SkillLine`, `Lock.dbc`, `RequiredSkill` |
| `CategoryID` | which tab/group it shows under (from `SkillLineCategory.dbc`) | **11** = primary *Profession* (2-cap), **7** = *secondary* (Cooking/First Aid/Fishing), **6** = weapon, **9** = armor, **10** = class |
| `DisplayName_Lang_enUS` | the name shown in the skill/spell book | `"Runeforging"` — must be set or the tab is blank |
| `Description_Lang_enUS` | flavour text | shown in some tooltips; optional |
| `SkillCostsID` | training cost curve (`SkillCostsData.dbc`) | usually `0`; vanilla professions use it for trainer pricing tiers |
| `CanLink` | can other players *link* it in chat / view it | `1` for normal professions so "Linked: Blacksmithing" works |
| `SpellIconID` | icon for the profession | matches an `SpellIcon.dbc` id |

**The full primary-profession skill-line ids** (you'll reference these constantly — `RequiredSkill`,
`SkillLineAbility.SkillLine`, gathering `Lock.dbc` skills):

| Profession | `SkillLine` id | Type |
|---|---|---|
| Alchemy | 171 | crafting |
| Blacksmithing | 164 | crafting |
| Enchanting | 333 | crafting |
| Engineering | 202 | crafting |
| Herbalism | 182 | gathering |
| Inscription | 773 | crafting |
| Jewelcrafting | 755 | crafting |
| Leatherworking | 165 | crafting |
| Mining | 186 | gathering (skill), 186 also "Mining" tab |
| Skinning | 393 | gathering |
| Tailoring | 197 | crafting |
| **Secondary:** Cooking | 185 | secondary |
| First Aid | 129 | secondary |
| Fishing | 356 | secondary |

> ⚠️ **Mining is two numbers** in practice: the *profession skill line* is **186**, but the *lock index*
> used in `Lock.dbc` to require mining is **2** (see the Gathering section). Don't confuse the skill-line id
> with the lock-type index.

---

## The recipe = a craft `Spell.dbc` row

The recipe is a spell. The fields that turn a spell into a craft:

| Spell.dbc field | What it does | Why / example |
|---|---|---|
| `Effect[0]` | the effect type | **24** = `SPELL_EFFECT_CREATE_ITEM` — *makes* the result item. (Enchants use **53** `ENCHANT_ITEM`; gathering "mine/herb" uses skill effects.) |
| `EffectItemType[0]` | which item to create | the result `item_template.entry`, e.g. `900250` |
| `EffectBasePoints[0]` | how many to make, **minus 1** | `0` → 1 item; `4` → 5 items (e.g. crafting 5 bolts of cloth) |
| `EffectImplicitTargetA[0]` | who gets it | **1** = `TARGET_UNIT_CASTER` (the crafter) |
| `Reagent[0..7]` | up to **8** required reagents (item entries) | `Reagent[0]=12359` Thorium Bar, `Reagent[1]=12655` Eternium Bar — consumed on craft |
| `ReagentCount[0..7]` | how many of each reagent | `8` and `4` for the above |
| `Totem[0..1]` | required **tool/totem item** the caster must possess | `5956` = Blacksmith Hammer; Mining = a pick; some recipes need a flux/skinning knife. The tool is *not consumed* |
| `EquippedItemClass` / `...SubClassMask` | tool the caster must have equipped | rarely needed for crafts; used by weapon-skill spells |
| `CastingTimeIndex` | cast time (from `SpellCastTimes.dbc`) | crafts usually have a short bar; `1` is a common index |
| `RangeIndex` | range | `1` = self (you stand at the anvil/forge) |
| `SpellName_Lang_enUS` | what shows in the recipe list | `"Cheeky Cleaver"` |
| `SpellIconID` / `SpellVisual` | recipe icon / cast animation | pick a fitting `SpellIcon.dbc` id |
| `Attributes` (+ Ex flags) | misc behaviour flags | e.g. *hidden from spellbook*, *requires anvil/forge* via the right flag |

**The craft-spell `Attributes` flags that actually matter** (set these on the craft `Spell.dbc` row, or
the `spell_dbc` mirror — they're the difference between a recipe that behaves and one that's broken):

| Flag (field) | Hex value | What it does for a craft | Why / example |
|---|---|---|---|
| `SPELL_ATTR0_IS_TRADESKILL` | `0x00010000` (`Attributes`) | marks the spell as a trade-skill so it shows in the **profession window** (not the spellbook) and uses the craft UI | nearly every recipe sets this; without it the recipe may land in the wrong book |
| `SPELL_ATTR0_NOT_SHAPESHIFTED` / `0x...` | — | usually irrelevant to crafts | leave 0 |
| `SPELL_ATTR1_NO_THREAT` | `0x00000400` (`AttributesEx`) | craft generates no threat | safe default for any craft |
| `SPELL_ATTR2_IGNORE_ITEM_CHECK` | (AttributesEx2) | rarely needed | leave 0 |
| `SPELL_ATTR4_CAN_CAST_WHILE_CASTING` | (AttributesEx4) | lets you queue crafts | leave 0 unless you want batch-craft feel |
| `ChannelInterruptFlags` / `InterruptFlags` | (own fields) | whether moving cancels the craft | set so moving cancels (matches retail) |

> ⚠️ The **most common "my recipe is invisible / acts like a normal spell"** bug is a missing
> `SPELL_ATTR0_IS_TRADESKILL` (`0x10000`) on the craft spell. When you clone a real Blacksmithing plan
> spell you inherit this automatically — another reason cloning beats building from zero.

> 💡 **Forge/anvil requirement:** "requires a forge/anvil nearby" is enforced by a **spell focus** —
> a `SpellFocusObject.dbc` id referenced by the spell, satisfied by a nearby GameObject of type *spell focus*
> (see [GameObjects](#11-gameobjects)). Most custom recipes simply omit this so they can be crafted anywhere;
> add it only if you want the realism.

> 💡 **Copy a working spell.** The fastest, least error-prone way to build a craft spell is to **clone an
> existing recipe spell** in your DBC editor (e.g. an existing Blacksmithing plan), then change the result
> item, reagents, and name. See the cloning workflow in [Spells](#09-spells).

**Profession-by-profession: which `Effect` a recipe uses** (not all crafts "create an item"):

| Profession recipe | `Effect[0]` | What it produces | Gotcha |
|---|---|---|---|
| Blacksmithing / LW / Tailoring / Engineering / JC / Alchemy / Cooking | **24** `CREATE_ITEM` | a physical result item | the bread-and-butter case in this lesson |
| **Enchanting** | **53** `ENCHANT_ITEM` | applies an enchant (no item created) | `EffectMiscValue[0]` = a `SpellItemEnchantment.dbc` id, **not** an `item_template`. See [Item Sets & Gems](#28-item-sets-gems) |
| Enchanting (making a **scroll/vellum**) | **24** `CREATE_ITEM` | a scroll item carrying the enchant | two-step: the scroll item's own `spelltrigger` applies the enchant on use |
| **Inscription** (glyph) | **24** `CREATE_ITEM` | a glyph item | the glyph item then teaches a glyph via its own spell |
| **Jewelcrafting** (prospecting) | **123** `PROSPECTING` | gems from ore | not a normal recipe; uses the milling/prospecting effect |
| **Inscription** (milling) | **134** `MILLING` | pigments from herbs | same family as prospecting |
| **Alchemy** (transmute) | **24** `CREATE_ITEM` | the transmuted item | often has a shared **category cooldown** (see below) |

> ⚠️ **Enchanting trips everyone up:** an enchant recipe does **not** create an item, so leave
> `EffectItemType` empty and put the enchantment id in `EffectMiscValue[0]`. If you set `Effect=24` for an
> enchant you'll get a junk item instead of an applied enchant.

> 💡 **Cooldown-gated crafts (transmutes, Salt Shaker, etc.):** a per-day or shared cooldown comes from the
> spell's `RecoveryTime` / `CategoryRecoveryTime` + a `SpellCategory.dbc` id, *not* from any profession field.
> Give the spell a category and a recovery time to make a "once per day" transmute.

---

## Linking it to the profession — `SkillLineAbility.dbc`

This tiny DBC is what makes a spell *appear in a profession at a skill level* and *grant skill-ups*. Without
a `SkillLineAbility` row, your craft spell is just a castable spell with no home.

| Field | What it does | Why / example |
|---|---|---|
| `ID` | the row id | any unused number (e.g. reuse the spell id `900252`) |
| `SkillLine` | which profession this belongs to | `164` (Blacksmithing), or your custom `900272` |
| `Spell` | the craft spell it links | `900252` |
| `MinSkillLineRank` | skill **required to learn/use & see** the recipe | `300` → needs Blacksmithing ≥ 300 |
| `TrivialSkillLineRankHigh` | skill at which it **stops giving skill-ups (turns grey)** | `320` |
| `TrivialSkillLineRankLow` | the green/yellow boundary | `310` — *(see colour rule below)* |
| `AcquireMethod` | how it's gained | `0` = trained/learned, `1` = auto-learned with the profession |
| `NumSkillUps` | skill points per craft | usually `1` |
| `SupercededBySpell` | recipe this one upgrades into | for rank chains; `0` if none |
| `ClassMask` / `RaceMask` | restrict to classes/races | `0` = anyone; used for class-only or racial recipes |

**The skill-up colour rule** (why crafts go orange → yellow → green → grey):

| Your skill vs the recipe | Colour | Skill-up chance |
|---|---|---|
| skill < `MinSkillLineRank` | (can't craft) | — |
| at `MinSkillLineRank` … `TrivialSkillLineRankLow` | **orange** | always skills up |
| `Low` … midpoint | **yellow** | high chance |
| midpoint … `TrivialSkillLineRankHigh` | **green** | low chance |
| ≥ `TrivialSkillLineRankHigh` | **grey** | never skills up |

> ⚠️ **Common mistake:** setting `TrivialSkillLineRankHigh` equal to or below `MinSkillLineRank`. Then the
> recipe is grey the instant you can craft it and **never gives a point**. Always spread them:
> `MinSkillLineRank` < `Low` < `High`.

---

## The pattern/recipe ITEM — teaching the spell

Players don't get recipes by magic; they **learn the craft spell**, usually two ways: a **trainer**, or a
**pattern item** (Plans/Recipe/Schematic/Pattern/Formula/Design) that *teaches* the spell when used. The
pattern is pure SQL `item_template`.

| `item_template` field | Value for a pattern | Why |
|---|---|---|
| `class` | **9** (`ITEM_CLASS_RECIPE`) | marks it a recipe item |
| `subclass` | the profession subtype | **0** = book/misc, **1** = Leatherworking, **2** = Tailoring, **3** = Engineering, **4** = Blacksmithing, **5** = Cooking, **6** = Alchemy, **7** = First Aid, **8** = Enchanting, **9** = Fishing, **10** = Jewelcrafting, **11** = Inscription *(see note)* |

> ⚠️ **Recipe `subclass` numbers are disputed across cores/DBs — verify against a real pattern.** The
> safest move is to look up a known Blizzard pattern of the same profession and **copy its `subclass`** (e.g.
> `SELECT subclass FROM item_template WHERE entry = 18260;` — that's *Plans: Sulfuron Hammer*, Blacksmithing).
> The subclass only affects which **recipe-bag** the pattern stacks in and the tooltip prefix; a wrong value
> won't stop the teach (`spelltrigger_1=6`) from working, but the item lands in the wrong recipe filter.
| `spellid_1` | the **craft spell** id (`900252`) | the spell the pattern teaches |
| `spelltrigger_1` | **6** (`LEARN_SPELL_ID`) | "on use, learn this spell" |
| `spellcharges_1` | **-1** | one-time use (the pattern is consumed when learned) |
| `RequiredSkill` | the profession skill line (`164`) | you must have that profession |
| `RequiredSkillRank` | min skill to learn from the pattern (`300`) | match the `SkillLineAbility.MinSkillLineRank` |
| `bonding` | `1` (BoP) or `0`/`2` (BoE) | BoE patterns are tradeable/AH-able; BoP aren't |
| `Quality` | `2` green … `4` purple | rarer recipes look rarer |
| `name` / `displayid` | "Plans: …" + a scroll/book icon | players recognise it as a recipe |

> 💡 The *whole point* of the pattern is the `spelltrigger_1 = 6` (LEARN) trigger. The same mechanism teaches
> **any** spell from an item — mounts, pets, abilities (see [Spells](#09-spells) and the mounts lesson). A
> recipe pattern is just "learn a craft spell" with `class 9`.

---

## Worked example — a custom Blacksmithing recipe

⬇ Full file: [files/24-professions-custom-recipe.sql](files/24-professions-custom-recipe.sql)

We'll add **"Plans: Cheeky Cleaver"** → teaches a craft → makes the axe **"Cheeky Cleaver"** from
8 Thorium + 4 Eternium, learnable at Blacksmithing 300, sold by a vendor. Entries: result `900250`, pattern
`900251`, craft spell `900252`.

**Step 1 — the result item (SQL):**
```sql
DELETE FROM item_template WHERE entry = 900250;
INSERT INTO item_template
  (entry, class, subclass, name, displayid, Quality, InventoryType, ItemLevel,
   RequiredLevel, dmg_min1, dmg_max1, delay, bonding)
VALUES
  (900250, 2, 0, 'Cheeky Cleaver', 38249, 3, 13, 70, 60, 95, 178, 2600, 1);
```

**Step 2 — the pattern item (SQL):**
```sql
DELETE FROM item_template WHERE entry = 900251;
INSERT INTO item_template
  (entry, class, subclass, name, displayid, Quality, bonding,
   RequiredSkill, RequiredSkillRank, spellid_1, spelltrigger_1, spellcharges_1)
VALUES
  (900251, 9, 4, 'Plans: Cheeky Cleaver', 1923, 2, 1,
   164, 300, 900252, 6, -1);          -- class 9 recipe, teach spell 900252
```

**Step 3 — sell it (SQL, optional):**
```sql
INSERT INTO npc_vendor (entry, slot, item, maxcount, incrtime, ExtendedCost)
VALUES (28692, 0, 900251, 0, 0, 0);   -- attach to a BS-supply vendor
```

**Step 4 — the craft spell (DBC — add with a DBC editor), `Spell.dbc` id 900252:**
- `Effect[0]` = **24** (CreateItem) · `EffectItemType[0]` = **900250** · `EffectBasePoints[0]` = **0** (→ 1 axe)
- `Reagent[0]` = **12359** (Thorium Bar) `ReagentCount[0]` = **8**
- `Reagent[1]` = **12655** (Eternium Bar) `ReagentCount[1]` = **4**
- `Totem[0]` = **5956** (Blacksmith Hammer) · `SpellName` = "Cheeky Cleaver"
- `Attributes` includes **`0x10000`** (`SPELL_ATTR0_IS_TRADESKILL`) so it lands in the profession window

**Step 4b — AzerothCore shortcut (skip the *server* `Spell.dbc` edit).** On AzerothCore you can mirror the
craft spell into the world DB instead of editing the server's `Spell.dbc` — the client still needs the
`Spell.dbc` row to *display* it, but the server reads `spell_dbc`:
```sql
DELETE FROM spell_dbc WHERE Id = 900252;
INSERT INTO spell_dbc
  (Id, Attributes, CastingTimeIndex, RangeIndex, EquippedItemClass,
   Effect1, EffectBasePoints1, EffectImplicitTargetA1, EffectItemType1,
   Reagent1, Reagent2, ReagentCount1, ReagentCount2, Totem1, SpellName)
VALUES
  (900252, 65536, 1, 1, -1,        -- 65536 = 0x10000 IS_TRADESKILL
   24, 0, 1, 900250,               -- CREATE_ITEM 900250, target caster
   12359, 12655, 8, 4, 5956, 'Cheeky Cleaver');
-- AzerothCore only; then: .reload spell_dbc   (TrinityCore: edit Spell.dbc instead)
```

**Step 5 — link it (DBC), `SkillLineAbility.dbc` new row:**
- `SkillLine` = **164** · `Spell` = **900252** · `MinSkillLineRank` = **300**
- `TrivialSkillLineRankLow` = **310** · `TrivialSkillLineRankHigh` = **320**

**Step 6 — ship & reload.** Put the edited `Spell.dbc` + `SkillLineAbility.dbc` in the client `patch-Z.MPQ`
(`DBFilesClient\`) **and** the server `data/dbc/`. Run the SQL, then:
```
.reload item_template
.reload npc_vendor
```
…and **restart the worldserver** (DBCs load at startup).

> 📸 *Screenshot slot: the finished "Cheeky Cleaver" recipe selected in the Blacksmithing window, reagents
> listed, → save as assets/shots/24-professions-recipe-window.png*

**Verify:**
1. `.additem 900251` (or buy the plans) → right-click → recipe appears in your Blacksmithing window.
2. `.additem 12359 8` and `.additem 12655 4`, hold a Blacksmith Hammer, craft → you get item 900250.
3. Below grey skill, the craft gives a Blacksmithing point. ✅

---

## Gathering professions = GameObject nodes

Herb bushes, ore veins, skinnable corpses, fishing pools, gas clouds — gathering "nodes" are **GameObjects**,
not creatures. A herb/ore node is a `gameobject_template` of **type 3 (CHEST)** whose **`Data0` is a
`Lock.dbc` id that requires a gathering SKILL** instead of a key. Mining/herbing it rolls
`gameobject_loot_template` *and* grants a skill-up. Full GO reference is in [GameObjects](#11-gameobjects);
here's the profession-specific wiring.

⬇ Full file: [files/24-professions-gathering-node.sql](files/24-professions-gathering-node.sql)

**The node's `gameobject_template` (type 3) Data fields that matter for gathering:**

| Data field | Meaning | Gathering value / example |
|---|---|---|
| `Data0` | **lockId** (`Lock.dbc`) | a lock requiring the gathering skill, e.g. `7777` |
| `Data1` | **lootId** (`gameobject_loot_template.entry`) | what ore/herb it yields |
| `Data2` | chestRestockTime (s) | `0` for a one-shot node (use the spawn timer to respawn) |
| `Data3` | consumable | `1` = despawns after gathered, like a real vein |
| `Data4`/`Data5` | min/max "successful opens" | mining "pulses" (a vein you mine 2–3 times); `0/0` = single |

**The `Lock.dbc` row — how a node demands a skill instead of a key:**

| `Lock.dbc` field | What it does | Gathering value |
|---|---|---|
| `Type[0]` | what kind of opener slot 0 is | **2** = `LOCK_KEY_SKILL` (opened by a skill) |
| `Index[0]` | *which* skill (lock-skill index, from `LockType.dbc`) | **2** = Mining, **1** = Herbalism, **4** = Lockpicking, **3** = Disarm Trap, **9** = Skinning |
| `Skill[0]` | required skill **amount** | e.g. `175` to mine this vein |

> ⚠️ The `Index` here is the **lock-skill index**, *not* the `SkillLine` id. Mining's skill line is `186`
> but its lock index is `2`; Herbalism is `182` / lock index `1`. Use the lock index in `Lock.dbc`.

**Full `LockType.dbc` lock-skill index list** (the value that goes in `Lock.dbc.Index[n]` when `Type[n]=2`):

| Lock index | Opens with skill | Notes / example |
|---|---|---|
| `1` | **Herbalism** | herb bushes, some skinnable plants |
| `2` | **Mining** | ore veins, mineral deposits |
| `3` | **Disarm Trap** | rogue trap chests |
| `4` | **Lockpicking** | locked chests/doors (`SkillLine` 633) |
| `5` | **Blacksmithing** | a few "pick the lock with skill" objects |
| `6` | **Inscription** | rare, Northrend research objects |
| `9` | **Skinning** | used by skinnable GOs (most skinning is on creatures, see below) |
| `11` | **Engineering** | gas extraction / engineering-only nodes (e.g. Zapped Giants) |
| `162` | **Lockpicking (high)** | higher-tier locked objects in WotLK |

> ⚠️ A `Lock.dbc` row has **8 slots** (`Type[0..7]`, `Index[0..7]`, `Skill[0..7]`). A node can require
> *several* openers — e.g. a gas cloud opened by Engineering **or** a key. For a plain gathering node use
> slot 0 only and leave slots 1–7 zeroed.

> 💡 **Fishing pools are a special case:** a fishing schools/pool is a `gameobject_template` of
> **type 25 (FISHINGHOLE)**, not type 3. `Data0`/`Data1` set the radius, `Data4` is the loot id, and
> there is **no `Lock.dbc`** — Fishing skill is checked by the fishing spell itself, not a lock. Don't try to
> wire a fishing pool like an ore vein.

**Skinning is the exception:** skinnable creatures aren't GameObjects — the exact wiring is:

| `creature_template` field | Value to make skinnable | Why |
|---|---|---|
| `skinning_loot_id` ( = `skinloot` on some cores) | a `skinning_loot_template.entry` | what the corpse yields (leather/scales) |
| `type_flags` | OR in **`0x00000100`** (`CREATURE_TYPE_FLAG_SKINNABLE`, AzerothCore col `type_flags`; older cores `flags_extra`) | marks the corpse skinnable; without it no skin cursor appears |
| `type` | `1` Beast (leather) / `8` Dragonkin (scales) etc. | the creature *family* hints the leather kind but loot id decides the actual item |

The **skill required** is computed by the core from the creature's level (roughly `level × 5`, capped) — you
don't set it per-creature. **Herbalism/Mining on a corpse** (e.g. skinning a slain elemental for motes, or
"herbing" a plant creature) uses the **same flag family**: set the matching loot id and the right
`type_flags` bit (`CREATURE_TYPE_FLAG_HERB_SKIN` / `CREATURE_TYPE_FLAG_ENGINEERING_SKIN`) so the gather skill
opens the corpse instead of Skinning. See [Creatures](#04-creature) for the full `creature_template` flag map.

> 📸 *Screenshot slot: a custom "Cheekium Vein" placed in the world with the "Mining" cast bar mid-gather →
> save as assets/shots/24-professions-mining-node.png*

**Verify a node:** raise Mining ≥ 175, click the vein → "Mining" cast bar → loot + skill point. With skill
below the lock's `Skill[0]`, the node refuses to open — proving the gathering lock works.

---

## Building a whole custom profession

⬇ Full file: [files/24-professions-custom-profession.sql](files/24-professions-custom-profession.sql)

A custom profession ("Runeforging") is mostly DBC plus a trainer. Players never get a skill via raw SQL —
they **learn it from a spell** taught by a trainer. The four pieces:

1. **`SkillLine.dbc`** — a new row (id `900272`), `CategoryID` **11** (primary profession) or **7**
   (secondary), `DisplayName` "Runeforging". This *is* the profession.
2. **A "learn profession" spell** (`Spell.dbc`, id `900271`): `Effect[0]` = **30**
   (`SPELL_EFFECT_SKILL`), `EffectMiscValue[0]` = **900272** (the skill line to grant). Plus a
   `SkillLineAbility.dbc` row tying `900271` to `900272` so the skill is recognised.
3. **A trainer** (SQL) that teaches `900271` (the profession) and your recipe spells. On modern AzerothCore
   use the `trainer` + `trainer_spell` tables linked via `creature_template.trainer_id`; older cores use
   `npc_trainer` keyed by creature entry. (See [Vendors & Loot](#07-vendors-loot) for trainer mechanics.)
4. **Recipe spells + `SkillLineAbility` rows** under skill line `900272`, exactly like the worked example
   above — only the `SkillLine` value changes to your custom id.

**Trainer table differences (a frequent gotcha):**

| Core / version | Trainer schema | How it links |
|---|---|---|
| AzerothCore (modern) | `trainer` (Id, Type, Greeting) + `trainer_spell` (TrainerId, SpellId, …) | `creature_template.trainer_id` → `trainer.Id` |
| TrinityCore (3.3.5) | same `trainer` + `trainer_spell` layout | `creature_template.trainer_id` |
| Older cores | single `npc_trainer` (entry, spell, money, reqskill, …) | keyed directly by **creature entry** |

> ⚠️ Always `DESC npc_trainer;` / `DESC trainer;` on **your** DB before writing trainer SQL — applying the
> wrong layout silently teaches nothing. The download includes both forms (modern active, old commented).

**Max skill for a custom profession** comes from the recipes' trivial ranks (how far players can skill up)
combined with the server skill **cap**. For a simple custom profession the learn spell grants skill 1 and
players climb to the cap your recipes allow; raise the cap in `worldserver.conf` (below) if you want it past
the defaults.

> 📸 *Screenshot slot: the spellbook showing a brand-new "Runeforging" profession tab with its first recipe
> → save as assets/shots/24-professions-custom-tab.png*

---

## Caps & gain rates — `worldserver.conf`

Profession **skill caps** and **gain rates** are server config, not DBC. The relevant keys (names are the
AzerothCore style; search your `.conf.dist` for the nearest match — TrinityCore uses very similar names):

| Config key | What it does | Why / example |
|---|---|---|
| `SkillGain.Crafting` | skill-points awarded per **crafting** skill-up | `1` default; `2`–`3` for a faster-leveling server |
| `SkillGain.Gathering` | points per **gathering** action (mine/herb/skin) | raise for quick gatherers |
| `SkillGain.Defense` / `SkillGain.Weapon` | (3.3.5 weapon/defense skills) | usually leave default |
| `MaxPrimarySkills` (a.k.a. profession slot cap) | how many **primary** professions a char can have | `2` retail; raise for "learn everything" servers |
| `MinDualSpecLevel` | unrelated to professions (talents) | — |
| `Rate.Skill.Discovery` | chance to **discover** new recipes (Alchemy/Inscription) | discovery-based recipes only |
| `SkillChance.Orange` / `.Yellow` / `.Green` / `.Grey` | per-colour skill-up **chance %** | the actual roll behind the colour tiers; defaults `100/75/25/0` — raise Green for faster mid-game leveling |
| `SkillChance.MiningSteps` / `.SkinningSteps` | how the gathering chance **scales** as you outlevel a node | leave default unless gathering feels too slow/fast |
| `MaxPlayerLevel` | indirectly caps level-gated skill maxes | a level-1 char can't reach 450 regardless of `SkillGain` |
| `StartPlayerMoney` / quest rates | indirect (afford reagents) | economy tuning, see [Server Config](#30-server-config) |

> 💡 The **absolute level cap** of a skill (e.g. 450 in WotLK) is governed by `SkillRaceClassInfo.dbc` /
> `MaxSkillLineAbility` data and the character's level, *not* a single conf key. `SkillGain.*` changes how
> *fast* you reach the cap; it doesn't raise the cap itself. For a custom profession past 450 you'd extend
> the DBC tiers. See [Server Config & Rates](#30-server-config) for the full rates picture.

> ⚠️ Changing `SkillGain.*` affects **all** players' future skill-ups, not retroactively. Test on a private
> realm and watch that gathering doesn't trivialise (e.g. one node → +5 skill) unless that's your design.

---

## AzerothCore vs TrinityCore — the differences that bite (professions)

The two cores are 95% identical for professions (both are 3.3.5a, both use the same DBCs). The 5% that
differs is exactly where people lose hours:

| Area | AzerothCore | TrinityCore (3.3.5) |
|---|---|---|
| **Override a craft spell without editing server `Spell.dbc`** | ✅ `spell_dbc` world table + `.reload spell_dbc` | ❌ none — you must edit `Spell.dbc` on the server too |
| **Trainer schema** | `trainer` + `trainer_spell`, linked via `creature_template.trainer_id` | identical `trainer` + `trainer_spell` on modern TC; **very old** TC/forks still use `npc_trainer` |
| **Skinnable flag column** | `creature_template.type_flags` (bit `0x100`) | `type_flags` on modern TC; some forks read `flags_extra` |
| **Recipe spell-learn check** | honours `spell_dbc` for required-reagent/skill checks | reads only `Spell.dbc` |
| **`.reload` granularity** | `.reload spell_dbc`, `.reload trainer`, `.reload creature_template` all exist | similar set; confirm with `.reload` (no arg) which lists supported reloads |
| **Module hooks** | you can script a *custom profession's* skill-ups in a C++ **module** or **Eluna** without DBC tier edits | Eluna available; no module system — use scripts or DBC |
| **DBC client requirement** | **always** still required client-side, even with `spell_dbc` | always required client-side |

> 🔑 **The one thing both cores share and neither lets you skip:** the **client** must have the
> `Spell.dbc` + `SkillLineAbility.dbc` (+ `SkillLine.dbc` for a custom profession) rows in its
> `patch-Z.MPQ`. `spell_dbc` is a *server-side convenience only* — it never reaches the client. If the recipe
> doesn't *appear* in the profession window, the problem is almost always the **client** DBC, not the server.

---

## Troubleshooting — if it didn't work

| Symptom | Likely cause | Fix |
|---|---|---|
| Recipe **doesn't appear** in the profession window after learning | Client `patch-Z.MPQ` missing the new `Spell.dbc` / `SkillLineAbility.dbc` rows, or MPQ not loaded | Repack the DBCs into `patch-Z.MPQ` → `DBFilesClient\`, confirm the MPQ is in `Data\`, fully restart the client |
| Recipe appears but **"You don't know how to craft this" / craft fails** | Server doesn't know the spell (server `Spell.dbc` not updated, or `spell_dbc` row missing on AC) | Edit server `Spell.dbc` (TC) **or** add a `spell_dbc` row + `.reload spell_dbc` (AC), restart if you edited the DBC |
| Pattern item **does nothing on right-click** | Wrong teach wiring: `spelltrigger_1 ≠ 6`, missing `spellid_1`, or `RequiredSkillRank` higher than your skill | `spelltrigger_1=6`, `spellid_1=craft spell`, `spellcharges_1=-1`; verify with snippet #2 in the troubleshooting SQL |
| Recipe **never gives a skill point** (grey instantly) | `TrivialSkillLineRankHigh` ≤ `MinSkillLineRank` | Spread the trivial ranks: `Min < Low < High` (e.g. 300/310/320) in `SkillLineAbility.dbc`, restart |
| You **craft nothing / wrong count** | `EffectBasePoints[0]` is "count minus 1" — set to count, or `EffectItemType[0]` wrong | `EffectBasePoints[0]=0` → 1 item; point `EffectItemType[0]` at the **result** entry, not the pattern |
| **Enchanting recipe makes a junk item** instead of enchanting | Used `Effect=24 CREATE_ITEM` with an enchant | Use `Effect=53 ENCHANT_ITEM`, put the `SpellItemEnchantment.dbc` id in `EffectMiscValue[0]`, no `EffectItemType` |
| Trainer **teaches nothing** | `npcflag` missing TRAINER bit, wrong `trainer_id`, or wrong schema (`npc_trainer` vs `trainer`) | `npcflag |= 16`, set `trainer_id`, populate `trainer`/`trainer_spell`; `DESC trainer;` to confirm columns (snippet #4) |
| Gathering node **opens with no skill required** (or won't open at all) | `Lock.dbc` `Type[0]≠2`, wrong **lock index** (used `SkillLine` id like 186 instead of lock index 2), or `Data0` not pointing at the lock | Set `Type[0]=2`, `Index[0]`=lock index (Mining=2, Herb=1), `Skill[0]`=amount; set GO `Data0`=that Lock id |
| Custom profession **tab is blank / unnamed** | `SkillLine.dbc` `DisplayName_Lang_enUS` empty or `CategoryID` wrong | Set the display name and `CategoryID` (11 primary / 7 secondary); ship `SkillLine.dbc` to client |
| Custom profession **doesn't show at all** after learning the spell | Learn spell wrong: `Effect ≠ 30 SKILL`, or `EffectMiscValue` not the skill-line id, or no `SkillLineAbility` row for the learn spell | `Effect[0]=30`, `EffectMiscValue[0]=skill line id`, add a `SkillLineAbility` row linking learn-spell→skill line |
| Recipe icon/name shows as **red error text or blank** | Client `Spell.dbc` and server out of sync, or invalid `SpellIconID` | Re-ship matching DBCs to both sides; use a real `SpellIcon.dbc` id |
| Skinning gives **no skin cursor** on the corpse | `type_flags` missing the SKINNABLE bit, or no `skinning_loot_id` | OR in `0x100` on `creature_template.type_flags` and set a valid `skinning_loot_id` |

⬇ Diagnostic SQL for the rows above: [files/24-professions-troubleshooting.sql](files/24-professions-troubleshooting.sql)

> 💡 When a recipe silently fails, watch the **worldserver console / log** as you cast — invalid spell ids,
> missing reagents, and "spell not found" errors print there. General techniques in [Debugging](#19-debugging).

---

## Common mistakes & gotchas

- **Only updating the server, not the client (or vice-versa).** DBCs must ship to **both** the client
  `patch-Z.MPQ` and the server `data/dbc/`. The single most common professions failure.
- **Expecting a `.reload` for DBCs.** There is none. DBCs load at **startup** — you must **restart the
  worldserver** (and the client) after any `Spell.dbc`/`SkillLineAbility.dbc`/`SkillLine.dbc`/`Lock.dbc` edit.
- **`EffectBasePoints[0]` is count *minus one*.** `0` = 1 item, `4` = 5 items. Setting it to `5` makes 6.
- **Trivial ranks not spread** (`High ≤ Min`) → recipe is grey forever and never grants a point.
- **Confusing the `SkillLine` id with the lock index.** Mining = skill line **186** but lock index **2**;
  Herbalism = **182** / lock index **1**. The wrong number in `Lock.dbc` makes the node unopenable.
- **Forgetting `SPELL_ATTR0_IS_TRADESKILL` (`0x10000`)** on the craft spell → recipe behaves like a normal
  spellbook spell instead of appearing in the profession window. Cloning a real recipe avoids this.
- **Pointing `EffectItemType` at the pattern instead of the result.** The craft must create the *result*
  item (900250), not the pattern (900251).
- **Using `Effect=24` for Enchanting.** Enchants use `Effect=53` and an enchantment id, not an item.
- **Picking custom ids that collide with Blizzard's.** Keep custom `item_template` / `Spell.dbc` /
  `SkillLine.dbc` ids in a high private range (e.g. **≥ 900000** for items/spells; for DBCs pick ids above the
  highest existing row). Reusing a live Blizzard id overwrites a real recipe.
- **`AcquireMethod` wrong.** `0` = the recipe must be *trained/learned* (from a pattern or trainer); `1` =
  auto-granted when you learn the profession. A trained recipe set to `1` would be given to everyone for free.
- **Signed vs unsigned in DBC tools.** `EquippedItemClass` is `-1` when unused; some editors show it as a huge
  unsigned number. Reagent counts and skill ranks are positive; bitmask fields (`ClassMask`, `RaceMask`) are
  bit values, not counts (`ClassMask` for Warrior = `0x1`, not `1` as "class #1" unless you mean the bit).
- **Editing only `trainer_spell` and forgetting the `trainer` header row** (or the `creature_template.trainer_id`
  link). All three must line up.
- **Reagent stacks vs counts.** `ReagentCount` is the **total** items consumed, not stacks. 8 = 8 bars.

---

## FAQ

**Q: Do I really have to restart the whole worldserver for one recipe?**
Only if you touched a **DBC** (`Spell.dbc`, `SkillLineAbility.dbc`, etc.). If you used AzerothCore's
`spell_dbc` for the craft spell and only changed SQL, `.reload spell_dbc` + `.reload item_template` is enough
server-side — but the **client** still needs the DBC rows for the recipe to *display*, and the client only
reads its MPQs at launch.

**Q: My recipe shows in the window but is greyed/locked even though I have the profession. Why?**
Your skill is below `MinSkillLineRank`, or the `RequiredSkillRank` on the **pattern item** is higher than the
`MinSkillLineRank` on the `SkillLineAbility` (mismatch). Make them match, and `.setskill 164 300 450` to test.

**Q: Can I add a recipe with *only* SQL, no DBC editing at all?**
Not for a recipe the client must *see*. On AzerothCore `spell_dbc` removes the **server** `Spell.dbc` edit,
but the **client** always needs the `Spell.dbc` + `SkillLineAbility.dbc` rows in its patch MPQ. There is no
pure-SQL path that makes a new recipe appear in the client's profession window.

**Q: How do I make a recipe teach 5 items at once (like Bolt of Cloth)?**
Set `EffectBasePoints[0] = 4` (count minus one) on the craft spell. The result item (900250) is created ×5.

**Q: How do I cap a custom profession at, say, 300 instead of 450?**
The reachable cap is driven by your recipes' trivial ranks and `SkillRaceClassInfo.dbc` data, not a conf key.
For a soft cap, simply don't provide recipes whose `MinSkillLineRank` exceeds 300, and the orange-recipe ladder
stops there. For a hard cap you'd edit the skill's max in the DBC tiers. `SkillGain.*` only changes *speed*.

**Q: My gathering node respawns instantly / never respawns. How do I control that?**
Respawn is the **GameObject spawn timer** (`gameobject.spawntimesecs`), not a `gameobject_template` field.
`Data2` (chestRestockTime) is for restockable chests; for a one-shot vein leave `Data2=0`, set `Data3=1`
(consumable), and tune `spawntimesecs` on the spawned node. See [GameObjects](#11-gameobjects).

**Q: Can two professions share the same reagent/result, or one recipe belong to two professions?**
A reagent or result item is just an `item_template` — any number of recipes can use it. A single craft spell
can have **multiple `SkillLineAbility` rows** (one per `SkillLine`) to appear in more than one profession, but
that's unusual; normally one recipe = one `SkillLineAbility` row = one profession.

**Q: How do players link/show the profession in chat, and why is mine not linkable?**
`SkillLine.dbc.CanLink = 1`. Custom professions default to `0` in some editors — set it to `1` so
"Linked: Runeforging" works in the social/inspect UI.

---

## Tools worth having

| Tool | Use |
|---|---|
| **Keira3** | edit the SQL `item_template` (result + pattern), `npc_vendor`, `trainer_spell`; has a DBC tab |
| **WDBX Editor** | open/edit/save `Spell.dbc`, `SkillLineAbility.dbc`, `SkillLine.dbc`, `Lock.dbc` |
| **DBCUtil / DBC ↔ CSV** | bulk-edit DBCs as CSV when adding many recipes at once |
| **HeidiSQL / MySQL Workbench** | run the `.sql`, inspect `item_template`, copy a working Blizzard recipe's ids |
| **MPQ Editor** (Ladik's) | pack edited DBCs into the client `patch-Z.MPQ` (`DBFilesClient\`) |
| **`spell_dbc` table** (AzerothCore) | add/override craft spells server-side without a server `Spell.dbc` edit |
| **In-game GM commands** | `.additem`, `.learn`, `.setskill`, `.npc add`, `.gobject add` to test fast |

---

## Things to try
- **A recipe that yields multiple items** — set `EffectBasePoints[0]` = 4 to craft 5 of something (bolts of
  cloth, stacks of bullets).
- **A BoE pattern as a rare drop** — make the pattern `bonding 0`, set `Quality 4`, and add it to a boss's
  `creature_loot_template` ([Vendors & Loot](#07-vendors-loot)) at a low chance — instant economy chase item.
- **A custom gathering profession** — new `SkillLine` (e.g. "Crystal Harvesting"), the learn spell, then a
  field of custom nodes ([GameObjects](#11-gameobjects)) with a `Lock.dbc` requiring your new skill.
- **A discovery recipe** — a craft that, on success, has a chance to teach a *second* recipe (tune
  `Rate.Skill.Discovery`), like Northrend Alchemy transmutes.
- **Class-locked recipes** — set `SkillLineAbility.ClassMask` so only one class can learn a craft (a
  blacksmith-only weapon, an engineer-only gadget).
- **A "requires anvil" recipe** — give the craft spell a `SpellFocusObject` and place a spell-focus
  GameObject, so it can only be made at your custom forge.
- **A profession achievement** — reward reaching max skill or learning every recipe with a custom achievement
  ([Achievements & Titles](#23-achievements-titles-factions)).
- **A class-only craft via SmartAI/conditions** — gate the *pattern vendor* behind a class or quest using
  conditions ([Phasing & Conditions](#13-phasing-conditions)).

---

## Custom-recipe checklist
- [ ] Result `item_template` row added and looks right (`.additem` it alone)
- [ ] Craft `Spell.dbc` row: `Effect[0]=24`, `EffectItemType[0]` = result, reagents + counts, `Totem` tool
- [ ] `SkillLineAbility.dbc` row: correct `SkillLine`, `Spell`, `MinSkillLineRank`, **spread** trivial ranks
- [ ] Pattern `item_template`: `class 9`, right `subclass`, `spellid_1` = craft spell, `spelltrigger_1 = 6`
- [ ] Pattern obtainable (vendor / loot / trainer)
- [ ] Edited DBCs shipped to **both** client `patch-Z.MPQ` *and* server `data/dbc/`
- [ ] SQL run + `.reload item_template` / `.reload npc_vendor`; **worldserver restarted** for DBCs
- [ ] Verified end-to-end: learn pattern → see recipe → craft with reagents → get item + skill-up
- [ ] Gathering node (if any): `Lock.dbc` with `Type 2` + correct skill index + amount; node refuses below skill
- [ ] Custom profession (if any): `SkillLine` row, learn spell (Effect 30), trainer teaches it, recipes linked
- [ ] Caps/rates in `worldserver.conf` set as intended and tested on a private realm

---

## ✅ You learned
- Crafting is **a spell system in disguise**: a profession is a **`SkillLine.dbc`** row, a recipe is a
  **`Spell.dbc`** craft (Effect = CreateItem, `Reagent[0..7]`, `Totem` tool), and **`SkillLineAbility.dbc`**
  links the two at a minimum skill with the orange/yellow/green/grey **trivial-rank** colour tiers.
- The **SQL vs DBC split** (and AzerothCore's `spell_dbc` shortcut) — what hot-reloads and what needs a
  restart, and that every DBC ships to **both** client and server.
- The **pattern item** mechanism (`class 9`, `spellid_1` + `spelltrigger_1 = 6` = teach the craft spell),
  with full profession **skill-line ids** and recipe **subclass ids**.
- **Gathering nodes** as type-3 GameObjects gated by a `Lock.dbc` skill (lock index ≠ skill-line id), and
  how **skinning** differs.
- Building a **whole custom profession** (`SkillLine` + Effect-30 learn spell + trainer + linked recipes),
  including the AzerothCore vs TrinityCore vs older-core **trainer-table** differences.
- **Caps & gain rates** in `worldserver.conf` — what `SkillGain.*` and the slot cap do, and what they don't.
- A complete **worked recipe + downloadable SQL** and an end-to-end **verify + checklist**.

Next: [Transports & Vehicles](#25-transports-vehicles) — boats, zeppelins, and rideable rigs.
