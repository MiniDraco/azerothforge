<!-- pass2-complete -->
# Backups & Disaster Recovery

> **The one idea:** there are two kinds of data on your realm — the data you **author** (content) and the
> data your **players generate** (characters, accounts). Git the first; dump the second. The day a disk dies,
> a migration goes wrong, or a hacked GM nukes a table, the only thing standing between you and *"the server
> is gone"* is a backup you took **before** it happened — and that you have **already proven you can restore**.

![Two backup flows for a WoW realm: the live databases are dumped on a schedule into a retention store and restore-tested, while the authored content source is committed to git and can rebuild the world DB from scratch](assets/32-backups.svg)

This is the unglamorous lesson nobody does until the night they wish they had. It is also the single highest
return on five minutes of effort in this entire course. The goal here is the same as everywhere else: teach
you **everything** about backing up a 3.3.5a realm — every database, every `mysqldump` flag worth knowing,
every retention pattern, every scheduling mechanism, and the restore discipline that turns a pile of `.sql.gz`
files into an actual safety net. Read [Engine Setup](#01-engine) for where the cores and DBs live, and pair
this with [Security](#33-security) — a backup is your last line of defense when every other layer fails.

> 💡 **Do this first, not last.** Set up the nightly dump on day one, while your realm is empty and a mistake
> costs nothing. Backup tooling you build *before* you have players is tooling you trust *when* you have them.

---

## The mental model: reproducible vs. irreplaceable

Every file on your server falls into one of two buckets, and the bucket decides how you protect it.

| Bucket | What's in it | Can you recreate it? | How you protect it |
|---|---|---|---|
| **Irreplaceable** | `characters` DB (levels, gold, items, mail, achievements, guilds), `auth` DB (accounts, passwords, bans) | **No.** A player's 200 hours are gone forever. | **Database dumps**, often, off-machine, restore-tested |
| **Reproducible** | `world` DB content you authored, custom DBC, Lua, C++ modules, configs | **Yes** — if you kept the source. | **Git** every change; the world DB rebuilds from your SQL |
| **Re-downloadable** | extracted client `data/` (maps, vmaps, mmaps, dbc), the WoW client itself | **Yes** — re-extract from the client. | Don't back up; just keep the client + extractor |

The whole strategy flows from this table. The `characters` DB is the crown jewel — lose it and players quit.
The `world` DB *feels* important but is just the rendered output of SQL you (hopefully) wrote down; if you've
been version-controlling your content, you can rebuild it from an empty database in minutes. And the multi-GB
`data/` folder is a waste of backup space — it's a deterministic extraction from the client you already own.

> ⚠️ **The trap:** editing `world` content *live* (with `.npc add`, HeidiSQL, or a GM tool) and never writing
> it down. Now your "reproducible" data is secretly irreplaceable. Either author content as `.sql` in git
> ([Items](#03-item), [Custom Creature](#04-creature)), or periodically **export it back out** —
> see `files/32-backups-export-content.sh` below.

---

## The databases — what each one holds and how often to dump it

3.3.5a cores ship **three** databases. AzerothCore names them `acore_auth`, `acore_characters`, `acore_world`;
TrinityCore defaults to plain `auth`, `characters`, `world`. (If you run the Eluna DB module or certain other
modules, you may have a fourth, e.g. `acore_eluna`.)

| Database | Holds | Cadence | Notes |
|---|---|---|---|
| **characters** | character data, inventory, mail, guilds, auction house, achievements, arena/BG stats, pets, instances | **nightly (or more)** | THE irreplaceable one. If you back up only one thing, back up this. |
| **auth** | account credentials (SRP6-hashed), realmlist, account/IP bans, account access (GM levels), gmtickets in some cores | **daily** | Losing it means everyone re-registers and all bans vanish. |
| **world** | creatures, items, quests, gameobjects, loot, SmartAI, vendor lists, gossip, spawns | **before each content change** | Reproducible from your git'd SQL — but dump it too if you edit live. |
| **eluna / module DBs** | per-module state (e.g. Eluna persistence, transmog collections, custom currencies) | with the others | Easy to forget — module data is often player-facing and irreplaceable. |
| **hotfixes / dbc** (some setups) | runtime DBC overrides | with world | Only if your setup uses a DB-backed DBC/hotfix layer. |

> 💡 **High-population realms:** "nightly" for `characters` may not be enough. A crash at 11 PM loses a whole
> evening of progress. Add a midday dump, or look at MySQL **binary logging** (below) for point-in-time
> recovery so you can roll forward to seconds before the incident, not just to last night.

📸 *Screenshot slot: HeidiSQL connected to the realm showing the three databases (acore_auth / acore_characters / acore_world) in the left tree → save as assets/shots/32-backups-1.png*

---

## `mysqldump` — the workhorse, flag by flag

`mysqldump` ships with MySQL/MariaDB and writes a `.sql` text file of `CREATE TABLE` + `INSERT` statements
that fully rebuild a database. It is the backbone of every backup script in this lesson. Here is the **full
menu** of flags that matter for a live game DB, each with why you'd use it:

| Flag | What it does | Why / example |
|---|---|---|
| `--single-transaction` | takes a consistent InnoDB snapshot **without locking tables** | **Essential.** Lets you dump `characters` while players are online — no freeze, no kicked sessions. |
| `--quick` | streams rows instead of buffering the whole table in RAM | Big realms; avoids the dump OOM-ing the box. |
| `--databases db1 db2` | include `CREATE DATABASE`/`USE` so the dump is self-contained | Restore recreates the DB; great for a one-file "everything" dump. |
| `--no-create-info` | dump **data only**, no `CREATE TABLE` | Exporting content rows to apply onto an existing schema (content snapshots). |
| `--no-data` | dump **schema only** | Capture the table structure for diffing after a core update. |
| `--where="<cond>"` | dump only matching rows | Export just your custom ID range, e.g. `entry >= 600000`. |
| `--routines` | include stored procedures & functions | Some modules add them; without this they vanish on restore. |
| `--events` | include scheduled MySQL events | Same — module schedulers live here. |
| `--triggers` | include triggers (on by default, but be explicit) | Cores/modules use triggers; losing them silently breaks logic. |
| `--hex-blob` | write binary columns as hex | Safe export of blob fields (some addon/module tables) — no corruption. |
| `--default-character-set=utf8mb4` | force charset | Prevents mojibake in character/guild names with special glyphs. |
| `--skip-extended-insert` | one `INSERT` per row | **Readable, git-friendly diffs** for content SQL. (Slower/bigger — don't use on full dumps.) |
| `--complete-insert` | name every column in each `INSERT` | Survives column reordering after a core update; pairs with the above for content. |
| `--add-drop-table` | `DROP TABLE` before each `CREATE` (default) | Clean re-import over an existing DB. |
| `--lock-tables=false` | don't lock (implied by `--single-transaction`) | Belt-and-suspenders for InnoDB-only schemas. |
| `--max-allowed-packet=512M` | raise packet size for huge rows | Avoids "packet too large" on big blob/auction rows. |
| `--result-file=out.sql` | write to a file (Windows-safe) | On Windows, `>` redirection can corrupt encoding; this doesn't. |
| `--compress` | compress the **client↔server** transfer | Helps only when dumping over a network connection. |
| `--set-gtid-purged=OFF` | omit GTID state from the dump (MySQL 5.7+/8) | Restoring a dump with GTID info into a fresh server throws errors; turn it off for portable dumps. (MariaDB ignores it.) |
| `--column-statistics=0` | skip the MySQL 8 client's histogram query | A MySQL-8 `mysqldump` against MariaDB errors with "Unknown table column_statistics" — disable it. |
| `--order-by-primary` | dump rows in PK order | Deterministic output → smaller, cleaner git diffs for content SQL. |
| `--tab=DIR` | split into per-table `.sql` + `.txt` (server-side `SELECT INTO OUTFILE`) | Parallel-restorable per-table files; needs `FILE` priv + server-local dir. Niche but fast for huge tables. |
| `--ignore-table=db.tbl` | exclude a table | Skip giant, regenerable logs (e.g. `world.logs`, `characters.log_*`) to shrink the dump. |
| `--flush-logs` | rotate the binlog at dump time | Pairs with point-in-time recovery: the new binlog starts exactly at the dump's consistent point. |
| `--master-data=2` | write the binlog file+position as a comment | Records the exact recovery start point for `mysqlbinlog` roll-forward. |
| `--dump-date` | stamp the dump time in the file footer (default on) | The footer `-- Dump completed on ...` is your truncation check — confirm it's present. |
| `--verbose` | progress to stderr | See which table is dumping; useful in a long manual dump. |
| `--defaults-file=FILE` | read credentials/options from a file | The right way to pass user+password without `-p` on the command line. |
| `-u user -p` | credentials | Prefer a credentials file (`--defaults-file`) so passwords don't hit shell history — see below. |

A minimal, correct nightly dump of the irreplaceable DB:

```bash
mysqldump -u backup --single-transaction --quick \
  --routines --events --triggers --hex-blob \
  --default-character-set=utf8mb4 acore_characters | gzip -c > characters_$(date +%F).sql.gz
```

> 💡 **Always `--single-transaction`.** Without it, `mysqldump` locks tables to stay consistent, which freezes
> the live realm for the length of the dump. With it, InnoDB gives you a consistent snapshot and nobody
> notices. (Caveat: `--single-transaction` is only consistent for **InnoDB**; the cores are InnoDB, so you're
> fine. A stray MyISAM table from an old module would not be snapshot-consistent.)

> ⚠️ **Never put the password on the command line** (`-pHunter2`). It shows up in `ps`, in your shell history,
> and in process listings any logged-in user can read. Use a `my.cnf` credentials file
> (`files/32-backups-my.cnf`) with `chmod 600`, and run with `--defaults-file=...` and **no** `-p`.

The complete, commented, schedulable scripts:

- **Linux/macOS:** [files/32-backups-mysqldump.sh](files/32-backups-mysqldump.sh) — dumps all three DBs, gzips, sanity-checks size, prunes old dailies.
- **Windows:** [files/32-backups-backup.ps1](files/32-backups-backup.ps1) — same logic in PowerShell, zips the set, prunes by date.
- **Credentials:** [files/32-backups-my.cnf](files/32-backups-my.cnf) — keep your password out of history.

---

## Compression, encryption & integrity

Dumps are highly compressible plain text. A 2 GB `characters` dump often shrinks to 150–300 MB gzipped.

| Technique | How | Why / example |
|---|---|---|
| **gzip** | `mysqldump ... | gzip -c > x.sql.gz` | 5–10× smaller; restore with `gunzip -c x.sql.gz | mysql ...`. Default choice. |
| **zstd** | `... | zstd -o x.sql.zst` | Faster + better ratio than gzip; great for big realms (`apt install zstd`). |
| **Windows zip** | `Compress-Archive` | Built-in; the PS1 script uses it. |
| **Encryption (gpg)** | `... | gzip | gpg -c > x.sql.gz.gpg` | Player credentials are sensitive — encrypt before it leaves your box. |
| **rclone crypt remote** | encrypt at the off-site layer | Encrypts everything pushed to cloud automatically. |
| **Checksum** | `sha256sum x.sql.gz > x.sha256` | Detect silent bit-rot; verify before trusting an old backup. |

> ⚠️ **Backups are a data-protection liability too.** A dump of your `auth` DB contains every account's
> (hashed) password and email. Treat backup files with the **same** access controls as the live DB: restricted
> folder permissions, encrypted off-site, never in a public git repo. See [Security](#33-security) and the
> publish policy in [Packaging & Releasing](#18-packaging).

---

## Scheduling — make it happen without you

A manual backup is a backup that stops the week you get busy. Automate it.

| Platform | Mechanism | How |
|---|---|---|
| **Linux/macOS** | `cron` | `crontab -e`, add the lines from [files/32-backups-crontab.txt](files/32-backups-crontab.txt). |
| **Linux (modern)** | `systemd` timer | A `.timer` + `.service` unit; survives reboots cleanly, logs to journald. |
| **Windows** | Task Scheduler | Import [files/32-backups-taskscheduler.xml](files/32-backups-taskscheduler.xml) or use the GUI. |
| **Any** | a server-watchdog tool | Some hosting panels (Pterodactyl, etc.) have built-in scheduled tasks. |

The cron file schedules three things: a **nightly dump** at 3 AM, a **weekly off-site copy** Sunday at 4 AM,
and a **monthly restore-test** on the 1st — because a schedule that never proves itself is just hope on a timer.

| crontab field | Meaning | Example value |
|---|---|---|
| 1 | minute (0–59) | `0` |
| 2 | hour (0–23) | `3` (3 AM, low pop) |
| 3 | day of month (1–31) | `*` (every day) |
| 4 | month (1–12) | `*` |
| 5 | day of week (0–7, 0/7=Sun) | `0` (Sundays) for weekly jobs |

> 💡 **Pick a low-population window.** 3–5 AM server-time. Even with `--single-transaction` the dump uses
> disk and CPU; do it when the realm is quiet. Check your peak hours in [Performance & Scaling](#34-performance).

> ⚠️ **cron has a minimal environment.** It does **not** load your login shell's `$PATH`. Use **absolute
> paths** to `mysqldump`, your script, and output dirs, and always test the script by hand first. Redirect
> `>> log 2>&1` so a 3 AM failure leaves a trace instead of vanishing silently.

📸 *Screenshot slot: Windows Task Scheduler showing the imported "WoW DB Backup" task with its 03:00 daily trigger and "Run whether user is logged on or not" → save as assets/shots/32-backups-2.png*

---

## Retention — the 3-2-1 rule and pruning

One backup is barely better than none. You want a *ladder* of backups so you can recover from "yesterday's
mistake" **and** "the corruption we didn't notice for three weeks."

> **3-2-1:** keep **3** copies of your data, on **2** different media, with **1** copy off-site.

A practical retention ladder for a private realm:

| Tier | Keep | Why / example |
|---|---|---|
| **Daily** | last **7** days | Recover from a recent bad SQL or rollback. The common case. |
| **Weekly** | last **4** weeks | Catch slow corruption / a bug that crept in mid-week. |
| **Monthly** | last **6–12** months | Long-tail: a duped item discovered months later; legal/dispute records. |
| **Off-site** | a synced mirror of the above | The disk/box itself failing, ransomware, fire, a hacked host. |

The dump scripts prune dailies automatically with `find ... -mtime +7 -delete` (Linux) / `LastWriteTime`
filtering (Windows). For the weekly/monthly tiers, either copy one daily into a `weekly/`/`monthly/` folder on
the matching day, or let your off-site tool (below) keep versioned history.

> ⚠️ **Off-site is the part everyone skips, and the part that saves you.** A backup on the same disk as the
> live DB dies *with* the disk. A backup on the same machine dies with the machine (or the ransomware). The
> off-site copy is the one that turns a catastrophe into an inconvenience. Use
> [files/32-backups-offsite-rclone.sh](files/32-backups-offsite-rclone.sh) to push to S3 / Backblaze B2 /
> Google Drive / a NAS / an SFTP box with one config.

---

## Restore discipline — *a backup you've never restored is not a backup*

This is the rule that separates real ops from theater. Untested backups fail in the worst ways: truncated
dumps, missing tables, charset corruption, a `--where` that silently matched nothing. You find out **during
the disaster** — exactly when you can't afford to.

**The restore test** (run monthly, automated): restore the latest dump into a **throwaway scratch database**,
count a few tables, confirm `characters` actually has rows, then drop the scratch DB. It never touches live.

```bash
# proves the dump is good without risking production
./32-backups-restore.sh /srv/backups/wow/daily/acore_characters_2026-06-06_0300.sql.gz
```

Script: [files/32-backups-restore.sh](files/32-backups-restore.sh) — creates a unique scratch DB, restores,
runs sanity counts, and drops it on exit.

**Restoring for real** (during an actual disaster):

| Step | Command / action | Why |
|---|---|---|
| 1 | **Stop** `worldserver` + `authserver` | Never restore under a live, writing server — you'll get a torn DB. |
| 2 | (fresh box) `CREATE DATABASE acore_characters CHARSET utf8mb4;` | The dump's data needs a home. |
| 3 | `gunzip -c characters_DATE.sql.gz | mysql -u root acore_characters` | Replays the dump into the DB. |
| 4 | Repeat for `auth`, `world` (or rebuild `world` from git) | Restore irreplaceable, *rebuild* reproducible. |
| 5 | Start servers, log in, **verify a known character** | The only proof that matters: a real char is back. |

> 💡 **Time your restore.** Knowing a full `characters` restore takes, say, 12 minutes turns a panic into a
> plan you can announce to players ("back in ~15"). Measure it during a restore-test.

> ⚠️ **Restore into the *right* DB.** The dumps in this kit target a named database. If you `mysql -u root`
> without specifying a DB on a data-only dump, rows can land nowhere or in the wrong schema. Always name the
> target DB explicitly.

---

## Worked example: from a dead disk to a logged-in character

Let's run the whole thing end to end, the way it actually happens. Scenario: it's a Friday night, your realm
**Cheekybugger** has ~40 online, and at 03:14 the drive holding the MySQL data files throws read errors and the
box won't boot. You have nightly gzipped dumps on a Backblaze B2 bucket and your world content in a GitHub repo.
Here is every command, in order, on a fresh spare box, with the result you should see at each step.

**0 — Get a clean box with the same stack.** Install MariaDB 10.6 + your core build ([Engine Setup](#01-engine)).
Confirm MySQL is up:

```bash
sudo systemctl status mariadb        # → active (running)
mysql --version                      # → mysql  Ver 15.1 Distrib 10.6.x-MariaDB
```

**1 — Pull the off-site dumps down.** (rclone remote already configured per
[files/32-backups-offsite-rclone.sh](files/32-backups-offsite-rclone.sh).)

```bash
mkdir -p /srv/backups/wow/daily && cd /srv/backups/wow/daily
rclone copy b2-wow-crypt:wow/daily . --include "*_$(date -d yesterday +%F)_*.sql.gz" -P
ls -lh
# → acore_auth_2026-06-05_0300.sql.gz        2.1M
# → acore_characters_2026-06-05_0300.sql.gz  148M
# → acore_world_2026-06-05_0300.sql.gz       9.4M
```

**2 — Verify integrity BEFORE trusting them.** A truncated download is worse than no backup.

```bash
sha256sum -c acore_characters_2026-06-05_0300.sql.gz.sha256   # → OK
gunzip -t acore_characters_2026-06-05_0300.sql.gz            # silence = valid gzip
```

If `gunzip -t` complains "unexpected end of file", the dump was truncated — go back one day and use the
previous good copy. This is exactly the failure the monthly restore-test exists to catch *early*.

**3 — Decrypt if you encrypted off-site** (the `auth` dump holds hashed passwords + emails):

```bash
gpg -d acore_auth_2026-06-05_0300.sql.gz.gpg > acore_auth_2026-06-05_0300.sql.gz   # prompts passphrase
```

**4 — Recreate the empty databases** with the correct charset (utf8mb4, or guild/char names with special
glyphs come back as `????`):

```bash
mysql -u root -p -e "CREATE DATABASE acore_auth       CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
                     CREATE DATABASE acore_characters CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
                     CREATE DATABASE acore_world      CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;"
```

**5 — Restore the IRREPLACEABLE dumps** (characters + auth), timing the big one:

```bash
time gunzip -c acore_characters_2026-06-05_0300.sql.gz | mysql -u root -p acore_characters
# → real  9m41s     ← write this number down; it's your "back in ~10 min" promise to players
gunzip -c acore_auth_2026-06-05_0300.sql.gz | mysql -u root -p acore_auth
```

**6 — REBUILD the reproducible world DB from git**, not from the dump (the dump may lag your latest content;
git is the source of truth):

```bash
cd /srv && git clone git@github.com:cheeky/realm-content.git
mysql -u root -p acore_world < /srv/realm-content/sql/world/_load_all.sql
# AzerothCore alternative: ./acore.sh db-assembler  /  ./dbimport rebuilds base world from the repo,
# then your module's sql/ folder auto-applies your custom rows on next worldserver start.
```

**7 — Point the core at the new DBs.** Edit `worldserver.conf` / `authserver.conf` `*DatabaseInfo` lines to the
new host, and fix the realm IP in `auth`:

```sql
UPDATE acore_auth.realmlist SET address = '203.0.113.20' WHERE id = 1;   -- the new box's IP
```

**8 — Prove it.** Start the cores and verify a *known* character — the only proof that counts:

```bash
./worldserver &   ./authserver &
mysql -u root -p -N -e "SELECT name,level FROM acore_characters.characters WHERE name='Cheekymage';"
# → Cheekymage   80
```

Log that character in, check its bags and gold, confirm an item from your custom range loads. If it does, the
realm is back. Total wall-clock from blank box to logged-in: measure it once in a drill so the real one is a
plan, not a panic. The full automated version of steps 1–8 is
[files/32-backups-disaster-drill.sh](files/32-backups-disaster-drill.sh) — run it on a spare box *today*.

> 💡 **Why rebuild `world` from git instead of restoring its dump?** Because you may have pushed content at
> 02:50 that the 03:00 dump caught but a *botched* migration also touched. Git lets you rebuild to a known-good
> commit. The dump is the fallback if your git repo is incomplete — which is why the export step below matters.

---

## Version control your content (git)

Your `world` content should not live *only* in the live database. The day you want to undo a bad change, see
who edited what, or rebuild from scratch, git is the answer.

**What to commit** (the reproducible bucket):

| Content | Path example | From which lesson |
|---|---|---|
| Custom creatures + spawns | `sql/world/creature_template.sql` | [Custom Creature](#04-creature) |
| Custom items | `sql/world/item_template.sql` | [Items](#03-item) |
| Quests / questlines | `sql/world/quest_template.sql` | [Story & Quests](#06-story) |
| Vendors & loot | `sql/world/loot.sql` | [Vendors & Loot](#07-vendors-loot) |
| SmartAI scripts | `sql/world/smart_scripts.sql` | [SmartAI](#08-smartai) |
| Custom spells | `sql/world/spells.sql` | [Spells](#09-spells) |
| Lua scripts | `lua/*.lua` | [Eluna Scripting](#05-lua) |
| C++ modules | `src/mod-*/...` | [C++ Core Mods](#20-cpp) |
| Config **templates** | `*.conf.dist` (never the live `.conf` with passwords) | [Server Config & Rates](#30-server-config) |
| Editable DBC working copies | `dbc-source/...` | the DBC lessons |

**What NOT to commit:** live DB dumps, `*.conf` files containing passwords, secrets, the multi-GB extracted
client `data/`, build artifacts, the client itself. Use the ready-made
[files/32-backups-gitignore.txt](files/32-backups-gitignore.txt) (rename to `.gitignore`).

```bash
# one-time
git init && git add . && git commit -m "initial content: realm world data"
git remote add origin git@github.com:you/your-realm-content.git && git push -u origin main

# every change after
git add sql/world/creature_template.sql
git commit -m "add Cheeky Dire Wolf (entry 600042) + drop table"
git push
```

> 💡 **Commit messages are your changelog.** "add Cheeky Dire Wolf + questline" beats "stuff" when you're
> hunting the change that broke loot three weeks ago. Use `--skip-extended-insert --complete-insert` when
> exporting content SQL so diffs are one-row-per-line and actually readable.

If you've been editing live and never wrote it down, pull your custom rows back into git with
[files/32-backups-export-content.sh](files/32-backups-export-content.sh) — it dumps only your reserved ID
range (e.g. `entry >= 600000`) per table, data-only, git-friendly formatting.

> 💡 **AzerothCore vs TrinityCore:** AzerothCore's whole world DB is itself built from versioned SQL in its
> repo, and the recommended pattern is a **module** with an `sql/` folder that auto-applies on startup — your
> content is *already* git-shaped. TrinityCore distributes `TDB` full-world snapshots and applies updates via
> the `sql/updates` + `sql/custom` folders; keep your custom SQL under `sql/custom` and git that. Either way:
> author content as SQL, commit it, and the world DB becomes disposable.

The two cores differ in enough small ways that a script copied blind from one will quietly misbehave on the
other. The exact differences that matter for backup & restore:

| Concern | AzerothCore | TrinityCore |
|---|---|---|
| **DB names (default)** | `acore_auth`, `acore_characters`, `acore_world` | `auth`, `characters`, `world` |
| **Base-world source** | repo SQL assembled at build/import time | downloadable **TDB** full snapshot (e.g. `TDB_full_335.xxx`) |
| **Rebuild-world command** | `./acore.sh db-assembler` or the `dbimport` binary | import the TDB `.sql`, then worldserver auto-applies `sql/updates` |
| **Custom content location** | a **module**'s `sql/` folder, auto-applied on worldserver start | `sql/custom/` (manually applied / git'd), survives base re-import |
| **World version sentinel** | `version_db_world` (worldserver refuses to start on mismatch) | `version` / `updates` tables; worldserver applies pending updates |
| **Updates auto-apply** | `Updates.EnableDatabases` / `Updates.AutoSetup` in `worldserver.conf` | `Updates.EnableDatabases` bitmask + `Updates.AutoSetup` in `worldserver.conf` |
| **Module DBs** | e.g. `acore_eluna`, mod-transmog tables (often inside `acore_characters`) | Eluna/module tables, varies by build |
| **Config files** | `*.conf` from `*.conf.dist` (`worldserver.conf`, `authserver.conf`) | same naming; same `*DatabaseInfo` keys to repoint after restore |

> 💡 **Make your scripts core-agnostic.** Put `DB_PREFIX="acore"` (or empty for TC) at the top and build names
> from it — exactly what [files/32-backups-disaster-drill.sh](files/32-backups-disaster-drill.sh) does. One
> variable, both cores. See [Server Config & Rates](#30-server-config) for the `Updates.*` keys and
> [Modules](#16-modules) for the module `sql/` auto-apply pattern that makes AzerothCore content self-rebuilding.

---

## Point-in-time recovery (advanced): binary logs

Nightly dumps lose everything since the last dump. For a busy realm, MySQL **binary logging** records every
write, so you can replay from last night's dump up to *seconds* before the incident.

| Setting (`my.cnf`) | Does | Why / example |
|---|---|---|
| `log_bin = mysql-bin` | enable binary logging | The foundation of point-in-time recovery. |
| `binlog_format = ROW` | log actual row changes | Most reliable for replay; safe default. |
| `expire_logs_days = 14` | auto-purge old binlogs | Keep ~2 weeks; binlogs grow fast. |
| `max_binlog_size = 256M` | rotate binlog files | Manageable chunks. |
| `mysqlbinlog` (tool) | replay binlogs onto a restore | `mysqlbinlog --stop-datetime="..." | mysql ...` rolls forward to a point in time. |

Recovery flow: restore last night's dump → `mysqlbinlog` replay the binlogs from the dump's timestamp up to
just before the bad event → you've lost seconds, not a day.

> ⚠️ Binlogs live on the **same disk** by default — that doesn't protect against disk failure. Ship them
> off-site too, and remember they also contain sensitive writes.

---

## Troubleshooting — if it didn't work

When a backup or restore goes wrong it usually fails in one of these specific ways. Find the symptom, apply the fix.

| Symptom | Likely cause | Fix |
|---|---|---|
| `mysqldump: Got error: 1045 Access denied` | wrong user/pass, or `-p` flag with no password reading from a non-tty (cron) | Use `--defaults-file=files/32-backups-my.cnf` (chmod 600). Grant the backup user: `GRANT SELECT, LOCK TABLES, SHOW VIEW, EVENT, TRIGGER ON acore_*.* TO 'backup'@'localhost';` |
| Dump file is **0 bytes** or only a few KB | shell `>` redirected stderr into the file, or the DB name was wrong/empty | Use `--result-file=out.sql` (not `>`), and check the dump ends with `-- Dump completed`. A valid dump's last lines say so. |
| `gunzip: unexpected end of file` on restore | the dump was truncated (disk full mid-dump, or interrupted off-site copy) | The script must check size **after** dumping and fail loud. Re-pull from off-site; `sha256sum -c` the copy. Go back one day if needed. |
| Restore floods with `ERROR 1064 ... near '\'` / mojibake names | charset mismatch — dumped without `--default-character-set=utf8mb4` or restored into a latin1 DB | Always dump with `--default-character-set=utf8mb4` and `CREATE DATABASE ... CHARACTER SET utf8mb4`. |
| `ERROR 1153: Got a packet bigger than 'max_allowed_packet'` on restore | a huge row (auction/mail blob) exceeds the *server's* limit | Restore with `mysql --max-allowed-packet=512M`, and set `max_allowed_packet=512M` in the server `[mysqld]` too. |
| Restore works but `--single-transaction` dump was **inconsistent** (rows from mid-transaction) | a stray **MyISAM** table from an old module — InnoDB snapshot doesn't cover it | `SELECT table_name,engine FROM information_schema.tables WHERE engine='MyISAM';` then `ALTER TABLE x ENGINE=InnoDB;` so the snapshot is whole. |
| cron job produces nothing at 3 AM but the script works by hand | cron's minimal `$PATH` can't find `mysqldump`/`gzip` | Use absolute paths in the script; add `2>&1 >> /var/log/wow-backup.log`; test with `* * * * *` once. |
| `world` rows missing after a "rebuild from git" | content was edited live (`.npc add`, HeidiSQL) and never exported back to git | Run [files/32-backups-export-content.sh](files/32-backups-export-content.sh) to pull your custom-ID range into git; restore `world` from its dump this time. |
| Restored characters log in **naked / itemless** | only `characters` was restored; `world` `item_template` is empty or mismatched | Items resolve against `world.item_template` at load — restore/rebuild `world` to the *same* content version the characters expect. |
| AzerothCore worldserver won't start after restore: "world database version mismatch" | the `version_db_world` row doesn't match the core build | Restore a `world` dump from the matching build, or re-run `dbimport`/`acore.sh db-assembler` against the same revision. |
| Restore is glacially slow (hours for `characters`) | default per-statement commits + index rebuilds | Restore inside `SET autocommit=0; SET unique_checks=0; SET foreign_key_checks=0;` ... `COMMIT;`, or use `mariabackup` physical restore for huge DBs. |
| `mysqlbinlog` replay re-applies the *bad* event too | you replayed past the incident timestamp | Use `--stop-datetime="2026-06-05 03:13:00"` (a second *before* the bad write); confirm the event position with `SHOW BINLOG EVENTS`. |

---

## Common mistakes & gotchas

- **Restoring `characters` without `world` (or with the wrong `world`).** Characters store item *entries*, not
  item data — bags, gear, and mail resolve against `world.item_template` at load. Restore a `characters` dump
  against an empty or mismatched `world` and players log in naked or get items deleted. Always restore/rebuild
  `world` to the matching content version.
- **`--single-transaction` is only consistent for InnoDB.** The cores are InnoDB, but a careless module can add
  a MyISAM table. That table is **not** in the snapshot, so it can be torn. Audit engines (see Troubleshooting)
  and convert stragglers to InnoDB.
- **Editing world content live and never writing it down.** `.npc add`, gossip tweaks in HeidiSQL, a quick
  `UPDATE` — your "reproducible" data silently becomes irreplaceable. Either author as SQL in git
  ([Items](#03-item), [Custom Creature](#04-creature), [Story & Quests](#06-story)) or export your custom-ID
  range regularly.
- **AC vs TC database names.** Scripts hard-coded to `acore_characters` silently dump nothing on a TrinityCore
  box (plain `characters`). Parameterize the DB prefix — the drill script does.
- **Off-site is the step everyone skips.** A dump on the same disk dies with the disk; on the same box, with
  the ransomware. Without an off-site copy you don't have a backup, you have a *second copy that fails together.*
- **Committing secrets to git.** A live `worldserver.conf` has the DB password; an `auth` dump has hashed
  passwords + emails. Use [files/32-backups-gitignore.txt](files/32-backups-gitignore.txt) and never push these
  to a public repo (see [Security](#33-security), [Packaging & Releasing](#18-packaging)).
- **`reload` vs `restart` after a world change.** Many world tables apply with `.reload <table>` in-game (no
  downtime); core/structural changes need a worldserver restart. A backup ritual that *restarts* for every
  reloadable change causes needless downtime — know which is which ([Server Config & Rates](#30-server-config)).
- **Trusting a backup you've never restored.** Truncated dumps, missing `--routines`, a `--where` that matched
  zero rows — all look fine until restore day. The monthly scratch-DB restore-test is non-negotiable.
- **Forgetting module/Eluna DBs.** Transmog collections, custom currencies, and Eluna persistence are
  player-facing and irreplaceable, but live in a *fourth* DB people forget to add to the dump list.
- **Restoring under a live server.** A writing worldserver during a restore = a torn DB. Stop both cores first.
- **`expire_logs_days` purges binlogs you needed.** If your only point-in-time chain is binlogs and they expire
  in 14 days, a problem discovered on day 20 can't be rolled back. Ship binlogs off-site too.

---

## FAQ

**Q: Can I run `mysqldump` while the realm is online, or do I have to take it down for maintenance?**
A: Online is fine — *if* you use `--single-transaction`. It gives InnoDB a consistent point-in-time snapshot
without locking tables, so the 40 players online never notice. The dump in this lesson is built for live use.
The only caveat is non-InnoDB tables (rare; see gotchas).

**Q: How big will my dumps be and how long will they take?**
A: Dumps are plain text and compress 5–10×. A `characters` DB of ~2 GB on disk is typically a 150–300 MB
gzipped dump that writes in a couple of minutes; `auth` and a custom-only `world` are tiny (MBs). Restore is
slower than dump — measure it (the example above hit ~10 min for 148 MB compressed) and write the number down.

**Q: My `characters` dump is fine but restored players are naked. What happened?**
A: You restored `characters` against an empty or wrong-version `world`. Item/spell/creature data lives in
`world`; characters only store IDs. Restore or rebuild `world` to the same content version, then characters
resolve correctly.

**Q: Should I back up the `world` DB at all if it's "reproducible" from git?**
A: Back it up too, for two reasons: (1) insurance against an incomplete git repo (live edits you forgot to
export), and (2) it captures the *exact* base-world build your characters expect. Git is the source of truth for
*authoring* and rollback; the dump is the fast path and the safety net. They're complementary.

**Q: AzerothCore vs TrinityCore — what actually changes for backups?**
A: Database **names** (`acore_auth/characters/world` vs `auth/characters/world`), the **world-rebuild tool**
(AC's `dbimport`/`acore.sh db-assembler` + module `sql/` auto-apply vs TC's TDB snapshot + `sql/updates` +
`sql/custom`), and the **version sentinel** table the worldserver checks (`version_db_world` etc.). The dump
flags, scheduling, retention, encryption, and restore discipline are identical. Parameterize the DB prefix and
the rebuild command; everything else is the same.

**Q: Do I need binary logs / point-in-time recovery, or is a nightly dump enough?**
A: For a small or new realm, nightly (or a nightly + midday) dump is plenty. Add binary logging once losing a
day of progress would actually hurt — it lets you roll forward to *seconds* before an incident instead of back
to last night. It's more moving parts (and the binlogs must go off-site too), so don't add it before you need it.

**Q: How do I keep my `world` content SQL diffs readable in git?**
A: Export with `--skip-extended-insert --complete-insert` so you get one `INSERT` per row with every column
named. Diffs then show exactly which row changed (and survive column reordering after a core update). Don't use
those flags on full live dumps — they make the file much bigger and slower.

**Q: Where do I store backups, and how many do I keep?**
A: Follow 3-2-1: 3 copies, 2 media, 1 off-site. A practical ladder is 7 daily + 4 weekly + 6 monthly, auto-pruned,
with the whole set mirrored off-site (rclone/restic to B2/S3/Drive/NAS). The `auth` dump must be encrypted before
it leaves your box.

---

## Tools

| Tool | What it does | Where to get it |
|---|---|---|
| **mysqldump** | the standard logical backup (SQL text) | ships with MySQL / MariaDB |
| **mysql** (client) | restores dumps; runs sanity queries | ships with MySQL / MariaDB |
| **mysqlbinlog** | replays binary logs for point-in-time recovery | ships with MySQL / MariaDB |
| **mariabackup / Percona XtraBackup** | hot **physical** backups (fast for huge DBs) | mariadb.com / percona.com |
| **gzip / zstd** | compress dumps | preinstalled (Linux) / zstd via package mgr |
| **gpg** | encrypt dumps before they leave the box | gnupg.org / preinstalled |
| **rclone** | sync backups to S3/B2/Drive/NAS/SFTP, optional encryption | rclone.org |
| **restic / BorgBackup** | deduplicating, encrypted, versioned backups | restic.net / borgbackup.org |
| **cron / systemd timers** | scheduling (Linux) | preinstalled |
| **Windows Task Scheduler** | scheduling (Windows) | built into Windows |
| **git + GitHub/GitLab** | version control your content SQL/Lua/C++ | git-scm.com |
| **HeidiSQL / MySQL Workbench / DBeaver** | GUI to export/import, verify row counts | heidisql.com / mysql.com / dbeaver.io |
| **AzerothCore `acore.sh` / `dbimport`** | rebuild world DB from repo SQL | bundled with AzerothCore |
| **mysqlcheck** | verify/repair table integrity before a dump | ships with MySQL / MariaDB |

> 💡 **mariabackup / XtraBackup** matter once your DB is tens of GB and a `mysqldump` takes too long. They
> copy the data files directly (a *physical* backup), restoring in a fraction of the time. For a typical
> private realm, `mysqldump` is simpler and plenty fast — start there.

---

## Things to try

- **Run your nightly script by hand right now** and watch it produce a gzipped dump. If it doesn't work at
  noon, it won't work at 3 AM.
- **Do a full restore-test** with `files/32-backups-restore.sh` and confirm `characters` row count matches
  live. Time it.
- **Break something on purpose** on a dev copy ([Engine Setup](#01-engine)): `DELETE FROM item_template
  WHERE entry=600001;`, then restore the `world` DB (or re-run your git'd SQL) and watch it come back.
- **Push a backup off-site** with rclone to a free Backblaze B2 / Google Drive remote and verify with
  `rclone check`.
- **Export your live custom content** with `files/32-backups-export-content.sh`, commit it, then prove the
  world DB is reproducible by dropping a custom creature row and re-applying the SQL.
- **Enable binary logging** on a test instance and practice a point-in-time `mysqlbinlog` roll-forward.
- **Encrypt a dump** with `gpg -c` and confirm you can decrypt + restore it — so off-site copies are safe.
- **Simulate the disaster drill:** stop the servers, restore last night's dumps into fresh DBs on a spare box,
  start the cores, log in. The first time you do this should *not* be during a real outage. Automate it with
  [files/32-backups-disaster-drill.sh](files/32-backups-disaster-drill.sh) and read its output top to bottom.

---

## A safe update ritual

Every content push or core update follows the same dance so a bad change is always survivable:

1. **Back up `characters` + `auth`** (run the script; confirm the file exists and is a sane size).
2. Apply the change to a **dev DB** first and test ([Engine Setup](#01-engine), [Debugging](#19-debugging)).
3. Commit the content SQL to git **before** touching live.
4. Apply to **live during low population**; restart the worldserver.
5. If it breaks: restore the backup you took in step 1. (You did take it. Right?)

---

## Your backup checklist
- [ ] Identified all DBs: `auth`, `characters`, `world` (+ any module/Eluna DB)
- [ ] Nightly `mysqldump` of all three, with `--single-transaction`, gzipped, timestamped
- [ ] Credentials in a `my.cnf` (chmod 600) — **no passwords on the command line**
- [ ] Scheduled via cron / systemd timer / Task Scheduler, output logged
- [ ] Retention ladder: 7 daily + 4 weekly + 6 monthly, with auto-prune
- [ ] **Off-site copy** (rclone/restic to cloud or NAS), verified
- [ ] Dumps containing `auth` are **encrypted** off-site
- [ ] **Restore-tested** into a scratch DB at least once — and scheduled monthly
- [ ] Restore time measured and written down
- [ ] All custom content (SQL/Lua/C++/DBC source/`*.conf.dist`) in **git**, pushed to a remote
- [ ] `.gitignore` excludes dumps, secrets, live `.conf`, and the client `data/`
- [ ] (Optional) binary logging on for point-in-time recovery on a busy realm
- [ ] A written, tested **disaster-recovery runbook** (stop → restore → verify) — see the worked example above
- [ ] Backup user has only the privileges it needs (`SELECT, LOCK TABLES, SHOW VIEW, EVENT, TRIGGER`)
- [ ] Scripts are **core-agnostic** (`DB_PREFIX`) so they work on both AzerothCore and TrinityCore

---

## ✅ You learned
- The core distinction: **irreplaceable** data (characters/auth) gets **dumped**; **reproducible** content
  (world/Lua/C++/DBC) gets **git'd**; re-downloadable client `data/` gets neither.
- The **full `mysqldump` flag list** for a live game DB — and why `--single-transaction` is non-negotiable.
- **Compression, encryption, integrity**, and keeping passwords out of shell history.
- **Scheduling** with cron/systemd/Task Scheduler, and the **3-2-1 retention** ladder with auto-pruning and
  off-site copies.
- **Restore discipline** — the scratch-DB restore test, the real-recovery steps, and *why an untested backup
  isn't a backup.*
- **Version-controlling content** so the world DB is disposable, plus **point-in-time recovery** with binary
  logs and the **tools** (mariabackup, rclone, restic, gpg) for when you outgrow the basics.

Next: [Security & Anti-Cheat](#33-security) — lock the doors so you need those backups less often.
