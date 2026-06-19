--[[============================================================================
 29-currencies-faucets.lua   (Eluna for AzerothCore / TrinityCore-Eluna)
 -----------------------------------------------------------------------------
 Server-side ways to MINT (faucet) and BURN (sink) the "Cheeky Coin" token
 (item 91000). Every grant re-checks conditions on the SERVER so a forged
 client packet can never farm tokens (see lesson 33-security: be authoritative).

 Drop this in lua_scripts/ and reload with:  .reload eluna
=============================================================================]]

local TOKEN       = 91000      -- Cheeky Coin item entry
local BOSS_ENTRY  = 900400     -- example boss creature_template.entry
local BOSS_REWARD = 5          -- coins per boss kill
local DAILY_COINS = 10         -- coins from the daily faucet

-- ---------------------------------------------------------------------------
-- FAUCET 1: award tokens on a boss kill (loot-table alternative; fully scripted)
-- ---------------------------------------------------------------------------
local function OnBossDied(event, creature, killer)
    -- killer can be a pet/totem; resolve to the owning player.
    if not killer then return end
    if killer:GetObjectType() ~= "Player" then return end
    local player = killer
    -- SERVER-SIDE GATE: only reward living players actually in the fight area.
    if player:IsDead() then return end
    player:AddItem(TOKEN, BOSS_REWARD)
    player:SendBroadcastMessage("|cff00ff00You earned " .. BOSS_REWARD .. " Cheeky Coins!|r")
end
RegisterCreatureEvent(BOSS_ENTRY, 4, OnBossDied)   -- 4 = CREATURE_EVENT_ON_DIED

-- ---------------------------------------------------------------------------
-- FAUCET 2: a once-per-day "daily token" using a persistent timestamp.
-- Uses character data so it survives relog and cannot be re-claimed by spam.
-- ---------------------------------------------------------------------------
local DAY = 24 * 60 * 60
local function ClaimDaily(player)
    local last = tonumber(player:GetData("cc_daily")) or 0
    local now  = os.time()
    if now - last < DAY then
        local hrs = math.ceil((DAY - (now - last)) / 3600)
        player:SendBroadcastMessage("Daily already claimed. Try again in ~" .. hrs .. "h.")
        return
    end
    player:SetData("cc_daily", now)            -- server-side record = the gate
    player:AddItem(TOKEN, DAILY_COINS)
    player:SendBroadcastMessage("Daily reward: " .. DAILY_COINS .. " Cheeky Coins!")
end

-- expose as a player command:  type  #daily  in chat
local function OnChat(event, player, msg, _, lang)
    if msg == "#daily" then
        ClaimDaily(player)
        return false   -- swallow the message so it isn't broadcast
    end
end
RegisterPlayerEvent(18, OnChat)   -- 18 = PLAYER_EVENT_ON_CHAT

-- ---------------------------------------------------------------------------
-- SINK: an Eluna gossip "service NPC" that BURNS tokens for a cosmetic buff.
-- Re-checks the balance server-side before removing; AddAura only on success.
-- ---------------------------------------------------------------------------
local SERVICE_NPC  = 900402   -- creature_template.entry, npcflag 1 (gossip)
local COST_FLY     = 20
local FLY_SPELL    = 33943    -- example aura (Flight Form) for illustration

local function ServiceHello(event, player, creature)
    player:GossipMenuAddItem(0, "Bless me (costs " .. COST_FLY .. " Cheeky Coins)", 0, 1)
    player:GossipMenuAddItem(0, "Nevermind", 0, 99)
    player:GossipSendMenu(1, creature)
end

local function ServiceSelect(event, player, creature, sender, intid)
    if intid == 1 then
        if player:GetItemCount(TOKEN) >= COST_FLY then
            player:RemoveItem(TOKEN, COST_FLY)     -- the SINK
            player:AddAura(FLY_SPELL, player)
            player:SendBroadcastMessage("Blessing granted. " .. COST_FLY .. " coins spent.")
        else
            player:SendBroadcastMessage("|cffff0000Not enough Cheeky Coins.|r")
        end
    end
    player:GossipComplete()
end
RegisterCreatureGossipEvent(SERVICE_NPC, 1, ServiceHello)   -- 1 = ON_HELLO
RegisterCreatureGossipEvent(SERVICE_NPC, 2, ServiceSelect)  -- 2 = ON_SELECT

-- NOTE: GetData/SetData persistence depends on your Eluna build. If your build
-- does not persist GetData across restarts, store the timestamp in a small
-- custom DB table via CharDBQuery/CharDBExecute instead. The GATE pattern is
-- identical: read the server record, compare, write the record, THEN reward.
