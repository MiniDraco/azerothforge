<!-- pass2-complete -->
# GameObjects & Interactive Props

Everything in the world that *isn't* a creature or a player is a **GameObject** (a "GO"): chests and
treasure, doors and portcullises, levers and buttons, mailboxes, fishing holes, campfires, chairs you sit
in, quest props you click, summoning circles, destructible siege gates — even the invisible *spell-focus*
nodes that let you skin or enchant. They share the same display→model idea as items and creatures, but they
live in their own tables and, crucially, a single column — **`type`** — decides what a GameObject *is* and
how the engine treats it.

> **The whole model in one line:** a GameObject is a **`gameobject_template`** row (its blueprint: a `type`,
> a `displayId` for the model, and 24 `Data` fields whose meaning is decided by that `type`), spawned into
> the world as one or more **`gameobject`** rows, and optionally made interactive with **SmartAI**, **Eluna**,
> or **quest links**.

![The GameObject chain: a gameobject_template blueprint (entry, type, displayId, Data0..23) points at a GameObjectDisplayInfo.dbc model and a gameobject_loot_template, gets placed by gameobject spawn rows, and is made to do something via SmartAI source_type 1, Eluna ON_USE, or quest RequiredNpcOrGo](assets/11-gameobjects.svg)

⬇ Downloadable examples (full, commented, ready to apply):
[lootable chest](files/11-gameobjects-chest.sql) ·
[lever opens a door (SmartAI)](files/11-gameobjects-lever-door.sql) ·
[Eluna on-use (lever + portal)](files/11-gameobjects-onuse.lua) ·
[complete walkthrough: locked, looting, quest-linked, restocking chest](files/11-gameobjects-walkthrough.sql)

> 💡 **Tip:** edit GameObjects visually in **Keira3** (the web DB editor) — it has a `gameobject_template`
> editor with a dropdown for `type` and labelled `Data` fields that change as you pick the type, plus a
> loot-template tab. Knowing the raw numbers below still makes you fast and lets you read other people's data.

