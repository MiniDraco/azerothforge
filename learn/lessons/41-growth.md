<!-- pass2-complete -->
# Growth & Marketing

> **The one idea:** building the server is the easy 20%. The other 80% is a
> **loop** — people discover you (mostly through votes), download and reach a
> *playable first hour*, and stay because the realm visibly *cares* (events,
> progression, community). Every tool and toggle in this lesson exists to make
> one turn of that loop smoother, so the next turn is bigger.

![The growth loop: players discover the realm via server lists, Reddit and your website, download and register, hit a smooth first hour, and are retained by events, progression and friendships; the voting loop and a steady content cadence feed back into discovery, producing a living 20-50 player realm](assets/41-growth.svg)

This is the *complete* playbook for launching and growing a small WoW 3.3.5a
realm: the launch hook, engineering a great first hour, seeding a Discord, the
**server-list voting loop** (wired through SOAP vote rewards), soft-launch →
public-launch sequencing, content cadence, the retention levers you can actually
pull, and honest, non-hype expectations for a small realm. It leans on the
machinery you already built in [Account & Website Integration](#31-website)
(SOAP, vote rewards), [Security](#33-security) (server-authoritative rewards),
and [Server Config & Rates](#30-server-config) (the knobs that *are* your hook).

> 💡 **Mindset caveat:** there is no single "marketing config key." Growth is the
> *sum* of dozens of small, deliberate choices — a clear hook, a smooth install,
> a vote button that actually pays out, a Friday event that always happens. This
> lesson lists those choices exhaustively so you can tick them off.

---

## The growth funnel — every stage, and where players leak out

Think of growth as a funnel. At each stage you lose people; your job is to plug
the leaks. Knowing *which* stage is leaking tells you exactly what to fix.

| Stage | What happens | Where they leak | Your lever |
|---|---|---|---|
| **Discover** | a player hears you exist | never found you | server lists + votes, Reddit/forums, a clear hook |
| **Visit site** | they land on your website | confusing/ugly/no info | one-sentence hook, screenshots, a big Download button |
| **Download** | they get the client + launcher | broken link, scary install, AV flags | a one-click launcher that ships `realmlist.wtf` ([#31-website](#31-website)) |
| **Register** | they make an account | registration fails (SRP6 bug) | tested SRP6 page or SOAP `account create` ([#31-website](#31-website)) |
| **Connect** | they reach the realm | "unable to connect" (realmlist) | correct `realmlist.address` + forwarded ports 3724/8085 |
| **First hour** | they actually play | crashes, empty world, confusion, a wall | onboarding script, seeded players, a felt hook |
| **First week** | they come back | nothing new, no friends | events, Discord, progression goals |
| **Retain** | they become a regular | the realm goes quiet | content cadence + community |

> 💡 **Fix top-down.** A leak high in the funnel (a broken download) wastes every
> bit of marketing below it. Get *one player* through the whole funnel on a clean
> machine before you spend a dollar or an hour on promotion.

📸 *Screenshot slot: your website landing page with the one-sentence hook and a prominent Download button visible above the fold → save as assets/shots/41-growth-1.png*

---

## The launch hook — your one reason to exist

"Another Blizzlike" is invisible. A hook is the **single sentence** that makes
someone pick *you* over the hundred other 3.3.5 realms. The whole point of this
ModKit is that you can build a hook nobody else has. Here's the menu, with what
it takes to deliver each:

| Hook type | The pitch | How you build it | Lesson |
|---|---|---|---|
| **Custom story / zones** | "explore a continent that doesn't exist anywhere else" | new maps, quests, NPCs, cutscenes | [Story](#06-story), [World Editing](#15-world-editing), [Cutscenes](#14-cutscenes) |
| **Unique rates / progression** | "fresh, fair, no pay-to-win" | rate config, currencies | [Server Config & Rates](#30-server-config), [Currencies](#29-currencies) |
| **Classless / custom classes** | "build any spec you want" | class/talent edits, custom spells | [Classes & Talents](#22-classes-talents), [Spells](#09-spells) |
| **Hardcore / one-life** | "death is permanent, leaderboards matter" | a module + death hooks | [Modules](#16-modules), [Eluna](#05-lua) |
| **New races/models** | "play something Blizzard never shipped" | custom races, models, textures | [Races](#21-races), [Texture](#02-texture), [Animations & FX](#36-animations-fx) |
| **Custom dungeons/raids** | "endgame you've never cleared before" | new bosses, mechanics, loot | [Dungeons & Bosses](#12-dungeons-bosses), [Vendors & Loot](#07-vendors-loot) |
| **Quality-of-life / convenience** | "all the QoL, none of the grind tedium" | modules (transmog, AH bot, teleport NPC) | [Modules](#16-modules) |
| **Tight community / RP** | "small, friendly, drama-free, events weekly" | culture + cadence, not code | [Staff & Moderation](#40-staff-moderation) |

> ⚠️ **One hook, executed well, beats ten half-features.** A realm that does
> "custom story" brilliantly and nothing else will out-grow one with a messy pile
> of half-finished gimmicks. Pick your identity and make the *first hour* prove it.

> 💡 The hook must be **felt in the first 30 minutes**, not buried at level 80.
> If your hook is custom zones, start new characters near one. If it's classless,
> let them feel it at level 1. A hook the player can't experience yet is no hook.

---

## Engineering the first hour

The first hour is where most quitting happens, and it's almost entirely
*engineerable*. Walk the new-player path on a **clean machine** and remove every
snag. The [`41-growth-onboarding.lua`](files/41-growth-onboarding.lua) Eluna
script automates the welcome, a starter kit, milestone cheers, and rotating tips.

| First-hour element | Why it matters | How |
|---|---|---|
| **It connects** | "unable to connect" = instant uninstall | ship `realmlist.wtf` in a launcher ([#31-website](#31-website)) |
| **It doesn't crash** | a crash in hour one = a lost player | 4GB-patch the client; test on a clean PC; [Performance](#34-performance) |
| **A warm welcome whisper** | makes a stranger feel expected | `PLAYER_EVENT_ON_LOGIN` in the onboarding script |
| **A starter kit (modest)** | a small gift = goodwill, not power | mail a bag + a few pots via Eluna; keep it tiny |
| **The hook is reachable now** | proves your pitch immediately | start them near custom content / let them feel the system |
| **Clear next step** | aimless players bounce | a welcome quest, `.commands`, an NPC that explains the realm |
| **Other people visible** | an empty world feels dead | seed friends/testers; broadcast `/who` counts; group hubs |
| **Someone answers** | a stuck player who gets help stays | staff + Discord #support reachable |
| **Progress feels seen** | dopamine keeps them going | milestone level-up cheers (in the script) |

> 💡 **The "fresh machine" test is non-negotiable.** Your dev box has the client
> patched, the realmlist set, and your account made. A new player has none of
> that. Borrow a laptop (or a clean VM) and do the *whole* path: find site →
> download → install → set realmlist → register → create char → play 60 minutes.
> Write down every moment you'd have quit if you weren't the dev.

📸 *Screenshot slot: a brand-new character's chat box showing the onboarding welcome whisper + starter-kit mail notification → save as assets/shots/41-growth-2.png*

---

## Seeding the Discord community

Discord is your realm's living room. It must exist and feel *inhabited* **before**
day one, so the first public players don't walk into an empty room. A good
starting structure:

| Channel | Purpose | Why |
|---|---|---|
| `#welcome` / `#rules` | how to connect + the rules | first thing a newcomer reads; kills the top support question |
| `#announcements` | launches, patches, events | your cadence heartbeat; the cadence script posts here |
| `#support` | help with connecting/bugs | a fast answer here saves a player |
| `#bugs` | structured bug reports | visible triage builds trust |
| `#general` | community chatter | the "living room" — this is what retains |
| `#screenshots` / `#looking-for-group` | player-generated content + grouping | makes the realm feel alive and social |
| `#staff` (private) | moderation coordination | keep staff talk off public channels ([#40-staff-moderation](#40-staff-moderation)) |

**Bot helpers worth adding:**

| Bot / integration | Does | Why it helps growth |
|---|---|---|
| **Webhook from your server** | posts events/announcements to `#announcements` | one source of truth; see [`41-growth-cadence-announce.sh`](files/41-growth-cadence-announce.sh) |
| **MEE6 / Carl-bot / Dyno** | auto-roles, moderation, welcome messages | a self-running #welcome and spam control |
| **A status bot** | shows realm up/down + online count | answers "is it up?" without a ticket |
| **Reaction roles** | self-assign class/role/notify roles | players opt into event pings = better turnout |

> 💡 **Seed it with real activity.** Get your testers chatting *before* launch.
> Ten people having a normal conversation makes a newcomer feel they joined
> something live; an empty server with one pinned message feels abandoned.

> ⚠️ Don't over-build the Discord. Seven channels people use beats thirty empty
> ones. Add channels as the community needs them, not in advance.

---

## The voting loop — the organic growth engine

This is the most important growth mechanic for a small realm. Server-list sites
rank realms by **votes**; higher rank = more eyeballs = more players = more votes.
You close the loop by **rewarding** players in-game for voting, which makes them
vote daily, which keeps you ranked. It's the only growth channel that compounds
for free.

```
player votes on a list  ->  list calls your callback URL (signed)
   ->  your site verifies the signature  ->  records the vote ONCE
   ->  SOAP tells the worldserver to mail the reward
   ->  higher rank  ->  more new players  ->  more votes   (loop)
```

### How the reward is wired (and why it must be server-authoritative)

The full, commented handler is in
[`41-growth-vote-reward.php`](files/41-growth-vote-reward.php) with its schema in
[`41-growth-vote-reward.sql`](files/41-growth-vote-reward.sql). The non-negotiable
rules (this is the [Security](#33-security) lesson applied to growth):

| Rule | Why | In the code |
|---|---|---|
| **Verify the callback signature** | otherwise anyone curls your URL for free rewards | HMAC compare with the list's shared secret |
| **Reject stale callbacks** | replay protection | drop callbacks older than ~1 hour |
| **Record each vote, reward ONCE** | stop double-claims from replays/mirrors | `UNIQUE(site_id, account_id, vote_time)` |
| **Enforce the vote cooldown** | match the list's interval (12h/24h) | check `MAX(vote_time)` before granting |
| **Deliver via SOAP, mark rewarded after** | the core does the mailing correctly; retry on failure | `send items`/`send money`, then `UPDATE rewarded=1` |
| **Never trust the browser** | a "claim reward" page that trusts the client gets farmed instantly | reward only fires from the verified callback |

### Vote-reward design knobs

| Knob | Options | Why / example |
|---|---|---|
| **Reward item** | a custom **Vote Token** currency item | spend N tokens in a vote shop for cosmetics/mounts — no power creep |
| **Reward gold** | a fixed copper amount | simple, but inflationary; prefer tokens |
| **Persistent vote points** | the `vote_points` table | "10 votes = a mount" via a web store, no per-vote item minting |
| **Cooldown** | 12h or 24h, per list | must match the list or players "fail" to be rewarded |
| **Multiple lists** | one `vote_site` row each | more lists = more discovery surface; each has its own secret + reward |
| **Voter-of-the-month** | a leaderboard query (in the .sql) | recognition keeps top voters voting |

### The major server-list sites and their reward hooks

Each list has its own callback mechanism, cooldown, and abuse detection. Wire each
one as a separate `vote_site` row with its own secret. Exact field names change over
time — always copy them from the list's own "site tools / vote rewards" page — but
the shape is consistent:

| List (typical) | How the reward hook works | Cooldown | Gotcha / why |
|---|---|---|---|
| **Xtremetop100 / Top100Arena-style** | "vote in / postback" pingback to a callback URL with a signed key + the voter's identifier | 12h | classic pingback; verify the key or it's forgeable |
| **TopG-style** | callback with a unique reward code per vote; you mark the code used | 12–24h | record the code once or a refresh double-claims |
| **GTOP100-style** | postback URL with a `pingUsername` + hash you HMAC-verify | 12h | the username is *player-supplied* — map it to an account carefully |
| **ArenaTop100 / WoW-specific lists** | signed callback, often with a timestamp | 24h | enforce the timestamp window (replay protection) |
| **Your own "vote wall" page** | aggregates the above; shows cooldown timers + token balance | per-list | never let the page itself grant — it only *displays*; the callback grants |

> 💡 **Map the voter to an account safely.** Lists hand you a username or token the
> *player* typed on the list site, not a trusted account id. Look it up against your
> `account` table and reject unknowns — don't blindly mail whatever string arrives,
> or a voter can type someone else's name (or an injection) into the list form.

> ⚠️ **Reward cosmetics/currency, never power.** Vote rewards that grant gear or
> stats turn voting into a grind and split your population into voters vs.
> non-voters. A cosmetic token shop keeps it fun and fair.

📸 *Screenshot slot: the in-game mail showing a vote reward delivered, next to the worldserver console line from the SOAP `send items` command → save as assets/shots/41-growth-3.png*

> 💡 **AzerothCore vs TrinityCore:** the SOAP plumbing is identical except the
> namespace — `urn:AC` for AzerothCore, `urn:TC` for TrinityCore (set in the PHP
> client). DB prefixes differ too (`acore_auth` vs `auth`). See [#31-website](#31-website).

---

## Where to list and promote

Get listed where people actually look for private servers. Each channel has its
own etiquette — read it before posting or you'll get banned and look desperate.

| Channel | What it is | Etiquette / tip |
|---|---|---|
| **Server-list / toplist sites** | ranked directories (vote-driven) | list on several; wire each one's vote callback (above) |
| **Reddit (WoW private-server subs)** | discussion + launch threads | follow self-promo rules; one *good* launch post beats spam |
| **WoW-emulation forums** | long-lived realm-advertisement boards | a proper thread with screenshots + changelog updates |
| **Relevant Discords** | other realms' / emu community servers | only where self-promo is allowed; never DM-spam |
| **Your own website** | the destination everything points to | hook + screenshots + Download button + register |
| **YouTube / streamers** | gameplay videos of your custom content | a small creator showing your hook is gold; offer access |
| **Word of mouth** | players inviting friends | the highest-retention source; make grouping easy |

> ⚠️ **Don't buy fake votes or spam communities.** Lists detect vote fraud and
> delist; communities ban spammers and the bad first impression sticks. Slow,
> honest growth on a fair realm beats a banned listing every time.

> 💡 **Time your promotion.** Promote when there's something to *play* and a
> community to *join*. A launch post that lands on an empty, buggy realm converts
> visitors into permanent skeptics. Soft-launch first (below).

---

## Launch sequencing: seed → soft → public → steady

You get one launch day. Sequence it so the public arrives *after* you've shaken
out the bugs. The full runbook is
[`41-growth-launch-checklist.md`](files/41-growth-launch-checklist.md).

| Phase | Who | Goal | Duration |
|---|---|---|---|
| **Seed** | you + a handful of friends | core systems work; Discord has life | weeks before |
| **Soft launch** | 10–30 invited testers | walk the new-player path; load test; fix friction | 1–2 weeks |
| **Public launch** | everyone, on a hyped date | a great first impression + launch event | the day |
| **Steady state** | the public, ongoing | cadence + community keep them | forever |

**Launch-day presence checklist** (energy is contagious on a small realm):

- [ ] You + all staff **online and visible**, fast support in `#support`.
- [ ] A scheduled **welcome event** (something to do hour one).
- [ ] Logs + performance watched live; a restart/rollback plan ready ([#34-performance](#34-performance), [#32-backups](#32-backups)).
- [ ] The "we're LIVE" post fired everywhere at once.
- [ ] Bugs triaged publicly in `#bugs` — visible responsiveness builds trust fast.

> ⚠️ **Don't hard-launch an untested realm to a list's front page.** A flood of
> new players hitting a crash or a connect bug burns your one launch and your
> ranking. The soft launch is the dress rehearsal that makes the real one work.

---

## Worked example — a realistic launch-week, hour by hour

Theory is cheap; here is what a *good* small-realm launch week actually looks like
on the ground. This is a concrete day-by-day timeline for a 2-person staff team
(an owner and one trusted GM) launching a "custom-story" 3.3.5a realm. Adapt the
clock to your timezone and the size of your seed group. The full annotated runbook
lives in [`41-growth-launch-week.md`](files/41-growth-launch-week.md).

**T-14 days (seed week).** Core systems verified on a clean VM (the gauntlet from
[Engineering the first hour](#engineering-the-first-hour)). Discord stood up with
7 channels and 8 testers already chatting. Onboarding script live; a test vote
mails a token (replay-blocked — confirmed). Two server-list rows created, each
with its own secret, callbacks returning HTTP 200 in the list's test tool. One
nightly automated backup confirmed *restorable* ([#32-backups](#32-backups)) —
not just running.

**T-7 days (soft launch opens).** Invite link goes to ~25 testers only. `realmlist
allowedSecurityLevel` is *not* used to gate them — instead the website Download
button is unlisted (shared by link). Goal this week: nobody hits a wall. You watch
`worldserver` console + `Server.log` live during peak test hours. Log a friction
list in `#staff`. Typical real finds: a custom quest with a broken `gossip_menu`,
the starter-kit mail landing *after* the welcome whisper (confusing), one tester on
an AMD GPU crashing without the 4GB patch.

**T-3 days.** Friction list cleared. You post the launch date + time (with a
timezone) everywhere at once and pin it. You write the "we're LIVE" post now and
save it as a draft so launch hour isn't spent writing copy. Schedule the launch
event (a guided custom-zone tour at +1h) in the cadence cron.

**Launch day, T-0 (say 18:00 server time).**

| Clock | What happens | Who / tool |
|---|---|---|
| **17:30** | Final backup; restart worldserver clean; both staff online and visible | owner + GM; [#32-backups](#32-backups) |
| **17:55** | Flip the Download button public; un-gate registration | owner; website ([#31-website](#31-website)) |
| **18:00** | Fire the saved "we're LIVE" post to *every* channel at once | owner; Discord + lists + Reddit |
| **18:00–19:00** | First hour: GM parks in `#support`, owner watches `#bugs` + console | both; triage publicly |
| **19:00** | Scheduled welcome event (custom-zone tour) auto-announces in-game + Discord | cadence cron + webhook |
| **22:00** | First "thanks for a great launch + here's tomorrow" recap post | owner; `#announcements` |

**Expected outcome (realistic, not hype).** You see a launch spike — maybe 40–70
unique logins across the day, 20–35 concurrent at peak. A handful of bugs surface
and get fixed-or-acknowledged live in `#bugs` (that *visible responsiveness* is
worth more than zero bugs). By night's end, votes start trickling in on the lists.

**T+1 to T+7 (the dip — this is normal).** Concurrent drops to ~10–20. The curious
have moved on; the people still here are your *actual* realm. You do NOT panic and
do NOT boost rates. You ship the first weekly event on schedule, post a three-line
changelog, and run the soft-launch survey: *"what nearly made you quit?"* The
answers become your week-2 to-do list. This dip-then-stabilize curve is universal;
the realms that survive are the ones whose owners expected it.

---

## Content cadence — the #1 retention signal

The single strongest message a small realm can send is *"this place is alive and
cared for."* You send it with a **predictable drip** of events and updates.
Predictability matters as much as quantity: "Friday is always world-boss night"
turns visitors into regulars. The [`41-growth-cadence-announce.sh`](files/41-growth-cadence-announce.sh)
script + cron makes events happen on schedule and announces them in-game **and**
to Discord automatically.

| Cadence | Example | Effort | Built with |
|---|---|---|---|
| **Daily** | a vote nudge + rotating tip broadcast | near-zero (script) | [`41-growth-onboarding.lua`](files/41-growth-onboarding.lua) |
| **Weekly event** | world boss, arena night, double-XP weekend, festival | low (reuse presets) | cadence script + [Events & Triggers](#27-events-triggers) |
| **Monthly patch** | new quests/items/dungeon + a **written changelog** | medium | the whole ModKit |
| **Seasonal** | a holiday event, a ladder reset, a story chapter | higher | [Events & Triggers](#27-events-triggers), [Story](#06-story) |

**Schedule events with cron** so they fire even when you're busy:

```cron
# Friday 19:00 - world boss night
0 19 * * 5  /opt/realm/41-growth-cadence-announce.sh worldboss
# Saturday 00:00 - double XP weekend kicks off
0 0  * * 6  /opt/realm/41-growth-cadence-announce.sh doublexp
```

> 💡 **Always ship a changelog.** Even a three-line "this week we added X, fixed
> Y, event Z is Friday" post tells everyone the realm is being worked on. Silence
> is the loudest signal that a realm is dying. Post it in `#announcements` *and*
> bump your server-list thread.

> ⚠️ **Sustainable beats heroic.** A burst of daily content for two weeks
> followed by a month of silence reads as "the dev burned out." One reliable
> weekly event you can *always* deliver beats an ambitious schedule you'll drop.

---

## Retention levers — the full toolbox

Getting players is half the job; keeping them is the other half (and far cheaper).
Every lever below is something you can actually build with the ModKit.

| Lever | What it does | Build with |
|---|---|---|
| **Smooth first hour** | stops the biggest leak | [`41-growth-onboarding.lua`](files/41-growth-onboarding.lua), [#34-performance](#34-performance) |
| **Regular events** | reasons to log in this week | [Events & Triggers](#27-events-triggers), [PvP](#26-pvp), cadence script |
| **Progression goals** | a long-term chase | [Achievements & Titles](#23-achievements-titles-factions), [Currencies](#29-currencies), [Item Sets & Gems](#28-item-sets-gems) |
| **Custom endgame** | content they can't get elsewhere | [Dungeons & Bosses](#12-dungeons-bosses), [Vendors & Loot](#07-vendors-loot) |
| **Cosmetic chase** | status without power creep | transmog/mount modules ([#16-modules]), vote-token shop |
| **Guilds & group content** | friendships = the stickiest glue | grouping hubs, guild perks, [#40-staff-moderation](#40-staff-moderation) |
| **Recognition** | players feel seen | milestone cheers, voter-of-the-month, event MVPs |
| **Listen & ship** | loyalty from being heard | a `#suggestions` channel + visibly acting on it |
| **Quality-of-life** | reduces friction-quitting | convenience modules ([#16-modules]) |

> 💡 **Community > content, long term.** Features get exhausted; friendships
> don't. A player with three friends and a guild on your realm will stay through
> a dry content patch. A solo player with the best gear will leave the day a
> shinier realm appears. Engineer *grouping* and *belonging*, not just loot.

> ⚠️ **Beware the power-creep retention trap.** Boosting rates or handing out gear
> to chase numbers gives a short spike and a long hangover: the chase evaporates,
> inflation sets in, and veterans leave. Retain with *new things to do* and
> *people to do them with*, not bigger numbers.

> 💡 **Cosmetic chase and donation perks overlap — keep both fair.** The same
> cosmetic-only rule that protects the vote loop applies to any donation/store
> perks you offer for retention. Selling power is both a balance disaster and a
> legal liability; keep paid and voted perks strictly cosmetic/convenience. See
> [Legal, Safety & Donations](#42-legal) before you charge anyone a cent.

---

## Honest expectations for a small realm

This section is the antidote to burnout. Most of those mega-realm population
numbers are years of work, a team, and a lot of luck.

| Reality | What it means for you |
|---|---|
| Most realms start tiny | a handful of players week one is normal, not failure |
| **20–50 concurrent friendly players is a real, successful community** | measure against *that*, not 3,000-pop realms |
| Launch-week spike then a dip is universal | the curious leave; the ones who stay are your actual realm |
| Vanity peak ≠ health | a stable, happy 30 beats a churning 300 |
| Burnout kills more realms than competition | sustainable cadence > heroic sprints |
| Consistency and care compound | a realm that's alive every week quietly out-survives flashier ones |

> 💡 **Serve the people who stayed, not the number that left.** After the launch
> dip, resist the urge to chase the vanity peak with gimmicks. Pour energy into
> the regulars: they're the ones who'll still be here next year, and they recruit.

---

## Metrics that actually matter (and how to read them)

You can't fix a leak you can't see. Track these few numbers — most come straight
from your DB or SOAP, no analytics suite needed. Watch *trends*, not single days.

| Metric | How to get it | What a healthy reading looks like | Why it matters |
|---|---|---|---|
| **Daily unique logins** | `characters` DB: distinct accounts with a login today (or a login-event counter in Eluna) | flat-to-up week over week after the launch dip | the truest "is the realm alive" signal |
| **Concurrent at peak** | SOAP `server info` / `.server info`, sampled by your status bot | stable 20–50 for a healthy small realm | vanity peak ≠ this; a stable floor is the goal |
| **Day-1 / Day-7 retention** | % of new accounts that log in again next day / next week | D1 > ~40%, D7 > ~20% is decent for a small realm | low D1 = first-hour leak; low D7 = nothing-to-return-for leak |
| **Votes per day per list** | `vote_log` table (count per `site_id`, per day) | rising = your rank climbs = free discovery | the compounding engine; a drop here precedes a rank drop |
| **Funnel conversion** | site visits → registrations → first login (web logs + DB) | each step shouldn't lose >half | tells you *which* funnel stage is leaking |
| **Source attribution** | a `?ref=reddit` tag on links + which list a vote came from | shows where real players (not just clicks) come from | stops you wasting effort on dead channels |
| **Discord active members** | server insights (or count of people who posted this week) | a living `#general`, not just joins | community health predicts long-term retention |

> 💡 **One leading indicator beats a dashboard.** If you track only one thing,
> track **D7 retention**. Logins and concurrency are lagging vanity numbers; D7
> tells you *today* whether the realm you built is worth coming back to.

---

## Troubleshooting — when growth goes wrong

These are the failure modes that actually kill small realms. Most are *operational*
(people and process), not bugs in code.

| Symptom | Likely cause | Fix |
|---|---|---|
| **Launch spike, then a cliff to near-zero** | normal dip *plus* a first-hour wall (crash, empty world, confusion) | accept the dip; but re-run the clean-machine gauntlet, fix the snag, seed visible players, ship the first weekly event on time |
| **Discord went dead / `#general` silent** | no cadence, owner stopped posting, or it was over-built with empty channels | reinstate a *predictable* weekly event + changelog; merge dead channels; seed conversation; ask a question players want to answer |
| **Votes stopped / rank fell off the list** | callback erroring (HTTP 500), secret rotated, cron down, or reward stopped mailing so players quit voting | check the list's "test callback" tool + your web error log; confirm SOAP is up; verify reward still mails — a silent payout failure trains players to stop |
| **A vote-farm / replay wave (duplicate rewards)** | callback not signature-verified or not recorded-once | enforce HMAC + `UNIQUE(site_id, account_id, vote_time)` + cooldown ([#33-security](#33-security)); the replay test in *Things to try* must pass |
| **Staff drama / a GM quits or rage-bans** | unclear roles, burnout, no logging of GM actions | document roles, rotate duties, log every GM command, lower the GM's `account_access`/RBAC promptly ([#40-staff-moderation](#40-staff-moderation)) |
| **An exploit/dupe wave tanks the economy** | unvetted custom item/vendor, or a known core bug | hotfix the source, roll back affected accounts from backup, announce honestly; never silently wipe ([#32-backups](#32-backups), [#33-security](#33-security)) |
| **A flood of "unable to connect" on launch day** | ports 3724/8085 not forwarded, wrong `realmlist.address`, or the launcher shipped a stale `realmlist.wtf` | verify port forwarding + the realmlist row + the launcher's bundled file *before* you promote ([#31-website](#31-website)) |
| **Toplist delisted you** | bought votes, duplicate listing, or callback abuse flags | never buy votes; one clean listing per realm; appeal with the list and fix the abuse signal — a delisting can be permanent |
| **Burnout: owner goes quiet for weeks** | heroic cadence you couldn't sustain | drop to a cadence you can *always* hit (one weekly event); recruit a co-owner; a slow living realm beats a fast dead one |
| **Toxic player drives others off** | no enforced code of conduct, slow moderation | apply the escalation ladder (`.mute` → `.ban`) consistently and visibly ([#40-staff-moderation](#40-staff-moderation)); protecting the many > appeasing the one |

---

## Common mistakes & gotchas

- **Promoting before there's anything to play.** A launch post that lands on an
  empty, buggy realm converts curious visitors into permanent skeptics. Soft-launch
  first; promote when the first hour is smooth and the Discord feels inhabited.
- **No hook, or a hook you can't feel until level 80.** "Blizzlike" is invisible.
  If your hook is custom zones or classless play, the player must *feel it in the
  first 30 minutes* or it isn't a hook.
- **Rewarding power for votes.** Gear/stat vote rewards split the population into
  voters vs. non-voters and turn a fun loop into a grind. Cosmetics/currency only.
- **Trusting the browser for vote rewards.** A "claim reward" page that fires from
  the client gets farmed in an afternoon. Reward only from the *verified callback*.
- **Skipping the clean-machine test.** Your dev box hides every onboarding snag.
  Borrow a fresh laptop/VM and walk the whole path or you'll never see what new
  players see.
- **Over-building Discord.** Thirty empty channels feel *more* dead than seven
  used ones. Add channels when the community needs them, not in advance.
- **Inconsistent cadence.** A two-week content sprint then a month of silence reads
  as "dev burned out." One reliable weekly event beats an ambitious dropped schedule.
- **Chasing the vanity peak after the dip.** Boosting rates or handing out gear for
  a number spike causes inflation and a veteran exodus. Serve the regulars instead.
- **No changelog.** Silence is the loudest "this realm is dying" signal. Even three
  lines a week says the place is cared for.
- **Buying votes or spam-advertising.** Lists detect fraud and delist; communities
  ban spammers and the bad first impression sticks. Slow honest growth wins.
- **Secrets in the web root.** A leaked toplist secret or SOAP password lets anyone
  mint rewards or run commands. Keep them out of public paths ([#33-security](#33-security)).

---

## FAQ

**Q: How many players is "successful" for a private realm? When should I quit?**
A: 20–50 concurrent friendly regulars is a *real, successful* community — measure
against that, not 3,000-pop mega-realms. Don't judge by the launch peak; judge by
the stable floor after the dip. "Quit" isn't the question — *sustainable cadence*
is. A realm dies from owner burnout far more often than from low population.

**Q: My launch was great but week two collapsed. Did I fail?**
A: No — the launch-spike-then-dip is universal (see the worked example). The curious
always leave; the people who stay after the dip are your actual realm. Ship the first
weekly event on time, post a changelog, run a "what nearly made you quit?" survey,
and serve the regulars. Do *not* boost rates to chase the lost number.

**Q: Should I pay to get listed higher or buy votes to climb the rankings?**
A: No. Lists detect vote fraud and delistings can be permanent — you'd torch your
best free discovery channel. The legitimate way to climb is the vote-reward loop
(cosmetic reward → players vote daily → rank rises). Compounding honest votes beat
a one-time fraud spike that gets you banned.

**Q: Vote rewards stopped mailing — players are angry. Where do I look?**
A: In order: (1) the list's "test callback" tool — is your URL returning 200? (2)
your web server error log for the handler in `41-growth-vote-reward.php`; (3) is
the worldserver SOAP port up and the password correct? (4) did the cron/queue that
mails rewards die? A silent payout failure trains players to stop voting, so treat
it as a P1. Note: AzerothCore uses SOAP URI `urn:AC` and DB prefix `acore_*`;
TrinityCore uses `urn:TC` and `auth`/`characters` — a copied config from the wrong
core is a common cause ([#31-website](#31-website)).

**Q: How do I keep a small Discord from feeling dead?**
A: Cadence and seeding. Get testers chatting *before* launch so newcomers join
something live. Then never break the heartbeat: a predictable weekly event ("Friday
is always world-boss night"), a weekly changelog, reaction-role event pings for
turnout, and an owner who asks questions in `#general`. Merge channels nobody uses.

**Q: How much custom content do I need before I launch?**
A: One hook executed well, plus a smooth first hour — not a finished game. A realm
that does *one* thing brilliantly out-grows a pile of half-finished gimmicks. Launch
when the first 30 minutes prove your hook and the new-player path is clean on a fresh
machine; then drip new content on a cadence you can sustain.

**Q: A staff member quit angrily / a toxic player is driving people off. What now?**
A: This is the [#40-staff-moderation](#40-staff-moderation) playbook applied to
growth. For staff: document roles, log every GM action, and revoke
`account_access`/RBAC promptly when someone leaves on bad terms. For a toxic
player: apply the escalation ladder consistently and visibly (`.mute` → temp
`.ban` → permanent) — protecting the many who stay beats appeasing the one who
leaves. Quiet, fair, logged enforcement *retains* players.

---

## Tools

| Tool | What it does | Where to get it |
|---|---|---|
| **Server-list / toplist sites** | rank realms by votes; drive discovery + the vote callback | the toplist's own site |
| **SOAP (worldserver)** | lets the website/cron mail rewards & announce in-game | built into the core ([#31-website](#31-website)) |
| **A CMS (WoW-CMS / AzerothCore panels)** | registration + armory + vote + store out of the box | the project's GitHub ([#31-website](#31-website)) |
| **Discord** | the community living room + announcement hub | discord.com |
| **Discord webhooks** | post events/changelogs from the server automatically | a channel's Integrations settings |
| **MEE6 / Carl-bot / Dyno** | auto-roles, welcome, moderation, reaction roles | each bot's website |
| **Cloudflare** | HTTPS + DDoS shield + hides origin for the website | cloudflare.com (free tier) |
| **cron** (or a scheduled task) | fires events/announcements on a fixed schedule | built into Linux; Task Scheduler on Windows |
| **OBS + YouTube** | record your custom content for promo | obsproject.com / youtube.com |
| **A status/uptime bot** | shows up/down + online count to the community | community bots / a small script + SOAP |
| **The cadence + onboarding scripts (this lesson)** | automate first-hour welcome + scheduled events | `files/41-growth-*` below |
| **The launch-week runbook (this lesson)** | hour-by-hour launch timeline + failure-mode recovery | [`41-growth-launch-week.md`](files/41-growth-launch-week.md) |

---

## Things to try

- **The clean-machine gauntlet.** On a fresh VM/laptop, time yourself from "find
  the website" to "playing for an hour." Every snag is a retention bug — fix it.
- **Stand up the vote loop end-to-end** with [`41-growth-vote-reward.php`](files/41-growth-vote-reward.php)
  + [`41-growth-vote-reward.sql`](files/41-growth-vote-reward.sql): cast a test
  vote, confirm one reward mails, then **replay the same callback** and confirm it
  does *not* pay twice. That replay test is the whole security of the loop.
- **Wire the cadence script** ([`41-growth-cadence-announce.sh`](files/41-growth-cadence-announce.sh))
  to a cron job and a Discord webhook; confirm a single command both announces
  in-game and posts to `#announcements`.
- **Run the onboarding script** ([`41-growth-onboarding.lua`](files/41-growth-onboarding.lua))
  and make a brand-new character — verify the welcome, starter kit, and a level-up
  milestone cheer all fire.
- **A "voter of the month" leaderboard** from the query in the vote `.sql` —
  recognition is free retention.
- **A maintenance/launch banner** on the site + a `realmlist allowedSecurityLevel`
  flip (staff-only) for the moment before you flip the doors open ([#31-website](#31-website)).
- **A soft-launch survey** in Discord after week one: "what nearly made you quit?"
  The answers are your prioritized to-do list.
- **A vote-token cosmetic shop** (tokens from votes, spent on mounts/transmog) so
  the loop rewards *fun*, not power.

---

## AzerothCore vs TrinityCore — what differs here

| Thing | AzerothCore | TrinityCore |
|---|---|---|
| SOAP for vote rewards/announce | identical method (`executeCommand`) | identical |
| SOAP namespace `uri` | `urn:AC` | `urn:TC` |
| DB prefix (when reading account/char) | `acore_auth` / `acore_characters` | `auth` / `characters` |
| `send items` / `send money` / `announce` | identical commands | identical |
| Eluna (onboarding script) | via mod-eluna module | built-in / module, same API |
| Community panels available | AzerothCore-specific panels are common | more generic WoW-CMS panels |

In short: the growth *machinery* (SOAP, vote rewards, Eluna onboarding, cron
cadence) is the same on both — only the **SOAP URI** and the **DB prefix** change.
Everything else in this lesson is core-agnostic.

---

## Your growth checklist

- [ ] A **one-sentence hook** that's felt in the first 30 minutes of play
- [ ] New-player path walked on a **clean machine**; every snag fixed
- [ ] **Discord** seeded with real activity before launch; channels + a welcome bot
- [ ] **Onboarding script** live: welcome whisper, modest starter kit, milestone cheers
- [ ] Listed on **multiple server lists**; each list's **vote callback wired**
- [ ] Vote reward is **server-authoritative**: signature-verified, recorded **once**, cooldown enforced, delivered via SOAP
- [ ] Vote rewards are **cosmetic/currency, not power**; replay-double-claim tested and blocked
- [ ] Promotion posts ready for **Reddit/forums/Discords** (rules read); website has hook + shots + Download button
- [ ] **Soft launch** done (testers, load test, friction fixed) before the public date
- [ ] **Public launch** plan: staff online, welcome event, live monitoring, "we're LIVE" everywhere
- [ ] **Content cadence** running: daily nudge, weekly event (cron), monthly patch + changelog
- [ ] **Retention levers** in place: events, progression goals, guilds/grouping, recognition, listen-and-ship
- [ ] Expectations set: **20–50 concurrent = success**; serving the regulars, not the vanity peak
- [ ] **Metrics watched**: D7 retention, daily logins, peak concurrency, votes/day/list, source attribution
- [ ] A **launch-week runbook** ([`41-growth-launch-week.md`](files/41-growth-launch-week.md)) ready; failure modes rehearsed
- [ ] Growth machinery survives a restart; secrets kept out of the web root ([#33-security](#33-security))

---

## ✅ You learned

- Growth is a **funnel + a loop**: discover → site → download → register → connect
  → first hour → first week → retain, and you fix it **top-down**.
- The **launch hook** menu and the rule that one well-executed hook (felt in the
  first 30 minutes) beats ten half-features.
- How to **engineer the first hour** — the clean-machine test, a warm welcome,
  a modest starter kit, milestone cheers — via [`41-growth-onboarding.lua`](files/41-growth-onboarding.lua).
- How to **seed a Discord** (channels + bots) so day-one players join something alive.
- The **voting loop** in full: server lists → signed callback → record-once →
  SOAP reward, built **server-authoritative** with
  [`41-growth-vote-reward.php`](files/41-growth-vote-reward.php) +
  [`41-growth-vote-reward.sql`](files/41-growth-vote-reward.sql).
- **Launch sequencing** (seed → soft → public → steady) with the
  [`41-growth-launch-checklist.md`](files/41-growth-launch-checklist.md) runbook,
  and a concrete **hour-by-hour launch week** ([`41-growth-launch-week.md`](files/41-growth-launch-week.md)).
- The **metrics that matter** (D7 retention above all), the **troubleshooting**
  table of real failure modes, **common mistakes**, and an owner **FAQ**.
- **Content cadence** as the #1 retention signal, automated by
  [`41-growth-cadence-announce.sh`](files/41-growth-cadence-announce.sh) + cron.
- The full **retention toolbox**, the real **tools**, concrete **experiments**,
  the AzerothCore↔TrinityCore differences, and **honest expectations** for a small realm.

Next: [Legal, Safety & Donations](#42-legal) — keeping the realm you just grew on the right side of the line.
