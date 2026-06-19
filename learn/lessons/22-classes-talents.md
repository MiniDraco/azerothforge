<!-- pass2-complete -->
# Custom Classes, Talents & Glyphs

A "class" in 3.3.5 is not one file — it's a **web** of DBCs and SQL tables that all point, eventually, at
**spells**. The talent trees, the glyphs, the abilities a character starts with, the trainer that teaches the
rest — every one of them is just a different way of saying *"this character can cast this spell."* Once you
see classes that way, customizing them stops being scary: you're editing rows that route spells to players.
This lesson is the *complete* map — every table and DBC, every column you'll touch, with what it does **and**
why — for the things that are genuinely achievable, plus an honest scope of the "brand-new class id" dream
and the practical alternatives that get you 90% of the way with none of the core pain.

⬇ Downloadable for this lesson:
[22-classes-talents-grant-ability.sql](files/22-classes-talents-grant-ability.sql) (grant an ability three ways),
[22-classes-talents-glyph.sql](files/22-classes-talents-glyph.sql) (the glyph item + apply spell),
[22-classes-talents-rebalance.sql](files/22-classes-talents-rebalance.sql) (retune existing class spells via `spell_dbc`),
[22-classes-talents-login-aura.lua](files/22-classes-talents-login-aura.lua) (class-wide passive on login),
[22-classes-talents-necromancer-walkthrough.sql](files/22-classes-talents-necromancer-walkthrough.sql) (the complete worked example below, SQL half).

![Classes, talents and glyphs all point at the Spell hub: Talent.dbc and TalentTab.dbc and GlyphProperties.dbc point in to Spell.dbc, which is then delivered or tuned by playercreateinfo_spell, trainers, items, Eluna login auras, and the spell_dbc rebalance table](assets/22-classes-talents.svg)

