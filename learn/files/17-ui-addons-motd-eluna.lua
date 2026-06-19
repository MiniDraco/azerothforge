-- 17-ui-addons-motd-eluna.lua  -  SERVER side (Eluna) for the CheekyMOTD addon.
-- Place under your core's lua_scripts/ folder and restart (or reload Eluna).
-- Works identically on AzerothCore and TrinityCore (both ship the Eluna engine).
--
-- The addon whispers "CHEEKY_MOTD","get" to itself; the engine delivers that as an
-- addon message to the server, where OnAddonMessage / the chat hook below sees it.
-- We reply with a server-authoritative MOTD. The addon only DISPLAYS it.

local PREFIX = "CHEEKY_MOTD"

-- The MOTD lives HERE on the server. Change this line and reload Eluna -> every
-- player sees the new text at next login, with no client-side update.
local function GetMOTD()
  return "Welcome to Cheeky Bugger! Double XP this weekend. Vote at wow.cheekybugger.net"
end

-- PLAYER_EVENT_ON_ADDON_MESSAGE is event id 30 in Eluna.
-- Signature: (event, sender, type, prefix, msg, target)
local function OnAddonMsg(event, sender, msgType, prefix, msg, target)
  if prefix ~= PREFIX then return end          -- only our addon
  if msg ~= "get" then return end              -- only the request we expect

  -- ALWAYS re-validate: do not trust the client. Here the request carries no
  -- privileged data, but if it did (e.g. "buy item X") you would check perms,
  -- gold, cooldowns, etc. server-side before acting. See lesson 33-security.
  local text = GetMOTD()

  -- Reply as an addon message whispered back to this player only.
  sender:SendAddonMessage(PREFIX, text, 7, sender)  -- 7 = WHISPER channel type
end

RegisterPlayerEvent(30, OnAddonMsg)
