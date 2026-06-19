-- ==================================================================
--  EXAMPLE - Simple boss AI in Eluna
--  Engine: Eluna
--
--  Gives a custom creature periodic abilities in combat, a phase at 30% HP,
--  and a world announce on death. For full encounters most servers use
--  SmartAI (see lesson 08) or C++ ScriptedAI (lesson 20); Eluna is great for
--  quick, hot-reloadable boss behavior.
--
--  APPLY:
--    1) drop in  lua_scripts/   (ModKit: 20-source/lua/ -> build.ps1).
--    2) a creature_template with entry 900100 must exist (see lesson 04).
--    3) console / in-game GM:   .reload eluna  then  .npc add 900100
--    4) attack it.
--
--  KEY IDEA: creature:RegisterEvent runs a timer that is BOUND to that one
--  creature and auto-cleans when it despawns/dies (use RemoveEvents to stop).
-- ==================================================================

local BOSS = 900100   -- the Cheeky Dire Wolf entry

local SPELL_CLAW    = 16827   -- example periodic ability
local SPELL_ENRAGE  = 8599    -- example "enrage" cast at low HP

-- timer ids we'll stash so we can stop them later
-- (Eluna passes (eventId, delay, repeats, worker) to the timer callback)

local function OnCombat(event, creature, target)
    creature:SendUnitYell("The pack hungers!", 0)   -- 0 = universal language

    -- every 8 seconds, forever, claw the current victim
    creature:RegisterEvent(function(e, delay, reps, c)
        if c and c:IsInCombat() and c:GetVictim() then
            c:CastSpell(c:GetVictim(), SPELL_CLAW, false)   -- false = not instant/triggered
        end
    end, 8000, 0)

    -- a phase check every 2 seconds: enrage once below 30% health
    creature:RegisterEvent(function(e, delay, reps, c)
        if c and c:IsInCombat() and c:GetHealthPct() <= 30 then
            c:CastSpell(c, SPELL_ENRAGE, true)
            c:SendUnitYell("ENOUGH!", 0)
            c:RemoveEventById(e)   -- stop THIS timer so we only enrage once
        end
    end, 2000, 0)
end

local function OnLeaveCombat(event, creature)
    creature:RemoveEvents()   -- evade/reset: drop all timers
end

local function OnDeath(event, creature, killer)
    creature:RemoveEvents()
    SendWorldMessage("|cff00ff00The Cheeky Dire Wolf has fallen to "
        .. killer:GetName() .. "!|r")
end

RegisterCreatureEvent(BOSS, 1, OnCombat)        -- 1 = CREATURE_EVENT_ON_ENTER_COMBAT
RegisterCreatureEvent(BOSS, 2, OnLeaveCombat)   -- 2 = CREATURE_EVENT_ON_LEAVE_COMBAT
RegisterCreatureEvent(BOSS, 4, OnDeath)         -- 4 = CREATURE_EVENT_ON_DIED
