<!-- pass2-complete -->
# Phasing & Conditions

Two systems turn a static, shared world into one that feels **alive and personal**. **Phasing** lets
different players stand on the exact same coordinates and see *different versions* of the place — a burning
village for one, a rebuilt town for another. **Conditions** are a universal, no-code gate that shows or hides
almost anything — a gossip line, a vendor item, a quest, a loot drop — based on who the player is and what
they've done. Together they are the engine behind every "the world changed because of *you*" moment in WoW,
from the Death Knight starting zone to Wrathgate. This lesson is the *complete* reference: every column, every
useful SourceType and ConditionType id, how to apply each, how to **verify** it worked, and the mistakes that
will eat an afternoon if nobody warns you.

⬇ Downloadable examples: [13-phasing-conditions-living-village.sql](files/13-phasing-conditions-living-village.sql) ·
[13-phasing-conditions-progression.lua](files/13-phasing-conditions-progression.lua)

![Phasing and conditions: the same coordinates hold two spawn sets (burning = phase 1, rebuilt = phase 2); a player's phaseMask picks which they see, while the conditions table gates gossip and vendor items on quest and reputation state](assets/13-phasing-conditions.svg)

> **The core idea:** the world is *not* one shared scene. Every creature and gameobject carries a **phaseMask**
> (a bitmask), and a player only sees a spawn if their own phaseMask **shares a bit** with it. Layer the
> **conditions** table on top — a single table that gates gossip, quests, vendors, loot, spells and SmartAI on
> player state — and you can script a zone that progresses chapter by chapter, per player, with almost no C++.

> 💡 Read [Eluna Scripting Basics](#05-lua), [Story & Quest Design](#06-story) and [Vendors & Loot](#07-vendors-loot)
> first — phasing is the *delivery* mechanism for the stories you build there, and conditions are how you wire
> gates onto the gossip, quests and vendors those lessons create.

> ⚠️ **Core difference up front.** This 3.3.5 `phaseMask` system is the simple WotLK-era bitmask. Both
> **AzerothCore** and **TrinityCore** 3.3.5 use it identically. The richer retail "phase **terrain**" / `phase_*`
> tables and `PhaseId`/`PhaseGroup` from Cataclysm+ do **not** exist here — don't copy retail phasing guides.
> The `conditions` table is shared by both cores with the same schema; tiny id differences are flagged below.

---

## Phasing — how it actually works

Open the `creature` and `gameobject` tables (these are the **spawn** tables — one row per placed instance,
keyed by `guid`, not the `*_template` tables). Each row has a **`phaseMask`** column. The rule the server
applies for *every* player, *every* frame:

> A player sees a spawn **only if** `(player.phaseMask & spawn.phaseMask) != 0` — i.e. they share at least one
> bit. The default phaseMask for both players and spawns is **`1`** (phase 1), so by default everyone sees
> everything and the system is invisible.

Because it's a **bitmask**, "phase number" really means "which bit":

| phaseMask value | Bit | Means | Use it for |
|---|---|---|---|
| `1` | bit 0 | Phase 1 (the default world) | the base/"before" state everyone starts in |
| `2` | bit 1 | Phase 2 | the "after"/aftermath version of a scene |
| `4` | bit 2 | Phase 3 | a third layer (e.g. a side-quest reveal) |
| `8` | bit 3 | Phase 4 | another independent layer |
| `16`, `32`, `64`, … | bits 4–31 | Phases 5–32 | up to 32 independent phases |
| `3` (= 1+2) | bits 0 and 1 | "both phase 1 **and** 2" | a spawn that must appear in *both* scenes (a road sign, a wall) |
| `0` | none | seen by **no one** | effectively despawn it without deleting the row |
| `65535` / `4294967295` | many | "all phases" | a spawn that should always be visible regardless of player phase |

> 💡 To make one spawn visible in several phases, **add** the bit values: a sign visible in phases 1, 2 and 3
> gets `phaseMask = 7` (1+2+4). To put a *player* into several phases at once, set their mask to the OR of the
> bits — they'll then see every spawn that shares any of those bits.

### Static phasing — two scenes, one place

The classic pattern: spawn **two complete versions** of an area standing on the same coordinates, then give
each version a different phaseMask. The disaster scene gets phase 1; the rebuilt scene gets phase 2.

```sql
-- the "before" village (burning) only in phase 1
UPDATE creature   SET phaseMask = 1 WHERE guid IN (700101, 700102, 700103);  -- panicked villagers + fire boss
UPDATE gameobject SET phaseMask = 1 WHERE guid IN (700201, 700202);          -- smoke / fire effects
-- the "after" village (rebuilt) only in phase 2
UPDATE creature   SET phaseMask = 2 WHERE guid IN (700111, 700112, 700113);  -- calm villagers + grateful mayor
UPDATE gameobject SET phaseMask = 2 WHERE guid IN (700211, 700212);          -- repaired buildings / banner
```

A player in phase 1 sees the fire; a player in phase 2 sees the rebuilt town — **same coordinates, different
world.** Nobody sees both, so the two crowds never visually collide.

> ⚠️ **phaseMask changes on a spawn need a fresh spawn to show.** Editing the `creature`/`gameobject` table
> does **not** retroactively re-phase a creature that's already loaded. After the `UPDATE`, either restart the
> worldserver, or use `.respawn` / re-run `.npc add` for that spawn. `.reload` does **not** cover spawn tables.

### Static phasing via the helper tables (optional)

You don't have to hand-edit `phaseMask` on each row. Two helper tables exist:

| Table | What it does | Why / example |
|---|---|---|
| `game_event_creature` / `game_event_gameobject` | tie a spawn's existence to a [world event](#06-story) | seasonal scenes appear only during an event, no phasing needed |
| `pool_*` tables | randomise which of a set of spawns is active | rotate which "version" appears, not strictly phasing |

For most story work, plain `phaseMask` is the right tool; the helpers are for time-based or random variation
rather than per-player state.

### Dynamic phasing — move a player between phases (Eluna)

Static phasing decides *what exists in each phase*. To advance a player's **story**, you change **their**
phaseMask at runtime with [Eluna](#05-lua). The moment they finish the questline, flip them:

```lua
local QUEST = 800012
RegisterPlayerEvent(8, function(event, player, quest)   -- 8 = ON_QUEST_COMPLETE (turn-in)
    if quest == QUEST then
        player:SetPhaseMask(2, true)    -- 2nd arg true = refresh visibility immediately
        player:SendBroadcastMessage("The village rises from the ashes...")
    end
end)
```

The relevant Eluna calls:

| Eluna method | What it does | Why / example |
|---|---|---|
| `player:SetPhaseMask(mask, update)` | put the player into phase(s) `mask`; `update=true` refreshes what they see now | the core of dynamic phasing — call it on quest turn-in |
| `player:GetPhaseMask()` | read the player's current mask | verify a phase change; branch on current chapter |
| `creature:SetPhaseMask(mask, update)` | re-phase a *creature* at runtime | hide/reveal a summoned NPC for a cinematic |
| `gameobject:SetPhaseMask(mask, update)` | re-phase a gameobject at runtime | swap a door/effect mid-script |

> ⚠️ **`SetPhaseMask` is NOT saved to the database** on a stock 3.3.5 core — it lives only in memory. Relog and
> the player snaps back to phaseMask 1, sees the burning village again, and your story breaks.

### Persisting a phase across logins

Because the phase isn't saved, **re-derive it on login** from something that *is* saved — usually the player's
quest state. This is the clean, DB-free pattern (full version in the [companion .lua](files/13-phasing-conditions-progression.lua)):

```lua
local QUEST_REBUILD = 800012
local QUEST_STATUS_REWARDED = 3

RegisterPlayerEvent(3, function(event, player)          -- 3 = ON_LOGIN
    local want = (player:GetQuestStatus(QUEST_REBUILD) == QUEST_STATUS_REWARDED) and 2 or 1
    if player:GetPhaseMask() ~= want then
        player:SetPhaseMask(want, true)
    end
end)
```

Alternative persistence approaches, by trade-off:

| Approach | Persists? | When to use |
|---|---|---|
| Re-derive from quest status on `ON_LOGIN` (above) | yes | the default — quest state is already saved, zero extra storage |
| Store a flag in a **custom DB table** keyed by `player:GetGUIDLow()` | yes | phase doesn't map cleanly to one quest (e.g. event participation) |
| `SmartAI` `ACTION 22` event-phase | n/a (that's *script* phase, not world phase) | sequencing a single creature's fight — **different concept**, see below |
| Set `phaseMask` directly on the player's `characters` row | yes | rarely needed; brittle — prefer deriving from state |

> 💡 **"Script phase" vs "world phase" — don't confuse them.** [SmartAI](#08-smartai)'s `event_phase_mask`
> (set with `ACTION 22 = SET_EVENT_PHASE`) controls which of a single creature's script lines are active during
> its fight. The `phaseMask` in this lesson controls who can *see* a spawn in the world. Same word, unrelated
> systems.

> 📸 *Screenshot slot: two side-by-side captures of the same village coordinates — phase 1 burning vs phase 2 rebuilt -> save as assets/shots/13-phasing-conditions-before-after.png*

---

## Conditions — the universal gate

The `conditions` table answers one question for almost every interactive system in the game: **"only apply X
if Y is true."** It needs no code. One row says: *for this thing (the **source**), require this **test**.* If
the test fails for a given player, the game silently hides or disables the thing for that player.

### The row, column by column

| Column | What it holds | Notes |
|---|---|---|
| `SourceTypeOrReferenceId` | **WHAT** is being gated (the SourceType id) — gossip, vendor, loot… | positive = a SourceType (table below); negative = a reference to `conditions` rows grouped under `SourceGroup = -id` (reusable condition sets) |
| `SourceGroup` | **WHICH group** within that type | meaning depends on SourceType: a gossip_menu_id, a loot table id, a spell id… (see per-type table) |
| `SourceEntry` | **WHICH entry** within the group | the gossip option index, the item id, the creature id… (per-type) |
| `SourceId` | extra disambiguator for a few types | usually `0` |
| `ElseGroup` | OR-grouping | rows with the **same** ElseGroup are **AND**ed together; **different** ElseGroups are **OR**ed. This is how you build "(A and B) or C" |
| `ConditionTypeOrReference` | **THE TEST** (the ConditionType id) | positive = a ConditionType (table below); negative = reference another condition set |
| `ConditionTarget` | who the test runs against | `0` = the player (default); some types allow `1` = the target/invoker |
| `ConditionValue1` | first test argument | meaning per ConditionType (e.g. quest id, item id, faction id) |
| `ConditionValue2` | second argument | e.g. item count, reputation-rank bitmask |
| `ConditionValue3` | third argument | rarely used; per type |
| `NegativeCondition` | `0` normal, `1` invert | `1` turns "if quest done" into "if quest **not** done" |
| `ErrorType` / `ErrorTextId` | optional client error shown when blocked (mostly spell sources) | e.g. "You are not worthy." |
| `ScriptName` | optional C++ hook | advanced; leave blank for data-only gates |
| `Comment` | free text | **always fill this in** — future-you will thank you |

> 💡 **AND / OR in one sentence:** same `SourceType`+`SourceGroup`+`SourceEntry`, **same** `ElseGroup` = all
> must pass (AND). Same source, **different** `ElseGroup` values = any group passing is enough (OR). Inside a
> group, every row ANDs.

### SourceType — what you can gate (full reference)

`SourceTypeOrReferenceId` selects which game system the row applies to. The complete 3.3.5 list (AzerothCore /
TrinityCore agree on these unless noted), with what `SourceGroup`/`SourceEntry` mean for each:

| Id | SourceType | SourceGroup means | SourceEntry means | Gate this when… |
|---|---|---|---|---|
| `0` | NONE | — | — | reserved/placeholder — never used directly in data |
| `1` | CREATURE_LOOT_TEMPLATE | loot table id (= creature `lootid`) | item id | a corpse drop should require state (e.g. only quest-takers get the drop) |
| `2` | DISENCHANT_LOOT_TEMPLATE | loot id | item id | restrict disenchant results |
| `3` | FISHING_LOOT_TEMPLATE | zone/area loot id | item id | special catch only in an event |
| `4` | GAMEOBJECT_LOOT_TEMPLATE | loot id | item id | chest contents gated on state |
| `5` | ITEM_LOOT_TEMPLATE | loot id | item id | a container item yields more if conditions met |
| `6` | MAIL_LOOT_TEMPLATE | loot id | item id | mailed-item loot gating |
| `7` | PICKPOCKETING_LOOT_TEMPLATE | loot id | item id | rogue pickpocket special drop |
| `8` | PROSPECTING_LOOT_TEMPLATE | loot id | item id | gate a prospecting (jewelcrafting) result |
| `9` | REFERENCE_LOOT_TEMPLATE | reference loot id | item id | gate a shared/referenced loot set |
| `10` | SKINNING_LOOT_TEMPLATE | loot id | item id | skinning special drop |
| `11` | SPELL_LOOT_TEMPLATE | loot id | item id | spell-created loot gating |
| `12` | SPELL_IMPLICIT_TARGET | spell id | effect index | restrict who/what a spell effect can hit |
| `13` | CREATURE_TEMPLATE_VEHICLE | creature entry | seat id | gate vehicle boarding |
| `14` | SPELL | spell id | `0` | block *casting* a spell unless conditions pass (uses `ErrorTextId`) |
| `15` | **GOSSIP_MENU** | gossip_menu_id | text id | show/hide a whole gossip **menu/text** branch |
| `16` | **GOSSIP_MENU_OPTION** | gossip_menu_id | gossip option **index** | show/hide a single gossip **option** — the most-used type |
| `17` | SPELL_CLICK_EVENT | creature entry | spell id (the click spell) | gate "click this NPC to cast" interactions |
| `18` | **SMART_EVENT** | entryorguid of the script | `source_type<<24 | id` of the smart_scripts row | add an extra requirement to a [SmartAI](#08-smartai) line |
| `19` | **NPC_VENDOR** | vendor creature **entry** | item id sold | show/hide a vendor item per player (rep, quest, level…) |
| `20` | SPELL_PROC | spell id | `0` | gate a proc trigger |
| `25` | GOSSIP_MENU_ITEMS *(TC alias)* | gossip_menu_id | option index | on some TrinityCore builds the option-level type is exposed under a different label — confirm the numeric id on your build |
| `21` | TERRAIN_SWAP *(map id)* | map id | terrain swap id | (limited on 3.3.5) gate map terrain swaps |
| `22` | PHASE | map/zone id | phase id | conditional phasing helper (limited use on 3.3.5 — most phasing here is `phaseMask`) |
| `23` | GRAPHATTACHED_OBJECT / GOSSIP_CONDITION | (build-specific) | (build-specific) | rarely used on 3.3.5 |
| `24` | AREATRIGGER (TC) | areatrigger id | `0` | gate an areatrigger's effect (TrinityCore numbering may differ) |

> ⚠️ The numbers above are stable for **gossip (15/16), vendor (19), loot (1, 4, etc.), spells (12/14) and
> SmartAI (18)** — the ones you'll actually use. The high ids (21–24) drift slightly between cores and builds
> and several are no-ops on 3.3.5. **Always confirm against your core's
> [conditions wiki](https://www.azerothcore.org/wiki/conditions) page before relying on an exotic one.**

> 💡 **Gossip gotcha:** older docs call the gossip-option type `15`. On current AzerothCore it's split:
> **`15` = whole menu/text**, **`16` = a single option**. The example .sql in this lesson uses `15` on the
> menu+option pair as many guides do; if an option won't hide, try SourceType **16** with the option index in
> `SourceEntry`. Check your build.

### ConditionType — the tests you can run (full reference)

`ConditionTypeOrReference` is the actual test. Here is the complete, usable 3.3.5 list with what each
`ConditionValue` means and a worked example:

| Id | ConditionType | Value1 | Value2 | Value3 | Tests / example |
|---|---|---|---|---|---|
| `1` | AURA | spell id | aura effect index (0) | — | player has this buff/debuff. *E.g. only show a portal to players with the "Blessing" aura.* |
| `2` | ITEM | item id | count | bank? (0/1) | player **owns** N of an item. *Gate a turn-in option on holding 5 Cinders.* |
| `3` | ITEM_EQUIPPED | item id | — | — | item is **equipped** (not just owned). *Reveal a vendor only if wearing the guild tabard.* |
| `4` | ZONEID | zone id | — | — | player is in this zone. *Disable a spell outside its zone.* |
| `5` | REPUTATION_RANK | faction id | rank **bitmask** | — | rep standing. Rank bits: Hated 1, Hostile 2, Unfriendly 4, Neutral 8, Friendly 16, Honored 32, Revered 64, Exalted 128. Sum for "this or higher". *Honored+ = 32+64+128 = 224.* |
| `6` | TEAM | 67 = Alliance, 469 = Horde | — | — | player's faction team. *Faction-specific gossip.* |
| `7` | SKILL | skill id | min skill value | — | has a profession at level N. *Gate a recipe vendor on Blacksmithing 300.* |
| `8` | **QUESTREWARDED** | quest id | — | — | quest was **turned in**. *Show the "what's next" option only after the quest is done.* |
| `9` | **QUESTTAKEN** | quest id | — | — | quest is **currently in the log** (accepted, not finished). *Show progress-only gossip.* |
| `10` | DRUNK | drunk state (0–3) | — | — | inebriation level. *Hidden bartender gossip when Smashed (3).* |
| `11` | WORLD_STATE | world state id | value | — | a server-wide world-state var equals value. *Gate on an event flag.* |
| `12` | ACTIVE_EVENT | game_event id | — | — | a [world event](#06-story) is **running**. *Seasonal vendor items.* |
| `13` | INSTANCE_INFO | instance data id | value/data | type | dungeon's saved data. *Gate a door on a boss being dead in [dungeon scripting](#12-dungeons-bosses).* |
| `14` | **QUEST_NONE** | quest id | — | — | player has **never** had the quest (not taken, not done). *Show the intro hook only to newcomers.* |
| `15` | CLASS | class **bitmask** | — | — | player's class. Bits: Warrior 1, Paladin 2, Hunter 4, Rogue 8, Priest 16, DK 32, Shaman 64, Mage 128, Warlock 256, Druid 1024. *Class-only trainer option.* |
| `16` | RACE | race **bitmask** | — | — | player's race (bit per race id). *Race-only flavour gossip.* |
| `17` | GENDER | 0 = male, 1 = female | — | — | character gender. *Cosmetic dialogue split.* |
| `18` | MAPID | map id | — | — | player is on this map. *Continent/instance gating.* |
| `19` | AREAID | area id | — | — | player is in this sub-area. *Finer than zone.* |
| `20` | ITEM_TARGET | (item-target flags) | — | — | conditions on a spell's item target. *Advanced spell gating.* |
| `21` | SPELL *(known)* | spell id | — | — | player **knows** the spell/ability. *Hide a trainer rank already learned.* |
| `22` | LEVEL | level | comparison op (0 =, 1 >, 2 <, 3 ≥? — check build) | — | level test. *Vendor item from level 70+.* |
| `23` | QUEST_COMPLETE | quest id | — | — | quest objectives **done but not yet turned in**. *Show the "I'm ready to report" option.* |
| `24` | NEAR_CREATURE | creature entry | distance (yards) | alive? | a creature is nearby. *Only when the guard is present.* |
| `25` | NEAR_GAMEOBJECT | gameobject entry | distance | — | a gameobject is nearby. *Require standing by the altar.* |
| `26` | OBJECT_ENTRY_GUID | type id | entry | guid | the source object is a specific entry/guid. *Disambiguate which NPC.* |
| `27` | TYPE_MASK | type mask | — | — | the source is of a type (player/creature/GO). *Filter spell targets by type.* |
| `28` | RELATION_TO | target index | relation type | — | relationship to another unit. *Friendly/hostile/in-party gating.* |
| `29` | REACTION_TO | target index | reaction bitmask | — | combat reaction toward a unit. *Hostile-only effects.* |
| `30` | DISTANCE_TO | target index | distance | comparison | range to a unit/object. *Proximity puzzle.* |
| `31` | ALIVE | — | — | — | player is alive. *Block a vendor while dead.* |
| `32` | HP_VAL | hp value | comparison op | — | absolute HP. *Heal gossip only when hurt.* |
| `33` | HP_PCT | hp % | comparison op | — | HP percentage. *Emergency rescue option below 25%.* |
| `34` | REALM_ACHIEVEMENT | achievement id | — | — | a realm-first achievement state. *Server milestone gating.* |
| `36` | TITLE | title id | — | — | player has the title. *Prestige-only access.* |
| `37` | SPAWNMASK | spawn mask | — | — | difficulty/spawn mask. *Heroic-only behaviour.* |
| `38` | UNIT_STATE | unit-state mask | — | — | a unit state flag is set. *Stunned/feared gating.* |
| `39` | CREATURE_TYPE | creature type id | — | — | the creature's type (beast/undead…). *Type-restricted effects.* |
| `40` | **SPELL** *(can-cast)* | spell id | effect index | — | source can/cannot learn or cast this spell. *Hide a trainer rank the player can't yet train.* |
| `41` | PHASEMASK | phase mask | — | — | player is currently in this **phaseMask** (share-a-bit). *Combine phasing with a condition — e.g. a gossip option that only shows to players already moved to phase 2.* |
| `42` | LEVEL *(alt build numbering)* | level | comparison op | — | on a few builds LEVEL lands here instead of 27/22 — **always check yours** before using a level gate. |
| `43` | QUEST_SATISFY *(TC)* | quest id | — | — | player meets a quest's prerequisites. *TrinityCore-specific; absent on most AC builds.* |
| `46` | STAND_STATE | state type (0=stance,1=specific) | state value | — | sitting/standing/kneeling. *A gossip line only when seated at a table.* |

> 💡 **PHASEMASK (41) is the bridge between the two halves of this lesson.** It lets a `conditions` row test the
> player's *world phase*, so you can show a gossip option, vendor item or loot drop **only after** an Eluna
> `SetPhaseMask` flip — no extra quest needed. Example: `(15, 60000, 3, 0, 41, 2, ...)` shows option 3 only to
> players whose mask shares bit 2 (phase 2 = the rebuilt village).

> 💡 Use **`NegativeCondition = 1`** to invert any test — it turns `QUESTREWARDED 800012` into "**not** rewarded
> 800012", which is often cleaner than hunting for a dedicated "not-done" type.

> ⚠️ The exact numeric value of the **comparison operator** field (Value2/Value3 on `LEVEL`, `HP_PCT`, etc.)
> and a few high ConditionType ids differ slightly between AzerothCore and TrinityCore and across revisions.
> The everyday ones — **Aura(1), Item(2), ItemEquipped(3), Reputation(5), QuestRewarded(8), QuestTaken(9),
> QuestNone(14), QuestComplete(23), Level(27/22), Drunk(10), ActiveEvent(12), Class(15), Race(16)** — are
> reliable. For anything unusual, sanity-check the wiki and test on a private realm.

#### The comparison-operator enum (for LEVEL, HP_VAL, HP_PCT, etc.)

Any ConditionType that takes a "comparison op" argument uses this `ComparisionType` enum on both cores. This is
the table the lesson keeps deferring to with "check your build" — here it is in full:

| Op value | Meaning | Example |
|---|---|---|
| `0` | **equal** (`==`) | `LEVEL value1=70 op=0` → exactly level 70 |
| `1` | **higher** (`>`) | `LEVEL value1=69 op=1` → 70 and up |
| `2` | **lower** (`<`) | `LEVEL value1=70 op=2` → 69 and below |
| `3` | **equal or higher** (`>=`) | `LEVEL value1=70 op=3` → 70+ (the usual "min level") |
| `4` | **equal or lower** (`<=`) | `HP_PCT value1=25 op=4` → at or below 25% HP |
| `5` | **not equal** (`!=`) | rarely used |

> ⚠️ The op number lives in the argument **after** the value. For `LEVEL`, the value is `ConditionValue1` and
> the op is `ConditionValue2`. For `HP_VAL` / `HP_PCT` the value is `ConditionValue1` and the op is
> `ConditionValue2` as well. Older guides that put the op in `Value3` are for a different revision — verify with
> a quick test character.

#### Class & race bitmask values (complete)

Class and race conditions (15/16) take a **bitmask**, not a single id. Sum the bits for "any of these". Full
3.3.5 list (matches `ChrClasses.dbc` / `ChrRaces.dbc` bit positions):

| Class | Bit value | | Race | Bit value |
|---|---|---|---|---|
| Warrior | `1` | | Human | `1` |
| Paladin | `2` | | Orc | `2` |
| Hunter | `4` | | Dwarf | `4` |
| Rogue | `8` | | Night Elf | `8` |
| Priest | `16` | | Undead | `16` |
| Death Knight | `32` | | Tauren | `32` |
| Shaman | `64` | | Gnome | `64` |
| Mage | `128` | | Troll | `128` |
| Warlock | `256` | | (Goblin — Cata) | `256` |
| *(unused 512)* | `512` | | Blood Elf | `512` |
| Druid | `1024` | | Draenei | `1024` |

> 💡 Example: a gossip line for plate-wearers (Warrior+Paladin+DK) = `ConditionValue1 = 1+2+32 = 35` on
> ConditionType 15. Both factions of casters? Mix RACE (16) and CLASS (15) rows in the **same** `ElseGroup` to AND
> them, or different `ElseGroup`s to OR them.

> 📸 *Screenshot slot: the same NPC's gossip window for two characters — one missing the gated option, one showing it after the quest -> save as assets/shots/13-phasing-conditions-gossip-gate.png*

---

## Worked examples

### 1) Hide a gossip option until a quest is finished

The single most common condition. Menu `60000`, option index `1`, only appears after quest `800012` is
**rewarded** (turned in):

```sql
-- SourceType 15 = gossip; SourceGroup = menu id; SourceEntry = option index
-- ConditionType 8 = QUESTREWARDED; Value1 = quest id
DELETE FROM conditions
 WHERE SourceTypeOrReferenceId = 15 AND SourceGroup = 60000 AND SourceEntry = 1;
INSERT INTO conditions
  (SourceTypeOrReferenceId, SourceGroup, SourceEntry, ElseGroup,
   ConditionTypeOrReference, ConditionValue1, NegativeCondition, Comment) VALUES
  (15, 60000, 1, 0, 8, 800012, 0,
   'Show "what is next, hero" option only after quest 800012 is turned in');
```
Apply with `.reload conditions`. The option now hides/shows itself **per player**, live.

### 2) Restrict a vendor item by reputation

Vendor (creature **entry** `800040`) sells item `800050`, but only to players **Honored or higher** with
faction `1099`:

```sql
-- SourceType 19 = NPC_VENDOR; SourceGroup = vendor ENTRY; SourceEntry = item id
-- ConditionType 5 = REPUTATION_RANK; Value1 = faction; Value2 = rank bitmask (32+64+128 = 224)
DELETE FROM conditions
 WHERE SourceTypeOrReferenceId = 19 AND SourceGroup = 800040 AND SourceEntry = 800050;
INSERT INTO conditions
  (SourceTypeOrReferenceId, SourceGroup, SourceEntry, ElseGroup,
   ConditionTypeOrReference, ConditionValue1, ConditionValue2, NegativeCondition, Comment) VALUES
  (19, 800040, 800050, 0, 5, 1099, 224, 0,
   'Cinderhollow Signet sells only at Honored+ with faction 1099');
```
Below Honored, the item simply isn't in the vendor's list for that player. `.reload conditions` to apply.

### 3) "(quest done AND level 70+) OR has the key item" — AND/OR with ElseGroup

```sql
-- Two ElseGroups => OR between them. Within group 0, two rows => AND.
DELETE FROM conditions WHERE SourceTypeOrReferenceId = 15 AND SourceGroup = 60000 AND SourceEntry = 2;
INSERT INTO conditions
  (SourceTypeOrReferenceId, SourceGroup, SourceEntry, ElseGroup,
   ConditionTypeOrReference, ConditionValue1, ConditionValue2, NegativeCondition, Comment) VALUES
  -- Group 0: quest 800012 rewarded AND level >= 70
  (15, 60000, 2, 0,  8, 800012, 0, 0, 'opt2: quest done ...'),
  (15, 60000, 2, 0, 27,     70, 3, 0, 'opt2: ... AND level >= 70'),   -- 27=LEVEL, op 3 = >=
  -- Group 1 (OR): OR just hold item 800099
  (15, 60000, 2, 1,  2, 800099, 1, 0, 'opt2: OR holds the master key');
```

### 4) Add a requirement to a SmartAI line

Make a [SmartAI](#08-smartai) row only fire if the player who triggered it has quest `800012` in progress:

```sql
-- SourceType 18 = SMART_EVENT; SourceGroup = entryorguid; SourceEntry = (source_type<<24)|id
-- For a creature script (source_type 0), row id 5 => SourceEntry = (0<<24)|5 = 5
DELETE FROM conditions WHERE SourceTypeOrReferenceId = 18 AND SourceGroup = 800040 AND SourceEntry = 5;
INSERT INTO conditions
  (SourceTypeOrReferenceId, SourceGroup, SourceEntry, ElseGroup,
   ConditionTypeOrReference, ConditionValue1, NegativeCondition, Comment) VALUES
  (18, 800040, 5, 0, 9, 800012, 0, 'SmartAI row 5 only for players on quest 800012');
```

---

## Putting them together — a living story zone

This is where phasing and conditions earn their keep. One quest beat, fully wired (the complete, runnable
version is the [living-village .sql](files/13-phasing-conditions-living-village.sql) + [progression .lua](files/13-phasing-conditions-progression.lua)):

1. A fresh player (phaseMask 1) arrives to find the village **burning** — phase-1 spawns.
2. The mayor's intro gossip ("Help us!") shows because a **condition** (`QUEST_NONE 800012`) gates it to
   players who've never had the quest. Accepting it starts the chapter.
3. They fight the fire elemental and **turn in** quest `800012`.
4. On turn-in, **Eluna** calls `SetPhaseMask(2)` — the player now sees the **rebuilt** village (phase-2 spawns)
   at the same coordinates. The burning scene vanishes for them.
5. The grateful mayor now offers a **new** gossip option, gated by a **condition** (`QUESTREWARDED 800012`),
   that starts the next chapter — and a vendor item appears once their **reputation** crosses Honored.
6. On every **login**, an Eluna `ON_LOGIN` handler re-derives the phase from quest status so the rebuilt village
   **persists** forever.

> That sequence — **static phasing** (two scenes) + **dynamic phasing** (Eluna flip) + **conditions** (gossip
> and vendor gates) + **persistence** (login re-derive) — is exactly how a scripted story zone feels
> hand-crafted while staying almost entirely data-driven.

> 📸 *Screenshot slot: the conditions rows for this zone shown in HeidiSQL with the Comment column visible -> save as assets/shots/13-phasing-conditions-table-rows.png*

---

## Complete worked walkthrough — Cinderhollow from nothing to working

The sections above show each piece in isolation. Here is the **whole thing assembled in order** — every NPC, every
SQL row, every in-game command, every reload, with the **exact in-game result you should see** at each checkpoint.
Follow it once end to end and the system clicks. The full SQL is the downloadable
[13-phasing-conditions-walkthrough.sql](files/13-phasing-conditions-walkthrough.sql); the Eluna half is the
[progression .lua](files/13-phasing-conditions-progression.lua).

**ID plan** (all in the custom 8xxxxx range so nothing collides with Blizzard data — see
[NPCs & Spawns](#04-creature) for why you stay above ~`190000`):

| Thing | Id |
|---|---|
| Quest "Cinders of Cinderhollow" | `800012` |
| Mayor Emberwood (entry) | `800040` |
| Fire elemental boss (entry) | `800041` |
| "Cinderhollow Signet" item | `800050` |
| Custom faction | `1099` |
| Gossip menu | `60000` |

**Step 1 — create the mayor's template.** He must appear in *both* scenes, so he is a shared prop later.

```sql
DELETE FROM creature_template WHERE entry = 800040;
INSERT INTO creature_template
  (entry, name, subname, gossip_menu_id, minlevel, maxlevel, faction, npcflag, unit_class, RegenHealth)
VALUES (800040, 'Mayor Emberwood', 'Cinderhollow', 60000, 80, 80, 35, 131, 1, 1);
-- npcflag 131 = GOSSIP(1) + QUESTGIVER(2) + VENDOR(128)
```

**Step 2 — wire the gossip menu and its two options.** `OptionID` is the index `conditions` keys on.

```sql
INSERT INTO gossip_menu (MenuID, TextID) VALUES (60000, 60000);
INSERT INTO npc_text (ID, text0_0) VALUES (60000, 'Cinderhollow needs you, $N.');
INSERT INTO gossip_menu_option (MenuID, OptionID, OptionIcon, OptionText, OptionType, OptionNpcFlag) VALUES
  (60000, 0, 0, 'Help us! The village is burning!', 1, 1),
  (60000, 1, 0, 'Tell me what is next, hero.',      1, 1);
```

**Step 3 — attach the vendor item.**

```sql
INSERT INTO npc_vendor (entry, slot, item, maxcount, incrtime, ExtendedCost)
VALUES (800040, 0, 800050, 0, 0, 0);   -- entry = vendor ENTRY, not a guid
```

**Step 4 — place the spawns in-game, then phase them.** Stand on the village spot as GM:

```
.npc add 800040     # the mayor   — note the guid it prints (say 700100)
.npc add 800041     # fire boss   — note its guid (say 700103)
.npc add 700102     # a villager  — note its guid
.gobject add <id>   # smoke effect — note its guid
```

Now assign phases by the guids you just got (this is the only step that touches the spawn tables):

```sql
UPDATE creature   SET phaseMask = 1 WHERE guid IN (700101, 700102, 700103);  -- burning crowd + boss
UPDATE creature   SET phaseMask = 2 WHERE guid IN (700111, 700112);          -- rebuilt crowd
UPDATE creature   SET phaseMask = 3 WHERE guid = 700100;                     -- mayor: BOTH scenes (1+2)
UPDATE gameobject SET phaseMask = 1 WHERE guid IN (700201, 700202);          -- smoke
UPDATE gameobject SET phaseMask = 2 WHERE guid IN (700211, 700212);          -- banners
```

**Step 5 — the three conditions rows** (intro gossip, "what's next" gossip, vendor rep gate). These are steps
5–7 of the [walkthrough .sql](files/13-phasing-conditions-walkthrough.sql); the key rows:

```sql
-- intro option (0) only for players who NEVER had the quest:
(15, 60000, 0, 0, 0, 14, 0, 800012, 0, 0, 0, 'intro only if QUEST_NONE 800012'),
-- "what's next" option (1) only AFTER turn-in:
(15, 60000, 1, 0, 0,  8, 0, 800012, 0, 0, 0, 'next only if QUESTREWARDED 800012'),
-- signet (800050) only at Honored+ with faction 1099 (32+64+128):
(19, 800040, 800050, 0, 0, 5, 0, 1099, 224, 0, 0, 'signet Honored+ only')
```

**Step 6 — drop the Eluna script** into `lua_scripts/` (ModKit: `20-source/lua/` → `build.ps1`, see
[Eluna Scripting Basics](#05-lua)). It flips the player to phase 2 on turn-in and re-derives phase on login.

**Step 7 — apply everything:**

```
.reload conditions            # conditions go live per-player, no restart
.reload gossip_menu_option    # if you edited gossip after the server was up
.respawn                      # phaseMask edits need a fresh spawn (or restart)
reload eluna                  # load the phase-flip script (console)
```

**Checkpoints — what you should see:**

| After… | A brand-new test character should see |
|---|---|
| Step 7, before doing anything | the **burning** village; gossip shows **only** "Help us!"; signet **not** for sale |
| Accepting + completing + turning in 800012 | the scene swaps to **rebuilt** *live* (Eluna fired), broadcast message appears |
| Re-opening the mayor's gossip | "Help us!" is **gone**, "Tell me what is next" now **shows** |
| Reaching Honored with faction 1099 | the **signet appears** in the mayor's vendor list |
| **Relog** | still phase 2 — the village stays rebuilt (ON_LOGIN re-derived it) |

If any checkpoint is wrong, jump to the [troubleshooting table](#troubleshooting--if-it-didnt-work) below.

---

## AzerothCore vs TrinityCore — exact differences for this topic

The `phaseMask` mechanic and the `conditions` schema are **identical** across both 3.3.5 cores. The differences are
in **column casing, helper commands, and a few ids** — enough to trip you when copying SQL between cores:

| Area | AzerothCore | TrinityCore 3.3.5 |
|---|---|---|
| Gossip option table columns | `gossip_menu_option(MenuID, OptionID, OptionText, …)` (current); older AC dumps used `menu_id, id, option_text` | `gossip_menu_option(MenuID, OptionID, OptionText, …)` — same modern casing |
| Gossip menu table | `gossip_menu(MenuID, TextID)` | `gossip_menu(MenuID, TextID)` — same |
| Force a phase to test | `.modify phase <mask>` | `.modify phase <mask>` (both); some forks also expose `.phase <mask>` |
| Reload conditions | `.reload conditions` | `.reload conditions` — same |
| Eluna availability | ships via the **mod-eluna** module (must be enabled at build) | Eluna is a separate fork/patch — confirm your build includes it |
| `conditions` `ErrorType` column | present; pairs with `ErrorTextId` for SPELL sources | present; numbering of error ids can differ — test the message |
| High SourceType ids (21–25) | follow AC's `ConditionSourceType` enum | TC's enum diverges above ~20 — **never copy a high id blind** |
| Custom faction creation | add to `Faction.dbc` **and** `FactionTemplate.dbc` (client+server) | same DBC requirement |

> ⚠️ **The single most common cross-core mistake** is pasting a TrinityCore `conditions` row that uses a high
> SourceType (e.g. an areatrigger or terrain-swap id) into AzerothCore, where that number maps to a different
> system or is a no-op. The low, everyday ids (1, 4, 15, 16, 18, 19) are safe to share verbatim. Verify high ids
> against your core's `ConditionMgr.cpp` enum or wiki.

> 💡 Custom reputation (faction `1099` in the example) needs a **client-side DBC** too — the player's client must
> know faction `1099` exists or the rep bar won't render. That is a [client patch (MPQ/DBC)](#18-packaging)
> task, not just a server row.

---

## How to apply & verify (the reload/respawn cheatsheet)

| Change | Apply with | Notes |
|---|---|---|
| New/edited `conditions` rows | `.reload conditions` | live, per-player; no restart needed |
| `phaseMask` edited on `creature`/`gameobject` | `.respawn` / re-`.npc add` / restart worldserver | `.reload` does **not** cover spawn tables |
| Eluna phasing script | `reload eluna` (console) or `.reload eluna` (in-game) | re-registers your `RegisterPlayerEvent` hooks |
| Check a player's current phase | in-game `.pinfo` / Eluna `player:GetPhaseMask()` | confirm a dynamic flip worked |
| Force yourself into a phase to test | GM command `.modify phase <mask>` (or `.aura`-style on some builds) | quickly preview a phase without doing the quest |

**Verification routine:** make a brand-new test character (guaranteed phase 1, clean quest log). Confirm it
sees the "before" scene and the gated-off options are **absent**. Do the quest. Confirm the scene swaps live and
the previously-hidden option/vendor item **appears**. **Relog** and confirm the phase sticks. If it reverts on
relog, your `ON_LOGIN` persistence isn't firing.

---

## Troubleshooting / if it didn't work

<a id="troubleshooting--if-it-didnt-work"></a>

| Symptom | Likely cause | Fix |
|---|---|---|
| Phase change works, but resets on relog | `SetPhaseMask` isn't saved to DB | add an `ON_LOGIN` handler that re-derives phase from quest state ([progression .lua](files/13-phasing-conditions-progression.lua)) |
| Edited `phaseMask`, nothing changed in-game | spawn already loaded; spawn tables don't hot-reload | `.respawn` / re-add the spawn / restart worldserver — `.reload` does **not** cover spawn tables |
| Gossip option won't hide | wrong SourceType (15 vs 16) or wrong option **index** | try SourceType 16 with the option index; verify the index in `gossip_menu_option.OptionID` |
| Vendor condition never applies | used the vendor **guid** instead of the creature **entry** in `SourceGroup` | SourceType 19 `SourceGroup` = `creature_template.entry` |
| Reputation/class/race gate never passes | value entered as a raw rank/id, not the **bitmask** | sum the bit values (rep Honored+ = 224; classes/races are bit-per-id — see the bit tables above) |
| "(A and B) or C" behaves like "A and B and C" | all rows share one `ElseGroup` | put the OR branch in a **different** `ElseGroup` |
| Two crowds see each other through the scene | a spawn left at default `phaseMask = 1` (or `65535`) | give every "before"/"after" spawn the correct exclusive mask |
| Shared prop (sign/wall) disappears after the phase flip | prop only in one phase | set its `phaseMask` to the **sum** of both phases (e.g. `3`) |
| `.reload conditions` errors or row ignored | a missing/extra column in the `INSERT`, or a stray duplicate row | `INSERT` all columns explicitly (see the [walkthrough .sql](files/13-phasing-conditions-walkthrough.sql)); `DELETE` the exact key first so the file is idempotent |
| Custom faction rep bar is blank in the client | faction id not in client-side `Faction.dbc` | add the faction to the [client DBC patch](#18-packaging), not just the server |
| Level/HP gate triggers at the wrong threshold | wrong comparison **op** value | use the op enum: `3` = `>=`, `4` = `<=`, `1` = `>`, `2` = `<` (see the op table above) |
| Whole gossip menu vanished (not just one option) | SourceType **15** used on the menu (`SourceEntry = text id`) instead of **16** on the option | use SourceType 16 with the option index to gate a single option |

---

## Common mistakes & gotchas

- **`.reload conditions` is live; `phaseMask` is not.** Conditions hot-reload per-player with no restart. Spawn
  `phaseMask` edits do **not** — you must `.respawn`, re-`.npc add`, or restart the worldserver. Mixing these up is
  the #1 "but I changed it!" confusion.
- **`SetPhaseMask` is memory-only on stock 3.3.5.** It is *not* persisted. Without an `ON_LOGIN` re-derive, every
  relog snaps the player back to phase 1 and your story breaks. (Writing `phaseMask` to the `characters` row works
  but is brittle — prefer deriving from quest state.)
- **Client DBC + server row are both needed for custom factions/spells.** A custom reputation faction or custom
  spell referenced in a condition must exist **client-side** (DBC in an MPQ patch) *and* server-side, or the
  client shows a blank/broken UI. See [Client Patches (MPQ/DBC)](#18-packaging).
- **Bitmask vs value.** Reputation rank, class, race, and `phaseMask` are all **bitmasks** — you sum bits, you do
  not type a single id. Honored *or higher* = `32+64+128 = 224`, not `5`. Plate classes = `1+2+32`, not three rows
  (unless you want three rows for clarity).
- **Vendor SourceGroup = entry, loot SourceGroup = loot id, gossip SourceGroup = menu id.** The meaning of
  `SourceGroup` changes per SourceType. Using a guid where an entry is expected silently does nothing.
- **AC vs TC high SourceType/ConditionType ids drift.** The low everyday ids match; ids above ~20 do not. Never
  paste a high id between cores without checking the enum.
- **Custom-id ranges.** Keep custom quests, NPCs, items, factions, and gossip menus above the Blizzard range
  (~`190000`+, the 8xxxxx/9xxxxx convention this course uses) so a core DB update never overwrites them — see
  [NPCs & Spawns](#04-creature).
- **Signed vs unsigned negatives.** A **negative** `SourceTypeOrReferenceId` or `ConditionTypeOrReference` is not
  an error — it points at a **reusable reference set** (`conditions` rows grouped under that id). Don't "fix" it.
- **SmartAI `SourceEntry` is packed.** For SourceType 18 it's `(source_type<<24) | id`, not just the row id. For a
  creature script (source_type 0) the high bits are 0, so it *looks* like the plain id — but a gameobject or
  areatrigger script (source_type 1/2) will not, and forgetting the shift is a silent miss.
- **"Script phase" ≠ "world phase".** [SmartAI](#08-smartai)'s `event_phase_mask` and `SET_EVENT_PHASE` control
  which script lines fire during a fight. The `phaseMask` here controls who can *see* a spawn. Same word, unrelated
  systems — don't wire one expecting the other.

---

## FAQ

**Q: Can a player be in more than one phase at once?**
Yes — `phaseMask` is a bitmask, so OR the bits. A player at `phaseMask = 6` (2+4) sees every spawn that shares
bit 2 *or* bit 4. This is how you layer optional side-quest content (phase 3 = bit 4) on top of the main aftermath
(phase 2 = bit 2). In Eluna, add distinct powers of two (or use `bit.bor` if your core ships LuaJIT).

**Q: How many phases can I have?**
Up to **32** independent phases (bits 0–31), because `phaseMask` is a 32-bit field. `1, 2, 4, 8, 16, …` up to
`2147483648`. The value `65535` means "all of the low 16 phases"; `4294967295` means "all 32".

**Q: Do conditions need a server restart?**
No. `.reload conditions` applies them instantly and per-player. Only **spawn `phaseMask`** edits need a respawn or
restart. Eluna scripts need `reload eluna`.

**Q: Why does my gated gossip option still show / still hide for everyone?**
Three usual causes: (1) you used SourceType **15** (whole menu) when you meant **16** (one option), or vice-versa;
(2) the `SourceEntry` doesn't match the real `gossip_menu_option.OptionID`; (3) you forgot `.reload conditions`.
Confirm the option index in the DB, then reload.

**Q: I set `SetPhaseMask(2)` and it works, but after relog the player sees the old world. Why?**
`SetPhaseMask` is **not saved** on stock 3.3.5 — it's memory-only. Add an `ON_LOGIN` handler that re-derives the
phase from saved quest state (the [progression .lua](files/13-phasing-conditions-progression.lua) pattern). That
is the intended, DB-free fix.

**Q: How do I test a phase without doing the whole quest?**
As GM, `.modify phase <mask>` forces your own `phaseMask` so you can preview a scene instantly. Pair it with
`.pinfo` (or Eluna `player:GetPhaseMask()`) to confirm. Always do a final verification on a **fresh test
character** that actually goes through the quest, though — GM force-phasing skips the persistence path.

**Q: Can one condition test the player's current phase?**
Yes — ConditionType **41 = PHASEMASK** tests the player's world phase. Use it to show a gossip option, vendor item
or loot drop only to players who've already been moved to a later phase, without needing a second quest flag.

**Q: Conditions vs the quest chain columns (`PrevQuestID` etc.) — which gates quest availability?**
Quest *availability* (can I see/accept this quest) is normally driven by the quest's own chain columns in
`quest_template`, not `conditions`. Use `conditions` to gate the **gossip option that offers** the quest, or to
gate vendors/loot/spells. See [Story & Quest Design](#06-story).

---

## Tools worth having

| Tool | Use |
|---|---|
| **HeidiSQL / MySQL Workbench** | edit `conditions` and spawn `phaseMask` with the Comment column visible — your source of truth |
| **Keira3** (AzerothCore DB editor) | a conditions/gossip-aware GUI — far safer than hand-SQL for big chains |
| **In-game GM commands** | `.reload conditions`, `.respawn`, `.modify phase`, `.pinfo`, `.gossip` to test live |
| **[Eluna](#05-lua)** | dynamic phasing, login persistence, and any logic conditions can't express |
| **AzerothCore conditions wiki** | the authoritative id list for your exact build |
| **A throwaway test character** | the only reliable way to verify per-player gating |

---

## Things to try
- **Three-stage zone:** burning (phase 1) → under-construction (phase 4) → rebuilt (phase 2), advancing across
  a three-quest chain — proves you understand the bitmask and multi-step persistence.
- **Class- or race-only gossip** with ConditionType 15/16 (bitmask) for flavour dialogue that fits the player.
- **A "secret" vendor** whose entire item list is gated on an achievement (ConditionType 34) or a title (36).
- **Drunk-only bartender option** (ConditionType 10, value 3) — a cheap, funny demo of how broad conditions are.
- **A SmartAI ambush** that only triggers (SourceType 18) for players actively on a quest (ConditionType 9).
- **A shared prop** (road sign) at `phaseMask = 3` so it survives the phase swap — verify it persists across the flip.

---

## Your phasing & conditions checklist
- [ ] I understand `phaseMask` is a **bitmask** and a player sees a spawn only if their masks **share a bit**
- [ ] My "before" and "after" scenes each have an **exclusive** phaseMask (no spawn left at default by accident)
- [ ] Shared props use the **sum** of both phase bits so they appear in both scenes
- [ ] Dynamic phase changes use Eluna `SetPhaseMask(mask, true)` on the right player event
- [ ] An `ON_LOGIN` handler **re-derives and re-applies** the phase so it persists across relogs
- [ ] Every `conditions` row has the correct **SourceType**, the right SourceGroup/SourceEntry meaning, and a **Comment**
- [ ] Reputation/class/race values are entered as **bitmasks**, not raw ranks/ids
- [ ] AND/OR logic uses `ElseGroup` correctly (same group = AND, different group = OR)
- [ ] Applied with `.reload conditions` (+ `.respawn`/restart for spawn `phaseMask` changes) and `reload eluna`
- [ ] **Verified on a fresh test character**, including a **relog**, before/after the quest

---

## ✅ You learned
- **Phasing** as a 3.3.5 **bitmask** (`phaseMask`): the share-a-bit visibility rule, the meaning of every common
  mask value, and how **static** (two spawn sets) and **dynamic** (Eluna `SetPhaseMask`) phasing differ.
- Why phase changes **don't persist** and the **`ON_LOGIN` re-derive** pattern that fixes it — plus the
  distinction between **world phase** and SmartAI **script phase**.
- The **`conditions`** table end to end: every column (including `ElseGroup` AND/OR and `NegativeCondition`),
  the **full SourceType list** (what to gate) and **full ConditionType list** (the tests) with value meanings
  and worked examples — gating gossip, vendors, loot, spells and SmartAI with **no code**.
- How to combine **phase + condition + quest + Eluna** into a **living story zone**, how to **apply and verify**
  each piece, the **common mistakes**, the **tools**, and where **AzerothCore vs TrinityCore** differ.

Next: [Cutscenes & Cinematics](#14-cutscenes) — the dramatic payoff once the world has changed around the player.
