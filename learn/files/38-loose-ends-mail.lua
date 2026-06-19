-- =====================================================================
-- 38-loose-ends-mail.lua  (Eluna)
-- Send items + gold by mail. Offline-safe reward delivery.
-- =====================================================================
--
-- Mail is the correct way to deliver vote/donation/event rewards because it
-- works whether the player is online or not, and never overflows an
-- already-full bag (it just sits in the mailbox).
--
-- API NOTE: signatures vary slightly between Eluna builds. The most portable
-- is the GLOBAL SendMail(...). Some builds also expose player:SendMail(...).
-- Both are shown below; comment out whichever your build lacks.
--
-- Global signature (LuaEngine):
--   SendMail(subject, text, receiverGUIDLow, senderGUIDLow,
--            stationery, delay, money, cod,
--            entry, amount [, entry2, amount2 ...])
--   - receiverGUIDLow : player:GetGUIDLow() of the recipient
--   - senderGUIDLow   : 0 for "system" mail (no real sender)
--   - stationery      : 41 = default, 61 = GM, 1 = auction, etc.
--   - money / cod     : copper (10000 = 1 gold), cod = cash-on-delivery
--   - entry/amount    : item entry + stack, repeatable for up to 12 items

local SUBJECT = "Cheeky Rewards"
local BODY    = "Thanks for voting! Here is your reward. -- The Cheeky Team"
local REWARD_ITEM = 90000   -- our custom item
local REWARD_QTY  = 1
local REWARD_GOLD = 100000  -- 10 gold (in copper)

-- Reusable helper -----------------------------------------------------
local function MailReward(player)
    if not player then return end
    -- senderGUIDLow 0 = system mail; stationery 61 = GM stationery
    SendMail(SUBJECT, BODY, player:GetGUIDLow(), 0, 61, 0,
             REWARD_GOLD, 0, REWARD_ITEM, REWARD_QTY)
    player:SendBroadcastMessage("|cff00ff00A reward has been mailed to you!|r")
end

-- Example 1: reward on a chat command  (.reward in /say) ---------------
local function OnChat(event, player, msg, _, lang)
    if msg == ".reward" then
        MailReward(player)
        return false  -- swallow the command so it isn't broadcast
    end
end
RegisterPlayerEvent(18, OnChat)  -- 18 = PLAYER_EVENT_ON_CHAT

-- Example 2: reward everyone online (event payout / apology gift) ------
local function MailEveryone()
    for _, p in pairs(GetPlayersInWorld()) do
        MailReward(p)
    end
end
-- Call MailEveryone() from a GM command or a world-event timer.

-- Example 3: mail an OFFLINE player by GUID (e.g. from a vote callback).
-- You usually have the recipient GUIDLow from the auth/website DB.
local function MailByGuid(guidLow)
    SendMail(SUBJECT, BODY, guidLow, 0, 61, 0, REWARD_GOLD, 0,
             REWARD_ITEM, REWARD_QTY)
end
-- MailByGuid(12345)

-- ---------------------------------------------------------------------
-- WEBSITE / SOAP alternative (Lesson 31): your site can run a GM command
-- over SOAP instead of Lua:
--     .send items "<charName>" "Cheeky Rewards" "Thanks for voting!" 90000:1
--     .send money "<charName>" "Refund" "Sorry!" 100000
-- SOAP is the easiest path when the reward is triggered by the website
-- (vote callbacks, donation webhooks) rather than in-game.
-- ---------------------------------------------------------------------
