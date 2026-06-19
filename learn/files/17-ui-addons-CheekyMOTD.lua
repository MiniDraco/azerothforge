-- CheekyMOTD.lua  -  server-driven Message of the Day, displayed client-side.
-- The addon NEVER decides the MOTD; it asks the server and shows whatever comes back.
-- Pairs with the Eluna script files/17-ui-addons-motd-eluna.lua on the server.
--
-- Flow:
--   1. PLAYER_LOGIN  -> addon whispers itself "CHEEKY_MOTD","get" via SendAddonMessage.
--   2. Eluna sees the addon message, looks up the MOTD, whispers back "CHEEKY_MOTD","<text>".
--   3. CHAT_MSG_ADDON fires here with that text -> we draw it in the panel.
-- Because the text lives on the server you can change the MOTD any time WITHOUT re-shipping the addon.

local ADDON  = "CheekyMOTD"
local PREFIX = "CHEEKY_MOTD"          -- must match the Eluna side EXACTLY

-- ---- the panel ----------------------------------------------------------
local panel = CreateFrame("Frame", "CheekyMOTDFrame", UIParent)
panel:SetSize(380, 120)
panel:SetPoint("TOP", UIParent, "TOP", 0, -90)
panel:SetBackdrop({
  bgFile   = "Interface\\DialogFrame\\UI-DialogBox-Background",
  edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
  tile = true, tileSize = 16, edgeSize = 16,
  insets = { left = 4, right = 4, top = 4, bottom = 4 },
})
panel:SetClampedToScreen(true)
panel:Hide()

local title = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
title:SetPoint("TOP", 0, -14)
title:SetText("|cfff43438Server News|r")

local body = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
body:SetPoint("TOPLEFT",  16, -44)
body:SetPoint("BOTTOMRIGHT", -16, 14)
body:SetJustifyH("LEFT"); body:SetJustifyV("TOP")
body:SetText("Loading...")

local close = CreateFrame("Button", nil, panel, "UIPanelCloseButton")
close:SetPoint("TOPRIGHT", -4, -4)

-- ---- send/receive -------------------------------------------------------
local function RequestMOTD()
  -- whisper OURSELVES; the engine routes the addon message to the server too.
  SendAddonMessage(PREFIX, "get", "WHISPER", UnitName("player"))
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:RegisterEvent("CHAT_MSG_ADDON")
ev:SetScript("OnEvent", function(self, event, arg1, arg2, arg3, arg4)
  if event == "PLAYER_LOGIN" then
    RequestMOTD()                                   -- ask once at login
  elseif event == "CHAT_MSG_ADDON" then
    -- 3.3.5 arg order: prefix, message, channel, sender
    local prefix, message = arg1, arg2
    if prefix ~= PREFIX then return end             -- ignore everyone else's traffic
    body:SetText(message)                           -- show whatever the server sent
    panel:Show()
  end
end)

-- /motd to re-open it on demand
SLASH_CHEEKYMOTD1 = "/motd"
SlashCmdList["CHEEKYMOTD"] = function()
  RequestMOTD()
  panel:Show()
end
