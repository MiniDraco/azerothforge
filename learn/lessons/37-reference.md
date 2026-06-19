<!-- pass2-complete -->
# Reference & Cheat-Sheets

> **The one idea:** every mod in this game is a chain — *a number in a SQL table* points at *a row in a DBC*
> which points at *a file in the client*. Memorize the chains and the ids, and the whole platform stops being
> mysterious and becomes lookup. This page is that lookup table.

![The master map: a numeric id in a SQL table flows through DBC into a client model/texture file, for creatures, items, gameobjects, and spells](assets/37-reference.svg)

This is the **quick-reference** lesson — dense tables you'll come back to forever, not a walkthrough. Every
other lesson teaches *how*; this one is *where* and *which id*. Skim it, bookmark it, and keep it open in a
second tab while you build. Where AzerothCore (AC) and TrinityCore (TC) differ, it's called out inline.

> 💡 **Read first if you're new:** [Engine Setup](#01-engine) (where the files live), [Items](#03-item),
> [Custom Creature](#04-creature). Then this page makes sense as a map back to all of it.

---

## The DisplayID chains — the spine of everything

Almost every "make a custom thing visible" problem is one of these four chains. You set a **display id** on a
SQL row; that id is a key into a **DBC**; the DBC names the **client file**. Break any link and you get an
invisible model, a red error cube, or a disconnect. The reason this matters so much: the **server never sends
the model** — it sends the *id*, and the client looks the id up in its own DBCs and loads its own files. So a
custom thing only appears if the player's client has the same id-to-file mapping your server does. That single
fact explains nearly every "it works for me but not for players" bug in WoW modding — the player's MPQ is out
of date.

| What you're skinning | SQL table → column | DBC (the bridge) | Ends at (client file) |
|---|---|---|---|
| **Creature** | `creature_template` → `modelid1` (TC) / `creature_template_model` (AC) | `CreatureDisplayInfo.dbc` → `CreatureModelData.dbc` | `Creature\X.m2` (+ skin/texture variation) |
| **Item (3D + icon)** | `item_template` → `displayid` | `ItemDisplayInfo.dbc` (model fields + icon name) | item `.m2` **and** `Interface\ICONS\icon.blp` |
| **GameObject** | `gameobject_template` → `displayId` | `GameObjectDisplayInfo.dbc` (filename path) | `.m2` or `.wmo` (buildings) |
| **Spell visual** | `Spell.dbc` → `SpellVisualID` | `SpellVisual` → `SpellVisualKit` → `SpellVisualEffectName` | `Spells\X.m2` (the effect model) |
| **Spell icon** | `Spell.dbc` → `SpellIconID` | `SpellIcon.dbc` (filename) | `Interface\ICONS\icon.blp` |
| **Mount / companion pet** | `item_template` → `spellid_1` (summon spell) | `Spell.dbc` → summons creature → `CreatureDisplayInfo` | a creature `.m2` |

> ⚠️ **The Golden Rule of custom DBC:** any new or edited DBC row must exist in **BOTH** the client
> `patch-MOD.MPQ` **AND** the server `data/dbc/`. If the two disagree on what id `X` means, the client
> renders garbage or the player disconnects on sight. See [Packaging](#18-packaging) and
> [Custom Models](#10-mounts-pets-sounds).

📸 *Screenshot slot: WDBX Editor open on CreatureDisplayInfo.dbc with a custom row highlighted, beside the same id in creature_template_model → save as assets/shots/37-reference-1.png*

---

## File formats — what each extension is and what opens it

| Ext | What it is | Lives in | Open / edit with |
|---|---|---|---|
| `.MPQ` | client archive (one zip-like blob holding everything client-side) | `WoW\Data\` | Ladik's MPQ Editor |
| `.blp` | Blizzard texture (compressed image) | inside MPQ | BLP Converter, wow.export, Photoshop+plugin |
| `.m2` (+`.skin`, `.anim`) | a model: creatures, items, doodads, spell FX | inside MPQ | Blender + WoW Blender Studio / M2Mod |
| `.wmo` (+`_NNN.wmo` groups) | a "world map object": buildings, caves, big static structures | inside MPQ | WoW Blender Studio, 010 Editor |
| `.adt` | one terrain tile of a map (64×64 grid per map) | inside MPQ | Noggit Red |
| `.wdt` / `.wdl` | map table-of-contents / low-detail distance mesh | inside MPQ | Noggit, 010 Editor |
| `.dbc` | a data table baked into the client (and mirrored on server) | `DBFilesClient\` in MPQ **and** server `data/dbc/` | WDBX Editor, DBC viewer |
| `.lua` | Eluna server script (and client UI addon code) | server `lua_scripts\` / client `Interface\AddOns\` | any text editor / VS Code |
| `.toc` | addon manifest (UI addons) | `Interface\AddOns\<name>\` | text editor |
| `.wtf` | client config (`Config.wtf`) | `WoW\WTF\` | text editor |

> 💡 **wow.export** is the fastest way to pull a stock model/texture out of the client to use as a base or to
> read its exact filename for a `displayId`. See [Textures](#02-texture).

---

## Key DBCs and the fields you'll actually touch

DBCs are the client's read-only data tables. These are the ones modders edit most. Full field lists live at
**wowdev.wiki/DB**.

| DBC | Holds | You edit it to… |
|---|---|---|
| `CreatureDisplayInfo.dbc` | model id, texture variations, scale, sound | give a creature a custom skin/scale |
| `CreatureModelData.dbc` | path to the `.m2`, bounding box, footprint | register a brand-new creature model |
| `ItemDisplayInfo.dbc` | item model files + inventory icon name | add a custom weapon/armor look |
| `GameObjectDisplayInfo.dbc` | path to the object `.m2`/`.wmo` | add a custom placeable object |
| `Spell.dbc` | every spell: effects, costs, icon, visual | clone/tune a spell ([Spells](#09-spells)) |
| `SpellIcon.dbc` | spell icon filenames | give a custom spell a custom icon |
| `SpellVisual*` / `SpellVisualEffectName.dbc` | the cast/impact FX model | change how a spell *looks* |
| `Item.dbc` | item class/subclass/material (engine-side) | rarely; mostly read-only |
| `Map.dbc` | every map id, name, instance type | register a custom map ([World Editing](#15-world-editing)) |
| `AreaTable.dbc` | zones/sub-areas, flags, level ranges | new zones / area triggers |
| `ChrRaces.dbc` / `ChrClasses.dbc` | race & class definitions | custom races/classes ([Races](#21-races), [Classes](#22-classes-talents)) |
| `Talent*.dbc` / `SkillLine*.dbc` | talents & professions | custom specs/professions ([Professions](#24-professions)) |
| `Faction.dbc` / `FactionTemplate.dbc` | reputations & who-hates-whom | new factions ([Factions](#23-achievements-titles-factions)) |
| `Light.dbc` / `LightParams.dbc` | sky/lighting per area | mood/weather of a zone |
| `SoundEntries.dbc` | sound file paths + ids | custom NPC/spell sounds ([Sounds](#10-mounts-pets-sounds)) — test with `.debug play sound <id>` |
| `EmotesText.dbc` / `Emotes.dbc` | text + animation emotes | custom `/emote` and SmartAI emote ids |
| `WorldMapArea.dbc` / `WorldMapOverlay.dbc` | the in-game map image + zone overlay | make a custom zone show on the world map ([World Editing](#15-world-editing)) |
| `Achievement.dbc` / `Achievement_Criteria.dbc` | achievements + their criteria | custom achievements ([Achievements](#23-achievements-titles-factions)) |
| `CharTitles.dbc` | player titles (the `mask` for `.titles add`) | custom titles |
| `ItemSet.dbc` | set bonuses + which items belong | custom item sets ([Item Sets & Gems](#28-item-sets-gems)) |
| `GemProperties.dbc` / `SpellItemEnchantment.dbc` | gem/enchant effects | custom gems & enchants |
| `TaxiNodes.dbc` / `TaxiPath.dbc` | flight points + routes | custom flight paths ([Transports](#25-transports-vehicles)) |
| `gtChanceToMeleeCrit*.dbc` / `gt*` tables | combat scaling "game tables" | tune custom-class scaling ([Classes](#22-classes-talents)) |

📸 *Screenshot slot: Spell.dbc filtered to a custom spell id, with SpellIconID and SpellVisualID columns visible → save as assets/shots/37-reference-2.png*

---

## Key world-DB tables — grouped by what they drive

The world DB (`acore_world` on AC, `world` on TC) is where 90% of content modding happens. Apply changes
then `.reload <table>` where supported. **Download the full query pack:**
[files/37-reference-tables.sql](files/37-reference-tables.sql). The pattern to internalize: a `*_template`
table defines *what a thing is* (one row per kind), and a matching spawn table (`creature`, `gameobject`)
defines *where copies of it exist* (one row per placed instance). You edit the template to change every copy
at once; you edit a spawn row to move or delete a single one. Loot, vendor, and AI tables hang off the
template's `entry` as a foreign key.

| Area | Tables | Notes |
|---|---|---|
| **Creatures** | `creature_template`, `creature` (spawns), `creature_template_model` (AC), `creature_addon`, `creature_equip_template` | AC splits models into a child table; TC uses `modelid1..4` inline. `creature.id1` (AC) vs `creature.id` (TC). |
| **Items** | `item_template`, `item_set`, `item_enchantment_template`, `item_loot_template` | quality/stat/displayid all here. |
| **Vendors / trainers** | `npc_vendor`, `npc_trainer` (AC) / `trainer` + `trainer_spell` (TC) | [Vendors & Loot](#07-vendors-loot). |
| **Loot** | `creature_loot_template`, `gameobject_loot_template`, `item_loot_template`, `reference_loot_template`, `disenchant_loot_template` | `lootid` on the template points at `Entry` here. |
| **GameObjects** | `gameobject_template`, `gameobject`, `gameobject_addon` | [GameObjects](#11-gameobjects). |
| **Quests** | `quest_template`, `quest_template_addon`, `creature_queststarter`, `creature_questender`, `gameobject_queststarter`/`questender` | [Story & Quests](#06-story). |
| **AI / scripting** | `smart_scripts`, `creature_text`, `waypoints`/`waypoint_data`, `conditions` | [SmartAI](#08-smartai). |
| **Events** | `game_event`, `game_event_creature`, `game_event_gameobject`, `game_event_seasonal` | [Events](#27-events-triggers). |
| **World / travel** | `areatrigger_teleport`, `areatrigger_scripts`, `transports`, `instance_template`, `graveyard_zone` | [Transports](#25-transports-vehicles). |
| **Spells (server side)** | `spell_dbc` (AC custom-spell table), `spell_script_names`, `spell_proc` | AC can add spells via `spell_dbc` without DBC edits in some cases. |
| **Localization** | every `*_locale` table (`creature_template_locale`, `quest_template_locale`, `item_template_locale`, …) | [Localization](#35-localization). |
| **Auth DB** | `account`, `account_access`, `realmlist`, `account_banned`, `ip_banned` | this is the `acore_auth`/`auth` DB, not world. |

> 💡 **`.reload` saves restarts.** `.reload creature_template`, `.reload smart_scripts`, `.reload conditions`,
> `.reload eluna` all apply live. DBC and core C++ changes still need a worldserver restart.

---

## GM command cheat-sheet

The commands you'll use daily. **Full annotated list:**
[files/37-reference-gm-commands.txt](files/37-reference-gm-commands.txt). Set your power with
`.account set gmlevel <user> <0-3> -1`.

| Command | Does | Why / example |
|---|---|---|
| `.gm on` / `.gm off` | toggle GM mode | test as a real player with it off |
| `.gps` | print your exact x/y/z/map/area | **the** tool for getting spawn coords |
| `.go xyz <x> <y> <z> [map]` | teleport to raw coords | jump to where you want to build |
| `.tele <name>` / `.recall` | named teleport / return | hop to a city, then back |
| `.npc add <e>` | spawn creature `<e>` (saved) | place your custom NPC in the world |
| `.npc info` | full data on a selected NPC | read its guid/entry/faction/flags |
| `.npc set flag <mask>` | set npcflag live | turn an NPC into a vendor (128) |
| `.additem <e> [n]` | add item to bags | test a custom item instantly |
| `.gobject add <e>` | spawn a gameobject | place a custom object |
| `.lookup creature\|item\|spell\|object <name>` | search ids by name | find the entry without SQL |
| `.modify speed\|hp\|mana \|scale` | tweak target stats | scale a boss to 2.0 to preview |
| `.learn <spell>` / `.cast <spell>` | learn / cast a spell | test a custom spell |
| `.quest add\|complete\|remove <id>` | manipulate quest log | test a quest chain fast |
| `.reload <table>` | hot-reload a DB table | apply SQL without a restart |
| `.event start\|stop\|list <id>` | control game events | trigger a seasonal event now |
| `.titles add <mask>` | grant a title | reward testing |
| `.ban account\|ip <name> <time> <reason>` | ban (time `0` = perma) | moderation ([Moderation](#40-staff-moderation)) |
| `.server info` / `.announce <text>` | uptime+pop / broadcast | ops |
| `.npc delete` | delete the selected spawn (removes its `creature` row) | undo a bad `.npc add` |
| `.die` / `.revive` | kill / resurrect target | reset a boss test instantly |
| `.cooldown` | clear all cooldowns on you | spam-test a custom spell |
| `.morph <displayid>` | morph yourself into a display id | preview a `CreatureDisplayInfo` row before committing |
| `.demorph` | undo `.morph` | back to normal |
| `.npc set model <id>` | change the selected NPC's display id | swap a skin without SQL |
| `.npc set entry <e>` (AC) / `.npc set entry` | turn one NPC into another entry | reuse a spawn |
| `.go creature <guid>` / `.go object <guid>` | teleport to a spawn by guid | find a spawn you placed earlier |
| `.gobject target` | list nearby gameobjects + guids | locate an object to edit |
| `.reload all` (AC) | hot-reload most world tables at once | after a big SQL import |
| `.debug play sound <id>` | play a `SoundEntries.dbc` id at your location | test a custom sound ([Sounds](#10-mounts-pets-sounds)) |
| `.maxskill` / `.setskill <id> <lvl>` | max or set a skill | test professions ([Professions](#24-professions)) |
| `.account create <user> <pass>` | make an account from console | seed test accounts |
| `.pinfo` | account/character info for a target | moderation lookup ([Moderation](#40-staff-moderation)) |
| `.unban account\|ip <name>` | lift a ban | reverse a mistaken ban |
| `.aura <spellid>` / `.unaura <spellid>` | apply/remove an aura | test buff visuals/FX ([FX](#36-animations-fx)) |
| `.gm fly on\|off` | toggle flying in GM mode | build at altitude |
| `.freeze` / `.unfreeze <name>` | lock a player in place | hold a rule-breaker for screenshots |

> 💡 **Console vs in-game.** Commands typed in the worldserver **console** drop the leading dot
> (`server info`, `account create`). In chat they need the dot (`.server info`). The `.account set gmlevel`
> command needs a **realm id** as the last arg (`-1` = all realms) — that trailing number is the trap people miss.

---

## SmartAI — event / action / target id reference

SmartAI is data-driven boss/NPC logic in `smart_scripts`. **Full id list + a working boss template:**
[files/37-reference-smartai-ids.sql](files/37-reference-smartai-ids.sql). Set `AIName='SmartAI'` on the
creature first, then `.reload smart_scripts`.

| Field | Most-used ids |
|---|---|
| **event_type** | 0 UPDATE_IC (combat tick) · 1 UPDATE_OOC · 2 HEALTH_PCT · 4 AGGRO · 5 KILL · 6 DEATH · 7 EVADE · 8 SPELLHIT · 9 RANGE · 10 OOC_LOS · 25 RESET · 38 DATA_SET · 40 WAYPOINT_REACHED · 54 JUST_SUMMONED · 62 GOSSIP_SELECT · 64 GOSSIP_HELLO |
| **action_type** | 1 TALK · 2 SET_FACTION · 3 MORPH · 11 CAST · 12 SUMMON_CREATURE · 17 SET_EMOTE · 22 SET_EVENT_PHASE · 28 REMOVE_AURA · 41 DESPAWN · 45 SET_DATA · 49 ATTACK_START · 53 START_WAYPOINT · 69 MOVE_TO_POS · 75 ADD_AURA · 80 CALL_TIMED_ACTIONLIST |
| **target_type** | 0 NONE · 1 SELF · 2 VICTIM · 4 RANDOM hostile · 7 ACTION_INVOKER · 8 POSITION (x/y/z) · 9 CLOSEST_CREATURE · 12 CLOSEST_PLAYER |
| **source_type** | 0 creature · 1 gameobject · 2 areatrigger · 9 timed_actionlist |

> 💡 **Phases gate rows.** Use action `22 SET_EVENT_PHASE` then put a phase number in `event_phase_mask` on
> other rows so a boss can have distinct stages. `entryorguid` positive = all spawns of that entry; negative
> = one specific GUID. Identical on AC and TC.

---

## Eluna — common hooks reference

Eluna runs server-side Lua. **Full annotated hook file with working examples:**
[files/37-reference-eluna-hooks.lua](files/37-reference-eluna-hooks.lua). Drop scripts in `lua_scripts/`,
then `.reload eluna`. See [Eluna Scripting](#05-lua).

| Register function | Common event ids | Handler args |
|---|---|---|
| `RegisterPlayerEvent` | 3 ON_LOGIN · 4 ON_LOGOUT · 7 ON_KILL_CREATURE · 14 ON_CHAT · 16 ON_LEVEL_CHANGE · 27 ON_MAP_CHANGE · 42 ON_COMMAND | `(event, player, …)` |
| `RegisterCreatureEvent(entry, …)` | 1 ON_ENTER_COMBAT · 2 ON_LEAVE_COMBAT · 3 ON_TARGET_DIED · 4 ON_DIED · 5 ON_SPAWN · 8 ON_REACH_WP | `(event, creature, …)` |
| `RegisterCreatureGossipEvent(entry, …)` | 1 ON_HELLO · 2 ON_SELECT | `(event, player, creature, sender, intid, code, menu)` |
| `RegisterGameObjectEvent(entry, …)` | 6 ON_GOSSIP_HELLO · 14 ON_USE | `(event, go, player)` |
| `RegisterItemEvent(entry, …)` | 2 ON_USE · 13 ON_EQUIP | `(event, player, item, target)` |
| `RegisterServerEvent` | 33 ON_LUA_STATE_CLOSE, packet/addon hooks | varies |
| Timers | `CreateLuaEvent(fn, ms, repeats)` (0 = forever) · `unit:RegisterEvent(fn, ms, reps)` | unit timer auto-cancels on despawn |

> ⚠️ Hook **numbers** can shift by a couple between core builds. If a hook misfires, `print(event)` inside the
> handler to confirm the id on your exact core, or use the named constants from the Eluna docs.

> 💡 **Always re-check server-side.** A reward hook must verify the player is eligible *on the server* — never
> trust what the client sends. See [Security](#33-security).

---

## Numeric id cheat-sheet — race / class / stat / flags

The ids baked into the client DBCs (same on AC and TC). **Full printable list:**
[files/37-reference-ids.txt](files/37-reference-ids.txt).

| Set | Values |
|---|---|
| **Race** | 1 Human · 2 Orc · 3 Dwarf · 4 Night Elf · 5 Undead · 6 Tauren · 7 Gnome · 8 Troll · 10 Blood Elf · 11 Draenei (mask = `1<<(id-1)`) |
| **Class** | 1 Warrior · 2 Paladin · 3 Hunter · 4 Rogue · 5 Priest · 6 Death Knight · 7 Shaman · 8 Mage · 9 Warlock · 11 Druid (mask = `1<<(id-1)`) |
| **Power** | 0 Mana · 1 Rage · 2 Focus · 3 Energy · 4 Happiness · 6 Runic Power |
| **Stat type** | 3 Agility · 4 Strength · 5 Intellect · 6 Spirit · 7 Stamina · 31 Hit · 32 Crit · 35 Resilience · 36 Haste · 37 Expertise · 38 Attack Power · 44 Armor Pen · 45 Spell Power |
| **Item class** | 0 consumable · 1 container · 2 weapon · 3 gem · 4 armor · 6 projectile · 7 trade goods · 12 quest · 15 misc (mount/pet/junk) · 16 glyph |
| **Item quality** | 0 grey · 1 white · 2 green · 3 blue · 4 epic(purple) · 5 legendary(orange) · 6 artifact · 7 heirloom |
| **InventoryType** | 1 head · 3 shoulder · 5 chest · 7 legs · 8 feet · 11 finger · 12 trinket · 13 1H · 14 shield · 15 ranged · 16 cloak · 17 2H · 21 main hand · 22 off hand |
| **npcflag** (add to combine) | 1 gossip · 2 questgiver · 16 trainer · 128 vendor · 4096 repair · 8192 flightmaster · 65536 innkeeper · 131072 banker · 2097152 auctioneer · 4194304 stable master |
| **creature rank** | 0 normal · 1 elite · 2 rare elite · 3 world boss · 4 rare |
| **creature type** | 1 beast · 3 demon · 4 elemental · 6 undead · 7 humanoid · 8 critter · 9 mechanical |
| **bonding** | 0 none · 1 BoP · 2 BoE · 3 BoU · 4 quest item |
| **faction template** | 35 friendly to all · 7 hostile · 14 monster · 1801 civilian (lookup the rest: `.lookup faction <name>`) |
| **weapon subclass** (class 2) | 0 axe1H · 1 axe2H · 2 bow · 3 gun · 4 mace1H · 5 mace2H · 6 polearm · 7 sword1H · 8 sword2H · 10 staff · 13 fist · 15 dagger · 18 crossbow · 19 wand · 20 fishing pole |
| **armor subclass** (class 4) | 0 misc · 1 cloth · 2 leather · 3 mail · 4 plate · 6 shield · 7 libram · 8 idol · 9 totem · 10 sigil |
| **spell school** (mask) | 1 Physical · 2 Holy · 4 Fire · 8 Nature · 16 Frost · 32 Shadow · 64 Arcane (e.g. Shadowfrost = 16+32 = 48) |
| **spell mechanic** | 5 charm · 7 disoriented · 9 fear · 11 root · 12 silence · 13 sleep · 15 stun · 16 freeze · 17 knockout · 25 banish |
| **gender** | 0 male · 1 female · 2 none (set on `creature_template_model`/`CreatureDisplayInfo`) |
| **unit_flags** (mask, `creature_template.unit_flags`) | 2 NON_ATTACKABLE · 256 IMMUNE_TO_PC · 512 IMMUNE_TO_NPC · 768 invuln dummy · 33554432 IMMUNE_TO_ALL (combine for trainers/dummies) |
| **item flags** (`item_template.Flags`) | 8 indestructible · 4096 unique-equipped · 524288 heroic tooltip · 2097152 prospectable · 8388608 millable |
| **spell attribute (Attributes col)** | 0x10 passive · 0x40 hidden in combat log · 0x80 hidden client-side · 0x10000 can't be reflected (see [Spells](#09-spells) for full bitfield) |
| **gossip icon** | 0 chat bubble · 1 vendor · 2 taxi · 3 trainer · 4 interact gear · 5 interact gear · 6 money bag · 7 talk bubble · 8 tabard · 9 battle · 10 dot |
| **emote (one-shot)** | 1 talk · 4 wave · 5 cheer · 11 laugh · 15 rude · 19 dance · 34 kneel · 35 cower · 66 point · 333 read · 397 attack-unarmed |

> 💡 **Money is copper.** `SellPrice`, `BuyPrice`, `RewardMoney` are all in copper: 100 copper = 1 silver,
> 10000 copper = 1 gold.

> ⚠️ **Mask vs value — the #1 numeric trap.** Race, class, school, npcflag, unit_flags, and item flags are
> **bitmasks** (you *add* them: vendor+questgiver = 128+2 = 130). Power, stat type, item class, quality, and
> rank are **plain values** (you do *not* add them — `quality = 4` is epic, `quality = 9` is nothing). If a
> "combined" number does something insane, you mixed the two up.

---

## The deploy map — where every built file goes

After you make something, it has to land in the right place or nothing changes. This is the whole pipeline.

| You built… | Goes to | Apply with |
|---|---|---|
| `patch-MOD.MPQ` (models/textures/DBC) | client `WoW\Data\` (and your launcher pushes it to all players) | restart the client |
| `*.sql` (content) | the world DB | run the SQL, then `.reload <table>` |
| `*.lua` (Eluna) | server `lua_scripts\` | `.reload eluna` |
| `*.dbc` (server copy) | core `data\dbc\` | restart worldserver |
| C++ module / script | compiled into the core | rebuild + restart ([C++](#20-cpp), [Modules](#16-modules)) |
| UI addon | client `Interface\AddOns\` | `/reload` in-game ([UI Addons](#17-ui-addons)) |

> ⚠️ DBC edits are the classic footgun: people update the client MPQ but forget the server `data/dbc/` (or
> vice-versa). Update **both, every time** — that's the Golden Rule again.

---

## Tools — the full kit

| Tool | What it does | Where to get it |
|---|---|---|
| **HeidiSQL** | browse/edit the MySQL world/auth/char DBs (Windows-friendly) | heidisql.com |
| **MySQL Workbench** | cross-platform DB GUI + schema diagrams | dev.mysql.com |
| **Keira3** | purpose-built AzerothCore database editor (forms for every table) | github.com/azerothcore/Keira3 |
| **WDBX Editor** | open/edit `.dbc` files | github (WDBXEditor) |
| **Ladik's MPQ Editor** | open/build client `.MPQ` archives | zezula.net |
| **wow.export** | extract models/textures/listfiles from the client | github.com/Kruithne/wow.export |
| **BLP Converter** | convert `.blp` ↔ `.png` | various (search "BLP Converter") |
| **WoW Blender Studio** | import/export M2 + WMO in Blender | github.com/WowDevTools |
| **Noggit Red** | terrain (ADT) editor | github.com/WowDevTools/Noggit-Red |
| **010 Editor + WoW templates** | raw hex editing of any format with field templates | sweetscape.com |
| **AzerothCore / TrinityCore source** | the cores themselves + their docs | azerothcore.org / trinitycore.org |
| **Eluna** | Lua scripting engine module | github.com/ElunaLuaEngine/Eluna |
| **VS Code** | edit SQL/Lua/conf with syntax highlighting | code.visualstudio.com |

📸 *Screenshot slot: Keira3 open on the item_template editor form for a custom item → save as assets/shots/37-reference-3.png*

---

## Where to look things up — the canonical docs

| Resource | Use it for | URL |
|---|---|---|
| **WoTLK Modding Wiki** | techniques, file formats, model/DBC workflows | https://wotlkdev.github.io/wiki/ |
| **wowdev.wiki/DB** | the exact fields of every DBC | https://wowdev.wiki/DB |
| **AzerothCore Wiki** | every DB table + config + module | https://www.azerothcore.org/wiki/ |
| **TrinityCore docs** | TC tables, install, conf | https://trinitycore.info/ |
| **Eluna API docs** | every Eluna method + hook | https://elunaluaengine.github.io/ |
| **wowhead (WotLK)** | retail ids for spells/items/NPCs to clone | https://www.wowhead.com/wotlk/ |
| **Your kit** | curated links + tool notes | `00-tools/LINKS.md`, `00-tools/TOOLS.md` |

---

## AzerothCore vs TrinityCore — the differences that bite

| Topic | AzerothCore | TrinityCore |
|---|---|---|
| DB names | `acore_world` / `acore_characters` / `acore_auth` | `world` / `characters` / `auth` |
| Creature spawn id column | `creature.id1` | `creature.id` |
| Creature models | `creature_template_model` child table | `modelid1..modelid4` inline |
| Trainers | `npc_trainer` | `trainer` + `trainer_spell` |
| Custom spells | `spell_dbc` table can inject spells | usually requires DBC edit |
| Modules | rich module ecosystem (`mod-*`) | scripts compiled into core |
| Eluna | shipped as a module (mod-eluna) | shipped/compiled in |

> 💡 When a tutorial "doesn't work," 80% of the time it's an AC-vs-TC column-name mismatch. Check the spawn id
> column and the creature-model location first.

### More column-name differences that bite (extends the table above)

| Topic | AzerothCore | TrinityCore |
|---|---|---|
| Quest reward XP | `quest_template.RewardXPDifficulty` (index into `QuestXP.dbc`) | same column name, same DBC index |
| Quest flags split | flags in `quest_template_addon` | many flags inline in `quest_template` |
| Gossip menu link | `gossip_menu` + `gossip_menu_option` | `gossip_menu` + `gossip_menu_option` (option column `OptionText` vs older `option_text`) |
| Creature spawn extra ids | `creature.id1/id2/id3` (random pool inline) | `creature.id` + separate `creature_template_difficulty`/pooling |
| Loot mode/group columns | `GroupId`, `Reference`, `MaxCount` | `groupid`, `reference`, `maxcount` (lowercase) |
| Player XP/rates | mostly in `worldserver.conf` | `worldserver.conf` (same keys, `Rate.XP.Kill` etc.) |
| Custom content id range | use **entries 100000+** by convention | use **entries 100000+**; retail WotLK tops out near 60000 |
| Spell injection | `spell_dbc` table (no client DBC edit for server-only logic) | edit `Spell.dbc` in both client + server |
| Smart AI debug | `.debug` + `worldserver.conf` `LogLevel` | same; TC has `SmartAI.Debug` style logging |

> 💡 **Custom-id convention.** Pick a private range and stick to it — e.g. creatures/items/objects `100000–199999`,
> custom spells `200000+`, custom maps `> 800`. Staying above retail's max (~60000) means a future core/DB
> update never collides with your content. Write your chosen ranges in your kit's `00-tools/LINKS.md`.

---

## Worked example — custom vendor NPC, start to finish

This carries one realistic task all the way through every layer on this page: **a "Quartermaster Brann" NPC who
is both a vendor and a questgiver, has a custom giant scale, sells a custom tabard, and says hello via Eluna.**
AzerothCore syntax shown; TC differences flagged. Full script:
[files/37-reference-worked-example.sql](files/37-reference-worked-example.sql).

**1. Reserve ids.** Creature entry `100050`, item entry `100060`, Eluna uses the same entry. (Above retail max
— see the convention note above.)

**2. Create the item the vendor will sell** (a tabard, `class 4` / `subclass 0`, `InventoryType 19` tabard):
```sql
INSERT INTO item_template (entry, class, subclass, name, displayid, Quality, InventoryType, ItemLevel, Material, SellPrice, BuyPrice)
VALUES (100060, 4, 0, 'Tabard of the Modkit', 41512, 4, 19, 80, 8, 2500, 50000);
```
*Expected:* `.additem 100060` in-game gives you a purple tabard with the chosen display.

**3. Create the creature template.** `npcflag = 130` (vendor 128 + questgiver 2), `scale` via the model table:
```sql
INSERT INTO creature_template (entry, name, subname, minlevel, maxlevel, faction, npcflag, unit_class, AIName)
VALUES (100050, 'Quartermaster Brann', 'Modkit Supplies', 80, 80, 35, 130, 1, '');
-- AC: scale + model live in the child table
INSERT INTO creature_template_model (CreatureID, Idx, CreatureDisplayID, DisplayScale, Probability)
VALUES (100050, 0, 6373, 2.0, 1);
```
> **TC instead:** drop `creature_template_model`; put `modelid1 = 6373` and `scale = 2.0` directly in
> `creature_template`. (See the [AC vs TC table](#37-reference) above and chain table for `modelid1` vs child.)

**4. Stock the vendor:**
```sql
INSERT INTO npc_vendor (entry, item, maxcount, incrtime, ExtendedCost)
VALUES (100050, 100060, 0, 0, 0);   -- maxcount 0 = unlimited, ExtendedCost 0 = pure gold
```
> **TC:** same `npc_vendor` table; column names match here.

**5. Give it a quest** (assume quest `100070` already exists from [Story & Quests](#06-story)):
```sql
INSERT INTO creature_queststarter (id, quest) VALUES (100050, 100070);
INSERT INTO creature_questender  (id, quest) VALUES (100050, 100070);
```

**6. Add a hello line via Eluna** (`lua_scripts/brann.lua`):
```lua
local NPC = 100050
local function OnHello(event, player, creature)
    creature:SendUnitSay("The Modkit armory is open, "..player:GetName().."!", 0)
    player:GossipComplete()  -- close any auto menu so vendor/quest icons still work
end
RegisterCreatureGossipEvent(NPC, 1, OnHello)  -- 1 = ON_HELLO
```

**7. Apply everything (no restart needed):**
```
.reload item_template
.reload creature_template
.reload npc_vendor
.reload creature_queststarter
.reload creature_questender
.reload eluna
```

**8. Spawn and verify:**
```
.gps                 -- note your coords
.npc add 100050      -- spawns Brann, saved to the creature table
```
*Expected result:* a giant (2.0 scale) NPC with **both** a gold-coin vendor icon and a yellow `!` questgiver
icon. Right-click → he greets you by name (Eluna), opens the vendor with the tabard for 5 gold, and offers the
quest. `.npc info` on him confirms `Entry: 100050`, `npcflag: 130`. If the model is invisible, displayid `6373`
isn't in the player's client — but `6373` is a **stock** WotLK id, so it works for everyone with no MPQ. (Make
it custom and you're back to the Golden Rule.)

📸 *Screenshot slot: Quartermaster Brann spawned at 2.0 scale showing both vendor and quest icons → save as assets/shots/37-reference-4.png*

---

## Troubleshooting — if it didn't work

| Symptom | Likely cause | Fix |
|---|---|---|
| NPC spawns as a **red error cube** or is invisible | `displayid` points at a `CreatureDisplayInfo` row the *client* doesn't have | Use a stock id, or add the DBC row to **both** client MPQ and server `data/dbc/` (Golden Rule). Verify with `.morph <id>` — if you also see a cube, the id is bad. |
| `.reload <table>` says **"Unknown command"** | that table isn't hot-reloadable, or wrong name (AC vs TC) | Restart worldserver for DBC/conf/C++; check the exact table name (`creature_template`, not `creatures`). |
| SQL import errors **"Unknown column"** | AC-vs-TC column mismatch (`id1` vs `id`, model child table vs `modelid1`) | Match columns to your core; see the AC-vs-TC tables above. |
| Vendor icon missing but quest icon shows (or vice-versa) | `npcflag` is a **value not a mask** in your head — you set 128 *or* 2, not 130 | Set `npcflag = 130` then `.reload creature_template`; re-select the NPC. |
| Item shows but **icon is a red `?`** | `ItemDisplayInfo`/icon `.blp` missing client-side, or wrong `displayid` | Use a stock `displayid`, or ship the icon `.blp` in the client MPQ; confirm icon name in `ItemDisplayInfo.dbc`. |
| Custom spell **disconnects the player on cast** | client `Spell.dbc` and server disagree on that spell id | Sync `Spell.dbc` in both places; on AC prefer the `spell_dbc` table for server-side spells. |
| SmartAI does nothing | `AIName` not set to `'SmartAI'`, or you forgot `.reload smart_scripts` | Set `AIName='SmartAI'` on `creature_template`, reload, then re-spawn or `.die`/`.respawn` the creature. |
| Eluna hook never fires | wrong event id for your core build, script not in `lua_scripts/`, or syntax error | `print(event)` to confirm the id; check the worldserver log for Lua errors; `.reload eluna`. |
| Change works for **you** but not other players | their client MPQ is older than the server's DBC/model | Push the updated `patch-MOD.MPQ` to every client (your launcher), then they restart the client. |
| `.account set gmlevel` "does nothing" | missing the trailing **realm id** arg | `.account set gmlevel <user> 3 -1` (the `-1` = all realms). |
| Spawn appears then **vanishes on restart** | you used `.go xyz`/console insert without the spawn being saved, or `spawntimesecs`/phase hides it | `.npc add` saves automatically; check `creature.spawntimesecs` and `phaseMask`/`PhaseId` ([Phasing](#13-phasing-conditions)). |
| Loot never drops | `creature_template.lootid` doesn't match the `Entry` in `creature_loot_template`, or `ChanceOrQuestChance` is 0 | Point `lootid` at the loot `Entry`; set a non-zero chance ([Vendors & Loot](#07-vendors-loot)). |

---

## Common mistakes & gotchas

- **Reload vs restart.** SQL world tables → `.reload <table>`. **DBC, `worldserver.conf`, and C++ → full
  worldserver restart.** No `.reload` will pick those up. Eluna → `.reload eluna`. UI addon → `/reload`.
- **Client + server DBC both needed.** Editing only the server `data/dbc/` (or only the client MPQ) is the
  single most common custom-content failure. Every DBC row goes in **both**, every time.
- **AC vs TC column names.** `creature.id1` (AC) vs `creature.id` (TC); `creature_template_model` child table
  (AC) vs `modelid1..4` inline (TC); `npc_trainer` (AC) vs `trainer`+`trainer_spell` (TC). Copy-pasting a
  tutorial across cores is the #1 source of "Unknown column."
- **Bitmask vs plain value.** Adding values that are masks (npcflag, race, school) is correct; adding values
  that are plain enums (quality, item class, rank) produces garbage. See the mask-vs-value warning above.
- **Signed vs unsigned.** `entryorguid` in `smart_scripts` is **signed**: positive = the entry (all spawns),
  negative = a specific GUID. `phaseMask` and flag columns are unsigned bitmasks; don't put `-1` there expecting
  "all" unless the column docs say so.
- **Custom id ranges.** Don't reuse retail ids (≤ ~60000) for custom content — a DB update can overwrite them.
  Stay in your reserved high range.
- **`.npc add` saves; raw `INSERT` may not respawn.** After a manual `creature` INSERT, the spawn won't appear
  until the grid loads it — `.reload creature` (AC) or relog/restart, or just use `.npc add`.
- **Gossip eats vendor/quest icons.** If you register a gossip `ON_HELLO` and open a custom menu, call
  `player:GossipComplete()` (or design the menu) so the default vendor/quest interaction still works.
- **Money is copper, not gold.** `BuyPrice = 5` is 5 **copper**, not 5 gold. 5 gold = `50000`.
- **DisplayID ≠ entry.** `.npc add` takes the **entry**; `.morph` takes the **displayid**. Mixing them spawns
  the wrong thing or morphs into a cube.
- **`.reload all` is AC-only and heavy.** Don't lean on it on a live realm; reload the specific table.

---

## FAQ

**Q: What's the difference between an `entry` and a `guid`?**
A: An **entry** is the *template* id (one row in `creature_template` — the "kind" of NPC). A **guid** is one
*placed copy* (a row in the `creature` spawn table). `.npc add 448` spawns Hogger's entry; each spawn gets its
own guid. SmartAI `entryorguid` positive = the entry (affects all copies), negative = one guid.

**Q: Do I always have to edit DBCs to add custom content?**
A: No — most content (NPCs, items, quests, loot, vendors, SmartAI) is **pure SQL** in the world DB and needs no
DBC edit, as long as you reuse a **stock** `displayid`/icon. You only touch DBCs when you need a *new look*
(custom model, custom icon, new map/area/race). On AzerothCore, even some custom **spells** can live in the
`spell_dbc` table without editing the client `Spell.dbc`.

**Q: I changed a `.dbc` and ran `.reload` — why no change?**
A: DBCs are **not** hot-reloadable. They load at worldserver startup (server side) and at client launch (client
side). Restart the worldserver and relaunch the client. And confirm you updated *both* copies.

**Q: Where do I find the `displayid` / `modelid` for an existing creature or item?**
A: `.lookup creature <name>` or `.npc info` on a spawn for creatures; `.lookup item <name>` for items. To read
the actual model file behind a display id, open `CreatureDisplayInfo.dbc` → `CreatureModelData.dbc` in WDBX, or
use **wow.export** to browse models and copy their exact id/filename.

**Q: My friend connected but my custom model is invisible for them. Why?**
A: The server only sends the **id**; the client renders from its **own** MPQ. Your friend's
`patch-MOD.MPQ` is older than your server's DBC, so the id maps to nothing on their machine. Push the updated
patch to every player (your launcher handles this) and have them restart the client. This is the Golden Rule in
action — see [Packaging](#18-packaging).

**Q: Is this lesson valid for both AzerothCore and TrinityCore?**
A: Yes — the DisplayID chains, DBC fields, numeric ids, SmartAI ids, and GM commands are identical. The
**differences are table/column names and where models live**, all captured in the AC-vs-TC tables above. When
something breaks across cores, check the spawn-id column and the creature-model location first.

**Q: How do I undo a spawn or a bad change?**
A: For a spawn: select it and `.npc delete` (creatures) / `.gobject delete` (objects). For a template/SQL
change: keep your inserts in a versioned `.sql` file so you can write a matching `DELETE`, and **back up before
big imports** ([Backups](#32-backups)). For a morph on yourself: `.demorph`.

---

## Things to try

- **Trace a chain by hand.** Pick Hogger (entry 448): `creature_template` → its model row → look that
  `CreatureDisplayInfo` id up in WDBX → find the `.m2` path. Now you can re-skin anything.
- **Spawn-from-`.gps`.** Stand somewhere, `.gps`, then `INSERT` a `creature` row at those coords — you just
  placed an NPC with no tool but the game.
- **npcflag math.** Make one NPC a vendor *and* questgiver by setting `npcflag = 130` (128+2), then
  `.reload creature_template`. Watch both icons appear.
- **Live SmartAI.** Add the boss rows from
  [files/37-reference-smartai-ids.sql](files/37-reference-smartai-ids.sql), `.reload smart_scripts`, and pull
  the creature — no restart needed.
- **Eluna welcome message.** Paste the login hook from
  [files/37-reference-eluna-hooks.lua](files/37-reference-eluna-hooks.lua), `.reload eluna`, relog, and see it
  fire.
- **Diff AC vs TC.** Open the same creature on both cores and note which columns moved — it'll save you hours
  later.

---

## Quick-reference checklist
- [ ] I can name all four **DisplayID chains** from SQL → DBC → client file from memory
- [ ] I know **custom DBC rows go in BOTH client MPQ and server `data/dbc/`**
- [ ] I have the **GM command** sheet handy (`.gps`, `.npc add`, `.lookup`, `.reload`)
- [ ] I know the **SmartAI** event/action/target ids and how phases gate rows
- [ ] I know the **Eluna** register-functions and that hooks must re-check server-side
- [ ] I have the **id sheet** (race/class/stat/npcflag/quality) bookmarked
- [ ] I know the **deploy map** (sql→DB+reload, lua→reload eluna, dbc→restart)
- [ ] I know which **tool** opens which file (DBC→WDBX, MPQ→MPQ Editor, DB→HeidiSQL/Keira3)
- [ ] I know the **AC-vs-TC** gotchas (DB names, `id1` vs `id`, model location)
- [ ] I can tell a **bitmask** (add them) from a **plain value** (don't)
- [ ] I can build the **worked-example vendor NPC** end to end without looking
- [ ] I know the **Troubleshooting** table by symptom (cube, `?` icon, disconnect, no reload)
- [ ] All download files are saved where I can grab them fast

---

## 🎓 Course complete — you now own the whole platform
Foundation → content (textures/items/creatures/models/spells) → behavior (SmartAI/Eluna/C++) → world
(zones/dungeons/transports/PvP) → systems (races/classes/professions/achievements/currencies) → operations
(config/website/backups/security/performance) → polish (localization/FX). Everything connects through the
chains and ids on this page. Keep it open, build relentlessly, and go make something legendary. 🍻

Next, mop up the [Loose Ends](#38-loose-ends) and read [Hosting](#39-hosting) when you're ready to go public.
