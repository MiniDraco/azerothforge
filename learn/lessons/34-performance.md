<!-- pass2-complete -->
# Performance & Scaling

A snappy realm feels professional and keeps players logged in; a laggy one bleeds them, one rubber-band at a
time. This lesson is the *complete* performance playbook for a 3.3.5a (WotLK) server — every knob you can
turn, every tool that tells you the truth, and the one habit that separates people who fix lag from people
who guess at it: **measure first.**

![One tick of the single-threaded world update loop and the four places it spends time — CPU single-core, MySQL/InnoDB, RAM cache, and disk — plus how to measure each](assets/34-performance.svg)

> **The one idea:** a 3.3.5 worldserver has a single-threaded **heartbeat** — the world update loop — and
> "lag" is just that loop taking longer than its time budget per tick. Everything in this lesson is about
> making each tick finish faster, or measuring *which part* of the tick is slow. You don't fix lag; you find
> the slow thing with a number and shrink it.

> 💡 Read [Engine Setup](#01-engine) for where the binaries and config live, and
> [Server Config & Rates](#30-server-config) for the rest of `worldserver.conf`. This lesson only covers the
> *performance* keys. [Security](#33-security) and this lesson share the same files, so make changes once and
> restart once.

---

## How a 3.3.5 worldserver actually spends time

Before you touch a single knob, understand the machine you're tuning. Every "tick," the worldserver does a
fixed walk of work, in order, on **one core**:

1. **Read sockets / process incoming packets** (movement, casts, chat).
2. **Update each map** — and inside each map, each loaded **grid**, and inside each grid every **unit**: AI
   ticks, spell/aura processing, cooldowns, regen, **visibility** scans (who can see whom).
3. **Pathfinding** for moving NPCs (the **mmaps** navmesh).
4. **Run scheduled events** — your [Eluna](#05-lua) timers, [SmartAI](#08-smartai) actions, respawns.
5. **Flush queued DB writes** — character saves, logging, auction/mail.

That whole list has to finish inside the **tick budget**. If it doesn't, the next tick starts late, the
"diff" (the lag the core reports) climbs, and players feel it as stutter and rubber-banding. There are only
**four** physical resources this work can be bound by:

| Resource | What burns it | The lever |
|---|---|---|
| **CPU single-core speed** | AI ticks, spell processing, visibility/grid scans, pathing | A fast modern core beats many slow ones. `MapUpdate.Threads`, lower visibility, good mmaps. |
| **MySQL (InnoDB)** | character saves, logins, script queries, login checks | `innodb_buffer_pool_size`, indexes, save cadence. The biggest *easy* win. |
| **RAM** | maps/vmaps/mmaps cache, grid object pools, the DB working set | Enough RAM that nothing thrashes to disk mid-tick. |
| **Disk (NVMe vs HDD)** | first map/vmap load, InnoDB flushes, backups | SSD/NVMe. Spinning rust = cold-read stutter. |

> 💡 **Why single-core speed matters more than core count:** the *loop itself* runs on one thread.
> `MapUpdate.Threads` parallelizes the **map-update** part across cores, but session handling, the event
> queue, and a lot of bookkeeping stay on the main thread. A 4.5 GHz quad-core will out-serve a 2.2 GHz
> 32-core for one realm. Buy clock speed, then cores.

---

## Measure first — the tools that tell you the truth

You cannot tune what you haven't measured. These are the instruments. Learn to read all of them before you
change a config value, then re-read them after — that's the whole game.

### `.server info` (in-game / console) — your dashboard

Type `.server info` as a GM (or in the worldserver console). It reports **uptime**, **player count**, the
core revision, and — the number that matters — the **average update-time diff in milliseconds**. That diff is
your lag, quantified.

| Diff (avg) | What it means | Action |
|---|---|---|
| **< 50 ms** | healthy; the loop has slack | nothing — keep an eye on it during events |
| **50–100 ms** | working hard but fine for most realms | watch during peak/bosses |
| **100–300 ms** | players feel intermittent lag | find the bound resource and fix it |
| **> 300 ms** | persistent rubber-banding | something is wrong *now*; read the console + slow log |

### The worldserver console / log

With `MapUpdateTime` set (see config below), the core **logs a warning whenever a single map's update takes
too long** ("Update time diff" / "takes too long"). That's gold: it tells you *which map* is slow, which
usually points at a bad mmap on that map or a script storm. Use the watcher script to surface only the
relevant lines.

📥 [files/34-performance-watch-diff.sh](files/34-performance-watch-diff.sh) — tails the log and filters for
diff / slow-map / deadlock / query lines.

### MySQL slow-query log

The single best DB diagnostic. Turn it on, set `long_query_time = 0.5`, and any query slower than half a
second gets written to a file. Read that file and you'll usually find a **custom table missing an index** —
the most common self-inflicted DB lag there is.

### The diagnostic SQL pack

📥 [files/34-performance-diagnostics.sql](files/34-performance-diagnostics.sql) — read-only queries that
report: database size on disk (to size your buffer pool), the 20 biggest tables, the InnoDB buffer-pool hit
ratio, what the DB is doing *right now*, and how to `EXPLAIN` a slow custom query.

### OS-level monitors

| Tool | What it tells you | Where to get it |
|---|---|---|
| **`.server info`** | uptime, players, avg tick diff (ms) | built into every core |
| **worldserver console / `Server.log`** | per-map slow-update warnings, deadlocks | the core itself |
| **MySQL slow-query log** | the exact slow queries hurting saves | enable in `my.cnf` (see file) |
| **`SHOW ENGINE INNODB STATUS\G`** | buffer-pool hit rate, row-lock waits, deadlocks | MySQL CLI |
| **`htop`** (Linux) / **Task Manager** (Win) | which core is pinned, RAM/swap use | OS / `apt install htop` |
| **`iotop`** (Linux) | disk read/write per process (is MySQL thrashing?) | `apt install iotop` |
| **`mysqltuner.pl`** | a one-shot script that audits your MySQL settings | github.com/major/MySQLTuner-perl |
| **`mytop` / `innotop`** | live MySQL query monitor (like `top` for MySQL) | `apt install mytop` / innotop |
| **HeidiSQL / MySQL Workbench** | run the diagnostic SQL, browse table sizes | heidisql.com / mysql.com |
| **Eluna health logger** | online count + uptime line every minute | the file below |

📥 [files/34-performance-monitor.lua](files/34-performance-monitor.lua) — a minute-by-minute health logger
that *also* demonstrates the correct performant-Eluna pattern (one cheap timer, no per-tick work).

📸 *Screenshot slot: run `.server info` in-game and capture the line showing the average update-time diff →
save as assets/shots/34-performance-1.png*

---

## CPU: the world loop and `MapUpdate.Threads`

The headline CPU lever. Map updates are the heaviest part of the tick, and they're the part the core *can*
spread across cores.

| `worldserver.conf` key | Does | Why / example |
|---|---|---|
| `MapUpdate.Threads` | how many threads update maps in parallel | The big one. Set to `physical_cores - 1` (leave a core for MySQL + OS). `0` = inline on the main thread (only tiny/dev boxes). On a 4-core box, `3`. |
| `MapUpdateTime` | ms a single map may take before a warning logs | Lower it (e.g. `100`) while hunting a slow map; the console then names the offender. |
| `Network.Threads` | worker threads for player sockets/packets | Bump to `2`+ on a busy realm so packet I/O doesn't starve the loop. |
| `MapUpdate.ThreadsCount` (TrinityCore) | TC's spelling of the map-update thread count | TrinityCore names it differently from AzerothCore's `MapUpdate.Threads` — same concept, different key. Set to `physical_cores - 1`. |
| `ThreadPool` (TrinityCore) | general async worker pool size | TrinityCore exposes a broader pool than AzerothCore; size to spare cores. |
| `Updater.WorldThreadCount` (TC, some builds) | async DB-writer worker threads for the world DB | More writer threads drain the save queue faster on multi-core boxes. Leave default unless save spikes persist after buffer-pool tuning. |
| `Updater.CharThreadCount` (TC, some builds) | async DB-writer threads for the characters DB | The save path most realms care about — this is where periodic character writes land. |
| `MapUpdate.DisableMapPartitioning` (ACore) | turns off per-map partitioned updates | Leave `0`. Set `1` only when debugging a threading-related crash, never for performance. |
| `BackgroundFlushTimer` (some builds) | ms between background async-DB flushes | Lower = smaller, more frequent flushes (smoother); higher = bigger, rarer bursts. |

> ⚠️ **Don't over-thread.** Setting `MapUpdate.Threads` to your *total* core count starves MySQL and the OS
> of CPU and can make things *worse*. Leave at least one core free. More threads also help only if you have
> many loaded maps — a 5-player dev box sees no benefit from 8 threads.

> 💡 **AzerothCore vs TrinityCore:** both have `MapUpdate.Threads`. TrinityCore's threading model and the
> exact extra keys (worker/synch thread counts, thread-pool sizing) differ in name and default — always check
> *your* `worldserver.conf.dist` comments. The concept is identical; the spelling isn't.

📥 [files/34-performance-worldserver.conf](files/34-performance-worldserver.conf) — a commented set of every
performance key below, ready to merge into your live `worldserver.conf`.

---

## CPU: grid & visibility distance (the free CPU you're leaving on the table)

The server tracks every unit within a radius of each player, and recomputes it periodically. In a crowded
capital during an event, that's a combinatorial CPU bomb. **Lowering visibility distance is the cheapest CPU
win there is**, and players barely notice 90→70 yards.

| Key | Does | Why / example |
|---|---|---|
| `Visibility.Distance.Continents` | open-world sight radius (yards) | Default ~90. The first thing to lower if a capital lags during events — drop to `66`–`75`. |
| `Visibility.Distance.Instances` | dungeon/raid sight radius | Default ~120. Rarely the problem; leave unless a 25-man raid lags. |
| `Visibility.Distance.BGArenas` | battleground/arena sight radius | Default ~180. High on purpose so you see the whole fight; lower only if BGs lag. |
| `Visibility.Distance.Gameobject` | sight radius for [GameObjects](#11-gameobjects) | `0` = use the continent value. Raise only for big world props. |
| `Visibility.Notify.Period.OnContinents` | ms between visibility recomputes (open world) | Raising it (e.g. `1000`→`1500`) cuts CPU at the cost of slightly later "popping in." |
| `Visibility.Notify.Period.InInstances` | recompute period in instances | Same trade-off inside dungeons. |
| `Visibility.Notify.Period.InBGArenas` | recompute period in BGs/arenas | Keep low in PvP where snappy visibility matters. |
| `GridUnload` | unload empty grids to free RAM | Keep `1` unless you have a reason; off = grids stay loaded forever. |
| `GridCleanUpDelay` | ms an empty grid stays loaded before unloading | Lower frees RAM faster; higher avoids reload stutter for transient visits. |
| `PreloadAllNonInstancedMapGrids` (ACore) | load every world grid at startup | `0` normally. `1` removes first-visit stutter but costs **a lot** of RAM — only on big-RAM boxes. |

*Example of usefulness:* a 200-player faction event in Dalaran spikes your tick diff to 250 ms. Drop
`Visibility.Distance.Continents` to `66`, restart, and the per-tick visibility scan shrinks dramatically —
diff falls back under 100 ms and nobody complains they "can't see far enough."

---

## CPU: collision & pathing (vmaps / mmaps)

These are correctness data the loop *uses* every tick — get them wrong and you create a silent CPU sink.

| Key | Does | Why / example |
|---|---|---|
| `vmap.enableLOS` | line-of-sight via vmaps | Keep `1`; off = casters shoot through walls. |
| `vmap.enableHeight` | terrain height via vmaps | Keep `1`; off = floating/sinking units. |
| `vmap.petLOS` | LoS checks for pets | Keep `1` for correct pet behaviour. |
| `vmap.enableIndoorCheck` | indoor/outdoor detection (mounts, auras) | Keep `1`; affects whether mounts/abilities work indoors. |
| `MoveMaps.Enable` | NPC pathfinding via mmaps navmesh | Keep `1`. **Bad or missing mmaps make NPCs path forever** — a real CPU sink. |

> ⚠️ **The mmaps trap.** If a map's mmaps are missing or corrupt, NPCs there try (and fail) to pathfind every
> tick — your console will warn about slow updates on exactly that map. The fix is **not** to disable mmaps
> (that breaks pathing everywhere); it's to **regenerate** them for that map with the core's `mmaps_generator`
> / map-extractor tools (see [Engine Setup](#01-engine)). Disabling pathing to "fix lag" trades a CPU problem
> for broken gameplay.

---

## MySQL: the InnoDB buffer pool (the biggest easy win)

After CPU, MySQL is where realms get slow — almost always at **save intervals**, when a burst of character
writes hits the DB at once. The fix is to keep the whole database in RAM so writes and reads don't touch disk.

| `my.cnf` key (`[mysqld]`) | Does | Why / example |
|---|---|---|
| `innodb_buffer_pool_size` | **the in-RAM cache for InnoDB tables + indexes** | The single biggest DB lever. Dedicated DB box: **50–70% of RAM**. Shared 8 GB box: ~2–3 GB. If it's ≥ your DB's on-disk size, the DB lives in memory. |
| `innodb_buffer_pool_instances` | splits the pool to reduce lock contention | ~1 instance per GB of pool. |
| `innodb_log_file_size` | redo-log size; bigger = fewer checkpoint flushes | `512M` smooths write bursts at save time. |
| `innodb_flush_log_at_trx_commit` | durability vs write speed | `1` = safest (flush every commit). `2` = ~1 s of risk on OS crash, noticeably faster — acceptable for many realms. |
| `innodb_flush_method` | how InnoDB writes to disk | `O_DIRECT` avoids double-buffering on Linux+SSD. |
| `innodb_io_capacity` / `_max` | how much background IO InnoDB will do | Raise to `2000`/`4000` on NVMe (default `200` assumes a slow HDD). |
| `innodb_read_io_threads` / `_write_io_threads` | parallel disk IO threads | `4`/`4` on SSD/NVMe. |
| `innodb_file_per_table` | each table in its own file | `1` — easier to manage and reclaim space. |
| `max_connections` | concurrent DB connections | `200` covers the cores' pools with headroom. |
| `slow_query_log` + `long_query_time` | log slow queries | `1` + `0.5` while tuning — your #1 way to find a missing index. |
| `innodb_flush_neighbors` | coalesce neighbouring page flushes | `0` on SSD/NVMe (neighbour-flushing only helps spinning disks); `1` on HDD. |
| `innodb_lru_scan_depth` | how deep the page-cleaner scans the LRU | Default `1024` is fine; lower only on tiny boxes to cut page-cleaner CPU. |
| `table_open_cache` | cached open-table handles | `2000`+ — the WoW schema has hundreds of tables; too low causes "opening tables" stalls. |
| `tmp_table_size` / `max_heap_table_size` | size before a temp table spills to disk | Set both to `64M`+ so big diagnostic/`GROUP BY` queries stay in RAM. Keep them equal. |
| `skip_name_resolve` | skip reverse-DNS on each connection | `1` — avoids a DNS round-trip per login; use IP-based grants. Real, easy login-latency win. |
| `wait_timeout` / `interactive_timeout` | idle-connection lifetime (seconds) | `28800` default is fine; lower only if dead pooled connections pile up. |
| `default_storage_engine` | engine for new tables | `InnoDB`. Never let core/save tables fall back to MyISAM — it table-locks on every write. |
| `character_set_server` / `collation_server` | server default charset | Match what the core ships (`utf8mb4` on modern cores, `utf8` on older) to avoid collation-mismatch full scans on joins. |
| `bind-address` | which interface MySQL listens on | `127.0.0.1` unless it's a dedicated DB box on a private net ([Security](#33-security)). |

📥 [files/34-performance-my.cnf](files/34-performance-my.cnf) — a fully commented `[mysqld]` block with safe
starting numbers for an 8 GB shared box and notes for scaling up.

> 💡 **Verify it actually applied.** After restarting MySQL, run
> `SHOW VARIABLES LIKE 'innodb_buffer_pool_size';` and check the hit rate in
> `SHOW ENGINE INNODB STATUS\G` (look for "BUFFER POOL AND MEMORY"). You want the read-hit ratio at 99.9%+.
> Query #3 in the diagnostics SQL computes it for you.

---

## MySQL: indexes and table hygiene

| Lever | Does | Why / example |
|---|---|---|
| **Index custom tables** | adds a B-tree so lookups don't full-scan | If an [Eluna](#05-lua)/[C++](#20-cpp) script does `SELECT … WHERE owner_guid = ?` on a custom table with no index on `owner_guid`, every call scans the whole table. `EXPLAIN` it; if `type=ALL`, add `ALTER TABLE … ADD INDEX`. |
| **Don't query per tick** | move reads/writes out of hot paths | Cache in Lua, batch writes, query on login/logout — not in `ON_UPDATE`. |
| **Archive old data** | keep save-heavy tables small | Huge `character_*` / log tables slow saves; trim or move old rows to an archive DB. |
| **`mysqltuner.pl`** | audits your whole config and flags problems | Run it monthly; it surfaces undersized buffers, fragmentation, slow-log findings. |
| **`OPTIMIZE TABLE`** | defragments and reclaims space | Run occasionally on big, churned tables (mail, item_instance) during downtime. |

> ⚠️ Adding an index to a **core** table is risky — the schema is managed by the core's SQL updates and your
> change can conflict on the next update. Index your **own** custom tables freely; leave core tables to the
> developers unless you really know what you're doing.

---

## Save cadence — trading data-loss risk for DB pressure

Saving every player too often hammers MySQL; too rarely loses more progress on a crash.

| Key | Does | Why / example |
|---|---|---|
| `PlayerSaveInterval` | ms between periodic character saves | `300000` (5 min) is a sane busy-realm value. Too low = constant write storms; too high = more lost on crash. |
| `PlayerSave.Stats.MinLevel` | only save stats from this level up | Skips churn from throwaway low-level alts if you want. |
| `PlayerSave.Stats.SaveOnlyOnLogout` | defer stat saves to logout | Cuts periodic write volume at a small risk cost. |
| `SocketTimeOutTime` | ms before an idle socket is dropped | Frees resources from dead connections (`900000` = 15 min). |
| `CloseIdleConnections` | drop idle sockets at all | `1` — pairs with the timeout above. |

> 💡 AzerothCore staggers periodic saves so they don't all fire on the same tick; the spike at save time is
> still real but smoothed. If your tick diff spikes *exactly* on the save interval and nowhere else, you're
> **DB-bound** — size up the buffer pool and/or raise `PlayerSaveInterval` before touching CPU settings.

---

## Scripting performance (you'll cause more lag than the engine will)

Most "my server got laggy after I added stuff" problems are scripts, not the core. The world loop is
single-threaded, so **every millisecond your script spends runs inside the heartbeat and is stolen from every
player.**

| Habit | Do | Don't |
|---|---|---|
| **High-frequency hooks** | throttle with a timer; cache results | put real work in `PLAYER_EVENT_ON_UPDATE` / per-tick hooks (it multiplies by population) |
| **Timers** | one repeating `CreateLuaEvent`, cleaned up | spawn `RegisterEvent`/`CreateLuaEvent` loops that never stop — they pile up forever |
| **DB access** | cache, batch, query on login/logout | run a `SELECT`/`UPDATE` every tick from a script |
| **Simple combat AI** | use [SmartAI](#08-smartai) for basic patterns | reimplement basic patrols/casts in Lua (SmartAI is cheaper than equivalent Lua) |
| **Heavy loops** | bound them; spread across timers | iterate every creature on the map inside a tick hook |

The included [files/34-performance-monitor.lua](files/34-performance-monitor.lua) is written as a worked
example of the *right* pattern: a single 60-second timer, a cheap body, no per-tick work, and inline comments
contrasting it with the wrong way.

> 💡 **Eluna vs SmartAI vs C++ cost:** for the same simple behaviour, **SmartAI** (data-driven, in [SmartAI](#08-smartai))
> is cheapest, **C++** ([Custom C++](#20-cpp)) is fastest for heavy logic, and **Eluna** sits in between —
> wonderfully flexible but interpreted, so don't put hot loops in it. Pick the cheapest tool that does the job.

---

## Hardware that actually helps

| Component | Want | Why / example |
|---|---|---|
| **CPU** | high single-core clock first, then cores | The loop is single-threaded; a 4.5 GHz core beats a pile of 2.2 GHz ones. Cores help `MapUpdate.Threads` *secondarily*. |
| **RAM** | enough for DB working set **+** maps cache | 8 GB minimum for a small realm; 16 GB+ comfortable. Lets the buffer pool be generous and maps stay cached. |
| **Disk** | SSD/NVMe | maps/vmaps/mmaps and InnoDB flushes love fast disk; HDD = stutter on cold reads and save bursts. |
| **Network** | low-latency uplink, DDoS-protected host | Ping is a *player-side* lag source independent of tick diff; see [Hosting](#39-hosting). |

> 💡 A surprising amount of "the server is slow" is actually **the player's ping**, not your tick diff. Check
> `.server info` first: if the diff is low, the server is fine and the issue is the network path to that
> player (or their client). Don't tune the engine to fix a routing problem.

---

## Scaling out as you grow

A single beefy box scales 3.3.5 surprisingly far. When you do outgrow it:

| Step | Does | Why / example |
|---|---|---|
| **Move MySQL to its own box** | DB gets all the RAM/IO; cores get all the CPU | The first real scale-out. Now `innodb_buffer_pool_size` can be 60–70% of a whole machine. |
| **Private link between core box & DB box** | low-latency, secure DB traffic | Keep DB off the public internet ([Security](#33-security)); the cores connect over the private net. |
| **One realm, bigger box** | simplest path | Multi-realm is about **content separation** (a PvP realm vs a PvE realm), not raw scale — splitting one population across two realms usually *hurts* both. |
| **Budget for [Bots](#16-modules)** | playerbots add population feel | They're CPU-hungry — each acts like a player in the loop. Great for atmosphere; size your CPU for them. |
| **Separate web/DB/game roles** | a web spike can't drown the realm | Run the [Website](#31-website) on its own host; see [Hosting](#39-hosting). |

> ⚠️ Don't reach for multi-realm or a DB box until the **numbers** say you need them. A 4-core/16 GB NVMe box
> with a tuned buffer pool, sane visibility, and clean scripts comfortably serves hundreds of concurrent
> players. Scale on evidence, not vibes.

---

## Worked example — diagnosing and fixing a 250 ms-diff realm, start to finish

This is the whole loop in one scenario. A 4-core / 16 GB NVMe AzerothCore realm, ~150 concurrent, runs fine
most of the time but **rubber-bands hard during the Saturday faction event in Dalaran**. Here's the complete
chase, in order, with the exact commands and the result of each.

**0. Capture the baseline (never skip this).** During the laggy event, on the DB/core host:

```bash
chmod +x 34-performance-baseline.sh
./34-performance-baseline.sh before
```

> Output shows `Average update time: 250ms`, buffer pool `2147483648` (2 GB), DB on-disk `2950 MB`,
> hit ratio `97.10%`, `Slow_queries 4120`. Two problems already visible: the buffer pool (2 GB) is **smaller
> than the database (2.95 GB)** so the DB is partly on disk, and slow queries are climbing.

📥 [files/34-performance-baseline.sh](files/34-performance-baseline.sh) — the before/after capture script used above.

**1. Read the dashboard.** In-game as GM:

```
.server info
```

> `Server up time: 2 day(s)... Connected players: 151... Average update time: 250ms`. Confirmed: we're over
> budget. Now find *which* of the four resources.

**2. Watch which map blows the budget.** Set `MapUpdateTime = 100` in `worldserver.conf`, restart, and run the
watcher during the event:

```bash
./34-performance-watch-diff.sh
```

> Console floods with `Map 571 (Northrend) ... update time diff: 180ms`. The spike is one continent map under
> a crowd — a **visibility/grid** scan cost, not a bad mmap (no pathfinding warnings appear). That points at
> CPU on the main map-update, not disk.

**3. Confirm the DB half with the slow log.** It's already on (`long_query_time = 0.5`). Read it:

```bash
./34-performance-watch-diff.sh   # it also surfaces query lines, or:
tail -n 40 /var/log/mysql/slow.log
```

> Most slow lines are `SELECT * FROM character_aura WHERE guid = ?` during the save burst — normal under load,
> made worse by the undersized buffer pool. No custom-table full scans this time, so the DB problem is **sizing**,
> not a missing index.

**4. Fix #1 — size the buffer pool from data.** The DB is 2.95 GB and the box has 16 GB. In `my.cnf`:

```ini
[mysqld]
innodb_buffer_pool_size   = 6G      # comfortably exceeds the 2.95 GB DB
innodb_buffer_pool_instances = 6    # ~1 per GB
innodb_flush_log_at_trx_commit = 2  # smooth save bursts, accept ~1s crash risk
innodb_flush_neighbors    = 0       # NVMe
innodb_io_capacity        = 2000
```

```bash
sudo systemctl restart mysql
mysql -uroot -p -e "SHOW VARIABLES LIKE 'innodb_buffer_pool_size';"
```

> Reports `6442450944`. Good — applied. The whole DB now lives in RAM.

**5. Fix #2 — the cheapest CPU win, visibility.** In `worldserver.conf`:

```ini
Visibility.Distance.Continents = 66
Visibility.Notify.Period.OnContinents = 1500
MapUpdate.Threads = 3
```

```bash
./acore.sh restart-worldserver   # or systemctl restart your worldserver unit
```

**6. Re-measure during the *next* event — the only step that proves anything.**

```bash
./34-performance-baseline.sh after
diff perf-before.txt perf-after.txt
```

> `Average update time: 72ms` (was 250), hit ratio `99.94%` (was 97.10), `Slow_queries` barely moving. Map 571
> warnings gone from the console. **Diff cut by ~70%, two changes, both measured.** Players stop complaining.

The discipline that mattered: one resource identified per tool (dashboard → which map → slow log → buffer
sizing), two targeted changes, and a before/after number on each. No guessing.

---

## Troubleshooting — if it didn't work

| Symptom | Likely cause | Fix |
|---|---|---|
| Lowered visibility / raised threads but `.server info` diff didn't move | You **`.reload config`'d** instead of restarting — most performance keys (`MapUpdate.Threads`, visibility, network) are read **at startup only** | Fully **restart the worldserver**. `.reload config` only re-reads a small subset. |
| `innodb_buffer_pool_size` change ignored — `SHOW VARIABLES` still shows the old value | Edited the wrong `my.cnf`, put the key outside `[mysqld]`, or MySQL clamped a too-large value | Find the active file with `mysql --help \| grep -A1 "Default options"`; ensure the key is under `[mysqld]`; check `mysqld.log` for "cannot allocate" and lower the value. |
| Diff is fine (<50 ms) but players still report lag | It's **player ping**, not tick diff — a network/routing problem, not the engine | Check `.server info` first; if diff is low, see [Hosting](#39-hosting). Don't tune the engine for a routing issue. |
| Tick diff spikes **exactly** on the save interval, nowhere else | DB-bound at save time: buffer pool too small or disk too slow for the write burst | Size the buffer pool above the DB size; set `innodb_flush_log_at_trx_commit = 2`; raise `PlayerSaveInterval`. CPU settings won't help this. |
| Console warns "slow update" on **one specific map** every tick | Missing/corrupt **mmaps** for that map — NPCs fail to pathfind every tick | **Regenerate** mmaps for that map with `mmaps_generator`/extractors (see [Engine Setup](#01-engine)). Do **not** disable `MoveMaps.Enable`. |
| Raised `MapUpdate.Threads` to total core count and it got **worse** | Over-threading starved MySQL and the OS of CPU | Set it to `physical_cores - 1`, leaving a core free for MySQL + OS. |
| A custom feature made the realm laggy right after you added it | A script doing per-tick DB work or a heavy per-tick loop, or a custom table with no index | Read the slow log; `EXPLAIN` the query (`type=ALL` = full scan → add an index); move work to a timer/login hook. See the monitor file pattern. |
| Buffer-pool hit ratio stuck below 99% even after sizing it up | Pool still smaller than the working set, or you read the **lifetime** ratio not the recent one | Confirm pool ≥ DB on-disk size (diagnostics SQL #1 & #3); the lifetime ratio recovers slowly after a restart — re-check after an hour of traffic. |
| `.server info` shows the diff but you can't reach it remotely for scripting | SOAP disabled | Enable `SOAP.Enabled = 1` and set `SOAP.Port` in `worldserver.conf`, then use the baseline script over SOAP. |
| MySQL eats all RAM and the OS starts swapping | Buffer pool set too high for a **shared** box (core + DB + web on one machine) | Buffer pool 50–70% of RAM only on a **dedicated** DB box; on a shared 16 GB box leave room for the worldserver and OS (e.g. 6 GB pool, not 11). |

---

## Common mistakes & gotchas

- **`.reload config` is not a restart.** Most performance keys (`MapUpdate.Threads`, all `Visibility.*`,
  `Network.Threads`, vmap/mmap toggles) are read **only at worldserver startup**. Changing them and reloading
  does nothing — you must restart. This is the #1 "my change didn't work."
- **Tuning without a baseline.** If you didn't write down the diff *before* the change, you can't prove the
  change helped. Always capture before/after (the baseline script exists for exactly this).
- **Buffer pool smaller than the database.** If `innodb_buffer_pool_size` is below your DB's on-disk size, part
  of the DB is always on disk and save bursts stutter. Size it from measured data, not a guess.
- **50–70% of RAM on a *shared* box.** That rule is for a **dedicated** DB machine. On a box also running the
  worldserver, the website, and the OS, an oversized pool causes swapping — which is far worse than a smaller pool.
- **Over-threading.** `MapUpdate.Threads = total cores` starves MySQL/OS and can lower throughput. Always leave
  a core free (`physical_cores - 1`).
- **Disabling mmaps to "fix lag."** A slow-map warning usually means *bad* mmaps; the fix is to regenerate them,
  not to turn pathing off (which breaks NPC movement realm-wide).
- **Indexing core tables.** Adding indexes to your **own** custom tables is encouraged; doing it to core tables
  (`creature`, `item_template`, `character_*`) can conflict with the core's next SQL update. Leave core schema alone.
- **AC vs TC key names.** AzerothCore's `MapUpdate.Threads` may be `MapUpdate.ThreadsCount` on TrinityCore, and
  the DB names differ (`acore_*` vs bare `auth`/`characters`/`world`). Trust your own `worldserver.conf.dist`.
- **`innodb_flush_log_at_trx_commit` on the wrong disk profile.** `2` is the right speed/safety trade for most
  realms, but understand it means up to ~1 second of writes can be lost on an OS crash (not a clean MySQL stop).
- **Per-tick scripts hiding in plain sight.** `PLAYER_EVENT_ON_UPDATE` and similar hooks fire for *every player
  every tick*; even a tiny body multiplied by population steals the heartbeat. Throttle with a timer.
- **Counting logical cores, not physical.** On a hyper-threaded CPU, "8 threads" is often 4 physical cores. Set
  `MapUpdate.Threads` from **physical** cores; hyper-threads don't give the loop the headroom you'd expect.
- **Treating ping as tick diff.** Low diff + complaints = network problem. Don't keep lowering visibility to fix
  something the engine isn't causing.

---

## FAQ

**Q: What's a "good" average tick diff? When should I actually act?**
Under 50 ms is healthy with slack. 50–100 ms is fine for most realms (watch during bosses/events). 100–300 ms
means players feel intermittent lag — find the bound resource. Over 300 ms is persistent rubber-banding: act
now, starting with the console slow-map warnings and the slow log.

**Q: More cores or higher GHz — which should I buy first?**
Higher GHz, every time. The world loop's main thread is single-threaded; session handling and the event queue
never parallelize. A 4.5 GHz quad-core out-serves a 2.2 GHz 32-core for one realm. Buy clock speed first, then
add cores so `MapUpdate.Threads` has room.

**Q: How big should `innodb_buffer_pool_size` be?**
Measure your DB's on-disk size (diagnostics SQL #1) and set the pool to comfortably exceed it so the whole DB
lives in RAM. On a **dedicated** DB box, 50–70% of total RAM. On a **shared** box, leave plenty for the
worldserver and OS (e.g. 6 GB of 16 GB). Verify with `SHOW VARIABLES` and aim for a 99.9%+ hit ratio.

**Q: Can I just `.reload config` after editing performance settings?**
No. Performance keys are read at startup. `.reload config` re-reads only a small subset (mostly rates and some
gameplay values), not threading/visibility/network. Restart the worldserver for performance changes to apply.

**Q: My realm lags only during events. Is that a hardware problem?**
Usually no — it's the **visibility/grid scan** going combinatorial when hundreds of players crowd one map.
Lower `Visibility.Distance.Continents` (to ~66) and raise `Visibility.Notify.Period.OnContinents` *before*
spending money. Crowd-driven lag is the cheapest kind to fix.

**Q: Will playerbots help my realm feel alive without killing performance?**
They help atmosphere a lot, but each bot acts like a player **inside the loop** — they're CPU-hungry. Size your
single-core headroom for them and add them gradually while watching `.server info`. See [Modules](#16-modules).

**Q: Is `innodb_flush_log_at_trx_commit = 2` safe for a live realm?**
For most realms, yes. It flushes the redo log once per second instead of on every commit, smoothing save bursts.
The trade is up to ~1 second of committed writes lost on an **OS/power crash** (a clean MySQL shutdown loses
nothing). If your realm can't tolerate that, keep `1` and rely on a bigger buffer pool + faster disk instead.

**Q: Do I need mmaps and vmaps both? Can I drop one to save CPU?**
No. vmaps give line-of-sight and height (so casters don't shoot through walls and units don't float); mmaps give
NPC pathfinding. Disabling either breaks gameplay, and **bad** mmaps cost *more* CPU than good ones because NPCs
retry pathing every tick. Keep both enabled and regenerate, don't disable.

---

## Things to try

- **Run a before/after.** Use [files/34-performance-baseline.sh](files/34-performance-baseline.sh) to snapshot
  `.server info`'s avg diff and the buffer-pool hit ratio during a busy hour, lower
  `Visibility.Distance.Continents` from 90 to 66, restart, snapshot again, and `diff` the two files. Quantify the win.
- **Find a missing index.** Turn on the slow-query log, play for an hour, then read `slow.log`. `EXPLAIN` the
  worst query (diagnostics SQL #5). If it full-scans a custom table, add the index and watch the query vanish
  from the log.
- **Size the buffer pool from data.** Run diagnostics SQL #1 to get your DB's on-disk size, then set
  `innodb_buffer_pool_size` to comfortably exceed it. Re-check the hit ratio (SQL #3) — aim for 99.9%+.
- **Catch a slow map.** Set `MapUpdateTime = 100`, run the [watch-diff script](files/34-performance-watch-diff.sh),
  and trigger an event. The console names the map that blows the budget — then check *its* mmaps.
- **Stress-test with bots.** Add a playerbot module ([Modules](#16-modules)), spawn 100 bots in one zone, and
  watch which resource caps first in `htop` and `.server info`. That's your real bottleneck under load.
- **Deliberately misbehave, then fix it.** Write an Eluna script that queries the DB every tick, watch the
  diff climb, then refactor it to a 60 s timer using the monitor file as a template. Feel the difference.

📸 *Screenshot slot: `htop` (or Task Manager) during a busy event showing one core pinned vs others idle —
the visual proof of the single-threaded loop → save as assets/shots/34-performance-2.png*

---

## AzerothCore vs TrinityCore — what differs

- **Config keys:** the *concepts* (MapUpdate.Threads, visibility, save interval, vmaps/mmaps) are identical;
  exact key names, defaults, and the threading/worker-thread layout differ. **Always trust your own
  `worldserver.conf.dist` comments** over any list, including this one.
- **Threading model:** TrinityCore exposes a broader thread-pool / worker-thread configuration than
  AzerothCore in some builds. Read the `.dist` to see what your build offers.
- **DB names:** AzerothCore defaults to `acore_auth` / `acore_characters` / `acore_world`; TrinityCore uses
  `auth` / `characters` / `world`. Adjust the diagnostic SQL's schema names accordingly.
- **Save staggering:** AzerothCore staggers periodic player saves out of the box; behaviour around the save
  interval can feel different between cores.

Exact differences worth knowing:

| Topic | AzerothCore | TrinityCore |
|---|---|---|
| Map-update thread key | `MapUpdate.Threads` | `MapUpdate.Threads` **or** `MapUpdate.ThreadsCount` (build-dependent) |
| World DB name | `acore_world` | `world` |
| Characters DB name | `acore_characters` | `characters` |
| Auth DB name | `acore_auth` | `auth` |
| Async DB writer threads | mostly internal/automatic | exposes `Updater.WorldThreadCount` / `Updater.CharThreadCount` in some builds |
| Save staggering | on by default | varies by build; check the `.dist` |
| Console for `.server info` diff | identical command | identical command |
| Restart helper | `acore.sh` (Docker) or service unit | service unit / your own script |

> 💡 **The one rule:** the *concepts* are identical across cores — single-threaded loop, four bound resources,
> buffer pool, visibility, mmaps. Only the **spellings and DB names** differ. When in doubt, your own
> `worldserver.conf.dist` (and `auth`/`characters`/`world` connection strings in `worldserver.conf`) are the
> ground truth, not any list — including this one. See [Server Config & Rates](#30-server-config) for the
> full file layout and [Backups](#32-backups) for keeping those big save-heavy tables trim.

---

## Your performance checklist

- [ ] Baseline captured: `.server info` avg diff during a busy hour, **before** any change
- [ ] `MapUpdate.Threads` set to `physical_cores - 1` (a core left free for MySQL + OS)
- [ ] `Network.Threads` raised on a busy realm; idle sockets dropped (`SocketTimeOutTime` + `CloseIdleConnections`)
- [ ] `Visibility.Distance.Continents` lowered if capitals lag during events
- [ ] vmaps **and** mmaps enabled; any slow-map warning chased to **bad mmaps**, then regenerated (not disabled)
- [ ] `innodb_buffer_pool_size` set from measured DB size; verified applied; hit ratio ≥ 99.9%
- [ ] Custom-table queries `EXPLAIN`-checked and indexed; **core tables left alone**
- [ ] Slow-query log read; the worst offenders fixed
- [ ] `PlayerSaveInterval` sane (≈5 min); save-time spikes confirmed gone after buffer-pool sizing
- [ ] No script does per-tick DB work or per-tick heavy loops; timers clean themselves up
- [ ] SmartAI used for simple combat instead of equivalent Lua
- [ ] Hardware: fast single-core CPU, enough RAM for DB + maps cache, SSD/NVMe disk
- [ ] After each change: re-ran `.server info` and confirmed the diff actually dropped (measured, not assumed)

---

## ✅ You learned

- The 3.3.5 server's **single-threaded world loop**, the tick budget, and the **four bound resources**
  (CPU single-core, MySQL/InnoDB, RAM, disk).
- **How to measure** — `.server info`'s avg diff, the worldserver slow-map warnings, the MySQL slow-query log,
  `SHOW ENGINE INNODB STATUS`, `htop`/`iotop`, and the diagnostic SQL — so you fix the *actual* slow thing.
- The **full CPU lever set**: `MapUpdate.Threads`, `Network.Threads`, visibility/grid distance, and the
  vmaps/mmaps correctness-vs-cost trade-off (including the mmaps CPU-sink trap).
- **MySQL tuning** as the biggest easy win: sizing `innodb_buffer_pool_size`, flush/IO settings, indexes,
  table hygiene, and save cadence.
- **Performant scripting** (no per-tick work, throttled timers, SmartAI over Lua for simple AI), the
  **hardware** that helps, and **when** to scale out — always on measured evidence.

Next: [Localization](#35-localization) — start of the polish module.
