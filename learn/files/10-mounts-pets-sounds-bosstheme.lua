-- ==================================================================
--  Custom boss theme with PlayMusic - and restoring normal music after
--  Pattern: PlayMusic REPLACES the music channel and loops until changed,
--  so you MUST restore the zone music when the fight ends or the player
--  is stuck with boss music forever.
--
--  Requires: a SoundType-14 (Zone music) SoundEntries.dbc row for the theme.
--  Eluna (server-side). Drop in lua_scripts/. See lesson 05 (Lua/Eluna).
-- ==================================================================

local BOSS_ENTRY   = 900220
local BOSS_THEME   = 40060   -- SoundType 14 (music) SoundEntry id
local SILENCE_ZONE = 0       -- PlayMusic(0) tells the client to fall back
                             -- to the normal ZoneMusic for where it stands

-- Play the theme to every player in combat range when the boss engages.
local function OnCombat(event, creature, target)
    -- PlayMusic is per-player; loop the threat list so the whole group hears it.
    for _, p in pairs(creature:GetPlayersInRange(80)) do
        p:PlayMusic(BOSS_THEME)
    end
end

-- Restore normal music on death OR evade (wipe) - do NOT forget evade,
-- or a wiping raid keeps the boss music on the corpse run.
local function RestoreMusic(event, creature)
    for _, p in pairs(creature:GetPlayersInRange(120)) do
        p:PlayMusic(SILENCE_ZONE)   -- 0 = revert to the zone's own music
    end
end

RegisterCreatureEvent(BOSS_ENTRY, 1, OnCombat)      -- 1 = ON_ENTER_COMBAT
RegisterCreatureEvent(BOSS_ENTRY, 4, RestoreMusic)  -- 4 = ON_DIED
RegisterCreatureEvent(BOSS_ENTRY, 5, RestoreMusic)  -- 5 = ON_LEAVE_COMBAT (evade)
