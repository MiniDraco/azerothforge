# Launch-Week Legal & Safety Readiness Timeline

> **Information, not legal advice.** A practical countdown to wire up the legal,
> ethics, and player-safety pieces *before* the public sees your realm — not after.
> For real decisions, consult a lawyer in your jurisdiction.

The goal: by the time anyone can register, the non-affiliation notice, privacy
note, conduct rules, SRP6 verification, data-minimization, and the C&D/breach
playbook are all already in place. Doing this after launch means you're protecting
players you've already exposed.

---

## T-7 days — Posture & paperwork

- [ ] Decide your **rung on the risk ladder** (quiet hobby is the default). Write it down.
- [ ] Draft the **non-affiliation banner** ("Fan project. Not affiliated with Blizzard. Non-commercial.").
- [ ] Adapt the **privacy policy**, **terms of service**, and **donation page** templates to your realm.
- [ ] Decide donations: **off, or on with the do/don't checklist fully ticked.** Default to off for week one.
- [ ] Read your **payment processor's AUP** if you plan to enable donations later.

## T-5 days — Data & accounts

- [ ] Run the **data inventory** query — confirm exactly what personal data you'll hold.
- [ ] **Verify SRP6**: open the `account` table, confirm `salt`/`verifier`, **no plaintext column**.
- [ ] Create a **read-only website DB user** so a site bug can't dump credentials.
- [ ] Set a **retention policy** for `last_ip` and logs; schedule the prune query.
- [ ] Confirm registration collects the **minimum** (username + verifier, email optional).

## T-3 days — Safety & moderation scaffolding

- [ ] Publish **conduct rules** (harassment / hate / threats → out) on site + Discord.
- [ ] Stand up an **abuse-report path** a human reads (ticket, email, or Discord mod channel).
- [ ] Define **GM ranks** and who can do what (see [Staff & Moderation](#40-staff-moderation)).
- [ ] Decide your **minor-data stance** (COPPA/local age threshold); add it to the ToS.
- [ ] Test a **`.account delete`** on a throwaway account — confirm characters are removed.

## T-1 day — Hardening & dry runs

- [ ] Confirm **MySQL bound to localhost**, non-root DB user, hardened SSH ([Security](#33-security)).
- [ ] Confirm **backups run and restore** ([Backups](#32-backups)).
- [ ] Dry-run a **data-access export** for one test account — can you do it in 5 minutes?
- [ ] Save the **C&D / breach incident playbook** and a **drafted shutdown message** with your backups.
- [ ] If donations are on: wire perk delivery through the **No-P2W guardrail**, add one cosmetic item, test a refusal.

## Launch day — Go quiet-loud, not loud-loud

- [ ] Publish the **non-affiliation banner** prominently before the first registration.
- [ ] Open registration; **watch logs** for failed-login storms (brute force) and auto-ban.
- [ ] Announce in a **measured** way (one or two relevant communities) — not a paid-ad blitz.
- [ ] Have **two GMs on** for the first hours; keep the report path visible.

## Launch +7 days — Review

- [ ] Re-run the **data inventory** — did you start hoarding anything you don't need? Prune it.
- [ ] Review **moderation incidents**; refine conduct rules and GM command policy.
- [ ] If donations are on, **post the first transparency total** (cost vs. received).
- [ ] Sanity-check the **risk ladder**: did launch quietly raise your profile? Adjust advertising down if so.
- [ ] Confirm the **incident playbook + shutdown message** are still current.

---

> Cross-references: [Hosting](#39-hosting), [Security](#33-security), [Backups](#32-backups),
> [Website](#31-website), [Staff & Moderation](#40-staff-moderation), [Growth](#41-growth).
