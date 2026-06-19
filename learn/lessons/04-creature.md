<!-- pass2-complete -->
# Custom Creature + Model

> **The one idea:** a creature you see in the world is really *four linked rows in a chain* —
> `creature_template` (the NPC's rules) → a **DisplayID** → `CreatureDisplayInfo.dbc` (which texture) →
> `CreatureModelData.dbc` (which `.m2`) → the model file itself. Learn the chain and every custom NPC,
> reskin, or from-scratch model is just *editing one link*.

![The creature DisplayID chain: creature_template links by displayid to CreatureDisplayInfo, then CreatureModelData, then the .m2 model file; AzerothCore links via creature_template_model, TrinityCore via modelid1](assets/creature-chain.svg)

This is the big lesson. By the end you'll understand **every column** that defines an NPC, **both paths**
to a custom look (cheap reskin vs. full Blender model), the **one AzerothCore-vs-TrinityCore difference**
that trips everyone up, and how to spawn, persist, and debug what you make. We start with a recipe you can
finish in 30 minutes (a custom-skinned boss wolf), then go as deep as you want.

**What you'll build:** a custom "Cheeky Dire Wolf" boss — new skin, scaled up, spawned and patrolling.
**What you need:** the texture tools from [Textures](#02-texture) + a DBC editor + your dev server from [Engine Setup](#01-engine).
**Time:** ~30 minutes for Part A; Part B (full model) is a multi-day craft.

⬇ Follow-along files: [04-creature-reskin.sql](files/04-creature-reskin.sql) ·
[04-creature-walkthrough.sql](files/04-creature-walkthrough.sql) ·
[04-creature-template-full.sql](files/04-creature-template-full.sql) ·
[04-creature-spawn.sql](files/04-creature-spawn.sql) ·
[04-creature-addon-equip.sql](files/04-creature-addon-equip.sql) ·
[04-creature-newmodel.sql](files/04-creature-newmodel.sql) ·
[04-creature-gm-commands.txt](files/04-creature-gm-commands.txt) ·
[04-creature-gotchas.txt](files/04-creature-gotchas.txt) ·
[04-creature-build.ps1](files/04-creature-build.ps1)

---

## The display chain, link by link

Everything in this lesson hangs off this chain. Read it top to bottom once and the whole lesson is just
detail:

| Link | Lives in | Holds | Points to next by |
|---|---|---|---|
| `creature_template` | **world DB** (SQL) | name, level, faction, flags, AI — *the NPC's rules* | a **DisplayID** |
| **DisplayID link** | `creature_template_model` (AC) / `modelid1-4` (TC) | which display(s) this NPC uses + relative scale + probability | `CreatureDisplayInfo.ID` |
| `CreatureDisplayInfo.dbc` | **client + server DBC** | which textures, display scale, sound, blood, particle color | `ModelID` → `CreatureModelData` |
| `CreatureModelData.dbc` | **client + server DBC** | path to the `.m2`, bounding box, collision, footprint, swim/fly speed | the `.m2` file |
| `.m2` (+ `.skin`, `.anim`, `.blp`) | **client MPQ only** | actual geometry, rig, animations, texture refs | — (the model) |

The two big takeaways:

- **Reskin path** (Part A) = a brand-new `CreatureDisplayInfo` row pointing at the *same* `ModelID` but a
  *different texture*. No 3D work. This is 90% of "custom creatures" on real servers.
- **New-model path** (Part B) = a new `CreatureModelData` row (the new `.m2`) **and** a new
  `CreatureDisplayInfo` row pointing at it. This needs Blender + M2Mod.

> 💡 **Why DBCs live in two places:** the **client** reads its copy from `patch-*.MPQ` to *draw* the model;
> the **server** reads `data/dbc/` to *validate* the displayid you assign. If the two copies disagree, you
> get an invisible NPC or a `#132` crash. Same files, both sides — this rule will save you hours.

> ⚠️ **Custom IDs:** always pick IDs in a **high, private range** (e.g. creature entries `900000+`, DBC IDs
> `90000+`) so a future core update or an imported dataset never collides with yours. We use `900100` and
> `99001` throughout.

---

## Part A — a custom creature that reskins an existing model

The achievable path: a unique-looking NPC with **zero 3D work** — a new texture and two small DBC edits.

### Step 1 — Make the skin (recap of [Textures](#02-texture))
Extract the wolf's texture with [wow.export](https://github.com/Kruithne/wow.export), recolor the PNG, and
save it under a **new name** so you don't override the original wolf everywhere:

```
20-source/textures/Creature/Wolf/CheekyDireWolf.png   →  CheekyDireWolf.blp
```

### Step 2 — New CreatureDisplayInfo row → your DisplayID
Open **`CreatureDisplayInfo.dbc`** in a DBC editor (WDBX Editor / DBCEditor), find a wolf row, **duplicate
it**, and set:

| Field | Set to | Why / example |
|---|---|---|
| `ID` | a new unused id (e.g. `99001`) | **this becomes your DisplayID** — write it down, it's the glue |
| `ModelID` | keep the wolf's value | you're reusing the wolf geometry, only the texture changes |
| `Sound` | keep or clear | the creature's sound kit (growls/footsteps); see [Sounds](#10-mounts-pets-sounds) |
| `ExtendedDisplayInfo` | `0` | only humanoids/players use this (equipment layering) — leave 0 |
| `CreatureModelScale` | `1.5` | a *display-level* scale baked into the look — makes a hulking boss-wolf |
| `CreatureModelAlpha` | `255` | opacity 0–255; drop it for a ghostly NPC |
| `TextureVariation[0]` | `CheekyDireWolf` | **your skin**, filename only, no `.blp`, no folder |
| `TextureVariation[1..2]` | usually empty | extra texture slots (some models use 2–3 tiles) |
| `BloodID` | keep | which blood splat plays when hit |
| `NPCSoundID` | keep or `0` | the greeting/aggro voice set |
| `ParticleColorID` | `0` | tints model particle effects (glow auras) |
| `geosetData` | keep `0`s | which mesh sub-pieces show (helmets, etc. — model-specific) |
| `ObjectEffectPackageID` | `0` | attached object effects, rarely needed |

> 📸 *Screenshot slot: WDBX Editor with the duplicated CreatureDisplayInfo row, new ID + TextureVariation[0]
> highlighted → save as assets/shots/04-creature-wdbx.png*

> 💡 **Reskin = one DBC.** Because you reuse the model, you only touch `CreatureDisplayInfo`. You'd add a
> `CreatureModelData` row *only* for a brand-new `.m2` (Part B).

### Step 3 — Lay it out + build
Drop the edited DBC and the texture into your source tree:
```
20-source/dbc/CreatureDisplayInfo.dbc
20-source/textures/Creature/Wolf/CheekyDireWolf.png
```
```powershell
powershell -ExecutionPolicy Bypass -File files/04-creature-build.ps1
```
This converts the PNG → BLP, packs the skin into `patch-MOD.MPQ` (client), **and** copies the DBC to
`server-deploy/dbc/`. Put that DBC in your server's `data/dbc/` and **restart the worldserver** (DBCs only
load at boot — `.reload` does **not** reload DBC files). See [Build Pipeline](#18-packaging).

### Step 4 — Create the creature + link the display (SQL)
Use [04-creature-reskin.sql](files/04-creature-reskin.sql), replacing the placeholder with your DisplayID:

```sql
DELETE FROM creature_template WHERE entry = 900100;
INSERT INTO creature_template
  (entry, name, subname, minlevel, maxlevel, faction, npcflag, unit_class, rank,
   HealthModifier, ScaleModifier, AIName)
VALUES
  (900100, 'Cheeky Dire Wolf', 'Apex Predator', 80, 80, 14, 0, 1, 3,
   8.0, 1.0, 'SmartAI');
```
Now the **one AzerothCore vs TrinityCore difference**:
```sql
-- AzerothCore: display ids live in their OWN table (an NPC can have several)
DELETE FROM creature_template_model WHERE CreatureID = 900100;
INSERT INTO creature_template_model
  (CreatureID, Idx, CreatureDisplayID, DisplayScale, Probability)
VALUES (900100, 0, 99001, 1, 1);
```
```sql
-- TrinityCore: display ids are COLUMNS on creature_template (use INSTEAD)
UPDATE creature_template SET modelid1 = 99001 WHERE entry = 900100;
```

### Step 5 — See it
```
.reload creature_template
.npc add 900100
```
A giant custom-skinned wolf appears where you stand. 🐺 Walk around it — the `CreatureModelScale 1.5`
(display) times `ScaleModifier 1.0` (template) gives the final in-world size.

> 📸 *Screenshot slot: the spawned Cheeky Dire Wolf boss in game next to your character for scale → save as assets/shots/04-creature-result.png*

---

## The complete worked example, zero to boss (every command, in order)

Part A above is split across texture/DBC/SQL. Here is the **one uninterrupted run** — exactly what you type,
in what order, and what you should see at each step. Follow it literally once and you've done a real custom
creature. Full SQL: [04-creature-walkthrough.sql](files/04-creature-walkthrough.sql).

**Scenario:** a level-80 boss "Cheeky Dire Wolf" — recolored skin, 1.5× display size, frost-glow aura,
hostile, roaming, that respawns 5 minutes after death.

| # | Where | You do | Expected result |
|---|---|---|---|
| 1 | wow.export | Extract `Creature\Wolf\` textures; recolor one PNG; save as `CheekyDireWolf.png` | a new tinted wolf texture (the original wolf is untouched) |
| 2 | WDBX Editor | Open `CreatureDisplayInfo.dbc`, **duplicate** a wolf row → `ID=99001`, keep `ModelID`, set `TextureVariation[0]=CheekyDireWolf`, `CreatureModelScale=1.5` | one new display row; write down **99001** |
| 3 | PowerShell | `powershell -ExecutionPolicy Bypass -File files/04-creature-build.ps1` | PNG→BLP, skin packed into `patch-MOD.MPQ`, DBC copied to `server-deploy/dbc/` |
| 4 | Filesystem | Copy that `CreatureDisplayInfo.dbc` into the server's `data/dbc/`, copy `patch-MOD.MPQ` into the client's `Data/` | both halves of the DBC now agree |
| 5 | Worldserver | **Restart the worldserver** (not `.reload` — DBCs load only at boot) | server now knows display id 99001 |
| 6 | SQL (HeidiSQL) | Run the `creature_template` + display-link INSERTs from the walkthrough file (pick AC or TC block) | rows in `creature_template` (+ `creature_template_model` on AC) |
| 7 | In-game GM | `.reload creature_template` then `.reload creature_template_addon` | console confirms reload, no errors |
| 8 | In-game GM | `.npc add 900100` | a 1.5× recolored wolf with a **skull** nameplate appears at your feet |
| 9 | In-game GM | `.npc info` | reads back **Entry 900100, DisplayID 99001, Faction 14** — your proof it's wired right |
| 10 | In-game GM | walk away, attack it, `.npc set movetype 1` | it's hostile, roams, and (with the addon row) has a frost glow |
| 11 | SQL | `.npc info` gives coords → paste into the `INSERT INTO creature` block → run it | the spawn now survives restarts and ships in your package |

```sql
-- The load-bearing four statements (AzerothCore), condensed:
INSERT INTO creature_template
  (entry, name, subname, minlevel, maxlevel, faction, npcflag, unit_class, rank,
   type, family, HealthModifier, DamageModifier, ScaleModifier, AIName)
VALUES
  (900100, 'Cheeky Dire Wolf', 'Apex Predator', 80, 80, 14, 0, 1, 3,
   1, 1, 8.0, 2.0, 1.0, 'SmartAI');

INSERT INTO creature_template_model
  (CreatureID, Idx, CreatureDisplayID, DisplayScale, Probability)
VALUES (900100, 0, 99001, 1, 1);

INSERT INTO creature_template_addon (entry, mount, bytes1, bytes2, emote, auras)
VALUES (900100, 0, 0, 1, 0, '12544');          -- 12544 = Frost Armor visual

INSERT INTO creature
  (id1, map, zoneId, areaId, spawnMask, phaseMask,
   position_x, position_y, position_z, orientation, spawntimesecs, wander_distance, MovementType)
VALUES (900100, 0, 0, 0, 1, 1, -8913.2, 554.6, 93.8, 3.14, 300, 10, 1);
```

> 💡 **If step 8 shows a tiny shadow / error cube instead of a wolf**, you skipped step 4 or step 5 — the
> server doesn't have display id 99001 yet. Jump to *If it didn't work* below. This single failure is ~80%
> of "my custom creature is invisible" reports.

The frost-glow aura and the permanent sheathed/standing state come from `creature_template_addon` —
covered next, since most tutorials skip it entirely.

---

## creature_addon & creature_equip_template — the looks most tutorials skip

`creature_template` + the display chain make the NPC *exist*. Two more tables give it the **finishing
touches** real servers use constantly: persistent auras/mounts/emotes, and visible weapons. Full reference:
[04-creature-addon-equip.sql](files/04-creature-addon-equip.sql).

### `creature_template_addon` (applies to every spawn of the entry)
There's also `creature_addon` (no `_template`) with the same columns but keyed by **GUID** — use it to
override a single placed individual.

| Column | What it does | Why / example |
|---|---|---|
| `entry` | the `creature_template.entry` (GUID for `creature_addon`) | `900100` |
| `path_id` | scripted waypoint path id → `waypoint_data` | non-zero for a fixed patrol (with `MovementType 2`) |
| `mount` | a **DisplayID** the creature rides | a kodo-mounted tauren, a wolf-rider — `0` = none |
| `bytes1` | packed stand state / anim tier | low byte = stand state: `0` stand, `1` sit, `3` sleep, `8` dead, `9` kneel |
| `bytes2` | packed sheath / pvp flags | `1` = weapons sheathed; affects how a guard stands |
| `emote` | a **looping** emote id | `333` read book, `173` talk, `0` none — makes ambient townsfolk feel alive |
| `visibilityDistanceType` | how far away it's drawn | `0` normal; bump for a giant boss you should see from afar (see [Phasing & Conditions](#13-phasing-conditions)) |
| `auras` | **space-separated** spell ids cast on spawn | `'12544'` Frost Armor glow; `'12544 873'` two visual buffs |

> ⚠️ **`auras` is a space-separated string, not one number.** `'12544 873'` is *two* auras. A comma or a
> stray `.blp`-style mistake silently applies nothing. These must be real `Spell.dbc` ids that exist on your
> server (see [Spells & Effects](#09-spells)).

### `creature_equip_template` (visible weapons / shield)
Only models with weapon **attachment points** show these — a wolf has none; a guard, boss, or vendor does.

| Column | What it does | Why / example |
|---|---|---|
| `CreatureID` | the `creature_template.entry` | `900101` |
| `ID` | equipment **set** index (`1..N`) | `creature.equipment_id` picks which set a spawn wears |
| `ItemID1` | main-hand **item entry** (its DisplayInfo = the model) | `49623` Shadowmourne — by `item_template.entry`, *not* a displayid |
| `ItemID2` | off-hand | a shield or second weapon |
| `ItemID3` | ranged / relic | bow, gun, wand, libram |
| `VerifiedBuild` | provenance marker | leave `-1`; it has no gameplay effect |

> 💡 **Weapons reference an *item*, not a model.** You give it `item_template.entry` and the engine looks up
> that item's `displayid` for you. Pick any existing weapon item, or make a custom one in
> [Items & Equipment](#03-item). Then set `UPDATE creature SET equipment_id = 1 WHERE id1 = 900101;`.

---

## Every creature_template column worth knowing

`creature_template` is the heart of an NPC. You rarely set all of it, but knowing what each column does is
the difference between "copying SQL" and "designing creatures." Here is the **full working set** (WotLK
3.3.5; AC and TC share these unless noted). Full reference: [04-creature-template-full.sql](files/04-creature-template-full.sql).

### Identity & level
| Column | What it does | Why / example |
|---|---|---|
| `entry` | the unique creature ID | the number you spawn (`.npc add 900100`); use `900000+` for custom |
| `name` | display name over the head | `'Cheeky Dire Wolf'` |
| `subname` | `<title>` under the name | `'Apex Predator'`, or `'Banker'`, `'<Stormwind Guard>'` |
| `IconName` | the cursor tooltip verb | `'Speak'`, `'Buy'`, `'Trainer'` — shown on hover |
| `minlevel` / `maxlevel` | level range it rolls in | equal for a fixed-level boss (`80`/`80`) |
| `exp` | expansion of base stats | `0` classic, `1` TBC, `2` WotLK — picks the stat curve |
| `gossip_menu_id` | which gossip window opens on right-click | `0` = none; non-zero needs `npcflag` bit `1` set + a `gossip_menu` row ([Story & Gossip](#06-story)) |
| `VerifiedBuild` (TC) | client build the row was sniffed from | provenance only, leave `0`/`-1` — **AC omits this column** |

### Faction, flags & reactions
| Column | What it does | Why / example |
|---|---|---|
| `faction` | **FactionTemplate.dbc id** — who it likes/hates | `14` = hostile to everyone; `35` = friendly to all; `enemy of all` makes a boss |
| `npcflag` | bitmask of interactions (gossip/vendor/quest/trainer/etc.) | `1`=Gossip, `2`=QuestGiver, `16`=Trainer, `128`=Vendor, `4096`=Banker, `8192`=Flight Master, `131072`=Stable Master — *combine by adding* |
| `npcflag2` (some TC builds) | overflow flags (transmog/account-bank, later content) | almost always `0` on 3.3.5 — **AC keeps it all in `npcflag`** |
| `unit_flags` | per-unit toggles (immune, non-attackable, not selectable) | `256`=passive (won't aggro), `512`=not selectable, `33554432`=disable move — handy for statues/props |
| `unit_flags2` | second flags field (feign death, force-move, mirror image) | niche; mostly left `0` |
| `dynamicflags` | runtime display flags (lootable, tapped, track-unit, dead) | usually `0`; the core sets most of these live |
| `type` | creature type | `1` Beast, `2` Dragonkin, `3` Demon, `4` Elemental, `6` Undead, `7` Humanoid, `8` Giant, `9` Mechanical, `10` Not specified, `11` Totem, `12` Non-combat Pet, `13` Gas Cloud — drives tracking/CC/skin rules |
| `type_flags` | type bitmask (tameable, boss, herb/mineable corpse) | `1`=tameable by hunters, `4`=skinnable corpse, `256`=mining corpse, `512`=herb corpse, `262144`=DnD/boss-immune — *combine by adding* |
| `rank` | elite tier | `0` normal, `1` Elite, `2` Rare Elite, `3` Boss, `4` Rare — sets the nameplate dragon/skull (`5`–`6` exist but unused in 3.3.5) |

### Looks & scale
| Column | What it does | Why / example |
|---|---|---|
| `modelid1`–`modelid4` (**TC**) | up to 4 DisplayIDs, picked at random | TrinityCore's display link; **not used on AC** (see below) |
| `ScaleModifier` (`scale` in some schemas) | template-level size multiplier | stacks on top of the display's `CreatureModelScale` |
| `Health_mod` / `Mana_mod` aliases | older schema names for the modifiers | newer AC uses `HealthModifier`/`ManaModifier` — match your DB's actual column |
| `equipment_id` (lives on the **spawn**, not template) | which `creature_equip_template` set to wear | set on the `creature` row, default `1` if a set exists |
| `gossip_menu_id` | which gossip window opens | links to [Story & Gossip](#06-story) menus; needs `npcflag` bit `1` |
| `movementId` | a `creature_movement_override` / formation preset | `0` = use the default `MovementType`; advanced choreography |

### Combat stats
| Column | What it does | Why / example |
|---|---|---|
| `HealthModifier` | HP multiplier vs the auto stat curve | `8.0` for a beefy boss; `0.5` for a fragile critter |
| `ManaModifier` | mana multiplier | for casters |
| `ArmorModifier` | armor multiplier | tankier elites |
| `DamageModifier` | melee damage multiplier | hits harder |
| `BaseAttackTime` / `RangeAttackTime` | swing speed (ms) | `2000` = a 2s swing |
| `unit_class` | drives auto-stat scaling | `1` Warrior, `2` Paladin, `8` Mage — affects power type & curve |
| `mindmg` / `maxdmg` / `attackpower` | manual damage override | set when you want exact numbers, not the curve |
| `dmgschool` | damage school | `0` physical, `4` Frost — a frost-elemental's melee can be Frost |
| `mechanic_immune_mask` | bitmask of CC it ignores | bosses immune to stun/fear/charm |
| `spell_school_immune_mask` | school damage it ignores | a fire elemental immune to fire |
| `resistance1`–`6` | per-school resistances | Holy/Fire/Nature/Frost/Shadow/Arcane |

### Movement & behavior
| Column | What it does | Why / example |
|---|---|---|
| `speed_walk` / `speed_run` | movement speed multipliers | `1.0` default; bump for a fast hunter pet |
| `MovementType` | how it idles | `0` idle, `1` random roam, `2` waypoints (links to `waypoint_data`) |
| `InhabitType` | ground/water/air | `1` ground, `2` water, `4` air — set `3` for amphibious murlocs |
| `HoverHeight` | float distance off ground | for ghosts / flying casters |
| `RegenHealth` | regen out of combat | `0` for a boss that stays damaged in a script |

### AI, loot & families
| Column | What it does | Why / example |
|---|---|---|
| `AIName` | which AI runs it | `'SmartAI'` (data-driven, see [SmartAI](#08-smartai)), `'EventAI'`, or blank for C++/Eluna |
| `ScriptName` | named C++ script | links to a compiled script ([C++ Scripting](#20-cpp)) |
| `lootid` | normal loot table | links to `creature_loot_template` ([Vendors & Loot](#07-vendors-loot)) |
| `pickpocketloot` | rogue pickpocket loot | rogues only |
| `skinloot` | skinning loot | needs `type_flags` skinnable |
| `mingold` / `maxgold` | gold dropped | coin reward range |
| `VehicleId` | vehicle template | turns it into a mountable rig ([Vehicles](#25-transports-vehicles)) |
| `family` | beast family | tameable pet family (wolf, cat) for hunters |
| `trainer_type` / `trainer_class` / `trainer_race` | trainer gating | who can learn from a trainer NPC |
| `KillCredit1` / `KillCredit2` | counts toward a *different* creature's quest credit | "kill the swarm" credited to the boss |
| `RacialLeader` | is a faction leader | affects some quests/PvP |
| `npcflag` (recap) | see Faction/flags table | the interaction bitmask; additive |
| `movementType` (template default) | idle behavior new spawns inherit | overridden per-spawn by `creature.MovementType` |
| `flags_extra` | engine bitmask (trigger, no-XP, civilian, instance-bind, ghost-visible) | see the dedicated table below — these bits cause the most "why is it acting weird" tickets |

#### `flags_extra` bits worth knowing (combine by adding)
| Value | Flag | Why / example |
|---|---|---|
| `1` | INSTANCE_BIND | binds players who enter its instance |
| `2` | CIVILIAN | won't call for help / give honor; town NPCs |
| `4` | NO_PARRY | can't parry |
| `32` | NO_CRUSH | melee never delivers crushing blows |
| `64` | NO_XP | gives no XP **or loot** — training dummies, event mobs |
| `128` | TRIGGER | invisible scripting trigger NPC (no model needed) |
| `256` | NO_TAUNT | immune to taunt — many raid bosses |
| `4096` | GHOST_VISIBILITY | only dead/ghost players can see/interact (spirit healers) |
| `0x8000` (32768) | DUNGEON_BOSS | flagged as a dungeon boss for the encounter system |
| `0x80000` (524288) | NO_SELL_VENDOR | excluded from a vendor's restock logic |

> 💡 **`flags_extra 64` (NO_XP) silently disables loot too.** If your boss drops nothing, check you didn't
> copy a trigger/dummy template that had this set.

> 💡 **`npcflag` is additive.** A vendor that also gives quests = `128 + 2 = 130`. A full reference of the
> common bits is in [04-creature-gm-commands.txt](files/04-creature-gm-commands.txt) and the
> [ID reference lesson](#37-reference).

> ⚠️ **`faction 35` makes things invincible-friendly.** A friendly-to-all faction means players *can't
> attack it*. For a boss you want `14` (hostile to all) or a real hostile faction id. Faction ids come from
> `FactionTemplate.dbc`, not `Faction.dbc`.

---

## AzerothCore vs TrinityCore: the display-id split (read this twice)

This is the single most common "my SQL doesn't work" between cores:

| | **AzerothCore** | **TrinityCore** |
|---|---|---|
| Where display ids live | a separate table: `creature_template_model` | columns on `creature_template`: `modelid1`–`modelid4` |
| One row holds | `CreatureID, Idx, CreatureDisplayID, DisplayScale, Probability` | up to 4 raw display ids + auto `modelid_other_*` |
| Multiple looks | add more rows (different `Idx`, weighted by `Probability`) | fill `modelid1`–`4` (engine picks randomly) |
| Per-display scale | `DisplayScale` column | baked into the display / `scale` |
| Why it changed | normalized so an NPC can have *N* skins cleanly | classic single-table layout |

So the **same creature** is linked two different ways:

```sql
-- AzerothCore
INSERT INTO creature_template_model (CreatureID, Idx, CreatureDisplayID, DisplayScale, Probability)
VALUES (900100, 0, 99001, 1, 1);

-- TrinityCore
UPDATE creature_template SET modelid1 = 99001 WHERE entry = 900100;
```

> ⚠️ On AzerothCore, the `modelid1` column may still *exist* but is **ignored** — only
> `creature_template_model` is read. Setting `modelid1` on AC and wondering why the NPC is invisible is a
> rite of passage. Use the right table for your core.

> 💡 **Random skins:** want a pack of wolves where each looks slightly different? On AC add several
> `creature_template_model` rows with the same `CreatureID`, different `Idx`, and `Probability` weights. On
> TC fill `modelid1`–`modelid4`. The engine rolls one per spawn.

### The other AC↔TC differences that bite (beyond display ids)
The display split is the famous one, but these column/table differences cause "your SQL throws an error on
my core" just as often. Match your DB's **actual** column names — `DESCRIBE creature_template;` settles any
argument.

| Concern | AzerothCore | TrinityCore (3.3.5) |
|---|---|---|
| Display link | `creature_template_model` table | `modelid1`–`modelid4` columns |
| Spawn-table id column | `creature.id1` | `creature.id` |
| Spawn roam radius | `wander_distance` | `wander_distance` (older builds: `spawndist`) |
| Stat modifiers | `HealthModifier`, `ManaModifier`, `ArmorModifier`, `DamageModifier` | same names on modern TC; legacy used `mindmg`/`maxdmg` exposed |
| Kill credit | `KillCredit1`, `KillCredit2` | same |
| Provenance column | (none) | `VerifiedBuild` on most tables |
| Loot in template | `lootid` | `lootid` |
| Addon table | `creature_template_addon` / `creature_addon` | same |
| Difficulty entries | `difficulty_entry_1..3` | `difficulty_entry_1..3` |
| Build/import format | `.sql` applied to `acore_world`; `db_assembler`/auto-update | `.sql` applied to `world`; TDB base + updates |
| GM display command | `.npc set model <displayid>` | `.npc set model <displayid>` (same) |

> ⚠️ **`creature_model_info` is a different thing.** Both cores have a `creature_model_info` table that maps a
> **DisplayID → gender, bounding radius, combat reach**. You normally don't edit it for a reskin (the wolf's
> entry already exists), but a **brand-new DisplayID** (Part B) often needs a `creature_model_info` row too,
> or the NPC has zero combat reach and can't be meleed. Don't confuse it with `creature_template_model`
> (AC's display *link*) — same prefix, opposite jobs.

---

## Spawning & persisting your creature

`.npc add` spawns *and saves* a creature to the `creature` table so it survives restarts. The full
workflow, with the GM commands you'll use constantly, is in
[04-creature-gm-commands.txt](files/04-creature-gm-commands.txt) and the SQL spawn example is
[04-creature-spawn.sql](files/04-creature-spawn.sql).

### The GM commands you'll live in
| Command | Does | Why / example |
|---|---|---|
| `.npc add <entry>` | spawn + save at your feet | the fast way to place it |
| `.npc add temp <entry>` | spawn **without** saving | quick visual test, gone on restart |
| `.npc delete` | remove the selected spawn | clean up mistakes |
| `.npc info` | dump the selected NPC's data | shows guid, entry, displayid, faction — *your #1 debug tool* |
| `.npc set model <id>` | live-swap its DisplayID | preview a display without re-spawning |
| `.npc set level <lvl>` | change level on the fly | quick balance test |
| `.npc set movetype <0/1/2>` | idle / random / waypoint | toggle roaming |
| `.npc set phase <n>` | move it to a phase | see [Phasing](#13-phasing-conditions) |
| `.npc follow` / `.npc unfollow` | make it follow you | line up a screenshot |
| `.go creature <guid>` | teleport to a spawn | find one you placed earlier |
| `.reload creature_template` | re-read template SQL (no restart) | after editing stats/flags |
| `.respawn` | force-respawn nearby | see edits immediately |
| `.wp add` / `.wp show` | build a patrol path | feeds `waypoint_data` for MovementType 2 |

### Spawning by SQL (for repeatable, version-controlled placement)
GM commands are great for prototyping, but for a *release* you want the spawn in SQL so it deploys cleanly:
```sql
INSERT INTO creature
  (id1, map, position_x, position_y, position_z, orientation, spawntimesecs, MovementType)
VALUES
  (900100, 0, -8913.2, 554.6, 93.8, 3.14, 300, 1);
```
(`id1` on AzerothCore; older/Trinity schemas use `id`.) See [04-creature-spawn.sql](files/04-creature-spawn.sql)
for a commented version with both schemas.

> 💡 **Prototype with `.npc add`, ship with SQL.** Place it in-game to find the coordinates fast, then run
> `.npc info`, copy the position, and bake it into a SQL file so your [package](#18-packaging) recreates it
> on any server.

---

## Part B — a brand-new model (the modeling deep end)

Honest truth: authoring an original WotLK `.m2` is the hardest thing in WoW modding. Here's the complete
map so you're never lost — and the SQL/DBC wiring is in [04-creature-newmodel.sql](files/04-creature-newmodel.sql).

### What a model actually is
A WotLK creature model is **several files** the client loads together:

| File | Holds | Notes |
|---|---|---|
| `.m2` | geometry header, bones, animation refs, texture refs | the master file |
| `.skin` (`00.skin`…) | render batches / LOD | one or more per model |
| `.anim` | externalized animations | larger creatures split these out |
| `.blp` | the texture(s) | referenced by `CreatureDisplayInfo.TextureVariation` |

### The toolchain
| Tool | What it does | Where to get it |
|---|---|---|
| **wow.export** | extract reference `.m2`/textures as OBJ/glTF + BLP↔PNG | github.com/Kruithne/wow.export |
| **Blender** (3.x) | model, UV-unwrap, texture, rig | blender.org |
| **WoW Blender Studio** / **WoWbject Importer** | import/export WoW models in Blender, keep rig | github (WBS) |
| **M2Mod** | convert WotLK `.m2`/`.skin` ↔ editable `.m2i` | github.com/Maruum/M2Mod (WotLK fork) |
| **WoWModelViewer (WMV)** | preview a `.m2` + its animations before you ship | wowmodelviewer.net |
| **WDBX Editor / DBCEditor** | edit `CreatureModelData` / `CreatureDisplayInfo` | github (WDBX) |
| **010 Editor + M2 templates** | byte-level `.m2` inspection/repair | sweetscape.com |

### The flow
1. **Start from a base.** Export an existing creature near your idea with wow.export. **Editing a working
   rig is vastly easier than rigging from scratch** — keep the armature.
2. **Edit in Blender.** Reshape the mesh, redo UVs, paint/assign the texture. If you want it to *animate*,
   keep the original skeleton and weight your new geometry to it.
3. **Export to WotLK `.m2`.** In M2Mod: original `.m2` as the base + your edited `.m2i` as the source →
   *Preload* → *Go* → out comes a 3.3.5-format `.m2` + `.skin`.
4. **Preview in WMV** to confirm animations play before you touch the server.
5. **Import external models** (other games/assets): bring the mesh into Blender, scale to WoW proportions,
   weight to a WoW skeleton, export via M2Mod. **Static props** (a statue, a crystal) are the easy entry;
   **animated characters** are advanced.

> ⚠️ **Version is everything.** A retail/Cata/Legion `.m2` will **not** load in 3.3.5 — the format changed.
> Always target the **WotLK** format and use the WotLK fork of M2Mod. A wrong-version model throws client
> error `#132`. Reference: [WotLK Modding Wiki – Model Editing](https://wotlkdev.github.io/wiki/types_of_mods/model_edit).

### Register the new model — **both** DBC rows
Part A needed one DBC row; a new `.m2` needs **two**:

```
20-source/dbc/CreatureModelData.dbc    new row: ModelName = Creature\CheekyGolem\CheekyGolem.m2
20-source/dbc/CreatureDisplayInfo.dbc  new row: ModelID = that CreatureModelData id, TextureVariation set
20-source/client/Creature/CheekyGolem/CheekyGolem.m2   (+ .skin, + .anim if any)
20-source/textures/Creature/CheekyGolem/CheekyGolemSkin.png
```

`CreatureModelData` fields you actually set:

| Field | What it does | Why / example |
|---|---|---|
| `ID` | the model id | what `CreatureDisplayInfo.ModelID` points at |
| `ModelName` | path to the `.m2` (backslashes) | `Creature\CheekyGolem\CheekyGolem.m2` — **must match the MPQ path**; in 3.3.5 the DBC stores it with `.mdx` historically but `.m2` works — copy a working row's convention |
| `Flags` | model flags | usually `0` |
| `SizeClass` | tap-target size category | bigger = easier to click |
| `ModelScale` | base scale of the model | tune so it isn't tiny/giant (first of the three scales that multiply) |
| `BloodLevel` | gore tier | references `UnitBloodLevels.dbc` |
| `BloodID` | which blood texture | references `UnitBlood.dbc` |
| `FootprintTextureID` | the ground decal | references `FootprintTextures.dbc` |
| `FootprintTextureLength/Width` | decal size | scale the footprint to the model |
| `FootprintParticleScale` | dust kicked up | cosmetic |
| `FoleyMaterialID` | footstep **sound** material | metal golem vs soft paws |
| `FootstepShakeSize` | camera shake on step | big-boss stomp feel |
| `DeathThudShakeSize` | shake when it dies | dramatic boss death |
| `SoundID` | default sound entry | overridden by `CreatureDisplayInfo.Sound` |
| `CollisionWidth` / `CollisionHeight` | physics capsule | **0 = walk-through / un-meleeable NPC** — set these |
| `BoundingBox[6]` (`MinX/Y/Z`,`MaxX/Y/Z`) | render/hit volume | copy from the base model you started from |
| `WorldEffectScale` | scale of ground effects | cosmetic |
| `AttachedEffectScale` | scale of attached spell effects | cosmetic |
| `MissileCollisionRadius/Push/Raise` | how projectiles hit it | usually copy the base model's values |

> ⚠️ **A new DisplayID may also need a `creature_model_info` SQL row** (DisplayID → gender, `bounding_radius`,
> `combat_reach`). Missing it = the NPC has zero reach and players can't melee it. Reuse the values from the
> model you based yours on.

Build → both DBCs to client MPQ **and** server `data/dbc/` → restart worldserver → use the new DisplayID in
`creature_template_model` (AC) / `modelid1` (TC). See [04-creature-newmodel.sql](files/04-creature-newmodel.sql).

> 💡 **Easiest first custom model:** a **static prop** (a unique statue, throne, or crystal as a creature so
> it can be clicked/scripted). No rig, no animation — just geometry, a texture, and the two DBC rows. Build
> confidence there before attempting an animated character.

---

## Things to try

- **Random-skin wolf pack** — on AC add three `creature_template_model` rows (same `CreatureID`, `Idx`
  0/1/2, equal `Probability`) each pointing at a differently-tinted `CheckyDireWolf` skin. Spawn a dozen and
  watch the variety.
- **Ghost NPC** — set `CreatureModelAlpha` to ~120 and `HoverHeight` to `2` for a translucent floating
  spirit. Great for [cutscenes](#14-cutscenes).
- **A statue boss** — make a creature with `unit_flags` not-selectable + `flags_extra` trigger, then have an
  Eluna/SmartAI script "wake it up" (swap model + faction) when a player approaches. See [SmartAI](#08-smartai).
- **Scale extremes** — spawn the same display at `ScaleModifier` 0.3 and 4.0 to feel how display scale ×
  template scale combine.
- **Vendor + quest combo NPC** — set `npcflag = 130` (vendor + quest giver), attach a vendor list
  ([Vendors & Loot](#07-vendors-loot)) and a quest ([Story](#06-story)) and confirm both menus appear.
- **Tameable custom beast** — `type = 1`, `type_flags` tameable, set a `family`; tame it on a hunter and see
  your skin on a pet.
- **Reaction test** — flip `faction` from `14` (hostile) to `35` (friendly) to a guard faction and watch how
  the NPC treats you each time.

---

## If it didn't work

| You see | Likely cause | Fix |
|---|---|---|
| NPC has no model (tiny shadow / error cube) | display id not linked | check `creature_template_model` (AC) / `modelid1` (TC); run `.npc info` |
| NPC invisible but selectable | server DBC missing the display id | copy `CreatureDisplayInfo.dbc` to `data/dbc/` and **restart** the worldserver |
| `.npc info` shows **DisplayID 0** | link row missing, or server rejected the id (not in its DBC) | add the link; confirm the DBC is in `data/dbc/`; restart |
| Set `modelid1` on AzerothCore, still invisible | AC ignores `modelid1` | use `creature_template_model` instead |
| Purple / checkered skin | the `.blp` is missing or wrong path in the MPQ | recheck the texture path + name; rebuild the patch |
| Right model, **wrong texture** (still the stock skin) | `TextureVariation[0]` blank/misspelled, or you edited the original row | fix `TextureVariation[0]` (filename only); use a *duplicated* row, not the base |
| **Every** wolf in the world got your new skin | you edited the original `CreatureDisplayInfo` row instead of duplicating | revert that row; make a NEW row with a new ID |
| Crash / `#132` near a custom `.m2` | wrong-version model (retail in 3.3.5) | re-convert with the WotLK M2Mod |
| Can't click / can't target it | `unit_flags` not-selectable, or bad `CollisionBox`/`BoundingBox` | clear the flag; fix the model box |
| New model is visible but **can't be meleed** | missing `creature_model_info` row → zero combat reach | add a `creature_model_info` row (reach/radius) for the new DisplayID |
| Friendly NPC you can't attack | `faction 35` (friendly to all) | set a hostile faction (`14`) |
| Boss aggros nothing / just stands there | `unit_flags 256` (passive) or `flags_extra 128` (trigger) copied in | clear those flags |
| Boss drops no loot / no XP | `flags_extra 64` (NO_XP) copied from a dummy template | clear bit `64`; set a real `lootid` |
| Vendor/quest icon missing | `npcflag` bit not set, or `gossip_menu_id` empty | add the bit (`128` vendor, `2` quest) and the menu/list rows |
| Weapons don't show on a humanoid | no `creature_equip_template` set, or `equipment_id` unset | add the set; `UPDATE creature SET equipment_id = 1 ...` |
| `auras` glow doesn't appear | comma-separated, or the spell id doesn't exist on your server | use **space**-separated valid `Spell.dbc` ids; `.reload creature_template_addon` |
| Edits to stats don't show | template not reloaded | `.reload creature_template` then `.respawn` |
| SQL throws "Unknown column 'id1'/'modelid1'" | wrong core's schema | `DESCRIBE` the table; use `id`/`id1` and the right display link |
| Everything right, still invisible | client MPQ and server DBC disagree | ensure the **same** DBC is in MPQ *and* `data/dbc/`; restart |

> ⚠️ **DBCs do not hot-reload.** `.reload creature_template` reloads *SQL*, never DBC files. Any
> `CreatureDisplayInfo`/`CreatureModelData` change needs a **full worldserver restart**.

---

## Common mistakes & gotchas

The traps that aren't "a bug" — just things that work differently than you'd guess. Printable copy:
[04-creature-gotchas.txt](files/04-creature-gotchas.txt).

- **`.reload` is SQL-only.** `.reload creature_template` re-reads the *database*. DBC files
  (`CreatureDisplayInfo`, `CreatureModelData`) load **only at boot** — a display/model change is always a
  **full worldserver restart**.
- **The DBC must exist in two places.** Client patch MPQ (to *draw*) **and** server `data/dbc/` (to
  *validate*). One side only = invisible NPC or rejected displayid. They must be the *same* file.
- **Right table for your core.** AzerothCore reads `creature_template_model`; the `modelid1` column exists on
  AC but is **ignored**. TrinityCore reads `modelid1`–`4`. Wrong table = invisible NPC.
- **`npcflag` and the `*_flags` columns are bitmasks — you ADD bits.** Vendor + quest = `128 + 2 = 130`, not
  two separate values.
- **Scale stacks three deep.** `CreatureModelData.ModelScale` × `CreatureDisplayInfo.CreatureModelScale` ×
  `creature_template.ScaleModifier`. Setting it in two places makes it huge.
- **`TextureVariation` is filename only.** No `.blp`, no folder — `CheekyDireWolf`, not a path.
- **`auras` (in `creature_addon`) is space-separated.** `'12544 873'` is two auras; commas apply nothing.
- **Duplicate the DBC row, never edit the original** — editing the wolf's base row reskins *every* wolf in
  the world.
- **`faction 35` is friendly to all → unattackable.** Use `14` (hostile to all) for a boss. Faction ids come
  from `FactionTemplate.dbc`, not `Faction.dbc`.
- **`flags_extra 64` (NO_XP) also kills loot.** Copying a training-dummy/trigger template carries this over.
- **AC spawn column is `id1`; TC/older is `id`.** Wrong one → "unknown column" or a silent no-op.
- **A brand-new DisplayID often needs a `creature_model_info` row** (combat reach/bounding radius) or the NPC
  can't be meleed.
- **Custom IDs go high and private** (entries `900000+`, DBC `90000+`) so a core update never collides.
- **`.npc add` saves; `.npc add temp` doesn't.** A "stuck" test NPC was saved — select it and `.npc delete`.

---

## FAQ

**Q: Do players need a client-side patch to see my custom creature?**
Yes, for any *new look*. The recolored `.blp` and the edited `CreatureDisplayInfo.dbc` must be in a
`patch-X.MPQ` every player has. Server-only edits never reach the client renderer — distribute the MPQ with
your launcher ([Build Pipeline & Packaging](#18-packaging)). If you reuse a *stock* displayid, no patch is
needed (pure SQL).

**Q: Can I change a creature's model with SQL only, no DBC editing?**
Only if you point it at an **existing** displayid (any stock model). A new skin or new geometry always needs
a new `CreatureDisplayInfo` row → DBC edit → client patch. There is no SQL shortcut around a custom look.

**Q: My NPC has the right model but the original texture. What's wrong?**
Three usual causes: `TextureVariation[0]` is blank or misspelled; the `.blp` isn't in the MPQ at the path
the model expects; or you edited the base `CreatureDisplayInfo` row instead of your duplicate (which also
reskins every other creature using it).

**Q: How do I give a pack of mobs visual variety?**
AzerothCore: multiple `creature_template_model` rows, same `CreatureID`, different `Idx`, weighted by
`Probability`. TrinityCore: fill `modelid1`–`modelid4`. The engine rolls one display per spawn.

**Q: `.npc info` says DisplayID 0 — why?**
The display link is missing or the server rejected the id because it's not in its `data/dbc/` copy. Add the
link row (`creature_template_model`/`modelid1`), confirm the DBC is on the server, and **restart**.

**Q: Can I override the model on one placed spawn without changing the whole species?**
Yes — set `creature.modelid` on that spawn's GUID; it overrides the template's display for that single NPC.
Leave it `0` to inherit the template.

**Q: How do I put a weapon, mount, or permanent buff-glow on an NPC?**
Weapons: `creature_equip_template` + `creature.equipment_id` (item referenced by `item_template.entry`).
Mount and looping emote/auras: `creature_template_addon` (`mount` = a DisplayID, `auras` = space-separated
`Spell.dbc` ids). See [04-creature-addon-equip.sql](files/04-creature-addon-equip.sql).

**Q: My from-scratch `.m2` crashes the client with #132. How do I fix it?**
It's the wrong format version — retail/Cata/Legion `.m2` files don't load in 3.3.5. Re-export through the
**WotLK fork** of M2Mod and confirm in WoWModelViewer before deploying.

---

## Tools

| Tool | What it does | Where to get it |
|---|---|---|
| **wow.export** | extract models/textures/DBCs; BLP↔PNG | github.com/Kruithne/wow.export |
| **WDBX Editor** | edit `.dbc` (CreatureDisplayInfo, CreatureModelData, FactionTemplate) | github.com/WowDevTools/WDBX-Editor |
| **HeidiSQL / MySQL Workbench** | run/inspect the `creature_*` SQL tables | heidisql.com |
| **Keira3** | AC/TC database editor with a creature_template GUI (no raw SQL) | github.com/azerothcore/Keira3 |
| **Blender** + **WoW Blender Studio** | author/edit 3D models | blender.org |
| **M2Mod (WotLK)** | convert `.m2` ↔ editable `.m2i` | github.com/Maruum/M2Mod |
| **WoWModelViewer** | preview models + animations | wowmodelviewer.net |
| **MPQ Editor (Ladik's)** | inspect/build the client patch MPQ | github.com/Ladislav-Zezula |
| **The cores' GM commands** | spawn/inspect/tune live (`.npc *`) | built into AC/TC |

---

## Your custom-creature checklist
- [ ] You can explain the chain: `creature_template` → DisplayID → `CreatureDisplayInfo` → `CreatureModelData` → `.m2`
- [ ] Custom texture saved under a **new name** and converted to `.blp`
- [ ] New `CreatureDisplayInfo` row created with a **high private ID**; DisplayID written down
- [ ] DBC placed in **both** the client MPQ **and** server `data/dbc/`; worldserver **restarted**
- [ ] `creature_template` row inserted with sensible `faction`, `npcflag`, `rank`, `unit_class`, modifiers
- [ ] Display linked the **right way for your core** (`creature_template_model` on AC, `modelid1` on TC)
- [ ] Spawned with `.npc add`, verified with `.npc info`, then baked into a SQL spawn for release
- [ ] (Optional) `creature_template_addon` for auras/mount/emote and/or `creature_equip_template` for weapons
- [ ] (Part B) New `.m2` is **WotLK format**; **both** DBC rows added; `creature_model_info` reach set; previewed in WMV; no `#132`
- [ ] Worked the **complete example** end-to-end at least once
- [ ] Common-mistakes list + troubleshooting table reviewed if anything looked wrong

---

## ✅ You learned
- The **full display chain** and why DBCs must live in both the client MPQ and the server `data/dbc/`.
- A **reskinned custom creature end-to-end today** — one DBC row, no Blender.
- **Every meaningful `creature_template` column** — identity, faction/flags/rank, looks, combat, movement,
  AI, loot, families — with what each does.
- **`creature_template_addon` and `creature_equip_template`** — persistent auras, mounts, emotes, and visible
  weapons that most tutorials skip.
- The **AzerothCore vs TrinityCore** differences — the display-id split (`creature_template_model` vs
  `modelid1`) *and* the column-name traps (`id1` vs `id`, `VerifiedBuild`, `creature_model_info`).
- The full **GM command toolkit** for spawning, inspecting, and tuning NPCs live, plus SQL spawns for release.
- The real **from-scratch model pipeline** (wow.export → Blender → M2Mod → WMV), the two DBC rows a new
  model needs, and where the genuinely hard parts are.

Next: **[Eluna Scripting](#05-lua)** — make your creatures *do* things: talk, cast, summon, and react.
