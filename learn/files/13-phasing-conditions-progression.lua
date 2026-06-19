-- ==================================================================
--  EXAMPLE - Dynamic phasing for a living story zone ("Cinderhollow")
--  Engine: Eluna  (AzerothCore mod-eluna / TrinityCore Eluna both work)
--
--  WHAT IT DOES:
--    * When a player turns in quest 800012, move them to phase 2 so they
--      see the REBUILT village instead of the burning one.
--    * PERSIST that phase across logins. SetPhaseMask is NOT saved to the DB
--      on a default 3.3.5 core, so on every ON_LOGIN we re-apply the correct
--      phase based on whether the player has completed the quest.
--
--  WHY ON_LOGIN MATTERS:
--    Phasing set with player:SetPhaseMask() lives only in memory. Relog and
--    the player snaps back to phaseMask 1 - and would see the burning village
--    again, breaking the story. Re-deriving the phase from quest state on
--    login is the clean, DB-free way to make it stick.
--
--  APPLY:
--    1) drop in  lua_scripts/   (ModKit: 20-source/lua/ -> build.ps1).
--    2) console / in-game GM:   reload eluna   (or  .reload eluna)
-- ==================================================================

local QUEST_REBUILD   = 800012   -- finishing this rebuilds the village
local PHASE_BURNING   = 1        -- default phase: the disaster
local PHASE_REBUILT   = 2        -- aftermath phase

-- Eluna player event ids (3.3.5):
--   3  = PLAYER_EVENT_ON_LOGIN
--   8  = PLAYER_EVENT_ON_QUEST_COMPLETE  (fires on TURN-IN)
local EVENT_ON_LOGIN          = 3
local EVENT_ON_QUEST_COMPLETE = 8

-- Work out which phase a player SHOULD be in, from their saved quest state.
-- HasQuest()? No - that is "currently on it". We want "already rewarded",
-- which on Eluna is GetQuestStatus == 3 (REWARDED) for that quest.
local QUEST_STATUS_REWARDED = 3

local function CorrectPhaseFor(player)
    if player:GetQuestStatus(QUEST_REBUILD) == QUEST_STATUS_REWARDED then
        return PHASE_REBUILT
    end
    return PHASE_BURNING
end

-- Re-apply the right phase whenever the player logs in.
local function OnLogin(event, player)
    local want = CorrectPhaseFor(player)
    if player:GetPhaseMask() ~= want then
        player:SetPhaseMask(want, true)   -- 2nd arg true = update visibility now
    end
end

-- Flip to the rebuilt phase the moment they turn the quest in.
local function OnQuestComplete(event, player, quest)
    -- 'quest' is the quest id on most builds; guard for the object form too.
    local qid = (type(quest) == "number") and quest
                or (quest and quest.GetId and quest:GetId()) or nil
    if qid == QUEST_REBUILD then
        player:SetPhaseMask(PHASE_REBUILT, true)
        player:SendBroadcastMessage("|cff4ec977The village rises from the ashes...|r")
        -- Optional flourish: a one-shot sound / spell visual could go here.
    end
end

RegisterPlayerEvent(EVENT_ON_LOGIN,          OnLogin)
RegisterPlayerEvent(EVENT_ON_QUEST_COMPLETE, OnQuestComplete)

-- ------------------------------------------------------------------
-- VARIANT - multi-bit phases for layered stories
-- ------------------------------------------------------------------
-- phaseMask is a bitmask, so a player can be in SEVERAL phases at once.
-- Example: chapter flags as separate bits, combined with bitwise OR.
--   local mask = PHASE_BURNING                 -- base layer (1)
--   if didSidequest    then mask = mask + 4 end -- add phase-3 content (bit 4)
--   if isGuildOfficer  then mask = mask + 8 end -- add phase-4 content (bit 8)
--   player:SetPhaseMask(mask, true)
-- A spawn with phaseMask 4 is then visible to anyone whose mask includes bit 4.
-- (Lua 5.1 on most cores has no native bit ops; for small fixed bits, adding
--  distinct powers of two is equivalent to OR. For real OR use bit.bor if the
--  core ships LuaJIT / a bit library.)
--
-- VERIFY:
--   * New character: GetPhaseMask() == 1, sees burning scene.
--   * Turn in 800012: message fires, GetPhaseMask() == 2, scene swaps live.
--   * Relog: OnLogin re-derives phase 2 from quest state - village stays rebuilt.
-- ==================================================================
