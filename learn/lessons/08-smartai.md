<!-- pass2-complete -->
# SmartAI — No-Code Creature Behavior

[Eluna scripting](#05-lua) is powerful, but the truth is that **most** of WoW's creature behavior —
patrols, aggro yells, spell rotations, phased bosses, gossip menus that *do* something, summoning adds —
needs **zero code**. It all runs through **SmartAI**, a database-driven "event → action → target" engine
built into both **AzerothCore** and **TrinityCore**. It's the exact system retail used to script tens of
thousands of creatures, and once you understand the three columns at its heart you can build a believable
boss fight in an afternoon, no recompile and no restart.

> **The whole model in one line:** *when an **EVENT** happens, perform an **ACTION**, aimed at a **TARGET**.*
> You write that as one row in the `smart_scripts` table. Chain rows together and you have full behavior.

![The SmartAI row explained: an EVENT (when) triggers an ACTION (what to do) against a TARGET (on whom), with source_type choosing whether the script is attached to a creature, gameobject, areatrigger, or a reusable timed action list](assets/08-smartai.svg)

⬇ Downloadable examples (full, commented, ready to apply):
[complete phased boss + adds (start to finish)](files/08-smartai-complete-boss.sql) ·
[phased boss](files/08-smartai-phased-boss.sql) ·
[patrol + combat guard](files/08-smartai-patrol.sql) ·
[gossip-to-action summoner](files/08-smartai-gossip-summon.sql) ·
[debug / diagnostics](files/08-smartai-debug.sql)

> 💡 **Tip:** SmartAI is editable visually in **Keira3** (the web DB editor) — it has dedicated SmartAI
> tabs with dropdowns for every event/action/target, so you rarely have to remember a number. But knowing
> the numbers makes you fast and lets you read other people's scripts. This lesson teaches both.

---

## Where SmartAI lives and how it connects

SmartAI is **pure database** — it lives in the **world database** (`acore_world` on AzerothCore, `world`
on TrinityCore). Two tables do almost everything:

| Table | What it holds |
|---|---|
| `smart_scripts` | every event→action→target row — the brains |
| `creature_text` | the spoken lines (say/yell/emote/whisper) that the TALK action reads |

Plus a few supporting tables you'll meet below: `waypoints` (patrol paths), `gossip_menu` /
`gossip_menu_option` / `npc_text` (clickable menus), and `creature_template` (where you flip the AI on).

Nothing here needs a server restart. After editing, you reload the changed table from the worldserver
console or in-game as a GM:

```
.reload smart_scripts
.reload creature_text
.reload waypoints
```

> ⚠️ **A reload re-arms scripts on creatures that respawn or re-aggro, but a creature already mid-fight
> keeps its old script until it resets.** If a change "didn't take," `.npc del` + `.npc add` it again, or
> let it evade/respawn.

---

## Step 1 — turn SmartAI on

A creature only runs SmartAI if its template says so. Set the **`AIName`** column:

```sql
UPDATE creature_template SET AIName = 'SmartAI' WHERE entry = 900100;
```

| AIName value | Meaning |
|---|---|
| `'SmartAI'` | use the SmartAI engine (this lesson) |
| `''` (empty) | default melee AI (just walks up and hits) |
| `'EventAI'` | the old TrinityCore EventAI (legacy — use SmartAI instead) |
| a C++ name | a hard-coded script registered in the core ([C++](#20-cpp)) |

Reload it with `.reload creature_template` (or respawn the NPC). The same `AIName='SmartAI'` works for
**gameobjects** and **areatriggers** too — you just point the script at a different `source_type` (next).

---

## Step 2 — understand the row: `source_type` and `entryorguid`

Every `smart_scripts` row begins by saying **what it's attached to**:

| `source_type` | Attaches the script to | Typical `entryorguid` |
|---|---|---|
| **0** | a **creature** (the common case) | the creature's `entry` (e.g. `900100`) |
| **1** | a **gameobject** ([GameObjects](#11-gameobjects)) | the gameobject's `entry` |
| **2** | an **areatrigger** (invisible zone trigger) | the areatrigger id |
| **9** | a **timed_actionlist** — a reusable named sequence of actions you "call" from another script | any id you choose |

> 💡 You will almost always use **0 (creature)** and occasionally **9 (timed_actionlist)**. `source_type`
> values 3–8 (event, gossip, quest, spell, transport, instance, scene) exist on newer cores but are rarely
> used on 3.3.5 — stick to 0, 1, 2, and 9.

> 💡 **`entry` vs GUID:** a positive `entryorguid` means "**every** spawn of this template behaves this
> way." To script **one specific spawned creature** instead, use its **negative GUID** (`-<guid>`), found in
> the `creature` table / via `.npc info`. Entry-level is what you want 95% of the time.

The other core columns of every row:

| Column | What it does |
|---|---|
| `id` | row order within this entry (0,1,2…). Lower ids are evaluated first; also the link target. |
| `link` | chain to another row's `id` *without* its own event (run "as well as" — see [Linking](#step-6--linking-rows-and-phases)) |
| `event_type` | **WHEN** — see the EVENT table |
| `event_phase_mask` | which phase(s) this row is active in (0 = always) — see [Phases](#step-6--linking-rows-and-phases) |
| `event_chance` | % chance the event fires (100 = always) |
| `event_flags` | extra rules: e.g. `1` = not-repeatable, fire once; difficulty flags |
| `event_param1..4` | parameters for the event (timers, percents, ids) |
| `action_type` | **WHAT** — see the ACTION table |
| `action_param1..6` | parameters for the action (spell id, group id, etc.) |
| `target_type` | **ON WHOM** — see the TARGET table |
| `target_param1..4` | parameters for the target (range, entry, x/y/z…) |
| `comment` | free text — **always fill this in**; it's your only readable label |

### `event_flags` — the bitmask everyone needs and nobody documents

`event_flags` is a **bitmask** (add the values). These are the ones you actually use on 3.3.5:

| Value | Flag | Why / example |
|---|---|---|
| 0 | (none) | default — the event can repeat freely |
| 1 | ⭐ NOT_REPEATABLE | fire **once per combat/instance of the script**, then never again until reset. The fix for HEALTH_PCT/phase-flip re-firing. |
| 2 | DIFFICULTY_0 | only on 10/normal difficulty (heroic-aware encounters) |
| 4 | DIFFICULTY_1 | only on 25/heroic difficulty |
| 8 | DIFFICULTY_2 | only on the 3rd difficulty tier |
| 16 | DIFFICULTY_3 | only on the 4th difficulty tier |
| 128 | ⭐ DEBUG_ONLY | row only runs when the server's SmartAI debug mode is on — keep test rows out of production |
| 256 | DONT_RESET | do **not** reset this event's timer when the creature evades — keep a long cooldown across resets |
| 512 | WHILE_CHARMED | allow the event to fire while the creature is charmed/mind-controlled |

> 💡 Combine difficulty flags to target two tiers, e.g. `2+4 = 6` = "normal **and** heroic only." Most
> single-realm servers ignore difficulty flags entirely and just use `0` or `1`.

> ⚠️ **AzerothCore vs TrinityCore column names.** On 3.3.5 the `smart_scripts` columns are spelled the same
> on both cores (`event_param1..4`, `action_param1..6`, `target_param1..4`). The one place casing bites you
> is **`creature_text`**: AzerothCore uses `CreatureID`/`GroupID`/`ID`/`BroadcastTextId`; some older
> TrinityCore dumps used `entry`/`groupid`/`id`. If a `creature_text` INSERT errors on an unknown column,
> check your exact schema with `DESCRIBE creature_text;` and match the casing.

---

## EVENT types — when things fire

This is as complete a reference as is practical for 3.3.5 SmartAI. The numbers are **identical on
AzerothCore and TrinityCore** (they share the SmartAI enum). The most-used ones are marked ⭐.

| id | EVENT | Fires when… | Key params / example |
|---|---|---|---|
| 0 | ⭐ UPDATE_IC | repeatedly **in combat** | p1/p2 = min/max ms (initial), p3/p4 = min/max repeat — the spell-rotation timer |
| 1 | ⭐ UPDATE_OOC | repeatedly **out of combat** | same timer params — idle behavior, start patrols |
| 2 | ⭐ HEALTH_PCT | health drops into a % band | p1 = min%, p2 = max% (e.g. 0–30 = "below 30%") — enrage/phase |
| 3 | MANA_PCT | mana drops into a % band | p1/p2 = min/max % — caster behaviors |
| 4 | ⭐ AGGRO | the creature **enters combat** | no params — opening yell + first cast |
| 5 | KILL | it **kills a player** | p1 = cooldown ms — taunt on kill |
| 6 | ⭐ DEATH | it **dies** | no params — death yell, loot trigger |
| 7 | ⭐ EVADE | it **resets** (loses target, leashes home) | no params — resume patrol, reset phase |
| 8 | ⭐ SPELLHIT | it's **hit by a spell** | p1 = spell id (0 = any), p2 = school mask — react to a specific spell |
| 9 | RANGE | a hostile is within a distance band | p1/p2 = min/max yards — ranged behaviors |
| 10 | ⭐ OOC_LOS | it **sees a unit** (line of sight, out of combat) | p1 = hostile/all, p2 = max distance — ambush/greet on approach |
| 11 | RESPAWN | it **respawns** | p1 = type, p2 = map/zone — set state on respawn |
| 12 | TARGET_HEALTH_PCT | its **victim**'s health hits a band | p1/p2 = % — execute below X% |
| 13 | VICTIM_CASTING | (TC) the victim is casting | — interrupt logic |
| 14 | FRIENDLY_HEALTH | a nearby friendly is hurt | p1 = radius, p2 = hp deficit — healer NPCs |
| 15 | FRIENDLY_IS_CC | a friendly is crowd-controlled | p1 = radius — dispel/free |
| 16 | FRIENDLY_MISSING_BUFF | a friendly lacks an aura | p1 = radius, p2 = spell — buff allies |
| 17 | SUMMONED_UNIT (variant) | — | (see 73) |
| 18 | QUEST_ACCEPTED | a player accepts a quest from it | p1 = quest id — start an escort/event on accept |
| 19 | QUEST_OBJ_COMPLETION | a quest objective on it completes | p1 = quest id — react to objective |
| 20 | QUEST_REWARDED | a player turns the quest in for reward | p1 = quest id — despawn an escort, give a buff |
| 21 | REACHED_HOME | finished evading back home | resume idle |
| 23 | ⭐ TARGET_CASTING | its **current target starts casting** | p1/p2 = repeat ms — **interrupt/counter** the player's cast |
| 25 | ⭐ RESET | combat reset **or** initial spawn | no params — the place to set the starting phase |
| 26 | PASSENGER_BOARDED | a passenger gets on/off (vehicles) | p1 = on/off — board scripting |
| 27 | SPELLHIT_TARGET | a spell **it cast** lands on a unit | p1 = spell id, p2 = school — chain effects after a cast |
| 28 | RECEIVE_HEAL | it's healed | p1 = min amount — react to healing |
| 29 | FRIENDLY_HEALTH_PCT | a friendly's % drops | p1/p2 = %, p3 = radius — % healer |
| 31 | RECEIVE_EMOTE | a player /emotes at it | p1 = emote id — RP reactions |
| 34 | MOVEMENTINFORM (alt) | (see 63) | — |
| 38 | ⭐ DATA_SET | another script set a "data" value on it | p1 = field id, p2 = value — **cross-creature signaling** (boss tells add to act) |
| 40 | WAYPOINT_START | a waypoint path begins | p1 = point, p2 = path id |
| 54 | ⭐ JUST_SUMMONED | this creature **was just summoned** | no params — adds buff/attack on spawn |
| 58 | ⭐ WAYPOINT_REACHED | it reaches a path point | p1 = point id, p2 = path id — talk/emote at a spot |
| 59 | TRANSPORT_ADDCREATURE | a creature added to a transport | — vehicles/transports |
| 60 | ⭐ UPDATE | a generic timer (fires **in OR out** of combat) | p1/p2 + p3/p4 ms — always-on timers |
| 61 | ⭐ LINK | **never fires on its own** — runs because another row's `link` points here | chain extra actions |
| 62 | ⭐ GOSSIP_SELECT | a player clicks a **gossip menu option** | p1 = MenuID, p2 = OptionID — menu-driven actions |
| 63 | ⭐ MOVEMENTINFORM | a movement type finishes (point reached) | p1 = move type, p2 = point id |
| 64 | SUMMON_DESPAWNED | one of its summons despawned | p1 = entry |
| 65 | ⭐ TIMED_EVENT_TRIGGERED | a `TRIGGER_TIMED_EVENT` (action 67) fired this id | p1 = event id — schedule a one-off and react to it |
| 70 | RESET (gameobject) / GAME_EVENT_START | a game-event/holiday begins | p1 = game_event id — seasonal behavior ([Events](#27-events-triggers)) |
| 71 | GAME_EVENT_END | a game-event/holiday ends | p1 = game_event id |
| 72 | GO_LOOT_STATE_CHANGED | a gameobject's loot/use state changed | p1 = state — door/lever logic |
| 79 | DISTANCE_CREATURE | a creature comes within a distance | p1 = entry/guid, p2 = dist, p4 = repeat ms |
| 80 | DISTANCE_GAMEOBJECT | a gameobject comes within a distance | p1 = entry/guid, p2 = dist, p4 = repeat ms |
| 73 | ⭐ SUMMONED_UNIT | a creature **it summoned** has spawned | p1 = creature entry (0 = any) — react when your add appears |
| 74 | TARGET_MANA_PCT | victim mana band | p1/p2 = % |
| 75 | INSTANCE_PLAYER_ENTER | a player enters the instance | — instance scripting |
| 76 | DEATH (transport) / area | — | |
| 101 | COUNTER_SET | a SmartAI counter reaches a value | p1 = counter id, p2 = value — stateful logic |

> 💡 **Timers (events 0, 1, 60):** the four params are *initial min, initial max, repeat min, repeat max*
> in **milliseconds**. `(8000, 12000, 8000, 12000)` = "first fire 8–12s after combat, then every 8–12s."
> A little randomness keeps fights from feeling robotic.

---

## ACTION types — what it does

Again, as complete as practical; numbers match on AzerothCore and TrinityCore. ⭐ = everyday.

| id | ACTION | What it does | Params / example |
|---|---|---|---|
| 0 | NONE | do nothing (placeholder) | — |
| 1 | ⭐ TALK | say a `creature_text` line | p1 = **GroupID** in `creature_text`, p2 = duration |
| 2 | ⭐ SET_FACTION | change faction | p1 = faction id (0 = restore) — turn friendly/hostile |
| 3 | MORPH_TO_ENTRY_OR_MODEL | change model | p1 = creature entry, p2 = display id |
| 4 | SOUND | play a sound | p1 = sound id |
| 5 | ⭐ PLAY_EMOTE | play a one-shot emote anim | p1 = emote id (e.g. 66 = salute, 53 = roar) |
| 6 | FAIL_QUEST | fail a quest for the target | p1 = quest id |
| 7 | OFFER_QUEST / ADD_QUEST | give a quest | p1 = quest id |
| 8 | SET_REACT_STATE | passive/defensive/aggressive | p1 = 0/1/2 — make an NPC ignore players |
| 9 | ACTIVATE_GOBJECT | use a gameobject | — open a door |
| 10 | RANDOM_EMOTE | random emote from a list | p1..p6 = emote ids |
| 11 | ⭐ CAST | cast a spell | p1 = spell id, p2 = cast flags ([Spells](#09-spells)) |
| 12 | ⭐ SUMMON_CREATURE | spawn a creature | p1 = entry, p2 = **summon type**, p3 = duration ms — adds |
| 13 | THREAT_SINGLE_PCT | change one target's threat % | p1/p2 |
| 14 | THREAT_ALL_PCT | change all threat % | p1 |
| 15 | CALL_AREAEXPLORED / quest credit | give quest kill/explore credit | p1 = quest/creature |
| 17 | SET_EMOTE_STATE | hold a looping emote | p1 = emote (e.g. kneel) |
| 18 | ⭐ SET_UNIT_FLAG | add a unit flag | p1 = flag (e.g. 2 = NON_ATTACKABLE, 256 = NOT_SELECTABLE) |
| 19 | ⭐ REMOVE_UNIT_FLAG | clear a unit flag | p1 = flag — make attackable mid-event |
| 20 | AUTO_ATTACK | toggle auto-attack | p1 = 0/1 |
| 21 | ALLOW_COMBAT_MOVEMENT | toggle chasing | p1 = 0/1 — make a caster stand still |
| 22 | ⭐ SET_EVENT_PHASE | **switch to a phase** | p1 = phase number (1–9) — the core of phased fights |
| 23 | INC_EVENT_PHASE | step phase up/down | p1 = +/- amount |
| 24 | EVADE | force evade/reset | — |
| 25 | FLEE_FOR_ASSIST | run for help | — |
| 28 | ⭐ REMOVE_AURA | strip an aura | p1 = spell id (0 = all) — clear a buff/debuff |
| 29 | FOLLOW | follow a unit | p1 = dist, p2 = angle — escort companions |
| 30 | RANDOM_PHASE | jump to a random phase | p1..p6 = phase ids |
| 31 | RANDOM_PHASE_RANGE | random phase in a range | p1/p2 |
| 32 | RESET_GOBJECT | reset a gameobject | — |
| 33 | CALL_KILLED_MONSTER | quest kill credit | p1 = creature entry |
| 34 | SET_INST_DATA | set an instance script data slot | p1 = field, p2 = value — instance door/encounter state ([Dungeons](#12-dungeons-bosses)) |
| 35 | SET_INST_DATA64 | set a 64-bit instance data slot (a GUID) | p1 = field — store "who" for instance logic |
| 36 | UPDATE_TEMPLATE | swap to another creature_template | p1 = entry — transform into a different NPC |
| 37 | DIE / KILL_UNIT | kill the target | — scripted death |
| 38 | ⭐ SET_DATA | set a data field on a target | p1 = field, p2 = value — **signal another creature** (pairs with event 38) |
| 41 | ⭐ FORCE_DESPAWN | despawn the creature | p1 = delay ms — clean up adds |
| 42 | SET_INVINCIBILITY_HP | can't drop below HP | p1 = hp / p2 = % — scripted survival |
| 43 | MOUNT_TO_ENTRY_OR_MODEL | mount the creature on a model | p1 = creature entry, p2 = display id (0 = dismount) |
| 44 | SET_SHEATH | sheath/draw weapon | p1 = 0/1/2 |
| 45 | FORCE_DESPAWN (timed) | — | |
| 47 | SET_ORIENTATION | turn to face | p1 = target / degrees |
| 48 | PLAY_MOVIE | play a cinematic | p1 = movie id |
| 49 | ⭐ ATTACK_START | start attacking a target | (target chosen by target_type) — make a friendly turn hostile and engage |
| 50 | SUMMON_GO | spawn a gameobject | p1 = entry, p2 = despawn time |
| 51 | KILL_UNIT | — | |
| 53 | ⭐ START_WAYPOINT | walk a `waypoints` path | p1 = path id, p2 = run(0/1), p3 = repeat(0/1) — patrols |
| 54 | RANDOM_MOVE | wander | p1 = radius |
| 56 | ADD_ITEM / REMOVE_ITEM | give/take items | p1 = item, p2 = count |
| 59 | SET_RUN | walk vs run | p1 = 0/1 |
| 60 | SET_FLY | flying movement | p1 = 0/1 |
| 63 | SET_SWIM | swimming | p1 = 0/1 |
| 65 | CALL_TIMED_ACTIONLIST (alt) | (see 80) | — |
| 66 | SET_HOME_POS | set leash/home position | x/y/z |
| 67 | ⭐ TRIGGER_TIMED_EVENT | fire a timed-event id after a delay | p1 = event id, p2/p3 = min/max ms — pairs with EVENT 65; schedule one-offs |
| 68 | REMOVE_TIMED_EVENT | cancel a scheduled timed event | p1 = event id |
| 86 | SET_HEALTH_REGEN | toggle HP regen | p1 = 0/1 (the old "67" on a few legacy forks — verify in Keira3) |
| 69 | ⭐ MOVE_TO_POS | move to an x/y/z | target params = coords — scripted repositioning |
| 71 | EQUIP | change equipped weapons | p1 = equip id |
| 72 | ⭐ CLOSE_GOSSIP | close the gossip window | — after a menu action |
| 75 | ⭐ ADD_AURA / SET_RANGED_MOVEMENT | apply an aura to self / set ranged-chase distance | p1 = spell *or* distance+angle (depends on core build) |
| 76 | SET_GO_FLAG / ADD_NPC_FLAG | toggle gameobject/npc flags | p1 = flag — make/unmake a questgiver mid-event |
| 80 | ⭐ TRIGGER_TIMED_ACTIONLIST | run a `source_type 9` actionlist | p1 = actionlist id, p2/p3 = timer params — reusable sequences |
| 85 | SELF_CAST | cast on self regardless of target | p1 = spell |
| 88 | SET_COUNTER | set/inc a SmartAI counter | p1 = counter, p2 = value — stateful logic with event 101 |
| 89 | STOP_MOTION | halt movement | — |
| 100 | SEND_GOSSIP_MENU | open a specific gossip menu | p1 = menu, p2 = npc_text |
| (varies) | INTERRUPT_SPELL | stop the creature's current cast | p1 = with-delay(0/1) — abort a channel when phasing; **verify the id in Keira3 for your core** |
| (varies) | SET_ROOT | root/unroot in place | p1 = 0/1 — freeze an NPC during an RP beat; **verify the id in Keira3** |
| (varies) | ⭐ STORE_TARGETS | save the current target set under a number for later rows | p1 = stored id — pairs with TARGET 12 (STORED); see the STORE_TARGETS note under the TARGET table |

> ⚠️ **A few action ids shifted by one across core *versions/forks*** (notably some in the 18–22 and 73–80
> ranges). The Keira3 dropdown always shows the right name→number mapping **for your exact core**, and the
> wiki below is authoritative. If a script "casts the wrong thing," verify the number against your core.

### SUMMON_CREATURE — the `summon type` (action_param2) you must get right

ACTION 12's second param is a **TempSummonType**, and the wrong value is why "my add despawns instantly"
or "my add never goes away." These are the values:

| value | TempSummonType | Behavior | Use for |
|---|---|---|---|
| 1 | TIMED_OR_DEAD_DESPAWN | despawns after `action_param3` ms **or** when it dies | timed adds that should also clean up if killed |
| 2 | TIMED_OR_CORPSE_DESPAWN | despawns after the timer **or** leaves a corpse | adds you want lootable briefly |
| 3 | TIMED_DESPAWN | despawns strictly after the timer, alive or dead | decorations, totems |
| 4 | TIMED_DESPAWN_OUT_OF_COMBAT | despawns after the timer **only once OOC** | helpers that stay through the fight |
| 5 | CORPSE_DESPAWN | vanishes the instant it dies (no corpse) | clean fights with no leftover bodies |
| 6 | CORPSE_TIMED_DESPAWN | corpse stays `action_param3` ms after death | lootable adds |
| 7 | DEAD_DESPAWN | stays until it dies, then despawns | permanent guards that clean up on death |
| 8 | ⭐ MANUAL_DESPAWN | stays forever until **you** despawn it (FORCE_DESPAWN) | boss-controlled adds you remove on death/phase |

> 💡 For normal "summon adds at 50%, give them 60 seconds," use **type 1** with `action_param3 = 60000`.
> For "summon adds the boss controls and removes when it dies," use **type 8** and a DEATH→FORCE_DESPAWN
> row on the boss (or a FORCE_DESPAWN aimed at the adds by entry). The complete-boss file below uses type 8.

---

## TARGET types — on whom

The action needs a target. The target_type picks it; some take params (range, entry, coords).

| id | TARGET | Who it is | Params |
|---|---|---|---|
| 0 | NONE | no target (self-affecting actions) | — |
| 1 | ⭐ SELF | the creature running the script | — |
| 2 | ⭐ VICTIM | its current melee/threat target | — the usual "cast at the player" |
| 3 | HOSTILE_SECOND_AGGRO | #2 on the threat list | — hit the off-tank/healer |
| 4 | ⭐ HOSTILE_RANDOM | a random hostile in combat | — spread damage |
| 5 | ⭐ ACTIONINVOKER | the unit that **triggered** this event (e.g. who clicked the gossip, who cast at it) | — |
| 6 | HOSTILE_RANDOM_NOT_TOP | random hostile, not the tank | — |
| 7 | ⭐ POSITION / ACTION_INVOKER_VEHICLE | a fixed x/y/z (params) or invoker's vehicle | target_param x/y/z |
| 8 | CREATURE_RANGE (alt) | (see 9) | — |
| 9 | ⭐ CREATURE_RANGE | creatures of an entry within a range | p1 = entry, p2 = min, p3 = max yards |
| 10 | CREATURE_GUID | one specific creature by GUID | p1 = guid, p2 = entry |
| 11 | ⭐ CREATURE_DISTANCE / STORED | creatures of an entry within a distance, **or** a previously stored target | p1 = entry, p2 = dist |
| 12 | STORED | a target saved earlier with STORE_TARGETS | p1 = stored id |
| 13 | GAMEOBJECT_RANGE | gameobjects of an entry in range | p1 = entry, p2 = dist |
| 14 | GAMEOBJECT_GUID | a specific gameobject | p1 = guid |
| 15 | GAMEOBJECT_DISTANCE | gameobjects within a distance | p1 = entry, p2 = dist |
| 16 | INVOKER_PARTY | the invoker's whole party/raid | — buff the group |
| 17 | PLAYER_RANGE | players within a range | p1 = min, p2 = max |
| 18 | PLAYER_DISTANCE | players within a distance | p1 = dist |
| 19 | CLOSEST_CREATURE | nearest creature of an entry | p1 = entry, p2 = dist, p3 = dead? |
| 20 | CLOSEST_GAMEOBJECT | nearest gameobject of an entry | p1 = entry, p2 = dist |
| 21 | CLOSEST_PLAYER | nearest player | p1 = dist |
| 22 | ACTION_INVOKER_VEHICLE | the invoker's vehicle | — |
| 23 | OWNER_OR_SUMMONER | who summoned/owns this creature | — pets/adds talk to their boss |
| 24 | THREAT_LIST | everyone on the threat list | — true AoE-to-all |
| 26 | CLOSEST_ENEMY | nearest enemy | p1 = dist |
| 27 | CLOSEST_FRIENDLY | nearest friendly | p1 = dist |

> 💡 **STORE_TARGETS pattern:** ACTION `STORE_TARGETS` (id ~ varies) saves a set of targets under a number;
> later rows use TARGET 11/12 (STORED) to act on the *same* units. Great for "mark these 3 adds, then make
> all 3 enrage together." For most fights you'll only need SELF, VICTIM, HOSTILE_RANDOM, and ACTIONINVOKER.

---

## creature_text — every spoken line

ACTION 1 (TALK) doesn't contain the words — it points at a **GroupID** in `creature_text`. This keeps text
out of the script and lets one line have random variants. Full column reference:

| Column | What it does |
|---|---|
| `CreatureID` | the creature's `entry` these lines belong to |
| `GroupID` | the "line number" — **this is what ACTION 1's `action_param1` selects** (0,1,2…) |
| `ID` | a variant **within** a group (0,1,2…); SmartAI rolls one at random by Probability |
| `Text` | the actual words. `%s` = the creature's name (for emotes), `$n` = player name |
| `Type` | **how it's delivered** — see the table below |
| `Language` | 0 = Universal (everyone reads it). 1 = Orcish, 7 = Common, etc. |
| `Probability` | weight for picking among variants in a group (0 = equal weight) |
| `Emote` | an emote to play *while* speaking (e.g. 5 = talk, 1 = wave) |
| `Duration` | how long the bubble shows (ms) |
| `Sound` | a sound id to play with the line (voiceover) |
| `BroadcastTextId` | link to `broadcast_text` for localized/voiced lines (advanced/localization) |
| `comment` | your label |

### `Type` values (delivery channel)

| Type | Channel | Looks like |
|---|---|---|
| 12 | ⭐ SAY | white text, nearby only — chatter |
| 14 | ⭐ YELL | red text, whole area — aggro/boss lines |
| 15 | TEXT_EMOTE | "Creature does X." in chat | 
| 16 | ⭐ BOSS_EMOTE | orange screen-wide emote ("%s enrages!") |
| 13 | WHISPER | private to one player |
| 17 | BOSS_WHISPER | dramatic whisper to one player |

So in a script, `action_type=1, action_param1=0` says **GroupID 0**; `action_param1=1` says GroupID 1, etc.

```sql
INSERT INTO creature_text
  (CreatureID, GroupID, ID, Text, Type, Language, Probability, Emote, comment) VALUES
  (900100, 0, 0, 'The pack hungers!',     14, 0, 100, 0, 'aggro yell'),       -- GroupID 0
  (900100, 1, 0, 'The hunt... ends...',   14, 0, 100, 0, 'death yell'),       -- GroupID 1
  (900100, 2, 0, 'Snarl!',                12, 0, 50,  0, 'idle chatter A'),    -- GroupID 2, variant 0
  (900100, 2, 1, 'Growl...',              12, 0, 50,  0, 'idle chatter B');    -- GroupID 2, variant 1
```

> 📸 *Screenshot slot: Keira3's creature_text editor showing the GroupID/ID/Type fields for a boss -> save as assets/shots/08-smartai-creature-text.png*

---

## Worked example A — aggro yell + spell loop + enrage + death line

The classic combat creature. Drop this on a creature whose `AIName='SmartAI'`:

```sql
DELETE FROM smart_scripts WHERE entryorguid = 900100 AND source_type = 0;
INSERT INTO smart_scripts
  (entryorguid, source_type, id, event_type, event_chance, event_param1, event_param2,
   action_type, action_param1, action_param2, target_type, comment) VALUES
  -- on aggro: yell (GroupID 0) ...
  (900100, 0, 0, 4, 100, 0, 0,           1, 0, 0, 1,  'Wolf - aggro - yell line 0'),   -- 4=AGGRO 1=TALK 1=SELF
  -- ... and cast Claw at the victim
  (900100, 0, 1, 4, 100, 0, 0,          11, 16827, 0, 2, 'Wolf - aggro - cast Claw'),  -- 11=CAST 2=VICTIM
  -- every 8-12s in combat: recast Claw
  (900100, 0, 2, 0, 100, 8000, 12000,   11, 16827, 0, 2, 'Wolf - IC - recast Claw'),   -- 0=UPDATE_IC
  -- below 30% HP, once: Enrage on self
  (900100, 0, 3, 2, 100, 0, 30,         11, 8599, 0, 1,  'Wolf - <30% - Enrage'),      -- 2=HEALTH_PCT
  -- on death: yell (GroupID 1)
  (900100, 0, 4, 6, 100, 0, 0,           1, 1, 0, 1,  'Wolf - death - yell line 1');   -- 6=DEATH
```

`.reload smart_scripts`, `.reload creature_text`, then fight it.

> ⚠️ **HEALTH_PCT fires every time the bar dips back into the band.** To make enrage happen *once*, set
> `event_flags = 1` (not-repeatable) on that row.

---

## Worked example B — patrol that talks at a waypoint, fights, then resumes

Full file: [08-smartai-patrol.sql](files/08-smartai-patrol.sql). Patrols use the `waypoints` table (a list
of x/y/z points) plus ACTION 53 (START_WAYPOINT). Stand on each point in-game and type `.gps` to read the
exact coordinates.

```sql
-- the path (point order, coords)
INSERT INTO waypoints (entry, pointid, position_x, position_y, position_z, point_comment) VALUES
  (900210, 1, -8920.0, -130.0, 80.0, 'gate'),
  (900210, 2, -8905.0, -110.0, 80.0, 'corner'),
  (900210, 3, -8905.0,  -80.0, 80.0, 'far post');

-- the script
INSERT INTO smart_scripts (entryorguid, source_type, id, event_type, event_chance,
   event_param1, event_param2, action_type, action_param1, action_param2, action_param3,
   target_type, comment) VALUES
  -- out of combat first tick: start walking path 0, looping
  (900210, 0, 0, 1, 100, 0, 0,  53, 0, 0, 1,  1, 'start patrol (loop)'),        -- 1=UPDATE_OOC 53=START_WAYPOINT
  -- reached point 3: salute
  (900210, 0, 1, 58, 100, 3, 0,  5, 66, 0, 0,  1, 'at point 3 - salute'),       -- 58=WAYPOINT_REACHED 5=PLAY_EMOTE
  -- aggro: yell (combat auto-pauses the patrol)
  (900210, 0, 2, 4, 100, 0, 0,   1, 0, 0, 0,  1, 'aggro yell'),
  -- evade: the path resumes automatically; say a line
  (900210, 0, 3, 7, 100, 0, 0,   1, 1, 0, 0,  1, 'evade - resume line');        -- 7=EVADE
```

SmartAI automatically **pauses** the waypoint walk when combat starts and **resumes** it on evade — you
don't script the pause.

---

## Worked example C — phased boss (the headline feature)

Full file: [08-smartai-phased-boss.sql](files/08-smartai-phased-boss.sql). Phases let one creature have
**different abilities at different times**. Two pieces:

1. **`event_phase_mask`** on a row = which phase(s) the row is *active* in. `0` = always; `1` = phase 1
   only; `2` = phase 2 only; `3` = phases 1 **and** 2 (it's a bitmask, so combine with addition).
2. **ACTION 22 (SET_EVENT_PHASE)** changes the current phase.

```sql
INSERT INTO smart_scripts (entryorguid, source_type, id, link, event_type, event_phase_mask,
   event_chance, event_param1, event_param2, action_type, action_param1, action_param2,
   target_type, comment) VALUES
  -- RESET (or spawn): start in phase 1  -> always set the starting phase here
  (900200, 0, 0, 0, 25, 0, 100, 0, 0,  22, 1, 0,  1, 'reset - phase 1'),                 -- 25=RESET 22=SET_PHASE
  -- PHASE 1 only: Fireball every 6-9s at victim
  (900200, 0, 1, 0, 0,  1, 100, 6000, 9000, 11, 30000, 0,  2, 'P1 - Fireball'),          -- phasemask 1
  -- At 50% HP (once): go to phase 2 + boss emote
  (900200, 0, 2, 1, 2,  0, 100, 0, 50,      22, 2, 0,  1, 'to phase 2'),                  -- links row 1...
  (900200, 0, 3, 0, 61, 0, 100, 0, 0,        1, 1, 0,  1, '...boss emote (linked)'),      -- 61=LINK 1=TALK group1
  -- PHASE 2 only: summon an add once, then AoE every 5-8s
  (900200, 0, 4, 0, 0,  2, 100, 1000, 1000, 12, 900201, 1,  1, 'P2 - summon add'),        -- 12=SUMMON_CREATURE
  (900200, 0, 5, 0, 0,  2, 100, 5000, 8000, 11, 30002, 0,  1, 'P2 - Flame Nova AoE');
```

Set the `<50%` row's `event_flags=1` so the phase flip happens once. Always re-set the phase on **RESET**
(row id 0) so a wipe restarts the fight in phase 1 — forgetting this is the #1 phased-boss bug.

> 📸 *Screenshot slot: the boss visibly switching abilities at 50% (Flame Nova going off in phase 2) -> save as assets/shots/08-smartai-phase-switch.png*

---

## Worked example D — gossip menu that *does* something

Full file: [08-smartai-gossip-summon.sql](files/08-smartai-gossip-summon.sql). A clickable NPC menu that
summons a guardian or buffs the clicker. Three tables build the menu, then SmartAI reacts with event 62
(GOSSIP_SELECT):

```sql
-- make it a gossip NPC and point at a menu
UPDATE creature_template SET AIName='SmartAI', npcflag=1, gossip_menu_id=60220 WHERE entry=900220;

INSERT INTO gossip_menu (MenuID, TextID) VALUES (60220, 60220);
INSERT INTO npc_text (ID, text0_0) VALUES (60220, 'I can call a guardian, or bless you.');
INSERT INTO gossip_menu_option (MenuID, OptionID, OptionIcon, OptionText, OptionType, OptionNpcFlag) VALUES
  (60220, 0, 0, 'Summon a guardian.', 1, 1),
  (60220, 1, 0, 'Bless me.',          1, 1);

-- react to the click
INSERT INTO smart_scripts (entryorguid, source_type, id, link, event_type, event_chance,
   event_param1, event_param2, action_type, action_param1, action_param2, action_param3,
   target_type, comment) VALUES
  -- option 0 -> summon guardian, then close menu
  (900220, 0, 0, 1, 62, 100, 60220, 0, 12, 900201, 8, 60000, 1, 'opt0 - summon'),  -- 62=GOSSIP_SELECT 12=SUMMON
  (900220, 0, 1, 0, 61, 100, 0, 0,      72, 0, 0, 0,        1, 'opt0 - close'),     -- 72=CLOSE_GOSSIP
  -- option 1 -> buff the clicker (ACTIONINVOKER=5), then close
  (900220, 0, 2, 3, 62, 100, 60220, 1, 11, 25898, 0, 0,    5, 'opt1 - bless invoker'),
  (900220, 0, 3, 0, 61, 100, 0, 0,      72, 0, 0, 0,        1, 'opt1 - close');
```

Note **TARGET 5 (ACTIONINVOKER)** — that's "the player who clicked." This is the cleanest way to make a
menu affect *the right player*. See [GameObjects](#11-gameobjects) for clickable objects and
[Phasing & Conditions](#13-phasing-conditions) for gating options by quest/level.

---

## Worked example E — summon adds and have them act on spawn

Two creatures cooperating. The boss summons; the add reacts to **its own** spawn via event 54
(JUST_SUMMONED) and can talk to its summoner via TARGET 23 (OWNER_OR_SUMMONER):

```sql
-- boss: summon two adds at 50% (see example C for the phase wiring)
(900200, 0, 4, 0, 0, 2, 100, 1000, 1000, 12, 900201, 1, 1, 'summon add'),

-- the add (900201): on being summoned, buff itself and charge the nearest player
(900201, 0, 0, 0, 54, 100, 0, 0,  11, 8599, 0, 1,  'add - just summoned - self enrage'),  -- 54=JUST_SUMMONED
(900201, 0, 1, 0, 54, 100, 0, 0,  49, 0,    0, 21, 'add - just summoned - attack nearest player'); -- 49=ATTACK_START 21=CLOSEST_PLAYER
```

For more advanced add-coordination (boss tells all adds to enrage at once) use **ACTION 38 (SET_DATA)** on
the boss paired with **EVENT 38 (DATA_SET)** on the adds, or store the adds and address them with TARGET 11.

---

## The complete walkthrough — "Ashmaw the Charred" from zero to a working fight

The worked examples above each show one technique. Here is **one coherent boss carried all the way
through**, every command in the exact order you run them, with the in-game result at each step. Full file:
[08-smartai-complete-boss.sql](files/08-smartai-complete-boss.sql).

**Scenario:** a custom fire boss, *Ashmaw the Charred* (entry `900300`), that:
Fireballs the tank in phase 1, at 50% HP flips to phase 2 with a boss emote, summons two *Charred Whelp*
adds (entry `900301`), then AoEs the raid with Flame Nova — and the adds self-enrage and charge the nearest
player the moment they spawn.

**Step 0 — make the creatures exist.** Create `900300` (the boss) and `900301` (the add) in
`creature_template` first — see [Creatures](#04-creature). Pick ids in your custom range (this kit reserves
`900000+`). Without the templates the rest will run but the `.npc add` in step 6 fails.

**Step 1 — turn SmartAI on for both:**

```sql
UPDATE creature_template SET AIName='SmartAI' WHERE entry IN (900300, 900301);
```

**Step 2 — write the spoken lines** (aggro yell = GroupID 0, phase emote = GroupID 1, death = GroupID 2):

```sql
DELETE FROM creature_text WHERE CreatureID = 900300;
INSERT INTO creature_text
  (CreatureID, GroupID, ID, Text, Type, Language, Probability, Emote, comment) VALUES
  (900300, 0, 0, 'You will all BURN!',  14, 0, 100, 0, 'aggro yell'),     -- 14 = YELL
  (900300, 1, 0, '%s erupts in flame!', 16, 0, 100, 0, 'phase 2 emote'),  -- 16 = BOSS_EMOTE
  (900300, 2, 0, 'Ash... to ash...',    14, 0, 100, 0, 'death yell');
```

**Step 3 — the boss script.** Row 0 re-sets phase 1 on RESET (wipe-safe). Rows tagged `event_phase_mask=1`
only run in phase 1, `=2` only in phase 2. The 50% row uses `event_flags=1` so the flip happens once:

```sql
DELETE FROM smart_scripts WHERE entryorguid = 900300 AND source_type = 0;
INSERT INTO smart_scripts
  (entryorguid, source_type, id, link, event_type, event_phase_mask, event_chance,
   event_flags, event_param1, event_param2, action_type, action_param1, action_param2,
   action_param3, target_type, comment) VALUES
  (900300,0,0,0, 25,0,100,0, 0,0,    22,1,0,0,    1,'reset -> phase 1'),               -- 25 RESET, 22 SET_PHASE
  (900300,0,1,0,  4,0,100,0, 0,0,     1,0,0,0,    1,'aggro yell'),                      -- 4 AGGRO, 1 TALK g0
  (900300,0,2,0,  0,1,100,0, 6000,9000, 11,30000,0,0, 2,'P1 Fireball @victim'),         -- phase 1 only
  (900300,0,3,4,  2,0,100,1, 0,50,   22,2,0,0,    1,'to phase 2 (once)'),               -- 50% HP, flags=1, links row 4
  (900300,0,4,0, 61,0,100,0, 0,0,     1,1,0,0,    1,'phase 2 emote (linked)'),          -- 61 LINK, TALK g1
  (900300,0,5,0,  0,2,100,1, 1000,1000, 12,900301,8,60000, 1,'P2 summon add A'),        -- phase 2, type 8
  (900300,0,6,0,  0,2,100,1, 1000,1000, 12,900301,8,60000, 1,'P2 summon add B'),
  (900300,0,7,0,  0,2,100,0, 5000,8000, 11,30002,0,0, 24,'P2 Flame Nova AoE'),          -- 24 THREAT_LIST
  (900300,0,8,0,  6,0,100,0, 0,0,     1,2,0,0,    1,'death yell');                      -- 6 DEATH, TALK g2
```

**Step 4 — the add script** reacts to its own spawn (event 54) and charges the closest player (target 21):

```sql
DELETE FROM smart_scripts WHERE entryorguid = 900301 AND source_type = 0;
INSERT INTO smart_scripts
  (entryorguid, source_type, id, event_type, event_chance, action_type, action_param1,
   target_type, target_param1, comment) VALUES
  (900301,0,0, 54,100, 11,8599, 1,0,  'add - summoned - self enrage'),    -- 54 JUST_SUMMONED, CAST self
  (900301,0,1, 54,100, 49,0,   21,40, 'add - summoned - charge nearest'); -- 49 ATTACK_START, 21 CLOSEST_PLAYER
```

**Step 5 — apply it all live (no restart):**

```
.reload creature_template
.reload smart_scripts
.reload creature_text
```

**Step 6 — test it:**

```
.npc add 900300
```

then attack the boss. **Expected, in order:** it yells *"You will all BURN!"* on aggro and starts throwing
Fireballs at whoever has aggro. Bring it to 50% — the screen-wide orange emote *"Ashmaw the Charred erupts
in flame!"* fires once, two Charred Whelps appear and immediately charge the nearest player, and the boss
begins Flame Nova on everyone. Kill it — it yells *"Ash... to ash..."*. Wipe to it instead and pull again:
because row 0 re-sets phase 1 on RESET, it starts over in phase 1 with full Fireballs — **not** stuck in
phase 2. That single RESET row is the difference between a working boss and the most common SmartAI bug.

> 📸 *Screenshot slot: Ashmaw at 50% with the boss emote on screen and two whelps charging -> save as assets/shots/08-smartai-ashmaw-phase2.png*

If any step misbehaves, run [08-smartai-debug.sql](files/08-smartai-debug.sql) (set `@entry := 900300`) — it
checks AIName, that your rows exist on `source_type 0`, that TALK GroupIDs match `creature_text`, and that a
RESET phase row exists.

---

## Linking rows and phases (the two power features)

**Linking (`link` + EVENT 61):** one event, several actions. Put the real event on row N; on row N+1 set
`event_type=61` and on row N set `link = <id of N+1>`. Row N+1 runs immediately after N with the *same*
trigger — handy because each row has only one action. Chain as deep as you like (N→N+1→N+2…).

**Phases (`event_phase_mask` + ACTION 22):** as in example C. Rules of thumb:
- Always set the starting phase on **EVENT 25 (RESET)** and re-set it on **EVENT 7 (EVADE)**.
- `event_phase_mask` is a **bitmask**: 1, 2, 4, 8… Add them to be active in several phases (`3` = 1+2).
- Up to phases 1–9 (mask up to 512). More than 3–4 phases gets hard to read — consider Eluna instead.

---

## SmartAI vs Eluna — when to use which

| | SmartAI | [Eluna](#05-lua) |
|---|---|---|
| Form | DB rows, no code | Lua scripts |
| Best for | combat, patrols, phases, gossip-to-action, summons (80% of NPCs) | math, state, cross-system logic, world events |
| Reload | `.reload smart_scripts` (live) | `.reload eluna` (live) |
| Editor | **Keira3** visual dropdowns | any text editor |
| Ceiling | the fixed event/action list | unlimited |

They **coexist** — a creature can run SmartAI *and* be touched by Eluna hooks. Reach for Eluna only when
the event/action list genuinely can't express what you want.

---

## Tools

| Tool | Use |
|---|---|
| **Keira3** | the web DB editor with full SmartAI dropdowns — author scripts without memorizing numbers |
| **HeidiSQL / MySQL Workbench** | run/inspect the SQL directly; bulk-edit rows |
| **`.gps`** (in-game GM) | read exact x/y/z for waypoints / MOVE_TO_POS |
| **`.npc info`** | a spawned creature's entry **and GUID** (for negative-GUID scripts) |
| **`.reload smart_scripts` / `creature_text` / `waypoints`** | apply changes live, no restart |
| **`.debug send` / SmartAI debug logging** | trace which events/actions actually fire |
| **AzerothCore SmartAI wiki** | the authoritative, version-correct number reference (link below) |

Authoritative reference: **[AzerothCore SmartAI / smart_scripts](https://www.azerothcore.org/wiki/smart-scripts)**.
The TrinityCore wiki ([SMART_SCRIPTS](https://trinitycore.atlassian.net/wiki/spaces/tc/pages/2130077/smart+scripts))
uses the same enum — numbers match; only a handful of newer actions differ between forks.

---

## Things to try

- **The complete "Ashmaw" boss** above, applied end to end — start from
  [08-smartai-complete-boss.sql](files/08-smartai-complete-boss.sql), then change the spells/lines.
- **A two-phase boss** that flips abilities and summons adds at 50% — start from
  [08-smartai-phased-boss.sql](files/08-smartai-phased-boss.sql).
- **A patrolling guard** that salutes at a waypoint and resumes its route after a fight
  ([08-smartai-patrol.sql](files/08-smartai-patrol.sql)).
- **A gossip NPC** that buffs the clicker and summons a guardian
  ([08-smartai-gossip-summon.sql](files/08-smartai-gossip-summon.sql)).
- **An ambusher** using EVENT 10 (OOC_LOS) to leap out and attack when a player walks near.
- **A caster** that uses ACTION 21 (ALLOW_COMBAT_MOVEMENT = 0) to stand still and nuke, and EVENT 23
  (TARGET_CASTING) to interrupt the player.
- **Random chatter** — one creature_text GroupID with three ID variants and an UPDATE_OOC timer.

---

## AzerothCore vs TrinityCore — the differences that actually matter

The SmartAI **engine, enum numbers, and `smart_scripts` columns are shared** between the two cores on
3.3.5 — a script written for one almost always runs on the other unchanged. The real differences are around
it:

| Topic | AzerothCore | TrinityCore |
|---|---|---|
| World DB name | `acore_world` | `world` |
| `creature_text` columns | `CreatureID`, `GroupID`, `ID`, `Text`, `Type`, `BroadcastTextId` | same casing on current TC; some **older** dumps used lowercase `entry`/`groupid` — `DESCRIBE creature_text;` to be sure |
| Reload commands | `.reload smart_scripts` / `creature_text` / `waypoints` | identical |
| Waypoints table | `waypoints` (and `waypoint_data` for the path engine) | `waypoints` + `waypoint_data`; column names match |
| SmartAI debug logger | `Logger.scripts.ai.sai` in `worldserver.conf` | `Smartscript`/`scripts.ai` logger in `worldserver.conf` |
| Newest action/event ids | a handful of high ids differ by fork & date | likewise — **always trust the Keira3 dropdown for your build** |
| Module hooks | AC modules can extend SmartAI via C++ ([Modules](#16-modules)) | TC uses in-tree scripts ([C++](#20-cpp)) |

In practice: write the SQL against your core's **world DB name**, verify `creature_text` casing once with
`DESCRIBE`, and confirm any unusual action number in Keira3. Everything else ports directly.

---

## Troubleshooting — if it didn't work

Run [08-smartai-debug.sql](files/08-smartai-debug.sql) first; it covers most of these mechanically.

| Symptom | Likely cause | Fix |
|---|---|---|
| Creature does nothing at all (just melees) | `AIName` isn't exactly `'SmartAI'` (NULL, `''`, `'EventAI'`, or a C++ name) | `UPDATE creature_template SET AIName='SmartAI' WHERE entry=…;` then `.reload creature_template` and respawn |
| Rows exist in the DB but never fire | wrong `source_type` (e.g. `9` = timed_actionlist library nothing calls), or you scripted a **negative GUID** that doesn't match the spawn | use `source_type 0` with the positive `entry`; check `.npc info` for the real GUID |
| Edits "don't take" after `.reload` | the creature is **mid-fight** and keeps its old script until it resets | let it evade, or `.npc del` + `.npc add`, or just respawn it |
| TALK action is silent | no matching `creature_text`, or `action_param1` GroupID ≠ a real `GroupID` | add the `creature_text` row; make GroupIDs line up; `.reload creature_text` |
| Enrage/phase flip fires repeatedly | HEALTH_PCT re-enters the band every tick and the row has `event_flags=0` | set `event_flags=1` (NOT_REPEATABLE) on that row |
| After a wipe the boss starts in the wrong phase | no SET_EVENT_PHASE on EVENT 25 (RESET) / EVENT 7 (EVADE) | add row id 0: `event 25 -> action 22 (phase 1)` |
| Spell action does nothing / casts wrong thing | spell id not in your DBC, target can't be hit (e.g. VICTIM while OOC), or an action **id shifted** by fork | verify spell in [Spells](#09-spells); pick a valid target_type; confirm the action number in Keira3 |
| Summoned adds vanish instantly or never leave | wrong `summon type` in `action_param2` | use type **1** + a despawn timer in `action_param3`, or type **8** + a FORCE_DESPAWN you control |
| Gossip click does nothing | `npcflag` not set to gossip, `gossip_menu_id` not pointing at the menu, or event 62's `event_param1/2` ≠ MenuID/OptionID | set `npcflag=1` + `gossip_menu_id`; match MenuID/OptionID exactly; `.reload creature_template` |
| Patrol won't start | path id wrong in START_WAYPOINT, or no `waypoints` rows for that entry | check `waypoints.entry` matches; start it from an UPDATE_OOC (event 1) row |
| `creature_text` INSERT errors "Unknown column" | core/schema casing mismatch (`CreatureID` vs `entry`) | `DESCRIBE creature_text;` and match the exact casing |

---

## Common mistakes & gotchas

- **Forgot `AIName='SmartAI'`** — rows exist but nothing happens. Set it and `.reload creature_template`.
- **Wrong `source_type`** — 0 for creatures; using 9 by accident makes the rows a "library" nothing calls.
- **TALK shows nothing** — `creature_text` missing, or the GroupID in `action_param1` doesn't match a
  `GroupID` row.
- **Phase never resets** — no SET_PHASE on EVENT 25/7, so after a wipe the boss is stuck in phase 2.
- **HEALTH_PCT re-fires** — set `event_flags=1` to make once-only triggers actually fire once.
- **Spell does nothing** — the spell id doesn't exist on your core, or the target_type can't be hit (e.g.
  casting on VICTIM out of combat). Check [Spells](#09-spells).
- **Edited but no change** — you reloaded but the creature is mid-fight; respawn it or let it evade.
- **Reload vs restart** — `.reload smart_scripts` is *live* and enough for SmartAI/text/waypoint edits. You
  only need a worldserver **restart** if you changed something the core reads at startup (a `.conf` value,
  a new C++ script). SmartAI itself never needs a restart.
- **`event_phase_mask` is a bitmask, not a number** — `event_phase_mask=3` means phases **1 AND 2**, not
  "phase 3." Phase 3 is mask `4`. Add masks to span phases; never type the phase index expecting a value.
- **Signed vs unsigned `entryorguid`** — a **positive** value = the template `entry` (every spawn);
  a **negative** value = one specific spawn's GUID. Mixing them up scripts the wrong thing (or nothing).
- **Custom id ranges** — keep your `entry`, `gossip_menu_id`, and `npc_text` ids in your reserved custom
  range (this kit uses `900000+`) so a core update never overwrites them. See [Reference](#37-reference).
- **`event_chance=0` = never** — leave it `100` unless you genuinely want a random chance. A blank/0 chance
  silently disables the row.
- **Timers are milliseconds** — `8000` is 8 seconds, not 8 minutes. A "12" you meant as 12s does nothing
  visible because it re-fires ~80× a second.
- **Type 12 vs 14 for text** — SAY (12) is local white chat; YELL (14) is zone-wide red. A boss line set to
  SAY looks broken because raiders 30 yards back never see it. Boss lines = 14 or 16.
- **One action per row** — there is no "do two things" in a single row. Use `link` + EVENT 61 to chain a
  second action onto the same trigger.

---

## FAQ

**Q: Do I need to restart the server after editing a SmartAI script?**
No. `.reload smart_scripts` (and `.reload creature_text` / `.reload waypoints` for those tables) applies
changes live. A restart is only needed for `.conf` changes or new compiled C++. The catch: a creature
**already in combat** keeps its old script until it resets — respawn it or let it evade to see the change.

**Q: How do I make an event happen only once per fight?**
Set `event_flags = 1` (NOT_REPEATABLE) on that row. Essential for enrages, phase flips, and "summon adds at
50%" — without it, HEALTH_PCT re-fires every tick the bar sits in the band.

**Q: My add despawns the instant the fight gets going — or never leaves. Why?**
That's the `summon type` in SUMMON_CREATURE's `action_param2`. Use **type 1** with a despawn timer in
`action_param3` (e.g. `60000` for 60s) for normal timed adds, or **type 8** (manual) for adds the boss
controls and removes itself. See the SUMMON_CREATURE type table above.

**Q: How do I make a gossip option only show for players on a certain quest / level?**
SmartAI reacts to the click (event 62) but doesn't gate the menu. Gating is done with the `conditions`
table — see [Phasing & Conditions](#13-phasing-conditions). SmartAI handles *what happens*; conditions
handle *who sees the option*.

**Q: Can one creature use both SmartAI and Eluna?**
Yes. They coexist — `AIName='SmartAI'` runs the DB script while [Eluna](#05-lua) hooks can also fire on the
same creature's events. Use SmartAI for bread-and-butter behavior and reach for Eluna only when the fixed
event/action list can't express your logic (heavy math, persistent state, cross-system world events).

**Q: A tutorial's action number casts the wrong spell on my server — did I do something wrong?**
Probably not. A handful of action/event ids differ between cores and forks (and across dates within a fork).
Open the script in **Keira3**, which maps name↔number for *your exact build*, and trust that over any written
table. The tables here cover the common, stable ids; the very high/new ids are the ones that drift.

**Q: How do I make a boss talk to one specific player (the clicker, or the one it's tanking)?**
Pick the right `target_type`: TARGET 5 (ACTIONINVOKER) = the player who triggered the event; TARGET 2
(VICTIM) = its current threat target; TARGET 21 (CLOSEST_PLAYER) = nearest player. Pair with a WHISPER
(Type 13) or BOSS_WHISPER (Type 17) `creature_text` line for a private message.

---

## Your SmartAI checklist
- [ ] `creature_template.AIName = 'SmartAI'` set + reloaded
- [ ] `smart_scripts` rows use the right `source_type` (0 = creature) and a positive `entryorguid`
- [ ] Every row has a clear `comment`
- [ ] TALK actions point at real `creature_text` GroupIDs with the right `Type` (12/14/16)
- [ ] Combat timers use UPDATE_IC; idle/patrol uses UPDATE_OOC
- [ ] Once-only events (enrage, phase flip) have `event_flags = 1`
- [ ] Phased fights set the start phase on RESET **and** EVADE
- [ ] Waypoint coords pulled with `.gps`; gossip menus wired in `gossip_menu`/`_option`/`npc_text`
- [ ] Verified live with `.reload smart_scripts` + `.reload creature_text` and an actual fight
- [ ] Checked any unusual action number against the Keira3 dropdown / AzerothCore wiki for your core

---

## ✅ You learned
- The SmartAI model: **EVENT → ACTION → TARGET**, one row per behavior in `smart_scripts`, turned on with
  **`AIName='SmartAI'`**.
- **`source_type`** (0 creature, 1 gameobject, 2 areatrigger, 9 timed_actionlist) and every core column of
  a row.
- As-complete-as-practical reference **tables for EVENT, ACTION, and TARGET types**, each with what it does
  and a why/example — identical numbers on AzerothCore and TrinityCore (with the few fork caveats).
- **`creature_text`** in full (GroupID/ID/Text/Type/Language/Probability/Emote/Sound) and how TALK selects
  a line by GroupID.
- **Phases** (`event_phase_mask` + SET_EVENT_PHASE) and **linking** (`link` + EVENT 61).
- Worked examples for **combat loops, patrols, phased bosses, gossip-to-action, and summoned adds**, plus
  the tools, things to try, and the mistakes that bite everyone once.

Next: [Custom Spells & Visual Effects](#09-spells) — make magic of your own.
