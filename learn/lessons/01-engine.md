<!-- pass2-complete -->
# Engine Setup — Your Own Dev Server

> **The one idea:** every piece of custom content you ever make lands in exactly one of four
> places — the **world database**, the server's **DBC folder**, the **lua_scripts** folder, or the
> **client's MPQ** — and the whole job of this lesson is to stand up a server you control and burn
> that deploy map into your memory so nothing you build ever lands in the wrong spot.

![3.3.5a server architecture and the client-to-server deploy map: client reads realmlist, authserver checks login against the auth DB and hands back a realm, worldserver runs the game against the characters and world DBs, and build output fans out to server data/dbc, the world DB, lua_scripts, and the client MPQ](assets/01-engine.svg)

This is the foundation lesson. Before you reskin a single texture ([Textures](#02-texture)), make a custom
item ([Items](#03-item)), or script an NPC ([Eluna Scripting](#05-lua)), you need a **3.3.5a server you
own and can break freely.** A local dev realm is your sandbox: spawn, test, `.reload`, wipe, repeat — none
of it touches a live realm or other players. Get this right once and every later lesson is just "edit a
file, deploy it to the place this lesson taught you, type a `.reload` command."

We build on **AzerothCore** (the cleanest, best-documented modern 3.3.5 core). **TrinityCore** is called
out everywhere it differs — the modding workflow is ~95% identical, and most SQL/Lua in this course runs on
both with tiny tweaks.

> 💡 **Why a separate dev server at all?** Editing content on a live realm means every typo is visible to
> players, every bad SQL row can crash the world, and you can't freely restart. A local server costs you
> nothing, runs offline, and lets you test the *exact* deploy you'll later push live.

---

## The mental model: four moving parts

A 3.3.5a server is not one program. It is **two server processes talking to three databases**, plus a
**client** that connects over the network. Internalize this and everything else clicks.

| Part | What it is | Talks to | You touch it for |
|---|---|---|---|
| **authserver** | tiny login process, port **3724** | the **auth** DB only | account creation, realmlist, bans |
| **worldserver** | the actual game (combat, AI, loot, GM commands), port **8085** | **characters** + **world** DBs, reads DBC/maps | basically everything you mod |
| **MySQL** | the three databases | both processes | all your content lives here as SQL rows |
| **client** (`Wow.exe`) | the player's PC; reads `realmlist.wtf` then connects | authserver, then worldserver | models, textures, client-side DBC (MPQ) |

> 💡 The split matters: **the client is never trusted.** It only *renders* — the worldserver decides combat,
> loot, and rules. That single fact drives both modding (server-side logic) and [Security](#33-security)
> (never let the client claim a reward).

---

## Pick your route to a running server

There are three ways to get a 3.3.5a core running. Pick by how much control you want.

| Route | Effort | You control the build? | Best for |
|---|---|---|---|
| **A. Docker** (recommended) | Low | partly (rebuild to add modules) | "just give me a working server" — auto DBs, one command, auto client-data |
| **B. Repack** | Lowest | no | fastest possible start; a pre-built bundle, fine for a throwaway sandbox |
| **C. Source build** | High | fully | baking in custom **C++** scripts ([C++ Scripting](#20-cpp)), bleeding-edge modules |

Start with **A** unless you already know you need C. You can always graduate to a source build later — the
content you make (SQL/Lua/DBC) is portable across all three.

---

## Route A — AzerothCore with Docker

This is the path most modders should take. Docker compiles the core in a container, **downloads the
extracted client data for you** (DBC, maps, vmaps, mmaps — the geometry the server needs), creates all
three databases, and starts everything with one command.

**Prereqs:** [Docker Desktop](https://www.docker.com/products/docker-desktop/) and
[Git](https://git-scm.com/).

Full annotated script: **[files/01-engine-docker-setup.sh](files/01-engine-docker-setup.sh)**. The core of it:

```bash
git clone https://github.com/azerothcore/azerothcore-wotlk.git --branch master --single-branch
cd azerothcore-wotlk
# Add Eluna BEFORE the first build so you can Lua-script without recompiling later:
git clone https://github.com/azerothcore/mod-eluna.git modules/mod-eluna
docker compose up -d --build           # first run downloads ~3-5 GB; be patient
docker compose logs -f ac-worldserver  # watch it boot to the AC> prompt
```

Where things live in a Docker install (memorize these paths):

| Thing | Docker path |
|---|---|
| World config | `env/dist/etc/worldserver.conf` |
| Auth config | `env/dist/etc/authserver.conf` |
| **Eluna Lua scripts** | `env/dist/etc/lua_scripts/` |
| **Server-side DBC** | `env/dist/data/dbc/` |
| Maps / vmaps / mmaps | `env/dist/data/` |

Day-to-day Docker commands:

| Command | Does |
|---|---|
| `docker compose ps` | what's running |
| `docker compose stop` / `start` | graceful stop / start (keeps the DB) |
| `docker compose down` | remove containers (DB volume survives) |
| `docker compose up -d --build` | rebuild (run again after adding a module) |
| `docker compose logs -f ac-worldserver` | follow the world log |
| `docker attach azerothcore-wotlk-ac-worldserver-1` | get the **AC>** console |

> ⚠️ To leave the attached console **without killing the server**, press **Ctrl+P then Ctrl+Q**. Pressing
> **Ctrl+C stops the worldserver.** This trips up everyone once.

---

## Route B — Repack (fastest start)

A "repack" is a pre-bundled server (core + databases + client data) you unzip and run. Search the
AzerothCore/TrinityCore communities for a *current* 3.3.5 repack.

- **Pros:** running in minutes, nothing to compile.
- **Cons:** you don't control the build; updating is messier; quality varies; older repacks can carry
  outdated cores. Totally fine for a throwaway sandbox; not what you'd run a public realm on.

After unzipping: start the bundled MySQL, then run `authserver.exe` and `worldserver.exe`. Make a GM
account in the worldserver console exactly as below. The repack's `worldserver.exe` window **is** the
console — no `docker attach` needed.

---

## Route C — Source build (Windows)

Only if you want to **compile** (e.g., baked-in C++ scripts, or a module that isn't a runtime module).
Follow the official [AzerothCore Windows install](https://www.azerothcore.org/wiki/installation). Short
version:

1. Install **Visual Studio** (Desktop C++ workload), **CMake**, **MySQL**, **Boost**, **OpenSSL**, **Git**.
2. Clone the repo; add modules (e.g. `mod-eluna`) under `modules/`.
3. CMake-generate → build in Visual Studio (**Release** config).
4. Create the three DBs (run `apps/installer` or import base SQL — see
   **[files/01-engine-db-user.sql](files/01-engine-db-user.sql)**), then edit `worldserver.conf` /
   `authserver.conf`.
5. Extract client data (dbc/maps/vmaps/mmaps) from a 3.3.5 client with the bundled extractors
   (`mapextractor`, `vmap4extractor` + `vmap4assembler`, `mmaps_generator`).

> **TrinityCore** is the same shape: clone the `3.3.5` branch, CMake + VS build, import the **TDB**
> world database, extract data, edit `.conf`. Its Lua integration is `TrinityCore/Eluna`. DB names default
> to `auth` / `characters` / `world` (no `acore_` prefix) — adjust the SQL files in this course accordingly.

---

## The three databases — what each one holds

Every core uses **three** MySQL databases. Knowing which table lives where saves you constant confusion.

| Database (AC name / TC name) | Holds | You edit it when… |
|---|---|---|
| **acore_auth** / `auth` | accounts, passwords (SRP6-hashed), `account_access` (GM levels), `realmlist`, bans | making accounts, setting GM rank, pointing the realm at an IP |
| **acore_characters** / `characters` | every created character, inventory, mail, guilds, achievements, character bans | rarely by hand — the game writes here live |
| **acore_world** / `world` | **all content templates**: creatures, items, quests, gameobjects, vendors, loot, SmartAI | **constantly** — this is where 90% of your modding SQL lands |

Key tables you'll meet across the course (so the names aren't a surprise later):

| Table | DB | Used in lesson |
|---|---|---|
| `account`, `account_access` | auth | this lesson (GM accounts) |
| `realmlist` | auth | this lesson (deploy map) |
| `creature_template`, `creature` | world | [Custom Creature](#04-creature) |
| `item_template` | world | [Items](#03-item) |
| `quest_template` | world | [Story & Quests](#06-story) |
| `gameobject_template`, `gameobject` | world | [GameObjects](#11-gameobjects) |
| `npc_vendor`, `*_loot_template` | world | [Vendors & Loot](#07-vendors-loot) |
| `smart_scripts` | world | [SmartAI](#08-smartai) |
| `conditions` | world | [Phasing & Conditions](#13-phasing-conditions) |

Create the databases and a least-privilege MySQL user (essential for non-Docker installs, and the security
baseline) with **[files/01-engine-db-user.sql](files/01-engine-db-user.sql)**. The short of it:

```sql
CREATE DATABASE IF NOT EXISTS acore_world DEFAULT CHARSET utf8mb4;   -- + auth, characters
CREATE USER 'acore'@'localhost' IDENTIFIED BY 'change-this-password';
GRANT ALL PRIVILEGES ON acore_world.* TO 'acore'@'localhost';        -- + the other two
FLUSH PRIVILEGES;
```

> ⚠️ **Never run the cores as MySQL `root`, and never expose port 3306 to the internet.** A dedicated
> `localhost` user scoped to just the three DBs is the single biggest security win and it costs two minutes.
> Full hardening is in [Security](#33-security).

---

## Wiring the worldserver config

The worldserver reads `worldserver.conf` at boot. **Never edit the `.conf.dist`** — copy it to `.conf` and
edit that, so updates don't clobber your settings. The keys you'll actually care about as a new dev are in
**[files/01-engine-worldserver.conf](files/01-engine-worldserver.conf)**:

| Key | What it controls | Why / example |
|---|---|---|
| `LoginDatabaseInfo` | auth DB connection string | must match your MySQL user; format `host;port;user;pass;db` |
| `WorldDatabaseInfo` | world DB connection | where your content SQL lives |
| `CharacterDatabaseInfo` | characters DB connection | where toons are saved |
| `RealmID` | which realm this process is | **must equal `realmlist.id`** or clients can't enter |
| `WorldServerPort` | game port (default 8085) | must match `realmlist.port` |
| `DataDir` | folder with dbc/maps/vmaps/mmaps | the geometry the server needs |
| `vmap.enableLOS` | line-of-sight checks | 0 = spells/aggro work through walls (bugged); keep 1 |
| `vmap.enableHeight` | ground height | 0 = creatures/players fall through the floor |
| `MoveMaps.Enable` | mmap pathfinding | 0 = creatures can't navigate; keep 1 |
| `Updates.EnableDatabases` | auto-apply pending SQL updates | `7` = auth+chars+world; saves manual imports |
| `Updates.AutoSetup` | auto-create/populate DBs on first run | great for first boot |
| `GM.LoginState` | GM mode at login | `2` = remember last (dev-friendly) |
| `GM.Visible` | GMs visible to players | `0` to build unseen |
| `GM.InWhoList.Level` | hide staff from `/who` | hide level-3 GMs |
| `Rate.XP.Kill` / `Rate.XP.Quest` | XP multipliers | crank to 5x so test toons level fast (see [Server Config & Rates](#30-server-config)) |
| `StartPlayerLevel` | level of new characters | set 80 to skip leveling while testing endgame |
| `PlayerSave.Interval` | auto-save frequency (ms) | how often toons flush to the DB |
| `Appender.Console` / `Logger.root` | console log verbosity | raise while [debugging](#19-debugging) custom content |
| `LoginDatabase.WorkerThreads` / `WorldDatabase.WorkerThreads` | DB connection pool size | bump on a busy realm; leave default for dev |
| `GameType` | realm ruleset | `0` Normal, `1` PvP, `6` RP, `8` RP-PvP — **cosmetic on the realm list, but PvP type enables open-world flagging** |
| `RealmZone` | locale/name-validation region | `1` Development (loosest naming rules — lets you name test toons anything); `2` US, `3` Oceanic, etc. |
| `Console.Enable` | the local `AC>`/`worldserver` console | `1` (needed to type `account create`); a true headless box may set `0` |
| `Ra.Enable` / `Ra.IP` / `Ra.Port` | **Remote Administration** (telnet console) | run GM console commands over the network; leave `0` unless you need it, and never expose it |
| `SOAP.Enabled` / `SOAP.IP` / `SOAP.Port` | HTTP API for executing GM commands | how web tools (account panels, [Web Portal](#31-website)) talk to the server; bind to `127.0.0.1` |
| `BindIP` | which NIC the worldserver listens on | `0.0.0.0` all interfaces; set a specific LAN IP to limit exposure |
| `Updates.Redundancy` / `Updates.ArchivedRedundancy` | re-apply hash-checked updates | leave defaults; controls how the auto-updater tracks applied SQL |
| `Updates.AllowRehash` | re-run a changed-but-already-applied update file | turn on when you're iterating on your own `.sql` in the updates folder |
| `DBC.EnforceItemAttributes` | reject items whose DB stats exceed the **client DBC** | set `0` while making custom items so the server doesn't clamp them ([Items](#03-item)) |
| `Quests.IgnoreRaceClass` / `Quests.IgnoreAutoComplete` | quest-giver restrictions | handy when testing [quests](#06-story) on any toon |
| `MaxPlayerLevel` | cap above the default 80 | only works if the **client DBC** allows it too — server+client must agree |
| `Motd` | message of the day | a quick "DEV REALM" banner so you never confuse it with live |
| `CloseIdleConnections` / `SocketTimeOutTime` | drop dead client sockets | leave defaults; relevant when "ghost" sessions linger |

> 💡 For a **dev** server, loosen GM presence and crank rates hard — you want to test fast, not grind.
> For a **live** realm you'd reverse most of these. The same file, two profiles.

---

## Create a GM account + `account_access`

A GM account is how you get god-mode in-game to spawn and test your content. Accounts are made at the
**worldserver console** (the `AC>` prompt), not in-game and not in MySQL. Full steps in
**[files/01-engine-create-gm.txt](files/01-engine-create-gm.txt)**:

```
account create modadmin yourStrongPassword
account set gmlevel modadmin 3 -1
```

The `-1` means "all realms." The GM level is written to the `account_access` table. The levels:

| Level | Role | Typical power |
|---|---|---|
| **0** | Player | none — a normal account |
| **1** | Moderator | mute, kick, see reports |
| **2** | Game Master | teleport, spawn, most `.` commands |
| **3** | Administrator | everything, including `.account` / server control |

These map to the `SEC_*` enum in the core source (`SEC_PLAYER`=0, `SEC_MODERATOR`=1, `SEC_GAMEMASTER`=2,
`SEC_ADMINISTRATOR`=3). On **TrinityCore** the same numbers exist but the table is `account_access` with a
`SecurityLevel` column; on **AzerothCore** the column is `gmlevel`. What `account set gmlevel` actually writes:

| `account_access` column | Meaning | Why / example |
|---|---|---|
| `id` (AC) / `AccountID` (TC) | which account | foreign key to `account.id` |
| `gmlevel` (AC) / `SecurityLevel` (TC) | the 0–3 level above | the rank itself |
| `RealmID` | which realm the rank applies to | **`-1` = all realms** (what the `-1` in the command means); a positive id scopes the rank to one realm only |

> ⚠️ A GM rank is **per realm**. If you run multiple realms off one auth DB and set the rank to a specific
> `RealmID` instead of `-1`, you'll be a GM on one realm and a plain player on the others — a common "my
> commands stopped working" surprise.

> 💡 **AzerothCore RBAC:** AC also has a role-based system (`rbac_*` tables, `.rbac` commands) to grant
> *specific* commands to a role instead of a blanket level — e.g. a "Helper" with `.tele`/`.revive` but not
> `.ban`. TrinityCore uses the simpler numeric level. For dev, level 3 is fine; for staff on a live realm,
> see [Staff & Moderation](#40-staff-moderation) and [Security](#33-security).

> ⚠️ Use a **separate** account for play vs. GM work so you never leave god-mode on by accident, and so the
> power is auditable.

---

## Realmlist — telling the client where to connect

This is the #1 "I can log in but can't enter the world" gotcha. There are **two** realmlist pieces and both
must agree:

1. **Server side** — the `realmlist` row in the **auth** DB. The authserver hands this address to the
   client *after* a successful login. Set it with **[files/01-engine-realmlist.sql](files/01-engine-realmlist.sql)**.
2. **Client side** — `Data\enUS\realmlist.wtf`, which tells `Wow.exe` which authserver to talk to in the
   *first* place. Template: **[files/01-engine-realmlist.wtf](files/01-engine-realmlist.wtf)**.

The full `realmlist` table reference (every column, what it does):

| Column | Meaning | Why / example |
|---|---|---|
| `id` | realm number | **must match `RealmID`** in worldserver.conf |
| `name` | shown on the realm-select screen | "DevRealm" |
| `address` | IP/host for clients **outside** the LAN | `127.0.0.1` local, public IP/domain for live |
| `localAddress` | IP for clients **on the same LAN** | so home LAN testers connect direct |
| `localSubnetMask` | LAN subnet | usually `255.255.255.0` |
| `port` | worldserver port | default `8085`; **must match** `WorldServerPort` |
| `icon` | realm type | 0 Normal, 1 PvP, 6 RP, 8 RP-PvP |
| `flag` | realm tag | 1 Offline (red), 2 Recommended, 4 New |
| `timezone` | region grouping on the list | 1 = Development |
| `allowedSecurityLevel` | min GM level to log in | raise to **lock the realm to staff** during maintenance |
| `population` | load hint shown to players | cosmetic float: `0.0` Low, `1.0` Medium, `2.0` High |
| `gamebuild` | allowed client build | **12340 = 3.3.5a**; 0 = any build |
| `flag` value `0x20` (32) | "Specifies build" flag | set automatically when `gamebuild` is non-zero; you rarely touch it by hand |
| `Build` (TC `realmlist`) | min/max build (`gamebuild_min` / `gamebuild_max` on some TC versions) | TrinityCore may split build into a range; AC uses the single `gamebuild` |

> 💡 **Field types that bite people:** `address`/`localAddress` are **strings** — `127.0.0.1` not a number;
> a hostname works too. `icon`, `flag`, `timezone`, `population` are all small ints/floats. `id` is the
> realm number, **not** an auto-increment you can ignore — it must equal `RealmID`.

Client side (`realmlist.wtf`):

```
set realmlist 127.0.0.1
```

> 💡 Use a **copy** of your 3.3.5a client for dev so you never disturb your main install — `realmlist.wtf`
> is per-install. If the client ignores `realmlist.wtf`, some builds read `Config.wtf` instead: set
> `SET realmList "127.0.0.1"` there and clear the `Cache/` folder.

> ⚠️ The 3.3.5a client build **must be 12340.** A wrong build is silently rejected; if connections die at
> the realm list, check `gamebuild`.

📸 *Screenshot slot: the realm-select screen showing your "DevRealm" with the realm online → save as assets/shots/01-engine-realmselect.png*

---

## Connect and confirm

1. Set the client `realmlist.wtf` to `127.0.0.1` (or your LAN IP).
2. Log in with the GM account you made — you should see "DevRealm."
3. In-game, type `.gm on`. If the green confirmation appears, you have power.
4. Test the core loop: `.npc add 299` spawns a creature; `.additem 6948` gives a Hearthstone; `.tele
   orgrimmar` teleports you. If those work, your server is fully operational.

📸 *Screenshot slot: in-game chat showing `.gm on` enabled and a spawned test NPC → save as assets/shots/01-engine-gm-on.png*

---

## Worked example — zero to a custom-named NPC, no restart

Everything above as **one continuous run**: from `git clone` to a creature named *"ModKit Test Dummy"*
standing in front of you, edited live with zero restarts. The full copy-paste script is
**[files/01-engine-walkthrough.sh](files/01-engine-walkthrough.sh)**. The spine of it:

**1. Clone the core + Eluna, build, boot.**

```bash
git clone https://github.com/azerothcore/azerothcore-wotlk.git --branch master --single-branch
cd azerothcore-wotlk
git clone https://github.com/azerothcore/mod-eluna.git modules/mod-eluna
docker compose up -d --build              # wait for "World initialized" → AC>
```

**2. Make the GM account** (attach with `docker attach azerothcore-wotlk-ac-worldserver-1`, detach with
**Ctrl+P Ctrl+Q**):

```
account create modadmin SuperStrongPass1
account set gmlevel modadmin 3 -1
```

**3. Confirm the realm points at localhost** (Docker seeds this, but verify):

```sql
UPDATE acore_auth.realmlist
   SET address='127.0.0.1', localAddress='127.0.0.1', port=8085
 WHERE id=1;
```

**4. Point the client:** set `Data\enUS\realmlist.wtf` to `set realmlist 127.0.0.1` (on a **copy** of a
build-12340 client). Log in as `modadmin` → you should see **DevRealm**.

**5. Make one piece of custom content** — a renamed dummy at entry **190010** (inside the safe custom range,
see *Custom-id ranges* below). Run against the **world** DB:

```sql
-- simplest version: edit the stock Target Dummy in place (clone version is in the .sh file)
UPDATE acore_world.creature_template
   SET name = 'ModKit Test Dummy'
 WHERE entry = 2673;
```

**6. Apply live, then spawn** (in-game GM chat, standing in Orgrimmar):

```
.reload creature_template
.gm on
.npc add 2673
```

**Expected in-game result:** a creature labelled **"ModKit Test Dummy"** appears at your feet; `.npc info`
confirms it. You changed live game content with **zero restarts** — that is the entire dev rhythm this whole
course rides on. Clean up with `.npc delete` (removes the spawn; the template row stays).

> 💡 The `.sh` file also shows the *proper* way — cloning row 2673 into a brand-new entry `190010` so you
> never alter Blizzard data. Editing 2673 directly is fine for a throwaway test; cloning is the habit you
> want for real content ([Custom Creature](#04-creature)).

---

## Essential GM commands

These are the commands you'll lean on constantly while building content. Full annotated cheat-sheet:
**[files/01-engine-gm-commands.txt](files/01-engine-gm-commands.txt)**. The high-value ones:

| Command | Does | Why / example |
|---|---|---|
| `.gm on` / `.gm off` | toggle god-mode/GM | survive testing a deadly boss |
| `.gm fly on` | GM flight | reach a spot to place a spawn |
| `.modify speed 5` | move 5x | zoom around a zone you're editing |
| `.cheat god on` | invincible | test a one-shot boss mechanic safely |
| `.cheat cooldown off` | ignore cooldowns | spam a spell while tuning it |
| `.tele <name>` / `.tele add <name>` | teleport / save a point | jump back to your test zone instantly |
| `.go xyz <x> <y> <z> <map>` | exact coords | place a spawn at a precise position |
| `.recall` | undo last teleport | bounce back after a `.tele` |
| `.npc add <entry>` | spawn a creature | test your custom NPC ([Custom Creature](#04-creature)) |
| `.npc info` | dump selected NPC | read entry/guid/faction of a spawn |
| `.gobject add <entry>` | spawn a gameobject | test a chest/door ([GameObjects](#11-gameobjects)) |
| `.additem <entry> [count]` | give an item | test a custom item ([Items](#03-item)) |
| `.learn <spellid>` | learn a spell | test a custom spell ([Spells](#09-spells)) |
| `.lookup creature <name>` | find entry ids | find the entry you need to `.npc add` |
| `.lookup item <name>` | find item ids | find the entry to `.additem` |
| `.reload creature_template` | reload a table | apply a SQL edit **without a restart** |
| `.reload eluna` | hot-reload Lua | apply a script change instantly ([Eluna Scripting](#05-lua)) |
| `.reload all` | reload most tables | broad refresh after several SQL edits |
| `.pinfo <player>` | account/IP/level | moderation lookups |
| `.server info` | uptime/players/build | quick health check |
| `.saveall` | flush all toons to DB | run before any restart |
| `.server restart <sec>` | graceful restart | apply DBC/conf changes (those need a restart) |

> 💡 **The reload rule:** SQL **template** edits + `.reload <table>` = no restart. **Lua** edits +
> `.reload eluna` = no restart. **DBC** edits and **`.conf`** edits **require a worldserver restart** —
> they're only read at boot. Knowing which is which saves you dozens of needless restarts.

> ⚠️ A `.reload creature_template` updates the *template*, but **already-spawned** creatures keep their old
> data until they respawn. Delete + re-add the spawn (or `.respawn`) to see template changes on existing
> mobs.

---

## The deploy map — where everything you build goes

This is the most important table in the course. When `build.ps1` produces `30-build/server-deploy/` (and a
`client-patch/`), here is exactly where each output lands. The automation script is
**[files/01-engine-deploy-map.ps1](files/01-engine-deploy-map.ps1)**.

| ModKit output | Destination (AzerothCore) | What it is | How to apply |
|---|---|---|---|
| `server-deploy/dbc/*.dbc` | the core's **`data/dbc/`** | custom DBC rows (DisplayIDs, item visuals) | **restart** worldserver |
| `server-deploy/sql/*.sql` | run into the **world** DB (`acore_world`) | creatures, items, quests, vendors, loot | `.reload <table>` (no restart) |
| `server-deploy/lua/*.lua` | **`lua_scripts/`** (mod-eluna) | NPC AI, events, custom commands | `.reload eluna` (no restart) |
| `client-patch/patch-W.MPQ` | the **client** `Data\` (and pushed via the launcher) | models/textures/DBC the player **sees** | client restart |

**The single rule everything else depends on:**

| Output type | Server? | Client? |
|---|---|---|
| SQL | ✅ world DB | ❌ never |
| Lua | ✅ lua_scripts/ | ❌ never |
| DBC | ✅ data/dbc/ | ✅ **also** the client MPQ |
| Models / textures (BLP) | ❌ | ✅ client MPQ only |

> ⚠️ **The DBC double-place.** Custom DBC rows must exist in **both** the server's `data/dbc/` **and** the
> client's `patch-W.MPQ`, and they must **match.** If they disagree you get invisible models, wrong
> textures, or client crashes. The build script keeps them in sync from one source (`20-source/dbc/`) — let
> it. This one rule causes more "why is my model invisible" bug reports than anything else.

> 💡 TrinityCore is identical here, just different default folder/DB names (`data/dbc`, `world` DB,
> `lua_scripts`). The deploy *shape* is the same. Packaging the client MPQ for distribution is
> [Packaging](#18-packaging).

---

## Tools

The real tools you'll install for this topic:

| Tool | What it does | Where to get it |
|---|---|---|
| **Docker Desktop** | runs the whole AzerothCore stack in containers | docker.com |
| **Git** | clone the core + modules; track your own content | git-scm.com |
| **HeidiSQL** | lightweight Windows MySQL GUI — browse/edit the three DBs | heidisql.com |
| **MySQL Workbench** | cross-platform MySQL GUI + query/export | dev.mysql.com |
| **mod-eluna** | Lua scripting module (no recompile needed) | github.com/azerothcore/mod-eluna |
| **Keira3** | AzerothCore's official visual DB editor (creatures/items/quests) | github.com/azerothcore/Keira3 |
| **AzerothCore Catalogue** | one-click installer/manager for the AC stack | github.com/azerothcore |
| **Visual Studio + CMake** | only for Route C source builds | visualstudio.com |
| **map/vmap/mmap extractors** | pull client data for a manual build | bundled with the core |
| **A second 3.3.5a client** | a disposable client pointed at `127.0.0.1` | a copy of your existing client |

> 💡 Install **HeidiSQL or Keira3 early.** Hand-writing SQL is fine, but a GUI to *browse* what's already
> in `creature_template` (to copy an existing row as a starting point) makes every later lesson faster.

---

## Things to try

- **Spawn-and-reload loop.** Edit a row in `creature_template` (say, change a creature's `name`), run
  `.reload creature_template`, then delete + re-add the spawn and watch the name change with no restart.
  This is the core dev rhythm.
- **Lock the realm to staff.** Set `allowedSecurityLevel = 2` on the realmlist row, log in with a normal
  account (rejected), then with your GM account (allowed). Restore to `0`. That's your maintenance switch.
- **Break the realmlist on purpose.** Set the realmlist `address` to a wrong IP. Log in — you'll get
  "world server is down." Fix it back. Now you'll recognize that symptom instantly forever.
- **Crank rates.** Set `Rate.XP.Kill = 50`, restart, kill one mob, watch a fresh toon jump levels. Great
  for making test characters fast.
- **Tail the log while you play.** `docker compose logs -f ac-worldserver` in one window, play in another —
  watch what the server logs when you spawn/loot. This is the foundation of [Debugging](#19-debugging).
- **Add a second module.** Drop another AzerothCore module under `modules/`, rebuild
  (`docker compose up -d --build`), and see it appear — that's the [Modules](#16-modules) workflow.
- **Inspect the auth DB.** Open HeidiSQL, find your account in `acore_auth.account`, and join to
  `account_access` to see your GM level as a row. Demystifies what `account set gmlevel` actually wrote.

---

## AzerothCore vs TrinityCore — the differences that matter here

| Topic | AzerothCore | TrinityCore |
|---|---|---|
| DB names | `acore_auth` / `acore_characters` / `acore_world` | `auth` / `characters` / `world` |
| World DB source | built/imported by the installer | import the **TDB** full snapshot |
| Lua scripting | `mod-eluna` module | `TrinityCore/Eluna` integration |
| GM permissions | numeric level **+ RBAC** roles | numeric level (0–3) |
| Modules | rich runtime module ecosystem | fewer; more done in core/C++ |
| Setup tooling | Docker compose, Catalogue installer | manual build is the norm |

Everything else in this course — the deploy map, GM commands, the three databases, realmlist — applies to
both. Where a later SQL file uses `acore_world`, a TrinityCore user just reads `world`.

A few more differences that surface during *setup* specifically:

| Topic | AzerothCore | TrinityCore |
|---|---|---|
| First-boot DB population | `Updates.AutoSetup=1` + the `dbimport` app (Docker does it for you) | run the **`worldserver`** once after importing the **TDB** `.sql` snapshot manually |
| Pending-SQL auto-apply | `Updates.EnableDatabases` bitmask (`7`=all three) | same key name, same bitmask semantics |
| `account_access` rank column | `gmlevel` | `SecurityLevel` |
| Password hashing | **SRP6** (`account.salt` + `account.verifier`) | SRP6 on modern 3.3.5 branches; very old TC builds used `sha_pass_hash` |
| Console account create | `account create` then `account set gmlevel <u> <lvl> -1` | identical commands |
| Module system | `mod-*` runtime modules under `modules/` | mostly C++ patches; far fewer drop-in modules |
| Bot population (optional) | `mod-playerbots` fork / module | `npcbots` fork |

> ⚠️ **The `sha_pass_hash` trap.** Old guides tell you to `UPDATE account SET sha_pass_hash=...`. Modern
> AzerothCore and TrinityCore use **SRP6** and have **no `sha_pass_hash` column** — that UPDATE errors out.
> Always create/reset passwords with the console `account create` / `account set password` commands, never by
> writing the hash by hand.

---

## Troubleshooting — if it didn't work

| Symptom | Likely cause | Fix |
|---|---|---|
| Login screen accepts user/pass, then **"Unable to connect" / sits at realm list** | `realmlist.wtf` points at the wrong host, or authserver isn't running | Confirm `set realmlist 127.0.0.1`, that **port 3724** is listening, and authserver is up (`docker compose ps`) |
| Realm shows but **"Character list unavailable" / "World server is down"** when entering | `realmlist.address`/`port` in the **auth DB** is wrong, or worldserver is down/`RealmID`≠`realmlist.id` | Fix the `realmlist` row, ensure `RealmID` (conf) == `id` (DB) and `WorldServerPort` == `port`; confirm port **8085** |
| Realm is **greyed out / shows Offline** on the select screen | worldserver not running, or `flag` has bit `1` (Offline) set | Start the worldserver; set `flag=0` (or `2`); the authserver flips Offline automatically when world is down |
| **"Wrong client version" / silently can't pick the realm** | client isn't build **12340**, or `gamebuild` mismatch | Use a 3.3.5a build-12340 client; set `gamebuild=12340` (or `0` for any) |
| `realmlist.wtf` edits **do nothing** | client reads `Config.wtf` instead, or stale `Cache/` | Set `SET realmList "127.0.0.1"` in `Config.wtf`, delete the `Cache/` folder, relaunch |
| `account create` says **"command not found"** or nothing happens | typed in-game with a `.` prefix, or `Console.Enable=0` | Account commands run at the **server console** with **no dot**; ensure the console is enabled and you're attached |
| Worldserver **boots then exits immediately**, log mentions DB connect | wrong `*DatabaseInfo` string, MySQL down, or wrong user/pass | Match `host;port;user;pass;db` exactly; start MySQL; confirm the user can connect (`mysql -uacore -p`) |
| Worldserver log: **"map files / dbc / vmaps not found"** | `DataDir` wrong, or client data never extracted | Point `DataDir` at the folder holding `dbc/ maps/ vmaps/ mmaps/`; on a source build, run the extractors |
| Creatures **fall through the floor or aggro through walls** | vmaps/mmaps disabled or missing | Set `vmap.enableHeight=1`, `vmap.enableLOS=1`, `MoveMaps.Enable=1` and ensure those folders exist |
| `.reload creature_template` ran but the **mob still shows old data** | already-spawned creatures cache the template | Delete + re-add the spawn (`.npc delete` then `.npc add`), or `.respawn` |
| **DBC/conf edit ignored** | DBC and `.conf` are read **only at boot** | `.saveall` then restart the worldserver — there is no hot-reload for these |
| Custom model is **invisible / wrong texture / client crash** | DBC mismatch — server `data/dbc` and client MPQ disagree | Re-deploy DBC to **both** sides from one source so they match (the deploy map's DBC double-place) |
| `docker attach` then you **lost the whole server** | pressed **Ctrl+C**, which stops the worldserver | Detach with **Ctrl+P Ctrl+Q**; if you stopped it, `docker compose start` |
| **"Access denied for user"** from MySQL | running as `root` with wrong pass, or the scoped user lacks grants | Use the dedicated user from **[files/01-engine-db-user.sql](files/01-engine-db-user.sql)** and `FLUSH PRIVILEGES` |

---

## Common mistakes & gotchas

- **Editing `.conf.dist` instead of `.conf`.** The `.dist` is a template; the server reads `worldserver.conf`.
  Copy it, then edit the copy — otherwise a core update silently overwrites your settings.
- **`RealmID` ≠ `realmlist.id`.** The single most common "I can log in but can't enter the world" cause. They
  must be the same number, and `WorldServerPort` must equal the realmlist `port`.
- **Only setting realmlist on one side.** There are **two** realmlist pieces: the DB `realmlist` row (server
  tells the client where the world is) **and** the client `realmlist.wtf` (client finds the authserver). Both
  must agree.
- **Expecting DBC or `.conf` to hot-reload.** Only **SQL templates** (`.reload <table>`) and **Lua**
  (`.reload eluna`) reload live. DBC and `.conf` are boot-only — they need a full worldserver restart.
- **Reloading a template and expecting live mobs to change.** `.reload creature_template` updates the
  *template*; existing spawns keep their old data until they respawn or are re-added.
- **Custom-id collisions.** Inserting content at an entry Blizzard already uses (or that another mod uses)
  corrupts that content. Keep customs in a high, reserved range (see below) and never reuse an id.
- **Signed vs unsigned / bitmask vs value.** Columns like `npcflag`, `unit_flags`, `flag` (realm) are
  **bitmasks** — you OR values together, you don't pick one. Others (`icon`, `rank`) are single enum
  **values**. Mixing them up gives weird behavior, not an error.
- **Running the cores as MySQL `root`** or exposing **3306**. Use the scoped `localhost` user; it's the
  cheapest real security win ([Security](#33-security)).
- **`sha_pass_hash` UPDATEs from old guides.** Modern cores use SRP6 and have no such column — set passwords
  via the console only.
- **AC vs TC names.** `acore_world` vs `world`, `gmlevel` vs `SecurityLevel`. Copy-pasting another core's SQL
  without renaming the DB/column is a frequent first-day failure.
- **Forgetting `.saveall` before a restart.** Unsaved character changes (since the last `PlayerSave.Interval`)
  are lost on an ungraceful stop. Always `.saveall` (or `.server restart <sec>`).

### Custom-id ranges (reserve these so you never collide)

| Content | Safe custom range (rule of thumb) | Notes |
|---|---|---|
| `creature_template.entry` | **≥ 190000** (or your own block, e.g. 600000+) | stock WotLK creatures top out below this |
| `item_template.entry` | **≥ 100000** (commonly 60000–90000+ blocks) | confirm nothing else in your DB uses it ([Items](#03-item)) |
| `quest_template.ID` | **≥ 90000** | retail quests cluster lower; pick a clear band ([Story & Quests](#06-story)) |
| `gameobject_template.entry` | **≥ 500000** | leaves room above Blizzard GOs ([GameObjects](#11-gameobjects)) |
| **DBC** new rows (DisplayInfo, etc.) | high block you own, e.g. **≥ 60000** | must match between server `data/dbc` and client MPQ ([Textures](#02-texture)) |

> 💡 Pick **one** custom block per content type and document it in your project's README. The exact numbers
> matter less than picking a band, sticking to it, and never reusing an id.

---

## FAQ

**Q: Do I have to recompile every time I change content?**
No — that's the whole point of the reload rule. SQL template edits apply with `.reload <table>`, Lua with
`.reload eluna`, both with no restart. Only **DBC** and **`.conf`** changes (boot-only) and **C++** changes
(needs a build) require restarting/rebuilding.

**Q: Can I run the server and the WoW client on the same PC?**
Yes. Point the client at `127.0.0.1`. That's the normal dev setup. Just use a **copy** of the client so your
main install's `realmlist.wtf` stays untouched.

**Q: Where do passwords live, and how do I reset one?**
In the **auth** DB, as SRP6 `salt`+`verifier` (not reversible). Reset at the console with
`account set password <user> <newpass> <newpass>` — never by editing the table.

**Q: My friend can't connect from another house. What do I change?**
Set `realmlist.address` (auth DB) to your **public IP or domain**, port-forward **3724** and **8085** on your
router to the server PC, and give your friend a `realmlist.wtf` pointing at that public address. LAN testers
use `localAddress`. (Then read [Security](#33-security) before opening anything to the internet.)

**Q: How do I move my server/content to another machine, or share it?**
Your content is portable: dump the **world** DB (and any DBC/Lua you made) and import it on the other box. The
core itself you re-clone/rebuild there. For distributing the *client* side, you package `patch-W.MPQ`
([Packaging](#18-packaging)).

**Q: AzerothCore or TrinityCore — which should I learn on?**
AzerothCore for this course: Docker setup, the Catalogue installer, `mod-eluna`, and a big module ecosystem
make iteration fastest. The skills transfer — TC differs mostly in DB/column names (`world` vs `acore_world`,
`SecurityLevel` vs `gmlevel`) and that you import the TDB snapshot by hand.

**Q: Is a repack OK to learn on?**
For a throwaway sandbox, yes — you're running in minutes. But repacks bundle an opaque, often outdated core
and DBs, and updating is painful. Move to Docker (Route A) once you're past "does this even work."

**Q: `.reload all` — does it reload everything?**
No. It reloads most **world** tables, but **not** DBC, **not** `.conf`, and it does **not** retroactively
update already-spawned creatures. Treat it as a broad SQL refresh, not a full restart.

---

## Your engine-setup checklist

- [ ] Picked a route (Docker recommended) and the core is built/running
- [ ] All three databases exist (`auth`, `characters`, `world`) with a **non-root, localhost** MySQL user
- [ ] `worldserver.conf` points at the right DBs; `RealmID` matches `realmlist.id`
- [ ] mod-eluna added (before the build, so no rebuild needed for Lua later)
- [ ] GM account created; `account set gmlevel <user> 3 -1` applied; verified in `account_access`
- [ ] Realmlist set **both** sides: DB `address`/`port` **and** client `realmlist.wtf` agree (build 12340)
- [ ] Logged in, `.gm on` works, `.npc add` / `.additem` / `.tele` all succeed
- [ ] You can recite the **deploy map**: SQL→world DB, Lua→lua_scripts, DBC→data/dbc **and** client MPQ
- [ ] You know the **reload rule**: SQL/Lua hot-reload; DBC/conf need a restart
- [ ] A DB GUI (HeidiSQL or Keira3) installed for browsing tables
- [ ] Using a disposable **copy** of the client for dev, not your main install

---

## ✅ You learned

- The **four moving parts** (authserver, worldserver, three MySQL DBs, client) and how they talk.
- **Three routes** to a running server — Docker, repack, source — and when each fits.
- The **three databases** and which tables/content live in each.
- Wiring `worldserver.conf`, creating a **GM account + `account_access`**, and the GM **level tiers**/RBAC.
- The **realmlist** on both sides (DB row + `realmlist.wtf`), every column, and the "can't enter world" fix.
- The **essential GM commands** and the **reload rule** that saves you constant restarts.
- The **deploy map** + the **DBC double-place** rule — the foundation every later lesson builds on.
- The real **tools**, experiments **to try**, and the AzerothCore↔TrinityCore differences.

Next: [Textures](#02-texture) — your first real piece of custom content, no Blender required.