This lesson assumes you've met the display→model pattern from [Items](#03-item) and [Creatures](#04-creature),
and that you know where your world database lives from [Engine Setup](#01-engine).

---

## Where GameObjects live

GameObjects are almost entirely **database** (world DB: `acore_world` on AzerothCore, `world` on TrinityCore),
plus one `.dbc` for the model. Here's every piece and which database it sits in:

| Table / file | Database | What it holds |
|---|---|---|
| `gameobject_template` | world | the **blueprint**: `type`, `displayId`, name, size, and 24 `Data` fields |
| `gameobject` | world | each **spawned instance** (map, x/y/z, orientation, respawn timer) |
| `gameobject_loot_template` | world | what a **chest** (or fishing hole) contains |
| `gameobject_addon` | world | per-spawn extras: invisibility type, faction override, custom flags |
| `gameobject_questitem` | world | items a quest-objective GO grants when used (TrinityCore-style) |
| `pool_gameobject` | world | spawn **pools** (only N of a set spawn at once — random treasure) |
| `GameObjectDisplayInfo.dbc` | client **and** server `dbc/` | maps `displayId` → the `.m2`/`.wmo` model |
| `Lock.dbc` | client + server | maps a `lockId` → what opens it (key item, skill, both) |
| `smart_scripts` (source_type 1) | world | no-code interactivity ([SmartAI](#08-smartai)) |

> Nothing in `gameobject_template` / `gameobject_loot_template` needs a restart — `.reload` it. **New spawns
> in the `gameobject` table load at worldserver startup**, so a manual spawn-row insert needs a restart (or
> use the in-game `.gobject add` command, which spawns live).

---

## The `type` field — the complete list

`type` is the single most important column: it tells the engine what kind of object this is, which `Data`
fields matter, and what happens on click. Here is the **full set of 3.3.5 GameObject types** (the engine
enum `GAMEOBJECT_TYPE_*`). You will mostly use 0, 1, 3, 5, 6, 10, and 22 — but knowing all of them lets you
read any blueprint.

| # | Type | What it is | Why / example |
|---|---|---|---|
| 0 | `DOOR` | a door/gate that opens & closes | dungeon gates, portcullises; `Data0`=startOpen, `Data1`=lockId |
| 1 | `BUTTON` | a lever/switch that toggles & fires links | pull-to-open-door lever; `Data1`=lockId, `Data2`=autoClose ms |
| 2 | `QUESTGIVER` | a GO that offers/turns in quests | a notice board or rune that starts a quest |
| 3 | `CHEST` | lootable container | treasure, herb/ore "chests", `Data1`=lootId, `Data0`=lockId |
| 4 | `BINDER` | (legacy/unused on 3.3.5) | rarely used |
| 5 | `GENERIC` | does nothing by itself | decoration, or an anchor for scripts/area logic |
| 6 | `TRAP` | fires a spell when triggered | floor spike trap, or the hidden spell behind a lever; `Data0`=lockId, `Data1`=spell |
| 7 | `CHAIR` | a seat the player sits in | tavern chairs, thrones; `Data0`=slots, `Data1`=height |
| 8 | `SPELL_FOCUS` | enables a spell/profession in range | the "anvil/forge" requirement, ritual focus; `Data0`=focusId, `Data1`=range |
| 9 | `TEXT` | shows a page of readable text | signposts, in-world books/plaques; `Data0`=pageId (`page_text`) |
| 10 | `GOOBER` | the catch-all "click to do X" object | quest-click props, custom-use objects; `Data1`=questId, `Data2`=eventId, `Data10`=spell |
| 11 | `TRANSPORT` | a stationary moving platform | elevators, lifts (Deeprun-style segment); paths in `transports` |
| 12 | `AREADAMAGE` | damages players in an area | environmental hazard (legacy) |
| 13 | `CAMERA` | triggers a cinematic camera | cutscene camera GO; `Data0`=cinematicId |
| 14 | `MAP_OBJECT` | a pure WMO with no logic | big static world structures |
| 15 | `MO_TRANSPORT` | a *moving* transport (boat/zeppelin) | the actual ships/zeppelins; entry in `transports` table |
| 16 | `DUEL_ARBITER` | the flag dropped to start a duel | engine-internal |
| 17 | `FISHINGNODE` | the bobber while fishing | engine-internal |
| 18 | `SUMMONING_RITUAL` | a circle several players click to summon | warlock ritual, raid summons; `Data0`=reqParticipants, `Data1`=spell |
| 19 | `MAILBOX` | opens the mail UI | every mailbox in the world |
| 20 | `DO_NOT_USE` | reserved | — |
| 21 | `GUARDPOST` | spawns a guard (legacy) | rarely used |
| 22 | `SPELLCASTER` | casts a spell on the user | repair/portal/buff objects, teleporters; `Data0`=spell, `Data2`=charges |
| 23 | `MEETINGSTONE` | the dungeon meeting-stone summon | LFG summon stones; `Data0`=minLevel, `Data1`=maxLevel |
| 24 | `FLAGSTAND` | a PvP flag stand (captured) | WSG/AB flag bases |
| 25 | `FISHINGHOLE` | a fishing "school" with its own loot | open-water fishing schools; `Data1`=lootId, `Data4`=maxOpens |
| 26 | `FLAGDROP` | the dropped PvP flag | engine-internal |
| 27 | `MINI_GAME` | a mini-game object (legacy) | — |
| 29 | `CAPTURE_POINT` | a Wintergrasp/AV control node | world PvP capture points |
| 30 | `AURA_GENERATOR` | emits an aura to nearby players | sanctuary/zone-buff emitters |
| 31 | `DUNGEON_DIFFICULTY` | sets/displays dungeon difficulty | the difficulty stone at instance entrances |
| 32 | `BARBER_CHAIR` | opens the barbershop UI | barber chairs; `Data0`=height |
| 33 | `DESTRUCTIBLE_BUILDING` | has health, can be attacked & destroyed | Wintergrasp walls/towers, siege; uses `destructible_hierarchy` |
| 34 | `GUILD_BANK` | opens the guild bank | guild vaults |
| 35 | `TRAPDOOR` | a door that drops/opens once | one-shot floor doors |

> ⚠️ The `type` decides which `Data` fields mean what. A `Data1` that's a **lootId** on a chest (type 3) is
> a **questId** on a goober (type 10). Never copy `Data` values between objects of different types.

> 📸 *Screenshot slot: the Keira3 gameobject_template editor with the `type` dropdown open showing the names → save as assets/shots/11-gameobjects-keira-type.png*

---

## `gameobject_template` — column reference

This is the blueprint. Every GO of a given `entry` shares this row. Columns:

| Column | What it does | Why / example |
|---|---|---|
| `entry` | unique ID of the blueprint | use your reserved custom range (e.g. `900300+`) to avoid clashes |
| `type` | the GameObject type (table above) | `3` = chest, `1` = lever, `22` = teleporter |
| `displayId` | row in `GameObjectDisplayInfo.dbc` → the model | `259` = a classic wooden chest; reuse an existing one for a quick result |
| `name` | the hover/tooltip name | `"Cheeky Treasure Chest"` |
| `IconName` | the cursor verb/icon when hovered | `"Treasure"`, `"Use"`, `"Speak"`, `"Pick Lock"` — controls the cursor art |
| `castBarCaption` | text shown while "using" it | `"Opening"` over the cast bar of a chest |
| `unk1` | unused/internal | leave default (`''`) |
| `faction` | a `FactionTemplate.dbc` id that owns the GO | `0` = neutral/usable by all; set it for **PvP flags** or to make a GO attackable only by the enemy faction |
| `flags` | a **bitmask** of `GAMEOBJECT_FLAGS` | `0` = normal. `0x01` IN_USE/locked, `0x02` LOCKED (shows a padlock cursor regardless of `lockId`), `0x10` TRANSPORT, `0x20` NOT_SELECTABLE (no hover/click), `0x40` NODESPAWN, `0x100` interact-cond. Combine bits, e.g. `48` = NODESPAWN+NOT_SELECTABLE |
| `size` | model scale multiplier | `1.5` = 50% bigger; great for hero chests. **Unsigned float** — never negative |
| `questItems` *(AC)* | count of `gameobject_questitem` rows linked | AzerothCore field; usually `0`, the core counts the rows |
| `Data0`–`Data23` | **24 type-specific fields** | meaning set by `type` — see per-type notes below |
| `AIName` | attaches an AI script class | set to `'SmartGameObjectAI'` to drive it from `smart_scripts` (note: **not** `'SmartAI'`, that's the creature class) |
| `ScriptName` | a C++ script bound to this entry | for [C++](#20-cpp) GO scripts; usually blank |
| `VerifiedBuild` | which client build this was sniffed from | informational; safe to leave `0`/`-1`. AzerothCore writes `12340` on sniffed rows |

### The `Data` fields that matter most (by type)

You don't memorise all 24 — you look up the few your `type` uses. The common ones:

| Type | Field | Meaning |
|---|---|---|
| 0 DOOR | `Data0` | startOpen (0 = starts closed, 1 = starts open) |
| 0 DOOR | `Data1` | lockId (`Lock.dbc`; 0 = no lock) |
| 1 BUTTON | `Data1` | lockId (0 = anyone can pull) |
| 1 BUTTON | `Data2` | autoCloseTime in **milliseconds** (0 = stays toggled) |
| 3 CHEST | `Data0` | lockId — set to require a key item or a skill (lockpicking, mining, herbalism) |
| 3 CHEST | `Data1` | **lootId** — the `gameobject_loot_template.entry` to roll (0 = use this entry's own row) |
| 3 CHEST | `Data2` | chestRestockTime (seconds; 0 = one loot per player ever) |
| 3 CHEST | `Data3` | consumable (1 = the chest despawns after first loot) |
| 6 TRAP | `Data0` / `Data1` | lockId / **spellId** the trap casts |
| 8 SPELL_FOCUS | `Data0` / `Data1` | focusId (`SpellFocusObject.dbc`) / range in yards |
| 9 TEXT | `Data0` | pageId → `page_text` table (the readable book/sign content) |
| 10 GOOBER | `Data1` / `Data2` / `Data10` | questId it advances / eventId fired / spellId cast on use |
| 18 RITUAL | `Data0` / `Data1` | required participants / spell cast on completion |
| 22 SPELLCASTER | `Data0` / `Data2` / `Data3` | **spellId** cast on the user / charges (0 = unlimited) / partyOnly |
| 25 FISHINGHOLE | `Data1` / `Data4` | lootId / max successful opens before it despawns |
| 7 CHAIR | `Data0` / `Data1` / `Data2` | seat slots / height (0 low, 1 med, 2 high) / onlyCreatorUse |
| 19 MAILBOX | — | no `Data` needed; just spawn it |
| 23 MEETINGSTONE | `Data0` / `Data1` | minLevel / maxLevel for the LFG summon |
| 32 BARBER_CHAIR | `Data0` | chair height/pose |
| 33 DESTRUCTIBLE | `Data0` / `Data1` | intactNumHits / `creatureType` faction; health comes from `destructible_hierarchy` |

> 💡 **Lock vs no lock:** a `lockId` of `0` means "click and it just works". A non-zero `lockId` points at
> `Lock.dbc`, which says *what* opens it — a **key item**, a **skill at level N** (lockpicking 200, mining
> 175…), or a combination. To make a custom locked chest you add a `Lock.dbc` row and reference its id in
> `Data0`. For most teaching/quest chests, leave it `0`.

> **`Lock.dbc` complete column reference (3.3.5).** A lock has **8 slots**, each with a `Type`, `Index`, and
> `Skill` — and the slots are **OR-ed**: any one satisfied slot opens it (so you can offer "a key *or*
> lockpicking 150"). Add the row in WDBX and ship it in **both** the client patch MPQ **and** the server
> `dbc/` folder — the server validates the skill, the client draws the cursor/tooltip.
>
> | Column | What it does |
> |---|---|
> | `ID` | the lockId you put in a chest/door `Data` field |
> | `Type[0..7]` | per slot: `0` none, `1` **item key**, `2` **skill**, `3` (unused on 3.3.5) |
> | `Index[0..7]` | when `Type=1`: the **key item entry**. When `Type=2`: the **lock-skill id** (below) |
> | `Skill[0..7]` | when `Type=2`: the required skill **value** (e.g. `150`), *not* the rank |
> | `Action[0..7]` | almost always `0` on 3.3.5 |
>
> **Lock-skill ids** (what goes in `Index` when `Type=2`):
>
> | Id | Skill | Id | Skill |
> |---|---|---|---|
> | `1` | Lockpicking | `4` | Disarm Trap (rogue) |
> | `2` | Herbalism | `9` | Fishing |
> | `3` | Mining | `20` | Pick Lock (gnomish/engineering) |

---

## Worked example 1 — a lootable chest (type 3)

Goal: a hero treasure chest that always contains a custom Blade plus some random cloth. Full file:
[11-gameobjects-chest.sql](files/11-gameobjects-chest.sql).

```sql
-- 1) the blueprint
DELETE FROM gameobject_template WHERE entry = 900300;
INSERT INTO gameobject_template
  (entry, type, displayId, name, IconName, castBarCaption, size, Data0, Data1, Data2, Data3)
VALUES
  (900300, 3, 259, 'Cheeky Treasure Chest', 'Treasure', 'Opening', 1.5,
   0,        -- Data0 lockId   : 0 = no lock, just click
   900300,   -- Data1 lootId   : roll gameobject_loot_template entry 900300
   0,        -- Data2 restock  : 0 = once per player
   0);       -- Data3 consumable: 0 = stays after looting

-- 2) what it contains
DELETE FROM gameobject_loot_template WHERE entry = 900300;
INSERT INTO gameobject_loot_template (entry, item, Chance, MinCount, MaxCount) VALUES
  (900300, 90000, 100, 1, 1),   -- always: the custom Blade
  (900300,  4291,  35, 2, 4),   -- 35%: silken thread x2-4
  (900300, 21841,  10, 1, 1);   -- 10%: netherweave cloth
```

Reload and spawn:

```
.reload gameobject_template
.reload gameobject_loot_template
.gobject add 900300        -- spawns it where you stand, facing your direction
```

> 💡 `gameobject_loot_template` shares the **exact same column shape and rules** as
> `creature_loot_template` you met in [Vendors & Loot](#07-vendors-loot): `Chance` (0 = "fills the group"),
> `GroupId`, `Reference`, `QuestRequired`, `MinCount`/`MaxCount`. Everything you learned about loot groups
> applies here unchanged.

> 📸 *Screenshot slot: the custom chest in-world with the "Opening" cast bar and the loot window open → save as assets/shots/11-gameobjects-chest-loot.png*

---

## Worked example 2 — a lever that opens a door

Goal: pull a lever (type 1 BUTTON) and a nearby door (type 0 DOOR) opens. Two ways: **SmartAI** (no code)
or **Eluna**. Full SQL: [11-gameobjects-lever-door.sql](files/11-gameobjects-lever-door.sql).

```sql
-- the door, starts closed (Data0 = 0)
INSERT INTO gameobject_template (entry, type, displayId, name, size, Data0, Data1)
VALUES (900302, 0, 411, 'Cheeky Vault Door', 1.0, 0, 0);

-- the lever
INSERT INTO gameobject_template (entry, type, displayId, name, IconName, size, Data1, Data2)
VALUES (900301, 1, 321, 'Cheeky Vault Lever', 'Use', 1.0, 0, 0);
```

Now drive it with **SmartAI** by attaching a `smart_scripts` row to the lever (`source_type = 1` =
gameobject). The event fires when the lever is used; the action activates the door:

```sql
DELETE FROM smart_scripts WHERE entryorguid = -5000301 AND source_type = 1;
INSERT INTO smart_scripts
  (entryorguid, source_type, id, event_type, event_chance,
   action_type, action_param1, target_type, target_param1, target_param2, comment)
VALUES
  -- event 70 = GAMEOBJECT_STATE_CHANGED (on use) ; action 102 = ACTIVATE_GAMEOBJECT (0 = GO_USE)
  -- target 14 = GAMEOBJECT_DISTANCE (closest GO of entry within range)
  (-5000301, 1, 0, 70, 100, 102, 0, 14, 900302, 30, 'Lever - on use - open nearby Vault Door');
```

> **`source_type` recap from [SmartAI](#08-smartai):** `0` = creature, **`1` = gameobject**, `2` = area
> trigger, `9` = timed action list. For a GO script you must set `source_type = 1`. A **negative**
> `entryorguid` (e.g. `-5000301`) means "this *exact spawn* (GUID 5000301)", so the script only runs on that
> one lever; a **positive** entry means "every spawn of this entry".

> ⚠️ **Activate SmartAI on the GO**, or the script never runs. On a GameObject you set
> `gameobject_template.AIName = 'SmartGameObjectAI'` (not `'SmartAI'`, which is the creature one). The
> example file does this for you.

### Same thing in Eluna

If you prefer code, skip SmartAI and use [Eluna](#05-lua). Full file:
[11-gameobjects-onuse.lua](files/11-gameobjects-onuse.lua).

```lua
RegisterGameObjectEvent(900301, 14, function(event, go, player)   -- 14 = ON_USE
    local door = go:GetNearObject(30, 1, 900302)   -- 30 yd, type 1 (GameObject), entry 900302
    if door then
        door:SetGoState(0)                          -- 0 = open/active, 1 = ready/closed
        player:SendBroadcastMessage("The ancient mechanism grinds to life...")
    end
end)
```

The full `RegisterGameObjectEvent` event id table (the numbers you can register):

| ID | Event | Fires when |
|---|---|---|
| 1 | `ON_AIUPDATE` | every AI tick (use sparingly) |
| 2 | `ON_SPAWN` | the GO spawns |
| 3 | `ON_DUMMY_EFFECT` | a spell's dummy effect hits it |
| 4 | `ON_QUEST_ACCEPT` | a player accepts a quest from it |
| 5 | `ON_QUEST_REWARD` | a player turns in a quest at it |
| 6 | `ON_DIALOG_STATUS` | the client asks for its quest "!" status |
| 7 | `ON_DESTROYED` | a destructible building is destroyed |
| 8 | `ON_DAMAGED` | a destructible building takes damage |
| 9 | `ON_LOOT_STATE_CHANGE` | its loot/lock state changes |
| 10 | `ON_GO_STATE_CHANGED` | its open/closed state changes |
| 11 | `ON_QUEST_ACCEPT` (alt) | core-dependent alias |
| 12 | `ON_GOSSIP_HELLO` | a player opens its gossip menu |
| 13 | `ON_GOSSIP_SELECT` | a player picks a gossip option |
| **14** | **`ON_USE`** | **a player right-clicks/uses it — the one you want most** |

> 💡 **AzerothCore vs TrinityCore (Eluna):** the event numbers above are the same on both because both run
> the same Eluna engine. The **method names** match too (`SetGoState`, `GetNearObject`, `Teleport`). The
> only real divergence is in SmartAI action numbers and a handful of `Data` field nuances — call them out
> per object when in doubt by reading your core's `gameobject_template` SQL comments.

> 📸 *Screenshot slot: the lever and the open door, with the broadcast message visible in chat → save as assets/shots/11-gameobjects-lever-door.png*

---

## Worked example 3 — the complete pipeline, start to finish

The two examples above each show *one* piece. This one carries a single realistic object — **"The Cheeky
Reliquary"**, a **locked** chest that needs **lockpicking 150**, contains a guaranteed custom item plus
random loot, **advances a quest** when looted, and **restocks** on a 10-minute timer — all the way from a
blank DB to a verified in-game result. Full file: [11-gameobjects-walkthrough.sql](files/11-gameobjects-walkthrough.sql).

**Step 0 — the lock (DBC, do this first).** A lock lives in `Lock.dbc`, not SQL. In WDBX add one row:

| Field | Value | Why |
|---|---|---|
| `ID` | `6100` | the lockId we'll put in the chest's `Data0` |
| `Type[0]` | `2` | slot 0 is a **skill** lock |
| `Index[0]` | `1` | skill id `1` = **Lockpicking** |
| `Skill[0]` | `150` | required skill **value** |

Ship `Lock.dbc` in **both** `patch-Z.MPQ` (client) **and** the server `dbc/` folder, then restart the
worldserver and relaunch the client. (Skip step 0 and use `Data0 = 0` if you just want an open chest.)

**Step 1 — the blueprint.** A type-3 chest pointing at lock `6100`, loot `900320`, restocking every 600s:

```sql
DELETE FROM gameobject_template WHERE entry = 900320;
INSERT INTO gameobject_template
  (entry, type, displayId, name, IconName, castBarCaption, faction, flags, size,
   Data0, Data1, Data2, Data3)
VALUES
  (900320, 3, 259, 'The Cheeky Reliquary', 'Pick Lock', 'Picking the Lock', 0, 0, 1.5,
   6100,     -- Data0 lockId  : needs lockpicking 150 (Lock.dbc 6100)
   900320,   -- Data1 lootId  : roll gameobject_loot_template 900320
   600,      -- Data2 restock : refills 10 min after emptied
   0);       -- Data3 consumable: 0 = stays in world
```

**Step 2 — its loot.** Same columns/rules as `creature_loot_template` ([Vendors & Loot](#07-vendors-loot)):

```sql
DELETE FROM gameobject_loot_template WHERE entry = 900320;
INSERT INTO gameobject_loot_template (entry, item, Chance, GroupId, MinCount, MaxCount) VALUES
  (900320, 90000, 100, 0, 1, 1),   -- always: the custom Blade
  (900320,  4291,  60, 0, 2, 4),   -- 60%: silken thread x2-4
  (900320, 21841,  25, 0, 1, 1),   -- 25%: netherweave cloth
  (900320, 49908,   2, 0, 1, 1);   -- 2%: jackpot reagent
```

**Step 3 — (optional) wire it into a quest.** Negative `RequiredNpcOrGo` = GameObject:

```sql
UPDATE quest_template
   SET RequiredNpcOrGo1 = -900320, RequiredNpcOrGoCount1 = 1
 WHERE ID = 900320;            -- the quest must already exist (see Story & Quests)
```

**Step 4 — apply and spawn (live, no restart):**

```
.reload gameobject_template
.reload gameobject_loot_template
.reload quest_template            -- only if you did step 3
.gobject add 900320               -- spawns where you stand, facing you
```

**Expected in-game result, in order:**

1. Hover the chest → the cursor shows the **"Pick Lock"** verb (the lock is active).
2. A rogue **under** lockpicking 150 (or any non-rogue) gets **"Requires Lock Picking (150)"** and can't open it.
3. A rogue **at 150+** sees a cast bar reading **"Picking the Lock"**, then the loot window opens.
4. The loot window **always** has the custom Blade; thread/cloth/jackpot roll on their chances.
5. (step 3) the quest objective **"Loot 1 Reliquary"** ticks to **1/1**.
6. Wait ~10 minutes → the chest **restocks** and is lootable again (because `Data2 = 600`).

> 💡 To make it an **open** chest instead, set `Data0 = 0` and skip step 0 entirely — every player can loot
> it once. To make it **vanish** after the first loot, set `Data3 = 1` (consumable) instead of restocking.

> 📸 *Screenshot slot: the "Picking the Lock" cast bar over the Reliquary, then the loot window with the custom Blade → save as assets/shots/11-gameobjects-walkthrough.png*

---

## The `gameobject` (spawn) table — column reference

A `gameobject` row is **one placed instance** of a template in the world. Columns:

| Column | What it does | Why / example |
|---|---|---|
| `guid` | unique spawn ID | `NULL` lets the DB auto-assign; set it explicitly if a script targets this exact spawn |
| `id` | the `gameobject_template.entry` to place | `900300` |
| `map` | map ID | `0` = Eastern Kingdoms, `1` = Kalimdor, `530` = Outland, `571` = Northrend |
| `zoneId` / `areaId` | zone/area cache | usually `0` (the core resolves it); set for performance/phasing edge cases |
| `spawnMask` | which difficulties it spawns in | `1` = normal; bitmask for heroic/raid sizes |
| `phaseMask` | which [phase](#13-phasing-conditions) sees it | `1` = default/everyone; combine bits for phased props |
| `position_x/y/z` | world coordinates | get exact values by standing there and typing `.gps` |
| `orientation` | facing, in **radians** (0–6.283) | which way it points; `.gps` prints this too |
| `rotation0..3` | quaternion for tilt/roll | leave `0,0,0,0` for upright; `.gobject add` computes proper values |
| `spawntimesecs` | respawn delay after use/loot | `300` = 5 min; `0` = doesn't respawn (set per spawn, not per template) |
| `animprogress` | initial animation state | usually `0` (or `100` for "fully built" destructibles) |
| `state` | initial GO state | `1` = ready/closed, `0` = active/open — see the enum below |
| `ScriptName` *(spawn-level)* | a C++ script for *this spawn only* | rare; usually set on the template instead |

> **`state` / GO-state enum** (the same values `SetGoState(n)` takes in Eluna and that
> `.gobject activate` toggles). It controls a door's open/closed *and* whether a chest looks lootable:
>
> | Value | Name | Means |
> |---|---|---|
> | `0` | `GO_STATE_ACTIVE` | door **open**, lever **pulled**, chest sparkling/lootable |
> | `1` | `GO_STATE_READY` | door **closed**, lever **up**, chest sealed (the usual default) |
> | `2` | `GO_STATE_ACTIVE_ALTERNATIVE` | second "open" pose some models have (e.g. a door that opens the other way) |
>
> Don't confuse `state` (open/closed pose) with `flags` (the `0x02` LOCKED bit). A door can be `state = 1`
> (closed) **and** unlocked, or `state = 0` (open) but flagged NOT_SELECTABLE.

> ⚠️ **New `gameobject` rows are read at worldserver startup.** Inserting a spawn row by hand and then
> `.reload`-ing does **not** make it appear — restart the worldserver, or just use `.gobject add` in-game,
> which both inserts the row *and* spawns it live. Use `.gobject add <entry>` for placement, `.gobject move`
> / `.gobject turn` to nudge it, and `.gobject delete` (while targeting it) to remove a spawn.

### `gameobject_addon` — per-spawn overrides

When you need a single spawn to behave differently from its template (invisible until phased, a faction
flip, a non-default flag set) without making a whole new template, add a `gameobject_addon` row keyed by the
spawn's **`guid`**:

| Column | What it does | Why / example |
|---|---|---|
| `guid` | the `gameobject.guid` this addon applies to | links the override to one exact spawn |
| `parent_rotation0..3` | quaternion relative to a transport parent | for GOs riding a moving transport/elevator; leave `0,0,0,1` otherwise |
| `invisibilityType` | invisibility-detection group | `0` = visible to all; non-zero pairs with `invisibilityValue` for "GM/phase-only" props |
| `invisibilityValue` | strength of that invisibility | how much detection is needed to see it |
| `WorldEffectID` *(AC)* | a world-effect aura on the GO | rarely used |
| `AIAnimKitID` *(AC)* | an idle anim kit | rarely used |

> 💡 On **TrinityCore** the same table exists but the invisibility columns may be named `invisibilityType` /
> `invisibilityValue` exactly as above on recent revs; very old TC builds lack the addon table entirely —
> use `flags` on the template instead.

---

## Custom models — `GameObjectDisplayInfo.dbc`

`displayId` is a row in **`GameObjectDisplayInfo.dbc`**, which points at the actual `.m2` (small props) or
`.wmo` (buildings) model file. To use a **custom** model:

1. Build your model into the client patch MPQ and the server's `dbc/` (the same client-MPQ + server-DBC
   delivery pattern from [Textures](#02-texture) and [Items](#03-item)).
2. Add a **new `GameObjectDisplayInfo.dbc` row** whose `ModelName` column is the path to your `.m2`/`.wmo`.
3. Put that new row's **id** in your template's `displayId`.

| `GameObjectDisplayInfo.dbc` column | What it does |
|---|---|
| `ID` | the `displayId` you reference in `gameobject_template` |
| `ModelName` | path to the `.m2`/`.wmo` inside the MPQ (e.g. `World\generic\...\mychest.m2`) |
| `Sound[0..9]` | optional sound IDs for open/close/use |
| `GeoBox*` | bounding box used for click/collision (auto from the model usually) |

> 💡 **Shortcut:** for a quick result, **reuse an existing `displayId`** (like `259` for a wooden chest)
> and skip the DBC work entirely — you only need a custom DBC row when you have a genuinely new model.

---

## Quest objects — clickable props for quests

There are two clean ways to make a GameObject part of a quest:

1. **"Click N of these" objective.** In the quest's `quest_template`, set a `RequiredNpcOrGo` slot to the
   **negative** of the GO entry, and `RequiredNpcOrGoCount` to how many. **Negative = GameObject, positive =
   creature** — the sign is how the engine tells them apart. Example: objective "Disarm 4 traps (GO 900310)"
   → `RequiredNpcOrGo1 = -900310`, `RequiredNpcOrGoCount1 = 4`.

2. **A GO that starts/ends a quest.** Use `gameobject_queststarter` and `gameobject_questender` to bind a
   quest's start "!" and turn-in "?" to a GameObject (a notice board, a glowing rune).

| Table | What it does | Why / example |
|---|---|---|
| `gameobject_queststarter` | this GO offers the quest (shows "!") | a rune that begins a questline |
| `gameobject_questender` | this GO accepts the turn-in (shows "?") | drop an artifact into a brazier |
| `gameobject_questitem` | items granted when the GO is used for a quest | a herb node that gives the quest reagent |
| `quest_template.RequiredNpcOrGo*` (negative) | "use/click N of this GO" objective | clicking levers, disarming traps |

> ⚠️ For a quest GO to be clickable, it's usually a **type 10 GOOBER** (the generic "click to use" type)
> with its `Data1` set to the questId it advances, or a type 3 CHEST whose loot has `QuestRequired = 1`.
> A plain type 5 GENERIC won't respond to a use-click. See [Story & Quests](#06-story) for the quest side.

---

## Special cases worth knowing

- **Teleporters / portals (type 22 SPELLCASTER):** set `Data0` to a teleport spell and clicking casts it —
  the *server-authoritative* way (the spell decides the destination). Or use the Eluna `Teleport` shown
  above. Either way, validate eligibility server-side (see [Security](#33-security)) — never teleport on a
  trusted client message.
- **Chairs (type 7):** `Data0` = number of seat slots; players right-click to sit. Great for taverns.
- **Spell-focus (type 8):** the invisible node that makes "requires an anvil/forge nearby" work — pair it
  with a forge model GO of type 5 GENERIC for the visual. This is the backbone of crafting stations in
  [Professions](#24-professions).
- **Fishing holes (type 25):** like a chest but for open water; `Data1` = its loot table, `Data4` = how many
  catches before it moves. This is how custom fishing zones get unique fish (see [Professions](#24-professions)).
- **Destructible buildings (type 33):** have **health** and react to damage — `ON_DAMAGED`/`ON_DESTROYED`
  events, the `destructible_hierarchy` table for multi-stage walls. The basis of Wintergrasp-style siege.
- **Transports (type 11 stationary / 15 moving):** elevators and boats. Moving transports get an entry in
  the `transports` table and a path; covered in [Transports & Vehicles](#25-transports-vehicles).
- **Spawn pools (`pool_gameobject`):** to make treasure feel rare, put several chest spawns in a pool so
  only a random subset exists at any time.

---

## AzerothCore vs TrinityCore — the GameObject differences that bite

Both cores share the same client DBCs and the same `type`/`Data` model, so 95% of this lesson is identical.
The places they actually differ:

| Area | AzerothCore | TrinityCore |
|---|---|---|
| World DB name | `acore_world` | `world` |
| Spawn coord columns | `position_x/y/z`, `orientation` | same names on 3.3.5 branch (older TC forks used `posX`…) |
| Loot `Reference` column | `Reference` (capital R) | `Reference` — but some TC tools call it `reference`; match your schema's case |
| Quest items granted by a GO | `gameobject_questitem` | `gameobject_questitem` (same; both moved off the old `quest_template` data fields) |
| GM command prefix | `.gobject add/move/turn/delete/info/activate` | identical; TC also accepts the short `.gob` |
| SmartAI "activate door" | event `70` → action `102 ACTIVATE_GAMEOBJECT` (param1 `0`=GO_USE) | same action id; some TC revs prefer `SET_GO_STATE` — see your core's `SmartScripts` enum |
| Restock fields on chests | `Data2` restock + optional `Data4` | same; behaviour identical |
| `gameobject_addon` | present, with invisibility + `WorldEffectID`/`AIAnimKitID` | present on modern TC; **absent on very old TC** (use template `flags`) |
| Build/verify column | `VerifiedBuild` written `12340` | `VerifiedBuild` (same) |

> 💡 **Rule of thumb:** the *client-side* parts (DBCs, models, `type`/`Data` meaning, GO-state enum, Eluna
> method names and event ids) are byte-identical between the cores because they're driven by the 3.3.5
> client. Divergence is confined to **server-side SQL column case, a couple of SmartAI action numbers, and
> the world DB name**. When a script behaves differently across cores, that's where to look first.

---

## Troubleshooting / if it didn't work

| Symptom | Likely cause | Fix |
|---|---|---|
| `.gobject add 900320` says "not found" | template row not loaded yet | `.reload gameobject_template`; confirm the `entry` exists with `SELECT * FROM gameobject_template WHERE entry=900320` |
| GO appears but **can't be clicked** at all | wrong `type` (e.g. `5 GENERIC`), or `flags` has `0x20` NOT_SELECTABLE | use a clickable type (`3`/`10`/`1`…); clear the NOT_SELECTABLE bit in `flags` |
| Chest opens but the **loot window is empty** | `Data1` lootId doesn't match a `gameobject_loot_template.entry`, or you didn't `.reload gameobject_loot_template` | set `Data1` to the loot entry (or `0` to use the same id), then reload the loot table |
| Loot has the random items but **not the guaranteed one** | the 100% item is in a `GroupId > 0` group competing with others | put guaranteed drops in `GroupId 0` with `Chance 100` |
| Locked chest opens for **everyone** | `Lock.dbc` row missing on the **server** `dbc/`, or `Data0` ≠ the lock `ID` | ship `Lock.dbc` server-side too; restart worldserver; match `Data0` to the lock id |
| Locked chest shows the right cursor but **nobody can open it** | `Lock.dbc` `Type`/`Index`/`Skill` wrong (e.g. `Type=1` item key with no key), or only on the client | set `Type[0]=2`, `Index[0]=1`, `Skill[0]=150` for a skill lock; ship the DBC on both sides |
| Edited a **spawn row** by hand, GO never appears | `gameobject` rows only load at **startup** | restart the worldserver, or delete the manual row and use `.gobject add` |
| Lever pulls but the **door doesn't open** | door out of range, wrong entry/GUID in the SmartAI target, or `AIName` not set | set `AIName='SmartGameObjectAI'` on the lever; keep door within `target_param2` yards; verify entries with `.gobject info` |
| Eluna `ON_USE` never fires | script not loaded, wrong entry, or you registered the creature event by mistake | check the worldserver log for the Lua load line; use `RegisterGameObjectEvent(entry, 14, fn)` (14 = ON_USE) |
| Door opens but **snaps shut instantly** | BUTTON `Data2` autoClose set low, or it's auto-resetting | set the door/lever autoClose (`Data2`) to `0`, or hold state via SmartAI/Eluna |
| GO is **tilted / sunk into the floor** | bad `rotation0..3` quaternion or wrong `position_z` | re-place with `.gobject add` (it computes rotation); nudge with `.gobject move`/`.gobject turn` |
| Custom model shows a **red box / question mark** | `GameObjectDisplayInfo.dbc` row missing client-side, or `ModelName` path wrong | ship the DBC + model in the client MPQ; copy the path backslash-for-backslash; restart the client |
| Quest objective **won't tick** when you loot/click | `RequiredNpcOrGo` is **positive** (creature) instead of negative, or count is `0` | use the **negative** GO entry and set `RequiredNpcOrGoCount`; `.reload quest_template` |
| Chest never **restocks** | `Data2` restock is `0` (one-per-player) or `Data3` consumable is `1` | set `Data2` to a positive seconds value and `Data3 = 0` |

---

## Common mistakes & gotchas

- **`.reload` vs restart.** `gameobject_template`, `gameobject_loot_template`, `smart_scripts`, and
  `quest_template` all `.reload` live. **New rows in the `gameobject` (spawn) table load only at worldserver
  startup** — that's why `.gobject add` (which spawns live) is the everyday placement tool.
- **DBC needs both sides.** `Lock.dbc` and `GameObjectDisplayInfo.dbc` are client files. The **client** draws
  the cursor/model; the **server** also needs `Lock.dbc` in its `dbc/` to validate the skill. Ship both and
  restart both.
- **`type` decides `Data` meaning.** A `Data1` that's a **lootId** on a chest (type 3) is a **questId** on a
  goober (type 10). Never copy `Data` columns between objects of different types.
- **`AIName` must be `'SmartGameObjectAI'`** for GO SmartAI — not `'SmartAI'` (that's creatures). Forget it
  and the `smart_scripts` rows silently never run.
- **`source_type = 1`** for a GO SmartAI row. `0` is a creature script; using `0` on a GO does nothing.
- **Negative vs positive everywhere.** Negative `entryorguid` = "this exact spawn (GUID)"; positive = "every
  spawn of this entry". Negative `RequiredNpcOrGo` = GameObject; positive = creature.
- **`flags` is a bitmask, `state` is a value.** Don't put `2` in `flags` thinking you set the open state —
  `flags 0x02` is LOCKED; the open/closed pose is the `state` column / `SetGoState`.
- **`size`, `faction`, `displayId` are unsigned** — never write a negative. A negative `size` corrupts the model.
- **Custom-id range.** Keep custom `gameobject_template.entry` and `gameobject_loot_template.entry` in a
  reserved band (e.g. `≥ 900000`) and custom `displayId`/`Lock.dbc` ids above Blizzard's range so a core
  update or client patch never collides.
- **`lockId 0` is not the same as "no lock visually".** A `0` lockId means click-and-go; to *show* a padlock
  without a real skill requirement you'd use the `flags 0x02` LOCKED bit instead.
- **`Chance 0` means "fill the group", not "never".** Same loot rules as creatures — a `0` chance row is a
  guaranteed group filler, not a disabled drop. Use a real percentage (or `100`) for guaranteed items.
- **Two GOs of the same entry confuse per-spawn scripts.** If two levers share entry `900301` and your
  SmartAI is keyed by **entry** (positive), both fire. Key it by **`-GUID`** to target one.

---

## FAQ

**Q: Do I need a restart to place a GameObject, or can I do it live?**
A: Live. `.gobject add <entry>` inserts the `gameobject` spawn row **and** spawns it immediately. You only
need a restart if you hand-write a row into the `gameobject` table, because those load at worldserver startup.

**Q: My chest opens but the loot window is empty — what did I miss?**
A: `Data1` (the lootId) must equal a `gameobject_loot_template.entry`. Either set `Data1` to that entry, or
set it to `0` to use a loot row with the same id as the chest entry — then `.reload gameobject_loot_template`.

**Q: Why does my locked chest open for everyone?**
A: Almost always because `Lock.dbc` is only in the client MPQ, not the server `dbc/` folder. The server
validates the skill from *its* copy of `Lock.dbc`; without it the lock is ignored. Ship the DBC on both
sides, restart the worldserver, and confirm the chest's `Data0` equals the lock `ID`.

**Q: SmartAI or Eluna for an interactive GO — which should I use?**
A: SmartAI for simple, data-only logic (lever opens door, click advances quest) — it's `.reload`-able and
needs no script files. Eluna when you want loops, counters, conditionals, or to call methods like `Teleport`.
Both use the same `type`/`Data` model; pick per object. See [SmartAI](#08-smartai) and [Lua/Eluna](#05-lua).

**Q: How do I get exact coordinates for a manual spawn row?**
A: Stand exactly where you want it, face the right way, and type `.gps` — it prints `x y z orientation map
area`. Copy those into the `gameobject` row. Easier still, just `.gobject add` and let the core compute the
position *and* the rotation quaternion for you.

**Q: Can two players loot the same chest, or is it one-per-chest?**
A: Depends on `Data2`/`Data3`. Default (`Data2 = 0`, `Data3 = 0`) is **once per player** — each player who
clicks gets their own roll, and it never despawns. `Data3 = 1` makes it **consumable** (despawns after the
first loot). A positive `Data2` makes it **restock** that many seconds after being emptied.

**Q: What's the difference between `state`, `flags`, and `Data0` on a door?**
A: `state` is the open/closed **pose** (`0` open, `1` closed). `flags` is a **bitmask** of behaviours
(`0x02` LOCKED, `0x20` NOT_SELECTABLE…). `Data0` on a DOOR is **startOpen** (which `state` it boots into).
They're three independent things — see the GO-state enum and the `flags` row above.

**Q: My custom model is a red box — is that a server or client problem?**
A: Client. The model and the `GameObjectDisplayInfo.dbc` row both live in the client patch MPQ; a red box /
question mark means the `ModelName` path is wrong or the file/DBC row isn't in the MPQ. Fix the path
(backslashes, exact case), re-pack, and restart the client. The server never reads the model.

---

## Tools

| Tool | Use |
|---|---|
| **Keira3** | web DB editor with a labelled `gameobject_template` + loot editor; the fastest way to build a GO |
| **`.gps`** (in-game) | prints exact `x y z orientation map area` where you stand — copy into the spawn row |
| **`.gobject add / move / turn / delete / info`** | place, nudge, and inspect spawns live without restarts |
| **`.gobject activate`** | toggle a targeted GO's state to test doors/levers |
| **HeidiSQL / MySQL Workbench** | run the `.sql` files and inspect tables directly |
| **WoW Model Viewer / Ladik's MPQ Editor** | preview `.m2`/`.wmo` models and find a good `displayId`/path |
| **DBC editors (WDBX, MyDBCEditor)** | add `GameObjectDisplayInfo.dbc` / `Lock.dbc` rows for custom models/locks |

---

## Things to try
- **A locked chest** — add a `Lock.dbc` row requiring lockpicking 150, set the chest's `Data0` to that
  lockId, and confirm only a rogue (or a skeleton key) can open it.
- **A two-lever puzzle door** — two levers that must both be pulled; use SmartAI `event_flags` or an Eluna
  counter to open the door only when both are active.
- **A respawning herb node** — a type 3 chest with `Data2` (restock) set, loot it, and watch it refill on the
  timer instead of vanishing.
- **A custom-model shrine** — add a `GameObjectDisplayInfo.dbc` row pointing at a borrowed `.m2`, give it a
  type 22 SPELLCASTER buff spell, and make it a clickable city shrine.
- **A quest "disarm the traps" objective** — type 10 goobers + a quest with `RequiredNpcOrGo = -entry`.
- **A teleporter network** — several type 22 portals whose Eluna `Teleport` destinations form a loop.

---

## Your GameObject checklist
- [ ] `gameobject_template` row created with the correct **`type`** and a real `displayId`
- [ ] The right **`Data` fields** filled *for that type* (lootId/lockId/spell/quest) — not copied from a different type
- [ ] Loot defined in `gameobject_loot_template` if it's a chest/fishing hole
- [ ] `.reload gameobject_template` (+ `gameobject_loot_template`) run, **or** restart for new spawns
- [ ] Spawned via `.gobject add` (live) or a `gameobject` row + restart, at coords from `.gps`
- [ ] Interactivity wired: SmartAI (`source_type 1`, `AIName='SmartGameObjectAI'`) **or** Eluna `ON_USE (14)` **or** quest link
- [ ] Quest GOs use **negative** `RequiredNpcOrGo`, or `gameobject_queststarter`/`questender`
- [ ] Any teleport/reward validated **server-side** (never trust the client)
- [ ] Verified in-game: clicked it, it did the thing, loot/door/teleport works, respawn timer behaves

---

## ✅ You learned
- A GameObject is a **`gameobject_template`** blueprint (a **`type`**, a `displayId` model, and 24
  type-specific `Data` fields), spawned via the **`gameobject`** table or **`.gobject add`**.
- The **full list of GO types** (0 DOOR, 1 BUTTON, 3 CHEST, 5 GENERIC, 6 TRAP, 7 CHAIR, 8 SPELL_FOCUS,
  9 TEXT, 10 GOOBER, 18 RITUAL, 22 SPELLCASTER, 25 FISHINGHOLE, 33 DESTRUCTIBLE_BUILDING, …) and what each does.
- Every **template, spawn, and loot column**, and which **`Data`** fields matter per type.
- Custom models via **`GameObjectDisplayInfo.dbc`**, locks via **`Lock.dbc`**.
- Three ways to make a GO interactive — **SmartAI** (`source_type 1`), **Eluna** (`RegisterGameObjectEvent`,
  `14 = ON_USE`), and **quest links** (negative `RequiredNpcOrGo`) — with worked chest and lever→door examples.
- The **tools** and the AzerothCore-vs-TrinityCore notes you need to verify it all.

Next: [Dungeons, Instances & Boss Encounters](#12-dungeons-bosses) — assemble props, creatures, and AI into a real fight.
