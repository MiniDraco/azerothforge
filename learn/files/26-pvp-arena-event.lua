-- ==================================================================
--  EXAMPLE - Scripted Event Arena (queue NPC -> teleport -> fight)
--  Engine: Eluna  (works on AzerothCore & TrinityCore Eluna builds)
--  Course: WoW 3.3.5a ModKit - Lesson 26 (PvP)
--
--  WHAT THIS IS:
--    A "custom PvP" event that needs NO new map and NO C++. A gossip
--    NPC collects players into a lobby; when enough have joined it
--    teleports everyone to an arena spot, forces them hostile to each
--    other, counts kills, and when one player is left standing it
--    rewards the winner and teleports everyone home.
--
--    This is the practical alternative to building a real Battleground:
--    real BGs need a custom map + a C++/module BattlegroundScript.
--
--  APPLY:
--    1) drop this in  lua_scripts/  (ModKit: 20-source/lua/ -> build.ps1)
--    2) a creature_template for the queue NPC must exist, e.g. entry
--       900260 with npcflag = 1 (gossip). Spawn it: .npc add 900260
--    3) console / in-game GM:  .reload eluna
--    4) two+ players right-click the NPC and pick "Join the Arena".
--
--  KEY IDEAS:
--    * The server is AUTHORITATIVE: it decides factions, scoring and
--      rewards. Never trust a client message for a kill or a prize
--      (see lesson 33-security).
--    * SetFaction(faction) on a Player changes who they can attack.
--      35 is a common "friendly to all" id; 14 is "hostile to all".
--      We give each side a faction so they are hostile to each OTHER
--      but allies of their own side. For pure FFA, give everyone 14.
--    * We use a single repeating world timer (CreateLuaEvent) as the
--      match clock instead of binding timers to a creature.
-- ==================================================================

local QUEUE_NPC      = 900260      -- the gossip NPC's creature_template.entry
local MIN_PLAYERS    = 2           -- how many before a match starts (set 2 for testing)
local MAX_PLAYERS    = 10          -- lobby cap
local MATCH_SECONDS  = 300         -- 5 minute time limit (sudden-death after this)
local COUNTDOWN_SECS = 10          -- lobby countdown once MIN_PLAYERS is reached

-- Arena drop-in spots (mapId, x, y, z, o). Two pads so sides start apart.
-- These coords are the Gurubashi Arena (map 0); reuse any quiet area or a
-- custom zone (lesson 15-world-editing).
local ARENA_MAP = 0
local PAD_A = { x = -13205.0, y =  213.0, z =  31.0, o = 0.0 }
local PAD_B = { x = -13235.0, y =  243.0, z =  31.0, o = 3.1 }

-- Faction ids: each side hostile to the other, friendly to itself.
local FACTION_A = 1732   -- (example faction; any pair that are at war works)
local FACTION_B = 1735

-- Reward: 5x Emblem of Frost to the winner (swap for honor, gold, a title...)
local REWARD_ITEM  = 49426
local REWARD_COUNT = 1

-- ---- runtime state -------------------------------------------------
local lobby   = {}      -- [guid] = true      (players waiting)
local fighters= {}      -- [guid] = player    (players currently in the match)
local inMatch = false
local clockId = nil
local elapsed = 0

-- remember where a player was so we can send them back
local origin  = {}      -- [guid] = {map,x,y,z,o}

-- ------------------------------------------------------------------
local function announce(msg)
    SendWorldMessage("|cff33ff99[Arena]|r " .. msg)
end

local function saveOrigin(player)
    local g = player:GetGUIDLow()
    origin[g] = { player:GetMapId(), player:GetX(), player:GetY(), player:GetZ(), player:GetO() }
end

local function sendHome(player)
    local g = player:GetGUIDLow()
    local o = origin[g]
    player:SetFaction(35)                 -- back to "friendly to all" first
    if o then
        player:Teleport(o[1], o[2], o[3], o[4], o[5])
        origin[g] = nil
    else
        player:Teleport(0, -8833.0, 628.0, 94.0, 1.0)  -- fallback: Stormwind
    end
end

-- count how many fighters are still alive
local function aliveCount()
    local n, last = 0, nil
    for _, p in pairs(fighters) do
        if p and p:IsInWorld() and p:IsAlive() then n = n + 1; last = p end
    end
    return n, last
end

