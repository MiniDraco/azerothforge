# Incident & Cease-and-Desist Playbook — <Your Realm Name>

> Calm, non-alarmist steps for the two scenarios most likely to land on a hobby realm:
> (A) a legal notice (cease & desist / takedown), and (B) a data breach.
> **Information, not legal advice — if anything serious arrives, talk to a real lawyer.**

---

## A. You received a cease & desist (C&D) / takedown

A C&D is a letter asking you to stop. For a hobby realm the **norm is to comply** — and
the typical "worst case" is exactly this: you shut down. It is rarely a lawsuit when there
is no money involved.

**Do, in order:**
1. **Don't panic and don't ignore it.** Read it fully. Note who sent it and any deadline.
2. **Don't post it publicly or argue online.** Stay quiet and low-profile.
3. **Preserve, don't destroy.** Don't go scrubbing things in a way that looks like spoliation;
   just stop the infringing activity.
4. **Stop the realm / the named activity** by the deadline if you intend to comply (most do).
   Take the listed services offline.
5. **Stop accepting donations immediately.** Money is the biggest risk multiplier; cut it first.
6. **If money was ever involved, or the letter threatens damages, consult a lawyer** in your
   jurisdiction before responding. Do not sign or agree to anything you don't understand.
7. **Communicate honestly but minimally** to your players ("the realm is closing"), without
   admitting legal conclusions.

**Prevention (lowers the odds you ever get one):**
- Run small, quiet, non-commercial, player-first.
- Never sell power; keep donations cost-covering and cosmetic-or-nothing.
- Don't distribute Blizzard's client; require players to own the game.
- Avoid mass advertising and obvious commercial branding.

---

## B. You suspect a data breach (player emails / verifiers exposed)

1. **Contain.** Take the affected service offline; rotate DB and SOAP credentials; close any
   exposed port (MySQL must be localhost-only — see lesson 33).
2. **Assess.** What was reachable? Because passwords are SRP6 verifiers (not plaintext), the
   risk is lower, but emails/IPs are still personal data.
3. **Reset.** Force password changes; invalidate sessions; re-issue 2FA where used.
4. **Notify.** Tell affected players plainly what happened, what was exposed, and what to do.
   Some jurisdictions (GDPR/CCPA) require notification within set timeframes — check.
5. **Fix the root cause** and write it down so it can't recur.
6. **Restore from a known-good backup** if data was altered (see lesson 32).

---

## Keep this handy
- [ ] A real contact email that you actually monitor.
- [ ] Off-site, tested backups (lesson 32).
- [ ] A one-paragraph "we're shutting down" message drafted in advance.
- [ ] DB/host already hardened (lesson 33) so a breach is unlikely and survivable.
