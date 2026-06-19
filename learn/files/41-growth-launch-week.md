# 41-growth — Launch-week runbook (hour-by-hour)

A concrete, do-this-next launch plan for a small WoW 3.3.5a (WotLK) realm run by a
2-person staff team (owner + one trusted GM). Pair it with the broader
`41-growth-launch-checklist.md`. Times are *server time*; shift to your timezone.
This is operations, not code — print it and tick the boxes live.

Core-agnostic. Where it matters: AzerothCore SOAP URI is `urn:AC` and DB prefixes
are `acore_auth` / `acore_characters`; TrinityCore is `urn:TC` and `auth` /
`characters`. GM commands (`.server info`, `.announce`, `.ban`, `.mute`) are the
same on both.

---

## T-14 days — Seed week

- [ ] Core systems verified on a **clean VM** (full new-player gauntlet).
- [ ] Discord stood up: ~7 channels (`#welcome`, `#announcements`, `#support`,
      `#bugs`, `#general`, `#screenshots`/`#lfg`, private `#staff`).
- [ ] 6–10 testers invited and **chatting** (seed real activity).
- [ ] Onboarding Eluna script live; welcome whisper + starter kit fire on a new char.
- [ ] One test vote on each list mails a token; **replay the same callback** and
      confirm it does NOT pay twice.
- [ ] One nightly backup confirmed **restorable** (restore to a scratch DB, not just
      "the cron ran").

## T-7 days — Soft launch opens (testers only)

- [ ] Download link shared by *unlisted* URL to ~25 invited testers.
- [ ] Watch `worldserver` console + `Server.log` live during peak test hours.
- [ ] Keep a friction list in `#staff`. Common real finds:
      - a custom quest with a broken `gossip_menu` / missing text
      - starter-kit mail arriving *after* the welcome whisper (reorder it)
      - a tester crashing without the 4GB client patch
      - "unable to connect" → a stale `realmlist.wtf` bundled in the launcher
- [ ] Load-check: have testers log in together at one time; watch CPU/RAM.

## T-3 days — Lock and pre-write

- [ ] Friction list cleared (or each item triaged with a known fix).
- [ ] Post the launch **date + time + timezone** everywhere and pin it.
- [ ] **Pre-write** the "we're LIVE" post and save it as a draft (don't write copy
      at launch hour).
- [ ] Schedule the launch event in the cadence cron (e.g. a guided custom-zone tour
      at T-0 + 1h).
- [ ] Confirm ports 3724 (auth) and 8085 (world) forwarded; `realmlist.address` row
      correct; the launcher ships the *current* `realmlist.wtf`.

## Launch day (example: doors open 18:00)

| Clock | Action | Who / tool |
|---|---|---|
| 17:30 | Final backup; restart worldserver clean; both staff online | owner + GM |
| 17:55 | Flip Download button public; un-gate registration | owner (website) |
| 18:00 | Fire the saved "we're LIVE" post to ALL channels at once | owner |
| 18:00–19:00 | GM parks in `#support`; owner watches `#bugs` + console | both |
| 19:00 | Scheduled welcome event auto-announces in-game + Discord | cadence cron |
| 22:00 | "Thanks + here's tomorrow" recap post | owner (`#announcements`) |

**Realistic outcome:** a spike of ~40–70 unique logins over the day, ~20–35
concurrent at peak, a handful of bugs fixed-or-acknowledged *visibly* in `#bugs`,
and votes starting to trickle in. Visible responsiveness > zero bugs.

## T+1 to T+7 — The dip (this is normal)

- [ ] Concurrent settles to ~10–20. **Do not panic. Do not boost rates.**
- [ ] Ship the first **weekly event on schedule** no matter what.
- [ ] Post a 3-line **changelog** in `#announcements` and bump your list thread.
- [ ] Run the soft-launch survey: *"What nearly made you quit?"* → that's your
      week-2 to-do list.
- [ ] Check metrics: D1 retention (target >~40%), D7 (target >~20%), votes/day/list.

---

## Failure-mode quick recovery (keep handy during launch)

| Symptom | First move |
|---|---|
| Flood of "unable to connect" | check port forwarding, `realmlist.address`, launcher's bundled `realmlist.wtf` |
| Crashes in hour one | confirm 4GB patch shipped; check `Server.log` / crash dumps; restart clean |
| Votes not mailing | list's test-callback tool → web error log → is SOAP up / password right → did the reward cron die |
| Duplicate vote rewards (replay/farm) | verify HMAC + `UNIQUE(site_id, account_id, vote_time)` + cooldown; re-run the replay test |
| Exploit/dupe wave | hotfix source → roll back affected accounts from backup → announce honestly |
| Toxic player | escalation ladder `.mute` → temp `.ban` → permanent; log it |
| Toplist delisted you | never bought votes; one listing per realm; appeal + fix the abuse signal |
| Owner burning out | drop to a cadence you can ALWAYS hit (one weekly event); recruit a co-owner |

---

## Useful live commands (worldserver console or in-game GM)

```
.server info                 # uptime + online player count (sample for your status bot)
.announce <text>             # broadcast to all online players
.gm on / .gm off             # toggle GM mode/visibility while supporting
.mute <player> <minutes>     # silence a toxic player (escalation step 1)
.ban account <name> <time> <reason>   # temp/permanent account ban (escalation step 2)
.account set gmlevel <name> <level> <realmID>   # adjust/revoke staff access (AC: account_access; TC: RBAC)
```

Keep a record of every GM action (the core logs them; also note major ones in
`#staff`) — accountability protects you and the community.
