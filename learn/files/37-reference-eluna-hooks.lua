--[[ =====================================================================
  ELUNA COMMON HOOKS CHEAT-SHEET  (3.3.5a, AzerothCore mod-eluna / TrinityCore)
  Drop this in your lua_scripts/ folder, then  .reload eluna  in-game.

  Register functions:
    RegisterPlayerEvent(event, fn)
    RegisterCreatureEvent(entry, event, fn)
    RegisterCreatureGossipEvent(entry, event, fn)
    RegisterGameObjectEvent(entry, event, fn)
    RegisterItemEvent(entry, event, fn)
    RegisterServerEvent(event, fn)
    RegisterPlayerGossipEvent(menu_id, event, fn)

  The numeric ids below are the most-used; the full list is in the Eluna
  API docs (Hooks.h).  Hook ids are stable across AC and TC.
===================================================================== ]]--

-- ---------------- PLAYER EVENTS (RegisterPlayerEvent) ----------------
--  3  ON_LOGIN            (event, player)
--  4  ON_LOGOUT
--  5  ON_SPELL_CAST
--  6  ON_KILL_PLAYER
--  7  ON_KILL_CREATURE
--  8  ON_QUEST_COMPLETE   (event, player, quest)   -- note: AC numbering
-- 14  ON_CHAT             (event, player, msg, type, lang)  -- return false to block
-- 16  ON_LEVEL_CHANGE     (event, player, oldLevel)
-- 27  ON_MAP_CHANGE
-- 28  ON_GIVE_XP
-- 42  ON_COMMAND          (event, player, command) -- return false to swallow
--  (numbers vary slightly by core/build; print(event) to confirm on yours)

local PLAYER_EVENT_ON_LOGIN = 3

local function OnLogin(event, player)
    player:SendBroadcastMessage("|cff00ff00Welcome back, "..player:GetName().."!|r")
    -- server-authoritative reward example: only give once per day, server-checked
    -- (store last-claim in a custom char DB table; never trust the client)
end
RegisterPlayerEvent(PLAYER_EVENT_ON_LOGIN, OnLogin)

-- ---------------- CREATURE EVENTS (RegisterCreatureEvent) ------------
--  1  ON_ENTER_COMBAT     (event, creature, target)
--  2  ON_LEAVE_COMBAT
--  3  ON_TARGET_DIED
--  4  ON_DIED             (event, creature, killer)
--  5  ON_SPAWN
--  8  ON_REACH_WP
-- 19  ON_DUMMY_EFFECT
local NPC_ENTRY = 90001
RegisterCreatureEvent(NPC_ENTRY, 4, function(event, creature, killer)
    creature:SendUnitYell("You'll regret this, "..killer:GetName().."!", 0)
end)

-- ---------------- CREATURE GOSSIP (RegisterCreatureGossipEvent) ------
--  1  GOSSIP_EVENT_ON_HELLO   (event, player, creature)
--  2  GOSSIP_EVENT_ON_SELECT  (event, player, creature, sender, intid, code, menu_id)
RegisterCreatureGossipEvent(NPC_ENTRY, 1, function(event, player, creature)
    player:GossipClearMenu()
    player:GossipMenuAddItem(0, "Heal me up", 0, 1)
    player:GossipMenuAddItem(0, "Nevermind",  0, 99)
    player:GossipSendMenu(1, creature)
end)
RegisterCreatureGossipEvent(NPC_ENTRY, 2, function(event, player, creature, sender, intid)
    if intid == 1 then
        player:SetHealth(player:GetMaxHealth())   -- server decides the heal
        player:SetPower(player:GetMaxPower(0), 0)
    end
    player:GossipComplete()
end)

-- ---------------- GAMEOBJECT EVENTS (RegisterGameObjectEvent) --------
--  1  ON_AIUPDATE
--  6  ON_GOSSIP_HELLO
-- 14  ON_USE              (event, go, player)
RegisterGameObjectEvent(195123, 14, function(event, go, player)
    player:SendBroadcastMessage("You pulled the lever.")
end)

-- ---------------- ITEM EVENTS (RegisterItemEvent) -------------------
--  2  ON_USE              (event, player, item, target)
-- 13  ON_EQUIP
RegisterItemEvent(40000, 2, function(event, player, item, target)
    player:CastSpell(player, 1953, true)   -- example: blink on use
end)

-- ---------------- SERVER / WORLD EVENTS (RegisterServerEvent) -------
-- 33  ON_LUA_STATE_CLOSE     (good place to save state on reload)
-- WorldPacket / addon channel hooks also live here.

-- ---------------- TIMERS --------------------------------------------
-- Global one-off or repeating timer:
CreateLuaEvent(function()
    -- runs every 60s, forever (0 = infinite repeats)
    -- SendWorldMessage("|cffffff00Tip: type /who to find friends!|r")
end, 60000, 0)

-- Unit-bound timer (auto-cancels if the unit despawns):
-- creature:RegisterEvent(function(eid, delay, reps, cre) ... end, 5000, 3)
