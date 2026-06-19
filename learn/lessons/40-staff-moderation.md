<!-- pass2-complete -->
# Staff, Moderation & Community Health

> **The one idea:** moderation is a *pipeline*, not a mood — every incident should flow the same way every
> time (report → triage by role → action → logged with evidence → appealable), and the only way that scales is
> **tiered power, written rules, and ruthless automation** so your volunteers don't burn out holding it all up.

![From report to consequence to appeal: incident sources feed a role-gated triage, which produces a logged in-game action, with an appeal loop and a community-health band beneath it](assets/40-staff-moderation.svg)

A server lives or dies on its community, and that is a *people* problem far more than a code one. You can ship
the best custom content in the world ([Custom Creature](#04-creature), [Dungeons & Bosses](#12-dungeons-bosses),
[Events & Triggers](#27-events-triggers)) and still watch the realm empty out in a month because chat was a
sewer, bans felt random, or the owner exhausted themselves doing everything by hand. This lesson is the
*complete* playbook for the human layer: how to **structure a staff team and ration its power**, write **rules
that actually get enforced**, run **ban / mute / appeal as a logged process**, wire up **in-game and Discord
moderation tooling**, build a **player-report flow**, and keep both the community *and your volunteers* healthy.

Almost every technical control here was introduced in [Security](#33-security) (RBAC, GM tiers, anti-cheat,
the `account_banned`/`ip_banned` tables). This lesson is the **operational** companion: not "what can a GM
account do" but "*who* should hold it, *when* do they use it, and *how do you keep the record straight*."

> 💡 **Config caveat:** exact key names vary by core (AzerothCore vs TrinityCore) and version. Every key is
> documented inline in the `*.conf.dist` files — the names below are the AzerothCore-style names; search your
> `.dist` for the nearest match. RBAC permission *IDs* in particular differ between cores — always confirm with
> `SELECT * FROM rbac_permissions WHERE name LIKE 'command.%';` before copying any number.

---

## 1. Build a staff team — and tier their power

A GM account is god-mode. A careless or rogue staffer can do as much damage as a hacker — spawn gold, wipe a
guild bank, ban a rival, leak account data. So the first rule of staffing is the same as the first rule of
security: **grant the minimum power that does the job, and make every grant auditable.**

### The roles to fill

On a big realm these are separate people; on a small one, one person wears three hats. Be *deliberate* about
which hat is on, because the power attached to each is different.

| Role | What they do | Power they need | Power they must NOT have |
|---|---|---|---|
| **Helper / Trial GM** | greet new players, answer questions, run small events | `.tele`, `.appear`, `.summon`, `.revive`, `.announce` | bans, `.additem`, gold, stat edits |
| **Moderator** | police chat + Discord, triage reports, first-line mutes/kicks | the above + `.mute`, `.kick`, character tempban | account/IP bans, item spawning |
| **Game Master (Senior)** | investigate, issue real bans, handle escalations | full ban toolkit, `.pinfo`, `.unban`, diagnostics | account-access edits (promote/demote) |
| **Developer** | your [ModKit](#01-engine) work — content, modules, SQL | DB + repo access on a **dev realm**, not live god-mode | nothing extra on the live realm |
| **Community Manager** | announcements, events calendar, feedback, polls | Discord roles, `.announce`, no in-game power needed | in-game GM power (decouple comms from god-mode) |
| **Owner / Admin** | the buck stops here: promotions, account access, infra | everything | (this is the one account that holds it all) |

> 💡 **Separate play accounts from staff accounts.** A GM who plays the game on the *same* account will, sooner
> or later, leave god-mode on, fly to a node, or get flagged by your own [anti-cheat](#33-security). Two
> accounts: "Ana" (plays normally) and "Ana-GM" (logs in invisible, does staff work). The presence toggles in
> §6 make the staff account hide by default.

### Vet before you promote, promote slowly

Staff with ban power can torch player trust in an afternoon. Promote from **active, level-headed regulars** you
have watched handle conflict well — not from whoever asks first or donates most. A good ladder: regular →
Helper (events only, 30 days) → Moderator (chat power) → GM (ban power). Each step is *earned* and *reversible*.

### Implementing tiers with RBAC (the technical bit)

AzerothCore's **RBAC** (Role-Based Access Control) is how you grant *specific commands* to a security level
instead of a blanket "level 2 can do everything level 2 can do." A Helper role gets `.tele`/`.revive` but not
`.ban`/`.additem`. It lives in the `rbac_*` tables in the **auth** database and is reloaded in-game with
`.reload rbac`.

The full tiered grant — Helper, Moderator, GM, plus per-account deny overrides — is in
[40-staff-moderation-rbac.sql](files/40-staff-moderation-rbac.sql). Set an account's tier with
`.account set gmlevel <user> <level> -1` (the trailing `-1` means "all realms").

> ⚠️ **TrinityCore difference:** TrinityCore uses the same `rbac_*` schema and `.rbac` command family, but the
> numeric permission IDs differ from AzerothCore and between TC versions. Never trust a hard-coded ID — list
> them first. Older "gmlevel-only" setups (no RBAC) still work on both cores via `account_access.gmlevel`, but
> RBAC is strictly better for least-privilege staffing.

### What the gmlevel numbers actually mean

`account_access.gmlevel` (the legacy, pre-RBAC dial that still gates `GM.*Level` config keys) maps to these
security levels on stock 3.3.5 cores. RBAC overlays *which commands* a level holds; the number still decides
visibility, `/who`/`.gmlist` filtering, and "can act on equal/higher staff."

| gmlevel | Stock name | Map to your roles | Why / example |
|---|---|---|---|
| `0` | Player | regular + a staffer's **play** account | the default; no commands. Staff play on a 0-level account |
| `1` | Moderator | Helper / Trial GM | minor commands; appears as `[GM]` only if `GM.Chat` on |
| `2` | Game Master | Moderator → GM | the workhorse staff level; gets mutes/kicks/bans via RBAC |
| `3` | Senior GM / Admin | senior GM | hidden from `/who` & `.gmlist` if you set `GM.In*List.Level=3` |
| `4`+ | Console / Owner | Owner / Admin | highest; reserve one account; never the Discord-bridge account |

> 💡 **Set `RealmID` deliberately.** `account_access.RealmID = -1` grants the level on **every** realm; a specific
> realm id scopes it to one. A frequent "my RBAC change didn't work" cause is a grant on the wrong realm row.

### Example RBAC permission rows (confirm the IDs on YOUR core)

These are the *kinds* of permissions you grant per tier. The numeric `permissionId` differs between AzerothCore
and TrinityCore and across versions — always resolve names to IDs first with
`SELECT id, name FROM rbac_permissions WHERE name LIKE 'command.%';`.

| Permission name (resolve to id) | Grant to | Why / example |
|---|---|---|
| `command.tele`, `command.appear`, `command.summon`, `command.revive` | Helper+ | move to/around players, fix the stuck — no abuse surface |
| `command.announce`, `command.gm.visible` | Helper+ | run events, work unseen |
| `command.mute`, `command.unmute`, `command.kick` | Moderator+ | first-line chat enforcement (ladder steps 2–4) |
| `command.ban.character`, `command.baninfo`, `command.banlist` | Moderator+ | scoped/tempbans + reviewing records |
| `command.ban.account`, `command.ban.ip`, `command.unban` | GM (senior) only | account/IP bans and reversals are high-stakes |
| `command.pinfo`, `command.lookup`, `command.freeze` | GM (senior) only | investigation tools that expose account/IP data |
| `command.additem`, `command.modify.money`, `command.account.set.gmlevel` | **deny to all but Owner** | the levers that wreck the economy or escalate privilege |

📸 *Screenshot slot: the output of `.rbac account list` for a Helper account, showing it has `.tele` granted but `.ban` denied → save as assets/shots/40-staff-moderation-1.png*

---

## 2. Rules that actually get enforced

Unenforced rules are worse than no rules — they teach players that the line is fake. Two principles: **write
them down where everyone sees them**, and **attach a consistent consequence to each** so moderation is a
lookup, not a vibe.

### Where the rules live

| Location | Config / channel | Why |
|---|---|---|
| In-game **MOTD** | `Motd` in `worldserver.conf` (`.reload config` or restart) | the one-line reminder every player sees on login |
| In-game on-login mail | Eluna `PLAYER_EVENT_ON_LOGIN` welcome mail | room for the short rules + Discord link, persists in the mailbox |
| Discord **#rules** | pinned message / channel | the canonical, full version; link it everywhere |
| Website rules page | your [site](#31-website) | searchable, linkable in appeals |
| Registration checkbox | site signup | "I agree to the rules" — useful when someone claims ignorance |

The **MOTD** is the highest-traffic surface — keep it to one or two lines plus "full rules: discord.gg/...".
The full ruleset and a ready-to-paste **consequence ladder** are in
[40-staff-moderation-rules.md](files/40-staff-moderation-rules.md).

### The consequence ladder

Most offenses *climb* a ladder; the severe ones skip to the bottom. Pin this so every staffer rules the same
way:

| Step | Action | Typical trigger | In-game command |
|---|---|---|---|
| 1 | **Verbal warning** | first minor slip (spam, mild toxicity) | whisper / `.announce` |
| 2 | **Mute 1h** | repeat chat offense | `.mute <player> 60 "reason"` |
| 3 | **Mute 24h** | continued after a mute | `.mute <player> 1440 "reason"` |
| 4 | **Kick** | active disruption right now | `.kick <player> "reason"` |
| 5 | **Tempban 3d** | serious or repeated offense | `.ban character <name> 3d "reason"` |
| 6 | **Tempban 30d** | escalation / second tempban | `.ban account <user> 30d "reason"` |
| 7 | **Permaban** | hacking, RMT, hate, evasion | `.ban account <user> -1 "reason"` |
| 7b | **IP ban** | confirmed ban evasion | `.ban ip <ip> -1 "reason"` |

**Skip-to-bottom offenses** — confirmed cheating, real-money trading, hate speech, real-life threats, ban
evasion — are step 7 on first contact. Everyone on staff should be able to recite that list.

> 💡 **Consistency beats severity.** Players forgive a strict-but-predictable realm; they revolt against a
> lenient-but-random one. The ladder is your defense when someone screams "favoritism" — you can point at the
> exact step and the logged reason.

---

## 3. Ban / mute / appeal as a *logged* process

If it isn't logged, it didn't happen. Every action needs a **who, what, why, and evidence**, because three
weeks later you *will* be asked to justify it, and "I think they were hacking" is not an answer. The good news:
the core already stores most of this; you just have to read it and add a human-readable layer on top.

### The moderation tables (3.3.5, both cores)

| Table | Database | Key columns | What it records |
|---|---|---|---|
| `account_banned` | auth | `id`, `bandate`, `unbandate`, `bannedby`, `banreason`, `active` | account-level bans; `unbandate == bandate` ⇒ permanent |
| `ip_banned` | auth | `ip`, `bandate`, `unbandate`, `bannedby`, `banreason` | IP bans (for evasion) |
| `account_access` | auth | `id`, `gmlevel`, `RealmID` | who holds GM power (`RealmID = -1` ⇒ all realms) |
| `account.mutetime` / `account.mutereason` | auth | on the `account` row | the *current* mute end-time + reason (AzerothCore) |
| `character_banned` | characters | `guid`, `bandate`, `unbandate`, `bannedby`, `banreason`, `active` | character-level bans |
| `mute` / `mutehistory` (varies) | characters | varies by core/module | mute history *if* your core/module logs it (`SHOW TABLES LIKE '%mute%'`) |
| `logs` (when `LogDB.Enable=1`) | characters/auth | timestamp, type, message | the GM-command + system audit trail |

> ⚠️ **Mute storage differs.** AzerothCore keeps the active mute on the `account` row (`mutetime`/`mutereason`)
> rather than a dedicated table. TrinityCore historically used a `mute`/`character_punishment` style table. Run
> `SHOW TABLES LIKE '%mute%'` and `DESCRIBE account` on *your* core before scripting against it.

### The audit-log fields you'll actually read

With `LogDB.Enable = 1`, GM commands and key events land in the `logs` table (auth or characters DB depending on
type). These are the columns/fields you query when reconstructing an incident:

| Field | What it holds | Why / example |
|---|---|---|
| `time` | unix timestamp of the event | `FROM_UNIXTIME(time)` to read it; the "when" of any action |
| `realm` | realm id that produced the line | filter to one realm on a multi-realm box |
| `type` | logger category (e.g. `commands.gm`, `chat`, `player`) | isolate GM-command use with `WHERE type='commands.gm'` |
| `level` | log severity | usually informational for command audit |
| `string` | the rendered message (account, command, target) | the actual evidence text: who ran `.ban` on whom and why |
| *(case-log)* `actor` | staffer who took the action | "every action by staffer X" appeal/abuse audits |
| *(case-log)* `target` | account/character acted on | join to bans for the full story |
| *(case-log)* `evidence` | log line / screenshot URL / ticket id | the proof an appeal reviewer reads |
| *(case-log)* `appeal_state` | `none/open/upheld/reduced/overturned` | drives the appeals queue |

> 💡 **Route `commands.gm` to its own file too.** The `[Logger]`/`[Appender]` block in
> [40-staff-moderation-gm-presence.conf](files/40-staff-moderation-gm-presence.conf) mirrors GM-command logs to a
> flat file — invaluable when the DB is down or you want a quick `grep` during an active incident.

### The queries you actually run

A full cookbook — "who is banned right now," "every action by staffer X," "open appeals queue," lifting an IP
ban, auditing who holds GM power — is in
[40-staff-moderation-ban-log.sql](files/40-staff-moderation-ban-log.sql). It also creates an optional
`staff_case_log` table so each action carries **evidence** (a log line, screenshot URL, or ticket id) and an
**appeal state** (`none / open / upheld / reduced / overturned`). That table is the single source of truth your
appeals process reads from.

### The appeal flow

A ban without an appeal channel feels like a black box and breeds "this server is corrupt" posts. Keep it
simple and *fair*:

1. Player files in Discord **#appeals** or a web form — account name, the action, and why they think it's wrong.
2. A **different** staffer than the one who issued it reviews the case + the logs (the case log makes this a
   30-second lookup).
3. Decision: **upheld / reduced / overturned**, with a written reason.
4. Overturned actions are reversed (`.unban account <user>` / `.unmute <player>`) and noted in `staff_case_log`.

> ⚠️ **Your logs hold personal data (IPs, emails).** The `logs`, `account`, and `staff_case_log` tables are
> exactly the kind of player data covered by data-protection rules — keep them access-controlled, don't share
> them in public Discord, and have a retention/deletion answer ready. See [Legal & Ethics](#42-legal).

> 💡 **The "second set of eyes" rule** — never let the issuing staffer also judge the appeal — is the single
> biggest trust-builder you can adopt. It costs nothing and kills the "the GM who banned me won't unban me"
> complaint dead.

### Worked example — an incident from report to resolution

Theory is cheap; here is the *actual* sequence for the single most common serious incident: a live cheater. It
ties together the report flow (§7), the command menu (§4), the case log (§3), and the second-eyes appeal rule.

| Time | Who | Action | Command / tool | Record created |
|---|---|---|---|---|
| 20:14 | Player "Brom" | files report | `.report Zynk flying over the field` | row in `player_reports`; all online GMs pinged |
| 20:15 | Mod "Ana-GM" | reads queue, goes unseen, observes | `.reports` → `.gm visible off` → `.appear Zynk` | — |
| 20:16 | Ana-GM | checks anti-cheat | reads `logs` / mod-anticheat channel | 3 fly-hack flags on Zynk's GUID |
| 20:17 | Ana-GM | identifies the account | `.pinfo Zynk` | account `zynk22`, IP shared with 2 alts |
| 20:18 | Ana-GM | captures proof | `.freeze Zynk` + screenshot | evidence URL |
| 20:19 | Ana-GM | applies ladder step 7 (cheating = skip-to-bottom) | `.ban account zynk22 -1 "fly-hack, 3 anticheat flags + screenshot"` | row in `account_banned` |
| 20:20 | Ana-GM | logs the case | `INSERT INTO staff_case_log ...` (action, evidence, anticheat log id) | source-of-truth case row |
| 20:21 | Ana-GM | honest community note | `.announce Removed a confirmed cheater. Report via .report` | — |
| next day | **GM "Ravi" (different person)** | reviews case + evidence | `.baninfo account zynk22` + case-log lookup | — |
| | Ravi | decision: **upheld**; evidence conclusive | sets `staff_case_log.appeal_state = 'upheld'` | written reason logged |

**Outcome:** ~6-minute report-to-ban latency, a fully reconstructable paper trail, and an appeal that survives
the "the GM who banned me won't unban me" complaint because a *different* person judged it. Had the "fly" turned
out to be a known flight-form bug with no anticheat flags, Ravi would `.unban account zynk22`, set
`appeal_state = 'overturned'`, write the reason, and DM an apology — honest reversals build more trust than never
erring. The full step-by-step plus a printable failure-mode runbook and a launch-week timeline are in
[40-staff-moderation-incident-runbook.md](files/40-staff-moderation-incident-runbook.md).

---

## 4. In-game moderation commands — the full menu

These are the GM commands a moderator/GM lives in. Durations accept formats like `30m`, `3d`, `2w`, or `-1`
(permanent). Reasons are stored in the relevant table's `banreason` / `mutereason` column, so **always write a
real reason** — it's the evidence.

| Command | Does | Example / when |
|---|---|---|
| `.ban account <user> <dur> "<reason>"` | ban a whole account | repeat offender, RMT |
| `.ban character <name> <dur> "<reason>"` | ban one character | scoped punishment, alt-only offense |
| `.ban ip <ip> <dur> "<reason>"` | ban an IP | confirmed ban evasion |
| `.ban playeraccount <name> <dur> "<reason>"` | ban the account *behind a character name* | you only know the toon name |
| `.unban account / character / ip <x>` | lift the matching ban | successful appeal |
| `.baninfo account / ip <x>` | show the ban record (who/why/when) | reviewing an appeal |
| `.banlist account / ip [filter]` | list current bans | audit / sweep |
| `.mute <player> <minutes> "<reason>"` | silence a player | chat offense (ladder steps 2–3) |
| `.unmute <player>` | restore chat | mute served / overturned |
| `.kick <player> "<reason>"` | disconnect now | active disruption |
| `.pinfo <player>` | account id, IP, last login, level, money, ban status | the #1 investigation command |
| `.gm visible off` / `on` | hide / reveal yourself | work unseen (default off — see §6) |
| `.gm on` / `off` | toggle god-mode flags | only when you actually need them |
| `.gm fly on` | flight (investigating, events) | reach a stuck/exploiting player |
| `.appear <player>` / `.summon <player>` | go to / bring a player | respond to a report |
| `.freeze <player>` / `.unfreeze` | lock a player in place | hold someone mid-investigation |
| `.tele name <location>` | teleport to a named spot | event staging |
| `.announce <msg>` / `.notify <msg>` | server-wide chat / center-screen flash | ban-wave notice, downtime warning |
| `.cheat list` (and `.cheat ...`) | check what cheat-flags are on *you* | make sure you didn't leave god-mode on |
| `.lookup ...` | find item/quest/creature ids | investigating a dupe/exploit |
| `.reload rbac` | apply RBAC changes without restart | after editing tiers (§1) |
| `.account set gmlevel <user> <lvl> -1` | promote/demote (owner only) | staffing changes |

> ⚠️ **`.gm on` ≠ `.gm visible`.** `visible` hides you from players; `on` toggles the god-mode *flags* (no
> damage, instant cast, etc.). You can be invisible *and* not god-moded, which is usually what you want while
> investigating — you can still die to a trap, but nobody sees the GM watching them.

📸 *Screenshot slot: a `.pinfo` result on a suspected multi-account offender, showing the shared IP across accounts → save as assets/shots/40-staff-moderation-2.png*

---

## 5. Discord moderation tooling

Discord is the real town square — chat, support, announcements, and appeals all happen there. Tooling it well
turns hours of manual work into a few role-gated commands.

| Tool / feature | What it does | Why it's useful |
|---|---|---|
| **AutoMod (built-in)** | keyword/spam/mention-flood filters, no bot needed | kills gold-spam and slurs before a human sees them |
| **Carl-bot / Dyno / MEE6** | auto-mod, reaction roles, warns, mod-log channel | warns ladder + a searchable mod-log out of the box |
| **Ticket bot** (Ticket Tool, Tickety) | private support/appeal threads | structured appeals + report intake, not DM chaos |
| **Slow-mode + verified role** | rate-limit + gate new joins behind a captcha/role | blunts raid/spam waves on the server |
| **Mod-log channel** | every mod action posted to one private channel | the Discord-side audit trail (mirror of `staff_case_log`) |
| **Custom SOAP bridge bot** | run in-game GM commands from Discord | ban from your phone; every action auto-audited |

The custom bridge — Discord slash-style `!ban` / `!mute` / `!unban` / `!appeal` that runs real in-game commands
over **SOAP**, gated to a staff role and echoed to an audit channel — is in
[40-staff-moderation-discord-bot.py](files/40-staff-moderation-discord-bot.py).

> ⚠️ **SOAP is dangerous if exposed.** A bot that can ban can also be abused. Run SOAP **localhost-only**
> (`SOAP.IP = 127.0.0.1`) with a **dedicated limited GM account**, never your owner account, and host the bot on
> the same box. See [Security](#33-security) for the full SOAP hardening. Enable SOAP in `worldserver.conf`:
> `SOAP.Enabled = 1`, `SOAP.IP = 127.0.0.1`, `SOAP.Port = 7878`.

> 💡 **Mirror, don't fork, your audit trail.** Post every Discord-issued action to the mod-log channel *and*
> into `staff_case_log` (the bot can do both). One source of truth means appeals don't turn into "but I saw it
> in Discord" vs "the DB says otherwise."

---

## 6. GM presence & chat-moderation toggles

How staff *appear* is a moderation decision. Hidden staff catch real behavior; visible staff make players
perform. Default everyone to **hidden**, reveal deliberately for events. These `worldserver.conf` keys control
it, plus the chat-spam guards that mean less to moderate by hand.

| Key | Does | Suggested |
|---|---|---|
| `GM.LoginState` | state a GM logs in as: 0 off / 1 on / 2 remember | `0` (look normal on login) |
| `GM.Visible` | are GMs visible to players on login | `0` (invisible) |
| `GM.Chat` | `[GM]` chat-tag state on login | `0` (no badge unless toggled) |
| `GM.WhisperingTo` | can players whisper a GM in GM-on state | `0` |
| `GM.InGMList.Level` | min security shown in `.gmlist` | `3` (hide helpers) |
| `GM.InWhoList.Level` | min security shown in `/who` | `3` |
| `GM.AllowInvite` | lowest GM players can invite to a group | `0` |
| `GM.AllowFriend` | can players friend a GM | `0` |
| `GM.LowerSecurity` | can a GM act on equal/higher staff | `0` (stops staff-on-staff abuse) |
| `GM.StartLevel` | level a new GM character starts at | `1` |
| `GM.TicketSystem.ChanceOfGMSurvey` | % of closed tickets that rate the GM | `50` (free quality signal) |
| `ChatFlood.MessageCount` / `.MessageDelay` / `.MuteTime` | N msgs in M sec ⇒ auto-mute | `10` / `1` / `10` |
| `Channel.SilentlyGMJoin` | GMs join channels invisibly | `1` (lurk to catch spam) |
| `ChatLevelReq.Channel` / `.Whisper` / `.Say` | min level to use channel/whisper/say | `10` / `5` / `1` (stops spam alts) |
| `StrictPlayerNames` / `StrictCharterNames` / `StrictPetNames` | 0–3 name filtering | `3` (block impersonation/slurs at creation) |
| `LogDB.Enable` | write logs to the DB for SQL auditing | `1` |

A copy-paste-ready block with inline comments is in
[40-staff-moderation-gm-presence.conf](files/40-staff-moderation-gm-presence.conf). It also shows the
`[Logger]`/`[Appender]` lines that route `commands.gm` to a file so `.additem` / `.ban` use is auditable.

> 💡 **The GM survey is underused.** `GM.TicketSystem.ChanceOfGMSurvey` makes players rate the GM who closed
> their ticket. Over a month it tells you, with data, which staffer is patient and which is curt — gold for
> coaching and promotion decisions.

---

## 7. The player-report flow

Players are your largest moderation team — if you let them report easily, you see ten times more than your
staff ever could. The built-in 3.3.5 GM **ticket** system (the `!` in-game help button → `.ticket` family)
covers help requests. For *reports specifically*, a lightweight Eluna command gives you a clean,
rate-limited, logged pipeline that pings online staff instantly.

[40-staff-moderation-report.lua](files/40-staff-moderation-report.lua) adds `.report <player> <reason>`:

- **Server-authoritative validation** — escapes the reason, enforces a minimum length, and rate-limits one
  report per player per 60s so it can't be weaponized into spam.
- **Persists** each report (with map/zone/coords) to a `player_reports` table for later review.
- **Live-pings every online GM** so urgent reports (active hacker in a BG) get eyes immediately.
- Adds a `.reports` GM command to read the open queue in-game.

| Report intake | Mechanism | Best for |
|---|---|---|
| In-game `.ticket` | built-in GM ticket queue (`.ticket list`, `.ticket close`) | help requests, stuck players |
| In-game `.report` | the Eluna script above | reporting another player's behavior |
| Discord ticket bot | private thread | off-line reports, evidence uploads, appeals |
| Anti-cheat flag | [mod-anticheat](#33-security) auto-log/auto-action | mechanical cheating (fly/speed/teleport) |
| Log/audit review | `staff_case_log` + `logs` table | catching patterns (one IP, repeat names) |

> 💡 **Tie the report flow to your [anti-cheat](#33-security).** A player report of "X is flying" plus an
> anti-cheat fly-hack flag on X is open-and-shut evidence. The case log field exists exactly so you can paste
> the anti-cheat log line as `evidence`.

---

## 8. Engagement loops & community health

Moderation keeps the realm from getting *worse*; engagement is what makes people log in tomorrow. They're two
sides of the same job.

- **Regular events** — your custom arenas, festivals, and triggers ([PvP](#26-pvp),
  [Events & Triggers](#27-events-triggers)). A predictable weekly event (every Saturday, a GM-hosted
  treasure hunt) gives people a reason to plan their week around your realm.
- **Seasonal content** — rotate holiday bosses, limited-time vendors ([Vendors & Loot](#07-vendors-loot)) and
  [currencies](#29-currencies). Scarcity + a deadline drives logins better than any permanent feature.
- **Feedback channels** — a suggestions channel + occasional polls. Players who feel *heard* stay even through
  bumps. Actually shipping one community suggestion publicly ("you asked, we added X") is worth a hundred
  promises.
- **Transparency** — post downtime ahead of time, changelogs after, and **ban-wave notes** ("we removed N
  cheaters this week"). Players forgive a lot if they feel informed and treated fairly; silence reads as
  incompetence or corruption.
- **Recognition** — shout out helpful players, event winners, and bug reporters. Cheap, and it manufactures the
  exact behavior you want more of.

> 💡 **Culture is set from the top.** How you and your staff behave *becomes* the server's vibe. A team that
> jokes kindly and stays calm under pressure produces a community that does the same. The reverse is also true,
> faster.

---

## 9. Anti-burnout for volunteer staff

Most dead servers didn't die because the tech failed — they died because the **owner exhausted themselves** and
walked away. Your staff are unpaid volunteers; treat their time and energy as the scarce resource it is.

| Burnout risk | The fix | How |
|---|---|---|
| One person does everything | **Delegate by tier** | the §1 role table — let Helpers own events so you don't |
| Manual restarts/backups eat nights | **Automate ops** | cron'd [backups](#32-backups), auto-restart, auto-mod |
| Always-on, no off-hours | **Set & post coverage hours** | a staff roster: who's "on" when; nobody is on 24/7 |
| Solo decisions cause drama | **Two-person rule for bans/appeals** | the §3 second-eyes rule shares the weight |
| Conflict with players festers | **Hand-off, don't engage** | never moderate someone you're in conflict with |
| Repetitive grind (spam, gold sellers) | **Tooling** | AutoMod + chat flood guard + name filters do it for you |
| Quiet resentment / no recognition | **Thank staff publicly + privately** | a staff channel, occasional perks, real appreciation |
| Tunnel vision | **Rotate roles + allow breaks** | a Mod can take a month off without losing their spot |

> ⚠️ **Don't pay staff in power.** "Promote them so they stick around" is how you end up with bored Helpers
> holding ban commands they don't need. Reward loyalty with recognition, cosmetic perks, and *trust* — not with
> privilege creep that becomes a security problem.

The single highest-leverage anti-burnout move is **automation**, and almost all of it is covered elsewhere in
this course: scheduled [backups](#32-backups), the [hosting](#39-hosting) restart scripts, AutoMod (§5), the
chat-flood and name-filter toggles (§6), and the report pipeline (§7) that surfaces problems instead of making
you hunt for them.

---

## 10. Troubleshooting — when it goes wrong & how to recover

The operational failures that actually kill realms are rarely technical bugs — they're people and process
breakdowns. Symptom → likely cause → fix. A printable version with the full step-by-step recovery for each is in
[40-staff-moderation-incident-runbook.md](files/40-staff-moderation-incident-runbook.md).

| Symptom | Likely cause | Fix / recovery |
|---|---|---|
| A staffer abused power (banned a rival, spawned gold) | granted too much too fast; `GM.LowerSecurity` not `0` | demote now: `.account set gmlevel <staffer> 0 -1`; audit via `staff_case_log WHERE actor='X'` + `logs`; reverse bad actions; post a transparent note |
| Discord went dead/toxic over a weekend | no coverage roster, no AutoMod, owner burned out | enable AutoMod + slow-mode immediately; pin a "rebuilding moderation" note; recruit 1–2 Helpers; post coverage hours (nobody on 24/7) |
| Ban-evasion wave (same person, new accounts) | only character/account banned, not IP; free registration | `.pinfo` the alts for shared IP; `.ban ip <ip> -1`; raise `ChatLevelReq.Channel`; add email verification on the [website](#31-website) signup |
| Mass gold-spam in Trade chat | no chat-level requirement, no flood guard | set `ChatLevelReq.Channel=10` + `ChatFlood.*` on; Discord AutoMod keyword filter; `.ban account` spammers (skip-to-bottom) |
| Two GMs feuding in public chat | no "don't moderate conflicts" rule, no escalation path | both step back; a neutral senior/owner takes the case; enforce hand-off; demote if it recurs — culture is set from the top |
| RBAC change didn't take effect | forgot `.reload rbac`; edited wrong realm's row; wrong core's permission IDs | run `.reload rbac`; confirm `RealmID=-1`; re-resolve IDs (they differ AC vs TC) |
| Discord bridge can ban but logs nothing | bot writes to SOAP but not to `staff_case_log`/mod-log | mirror **both**; SOAP localhost-only; dedicated limited GM account, never the owner — see [Security](#33-security) |
| Dupe/exploit spreading (gold or item) | a content bug ([Items](#03-item), [Vendors & Loot](#07-vendors-loot)) | announce maintenance, take the realm down if needed, `.lookup` the source, disable/patch it, roll back from [backups](#32-backups) if the economy is wrecked, communicate honestly |
| Appeals pile up; "corrupt server" posts spread | no appeal channel, or issuer judges own appeals | stand up #appeals + ticket bot; enforce the second-eyes rule; publish a typical turnaround time |

---

## 11. Common mistakes & gotchas

- **Promoting for loyalty or donations, not judgment.** Ban power is earned by handling conflict well, not by
  asking first or paying most. Privilege creep is a *security* problem — see §1 and [Security](#33-security).
- **One account for playing and GMing.** You *will* forget god-mode on at a node and get flagged by your own
  [anti-cheat](#33-security). Always separate "Ana" (plays) from "Ana-GM" (staff).
- **Banning with no reason / no evidence.** `.ban account x -1 ""` is a future appeal you can't win. The
  `banreason` field and `staff_case_log.evidence` exist precisely so "I think they were hacking" never happens.
- **The issuing GM also judges the appeal.** This single anti-pattern produces 90% of "this server is corrupt"
  drama. Always a *different* staffer (§3).
- **Copy-pasting RBAC permission IDs from a guide.** IDs differ AzerothCore vs TrinityCore and across versions;
  always `SELECT ... FROM rbac_permissions` first, and run `.reload rbac` after.
- **Editing `account_access` on the wrong `RealmID`.** A grant on a specific realm won't apply where you expect;
  use `-1` for all realms and verify the row.
- **Exposing SOAP beyond localhost.** A bot that can `.ban` can be abused into one that bans *you*. `SOAP.IP =
  127.0.0.1`, dedicated limited GM account, bot on the same box (§5).
- **Logging in Discord but not the DB (or vice-versa).** Two half-records invite "but I saw it in Discord"
  arguments. Mirror every action into one source of truth (`staff_case_log`).
- **Staff logging in visible by default.** Visible GMs make players perform; you catch nothing. Default to
  hidden (`GM.Visible=0`, `GM.LoginState=0`) and reveal deliberately for events (§6).
- **Treating moderation as the whole job.** Moderation stops the realm getting worse; without engagement loops
  (§8) and anti-burnout (§9) the realm still empties out — quietly.

---

## 12. FAQ

**Q: AzerothCore or TrinityCore — does my moderation setup differ?**
A: The *concepts* are identical (RBAC tiers, `account_banned`/`ip_banned`, `.ban`/`.mute`/`.kick`, SOAP). The
*specifics* differ: RBAC permission **IDs** differ between cores and versions (always resolve names to IDs
first), and **mute storage** differs — AzerothCore keeps the active mute on the `account` row
(`mutetime`/`mutereason`), TrinityCore historically used a dedicated table. Run `SHOW TABLES LIKE '%mute%'` and
`DESCRIBE account` on your core before scripting.

**Q: What gmlevel should a Moderator vs a full GM have?**
A: On stock cores, Moderators sit at `gmlevel 2` and senior GMs at `2`–`3`, with RBAC deciding *which* commands
each actually holds (a Moderator gets `.mute`/`.kick`/`.ban character` but not `.ban account`/`.ban ip`). The
number still controls visibility and `/who`/`.gmlist` filtering — see the gmlevel table in §1.

**Q: How do I ban someone for ban evasion when they keep making new accounts?**
A: `.pinfo` a known alt to surface the shared IP, then `.ban ip <ip> -1`. IP bans catch dynamic-IP returns
imperfectly, so also raise registration friction (email verification on the [website](#31-website)) and
`ChatLevelReq.Channel` so fresh alts can't spam. Persistent evasion is a step-7 (skip-to-bottom) offense.

**Q: A banned player is screaming "favoritism" in Discord. What do I say?**
A: Point at the **ladder step** and the **logged reason** — that's exactly why both exist. Then offer the appeal
channel, where a *different* staffer reviews it. Consistency + a paper trail beats arguing severity; never
debate the merits in public chat.

**Q: Is it safe to let staff run bans from Discord?**
A: Yes, *if* the SOAP bridge is localhost-only (`SOAP.IP = 127.0.0.1`), uses a dedicated limited GM account
(never the owner), is role-gated, and mirrors every action to both the mod-log channel and `staff_case_log`. An
exposed SOAP bridge is one of the most dangerous things you can run — see §5 and [Security](#33-security).

**Q: How do I run a server when it's just me?**
A: Lean entirely on automation: AutoMod + chat-flood guard + name filters (§6) handle spam; cron'd
[backups](#32-backups) and [hosting](#39-hosting) restart scripts handle ops; the `.report` flow (§7) surfaces
problems instead of you patrolling. Recruit one trusted Helper for events early, and post coverage hours so
nobody (including you) is expected to be on 24/7 — solo burnout, not tech, kills most one-person realms (§9).

**Q: Should I tell players when I ban-wave cheaters, or stay quiet?**
A: Tell them — honestly and non-specifically ("removed N confirmed cheaters this week"). Transparency reads as
competence and fairness; silence reads as either nothing's happening or something's being hidden (§8). Never
publish the *individual's* account data, just the aggregate.

---

## Tools

| Tool | What it does | Where to get it |
|---|---|---|
| **AzerothCore RBAC** (`rbac_*` tables, `.rbac`) | least-privilege staff tiers | built into AzerothCore / TrinityCore |
| **mod-anticheat** | auto-detects + flags cheaters (feeds reports) | AzerothCore module repo ([modules](#16-modules)) |
| **Eluna** | the `.report` flow + welcome mail + custom audit hooks | bundled with most 3.3.5 cores ([Eluna](#05-lua)) |
| **SOAP** | run GM commands remotely (Discord bridge) | built in; enable in `worldserver.conf` |
| **discord.py** | the moderation/appeal bot | `pip install discord.py` |
| **Carl-bot / Dyno / MEE6** | Discord AutoMod, warns, mod-log | discord bot directories |
| **Ticket Tool / Tickety** | Discord support + appeal tickets | discord bot directories |
| **HeidiSQL / MySQL Workbench** | run the ban-log / audit queries | heidisql.com / mysql.com |
| **LogDB + log appenders** | the in-game audit trail you'll actually need | built into the cores |
| **Keira3** | inspect creatures/items while investigating exploits | AzerothCore web DB editor |

---

## Things to try

- **Stand up the three RBAC tiers** from [the SQL](files/40-staff-moderation-rbac.sql) on a test realm, make a
  throwaway Helper account, and confirm `.tele` works but `.ban` is denied. That denial *is* least-privilege
  working.
- **Run a mock incident end to end:** report a "cheater" via `.report`, triage it, issue a tempban, log it in
  `staff_case_log` with evidence, then file and resolve an appeal. Time it — that's your real moderation latency.
- **Audit your own power:** run the `account_access` query and ask "does every name on this list still need this
  level?" You will be surprised how many old grants linger.
- **Turn on the GM survey** (`GM.TicketSystem.ChanceOfGMSurvey = 50`) for a month, then read the results — let
  data, not gut, pick your next senior GM.
- **Wire the Discord bridge** to a *test* SOAP account and ban a test character from Discord; confirm it lands
  in both the audit channel and `staff_case_log`.
- **Write a one-page staff handbook** from [the rules file](files/40-staff-moderation-rules.md): the ladder, the
  second-eyes rule, the "don't moderate conflicts" rule, and the coverage roster. New staff read it day one.
- **Print the [incident runbook](files/40-staff-moderation-incident-runbook.md)** and walk your staff through the
  worked fly-hacker case + the failure-mode table before launch — a drill beats discovering the gaps live.
- **Run the launch-week timeline** from the runbook so the human layer (tiers, rules, tooling, a dry-run drill)
  is ready *before* players arrive, not improvised on day 0.
- **Schedule a recurring event** and announce it in advance — measure whether peak concurrency rises on that day
  over a few weeks.

---

## Your staff & moderation checklist

- [ ] Roles defined; each tier holds the **minimum** commands (RBAC applied, `.reload rbac` run)
- [ ] Staff use **separate play/staff accounts**; promotions are slow + vetted + reversible
- [ ] Rules written in **MOTD + #rules + website**, with a registration agreement
- [ ] A **consequence ladder** is pinned and every staffer can recite the skip-to-bottom offenses
- [ ] Bans/mutes always carry a **real reason**; `staff_case_log` (or a sheet) records who/what/why/evidence
- [ ] **Appeals** go to a *different* staffer than the one who acted; decisions are written
- [ ] GM presence defaults to **hidden** (`GM.Visible/Chat/LoginState = 0`); name filters + chat-flood on
- [ ] **GM command logging** enabled (`LogDB.Enable = 1` + a `commands.gm` appender)
- [ ] A **player-report flow** exists (in-game `.report` + Discord tickets) and pings online staff
- [ ] Discord has **AutoMod + a mod-log channel**; any SOAP bridge is localhost-only + role-gated
- [ ] **Engagement loop** running: regular events, seasonal content, feedback acted on, transparency posts
- [ ] **Anti-burnout** in place: delegated tiers, automated ops/backups, a coverage roster, recognition

---

## ✅ You learned
- **Tiered staff roles** (Helper → Moderator → GM → Admin) with least-privilege **RBAC**, separate
  play/staff accounts, and slow vetted promotions.
- Clear written **rules + a consistent consequence ladder + a logged ban/mute/appeal process** built on the
  `account_banned` / `ip_banned` / `account_access` / mute tables plus a custom case log.
- The **full in-game GM command menu**, **GM presence + chat-moderation toggles**, **Discord tooling** (AutoMod,
  ticket bots, a SOAP bridge), and a server-authoritative **player-report flow** in Eluna.
- **Engagement loops** (events, seasons, feedback, transparency) and **anti-burnout** for volunteers
  (delegate, automate, roster, recognize) — with AzerothCore vs TrinityCore differences called out throughout.

Next: [Growth & Marketing](#41-growth) — now that the realm is healthy and well-run, how to get players through
the door.
