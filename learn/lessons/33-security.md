<!-- pass2-complete -->
# Security & Anti-Cheat

The moment your realm is reachable from the internet, two kinds of people show up uninvited: **cheaters**
who want an unfair edge in-game, and **attackers** who want into your machine or your players' accounts.
This lesson aims to be the *complete* checklist — every toggle, tool, and technique I know of for locking
down a 3.3.5 server — built in **layers** so no single mistake hands them the keys.

![Defense in depth: threats on the left pass through network, anti-cheat, access-control, and account layers before they could reach your players' data and your realm](assets/security-layers.svg)

> **"Defense in depth":** you never rely on one wall — you stack several, so even if one fails the others
> hold. We build from the outside in: network → anti-cheat → who has power → database → host → accounts.
> Read [Engine Setup](#01-engine) and [Server Config & Rates](#30-server-config) first for where the files live.

> 💡 **Config caveat:** exact key names vary by core (AzerothCore vs TrinityCore) and version. Every key is
> documented inline in the `*.conf.dist` files — the names below are the AzerothCore-style names; search your
> `.dist` for the nearest match.

---

## In-game anti-cheat — the full toggle list

3.3.5 cheating is a hacked client lying to the server ("I'm flying," "I teleported"). AzerothCore's
**mod-anticheat** (or the built-in movement checks) watches for the impossible. Install the module
([module ecosystem](#16-modules)), then in its `.conf` enable the detectors you want. Here's the **whole
menu** — turn on what fits your server:

| Toggle | Catches | Why you'd want it |
|---|---|---|
| `Anticheat.Enable` | master on/off | nothing else works without it |
| `Anticheat.DetectFlyHack` | flying with no fly aura | the #1 cheat; essential |
| `Anticheat.DetectSpeedHack` | moving faster than allowed | catches the most common speed tools |
| `Anticheat.DetectTeleportHack` | jumping across distance instantly | stops "blink to the boss/node" |
| `Anticheat.DetectTeleportToPlaneHack` | snapping to ground/Z plane | another teleport variant |
| `Anticheat.DetectClimbHack` | walking up impossible slopes | wall-climbing to skip content |
| `Anticheat.DetectJumpHack` | infinite/abnormal jumps | exploit traversal |
| `Anticheat.DetectWaterWalkHack` | walking on water with no aura | movement exploit |
| `Anticheat.DetectAntiSwimHack` / `DetectGravityHack` | ignoring water/gravity | edge-case movement |
| `Anticheat.DetectZAxisHack` | vertical position fakery | clipping through floors |
| `Anticheat.DetectAntiKnockBack` | ignoring knockbacks | PvP/boss-mechanic cheating |
| `Anticheat.DetectNoFallDamage` | never taking fall damage | exploit traversal |
| `Anticheat.DetectOpAckHack` | forged movement acknowledgements | low-level packet cheats |
| `Anticheat.DetectTimeManipulation` | client clock tampering | cooldown/speed fakery |
| `Anticheat.KickPlayerAfterReport` | action: kick on detection | start here while tuning |
| `Anticheat.BanPlayerAfterReport` | action: auto-ban | flip on once you trust it |
| `Anticheat.GmLevelExempt` | skip checks for GMs | so staff don't get flagged |
| `Anticheat.ReportsForIngameWarnings` | violations before a warning | raise it to reduce lag false-positives |

**Where:** the module's `mod_anticheat.conf` (or built-in `Anticheat.*` in `worldserver.conf`).
**How to verify:** on a *private* test realm, run a known speed/fly hack — the console logs a violation and
takes the configured action. Never test hacks on the live realm.

> 💡 **Tuning tip:** start with everything on + **kick + generous violation thresholds**, watch the logs for
> a week (lag causes false hits), then tighten thresholds and switch to ban. Tight-on-day-one punishes legit
> laggy players.

### Warden (client memory scanner)
Warden asks the client to scan its own memory for known cheat signatures. 3.3.5 support is **partial** but
worth enabling — it stops casual off-the-shelf tools.

| Toggle | Does |
|---|---|
| `Warden.Enabled` | turn it on |
| `Warden.NumInjectionChecks` / `NumLuaChecks` / `NumClientModChecks` | how many checks per cycle |
| `Warden.ClientResponseDelay` | kick if the client doesn't answer in time |
| `Warden.BanDuration` | how long a Warden ban lasts |

### The mindset that beats them all: be server-authoritative
Free, and more important than any toggle: **never trust the client.** It runs on the player's PC, so
anything it says can be forged. The **server must decide and verify everything that matters.**

- ❌ client says "I looted 10,000 gold" → server believes it.
- ✅ server decides the loot, checks the player is alive/in-range/eligible, then grants it.

When you write [Eluna](#05-lua) or [C++](#20-cpp), **re-check conditions server-side** before giving any
reward/currency/item. A "claim reward" script that trusts a client message will be claimed forever by a
forged packet. *Example:* gate a vote-reward on a server-side record of the vote, not on the client asking.
See the worked example below and the contrasting wrong-way/right-way script in
[33-security-server-authoritative.lua](files/33-security-server-authoritative.lua) — it also includes a
honeypot GameObject for GM/cheat detection. This matters most for anything granting
[currencies](#29-currencies), [loot/vendor rewards](#07-vendors-loot), and [PvP](#26-pvp) rewards.

---

## Brute-force & login attacks (authserver)

Bots will hammer your login with password guesses. The authserver can auto-ban them — **set this, it's huge:**

| `authserver.conf` key | Does | Suggested |
|---|---|---|
| `WrongPass.MaxCount` | failed logins before action | `3`–`5` |
| `WrongPass.BanTime` | ban length (seconds, 0 = permanent) | `600` (10 min) |
| `WrongPass.BanType` | `0` = ban IP, `1` = ban account | `0` (IP) for brute-force |
| `WrongPass.Logging` | log the attempts | `1` (so you can spot patterns) |
| `BanExpiryCheckInterval` | how often bans are cleared | default fine |
| `MaxPingTime` | drop dead connections | default fine |
| `WrongPass.BanTime` `0` | **permanent** ban on max misses | only if you also log; permanent IP bans can catch shared NATs |
| `RealmServerPort` / `BindIP` | which IP/port authserver listens on | bind to your public NIC only, not `0.0.0.0` on multi-homed hosts |
| `EnableTOTP` (AC) / `TOTPMasterSecret` | server-side 2FA (authenticator) | TC: `Auth.EnableTOTP`; lets accounts add a TOTP secret for login |

*Example of usefulness:* a botnet trying 1,000 passwords gets its IPs auto-banned after 3 misses each —
it's blocked before it's a problem, hands-free.

> 💡 **AC vs TC:** AzerothCore reads these from **`authserver.conf`**; TrinityCore reads the same keys from
> **`bnetserver.conf`/`authserver.conf`** depending on build. The TOTP/2FA secret column lives in
> `account.totp_secret` on both — set it via the website, never by hand.

### Account security toggles
| Key / tool | Does |
|---|---|
| `Account.PasswordChangeSecurity` (worldserver) | require email/PIN to change password (anti-hijack) |
| `account.lock_country` / IP lock | tie an account to a country/IP so stolen creds fail elsewhere |
| `.account lock ip on` (in-game) | player locks their account to their IP |
| `.account set sec <user> <0-3>` | set an account's security/GM level |
| website **2FA / email verification** | the single best anti-theft measure (via your [site](#31-website)) |

---

## Exploit & spam hardening (worldserver toggles)

Beyond movement, a pile of `worldserver.conf` keys close exploits and abuse:

| Key | Does | Why |
|---|---|---|
| `StrictPlayerNames` / `StrictCharterNames` / `StrictPetNames` | `0`–`3` name filtering | blocks impersonation ("Bllizzard"), gibberish, slurs |
| `MaxOverspeedPings` | tolerance for speed pings | backstops the speed anti-cheat |
| `CloseIdleConnections` + `SocketTimeOutTime` | drop idle/slow sockets | frees resources, blunts socket-exhaustion |
| `DBC.EnforceItemAttributes` | reject impossible item data | stops some item-dupe/forge exploits |
| `Network.Threads` | network worker threads | handle more connections cleanly under load |
| `DisableWaterBreath` / class checks | misc gameplay-integrity toggles | close niche exploits |
| `PlayerDump.DisallowOverwrite` | protect char dump/restore | avoid GM-tool footguns |
| `Trade.Enabled` / `AllowTwoSide.Trade` | gate trading / cross-faction trade | dupe vectors often ride trade windows; disable cross-faction unless intended |
| `Mail.DeliveryDelay` | hold mailed gold/items for N seconds | window to claw back a dupe or hacked-account theft before it's collected |
| `Guild.BankInitialTabs` / charter checks | guild-bank/charter abuse limits | spam-guild and bank-dupe mitigations |
| `ChatFlood.MessageCount` / `MessageDelay` / `MuteTime` | chat anti-flood + auto-mute | stops gold-seller spam without a GM watching |
| `AllowPlayerCommands` | whether players can run `.` commands | keep `0`; an opened command surface is an exploit surface |

> ⚠️ Read each one's `.dist` comment before flipping it — a few change gameplay, not just security.

---

## Who has power: GM accounts, RBAC & auditing

A GM account is god-mode; a careless or rogue GM can do as much damage as a hacker. Treat staff power as a
security surface.

- **Tier GMs to the minimum.** Levels 0–3; an event host isn't an admin. `.account set gmlevel <user> <lvl> -1`.
- **Use RBAC** (AzerothCore) to grant *specific commands* to a role instead of a blanket level — a "Helper"
  role with `.tele`/`.revive` but not `.ban`/`.additem`. Managed via the `rbac_*` tables and `.rbac` commands —
  copy-paste-ready role-building and ban/mute SQL is in [33-security-rbac-bans.sql](files/33-security-rbac-bans.sql).
- **Separate play vs staff accounts** so god-mode is never on by accident (and is auditable).
- **GM presence toggles** (`worldserver.conf`): `GM.LoginState`, `GM.Visible`, `GM.Chat`, `GM.WhisperingTo`,
  `GM.InGMList.Level`, `GM.InWhoList.Level`, `GM.AllowInvite`, `GM.LowerSecurity` — control whether GMs appear
  online, can be whispered, show in `/who`, etc. (Hide staff by default; reveal deliberately.)
- **Audit.** Cores log GM command use; enable `LogDB`/console logging and review for item-spawning or odd
  bans. Keep a written record (Discord/sheet) of every ban + reason.
- **Moderation tables:** `account_banned`, `ip_banned`, `character_banned`, `mutes` — and the `.ban` /
  `.mute` / `.unban` command families.

---

## Hardening the database

The DB holds every account and character — protect it like cash.

- **Bind MySQL to localhost (127.0.0.1).** The core connects locally; port **3306 must never be open to the
  internet.** (Set `bind-address` in MySQL config.) An exposed DB is the #1 way servers get fully owned.
- **Don't run the cores as MySQL `root`.** Create a limited user with privileges only on the `acore_*` DBs:
  ```sql
  CREATE USER 'acore'@'localhost' IDENTIFIED BY 'a-strong-password';
  GRANT ALL PRIVILEGES ON acore_world.*      TO 'acore'@'localhost';
  GRANT ALL PRIVILEGES ON acore_characters.* TO 'acore'@'localhost';
  GRANT ALL PRIVILEGES ON acore_auth.*       TO 'acore'@'localhost';
  FLUSH PRIVILEGES;
  ```
  If that account leaks, it can't touch the rest of MySQL.
- **Read-only user for the website/armory** — your site only needs to *read* characters; give it SELECT-only
  so a website bug can't wreck the DB.
- **Run `mysql_secure_installation`** — removes the anonymous user, test DB, and remote root. Two minutes,
  big win.
- **Back it up** ([Backups](#32-backups)) — a breach or bad change is survivable only if you have a restore.

---

## Hardening the host (the machine)

A scripted, commented version of everything below (plus the DB and firewall steps) is in
[33-security-harden-walkthrough.sh](files/33-security-harden-walkthrough.sh) — read it, don't paste blind.

- **Run the servers as a dedicated non-root user** — if the worldserver is ever exploited, the attacker
  doesn't get the whole box.
- **Firewall to only what's needed:** **3724** (auth) and **8085** (world) open; DB, SOAP, and admin SSH
  closed or IP-restricted.
- **`fail2ban`** (Linux) — auto-bans IPs with repeated failed SSH/auth at the OS firewall; pairs perfectly
  with `WrongPass.*` above.
- **SSH hardening:** key-only login, disable root SSH, non-standard port. Most "server got hacked" stories
  are just weak SSH.
- **Keep the core & OS updated** — exploit fixes land upstream; old cores have known holes.
- **SOAP localhost-only** with a dedicated GM account if your [website](#31-website) uses it.

---

## DDoS & the website edge

- **Put the website behind Cloudflare** (or a DDoS-protected host) — hides your origin IP and absorbs
  floods; also gives free HTTPS.
- **Separate the website box from the game box** where you can, so a web compromise doesn't reach the realm.
- **Rate-limit** registration/login/vote endpoints on the site to stop spam-account and abuse waves.
- **DDoS-protected game hosting** matters once you're popular enough to be targeted (GdProtection-style
  providers, or a host that offers it).

---

## Tools worth having
| Tool | Use |
|---|---|
| **mod-anticheat** (AzerothCore) | the advanced movement anti-cheat above |
| **fail2ban** | OS-level auto-ban of brute-forcers |
| **Cloudflare** | website DDoS shield + HTTPS + hides origin |
| **HeidiSQL / MySQL Workbench** | audit the DB (recent bans, odd account activity) |
| **Limited MySQL users** | blast-radius control if creds leak |
| **The cores' logs + `LogDB`** | the audit trail you'll actually need |
| **Eluna** | custom server-side checks/honeypots (below) |

## Things to try
- **Honeypot GM detection** — an Eluna script that flags any player who interacts with a hidden GM-only
  object/command (a cheat-tool tell).
- **Allowlist DB & SOAP** to your admin IP only (firewall rule) — even localhost isn't enough if you admin
  remotely; tunnel over SSH instead.
- **Automated log review/alerts** — grep the worldserver log for anti-cheat hits nightly and alert yourself.
- **Pen-test your own realm** — on a private copy, run the popular hack tools and confirm your detectors fire.
- **Locked GM "break-glass" account** — a high-power account kept offline, used only for emergencies, with
  rotated credentials.

---

## Worked example: harden a brand-new realm, start to finish

A realistic Day-1 lockdown of a fresh AzerothCore install on Ubuntu, in order, with the result you should
see at each step. Every command is in the downloadable
[33-security-harden-walkthrough.sh](files/33-security-harden-walkthrough.sh); the RBAC/ban SQL is in
[33-security-rbac-bans.sql](files/33-security-rbac-bans.sql); the server-side reward script is
[33-security-server-authoritative.lua](files/33-security-server-authoritative.lua).

**Scenario:** cores build and run; MySQL is currently `root`/no password and listening on `0.0.0.0`; the
firewall is wide open; one admin (office IP `203.0.113.5`). We will leave it: DB localhost-only with a
least-privilege user, only game ports public, SSH key-only from one IP, brute-force auto-ban on, a tiered
Helper GM, and one server-authoritative reward script.

1. **Dedicated OS user.**
   ```bash
   sudo adduser --disabled-password --gecos "" acore
   sudo chown -R acore:acore /opt/azerothcore
   ```
   *Result:* the worldserver no longer runs as root; an RCE can't trivially own the box.

2. **MySQL to localhost + least-privilege user.** Edit `mysqld.cnf` → `bind-address = 127.0.0.1`, restart,
   then create the limited user (full SQL in the file):
   ```sql
   CREATE USER 'acore'@'localhost' IDENTIFIED BY '<strong-random>';
   GRANT ALL PRIVILEGES ON acore_world.*, acore_characters.*, acore_auth.* ... ;
   CREATE USER 'web'@'localhost' IDENTIFIED BY '<other-random>';
   GRANT SELECT ON acore_characters.* TO 'web'@'localhost';   -- read-only site user
   FLUSH PRIVILEGES;
   ```
   ```bash
   sudo mysql_secure_installation        # drops anon user, test DB, remote root
   sudo ss -ltnp | grep 3306             # EXPECT: 127.0.0.1:3306 only (not 0.0.0.0)
   ```
   *Result:* 3306 is unreachable from the internet; if `web` creds leak, they can only SELECT.

3. **Point the cores at the new user.** In `authserver.conf` and `worldserver.conf`, set every
   `LoginDatabaseInfo` / `WorldDatabaseInfo` / `CharacterDatabaseInfo` line to
   `127.0.0.1;3306;acore;<password>;acore_world` (and the matching DB per line).
   *Result:* cores connect; on TrinityCore the line format is identical.

4. **Brute-force auto-ban** in `authserver.conf`:
   ```ini
   WrongPass.MaxCount = 3
   WrongPass.BanTime  = 600
   WrongPass.BanType  = 0
   WrongPass.Logging  = 1
   ```
   *Result:* an IP that misses 3 passwords is firewalled by the auth layer for 10 minutes — verify by
   typing a wrong password 3 times from a test machine; the next attempt is refused and a row appears in
   `acore_auth.ip_banned`.

5. **Host firewall** — only game ports public, SSH from one IP:
   ```bash
   sudo ufw default deny incoming
   sudo ufw allow 3724/tcp        # auth/realmlist
   sudo ufw allow 8085/tcp        # worldserver
   sudo ufw allow from 203.0.113.5 to any port 22 proto tcp
   sudo ufw enable
   ```
   *Result:* from another host, `nmap your.ip` shows **only 3724 and 8085**. DB (3306) and SOAP (7878) are
   invisible.

6. **fail2ban + SSH key-only** (full config in the file). After confirming your key works, set
   `PasswordAuthentication no` and `PermitRootLogin no`, restart `ssh`.
   *Result:* `fail2ban-client status sshd` shows the jail active; password SSH is refused.

7. **Tier a Helper GM (RBAC), not a blanket admin.** From [33-security-rbac-bans.sql](files/33-security-rbac-bans.sql):
   ```sql
   -- give security level 1 ONLY .tele + .revive
   INSERT INTO acore_auth.rbac_linked_permissions (id, linkedId) VALUES (1,195),(1,196);
   INSERT INTO acore_auth.account_access (id, gmlevel, RealmID)
     VALUES (<helperAcctId>, 1, -1)
     ON DUPLICATE KEY UPDATE gmlevel = 1, RealmID = -1;
   ```
   Then **restart worldserver** (RBAC is loaded at startup; `.reload` does not pick up `rbac_*` changes).
   *Result:* the Helper can `.tele`/`.revive` but `.ban`/`.additem` reply "you do not have permission."

8. **One server-authoritative reward script.** Drop
   [33-security-server-authoritative.lua](files/33-security-server-authoritative.lua) into your Eluna
   `lua_scripts/`, `.reload eluna`. The vote NPC grants the reward only after checking a **server-side**
   `vote_pending` row, the player is alive, and it wasn't already claimed.
   *Result:* a forged "give me the reward" packet does nothing — the server, not the client, decides.

9. **Verify the whole stack.** External `nmap` = 2 ports; `mysql -h <public-ip>` from outside = connection
   refused; wrong-password test = IP banned; Helper account can't `.ban`; honeypot GO logs a `[HONEYPOT]`
   line if touched. Now you have a realm that's hardened in depth.

---

## Troubleshooting / if it didn't work

| Symptom | Likely cause | Fix |
|---|---|---|
| Anti-cheat flags **legit players** during lag spikes | thresholds too tight for your latency | raise `Anticheat.ReportsForIngameWarnings` / `MaxOverspeedPings`; run "kick" not "ban" for a week; whitelist known-laggy regions |
| Detectors **never fire** even when you cheat-test | `Anticheat.Enable = 0`, module not loaded, or you `.reload`ed instead of restarting | confirm the `.conf` is read at startup, the module `.so`/dll is present, then **restart worldserver** (module config is not reloadable) |
| Cores **won't start after DB lockdown** — "Access denied for user" | `*DatabaseInfo` still points at `root`, wrong password, or grants missing a DB | match the user/pass in all three `*DatabaseInfo` lines; re-check `GRANT` covers world+characters+auth; `FLUSH PRIVILEGES` |
| **Locked yourself out of SSH** after `PasswordAuthentication no` | key auth wasn't actually working first | use the host's console/KVM; re-enable password temporarily, fix `~/.ssh/authorized_keys` perms (700 dir / 600 file), then disable again |
| RBAC change **has no effect** in-game | `rbac_*` only loads at startup; you `.reload`ed | **restart worldserver**; verify with `.rbac account permissions`; check `granted` column (0 = explicit deny beats inherit) |
| Helper GM **still has `.ban`/`.additem`** | the default security-level role inherits heavy perms | explicitly deny per-account: `INSERT INTO rbac_account_permissions(accountId,permissionId,granted) VALUES(<id>,<permId>,0)`; restart |
| `WrongPass` ban **never triggers** | `WrongPass.MaxCount = 0` (disabled) or you're testing from a whitelisted/localhost IP | set `MaxCount` to 3–5; test from a non-local IP; check `ip_banned`/`account_banned` per `BanType` |
| Players report **`.command` works for everyone** | `AllowPlayerCommands = 1` or a leaked GM account | set it `0`, restart; audit `account_access` for unexpected gmlevels |
| MySQL **still reachable from outside** after edit | edited the wrong `.cnf`, or skipped restart, or a second bind line | confirm with `ss -ltnp | grep 3306` → must be `127.0.0.1`; some installs need `mysqlx-bind-address` too |
| Warden **kicks everyone instantly** | `Warden.ClientResponseDelay` too low for real-world latency | raise the delay; lower `Num*Checks` per cycle; confirm clients are unmodified |

---

## Common mistakes & gotchas

- **`.reload` does not reload everything.** SmartAI/loot/templates reload; **`rbac_*`, module configs, and most
  anti-cheat/Warden settings load only at startup.** When in doubt after a security change, **restart the
  worldserver**, don't `.reload`.
- **AC `gmlevel` vs TC `SecurityLevel`.** Both cores use the `account_access` table, but the column name
  differs. Copy-pasting an AzerothCore SQL onto TrinityCore (or vice-versa) silently fails or errors.
- **`realmId -1` means all realms.** Setting gmlevel on realm `1` only doesn't help if the player logs into
  realm `2`. Use `-1` for "everywhere" unless you intend per-realm staff.
- **RBAC `granted = 0` is a DENY, not "no row."** An explicit deny overrides an inherited grant — that's how
  you take `.ban` away from a level that otherwise has it. Deleting the row only removes the override.
- **Bind-address edits the wrong file.** Ubuntu MySQL is `/etc/mysql/mysql.conf.d/mysqld.cnf`; MariaDB/CentOS
  is `/etc/my.cnf` or `/etc/my.cnf.d/`. Editing the wrong one leaves 3306 wide open.
- **Disabling SSH passwords before the key works** = locked out. Always confirm key login in a *second*
  session first.
- **Permanent IP bans (`BanType 0`, `BanTime 0`) catch shared NAT/CGNAT.** A whole dorm or mobile carrier can
  share one IP — prefer timed IP bans, permanent *account* bans for confirmed cheaters.
- **Trusting GM exemption to hide your tests.** `Anticheat.GmLevelExempt` skips checks for staff — so testing
  hacks on your GM account proves nothing. Pen-test on a **non-GM** test account.
- **Testing hacks on the live realm.** Even "just to check" can flag/ban real accounts or get you reported to
  your host. Always use a private copy.
- **SOAP left on `0.0.0.0`.** SOAP runs GM commands over HTTP; if it's not bound to `127.0.0.1` with a
  dedicated low-power account, it's remote code execution waiting to happen.
- **Forgetting the client side of nothing here** — note that anti-cheat is *purely server-side*; unlike DBC
  edits ([items](#03-item), [spells](#09-spells)) there is no client patch to ship for security. Don't go
  looking for one.

---

## FAQ

**Q: Does Warden actually work on 3.3.5, or is it theater?**
A: It's partial but real. The 3.3.5 client supports memory/page/Lua/module checks; cores ship a set of known
signatures. It reliably stops *casual* off-the-shelf tools and unmodified-client assumptions, but a
determined hacker can bypass it. Treat it as one layer — server-authoritative logic and movement anti-cheat
do the heavy lifting.

**Q: Anti-cheat or Warden — which catches a fly hack?**
A: The **movement anti-cheat** (`Anticheat.DetectFlyHack`) catches the *behavior* (flying with no fly aura)
regardless of the tool. **Warden** catches the *tool* (known cheat in memory). Run both; they cover different
gaps.

**Q: Should I ban the IP or the account for cheaters?**
A: For **brute-force/login bots**, timed IP bans (`WrongPass.BanType 0`). For **confirmed in-game cheaters**,
ban the **account** (and the character) permanently — IPs change and may be shared (CGNAT), so an account ban
is both fairer and stickier. Log every ban with a reason.

**Q: A GM's account got compromised. What's the blast radius and how do I limit it next time?**
A: A GM account is god-mode — item spawning, mass bans, money creation. Limit it by: tiering with RBAC so
most staff can't `.additem`/`.ban`; separate play vs staff accounts; 2FA on staff; a "break-glass" admin
account kept offline; and auditing `account_access` + GM command logs. After a compromise, rotate
credentials, audit the ban/item logs, and check for new high-`gmlevel` rows.

**Q: Is `bind-address = 127.0.0.1` enough, or do I still need the firewall rule for 3306?**
A: Do both. The bind keeps MySQL from *listening* externally; the firewall is defense-in-depth in case a
config gets reverted, a second MySQL instance starts, or you later add `mysqlx`. Never rely on a single
control for the database.

**Q: My website needs the database. How do I connect it safely?**
A: A **read-only `web` user** (SELECT on characters/world) over **localhost** if the site is on the same box;
if it's a separate box, tunnel over SSH or a private network — never expose 3306 publicly. Account creation
and 2FA should go through SOAP (localhost, dedicated account) or the core's account API, not raw writes to
`acore_auth`. See [Website & Account Portal](#31-website).

**Q: Can players run `.commands`? How do I stop a leaked command surface?**
A: Keep `AllowPlayerCommands = 0`. Player command access is an exploit surface. The only accounts that should
have any commands are staff, scoped by RBAC. Audit `account_access` for any non-staff account with
`gmlevel > 0`.

---

## AzerothCore vs TrinityCore — the differences that bite

| Topic | AzerothCore | TrinityCore |
|---|---|---|
| Movement anti-cheat | external **mod-anticheat** module (`mod_anticheat.conf`) | partially **built-in** (`Anticheat.*` in `worldserver.conf`) + community modules |
| Account security level table/column | `account_access.gmlevel` | `account_access.SecurityLevel` |
| RBAC schema | `rbac_permissions`, `rbac_linked_permissions`, `rbac_account_permissions` | same schema, but default permission **ids differ** — read your own table |
| 2FA / TOTP | `EnableTOTP` + `account.totp_secret` | `account.totp_secret`; enabled via build/config |
| Brute-force keys | `authserver.conf` `WrongPass.*` | `WrongPass.*` (auth/bnet conf per build) |
| DB names (default) | `acore_auth` / `acore_world` / `acore_characters` | `auth` / `world` / `characters` |
| Mute storage | `acore_auth.mute` | `characters.character_banned`-adjacent + `mute` varies by build |
| SOAP | `worldserver.conf` `SOAP.Enabled` / `SOAP.IP` / `SOAP.Port` | identical keys |

> The two biggest copy-paste traps: the **`gmlevel` vs `SecurityLevel`** column, and the **default DB name
> prefix** (`acore_` vs none). Translate both when porting any SQL between cores.

---

## Your security checklist
- [ ] mod-anticheat installed; detectors on; tuned after a week of logs; action = ban
- [ ] Warden enabled as far as the core supports
- [ ] **Every reward/currency/loot script validates server-side** (never trusts the client)
- [ ] `WrongPass.*` brute-force auto-ban configured in authserver.conf
- [ ] Strict names, idle-connection drop, DBC enforcement on
- [ ] GMs tiered / RBAC (worldserver **restarted**, not reloaded); staff use separate accounts; GM presence hidden; commands audited (see [staff & moderation](#40-staff-moderation))
- [ ] **MySQL localhost-only + non-root limited user**; `mysql_secure_installation` run; read-only website user
- [ ] Servers run as non-root; firewall = only 3724/8085; fail2ban; SSH key-only; everything updated
- [ ] Website behind Cloudflare; SOAP localhost-only; endpoints rate-limited
- [ ] Accounts SRP6-hashed; 2FA/email + password-change security; minimal data collected
- [ ] Backups running and a restore tested

---

## ✅ You learned
- **Defense in depth** across network, anti-cheat, power, database, host, and accounts.
- The **full anti-cheat + Warden toggle list**, brute-force auto-ban (`WrongPass.*`), and exploit/spam
  hardening toggles — each with what it does and why.
- **Server-authoritative** scripting as the non-negotiable mindset.
- GM tiering/**RBAC**/auditing, **database hardening** (localhost, non-root, limited users), **host
  hardening** (non-root, firewall, fail2ban, SSH), and the **website/DDoS edge** (Cloudflare).
- The **tools** and **techniques to try**, plus a complete checklist.

Next: [Performance & Scaling](#34-performance) — keep it fast as it grows.
