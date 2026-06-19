# Launch Runbook & Checklist (41-growth)

A copy-paste, do-this-in-order runbook for taking a 3.3.5a realm from "it works
on my PC" to a public launch you won't regret. Print it, tick it, keep it.

> The golden rule: **you only get one launch day.** A messy first impression on a
> small realm is fatal because there's no crowd to paper over it. Soft-launch
> first, fix the friction, *then* invite the public.

---

## T-minus 2-4 weeks: foundation

- [ ] Pick ONE clear **hook** and write it in a single sentence (your tagline).
- [ ] Stand up the **Discord** (channels: #welcome, #announcements, #support,
      #bugs, #general, #screenshots). Pin the rules + how-to-connect.
- [ ] Website live with: hook, screenshots, feature list, **big Download button**,
      register page, and a working **realmlist.wtf** download/launcher.
- [ ] Backups running and a restore *actually tested* (Lesson 32).
- [ ] Security pass done (Lesson 33): MySQL+SOAP localhost-only, brute-force
      auto-ban, GM tiers, firewall = only 3724/8085 exposed.
- [ ] Hosting sized for your expected peak with headroom (Lesson 39).

## T-minus 1-2 weeks: soft launch (friends + testers)

- [ ] Invite a small group of friends/testers (10-30 people).
- [ ] Walk the **new-player path on a CLEAN machine**: download -> install ->
      set realmlist -> register -> create char -> first hour. Note every snag.
- [ ] Fix the top friction points (most "I quit" moments happen in the first hour).
- [ ] Load-test: get everyone online at once; watch CPU/RAM/diff (Lesson 34).
- [ ] Confirm the **voting loop** end-to-end: vote -> callback -> reward mailed once.
- [ ] Confirm **vote rewards can't be double-claimed** (replay the callback).
- [ ] Seed starter content/events so day-one isn't an empty world.

## T-minus 1-2 weeks: hype the date

- [ ] Announce the **public launch date** (a real date, 1-2 weeks out).
- [ ] List on the major **server-list sites** (set their callback secret = your
      vote-reward secret). Don't beg for votes before there's anything to play.
- [ ] Post on relevant Reddit / WoW-emu forums / Discords (read each community's
      self-promo rules; one good post beats ten spammy ones).
- [ ] Schedule a **launch-day welcome event** (and put it on the calendar).
- [ ] Pre-write your first week of changelog/event posts.

## Launch day

- [ ] You + all staff **online and visible**; fast support in #support.
- [ ] Run the welcome event; keep energy high in chat (energy is contagious).
- [ ] Watch logs + performance in real time; have a rollback/restart plan ready.
- [ ] Post the "we're LIVE" message everywhere (Discord, lists, forums).
- [ ] Triage bugs publicly in #bugs - visible responsiveness builds trust fast.

## The first month (retention)

- [ ] **Weekly event** on a fixed day (cadence script: 41-growth-cadence-announce.sh).
- [ ] **Monthly content patch** with a written changelog every time.
- [ ] Reply to feedback and visibly ship at least one requested change.
- [ ] Foster guilds + group content; spotlight players (voter of the month, etc.).
- [ ] Keep voting alive - it's the main organic discovery engine.

---

## Honest expectations

- A stable **20-50 concurrent** friendly players is a *real, successful* small
  realm. Most servers start tiny; many mega-realms began this way.
- Expect a launch-week spike, then a dip as the curious leave. The people who
  stay are your actual community - serve them, not the vanity peak number.
- **Consistency and care beat hype.** A realm that's alive, fair, and welcoming
  every week will out-survive a flashier one that goes quiet.
