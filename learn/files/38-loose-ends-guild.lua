-- =====================================================================
-- 38-loose-ends-guild.lua  (Eluna)
-- Guild customization: starter perks, guild-gated teleport, helpers.
-- Guilds themselves are built-in (guild / guild_member tables); this adds
-- the custom touches a server usually wants.
-- =====================================================================

-- ---------------------------------------------------------------------
-- 1) STARTER PERKS on guild creation: mail the founder a tabard + gold,
--    and announce the new guild server-wide.
-- ---------------------------------------------------------------------
local STARTER_TABARD = 5976   -- "Guild Tabard" (or your custom item entry)
local STARTER_GOLD   = 500000 -- 50 gold in copper

local function OnGuildCreate(event, guild, leader, name)
    if leader then
        SendMail("New Guild Charter",
                 "Congratulations on founding " .. name .. "! Here is a starter gift.",
                 leader:GetGUIDLow(), 0, 61, 0, STARTER_GOLD, 0, STARTER_TABARD, 1)
        leader:SendBroadcastMessage("|cff00ff00Guild created! A starter gift is in your mail.|r")
    end
    SendWorldMessage("|cffffd200[Guilds]|r A new guild, '" .. name .. "', has risen!")
end
RegisterGuildEvent(6, OnGuildCreate)  -- 6 = GUILD_EVENT_ON_CREATE

-- ---------------------------------------------------------------------
-- 2) WELCOME new members + grant a login perk while in a guild.
-- ---------------------------------------------------------------------
local GUILD_PERK_AURA = 64411  -- example: a small "rested"/buff aura id
local function OnAddMember(event, guild, player, rank)
    if player then
        player:SendBroadcastMessage("|cff00ff00Welcome to " .. guild:GetName() .. "!|r")
    end
end
RegisterGuildEvent(1, OnAddMember)  -- 1 = GUILD_EVENT_ON_ADD_MEMBER

local function OnLogin(event, player)
    if player:GetGuildId() ~= 0 then
        player:AddAura(GUILD_PERK_AURA, player)  -- guild-only login perk
    end
end
RegisterPlayerEvent(3, OnLogin)  -- 3 = PLAYER_EVENT_ON_LOGIN

-- ---------------------------------------------------------------------
-- 3) GUILD-HALL teleport NPC: a gossip option only guild members can use.
--    Attach this to a creature (entry 900140) via RegisterCreatureGossip.
-- ---------------------------------------------------------------------
local GUILD_HALL = { map = 0, x = -8800, y = 600, z = 100, o = 0 }

local function HallGossip(event, player, creature)
    player:GossipClearMenu()
    if player:GetGuildId() ~= 0 then
        player:GossipMenuAddItem(2, "Teleport me to the Guild Hall.", 0, 1)
    else
        player:GossipMenuAddItem(0, "(You must be in a guild to enter.)", 0, 99)
    end
    player:GossipSendMenu(1, creature)
end

local function HallSelect(event, player, creature, sender, intid)
    if intid == 1 and player:GetGuildId() ~= 0 then
        player:Teleport(GUILD_HALL.map, GUILD_HALL.x, GUILD_HALL.y, GUILD_HALL.z, GUILD_HALL.o)
    end
    player:GossipComplete()
end

RegisterCreatureGossipEvent(900140, 1, HallGossip)  -- 1 = on gossip hello
RegisterCreatureGossipEvent(900140, 2, HallSelect)  -- 2 = on gossip select

-- ---------------------------------------------------------------------
-- GM tooling reminder (in-game): .guild create "<Name>" <leaderName>,
-- .guild info "<Name>", .guild delete "<Name>", .guild rename, .guild invite.
-- ---------------------------------------------------------------------
