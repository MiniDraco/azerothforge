// ============================================================================
//  20-cpp-summon-phase.cpp
//  A ScriptedAI that summons adds, tracks them with SummonList, and cleans up.
//  This is the backbone of nearly every real raid encounter.
//  Works on AzerothCore AND TrinityCore (identical API).
//  HOW TO APPLY: drop in your module's src/ (or src/server/scripts/Custom/ on
//  TC), call AddSC_cheeky_summoner() from your loader, recompile + restart, then:
//     UPDATE creature_template SET ScriptName='npc_cheeky_summoner' WHERE entry=900101;
// ============================================================================

#include "ScriptMgr.h"
#include "ScriptedCreature.h"   // ScriptedAI, EventMap, SummonList, DoCast*

enum SummonerSpells { SPELL_SHADOWBOLT = 686 };
enum SummonerNpcs   { NPC_CHEEKY_PUP   = 900102 };   // the add's creature_template entry
enum SummonerEvents { EVENT_SHADOWBOLT = 1, EVENT_SUMMON = 2 };

struct npc_cheeky_summoner : public ScriptedAI
{
    // SummonList must be constructed with the owning creature.
    npc_cheeky_summoner(Creature* creature) : ScriptedAI(creature), _summons(me) { }

    SummonList _summons;     // tracks every add we spawn

    void Reset() override
    {
        events.Reset();
        _summons.DespawnAll();           // wipe leftover adds on evade/reset
    }

    void JustEngagedWith(Unit* /*who*/) override
    {
        events.ScheduleEvent(EVENT_SHADOWBOLT, 4s);
        events.ScheduleEvent(EVENT_SUMMON, 10s);
    }

    // Fired by the core for EVERY creature this one summons.
    void JustSummoned(Creature* summon) override
    {
        _summons.Summon(summon);                 // register it
        if (Unit* target = SelectTarget(SelectTargetMethod::Random, 0))
            summon->AI()->AttackStart(target);   // send the add at someone
    }

    // Fired when one of our tracked summons dies/despawns — keeps the list clean.
    void SummonedCreatureDespawn(Creature* summon) override
    {
        _summons.Despawn(summon);
    }

    void JustDied(Unit* /*killer*/) override
    {
        _summons.DespawnAll();           // boss dead -> clear the room of adds
    }

    void UpdateAI(uint32 diff) override
    {
        if (!UpdateVictim())
            return;

        events.Update(diff);

        while (uint32 eventId = events.ExecuteEvent())
        {
            switch (eventId)
            {
                case EVENT_SHADOWBOLT:
                    DoCastVictim(SPELL_SHADOWBOLT);
                    events.ScheduleEvent(EVENT_SHADOWBOLT, 6s);
                    break;
                case EVENT_SUMMON:
                    // Summon near self; TempSummonType controls lifetime/cleanup.
                    me->SummonCreature(NPC_CHEEKY_PUP,
                        me->GetPositionX() + 3.0f, me->GetPositionY() + 3.0f,
                        me->GetPositionZ(), me->GetOrientation(),
                        TEMPSUMMON_CORPSE_TIMED_DESPAWN, 5000);
                    events.ScheduleEvent(EVENT_SUMMON, 20s);
                    break;
            }
        }

        DoMeleeAttackIfReady();
    }
};

void AddSC_cheeky_summoner()
{
    RegisterCreatureAI(npc_cheeky_summoner);
}
