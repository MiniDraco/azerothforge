<!-- pass2-complete -->
# Debugging & Troubleshooting

Something *will* break — a **purple texture**, an **invisible NPC**, a client crash, a silent SQL error. The
difference between a beginner and a pro modder isn't that the pro never breaks things; it's that the pro
**reads the right log, isolates the cause, and fixes it in two minutes** instead of flailing for an evening.
This lesson is the *complete* field guide: **where every log lives**, a big **symptom → cause → fix** table
for the failures you'll actually hit, a **reliable method** that finds any bug by halving the search space,
and the full set of **GM debug commands** you'll lean on while testing.

⬇ Downloads for this lesson:
[GM/debug command cheat-sheet](files/19-debugging-gm-commands.txt) ·
[Eluna debug logger](files/19-debugging-eluna-logger.lua) ·
[Read-only SQL diagnostics](files/19-debugging-diagnostics.sql) ·
[Worked example: fix an invisible NPC](files/19-debugging-walkthrough.txt) ·
[worldserver.conf logging block](files/19-debugging-worldserver.conf) ·
[Server-crash backtrace recipe](files/19-debugging-server-crash.txt)

![Where the logs live: the client (Errors/ #132 crash log, Logs/) on the left, the server (worldserver console, Server.log, Eluna print, MySQL via HeidiSQL) in the middle, and the five-step debugging method on the right](assets/19-debugging.svg)

> **The whole skill in one sentence:** *read the log, change one thing, verify, repeat.* Almost every bug
> announces itself somewhere — a red console line, a `#132` crash file, a SQL error HeidiSQL will show you.
> The work is **finding the message and isolating which half of the system** (client vs server) produced it.

> 💡 **AzerothCore vs TrinityCore:** the two cores share ~95% of commands and table names, but a few differ
> (model linkage, some column names, log file paths). Differences are called out inline throughout. When in
> doubt, type `.help <command>` in-game — the running core tells you exactly what *it* supports.

---

## Where every log lives

You can't fix what you can't see. Before touching anything, know the **six places** WoW writes evidence.
Open the relevant one *first* — guessing without a log is how an hour disappears.

| Log / source | Lives at | What it tells you | When to read it |
|---|---|---|---|
| **Client crash log (`#132`)** | `WoW\Errors\` — `WoWError*.txt` / a `.mdmp` dump | the infamous **`#132` "fatal exception"**; the text often **names the file/model/DBC** that crashed | client closes to desktop, especially near a custom model |
| **Client console / combat log** | `WoW\Logs\` — `Console.log`, `WoWCombatLog.txt` | client-side script/console messages; combat log (needs `/combatlog`) | UI/addon issues, verifying damage events |
| **worldserver console** | the live console window where you launched `worldserver` | **SQL errors, script errors, DBC load warnings, Eluna errors** — at startup *and* runtime | first place for **anything server-side**; the first **red** line is usually the real cause |
| **worldserver log file** | `Server.log` (+ `DBErrors.log`) beside the worldserver binary | a saved copy of the console so you can scroll/grep after the fact | the console scrolled away; you want to search it |
| **authserver console / log** | the `authserver` window; `Auth.log` beside it | login attempts, **realmlist** issues, wrong-password bans, DB-connect failures | "stuck at *Connecting*", can't log in, brute-force noise |
| **MySQL errors** | surfaced in **HeidiSQL / MySQL Workbench** when you run the query | the **exact** SQL error (*Unknown column*, *Duplicate entry*, syntax) the console may abbreviate | a SQL apply "didn't work"; run the statement by hand to see why |

> 💡 **Make the worldserver console readable.** Set `Appender.Console` / `LogLevel` in `worldserver.conf` so
> errors and DBC warnings actually print (see [Server Config & Rates](#30-server-config)). A server that logs
> nothing is a server you can't debug. AzerothCore uses an `Appender.*` / `Logger.*` system; TrinityCore uses
> the same scheme with slightly different default names — both write to `Server.log` by default.

> ⚠️ **DBC load warnings scroll past at startup.** The worldserver prints missing/mismatched DBC complaints in
> the **first few seconds** of boot, then buries them under "World initialized." If a custom spell/model is
> misbehaving, **restart and watch the top of the boot output** (or grep `Server.log` for `DBC`).

> 📸 *Screenshot slot: the worldserver console showing a red SQL error line at startup -> save as assets/shots/19-debugging-console-error.png*

### Make the console actually log: Appenders, Loggers & LogLevel
A fresh `worldserver.conf` is often configured to print almost nothing useful. The logging system on both
cores has **two halves**: **Appenders** (*where* a line goes — console or a file) and **Loggers** (*which
subsystem*, at *which level*, to *which appender*). Get these wrong and SQL/script errors silently never
appear. Paste the ready-made block from the [worldserver.conf logging download](files/19-debugging-worldserver.conf)
and restart. The values you'll set:

| Key (in `worldserver.conf`) | Format | Why / example |
|---|---|---|
| `Appender.Console` | `Type,LogLevel,Flags` — Type `1`=console | `Appender.Console=1,2,6` → console prints down to **Debug** (2) with level+filter prefixes. Type `1` is console; `2` is file. |
| `Appender.Server` | `2,LogLevel,Flags,filename` | `Appender.Server=2,2,7,Server.log` → mirrors everything to `Server.log` so you can grep it later. |
| `Appender.DBErrors` | `2,5,0,DBErrors.log` | Captures **failed SQL the core ran** to a dedicated file — the first place to look when a `.reload` or startup query bombs. |
| `Logger.root` | `LogLevel,AppenderList` | The catch-all. `Logger.root=3,Console Server` = everything ≥ **Info** to both appenders. |
| `Logger.sql.sql` | `LogLevel,Appenders` | **Set this to `2`** to see the actual SQL the core executes — invaluable for "my edit didn't apply." |
| `Logger.scripts` / `Logger.scripts.ai` | `LogLevel,Appenders` | SmartAI / C++ / Eluna script chatter; `2` (Debug) while testing an [event script](#05-lua) or [SmartAI](#04-creature). |
| `Logger.server` | `LogLevel,Appenders` | Core/world lifecycle, login/logout, world load. Keep at `2`–`3` while debugging boot issues. |
| `Logger.maps` / `Logger.network` | `LogLevel,Appenders` | Map/grid and packet logging — leave at `4` (Warn); `2` here is a firehose. |

**LogLevel values** (lower = more verbose, used in *both* Appender and Logger lines):
`0` Disabled · `1` Trace · `2` Debug · `3` Info · `4` Warn · `5` Error · `6` Fatal.
**Appender Flags** is a bitmask: `1` timestamp, `2` log level, `4` filter type, `8` append-to-file.

> 💡 **AC vs TC logger names.** Both cores share the Appender/Logger *scheme*, but the **logger names differ**
> (TC defines e.g. `Logger.entities.unit`, `Logger.spells`; AC uses `Logger.scripts.ai`, `Logger.sql.sql`).
> An **unknown logger name is silently ignored** — so don't invent one. Open *your* shipped
> `worldserver.conf.dist`, search for `Logger.`, and copy the exact names your build defines.

### How to read a `#132` crash log
A `#132` is the client's catch-all "fatal exception." The crash text in `Errors\` is more useful than it
looks: scan it for a **file path or model name** (`...\Creature\...\Something.m2`, a DBC name, a `.blp`). That
string is your prime suspect — a wrong-version model, a missing texture it tried to load, or a DBC row the
client couldn't parse. If it names nothing, it's usually a **DBC mismatch** (see the table below).

> 📸 *Screenshot slot: an Errors\WoWError text file with the offending .m2 path highlighted -> save as assets/shots/19-debugging-132-log.png*

> 💡 **`#132` is one of several client error codes.** You'll also meet **`#134`** (a *missing or corrupt
> resource* — a file the client expected isn't where a DBC/MPQ said it would be; often a bad MPQ path) and
> **`#0`/`ERROR #0`** (a generic memory/access fault, frequently the **4 GB-unlocked client running out of
> address space** with too many HD patches loaded). `#132` itself is a CPU-level fatal exception (access
> violation). All three write the same `WoWError*.txt` in `Errors\` — read the named file regardless of the
> number.

### When the *server* crashes (not the client)
A `#132` is a **client** crash. A different beast is the **worldserver binary itself dying** — the console
window vanishes, every player disconnects with *"world server is down,"* and your process manager restarts it.
Causes: a C++ null-deref, a bad SmartAI action, or unvalidated client input. To debug it you need a
**backtrace**, which requires a **debug-symbol build**:

- **Linux:** build `-DCMAKE_BUILD_TYPE=RelWithDebInfo`, then run `gdb ./worldserver`, `run`, and after the
  crash `bt full` (or `thread apply all bt` for a hang/deadlock). Or enable `ulimit -c unlimited`, let it
  write a `core` file, and post-mortem with `gdb ./worldserver core`.
- **Windows:** build **RelWithDebInfo** (produces `worldserver.pdb`); a crash writes a `.dmp` next to the
  binary — open it in Visual Studio with the **matching** `.pdb` for the exact line and call stack.

A crash with no symbols is unreadable noise (`0x7ff…` frames). Build RelWithDebInfo **once up front** so the
crash gives you a function name. Full recipe — including AzerothCore's gdb-on-crash helper and TrinityCore's
`Crashes\` folder — is in the [server-crash backtrace download](files/19-debugging-server-crash.txt).

---

## Symptom → cause → fix

The lookup table you'll come back to. Each row: the **symptom** you see, the **likely cause**, and the
concrete **fix**. The right-hand column also tells you **which side** the bug lives on — your single most
useful clue (see [the method](#19-debugging) below).

| Symptom | Likely cause | Fix (and which side) |
|---|---|---|
| **Purple / checkered texture** | the `.blp` is **missing** or at the **wrong path** inside the MPQ | **CLIENT.** Confirm the path *inside* the MPQ exactly matches the path the model/DBC expects (case + folders). Re-pack; relog. See [Textures](#02-texture). |
| **Invisible model / T-pose / crash on sight** | **DBC mismatch** — client MPQ DBC ≠ server `data/dbc/` | **BOTH.** The *same* DBC rows must exist in the client MPQ **and** the server `data/dbc/`. Re-extract/copy both, restart worldserver, relog. |
| **Client `#132` crash near a model** | corrupt / wrong-version `.m2` (e.g. a **retail/Cata+ model in 3.3.5**) | **CLIENT.** Re-convert the model to **WotLK (M2 v264)** format (M2Mod / PyWMO). Drop in one *known-good* WotLK model to confirm your pipeline. |
| **NPC has no model (tiny shadow / floating nameplate)** | **DisplayID not linked** | **SERVER (DB).** **AC:** add a `creature_template_model` row (`CreatureID`, `CreatureDisplayID`). **TC:** set `modelid1`. Then `.reload creature_template`. See [Creatures](#04-creature). |
| **Item = red question-mark icon** | the icon `.blp` is **missing** under `Interface\ICONS\` | **CLIENT.** Add the icon to the MPQ at the path `ItemDisplayInfo.dbc` references. The DB `displayid` can be correct and the icon still missing. See [Items](#03-item). |
| **Addon "Out of date" / won't load** | wrong `## Interface:` in the `.toc` | **CLIENT.** Set `## Interface: 30300` (WotLK), or tick *Load out of date AddOns*. See [UI & Addons](#17-ui-addons). |
| **SQL `Unknown column 'x'`** | the **core schema differs** (AC vs TC, or a version gap) | **SERVER (DB).** Check *that core's* table definition; columns move/rename between cores. Use the [diagnostics SQL](files/19-debugging-diagnostics.sql) to inspect the real schema. |
| **SQL `Duplicate entry 'N' for key PRIMARY`** | you're inserting an **id that already exists** | **SERVER (DB).** Pick a free entry, or `DELETE`/`REPLACE` the old row first. Always check `SELECT COUNT(*) ... WHERE entry = N` before inserting. |
| **Change to DB "doesn't apply"** | the running server **cached** the old data | **SERVER.** Run the matching `.reload <table>`. Some changes (DBC, `.conf`, C++) need a **full restart**, not a reload. |
| **Spell does nothing / wrong tooltip** | `Spell.dbc` **client ≠ server** | **BOTH.** Match the row on both sides; for NPC-only spells prefer the **additive `spell_dbc`** table (AC) so you don't ship a whole edited DBC. See [Spells](#09-spells). |
| **Players fall through new terrain / can't path** | **vmaps / mmaps** not re-extracted for that map | **SERVER.** Regenerate `vmaps` (collision) + `mmaps` (pathfinding) for the map and deploy. See [World Editing](#15-world-editing). Verify with `.debug los`. |
| **My MPQ isn't loading at all** | **patch-letter load order** / wrong filename / wrong folder | **CLIENT.** Name it `patch-X.MPQ` with a **high letter** (e.g. `patch-Z.MPQ`) so it wins load order, and confirm it's in `WoW\Data\`. See [Packaging](#18-packaging). |
| **worldserver won't start** | bad `.conf` value, wrong DB credentials, **port already in use** | **SERVER.** Read the **first** console line — it names the failing key/port. Check `LoginDatabaseInfo` / `WorldDatabaseInfo` and that 8085/3724 are free. See [Server Config](#30-server-config). |
| **"DB connection failed" / cores can't reach MySQL** | MySQL down, wrong host/port/user, or DB not imported | **SERVER.** Verify MySQL is running and the `*DatabaseInfo` strings; confirm the three DBs exist. Test the same creds in HeidiSQL. |
| **Stuck at "Connecting" / realm not in list** | `realmlist` row address/port wrong, or `realmlist.wtf` points elsewhere | **BOTH.** Fix `realmlist` in `acore_auth` (address players reach, port `8085`) **and** the client's `realmlist.wtf`. |
| **High update-diff / lag spikes** | a heavy script, runaway spawn, or undersized host | **SERVER.** Watch `.server info` update-diff (ms per world tick). Find the culprit ([Performance & Scaling](#34-performance)); good ticks are low single-digit ms. |
| **Eluna script silently does nothing** | file not in `lua_scripts/`, syntax error, or wrong event id | **SERVER.** Watch the console for the Lua error; add a **load banner + `print()`** (see [Eluna logger](files/19-debugging-eluna-logger.lua)). See [Eluna](#05-lua). |
| **worldserver crashes / "world server is down" for everyone** | C++ null-deref, bad SmartAI action, or unvalidated packet input | **SERVER (core).** Get a **backtrace** from a RelWithDebInfo build (gdb `bt full` / VS `.dmp`+`.pdb`). Binary-search the script/creature that triggers it. See the [crash recipe](files/19-debugging-server-crash.txt). |
| **Client `#134` error** | a **missing/corrupt resource** a DBC or MPQ pointed at | **CLIENT.** A DBC/MPQ references a file (`.m2`/`.blp`/sub-DBC) that isn't present at that path. Open the named file in the crash log; fix the MPQ path. |
| **Client `ERROR #0` / random access fault** | 4 GB-unlocked client **out of address space** (too many HD patches) | **CLIENT.** Apply the [4 GB LAA patch](#00-install), trim/merge HD patches, or remove ReShade. See [Packaging](#18-packaging). |
| **`.command` returns "There is no such command"** | wrong core, command **disabled**, or **insufficient GM level** | **SERVER.** Check spelling with `.help <cmd>`; raise GM level (`.account set gmlevel <user> 3 -1`); some commands are RBAC/`disables`-gated per core. |
| **Players path oddly but don't fall through** | **mmaps** stale, but **vmaps** fine (or vice-versa) | **SERVER.** *Vmaps* = collision (fall-through); *mmaps* = pathfinding (NPC walking). Regenerate the **right one** for the map; they're separate extractors. See [World Editing](#15-world-editing). |
| **Account exists but login fails with valid password** | account `locked`=1, IP-locked, or `account_banned`/`ip_banned` row | **SERVER (auth).** Run the auth-db queries in the [diagnostics SQL](files/19-debugging-diagnostics.sql); `.unban account <name>` / clear `locked`. |

> ⚠️ **The "I changed the DB but nothing happened" trap.** Nine times out of ten the row is right and the
> **running server is serving cached data**. Reach for `.reload <table>` *before* you doubt your SQL. If
> `.reload` doesn't help, the data went to the **wrong database** — run the `COUNT(*)` check from the
> [diagnostics file](files/19-debugging-diagnostics.sql).

> 💡 **"Works for me, broken for them" = client-side.** If a bug appears in *your* client but not another
> player's, it's almost always an **MPQ/DBC** problem on the broken client (missing patch, stale DBC). If it
> breaks for *everyone*, it's **server/DB**. That single observation halves your search instantly.

---

## The reliable method

Tools find symptoms; **method finds causes.** When a bug isn't obvious from the log, work this list in order.
Each step **cuts the search space in half** — that's why it's fast.

1. **Change one thing at a time.** Stacked edits hide which one broke it. Make a change, **verify**, then make
   the next. If you must batch, keep a list so you can undo selectively.
2. **Isolate client vs server.** The single biggest lever. Ask: *does it break for everyone (→ server/DB) or
   only in my client (→ MPQ/DBC)?* Test from a second account/PC or ask another player. This decides which
   half of this lesson applies.
3. **Binary-search a big pack.** A 50-file model pack crashes the client? **Remove half**, retest. Crash
   gone → the culprit is in the removed half; still crashing → it's in the other half. Repeat. You find the
   one bad file in ~6 steps instead of 50.
4. **Compare to a working example.** Open a **stock** creature/item/quest beside yours in HeidiSQL and diff
   the columns. The difference between Blizzard's working row and your broken one *is* the bug — a zeroed
   `DisplayID`, a missing `AIName`, the wrong `InventoryType`.
5. **Reset to known-good.** Keep backups — `Wow.exe.backup`, a clean **DB dump**, the last working MPQ. When
   you're truly lost, restore the known-good state and re-apply changes **one at a time** (back to step 1).

> 💡 **Always verify a fix, don't assume it.** After each change, *reproduce the original symptom* and confirm
> it's gone. `.reload` the table, relog the client, re-run the action. "I changed the value" is not "I fixed
> the bug" until you've watched it work.

> ⚠️ **Beware the double cache.** A server-side change needs `.reload`/restart **and** the client may cache
> too. If a tooltip/icon won't update, delete the client's `Cache\` (or `WDB\`) folder and relog — the client
> caches item/creature/spell data it has already seen.

> 📸 *Screenshot slot: HeidiSQL side-by-side of a stock creature_template row vs a broken custom one -> save as assets/shots/19-debugging-compare-rows.png*

---

## Worked example: an invisible NPC, start to finish

Everything above, applied to one real bug, in the exact order you'd run it. **Scenario:** you added custom NPC
**entry 700050** ("Test Dummy") meant to use the Lich King display **11686**. In game it's a **tiny shadow
with a floating nameplate and no body** — the classic "modelless NPC." Full copy in the
[walkthrough download](files/19-debugging-walkthrough.txt).

**0 — Reproduce & capture state (in-game, GM account):**
```
.npc add temp 700050     -- throwaway copy in front of you (temp = not saved to DB)
.npc info                -- target it; read the dump
```
The dump shows `DisplayId: 0`. That single line is the whole diagnosis — the server loaded **no model**.

**1 — Which side?** A `DisplayId: 0` is broken for **every** player → **server/DB**. (If the model were set
but only *you* couldn't see it, that'd be a client MPQ/DBC problem instead.)

**2 — Inspect the real rows** (HeidiSQL, **world** db). AzerothCore keeps the model in a *separate* table:
```sql
SELECT entry, name FROM creature_template WHERE entry = 700050;
SELECT * FROM creature_template_model WHERE CreatureID = 700050;   -- returns ZERO rows = the bug
```
On **TrinityCore** the model is inline, so you'd instead check `SELECT modelid1 FROM creature_template WHERE
entry = 700050;` and find `modelid1 = 0`.

**3 — Fix the data:**
```sql
-- AzerothCore:
INSERT INTO creature_template_model
      (CreatureID, Idx, CreatureDisplayID, DisplayScale, Probability, VerifiedBuild)
VALUES (700050,     0,   11686,             1,            1,           12340);

-- TrinityCore:
-- UPDATE creature_template SET modelid1 = 11686 WHERE entry = 700050;
```

**4 — Apply with no restart, then verify:**
```
.reload creature_template
.reload creature_template_model    -- AC only; TC needs only creature_template
.npc del                           -- remove the old temp spawn
.npc add temp 700050               -- respawn fresh
.npc info                          -- DisplayId now reads 11686
```
**Expected in-game result:** the Lich King body renders. Fixed — one `INSERT` + one `.reload`, **no restart,
no recompile**.

**5 — If it were *still* invisible** with `DisplayId` set correctly, the bug would be **client-side**: the
`.m2` the client must draw is missing or wrong-version. For a *custom* display id (one you added via DBC), the
chain is `CreatureDisplayInfo.dbc → CreatureModelData.dbc → .m2`; the same DBC rows must exist in **both** the
client MPQ **and** server `data/dbc/`, the `.m2` must be at the exact path and in **WotLK (M2 v264)** format,
and you must **relog** (DBC/MPQ changes need a relog, not `.reload`). 11686 is a stock display, so the client
already has it — which is *why* step 4 was enough here.

**6 — Make it permanent:** `.npc del` the temp, `.go xyz <x> <y> <z>` to the spot, then `.npc add 700050`
(this writes a permanent spawn). Confirm it renders for a second account.

> 💡 **The lesson of the example:** `.npc info` → `DisplayId` answered *both* "is it broken?" and "which
> side?" in five seconds. Most bugs have one command that does this — `.pinfo` for a player, `.gobject info`
> for a gameobject, the `#132` crash file for a client crash. Find that command first.

---

## GM debug commands

Your in-game toolkit. Run these from chat on a GM account
(`.account set gmlevel <user> 3 -1`). The full annotated list is in the
[command cheat-sheet](files/19-debugging-gm-commands.txt); the essentials:

| Command | What it does | Why / example |
|---|---|---|
| `.reload <table>` | re-reads one DB table into the **running** server | apply `creature_template`/`smart_scripts`/`item_template` edits with **no restart** — the #1 time-saver |
| `.reload` (no arg) | lists every table you can reload | discover the exact reload name for what you edited |
| `.debug` | lists your core's debug subcommands | starting point; e.g. `.debug threat`, `.debug los`, `.debug play sound <id>` |
| `.debug los` | line-of-sight check to your target | confirms **vmaps** loaded after terrain edits (a "fall through floor" sibling check) |
| `.debug play movie/cinematic/sound <id>` | play a Movie/Cinematic/Sound DBC entry | verify a [cutscene](#14-cutscenes) or [sound](#10-mounts-pets-sounds) id without scripting it |
| `.npc info` | dumps the targeted creature: entry, GUID, **DisplayID**, faction, flags, phase, pos | the fastest way to see *what the server actually loaded* for an NPC |
| `.gobject info` | same dump for a gameobject | check a [gameobject's](#11-gameobjects) entry/display/phase |
| `.lookup creature/item/spell/quest/object <name>` | search the DB for ids by name | you need ids constantly; e.g. `.lookup item Thunderfury` |
| `.pinfo` | targeted player's account, IP, level, money, **ban state**, last login | diagnose "why can't this player do X" |
| `.server info` | core build/revision, uptime, online players, **world update-diff** | the update-diff (ms/tick) is your live **lag meter** — see [Performance](#34-performance) |
| `.gps` | YOUR exact map, zone, area, **x y z o**, grid/cell, **phase** | paste into bug reports; grab coords for spawning. `.gps <target>` for your target |
| `.go xyz <x> <y> <z> [map]` / `.go creature <entry>` | teleport to raw coords or to a creature | jump straight to the thing you're testing |
| `.tele <name>` | teleport to a named location | `.lookup tele <name>` to find names; fast travel while testing |
| `.die` / `.revive` / `.cooldown` / `.aura <id>` | kill/res/clear-cooldowns/add-aura | reset combat state instantly for rapid retesting |
| `.morph <displayid>` / `.demorph` | preview a DisplayID on yourself | confirm a model id is correct *before* wiring it to an NPC |
| `.npc add temp <entry>` / `.npc del` | **temporary** spawn / delete | test a creature without writing a permanent spawn to the DB |
| `.debug pvp`/`.debug anim <id>`/`.debug emote <id>` | force pvp state / play an animation or emote id | preview animation/emote DBC ids on a model before scripting them |
| `.debug spawnvehicle <entry>` | spawn a vehicle by creature entry | test [vehicle](#04-creature) seats/accessories quickly |
| `.debug bg`/`.debug arena` | toggle BG/arena debug output | diagnose battleground/arena script flow |
| `.cast <spellid>` / `.cast target/dist/self <spellid>` | force-cast a spell | verify a [spell](#09-spells) actually exists and does what its tooltip claims, server-side |
| `.aura <id>` / `.unaura <id>` / `.unaura all` | add / strip auras | reproduce or clear a buggy buff state instantly |
| `.modify speed/scale/fly` | change movement speed/scale/flight on yourself | reach a far test spot or inspect a model's true scale |
| `.quest add/complete/remove <id>` | force a [quest](#06-story) into any state | test quest steps without grinding the prerequisites |
| `.learn <spellid>` / `.unlearn <spellid>` | grant/remove a spell to your character | test class/profession spells while debugging |
| `.gm on` / `.gm off` / `.gm visible off` | toggle GM mode / invisibility | become untargetable to test how an NPC behaves with **no** valid target nearby |
| `.account onlinelist` | list online accounts + IP/latency | spot the player triggering a server-side spike |
| `.reload all` (and grouped `.reload all_*`) | reload broad groups at once | after a big SQL import, refresh many tables without naming each |

> 💡 **`.reload` ≠ restart.** `.reload` re-reads a **DB table** into the live world. It **cannot** apply
> **DBC** edits, **`.conf`** edits, or **C++** changes — those need a worldserver restart (and DBC/MPQ edits
> need a client relog). Knowing which bucket your change is in saves needless restarts *and* explains "why
> didn't my reload work."

> ⚠️ **`.npc add` writes to the DB; `.npc add temp` doesn't.** Use `temp` while experimenting so you don't
> litter your world with test spawns you later have to hunt down and `.npc del`.

---

## Tools worth having

| Tool | Use in debugging |
|---|---|
| **HeidiSQL / MySQL Workbench** | run SQL by hand to see the **exact** error; compare broken vs stock rows; the [diagnostics queries](files/19-debugging-diagnostics.sql) |
| **The worldserver console + `Server.log`** | the primary server-side log — SQL/script/DBC/Eluna errors, startup warnings |
| **`Errors\` folder + a text editor** | open `WoWError*.txt` to read the `#132` crash and the file it names |
| **Eluna `print()` + a load banner** | make silent Lua talk; see the [Eluna debug logger](files/19-debugging-eluna-logger.lua) |
| **MPQ editor (Ladik's MPQEditor)** | open your patch and verify a `.blp`/`.m2`/DBC is at the **exact** path the game expects |
| **DBC editor (WDBX / TalisManager)** | confirm a DBC row exists and matches between client MPQ and server `data/dbc/` |
| **A clean backup** (`Wow.exe.backup`, DB dump, last-good MPQ) | the "reset to known-good" escape hatch from the method above |
| **A second account / second PC** | the fastest way to settle the client-vs-server question |
| **`gdb` (Linux) / Visual Studio + `.pdb` (Windows)** | the **only** way to read a worldserver crash — see the [crash recipe](files/19-debugging-server-crash.txt) |

---

## Common mistakes & gotchas

The traps that eat hours. None are exotic — these are the ones people hit *repeatedly*.

- **`.reload` vs restart vs recompile vs relog — four different buckets.** `.reload <table>` only re-reads a
  **DB table**. **DBC**, **`.conf`**, and **C++** edits need a worldserver **restart** (C++ also a
  *recompile*). **MPQ/DBC client** edits need a client **relog**. "My reload didn't work" almost always means
  the change was in the wrong bucket.
- **DBC edits need the row on BOTH sides.** A `Spell.dbc`/`CreatureDisplayInfo.dbc` change must exist in the
  **client MPQ** *and* the **server `data/dbc/`**. One side only = invisible model, wrong tooltip, or `#132`.
- **AC `creature_template_model` vs TC `modelid1..4`.** AzerothCore moved creature models into a separate
  `creature_template_model` table; TrinityCore (and very old AC) still use inline `modelid1`. Copy-pasting an
  SQL guide written for the other core silently links no model.
- **AC `creature.id1` vs TC `creature.id`.** The **spawn** table's entry column was renamed `id` → `id1` in
  newer AzerothCore. A query written for TC returns "Unknown column" on AC, and vice-versa.
- **Custom-id ranges.** Put custom rows in a **high, reserved range** (e.g. entries ≥ 700000, display ids you
  control) so a core DB update never collides with — and overwrites — your work. Blizzard/stock ids are
  fair game for the updater to change.
- **Signed vs unsigned, value vs bitmask.** `flags`/`npcflag`/`unit_flags` are **bitmasks** — you *OR* values
  together, you don't replace. Setting `npcflag = 2` wipes the vendor/quest bits; you meant `npcflag |= 2`.
  And some columns are signed (`-1` faction means "use default") — don't assume `0`.
- **Editing `.dist` instead of the live file.** `worldserver.conf.dist` is the **template**; the server reads
  `worldserver.conf`. Editing the `.dist` changes nothing until you copy it over (or your edits get wiped on
  the next pull).
- **The double cache.** Server caches DB rows (fix with `.reload`/restart) **and** the client caches
  item/creature/spell data it has seen (fix by deleting `Cache\`/`WDB\` and relogging). A stubborn tooltip is
  usually the *client* cache, not your SQL.
- **Watching the wrong DB.** Three databases — `*_world`, `*_characters`, `*_auth`. Spawns/templates live in
  **world**; player/inventory in **characters**; accounts/realmlist/bans in **auth**. A "missing" row is
  often in a different DB than the one your query window is connected to.
- **Patch load order.** A higher patch letter wins. `patch-3.MPQ` loses to `patch-A.MPQ` loses to
  `patch-Z.MPQ`. Numeric patches load before lettered ones; name yours `patch-Z.MPQ` so it overrides.
- **Building Release without symbols.** A `Release` build gives you address-only crash traces. Build
  **RelWithDebInfo** so a server crash names a function — decide this *before* the crash, not after.

---

## FAQ

**Q: I ran `.reload creature_template` and nothing changed — is my SQL wrong?**
A: Usually not. First confirm the row is *there and in the right DB*: `SELECT * FROM creature_template WHERE
entry = N;` against the **world** db. If it's there, the visual you're checking may be **client-cached** —
delete `Cache\`/`WDB\` and relog. If the change was to a **DBC, `.conf`, or C++**, `.reload` can't apply it at
all (restart/relog instead).

**Q: How do I know if a bug is the client's fault or the server's?**
A: Ask **"does it break for everyone or just me?"** Test from a second account or another PC. Broken for
everyone → server/DB (or core). Broken only in one client → that client's **MPQ/DBC** (missing patch, stale
DBC, wrong-version model). This one question halves the search instantly.

**Q: The worldserver console prints almost nothing. How do I make it talk?**
A: Your `Appender`/`Logger` levels are too quiet. Set `Logger.sql.sql=2` and `Logger.scripts=2`, ensure
`Appender.Console=1,2,6` and `Appender.Server=2,2,7,Server.log`, then **restart** (`.conf` isn't reloadable).
Grab the ready block from the [worldserver.conf download](files/19-debugging-worldserver.conf).

**Q: A `#132` log doesn't name any file. Now what?**
A: A nameless `#132` is almost always a **DBC mismatch** — the client parsed a DBC row the server doesn't
agree with (or a model id pointing at a DBC entry that doesn't exist client-side). Re-confirm the DBC rows
match on both sides, drop in one **known-good stock** model/display to prove the pipeline, then add yours back.

**Q: My worldserver crashes randomly with no error in the console — how do I find the cause?**
A: That's a **binary crash**, not a script error, so it won't appear as a red console line. Build
**RelWithDebInfo** and get a backtrace: Linux `gdb ./worldserver` → `run` → `bt full`; Windows open the `.dmp`
with the matching `.pdb` in Visual Studio. See the [crash recipe](files/19-debugging-server-crash.txt). To
narrow it without symbols, disable the suspect creature/spell (clear `AIName`/`smart_scripts`, `.reload`) and
see if the crashes stop.

**Q: I followed an SQL tutorial exactly and got "Unknown column" — why?**
A: The tutorial was almost certainly written for the **other core** (or a different schema version). Columns
move between AzerothCore and TrinityCore (`creature.id1` vs `id`, separate `creature_template_model` vs inline
`modelid1`). Inspect *your* live schema with `SHOW COLUMNS FROM <table>;` or the
[diagnostics SQL](files/19-debugging-diagnostics.sql) and adjust to what your core actually has.

**Q: Do I need to restart the whole server to test a SmartAI / SQL change?**
A: No — that's what `.reload` is for. `.reload smart_scripts` (plus `.reload creature_template` if you changed
`AIName`) applies it live. Restart only for DBC/`.conf`/C++. This is the single biggest time-saver in this
lesson.

---

## AzerothCore vs TrinityCore: debugging differences in detail

The two cores diverge in a handful of places that *specifically* bite while debugging. Keep this nearby.

| Area | AzerothCore | TrinityCore |
|---|---|---|
| **Creature model link** | separate `creature_template_model` table (`CreatureID`, `Idx`, `CreatureDisplayID`) | inline `creature_template.modelid1..modelid4` |
| **Spawn entry column** | newer schema uses `creature.id1` | `creature.id` |
| **Additive spell DBC** | `spell_dbc` table — patch a spell without shipping an edited `Spell.dbc` | no equivalent table; you edit `Spell.dbc` directly (client + server) |
| **Logger names** | `Logger.scripts.ai`, `Logger.sql.sql`, etc. | `Logger.entities.unit`, `Logger.spells`, etc. — different names, same scheme |
| **DB names (default)** | `acore_world` / `acore_characters` / `acore_auth` | `world` / `characters` / `auth` |
| **GM-level command** | `.account set gmlevel <user> <lvl> <realmid>` (realmid `-1` = all) | same syntax; RBAC permission system can also gate commands |
| **Crash helper** | contrib **gdb-on-crash** wrapper / `acore.sh` to auto-dump a backtrace | historically a `Crashes\` folder + `*.txt` backtrace when built `-DWITH_COREDEBUG` |
| **Module/script edits** | many features are **modules** (`mod-*`) — rebuild the module, restart | features are in-tree scripts — rebuild the worldserver |
| **`.reload` scope** | broad `.reload all` and grouped reloads supported | similar, but the exact reloadable table list differs — use bare `.reload` to list |

> 💡 **The universal tiebreaker:** type **`.help <command>`** in-game. The *running core* tells you exactly
> what *it* supports and the argument order *it* expects — more reliable than any wiki, because it's your
> actual build answering.

---

## Things to try
- **Add a load banner to every Eluna file** (`print("[MyMod] loaded")`) so a silent failure is obviously a
  *load* failure, not a logic one. Grab the helper from the [Eluna logger](files/19-debugging-eluna-logger.lua).
- **Practice the binary search** on purpose: take a working model pack, deliberately corrupt one `.m2`, and
  find it by halving. Muscle memory for the real day it happens.
- **Make `.gps` a habit** — paste it into every bug note so future-you knows exactly *where* it happened.
- **Tail your `Server.log`** in a second window (`Get-Content Server.log -Wait` on Windows / `tail -f` on
  Linux) while testing, so errors appear the instant they happen.
- **Crash your dev server on purpose once.** With a RelWithDebInfo build, trigger a known crash and walk the
  `gdb bt full` / `.dmp` flow from the [crash recipe](files/19-debugging-server-crash.txt), so the real
  outage isn't your first time.
- **Walk the [invisible-NPC example](files/19-debugging-walkthrough.txt) on your own box** with a junk entry
  to internalize the `.npc info → DisplayId → which side` reflex.
- **Build a "known-good fixtures" folder** — one stock creature, item, and quest you copy-paste-and-edit, so
  you always have a working baseline to diff against.
- **Clear the client `Cache\`/`WDB\` folder** when a tooltip/icon stubbornly won't update, then relog.

---

## Debugging checklist
- [ ] I read the **right log first** (client `Errors\` for crashes, worldserver console for server-side)
- [ ] I identified **which side** the bug is on — client (MPQ/DBC) vs server (DB/conf/core)
- [ ] I changed **one thing**, then **verified** the symptom is actually gone
- [ ] For a "didn't apply" bug I tried `.reload <table>` *before* doubting my SQL
- [ ] For a DBC/spell/model bug I confirmed the **same data on both sides** (client MPQ **and** server `data/dbc/`)
- [ ] For a `#132` I opened the crash file and acted on the **file/model it named**
- [ ] For a big pack I **binary-searched** to the single bad file
- [ ] I **compared to a stock working row** when a custom one misbehaved
- [ ] I have a **known-good backup** to reset to (Wow.exe, DB dump, last-good MPQ)
- [ ] My **logging is turned up** (`Logger.sql.sql`/`Logger.scripts` at Debug) so errors actually print
- [ ] For a **server crash** I have a **RelWithDebInfo build** and got a backtrace (gdb / `.dmp`+`.pdb`)
- [ ] I confirmed I was querying the **right database** (world vs characters vs auth)
- [ ] I used the **right reload bucket** (`.reload` for tables; restart for DBC/`.conf`/C++; relog for client)
- [ ] I noted AC vs TC differences where they bit me (model linkage, `id1` vs `id`, logger names, log paths)

---

## ✅ You learned
- **Where every log lives** — the client `Errors\` (`#132`) and `Logs\` folders, the worldserver console +
  `Server.log`/`DBErrors.log`, the authserver console + `Auth.log`, Eluna errors + `print()`, DBC load
  warnings at startup, and MySQL errors surfaced through HeidiSQL — and to **read them first**.
- A big **symptom → cause → fix** table covering purple textures, invisible/T-pose models, `#132` crashes,
  modelless NPCs, the red-question-mark item, out-of-date addons, `Unknown column`/`Duplicate entry`,
  changes-not-applying (cache), dead spells, fall-through-terrain (vmaps/mmaps), MPQ load order, server
  won't-start, DB-connection failures, and high update-diff — each tagged **client vs server**.
- The **reliable method**: one change at a time, **isolate client vs server**, binary-search a big pack,
  compare to a working example, reset to known-good — and **always verify** the fix.
- The full set of **GM debug commands** (`.reload`, `.debug`, `.npc info`, `.gobject info`, `.lookup`,
  `.pinfo`, `.server info`, `.gps`, `.cast`, `.aura`, `.quest add`, and friends), plus when `.reload` is
  enough and when you need a restart.
- How to **make the console talk** — the `Appender`/`Logger`/`LogLevel` scheme and exact keys — and how to
  read both a **client `#132`/`#134`/`#0`** crash *and* a **worldserver binary crash** (gdb backtrace /
  `.dmp` + `.pdb`).
- A full **worked example** (invisible NPC → `DisplayId 0` → one `INSERT` + `.reload`), a **common
  mistakes & gotchas** list, and an **FAQ** for the questions every admin asks.
- The **AzerothCore vs TrinityCore** differences in detail (model linkage, `id1` vs `id`, `spell_dbc`, logger
  names, DB names, crash helpers) and the tools that make all of it visible.

Next: [C++ Core Scripting](#20-cpp) — the compiled deep end, for when DB + Lua aren't enough.
