-- ============================================================================
-- 23 - Achievements, Titles & Factions - Eluna granting helpers
-- ----------------------------------------------------------------------------
-- Drop this in your Eluna scripts folder (lua_scripts/) and `.reload eluna`,
-- or restart worldserver. Works on AzerothCore (mod-eluna) and TrinityCore
-- (Eluna) for 3.3.5a.
--
-- Shows the four common server-side grant paths:
--   * give a TITLE when an achievement completes
--   * give an ITEM when an achievement completes
--   * give REPUTATION on a quest turn-in (in addition to / instead of SQL)
--   * a GM-style chat command to award a title + rep for testing
-- ============================================================================

local ACHIEVEMENT_ID = 9000     -- your Achievement.dbc id
local TITLE_MASK     = 200      -- CharTitles.dbc Mask_ID
local REWARD_ITEM    = 90060    -- item_template entry
local FACTION_ID     = 2100     -- Faction.dbc id
local QUEST_ID       = 90010    -- quest_template id

-- ON_ACHIEVEMENT fires server-side when the core records a completion. This is
-- the safe place to grant rewards (server-authoritative - see lesson 33).
-- Player event id 30 = PLAYER_EVENT_ON_ACHIEVEMENT_COMPLETE.
local function OnAchievement(event, player, achievement)
    -- `achievement` may be an id (number) or an Achievement object depending on
    -- core/version; normalise to a number.
    local id = type(achievement) == "number" and achievement or achievement:GetId()
    if id == ACHIEVEMENT_ID then
        player:SetKnownTitle(TITLE_MASK)        -- learn the title (player picks it in the UI)
        player:AddItem(REWARD_ITEM, 1)          -- hand over the item
        player:SendBroadcastMessage("|cff00ff00The Cheeky Vanguard salutes you!|r")
    end
end
RegisterPlayerEvent(30, OnAchievement)

-- Reputation on quest turn-in. Player event id 7 = PLAYER_EVENT_ON_QUEST_COMPLETE
-- (named PLAYER_EVENT_ON_TURN_IN_QUEST on some builds - confirm in your ELUNA docs).
local function OnQuestComplete(event, player, quest)
    local qid = type(quest) == "number" and quest or quest:GetId()
    if qid == QUEST_ID then
        -- SetReputation sets ABSOLUTE standing; ModifyReputation ADDS points.
        player:ModifyReputation(FACTION_ID, 250)
    end
end
RegisterPlayerEvent(7, OnQuestComplete)

-- A test command: ".cheekygrant" - GM-only convenience to self-award.
local function OnCommand(event, player, command)
    if command == "cheekygrant" then
        player:SetKnownTitle(TITLE_MASK)
        player:SetReputation(FACTION_ID, 42000)   -- 42000 raw = Exalted
        player:SendBroadcastMessage("Granted Cheeky title + Exalted rep.")
        return false                              -- swallow the command
    end
end
RegisterPlayerEvent(42, OnCommand)               -- 42 = PLAYER_EVENT_ON_COMMAND

-- ----------------------------------------------------------------------------
-- USEFUL Eluna Player methods for this lesson:
--   player:SetKnownTitle(maskId)       -- learn a title
--   player:UnsetKnownTitle(maskId)     -- remove it
--   player:SetReputation(factionId, n) -- absolute standing (raw points)
--   player:ModifyReputation(faction, n)-- add/subtract points
--   player:GetReputation(factionId)    -- read current raw rep
--   player:GetReputationRank(faction)  -- read standing 0-7 (Hated..Exalted)
--   player:HasAchieved(achievementId)  -- true if completed
-- ----------------------------------------------------------------------------
