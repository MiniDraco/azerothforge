<!-- pass2-complete -->
# Loose Ends — Every Remaining System

> **The one idea:** almost every "small" 3.3.5 system is just a few DB rows hung off a creature, an item, a
> quest, or a zone — once you can read a reference table, you can wire any of them in an afternoon.

![Each loose-ends system attaches to a central hub (mostly creature_template) and is wired through a few DB tables, with optional DBC edits for graveyards and item randomization](assets/38-loose-ends.svg)

This is the "everything else" lesson — the systems that don't each need a full chapter but absolutely come
up the moment you build a real realm. Spirit healers so death isn't a dead end. NPCs that hold your custom
sword. Guards that patrol. Talk menus with no Lua. Drops that roll "...of the Bear". Mail that pays out vote
rewards while players are offline. Rares that rotate. Escort and daily quests. Guild perks. After this, there
is no common 3.3.5 mechanic left uncovered.

Everything here builds on earlier lessons — read [Engine Setup](#01-engine) for where files live, [Custom
Creature](#04-creature) for the creature pipeline, [Items](#03-item) for item entries, [Eluna
Scripting](#05-lua) and [SmartAI](#08-smartai) for behavior, [Conditions](#13-phasing-conditions) for gating,
and [Server Config & Rates](#30-server-config) for the knobs. Every downloadable file below is complete,
commented, and ready to apply.

> 💡 **Core differences up front:** AzerothCore and TrinityCore share ~95% of these schemas. Where a column
> name differs (e.g. the `creature` table's spawn-id column is `id1` on AzerothCore, `id` on TrinityCore, and
> `SpecialFlags` lives in `quest_template_addon` on both modern cores), it's called out inline. When an
> `INSERT` errors on a column name, that's almost always the difference.

Quick AC vs TC map for this lesson's tables (only the differences that actually bite):

| Topic | AzerothCore | TrinityCore | Note |
|---|---|---|---|
| Creature spawn id column | `creature.id1` | `creature.id` | TC keeps a single `id`; AC supports up to `id1..id4` for spawn groups |
| Creature model | `creature_template_model` row | older TC: `creature_template.modelid1..4` | modern TC also has `creature_template_model` |
| Quest special flags | `quest_template_addon.SpecialFlags` | `quest_template_addon.SpecialFlags` | same on both modern cores; old TC had it on `quest_template` |
| Graveyard table | `game_graveyard` (+ `Comment`) | `game_graveyard` | TC older builds may lack `Comment` |
| Graveyard reload | `.reload graveyard_zone` | `.reload all` / restart | TC has fewer granular graveyard reloads |
| Gossip text id | `OptionBroadcastTextID` | `OptionBroadcastTextID` | both; localized via `broadcast_text` |
| Eluna availability | bundled module | needs the Eluna patch/build | mail/guild Lua assumes Eluna is present ([Lua](#05-lua)) |

---

## 1. Graveyards & Spirit Healers

When a player dies they become a **ghost** and must run back to their body — from a **graveyard**. If your
custom zone ([World Editing](#15-world-editing)) has no graveyard assigned, players release to the nearest one
the core can find, which is often on the wrong continent. So every custom zone needs three things: a
graveyard **location**, a **zone→graveyard link**, and a **spirit healer** to resurrect at.

📄 Download: [files/38-loose-ends-graveyard.sql](files/38-loose-ends-graveyard.sql)

A graveyard *location* is fundamentally a `WorldSafeLocs.dbc` entry. Thousands ship in the DBC already; you
only edit the DBC when you want a brand-new spot (see the DBC notes file). The SQL tables mirror and link it.

| Table / column | Meaning | Why / example |
|---|---|---|
| `game_graveyard.ID` | graveyard id (matches a WorldSafeLocs.dbc id) | the handle everything else points at |
| `game_graveyard.Map` | continent/map id | `0` Eastern Kingdoms, `1` Kalimdor, `571` Northrend |
| `game_graveyard.x/y/z` | world coords of the graveyard | where the ghost spawns to run back |
| `game_graveyard.Comment` | free-text label (AC) | name it so you can find it later; TC older builds omit this column |
| `graveyard_zone.ID` | which graveyard | links to `game_graveyard.ID` |
| `graveyard_zone.GhostZone` | the zone id ghosts release from | `.gps` in-game shows a zone id |
| `graveyard_zone.Faction` | `0` any, `1` Horde, `2` Alliance | give each faction its own graveyard in a contested zone |
| `creature_template.npcflag` bit `16384` | `UNIT_NPC_FLAG_SPIRITHEALER` | the flag that makes an NPC a spirit healer |
| `creature_template.npcflag` `16385` | spirit healer **+ gossip** | add `+1` so it can greet/teleport too |
| spirit-healer model `16542` | the classic translucent angel | use it so the NPC reads as a spirit healer |
| `unit_flags` bit `33554432` (`0x2000000`) | `UNIT_FLAG_NOT_SELECTABLE`/ghost-visible | living players can't see/click spirit healers |
| `creature_template.faction` `35` | "friendly to everyone" | both factions can resurrect at it |
| `creature_template.type` `1` (Humanoid) | unit type | not strictly required, but keeps it clean |

The spirit healer is just a creature with `npcflag = 16384` placed *at* the graveyard coords so the ghost
arrives next to it. Add `+1` for gossip if you want it to greet. Faction `35` makes it friendly to everyone.

> 💡 **Find a zone id fast:** stand in your custom zone and type `.gps`. It prints map, zone, and area ids,
> plus your exact x/y/z — copy those straight into `game_graveyard`.

> ⚠️ A custom WorldSafeLocs.dbc entry must be in **both** the server's `dbc/` folder *and* a client patch MPQ
> ([Textures & MPQ](#02-texture)). If only the server has it, the client's "release spirit" map won't know
> where to send the ghost and it desyncs.

📸 *Screenshot slot: a player ghost standing in front of the custom spirit healer at the new graveyard → save as assets/shots/38-loose-ends-graveyard.png*

---

## 2. Creature Equipment (NPCs holding weapons)

To make an NPC visibly wield your custom blade, a shield, a torch, or a fishing pole, use
`creature_equip_template`. It is **purely cosmetic** — it shows the item's 3D model on the NPC and does
nothing to its damage.

📄 Download: [files/38-loose-ends-equipment.sql](files/38-loose-ends-equipment.sql)

| Column | Meaning | Why / example |
|---|---|---|
| `CreatureID` | the creature entry | which NPC this set is for |
| `ID` | set number (1, 2, 3…) | one NPC can have multiple alternate sets |
| `ItemID1` | **main hand** item entry | `90000` = your custom sword from [Items](#03-item) |
| `ItemID2` | **off hand** item entry | a shield (`2362`) or an off-hand weapon |
| `ItemID3` | **ranged / relic** item entry | a bow, gun, wand, thrown, or relic |
| `creature_template.equipment_id` | which set to use by default | `1` = set ID 1, `0` = unarmed, `-1` = random |
| `creature.equipment_id` (spawn) | per-spawn override | this one guard holds a banner; others don't |

Any item with a model works: a **torch** (`6478`) for a night guard, a **fishing pole** (`6256`) for a docks
NPC, a quest item, even a custom-art item. To swap an NPC's weapons mid-fight, SmartAI action `78`
(`SMART_ACTION_SET_EQUIPMENT`) points it at a different set ID.

> 💡 Item display ≠ item stats. If you want the NPC to *hit harder* with that sword, that's combat stats on
> `creature_template` (mindmg/maxdmg), not equipment.

---

## 3. Waypoints, Patrols & Formations

Three layered ways to make creatures move, from simplest to most scripted.

📄 Download: [files/38-loose-ends-waypoints.sql](files/38-loose-ends-waypoints.sql)

**MovementType** on a spawn decides the baseline:

| `creature.MovementType` | Behavior | Why / example |
|---|---|---|
| `0` | idle (stands still) | shopkeepers, quest givers |
| `1` | random within `wander_distance` | ambient wildlife, town crowds |
| `2` | waypoint path | guards on a beat, patrols |

### A) Simple patrol — `waypoint_data`
For a single hand-placed spawn, set `MovementType = 2` and list ordered points in `waypoint_data`, **keyed by
that spawn's GUID**.

| `waypoint_data` column | Meaning | Why / example |
|---|---|---|
| `id` | the spawn GUID this path belongs to | one path per spawned creature |
| `point` | step order (1, 2, 3…) | the route; loops back to 1 automatically |
| `position_x/y/z` | the point's coords | record with `.wp` tools, don't hand-type |
| `orientation` | facing at that point | face a door/NPC while paused |
| `delay` | pause in **ms** at this point | `3000` = stop and look around for 3s |
| `move_type` | `0` walk, `1` run, `2` land, `3` takeoff | run between far points; takeoff for flyers |
| `action` / `action_chance` | SmartAI action to fire here | emote/say at a specific point |

### B) Scripted walk — SmartAI `START_WAYPOINT`
For cutscene-style movement ([Cutscenes](#14-cutscenes)) use **SmartAI**: set `AIName = 'SmartAI'`, store the
path in the `waypoints` table (keyed by **entry**), and trigger it with action `53`
(`SMART_ACTION_WP_START`). This is the "villain strides to the throne on spawn" pattern.

| SmartAI movement action | Does | Why / example |
|---|---|---|
| `53` `WP_START` | begin a waypoints path | param2 = path id; param1 = run/walk |
| `54` `WP_PAUSE` | pause the path | hold mid-walk for dialogue |
| `55` `WP_STOP` | stop the path entirely | end an escort early |
| `56` `WP_RESUME` | continue a paused path | resume after a scripted beat |
| event `40` `WAYPOINT_REACHED` | react to reaching a point | "on reach WP3, give quest credit" |

### C) Formations — `creature_formation`
Make followers hold a fixed offset around a leader so a **pack moves as one unit**. Keyed by the leader's
GUID; the leader points at itself with dist/angle 0.

| `creature_formation` column | Meaning | Why / example |
|---|---|---|
| `leaderGUID` | the pack leader's spawn GUID | everyone formats on this one |
| `memberGUID` | a member's spawn GUID | include the leader (pointing at itself) |
| `dist` | yards from leader | `3` = tight escort, `8` = loose patrol |
| `angle` | degrees offset from leader's facing | `120`/`240` for a V; `180` for trailing |
| `groupAI` | bitmask: `1` members assist, `2` leader assists, `4` idle-sync | a war party that aggros together |

> 💡 **Record paths in-game instead of typing coords.** Walk the route as a GM with `.wp add` at each point,
> then `.wp load` to attach it — far faster and more accurate than guessing x/y/z.

📸 *Screenshot slot: a guard formation patrolling a custom town in a V-shape → save as assets/shots/38-loose-ends-formation.png*

---

## 4. DB-Driven Gossip (no Lua)

You can build talk menus entirely in SQL — the classic alternative to [Eluna](#05-lua) gossip. Use DB gossip
for **static** menus (vendors, lore, teleporters); use Eluna when the options must change based on runtime
state.

📄 Download: [files/38-loose-ends-gossip.sql](files/38-loose-ends-gossip.sql)

| Table | Role | Why / example |
|---|---|---|
| `npc_text` | the spoken/greeting text rows | the words the NPC "says" |
| `gossip_menu` | binds a `MenuID` to an `npc_text` greeting | the menu's identity |
| `gossip_menu_option` | the clickable lines + their actions | "Show me your wares", "Tell me about…" |
| `creature_template.gossip_menu_id` | wires the NPC to a `MenuID` | the link that makes it all show up |

Key option columns:

| `gossip_menu_option` column | Meaning | Why / example |
|---|---|---|
| `MenuID` | which menu this line belongs to | matches `gossip_menu.MenuID` |
| `OptionID` | line order/index | also the `conditions` SourceEntry |
| `OptionIcon` | the icon: `0` chat, `1` vendor, `2` taxi, `3` trainer, `5` binder | visual cue for the line |
| `OptionText` | the clickable label | "Fly me to the capital." |
| `OptionType` | the action: `1` gossip/sub-menu, `3` vendor, `5` banker, `8` innkeeper, `18` battlemaster | what clicking does |
| `OptionNpcflag` | npcflag the action needs | a vendor option needs the creature to have npcflag `128` |
| `OptionBroadcastTextID` | localized text id for the line | use for translated realms ([Localization](#35-localization)); overrides `OptionText` |
| `BoxText` | confirmation-popup body | "This costs 10g. Continue?" before the action runs |
| `BoxMoney` | copper charged on click | charge to teleport/learn; `0` = free |
| `BoxCoded` | `1` = require a typed password | gate a secret/staff option behind a code |
| `ActionMenuID` | sub-menu to open (when `OptionType 1`) | chain menus: main → "Lore" sub-menu |
| `ActionPoiID` | map flag (point of interest) to show | "show me on the map" options |

Full `OptionType` (gossip action) values worth knowing:

| `OptionType` | Action | Why / example |
|---|---|---|
| `0` | none (plain text line) | a non-clickable info line |
| `1` | gossip / open sub-menu | branch to `ActionMenuID` |
| `2` | quest giver | rarely set by hand; quests auto-add |
| `3` | vendor (needs npcflag `128`) | "Show me your wares" |
| `4` | taxi/flightmaster (npcflag `8192`) | flight node |
| `5` | banker (npcflag `131072`) | open the bank |
| `6` | inn / set hearth (npcflag `65536`) | innkeeper bind |
| `7` | gossip + tabard (guild master) | guild tabard vendor |
| `8` | innkeeper (open inn UI) | spirit-of-redemption-style inn |
| `9` | bank | alt bank action |
| `10` | talent wipe / unlearn | "unlearn my talents" (npcflag `33554432`) |
| `16` | auctioneer (npcflag `2097152`) | open the AH |
| `18` | battlemaster (npcflag `1048576`) | queue for a BG |
| `20` | stable master (npcflag `4194304`) | hunter pet stable |
| `21` | learn dual spec | dual-talent trainer |

**Gate an option** with `conditions` ([Conditions](#13-phasing-conditions)) using
`SourceTypeOrReferenceId = 15` (`CONDITION_SOURCE_TYPE_GOSSIP_MENU_OPTION`), `SourceGroup = MenuID`,
`SourceEntry = OptionID`. Example: only show "Fly me to the capital" to players who completed a quest.

> ⚠️ The action and the creature's `npcflag` must agree. A "Show me your wares" option (`OptionType 3`/vendor)
> does nothing unless the creature also has the vendor npcflag bit `128`. Set both.

> 💡 **Reload without a restart:** after editing these tables run `.reload gossip_menu`,
> `.reload gossip_menu_option`, `.reload npc_text`, and `.reload conditions`, then re-open the NPC.

---

## 5. Item Randomization ("Sword of the Bear")

Make a drop roll a random stat suffix or property each time it drops. Two DBC-backed systems, both pointed at
from `item_template`.

📄 Download: [files/38-loose-ends-item-random.sql](files/38-loose-ends-item-random.sql) ·
DBC fields: [files/38-loose-ends-dbc-notes.txt](files/38-loose-ends-dbc-notes.txt)

| System | DBC | item_template column | Why / example |
|---|---|---|---|
| **Random Suffix** (scales with item level) | `ItemRandomSuffix.dbc` | `RandomSuffix` (positive id) | the WotLK one you usually want — "...of the Bear" that scales |
| **Random Property** (fixed, classic) | `ItemRandomProperties.dbc` | `RandomProperty` (positive id) | non-scaling prefix-style properties |

Both reference up to 3–5 `SpellItemEnchantment.dbc` rows ([Item Sets & Gems](#28-item-sets-gems)) that apply
the actual +stats, and the "...of the X" name is appended automatically.

| DBC field (ItemRandomSuffix) | Meaning | Why / example |
|---|---|---|
| `ID` | suffix group id | what you set in `item_template.RandomSuffix` |
| `Name_Lang` | the appended name | "of the Bear", "of the Whale" |
| `Enchantment[3]` | SpellItemEnchantment ids | the stat lines it can grant |
| `AllocationPct[3]` | scaling % per enchant | how the budget splits across stats |

> ⚠️ Set **only one** of `RandomProperty` / `RandomSuffix` per item (a positive value); leave the other `0`.
> Both > 0 is undefined and produces junk drops.

> 💡 To author a *custom* "...of the Cheek" pool you must edit the DBCs (there's no SQL table for the pool
> itself): add an `ItemRandomSuffix` row, reference your `SpellItemEnchantment` rows, repack the DBC into both
> server `dbc/` and a client patch MPQ, then point `RandomSuffix` at your new id. Field-by-field steps are in
> the DBC notes file.

---

## 6. Scripted Mail (pay out rewards, offline-safe)

Mail is the correct way to deliver vote/donation/event rewards: it works whether the player is online or not,
and it never overflows a full bag — it just waits in the mailbox. Drive it from [Eluna](#05-lua) or from your
[website](#31-website) over SOAP.

📄 Download: [files/38-loose-ends-mail.lua](files/38-loose-ends-mail.lua)

The portable Eluna call is the global `SendMail`:

| `SendMail` argument | Meaning | Why / example |
|---|---|---|
| `subject`, `text` | the mail's title + body | "Cheeky Rewards" / "Thanks for voting!" |
| `receiverGUIDLow` | recipient `player:GetGUIDLow()` | works even for an **offline** GUID |
| `senderGUIDLow` | `0` for system mail | no real sender needed for payouts |
| `stationery` | `41` default, `61` GM, `1` auction | `61` reads as official "from the staff" |
| `money` | copper attached | `10000` = 1 gold |
| `cod` | cash-on-delivery copper | usually `0` for free rewards |
| `entry, amount` | item entry + stack (repeatable) | attach up to **12** items per mail |

| Delivery path | Tool | Why / example |
|---|---|---|
| In-game / scripted | Eluna `SendMail` | reward on a chat command, world event, or login streak |
| From the website | SOAP `.send items "<char>" "subj" "body" 90000:1` | vote callbacks, donation webhooks ([Website](#31-website)) |
| Manual / GM | `.send items` / `.send money` in-game | one-off apologies, support fixes |

> 💡 Mail has a default **30-day** expiry and gold-attached mail uses COD/return rules — for permanent rewards
> prefer items over raw gold, and tell players to claim promptly.

> ⚠️ Eluna mail signatures vary slightly between builds. If `SendMail(...)` errors, try
> `player:SendMail(...)` or check your build's `MailMethods` — the downloadable file shows both forms.

---

## 7. Spawn Pools (N of M up at once)

`pool_template` plus `pool_creature` / `pool_gameobject` ([GameObjects](#11-gameobjects)) spawns a **random
subset** of a set: "only 1 of these 6 rares is up," "only 3 of 8 ore nodes exist at a time." Perfect for
rares, herb/ore fields, and treasure that shouldn't all spawn at once.

📄 Download: [files/38-loose-ends-pools.sql](files/38-loose-ends-pools.sql)

| Table / column | Meaning | Why / example |
|---|---|---|
| `pool_template.entry` | the pool id | the handle members point at |
| `pool_template.max_limit` | how many members are up at once | `1` = a single rare rotates; `3` = three nodes |
| `pool_template.mother_pool` | nest a pool inside another | "1 of 3 clusters, then 1 of 4 within it" |
| `pool_template.description` | free-text label | name the pool so you can find it |
| `pool_creature.guid` | a creature spawn's GUID | a candidate rare |
| `pool_creature.pool_entry` | which pool the spawn belongs to | links a spawn into the pool |
| `pool_gameobject.guid` | a gameobject spawn's GUID | a candidate node/chest |
| `pool_gameobject.pool_entry` | which pool the GO belongs to | links a node into the pool |
| `chance` (both) | selection weight % (`0` = equal share) | bias a "super rare" lower; non-zero chances should sum sensibly |
| `pool_pool.pool_id` / `mother_pool` | nest pools (a pool inside a pool) | "pick 1 of 3 clusters, then 1 node within it" |

> 💡 **`chance` math:** within one pool, members with `chance = 0` split the remaining probability equally,
> while members with a non-zero `chance` are rolled by that explicit weight first. Mixing the two is allowed —
> set the rares you want to bias and leave the rest `0`.

When the live member dies/is gathered and its respawn timer elapses, the core rolls a new member to fill the
slot. The classic use: place four rare elites around a zone in one pool with `max_limit = 1` so players never
know which is up.

> ⚠️ Pools load at **startup**. After editing pool tables, **restart worldserver** — most cores don't hot-
> reload pools.

---

## 8. Quest Types You'll Want

Beyond kill/collect ([Story & Quests](#06-story)), here's the full menu. On modern AzerothCore/TrinityCore,
`SpecialFlags` lives in `quest_template_addon`.

📄 Download: [files/38-loose-ends-quests.sql](files/38-loose-ends-quests.sql)

| Quest type | How to set it | Why / example |
|---|---|---|
| **Timed** | `quest_template.LimitTime` = seconds | on-screen countdown; "defuse it in 10 min" |
| **Repeatable** | `quest_template_addon.SpecialFlags` bit `1` | grindable rep/token quests |
| **Daily** | `quest_template.Flags` bit `0x1000` (4096) | resets at daily reset automatically |
| **Weekly** | `quest_template.Flags` bit `0x8000` (32768) | resets weekly (raid lockouts) |
| **Escort** | SmartAI escort events + a `waypoints` path | NPC walks, you defend it |
| **Exploration / event** | `SpecialFlags` bit `2` + a script completes it | reach an areatrigger ([Events & Triggers](#27-events-triggers)) |
| **Talk-to / PvP** | `RequiredNpcOrGo1..4` (+ counts) | "speak to the Concierge"; GO uses `-entry` |

Key flag bits worth memorizing:

| Column / bit | Meaning | Why / example |
|---|---|---|
| `quest_template.LimitTime` | timer seconds (`0` = none) | timed quests + auto-fail |
| `Flags 0x1000` | `QUEST_FLAGS_DAILY` | daily reset participation |
| `Flags 0x8000` | `QUEST_FLAGS_WEEKLY` | weekly reset |
| `SpecialFlags 1` | `REPEATABLE` | can be re-taken |
| `SpecialFlags 2` | `EXPLORATION_OR_EVENT` | completed by script, not turn-in |
| `RequiredNpcOrGo1..4` | kill/talk targets (GO = negative) | escort credit via SmartAI action `33` |
| `Flags 0x2` (`SHARABLE`) | quest can be shared in party | group quests |
| `Flags 0x40` (`TRACKING`) | auto-accept, no log entry | "discover this area" objectives |
| `Flags 0x100` (`HIDDEN_REWARDS`) | hide rewards in the log | surprise reward quests |
| `Flags 0x20000` (`AUTO_ACCEPT`) | accepted on contact | escort/intro quests |
| `SpecialFlags 4` (`MONTHLY`) | resets monthly | the rare monthly-reset quest |
| `SpecialFlags 8` (`CAST`) | completed by casting a spell on target | "use the item on the totem" |
| `quest_template_addon.PrevQuestID` | required prior quest | chain quests in order |
| `quest_template_addon.AllowableRaces` | race bitmask gate | race-specific quest |
| `quest_template_addon.RequiredMinRepFaction` | min reputation to take | rep-gated dailies |

The escort pattern in the file: `AIName = 'SmartAI'`, a `waypoints` path, then SmartAI event `19`
(`ACCEPTED_QUEST`) → action `53` (`WP_START`), and event `40` (`WAYPOINT_REACHED`) at the final point →
action `33` (`QUEST_CREDIT`).

> 💡 Dailies need the quest to be daily-flagged **and** repeatable-able by the core's daily system. Test by
> completing it, waiting for (or forcing) the daily reset, and confirming it re-offers.

---

## 9. Guild Customization

Guilds are **built-in** — players create them in-game and the `guild` / `guild_member` tables hold them. The
custom touches a server actually wants are done with [Eluna](#05-lua) hooks and a gated teleport NPC.

📄 Download: [files/38-loose-ends-guild.lua](files/38-loose-ends-guild.lua)

| Customization | How | Why / example |
|---|---|---|
| Starter perks | Eluna `GUILD_EVENT_ON_CREATE` (6) → `SendMail` tabard + gold | reward founding a guild |
| Welcome message | `GUILD_EVENT_ON_ADD_MEMBER` (1) | greet new recruits |
| Guild login perk | `PLAYER_EVENT_ON_LOGIN` (3) + `player:GetGuildId()` → `AddAura` | a small buff while guilded |
| Guild hall | custom zone ([World Editing](#15-world-editing)) + gossip NPC gated by `GetGuildId()` | members-only hall teleport |
| Server announce | `SendWorldMessage` on create | hype new guilds |
| GM tools | `.guild create/info/delete/rename/invite` | staff management |

| Useful Eluna guild API | Returns / does | Why / example |
|---|---|---|
| `player:GetGuildId()` | guild id (`0` = none) | the gate for guild-only content |
| `player:GetGuildRank()` | rank index | officer-only perks |
| `guild:GetName()` / `GetMemberCount()` | guild info | announcements, thresholds |
| `guild:SetBankTabText` / deposit hooks | bank customization | guild-bank event logging |

> 💡 Want guild-level progression (perks that unlock as a guild levels)? That's a custom system — track guild
> XP in a custom table and grant auras/items via the events above. Cataclysm-style guild perks aren't native
> to 3.3.5.

---

## 10. Worked example — a custom-zone graveyard, start to finish

Every system in this lesson follows the same rhythm (a few DB rows, a reload, a verify), so here is the most
common one carried all the way through. **Scenario:** you built the zone *Cheekymoor* (zone id `9999`).
Players who die there currently release to a graveyard on the wrong continent. We fix it and give them a
greeting spirit healer.

📄 Download (full commented script): [files/38-loose-ends-walkthrough.sql](files/38-loose-ends-walkthrough.sql)

**Step 0 — get your zone id and coords (in-game).** Stand where the graveyard should be and type `.gps`. It
prints something like `Map: 0  Zone: 9999  Area: 9999  X: -8920 Y: 560 Z: 95`. Write those down. *(We use map
`0` here so you can test on a stock map; for a truly custom map see [World Editing](#15-world-editing).)*

**Step 1 — register the graveyard location.** ID `9001` must also be a `WorldSafeLocs.dbc` row (see the DBC
notes). For maps `0`/`1`/`571` you can instead reuse an existing WorldSafeLocs id and skip the DBC edit.

```sql
DELETE FROM game_graveyard WHERE ID = 9001;
INSERT INTO game_graveyard (ID, Map, x, y, z, Comment) VALUES
  (9001, 0, -8920.0, 560.0, 95.0, 'Cheekymoor graveyard');
```
*Expected: 1 row inserted.*

**Step 2 — link the zone to the graveyard.** `GhostZone = 9999`, `Faction = 0` (both factions).

```sql
DELETE FROM graveyard_zone WHERE ID = 9001 AND GhostZone = 9999;
INSERT INTO graveyard_zone (ID, GhostZone, Faction) VALUES (9001, 9999, 0);
```
*Expected: 1 row inserted.*

**Step 3 — the spirit healer template.** `npcflag 16385` = spirit healer (`16384`) + gossip (`1`); faction
`35` is friendly to all; `unit_flags 33554432` hides it from the living.

```sql
DELETE FROM creature_template WHERE entry = 900190;
INSERT INTO creature_template
  (entry, name, subname, minlevel, maxlevel, faction, npcflag, unit_flags, type, RegenHealth, ScriptName)
VALUES (900190, 'Spirit Healer', 'Cheekymoor', 60, 60, 35, 16385, 33554432, 1, 1, '');

DELETE FROM creature_template_model WHERE CreatureID = 900190;
INSERT INTO creature_template_model (CreatureID, Idx, CreatureDisplayID, DisplayScale, Probability)
VALUES (900190, 0, 16542, 1.0, 1.0);
```
*Expected: 2 rows inserted. (Older TrinityCore: use `creature_template.modelid1 = 16542` instead of the
`creature_template_model` row.)*

**Step 4 — spawn it on the graveyard coords** so the ghost arrives next to it. **AzerothCore** uses `id1`;
**TrinityCore** uses `id`:

```sql
-- AzerothCore:
DELETE FROM creature WHERE id1 = 900190;
INSERT INTO creature (id1, map, position_x, position_y, position_z, orientation, spawntimesecs)
VALUES (900190, 0, -8920.0, 560.0, 95.0, 0.0, 300);
-- TrinityCore: swap id1 -> id in both lines.
```
*Expected: 1 row inserted.*

**Step 5 — apply and verify (in-game).**

```
.reload graveyard_zone          # AzerothCore; on TrinityCore use .reload all or restart
.reload creature_template
.respawn                        # near the spawn point, or relog
```

Now walk into Cheekymoor, `.die` yourself as a GM, and click **Release Spirit**. You should reappear as a
ghost *at* `-8920/560/95`, standing in front of the translucent Spirit Healer; click it to resurrect with
res sickness. If you release somewhere else, your `GhostZone` doesn't match the real zone id — re-check `.gps`
and that you reloaded. That is the entire pattern; every other system in this lesson is the same shape.

---

## 11. Troubleshooting — if it didn't work

| Symptom | Likely cause | Fix |
|---|---|---|
| Ghost releases to the wrong continent | No `graveyard_zone` row, or `GhostZone` →  your real zone id | Re-check `.gps`, insert/fix `graveyard_zone`, then `.reload graveyard_zone` |
| Client **disconnects on "Release Spirit"** | Custom `WorldSafeLocs.dbc` exists server-side but not in a client patch MPQ | Ship the same DBC in a patch MPQ ([Textures & MPQ](#02-texture)); or reuse a stock WorldSafeLocs id |
| Spirit healer invisible to the dead player | Wrong `unit_flags`, wrong model, or not spawned at the coords | Use `unit_flags 33554432`, model `16542`, spawn on the graveyard x/y/z |
| `INSERT` fails: *Unknown column 'id1'* (or `'id'`) | AC vs TC column name on `creature` | AC = `id1`, TC = `id` — swap and re-run |
| Waypoint path never runs | `creature.MovementType` not `2`, or path keyed by entry instead of GUID | Set `MovementType = 2`; key `waypoint_data` by the **spawn GUID** |
| SmartAI `WP_START` does nothing | `AIName` isn't `'SmartAI'`, or `waypoints` keyed by GUID not entry | Set `AIName='SmartAI'`; key the `waypoints` table by **entry** |
| Gossip option shows but does nothing | `OptionType` action set but creature lacks the matching `npcflag` | Add the npcflag (vendor `128`, banker `131072`, etc.) and `.reload gossip_menu_option` |
| Gossip menu shows the default greeting only | `creature_template.gossip_menu_id` not set to your `MenuID` | Set it and `.reload creature_template`, then re-open the NPC |
| Random-stat drops are garbage | Both `RandomProperty` and `RandomSuffix` are non-zero | Set exactly **one**; leave the other `0` |
| New rare never appears | Pool edited but worldserver not restarted | Restart worldserver — pools load at startup, no hot-reload |
| Mailed reward never arrives | Wrong `receiverGUIDLow`, or SOAP not enabled | Use `GetGUIDLow()`; enable SOAP in `worldserver.conf` ([Website](#31-website)) |
| Daily quest never re-offers | Flagged daily but not repeatable, or reset not hit | Add `Flags 0x1000` **and** test across a real/forced daily reset |
| Formation members scatter | `creature_formation` keyed by entry, or leader not listed as its own member | Key by **spawn GUID**; add the leader pointing at itself (dist/angle 0) |

---

## 12. Common mistakes & gotchas

- **GUID vs entry is the #1 trap.** `waypoint_data`, `creature_formation`, `pool_creature`, and
  `pool_gameobject` key on the **spawn GUID** (one placed creature). The SmartAI `waypoints` table,
  `creature_equip_template`, and `creature_template.gossip_menu_id` key on the **entry** (the template).
  Mixing them is the most common reason something "doesn't apply."
- **DBC means client *and* server.** Graveyards (`WorldSafeLocs.dbc`) and item randomization
  (`ItemRandomSuffix.dbc`) custom rows must live in the server `dbc/` folder **and** in a client patch MPQ.
  A server-only DBC row causes disconnects, not just missing data.
- **Reload vs restart.** Gossip/quest/graveyard/conditions tables hot-reload with `.reload <table>`. **Pools
  load only at startup** — you must restart worldserver. DBC changes need a worldserver restart *and* the
  client re-reading the MPQ (relog the client).
- **AC vs TC column names.** The `creature` spawn table uses `id1` on AzerothCore and `id` on TrinityCore.
  `SpecialFlags` lives in `quest_template_addon` on both modern cores (it was on `quest_template` in very old
  builds).
- **npcflag must match the gossip action.** A vendor option (`OptionType 3`) needs npcflag `128`; banker `5`
  needs `131072`; flightmaster `4` needs `8192`. Set *both* the option and the flag.
- **Set exactly one randomization system.** Non-zero `RandomProperty` *and* `RandomSuffix` on the same item is
  undefined and produces junk drops.
- **Bitmask vs value.** Quest `Flags` and `npcflag` are **bitmasks** — you OR bits together (`16384 + 1 =
  16385`), you don't pick one value. `LimitTime` and `equipment_id` are plain values.
- **Signed columns.** Gameobject targets in `RequiredNpcOrGo1..4` are stored as **negative** entries; a
  positive number means an NPC. `equipment_id = -1` means *random set*, not "set minus one."
- **Custom id ranges.** Keep custom creature/item/quest entries well above Blizzard's range (e.g. `900000+`)
  so a core update never collides with your rows. Pool and graveyard ids likewise (`9000+`).
- **Spirit healer faction.** Use faction `35` (friendly to all). A factioned spirit healer will only let one
  side resurrect, stranding the other.

---

## 13. FAQ

**Q: Can I add a graveyard to a stock map without touching DBCs at all?**
Yes. Reuse an existing `WorldSafeLocs.dbc` id (there are thousands), put that id in `game_graveyard` with your
coords, and link it in `graveyard_zone`. You only edit the DBC when you want a brand-new location id.

**Q: My NPC holds the weapon but doesn't hit any harder. Bug?**
No — `creature_equip_template` is purely cosmetic (it shows the 3D model). Damage comes from
`creature_template` (`mindmg`/`maxdmg`, `dmgschool`, attack power). See [Custom Creature](#04-creature).

**Q: How do I make a boss switch weapons mid-fight?**
Give it two `creature_equip_template` sets (ID 1 and 2), then in SmartAI fire action `78`
(`SET_EQUIPMENT`) at, say, 50% HP pointing at set 2. See [SmartAI](#08-smartai).

**Q: What's the difference between `waypoint_data` and the `waypoints` table?**
`waypoint_data` is the simple per-spawn path (keyed by **GUID**, needs `MovementType = 2`). The `waypoints`
table is for **SmartAI** scripted movement (keyed by **entry**, triggered by `WP_START`). Use the first for
plain patrols, the second for cutscene/escort beats ([Cutscenes](#14-cutscenes)).

**Q: How many items can one mail carry, and does it work offline?**
Up to **12 items** plus attached money, and yes — mail goes to an offline player's mailbox by GUID and waits.
That's exactly why mail (not direct `AddItem`) is the right delivery for vote/donation rewards.

**Q: Can I do guild perks / guild levels like Cataclysm?**
Not natively — 3.3.5 guilds have no perk/level system. You fake it with Eluna guild events plus a custom
table tracking guild XP, granting auras/items via `GUILD_EVENT_*` and `PLAYER_EVENT_ON_LOGIN`. See section 9.

**Q: Why does my new rare never spawn from the pool even after a restart?**
Check that each candidate spawn's `pool_creature.pool_entry` points at the right `pool_template.entry`, that
`max_limit` is ≥ 1, and that the spawns actually exist in `creature` with valid GUIDs. A typo'd `pool_entry`
silently drops the member from the pool.

**Q: After I change gossip in SQL, do players need to relog?**
No — run `.reload gossip_menu`, `.reload gossip_menu_option`, `.reload npc_text`, `.reload conditions`, then
re-open the NPC. Only DBC and pool changes need heavier action (client relog / worldserver restart).

---

## Tools

| Tool | What it does | Where to get it |
|---|---|---|
| **HeidiSQL / MySQL Workbench** | edit `game_graveyard`, `gossip_*`, `pool_*`, quest tables | heidisql.com / mysql.com |
| **Keira3** | AzerothCore's visual DB editor — gossip, equipment, quests, SmartAI | github.com/azerothcore/Keira3 |
| **WDBX Editor** | edit `WorldSafeLocs.dbc`, `ItemRandomSuffix.dbc`, etc. | github.com/WowDevTools/WDBX-Editor |
| **DBC2SQL / SQL2DBC** | round-trip DBCs to SQL for bulk edits | community WoW dev tools |
| **Ladik's MPQ Editor** | repack edited DBCs into a client patch MPQ | zezula.net |
| **In-game `.wp` / `.path` tools** | record waypoint paths by walking them | built into the core (GM commands) |
| **`.gps`** | print map/zone/area id + your coords | built-in GM command |
| **`.npc set …` family** | live-edit npcflag, equipment, movement | built-in GM commands |
| **Eluna** | scripted mail, guild perks, dynamic gossip | github.com/ElunaLuaEngine/Eluna |
| **SOAP** | website-triggered `.send` mail/reward commands | enable in `worldserver.conf` ([Website](#31-website)) |

---

## Things to try

- **Custom-zone graveyard end-to-end:** add a WorldSafeLocs.dbc entry, mirror it into `game_graveyard`, link
  your zone, spawn a spirit healer, then die in the zone and confirm you release to it.
- **Weapon-swap boss:** give a boss two `creature_equip_template` sets and use SmartAI action `78` at 50% HP
  so it visibly switches from sword+shield to a two-hander.
- **Recorded patrol:** walk a beat through your town as a GM with `.wp add`, `.wp load` it onto a guard, and
  watch it loop.
- **Pure-SQL teleporter:** build a `gossip_menu` with destination options, gate each with `conditions`, and
  hook the teleport via SmartAI or a tiny Eluna select handler.
- **Rare rotation:** place four rare elites in one `pool_template` with `max_limit = 1`; kill the live one and
  confirm a different rare comes up.
- **Vote reward by mail:** wire a `.reward` chat command (or a SOAP `.send`) that mails a custom item + gold,
  then claim it from an *offline-then-online* character to prove it's offline-safe.
- **Daily quest:** flag a quest daily + repeatable, complete it, force a daily reset, and confirm it re-offers.
- **Guild hall:** build the gated teleport NPC from the guild file and verify a guildless character can't use
  it.

---

## ⚠️ Gotchas worth a warning

> ⚠️ **DBC = client + server.** Graveyards (WorldSafeLocs) and item randomization (ItemRandomSuffix) edits
> must ship to players in a patch MPQ *and* live in the server `dbc/`. Mismatched DBCs cause disconnects.

> ⚠️ **GUID vs entry confusion.** `waypoint_data` and `creature_formation` key on **spawn GUID** (one specific
> placed creature). The SmartAI `waypoints` table and `creature_equip_template` key on **entry** (the
> template). Mixing them up is the #1 reason a path "doesn't apply."

> ⚠️ **Pools need a restart**, and `creature.MovementType` must be `2` for a `waypoint_data` path to run.

---

## Your loose-ends checklist
- [ ] Every custom zone has a `game_graveyard` location, a `graveyard_zone` link, and a spirit healer (npcflag 16384)
- [ ] WorldSafeLocs.dbc edits are in both server `dbc/` and a client patch MPQ
- [ ] Key NPCs wield their items via `creature_equip_template` + `equipment_id`
- [ ] Guards/patrols set `MovementType = 2` with a `waypoint_data` path (or SmartAI `WP_START`)
- [ ] Packs use `creature_formation`; paths recorded with `.wp` tools, not hand-typed
- [ ] Static talk menus built in `gossip_menu` / `gossip_menu_option` / `npc_text`, options gated by `conditions`
- [ ] Vendor/trainer gossip options have the matching `npcflag` on the creature
- [ ] Random drops set exactly one of `RandomSuffix` / `RandomProperty`
- [ ] Reward delivery uses mail (Eluna `SendMail` or SOAP `.send`) so it's offline-safe
- [ ] Rares/nodes/treasure use `pool_template` with the right `max_limit`; worldserver restarted after edits
- [ ] Quests use the right flags: `LimitTime` (timed), `Flags 0x1000` (daily), `SpecialFlags 1` (repeatable), SmartAI escort
- [ ] Guild perks/hall wired via Eluna guild events + `GetGuildId()` gating

---

## ✅ You learned
- **Graveyards & spirit healers** — `game_graveyard`, `graveyard_zone`, npcflag `16384`, and the WorldSafeLocs.dbc tie-in.
- **Creature equipment** — `creature_equip_template` sets and `equipment_id` (incl. random `-1` and SmartAI swaps).
- **Movement** — `MovementType`, `waypoint_data`, SmartAI `WP_START`/`PAUSE`/`STOP`/`RESUME`, and `creature_formation`.
- **DB-driven gossip** — `gossip_menu` / `gossip_menu_option` / `npc_text` with `conditions` gating and npcflag matching.
- **Item randomization** — `RandomSuffix` vs `RandomProperty` and the DBC pools behind them.
- **Scripted mail** — offline-safe rewards via Eluna `SendMail` and website SOAP `.send`.
- **Spawn pools** — `pool_template` + `pool_creature`/`pool_gameobject` for N-of-M rotations.
- **Quest types** — timed, daily/weekly, repeatable, escort, exploration, and talk-to.
- **Guild customization** — Eluna events, login perks, and a guild-gated hall.
- A complete **worked example** (custom-zone graveyard, start to finish), a **troubleshooting** table, the
  **common mistakes** that bite real admins, an **FAQ**, and the AC-vs-TC differences that matter.
- The full **tools** list, hands-on experiments, and a checklist.

Next: the **Master Reference** ([Reference](#37-reference)) — your one-page map of all of it.