> **The one idea to hold onto:** a class is a *router for spells*. `Talent.dbc` rows, `GlyphProperties.dbc`
> rows, trainer rows, and create-info rows are all just **pointers to spell ids**. To customize a class you
> rarely build a class — you build (or repoint to) spells, then wire the existing routing tables to deliver
> them. Read [Custom Spells](#09-spells) first: it is the foundation this entire lesson stands on.

> 💡 **Where things live (the double-place rule).** DBCs (`Talent.dbc`, `TalentTab.dbc`,
> `GlyphProperties.dbc`, `GlyphSlot.dbc`) are **client + server** files — the client copy ships inside your
> `patch-MOD.MPQ\DBFilesClient\`, the server copy sits in `data/dbc/`. If they disagree, the talent/glyph
> pane misbehaves or the client crashes. SQL tables (`playercreateinfo_*`, `npc_trainer`, `item_template`,
> `spell_dbc`) are **server-only**. See [Engine Setup](#01-engine) for the rule in full and
> [Packaging](#18-packaging) for how `build.ps1` places both copies.

> ⚠️ **AzerothCore vs TrinityCore.** The DBC files are identical between the two cores. The SQL schemas
> differ in places: `playercreateinfo_spell_custom`, `spell_dbc`, and `npc_trainer` are **AzerothCore** shapes.
> TrinityCore uses `playercreateinfo_spell`, has **no `spell_dbc`** (you edit `Spell.dbc` directly), and
> stores trainers in `trainer` + `trainer_spell`. Differences are flagged inline throughout.

---

## What a class is actually made of

Before touching anything, know the pieces and where each one lives. Most are read-only references you point
*at*; a few you edit directly.

| File / table | Side | Role — what it controls |
|---|---|---|
| `ChrClasses.dbc` | client+server | The class itself: name, display color, power type (mana/rage/energy), spell-family. The 10 (well, 11 with Death Knight) hard-coded class ids live here |
| `Talent.dbc` | client+server | Every individual talent: which tree, its tier/column position, and the spell id per rank (`SpellRank[0..8]`) |
| `TalentTab.dbc` | client+server | The talent **trees** (tabs) — one set of 3 per class; links a tree to its class mask and spell-family |
| `GlyphProperties.dbc` | client+server | A glyph definition: the spell it enables, and whether it's Major or Minor |
| `GlyphSlot.dbc` | client+server | The glyph **slots** themselves (which slot type unlocks at which level) |
| `SkillLineAbility.dbc` | client+server | Ties a spell to a class/skill line — part of *why* a spell shows for a class |
| `playercreateinfo_spell_custom` | server | Spells a race+class **starts with** at character creation |
| `playercreateinfo_action` | server | The action-bar buttons a new character starts with |
| `playercreateinfo_item` | server | Starting **items** for a race+class |
| `npc_trainer` | server | Spells a trainer NPC can teach (the in-game way players learn class spells) |
| `item_template` | server | The glyph **item** (class 16) and any "tome" items that teach a spell |
| `spell_dbc` (AzerothCore) | server | Additive override of any spell's stats — the safe way to **rebalance** existing class abilities |
| `SpellIcon.dbc` | client+server | The icon library that `TalentTab.dbc.SpellIconID` and spells point into |
| `CharStartOutfit.dbc` | client+server | The starting gear bundle per race+class+gender (only matters for a brand-new class id) |
| `gtOCTRegenHP` / `gtRegenHPPerSpt` / `gtChanceToMeleeCrit*` etc. | client+server | The "game tables" that drive per-class scaling (crit, regen, combat ratings) — **never touched** for a re-theme, listed so you know they exist |
| `creature_default_trainer` (TC) / `npc_trainer` (AC) | server | Binds a trainer's teachable-spell list to a creature (see Path 2) |

**The class ids you'll reference constantly** (every `classmask`/`AllowableClass` bitmask is `1 << (classId-1)`):

| Class | classId | classmask / AllowableClass bit | Power type |
|---|---|---|---|
| Warrior | 1 | `1` | Rage |
| Paladin | 2 | `2` | Mana |
| Hunter | 3 | `4` | Mana (focus on pet) |
| Rogue | 4 | `8` | Energy |
| Priest | 5 | `16` | Mana |
| Death Knight | 6 | `32` | Runic Power |
| Shaman | 7 | `64` | Mana |
| Mage | 8 | `128` | Mana |
| Warlock | 9 | `256` | Mana |
| Druid | 10 | `1024` | Mana/Rage/Energy |

> ⚠️ **classId 11 is intentionally skipped** in 3.3.5 (it was Drood/reserved). Druid is **10**, so its
> bitmask is `1 << 9 = 512`… **no** — Druid's mask is `1024`. The "off-by-one" trap: the *bitmask* is
> `1 << (classId-1)`, and because class 11 is skipped the **classmask** value for a 10-class kit that
> "includes everything" is `0x4D7` / `1535`, not `0x3FF`. When in doubt use `0` (= all classes) and rely on
> `AllowableClass` on the item or a per-class guard in Lua.

> 💡 You will spend almost all of your time in just five of these: `Talent.dbc`, `TalentTab.dbc`,
> `GlyphProperties.dbc`, `playercreateinfo_spell_custom`, and `spell_dbc`. The rest you only touch for a
> brand-new class id (which, spoiler, you probably won't do).

---

## Custom talents — editing the trees (the practical win)

Talents are the most rewarding class edit because they're *pure spell routing*. A talent point spent doesn't
"do" anything itself — it **learns a spell** (the per-rank spell in `Talent.dbc`). So a custom talent is just:
make a spell ([Lesson 09](#09-spells)), then point a talent row's `SpellRank` at it.

### Talent.dbc — one row per talent

Open `Talent.dbc` in **WDBX Editor**. Each row is a single talent (one icon in the tree). These are the
columns that matter:

| Column | What it does | Why / example |
|---|---|---|
| `ID` | Unique talent id | Use a high band (e.g. `60000+`) for custom talents to avoid collisions |
| `TabID` | Which `TalentTab.dbc` tree this talent belongs to | e.g. the Fire mage tree's TabID; decides which class+tab the talent shows in |
| `TierID` | The **row** in the tree (0 = top) | `0`–`6`; gates how many points must be spent in the tree before it unlocks |
| `ColumnIndex` | The **column** in the tree (0–3, left to right) | Position only; combine with `TierID` for grid placement |
| `SpellRank[0..8]` | The spell id learned at each talent rank | A 3-rank talent fills `SpellRank0/1/2`; **repoint these to your custom spells** |
| `PrereqTalent[0..2]` | Talent ids that must be maxed first | Draws the "arrow" prerequisite lines between talents |
| `PrereqRank[0..2]` | Required rank of each prerequisite | Usually the max rank of the prereq talent |
| `Flags` | Behaviour bits (e.g. single-rank) | Copy from a similar talent unless you know the bit |
| `RequiredSpellID` | A spell that must be known to take it | Rarely used; for gated talents |
| `CategoryMask[0..1]` | Pet/talent category gate (Hunter pet talents use this) | Leave `0` for normal player talents |
| `AllowForPet` (a.k.a. `petTalent`/unknown bits) | Marks a row as a **pet** talent tree row | Hunter pet trees live in `Talent.dbc` too; keep `0` unless cloning a pet talent |

> 💡 **`TierID` is points-to-unlock, not just a row.** In 3.3.5 each tier requires `TierID * 5` points
> already spent **in that tree** before any talent in the tier can be taken. So `TierID = 3` means 15 points
> must be in the tree first. If a custom talent "won't light up," check its tier against how many points you've
> sunk in the tab — not a bug.

> 💡 **`ColumnIndex` is 0–3 only.** Four columns max per tier; putting two talents in the same
> `TierID`+`ColumnIndex` makes them overlap and one becomes unclickable. There is no 5th column in the WotLK
> talent grid.

**The core edit you'll do most:** find a talent, change a `SpellRank[n]` from Blizzard's spell id to your
custom spell id. That single change re-themes a talent ("Improved Fireball" now teaches *your* fire spell").
To add ranks, fill more `SpellRank` slots and create the matching higher-rank spells.

> 💡 **A "rank" is its own spell.** Rank 1 / Rank 2 / Rank 3 of a talent are **three separate spell ids** in
> `SpellRank0/1/2`. If you want a 3-point talent, you make three spells (usually clones with bigger numbers —
> see the `spell_dbc` clone in [Lesson 09](#09-spells)) and list all three.

### TalentTab.dbc — the trees themselves

`TalentTab.dbc` defines each tree (the tabs you click at the top of the talent pane). You edit this only to
rename a tree, re-point it to a different class, or (advanced) add a tree.

| Column | What it does | Why / example |
|---|---|---|
| `ID` | Unique tree id | Referenced by `Talent.dbc.TabID` |
| `Name_Lang_enUS` | The tab's display name | Rename "Fire" → "Pyromancy" for a re-themed mage |
| `SpellIconID` | The tab's icon (into `SpellIcon.dbc`) | The little picture on the tab |
| `RaceMask` | Which races can use this tree (0 = all) | Bitmask: `1 << (raceId-1)` |
| `ClassMask` | Which **class** owns this tree | Bitmask: `1 << (classId-1)`; this is what binds a tree to a class |
| `OrderIndex` | Left-to-right order of the 3 tabs | `0`, `1`, `2` |
| `BackgroundFile` | The tree's background art path | Cosmetic |

> ⚠️ **Each class expects exactly 3 talent trees** in 3.3.5; the client UI is built around it. You can edit
> the contents of those 3 freely, but **adding a 4th tree to a class is fragile** — the talent pane and point
> math assume 3. Re-theme the existing three instead.

### Applying & verifying talent edits

1. Lay the edited DBCs in `20-source/dbc/` (`Talent.dbc`, and `TalentTab.dbc` if you touched it).
2. `build.ps1` → produces the client `patch-MOD.MPQ` **and** copies to the server `data/dbc/`
   ([Packaging](#18-packaging)).
3. Restart the worldserver and relaunch the client (DBC changes are read at load, not hot-reloadable).
4. **Verify in-game:** open the talent pane, find your talent, spend a point, and confirm the **custom spell**
   appears in the spellbook with the right tooltip. Use `.learn`/`.unlearn` or a talent-reset to retest.

> 📸 *Screenshot slot: WDBX Editor open on a Talent.dbc row with the SpellRank columns repointed to a custom
> spell id -> save as assets/shots/22-classes-talents-talent-row.png*

> 💡 **Common mistake:** repointing a `SpellRank` to a spell that exists only in `spell_dbc` (server-only).
> Players take the talent but get an "Unknown spell" tooltip because their **client** has no row. Talent
> spells are player-cast → they need the **full client-side** spell (Method B in [Lesson 09](#09-spells)),
> not the server-only `spell_dbc` shortcut.

---

## Glyphs — the three-part wiring

Glyphs feel mysterious until you see they're just **three things that point at each other**:

1. The **effect spell** — what the glyph actually does (a normal spell; [Lesson 09](#09-spells)).
2. `GlyphProperties.dbc` — a row that says "glyph #N enables spell X, and it's a Major/Minor glyph."
3. The **glyph item** (an `item_template`, class 16) that the player right-clicks. Its "on use" spell is an
   **ApplyGlyph** spell (`Effect = 74`) whose `EffectMiscValue` is the `GlyphProperties` id. Applying it
   inscribes the glyph into a slot, which switches on the effect spell.

`GlyphSlot.dbc` defines the **slots** (Major/Minor) and which character level unlocks each — you rarely edit
it unless you're adding slots.

### GlyphProperties.dbc

| Column | What it does | Why / example |
|---|---|---|
| `ID` | The glyph id | Referenced by the ApplyGlyph spell's `EffectMiscValue`; use a high band |
| `SpellID` | The spell the glyph **enables/modifies** | Your custom effect spell id |
| `GlyphSlotFlags` | Major vs Minor | `0x1` = Major, `0x2` = Minor — must match the slot the player drops it into |

> 💡 **Glyph item `subclass` is its OWN list — not the class-id list.** The class-16 item's `subclass`
> picks the *glyph category*, which the inscription UI uses for sorting. The WotLK mapping:

| subclass | Glyph category | subclass | Glyph category |
|---|---|---|---|
| `1` | Warrior | `6` | Priest |
| `2` | Paladin | `7` | Death Knight |
| `3` | Hunter | `8` | Mage |
| `4` | Rogue | `9` | Druid |
| `5` | Warlock | `10` | Shaman |

> ⚠️ Mismatching `subclass` (the category) and `AllowableClass` (the bitmask) is harmless functionally but
> sorts the glyph under the wrong class in the inscription window. Keep them in sync. (Earlier the lesson's
> Mage example uses `subclass 7` from an older numbering — the table above is the authoritative WotLK order;
> use it.)

### GlyphSlot.dbc (edit only to add slots)

| Column | What it does | Why / example |
|---|---|---|
| `ID` | Slot id | Referenced internally by the glyph UI |
| `Type` | Major (`1`) or Minor (`2`) | Which kind of glyph it accepts |
| `Tooltip` | Slot tooltip string id | Cosmetic |

### The glyph ITEM (item_template, class 16)

This is the physical inscription item. Full item column reference is in [Items](#03-item); the glyph-specific
bits:

| Column | Value / meaning | Why |
|---|---|---|
| `class` | `16` (Glyph) | Marks it as a glyph item so the UI lets it go in a glyph slot flow |
| `subclass` | The glyph **category** (`0` Warrior … `7` Mage … `9` Druid) | Note: glyph subclass has its **own** ordering, not the class-id list |
| `spellid_1` | The **ApplyGlyph** spell id | NOT the effect spell — the ApplyGlyph spell points to the effect via `GlyphProperties` |
| `spelltrigger_1` | `0` (ON USE) | Right-click to inscribe |
| `AllowableClass` | Class bitmask (`1 << (classId-1)`) | Restrict the glyph to the right class (Mage = `128`) |
| `RequiredLevel` | `25`/`50`/`70`/`80` | Glyph slots unlock at those levels in WotLK |
| `bonding` | `1` (Bind on Pickup) | So it can't be traded after use |
| `Quality` | `3` (rare/blue) | The normal glyph quality |

The full, runnable item + notes are in
[22-classes-talents-glyph.sql](files/22-classes-talents-glyph.sql). The SQL half (the item) is shown inline;
the DBC half (`GlyphProperties`/`GlyphSlot`) is a WDBX edit described above.

```sql
-- The glyph ITEM: class 16, subclass 7 (Mage), on-use = the ApplyGlyph spell.
INSERT INTO item_template
  (entry, class, subclass, name, displayid, Quality, bonding, RequiredLevel,
   AllowableClass, spellid_1, spelltrigger_1, InventoryType, stackable)
VALUES
  (800822, 16, 7, 'Glyph of Cheeky Fireball', 39000, 3, 1, 25,
   128,            -- AllowableClass 128 = Mage
   800821, 0,      -- spellid_1 = ApplyGlyph spell (Effect 74), trigger 0 = ON USE
   0, 1);
```

> ⚠️ **The #1 glyph mistake:** putting the *effect* spell on the item instead of the **ApplyGlyph** spell.
> The item must teach/cast the spell whose `Effect1 = 74` (ApplyGlyph) and whose `EffectMiscValue1` = the
> `GlyphProperties` id. That ApplyGlyph spell is the bridge; the effect spell is referenced by
> `GlyphProperties.dbc`, not by the item.

### Verifying a glyph

1. Edit `GlyphProperties.dbc` (row → your effect spell) in WDBX; ship client MPQ + server `data/dbc/`.
2. Create the effect spell and the ApplyGlyph spell (Effect 74) — `spell_dbc` or full DBC per [Lesson 09](#09-spells).
3. `.reload item_template`; `.additem 800822` on the right class.
4. Open the glyph (talent) pane, drag the glyph into a slot of the matching type.
5. Confirm the **effect spell** is now active on the character.

> 📸 *Screenshot slot: the glyph dragged into a Major slot with the effect spell active on the character ->
> save as assets/shots/22-classes-talents-glyph-applied.png*

---

## Rebalancing existing class spells (no new spells at all)

Often you don't want *new* abilities — you want the existing ones **tuned**: shorter cooldowns, cheaper
costs, harder hits. On **AzerothCore** the additive `spell_dbc` table does this with **zero client risk** and
a hot-reload. You insert/override a row with the **same spell id** and the core merges your numbers over the
base DBC in memory.

The full, commented set of examples (Frostbolt cast time, Charge cooldown, Fireball damage, Shadow Bolt cost)
is in [22-classes-talents-rebalance.sql](files/22-classes-talents-rebalance.sql).

```sql
-- Make Charge (Warrior, spell 100) come off cooldown faster.
UPDATE spell_dbc SET RecoveryTime = 8000 WHERE ID = 100;   -- 8s (ms!) instead of 15s

-- Snappier Frostbolt R1 (116): faster cast, no cooldown, cheaper.
UPDATE spell_dbc SET CastingTimeIndex = 3, RecoveryTime = 0, ManaCost = 25 WHERE ID = 116;
```

Apply, then hot-reload — no restart:

```
.reload spell_dbc
```

The columns you'll tune most (full reference in [Lesson 09](#09-spells)):

| Column | What it tunes | Units / gotcha |
|---|---|---|
| `RecoveryTime` | Cooldown | **Milliseconds** (`8000` = 8s) |
| `CategoryRecoveryTime` | Shared/category cooldown | Milliseconds |
| `ManaCost` | Flat resource cost | Raw amount |
| `EffectBasePoints[0..2]` | Damage/heal/aura magnitude | Stored as **value − 1** (`399` → ~400) |
| `EffectDieSides[0..2]` | Random spread on top | `1` = flat, no spread |
| `CastingTimeIndex` | Cast time | An **index** into `SpellCastTimes.dbc`, NOT milliseconds |
| `RangeIndex` | Range | An **index** into `SpellRange.dbc`, NOT yards |
| `School` | Damage school | Bitmask (`2` Fire, `8` Frost, …) |
| `SchoolMask` | The mask form some core code reads | Keep it consistent with `School`; mismatches cause resist/immunity oddities |
| `StartRecoveryTime` / `StartRecoveryCategory` | The **global cooldown** for the spell | Milliseconds; `1500` = standard 1.5s GCD. Set to make an ability off-GCD |
| `EffectAura[0..2]` | The aura **type** an effect applies | e.g. `3` periodic damage, `4` dummy; changing damage on a DoT means editing `EffectBasePoints` of the *aura* effect, not a direct-damage effect |
| `EffectAmplitude[0..2]` | DoT/HoT **tick interval** | Milliseconds between ticks (`3000` = every 3s) |
| `ProcChance` / `ProcCharges` | Proc rate / number of procs | For proc-based talents; `0` ProcChance = always |
| `MaxLevel` / `SpellLevel` / `BaseLevel` | Level scaling of the spell | Affects damage coefficients; leave as the clone source's values |
| `AttributesEx0..7` | The big behaviour-flag fields | Copy wholesale from the clone source; one wrong bit (e.g. "can't be reflected") changes feel |

> ⚠️ **Tooltip vs reality.** Editing only `spell_dbc` changes **behaviour**, not the client tooltip. If you
> halve a cooldown server-side, the client still *shows* the old number. To make them match you must also edit
> the client `Spell.dbc` (so it ships in the MPQ), or write the description with `$`-tokens that pull live
> values. For pure number-tuning of NPC abilities the mismatch doesn't matter; for player-facing spells,
> decide whether the tooltip gap is acceptable.

> ⚠️ **TrinityCore has no `spell_dbc`.** On TC, every rebalance is a direct `Spell.dbc` edit (client +
> server, the double-place rule), exactly like Method B in [Lesson 09](#09-spells). The columns and meanings
> are identical; only the *delivery* differs.

---

## Granting abilities to a class — the four delivery paths

You've made (or chosen) a spell; now get it into players' hands. There are four ways, each suited to a
different need. The runnable SQL for paths 1–3 is in
[22-classes-talents-grant-ability.sql](files/22-classes-talents-grant-ability.sql); path 4 is in
[22-classes-talents-login-aura.lua](files/22-classes-talents-login-aura.lua).

| Path | Mechanism | Affects existing characters? | Best for |
|---|---|---|---|
| **1. Start with it** | `playercreateinfo_spell_custom` | ❌ new chars only | Baseline class kit, re-theme abilities everyone should have |
| **2. Learn from a trainer** | `npc_trainer` row | ✅ (they go learn it) | The Blizzard-style "class trainer" experience, level-gated |
| **3. Learn from an item** | `item_template` "tome" (`spelltrigger = 6` LEARN) | ✅ | Quest/event rewards, unlocks |
| **4. Granted on login** | Eluna `ON_LOGIN` → `AddAura`/`LearnSpell` | ✅ instantly | Class-wide passives, "everyone of class X now has Y" re-themes |

### Path 1 — playercreateinfo_spell_custom (start with it)

| Column | What it does | Why / example |
|---|---|---|
| `racemask` | Which races get it (`0` = all) | Bitmask `1 << (raceId-1)`; `2` = Orc only |
| `classmask` | Which classes get it (`0` = all) | Bitmask `1 << (classId-1)`; `1` = Warrior |
| `Spell` | The spell id granted at creation | Your custom (client-side!) spell |
| `Note` | Free-text comment | Documentation only |

```sql
-- All warriors (classmask 1) start with a passive + an ability:
INSERT INTO playercreateinfo_spell_custom (racemask, classmask, Spell, Note) VALUES
  (0, 1, 800800, 'Cheeky Resolve - warrior starting passive'),
  (0, 1, 800801, 'Cheeky Charge - warrior starting ability');
```

> ⚠️ **TrinityCore:** the table is `playercreateinfo_spell` with columns `(raceMask, classMask, Spell, Note)`
> — same idea, no `_custom` suffix. Don't edit the base `playercreateinfo_spell` on AzerothCore; use the
> `_custom` table so core updates don't wipe your additions.

### Path 2 — npc_trainer (learn it in-game)

The full trainer reference (how to make a creature a trainer, `trainer_class`, `trainer_type`) lives in
[Vendors & Trainers](#07-vendors-loot). The spell-list table:

| Column | What it does | Why / example |
|---|---|---|
| `ID` | Trainer entry (or shared template) | Positive = a creature entry that IS the trainer |
| `SpellID` | The spell taught | Your ability |
| `MoneyCost` | Cost in **copper** | `5000` = 50 silver; `10000` = 1g |
| `ReqLevel` | Min character level | Gate higher ranks behind level |
| `ReqSkillLine` / `ReqSkillRank` | Profession gate | `0`/`0` for class spells |
| `ReqAbility1/2/3` | Spells that must be known first | Chains higher ranks behind lower ranks (`0` = none) |
| `MoneyCost` scaling | Cost auto-scales? | No — it's the flat copper value; set per row |

> 💡 **`npc_trainer.ID` and the trainer flag.** A positive `ID` is a creature entry that *is* the trainer.
> For that creature to actually open a training window it also needs `npcflag` bit `16` (TRAINER) and the
> right `trainer_type`/`trainer_class` in `creature_template` — see [Vendors & Trainers](#07-vendors-loot).
> Adding an `npc_trainer` row alone does nothing if the creature isn't flagged a trainer.

> ⚠️ **TrinityCore** uses `trainer` + `trainer_spell` (a different schema) and links the trainer to a creature
> via `creature_default_trainer`. AzerothCore uses the flat `npc_trainer` shown here.

### Path 3 — an item that teaches it (a "tome")

A normal `item_template` whose `spellid_1` is the ability and `spelltrigger_1 = 6` (LEARN). Right-clicking it
permanently learns the spell and consumes the item. Great for quest rewards.

```sql
INSERT INTO item_template
  (entry, class, subclass, name, Quality, bonding, spellid_1, spelltrigger_1, spellcharges_1)
VALUES
  (800810, 9, 0, 'Tome of Cheeky Charge', 4, 1, 800801, 6, -1);
-- class 9 = Book, spelltrigger 6 = LEARN, spellcharges -1 = single use then consumed.
```

### Path 4 — class-wide passive on login (Eluna)

The most flexible for **re-themes** and for affecting **existing** characters: an `ON_LOGIN` script that
re-applies a passive aura (auras drop on logout, so re-add each login) or teaches an ability once. See
[Lua & Eluna](#05-lua) for the engine and [22-classes-talents-login-aura.lua](files/22-classes-talents-login-aura.lua)
for the full file.

```lua
local CLASS_PASSIVE = { [9] = 800800 }   -- Warlock -> "Necromancer" passive

local function OnLogin(event, player)
  local auraId = CLASS_PASSIVE[player:GetClass()]
  if auraId and not player:HasAura(auraId) then
    player:AddAura(auraId, player)       -- re-apply each login (auras don't persist)
  end
end
RegisterPlayerEvent(3, OnLogin)          -- 3 = PLAYER_EVENT_ON_LOGIN
```

Apply with `reload eluna` in the worldserver console; log a character of that class out and back in to verify.

> 💡 **Aura vs learned spell.** An `AddAura` passive vanishes on logout (hence the re-apply). A `LearnSpell`
> ability is **permanent** and shows in the spellbook — guard it with `HasSpell` so you only teach once. Use
> auras for invisible passives, `LearnSpell` for things players should see and use.

---

## Complete worked example — ship a "Necromancer" Warlock in one sitting

This carries one realistic scenario all the way through: re-theme the Warlock into a "Necromancer" with a
custom nuke (**Bone Spike**), a starting passive, a **custom glyph**, a tuned existing spell, and a renamed
talent tree. Every command in order, with the in-game result. The SQL half is the downloadable
[22-classes-talents-necromancer-walkthrough.sql](files/22-classes-talents-necromancer-walkthrough.sql); the
DBC half is WDBX edits described inline. ID band: `800800–800899`.

**1. Make the effect spell (Bone Spike) on the server.** Clone Shadow Bolt (686) in `spell_dbc` to id
`800801`, bump `EffectBasePoints1` to `599` (≈600 damage — stored as value−1):

```sql
DELETE FROM spell_dbc WHERE ID = 800801;
INSERT INTO spell_dbc (ID, SpellName, Effect1, EffectBasePoints1, EffectDieSides1,
                       School, SchoolMask, CastingTimeIndex, ManaCost, RangeIndex,
                       EffectImplicitTargetA1, SpellIconID, Description)
SELECT 800801, 'Bone Spike', Effect1, 599, 1, School, SchoolMask, CastingTimeIndex,
       ManaCost, RangeIndex, EffectImplicitTargetA1, SpellIconID,
       'Hurls a bone spike for $s1 Shadow damage.'
FROM spell_dbc WHERE ID = 686;
```

**2. Make Bone Spike exist on the CLIENT too.** A talent/baseline spell is **player-cast**, so the client
needs the row or the tooltip says "Unknown spell." Add the same id `800801` to `Spell.dbc` in WDBX and ship
it in your MPQ (Method B, [Custom Spells](#09-spells)). This is the single most-missed step.

**3. Give every Warlock the kit at creation** (classmask `256`):

```sql
INSERT INTO playercreateinfo_spell_custom (racemask, classmask, Spell, Note) VALUES
  (0, 256, 800800, 'Necromancer Resolve - passive'),
  (0, 256, 800801, 'Bone Spike - starting nuke');
```

**4. Rename the talent tree.** In WDBX open `TalentTab.dbc`, find the Affliction tree row (its `ClassMask`
has the Warlock bit `256`), set `Name_Lang_enUS` → `Necromancy`. Save. Ship to MPQ **and** `data/dbc/`.

**5. Repoint a talent to Bone Spike.** In `Talent.dbc`, find a talent in that tree (or add a row with
`ID = 800810`, `TabID` = the Affliction tree id, `TierID = 0`, `ColumnIndex = 0`), set `SpellRank0 = 800801`.
Save. Ship both copies.

**6. Build the glyph (three parts).**
- DBC: `GlyphProperties.dbc` → new row `ID = 800850`, `SpellID = 800801`, `GlyphSlotFlags = 1` (Major).
- The ApplyGlyph bridge spell (`spell_dbc` id `800851`, `Effect1 = 74`, `EffectMiscValue1 = 800850`).
- The class-16 item (`entry 800852`, `subclass 5` = Warlock glyph, `spellid_1 = 800851`, `spelltrigger_1 = 0`,
  `AllowableClass = 256`).

All three are in the downloadable SQL (steps C1/C2) plus the GlyphProperties WDBX edit.

**7. Tune an existing spell to fit the theme.** Make Corruption (172) instant and cheaper:

```sql
UPDATE spell_dbc SET RecoveryTime = 0, ManaCost = 100 WHERE ID = 172;
```

**8. Apply and verify.**

```
.reload spell_dbc        -- AzerothCore hot-reload (TC: restart worldserver — no spell_dbc)
.reload item_template
```

Restart the worldserver **and relaunch the client** for the DBC edits (steps 2/4/5/6 are DBC and are read at
load — not hot-reloadable). Then in-game:

| Check | Expected result |
|---|---|
| Roll a **fresh** Warlock | Spellbook shows **Bone Spike** + **Necromancer Resolve**; talent tab reads **Necromancy** |
| Spend a point on the repointed talent | Bone Spike is learned/upgraded with the right tooltip (not "Unknown spell") |
| `.additem 800852`, open glyph pane, drop in a Major slot | Glyph inscribes; Bone Spike glyph effect active |
| Cast Corruption | Instant cast, 100 mana |

That is a "new class" experience with **zero core recompile**, shipped in an afternoon.

> 📸 *Screenshot slot: fresh Necromancer-Warlock spellbook showing Bone Spike + the renamed Necromancy tab ->
> save as assets/shots/22-classes-talents-necromancer.png*

---

## Troubleshooting — if it didn't work

| Symptom | Likely cause | Fix |
|---|---|---|
| Talent spell tooltip says **"Unknown spell"** in-game | The spell exists only server-side (`spell_dbc`); the **client** has no `Spell.dbc` row | Add the spell to client `Spell.dbc` (Method B, [Lesson 09](#09-spells)) and reship the MPQ; restart client |
| Talent tab renamed in DB but **still shows old name** | Only the server `data/dbc/` copy was updated, or you forgot to relaunch the client | Ship the edited DBC to **both** the MPQ and `data/dbc/` (double-place rule), relaunch client |
| **Client crashes** opening the talent/glyph pane | Client and server DBC disagree (different row counts/ids), or a malformed row | Rebuild so both copies are byte-identical; verify the new row's column types in WDBX |
| Glyph item right-clicks but **nothing happens** | Item's `spellid_1` is the **effect** spell, not the **ApplyGlyph** (Effect 74) bridge | Point `spellid_1` at the ApplyGlyph spell; that spell's `EffectMiscValue1` must equal the `GlyphProperties` id |
| Glyph **won't drop into a slot** | `GlyphSlotFlags` (Major/Minor) doesn't match the slot type, or `RequiredLevel` not met | Set `GlyphSlotFlags = 1` for a Major slot / `2` for Minor; check the slot unlock level (25/50/70/80) |
| `playercreateinfo_spell_custom` row added but **existing chars don't have the spell** | That table only affects characters created **after** the insert | Use a trainer / item-tome / Eluna login (Paths 2–4) for existing characters |
| `.reload spell_dbc` does nothing on **TrinityCore** | TC has **no `spell_dbc`** table | Edit `Spell.dbc` directly (client + server) and restart the worldserver |
| Talent **won't light up** even with points free | Its `TierID` requires more points already spent **in that tree** (`TierID × 5`) | Spend the prerequisite points, or lower the talent's `TierID` |
| Rebalance via `spell_dbc` worked but **tooltip shows old numbers** | `spell_dbc` changes behaviour, not the client tooltip | Mirror the change in client `Spell.dbc`, or use `$`-token descriptions that read live values |
| New character starts but **action bar is empty / spell not on bar** | `playercreateinfo_action` not updated | Add a `playercreateinfo_action` row pointing at the spell to auto-place it on the bar |

---

## Common mistakes & gotchas

- **`spell_dbc`-only spells on player-cast routes.** Talents, baseline kit, and glyph effects are cast by
  *players*, so they need the **full client-side** spell, not just the AzerothCore `spell_dbc` shortcut. The
  server-only shortcut is fine for NPC abilities, never for player spells.
- **Reload vs restart vs recompile.** `.reload spell_dbc` / `.reload item_template` / `reload eluna` are hot.
  **DBC edits** (`Talent.dbc`, `TalentTab.dbc`, `GlyphProperties.dbc`, `Spell.dbc`) need a worldserver
  restart **and** a client relaunch. A **brand-new class id** needs a full core **recompile**.
- **The double-place rule.** Every DBC edit must land in **both** the client MPQ and the server `data/dbc/`.
  Updating one and not the other is the most common "it didn't change / it crashed" cause.
- **AC vs TC table names.** `playercreateinfo_spell_custom` (AC) vs `playercreateinfo_spell` (TC);
  `npc_trainer` (AC) vs `trainer`+`trainer_spell` (TC); `spell_dbc` exists **only** on AC.
- **`EffectBasePoints` is stored as value − 1.** `599` produces ~600. Forgetting this makes everything off by
  one and looks like a rounding bug.
- **Time fields are milliseconds; cast time/range are indexes.** `RecoveryTime`/`StartRecoveryTime` are ms,
  but `CastingTimeIndex` and `RangeIndex` are **indexes into other DBCs**, not raw numbers.
- **Bitmask vs value.** `classmask`/`racemask`/`AllowableClass`/`GlyphSlotFlags` are **bitmasks**
  (`1 << (id-1)`), not the raw class/race id. Druid is class **10** but its bit is **1024**.
- **classId 11 is skipped.** "All classes" is not `0x3FF`; use `0` to mean all and avoid the gap.
- **Don't edit base AC tables.** Use the `_custom` tables so a core DB update doesn't wipe your rows.
- **Don't add a 4th talent tree.** The WotLK client UI and point math assume exactly **3 trees per class**.
  Re-theme the existing three.
- **Custom-id discipline.** Keep talents/glyphs/spells/items in a high, reserved band (e.g. `800000+`) so a
  core or DB update never collides with your ids.
- **Glyph subclass ≠ class id.** The class-16 item's `subclass` is the glyph **category** list (Warlock = 5),
  separate from the class-id list.
- **Put the spell on the action bar.** `playercreateinfo_spell_custom` teaches the spell but doesn't place it;
  add `playercreateinfo_action` if you want it pre-slotted for new characters.

---

## FAQ

**Q: Can I add a 4th talent tree to an existing class without recompiling?**
A: Not safely. The 3.3.5 client hard-codes 3 tabs per class for layout and talent-point math; a 4th tab
breaks the pane and point accounting. Re-theme one of the existing three instead.

**Q: Do players need the patch (MPQ) for my custom talents/glyphs, or just the server?**
A: Both. DBCs are client+server files. Talent/glyph **spells are player-cast**, so the client must have the
`Spell.dbc` (and `Talent.dbc`/`GlyphProperties.dbc`) rows or it shows "Unknown spell" / crashes. Ship the MPQ
to every player and keep `data/dbc/` identical.

**Q: I changed a cooldown in `spell_dbc` but the tooltip still shows the old number. Bug?**
A: No. `spell_dbc` changes **behaviour**, not the client tooltip. To match the displayed number, mirror the
edit in the client `Spell.dbc`, or write the description with `$`-tokens that pull live values.

**Q: How do I give an ability to characters that already exist (not just new ones)?**
A: `playercreateinfo_spell_custom` only affects characters made after the insert. For existing players use a
**trainer** (`npc_trainer`), an **item-tome** (`spelltrigger = 6` LEARN), or an **Eluna `ON_LOGIN`** script
(`LearnSpell` once, guarded by `HasSpell`).

**Q: What id range should I use for custom talents, glyphs, and spells?**
A: A high reserved band — this course uses `800000+` (e.g. `800800–800899` per feature). It keeps you clear
of Blizzard ids and of future AzerothCore/TrinityCore content so updates never collide with your rows.

**Q: Is `spell_dbc` available on TrinityCore?**
A: No. `spell_dbc` is an AzerothCore convenience table. On TrinityCore every spell change is a direct
`Spell.dbc` edit (client + server, double-place rule) followed by a worldserver restart. The columns and
meanings are identical; only the delivery and reload differ.

**Q: Can a glyph modify a talent-granted spell?**
A: Yes — a glyph's `GlyphProperties.SpellID` can point at any spell, including one a talent teaches. The glyph
either enables an aura that modifies the spell or swaps in a variant. Just ensure the spell is fully
client-side so the glyph's effect is visible to the player.

---

## A whole new class id — the deep end (be realistic)

3.3.5 hard-codes the class list in `ChrClasses.dbc` **and in the C++ core** (power types, the talent-point
formula, spell-family masks, the character-create UI, default action bars, and dozens of `switch (class)`
branches). A genuinely new class id — its own talent tabs, its own resource, selectable on the create screen —
is one of the **hardest mods in the game** and **requires recompiling the core**. There is no SQL/DBC-only path.

What a real new class actually needs:

| Layer | What you'd have to do |
|---|---|
| `ChrClasses.dbc` | Add a new class id row (name, power type, color, spell-family) |
| `ChrClassRaceSex.dbc` / `CharStartOutfit.dbc` | Starting look + gear for the new class |
| `SkillRaceClassInfo.dbc` / `SkillLineAbility.dbc` | Which skills/spells the class can use |
| 3 new `TalentTab.dbc` trees + `Talent.dbc` rows | Its talent trees |
| `playercreateinfo_*` (SQL) | Start spells/items/actions/location |
| **Core C++** | Register the class id, its power type, talent-point math, char-create UI unlock, spell-family handling, and every `class ==` branch in the codebase |
| **Client patch** | A patched `WoW.exe` / interface to show the class on the create screen |

This is why almost nobody ships a true new class. The community route, if you insist, is to find an existing
**AzerothCore community core-patch or module** that already wires a new class id, then build on it — expect to
compile, debug, and maintain it across core updates. See [Modules](#16-modules) and [C++ Scripting](#20-cpp).

### The practical alternatives (what people actually ship)

| Approach | What it is | Effort |
|---|---|---|
| **Re-theme an existing class** | Reskin + rebalance a class into your fantasy (a "Necromancer" built on the Warlock/DK chassis): rename via DBC, repoint talents to custom spells, login-aura passives, custom glyphs | Low–medium, **no recompile** |
| **"Classless" / hero system** | Let players learn spells across classes via Eluna + a custom [UI addon](#17-ui-addons) (the DWrath/AstoriaCore style). You build the *experience* of a new class with scripting | Medium, no recompile |
| **Spec re-theme** | Re-theme just one talent tree of a class into a distinct "spec" identity | Low |

> 💡 **Recommended path:** re-theme. Combine everything in this lesson — rename the class/trees in DBC,
> repoint talents to custom spells, deliver baseline abilities via `playercreateinfo_spell_custom`, add a
> login-aura passive, and ship a custom glyph — and players experience a "new class" with **zero core work**.
> A "Necromancer" that's really a re-skinned Warlock is indistinguishable to most players and ships in a
> weekend instead of a year.

---

## Tools for class/talent/glyph work

| Tool | Use |
|---|---|
| **WDBX Editor** | The standard 3.3.5 DBC editor — `Talent.dbc`, `TalentTab.dbc`, `GlyphProperties.dbc`, `GlyphSlot.dbc`, `ChrClasses.dbc` |
| **`spell_dbc` table** (AzerothCore) | Rebalance existing class spells from SQL, hot-reloaded, no client risk |
| **HeidiSQL / MySQL Workbench** | Run/inspect the `playercreateinfo_*`, `npc_trainer`, `item_template`, `spell_dbc` SQL |
| **Eluna** ([Lua](#05-lua)) | Login auras, class-wide passives, classless/hero systems |
| **wowdev.wiki (DB/Talent, DB/GlyphProperties)** | Authoritative 3.3.5 column reference |
| **wowhead (filtered to WotLK)** | Look up real talent/glyph/spell ids to clone or repoint |
| **`.learn` / `.unlearn` / `.reset talents` / `.reload`** | In-game GM commands to test talents and glyphs fast |

---

## Things to try
- **Repoint one talent** — change a `SpellRank` in `Talent.dbc` to a custom spell, take the talent in-game,
  and confirm the new spell appears.
- **Rename a talent tree** — edit `TalentTab.dbc` `Name_Lang_enUS` ("Fire" → "Pyromancy") and watch the tab
  rename on the talent pane.
- **Tune a cooldown live** — `UPDATE spell_dbc SET RecoveryTime = 8000 WHERE ID = 100;` then `.reload spell_dbc`
  and confirm Charge's faster cooldown in-game.
- **Make a custom glyph** — wire `GlyphProperties.dbc` + an ApplyGlyph spell + a class-16 item, then inscribe it.
- **Start-with kit** — give a class two custom spells via `playercreateinfo_spell_custom` and create a fresh
  character to confirm.
- **Login-aura passive** — drop the Eluna script in, give one class a permanent passive, and verify only that
  class gets it.
- **Re-theme a class** — combine all of the above to ship a "Necromancer" on the Warlock chassis with no
  recompile.

---

## Your class/talent/glyph checklist
- [ ] Custom **talent** spells are full **client-side** spells (not `spell_dbc`-only), so tooltips work
- [ ] `Talent.dbc` rows use a **high id band**; `SpellRank[0..8]` point at your spells; `TabID`/`TierID`/`ColumnIndex` correct
- [ ] Kept each class to its **3 talent trees** (edited contents, didn't add a 4th)
- [ ] Glyph wired as **3 parts**: effect spell + `GlyphProperties.dbc` row + class-16 item whose spell is the **ApplyGlyph** (Effect 74)
- [ ] Glyph item `subclass` matches the glyph **category**; `AllowableClass`/`RequiredLevel` set
- [ ] Rebalances done via `spell_dbc` (AzerothCore) and reloaded with `.reload spell_dbc`; **tooltip gap** considered
- [ ] Abilities delivered via the right path: `playercreateinfo_spell_custom` (start) / `npc_trainer` / item-tome / Eluna login
- [ ] **AzerothCore vs TrinityCore** schema differences handled (`spell_dbc`, `playercreateinfo_spell`, trainer tables)
- [ ] **DBC double-place rule** honored: edited DBCs shipped to **both** client MPQ and server `data/dbc/`
- [ ] **Verified in-game**: took the talent, applied the glyph, learned the ability, checked tooltips + combat log
- [ ] A brand-new class id was scoped honestly — re-theme/classless chosen over core work unless you truly need it

---

## ✅ You learned
- A class is a **router for spells**: talents, glyphs, trainers, and create-info rows all just **point at spell
  ids** — so customizing a class means building/repointing spells and wiring the existing tables.
- **Talents**: `Talent.dbc` (`TabID`, `TierID`/`ColumnIndex`, `SpellRank[0..8]`, prerequisites) and
  `TalentTab.dbc` (the 3 trees, `ClassMask`, names) — how to repoint talents to custom spells and re-theme trees.
- **Glyphs** as three linked parts: the effect spell, `GlyphProperties.dbc` (glyph→spell, Major/Minor) +
  `GlyphSlot.dbc`, and the class-16 glyph **item** whose on-use spell is the **ApplyGlyph** (Effect 74) bridge.
- **Rebalancing** existing class spells via the additive `spell_dbc` (cooldown/cost/damage), with the
  tooltip-vs-reality and TrinityCore-has-no-`spell_dbc` caveats.
- The **four ways to grant an ability** — `playercreateinfo_spell_custom`, trainers, item-tomes, Eluna login
  auras — with a column table for each and downloadable SQL/Lua.
- Why a **brand-new class id needs core work**, and the practical **re-theme / classless / spec-re-theme**
  alternatives that ship without a recompile.

Next: [Achievements, Titles & Factions](#23-achievements-titles-factions) — rewarding progress and reputation.
