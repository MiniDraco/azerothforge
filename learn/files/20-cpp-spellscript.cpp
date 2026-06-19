// ============================================================================
//  20-cpp-spellscript.cpp
//  A worked SpellScript + AuraScript, and how to BIND them (the part people miss).
//  Spell/Aura scripts do NOT bind by ScriptName on a creature — they bind via the
//  spell_script_names table to a SPELL ID. One C++ class can serve many spell ids.
//  Works on AzerothCore AND TrinityCore (macro names identical on current builds).
// ============================================================================

#include "ScriptMgr.h"
#include "SpellScript.h"
#include "SpellAuraEffects.h"

enum CheekySpellIds
{
    SPELL_CHEEKY_NOVA   = 900300,   // your custom spell.dbc id
    SPELL_CHEEKY_BURN   = 900301    // a periodic-damage aura id
};

// ---- A SpellScript: add bonus damage when the target is below 35% HP ----------
class spell_cheeky_nova : public SpellScript
{
    PrepareSpellScript(spell_cheeky_nova);   // REQUIRED boilerplate macro

    void HandleExecute(SpellEffIndex /*effIndex*/)
    {
        if (Unit* target = GetHitUnit())
            if (target->HealthBelowPct(35))
                SetHitDamage(GetHitDamage() * 2);   // execute-style bonus
    }

    void Register() override
    {
        // Hook the script function onto a specific effect of the spell.
        OnEffectHitTarget += SpellEffectFn(spell_cheeky_nova::HandleExecute,
            EFFECT_0, SPELL_EFFECT_SCHOOL_DAMAGE);
    }
};

// ---- An AuraScript: a DoT whose tick damage scales with the caster's level ----
class spell_cheeky_burn : public AuraScript
{
    PrepareAuraScript(spell_cheeky_burn);

    void CalcPeriodic(AuraEffect const* /*aurEff*/, bool& isPeriodic, int32& amplitude)
    {
        isPeriodic = true;
        amplitude  = 3000;   // tick every 3s
    }

    void HandlePeriodic(AuraEffect const* aurEff)
    {
        Unit* caster = GetCaster();
        Unit* target = GetTarget();
        if (!caster || !target)
            return;
        int32 dmg = 50 + caster->GetLevel() * 5;
        caster->CastCustomSpell(target, GetId(), &dmg, nullptr, nullptr, true);
    }

    void Register() override
    {
        DoEffectCalcPeriodic += AuraEffectCalcPeriodicFn(
            spell_cheeky_burn::CalcPeriodic, EFFECT_0, SPELL_AURA_PERIODIC_DAMAGE);
        OnEffectPeriodic += AuraEffectPeriodicFn(
            spell_cheeky_burn::HandlePeriodic, EFFECT_0, SPELL_AURA_PERIODIC_DAMAGE);
    }
};

void AddSC_cheeky_spells()
{
    RegisterSpellScript(spell_cheeky_nova);   // class name -> the registry
    RegisterSpellAndAuraScriptPair(spell_cheeky_burn, spell_cheeky_burn);
    // ^ use RegisterSpellAndAuraScriptPair only if one class is BOTH a SpellScript
    //   and AuraScript; for a pure AuraScript use RegisterSpellScript(...) too.
}

/* ----------------------------------------------------------------------------
   BIND IN THE WORLD DB (this is the step that has no equivalent for creatures):

     INSERT INTO spell_script_names (spell_id, ScriptName) VALUES
       (900300, 'spell_cheeky_nova'),
       (900301, 'spell_cheeky_burn');

   Then: .reload spell_script_names  (no recompile needed for the LINK; the
   class itself, of course, required the recompile that produced the binary).
---------------------------------------------------------------------------- */
