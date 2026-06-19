<!-- pass2-complete -->
# Battlegrounds & Arenas

PvP — **player versus player** — is some of the most replayable content a 3.3.5 realm can offer: it never
runs out, it scales with your population, and it costs you almost nothing to keep alive. This lesson is the
*complete* PvP toolkit for WotLK servers. There are exactly **three levels of PvP work**, and 90% of what
people call "custom PvP" is the first one: **tune** the dozens of `worldserver.conf` knobs, **reward** it with
honor/arena vendors, then **script** custom matches in Eluna. Building a *brand-new battleground map* is the
rare deep end (custom map + C++). We cover all three, every config key, and a full working scripted-arena.

![PvP has three levels: tune the worldserver.conf Battleground settings, script custom matches in Eluna (queue NPC then teleport in then set factions hostile then score kills then reward then teleport out), or build a brand-new battleground with a custom map plus a C++ BattlegroundScript; rewards flow through honor/arena ItemExtendedCost vendors and holiday weekends](assets/26-pvp.svg)

> **The one idea:** a *battleground* and an *arena* are engine systems with fixed maps and rules. You don't
> usually "make a new one" — you **tune** the existing ones (brackets, honor rates, min players), **reward**
> them (honor/arena vendors), and for anything truly custom you **script a fake arena in Eluna** instead of
> writing a real BG. Read [Server Config & Rates](#30-server-config) for where `worldserver.conf` lives,
> [Custom Creature](#04-creature) for NPCs, [Eluna Scripting](#05-lua) for the scripting, and
> [Vendors & Loot](#07-vendors-loot) for the ExtendedCost reward system we lean on here.

**What you'll build:** a tuned BG/arena config, an honor/arena reward vendor, a Battlemaster queue NPC, and a
complete **scripted event arena** (queue → teleport → hostile → score → reward → out) in Eluna.
**What you need:** a dev server from [Engine Setup](#01-engine), and (for custom ExtendedCost) WDBX Editor + an
MPQ patch as in [Texture/MPQ basics](#02-texture).
**Time:** ~10 minutes for config + vendor; ~30 for the scripted arena.

⬇ Downloadable files for this lesson:
- [26-pvp-worldserver-conf.txt](files/26-pvp-worldserver-conf.txt) — every PvP/BG/arena conf key, annotated
- [26-pvp-rewards.sql](files/26-pvp-rewards.sql) — honor/arena vendor + Battlemaster NPC
- [26-pvp-arena-event.lua](files/26-pvp-arena-event.lua) — the full scripted event arena
- [26-pvp-walkthrough.sql](files/26-pvp-walkthrough.sql) — the complete worked-example NPCs (vendor + Battlemaster + arena herald), AC + TC notes inline

> 💡 **Reloads:** config keys below are read **at startup** — edit `worldserver.conf`, then **restart**
> `worldserver`. Vendor SQL hot-reloads with `.reload npc_vendor`. Eluna hot-reloads with `.reload eluna`.
> Anything in a `.dbc` (ExtendedCost, Holidays) needs a **client MPQ patch + restart** — it cannot be reloaded.

> 📸 *Screenshot slot: the battleground scoreboard at the end of a match showing honor awarded → save as assets/shots/26-pvp-scoreboard.png*

---

## Battlegrounds vs. Arenas vs. World PvP — the vocabulary

Define the terms first, because the config keys are split across them:

| Term | What it is | Where it lives |
|---|---|---|
| **Battleground (BG)** | instanced objective PvP (capture flags/bases): Warsong Gulch, Arathi Basin, Alterac Valley, Eye of the Storm, Strand of the Ancients, Isle of Conquest | engine-coded maps; queue via a **Battlemaster** NPC |
| **Arena** | instanced 2v2 / 3v3 / 5v5 deathmatch on small maps; can be **rated** (changes your team rating) or **skirmish** (unranked) | engine-coded; queue via the arena UI / Battlemaster |
| **World PvP** | open-world objectives (Wintergrasp, Lake Wintergrasp vehicles) and faction flagging | partly engine, partly `game_event` ([Events](#27-events-triggers)) |
| **Honor** | the BG currency you spend on PvP gear | a player field; gained per honorable kill / BG objective |
| **Arena points** | the weekly arena currency for top-tier gear | a player field; awarded weekly from rated arena rating |
| **Bracket** | the 10-level band players are matched in (10–19, 20–29 … 70–79, **80**) | fixed engine logic, not a single conf key |
| **ItemExtendedCost** | how a vendor charges honor/arena/tokens instead of gold | `ItemExtendedCost.dbc` (client) — see [Vendors](#07-vendors-loot) |

> ⚠️ **Bullet point that trips everyone up:** *brackets are hard-coded 10-level bands.* You cannot make a
> "level 42–48 bracket" with a config key — it's engine logic. You change *who matters in a bracket* with gear
> rules and modules (twink control), not by inventing new bands.

---

## Level 1 — Tune what exists (the `worldserver.conf` reference)

This is where almost all real "custom PvP" happens. The keys below are the **AzerothCore** names; TrinityCore
is nearly identical (search your `worldserver.conf.dist` for the closest match). Edit **`worldserver.conf`**
(not the `.dist` template), then **restart** the worldserver.

### Match-start & flow

| Key | What it does | Why / example |
|---|---|---|
| `Battleground.PrematureFinishTimer` | ms an emptying BG runs before it auto-ends | `300000` (5 min); stops one-sided BGs dragging |
| `Battleground.InvitationType` | how/when the queue invites players | `0` = invite once the **minimum** for the bracket is met; modules add "instant" modes |
| `BattleGround.PremadeGroupWaitForMatch` | ms a premade group waits to be matched vs another premade | `1800000` (30 min); separates premades from PUGs |
| `Battleground.GiveXPForKills` | `1` = honorable kills grant XP | `1` makes leveling-bracket BGs a viable way to level |
| `Battleground.StoreStatistics.Enable` | save per-match stats to the characters DB | `1` so your website/armory can show BG stats |
| `Battleground.QueueAnnouncer.Enable` | announce queue sizes in chat | `1` on low-pop realms so people see a BG forming |
| `Battleground.QueueAnnouncer.PlayerOnly` | only the queuing player sees the announce | `0` = whole server sees it |
| `Battleground.ReportAFK` | how many AFK reports remove a player | `3` (vanilla); lower it on a strict realm |
| `Battleground.ReportAFK.Timer` | seconds between allowed AFK reports per reporter | `4`; stops report-spam |
| `Battleground.DisableQuestShareInBG` | block quest sharing inside a BG | `1` to stop cheese; `0` retail |
| `Battleground.TrackDeserters.Enable` | apply the Deserter debuff to leavers | `1` so people don't bail mid-match |
| `Battleground.CastDeserterOnAfk` | also Deserter the AFK-kicked, not just early-leavers | `1` to punish AFK farmers |

> 💡 **AC vs TC key spelling — read this before you grep.** AzerothCore uses **both** `Battleground.` and
> the legacy `BattleGround.` (capital G) prefixes depending on the key's age — that's why the premade key above
> is `BattleGround.PremadeGroupWaitForMatch` but most others are `Battleground.`. **TrinityCore** standardised
> on `Battleground.` everywhere and does **not** ship `PvPToken.*`, `CFBG.*`, or `Battleground.TrackDeserters`
> (deserter is hard-wired on TC). Always search your own `worldserver.conf.dist` for the nearest match rather
> than copying a key blind — a typo'd key is silently ignored, no error.

> 💡 **The single most useful testing trick:** to pop a battleground **solo** while developing, you need the
> minimum players for the bracket to be **1**. Vanilla 3.3.5 has fixed minimums (e.g. WSG needs 10/side), so
> the practical route is a module — **mod-instanced-battlegrounds** / **mod-solocraft** style — or the
> `.debug bg`/GM queue commands. On a *live* realm, leave minimums at retail values.

### Honor & kill behaviour

| Key | What it does | Why / example |
|---|---|---|
| `Rate.Honor` | global multiplier on **all** honor gains | `1` retail; `5` for a fast PvP realm |
| `Death.CorpseReclaimDelay.PvP` | `1` = apply the corpse-run delay after PvP deaths | `0` removes the res delay for fast-paced PvP |
| `Rate.Reputation.Gain` | scales **all** reputation, incl. PvP factions (Frostwolf/Stormpike, etc.) | `2` to speed AV rep grinds |
| `HonorPointsAfterDuel` | honor granted to the winner of a **duel** | `0` retail; set a small number to reward duels |
| `PvP.FactionBalance` *(mod-cfbg / some forks)* | nudge auto-balance toward the underdog faction | leave unset on stock cores |
| `PvPToken.Enable` | (mod-pvp-token) drop an item token on each honorable kill | `1` for a "kill = loot" world-PvP incentive |
| `PvPToken.ItemID` | which item the token grants | e.g. `29434` (Badge of Justice) |
| `PvPToken.ItemCount` | how many per kill | `1` |
| `PvPToken.MapAllowType` | where tokens may drop | `4` = everywhere; restrict to BGs/world as desired |

### Arena settings

| Key | What it does | Why / example |
|---|---|---|
| `Arena.ArenaSeason.ID` | which arena season is active | `1`–`8`; sets the gear tier available |
| `Arena.ArenaSeason.InProgress` | `1` = season running, arena points flow | set `0` between seasons to freeze points |
| `Arena.ArenaStartRating` | rating brand-new teams begin at | `0` retail |
| `Arena.ArenaStartPersonalRating` | personal rating new players begin at | `0` retail |
| `Arena.ArenaStartMatchmakerRating` | starting MMR (match-making rating) | `1500` is the standard neutral MMR |
| `Arena.QueueAnnouncer.Enable` | announce arena queue pops | `1` on low-pop to help skirmishes form |
| `Arena.ArenaSeason.PreviousId` | the season just ended (drives the title/reward sweep) | set to the old number when you roll a season |
| `Arena.ArenaWinRatingModifier1` | rating gained per win below the soft cap | tune to make ladders climb faster/slower |
| `Arena.ArenaWinRatingModifier2` | rating gained per win above the soft cap | the diminishing-returns half |
| `Arena.ArenaLossRatingModifier` | rating lost per loss | lower it to soften a brutal ladder |
| `Arena.ArenaMatchmakerRatingModifier` | how fast MMR moves per game | bigger = faster placement |
| `MaxArenaPoints` | hard cap on stored arena points | `5000` retail; raise to let players bank for a tier |

> 💡 **Honor vs arena RATE:** `Rate.Honor` directly multiplies honor. **Arena points have no simple rate
> multiplier** — they're awarded weekly based on your team's rating and games played, governed by the season
> being `InProgress`. To "hand out more arena points," either run a module that adjusts the weekly award or
> grant them directly with a GM command / Eluna (`player:ModifyArenaPoints(n)` on Eluna builds that expose it).

### Cross-faction battlegrounds

Retail 3.3.5 BGs are strictly **Horde vs Alliance**. On a low-population realm one faction can never queue. The
fix is a **module** (AzerothCore: **mod-cfbg**, "cross-faction battlegrounds") which lets both factions share
queues and even fill the same team:

| Key (mod-cfbg) | What it does |
|---|---|
| `CFBG.Enable` | master on/off for cross-faction BGs |
| `CFBG.EvenTeams.Enabled` | balance the number of players per side |
| `CFBG.Include.Avg.Ilvl.MaxLevel` | factor average item level into balancing |

> ⚠️ **AzerothCore vs TrinityCore:** cross-faction BG is a **module on AzerothCore**. TrinityCore has no
> first-party CFBG; you'd need a community patch or core edit. Don't expect a stock conf key for it on either.

📄 Every key above, annotated and ready to copy into your conf: **[26-pvp-worldserver-conf.txt](files/26-pvp-worldserver-conf.txt)**.

> 📸 *Screenshot slot: the worldserver console at startup showing the Battleground subsystem loading and bracket setup → save as assets/shots/26-pvp-bg-startup.png*

---

## Level 2 — Reward it (honor/arena vendors & holidays)

PvP is only fun if there's gear to chase. Rewards are pure data — they reuse the **ExtendedCost** system from
[Vendors & Loot](#07-vendors-loot). The price in honor/arena/tokens is **not** on the vendor row; it lives in
`ItemExtendedCost.dbc`. The vendor row just references an ExtendedCost **ID**.

### The vendor chain (recap from lesson 07, applied to PvP)

1. Flag the NPC `128` (VENDOR) — add `1` for a gossip menu first → `npcflag = 129`.
2. List its stock in `npc_vendor`, putting an **ExtendedCost ID** in the `ExtendedCost` column.
3. Set the **item's `BuyPrice = 0`** or it charges gold *on top of* the honor/arena cost.

```sql
UPDATE creature_template SET npcflag = 129 WHERE entry = 900261;   -- gossip + vendor

DELETE FROM npc_vendor WHERE entry = 900261;
INSERT INTO npc_vendor (entry, slot, item, maxcount, incrtime, ExtendedCost) VALUES
  (900261, 0, 51526, 0, 0, 2425),   -- arena gear: stock ExtendedCost id 2425
  (900261, 1, 40395, 0, 0, 1813),   -- honor weapon: stock ExtendedCost id 1813
  (900261, 2, 90000, 0, 0, 900);    -- custom: our Blade for a CUSTOM cost (row 900)
```

### `ItemExtendedCost.dbc` columns — the PvP price tag

This `.dbc` is **client-side**. Stock 3.3.5 already ships hundreds of rows (all WotLK PvP gear), so referencing
an existing ID needs **no client patch**. A *custom* cost means adding a row in WDBX Editor and packing it into
your MPQ.

| Column | What it does | Why / example |
|---|---|---|
| `ID` | the number you put in `npc_vendor.ExtendedCost` | the link between vendor and price |
| `HonorPoints` | honor charged | `2000` |
| `ArenaPoints` | arena points charged | `1500` for a tier piece |
| `RequiredArenaSlot` | arena bracket gate (rarely used at 3.3.5) | `0` normally |
| `RequiredItem[1..5]` | up to 5 token **item entries** required | `20560` = Mark of Honor |
| `RequiredItemCount[1..5]` | how many of each token | `5` |
| `RequiredPersonalArenaRating` | **min arena rating** to buy | `1850` gates "elite" gear behind rating |
| `RequiredFactionId` | a faction the buyer must have standing with | `0` for PvP gear (used by faction quartermasters) |
| `RequiredFactionStanding` | the rank with that faction (Honored=5, Revered=6, Exalted=7) | pair with `RequiredFactionId` for rep-gated items |
| `ItemPurchaseGroup` | grouping for shared-purchase logic | leave `0` |

> ⚠️ **`HonorPoints`/`ArenaPoints` are stored x-by-the-client.** In 3.3.5 the *displayed* honor/arena value is
> the raw points (no x100 multiplier — that was a Cataclysm change). Put the literal honor cost (`2000` = 2000
> honor) in the field. If your gear shows a price 100x too high, you copied a Cata-era DBC row.

**Example custom row `900`** — *2000 honor + 5× Mark of Honor (item 20560)*:
`ID=900, HonorPoints=2000, RequiredItem1=20560, RequiredItemCount1=5`. Any `npc_vendor` row with
`ExtendedCost = 900` now charges exactly that. To gate behind rating, add `RequiredPersonalArenaRating = 1850`.

📄 Full vendor + Battlemaster SQL: **[26-pvp-rewards.sql](files/26-pvp-rewards.sql)**.

### Battlemaster NPC — queue real BGs from a custom NPC

To let players queue a battleground from *your* NPC, flag it `1048576` (BATTLEMASTER) and link it in
`battlemaster_entry`:

| Column | What it does |
|---|---|
| `entry` | the NPC's `creature_template.entry` |
| `bg_template` (AC) / `bgTypeId` (TC) | which BG it queues |

**Complete `BattlegroundTypeId` table for 3.3.5a** (the value you put in `battlemaster_entry`):

| Id | Battleground / Arena | Map id | Why / example |
|---|---|---|---|
| `1` | Alterac Valley | 30 | the big 40v40 |
| `2` | Warsong Gulch | 489 | the classic flag BG; what the example queues |
| `3` | Arathi Basin | 529 | 5-node resource race |
| `4` | **Arena (group)** | — | a Battlemaster row of `4` opens the **arena** queue, not one map |
| `7` | Eye of the Storm | 566 | flag + 4 towers |
| `9` | Strand of the Ancients | 607 | attack/defend siege |
| `30` | Isle of Conquest | 628 | WotLK vehicle BG |
| `32` | Random Battleground | — | the "Random BG" daily picker (engine selects) |
| `108` | Nagrand Arena | 559 | arena map (used by the arena queue, not a Battlemaster row) |
| `109` | Blade's Edge Arena | 562 | arena map |
| `110` | Ruins of Lordaeron | 572 | arena map |
| `111` | Dalaran Sewers | 617 | arena map |
| `112` | Ring of Valor | 618 | arena map |

> 💡 **One Battlemaster, many BGs.** `battlemaster_entry` is a *many-rows-per-entry* table — insert several rows
> with the **same `entry`** and different bg ids to make one NPC offer the whole BG window:
> `INSERT ... VALUES (900262,1),(900262,2),(900262,3),(900262,4);` gives AV + WSG + AB + the arena queue from a
> single Warmaster.

```sql
UPDATE creature_template SET npcflag = 1048576 WHERE entry = 900262;   -- BATTLEMASTER
DELETE FROM battlemaster_entry WHERE entry = 900262;
INSERT INTO battlemaster_entry (entry, bg_template) VALUES (900262, 2);  -- queues WSG
```

### Holidays — "Call to Arms" BG weekends

A **BG weekend** (bonus honor for one battleground) is a **holiday** driven by the game-event system:

| Piece | What it does | Where |
|---|---|---|
| `Holidays.dbc` | defines each holiday's schedule/recurrence and its `HolidayNameID` | client `.dbc` |
| `HolidayNames.dbc` | the displayed holiday name | client `.dbc` |
| `BattlegroundHoliday` (engine link) | maps a holiday to the BG it boosts | engine logic by `BattlegroundTypeId` |
| `game_event` row | the **schedule** that turns the weekend on/off | world DB ([Events & Triggers](#27-events-triggers)) |

So a "Warsong Gulch weekend" = a `game_event` that, while active, flags WSG as the holiday BG and grants bonus
honor for its first win. You schedule it the same way as any seasonal event — covered fully in
[Game Events & Area Triggers](#27-events-triggers).

> 💡 **PvP titles & ranks** (Grand Marshal, High Warlord, Gladiator) are awarded as **titles** — see
> [Achievements, Titles & Factions](#23-achievements-titles-factions). Hand them out via achievement criteria
> or directly in Eluna with `player:SetKnownTitle(id)`.

---

## Level 3a — Script custom matches (Eluna BG/arena hooks)

Before building anything new, know that **Eluna can react to the existing PvP systems** — add custom scoring,
buffs, or announcements to real BGs and arenas. The hooks you'll use most:

| Eluna registration | Fires when | PvP use |
|---|---|---|
| `RegisterPlayerEvent(6, fn)` | `ON_KILL_PLAYER` — a player kills another player | custom scoring, "first blood" reward, kill-streak buffs |
| `RegisterPlayerEvent(8, fn)` | `ON_KILLED_BY_CREATURE`/death paths | death counters, penalties |
| `RegisterPlayerEvent(27, fn)` | `ON_MAP_CHANGE` — entering/leaving a map/instance | detect entering a BG/arena map → apply a buff |
| `RegisterPlayerEvent(4, fn)` | `ON_LOGOUT` | clean up a player who quits mid-match |
| `RegisterCreatureGossipEvent(id, 1/2, fn)` | gossip hello / select on your queue NPC | the lobby UI |
| `CreateLuaEvent(fn, ms, repeats)` | a world timer (`repeats = 0` → forever) | the **match clock** for timers/sudden-death |

> ⚠️ **Event id numbers vary slightly between Eluna builds.** The names (`PLAYER_EVENT_ON_KILL_PLAYER` etc.)
> are stable; the integers can differ between AzerothCore-Eluna and TrinityCore-Eluna. Check your build's
> `PlayerEvents` enum (in the Eluna source) and prefer the named constant if your build exposes it.

**Example — a "sudden death" rule layered on any BG:** a `CreateLuaEvent` clock that, N minutes in, drops a
stacking damage-amp aura on everyone still in the BG map, forcing a finish. That's exactly the pattern the full
arena script below uses for its time limit.

> 💡 **Why script instead of edit the core?** Eluna **hot-reloads** (`.reload eluna`) and survives core
> updates. A real BG objective change means C++ and a recompile every update. Reach for Eluna first.

---

## Level 3b — The scripted event arena (the practical "custom PvP")

Here's the move that gives you "custom PvP" with **no new map and no C++**: a **scripted event arena**. A
gossip NPC gathers players into a lobby; when enough join, the script **teleports** them to an arena spot,
**sets their factions hostile**, **counts kills**, **rewards** the last one standing, and **teleports everyone
home**. This is how realms run GurubashiArena-style brawls and tournament events.

The flow (and the diagram at the top):

```
queue NPC (gossip)  ->  lobby fills to MIN_PLAYERS  ->  countdown
   ->  teleport everyone to the arena pads
   ->  SetFaction() so sides are hostile to each other
   ->  match clock counts down; ON_KILL_PLAYER / alive-count scores it
   ->  last one standing  ->  AddItem() the prize (server-authoritative!)
   ->  resurrect + teleport everyone back to where they started
```

### The key techniques

| Technique | API | What it does |
|---|---|---|
| Force two players to be enemies | `player:SetFaction(factionId)` | give each side a faction that's at war with the other; `14` = hostile-to-all (FFA), `35` = friendly-to-all (reset) |
| Move them into/out of the arena | `player:Teleport(map, x, y, z, o)` | drop-in pads + send-home; **save their origin first** |
| The match clock | `CreateLuaEvent(fn, 1000, 0)` | a 1-second repeating world timer; `RemoveEventById(id)` to stop |
| Detect a win | count alive fighters each tick **and/or** `RegisterPlayerEvent(6)` | server decides the winner — never the client |
| Grant the prize | `player:AddItem(item, count)` / `player:ModifyMoney(c)` | the **server** hands out the reward after verifying the win |
| Lobby UI | `GossipMenuAddItem` / `GossipSendMenu` | join/leave buttons on the queue NPC |
| Cleanup on quit | `RegisterPlayerEvent(4)` (logout) | drop a player who logs out mid-match so scoring stays correct |

**Faction ids worth knowing for `SetFaction()`** (from `FactionTemplate.dbc`, safe to reuse):

| Faction id | Behaviour | Use in a scripted arena |
|---|---|---|
| `35` | friendly to everyone | the **reset** value — set this before teleporting players home |
| `14` | **hostile to everyone** (monster faction) | pure FFA brawl: give *all* fighters `14` |
| `1732` / `1735` | a paired "at war with each other" set | the example's two-team setup (`FACTION_A`/`FACTION_B`) |
| `2` (Orgrimmar) / `1` (Stormwind-ish) | real city factions | only if you want side colours to read as Horde/Alliance |

> 💡 **Save the player's *real* faction, not just 35.** `SetFaction(35)` makes everyone neutral, which is fine
> for sending them home, but a cleaner script stores `player:GetFaction()` in `origin` and restores the **exact**
> id on exit so race/city standing is untouched. The shipped script uses 35 for simplicity — upgrade it if you
> run permanent events.

**Real arena-map drop-in coords** (so you don't have to fly there with `.gps`):

| Map | Map id | Pad A (x, y, z) | Pad B (x, y, z) |
|---|---|---|---|
| Gurubashi Arena (open world, map 0) | 0 | `-13205, 213, 31` | `-13235, 243, 31` |
| Ruins of Lordaeron (instanced arena) | 572 | `1285, 1667, 39` | `1276, 1648, 39` |
| Nagrand Arena | 559 | `4055, 2919, 13` | `4012, 2876, 13` |

> ⚠️ Teleporting players into a **real instanced arena map (572/559/…)** without the engine's BG setup means no
> gates, no spectator cam, and the map may evict them — for a *scripted* event prefer an **open-world** spot
> (map 0/1) or a custom zone ([World Editing](#15-world-editing)). The shipped script defaults to Gurubashi for
> exactly this reason.

### A worked excerpt

The complete, runnable script is **[26-pvp-arena-event.lua](files/26-pvp-arena-event.lua)** — drop it in
`lua_scripts/`, spawn the queue NPC (`creature_template` entry `900260`, `npcflag = 1`), `.reload eluna`, and
have two test players join. The heart of it:

```lua
-- when enough players have joined, start the match
local function startMatch()
    inMatch, elapsed, fighters = true, 0, {}
    local i = 0
    for guid in pairs(lobby) do
        local p = GetPlayerByGUID(guid)
        if p and p:IsInWorld() then
            saveOrigin(p)                       -- remember where to send them back
            fighters[guid] = p
            if i % 2 == 0 then                  -- alternate the two sides
                p:SetFaction(FACTION_A)         -- (for FFA: SetFaction(14) for everyone)
                p:Teleport(ARENA_MAP, PAD_A.x, PAD_A.y, PAD_A.z, PAD_A.o)
            else
                p:SetFaction(FACTION_B)
                p:Teleport(ARENA_MAP, PAD_B.x, PAD_B.y, PAD_B.z, PAD_B.o)
            end
            i = i + 1
        end
    end
    lobby = {}
    announce("The match has begun! Last one standing wins.")
    clockId = CreateLuaEvent(onClock, 1000, 0)  -- start the 1s match clock
end

-- the match clock decides the winner SERVER-SIDE
local function onClock()
    elapsed = elapsed + 1
    local alive, last = aliveCount()
    if alive <= 1 then endMatch(last) end       -- endMatch AddItem()s the prize
end
```

> ⚠️ **Server-authoritative is non-negotiable here** (see [Security & Anti-Cheat](#33-security)). The script
> decides the winner by counting *alive players the server can see* and hands the prize with `AddItem` — it
> **never** trusts a client message saying "I won." A reward script that believes the client will be claimed
> forever by a forged packet.

> 💡 **Reset their faction!** When the match ends, set everyone back to `35` (friendly-to-all) *before*
> teleporting home, or they'll wander the world flagged hostile and attackable. The example does this in
> `sendHome()`.

> 📸 *Screenshot slot: two characters fighting on the scripted arena pads with the lobby countdown announce in chat → save as assets/shots/26-pvp-event-arena.png*

---

## Worked example — a "Fast PvP weekend realm", start to finish

This ties every level together into one realistic build: **3x honor**, an **honor vendor** that sells the entry
weapon for *stock* honor (no client patch), a **Battlemaster** that queues Warsong Gulch, and the **scripted
event arena** — using safe custom ids `900260`–`900262`. Everything below is in
**[26-pvp-walkthrough.sql](files/26-pvp-walkthrough.sql)** with AC/TC notes inline; the order matters.

**1. Tune the conf (Level 1).** Edit `worldserver.conf` (not `.dist`):

```ini
Rate.Honor = 3
Battleground.QueueAnnouncer.Enable = 1
Battleground.TrackDeserters.Enable = 1
Arena.ArenaSeason.ID = 8
Arena.ArenaSeason.InProgress = 1
```

Save, then **restart worldserver** (these are startup-only).

**2. Create the three NPCs (Level 1 + 2).** Run `26-pvp-walkthrough.sql` against your **world** DB. It inserts:
the honor vendor `900261` (`npcflag 129`), the Battlemaster `900262` (`npcflag 1048576`, `battlemaster_entry → 2`
= WSG), and the arena herald `900260` (`npcflag 1`, gossip only). It also sets `BuyPrice = 0` on the weapon so
honor isn't doubled with gold.

**3. Hot-reload + spawn.** No restart needed for the SQL:

```
.reload creature_template
.reload npc_vendor
.npc add 900261        (face where the vendor stands)
.npc add 900262
.npc add 900260
```

**4. Drop in the scripted arena (Level 3b).** Put `26-pvp-arena-event.lua` in `lua_scripts/` (ModKit:
`20-source/lua/` then `build.ps1`), then:

```
.reload eluna
```

**5. Test each piece and the expected in-game result:**

| Action | Expected result |
|---|---|
| Kill a flagged enemy / dummy in PvP | `.honor` (or the floating text) shows ~**3x** the normal honor — `Rate.Honor` is live |
| Right-click **Quartermaster Vex** | a vendor window; the weapon costs **honor only**, no gold line — `BuyPrice = 0` + ExtendedCost `1813` |
| Right-click **Warmaster Grok** | the battleground window opens; "Join Battle" queues you for **Warsong Gulch** |
| Two test chars talk to **Arena Herald**, pick "Join the Arena" | lobby fills to 2 → 10-sec countdown → both teleport to the Gurubashi pads, turn **hostile**, fight |
| One player dies | the survivor gets the prize item via `AddItem`, both are resurrected and **teleported home**, factions reset to `35` |

If any row fails, jump to the troubleshooting table below — the symptom tells you exactly which step broke.

> 💡 **Why this order?** Conf first (needs a restart anyway), then SQL (hot-reloads), then Lua (hot-reloads).
> Doing Lua before the `creature_template` exists means the gossip hooks register against an entry the world
> doesn't know yet — harmless, but the NPC won't appear until you `.npc add` it.

---

## AzerothCore vs TrinityCore — the exact differences for PvP

The two cores are ~90% identical here, but the 10% that differs is exactly where copy-pasted SQL/conf fails:

| Thing | AzerothCore | TrinityCore |
|---|---|---|
| Battlemaster link column | `battlemaster_entry.**bg_template**` | `battlemaster_entry.**bgTypeId**` |
| Creature model | separate **`creature_template_model`** table (`CreatureID, CreatureDisplayID`) | **`creature_template.modelid1..4`** columns |
| Cross-faction BG | first-party **`mod-cfbg`** module (`CFBG.*` keys) | no first-party CFBG; needs a community patch / core edit |
| PvP token on kill | **`mod-pvp-token`** module (`PvPToken.*` keys) | no stock module; community patch |
| Deserter tracking | `Battleground.TrackDeserters.Enable` conf key | deserter is **hard-wired**, no toggle |
| Conf key prefix | mixes `Battleground.` and legacy `BattleGround.` | standardised `Battleground.` |
| Arena points via Eluna | `player:ModifyArenaPoints(n)` (exposed on most AC-Eluna builds) | method name/availability varies — check your build's `LuaPlayer` methods |
| `.reload` granularity | `.reload npc_vendor`, `.reload creature_template`, `.reload eluna` | same commands; `.reload eluna` only exists if Eluna is compiled in |
| Modules vs patches | drop a module folder, re-run CMake | mostly source patches + recompile |

> ⚠️ **The #1 cross-core trap:** running an **AC** vendor/Battlemaster script on **TC** errors on
> `creature_template_model` (TC has no such table) and on `bg_template` (TC wants `bgTypeId`). The walkthrough
> SQL flags both spots with `-- TC:` lines — read them before you run it on TrinityCore.

---

## Level 3c — A genuinely new Battleground (the deep end)

A *real*, new battleground — with capture points, flag carriers, resource scoring, its own queue and bracket —
is **core-level work**. It needs all of:

| Piece | What it is | Lesson / where |
|---|---|---|
| A **custom map** | a new `.map`/ADT terrain or a reused existing map id | [World Editing](#15-world-editing) (custom zones), Noggit |
| `Battlemaster` + `battlemaster_entry` | the NPC + BG queue link | this lesson, SQL above |
| A **`BattlegroundTypeId`** | a new enum value for your BG | C++ enum edit |
| A **C++ `BattlegroundScript`** | the objective/scoring logic (capture, flags, resources, win condition) | [C++ Scripting](#20-cpp) / [Modules](#16-modules) |
| Graveyards, spirit guides, start positions | spawn/res data for the new map | world DB + map data |

> ⚠️ This is the one PvP task you **cannot** do in pure SQL/Eluna. There's no `.dbc`/table that defines BG
> objective logic — it's compiled engine code. **AzerothCore vs TrinityCore:** both implement BGs in C++ under
> `src/server/game/Battlegrounds/`. The realistic path is to **copy an existing BG's class** (e.g. Warsong
> Gulch) as a template and rewire its objectives, or find a community module. For 99% of realms, the
> **scripted event arena above is the right answer** — it gives you custom PvP content without touching the core.

---

## Troubleshooting — if it didn't work

| Symptom | Likely cause | Fix |
|---|---|---|
| Conf change had no effect | Edited the `.dist` template, or only `.reload`-ed | Edit **`worldserver.conf`**; conf keys are startup-only → **restart worldserver** |
| Conf key seems ignored, no error | Key name typo'd or wrong core spelling (`BattleGround.` vs `Battleground.`) | Grep your own `worldserver.conf.dist` for the exact key; typos are silently skipped |
| Can't pop a BG solo to test | Stock bracket minimums are fixed (WSG needs 10/side) | Use **mod-instanced-battlegrounds**, GM `.debug bg`, or two accounts — don't lower live minimums |
| Vendor charges honor **and** gold | Item's `BuyPrice` isn't `0` | `UPDATE item_template SET BuyPrice = 0 WHERE entry = …;` then `.reload item_template` |
| Custom ExtendedCost shows nothing / wrong price | The `.dbc` edit isn't in the **client** | ExtendedCost is client-side — pack the DBC into your MPQ + **restart the client** (can't `.reload`) |
| Vendor window empty | `npcflag` missing **128** (VENDOR), or `npc_vendor.entry` mismatch | Set `npcflag = 129` (gossip+vendor) and ensure `npc_vendor.entry` = the creature entry; `.reload npc_vendor` |
| Battlemaster doesn't open the BG window | Wrong column for your core, or `npcflag` missing **1048576** | AC `bg_template`, TC `bgTypeId`; set `npcflag = 1048576`; `.reload creature_template` |
| Battlemaster opens but a BG is missing | No `battlemaster_entry` row for that bg id | Add one row **per bg** with the same `entry`; use `4` for the arena queue |
| Scripted arena: players stuck hostile after match | `SetFaction(35)` not called before send-home | Reset faction in `sendHome()` **before** the `Teleport` (the shipped script does) |
| Scripted arena: scoring breaks when someone leaves | `ON_LOGOUT` not handled | Remove the GUID from `fighters`/`lobby` on logout (event id `4`) |
| Match never ends (clock runs forever) | `aliveCount()` never reaches ≤1 (dead players still "in world"), or `RemoveEventById` not called | Check `:IsAlive()` not just `:IsInWorld()`; clear `clockId` in `endMatch` |
| Arena points not growing | `Arena.ArenaSeason.InProgress` is `0`, or it's not the weekly award tick | Set it to `1`; arena points are awarded **weekly** by rating — there is no per-match rate key |
| `SQL Error 1054 Unknown column 'bg_template'` | Ran an AC insert on **TrinityCore** | Use `bgTypeId` on TC (see the AC-vs-TC table) |
| `Table 'creature_template_model' doesn't exist` | Ran AC creature SQL on **TrinityCore** | Put the model in `creature_template.modelid1` on TC |

---

## Common mistakes & gotchas

- **Reload vs restart.** Conf = **restart**. `npc_vendor`/`creature_template`/`battlemaster_entry` =
  `.reload <table>`. Eluna = `.reload eluna`. **`.dbc` (ExtendedCost/Holidays) = client MPQ + restart** — there
  is *no* reload for DBC.
- **Editing the `.dist`.** `worldserver.conf.dist` is the template; the server reads `worldserver.conf`. Edits to
  the wrong file vanish on the next pull.
- **`BuyPrice` not zeroed.** ExtendedCost is **additive** to gold. Forgetting `BuyPrice = 0` means the item
  costs honor **plus** its gold price.
- **AC vs TC column names.** `bg_template` (AC) vs `bgTypeId` (TC); `creature_template_model` table (AC) vs
  `modelid1` column (TC). Copy-pasting across cores is the most common failure.
- **Bitmask vs value on `npcflag`.** `npcflag` is a **bitmask** — VENDOR `128`, BATTLEMASTER `1048576`, GOSSIP
  `1`. A pure vendor is `128`; vendor+gossip is `129`. Don't *replace* a flag you need — OR the bits together.
- **Brackets are hard-coded.** No conf key makes a "level 42–48 bracket"; bands are fixed 10-level engine logic.
- **Custom-id ranges.** Use a high, unused range (this lesson uses `900260+`) so a core update or a DB import
  never collides with stock ids. ExtendedCost custom rows should likewise sit above stock (stock tops out in the
  low thousands at 3.3.5).
- **Cataclysm DBC rows.** Honor/arena values in 3.3.5 are **not** x100 — that's a Cata change. A price 100x too
  high means you grabbed a Cata-era `ItemExtendedCost.dbc` row.
- **Faction reset is mandatory.** A scripted-arena player you forget to set back to `35` (or their real faction)
  roams the world **attackable by everyone** — a support nightmare.
- **Trusting the client for the win.** Always decide the winner server-side (count alive fighters). A reward
  script that believes a client "I won" packet will be farmed forever ([Security](#33-security)).
- **Eluna event-id numbers drift.** The names (`PLAYER_EVENT_ON_KILL_PLAYER`) are stable; the integers differ
  between AC-Eluna and TC-Eluna builds. Verify against your build's `PlayerEvents` enum.
- **Spawning into a real arena map.** Teleporting players into map 559/572/… for a *scripted* event gives no
  gates and may evict them. Use an open-world spot or a custom zone instead.

---

## FAQ

**Q: Can I make a battleground pop with only 1 player for testing?**
A: Not with a stock conf key — bracket minimums are fixed engine logic. Use **mod-instanced-battlegrounds**, the
GM debug queue, or simply test with two accounts. Never lower minimums on a live realm; it ruins real matches.

**Q: How do I give a player honor or arena points by hand?**
A: GM commands `.modify honor <amount>` and `.modify arenapoints <amount>` (command spelling varies by core), or
in Eluna `player:ModifyHonorPoints(n)` / `player:ModifyArenaPoints(n)` on builds that expose them. There is **no**
`Rate.ArenaPoints` — arena points are a weekly rating-based award.

**Q: My custom PvP gear has the wrong price / doesn't show a cost at all. Why?**
A: The price lives in `ItemExtendedCost.dbc`, which is **client-side**. If you only edited the server, the client
still has the old/empty row. Edit the DBC in WDBX Editor, pack it into your `patch-MOD.MPQ`
([Packaging](#18-packaging)), and **restart the client** — DBC cannot be `.reload`-ed.

**Q: Do both factions need to queue for a BG, or can one faction play alone?**
A: Retail 3.3.5 BGs are strictly Horde-vs-Alliance, so a one-faction realm can never pop one normally. Install
**mod-cfbg** (AzerothCore) to share queues and fill teams cross-faction. TrinityCore needs a community patch.

**Q: How do I award a PvP title like Gladiator or High Warlord?**
A: Titles are separate from honor — `player:SetKnownTitle(id)` in Eluna, or wire them to an achievement criterion
([Achievements, Titles & Factions](#23-achievements-titles-factions)). Honor rank titles can also come from the
old honor-rank system if your core implements it.

**Q: Can I run my scripted event arena inside a real arena map so it looks official?**
A: You *can* teleport players to map 559/572, but without the engine's BG/arena setup there are no starting gates,
no rated logic, and the map may kick them out. For a scripted event, an open-world spot (Gurubashi, map 0) or a
custom zone is far more reliable.

**Q: Is `Rate.Honor = 5` retroactive — does it boost honor players already earned?**
A: No. Rates only affect **new** gains after the restart. Already-banked honor is unchanged. The same is true of
`Rate.Reputation.Gain` for PvP factions.

> 💡 If a reload or spawn command "does nothing", confirm the SQL actually committed and watch the server console
> for the error — see [Debugging & Logs](#19-debugging) for reading core errors. Honor and arena points behave
> like the dedicated currencies covered in [Currencies](#29-currencies); the ExtendedCost token system overlaps
> with [Item Sets & Gems](#28-item-sets-gems) when your reward is a set piece.

---

## Tools worth having

| Tool | Use |
|---|---|
| **HeidiSQL / MySQL Workbench / Keira3** | edit `npc_vendor`, `battlemaster_entry`, `game_event` rows |
| **WDBX Editor** | add/edit `ItemExtendedCost.dbc`, `Holidays.dbc`, `HolidayNames.dbc` for custom costs & weekends |
| **Eluna** | scripted event arenas, custom BG scoring/buffs, hot-reloadable PvP rules |
| **mod-cfbg** (AzerothCore) | cross-faction battlegrounds on low-pop realms |
| **mod-instanced-battlegrounds / mod-1v1-arena** | instant-queue + extra arena brackets for testing & small realms |
| **mod-pvp-token** | drop a loot token on every honorable kill |
| **Noggit** | author a real custom BG map (deep end) |
| **WoWHead (WotLK)** | look up real PvP item ids, ExtendedCost gear, faction ids to reuse |
| **The build pipeline (`build.ps1`)** | bundle DBC edits into your `patch-MOD.MPQ` ([Packaging](#18-packaging)) |

---

## Things to try

- **An honor "starter set" vendor.** Sell the entry PvP set using a stock honor ExtendedCost id — no client
  patch needed; instant gear path for new 80s.
- **A rating-gated elite vendor.** Add `RequiredPersonalArenaRating = 1850` to a custom ExtendedCost so only
  high-rated players can buy the best gear.
- **First-blood bounty.** `RegisterPlayerEvent(6)` (kill player) inside a BG map: award the first killer of the
  match a small honor/gold bonus, announced server-wide.
- **A weekly BG weekend rotation.** Schedule four `game_event` rows (WSG / AB / AV / EotS) on alternating
  weekends ([Events & Triggers](#27-events-triggers)).
- **A 2v2 scripted "money match."** Extend the arena script: take an entry fee with `ModifyMoney(-cost)` from
  every joiner and pay the whole pot to the winner.
- **Kill-streak buffs.** Track kills per player in the arena script; at 3 kills `AddAura` a visible "rampage"
  buff (and a chat shout) for spectacle.
- **A spectator pad.** Add a third gossip option that teleports a player to an elevated, faction-35 vantage
  point overlooking the arena.
- **PvP titles by achievement.** Wire a "win 100 arena events" achievement criterion to grant a custom title
  ([Achievements & Titles](#23-achievements-titles-factions)).

---

## Your PvP checklist

- [ ] `worldserver.conf` PvP keys reviewed: premature timer, invitation type, `Rate.Honor`, arena season
- [ ] Arena season `InProgress = 1` if you want arena points to flow
- [ ] Cross-faction BG via **mod-cfbg** if your realm is low-pop (AzerothCore) — TC needs a patch
- [ ] Honor/arena vendor: `npcflag` includes **128**; `ExtendedCost` set; item **`BuyPrice = 0`**
- [ ] Custom ExtendedCost rows added in WDBX and **packed into the MPQ + client restarted**
- [ ] Battlemaster NPC flagged **1048576** and linked in `battlemaster_entry`
- [ ] BG weekend scheduled as a `game_event` (if wanted) — see lesson 27
- [ ] Scripted event arena: queue NPC spawned, `SetFaction` hostile on start, **faction reset on end**
- [ ] Scripted arena is **server-authoritative** — winner decided & prize granted server-side, logout handled
- [ ] PvP titles/ranks wired via achievements or `SetKnownTitle` (lesson 23)
- [ ] Verified: config after **restart**, vendor after `.reload npc_vendor`, arena after `.reload eluna`

---

## ✅ You learned

- The **three levels of PvP work** — tune, reward, script — and that a brand-new BG is the rare C++/map deep end.
- The **full `worldserver.conf` PvP/BG/arena reference**: match-start & flow, honor rates, arena season &
  MMR settings, and **cross-faction BGs** via mod-cfbg — each key with what it does and why.
- **Rewards** through the **ExtendedCost** system (honor/arena/token pricing), every `ItemExtendedCost.dbc`
  column including **`RequiredPersonalArenaRating`** gating, the **Battlemaster** queue NPC, and **BG-weekend
  holidays** via the game-event system.
- **Eluna BG/arena hooks** for custom scoring, buffs, and timers.
- The complete **scripted event arena** pattern — queue → teleport → hostile factions → score → reward → out —
  done **server-authoritatively**, with the [full downloadable script](files/26-pvp-arena-event.lua).
- A complete **worked example** — a fast-PvP weekend realm built end to end (conf → SQL → Lua → in-game test),
  with the [walkthrough SQL](files/26-pvp-walkthrough.sql).
- The exact **AzerothCore vs TrinityCore** differences (CFBG/pvp-token are AC modules; `bg_template` vs
  `bgTypeId`; `creature_template_model` vs `modelid1`; deserter toggle; both code BGs in C++).
- A full **troubleshooting table**, a **gotchas list**, and an **FAQ** for the traps people actually hit —
  plus how to **verify** and a complete checklist, alongside the
  [annotated conf](files/26-pvp-worldserver-conf.txt) and [reward SQL](files/26-pvp-rewards.sql).

Next: [Game Events & Area Triggers](#27-events-triggers) — schedule seasonal content (and those BG weekends) and make the world react to where players stand.
