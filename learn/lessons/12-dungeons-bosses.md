<!-- pass2-complete -->
# Dungeons, Instances & Boss Encounters

A *dungeon* is the payoff of everything you've built so far: a private, instanced map where a small group
fights themed trash, learns a few mechanics, and topples a boss for loot. This lesson is the **complete
build** — a multi-phase boss scripted entirely in [SmartAI](#08-smartai) (phases, adds, enrage, health-pct
transitions), the **instance plumbing** that gives every party its own copy of the map
(`instance_template`, `access_requirement`, the entrance, spawns by map id), the **encounter frame**
(`instance_encounters` + `DungeonEncounter.dbc`) and **heroic difficulty**, plus when you finally need an
[InstanceScript in C++](#20-cpp). Most of it is pure database — no recompile.

> **The one-line model:** an **instance** is a map flagged *instanceable* so each group gets a private copy;
> a **boss** is just a [creature](#04-creature) with a richer SmartAI script and a loot table. Build the boss
> in the open world first (easiest to test), then drop it onto a dungeon map and wire the entrance.

![Anatomy of a custom dungeon: an entrance areatrigger or portal gated by access_requirement leads into a private instance map copy populated with creature and gameobject spawns, where a multi-phase SmartAI boss with summoned adds and an enrage drops loot and reports to the encounter frame, with an optional C++ InstanceScript for save state and door gating](assets/12-dungeons-bosses.svg)

⬇ Downloadable example (full, commented, ready to apply):
[complete custom 5-man dungeon — instance + access gate + entrance + 3-phase boss + heroic + encounter frame](files/12-dungeons-bosses-custom-dungeon.sql)

> 💡 **Tip:** the *fastest* way to ship a "custom dungeon" is to **re-populate an existing low-pop retail
> dungeon map** with your own creatures and bosses. The map, its `maps/vmaps/mmaps` collision data, and its
> entrance trigger already exist in every client, so you skip all map-editing and DBC work. The example file
> reuses Deadmines (map 36) this way. New geometry needs [World Editing](#15-world-editing).

---

## What "instance" actually means

In 3.3.5, every map has a **type**. The world (Eastern Kingdoms, Kalimdor, Outland, Northrend) is a
*continent* map — one shared copy everyone walks around in. A **dungeon/raid map is *instanceable***: when a
party steps through the entrance, the core spins up a **fresh private copy** of that map just for them. Two
groups in "the same dungeon" never see each other — they're in separate instances.

| Term | What it means | Where it lives |
|---|---|---|
| **Map** | a piece of world geometry with a numeric id | `Map.dbc` (client + server `dbc/`) |
| **Instanceable map** | a map flagged so each party gets a private copy | `Map.dbc` `InstanceType`, registered in `instance_template` |
| **Instance** | one live private copy of an instanceable map | created at runtime per party |
| **Lockout / save / bind** | the record that ties a party to *their* instance copy | `character_instance` / `instance` (characters DB) |
| **Difficulty** | normal vs heroic (5-man) or 10/25 (raid) | `MapDifficulty.dbc`, `spawnMask`, `access_requirement.difficulty` |
| **Reset** | clearing a lockout so the dungeon repopulates | daily timer or `.instance unbind` |

> 💡 **Where data lives, in one breath:** map geometry + difficulty are in **DBC** files; the *behaviour*
> (which map is instanceable, who can enter, what's spawned, what the boss does) is in the **world database**;
> each party's *progress* (which bosses they've killed) is in the **characters database**. You'll edit mostly
> the world DB.

> 📸 *Screenshot slot: two characters on different accounts standing at the same dungeon portal but seeing different boss states inside -> save as assets/shots/12-dungeons-bosses-private-copies.png*

---

## Part 1 — A multi-phase boss in SmartAI

A boss is a creature with [`AIName='SmartAI'`](#08-smartai) and a script that uses **phases** to change its
behaviour as the fight progresses. Two columns do all the work:

- **`event_phase_mask`** on each row = *which phase(s) the row is active in*. It's a **bitmask**: `1` = phase 1,
  `2` = phase 2, `4` = phase 3, `8` = phase 4… `0` = **always active (every phase)**. Add them to be active in
  several phases (`3` = phases 1+2). Up to 9 phases (mask up to 512).
- **ACTION 22 (`SET_EVENT_PHASE`)** = *switch the current phase*. `action_param1` is the phase number.

### The five ingredients of every phased fight

| Ingredient | SmartAI piece | Why |
|---|---|---|
| **Start in a known phase** | EVENT 25 (RESET) → ACTION 22 SET_PHASE 1 | so a wipe restarts the fight in phase 1 — the #1 phased-boss bug is forgetting this |
| **Phase-gated abilities** | rows with `event_phase_mask` = 1 / 2 / 4 | each phase has its own spell rotation |
| **Phase transitions** | EVENT 2 (HEALTH_PCT) → ACTION 22 | flip phase when the boss crosses a health % |
| **Adds** | ACTION 12 (SUMMON_CREATURE) | reinforcements that pressure the group |
| **Enrage** | ACTION 11 (CAST) a haste/damage aura, or faster timers | a soft/hard timer so the fight can't go forever |

### The columns you'll touch

| Column | What it does | Example |
|---|---|---|
| `event_phase_mask` | which phase(s) the row fires in (bitmask; 0 = all) | `2` = phase 2 only |
| `event_type` | when it fires (4 AGGRO, 2 HEALTH_PCT, 6 DEATH, 0 UPDATE_IC, 25 RESET) | `2` = health crosses a band |
| `event_flags` | extra rules; **`1` = not-repeatable** (fire once) | put `1` on phase-flip rows |
| `event_param1/2` | for HEALTH_PCT these are **min%/max%** | `0,66` = "at/below 66%" |
| `action_type` | what to do (22 SET_PHASE, 11 CAST, 12 SUMMON, 1 TALK) | `22` = change phase |
| `action_param1` | phase number / spell id / summon entry | `2` for SET_PHASE 2 |
| `target_type` | who (1 SELF, 2 VICTIM, 21 CLOSEST_PLAYER) | `2` = the tank/victim |
| `link` + EVENT 61 | run several actions off one event | flip phase *and* yell |

> ⚠️ **HEALTH_PCT fires every time the bar dips back into the band.** A phase flip would re-trigger on every
> heal/damage tick. Always set **`event_flags = 1`** (not-repeatable) on transition rows so they fire exactly
> once. This is the single most common phased-boss mistake.

### The exact enum values you'll use (boss-fight subset)

The lesson references events/actions/targets by number above. Here are the ones that matter for boss AI, with
the value, so you don't have to dig through `SmartScriptTypeMaster` or the wiki mid-build. (These are identical
on AzerothCore and TrinityCore for 3.3.5.)

| `event_type` | # | Fires when | Boss use / example |
|---|---|---|---|
| `UPDATE_IC` | 0 | timer, **in combat** | most ability rotations (`param1/2` = min/max ms) |
| `UPDATE_OOC` | 1 | timer, **out of combat** | idle emotes, patrol talk |
| `HEALTH_PCT` | 2 | HP enters a band | phase flips (`param1/2` = min%/max%) — **needs `event_flags=1`** |
| `MANA_PCT` | 3 | mana enters a band | caster boss going melee at 0 mana |
| `AGGRO` | 4 | boss enters combat | yell + set phase 1 |
| `KILL` | 5 | boss kills a player | "another soul!" taunt |
| `DEATH` | 6 | boss dies | death yell, open loot door |
| `DAMAGED` | 7 | boss takes a hit | shield at HP threshold |
| `RANGE` | 9 | a unit is within/over a distance | melee gap-closer / charge |
| `TARGET_HEALTH_PCT` | 11 | **victim's** HP in a band | execute below 20% |
| `SUMMONED_UNIT` | 19 | a creature it summoned spawns | recount adds |
| `RESET` | 25 | boss leaves combat / wipe | **SET_PHASE 1** (mandatory) |
| `SUMMONED_UNIT_DIES` | 32 | one of its summons dies | "you'll pay for that add!" |
| `DATA_SET` | 38 | another script `SET_DATA`'d it | adds enrage together |
| `JUST_SUMMONED` | 54 | **this** creature just spawned | adds attack on spawn |

| `action_type` | # | Does | Key params |
|---|---|---|---|
| `TALK` | 1 | say a `creature_text` line | `param1` = groupid in `creature_text` |
| `SET_FACTION` | 3 | change faction | `param1` = faction id |
| `CAST` | 11 | cast a spell | `param1` = spell id; `param2` = cast flags |
| `SUMMON_CREATURE` | 12 | spawn a creature | `param1` = entry, `param2` = summon type, `param3` = despawn ms |
| `SET_EMOTE_STATE` | 18 | persistent emote/stance | `param1` = emote id |
| `SET_EVENT_PHASE` | 22 | **switch phase** | `param1` = phase number (1–9) |
| `INC_EVENT_PHASE` | 23 | phase += N | `param1` = delta (alternative to SET) |
| `SET_DATA` | 38 | push a data value to a target | `param1` = field, `param2` = value (signals adds) |
| `ATTACK_START` | 49 | start attacking the target | pair with target `CLOSEST_PLAYER` |
| `SUMMON_GO` | 50 | spawn a gameobject | `param1` = GO entry, `param2` = despawn ms |
| `EVADE` | 24 | force the boss to reset | hard "leash" / anti-cheese |

| `target_type` | # | Targets | Boss use |
|---|---|---|---|
| `SELF` | 1 | the boss itself | self-buffs, enrage, emotes |
| `VICTIM` | 2 | current melee target (tank) | Claw, cleave |
| `HOSTILE_SECOND_AGGRO` | 4 | #2 on the threat list | "ignores the tank" mechanic |
| `HOSTILE_RANDOM` | 5 | a random hostile | fixate / random target spell |
| `HOSTILE_RANDOM_NOT_TOP` | 6 | random, **not** the tank | classic "random raid member" |
| `ACTION_INVOKER` | 7 | whoever triggered the event | the killer, the summoner |
| `CLOSEST_PLAYER` | 21 | nearest player | adds' attack-on-spawn |
| `CLOSEST_ENEMY` | 22 | nearest enemy unit | gap closers |

> 💡 **`event_chance` (the column after `event_phase_mask`) is a percent, not a flag.** `100` = always; use
> `30` for a 30%-of-the-time interrupt or special. It's rolled **each time the event's timer/condition fires**,
> so a `chance=30` UPDATE_IC row on a 5s timer is "30% every 5s," not "once."

### Worked example — a full three-phase boss

This is the headline. Boss entry `900400` flips at 66% and 33%, summons adds in phases 1–2, and hard-enrages
in phase 3. (Spell ids are placeholders — swap for real ones from [Spells](#09-spells).) The full
copy-paste-ready version with `creature_text`, the add script, and instance wiring is in
[12-dungeons-bosses-custom-dungeon.sql](files/12-dungeons-bosses-custom-dungeon.sql).

```sql
UPDATE creature_template SET AIName='SmartAI', RegenHealth=0 WHERE entry = 900400;

DELETE FROM smart_scripts WHERE entryorguid = 900400 AND source_type = 0;
INSERT INTO smart_scripts
  (entryorguid, source_type, id, link, event_type, event_phase_mask, event_chance,
   event_flags, event_param1, event_param2, action_type, action_param1, action_param2,
   action_param3, target_type, comment) VALUES

-- RESET: always start in phase 1 (so a wipe restarts clean)
(900400,0,0, 0, 25, 0, 100, 0, 0,  0,  22, 1, 0, 0,  1, 'reset - SET PHASE 1'),

-- AGGRO: yell, then (linked) ensure phase 1
(900400,0,1, 2, 4,  0, 100, 0, 0,  0,   1, 0, 0, 0,  1, 'aggro - yell'),
(900400,0,2, 0, 61, 0, 100, 0, 0,  0,  22, 1, 0, 0,  1, 'aggro - SET PHASE 1 (linked)'),

-- PHASE 1 (mask 1): Claw every 6-9s; summon 1 add every 15s
(900400,0,3, 0, 0,  1, 100, 0, 6000, 9000, 11, 16827, 0, 0,  2, 'P1 - Claw on victim'),
(900400,0,4, 0, 0,  1, 100, 0, 15000,15000, 12, 900401, 1, 30000, 1, 'P1 - summon add (30s)'),

-- 66% HP (ONCE -> event_flags=1): go to phase 2 + emote
(900400,0,5, 6, 2,  0, 100, 1, 0, 66, 22, 2, 0, 0,  1, '66% - SET PHASE 2'),
(900400,0,6, 0, 61, 0, 100, 0, 0,  0,  1, 1, 0, 0,  1, '66% - emote (linked)'),

-- PHASE 2 (mask 2): faster Claw, AoE every 8s, more adds
(900400,0,7, 0, 0,  2, 100, 0, 3000, 5000, 11, 16827, 0, 0,  2, 'P2 - faster Claw'),
(900400,0,8, 0, 0,  2, 100, 0, 8000, 8000, 11, 30002, 0, 0,  1, 'P2 - AoE Flame Nova'),
(900400,0,9, 0, 0,  2, 100, 0, 20000,20000,12, 900401, 1, 30000, 1, 'P2 - summon add'),

-- 33% HP (ONCE): go to phase 3, enrage cast + emote
(900400,0,10, 11, 2, 0, 100, 1, 0, 33, 22, 3, 0, 0,  1, '33% - SET PHASE 3'),
(900400,0,11, 12, 61,0, 100, 0, 0,  0,  1, 2, 0, 0,  1, '33% - ENRAGE emote (linked)'),
(900400,0,12, 0, 61, 0, 100, 0, 0,  0, 11, 8599, 0, 0,  1, '33% - cast Enrage (linked)'),

-- PHASE 3 (mask 4): relentless Claw - a burn/healer check, no adds
(900400,0,13, 0, 0,  4, 100, 0, 2000, 3000, 11, 16827, 0, 0,  2, 'P3 - enraged Claw'),

-- DEATH (any phase): yell
(900400,0,14, 0, 6,  0, 100, 0, 0,  0,  1, 3, 0, 0,  1, 'death - yell');
```

**Reading it:** rows 3–4 only run while phase mask is 1; rows 7–9 only while 2; row 13 only while 4. Rows 5
and 10 are the transitions — note `event_flags = 1` so they fire once — and they `link` to emote/cast rows
(EVENT 61) so one trigger does several things. The `RESET` row guarantees a wipe restarts in phase 1.

> 💡 **Enrage two ways.** *Soft enrage* = the phase-3 rotation is simply much faster (timers `2000,3000`).
> *Hard enrage* = a real berserk: add a row `event_type=11` (TIMER on a long timer) that casts a massive
> self-buff, or use EVENT 60 (UPDATE) with a long delay to cast "Berserk" and wipe the raid. The example uses
> spell `8599` (Enrage) plus faster timers.

> ⚠️ **`RegenHealth=0` is essential on bosses.** Without it the boss heals back to full the instant it leaves
> combat (a wipe or a leash), and during long fights some cores regen between hits. Set it in
> `creature_template` so the only way its health goes is *down*.

### Adds that act on spawn

The summoned add (`900401`) reacts to **its own** spawn with EVENT 54 (JUST_SUMMONED) and charges the nearest
player — no separate trigger needed:

```sql
UPDATE creature_template SET AIName='SmartAI' WHERE entry = 900401;
INSERT INTO smart_scripts (entryorguid,source_type,id,event_type,event_phase_mask,event_chance,
  action_type,action_param1,target_type,comment) VALUES
(900401,0,0, 54,0,100, 11, 8599, 1,  'add - on spawn - self enrage'),          -- 54=JUST_SUMMONED
(900401,0,1, 54,0,100, 49, 0,    21, 'add - on spawn - attack nearest player'); -- 49=ATTACK_START 21=CLOSEST_PLAYER
```

For adds that must act *together* (e.g. all enrage when the boss reaches a phase), use **ACTION 38
(SET_DATA)** on the boss paired with **EVENT 38 (DATA_SET)** on the adds — see [SmartAI](#08-smartai).

> ✅ **Verify the boss before instancing it.** Spawn it in the open world (`.npc add 900400`), pull it, and
> watch the chat/log: it should yell on aggro, switch abilities at 66% and 33%, summon adds, and yell on
> death. `.reload smart_scripts` + `.reload creature_text` apply changes live. If a change "didn't take," the
> creature is mid-fight — let it evade or `.npc del` / `.npc add` it again.

> 📸 *Screenshot slot: the boss mid-fight at ~30% with the phase-3 ENRAGE boss-emote on screen -> save as assets/shots/12-dungeons-bosses-enrage.png*

Add a loot table ([Vendors & Loot](#07-vendors-loot)) so the kill pays off, and `creature_text` lines
([SmartAI](#08-smartai)) for the yells the TALK actions reference.

---

## Part 2 — Instances: giving the boss a private map

Now move the boss onto an instanceable map. Three world-DB tables do it.

### `instance_template` — register the map as a dungeon

This is what makes the core treat a map as instanceable and tells it how to behave.

| Column | What it does | Example / why |
|---|---|---|
| `map` | the **map id** this row configures | `36` (Deadmines), or your custom map id |
| `parent` | map players are ejected to on reset/leave | `0` to let the core decide; or a continent map id |
| `script` | name of a registered **C++ InstanceScript** class | `''` for a pure-DB dungeon; a class name to enable save-state/door logic ([C++](#20-cpp)) |
| `allowMount` | can players mount inside? | `0` for classic dungeons, `1` to allow |

```sql
DELETE FROM instance_template WHERE map = 36;
INSERT INTO instance_template (map, parent, script, allowMount) VALUES (36, 0, '', 0);
```

> 💡 **`script=''` means "no C++."** A small dungeon runs perfectly on SmartAI alone with `script` empty.
> You only fill it in when you've compiled an InstanceScript (see [Part 5](#part-5--when-you-need-c-instancescript)).

> ⚠️ **AzerothCore vs TrinityCore:** the columns above are AzerothCore. TrinityCore's `instance_template` has
> the same `map`/`parent`/`script`/`allowMount` concept but historically split some fields (e.g. older TC used
> an `access_id` linking to a separate `dungeon_access_*` set). Check your core's `instance_template` schema in
> the DB editor; the *idea* is identical.

#### AC vs TC — the column/table differences that actually bite (this topic)

| Concept | AzerothCore | TrinityCore (3.3.5) |
|---|---|---|
| Spawn creature-entry column | `creature.id1` (also `id2`/`id3` for random pools) | `creature.id` (single entry; no `id1`) |
| Spawn gameobject-entry column | `gameobject.id` | `gameobject.id` (same) |
| Entry gate table | `access_requirement` (keyed by `mapId,difficulty`) | older TC: `access_requirement`; some forks route via `dungeon_access_template` + `dungeon_access_requirements` linked by `instance_template.access_id` |
| Heroic stat split | scaling via difficulty + `difficulty_entry_N` | same `difficulty_entry_1/2/3` mechanism |
| Live reload of spawns | `.reload creature_template`, re-spawn the unit | same |
| Boss-state save | C++ `InstanceScript` + `instance_encounters` | identical API (`SetBossState`/`GetBossState`) |

> ⚠️ **The single most common AC↔TC copy-paste failure for dungeons is `creature.id1` vs `creature.id`.** A
> TrinityCore spawn INSERT pasted onto AzerothCore (or vice-versa) errors with *"Unknown column 'id' / 'id1'"*.
> Rename the column for your core. The `creature_template`, `smart_scripts`, `instance_encounters`,
> `access_requirement`, and `areatrigger_teleport` schemas are otherwise close enough to share.

### `access_requirement` — the gate at the door

Checked when a player tries to zone in. Keyed by **(mapId, difficulty)** so normal and heroic can have
different gates. This is where you implement **heroic keys**, level brackets, and required quests.

| Column | What it does | Example |
|---|---|---|
| `mapId` | the dungeon map | `36` |
| `difficulty` | `0` = 5-man normal, `1` = 5-man heroic (10/25 for raids) | `1` for the heroic gate |
| `level_min` / `level_max` | allowed level bracket (`0` max = no cap) | `80,0` for a heroic |
| `item` / `item2` | must **hold** *either* item (the classic "heroic key"; OR-logic) | `40000` |
| `quest_done_A` / `quest_done_H` | Alliance/Horde quest that must be completed | an attunement quest id |
| `completed_achievement` | require an [achievement](#23-achievements-titles-factions) id | `0` = none |
| `item_level` | **average item level** floor (gearscore gate) | `0` = none; `200` for a 200-iLvl wall |
| `quest_failed_text` | red message shown when **quest** gate fails | "You need the Ashen Sigil." |
| `comment` | label only (not used by core) | 'heroic entry' |

> 💡 **Each gate has its own refusal message — they are not interchangeable.** `quest_failed_text` is shown
> only when the **quest** check fails. A failing **level** check shows the hardcoded *"You must be level X to
> enter"*; a failing **item** check shows the hardcoded *"You must have an item to enter"* style message; an
> **achievement** failure shows its own. If you set an `item` gate but want custom wording, you must use a
> different mechanism (e.g. a SmartAI/Eluna teleport that checks the item and prints your own line) — there is
> no `item_failed_text` column in 3.3.5.

```sql
DELETE FROM access_requirement WHERE mapId = 36 AND difficulty IN (0,1);
INSERT INTO access_requirement
  (mapId, difficulty, level_min, level_max, item, quest_done_A, quest_failed_text, comment) VALUES
  (36, 0, 15, 60, 0,     0,     '',                                  'normal entry'),
  (36, 1, 80,  0, 40000, 40010, 'You need the Ashen Sigil.',         'heroic entry');
```

> 💡 **"Heroic key" = an item gate, not a literal key item type.** Set `item` to the entry of any item the
> player must carry; if they don't have it, they're bounced with `quest_failed_text`. Make the key with
> [Items](#03-item) and hand it out via a quest reward or vendor.

### Spawning creatures and gameobjects by map id

Spawns are *not* special inside a dungeon — they're ordinary `creature` / `gameobject` rows whose **`map`
column points at the dungeon map**. The only dungeon-specific column is **`spawnMask`**.

| `creature` column | What it does | Dungeon note |
|---|---|---|
| `id1` (AC) / `id` (TC) | the creature template entry | your boss / trash |
| `map` | **the dungeon map id** | this is what puts it "inside" |
| `spawnMask` | **difficulty bitmask**: 1 normal + 2 heroic = `3` | `3` = both; `1` normal-only; `2` heroic-only |
| `phaseMask` | [phasing](#13-phasing-conditions) layer (usually `1`) | leave `1` unless phasing the dungeon |
| `position_x/y/z`, `orientation` | where it stands | read with `.gps` standing on the spot |
| `spawntimesecs` | respawn delay | a **week** for bosses (stays dead per lockout), short for trash |
| `MovementType` | 0 idle, 1 wander, 2 waypoint | trash often `1`, bosses `0` |

```sql
DELETE FROM creature WHERE id1 IN (900400, 900402) AND map = 36;
INSERT INTO creature (id1, map, spawnMask, phaseMask, position_x, position_y, position_z, orientation,
   spawntimesecs, MovementType) VALUES
  (900400, 36, 3, 1, -120.0, -800.0, 20.0, 3.10, 604800, 0),   -- the boss (both difficulties)
  (900402, 36, 3, 1,  -40.0, -500.0, 50.0, 0.00, 300, 1);      -- a trash pack
```

GameObjects (doors, chests, levers) work the same way via the `gameobject` table with `map = 36`
([GameObjects](#11-gameobjects)).

> ⚠️ **Get the coordinates from inside the instance.** `.tele` or walk into the dungeon, stand exactly where
> you want the spawn, type **`.gps`**, and copy the map id + x/y/z + orientation from the output. Coordinates
> from the *outside* world won't be inside the instance geometry. The `map` in `.gps` confirms you're on the
> dungeon map.

### The entrance — areatrigger or portal

Players get inside one of two ways:

**A) `areatrigger_teleport`** — an invisible trigger zone (the retail method). Walking into it teleports you to
the instance map. Reusing a retail dungeon's existing trigger means you don't have to author new
`AreaTrigger.dbc` data.

| Column | What it does |
|---|---|
| `ID` | the areatrigger id (from `AreaTrigger.dbc`; reuse the dungeon's own) |
| `Name` | label / comment |
| `target_map` | **the instance map id** you teleport to |
| `target_position_x/y/z`, `target_orientation` | where you land inside |

```sql
DELETE FROM areatrigger_teleport WHERE ID = 4524;   -- Deadmines' real entrance trigger
INSERT INTO areatrigger_teleport
  (ID, Name, target_map, target_position_x, target_position_y, target_position_z, target_orientation)
  VALUES (4524, 'Ashen Crypt - entrance', 36, -16.4, -384.1, 61.8, 1.07);
```

**B) A portal GameObject** — place a GO of type **PORTAL (type 22)** or a clickable object and drive a
[SmartAI](#08-smartai)/Eluna teleport on use. More flexible for *custom* entrances anywhere in the world, but a
new areatrigger needs a `AreaTrigger.dbc` entry, whereas reusing an existing trigger does not.

> 💡 **Easiest test path:** skip the entrance entirely while building — just `.tele <mapname>` or
> `.go xyz <x> <y> <z> <map>` straight onto the dungeon map to fight the boss. Wire the entrance last.

> 📸 *Screenshot slot: standing in the dungeon entrance with the .gps output showing the dungeon map id -> save as assets/shots/12-dungeons-bosses-gps.png*

---

## Part 3 — The encounter frame & lockout

When you kill a real dungeon boss, the **boss-frame UI** updates and the kill is **saved** so you can't
re-farm it until reset. That binding comes from two pieces working together.

### `DungeonEncounter.dbc` + `instance_encounters`

- **`DungeonEncounter.dbc`** (client + server `dbc/`) defines each *named encounter* — its name and which
  map/difficulty it belongs to. This is the client-side half that draws the boss frame.
- **`instance_encounters`** (world DB) links a **boss death** to a `DungeonEncounter.dbc` id, so the core
  records the encounter as complete and binds it to the party's lockout.

| `instance_encounters` column | What it does | Example |
|---|---|---|
| `entry` | the **DungeonEncounter.dbc id** this row reports | `2000` |
| `creditType` | how the encounter is credited: `0` = **kill a creature**, `1` = **cast a spell**, `2` = **a creature dies** (alt event used by some scripted encounters) | `0` |
| `creditEntry` | for type 0/2 the creature entry; for type 1 the **spell id** | `900400` (the boss) |
| `lastEncounterDungeon` | the **LFGDungeons.dbc id** this is the final boss of (drives Dungeon Finder "completed" credit); `0` = not a final boss | `0` or the LFG dungeon id |
| `comment` | label only | 'Ashen Crypt - final boss' |

> 💡 **Multiple rows can share one `entry`.** If an encounter is "kill the boss **or** all three of its
> guardians," insert several `instance_encounters` rows with the same `entry` and different `creditEntry`s —
> any one completes the encounter frame. Conversely, one boss can credit several encounter `entry`s (rare).

#### `DungeonEncounter.dbc` — the client-side fields (when you DO add a new one)

If you can't reuse an existing id, you edit `DungeonEncounter.dbc` (client patch MPQ **and** server `dbc/`).
The fields that matter:

| `DungeonEncounter.dbc` field | What it does | Example |
|---|---|---|
| `ID` | the encounter id you reference in `instance_encounters.entry` | `2000` |
| `MapID` | the map this encounter belongs to | `36` |
| `Difficulty` | `0` normal / `1` heroic (so each difficulty can name the encounter) | `0` |
| `OrderIndex` | display order in the boss-frame list (top→bottom) | `0` for the first boss |
| `Bit` | unique bit slot used for the completion bitmask | distinct per encounter on the map |
| `Name_Lang` (localized) | the name drawn on the boss frame | "The Ashen Warden" |
| `SpellIconID` | optional icon | `0` |

> ⚠️ **`OrderIndex` and `Bit` must be unique *per map+difficulty*.** Re-using a bit collides two encounters
> into one frame slot. When reusing a retail dungeon's encounter id you inherit its name/order — fine for a
> re-skin, but the frame will show the *original* boss name unless you also re-localize that DBC row.

```sql
DELETE FROM instance_encounters WHERE creditEntry = 900400;
INSERT INTO instance_encounters (entry, creditType, creditEntry, lastEncounterDungeon, comment)
  VALUES (2000, 0, 900400, 0, 'Ashen Crypt - final boss');
```

> ⚠️ **A *new* encounter id must exist in `DungeonEncounter.dbc` on both the client and the server `dbc/`** or
> the frame won't draw. Editing that DBC means re-packing it into a patch MPQ for players ([Engine
> Setup](#01-engine), [Packaging](#18-packaging)) and dropping it in the server `dbc/`. **To avoid DBC work,
> reuse an existing dungeon's encounter id** when re-populating a retail map — the example does this. New
> custom encounters generally pair with a C++ InstanceScript (next).

### `SetBossState` — the concept

In a C++ InstanceScript, each boss has a slot with a state: `NOT_STARTED`, `IN_PROGRESS`, `FAIL`, or `DONE`.
The script calls **`SetBossState(BOSS_ID, DONE)`** when the boss dies, and **`GetBossState`** to gate things
("the final door only opens when all three minibosses are `DONE`"). **You do not need this for a simple
dungeon** — `instance_encounters` plus per-boss respawn timers already give you lockout-respecting,
no-re-farm behaviour. `SetBossState` matters when you want *cross-boss logic* (doors, gating, "can't skip the
boss"). That's [C++](#20-cpp) territory.

### Lockout & reset — how "stays dead" works

- Each party that enters gets a **bind** (rows in the characters DB `instance` / `character_instance`).
- The boss's long `spawntimesecs` (a week) plus the encounter record mean it **stays dead** for that bound
  party until the lockout resets.
- **Heroic dungeons reset daily; normal 5-mans reset on a short timer.** During testing, clear your own bind
  with **`.instance unbind all`** (or `.reset instances`) so you can re-pull immediately.

| Command | What it does |
|---|---|
| `.instance unbind all` | clear all of *your* instance saves (re-enter fresh) |
| `.instance listbinds` | show your current binds |
| `.instance stats` | show running instances on the server |
| `.reset instances` | reset instances for your party |

> ✅ **Verify the lockout:** kill the boss, leave, re-enter — it should still be dead. Then
> `.instance unbind all`, re-enter, and it's alive again. That round-trip proves the encounter + spawn timers
> are wired correctly.

---

## Part 4 — Heroic difficulty

Heroic is the **same map at a higher difficulty**: stronger creatures, extra mechanics, better loot, a daily
lockout, and an entry gate. The pieces:

| Piece | Normal | Heroic | How |
|---|---|---|---|
| **Difficulty registration** | difficulty 0 | difficulty 1 (5-man) | `MapDifficulty.dbc` must list the map's heroic difficulty |
| **Entry gate** | `access_requirement` difficulty 0 | difficulty 1 (key/level/quest) | the heroic row from Part 2 |
| **Which spawns appear** | `spawnMask` includes 1 | `spawnMask` includes 2 | `3` = both; `2` = heroic-only add |
| **Stronger stats** | base stats | heroic stat fields | `creature_template` heroic columns (below) |
| **Lockout** | short timer | **daily** | core handles per difficulty |

### Heroic `creature_template` fields

`creature_template` carries **separate fields for heroic** so one entry scales up automatically when the
instance is heroic — you usually don't make a second creature:

| Field (AzerothCore) | What it does |
|---|---|
| `HealthModifier` / `ManaModifier` | base multipliers; heroic difficulty applies its own scaling on top |
| `DamageModifier` | scales melee/spell damage |
| `mindmg` / `maxdmg` | base damage range (scaled per difficulty) |
| `exp` | `0` classic, `1` TBC, `2` WotLK — affects auto-scaling tables |
| `difficulty_entry_1/2/3` | **point a creature at *other* template entries to use in heroic/other difficulties** |

> 💡 **`difficulty_entry_N` is the clean way to make heroic *meaningfully* different.** Create a second
> creature template (heroic version with more health, an extra spell, a nastier SmartAI script) and set the
> normal creature's `difficulty_entry_1` to that heroic entry. When the instance is heroic, the core swaps in
> the heroic template automatically. Leave it `0` to just let difficulty scaling buff the same creature.

> ⚠️ **Heroic-only adds / mechanics** use `spawnMask = 2` (heroic bit only) on the extra spawn rows, or a
> SmartAI row gated by a difficulty `event_flag`. Don't spawn them with mask `3` or they'll appear on normal
> too.

### `MapDifficulty.dbc` — what makes a map *have* a heroic mode

A retail dungeon already has its `MapDifficulty.dbc` rows, which is why re-skinning one needs **zero DBC work**.
You only touch this file when you add a **brand-new** map and want it to offer heroic. Key fields:

| `MapDifficulty.dbc` field | What it does | Example |
|---|---|---|
| `ID` | unique row id | any free id |
| `MapID` | the map this difficulty belongs to | your new map id |
| `Difficulty` | `0` normal, `1` heroic (5-man); `0`/`1`/`2`/`3` for raids (10/25/10H/25H) | `1` |
| `Message_Lang` | the *"requires a key/attunement"* tooltip text | localized string |
| `RaidDuration` | reset period in **seconds** (`86400` = daily heroic; `0` = no save) | `86400` |
| `MaxPlayers` | size cap for this difficulty | `5` |
| `Difficultystring` | internal label (e.g. `"HEROIC"`) | `HEROIC` |

> ⚠️ **No `MapDifficulty.dbc` heroic row = the difficulty selector is greyed out client-side.** You can set
> `access_requirement` difficulty 1 and `spawnMask=2` all day, but if the client's `MapDifficulty.dbc` doesn't
> list heroic for that map, players can never *select* heroic. This is why custom **new** maps need a client
> patch but retail re-skins don't.

> 💡 **The daily reset comes from `RaidDuration`/the core's reset schedule, not from your spawn timer.** Your
> `spawntimesecs=604800` (a week) just guarantees the boss doesn't respawn *within* a live instance; the
> *lockout* that says "you already cleared this today" is the characters-DB bind, reset by the heroic daily
> timer.

---

## Part 5 — When you need C++ (InstanceScript)

A pure-DB dungeon (SmartAI bosses + `instance_template script=''` + `instance_encounters`) covers the vast
majority of small dungeons. Reach for a compiled [InstanceScript](#20-cpp) when you need **state shared
across the whole instance**:

| You need… | DB can do it? | Use C++ InstanceScript |
|---|---|---|
| A boss with phases, adds, enrage | ✅ SmartAI | not needed |
| Loot, yells, simple summons | ✅ DB | not needed |
| Lockout / "stays dead" | ✅ `instance_encounters` + timers | not needed |
| **A door that opens only after boss 2 dies** | ❌ | ✅ `SetBossState` + `GetBossState` |
| **"Can't skip the boss" gating** | ❌ | ✅ instance state |
| **Persisting partial progress across logout** | ❌ | ✅ `Save()`/`Load()` data |
| **Complex multi-boss raid choreography** | partly | ✅ recommended |

The InstanceScript is a C++ class registered against `instance_template.script`. It tracks boss states, opens
doors via `HandleGameObject`, and saves progress. That's the subject of [C++ & Custom Scripts](#20-cpp);
build the DB dungeon first and only graduate to C++ when a mechanic genuinely can't be expressed in data.

---

## End-to-end worked example — "Ashen Crypt" from nothing to a clearable heroic dungeon

This stitches every part above into **one ordered run-book**. Goal: re-skin Deadmines (map 36) into a 3-phase
boss dungeon called *Ashen Crypt*, normal + heroic, with the boss frame and lockout working. Do these steps in
order; each lists the **exact action** and the **expected result**. The full copy-paste SQL is in
[12-dungeons-bosses-ashen-crypt-walkthrough.sql](files/12-dungeons-bosses-ashen-crypt-walkthrough.sql).

**0. Pick your custom id range.** Use a high band that no core content touches — here `9004xx` for creatures
and `40000` for the key item. (See [Items](#03-item) for item-id ranges.)

**1. Make the boss creature template.** In the world DB:

```sql
-- normal boss
UPDATE creature_template SET AIName='SmartAI', RegenHealth=0, exp=2,
  minlevel=80, maxlevel=80, faction=14, unit_class=1 WHERE entry = 900400;
-- heroic version (more health + an extra spell), swapped in automatically on heroic
UPDATE creature_template SET AIName='SmartAI', RegenHealth=0, exp=2 WHERE entry = 900410;
UPDATE creature_template SET difficulty_entry_1 = 900410 WHERE entry = 900400;
```
*Expected:* `.npc add 900400` in the open world spawns a level-80 hostile dummy. (If `entry 900400` doesn't
exist yet, copy an existing template first — see [Creatures](#04-creature).)

**2. Script the 3-phase fight** (the Part 1 block). Apply it, then `.reload smart_scripts`.
*Expected:* `.npc add 900400`, pull it — it yells on aggro, flips abilities at 66% and 33%, summons adds, and
yells on death. Verify **here, in the open world**, before instancing.

**3. Add `creature_text` and a loot table.** Lines for the aggro/66%/33%/death TALKs ([SmartAI](#08-smartai)),
and a `creature_loot_template` so the kill pays out ([Vendors & Loot](#07-vendors-loot)). `.reload creature_text`.
*Expected:* yells show actual text (not "<creature_text id 0>"); the corpse is lootable.

**4. Register the map as a dungeon.**
```sql
DELETE FROM instance_template WHERE map = 36;
INSERT INTO instance_template (map, parent, script, allowMount) VALUES (36, 0, '', 0);
```
*Expected:* nothing visible yet — this is plumbing. **Restart the worldserver** (this table is cached).

**5. Get spawn coordinates from inside the instance.** `.tele deadminesinstance` (or `.go xyz` onto map 36),
stand where the boss/trash go, type `.gps`. Copy `map`, `X`, `Y`, `Z`, `O`.
*Expected:* `.gps` shows `Map: 36`. Coordinates from the *outside* world are useless here.

**6. Spawn the boss + trash on map 36** (AzerothCore `id1`; TC uses `id`):
```sql
DELETE FROM creature WHERE id1 IN (900400, 900402) AND map = 36;
INSERT INTO creature (id1, map, spawnMask, phaseMask, position_x, position_y, position_z, orientation,
   spawntimesecs, MovementType) VALUES
  (900400, 36, 3, 1, -120.0, -800.0, 20.0, 3.10, 604800, 0),
  (900402, 36, 3, 1,  -40.0, -500.0, 50.0, 0.00, 300, 1);
```
*Expected:* re-enter map 36 (`.reload creature` may suffice; if not, restart) — boss + trash stand where you
placed them, on **both** difficulties (`spawnMask=3`).

**7. Wire the entrance** (reuse Deadmines' real trigger 4524):
```sql
DELETE FROM areatrigger_teleport WHERE ID = 4524;
INSERT INTO areatrigger_teleport
  (ID, Name, target_map, target_position_x, target_position_y, target_position_z, target_orientation)
  VALUES (4524, 'Ashen Crypt - entrance', 36, -16.4, -384.1, 61.8, 1.07);
```
*Expected:* after a restart, walking into the Deadmines portal drops you inside map 36 at your chosen landing
spot.

**8. Gate the door** (normal + heroic). Make the key item `40000` ([Items](#03-item)) and the attunement quest
`40010` ([Story & Quests](#06-story)) first, then:
```sql
DELETE FROM access_requirement WHERE mapId = 36 AND difficulty IN (0,1);
INSERT INTO access_requirement
  (mapId, difficulty, level_min, level_max, item, quest_done_A, quest_failed_text, comment) VALUES
  (36, 0, 15, 60, 0,     0,     '',                          'normal entry'),
  (36, 1, 80,  0, 40000, 40010, 'You need the Ashen Sigil.', 'heroic entry');
```
*Expected (after restart):* a level-10 character is bounced from normal ("must be level 15"); an 80 without the
sigil item/quest is bounced from **heroic** with your red text; an 80 holding item 40000 and having done quest
40010 zones into heroic.

**9. Light up the boss frame + lockout.** Reuse an existing Deadmines `DungeonEncounter.dbc` id (no DBC edit):
```sql
DELETE FROM instance_encounters WHERE creditEntry = 900400;
INSERT INTO instance_encounters (entry, creditType, creditEntry, lastEncounterDungeon, comment)
  VALUES (2000, 0, 900400, 0, 'Ashen Crypt - final boss');
```
*Expected (after restart):* the right-side encounter frame shows the encounter; killing 900400 ticks it to
**defeated** and writes a bind.

**10. Verify the lockout round-trip.** Kill boss → leave → re-enter (**still dead**) → `.instance unbind all`
→ re-enter (**alive again**).
*Expected:* exactly that behaviour. If it's alive on re-entry without unbinding, the encounter/credit isn't
wired (step 9) or the boss `spawntimesecs` is too short (step 6).

**11. Verify heroic is genuinely harder.** Enter on heroic; `.npc info` the boss.
*Expected:* it reports entry **900410** (the `difficulty_entry_1` swap), with the higher health / extra spell.

That's a complete, DB-only custom dungeon: **no map editing, no DBC edits, no recompile.**

---

## The fast path (recommended for your first dungeon)

1. **Pick a low-pop retail dungeon map** (Deadmines map 36, Wailing Caverns 43, etc.). Its geometry,
   collision (`maps/vmaps/mmaps`), entrance trigger, and `Map.dbc`/`MapDifficulty.dbc` entries already exist.
2. **`instance_template`** the map (`script=''`).
3. **`.gps` your spawn points** inside the instance and insert your `creature`/`gameobject` rows with
   `map = <that id>`, `spawnMask = 3`.
4. **Build the boss** with SmartAI phases (Part 1) + a [loot table](#07-vendors-loot) + `creature_text`.
5. **`access_requirement`** for the level/heroic gate; reuse the map's existing `areatrigger_teleport`.
6. **`instance_encounters`** reusing an existing encounter id (no DBC edit) for the boss frame + lockout.
7. **Test, verify the phases, verify the lockout, then iterate.**

This ships a complete "custom dungeon" with **zero map editing and zero DBC edits**. Graduate to new
geometry ([World Editing](#15-world-editing)) and new encounter ids ([C++](#20-cpp)) only when you need them.

---

## Tools

| Tool | Use |
|---|---|
| **Keira3** | visual DB editor with SmartAI dropdowns + `creature`/`instance_template`/`access_requirement` tabs |
| **HeidiSQL / MySQL Workbench** | run/inspect the SQL directly; bulk-edit spawns |
| **`.gps`** (in-game GM) | read the exact map id + x/y/z/orientation for every spawn and the entrance |
| **`.tele` / `.go xyz <x> <y> <z> <map>`** | jump straight onto the dungeon map to test the boss |
| **`.npc add <entry>` / `.npc del`** | spawn/remove the boss while iterating |
| **`.reload smart_scripts` / `creature_text` / `creature_template`** | apply boss changes live (no restart) |
| **`.instance unbind all` / `listbinds` / `stats`** | manage lockouts while testing |
| **MPQ tools + your DBC editor** | only if you add a *new* map or encounter id ([Packaging](#18-packaging)) |
| **AzerothCore / TrinityCore wikis** | authoritative `instance_template` / `access_requirement` schemas per core |

---

## Things to try

- **The whole "Ashen Crypt" dungeon, step by step** — apply the ordered run-book
  [12-dungeons-bosses-ashen-crypt-walkthrough.sql](files/12-dungeons-bosses-ashen-crypt-walkthrough.sql)
  block by block, checking the expected result at each step.
- **A three-phase boss** that flips at 66% and 33%, summons adds in phases 1–2, and hard-enrages in phase 3 —
  start from [12-dungeons-bosses-custom-dungeon.sql](files/12-dungeons-bosses-custom-dungeon.sql).
- **Re-skin a retail dungeon**: re-populate Deadmines (map 36) with your own trash + boss, leaving the map and
  entrance untouched.
- **A heroic key**: make a key [item](#03-item), gate the heroic `access_requirement` on it, and hand it out as
  a quest reward.
- **`difficulty_entry_1`**: make a genuinely nastier heroic boss (more health + an extra spell) and verify it
  swaps in on heroic.
- **An add that signals the boss** (EVENT 38 / ACTION 38 SET_DATA) so all adds enrage together.
- **A portal GameObject entrance** with a SmartAI teleport instead of an areatrigger.
- **Verify the lockout**: kill, leave, re-enter (still dead), `.instance unbind all`, re-enter (alive again).

---

## Troubleshooting — if it didn't work

| Symptom | Likely cause | Fix |
|---|---|---|
| **SQL error: "Unknown column 'id1'"** (or `'id'`) on the spawn INSERT | wrong core: AC uses `creature.id1`, TC uses `creature.id` | rename the column to match your core (see the AC-vs-TC table) |
| **Spawns appear in the open world, not inside the dungeon** | `creature.map` isn't the dungeon id, or coordinates were read from outside the instance | set `map = 36`; re-read coords with `.gps` while standing **inside** map 36 |
| **Boss heals to full on a wipe / between hits** | `RegenHealth=0` not set in `creature_template` | `UPDATE creature_template SET RegenHealth=0 WHERE entry=…;` then `.reload creature_template` |
| **Phase flips fire repeatedly; abilities "rubber-band"** | HEALTH_PCT transition row missing `event_flags=1` | add `event_flags=1` to every phase-transition row, reload `smart_scripts` |
| **Boss stuck in phase 3 after a wipe** | no `SET_PHASE 1` on EVENT 25 (RESET) | add the RESET→ACTION 22 (param1=1) row |
| **Abilities fire in the wrong phase / never** | `event_phase_mask` is `0` (=always) or a wrong sum (e.g. `3`=P1+P2) | set the mask to the single phase value (1/2/4…) |
| **No boss frame appears** | `instance_encounters.entry` points at a `DungeonEncounter.dbc` id that doesn't exist client-side | reuse a retail encounter id, or add the row to the DBC on **both** client patch and server `dbc/` |
| **Boss is alive again immediately after killing it** | encounter not credited (no `instance_encounters` row) or `spawntimesecs` too short | add the `instance_encounters` row; set boss `spawntimesecs=604800` |
| **"You cannot enter" / instantly ported out, no clear reason** | an `access_requirement` gate (level/item/quest/iLvl) is failing | check the row for that `mapId,difficulty`; relax the gate or grant the item/quest; level/item failures use hardcoded messages |
| **Heroic option is greyed out client-side** | the map has no heroic row in `MapDifficulty.dbc` | retail maps already have one; a **new** map needs a `MapDifficulty.dbc` entry in the client patch |
| **Heroic boss is identical to normal** | `difficulty_entry_1` not set, or the heroic template `900410` doesn't exist | create the heroic template and set `difficulty_entry_1` on the normal one; `.npc info` should report the heroic entry on heroic |
| **Heroic-only adds appear on normal too** | `spawnMask=3` on a heroic-only spawn | set `spawnMask=2` (heroic bit only) |
| **DB edits "don't take"** | `instance_template`/`access_requirement`/`areatrigger_teleport` are cached at startup | **restart the worldserver**; only `smart_scripts`/`creature_text`/`creature_template`/`creature` reload live |
| **Boss frame shows the *original* dungeon's boss name** | you reused a retail `DungeonEncounter.dbc` id (inherits its name) | accept it for a re-skin, or re-localize that DBC row (client + server) |
| **Two encounters share one frame slot** | duplicate `Bit`/`OrderIndex` in `DungeonEncounter.dbc` | give each encounter a unique `Bit` and `OrderIndex` per map+difficulty |

---

## Common mistakes & gotchas

- **Boss heals back to full** — you forgot `RegenHealth=0` in `creature_template`.
- **Phase flips repeatedly / boss "rubber-bands" abilities** — the HEALTH_PCT transition row is missing
  `event_flags = 1` (not-repeatable).
- **Boss stuck in phase 3 after a wipe** — no `SET_PHASE 1` on EVENT 25 (RESET). Always reset the phase.
- **Abilities fire in the wrong phase** — `event_phase_mask` is `0` (always) when you meant `1`/`2`/`4`, or you
  added masks by accident (`3` = phases 1+2).
- **Spawns appear in the open world, not the dungeon** — the `creature.map` is wrong, or you read coordinates
  from outside the instance. Use `.gps` *inside*.
- **No boss frame** — the `DungeonEncounter.dbc` id in `instance_encounters.entry` doesn't exist client-side;
  reuse an existing id or add it to the DBC on both sides.
- **Heroic adds appear on normal** — `spawnMask = 3` instead of `2` on heroic-only spawns.
- **"Can't enter" with no explanation** — an `access_requirement` gate (level/item/quest) is failing; the
  `quest_failed_text` is shown to the player.
- **Changes don't take** — `instance_template` / `access_requirement` / `areatrigger_teleport` are cached at
  startup; **restart the worldserver** (only `smart_scripts`/`creature_text`/`creature_template` reload live).
- **DBC edited on the server only (or client only)** — a new map/encounter/difficulty needs the DBC on **both**
  the server `dbc/` *and* a client patch MPQ. One side alone = mismatch (greyed-out difficulty, no frame, or a
  disconnect on zone-in).
- **AC `id1` vs TC `id`** — copy-pasting a spawn INSERT between cores fails on the entry column. Same fight, two
  column names.
- **`event_phase_mask` is a bitmask, not a phase number** — `4` means *phase 3*, not "phase 4." Phase N = `2^(N-1)`.
- **`spawnMask` is a bitmask too** — `1`=normal, `2`=heroic, `3`=both. `2` is **not** "two copies."
- **Negative `entryorguid` targets one spawned GUID, positive targets the template** — in `smart_scripts`, a
  positive `entryorguid` scripts **every** creature of that entry; a negative value (the spawn's `guid`) scripts
  just that one placement. Use positive for bosses you script once and place once.
- **Reusing a retail encounter id inherits its name** — fine for a re-skin; the frame will read the original
  boss's name unless you re-localize `DungeonEncounter.dbc`.
- **Custom-id collisions** — staying in a high band (e.g. `9004xx`) avoids clobbering Blizzard content and
  surviving DB updates; an id that overlaps real content gets overwritten by the next world DB update.

---

## FAQ

**Q: Can I make a custom dungeon without ever editing DBC or recompiling the core?**
A: Yes — that's the whole "fast path." Re-populate an existing retail map (its geometry, collision, entrance
trigger, `Map.dbc`, `MapDifficulty.dbc`, and a `DungeonEncounter.dbc` id all already exist on every client).
You only need DBC edits + a client patch for a **brand-new map** or a **brand-new named encounter**, and C++
only for cross-boss gating. Everything else is world-DB SQL.

**Q: How many phases can one SmartAI boss have, and how do I do more than 3?**
A: Up to **9** phases (mask bits 1, 2, 4, 8, 16, 32, 64, 128, 256). It's the same pattern: gate each phase's
rows with the matching `event_phase_mask`, and flip with ACTION 22 on a HEALTH_PCT/timer event (always
`event_flags=1` on transitions). If you need *more* than 9 distinct phases, you've probably outgrown SmartAI —
move to a C++ `CreatureScript` ([C++](#20-cpp)).

**Q: My boss respawns mid-fight or after a wipe even though I set a week-long timer. Why?**
A: `spawntimesecs` controls respawn of a creature that *died*; it does **not** stop a creature healing back.
If the boss heals to full after a leash/wipe you're missing `RegenHealth=0`. If a *second* boss appears, you
likely have two `creature` rows (or `id1`/`id2`/`id3` random-pool entries) on the same spot. And remember the
"stays dead per party" behaviour comes from `instance_encounters` + the characters-DB **bind**, not the spawn
timer.

**Q: I killed the boss but the encounter frame never updated.**
A: Three usual causes: (1) no `instance_encounters` row linking `creditEntry`=boss to a valid `entry`; (2) the
`entry` references a `DungeonEncounter.dbc` id that doesn't exist **client-side** (reuse a real one or patch the
DBC on both sides); (3) you killed the boss in the **open world**, not on the instanceable map — the frame only
exists inside the instance.

**Q: Do I need a C++ InstanceScript for doors that open after a boss dies?**
A: For a door that opens **only after a specific boss dies**, yes — that's cross-boss instance state
(`SetBossState`/`GetBossState` + `HandleGameObject`). A door that opens **the instant the boss in front of it
dies** can be done in pure SmartAI on the boss (EVENT 6 DEATH → ACTION on the GO). The rule of thumb: if the
logic needs to remember state *between* encounters or *across logout*, it's C++ ([C++](#20-cpp)); if it's
"this dies → that happens now," SmartAI handles it.

**Q: What level/coordinate values do I actually use for the boss?**
A: Level: match the map's intended bracket (a level-80 heroic boss is `minlevel=maxlevel=80`, `exp=2`).
Coordinates: never guess — `.tele` or `.go` onto the dungeon map, stand on the spot, run `.gps`, and paste the
`X/Y/Z/O` it prints. `.gps` also confirms the **map id**, which is the column that actually puts the spawn
"inside."

**Q: How do normal and heroic share one creature but feel different?**
A: Two layers. Difficulty **scaling** automatically buffs health/damage on heroic. For a *meaningful*
difference, create a second template (more health, extra spells, a nastier SmartAI) and set the normal
creature's `difficulty_entry_1` to it — the core swaps templates on heroic. Heroic-only **adds/mechanics** use
`spawnMask=2` so they appear only on heroic.

**Q: Can two parties fight the same boss at the same time?**
A: Yes — that's what "instanceable" means. Each party gets a private copy of the map, so boss state, trash, and
loot are independent. They never see each other inside.

---

## Your dungeon & boss checklist
- [ ] Boss `creature_template`: `AIName='SmartAI'`, `RegenHealth=0`
- [ ] SmartAI sets the **start phase on RESET (EVENT 25)**; all HEALTH_PCT transitions have `event_flags=1`
- [ ] Each phase's abilities gated by the correct `event_phase_mask` (1/2/4…)
- [ ] Adds summoned (ACTION 12) and act on spawn (EVENT 54); loot table + `creature_text` added
- [ ] Boss **verified in the open world** before instancing (yells, phase flips, enrage, death)
- [ ] `instance_template` registers the map (`script=''` for DB-only)
- [ ] Spawns use the **dungeon `map` id** + `spawnMask=3`; coords pulled with `.gps` *inside* the instance
- [ ] Entrance wired: existing `areatrigger_teleport` (or a portal GO)
- [ ] `access_requirement` set for normal (and heroic with level/item/quest gate)
- [ ] `instance_encounters` links the boss death to a valid `DungeonEncounter.dbc` id (reused or added)
- [ ] Heroic: `spawnMask`/`difficulty_entry_N` as needed; daily lockout confirmed
- [ ] **Lockout verified**: kill → leave → re-enter (dead) → `.instance unbind all` → re-enter (alive)
- [ ] Worldserver **restarted** for cached tables (instance_template / access_requirement / areatrigger)

---

## ✅ You learned
- What an **instance** is (a private per-party copy of an *instanceable* map) and where map/difficulty/spawn/
  progress data each live (DBC vs world DB vs characters DB).
- How to build a **multi-phase boss in SmartAI** — `event_phase_mask` + ACTION 22 (SET_PHASE), HEALTH_PCT
  transitions with `event_flags=1`, summoned adds (ACTION 12 + EVENT 54), and enrage — with a full worked
  three-phase script.
- The **instance plumbing**: `instance_template` (map/parent/script/allowMount), `access_requirement`
  (level/item/quest/heroic keys by difficulty), spawning by **map id** + `spawnMask`, and the entrance
  (`areatrigger_teleport` or a portal GO).
- The **encounter frame & lockout**: `instance_encounters` + `DungeonEncounter.dbc`, the `SetBossState`
  concept, and how reset/`.instance unbind` works.
- **Heroic difficulty**: `spawnMask`, heroic `creature_template` fields (`difficulty_entry_N`), the daily
  lockout, and the entry gate.
- **When to use a C++ InstanceScript** ([C++](#20-cpp)) vs pure DB, the **fast path** (re-populate a retail
  map), the tools, things to try, and the mistakes that bite everyone — plus AzerothCore vs TrinityCore notes.

Next: [Phasing & Conditions](#13-phasing-conditions) — show different worlds to different players.
