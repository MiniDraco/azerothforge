/* ==================================================================
 *  EXAMPLE - Full ScriptedAI boss encounter (C++ core script)
 *  Core: AzerothCore (3.3.5a) - TrinityCore is API-identical here
 *        (method names like JustEngagedWith match current builds).
 *
 *  WHAT IT DOES
 *    A small but complete creature boss using the canonical
 *    ScriptedAI + EventMap pattern that Blizzlike encounters use:
 *      - Talk() lines from creature_text
 *      - an EventMap schedule of timed abilities
 *      - a sub-25% "phase" that adds an enrage
 *      - reset/cleanup on evade and a death yell
 *
 *  WHERE TO PUT IT (recommended: a module)
 *    modules/mod-cheeky/src/cheeky_boss.cpp
 *    plus a loader that calls AddSC_cheeky_boss() from the module's
 *    script registration (skeleton-module wires this for you).
 *    In-core alternative: src/server/scripts/Custom/cheeky_boss.cpp
 *    (then add it to the Custom scripts CMakeLists + ScriptLoader).
 *
 *  BUILD (NOT hot-reloadable - this is compiled into the binary)
 *    1) re-run CMake so the new .cpp is picked up
 *    2) compile          (make -jN     /     Visual Studio build)
 *    3) restart worldserver
 *
 *  LINK IT TO A CREATURE (world DB)
 *    UPDATE creature_template SET ScriptName = 'npc_cheeky_wolf'
 *      WHERE entry = 900100;
 *    -- the entry must already exist (see lesson 04-creature)
 *    -- creature_text rows 0..2 must exist for the Talk() calls
 *
 *  VERIFY
 *    .reload creature_template   (picks up the ScriptName link)
 *    .npc add 900100             (spawn it)
 *    attack it - watch the yells + timed casts; logs show the script.
 * ================================================================== */

#include "ScriptMgr.h"
#include "ScriptedCreature.h"   // ScriptedAI, EventMap, DoCast* helpers

// ---- tunables -----------------------------------------------------
enum CheekySpells
{
    SPELL_CLAW      = 16827,   // single-target swipe
    SPELL_HOWL      = 9347,    // raid-wide debuff (example)
    SPELL_ENRAGE    = 8599     // damage buff in the low-HP phase
};

enum CheekyEvents       // EventMap ids - any unique ints
{
    EVENT_CLAW      = 1,
    EVENT_HOWL      = 2,
    EVENT_ENRAGE    = 3
};

enum CheekyText         // groupid in creature_text for this entry
{
    SAY_AGGRO       = 0,
    SAY_PHASE       = 1,
    SAY_DEATH       = 2
};

// ---- the AI -------------------------------------------------------
struct npc_cheeky_wolf : public ScriptedAI
{
    npc_cheeky_wolf(Creature* creature) : ScriptedAI(creature) { }

    bool _enraged = false;   // per-instance state lives in the struct

    // called on spawn AND on evade/reset - put initial state here
    void Reset() override
    {
        _enraged = false;
        events.Reset();      // clear any scheduled events
    }

    // combat starts (AzerothCore + current TrinityCore name)
    // older TrinityCore called this EnterCombat(Unit*)
    void JustEngagedWith(Unit* /*who*/) override
    {
        Talk(SAY_AGGRO);
        events.ScheduleEvent(EVENT_CLAW, 6s);
        events.ScheduleEvent(EVENT_HOWL, 12s);
    }

    void JustDied(Unit* /*killer*/) override
    {
        Talk(SAY_DEATH);
    }

    // the heartbeat - called every server tick with elapsed ms (diff)
    void UpdateAI(uint32 diff) override
    {
        if (!UpdateVictim())          // no valid target? bail (handles evade)
            return;

        events.Update(diff);          // advance all scheduled timers

        // low-HP phase: fire once when we cross 25%
        if (!_enraged && me->HealthBelowPct(25))
        {
            _enraged = true;
            Talk(SAY_PHASE);
            events.ScheduleEvent(EVENT_ENRAGE, 1s);
        }

        // drain every event whose timer has elapsed this tick
        while (uint32 eventId = events.ExecuteEvent())
        {
            switch (eventId)
            {
                case EVENT_CLAW:
                    DoCastVictim(SPELL_CLAW);
                    events.ScheduleEvent(EVENT_CLAW, 8s);   // re-arm
                    break;
                case EVENT_HOWL:
                    DoCastAOE(SPELL_HOWL);
                    events.ScheduleEvent(EVENT_HOWL, 18s);
                    break;
                case EVENT_ENRAGE:
                    DoCast(me, SPELL_ENRAGE, true);          // true = triggered
                    break;
            }
        }

        DoMeleeAttackIfReady();       // auto-attack between specials
    }
};

// ---- registration -------------------------------------------------
// This function is what your module loader / ScriptLoader calls.
void AddSC_cheeky_boss()
{
    // RegisterCreatureAI binds the struct to the ScriptName string
    // used in creature_template.ScriptName.
    RegisterCreatureAI(npc_cheeky_wolf);
}
