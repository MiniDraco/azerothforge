-- ==================================================================
--  CheekyHUD.lua  -  a complete, commented client AddOn
--  Client: WoW 3.3.5a (WotLK, build 12340)   API: client UI Lua (NOT Eluna)
--
--  WHAT IT DOES:
--    * draws a dismissable "welcome" panel once per login
--    * remembers a per-account setting (show the panel or not) via SavedVariables
--    * adds a /cheeky slash command with sub-commands (help / on / off)
--    * shows a tooltip on hover
--
--  APPLY:
--    1) Folder:  Interface\AddOns\CheekyHUD\
--    2) Put this file + CheekyHUD.toc in it.
--    3) Enable "CheekyHUD" on the AddOns screen, enter world.
--    4) Iterate with  /reload  (re-runs all addon Lua; keeps you logged in).
--
--  KEY IDEAS:
--    * The client UI is event-driven: you create frames, register events,
--      and attach handlers with SetScript. Nothing runs until an event fires.
--    * SavedVariables persist to WTF\Account\<ACC>\SavedVariables\CheekyHUD.lua
--      and are only WRITTEN on logout/reload, only READABLE after ADDON_LOADED.
-- ==================================================================

local ADDON = "CheekyHUD"

-- ---------- 1. THE PANEL (created once, hidden until we choose to show) ----------
local panel = CreateFrame("Frame", "CheekyWelcome", UIParent)
panel:SetSize(340, 150)
panel:SetPoint("TOP", UIParent, "TOP", 0, -120)
panel:SetBackdrop({
  bgFile   = "Interface\\DialogFrame\\UI-DialogBox-Background",
  edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
  tile = true, tileSize = 16, edgeSize = 16,
  insets = { left = 4, right = 4, top = 4, bottom = 4 },
})
panel:SetFrameStrata("DIALOG")      -- draw above the world, below tooltips
panel:EnableMouse(true)             -- so clicks don't fall through to the world
panel:SetMovable(true)              -- let the player drag it
panel:RegisterForDrag("LeftButton")
panel:SetScript("OnDragStart", panel.StartMoving)
panel:SetScript("OnDragStop",  panel.StopMovingOrSizing)
panel:Hide()

-- title text
local title = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
title:SetPoint("TOP", panel, "TOP", 0, -16)
title:SetText("|cfff43438Welcome to Cheeky Bugger!|r")   -- |cAARRGGBB ... |r = colour

-- body text
local body = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
body:SetPoint("TOP", title, "BOTTOM", 0, -12)
body:SetWidth(300)
body:SetText("Type |cff00ff00/cheeky|r for help.\nDrag this panel to move it.")

-- close button (reuses Blizzard's red X template)
local close = CreateFrame("Button", nil, panel, "UIPanelCloseButton")
close:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -4, -4)
close:SetScript("OnClick", function() panel:Hide() end)

-- a normal action button (Blizzard's gold-bordered template)
local ok = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
ok:SetSize(120, 24)
ok:SetPoint("BOTTOM", panel, "BOTTOM", 0, 14)
ok:SetText("Got it!")
ok:SetScript("OnClick", function() panel:Hide() end)

-- tooltip on hover (GameTooltip is the shared, always-present tooltip frame)
panel:SetScript("OnEnter", function(self)
  GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
  GameTooltip:AddLine("Cheeky HUD")
  GameTooltip:AddLine("Use /cheeky off to stop showing this.", 1, 1, 1)
  GameTooltip:Show()
end)
panel:SetScript("OnLeave", function() GameTooltip:Hide() end)

-- ---------- 2. SAVED SETTINGS ----------
-- CheekyHUD_DB is declared in the .toc (## SavedVariables). It is nil until
-- ADDON_LOADED fires for THIS addon; we then fill in defaults.
local function ApplyDefaults()
  CheekyHUD_DB = CheekyHUD_DB or {}
  if CheekyHUD_DB.showWelcome == nil then
    CheekyHUD_DB.showWelcome = true       -- default: show on login
  end
end

-- ---------- 3. EVENTS ----------
-- One hidden frame whose only job is to listen for events and route them.
local ev = CreateFrame("Frame")
ev:RegisterEvent("ADDON_LOADED")      -- fires once per addon, when its files are loaded
ev:RegisterEvent("PLAYER_LOGIN")      -- fires once, after all addons + saved vars are ready
ev:SetScript("OnEvent", function(self, event, arg1)
  if event == "ADDON_LOADED" and arg1 == ADDON then
    ApplyDefaults()                   -- SavedVariables are guaranteed loaded here
  elseif event == "PLAYER_LOGIN" then
    if CheekyHUD_DB and CheekyHUD_DB.showWelcome then
      panel:Show()
    end
  end
end)

-- ---------- 4. SLASH COMMAND ----------
-- Register one or more triggers, then put the handler in SlashCmdList.
SLASH_CHEEKY1 = "/cheeky"
SLASH_CHEEKY2 = "/cb"                  -- a second alias for the same command
SlashCmdList["CHEEKY"] = function(msg)
  msg = (msg or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")   -- trim + lowercase
  if msg == "off" then
    CheekyHUD_DB.showWelcome = false
    print("|cfff43438[Cheeky]|r Welcome panel disabled.")
  elseif msg == "on" then
    CheekyHUD_DB.showWelcome = true
    print("|cfff43438[Cheeky]|r Welcome panel enabled.")
  elseif msg == "show" then
    panel:Show()
  else
    print("|cfff43438[Cheeky]|r Website: wow.cheekybugger.net  |  Discord: in the launcher")
    print("|cfff43438[Cheeky]|r Commands: /cheeky on | off | show")
  end
end
