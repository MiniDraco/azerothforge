--[[
    36-animations-fx-spellvisual.lua
    -------------------------------------------------------------------------
    Eluna demo: attaching SPELL VISUALS / particle FX to creatures & players
    WITHOUT editing any DBC. Great for "this NPC glows", "buff the player with
    a visual aura", "play an impact effect on the ground".

    Drop into lua_scripts/  ->  .reload eluna

    HOW VISUALS REACH THE CLIENT
    ----------------------------
    Every spell row (Spell.dbc) carries a SpellVisualID -> SpellVisual.dbc ->
    SpellVisualKit.dbc -> SpellVisualEffectName.dbc -> a .m2 emitter model.
    You can borrow ANY existing spell's whole visual chain by just casting
    that spell (or applying its aura) on a unit. No DBC work required.

    Handy "visual-only" spell ids that exist on 3.3.5 (12340):
       46668  Ghostly glow              24171  Green fire aura
       43308  Fire ring on ground       57550  Arcane explosion impact
       47977  "Magic Broom" sparkle     24705  Felfire (green) channel
       30437  Frost nova ground burst   42897  Arcane Blast cast glow
    (Browse SpellVisual via WoW.tools / spell databases to find more.)
--]]

-- ---------------------------------------------------------------------------
-- 1) Give a creature a permanent glow aura when it spawns (visual-only aura).
--    AddAura applies the spell's aura + its SpellVisual on the unit.
-- ---------------------------------------------------------------------------
local GLOWING_ENTRY = 190010
local AURA_GREEN_FIRE = 24171
RegisterCreatureEvent(GLOWING_ENTRY, 5, function(event, creature)  -- 5 = ON_SPAWN
    creature:AddAura(AURA_GREEN_FIRE, creature)
end)

-- ---------------------------------------------------------------------------
-- 2) Fire a one-shot IMPACT visual at a location (e.g. boss telegraph).
--    CastSpell with a visual-only spell makes the client play the effect.
-- ---------------------------------------------------------------------------
local BOSS_ENTRY = 190011
local IMPACT_FIRE_RING = 43308
RegisterCreatureEvent(BOSS_ENTRY, 1, function(event, creature)  -- 1 = ON_ENTER_COMBAT (TC: 4)
    -- cast the visual spell on the boss's current target's position
    local tank = creature:GetVictim()
    if tank then
        creature:CastSpell(tank, IMPACT_FIRE_RING, true)  -- true = triggered/instant
    end
end)

-- ---------------------------------------------------------------------------
-- 3) Player command to toggle a "cosmetic aura" on themselves.
--    ".glow on" / ".glow off"
-- ---------------------------------------------------------------------------
local COSMETIC_AURA = 46668  -- ghostly glow
RegisterPlayerEvent(42, function(event, player, command)  -- 42 = ON_COMMAND
    if command == "glow on" then
        player:AddAura(COSMETIC_AURA, player)
        player:SendBroadcastMessage("Cosmetic glow ON.")
        return false
    elseif command == "glow off" then
        player:RemoveAura(COSMETIC_AURA)
        player:SendBroadcastMessage("Cosmetic glow OFF.")
        return false
    end
end)

-- ---------------------------------------------------------------------------
-- 4) Channel a continuous beam-style effect between caster and target.
--    Many channel spells (e.g. felfire 24705) draw a persistent beam.
-- ---------------------------------------------------------------------------
local CHANNELER_ENTRY = 190012
local CHANNEL_FELFIRE = 24705
RegisterCreatureEvent(CHANNELER_ENTRY, 4, function(event, creature, target)
    creature:CastSpell(target, CHANNEL_FELFIRE, false)  -- false = real cast (shows channel)
end)

print(">> [36-animations-fx] spell-visual / particle FX demo loaded.")
