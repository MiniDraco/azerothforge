<!-- pass2-complete -->
# Server Config & Rates

> **The one idea:** your realm's entire *personality* — how fast players level, what drops,
> who can do what, and how it performs under load — lives in two plain-text files
> (`worldserver.conf`, `authserver.conf`) and one database table (`realmlist`). Master those
> and you can reshape the whole server without writing a line of code.

![Data flow from the client's realmlist, through authserver.conf and the realmlist table, into worldserver.conf rates/rules/intervals and the three databases, with the copy-edit-reload-verify workflow at the bottom](assets/30-server-config.svg)

Building content (items, creatures, quests) is *what* players experience. **Config is the frame
around all of it** — the multiplier on every XP bar, the rule that lets Horde and Alliance group
up, the interval that decides whether a crash costs players 15 seconds or 15 minutes of progress.
This lesson is the *complete* operator's reference: every dial worth touching, what it does, an
example of why you'd touch it, the tools to do it with, and experiments to run. Read
[Engine Setup](#01-engine) first so you know where these files live, and pair this with
[Security](#33-security) and [Performance & Scaling](#34-performance) — they share the same files.

> 💡 **Naming caveat:** key names differ slightly between **AzerothCore (AC)** and **TrinityCore
> (TC)** and across versions. Every key is documented inline in the matching `*.conf.dist` file —
> the names below are the common 3.3.5a names; when in doubt, search your `.dist`.

---

## The two config files (and the golden rule)

| File | Lives where | Controls |
|---|---|---|
| `worldserver.conf` | core's `etc/` (or `configs/`) folder | rates, gameplay rules, intervals, anti-cheat backstops, GM presence, DB connections for world/characters, SOAP, network threads — **the big one** |
| `authserver.conf` | same folder | login handling, the login (auth) DB connection, the auth port, brute-force auto-ban, DB auto-updater |
| `*.conf.dist` | next to each | the **template** that ships with the core, fully commented |
| `modules/*.conf` | `etc/modules/` (AC) | per-module settings (anti-cheat, transmog, etc.) — same `Key = Value` format |

**The golden rule:** each file ships as `worldserver.conf.dist`. You **copy it to
`worldserver.conf`** and edit *the copy*. The `.dist` is overwritten on every core update; your
`.conf` is left alone. If you edit the `.dist` directly, your next `git pull` silently wipes your
settings. Same for `authserver.conf.dist`.

> 💡 **Diffing trick:** after a core update, `diff worldserver.conf.dist worldserver.conf` (or
> WinMerge on Windows) shows exactly which keys you've changed *and* surfaces brand-new keys the
> update added that you should review.

Format is dead simple — `Key = Value`, one per line, `#` for comments:

```ini
Rate.XP.Kill = 5            # everything is Key = Value
GM.Visible   = 0            # the .dist documents each key right above it
```

📸 *Screenshot slot: your `etc/` folder showing both `worldserver.conf` and the `.dist` side by side → save as assets/shots/30-server-config-1.png*

---

## Rates — the dials players feel

Rates are multipliers on the core's Blizzlike (×1) numbers. They define your **server identity**
more than anything else. Set them *before launch* — changing rates on existing players is the
fastest way to start a riot.

| Key | What it multiplies | Why / example |
|---|---|---|
| `Rate.XP.Kill` | XP from killing mobs | the headline dial. ×5 = a relaxed mid-rate leveling pace |
| `Rate.XP.Quest` | XP from quest turn-ins | keep it == `Kill` so questing stays the optimal path |
| `Rate.XP.Quest.DF` | XP from Dungeon Finder quests (AC) | match `Quest` or dungeons feel punishing |
| `Rate.XP.Explore` | discovery XP | ×5 rewards explorers on an exploration-themed realm |
| `Rate.XP.Pet` | hunter/warlock pet XP | match `Kill` so pets don't lag the player |
| `Rate.XP.BattlegroundKill` | XP from honorable kills | raise on a PvP-leveling realm |
| `Rate.Drop.Money` | gold from loot/trash | ×2 funds repairs/mounts without printing money |
| `Rate.Drop.Item.Poor`…`Legendary` | drop chance per quality | bump `Uncommon`/`Rare`; leave `Legendary` at 1 to protect rarity |
| `Rate.Drop.Item.Referenced` | reference-loot tables (most boss loot) | the *real* boss-loot dial — many epics route through here |
| `Rate.Honor` | PvP honor gain | ×2 shortens the honor-gear grind |
| `Rate.ArenaPoints` | weekly arena points | raise for a quick-gear arena realm |
| `Rate.Reputation.Gain` | faction reputation | ×3 makes rep-locked recipes/mounts attainable |
| `Rate.Reputation.LowLevel.Kill` / `.Quest` | low-level rep | scale with `Reputation.Gain` |
| `Rate.Rest.InGame` | rested-XP accrual while offline | ×2 helps players who can't no-life |
| `Rate.Talent` | talent points per level | leave at 1 unless you want a power-fantasy realm |
| `Rate.Health` / `Rate.Mana` | mob HP/mana | >1 makes the *world harder* — pair with higher drops |
| `Rate.Creature.Aggro` | aggro radius | <1 = stealthier travel; >1 = a more dangerous world |
| `Rate.Corpse.Decay.Looted` | how fast looted corpses vanish | lower to declutter busy zones |
| `SkillChance.Orange/Yellow/Green/Grey` | profession skill-up odds | set Orange=100 for painless crafting |
| `Rate.Skill.Discovery` | recipe-discovery chance | ×2 speeds up discovery professions |
| `Rate.Mining.Amount` / `Rate.Mining.Next` | ore yielded per node / nodes per vein | ×2 eases gathering professions ([Professions](#24-professions)) |
| `Rate.RepairCost` | gold cost to repair gear | ×0.5 softens death penalty; ×0 = free repairs on a fun realm |
| `Rate.Auction.Time` / `Rate.Auction.Deposit` / `Rate.Auction.Cut` | listing duration / deposit / AH cut | longer time + lower cut on a small-pop economy |
| `Rate.MoveSpeed` | base movement speed multiplier | leave at 1 — raising it desyncs the speed-hack backstop (`MaxOverspeedPings`) |
| `Rate.Drop.Item.GroupAmount` | bonus drop chance per extra group member | leave default; raising over-rewards big groups |
| `Rate.InstanceResetTime` | how fast saved instances reset | lower for faster raid re-clears on a high-rate realm |
| `Rate.Quest.Money.Reward` / `Rate.Quest.Money.Max.Level.Reward` | gold from quest rewards | scale with `Rate.Drop.Money` to keep the economy coherent |

**Pick one identity:** **Blizzlike** (×1, purists), **mid-rate** (×3–5, the sweet spot for most
private realms), or **fun/instant** (×10+ or instant-80 PvP). A ready-made ×5 mid-rate block is in
**[files/30-server-config-rates.conf](files/30-server-config-rates.conf)**, and a script that
swaps between all three presets in place is in
**[files/30-server-config-presets.sh](files/30-server-config-presets.sh)**.

> ⚠️ Raising `Rate.Drop.Item.Epic` / `Legendary` is the classic rookie mistake: it floods the
> economy and trivializes content within a week. Tune `Money`, `XP`, and `Reputation` freely; treat
> high-quality item drops as load-bearing and nudge them gently.

---

## Gameplay rules — reshape how the world works

These don't multiply numbers; they change *behavior*. The full annotated block is in
**[files/30-server-config-rules.conf](files/30-server-config-rules.conf)**.

| Key | Does | Why / example |
|---|---|---|
| `StartPlayerLevel` | level new characters begin at | set `55` for a DK-only realm, `80` for an instant-max PvP realm |
| `StartDeathKnightPlayerLevel` | DK starting level | keep ≥ 55 |
| `MaxPlayerLevel` | level cap | `80` is WotLK; raising it needs level-data/DBC work ([Classes & Talents](#22-classes-talents)) |
| `StartPlayerMoney` | copper given at creation | seed `100g` so new players can train without grinding |
| `MinDualSpecLevel` | when dual-spec unlocks | lower to `10` for an alt-friendly realm |
| `GameType` | realm ruleset (0 Normal, 1 PvP, 4 RP, 6 RP-PvP, 8 FFA) | set `1` for world-PvP flagging everywhere |
| `RealmZone` / `RealmZone` name filter | enables/relaxes name filtering | `1` (Development) disables the name filter on a test realm |
| `DBC.EnforceItemAttributes` | reject impossible item data | keep `1` — anti-dupe ([Security](#33-security)) |
| `Death.SicknessLevel` | level res-sickness kicks in | leave at 11 unless hardcore |
| `AllowTwoSide.Accounts` | both factions on one account | `1` is near-universal on private realms |
| `AllowTwoSide.Interaction.Group` | cross-faction grouping | `1` on a small-pop realm so everyone can play together |
| `AllowTwoSide.Interaction.Auction` | shared auction house | `1` unifies a thin economy |
| `AllowTwoSide.Interaction.Chat`/`Channel`/`Guild`/`Mail`/`Trade`/`Calendar` | per-channel cross-faction | mix and match the social experience you want |
| `AllowTwoSide.WhoList` / `AddFriend` | cross-faction `/who` & friends | community-building on small realms |
| `PlayerStart.AllSpells` | new chars know every class spell | `1` for instant-max PvP so no one trains |
| `PlayerStart.AllReputations` | start exalted with everyone | `1` skips rep grinds on a fun realm |
| `PlayerStart.MapsExplored` | full-map reveal at creation | `1` removes the fog-of-war chore |
| `Quests.EnableQuestTracker` | logs invalid quest data | `1` while building custom [quests](#06-story) |
| `ChatFakeMessagePreventing` | blocks forged system messages | keep `1` |
| `Instance.GMSummonPlayer` | GMs can summon into instances | `1` for event staff |

> 💡 **Instant-80 PvP realm recipe:** `StartPlayerLevel = 80`, `PlayerStart.AllSpells = 1`,
> `PlayerStart.AllReputations = 1`, `StartPlayerMoney = 10000000`, plus a starter-gear vendor
> ([Vendors & Loot](#07-vendors-loot)). Players log in geared and fighting in minutes.

---

## Intervals & timers — the safety and smoothness dials

These rarely get touched and are the most underrated. They decide how much progress a crash costs
and how smooth the world feels. (Also covered from the perf angle in [Performance](#34-performance).)

| Key | Does | Why / example |
|---|---|---|
| `PlayerSaveInterval` | ms between character auto-saves (default 900000 = 15 min) | drop to `300000` (5 min) so a crash costs less progress — at a small disk/CPU cost |
| `MapUpdateInterval` | ms per world tick (default 100) | the core "heartbeat"; lower = smoother but more CPU. Watch with `.server info` |
| `ChangeWeatherInterval` | ms between weather rolls | cosmetic; raise to reduce churn |
| `SocketTimeOutTime` | ms before an idle socket is dropped | lower to free slots on a busy realm |
| `Session.Timeout` | ms before a stalled session is cut | backstops dead clients |
| `MaxCoreStuckTime` | auto-abort if a tick hangs this long (0 = off) | set on production to self-heal a deadlock |
| `BanExpiryCheckInterval` (auth) | seconds between clearing expired bans | default fine |
| `MaxPingTime` (auth) | minutes between DB keep-alive pings | raise if your DB connection drops idle |
| `CleanCharacterDB` | purge stale rows on startup | leave `0`; it slows boot |
| `AddonChannel` | allow addon hidden-channel traffic | keep `1` for addons ([UI & Addons](#17-ui-addons)) |

> ⚠️ `MapUpdateInterval` is a sharp knife. Going much below 100 burns CPU for invisible gains;
> going much above it makes combat feel laggy. Change it 10–20 at a time and measure.

---

## Anti-cheat & GM toggles that live in `worldserver.conf`

The deep anti-cheat module lives in [Security](#33-security); a few **backstops and GM presence**
controls live right in `worldserver.conf` and belong here:

| Key | Does | Why / example |
|---|---|---|
| `MaxOverspeedPings` | speed-ping tolerance before kick | the built-in speed-hack backstop; default catches obvious cheats |
| `DisableWaterBreath` | force breath rules | gameplay-integrity edge case |
| `CloseIdleConnections` | drop idle sockets | frees resources, blunts socket exhaustion |
| `StrictPlayerNames` / `StrictCharterNames` / `StrictPetNames` | `0`–`3` name filtering | `2`+ blocks impersonation and slurs at creation |
| `GM.LoginState` | GM mode on login (0/1/2=remember) | `2` is convenient for staff |
| `GM.Visible` | GMs visible on login | **`0`** — staff should be invisible by default |
| `GM.Chat` / `GM.WhisperingTo` | GM chat-tag behavior | controls the green `<GM>` tag |
| `GM.InGMList.Level` / `GM.InWhoList.Level` | min level to appear in lists | hide low GMs from `/who` |
| `GM.AllowInvite` / `GM.LowerSecurity` | invite & cross-security rules | keep tight |
| `GM.TicketSystem.ChanceOfGMSurvey` | post-ticket survey odds | community feedback knob |

---

## Realm identity — `authserver.conf` + the `realmlist` table

This is the part people get stuck on: "the server runs but no one can connect." Connection is a
**three-link chain** — get all three right and players are in.

**Link 1 — the client** (`realmlist.wtf` in the player's WoW folder, *not* on your server):
```
set realmlist "your.public.ip.or.domain"
```
This points the client's *login* at your **authserver** (port 3724 assumed).

**Link 2 — `authserver.conf`** tells the auth server which DB to read and what port to listen on.
Full annotated file: **[files/30-server-config-authserver.conf](files/30-server-config-authserver.conf)**.

| Key | Does | Why / example |
|---|---|---|
| `LoginDatabaseInfo` | `host;port;user;pass;db` for the auth DB | point at `acore_auth` (AC) or `auth` (TC) |
| `BindIP` | which NIC the auth listens on | `0.0.0.0` so remote players can reach it |
| `RealmServerPort` | the auth port (default 3724) | must be open in your firewall |
| `WrongPass.MaxCount` | failed logins before action | `5` — anti brute-force |
| `WrongPass.BanTime` | ban length in seconds (0 = perma) | `600` (10 min) |
| `WrongPass.BanType` | `0` = ban IP, `1` = ban account | `0` for brute-force |
| `WrongPass.Logging` | log wrong-password attempts | `1` to spot attack patterns |
| `Updates.EnableDatabases` | bitmask: which DBs the auto-updater touches (AC: 1=auth, 2=char, 4=world; 7=all) | `7` so all three schemas stay current on boot |
| `Updates.AutoSetup` | create+populate empty DBs automatically (AC) | `1` on first install; safe to leave `1` |
| `EnableTCPNoDelay` | disable Nagle on auth sockets | `1` — snappier login handshakes |
| `LogsDir` | where auth logs are written | set an absolute path so logs land somewhere you watch |

**Link 3 — the `realmlist` *table*** in the auth DB. **This is the part most people miss.** After
login, the auth server reads this table and tells the client *where the world server is*. The
`address` column must be your **public IP/domain**, and `port` is the **world** port (8085), not the
auth port. Full script: **[files/30-server-config-realmlist.sql](files/30-server-config-realmlist.sql)**.

| Column | Does | Why / example |
|---|---|---|
| `id` | realm number | `1` for your first realm; clients & accounts reference it |
| `name` | name shown in the realm-select screen | `'Cheeky Bugger'` |
| `address` | host EXTERNAL players connect to for the world server | **your public IP/domain** — *not* 127.0.0.1 |
| `localAddress` | host LAN/same-box players use | `127.0.0.1` |
| `localSubnetMask` | mask defining which clients count as "local" and get `localAddress` | `255.255.255.0` — LAN clients use the local addr, internet clients use `address`. Leave default unless your LAN is unusual |
| `port` | the WORLD server port | `8085` (not 3724!) |
| `icon` | realm type icon (0 Normal, 1 PvP, 4 RP, 6 RP-PvP) | matches your `GameType` |
| `flag` | realm flags (0 none, 1 invalid/locked, 2 offline, 4 new-player, 32 recommended) | `2` to show a realm as offline during maintenance; bitmask — combine values |
| `timezone` | grouping/region (1 Dev, 2 US, 3 Oceanic, 8 EU) | cosmetic grouping |
| `allowedSecurityLevel` | min account level to enter | `1` = GMs only — lock a staging realm |
| `population` | float shown as Low/Medium/High on realm select | `0` = auto/Low; cosmetic, the core can update it live |
| `gamebuild` | client build the realm accepts | `12340` (the 3.3.5a build); a mismatched client is rejected at realm select |

> ⚠️ **The #1 connection bug:** `address` set to `127.0.0.1`. That lets *only the host box* connect;
> everyone else hangs on "Connecting…". Use the public IP/domain for `address`, keep `127.0.0.1`
> for `localAddress`. To diagnose, run the queries in
> **[files/30-server-config-options-query.sql](files/30-server-config-options-query.sql)**.

📸 *Screenshot slot: HeidiSQL showing the `realmlist` row with a real public address → save as assets/shots/30-server-config-2.png*

---

## Applying changes: `.reload config` vs restart

Not every change needs a restart — knowing which is which saves your players downtime. The full
command cheat-sheet is **[files/30-server-config-reload-commands.txt](files/30-server-config-reload-commands.txt)**.

| You changed | How to apply | Notes |
|---|---|---|
| A *reloadable* `worldserver.conf` key (many rates, logs, announcements) | `.reload config` (console or in-game GM) | re-reads the file; applies the subset the core marks hot-reloadable |
| A DB connection, port, thread count, or `StartPlayerLevel` conf key | **restart worldserver** | structural keys are read only at boot |
| A *world-DB table* via SQL (creatures, items, loot, vendors, SmartAI…) | `.reload <table>` (e.g. `.reload creature_template`) | no restart needed for most tables |
| The `realmlist` table (auth DB) | restart **authserver** to be safe | applies on next login regardless |
| Account GM level | `.account set gmlevel` or restart | takes effect on that account's next login |

> 💡 `.reload config` is your friend during tuning sessions: tweak announce text or a reloadable
> rate, fire `.reload config`, and see it live without dropping a single player. Always confirm a
> key is actually reloadable (test on a private realm) before relying on it for a live change.

---

## AzerothCore vs TrinityCore — where the configs differ

| Topic | AzerothCore | TrinityCore |
|---|---|---|
| Default DB names | `acore_auth` / `acore_world` / `acore_characters` | `auth` / `world` / `characters` |
| DB auto-updater | built in (`Updates.EnableDatabases = 1`) applies SQL on boot | manual (`TDB` import) or `Updates` block depending on build |
| Modules & their config | first-class: `modules/*.conf`, anti-cheat/transmog/etc. as drop-ins | features compiled in; fewer drop-in `.conf` modules |
| Permissions | **RBAC** tables + `.rbac` commands for granular command access | RBAC also present; defaults differ |
| Realm registration | purely the `realmlist` table | `realmlist` table; **also requires `RealmID` in `worldserver.conf`** matching the row's `id` |
| Config key spelling | AC-style names (used above) | mostly identical, occasional renames — check the `.dist` |
| Auto-updater key | `Updates.EnableDatabases` is a **bitmask** (7 = all) | `Updates.EnableDatabases = 1` is a simple on/off in most TC builds |
| World port key | `WorldServerPort` | `WorldServerPort` (same), but the realm `id` ↔ `RealmID` link matters more on TC |
| Dungeon Finder XP | `Rate.XP.Quest.DF` exists | no separate `.DF` key on stock TC — DF quests use `Rate.XP.Quest` |
| Modules' configs | `etc/modules/*.conf` auto-loaded | no module folder; the equivalent settings are compiled-in toggles in `worldserver.conf` |
| `realmlist` table location | in `acore_auth` | in `auth` |

> ⚠️ **TrinityCore-only trap:** if you add a realm to the `realmlist` table but leave `RealmID` in
> `worldserver.conf` at its default (usually `1`) pointing at a *different* row, the world server
> registers itself against the wrong realm and players see "World server is down." On TC, the
> `realmlist.id` and `worldserver.conf`'s `RealmID` **must match**. AzerothCore derives this purely
> from the table, so there's nothing to keep in sync.

> 💡 If a key from this lesson isn't in your `.dist`, you're probably on the other core or a
> different version. Search the `.dist` for the nearest match rather than adding the key blind.

---

## Ready-made config recipes

Most realms are one of a handful of archetypes. Here's the *minimum* set of keys to flip for each —
think of them as starting points to copy, then season to taste.

| Realm archetype | Key settings to flip | Why it works |
|---|---|---|
| **Blizzlike purist** | all `Rate.*` = 1, `StartPlayerLevel = 1`, `AllowTwoSide.* = 0`, strict names `2` | recreates retail WotLK pacing for nostalgia players |
| **Friendly mid-rate** | XP/Drop ×5, money ×2, rep ×3, `MinDualSpecLevel = 10`, `StartPlayerMoney` ~100g | the broad-appeal sweet spot; respects players' time without trivializing |
| **Instant-80 PvP** | `StartPlayerLevel = 80`, `PlayerStart.AllSpells/AllReputations = 1`, big `StartPlayerMoney`, `GameType = 1` | players log in geared and fighting in minutes; pair with a gear vendor |
| **Small-pop social** | `AllowTwoSide.Interaction.Group/Chat/Auction/Guild = 1`, `AllowTwoSide.WhoList = 1` | merges a thin player base into one living community |
| **Hardcore/challenge** | `Rate.Health`/`Rate.Mana` >1, `Rate.Creature.Aggro` >1, `Death.SicknessLevel` low, drops ×1 | a more dangerous world for players who want teeth |
| **Profession/economy** | `SkillChance.Orange = 100`, `Rate.Skill.Discovery ×2`, `Rate.Drop.Money` modest | rewards crafters without breaking the gold economy |
| **Locked staging realm** | second `realmlist` row, `allowedSecurityLevel = 1`, `flag = 2` | GM-only test bed; invisible to players, safe to break |

> 💡 None of these are all-or-nothing. The power of config is that you can take the mid-rate base
> and bolt on one cross-faction toggle, or one profession tweak — mix archetypes until the realm
> feels like *yours*.

---

## Complete worked example: a public mid-rate realm, start to finish

Let's build one real realm — **"Cheeky Bugger," a friendly ×5 mid-rate AzerothCore realm reachable
from the internet** — touching every link in the chain, in order, with the exact result you should
see. Public IP in this example is `203.0.113.10`; substitute your own. The whole thing is scripted
in **[files/30-server-config-walkthrough.sh](files/30-server-config-walkthrough.sh)** so you can read
it as a checklist.

**1. Copy the templates (golden rule).** In your core's `etc/`:
```bash
cp -n worldserver.conf.dist worldserver.conf
cp -n authserver.conf.dist  authserver.conf
```
*Result:* two editable `.conf` files that won't be clobbered by the next `git pull`.

**2. Set the mid-rate identity** in `worldserver.conf`:
```ini
Rate.XP.Kill        = 5
Rate.XP.Quest       = 5
Rate.XP.Quest.DF    = 5
Rate.XP.Explore     = 5
Rate.XP.Pet         = 5
Rate.Drop.Money     = 2
Rate.Reputation.Gain = 3
StartPlayerMoney    = 1000000     # 100 gold, in copper
MinDualSpecLevel    = 10
PlayerSaveInterval  = 300000      # 5-minute crash window
GM.Visible          = 0
AllowTwoSide.Accounts = 1
```

**3. Wire the DB connections and bind addresses.** In `worldserver.conf`:
```ini
WorldDatabaseInfo     = "127.0.0.1;3306;acore;acore;acore_world"
CharacterDatabaseInfo = "127.0.0.1;3306;acore;acore;acore_characters"
LoginDatabaseInfo     = "127.0.0.1;3306;acore;acore;acore_auth"
WorldServerPort       = 8085
```
In `authserver.conf`:
```ini
LoginDatabaseInfo = "127.0.0.1;3306;acore;acore;acore_auth"
BindIP            = "0.0.0.0"     # listen on every NIC, not just localhost
RealmServerPort   = 3724
WrongPass.MaxCount = 5
WrongPass.BanTime  = 600
```
*Why `BindIP = 0.0.0.0`:* the default `127.0.0.1` makes the **auth** server reachable only from the
host box — the mirror image of the realmlist `address` trap, one link earlier in the chain.

**4. Register the realm in the auth DB** (the step everyone forgets):
```sql
INSERT INTO realmlist
  (id, name, address, localAddress, localSubnetMask, port, icon, flag, timezone, allowedSecurityLevel, gamebuild)
VALUES
  (1, 'Cheeky Bugger', '203.0.113.10', '127.0.0.1', '255.255.255.0', 8085, 0, 0, 1, 0, 12340)
ON DUPLICATE KEY UPDATE
  address='203.0.113.10', port=8085, flag=0;
```
*Result:* after login the auth server hands the client `203.0.113.10:8085` — the **world** port,
**public** address.

**5. Open the firewall** for both ports:
```bash
sudo ufw allow 3724/tcp   # auth
sudo ufw allow 8085/tcp   # world
```

**6. Start the servers and create your account** in the worldserver console:
```text
account create cheeky hunter2
account set gmlevel cheeky 3 -1     # full GM on all realms
account set addon   cheeky 2        # unlock WotLK (else you're stuck at vanilla)
```

**7. Point the client.** On the *player's* machine, edit `WoW/Data/enUS/realmlist.wtf`:
```text
set realmlist "203.0.113.10"
```

**Expected in-game result:** launch the 3.3.5a client → log in as `cheeky / hunter2` → **"Cheeky
Bugger"** appears on the realm-select screen → enter world → kill a level-1 boar and watch it award
**~5× the Blizzlike XP**, your bags already hold **100g**, and dual spec is available at level 10. A
friend on a *different* internet connection, pointing their `realmlist.wtf` at `203.0.113.10`, sees
and joins the exact same realm. That end-to-end success is the whole lesson in one run.

> 💡 Before you invite real players, lock down the brute-force and GM settings in [Security &
> Anti-Cheat](#33-security), schedule the DB dumps from [Backups](#32-backups), and if you're moving
> off your home connection, see [Hosting](#39-hosting) for port-forwarding vs. a VPS.

> 💡 **One-knob live tweak afterward:** decide ×5 leveling is too slow at the cap-grind, bump
> `Rate.Reputation.Gain` to `4`, run `.reload config`, and rep starts flowing faster with **zero
> downtime** — no one gets disconnected. Contrast with changing `WorldServerPort`, which needs a
> full restart.

---

## Troubleshooting — if it didn't work

| Symptom | Likely cause | Fix |
|---|---|---|
| Client hangs on **"Connecting…"** at the login screen | `realmlist.wtf` points at the wrong host, or auth port 3724 blocked/closed, or `BindIP = 127.0.0.1` in `authserver.conf` | Verify `set realmlist "<your public addr>"`, open 3724 in the firewall, set `BindIP = "0.0.0.0"` and restart authserver |
| Login succeeds but **realm list is empty** | no row in `realmlist`, or `allowedSecurityLevel` higher than your account, or `flag = 2` (offline) | Insert/fix the `realmlist` row; set `allowedSecurityLevel = 0`; set `flag = 0`; restart authserver |
| Realm shows but **"World server is down"** when entering | worldserver not running, world port 8085 blocked, or (TC) `RealmID` ≠ `realmlist.id` | Start worldserver, open 8085, on TC make `RealmID` match the row's `id` |
| Realm picks **only the host box** can enter; remote players hang after realm select | `realmlist.address = 127.0.0.1` | Set `address` to your **public IP/domain**, keep `localAddress = 127.0.0.1`, restart authserver |
| Edited a rate but **nothing changed in game** | edited `worldserver.conf.dist` instead of `.conf`, or the key isn't hot-reloadable and you only did `.reload config` | Edit the `.conf` copy; for structural keys **restart** the worldserver, not `.reload config` |
| **"Wrong client version"** / kicked at realm select | `gamebuild` mismatch or client isn't 3.3.5a (build 12340) | Set `realmlist.gamebuild = 12340` and use a genuine 3.3.5a client |
| Worldserver **fails to boot** with a DB connection error | wrong host/port/user/pass/db in `*DatabaseInfo`, MySQL not running, or DBs not imported | Fix the `;`-delimited connection string, start MySQL, run the DB importer; on AC set `Updates.EnableDatabases = 7` |
| New characters **stuck at vanilla races/level cap 60** | account `addon` flag not set | `account set addon <name> 2` for WotLK (1 = TBC, 0 = vanilla) |
| Changed `realmlist` but players still see the **old name/address** | auth server cached the old row | Restart authserver (or wait for its realm-refresh tick); the change applies on next login |
| `.reload config` says **"unknown command"** or does nothing | typo, or you're at the OS shell not the worldserver console | Run it *inside* the running worldserver console (or in-game as a GM); it's `.reload config`, dot included |

The diagnostic queries in
**[files/30-server-config-options-query.sql](files/30-server-config-options-query.sql)** check the
realmlist row, bans, and pending DB updates in one shot — run them first when connection breaks.

---

## Common mistakes & gotchas

- **Editing the `.dist`, not the `.conf`.** The single most common one. Your settings vanish on the
  next core update. Always edit `worldserver.conf` / `authserver.conf`, never the `.dist`.
- **`address = 127.0.0.1` in `realmlist`.** Lets only the host machine connect; everyone else hangs
  after realm select. Public address goes in `address`, `127.0.0.1` in `localAddress`.
- **Confusing the two ports.** `3724` is the **auth** port (in `authserver.conf` + firewall); `8085`
  is the **world** port (in `realmlist.port` + `WorldServerPort` + firewall). Putting 3724 in the
  realmlist row is a classic.
- **`.reload config` for a structural key.** Ports, DB connections, thread counts, `StartPlayerLevel`
  are read **only at boot**. `.reload config` silently ignores them — you think it worked, it didn't.
  When unsure, restart.
- **Treating `flag` and `icon` as plain numbers.** `flag` is a **bitmask** (offline, locked,
  new-player, recommended combine by addition); `icon` is a single value matching `GameType`.
- **`Updates.EnableDatabases = 1` on AzerothCore expecting "all DBs."** On AC it's a **bitmask**:
  `1` = auth only. Use `7` for all three. (On TC it really is just on/off.)
- **Forgetting `account set addon … 2`.** Without it, accounts are capped at vanilla content — DKs
  won't create, level cap feels wrong, TBC/WotLK zones misbehave.
- **Cranking `Rate.MoveSpeed`.** It desyncs with `MaxOverspeedPings` and gets legitimate players
  kicked for "speed-hacking." Leave it at 1; use mounts/items for speed instead.
- **Raising epic/legendary drop rates "just a little."** It compounds across thousands of kills and
  wrecks the economy within a week. Tune money/XP/rep freely; treat high-quality drops as load-bearing.
- **(TrinityCore) `RealmID` left at default.** If `worldserver.conf`'s `RealmID` doesn't match the
  `realmlist.id` you created, the world registers against the wrong realm → "World server is down."
- **Changing rates *after* launch.** Existing players measure their progress against the old curve;
  retroactive rate changes feel like a nerf or a freebie and start drama. Lock rates **before** day one.

---

## FAQ

**Q: Do I need to restart the whole server every time I change a config value?**
No. Hot-reloadable keys (many rates, announcements, log levels) apply with `.reload config` and zero
downtime. Structural keys (ports, DB connections, thread counts, `StartPlayerLevel`, `RealmID`) are
read only at boot and need a restart. World-DB *table* edits use `.reload <table>`, not config. The
cheat-sheet in **[files/30-server-config-reload-commands.txt](files/30-server-config-reload-commands.txt)**
lists which is which.

**Q: I changed `Rate.XP.Kill` to 5 but my existing level-40 character didn't get re-leveled.**
Correct — rates are multipliers applied **going forward**, not retroactively. XP you already earned
stays. New kills/quests from now on award 5×. This is exactly why you should pick rates before
launch: there's no clean way to "rebalance" characters who leveled under the old numbers.

**Q: What's the difference between `address` and `localAddress` in the realmlist table?**
`address` is what **internet** players connect to (your public IP/domain). `localAddress` is what
clients **on the same LAN/box** use (`127.0.0.1`). The `localSubnetMask` decides which clients count
as local. If you only play on the same machine you can set both to `127.0.0.1`, but the moment a
remote friend joins, `address` must be public.

**Q: Where do I actually change the XP rate — a config file or the database?**
Config. `Rate.*` keys live in `worldserver.conf`. The database holds *content* (creatures, items,
loot, quests); config holds the *multipliers and rules* applied on top. The only "rate" that touches
the DB is per-creature overrides, which is a different mechanism.

**Q: My friend can't connect but I can. What's the one thing to check first?**
The `realmlist.address` column. If it's `127.0.0.1`, only your machine works and your friend hangs
after realm select. Set it to your public IP/domain (and confirm ports 3724 + 8085 are open in the
firewall and forwarded if you're behind a router). See the **Troubleshooting** table above.

**Q: AzerothCore vs TrinityCore — will the same config work on both?**
Mostly. The rate/rule **key names** are nearly identical, but the **DB names** differ (`acore_auth`
vs `auth`), AC's `Updates.EnableDatabases` is a bitmask, AC uses `etc/modules/*.conf` while TC
compiles features in, and **TC additionally needs `RealmID` in `worldserver.conf` to match the
realmlist row** — AC derives that from the table alone. When a key is missing, search your `.dist`.

**Q: How do I take the realm offline for maintenance without deleting it?**
Set the realmlist row's `flag = 2` (offline) — players see it greyed out and can't enter, but the
row and all accounts stay intact. Restart authserver (or wait for its refresh tick). Set `flag = 0`
to bring it back. For a GM-only window instead, set `allowedSecurityLevel = 1`.

---

## Tools

| Tool | What it does | Where to get it |
|---|---|---|
| Text editor (VS Code, Notepad++, nano) | edit `.conf` files with syntax highlighting | free downloads |
| HeidiSQL / MySQL Workbench / DBeaver | edit the `realmlist` table & run the sanity queries | heidisql.com / mysql.com / dbeaver.io |
| WinMerge / `diff` | compare `.conf` vs `.conf.dist` after an update | winmerge.org / built-in on Linux |
| AzerothCore config wiki | every `worldserver.conf` key documented | azerothcore.org/wiki/server-config |
| The `*.conf.dist` files | the authoritative, version-matched key reference | ships with your core |
| `.reload` / `.server` GM commands | apply config & DB changes live | built into the worldserver console |
| `30-server-config-presets.sh` | swap rate identities in place with a backup | [files/30-server-config-presets.sh](files/30-server-config-presets.sh) |
| `30-server-config-walkthrough.sh` | the full start-to-finish mid-rate realm recipe, scripted | [files/30-server-config-walkthrough.sh](files/30-server-config-walkthrough.sh) |
| `acore-db-import` / launcher scripts | re-import DB after schema/realmlist edits | your core's `apps/` or your launcher |

---

## Things to try

- **Run the full worked example end to end.** Follow the seven steps above (or
  `30-server-config-walkthrough.sh`) to stand up "Cheeky Bugger," then connect from a *second*
  machine to prove the public-address chain works — the single best way to internalize all three links.
- **Stand up a private staging realm.** Add a second `realmlist` row with
  `allowedSecurityLevel = 1` (GMs only) on world port 8086, run a second worldserver against
  separate world/char DBs, and test config changes there before touching live. The realmlist SQL
  already includes this row.
- **Build the three identities and feel the difference.** Run
  `./30-server-config-presets.sh blizzlike … then midrate … then fun`, level a fresh character to
  10 under each, and notice how the *pacing* alone changes the game's character.
- **Cut crash cost in half.** Drop `PlayerSaveInterval` from 900000 to 300000, `.reload config` if
  reloadable (else restart), then `.server info` to confirm the realm is healthy — players now lose
  at most 5 minutes on a crash.
- **Make a cross-faction social realm.** Flip the `AllowTwoSide.Interaction.*` group, chat, and
  auction keys to `1` and watch a thin-population realm suddenly feel alive.
- **Hot-tune a rate live.** With a test character logged in, change an announce string or a
  reloadable rate, run `.reload config`, and verify it took effect without a restart.
- **Diagnose a fake connection failure.** Set `address = 127.0.0.1`, try to connect from another
  machine (it'll hang), then fix it to the public IP — the fastest way to internalize the
  three-link chain.
- **Pre-launch sweep.** Save the queries in `30-server-config-options-query.sql` as a tab and run
  them before every launch: realmlist correct? bans sane? DB updates applied?

---

## Your config checklist
- [ ] `worldserver.conf` and `authserver.conf` copied from their `.dist` files; you edit the copies
- [ ] One **rate identity** chosen (Blizzlike / mid / fun) and committed *before* launch
- [ ] Item-quality drops tuned gently; XP/money/rep tuned to taste
- [ ] Gameplay rules set: start level, faction interaction, name filtering, DBC enforcement on
- [ ] `PlayerSaveInterval` set to an acceptable crash-cost window
- [ ] GM presence hidden by default (`GM.Visible = 0`); anti-cheat backstops on
- [ ] `WrongPass.*` brute-force auto-ban configured in `authserver.conf`
- [ ] `LoginDatabaseInfo` points at the right auth DB (acore_auth / auth)
- [ ] `realmlist.address` = **public IP/domain**, `port` = **8085 (world)**, `localAddress` = 127.0.0.1
- [ ] Firewall opens **3724** (auth) and **8085** (world); client `realmlist.wtf` points at you
- [ ] You know which changes need only `.reload config` vs a full restart
- [ ] A private staging realm exists for testing config changes safely

---

## ✅ You learned
- The **two config files + golden rule** (copy the `.dist`, edit the copy) and the `Key = Value`
  format.
- The full **rate dials** and how they define your server's identity, plus gentle-tuning rules.
- **Gameplay rule** toggles (start level, cross-faction, name filtering) and the underrated
  **interval/timer** dials for crash safety and smoothness.
- The **anti-cheat backstops and GM-presence** keys that live in `worldserver.conf`.
- The **three-link connection chain** — client `realmlist.wtf` → `authserver.conf` → the
  `realmlist` table — and the public-vs-local address trap.
- **`.reload config` vs restart**, and the **AzerothCore vs TrinityCore** config differences.
- The **tools**, hands-on **experiments**, and a full pre-launch checklist.

Next: [Account & Website Integration](#31-website) — give players a place to register and your
realm a face.
