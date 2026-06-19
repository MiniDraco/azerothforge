-- =============================================================================
-- 35-localization-eluna-locale.lua
-- Per-player localized text from an Eluna script, with English fallback.
--
-- Eluna does NOT auto-translate strings you hard-code. To localize script
-- output, read the player's locale and pick the right string yourself.
-- Player:GetDbLocaleIndex() returns the numeric locale index (see table below);
-- GetPlayerLocale-style methods vary by Eluna build, so we map the index.
--
-- Locale index reference (the number the client/DB use):
--   0 enUS   1 koKR   2 frFR   3 deDE   4 zhCN   5 zhTW
--   6 esES   7 esMX   8 ruRU   (enGB shares index 0 / enUS strings)
-- =============================================================================

-- A tiny translation table. Key by locale index; always include [0] (English)
-- as the fallback so an unsupported locale still gets readable text.
local STRINGS = {
    welcome = {
        [0] = "Welcome to the Cheeky Realm, %s!",   -- enUS (fallback)
        [2] = "Bienvenue sur le Royaume Effronte, %s !", -- frFR
        [3] = "Willkommen im frechen Reich, %s!",       -- deDE
        [8] = "Dobro pozhalovat na Derzkiy Mir, %s!",   -- ruRU
    },
    reward = {
        [0] = "Here is your reward.",
        [2] = "Voici ta recompense.",
        [3] = "Hier ist deine Belohnung.",
        [8] = "Vot tvoya nagrada.",
    },
}

-- Resolve a string for a given player, falling back to English.
local function L(player, key, ...)
    local idx = 0
    -- GetDbLocaleIndex exists on most Eluna builds; guard it just in case.
    if player.GetDbLocaleIndex then
        idx = player:GetDbLocaleIndex() or 0
    end
    local bucket = STRINGS[key] or {}
    local template = bucket[idx] or bucket[0] or key
    if select("#", ...) > 0 then
        return string.format(template, ...)
    end
    return template
end

-- Example 1: greet each player in their own language on login.
local function OnLogin(event, player)
    player:SendBroadcastMessage(L(player, "welcome", player:GetName()))
end
RegisterPlayerEvent(3, OnLogin)  -- 3 = PLAYER_EVENT_ON_LOGIN

-- Example 2: a gossip NPC whose options are localized too.
-- (Tip: if the NPC's gossip lives in the DB, prefer gossip_menu_option_locale
--  -- see 35-localization-db-locales.sql -- and skip the Lua entirely.)
local NPC_ENTRY = 900100
local function OnGossipHello(event, player, creature)
    player:GossipClearMenu()
    player:GossipMenuAddItem(0, L(player, "reward"), 0, 1)
    player:GossipSendMenu(1, creature)  -- 1 = a generic npc_text greeting ID
end
local function OnGossipSelect(event, player, creature, sender, intid)
    if intid == 1 then
        player:SendBroadcastMessage(L(player, "reward"))
        player:GossipComplete()
    end
end
RegisterCreatureGossipEvent(NPC_ENTRY, 1, OnGossipHello)   -- 1 = GOSSIP_EVENT_ON_HELLO
RegisterCreatureGossipEvent(NPC_ENTRY, 2, OnGossipSelect)  -- 2 = GOSSIP_EVENT_ON_SELECT

-- See 05-lua for Eluna setup and event IDs.
