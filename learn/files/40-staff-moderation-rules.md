# <Server Name> Rules & Consequence Ladder

> Drop this into a Discord **#rules** channel and condense the headline points
> into your in-game **MOTD** (`Motd` in `worldserver.conf`). Edit the bracketed
> bits. Short, plain, and enforced beats long and lawyer-y.

## The five rules everyone reads

1. **No cheating or exploiting.** Hacks (fly/speed/teleport), bots, dupe bugs,
   or abusing an unintended mechanic. Found a bug? Report it, don't farm it.
2. **No harassment or hate.** No slurs, threats, doxxing, or targeted abuse.
   Banter is fine; making someone dread logging in is not.
3. **No real-money trading (RMT).** Selling gold/items/accounts/boosts for real
   money is an instant, non-negotiable permaban.
4. **Keep it appropriate in public channels.** No NSFW, no spam, no
   advertising other servers. Names must follow the same rules.
5. **Respect staff and the process.** You don't have to like a ruling; appeal
   it the right way (below). Arguing in chat gets you muted, not unbanned.

## The consequence ladder (what happens, in order)

Moderation is **consistent, not mood-based.** Most offenses climb this ladder;
the severe ones (RMT, hacking, hate) skip straight to the bottom.

| Step | Action | Typical trigger | In-game command |
|---|---|---|---|
| 1 | **Verbal warning** | first minor slip (spam, mild toxicity) | whisper / `.announce` |
| 2 | **Mute 1h** | repeat chat offense | `.mute <player> 60 "reason"` |
| 3 | **Mute 24h** | continued after a mute | `.mute <player> 1440 "reason"` |
| 4 | **Kick** | active disruption right now | `.kick <player> "reason"` |
| 5 | **Tempban 3d** | serious or repeated offense | `.ban character <name> 3d "reason"` |
| 6 | **Tempban 30d** | escalation / second tempban | `.ban account <user> 30d "reason"` |
| 7 | **Permaban** | hacking, RMT, hate, ban evasion | `.ban account <user> -1 "reason"` |
| 7b | **IP ban** | confirmed ban evasion | `.ban ip <ip> -1 "reason"` |

**Skip-to-the-bottom offenses:** confirmed cheating, RMT, hate speech,
real-life threats, and ban evasion. These are step 7 on first contact.

> Every action is **logged with a reason and evidence** (anti-cheat line,
> screenshot, ticket id). No quiet bans. See the case log table in
> `40-staff-moderation-ban-log.sql`.

## How to appeal

You can appeal **any** action exactly once unless new evidence appears:

1. Open a ticket in Discord **#appeals** (or the web form at `<url>`).
2. Include your **account name**, the **action**, and **why** you think it was
   wrong. Be calm and specific.
3. A **different** staff member than the one who issued it reviews the case and
   the logs. Decisions: **upheld / reduced / overturned.**
4. You'll get a written reason. Overturned actions are reversed
   (`.unban` / `.unmute`) and noted in the case log.

**Appeals are not negotiations.** Spamming staff, alt-account begging, or
abusing the appeal channel forfeits the appeal.

## Staff conduct (the standard we hold ourselves to)

- Use the **minimum** power needed. A Helper warns; only a GM bans.
- **Never** ban/mute someone you're personally in conflict with — hand it off.
- **No item-spawning, gold-gifting, or stat-editing for friends.** Ever.
- Log everything. If it isn't logged, it didn't happen.
- Stay in character as "the calm one." Players copy staff tone.
