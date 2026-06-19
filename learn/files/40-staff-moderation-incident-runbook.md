# Staff & Moderation — Incident Runbook (failure modes + recovery)

A printable runbook for the things that go wrong *operationally* on a private realm. Pin it in your
staff channel. Each entry: what you see, why it happens, and the recovery steps — in order.

---

## 1. Worked incident — "active fly-hacker in Alterac Valley" (report → resolution)

A concrete walkthrough using the exact tools from the lesson. Timestamps are illustrative.

| Time | Who | Action | Tool / command | Record created |
|---|---|---|---|---|
| 20:14 | Player "Brom" | files report | `.report Zynk flying over the field` | row in `player_reports`; all online GMs pinged |
| 20:15 | Mod "Ana-GM" | reads queue | `.reports` | — |
| 20:15 | Ana-GM | goes invisible, observes | `.gm visible off` then `.appear Zynk` | — |
| 20:16 | Ana-GM | checks anti-cheat | reads `logs` / mod-anticheat channel | finds 3 fly-hack flags on Zynk's GUID |
| 20:17 | Ana-GM | identifies account | `.pinfo Zynk` | account `zynk22`, IP `203.0.113.40`, 2 other accounts on same IP |
| 20:18 | Ana-GM | freezes to capture proof | `.freeze Zynk` + screenshot | screenshot URL for evidence |
| 20:19 | Ana-GM | applies ladder step 7 (cheating = skip-to-bottom) | `.ban account zynk22 -1 "fly-hack, 3 anticheat flags + screenshot"` | row in `account_banned` |
| 20:20 | Ana-GM | logs the case | `INSERT INTO staff_case_log ...` (action, evidence URL, anticheat log id) | source-of-truth case row |
| 20:21 | Ana-GM | notifies community honestly | `.announce Ban wave: removed a confirmed cheater. Report via .report` | — |
| 21:30 | Player "Zynk" | appeals in #appeals | Discord ticket | appeal thread |
| Next day | **GM "Ravi" (different person)** | reviews case + evidence | `.baninfo account zynk22` + `staff_case_log` lookup | — |
| | Ravi | decision: **upheld** (evidence conclusive) | updates `staff_case_log.appeal_state = 'upheld'` | written reason logged |

**Outcome:** ban stands; the second-set-of-eyes rule means it survives the "the GM who banned me won't unban me"
complaint. Total moderation latency: ~6 minutes from report to ban. The case is fully reconstructable months
later from `player_reports` + `account_banned` + `staff_case_log`.

**If the appeal had been valid** (e.g. the "fly" was a known Druid flight-form bug, no anticheat flags), Ravi
would: `.unban account zynk22`, set `appeal_state = 'overturned'`, write the reason, and DM an apology. Honest
reversals build more trust than never erring.

---

## 2. When it goes wrong — failure-mode table

| Symptom | Likely cause | Fix / recovery |
|---|---|---|
| A staffer banned a rival / abused power | no `GM.LowerSecurity=0`, or too much power granted too fast | immediately `.account set gmlevel <staffer> 0 -1`; audit their actions via `SELECT * FROM staff_case_log WHERE actor='X'` and `logs`; reverse bad bans; post a transparent note |
| Discord went dead / toxic over a weekend | no coverage roster, no AutoMod, owner burned out | turn on AutoMod + slow-mode now; post a pinned "we're rebuilding moderation" note; recruit 1–2 Helpers; set posted coverage hours (nobody is on 24/7) |
| Ban-evasion wave (same person, new accounts) | only character/account banned, not IP; free registration | `.pinfo` the alts → shared IP/HWID; `.ban ip <ip> -1`; raise `ChatLevelReq.Channel`; add email verification on registration (see [Website](#31-website)) |
| Mass gold-spam in `/2 Trade` | no chat-level requirement, no flood guard | set `ChatLevelReq.Channel=10`, `ChatFlood.*` on; Discord AutoMod keyword filter; `.ban account` the spammers; spammers are skip-to-bottom |
| Staff drama / two GMs feuding publicly | no "don't moderate conflicts" rule, no escalation path | both step back; owner (or neutral senior) takes the case; enforce hand-off rule; if it recurs, demote — culture is set from the top |
| RBAC change didn't take effect | forgot `.reload rbac`, edited wrong realm's `account_access`, or wrong core's permission IDs | run `.reload rbac`; confirm `RealmID=-1`; re-list real IDs (`SELECT * FROM rbac_permissions WHERE name LIKE 'command.%'`) — IDs differ AC vs TC |
| Discord bridge bot can ban but logs nothing | bot writes to SOAP but not to `staff_case_log` / mod-log | fix the bot to mirror BOTH (one source of truth); never run SOAP off-localhost; use a dedicated limited GM account, not owner |
| Exploit/dupe spreading fast (gold/item) | a new content bug ([Items](#03-item), [Vendors & Loot](#07-vendors-loot)) | announce maintenance, take the realm down if needed, `.lookup` the item, patch/disable the source, roll back from [backups](#32-backups) if economy is wrecked, communicate honestly |
| Appeals pile up, players rage "corrupt server" | no appeal channel, or issuer judges own appeals | stand up #appeals + ticket bot; enforce second-eyes rule; publish typical turnaround time |
| Players whisper-spamming a GM they can see | GM logged in visible / `GM.WhisperingTo=1` | default presence to hidden (`GM.Visible=0`, `GM.LoginState=0`); `GM.WhisperingTo=0`; use the report flow instead of DMs |

---

## 3. Launch-week / staff-onboarding day-by-day

A first-week template so the human layer is ready *before* players arrive.

| Day | Focus | Concrete steps |
|---|---|---|
| -7 | Foundations | apply RBAC tiers; create separate staff accounts; write rules to MOTD + #rules + website; enable LogDB + `commands.gm` appender |
| -3 | Tooling | Discord AutoMod + mod-log channel + ticket bot; test the SOAP bridge on a test account; deploy the `.report` flow |
| -1 | Dry run | mock-incident drill (report → tempban → log → appeal → resolve); confirm coverage roster; pin the staff handbook |
| 0 (launch) | Coverage | staggered staff shifts during peak; watch flood/spam guards; announce rules + report command on login |
| +1 | Triage | clear the report/ticket backlog; first transparency post ("X players online, Y issues fixed") |
| +3 | Tune | adjust chat-level/flood thresholds from real data; demote anyone overgranted; thank staff publicly |
| +7 | Retro | read GM survey results; audit `account_access`; schedule the first recurring event ([Growth](#41-growth)) |