-- ------------------------------------------------------------------
local function endMatch(winner)
    inMatch = false
    if clockId then RemoveEventById(clockId); clockId = nil end
    elapsed = 0

    if winner and winner:IsInWorld() then
        winner:AddItem(REWARD_ITEM, REWARD_COUNT)        -- SERVER grants the prize
        announce(winner:GetName() .. " wins the arena!")
    else
        announce("The arena ends in a draw.")
    end

    for _, p in pairs(fighters) do
        if p and p:IsInWorld() then
            p:ResurrectPlayer(100)   -- so corpses aren't stranded
            sendHome(p)
        end
    end
    fighters = {}
end

-- the match clock: fires every second
local function onClock()
    if not inMatch then return end
    elapsed = elapsed + 1

    local alive, last = aliveCount()
    if alive <= 1 then
        endMatch(last)
        return
    end

    if elapsed == MATCH_SECONDS then
        announce("Sudden death! All damage is amplified.")
        -- example: drop a debuff/aura on everyone for a faster finish
        for _, p in pairs(fighters) do
            if p and p:IsAlive() then p:AddAura(57728, p) end  -- example aura id
        end
    elseif elapsed > MATCH_SECONDS + 60 then
        endMatch(last)   -- hard stop one minute into sudden death
    end
end

-- ------------------------------------------------------------------
local function startMatch()
    inMatch  = true
    elapsed  = 0
    fighters = {}

    local i = 0
    for guid, _ in pairs(lobby) do
        local p = GetPlayerByGUID(guid)   -- resolve to a live player object
        if p and p:IsInWorld() then
            saveOrigin(p)
            fighters[guid] = p
            -- alternate sides; for FFA set everyone to faction 14 instead
            if i % 2 == 0 then
                p:SetFaction(FACTION_A)
                p:Teleport(ARENA_MAP, PAD_A.x, PAD_A.y, PAD_A.z, PAD_A.o)
            else
                p:SetFaction(FACTION_B)
                p:Teleport(ARENA_MAP, PAD_B.x, PAD_B.y, PAD_B.z, PAD_B.o)
            end
            i = i + 1
        end
    end
    lobby = {}

    announce("The match has begun! Last one standing wins.")
    clockId = CreateLuaEvent(onClock, 1000, 0)   -- 0 repeats = forever (until removed)
end

-- ------------------------------------------------------------------
local function tryStart()
    local n = 0
    for _ in pairs(lobby) do n = n + 1 end
    if n >= MIN_PLAYERS and not inMatch then
        announce(("Match starting in %d seconds (%d in lobby)."):format(COUNTDOWN_SECS, n))
        CreateLuaEvent(function()
            local m = 0; for _ in pairs(lobby) do m = m + 1 end
            if m >= MIN_PLAYERS and not inMatch then startMatch() end
        end, COUNTDOWN_SECS * 1000, 1)
    end
end

-- ---- gossip on the queue NPC --------------------------------------
local function onGossipHello(event, player, creature)
    player:GossipClearMenu()
    if inMatch then
        player:GossipMenuAddItem(0, "A match is in progress. Come back soon.", 0, 99)
    elseif lobby[player:GetGUIDLow()] then
        player:GossipMenuAddItem(0, "Leave the lobby", 0, 2)
    else
        player:GossipMenuAddItem(0, "Join the Arena", 0, 1)
    end
    player:GossipSendMenu(1, creature)
end

local function onGossipSelect(event, player, creature, sender, intid)
    local g = player:GetGUIDLow()
    if intid == 1 then
        local n = 0; for _ in pairs(lobby) do n = n + 1 end
        if n >= MAX_PLAYERS then
            player:SendBroadcastMessage("The lobby is full.")
        else
            lobby[g] = true
            announce(player:GetName() .. " joined the arena lobby.")
            tryStart()
        end
    elseif intid == 2 then
        lobby[g] = nil
        player:SendBroadcastMessage("You left the lobby.")
    end
    player:GossipComplete()
end

RegisterCreatureGossipEvent(QUEUE_NPC, 1, onGossipHello)   -- 1 = GOSSIP_EVENT_ON_HELLO
RegisterCreatureGossipEvent(QUEUE_NPC, 2, onGossipSelect)  -- 2 = GOSSIP_EVENT_ON_SELECT

-- Safety: if a fighter logs out mid-match, drop them from scoring.
local function onLogout(event, player)
    local g = player:GetGUIDLow()
    if fighters[g] then fighters[g] = nil end
    lobby[g] = nil
    origin[g] = nil
end
RegisterPlayerEvent(4, onLogout)   -- 4 = PLAYER_EVENT_ON_LOGOUT

-- ==================================================================
--  END.  Extend with: a spectator pad, a scoreboard yell every kill
--  (RegisterPlayerEvent 6 = ON_KILL_PLAYER), team scoring, an entry
--  fee taken with player:ModifyMoney(-cost), etc.
-- ==================================================================
