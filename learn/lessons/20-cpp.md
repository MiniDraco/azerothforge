<!-- pass2-complete -->
# C++ Core Scripting

This is the deep end of the pool. Almost everything in this course is achievable with **SQL**, **DBC**
edits, **SmartAI** ([Lesson 08](#08-smartai)), and **Eluna** Lua ([Lesson 05](#05-lua)) — and you should
reach for those first because they iterate in seconds. But some logic is genuinely **too complex, too
stateful, too performance-sensitive, or too "new-system"** to live anywhere but the compiled core. That's
what C++ scripting is for: you write `.cpp` files against the core's **ScriptMgr** API, compile them into
the `worldserver` binary, and link them to game objects from the database. This lesson teaches the model
honestly — *when* to use it, the *full menu* of script base types, the canonical **ScriptedAI + EventMap**
boss pattern worked end-to-end, a real **PlayerScript** hook, where the files live, and the build loop.

⬇ Downloadable files (full headers + how-to-apply inside):
[20-cpp-boss.cpp](files/20-cpp-boss.cpp) (worked ScriptedAI boss) ·
[20-cpp-playerscript.cpp](files/20-cpp-playerscript.cpp) (PlayerScript hooks) ·
[20-cpp-module-skeleton.txt](files/20-cpp-module-skeleton.txt) (every file of a complete mod-cheeky module) ·
[20-cpp-summon-phase.cpp](files/20-cpp-summon-phase.cpp) (SummonList add-spawning AI) ·
[20-cpp-spellscript.cpp](files/20-cpp-spellscript.cpp) (SpellScript + AuraScript + binding)

![The C++ compile loop: your .cpp subclasses ScriptedAI and registers with ScriptMgr; cmake plus make compiles it into the binary (not hot-reloadable); the world DB links a creature_template ScriptName to it; restarting worldserver runs the script in combat](assets/20-cpp.svg)

> **The core idea:** C++ scripts don't run *on top of* the server like Lua — they are **compiled into the
> server**. You subclass a hook class (`ScriptedAI`, `PlayerScript`, …), override the events you care about,
> register the class with **ScriptMgr**, rebuild, and bind it to content by name. The trade for that power is
> a **full recompile + restart** on every change — there is **no hot reload**.

> 💡 **Read these first:** [Engine Setup](#01-engine) (where the core source lives), [Creatures](#04-creature)
> (you'll link a `creature_template`), [Eluna](#05-lua) (prototype here first), and [Modules](#16-modules)
> (the recommended place to *put* your C++).

---

## When C++ — and when NOT

Be honest with yourself: every line of custom C++ is something you must **re-merge and recompile** every
time you update the core. The bar to clear it should be high. Use this table.

| Reach for C++ when… | Why C++ specifically | Stay in Lua/SmartAI when… |
|---|---|---|
| **Complex, stateful raid encounters** — multi-phase, adds, soft-enrages, achievements, intermission timers | EventMap + a real object give you clean state machines; matches how Blizzlike bosses are written | a 1–3 ability creature with a phase — SmartAI/Eluna nail it |
| **Brand-new systems** — a custom battleground, currency engine, crafting overhaul, dungeon-finder tweak | needs deep hooks (PlayerScript, WorldScript) and data structures Lua can't reach | a vendor, a quest chain, a teleporter — pure SQL/Lua |
| **Hot performance paths** — logic that runs every tick for every player/creature | compiled native code; no Lua VM overhead per call | anything event-driven and occasional — Eluna's overhead is irrelevant |
| **SpellScript / AuraScript behavior** — a spell that needs custom on-hit/on-tick C++ logic | the spell system's script hooks are C++-only | a spell you can build by cloning + editing `spell.dbc`/`spell_*` ([Spells](#09-spells)) |
| **Distributable modules** you want others to install | ships as a proper compiled [module](#16-modules) | one-off content for your realm only — Eluna is shareable too |
| **Deterministic, race-free instance save data** | `InstanceScript` persists boss/encounter state correctly | content with no cross-pull persistence needs |

> ⚠️ **The 95% rule.** Most realms *never need to write a line of C++.* If you can express it in SmartAI or
> Eluna, do — you'll ship faster and survive core updates painlessly. The right workflow is **prototype the
> behavior in Eluna**, confirm the design, and port to C++ only when you hit a wall (real state machine,
> per-tick performance, a hook Eluna doesn't expose).

> 💡 **Eluna IS C++'s little sibling.** Eluna is itself a C++ module that exposes the same engine objects
> (`Creature`, `Player`, `GameObject`) to Lua. Learning Eluna first means the C++ object methods
> (`me->CastSpell`, `player->AddItem`) already feel familiar.

---

## The ScriptMgr model — every script base type

`ScriptMgr` is the core's registry of script hooks. You **subclass** one of its base classes, **override**
the virtual methods (the "events") you care about, and **register** an instance. Each base type hooks a
different part of the game. This is the full menu — pick the one whose events match what you're reacting to.

| Script base type | What it attaches to | Key hooks (override these) | Use it for |
|---|---|---|---|
| **CreatureScript** / **ScriptedAI** | a single creature entry (via `ScriptName`) | `JustEngagedWith`, `UpdateAI`, `Reset`, `JustDied`, `JustSummoned`, `DamageTaken`, `MovementInform`, `KilledUnit` | boss & elite AI — the workhorse; covered in depth below |
| **PlayerScript** | every player (global, no binding) | `OnLogin`, `OnLogout`, `OnLevelChanged`, `OnPVPKill`, `OnCreatureKill`, `OnGiveXP`, `OnMoneyChanged`, `OnDuelStart`, `OnMapChanged`, `OnChat` | server-wide systems: login rewards, kill streaks, custom XP/money rules |
| **GameObjectScript** / **GameObjectAI** | a gameobject entry (via `ScriptName`) | `OnGossipHello`, `OnGossipSelect`, `OnQuestAccept`, `OnReportUse`, `UpdateAI` (on `GameObjectAI`) | interactive doors, levers, custom-logic chests, puzzle objects ([GameObjects](#11-gameobjects)) |
| **SpellScript** | a spell id (via `spell_script_names`) | `OnEffectHit`, `OnEffectHitTarget`, `BeforeCast`, `OnCast`, `OnCheckCast`, `OnObjectAreaTargetSelect` | custom spell mechanics: bespoke targeting, conditional damage, side-effects on hit |
| **AuraScript** | an aura/buff id (same table) | `OnEffectApply`, `OnEffectRemove`, `OnEffectPeriodic`, `OnEffectProc`, `CalcAmount` | custom buff/DoT behavior: scaling ticks, proc logic, stack interactions |
| **WorldScript** | the world itself (global) | `OnStartup`, `OnShutdown`, `OnConfigLoad`, `OnUpdate` (per server tick) | server-wide timers, reading your module's `.conf`, scheduled global events |
| **InstanceMapScript** + **InstanceScript** | a dungeon/raid map id | `GetInstanceScript`; on `InstanceScript`: `OnCreatureCreate`, `SetData`/`GetData`, `SetBossState`, `Update`, `ReadSaveDataMore` | dungeon state: door control, boss-order gating, saved progress, achievements |
| **CommandScript** | adds GM/player chat commands | `GetCommands()` returning a `ChatCommandTable` | custom `.commands` with RBAC permission levels ([Security](#33-security)) |
| **AchievementCriteriaScript** | a custom achievement criterion | `OnCheck` | achievements whose completion logic isn't expressible in data alone |
| **BattlegroundScript** / **OutdoorPvP** | a BG/zone PvP instance | map lifecycle + scoring hooks | whole custom battlegrounds or world-PvP zones |
| **ItemScript** | an item entry (via `ScriptName`) | `OnUse`, `OnQuestAccept`, `OnExpire` | "use this item to…" logic that's too complex for `item_template` flags |

> 💡 **How a script "finds" its content.** Two binding styles. **Per-entry** scripts (Creature, GameObject,
> Item) bind by a **`ScriptName` string** you put in the DB row. **Global** scripts (Player, World) need no
> binding — they fire for everyone. **Spell/Aura** scripts bind via the `spell_script_names` table.

### How each base type is *registered* (the `AddSC_*` line)

The base type alone isn't enough — each one is registered into ScriptMgr with a **different macro or
`new`**, and bound to content in a **different place**. This is the column most beginners get wrong (they
copy a `new MyScript()` onto a ScriptedAI and the boss silently never loads). Memorize this map.

| Base type | Register with | Bound to content via | Why / example |
|---|---|---|---|
| **ScriptedAI** (creature) | `RegisterCreatureAI(StructName);` | `creature_template.ScriptName` (string) | the struct, not a class — `RegisterCreatureAI` macro does the factory glue |
| **CreatureScript** (older/manual) | `new MyCreatureScript();` | `creature_template.ScriptName` | only when you need `GetAI()`/`OnGossipHello` style overrides on the *script* object |
| **GameObjectAI** | `RegisterGameObjectAI(StructName);` | `gameobject_template.ScriptName` | door/lever AI; same factory style as creatures |
| **PlayerScript** | `new MyPlayerScript();` | nothing (global) | the ctor string is the label in logs, **not** a binding key |
| **WorldScript** | `new MyWorldScript();` | nothing (global) | reads your `.conf` in `OnConfigLoad`, ticks in `OnUpdate` |
| **SpellScript** | `RegisterSpellScript(ClassName);` | `spell_script_names.spell_id` | one class can bind to **many** spell ids via multiple rows |
| **AuraScript** | `RegisterSpellScript(ClassName);` | `spell_script_names.spell_id` | same table & macro as SpellScript |
| **SpellScript+AuraScript in one class** | `RegisterSpellAndAuraScriptPair(C, C);` | `spell_script_names.spell_id` | a spell that is both an instant effect *and* leaves an aura |
| **InstanceMapScript** | `new MyInstanceScript();` | `instance_template.script` (TC) / map row | returns an `InstanceScript` from `GetInstanceScript()` |
| **CommandScript** | `new MyCommandScript();` | nothing (global) | `GetCommands()` returns the `ChatCommandTable` |
| **ItemScript** | `new MyItemScript();` | `item_template.ScriptName` | "use this item to…" logic |

> ⚠️ **`RegisterCreatureAI` vs `new`.** Modern ScriptedAI uses the **`RegisterCreatureAI(struct)`** macro,
> which generates the per-spawn factory for you. The old `new MyCreatureScript()` style is for the *script*
> object (gossip/quest hooks). Mixing them up is the #1 reason a freshly-compiled boss loads the binary fine
> but the creature behaves vanilla — the AI was never registered.

> 📸 *Screenshot slot: the `src/server/scripts/` tree open in an editor showing the per-system folders
> (Northrend, Spells, Commands, …) -> save as assets/shots/20-cpp-scripts-tree.png*

---

## Worked example 1 — a full ScriptedAI boss

This is the pattern Blizzlike encounters use everywhere. The two pillars:

- **`ScriptedAI`** — your AI is a `struct` that inherits `ScriptedAI`. It holds per-creature state and
  overrides combat hooks. The core constructs one instance **per spawned creature**.
- **`EventMap`** (the `events` member) — a tiny scheduler. You `ScheduleEvent(id, delay)` to arm a timer,
  call `events.Update(diff)` each tick, then drain ready events with `events.ExecuteEvent()`. This replaces
  hand-rolled "if (timer <= 0)" countdowns and is **the** idiomatic way to time abilities.

```cpp
#include "ScriptMgr.h"
#include "ScriptedCreature.h"   // ScriptedAI, EventMap, DoCast* helpers

enum CheekySpells { SPELL_CLAW = 16827, SPELL_HOWL = 9347, SPELL_ENRAGE = 8599 };
enum CheekyEvents { EVENT_CLAW = 1, EVENT_HOWL = 2, EVENT_ENRAGE = 3 };
enum CheekyText   { SAY_AGGRO = 0, SAY_PHASE = 1, SAY_DEATH = 2 };  // creature_text groupids

struct npc_cheeky_wolf : public ScriptedAI
{
    npc_cheeky_wolf(Creature* creature) : ScriptedAI(creature) { }

    bool _enraged = false;                         // per-instance state lives here

    void Reset() override                          // on spawn AND on evade/reset
    {
        _enraged = false;
        events.Reset();
    }

    void JustEngagedWith(Unit* /*who*/) override   // combat starts
    {
        Talk(SAY_AGGRO);                           // line from creature_text
        events.ScheduleEvent(EVENT_CLAW, 6s);
        events.ScheduleEvent(EVENT_HOWL, 12s);
    }

    void JustDied(Unit* /*killer*/) override { Talk(SAY_DEATH); }

    void UpdateAI(uint32 diff) override            // the heartbeat, every tick
    {
        if (!UpdateVictim()) return;               // no target -> bail (handles evade)
        events.Update(diff);                       // advance timers by elapsed ms

        if (!_enraged && me->HealthBelowPct(25))   // one-shot low-HP phase
        {
            _enraged = true;
            Talk(SAY_PHASE);
            events.ScheduleEvent(EVENT_ENRAGE, 1s);
        }

        while (uint32 eventId = events.ExecuteEvent())   // drain ready events
        {
            switch (eventId)
            {
                case EVENT_CLAW:   DoCastVictim(SPELL_CLAW); events.ScheduleEvent(EVENT_CLAW, 8s); break;
                case EVENT_HOWL:   DoCastAOE(SPELL_HOWL);    events.ScheduleEvent(EVENT_HOWL, 18s); break;
                case EVENT_ENRAGE: DoCast(me, SPELL_ENRAGE, true); break;   // true = triggered
            }
        }

        DoMeleeAttackIfReady();                     // auto-attack between specials
    }
};

void AddSC_cheeky_boss()
{
    RegisterCreatureAI(npc_cheeky_wolf);           // binds struct <-> ScriptName string
}
```

**Then link it to a creature in the world DB:**
```sql
UPDATE creature_template SET ScriptName = 'npc_cheeky_wolf' WHERE entry = 900100;
```

The `ScriptName` string must match the registered struct name. The creature entry (`900100`) must already
exist ([Creatures](#04-creature)) and have `creature_text` rows for groups 0–2 so the `Talk()` calls speak.

### The ScriptedAI hooks worth knowing

| Hook | Fires when | Typical use |
|---|---|---|
| `Reset()` | spawn and on evade/reset | clear flags & the EventMap to a clean slate |
| `JustEngagedWith(Unit*)` | combat begins | aggro yell, schedule the opening abilities |
| `UpdateAI(uint32 diff)` | every server tick | drive the EventMap, phase checks, melee |
| `JustDied(Unit* killer)` | the boss dies | death yell, loot/achievement triggers |
| `KilledUnit(Unit*)` | the boss kills something | "slay" lines |
| `JustSummoned(Creature*)` | it summons an add | track/AI the add, add to a summon list |
| `DamageTaken(Unit*, uint32&)` | it takes damage | absorb shields, intermission triggers |
| `MovementInform(uint32 type, uint32 id)` | it finishes a movement (e.g. point) | chain movement, start an event at a spot |
| `SpellHit(Unit*, SpellInfo const*)` | a spell lands on it | react to interrupts/dispels |
| `SummonedCreatureDespawn(Creature*)` | a tracked summon dies/despawns | remove it from your `SummonList` so the list stays clean |
| `EnterEvadeMode(EvadeReason)` | the boss resets/leashes | custom evade (e.g. reset a door, broadcast a wipe) |
| `IsSummonedBy(WorldObject*)` | this creature was summoned | wire an add back to its boss/owner |
| `DoAction(int32 actionId)` | another script calls `me->AI()->DoAction(x)` | cross-creature signalling (boss tells an add to enrage) |
| `OnSpellCast`/`SpellHitTarget` | the boss finishes casting / its spell hits a target | combo-point or follow-up logic |
| `JustReachedHome()` | it arrives back at spawn after evade | re-set passive state, respawn adds |

> 💡 **Time literals need C++14 chrono.** `6s`, `12s`, `1500ms` work because both cores enable
> `using namespace std::chrono_literals` in the script headers. On a very old core you may need plain
> milliseconds: `events.ScheduleEvent(EVENT_CLAW, 6000);`. When in doubt, pass an integer (milliseconds).

> 💡 **Adds need `SummonList`.** Any boss that spawns adds should hold a `SummonList _summons{me};`, call
> `_summons.Summon(s)` in `JustSummoned`, `_summons.Despawn(s)` in `SummonedCreatureDespawn`, and
> `_summons.DespawnAll()` in `Reset`/`JustDied`. The full pattern is in
> [20-cpp-summon-phase.cpp](files/20-cpp-summon-phase.cpp) — this is the backbone of every real raid fight.

> 💡 **`me` is your creature.** Inside any `ScriptedAI`, `me` is the `Creature*` you're controlling — that's
> why `me->HealthBelowPct(25)` and `DoCast(me, …)` work. The `DoCast*` family (`DoCastVictim`, `DoCastAOE`,
> `DoCast(target, id, triggered)`) are convenience wrappers `ScriptedAI` gives you.

> ⚠️ **Don't block in `UpdateAI`.** It runs for every creature every tick. No sleeps, no heavy loops, no
> synchronous DB queries. Schedule work through the EventMap and keep each tick cheap.

---

## Worked example 2 — a PlayerScript hook

Not everything attaches to a creature. **PlayerScript** is a **global** script — register one instance and
its hooks fire for *every* player. This is how you build server-wide systems. No `ScriptName`, no DB binding.

```cpp
#include "ScriptMgr.h"
#include "Player.h"
#include "Chat.h"

enum { ITEM_HONOR_TOKEN = 900200, TOKEN_COUNT = 1 };

class cheeky_player : public PlayerScript
{
public:
    cheeky_player() : PlayerScript("cheeky_player") { }   // label shown in logs

    void OnLogin(Player* player) override
    {
        ChatHandler(player->GetSession()).PSendSysMessage(
            "Welcome back, %s! The pack remembers you.", player->GetName().c_str());
    }

    void OnPVPKill(Player* killer, Player* /*killed*/) override
    {
        killer->AddItem(ITEM_HONOR_TOKEN, TOKEN_COUNT);   // server-side reward
        ChatHandler(killer->GetSession()).PSendSysMessage("A trophy for the hunt: +1 honor token.");
    }
};

void AddSC_cheeky_player() { new cheeky_player(); }       // ScriptMgr owns it
```

> ⚠️ **Server-authoritative, always.** Notice the token in `OnPVPKill` is decided and granted **by the
> server** — no client ever asked for it. This is the non-negotiable rule from [Security](#33-security):
> validate the condition in C++ and hand out the reward yourself. A reward that trusts a client packet will
> be farmed by a forged one.

### Useful PlayerScript hooks

| Hook | Fires when | Idea |
|---|---|---|
| `OnLogin(Player*)` | character enters world | welcome message, daily-login reward, global buff |
| `OnLogout(Player*)` | character leaves | save custom data |
| `OnLevelChanged(Player*, uint8 old)` | level up | milestone announce, scaling reward |
| `OnPVPKill(Player* killer, Player* killed)` | player kills player | honor tokens, kill-streak tracking |
| `OnCreatureKill(Player*, Creature*)` | player kills a mob | bonus-currency on rare kills |
| `OnGiveXP(Player*, uint32& amount, Unit*)` | XP awarded (by ref!) | custom XP-rate logic per player/zone |
| `OnMoneyChanged(Player*, int32& amount)` | gold gained/lost | economy hooks, taxes |
| `OnChat(Player*, uint32 type, …, std::string& msg)` | player chats | profanity filter, chat commands |
| `OnMapChanged(Player*)` | zone/map change | zone-entry effects, phasing logic |

> 💡 **`&` means you can change it.** Hooks like `OnGiveXP(…, uint32& amount, …)` pass the value by
> reference — set `amount *= 2;` and you've doubled XP for that event. That's the kind of deep control C++
> gives you that data edits can't.

---

## Worked example 3 — a SpellScript / AuraScript (different binding!)

Spell and Aura scripts are the one base type that does **not** bind by `ScriptName` on a creature. They bind
to a **spell id** through the `spell_script_names` table — and one C++ class can serve many spell ids. The
boilerplate `PrepareSpellScript` / `PrepareAuraScript` macros are mandatory, and you wire your functions to
specific *effects* inside `Register()`.

```cpp
class spell_cheeky_nova : public SpellScript
{
    PrepareSpellScript(spell_cheeky_nova);          // required macro

    void HandleExecute(SpellEffIndex /*effIndex*/)
    {
        if (Unit* target = GetHitUnit())
            if (target->HealthBelowPct(35))
                SetHitDamage(GetHitDamage() * 2);   // execute-style bonus damage
    }

    void Register() override
    {
        OnEffectHitTarget += SpellEffectFn(spell_cheeky_nova::HandleExecute,
            EFFECT_0, SPELL_EFFECT_SCHOOL_DAMAGE);  // hook effect 0, school-damage
    }
};

void AddSC_cheeky_spells() { RegisterSpellScript(spell_cheeky_nova); }
```

**Then bind by spell id (not ScriptName, not a creature):**
```sql
INSERT INTO spell_script_names (spell_id, ScriptName) VALUES (900300, 'spell_cheeky_nova');
```
```
.reload spell_script_names
```

The full file — including an **AuraScript** DoT that scales tick damage with caster level, plus
`RegisterSpellAndAuraScriptPair` for a class that is both — is in
[20-cpp-spellscript.cpp](files/20-cpp-spellscript.cpp). The spell id itself (`900300`) must already exist in
`spell.dbc` on **both** client and server ([Spells](#09-spells)) — a SpellScript adds behavior to an
existing spell, it does not create one.

> ⚠️ **`.reload spell_script_names` re-reads the *link*, not the code.** As with creatures, you can
> re-point the binding without recompiling, but the C++ class itself only exists because of the last build.

---

## Worked example 4 — end to end: a custom boss in a real module

Examples 1–3 showed the code. Here is the **complete walkthrough** — every command, SQL row, and file, in
order — to take an empty AzerothCore checkout to a pull-able custom boss that yells and enrages. The full
file set is in [20-cpp-module-skeleton.txt](files/20-cpp-module-skeleton.txt).

**1. Scaffold the module.**
```bash
cd ~/azerothcore-wotlk/modules
git clone https://github.com/azerothcore/skeleton-module mod-cheeky
rm -rf mod-cheeky/.git                 # detach from the skeleton's history
```

**2. Add the AI source.** Save [20-cpp-boss.cpp](files/20-cpp-boss.cpp) as
`modules/mod-cheeky/src/cheeky_boss.cpp`, then rename its loader so the module entry can find it:
```cpp
void Addcheeky_bossScripts() { RegisterCreatureAI(npc_cheeky_wolf); }
```

**3. Wire the module entry.** Create `modules/mod-cheeky/src/mod_cheeky.cpp`:
```cpp
void Addcheeky_bossScripts();                 // forward declaration
void Addmod_cheekyScripts() { Addcheeky_bossScripts(); }
```
The function name **must** be `Add<dirname-without-mod->Scripts` → for `mod-cheeky` that is
`Addmod_cheekyScripts`. AC calls it automatically; you don't register the module anywhere else.

**4. Create the creature it scripts** (id in the safe custom range — see [Creatures](#04-creature)):
```sql
INSERT INTO creature_template (entry, name, minlevel, maxlevel, faction, ScriptName)
VALUES (900100, 'Cheeky Alpha Wolf', 80, 80, 14, 'npc_cheeky_wolf');
```

**5. Give it the lines `Talk()` will speak** (groups 0,1,2 = SAY_AGGRO/SAY_PHASE/SAY_DEATH):
```sql
INSERT INTO creature_text (CreatureID, GroupID, ID, Text, Type) VALUES
 (900100, 0, 0, 'The pack hungers!',        12),
 (900100, 1, 0, 'You only make me ANGRIER!',12),
 (900100, 2, 0, 'The hunt... ends...',      12);
```

**6. Build & install.**
```bash
cd ~/azerothcore-wotlk/build
cmake ../ -DCMAKE_INSTALL_PREFIX=$HOME/azeroth-server   # re-run so the new .cpp is seen
make -j$(nproc)
make install
```
*(Docker users instead: `./acore.sh docker build`.)*

**7. Restart worldserver.** On boot it loads the compiled script. Watch the console for
`Loading C++ scripts` and the **absence** of `ScriptName 'npc_cheeky_wolf' ... not found`.

**8. Spawn and pull it in-game** (GM account):
```
.npc add 900100
```
Then attack it.

**Expected in-game result:** on pull it yells *"The pack hungers!"*, casts Claw every ~8 s and an AoE Howl
every ~18 s; at 25% HP it yells *"You only make me ANGRIER!"* and enrages; on death it yells
*"The hunt... ends..."*. If any of those is missing, jump to the troubleshooting table below.

---

## Where it goes & the build loop

You have two homes for custom C++. **Prefer a module** — it survives core updates without merge pain.

| Location | Path | Pros | Cons |
|---|---|---|---|
| **Module (recommended)** | `modules/mod-cheeky/src/*.cpp` | self-contained, shareable, untouched by core updates; ships its own SQL + `.conf` | one-time skeleton setup |
| **In-core Custom** | `src/server/scripts/Custom/*.cpp` | nothing to scaffold | you re-merge & risk conflicts on every `git pull` of the core |

To start a module, clone the official **[skeleton-module](https://github.com/azerothcore/skeleton-module)**
into `modules/`, rename it, drop your `.cpp` under its `src/`, and let its loader call your
`AddSC_cheeky_boss()` / `AddSC_cheeky_player()`. The skeleton already wires the CMake + script-loader glue.

### The build pipeline (no hot reload)

| Step | Command (source build) | Why |
|---|---|---|
| 1. Re-generate CMake | re-run `cmake` in your build dir | so the new `.cpp` is added to the build |
| 2. Compile | `make -jN` (Linux) / build in Visual Studio (Windows) | turns your code into the new `worldserver` binary |
| 3. Restart | stop & start `worldserver` | the running process won't pick up new code otherwise |
| 4. Link in DB | `UPDATE creature_template SET ScriptName=…` + `.reload creature_template` | point content at the now-compiled script |

**Docker users:** `docker compose up -d --build` rebuilds and restarts in one step.

> ⚠️ **No `.reload` for compiled scripts.** `.reload eluna` hot-swaps Lua; there is **no equivalent for
> C++**. Every C++ change = recompile + restart. Plan your iteration around that — which is exactly why you
> prototype behavior in Eluna first.

> 📸 *Screenshot slot: a successful `make` finishing with "[100%] Built target worldserver" -> save as
> assets/shots/20-cpp-build-done.png*

---

## AzerothCore vs TrinityCore

The two cores share the **same ScriptMgr / ScriptedAI / EventMap API** — this is one of the most portable
skills in the ecosystem. Differences are at the edges:

| Aspect | AzerothCore | TrinityCore |
|---|---|---|
| Core AI API | `ScriptedAI`, `EventMap`, `JustEngagedWith`, `UpdateAI` | **identical** names on current builds |
| Custom code home | first-class **module system** (`modules/`) | mostly in-core `src/server/scripts/`; no equivalent plug-in system ([Modules](#16-modules)) |
| Combat-start hook | `JustEngagedWith(Unit*)` | `JustEngagedWith(Unit*)` now; older code used `EnterCombat(Unit*)` |
| Build | CMake + make, or Docker | CMake + make (no first-party Docker workflow) |
| DB schema | `acore_world` etc.; some table/column naming differs | `world` etc.; mostly the same shape |
| Custom-script home | `modules/mod-x/src/*.cpp` + `Addmod_xScripts()` auto-called | `src/server/scripts/Custom/*.cpp` + add `AddSC_*()` to `custom_script_loader.cpp` |
| Module SQL | auto-applied from `data/sql/db-world/base|updates/` on boot | no module system; apply SQL by hand or via your own pipeline |
| Module config | `conf/mod_x.conf.dist` auto-copied; read via `sConfigMgr->GetOption<T>("Key", default)` | per-server `.conf` keys; read via `sConfigMgr->GetIntDefault("Key", default)` |
| Build helper | `./acore.sh` (compile, docker, db-assembler) | manual `cmake`/`make`; no first-party wrapper |
| Summon-target API | `SelectTarget(SelectTargetMethod::Random, 0)` | same on current TC; very old TC used `SelectTarget(SELECT_TARGET_RANDOM, 0)` |
| Spell binding table | `spell_script_names` (same shape) | `spell_script_names` (same shape) |
| Instance bind column | map/instance row in DB | `instance_template.script` |

> ⚠️ **Don't blind-copy a TrinityCore boss into AzerothCore (or vice-versa).** 95% compiles untouched, but
> watch for: `EnterCombat` → `JustEngagedWith`, the old `SELECT_TARGET_*` enums → `SelectTargetMethod::`,
> spell-id and creature-entry numbers that differ between the two DBs, and `#include` paths that moved. Read
> the build errors top-down — the first missing symbol usually names the renamed API.

> 💡 **Your best teacher is the source.** Both cores ship **hundreds** of real encounter scripts under
> `src/server/scripts/` (e.g. `Northrend/`, `Kalimdor/`, `Spells/`, `Commands/`). Find a boss similar to
> what you want, read it, copy the pattern. Encounter scripting is **pattern-matching** far more than raw
> C++ skill.

> 📸 *Screenshot slot: a real boss .cpp open beside your custom one for side-by-side comparison -> save as
> assets/shots/20-cpp-compare.png*

---

## Troubleshooting — if it didn't work

| Symptom | Likely cause | Fix |
|---|---|---|
| Console: `ScriptName 'npc_cheeky_wolf' is assigned to creature ... but not registered` | the binary doesn't contain your script (built old code, or `AddSC_*`/`Addmod_*Scripts` never called) | confirm the loader chain (`Addmod_cheekyScripts → Addcheeky_bossScripts → RegisterCreatureAI`), then **cmake → make → make install → restart** |
| New `.cpp` compiles to nothing / linker doesn't see it | CMake wasn't re-run, so the file isn't in the build | **re-run `cmake`** in the build dir (or `./acore.sh compiler build`); adding a file always needs a CMake regenerate, editing an existing file does not |
| Boss spawns but behaves like a vanilla mob (no yells/abilities) | registered with `new MyScript()` instead of `RegisterCreatureAI(struct)`, or `ScriptName` typo / not set in DB | use `RegisterCreatureAI`; verify `SELECT ScriptName FROM creature_template WHERE entry=900100;` matches the struct name exactly, then `.reload creature_template` |
| `Talk(SAY_AGGRO)` is silent | no `creature_text` rows for that `CreatureID`/`GroupID`, or you reloaded the wrong table | insert `creature_text` rows for groups 0–2, then `.reload creature_text` |
| Code change has no effect after restart | you ran `make` but not `make install` (binary in build dir, server runs the installed one) | run `make install` (or point the server at the build-dir binary); Docker: `--build` |
| `.reload eluna`-style command does nothing for C++ | there is **no hot reload** for compiled scripts | every C++ change = recompile + restart; only the DB *link* reloads (`.reload creature_template`) |
| Build error: `'EnterCombat' marked override but does not override` | copied a TrinityCore/old boss; hook was renamed | rename `EnterCombat(Unit*)` → `JustEngagedWith(Unit*)` |
| Build error: `'SELECT_TARGET_RANDOM' was not declared` | old enum on a modern core | use `SelectTarget(SelectTargetMethod::Random, 0)` |
| SpellScript never fires | bound by `ScriptName` on a creature, or `spell_script_names` row missing/typo, or spell id absent from DBC | bind via `spell_script_names (spell_id, ScriptName)`, `.reload spell_script_names`, confirm the spell exists ([Spells](#09-spells)) |
| Module `.conf` value always default | reading the wrong key, or only the `.conf.dist` exists and `OnConfigLoad` reads it before copy | confirm the key name; AC reads via `sConfigMgr->GetOption<int32>("Cheeky.Enable", 1)`; restart after editing the live `.conf` |
| Adds linger after wipe/kill | no `SummonList`, or you forgot `DespawnAll()` in `Reset()`/`JustDied()` | hold a `SummonList`, despawn in `Reset` and `JustDied` ([20-cpp-summon-phase.cpp](files/20-cpp-summon-phase.cpp)) |
| `worldserver` crashes on pull | dereferenced a null (`GetCaster()`/`SelectTarget` returned null) inside a hook | null-check every `Unit*`/`Player*` before use; `UpdateAI` must early-out on `!UpdateVictim()` |

---

## Common mistakes & gotchas

- **Expecting hot reload.** There is none for C++. `.reload eluna` swaps Lua; compiled scripts need a full
  **recompile + restart** every time. Build your iteration around it — prototype in Eluna first.
- **`make` without `make install`.** The freshly compiled binary sits in your build dir; the server runs the
  *installed* one. Always `make install` (or run the build-dir binary directly).
- **Forgetting to re-run CMake when you ADD a file.** Editing an existing `.cpp` only needs `make`. Adding a
  **new** file needs a CMake regenerate first, or it's never compiled.
- **`new MyScript()` on a ScriptedAI.** Modern creature AI registers with **`RegisterCreatureAI(struct)`**.
  Using `new` leaves the AI unregistered — the boss loads but acts vanilla.
- **`ScriptName` typo / wrong table.** The DB string must match the registered name byte-for-byte; reload the
  *right* table (`creature_template`, `gameobject_template`, `spell_script_names`).
- **Blocking in `UpdateAI`.** It runs for every creature every tick. No sleeps, no big loops, no synchronous
  DB queries — schedule through the EventMap ([Performance](#34-performance)).
- **Re-scheduling vs not.** An EventMap event fires **once**; if you want it to repeat you must
  `ScheduleEvent` it again inside its own `case`. Forgetting that = the ability fires once and never again.
- **Custom-id range collisions.** Use a high, reserved range (e.g. 900000+) for custom creature/spell/item
  ids so a core update never overwrites them ([Creatures](#04-creature), [Spells](#09-spells)).
- **DBC must exist on client AND server for spells.** A SpellScript adds behavior to an *existing* spell; the
  spell id must be present in `spell.dbc` on both sides or it doesn't exist to script.
- **Editing `mod_x.conf.dist` instead of `mod_x.conf`.** The `.dist` is overwritten on every build. Copy it
  to the no-`.dist` name and edit that.
- **`int32&` / `uint32&` reference hooks.** Hooks like `OnGiveXP(…, uint32& amount, …)` and
  `DamageTaken(Unit*, uint32&)` pass by reference — you must **modify the parameter**, not return a value.
- **Null targets.** `GetCaster()`, `GetHitUnit()`, `SelectTarget()` can all return `nullptr`. Always check
  before dereferencing or you'll crash the whole world, not just the encounter.
- **Trusting the client.** Decide every reward/effect server-side. A reward keyed off a client packet gets
  farmed by a forged one ([Security](#33-security)).

---

## FAQ

**Q: Do I really have to recompile for every tiny change?**
Yes for the C++ itself — there is no hot reload. But the *DB link* (`ScriptName`, `spell_script_names`)
reloads live with `.reload creature_template` / `.reload spell_script_names`, and behavior you're still
designing should live in Eluna ([Eluna](#05-lua)) until it's stable, precisely to avoid the recompile loop.

**Q: How long does a rebuild take?**
A clean build of a full core is 10–40 min depending on CPU/cores. **Incremental** builds (one changed file)
are usually well under a minute — `make` only recompiles what changed. Use `-j$(nproc)` and don't `make
clean` unless you must.

**Q: Where do custom creature/spell/item ids belong?**
A high reserved range you control (commonly 900000+ or similar). Staying clear of Blizzlike ranges means a
core/DB update can't overwrite your content. The same id must exist in DBC on **both** client and server for
spell/item content.

**Q: My boss loads in the binary but acts like a normal mob. Why?**
Almost always one of: registered with `new` instead of `RegisterCreatureAI`, a `ScriptName` mismatch between
the struct name and the DB column, or you forgot `.reload creature_template` after setting it. See the
troubleshooting table.

**Q: Can one C++ class script multiple creatures or spells?**
A SpellScript/AuraScript yes — add multiple `spell_script_names` rows pointing different spell ids at the
same `ScriptName`. A ScriptedAI is per-entry by binding, but you can absolutely reuse one struct for several
entries by setting the same `ScriptName` on each `creature_template` row.

**Q: Is C++ written for AzerothCore the same as for TrinityCore?**
The ScriptMgr/ScriptedAI/EventMap **API is ~95% identical** — that's what makes this skill portable. The
differences are at the edges: where the file lives (module vs `src/server/scripts/Custom/`), a few renamed
hooks/enums (`EnterCombat`→`JustEngagedWith`, `SELECT_TARGET_*`→`SelectTargetMethod::`), config-read calls,
and the spell/creature **id numbers** in each DB. See the AC vs TC table above.

**Q: How do I make a config toggle (e.g. enable/disable my module)?**
Add a key to `conf/mod_x.conf.dist`, read it in a `WorldScript::OnConfigLoad` with
`sConfigMgr->GetOption<int32>("Cheeky.Enable", 1)` (AC) / `sConfigMgr->GetIntDefault(...)` (TC), store it in
a global/static, and gate your other scripts on it. Two script types cooperating — see *Things to try*.

**Q: Can I add a `.conf` and SQL that auto-apply when someone installs my module?**
On AzerothCore, yes: a `*.conf.dist` is auto-copied, and SQL under `data/sql/db-world/base/` (fresh) or
`updates/` (existing) is auto-applied on worldserver boot when `Updates.AutoSetup = 1`. TrinityCore has no
module system, so you ship SQL for the user to apply manually.

---

## Tools you'll use

| Tool | Use |
|---|---|
| **CMake** | regenerates the build when you add `.cpp` files |
| **g++/clang (make)** or **Visual Studio / MSVC** | compiles the core (Linux vs Windows) |
| **skeleton-module** | the scaffold for shippable C++ as an AzerothCore module |
| **VS Code / CLion / Visual Studio** | editor with C++ IntelliSense over the core source |
| **`src/server/scripts/`** | the canonical library of real example scripts to learn from |
| **Eluna** ([Lesson 05](#05-lua)) | prototype the behavior fast before porting to C++ |
| **`.reload creature_template`** | re-reads the DB so a new `ScriptName` link takes effect (no recompile needed for the *link*) |
| **worldserver console / logs** | confirms the script loaded and shows your `Talk`/errors |

---

## Things to try

- **Port an Eluna boss to C++.** Take the `05-lua-boss-ai.lua` encounter and re-implement it as a
  `ScriptedAI` with an EventMap. Compare iteration speed — you'll *feel* why Eluna is the prototyping layer.
- **Add a summon phase.** Override `JustSummoned` to track adds in a `SummonList`, and despawn them in
  `JustDied`. This is the backbone of real raid fights.
- **Write a CommandScript.** Add a `.cheeky` GM command that buffs the caster — see how `GetCommands()`
  returns a table and how RBAC gates it ([Security](#33-security)).
- **Hook `OnGiveXP`** in a PlayerScript to make a "weekend double-XP" toggle read from a `WorldScript`
  config value — two script types cooperating.
- **Read one real boss.** Open any file under `src/server/scripts/Northrend/` and trace its EventMap. You'll
  recognize every pattern from this lesson.

---

## C++ scripting checklist

- [ ] I confirmed the behavior genuinely needs C++ (couldn't be SmartAI/Eluna) — and prototyped in Eluna first
- [ ] My code lives in a **module** (`modules/mod-…/src/`), not buried in the core, so updates won't clobber it
- [ ] I picked the right **script base type** for what I'm hooking (Creature vs Player vs Spell vs Instance…)
- [ ] My `ScriptedAI` uses `Reset()` + `JustEngagedWith()` + `UpdateAI(diff)` with an **EventMap** schedule
- [ ] I registered the class (`RegisterCreatureAI` / `new MyScript()`) in an `AddSC_*` loader
- [ ] Per-entry scripts are linked in the DB (`creature_template.ScriptName`) and I ran `.reload creature_template`
- [ ] I rebuilt: **CMake regenerate → compile → restart worldserver** (I did NOT expect hot reload)
- [ ] All rewards/effects are **server-authoritative** — nothing trusts a client packet ([Security](#33-security))
- [ ] `UpdateAI` does no blocking work (no sleeps, no synchronous DB queries) ([Performance](#34-performance))
- [ ] I verified in-game: spawned, pulled, watched the yells/abilities fire, checked the console/logs

---

## ✅ You learned

- **When C++ is worth it** (complex/stateful encounters, new systems, hot performance paths, SpellScripts,
  distributable modules) — and the honest **95% rule** that most realms never need it; prototype in Eluna first.
- The **ScriptMgr model** and the **full menu of script base types** (CreatureScript/ScriptedAI,
  PlayerScript, GameObjectScript/GameObjectAI, SpellScript/AuraScript, WorldScript,
  InstanceMapScript/InstanceScript, CommandScript, AchievementCriteriaScript, and more) — each with the
  hooks it exposes and what to use it for.
- The canonical **ScriptedAI + EventMap** pattern via a fully worked boss (`Reset`/`JustEngagedWith`/
  `UpdateAI`/`ExecuteEvent`/`DoCastVictim`/`Talk`), linked through `creature_template.ScriptName`.
- A worked **PlayerScript** (`OnLogin`/`OnPVPKill`) and why every reward must be **server-authoritative**.
- **Where the code lives** (module vs in-core Custom) and the **build loop** (CMake → compile → restart, with
  **no hot reload**), plus the **AzerothCore vs TrinityCore** differences and that the source tree is your
  best teacher.

Next: [Custom Playable Races](#21-races) — the holy grail that touches client DBCs, the character screen,
the server, and (sometimes) the core itself.
