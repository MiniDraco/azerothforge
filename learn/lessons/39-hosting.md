<!-- pass2-complete -->
# Hosting & Going Live

> **The one idea:** going live is not "turn the server on" — it's making your realm *reachable* (the right
> two ports + a DNS name), *safe* to expose, and *self-healing* so it stays up at 3 a.m. while you sleep.

![How a player anywhere on the internet reaches your realm: client → DNS subdomain → firewall (only 3724/8085 open) → VPS running authserver, worldserver, MySQL on localhost, a watchdog, and cron backups](assets/39-hosting.svg)

You've built a working server on your PC ([Engine Setup](#01-engine)). Everything past this point is **ops** —
the unglamorous discipline that separates a realm players trust from one that vanishes for a weekend because
nobody noticed it crashed. This lesson is the *complete* operations playbook for taking a 3.3.5a
(AzerothCore or TrinityCore) realm public: where to host, exactly which ports and DNS records to set, how to
harden the box without locking yourself out, how to make it restart itself, back itself up, and tell you when
it's sick — and a go-live checklist you can actually run down.

> 💡 Read [Server Config & Rates](#30-server-config) (where the conf keys live), [Backups](#32-backups), and
> [Security](#33-security) alongside this — hosting is where those three meet reality. This lesson focuses on
> the *deployment* and *uptime* side; Security covers the threat side in depth.

> 💡 **Config caveat:** AzerothCore and TrinityCore share the same network model and almost all the same conf
> keys, but file/DB names differ (AzerothCore: `acore_auth`/`acore_world`/`acore_characters`; TrinityCore:
> `auth`/`world`/`characters`). Every key below is documented inline in the `*.conf.dist` files — search your
> `.dist` for the exact spelling on your core/version.

---

## 1 · Where to host — the full tradeoff table

The single biggest decision. Each option trades cost against uptime, performance, and how much of your
personal network you're exposing.

| Option | Best for | Pros | Cons / reality | Rough cost |
|---|---|---|---|---|
| **Home PC** | testing, dev, a handful of friends | free, full control, instant access | your home **IP is exposed**, uptime = your power/internet, upload bandwidth limits players, dynamic IP needs DDNS, a DDoS hits your *house* | $0 |
| **Home server (spare box)** | a stable friends-only realm | dedicated hardware, free-ish | same exposure/uptime/bandwidth issues as above; you babysit it | electricity |
| **VPS (virtual private server)** | **most small/medium public realms** | always-on, real static public IP, cheap, snapshots, you don't expose home | shared host = noisy neighbours possible; pick enough RAM/single-core speed | $5–40/mo |
| **Dedicated server** | large/popular realms | a whole physical machine, best & most predictable performance, often DDoS options | pricier, more to manage | $50–200+/mo |
| **Game-host / "WoW hosting"** | non-technical owners | preinstalled panel, support | least control, monthly markup, often locked-down | varies |
| **Cloud (AWS/GCP/Azure)** | scaling experiments | elastic, pro tooling | egress/bandwidth bills bite a busy realm; overkill for most | metered |

**The practical pick for a public realm:** a **Linux VPS** with a **fast single core** (WoW's worldserver is
largely single-threaded for the busy bits), **8–16 GB RAM**, and **SSD/NVMe**. AzerothCore runs beautifully
on it, especially via the Docker route from [Engine Setup](#01-engine). See
[Performance & Scaling](#34-performance) for how to size CPU/RAM to your expected population.

> ⚠️ **Don't host a public realm from home unless you understand the exposure.** Port-forwarding your router
> publishes your home IP to everyone who connects — anyone can now target your house with a flood. A $5 VPS
> removes that entire class of problem.

> 💡 **Single-core speed beats core count.** A 4-core 4.5 GHz VPS will out-perform an 8-core 2.4 GHz one for a
> WoW world. When comparing VPS plans, look at the CPU model / clock, not just "vCPUs".

---

## 2 · The two ports that matter (and the ones that must stay shut)

A 3.3.5a client talks to **two** services. Everything else is internal. Memorising this table prevents 90% of
"I can't connect" tickets.

| Port | Protocol | Service | Direction | Must be... | Notes |
|---|---|---|---|---|---|
| **3724** | TCP | **authserver** (logon) | inbound from players | **OPEN to the internet** | first contact: validates login, then hands the client your realm's `address`+`port` |
| **8085** | TCP | **worldserver** (game) | inbound from players | **OPEN to the internet** | the actual world; client connects here *after* auth |
| 3306 | TCP | MySQL/MariaDB | core ↔ DB, local | **CLOSED / localhost only** | exposing this is how servers get fully owned ([Security](#33-security)) |
| 7878 | TCP | **SOAP** (AzerothCore) | website/admin ↔ world | **localhost only** | remote GM commands for your [website](#31-website); never world-open |
| 3443 | TCP | SOAP (TrinityCore default) | website/admin ↔ world | **localhost only** | TrinityCore's SOAP default port |
| 22 | TCP | SSH (Linux admin) | you ↔ box | **IP-restricted** | lock to your admin IP; brute-force magnet otherwise |

**On the host** you open 3724 and 8085 in the firewall (see §4). **On your router** (home hosting only) you
*port-forward* the same two to the server's LAN IP. That's the whole story for reachability.

### The conf keys that pair with those ports

The firewall opens the ports; these conf keys decide what *listens* on them and what the realm advertises.
Get all of these consistent or you'll get "logs in but can't enter world."

| Key | File | Default | Why / example |
|---|---|---|---|
| `RealmServerPort` | authserver.conf | `3724` | the logon port; must match the firewall rule + client expectation |
| `WorldServerPort` | worldserver.conf | `8085` | the world port; **must equal `realmlist.port`** (older TC: `RealmServerPort` in worldserver.conf) |
| `BindIP` | both conf files | `0.0.0.0` | `0.0.0.0` = listen on all interfaces (public). Set to `127.0.0.1` and **nobody outside the box can connect** — a classic self-inflicted outage |
| `RealmID` | worldserver.conf | `1` | which `realmlist.id` row this worldserver serves; mismatch = realm never goes online |
| `LoginDatabaseInfo` | both conf files | `127.0.0.1;3306;user;pass;acore_auth` | the auth DB; the **port (3306)** here is internal — never open it externally |
| `WorldDatabaseInfo` | worldserver.conf | `...;acore_world` | TC: `...;world` |
| `CharacterDatabaseInfo` | worldserver.conf | `...;acore_characters` | TC: `...;characters` |
| `SOAP.Enabled` | worldserver.conf | `0` | set `1` only if your website/cron drives `.server` commands remotely |
| `SOAP.IP` | worldserver.conf | `127.0.0.1` | keep localhost — SOAP exposes GM commands |
| `SOAP.Port` | worldserver.conf | `7878` (AC) / `3443` (TC) | the SOAP listener; localhost-only |

> ⚠️ **`BindIP` is the silent killer.** Many "I opened the ports but still can't connect from outside" tickets
> are `BindIP = 127.0.0.1` in worldserver/authserver. Confirm with `ss -tlnp | grep -E '3724|8085'` — you want
> them bound to `0.0.0.0`, not `127.0.0.1`.

> ⚠️ Changing the world port? You must change it in **two** places: `worldserver.conf` (`WorldServerPort` /
> `RealmServerPort` depending on core) **and** the `port` column of the `realmlist` row — the authserver hands
> the client whatever is in that column. Mismatch = "logs in, then can't enter world."

📸 *Screenshot slot: your firewall/security-group rules showing ONLY 3724 and 8085 open inbound → save as assets/shots/39-hosting-1.png*

---

## 3 · DNS, realmlist & the client — making players actually arrive

Reachability is two halves: the **server side** (what address the authserver advertises) and the **client
side** (what each player's `realmlist.wtf` points at). Get both pointing at the same public name.

### Server side: the `realmlist` table (auth DB)

This single table is the most-fumbled thing in going live. A fresh install ships **one row pointing at
`127.0.0.1`** — which only works from the same machine. Internet players need the **public** address.

| Column | What it is | Why / example |
|---|---|---|
| `id` | realm id | usually `1`; must match `RealmID` in worldserver.conf |
| `name` | realm name shown in the list | `'YourRealm'` |
| `address` | **public** address handed to external players | `'logon.yourrealm.net'` (subdomain) or your public IP — **never 127.0.0.1** |
| `localAddress` | address for same-LAN/host clients | `127.0.0.1` or your private LAN IP, so your own box loops back fast |
| `localSubnetMask` | LAN mask for the above | `255.255.255.0` |
| `port` | **world** port the client is told to use | `8085` — must match the worldserver |
| `icon` | realm type icon | `0`=Normal, `1`=PvP, `6`=RP, `8`=RP-PvP |
| `flag` | realm status flags | `0`=normal, `1`=invalid, `2`=offline, `4`=new players, `32`=recommended |
| `timezone` | realm *category* (not a clock) | groups realms in the list; cosmetic |
| `allowedSecurityLevel` | minimum account level to log in | `0`=open; set `3` to lock the realm to admins during maintenance, then back to `0` |
| `population` | crude pop indicator | `0.0`=low, `1.0`=medium, `2.0`=high; mostly cosmetic, left at default |
| `gamebuild` | client build gate | `12340` for 3.3.5a; mismatched clients get bounced |

> 💡 **AzerothCore added a `Build` / version-range mechanism on some forks** — older TrinityCore and CMaNGOS
> use separate `gamebuild` min/max columns instead of one. If your `realmlist` has columns like
> `versionMajor`/`patchVersion` or `allowedbuilds`, leave them at the 3.3.5a defaults; the single `gamebuild`
> = `12340` is what matters for WotLK clients. If a column doesn't exist on your schema, skip it — don't add it.

> ⚠️ **`flag = 2` (offline) is set automatically** by the authserver while the worldserver is down, and cleared
> when it comes back. If your realm is stuck showing offline (red) even though worldserver is running, the auth
> server can't reach the world on the realmlist `port`/`address` — see Troubleshooting below. Don't just force
> `flag = 0`; that masks the real problem and the client still won't enter the world.

Apply it: **[files/39-hosting-realmlist.sql](files/39-hosting-realmlist.sql)** — sets the public address,
shows how to lock/unlock the realm for maintenance, and verifies the result.

> 💡 **Use a subdomain, not a raw IP.** Point an **A record** like `logon.yourrealm.net → 203.0.113.5` at your
> host. Now if you ever change VPS providers, you edit *one DNS record* and every player follows — instead of
> asking thousands of people to re-edit their realmlist. This is the single best decoupling move you can make.

### DNS records you'll set

| Record | Type | Points at | Used by |
|---|---|---|---|
| `logon.yourrealm.net` | **A** | server public IPv4 | client `realmlist.wtf` + `address` column |
| `yourrealm.net` / `www` | A / CNAME | website host (can differ from game box) | your [website & registration](#31-website) |
| `@` MX, `mail` | MX/A | mail provider | registration/verification emails |
| (optional) `logon` | **AAAA** | IPv6 | only if your host + all players have IPv6 (rare on 3.3.5a) |

> 💡 **TTL trick before a host migration:** lower the A record's TTL to 300s a day *before* you move. The cutover
> then propagates in minutes, not hours, so players don't sit on a dead IP.

### Client side: `realmlist.wtf`

Each player's WoW folder has `Data\enUS\realmlist.wtf` (or `Data\realmlist.wtf`) containing one line:

```
set realmlist logon.yourrealm.net
```

If you ship a launcher ([the launcher route in your project notes / Engine Setup](#01-engine)), it writes that
file for everyone — so one change in your launcher config repoints your whole playerbase. That's the payoff of
a subdomain: server-side DNS and client-side realmlist both name the *same* stable host.

> ⚠️ A classic gotcha: players who set realmlist correctly but **whose firewall/AV blocks the game** still
> can't connect. When debugging "one player can't get in," confirm it's not local AV/firewall before assuming
> a server problem.

📸 *Screenshot slot: the realm select screen showing your realm as Online (green) connected from an outside network → save as assets/shots/39-hosting-2.png*

---

## 4 · Hardening the box without locking yourself out

The minute you're public, bots scan you. You don't need a fortress on day one, but you do need these basics.
This is the deployment-side companion to [Security](#33-security).

| Step | What / how | Why it matters |
|---|---|---|
| **Run cores as a non-root user** | a dedicated `acore` user owns the build | if worldserver is ever exploited, the attacker doesn't own the whole box |
| **Default-deny firewall** | `ufw`/`firewalld` (Linux) or Windows Defender Firewall; open **only 3724 + 8085** | smallest possible attack surface |
| **MySQL on localhost** | `bind-address = 127.0.0.1` in MySQL/MariaDB config | port 3306 must never face the internet |
| **SOAP on localhost** | `SOAP.IP = 127.0.0.1` in worldserver.conf | remote GM tooling stays internal |
| **SSH key-only, IP-locked** | disable password & root SSH; allow port 22 only from your IP | "server got hacked" is usually just weak SSH |
| **fail2ban** | auto-bans IPs after repeated failed SSH/auth (enable the built-in `sshd` jail) | pairs with the authserver's own `WrongPass.MaxCount` / `WrongPass.BanType` brute-force ban in [Security](#33-security) |
| **`mysql_secure_installation`** | removes anon user, test DB, remote root | two minutes, big win |
| **Keep OS + core updated** | `apt upgrade`; rebuild core periodically | exploit fixes land upstream |
| **Snapshots** | VPS panel "snapshot" before any big change | one-click rollback if an update breaks things |

Apply the firewall in one shot: **[files/39-hosting-firewall.sh](files/39-hosting-firewall.sh)** — opens
3724/8085, locks SSH to your admin IP, documents the ports that must stay closed.

> ⚠️ **Edit `ADMIN_IP` in the firewall script before running it**, or restricting SSH to a wrong IP will lock
> *you* out. If that happens, most VPS panels offer a web/serial console to fix it — but it's a bad afternoon.

> 💡 **Windows hosting** uses Windows Defender Firewall: create two inbound *Allow* rules for TCP 3724 and 8085,
> and leave everything else default-deny. Same model, different UI.

---

## 5 · Keeping it up — watchdogs & auto-restart

Servers crash. The question is whether they come back in 10 seconds or stay down until you wake up. Pick the
approach matching how you deployed.

| Deployment | Auto-restart mechanism | File |
|---|---|---|
| **Linux, native build** | **systemd** services (`Restart=always`) — systemd *is* the watchdog; also auto-starts on boot | [files/39-hosting-systemd.sh](files/39-hosting-systemd.sh) |
| **Linux, want the console** | run worldserver inside **tmux**/**screen**; a small loop relaunches on exit | see "Things to try" |
| **Docker / docker-compose** | `restart: unless-stopped` — Docker brings containers back after crash *and* host reboot | [files/39-hosting-docker-compose.yml](files/39-hosting-docker-compose.yml) |
| **Windows** | a **watchdog PowerShell script** as a boot scheduled task | [files/39-hosting-watchdog.ps1](files/39-hosting-watchdog.ps1) |

Key systemd knobs (in the unit file) and why each one earns its place:

| Directive | Value | Why |
|---|---|---|
| `Restart` | `always` | relaunch on *any* exit (crash, OOM-kill, manual kill) |
| `RestartSec` | `5`–`10` | wait before relaunch so a crash-loop doesn't hammer the CPU |
| `StartLimitIntervalSec` | `0` | never give up restarting (otherwise systemd stops trying after N fails) |
| `KillSignal` | `SIGINT` | SIGINT triggers worldserver's **clean** shutdown (flushes to DB) instead of a hard kill |
| `TimeoutStopSec` | `120` | give the world time to save before systemd force-kills |
| `After`/`Wants` | `mysql.service` | don't start the core before the DB is up |

> ⚠️ **The worldserver has an interactive console** (where you type `.server info`, GM commands, etc.). Running
> it bare under systemd detaches that console. Two clean answers: (a) run it under **tmux/screen** so you can
> reattach, or (b) drive it remotely via **SOAP** + your [website](#31-website) and use journald for logs. The
> systemd file above sends `SIGINT` on stop so shutdowns stay clean either way.

> 💡 **Docker = least effort.** `restart: unless-stopped` gives you crash-recovery *and* reboot-survival for
> free. For most new owners the Docker compose route is the lowest-drama path to a self-healing realm. Attach
> to the world console with `docker attach <container>` (detach with `Ctrl-p Ctrl-q`).

---

## 6 · Backups & monitoring — the two things you'll be glad you set up

### Scheduled backups

A realm without tested backups is one bad UPDATE or dead disk away from gone. Automate a nightly dump of all
three databases, compressed, copied **off the box**, and rotated. Deep dive in [Backups](#32-backups); the
deployment piece is here.

| Backup choice | Recommendation | Why |
|---|---|---|
| What to dump | **all three** DBs; `characters` is sacred | `world` you can rebuild from your repo; `characters` you cannot |
| `mysqldump` flags | `--single-transaction --quick --routines --triggers` | consistent snapshot without locking a live realm |
| Frequency | nightly minimum; hourly `characters` for busy realms | bounds how much progress a failure can erase |
| Off-box copy | rsync to another host, or **rclone** to S3/B2/Drive | a dead VPS shouldn't take your backups with it |
| Retention | keep ~14 daily + a few weekly | enough history to catch a problem you noticed late |
| **Test restores** | restore into a scratch DB monthly | an untested backup is a wish, not a backup |

Drop-in script: **[files/39-hosting-backup.sh](files/39-hosting-backup.sh)** — dumps all three DBs, compresses,
prunes old files, with off-box copy and restore commands commented in. Schedule it with cron:

```
30 4 * * *  /home/acore/39-hosting-backup.sh >> /home/acore/backup.log 2>&1
```

### Monitoring & alerts

You want to know your realm is down **before a player tells you**. The cheapest effective monitor: poll the
two ports every minute and ping a Discord webhook on any state change.

| Check | How | Alert when |
|---|---|---|
| Auth/world reachable | TCP connect to 3724 / 8085 | a port stops accepting connections |
| Disk space | `df` on `/` | over ~90% (a full disk silently kills MySQL & logging) |
| Memory / OOM | `free`, journald for OOM-killer | worldserver gets killed for RAM (size up — [Performance](#34-performance)) |
| Player count | `.server info` via SOAP, or query `characters.online` | population trends, or a stuck "0 online" |
| External uptime | UptimeRobot / Healthchecks.io hitting your host | catches a *whole-box* outage your local monitor can't report |

Drop-in monitor: **[files/39-hosting-monitor.sh](files/39-hosting-monitor.sh)** — checks both ports + disk,
alerts a Discord webhook only on state changes (one ping per outage, not per minute). Run it every minute:

```
* * * * *  /home/acore/39-hosting-monitor.sh
```

> 💡 **Layer your monitoring:** the local script catches a crashed *service*; an external service like
> UptimeRobot catches a dead *machine/network* (your local script can't alert if the whole box is offline).
> Use both.

### The maintenance / restart window

A scheduled nightly or weekly restart clears memory fragmentation, applies updates, and is a natural point to
reload data. Announce it.

| Tool | Use | Example |
|---|---|---|
| `.server restart <secs>` | graceful in-game countdown + restart | `.server restart 300` (5-min warning) |
| `.server shutdown <secs>` | graceful stop (watchdog brings it back) | combine with systemd/Docker auto-restart |
| `.announce <msg>` | tell players in-game | `.announce Restart in 5 min for maintenance` |
| `.reload <table>` | hot-reload data **without** a restart | `.reload creature_template` after editing NPCs ([Custom Creature](#04-creature)) |
| cron + SOAP | unattended scheduled restart | call `.server restart` over SOAP at 04:00 |
| `allowedSecurityLevel=3` | lock realm to staff mid-maintenance | reopen with `0` (see the realmlist SQL) |

> 💡 **`.reload` saves you most restarts.** Edited a vendor, loot table, or [spell](#09-spells)? `.reload` that
> table and the change is live with zero downtime. Reserve full restarts for core upgrades, conf changes, and
> the scheduled window.

---

## 7 · AzerothCore vs TrinityCore — what changes for hosting

The network model is identical; the operational details differ:

| Aspect | AzerothCore | TrinityCore |
|---|---|---|
| DB names | `acore_auth` / `acore_world` / `acore_characters` | `auth` / `world` / `characters` |
| SOAP default port | 7878 | 3443 |
| Official Docker stack | yes, first-class (`acore/ac-wotlk-*` images) | community images exist; less turnkey |
| World port conf key | `WorldServerPort` | `WorldServerPort` (older: `RealmServerPort`) |
| Auth port conf key | `RealmServerPort` (authserver.conf) | `RealmServerPort` (authserver.conf) |
| Logon service binary | `authserver` | `authserver` (legacy/MaNGOS: `realmd`/`logonserver`) |
| DB updater | automatic on worldserver start (Updates.EnableDatabases) | `Updates` enabled per-DB; sometimes manual SQL apply |
| Conf file suffix | ships as `*.conf.dist`; copy to `*.conf` | same `*.conf.dist` → `*.conf` convention |
| Modules | rich module ecosystem ([Modules](#16-modules)) affecting what you deploy | playerbots/branches vary by fork |
| Brute-force ban keys | `WrongPass.*` in authserver.conf | `WrongPass.*` in authserver.conf (same names) |
| `realmlist` table | identical layout (in `acore_auth`) | identical layout (in `auth`) |
| Docker compose | official `docker-compose.yml` in repo | community-maintained; verify image tags |

Everything else in this lesson — ports, DNS, firewall, watchdogs, backups, monitoring — applies to both
unchanged. Just substitute the DB names and SOAP port.

> 💡 **Multiple realms on one box.** Both cores support several worldservers sharing one auth DB. Add a second
> `realmlist` row (`id = 2`), give that worldserver `RealmID = 2` and a different `WorldServerPort` (e.g. `8086`),
> open that port in the firewall, and set its `realmlist.port` to match. The single authserver on 3724 routes
> players to whichever world matches their selection — that's how a "PvP + RP" realm pair works.

---

## 8 · A complete go-live, start to finish

One realistic scenario carried all the way through: you have a working AzerothCore build on a fresh Ubuntu VPS
at public IP `203.0.113.5`, you own `yourrealm.net`, and you want internet players logging in tonight. Every
command, in order, with the expected result. (TrinityCore: swap the DB names and SOAP port per §7.)

The whole sequence is also a runnable, commented script: **[files/39-hosting-golive-walkthrough.sh](files/39-hosting-golive-walkthrough.sh)**.
Here's the narrative version:

**1 · Create a non-root owner for the cores.** Never run worldserver as root.
```bash
sudo adduser --disabled-password --gecos "" acore
```
*Expected:* `id acore` shows the new user; the build is owned by `acore`, not `root`.

**2 · Point DNS at the box.** At your registrar/Cloudflare create an **A record** `logon.yourrealm.net →
203.0.113.5`, TTL 300. Then from the VPS:
```bash
dig +short logon.yourrealm.net
```
*Expected:* `203.0.113.5`. Blank = not propagated yet — wait, don't continue.

**3 · Lock MySQL to localhost** and run the hardening wizard:
```bash
sudo sed -i 's/^bind-address.*/bind-address = 127.0.0.1/' /etc/mysql/mariadb.conf.d/50-server.cnf
sudo systemctl restart mariadb
sudo mysql_secure_installation        # Y to remove anon user / test DB / remote root
ss -tlnp | grep 3306
```
*Expected:* `127.0.0.1:3306` (good). `0.0.0.0:3306` means MySQL is exposed — fix before going further.

**4 · Firewall: open only the two player ports + SSH from you.**
```bash
sudo ufw default deny incoming
sudo ufw default allow outgoing
sudo ufw allow from 198.51.100.22 to any port 22 proto tcp   # your admin IP
sudo ufw allow 3724/tcp        # authserver
sudo ufw allow 8085/tcp        # worldserver
sudo ufw --force enable
```
*Expected:* `sudo ufw status` lists 3724 + 8085 ALLOW Anywhere and 22 only from your IP.

**5 · Set the realmlist row to the PUBLIC address.** This is the step everyone fumbles:
```sql
UPDATE realmlist
   SET address='logon.yourrealm.net', localAddress='127.0.0.1',
       port=8085, flag=0, gamebuild=12340
 WHERE id=1;
SELECT id,name,address,port,flag FROM realmlist;
```
*Expected:* `1 | YourRealm | logon.yourrealm.net | 8085 | 0`. If `address` still says `127.0.0.1`, internet
players will log in then bounce at the character screen.

**6 · Make the conf files agree.** In `worldserver.conf`: `RealmID = 1`, `WorldServerPort = 8085`,
`BindIP = 0.0.0.0`. In `authserver.conf`: `RealmServerPort = 3724`, `BindIP = 0.0.0.0`.
```bash
grep -E 'RealmID|WorldServerPort|BindIP' worldserver.conf
```
*Expected:* `RealmID = 1`, `WorldServerPort = 8085`, `BindIP = 0.0.0.0`.

**7 · Install systemd units** (full files in [the watchdog section](#39-hosting) /
[files/39-hosting-systemd.sh](files/39-hosting-systemd.sh)) so the cores start on boot and restart on crash:
```bash
sudo systemctl enable --now acore-auth.service acore-world.service
systemctl is-active acore-auth.service acore-world.service
```
*Expected:* `active` / `active`.

**8 · Confirm the ports are listening on the public interface:**
```bash
ss -tlnp | grep -E '3724|8085'
```
*Expected:* both bound to `0.0.0.0` (not `127.0.0.1`). If they're on `127.0.0.1`, your `BindIP` is wrong (§2).

**9 · Test reachability from a DIFFERENT network** (your laptop on a phone hotspot, *not* the VPS):
```bash
nc -vz logon.yourrealm.net 3724    # -> succeeded
nc -vz logon.yourrealm.net 8085    # -> succeeded
```
*Expected:* both "succeeded". 3724 ok but 8085 refused → firewall/realmlist port problem.

**10 · Point the client and log in.** In the player's `Data/enUS/realmlist.wtf`:
```
set realmlist logon.yourrealm.net
```
Register an account on your [website](#31-website), launch a 3.3.5a (build 12340) client, log in.
*Expected:* the realm shows **green (Online)** and you enter the world — from the internet. Tonight you're live.

> 💡 The real proof of step 10 is doing it from a network that is **not your LAN**. Connecting from the same
> house can pass even with a broken public `address`, because `localAddress` masks it. See "Things to try".

---

## 9 · Troubleshooting — if it didn't work

The failure modes of going live are remarkably consistent. Find your symptom:

| Symptom | Likely cause | Fix |
|---|---|---|
| **"Unable to connect"** at the very first login screen | authserver not reachable: port 3724 closed in firewall/router, or authserver not running, or `BindIP=127.0.0.1` | `ss -tlnp \| grep 3724` on the box; open 3724; set `BindIP=0.0.0.0`; from outside `nc -vz host 3724` |
| Login succeeds, realm list appears, but **realm is red/Offline** | authserver can't reach worldserver: wrong `realmlist.port`/`address`, worldserver down, or `RealmID` ≠ `realmlist.id` | match `realmlist.port` to `WorldServerPort`; confirm worldserver running; set `RealmID = 1` |
| **Logs in, picks realm, then "World server is down" / stuck at char screen** | `realmlist.address` is still `127.0.0.1`, or world port 8085 closed/blocked from outside | set `address` to your public subdomain; open 8085; `nc -vz host 8085` from another network |
| **Works on my LAN, not from the internet** | `localAddress` is masking a wrong public `address`; or home router has no NAT-loopback so you can't test your own public IP from inside | test from a phone hotspot; fix `address`; for home hosting use the public name even on LAN |
| **Realm doesn't appear in the list at all** | `gamebuild` mismatch (client ≠ 12340), or no `realmlist` row, or wrong realm in auth DB | set `gamebuild=12340`; confirm a row with `id=1` exists; check the client is genuine 3.3.5a build 12340 |
| **worldserver won't start: "bind: address already in use"** | a previous worldserver is still running, or another service grabbed 8085 | `ss -tlnp \| grep 8085`; `kill` the stale process or change `WorldServerPort` (and `realmlist.port`) |
| **worldserver starts then exits immediately** | can't reach MySQL (bound to localhost but creds/DB names wrong), or DB not migrated | check `*DatabaseInfo` creds + DB names (AC vs TC); confirm MariaDB is up; run the DB updater |
| **Connects fine, then everyone disconnects at the same moment nightly** | the OOM-killer or a crash-loop; or your cron restart fired without a watchdog to bring it back | check `journalctl -u acore-world` + `dmesg` for OOM; size up RAM ([Performance](#34-performance)); confirm `Restart=always` |
| **SSH locked you out after the firewall step** | `ADMIN_IP` was wrong, or your home IP changed (dynamic) | use the VPS panel's web/serial console; re-add your real IP; consider allowing 22 from a wider range or via a VPN |
| **Players connect but lag spikes / rubber-banding under load** | single-core saturation or swap thrashing, not a network issue | check CPU per-core and `free`; faster single core / more RAM ([Performance](#34-performance)) |

> 💡 **The 30-second triage:** from *outside* the network, `nc -vz logon.yourrealm.net 3724` and
> `nc -vz logon.yourrealm.net 8085`. Auth fails → firewall/authserver/DNS. Auth ok, world fails → world port
> or `realmlist.address`. Both ok but realm red → `RealmID`/`realmlist.port` mismatch. That tree resolves most
> tickets in under a minute.

> 💡 When the cause is in the cores rather than the network — a worldserver that crashes on start, a stuck
> migration, a module that won't load — the server logs are your next stop. See [Debugging](#19-debugging) for
> reading `Server.log`/`DBErrors.log` and `journalctl -u acore-world`.

---

## 10 · Common mistakes & gotchas

- **`realmlist.address = 127.0.0.1`** — the #1 go-live bug. It works for you on the box and fails for everyone
  else. Always set the **public** subdomain/IP.
- **Changing the world port in only one place.** `WorldServerPort` and `realmlist.port` must both change. The
  authserver hands the client whatever is in the *column*, not the conf.
- **`BindIP = 127.0.0.1`** in auth/worldserver — listens on loopback only, so the firewall ports are open to
  nothing. Use `0.0.0.0`.
- **`RealmID` ≠ `realmlist.id`.** The worldserver registers under `RealmID`; if no realmlist row matches, the
  realm never flips online.
- **Forgetting the realm goes offline = the authserver's job.** Don't hand-edit `flag` to fake online; fix the
  auth↔world link instead.
- **Testing only from your own LAN.** NAT loopback and `localAddress` both hide a broken public address. The
  only honest test is a different network (phone hotspot).
- **Opening port 3306 "to manage the DB remotely."** Never. Tunnel over SSH (`ssh -L 3306:127.0.0.1:3306`)
  instead — see [Security](#33-security).
- **`mysqldump` without `--single-transaction`** on a live realm locks tables and stutters the server during
  the dump. Always include it (and `--quick --routines --triggers`).
- **Backups that live only on the same VPS.** A dead disk takes the realm *and* the backups. Copy off-box.
- **Never testing a restore.** An untested backup is a guess. Restore into a scratch DB monthly.
- **No watchdog behind a scheduled restart.** `.server shutdown` with nothing to bring it back = a realm that
  stays down until you notice. Pair every restart with systemd/Docker auto-restart.
- **AC vs TC DB names.** Scripts and conf written for `acore_*` silently fail against TrinityCore's
  `auth`/`world`/`characters` (and vice versa). Double-check when copying snippets between cores.
- **Dynamic home IP without DDNS.** Your ISP rotates your IP and the realm vanishes. Use a VPS, or a DDNS
  client updating the A record.
- **`gamebuild` ≠ client build.** A non-12340 client (wrong patch) simply won't see the realm — looks like a
  server bug, isn't.

---

## 11 · FAQ

**Q: Can I run the authserver and worldserver on two different machines?**
Yes. The authserver only needs the auth DB; the worldserver needs all three DBs and registers itself by
`RealmID`. Put the worldserver's reachable address/port in the `realmlist` row, make sure both can reach the
shared auth DB (over a private network or SSH tunnel, never raw public 3306), and open 8085 on the world box
and 3724 on the auth box. Most small realms keep both on one VPS for simplicity.

**Q: My home IP is dynamic — can I still host from home?**
Technically yes, with a **DDNS** client (No-IP, DuckDNS, Cloudflare API) that updates your A record when the IP
changes, and router port-forwarding for 3724/8085. But you're still exposing your home IP to DDoS and capped by
your upload bandwidth. For anything public, a $5 VPS removes both problems — see §1.

**Q: Do players have to re-edit `realmlist.wtf` every time I change something?**
No — that's the whole point of the **subdomain**. If `realmlist.wtf` and `realmlist.address` both name
`logon.yourrealm.net`, you can change VPS, IP, or host entirely by editing **one DNS A record**; every player
follows automatically. If you'd used a raw IP, you'd have to ask thousands of people to re-edit. A launcher
([Engine Setup](#01-engine)) makes even the first setup zero-touch.

**Q: How do I rename my realm or change it from PvP to PvE without reinstalling?**
Edit the `realmlist` row: `name` for the display name, `icon` for type (`0`=Normal/PvE, `1`=PvP, `6`=RP,
`8`=RP-PvP). The change shows on the next authserver poll — no client edit needed, no restart needed (the
authserver re-reads the table periodically).

**Q: How much RAM/CPU does a small realm actually need?**
A fast **single core** matters more than core count (the busy worldserver loop is largely single-threaded).
For up to ~50–100 concurrent players, a modern 2–4 vCPU VPS at high clock with **8 GB** RAM is comfortable;
go **16 GB** for a busy realm or one with heavy modules/playerbots. Size against real numbers in
[Performance & Scaling](#34-performance).

**Q: Should I put Cloudflare in front of my realm to stop DDoS?**
Cloudflare's free tier proxies **HTTP/HTTPS** (your website), not the game's raw TCP on 3724/8085, so it won't
shield the *game* ports unless you pay for Spectrum/L4. Use Cloudflare for your [website](#31-website) and
hidden origin IP; for game-port DDoS, choose a VPS/dedicated host that includes L3/L4 mitigation (OVH, Path,
etc.). See [Security](#33-security) for the threat side.

**Q: The realm shows online but a single player can't connect — is it my server?**
Probably not, if everyone else is fine. Check that *their* `realmlist.wtf` has exactly
`set realmlist logon.yourrealm.net` (no typo, no extra lines), that their client is build 12340, and that their
local **antivirus/firewall** isn't blocking `Wow.exe`. Have them try a phone hotspot to rule out ISP/router.

**Q: How do I take the realm down for maintenance without kicking everyone instantly?**
Use the graceful path: `.announce Restart in 5 min for maintenance`, then `.server restart 300` (or
`.server shutdown 300`). To stop *new* logins while you work, set `realmlist.allowedSecurityLevel = 3` (staff
only) and reset to `0` when done — both in [files/39-hosting-realmlist.sql](files/39-hosting-realmlist.sql).

---

## Tools

| Tool | What it does | Where to get it |
|---|---|---|
| **A Linux VPS** (Hetzner, OVH, Contabo, DigitalOcean, Vultr…) | the always-on public host | provider websites |
| **systemd** | Linux service manager = boot-start + auto-restart watchdog | built into modern Linux |
| **Docker + docker-compose** | containerised stack with `restart: unless-stopped` | docker.com; AzerothCore ships images |
| **tmux / screen** | keep the worldserver console attachable across SSH sessions | `apt install tmux` |
| **ufw / firewalld** | simple Linux firewall front-ends | built in / `apt install ufw` |
| **fail2ban** | auto-bans brute-forcers at the OS firewall | `apt install fail2ban` |
| **mysqldump / mariadb-dump** | the backup workhorse | ships with MySQL/MariaDB |
| **rclone / rsync** | copy backups off-box (cloud or another server) | rclone.org / built in |
| **cron** | schedule backups, monitors, restarts | built into Linux |
| **UptimeRobot / Healthchecks.io** | free external uptime monitoring + alerts | uptimerobot.com / healthchecks.io |
| **Discord webhooks** | dead-simple alert channel for monitor scripts | a Discord server's channel settings |
| **Cloudflare** | website DDoS shield, free HTTPS, hides origin IP | cloudflare.com (see [Website](#31-website)) |
| **A DNS provider** | the A record for your `logon.` subdomain | your registrar or Cloudflare DNS |
| **HeidiSQL / MySQL Workbench** | run the realmlist SQL, inspect the DB | heidisql.com / mysql.com |
| **WinSCP / scp** | move conf, scripts, backups to/from a Linux VPS | winscp.net |
| **netcat (`nc`) / `ss` / `dig`** | the go-live triage trio: test ports from outside, see what's listening, verify DNS | built into Linux / `apt install netcat dnsutils` |
| **DDNS client** (No-IP, DuckDNS, Cloudflare API) | keep an A record current behind a dynamic home IP | provider sites |
| **[Go-live walkthrough](files/39-hosting-golive-walkthrough.sh)** | the full bare-VPS→public-realm sequence, commented, with expected output | this course |

---

## Things to try

- **Connect from a phone hotspot.** The #1 go-live test: turn off Wi-Fi, tether your PC to mobile data (a
  *different* network than your LAN), and log in. If it works there, it works for the internet. Connecting only
  from your own LAN proves nothing — `localAddress` may be masking a broken public `address`.
- **Run the realm in tmux with a restart loop:** `tmux new -s world` then
  `while true; do ./worldserver; echo restarting; sleep 5; done` — crash-recovery *and* a reattachable console
  without systemd's console quirk.
- **Simulate a crash** to prove your watchdog: `kill` the worldserver and watch systemd/Docker/the PS script
  bring it back. Better to learn it works on a Tuesday than to hope at 3 a.m.
- **Do a full restore drill.** Spin up a scratch DB, restore last night's `characters` dump into it, and
  confirm a character loads. Now you *know* your backups are real.
- **Time a host migration on paper:** lower DNS TTL → snapshot → copy DBs → flip the A record → confirm. Walk
  it once mentally before you ever need to do it under pressure.
- **Add an external monitor** (UptimeRobot) pointed at your auth port and trigger a test alert — confirm the
  notification actually reaches your phone.
- **Lock and unlock the realm** with `allowedSecurityLevel` (the realmlist SQL) and watch a non-staff account
  bounce, then get back in. That's your maintenance-mode switch.

---

## Your go-live checklist

- [ ] Host chosen (**VPS** for public) with enough single-core speed + RAM ([Performance](#34-performance))
- [ ] Cores run as a **non-root** dedicated user
- [ ] Firewall **default-deny**, only **3724 + 8085** open; SSH IP-locked; fail2ban on
- [ ] **MySQL bound to localhost**; SOAP localhost-only; `mysql_secure_installation` run ([Security](#33-security))
- [ ] DNS **A record** `logon.yourrealm.net → public IP` set
- [ ] `realmlist.address` = the **public** name (**not** 127.0.0.1); `port` matches worldserver; realm `flag`=0
- [ ] Client `realmlist.wtf` / launcher points at the same subdomain
- [ ] Account **registration works** end-to-end ([Website](#31-website))
- [ ] **Auto-restart** configured (systemd / Docker `unless-stopped` / Windows watchdog) and **crash-tested**
- [ ] Boot-start verified (reboot the box; everything comes back)
- [ ] **Automated off-box backups** running on cron — and a **restore test** passed
- [ ] **Monitoring** (local port check + external uptime) alerting to Discord/phone
- [ ] Scheduled **restart window** + `.announce` habit in place
- [ ] **Logged in from a different network** (phone hotspot) — the real proof

---

## ✅ You learned

- **Host choices** (home vs **VPS** vs dedicated vs game-host vs cloud) and why a fast-single-core **VPS** is
  the practical public option.
- The **exact ports**: open **3724** (auth) + **8085** (world); keep MySQL/SOAP/SSH closed or localhost-only.
- **DNS + realmlist**: an **A record** for a `logon.` subdomain in `realmlist.address` so you can move hosts
  with one edit; every `realmlist` column and what it does; how the client `realmlist.wtf` lines up.
- **Box hardening** that won't lock you out: non-root cores, default-deny firewall, localhost DB/SOAP, SSH
  keys + fail2ban, snapshots.
- **Self-healing uptime**: systemd / Docker `unless-stopped` / Windows watchdog auto-restart, plus the
  console-vs-systemd tradeoff.
- **Backups** (all three DBs, off-box, rotated, *test-restored*) and **monitoring** (local port checks +
  external uptime + Discord alerts), and a graceful **restart window**.
- The **AzerothCore vs TrinityCore** deployment differences, the full **tools** list, experiments to try, and
  a go-live checklist you can run straight down.

Next: **Staff, Moderation & Community Health** ([Staff & Moderation](#40-staff-moderation)) — the people side of
keeping a live realm healthy.
