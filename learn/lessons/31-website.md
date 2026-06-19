<!-- pass2-complete -->
# Account & Website Integration

> **The one idea:** a WoW client never sends your password — it proves it knows the password using the
> **SRP6 salt + verifier** stored in the auth DB. Your website's only job for registration is to write those
> two blobs *exactly* the way the core expects; everything else (login, mail, status, vote rewards) is just
> reading the database or asking the live server to do something over **SOAP**.

![How a browser becomes a logged-in character: the website hashes the password into an SRP6 salt+verifier and writes the account row, the player sets realmlist, the authserver verifies via SRP6 and hands back the realm list, and the worldserver puts them in the world; SOAP lets the website run in-game commands](assets/31-website.svg)

This lesson is the *complete* tour of the web/account side of a 3.3.5a realm: where accounts physically live,
the exact SRP6 hashing math (and the three subtle ways people get it wrong), how to build a registration page,
how **SOAP** lets a web button run real in-game commands, the CMS landscape, the **realmlist** chain that
actually connects a player, and every account/realm column you can toggle. Read [Engine Setup](#01-engine)
for where the databases and conf files live, and pair this with [Security](#33-security) — the website is the
single most-attacked surface you own.

> 💡 **Naming caveat:** AzerothCore prefixes its databases `acore_` (`acore_auth`, `acore_characters`,
> `acore_world`); TrinityCore uses bare names (`auth`, `characters`, `world`). The *table and column* names
> below are the same on both unless called out. Examples use AzerothCore names — adjust the DB prefix for TC.

---

## The three databases (and which one the website touches)

A 3.3.5 core splits its data across three MySQL databases. Knowing which one a feature lives in tells you
exactly what your website should read or write:

| Database | Holds | Website use |
|---|---|---|
| `acore_auth` | accounts, passwords (salt/verifier), bans, **realmlist**, account access levels | **register** (write `account`), status (read `realmlist`), bans |
| `acore_characters` | characters, guilds, mail, inventory, gear, achievements | **armory** (read-only), online-player count, ladders |
| `acore_world` | the static game world: items, creatures, quests, loot | rarely — only if you build an item/quest database browser |

**Registration writes to one table:** `acore_auth.account`. Login, armory, and status read from the auth and
characters DBs. Vote/mail rewards usually go through **SOAP** (below) so the live server does the work and
keeps its caches correct.

> ⚠️ Your website should connect with a **dedicated, least-privilege MySQL user** — registration needs only
> `INSERT`/`SELECT` on `account`; armory needs only `SELECT` on `characters`. Never let the website log in as
> the same all-powerful user the cores use. See the read-only/limited-user setup in
> [`files/31-website-account-admin.sql`](files/31-website-account-admin.sql) and [Security](#33-security).

---

## How a password actually works: SRP6 on 3.3.5

WoW 3.3.5 uses **SRP6** (Secure Remote Password). The point of SRP is that **the plaintext password is never
transmitted and never stored.** Instead:

1. When you register, the server stores a random **salt** (32 bytes) and a **verifier** (32 bytes) derived
   from your password.
2. When you log in, the client and authserver run a challenge/response that proves the client knows the
   password *without ever sending it*, using those two blobs.

So your registration page's entire cryptographic job is: **compute the correct salt + verifier and INSERT
them.** The math (3.3.5 parameters are fixed):

```
N (prime) = 894B645E89E1535BBDAD5B8B290650530801B18EBFBF5E8FAB3C82872A3E9BB7
g (generator) = 7

h1       = SHA1( UPPER(username) : UPPER(password) )           # raw 20 bytes
x        = SHA1( salt || h1 )  read as a LITTLE-ENDIAN integer
verifier = g ^ x  (mod N)      stored as 32-byte LITTLE-ENDIAN, zero-padded
salt     = 32 random bytes,    stored as a 32-byte blob
```

### The three ways people break SRP6 (memorize these)

| Mistake | Symptom | Fix |
|---|---|---|
| Not **uppercasing** username AND password before hashing | account exists but "incorrect password" forever | `strtoupper()` both before SHA1 |
| Wrong **byte order** (treating hashes/verifier as big-endian) | login always fails | salt/verifier are **little-endian** 32-byte blobs |
| Storing salt/verifier as **hex text** instead of **binary** | login fails / weird rows | columns are `varbinary(32)` — insert raw bytes (PDO `PARAM_LOB`) |

A complete, commented, copy-paste registration script (PHP, `gmp` extension) is here:
[`files/31-website-srp6-register.php`](files/31-website-srp6-register.php). It validates input, rejects
duplicates, and inserts a correctly-hashed row.

> 💡 **The lazy-but-correct shortcut:** if SRP6 in your language scares you, don't hash at all on the website —
> have the website call **`account create <user> <pass>` over SOAP** (below) and let the *core itself* do the
> hashing. It is guaranteed correct because it's the same code the game uses, and you never touch crypto.

> ⚠️ Very old guides mention a `sha_pass_hash` column (a plain `SHA1(USER:PASS)` from early cores). Modern
> 3.3.5 AzerothCore/TrinityCore use **salt + verifier** — there is no `sha_pass_hash`. If a tutorial tells you
> to write that column, it's out of date and your logins will fail.

📸 *Screenshot slot: the `account` table in HeidiSQL showing the binary `salt` and `verifier` columns for a test account → save as assets/shots/31-website-1.png*

---

## The `acore_auth.account` table — every column worth knowing

When you register or administer accounts you touch these columns. Full list with what each does:

| Column | What it is | Why / example |
|---|---|---|
| `id` | auto PK | referenced by `account_access`, `account_banned`, characters' `account` |
| `username` | the login name, **stored UPPERCASE** | must match what the client uppercases or login fails |
| `salt` | 32-byte random blob | half of the SRP6 secret; unique per account |
| `verifier` | 32-byte blob | `g^x mod N`; the other half — proves the password |
| `email` | optional address | collect it for password-reset / 2FA flows |
| `reg_mail` | the email at registration | anti-fraud bookkeeping; usually = `email` |
| `joindate` | created timestamp | "member since" on the site |
| `last_login` | last successful login | activity stats, inactive-account cleanup |
| `last_ip` | last login IP | used by IP-lock and abuse investigation |
| `failed_logins` | bad-password counter | feeds brute-force auto-ban (see [Security](#33-security)) |
| `locked` | `1` = lock to `last_ip` | anti-theft: stolen creds fail from a new IP |
| `lock_country` | 2-letter country code | anti-theft: account only works from that country |
| `expansion` | content cap: `0` vanilla, `1` TBC, **`2` WotLK** | set **2** or players can't use 3.3.5 content |
| `mutetime` / `mutereason` | chat mute until-time | moderation without a full ban |
| `online` | `1` while logged in | live "who's on" without scanning characters |
| `os` | client OS string (`Win`/`OSX`) | diagnostics |
| `session_key_auth` (TC: `sessionkey`) | the SRP session key for the current login | **never touch from a website**; the core writes/clears it. Don't `INSERT` it on register |
| `totaltime` | seconds the account has spent online | "playtime" stats; activity ranking |
| `recruiter` | id of the account that referred this one | Recruit-A-Friend; `0` if none |
| `token_key` (AC: `totp_secret`) | TOTP/2FA shared secret | if you build web 2FA, this is the column the authserver checks |
| `flags` | account-level bit flags (per core) | rarely set by hand; leave `0` unless a feature needs it |
| `email_verif` / `failed_logins` window | verification + lockout bookkeeping | gate features behind a verified email |

> 💡 **Columns you must NOT write on registration:** `session_key_auth`/`sessionkey`, `last_ip`, `last_login`,
> `online`, `failed_logins`. The core manages all of these at login time. A register page that tries to set
> them will either be ignored (best case) or break the login handshake. Insert only `username`, `salt`,
> `verifier`, `email`, `reg_mail`, and `expansion`; let every other column default.

**Related auth tables your site/admin will touch:**

| Table | Purpose | Example use |
|---|---|---|
| `account_access` | maps account → `gmlevel` per `RealmID` (`-1` = all realms) | grant staff powers from a web panel |
| `account_banned` | account-level bans with `bandate`/`unbandate`/`active` | web "ban this account" button |
| `ip_banned` | banned IP addresses | block a brute-force source |
| `realmlist` | the realms the authserver advertises | status page + connection setup |
| `realmcharacters` | per-account character count per realm | character-cap enforcement / display |
| `uptime` | historical realm uptime samples | uptime graph on the website |

Admin SQL for all of the above (grant GM, ban, lock, set email, create limited users) is in
[`files/31-website-account-admin.sql`](files/31-website-account-admin.sql).

---

## Creating accounts — the three routes

### 1. In-game / console (for GMs and testing)
Fast, always correct (the core hashes it), but obviously not public:
```
account create <user> <pass>
account set gmlevel <user> 3 -1
account set password <user> <newpass> <newpass>
account set addon <user> 2          # set expansion to WotLK
```
Great for staff accounts and quick test characters. Not how 500 strangers sign up.

### 2. Website registration page (the real solution)
Your backend computes the SRP6 salt + verifier and inserts the row — see the section above and
[`files/31-website-srp6-register.php`](files/31-website-srp6-register.php). This is the canonical way to let
the public register. Validate input, rate-limit, add a CAPTCHA, and serve over HTTPS.

### 3. SOAP `account create` (no crypto on your side)
The website POSTs a SOAP request; the *worldserver* runs `account create` and hashes correctly. Zero crypto
risk, but the worldserver must be running and SOAP enabled. Covered next.

| Route | Hashing done by | Needs server online? | Good for |
|---|---|---|---|
| Console/`.account` | core | yes | staff, testing |
| Website SRP6 page | your code | no (just DB) | public signup, fastest UX |
| Website via SOAP | core | yes | public signup with zero crypto code |

---

## SOAP — letting your website command the live server

**SOAP** is a small XML-RPC listener inside the worldserver. It exposes exactly **one** method,
`executeCommand`, which runs any console/GM command string and returns its text output. That single method is
enough to do almost anything from the web: create accounts, send mail with item/gold rewards, announce,
kick, ban, teleport, reload tables.

Enable it in `worldserver.conf` (full file: [`files/31-website-soap-config.conf`](files/31-website-soap-config.conf)):

| `worldserver.conf` key | Set to | Why |
|---|---|---|
| `SOAP.Enabled` | `1` | master switch; off by default |
| `SOAP.IP` | `127.0.0.1` | **localhost only** — never expose this port to the internet |
| `SOAP.Port` | `7878` | the TCP port your website connects to |

Then make a dedicated GM account for the website to authenticate as:
```
account create soapbot a-long-random-password
account set gmlevel soapbot 3 -1
```

Your backend connects as that account and calls `executeCommand`. A complete PHP SOAP client with worked
examples (announce, account create, mail) is in
[`files/31-website-soap-client.php`](files/31-website-soap-client.php).

**SOAP namespace differs by core:** the `uri` in your SOAP client is **`urn:AC`** for AzerothCore and
**`urn:TC`** for TrinityCore. Everything else is identical.

**What you can drive over SOAP (examples):**

| Command (via `executeCommand`) | Does | Web feature it powers |
|---|---|---|
| `account create <u> <p>` | make an account (core-hashed) | crypto-free registration |
| `account set gmlevel <u> 3 -1` | grant staff | promote from a web admin panel |
| `send mail "<char>" "<subj>" "<body>"` | in-game mail | "message of the day" / support replies |
| `send items "<char>" "<subj>" "<body>" <id>:<qty>` | mail an item | vote/donation reward delivery |
| `send money "<char>" "<subj>" "<body>" <copper>` | mail gold | donation/vote gold |
| `announce <text>` | server-wide message | website "broadcast" button |
| `server info` | uptime/player count | live status without DB polling |
| `kick <char>` / `ban account <u> <time> <reason>` | moderation | web moderation panel |
| `reload <table>` | hot-reload a world table | apply web-CMS content edits live |

> ⚠️ SOAP is **god-mode over HTTP**. Anyone who reaches the port and knows the GM creds owns your realm. Keep
> `SOAP.IP = 127.0.0.1`, run the website on the same box, store the SOAP password outside the web root, and
> **sanitise every command string** you build from user input — a name like `Bob"; ban account admin` is an
> injection. See [Security](#33-security).

📸 *Screenshot slot: a browser hitting your "Announce" web button and the worldserver console printing the announcement → save as assets/shots/31-website-2.png*

---

## The realmlist chain — what actually connects a player

Registration is half the battle; the player still has to *reach* your realm. The connection flow:

1. The client reads `realmlist.wtf` → connects to your **authserver on port 3724**.
2. The authserver runs the SRP6 challenge against the `account` row.
3. On success, the authserver hands back the **realm list** from the `realmlist` table.
4. The client connects to that realm's **worldserver (port 8085 by default)** and enters the world.

**Two halves you must get right:**

### a) The `realmlist` table (server side, in `acore_auth`)
The `address` column must be reachable *by the player's machine*. This is the #1 "unable to connect" cause.

| `realmlist` column | What it is | Set to |
|---|---|---|
| `id` | realm id | `1` for a single realm |
| `name` | realm name in the client list | your realm's display name |
| `address` | host/IP the client connects to | LAN IP, **public IP**, or domain |
| `localAddress` | address for LAN clients (split-horizon) | the server's LAN IP |
| `localSubnetMask` | which clients count as "local" | usually `255.255.255.0` |
| `port` | worldserver port | `8085` (NOT the auth 3724) |
| `icon` / `flag` | display type & flags | `0` normal, `1` PvP, `6` RP; flag `0x04` = OFFLINE |
| `timezone` | grouping category in the list | `1` (Development) for tests |
| `allowedSecurityLevel` | min gmlevel allowed to log in | `0` everyone, `3` staff-only (maintenance) |
| `population` | Low/Med/High float | `0.0` = Low |
| `gamebuild` | client build | `12340` = 3.3.5a |

**`icon` values (the realm "type" label in the client list):**

| `icon` | Shows as | Why / example |
|---|---|---|
| `0` | Normal (PvE) | default for most realms |
| `1` | PvP | open-world PvP realm |
| `4` | Normal (RP) | roleplay tag |
| `6` | RP-PvP | roleplay + PvP tag |
| `8` | (special/event) | rarely used; cosmetic only |

**`flag` is a *bitmask*, not a single value — OR the bits together:**

| `flag` bit | Meaning | Why / example |
|---|---|---|
| `0x01` | Version mismatch / Invalid | usually leave off |
| `0x02` | Offline | realm greyed out in the list |
| `0x04` | Specify build (shows version) | display the build string |
| `0x20` | New players | "Recommended for new players" tag |
| `0x40` | Recommended | "Recommended" tag |
| `0x100` | Full | shows the realm as full |

> 💡 The authserver **auto-sets the Offline bit** when the worldserver is down, so you normally leave `flag = 0`
> (or `2` to force-grey it for maintenance). Don't confuse `icon` (the *type* word) with `flag` (the *state*
> bits) — `icon = 1` makes a PvP realm; `flag = 2` makes it appear offline.

Worked SQL (point the realm at a public IP, lock to staff for maintenance, add a second realm) is in
[`files/31-website-realmlist.sql`](files/31-website-realmlist.sql).

### b) `realmlist.wtf` (client side, what players edit)
The player edits `<WoW>\Data\enUS\realmlist.wtf` to a single line:
```
set realmlist 203.0.113.10
```
Give players the file pre-made — see [`files/31-website-realmlist.wtf`](files/31-website-realmlist.wtf).
Whatever address you put here must match (or resolve to) the server's `realmlist.address`.

| Player situation | `realmlist.wtf` value | Also needed |
|---|---|---|
| Same PC as the server | `127.0.0.1` | nothing |
| Same home network | server's LAN IP (e.g. `192.168.1.50`) | — |
| Over the internet | your public IP or a domain | **port-forward 3724 + 8085** on the router |

> 💡 **Ship realmlist.wtf in your launcher/installer** so players never hand-edit it. Your WoW HD Remaster work
> already builds a launcher (CheekyLauncher) — drop the correct `realmlist.wtf` in and lock the locale folder
> read-only so an auto-reset can't clobber it. This kills the most common support ticket.

> ⚠️ Ports: **3724** = authserver, **8085** = worldserver, **7878** = SOAP (localhost only), **3306** = MySQL
> (localhost only). Forward only 3724 + 8085 to the internet. Exposing 3306 or 7878 is how realms get owned.

---

## Complete worked example — from "core is running" to "a stranger is in Stormwind, and a vote mailed them gold"

This is the whole thing, in order, no gaps. AzerothCore names shown; for TrinityCore drop the `acore_` prefix
and use SOAP `uri` `urn:TC`. The full transcript is downloadable as
[`files/31-website-end-to-end.sh`](files/31-website-end-to-end.sh).

**Step 0 — prove the realm works *before* touching the web.** In the worldserver console:
```
server info                       # should print uptime + player count
account create gmtest gmtest
account set gmlevel gmtest 3 -1
```
Log in with the client as `gmtest`. If that fails, fix the realm first — a website cannot fix a broken realm.

**Step 1 — point the realm at a reachable address** (run in `acore_auth`):
```sql
UPDATE realmlist SET
  name = 'My Realm',
  address = '203.0.113.10',        -- your PUBLIC IP or domain
  localAddress = '192.168.1.50',   -- your LAN IP (split-horizon)
  localSubnetMask = '255.255.255.0',
  port = 8085,                     -- worldserver, NOT 3724
  icon = 0, timezone = 1,
  allowedSecurityLevel = 0,        -- 0 = everyone may log in
  gamebuild = 12340                -- 3.3.5a
WHERE id = 1;
```
Router: forward TCP **3724 + 8085** only. Never forward 3306 or 7878.

**Step 2 — make a least-privilege MySQL user for the site** (run as root):
```sql
CREATE USER 'web_reg'@'localhost' IDENTIFIED BY 'CHANGE_ME_long_random';
GRANT SELECT, INSERT ON acore_auth.account           TO 'web_reg'@'localhost';
GRANT SELECT          ON acore_auth.realmlist        TO 'web_reg'@'localhost';
GRANT SELECT          ON acore_characters.characters TO 'web_reg'@'localhost';
FLUSH PRIVILEGES;
```

**Step 3 — enable SOAP, then RESTART the worldserver** (SOAP settings are read at boot; `reload config` does
*not* pick them up). In `worldserver.conf`:
```
SOAP.Enabled = 1
SOAP.IP      = 127.0.0.1
SOAP.Port    = 7878
```
Then make the website's GM account in the console, and smoke-test from the server box:
```
account create soapbot a-long-random-soap-password
account set gmlevel soapbot 3 -1
```
```bash
curl -s http://127.0.0.1:7878/ -u soapbot:a-long-random-soap-password \
  -H 'Content-Type: text/xml' \
  -d '<?xml version="1.0" encoding="UTF-8"?>
<SOAP-ENV:Envelope xmlns:SOAP-ENV="http://schemas.xmlsoap.org/soap/envelope/" xmlns:ns1="urn:AC">
  <SOAP-ENV:Body><ns1:executeCommand><command>server info</command></ns1:executeCommand></SOAP-ENV:Body>
</SOAP-ENV:Envelope>'
```
A `200` with uptime text = working. `401` = bad creds. *Connection refused* = `SOAP.Enabled=0` or you didn't
restart.

**Step 4 — a stranger registers.** The page runs [`files/31-website-srp6-register.php`](files/31-website-srp6-register.php),
which uppercases user+pass, makes a 32-byte salt, computes the verifier little-endian, and inserts **only**:
```sql
INSERT INTO account (username, salt, verifier, email, reg_mail, expansion)
VALUES ('ALICE', :salt, :verifier, 'alice@x.com', 'alice@x.com', 2);   -- expansion 2 = WotLK
```

**Step 5 — verify the row is correct** (run in `acore_auth`):
```sql
SELECT username, LENGTH(salt) AS s, LENGTH(verifier) AS v, expansion
FROM account WHERE username = 'ALICE';
-- Expect:  ALICE | 32 | 32 | 2
```
If `s`/`v` come back **64**, you stored hex *text* — login will fail. Re-insert as binary (PDO `PARAM_LOB`).

**Step 6 — Alice connects.** She sets `<WoW>\Data\enUS\realmlist.wtf` to one line `set realmlist 203.0.113.10`
(ship this via your launcher so she never edits it). She logs in `alice`/`hunter2` → SRP6 passes → realm list
appears → she clicks it → **in-game result: she's at the character screen and creates a character standing in
the starting zone.** The website made a playable account end-to-end.

**Step 7 — Alice votes; she's mailed 10 gold, exactly once.** The toplist's signed callback hits
[`files/31-website-vote-reward.php`](files/31-website-vote-reward.php), which records the vote then SOAPs:
```
send money "Alicechar" "Thanks for voting!" "Here is 100000 copper" 100000
```
**In-game result:** mail with 10 gold (100000 copper). Replaying the same callback sends *nothing* — the
anti-farm guarantee.

**Step 8 (optional) — maintenance mode from a web button, no restart:**
```sql
UPDATE realmlist SET allowedSecurityLevel = 3 WHERE id = 1;   -- closed (staff only)
UPDATE realmlist SET allowedSecurityLevel = 0 WHERE id = 1;   -- open again
```
The authserver reads this live on each login attempt — no reload needed.

---

## Status, armory, vote & donation features

Once accounts and realmlist work, the rest of a community site is mostly **reading the DB** and occasionally
**SOAP**. A read-only PHP example covering status + armory is in
[`files/31-website-status-armory.php`](files/31-website-status-armory.php).

| Feature | How it works | Source |
|---|---|---|
| **Realm online?** | TCP-connect to worldserver port `8085` (robust); or read `realmlist.flag` | port check is best |
| **Players online** | `SELECT COUNT(*) FROM characters WHERE online = 1` | characters DB (read-only) |
| **Armory / profiles** | read `characters` (name, level, race, class, gear, guild) | characters DB (read-only) |
| **Ladders / top players** | `ORDER BY level, totaltime` (PvP: `totalKills`, arena teams) | characters DB |
| **Uptime graph** | sample `uptime` table or poll `server info` | auth DB / SOAP |
| **Vote rewards** | confirm vote via the toplist's callback, record once, SOAP-mail the reward | your DB + SOAP |
| **Donations** | payment webhook → record → SOAP-mail item/gold or set a flag | your DB + SOAP |

A safe vote-reward flow (verify the callback, grant **once**, deliver via SOAP) is in
[`files/31-website-vote-reward.php`](files/31-website-vote-reward.php).

> ⚠️ **Reward = server-authoritative.** Never grant a reward just because the browser asked. Only grant after
> the *vote site's signed callback* confirms it, and record each vote so it can't be claimed twice. The
> [Security](#33-security) lesson hammers this; a "claim reward" endpoint that trusts the client gets farmed
> instantly.

> 💡 `characters.race` and `class` are numeric IDs (1 = Human, 2 = Orc … 1 = Warrior, 2 = Paladin …). Map them
> to names/icons in your armory. See [Races](#21-races) and [Classes & Talents](#22-classes-talents) for the
> full id lists.

---

## CMS options — don't reinvent the panel

You rarely need to write all of this from scratch. Mature community panels handle registration, armory,
vote, donations, store, and admin out of the box. The landscape:

| CMS / panel | Stack | Notes |
|---|---|---|
| **AzerothCore CMS (acore-cms / community panels)** | PHP | purpose-built for AzerothCore; registration + vote + store |
| **WoW-CMS** | PHP | popular open-source panel; SRP6 registration, armory, news, vote, donate |
| **WoWRegister-style minimal scripts** | PHP | tiny "just registration" pages when you only need signup |
| **Custom (the files in this lesson)** | any | full control; you own the SRP6 + SOAP code |

| What a good CMS gives you | Why it matters |
|---|---|
| Correct SRP6 registration | no crypto mistakes; logins just work |
| SOAP integration | vote/donation rewards delivered in-game automatically |
| Armory + status | community features players expect |
| Admin panel + RBAC | manage accounts/bans without raw SQL |
| Vote/donation modules | growth + sustainability (see [Growth](#41-growth)) |

> 💡 **Pick a CMS that already targets your core's SRP6 + DB layout.** A panel written for a different
> emulator may use the wrong hashing or table names. When in doubt, the registration test is simple: register
> on the site, then log in with the game client — if it works, the hashing is correct.

> ⚠️ Whatever CMS you choose, run it behind **HTTPS** and **Cloudflare** (hides your origin IP, absorbs
> floods, free TLS). Keep it on a **separate box from the game server** if you can, so a web compromise
> doesn't reach the realm. See [Security](#33-security) and [Hosting](#39-hosting).

---

## Tools

| Tool | What it does | Where to get it |
|---|---|---|
| **HeidiSQL** | inspect/edit the auth & characters DBs (view binary salt/verifier, run admin SQL) | heidisql.com (Windows) |
| **MySQL Workbench / DBeaver** | cross-platform DB GUI alternative | mysql.com / dbeaver.io |
| **PHP + `gmp` extension** | run the SRP6 registration script (big-integer math) | php.net (enable `gmp`) |
| **WoW-CMS / AzerothCore community panels** | ready-made registration/armory/vote/store | the project's GitHub |
| **SOAP UI / curl** | manually test your SOAP endpoint before wiring the site | soapui.org / curl |
| **Cloudflare** | HTTPS, DDoS shield, hides origin IP for the website | cloudflare.com (free tier) |
| **A vote toplist (e.g. a WoW server list)** | drives traffic; provides the vote callback | the toplist's site |
| **CheekyLauncher (your launcher)** | ships `realmlist.wtf` so players never mis-edit it | your WoW HD Remaster build |

## Things to try

- **Register on the site, then log in with the client.** The end-to-end proof your SRP6 is correct. If it
  works, you've got the hard part done.
- **Break SRP6 on purpose** on a test account: skip the uppercasing, or store the verifier big-endian, and
  watch login fail. Then fix it. This cements *why* each step matters.
- **Crypto-free registration via SOAP:** wire your register form to call `account create` over SOAP instead of
  hashing yourself. Compare the resulting row to a SRP6-page row — identical.
- **A "server announce" web button** that calls `announce` over SOAP — the fastest way to confirm SOAP works
  end-to-end (you'll see it in-game instantly).
- **Maintenance mode from the web:** a button that runs `UPDATE realmlist SET allowedSecurityLevel = 3` (lock
  to staff) and another that sets it back to `0`. Instant "down for maintenance" without restarting.
- **Split-horizon realmlist:** set `localAddress` to your LAN IP and `address` to your public IP, then connect
  from both a LAN PC and an external one — both work without changing each client's `realmlist.wtf`.
- **Read-only armory user:** create the `web_read` MySQL user from
  [`files/31-website-account-admin.sql`](files/31-website-account-admin.sql), point the armory script at it,
  and confirm a write attempt is denied — your blast-radius safety net.
- **A safe vote-reward loop:** register a test vote, confirm the reward mails in-game once, then replay the
  same callback and confirm it is *not* rewarded twice.

---

## AzerothCore vs TrinityCore — what differs here

| Thing | AzerothCore | TrinityCore |
|---|---|---|
| DB names | `acore_auth`, `acore_characters`, `acore_world` | `auth`, `characters`, `world` |
| SOAP namespace `uri` | `urn:AC` | `urn:TC` |
| SRP6 (salt + verifier) | identical | identical |
| `account` columns | identical (salt/verifier/expansion/locked/…) | identical |
| `realmlist` table & realmlist.wtf | identical | identical |
| Default ports (3724/8085/7878/3306) | identical | identical |

In short: the *crypto, tables, ports, and realmlist* are the same — only the **DB prefix** and the **SOAP URI**
change between the two cores.

A few finer points that bite people who copy a script written for the *other* core:

| Thing | AzerothCore | TrinityCore |
|---|---|---|
| 2FA / TOTP column | `account.totp_secret` (when enabled) | `account.token_key` |
| Session-key column | `account.session_key_auth` | `account.sessionkey` |
| Set expansion in console | `account set addon <user> 2` | `account set addon <user> 2` (same) |
| GM levels (SEC_*) | 0 player, 1–2 mod, 3 GM/admin (configurable) | same scale, configurable in `worldserver.conf` |
| Web reads online count | `acore_characters.characters.online` | `characters.characters.online` |

---

## Troubleshooting — if it didn't work

| Symptom | Likely cause | Fix |
|---|---|---|
| Account exists, client says **"Incorrect password"** every time | username and/or password not uppercased before hashing, OR salt/verifier stored big-endian | uppercase BOTH, store salt+verifier **little-endian**; re-register one test account and confirm `LENGTH(salt)=32` |
| Login fails, `LENGTH(salt)`/`LENGTH(verifier)` returns **64** | you stored hex *text*, not binary | insert as raw bytes — PDO `PARAM_LOB`; column is `varbinary(32)` |
| Logs in fine but **can't enter WotLK zones / sees TBC content cap** | `expansion` left at `0` or `1` | `UPDATE account SET expansion = 2`, or set it on register |
| Client reaches login but **"Unable to connect"** at the realm list | `realmlist.address` not reachable by the player, or 8085 not forwarded | set `address` to the public IP/domain; forward **8085** as well as 3724 |
| Realm shows **greyed-out / Offline** in the list | worldserver down, OR `realmlist.flag` has the `0x02` bit set | start the worldserver; set `flag = 0` |
| SOAP call returns **401 Unauthorized** | wrong GM creds, or the soap account lost gmlevel | re-check user/pass; `account set gmlevel soapbot 3 -1` |
| SOAP call **"Connection refused"** | `SOAP.Enabled=0`, or you edited the conf but didn't **restart** the worldserver | set `SOAP.Enabled=1`, restart (not `reload config`) |
| Vote reward **mails twice** (or is farmed) | you grant on the browser request, or don't record the vote | grant only on the *signed callback* and record each vote so it can't replay |
| `send items`/`send money` does nothing | character name misspelled/offline, or wrong quoting | exact character name in quotes; the mail arrives next time they check mail |
| LAN players can't connect but internet players can (or vice-versa) | `localAddress`/`localSubnetMask` wrong for split-horizon | set `localAddress` to the LAN IP, mask `255.255.255.0` |
| Website can register but **armory shows nothing** | armory user lacks SELECT on `characters`, or you're reading the auth DB | grant SELECT on `acore_characters.characters`; armory data is in the **characters** DB |

---

## Common mistakes & gotchas

- **Reload vs restart for SOAP.** `SOAP.Enabled/IP/Port` are read **only at worldserver boot**. Editing the
  conf and running `reload config` will *not* turn SOAP on — you must restart the worldserver.
- **`reload` works for world tables, not auth.** `reload <table>` over SOAP hot-reloads *world* DB content
  (creatures, loot…). It does **not** apply changes to `account`/`realmlist` — those are read live by the
  authserver anyway, so no reload is needed there.
- **Uppercase BOTH username and password.** Forgetting either side of `SHA1(UPPER(user):UPPER(pass))` is the
  single most common SRP6 bug.
- **Little-endian, binary, 32 bytes.** Salt and verifier are little-endian raw bytes in `varbinary(32)` — not
  hex text, not big-endian. If a column shows 64 chars you stored hex.
- **`icon` (type word) ≠ `flag` (state bitmask).** `icon = 1` = PvP label; `flag = 2` = appears offline. `flag`
  is OR-ed bits, not a single value.
- **`expansion = 2` for WotLK.** Default-created or sloppy inserts leave `0`; the player then can't use 3.3.5
  content.
- **Don't write core-managed columns on register.** `session_key_auth`/`sessionkey`, `last_ip`, `online`,
  `failed_logins` are set by the core at login — leave them defaulted.
- **AC vs TC DB prefix.** Copy-pasted SQL that says `auth.account` will fail on AzerothCore (`acore_auth`).
- **AC vs TC SOAP URI.** `urn:AC` vs `urn:TC` — the wrong one yields an empty/garbled SOAP response.
- **Auth port 3724 vs world port 8085.** `realmlist.port` is the **worldserver** port (8085). Putting 3724
  there breaks entering the world even though login succeeds.
- **Never expose 3306 or 7878.** MySQL and SOAP are localhost-only. Exposing either hands attackers your realm.
- **Sanitise SOAP command strings.** A character name like `Bob"; ban account admin` is a command injection if
  you build the command by string-concatenating user input.
- **`account create` is a tail-friendly fallback.** If your SRP6 code is questionable, registering via SOAP
  `account create` is guaranteed correct because it's the same code the game uses.

---

## FAQ

**Q: Do I really need to implement SRP6 myself, or can I avoid the crypto entirely?**
You can avoid it. Wire your register form to call `account create <user> <pass>` over **SOAP** — the
worldserver hashes it with the exact game code, so it's always correct. The only cost is that the worldserver
must be running and SOAP enabled. The SRP6 page is faster (no server round-trip, works while the world is down)
but you own the crypto.

**Q: My account exists in the DB but the client says the password is wrong. What's the one thing to check?**
Uppercasing. SRP6 hashes `SHA1(UPPER(username):UPPER(password))`. If you skipped `strtoupper()` on either, the
row is valid but the password will never match. After that, check the salt/verifier are 32-byte *binary*
little-endian (`LENGTH(salt) = 32`, not 64).

**Q: Is `sha_pass_hash` still a thing? An old guide says to write it.**
No. That column belonged to very old cores. Modern 3.3.5a AzerothCore/TrinityCore use **salt + verifier** and
have no `sha_pass_hash`. Any guide telling you to write it is out of date and your logins will fail.

**Q: Where do password resets and email verification live — auth or characters DB?**
Auth. The account, its email, and (if you enable it) the TOTP/2FA secret all live in `acore_auth.account`.
Resets rewrite `salt` + `verifier` (same math as registration). Armory/online stats live in the **characters**
DB; never mix the two for a reset.

**Q: How do I deliver a donation/vote reward safely?**
Server-authoritative, granted once. Verify the *vote site's signed callback* (never trust the browser), record
the vote/payment so it can't replay, then deliver via SOAP `send items`/`send money`. See
[`files/31-website-vote-reward.php`](files/31-website-vote-reward.php) and [Security](#33-security).

**Q: Players keep saying "unable to connect" even though I can log in locally. Why?**
Two separate addresses must both be right. The client's `realmlist.wtf` points at your **authserver** (3724);
after login the authserver hands back `realmlist.address`, and the client then connects to the **worldserver**
(8085). If `realmlist.address` is `127.0.0.1` or a LAN IP, remote players can't reach the world even though
auth succeeded. Set it to your public IP/domain and forward both 3724 and 8085.

**Q: Can I run the website on a different machine than the game server?**
Yes, and you should if you can — a web compromise then can't directly reach the realm. But SOAP must stay
`127.0.0.1`, so the web box can't call SOAP across the network. Either keep a tiny SOAP-relay on the game box,
tunnel SOAP over SSH/VPN, or do registration via the SRP6 page (DB-only) and use SOAP only from a script on the
game box. Never just change `SOAP.IP` to a public address.

**Q: How do I make a staff account from the website without raw SQL?**
Promote over SOAP: `account set gmlevel <user> 3 -1` (the `-1` = all realms). That's exactly what an admin
panel's "make GM" button runs. The mapping account→gmlevel lives in `account_access`.

---

## Your website & account checklist
- [ ] Website connects with a **least-privilege MySQL user** (INSERT/SELECT on `account`; SELECT-only for armory)
- [ ] Registration computes **SRP6 salt + verifier** correctly (uppercase user+pass, little-endian, binary blobs)
- [ ] Verified end-to-end: registered on the site → logged in with the 3.3.5a client
- [ ] `expansion = 2` set on new accounts (WotLK content enabled)
- [ ] SOAP enabled, **`SOAP.IP = 127.0.0.1`**, dedicated GM account, password outside web root
- [ ] All SOAP command strings built from user input are **sanitised**
- [ ] `realmlist.address` is reachable by players; `localAddress`/subnet set for LAN; ports **3724 + 8085** forwarded
- [ ] `realmlist.wtf` shipped to players via launcher/installer (locale folder locked)
- [ ] Status (port check), armory (read-only DB), and vote rewards (verified callback, granted **once**) working
- [ ] Site behind **HTTPS + Cloudflare**; ideally separate box from the game server
- [ ] **3306 (MySQL) and 7878 (SOAP) are NOT exposed** to the internet

---

## ✅ You learned
- Accounts live in **`acore_auth.account`** with **SRP6 salt + verifier** — never plaintext — and the three
  ways people get the hashing wrong (uppercasing, byte order, binary vs hex).
- Every meaningful **`account` and `realmlist` column** and what toggling it does.
- The **three registration routes** (console, SRP6 web page, SOAP `account create`) and when to use each.
- **SOAP**: one `executeCommand` method that lets a web button create accounts, mail rewards, announce, ban —
  locked to localhost with a dedicated GM account.
- The **realmlist chain** (table `address` ↔ client `realmlist.wtf`, ports 3724/8085) that actually connects a
  player, including split-horizon for LAN + internet.
- **Status, armory, and safe vote/donation** features built on read-only DB access plus SOAP.
- The **CMS landscape**, the real **tools**, concrete **experiments**, and the AzerothCore↔TrinityCore
  differences (DB prefix + SOAP URI only).

Next: [Backups & Version Control](#32-backups) — because the auth DB you just filled with accounts is the one
thing you cannot afford to lose.
