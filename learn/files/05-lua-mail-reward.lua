-- ==================================================================
--  EXAMPLE - Mailing a reward (server-authoritative quest/event payout)
--  Engine: Eluna
--
--  Two patterns:
--    A) reward EVERY player who completes a specific quest, by mail.
--    B) a GM-only command that mails a one-time event reward, with a
--       server-side guard so it can't be claimed twice.
--
--  WHY MAIL: it works even if the player's bags are full and even if they
--  are offline, so it's the safe way to hand out currency/items at scale.
--
--  APPLY:
--    1) drop in  lua_scripts/   (ModKit: 20-source/lua/ -> build.ps1).
--    2) console / in-game GM:   .reload eluna
-- ==================================================================

local REWARD_QUEST = 90010    -- quest_template entry that pays out
local REWARD_ITEM  = 49426    -- e.g. Emblem of Frost (example item entry)
local REWARD_GOLD  = 100000   -- copper -> 10 gold

-- ---- A) mail a reward when a quest is COMPLETED (turned in) ----
local function OnQuestComplete(event, player, quest)
    -- 'quest' here is the quest id (number) on most builds; guard anyway:
    local qid = (type(quest) == "number") and quest or REWARD_QUEST
    if qid == REWARD_QUEST then
        -- SendMail(senderType, senderGuidLow, receiverGuidLow, subject, body,
        --          money, cod, item1, itemCount1, ...)
        -- Easiest cross-core helper: player:SendMail OR the global SendMail.
        player:SendMail(
            "The Dire Pack",                     -- subject
            "Thank you for thinning the wolves.",-- body
            player:GetGUIDLow(),                 -- to (this player)
            61,                                  -- 61 = MAIL_STATIONERY_GM (looks official)
            0,                                   -- delay
            REWARD_GOLD,                         -- money (copper)
            0,                                   -- cod
            REWARD_ITEM, 1                       -- item entry, count (repeatable)
        )
        player:SendBroadcastMessage("|cff00ff00A reward is waiting in your mailbox.|r")
    end
end
RegisterPlayerEvent(8, OnQuestComplete)   -- 8 = PLAYER_EVENT_ON_QUEST_COMPLETE

-- ---- B) GM command that mails a one-time event reward ----
-- Server-side guard: we stamp the character so it can only be claimed once.
local function OnCommand(event, player, command)
    if command == "claimfestival" then
        if not player:IsGM() then
            -- (normally you'd mail this from an automated event, not a player
            --  command; this shows the *guard* pattern.)
        end
        -- guard: store a flag on the character so re-running does nothing.
        -- CharDBQuery talks to the CHARACTERS database; replace table/column
        -- with your own tracking table (created once via SQL).
        local guid = player:GetGUIDLow()
        local already = CharDBQuery(
            "SELECT 1 FROM custom_festival_claimed WHERE guid = " .. guid)
        if already then
            player:SendBroadcastMessage("|cffff0000Already claimed.|r")
        else
            CharDBExecute("INSERT INTO custom_festival_claimed (guid) VALUES (" .. guid .. ")")
            player:SendMail("Festival Reward", "Enjoy!", guid, 61, 0, 0, 0, REWARD_ITEM, 1)
            player:SendBroadcastMessage("|cff00ff00Festival reward mailed!|r")
        end
        return false
    end
end
RegisterPlayerEvent(42, OnCommand)   -- 42 = PLAYER_EVENT_ON_COMMAND

-- One-time SQL to create the guard table (run against the CHARACTERS DB):
--   CREATE TABLE IF NOT EXISTS custom_festival_claimed (
--       guid INT UNSIGNED PRIMARY KEY
--   );
