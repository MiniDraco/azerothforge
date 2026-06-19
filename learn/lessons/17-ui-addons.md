<!-- pass2-complete -->
# Client UI & Interface AddOns

Almost everything else in this course changes the **server** — creatures, loot, quests, and the
[Eluna](#05-lua) Lua that drives them. This lesson is the one place we cross over and program the **client**:
the WoW window running on each player's PC. An **AddOn** is client-side Lua + XML that draws and controls
what a player *sees and clicks* — a branded welcome panel, a help window, a "vote/donate" button, boss
timers, a custom HUD, a server store frame. It is the layer that makes a realm *feel* like yours the moment
someone logs in. This lesson is the *complete* guide to it: the addon folder and every `.toc` directive, the
3.3.5 UI API (every frame type, every common event, every script handler), SavedVariables persistence, slash
commands, a full working addon, the two ways to ship it, and how to reskin the **default** UI with nothing
but textures.

> **The one-sentence model:** an AddOn is **"create frames → register events → run handlers when they fire."**
> The client loads your `.toc`, loads the files it lists, and from then on your Lua only runs in response to
> *events* (login, a chat message, a click, a timer). Master that loop and the rest is just widgets.

![How a client AddOn loads and runs: the client loader reads each Interface\AddOns\Name\Name.toc, loads its Lua and XML files in order and restores SavedVariables, your code calls CreateFrame to build Frames, Buttons, EditBoxes, FontStrings and Textures on UIParent, then registered events like PLAYER_LOGIN drive your OnEvent, OnClick and OnUpdate handlers, with SLASH_NAME triggers wired into SlashCmdList](assets/17-ui-addons.svg)

⬇ Downloadable files (full, commented, ready to drop in):
[CheekyHUD.toc](files/17-ui-addons-CheekyHUD.toc) ·
[CheekyHUD.lua](files/17-ui-addons-CheekyHUD.lua) ·
[CheekyMOTD.toc](files/17-ui-addons-CheekyMOTD.toc) ·
[CheekyMOTD.lua](files/17-ui-addons-CheekyMOTD.lua) ·
[motd-eluna.lua (server)](files/17-ui-addons-motd-eluna.lua) ·
[default-UI reskin path reference](files/17-ui-addons-reskin-paths.txt)

> ⚠️ **This is NOT Eluna.** Same *language* (Lua), completely different *world*. Eluna runs on the **server**,
> can see every player, and is authoritative. AddOn Lua runs on **one player's machine**, sees only that
> player's client, and **cannot be trusted** — anyone can edit it. Never let an addon *decide* anything that
> matters (gold, items, rewards). The server decides; the addon only *displays* and *requests*. See the
> server-authoritative rule in [Security](#33-security).

Read [Textures](#02-texture) (for the reskinning section and BLP/MPQ packing) and skim [Eluna](#05-lua) (so
you can tell the two Luas apart) before going deep here. Shipping is finished in [Packaging](#18-packaging).

---

## Anatomy of an AddOn — the folder

An AddOn is a single folder under the client's `Interface\AddOns\` directory. The **folder name, the `.toc`
filename, and the addon's internal name must all match**:

```
World of Warcraft\
└── Interface\
    └── AddOns\
        └── CheekyHUD\
            ├── CheekyHUD.toc      ← manifest (name MUST match the folder)
            ├── CheekyHUD.lua      ← your code
            └── CheekyHUD.xml      ← optional: declare frames in XML instead of Lua
```

- **Where it lives:** `<WoW install>\Interface\AddOns\<Name>\`. The folder may not exist yet on a fresh
  install — create it. (It is *separate* from the server entirely; this is the player's game install.)
- **What the client does at startup:** at the character-select screen it scans every folder in `AddOns\`,
  reads each `.toc`, and lists it on the **AddOns** button. Enabled addons have their files loaded when you
  enter the world.
- **Iterating:** edit a `.lua`, then type **`/reload`** in-game. That re-runs every addon's Lua without
  logging you out — your single fastest feedback loop. (A full client restart is only needed if you add/rename
  *files* or change the `.toc`.)

> 💡 **Tip:** keep the three names identical (`CheekyHUD` / `CheekyHUD.toc` / `## Title`). The #1 reason a
> new addon "doesn't appear in the list" is a folder/`.toc` name mismatch or a `.toc` saved as
> `CheekyHUD.toc.txt` by a text editor that hid the extension.

> 📸 *Screenshot slot: the AddOns list at the character-select screen showing CheekyHUD enabled -> save as assets/shots/17-ui-addons-addonlist.png*

---

## The `.toc` manifest — every directive

The `.toc` ("table of contents") is a plain-text manifest. Lines starting with `## ` are **directives** the
client reads; any other non-blank, non-`#` line is treated as a **file to load**, in order, top to bottom.

| Directive | What it does | Why / example |
|---|---|---|
| `## Interface: 30300` | the client build the addon targets | **Required in practice.** `30300` = the 3.3.5a build (12340 patch line). If it doesn't match, the addon shows as "Out of Date" and is skipped unless "Load out of date AddOns" is ticked. |
| `## Title: Cheeky HUD` | display name in the AddOns list | shown to the player; use `|cAARRGGBB...|r` colour codes to brand it, e.g. `## Title: |cfff43438Cheeky|r HUD` |
| `## Notes: ...` | the hover tooltip in the AddOns list | one-line description: "Custom server welcome panel + /cheeky help" |
| `## Author: YourName` | credit | shown in the tooltip; cosmetic |
| `## Version: 1.0.0` | your version string | cosmetic but invaluable for support ("what version are you on?") |
| `## SavedVariables: CheekyHUD_DB` | **account-wide** persisted globals | the named globals are saved to disk on logout and restored next session — your settings store. Space-separate multiple names. |
| `## SavedVariablesPerCharacter: CheekyHUD_Char` | **per-character** persisted globals | same, but a separate copy per character (e.g. UI element positions that differ per toon) |
| `## Dependencies: OtherAddon` | hard load order / requirement | this addon won't load unless `OtherAddon` is present and loads first. Comma-separate several. |
| `## OptionalDeps: Recount` | soft ordering | load *after* these if they exist, but don't require them |
| `## LoadOnDemand: 1` | don't auto-load; load only when asked | for big optional panels; loaded via `LoadAddOn("Name")` from another addon |
| `## LoadWith: Blizzard_AuctionUI` | load when a specific addon loads | pair a LoadOnDemand addon to a Blizzard panel |
| `## RequiredDeps: OtherAddon` | alias for `Dependencies` | exact synonym in 3.3.5; either spelling works. Don't list both. |
| `## DefaultState: enabled` | default checkbox state | `enabled` or `disabled`; whether it's ticked the first time the player sees it |
| `## Secure: 1` | mark as a *secure* (Blizzard-signed) addon | **ignore this for custom addons** — the client only honours it for signed Blizzard code; setting it on yours does nothing. Listed so you don't waste time on it. |
| `## OptionalDeps:` vs `## Dependencies:` | soft vs hard | `Dependencies`/`RequiredDeps` = won't load at all if missing (you get a red "Dependencies missing"); `OptionalDeps` = load-order hint only. Use Optional for "if Recount exists, hook it." |
| `## X-Custom: anything` | your own metadata | any `## X-...` line is yours to read at runtime via `GetAddOnMetadata("CheekyHUD", "X-Custom")` (returns a string). Common for storing a build date, a CDN URL, or a feature flag your launcher reads. |
| `# a comment` | a comment line | a line starting with a single `#` (no second `#`, no space-then-text after `## `) is ignored. Use it to annotate the file-load list. |

> ⚠️ **`## Interface:` value gotcha.** It must be the **bare build number `30300`** with no `v`, no dots, no
> quotes. `## Interface: 3.3.5` or `## Interface: v30300` makes the addon read as build `0` → permanently
> "Out of Date." If you ship to a mixed crowd, set `30300` and tell players to tick **"Load out of date
> AddOns"** once; or distribute via MPQ where the out-of-date flag is ignored entirely.

**File-load lines** (anything not a `## ` directive) load in the order written, so list **dependencies
first and your entry point last**:

```
## Interface: 30300
## Title: Cheeky HUD
## Notes: Custom server welcome panel + /cheeky help command.
## Author: YourName
## Version: 1.0.0
## SavedVariables: CheekyHUD_DB

Locale.lua        # loaded 1st
Widgets.xml       # 2nd  (XML-declared frames)
CheekyHUD.lua     # 3rd  (your main code, uses the above)
```

> ⚠️ **Watch the file extension.** Notepad on Windows will happily save `CheekyHUD.toc.txt` while *showing*
> "CheekyHUD.toc". Enable "show file extensions" in Explorer, or save from a code editor. A `.txt` here = the
> addon never appears.

> 💡 **Lua vs XML for layout:** you can declare frames two ways — write them in **Lua with `CreateFrame`**
> (what this lesson teaches; everything in one place, easy to read) or declare them in **`.xml`** templates
> (Blizzard's own style; nice for large static layouts). Both end up as the same frames. Start in Lua.

---

## The UI API #1: CreateFrame & the widget types

Everything you draw descends from a **Frame**. You make one with `CreateFrame(type, name, parent, template)`
and then position it with `SetPoint`. `UIParent` is the root frame that fills the screen — parent to it (or
to one of your own frames) so your UI scales and hides correctly.

```lua
local f = CreateFrame("Frame", "CheekyWelcome", UIParent)
f:SetSize(340, 150)                       -- width, height in UI units
f:SetPoint("TOP", UIParent, "TOP", 0, -120)  -- anchor my TOP to UIParent's TOP, offset down 120
```

Here is the **full set of widget types** you create with `CreateFrame`, plus the "child" objects you create
*from* a frame (`FontString`, `Texture`) which are not frames but live inside one:

| Type | What it is | Why / example |
|---|---|---|
| `Frame` | the base container; holds other widgets, has a backdrop, receives events | your panels, HUD root, the hidden "event listener" frame |
| `Button` | a clickable region with up/down/highlight states | "Close", "Vote", "Teleport" buttons; fires `OnClick` |
| `CheckButton` | a button with a checked/unchecked state | settings toggles ("Show welcome panel") |
| `EditBox` | a text input field | a search box, a name entry, a chat-style input |
| `ScrollFrame` | a viewport that scrolls a larger child frame | long lists, a changelog, a rules window |
| `Slider` | a draggable value control | volume, scale, an opacity setting |
| `StatusBar` | a fillable bar (0–1 or min–max) | custom health/cast/XP/progress bars |
| `GameTooltip` | the shared hover tooltip (use the existing global, don't usually create one) | `GameTooltip:SetOwner(...)`, `:AddLine(...)`, `:Show()` on hover |
| `ScrollingMessageFrame` | a chat-like rolling text area | a log/feed window |
| `SimpleHTML` | renders a tiny subset of HTML | formatted help/rules text |
| `Model` / `PlayerModel` | a 3D model viewport | show an item, a mount, the player's model |
| `ColorSelect` | a colour picker | theming options |
| `FontString` *(child, via `frame:CreateFontString`)* | a piece of styled text | titles, labels, body copy — **not** created with CreateFrame |
| `Texture` *(child, via `frame:CreateTexture`)* | an image/coloured rectangle on the frame | backgrounds, icons, borders, bar fills |

**Common Frame methods you'll use constantly:**

| Method | Does |
|---|---|
| `:SetSize(w, h)` / `:SetWidth/:SetHeight` | dimensions |
| `:SetPoint(point, relTo, relPoint, x, y)` | anchor it (e.g. `"CENTER"`, `"TOPLEFT"`); call multiple times to stretch |
| `:SetParent(frame)` | re-parent (inherits hide/scale) |
| `:Show()` / `:Hide()` / `:IsShown()` | visibility |
| `:SetFrameStrata("DIALOG")` | draw layer band (BACKGROUND…TOOLTIP) so it sits above/below others |
| `:SetBackdrop({...})` | give a Frame a parchment/border background (see worked example) |
| `:EnableMouse(true)` | catch clicks so they don't fall through to the world |
| `:SetMovable(true)` + `:RegisterForDrag("LeftButton")` | make it draggable (with the drag scripts) |
| `:CreateFontString(name, layer, "GameFontNormal")` | add styled text |
| `:CreateTexture(name, layer)` | add an image/colour |
| `:SetScript("OnEvent", fn)` | attach a handler (see the handlers table) |
| `:RegisterEvent("PLAYER_LOGIN")` | subscribe a Frame to a game event |
| `:SetAllPoints(rel)` | stretch this frame to exactly cover `rel` (common for a texture filling its frame) |
| `:SetAlpha(0..1)` | transparency of the whole frame and its children |
| `:SetScale(n)` | scale the frame (1.0 = native); affects `SetPoint` math, not pixel-snapping |
| `:SetClampedToScreen(true)` | stop a draggable frame being dragged off-screen and lost |
| `:SetToplevel(true)` | raise this frame above siblings in the same strata when clicked |
| `:RegisterForClicks("AnyUp")` | (Buttons) which mouse states fire `OnClick`; `"AnyUp"` catches right-clicks too |

**Methods on the *child* objects (FontString / Texture / StatusBar / Slider) — these are NOT Frame methods,
so calling them on a plain Frame errors:**

| Method | On | Does / why |
|---|---|---|
| `:SetText("…")` / `:GetText()` | FontString, EditBox | set/read the displayed text; supports `\|cAARRGGBB…\|r` colour and `\|n` newline |
| `:SetFont(path, size, flags)` | FontString | override font, e.g. `("Fonts\\FRIZQT__.TTF", 14, "OUTLINE")` |
| `:SetTextColor(r,g,b[,a])` | FontString | colour without inline codes |
| `:SetJustifyH("LEFT")` / `:SetJustifyV` | FontString | text alignment in its box |
| `:SetTexture("Interface\\…")` or `:SetTexture(r,g,b[,a])` | Texture | load a BLP **or** fill a flat colour (the 3-number form) |
| `:SetTexCoord(l,r,t,b)` | Texture | crop/zoom a texture (0–1); how you slice an icon sheet |
| `:SetVertexColor(r,g,b[,a])` | Texture | tint a texture (e.g. red a status bar without a new file) |
| `:SetBlendMode("ADD")` | Texture | glow/additive effects |
| `:SetMinMaxValues(min,max)` + `:SetValue(v)` | StatusBar, Slider | the fill range and current value of a bar/slider |
| `:SetStatusBarTexture("…")` / `:SetStatusBarColor(r,g,b)` | StatusBar | the fill art and its tint |
| `:SetOrientation("VERTICAL")` | StatusBar | fill bottom-to-top instead of left-to-right |

> ⚠️ **The #1 "attempt to call method 'SetText' (a nil value)" error:** you called a FontString/Texture
> method on the Frame itself. `CreateFrame` returns a Frame; you must keep the return of `:CreateFontString`
> / `:CreateTexture` and call text/texture methods on *that*, not on the parent frame.

> 💡 **Reuse Blizzard's templates** instead of redrawing art. Pass a template name as the 4th arg:
> `"UIPanelButtonTemplate"` (the gold dialog button), `"UIPanelCloseButton"` (the red X), `"UICheckButtonTemplate"`,
> `"InputBoxTemplate"` (a styled EditBox). They already have textures, fonts and sounds wired up.

> 📸 *Screenshot slot: the CheekyHUD welcome panel in-world with title, body text, close X and "Got it!" button -> save as assets/shots/17-ui-addons-panel.png*

---

## The UI API #2: events to RegisterEvent

Your code is dormant until an **event** fires. You subscribe a frame with `frame:RegisterEvent("NAME")`, then
handle them in an `OnEvent` script. The handler is called as `function(self, event, arg1, arg2, ...)` — the
extra args depend on the event. Here are the events you'll reach for most:

| Event | Fires when | Useful args / why |
|---|---|---|
| `ADDON_LOADED` | each addon's files finish loading | `arg1` = addon name. **The only safe moment to read your SavedVariables** — check `arg1 == "CheekyHUD"`. |
| `PLAYER_LOGIN` | once, after all addons + saved vars are ready | the standard "set everything up now" event |
| `PLAYER_ENTERING_WORLD` | first entry **and** every zone/instance change & after `/reload` | re-apply things that reset on zoning; fires more than once |
| `PLAYER_LOGOUT` | just before logout/quit | last chance to write to SavedVariables manually |
| `VARIABLES_LOADED` | after account variables are loaded | older catch-all; prefer `ADDON_LOADED` for your own data |
| `CHAT_MSG_SAY` / `_YELL` / `_WHISPER` / `_CHANNEL` / `_GUILD` / `_SYSTEM` | a chat line of that type arrives | `arg1` = the message text, `arg2` = sender; build chat filters/feeds |
| `UNIT_HEALTH` | a unit's health changes | `arg1` = unit id (`"player"`, `"target"`); drive a custom health bar |
| `UNIT_POWER` / `UNIT_MANA` | mana/rage/energy changes | custom power bars |
| `PLAYER_TARGET_CHANGED` | you change target | refresh a target-info panel |
| `PLAYER_LEVEL_UP` | you ding | `arg1` = new level; congrats popup |
| `PLAYER_DEAD` / `PLAYER_ALIVE` / `PLAYER_UNGHOST` | death/res state | show/hide a "release" helper |
| `PLAYER_REGEN_DISABLED` / `_ENABLED` | enter / leave combat | hide clutter in combat, show it after |
| `UNIT_SPELLCAST_START` / `_STOP` / `_SUCCEEDED` | casting events | a custom cast bar |
| `BAG_UPDATE` | inventory changes | refresh a bag/UI counter |
| `MERCHANT_SHOW` / `MERCHANT_CLOSED` | a vendor opens/closes | inject custom vendor UI |
| `QUEST_DETAIL` / `QUEST_COMPLETE` | quest dialog appears | auto-helpers |
| `UPDATE_MOUSEOVER_UNIT` | you hover a unit in the world | `"mouseover"` unit becomes valid; build mouseover tooltips/frames |
| `PARTY_MEMBERS_CHANGED` | party composition changes | **3.3.5 name** — the modern `GROUP_ROSTER_UPDATE` does **not** exist here. Use this for party frames. |
| `RAID_ROSTER_UPDATE` | raid composition changes | the raid counterpart in 3.3.5 (also pre-`GROUP_ROSTER_UPDATE`) |
| `UNIT_AURA` | a unit's buffs/debuffs change | `arg1` = unit; drive a custom buff/debuff display |
| `ZONE_CHANGED` / `ZONE_CHANGED_NEW_AREA` | you cross a zone/subzone | update a location label; cheaper than `PLAYER_ENTERING_WORLD` for zone text |
| `MODIFIER_STATE_CHANGED` | Shift/Ctrl/Alt pressed/released | `arg1` = key, `arg2` = 1/0; toggle alt-click behaviours |
| `CHAT_MSG_ADDON` | a hidden addon-to-addon message arrives | server→client comms via `SendAddonMessage`. **Args (3.3.5 order): `prefix, message, channel, sender`.** No prefix-registration call exists in 3.3.5 (see warning below). |

**Registering and routing them:**

```lua
local ev = CreateFrame("Frame")               -- a frame with no visuals, just a listener
ev:RegisterEvent("ADDON_LOADED")
ev:RegisterEvent("PLAYER_LOGIN")
ev:SetScript("OnEvent", function(self, event, arg1)
  if event == "ADDON_LOADED" and arg1 == "CheekyHUD" then
    -- safe to read CheekyHUD_DB here
  elseif event == "PLAYER_LOGIN" then
    -- build / show UI here
  end
end)
```

> ⚠️ **Order trap:** `ADDON_LOADED` for *your* addon fires before `PLAYER_LOGIN`, but you must check
> `arg1 == "YourAddon"` because it fires once for *every* addon. Reading SavedVariables before `ADDON_LOADED`
> gives you `nil` and silently resets the player's settings.

> 💡 To talk to the **server** from an addon, use `SendAddonMessage("PREFIX", "data", "WHISPER", UnitName("player"))`
> and have the server's [Eluna](#05-lua) listen on `RegisterPlayerEvent` for addon messages; replies come back
> as the `CHAT_MSG_ADDON` event. This is how a store/vote panel asks the server to act — but **the server must
> re-validate everything** ([Security](#33-security)).

**Addon-message rules that bite people on 3.3.5 specifically:**

- **No `RegisterAddonMessagePrefix`.** That whitelist API arrived in Cataclysm. On 3.3.5 you don't (and
  can't) register a prefix — `CHAT_MSG_ADDON` simply fires for **every** prefix, so your handler **must**
  check `prefix == "CHEEKY"` and ignore the rest, or you'll react to other addons' chatter.
- **255-byte hard cap per message** (prefix + body share the budget). Longer payloads are silently
  truncated. Chunk anything bigger yourself (`MOTD\1of3`, `MOTD\2of3`, …) and reassemble on receipt.
- **Channel choice:** for **server→one-player** use `"WHISPER"` with the player's own name; the engine routes
  it to that client. `"GUILD"`/`"PARTY"`/`"RAID"` broadcast to the group. There is no "to server only" channel
  — Eluna receives whatever the player sends.
- **Throttling.** The client rate-limits outgoing addon messages; a tight loop of `SendAddonMessage` gets
  dropped (the player even risks a disconnect for chat flooding). Send on demand, not in `OnUpdate`.
- **Prefix has no separator built in.** Pick a delimiter for your body (`:` or `\t`) and `strsplit` it on
  receipt; the *prefix* arg is matched literally, so keep it short and unique.

---

## The UI API #3: SetScript handlers

`SetScript("HandlerName", fn)` attaches behaviour to a widget. Each widget type supports a different set; the
ones you'll use everywhere:

| Handler | On which widgets | Fires when / signature |
|---|---|---|
| `OnEvent` | any frame with `RegisterEvent` | a registered game event fires — `function(self, event, ...)` |
| `OnUpdate` | any frame | **every rendered frame** (~30–60×/sec) — `function(self, elapsed)`; use for animation/throttled timers |
| `OnClick` | Button / CheckButton | the widget is clicked — `function(self, button, down)` (`button` = `"LeftButton"`…) |
| `OnEnter` / `OnLeave` | most widgets | mouse hovers in / out — drive `GameTooltip` |
| `OnShow` / `OnHide` | any frame | the frame becomes visible / hidden |
| `OnMouseDown` / `OnMouseUp` | any frame | raw mouse press/release |
| `OnDragStart` / `OnDragStop` | a `RegisterForDrag` frame | begin/end a drag — wire to `self.StartMoving` / `self.StopMovingOrSizing` |
| `OnTextChanged` / `OnEnterPressed` / `OnEscapePressed` | EditBox | text edited / Enter / Esc pressed |
| `OnValueChanged` | Slider / StatusBar | the value changed — `function(self, value)` |
| `OnLoad` | XML-declared frames | when the frame is created from XML — the XML equivalent of "run setup once"; Lua-created frames don't get this, you just run code after `CreateFrame` |
| `OnSizeChanged` | any frame | the frame was resized — `function(self, w, h)`; re-layout children |
| `OnReceiveDrag` | any frame | something dragged from the cursor is dropped on the frame — e.g. accept an item link into a slot |
| `PostClick` / `PreClick` | Button | runs after / before the secure `OnClick`; use `PostClick` to do insecure follow-up work in combat-safe templates |
| `OnKeyDown` / `OnKeyUp` | a frame with `EnableKeyboard(true)` | raw key capture — `arg1` = key name; a hotkey listener |
| `OnTabPressed` | EditBox | cycle focus between fields |
| `OnMouseWheel` | a frame with `EnableMouseWheel(true)` | `arg1` = +1/−1; scroll a ScrollFrame or change a value |

> 💡 **`OnUpdate` is a firehose.** It runs every frame whether or not anything changed. To make a "tick every
> 1 second" timer, accumulate `elapsed`:
> ```lua
> local acc = 0
> f:SetScript("OnUpdate", function(self, elapsed)
>   acc = acc + elapsed
>   if acc >= 1 then acc = 0; DoMyThing() end
> end)
> ```
> 3.3.5 has **no `C_Timer.After`** (that's a later API). Use this accumulator pattern, or the well-known
> `CreateFrame`+`OnUpdate` timer libraries, for delays. (Performance: see [Performance](#34-performance).)

> ⚠️ Never do heavy work directly inside `OnUpdate` (string building, full list rebuilds) — it runs dozens of
> times a second and will tank the player's framerate. Throttle with the accumulator and only rebuild when
> data actually changes.

---

## The UI API #4: slash commands

A slash command is two globals plus one table entry. Pick a unique **handle** (here `CHEEKY`), set one or
more `SLASH_<HANDLE><n>` triggers, then put the function in `SlashCmdList["<HANDLE>"]`:

```lua
SLASH_CHEEKY1 = "/cheeky"
SLASH_CHEEKY2 = "/cb"                 -- optional alias
SlashCmdList["CHEEKY"] = function(msg)
  -- 'msg' is everything the player typed after the command (already split off)
  if msg == "off" then ... else print("...") end
end
```

- The handle in `SLASH_CHEEKY1` and `SlashCmdList["CHEEKY"]` **must match**.
- `msg` is the rest of the line; trim/lowercase it and branch on sub-commands (`on` / `off` / `show`).
- `print(...)` writes to the default chat frame; use `|cAARRGGBB...|r` colour codes to brand output.

> ⚠️ Don't collide with an existing command. Check that `/cheeky` isn't already taken (by Blizzard or another
> addon) — pick a distinctive prefix tied to your server.

---

## The UI API #5: SavedVariables (persistence)

To remember a setting between sessions, you (1) name a global in the `.toc` and (2) only touch it after
`ADDON_LOADED`. The client writes it to disk on logout/`/reload` and restores it next time.

- **Declare:** `## SavedVariables: CheekyHUD_DB` (account-wide) or `## SavedVariablesPerCharacter: ...`.
- **Where it's stored:** `WTF\Account\<ACCOUNT>\SavedVariables\CheekyHUD.lua` — a literal Lua table dumped to
  disk. (Per-character ones live under that account's `<Realm>\<Character>\` folder.)
- **Lifecycle:** the file is **read** into your global before `ADDON_LOADED`; it is **written** only on
  logout or `/reload`. So changes made mid-session aren't on disk until you log out cleanly.
- **Pattern:** seed defaults on `ADDON_LOADED`, then read/write the table freely.

```lua
if event == "ADDON_LOADED" and arg1 == "CheekyHUD" then
  CheekyHUD_DB = CheekyHUD_DB or {}                       -- first-ever run: empty table
  if CheekyHUD_DB.showWelcome == nil then
    CheekyHUD_DB.showWelcome = true                       -- default
  end
end
```

> ⚠️ A mid-session crash loses changes that weren't yet written. For critical data, also write on
> `PLAYER_LOGOUT`. And remember: this file is **on the player's PC and editable** — never store anything the
> server should trust.

---

## Putting it together — a complete addon

This is the full worked example: a draggable welcome panel shown once per login, a remembered "show/hide"
setting via SavedVariables, a `/cheeky` command with sub-commands, and a hover tooltip. Drop both files in
`Interface\AddOns\CheekyHUD\` and `/reload`.

⬇ [CheekyHUD.toc](files/17-ui-addons-CheekyHUD.toc) · [CheekyHUD.lua](files/17-ui-addons-CheekyHUD.lua)

**`CheekyHUD.toc`**
```
## Interface: 30300
## Title: Cheeky HUD
## Notes: Custom server welcome panel + /cheeky help command.
## Author: YourName
## Version: 1.0.0
## SavedVariables: CheekyHUD_DB

CheekyHUD.lua
```

**`CheekyHUD.lua`** (abridged — the download is fully commented)
```lua
local ADDON = "CheekyHUD"

-- 1. the panel
local panel = CreateFrame("Frame", "CheekyWelcome", UIParent)
panel:SetSize(340, 150)
panel:SetPoint("TOP", UIParent, "TOP", 0, -120)
panel:SetBackdrop({
  bgFile   = "Interface\\DialogFrame\\UI-DialogBox-Background",
  edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
  tile = true, tileSize = 16, edgeSize = 16,
  insets = { left = 4, right = 4, top = 4, bottom = 4 },
})
panel:SetMovable(true); panel:EnableMouse(true); panel:RegisterForDrag("LeftButton")
panel:SetScript("OnDragStart", panel.StartMoving)
panel:SetScript("OnDragStop",  panel.StopMovingOrSizing)
panel:Hide()

local title = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
title:SetPoint("TOP", 0, -16)
title:SetText("|cfff43438Welcome to Cheeky Bugger!|r")

local close = CreateFrame("Button", nil, panel, "UIPanelCloseButton")
close:SetPoint("TOPRIGHT", -4, -4)

-- 2. + 3. saved setting + events
local function ApplyDefaults()
  CheekyHUD_DB = CheekyHUD_DB or {}
  if CheekyHUD_DB.showWelcome == nil then CheekyHUD_DB.showWelcome = true end
end
local ev = CreateFrame("Frame")
ev:RegisterEvent("ADDON_LOADED"); ev:RegisterEvent("PLAYER_LOGIN")
ev:SetScript("OnEvent", function(self, event, arg1)
  if event == "ADDON_LOADED" and arg1 == ADDON then ApplyDefaults()
  elseif event == "PLAYER_LOGIN" and CheekyHUD_DB.showWelcome then panel:Show() end
end)

-- 4. slash command
SLASH_CHEEKY1 = "/cheeky"
SlashCmdList["CHEEKY"] = function(msg)
  msg = (msg or ""):lower()
  if msg == "off" then CheekyHUD_DB.showWelcome = false; print("|cfff43438[Cheeky]|r off")
  elseif msg == "on" then CheekyHUD_DB.showWelcome = true; print("|cfff43438[Cheeky]|r on")
  elseif msg == "show" then panel:Show()
  else print("|cfff43438[Cheeky]|r /cheeky on | off | show  -  wow.cheekybugger.net") end
end
```

**Verify it:**
1. Files in `Interface\AddOns\CheekyHUD\`, both named correctly. Log in → enable on the AddOns screen.
2. Enter world → the panel appears at the top. Drag it; click the X.
3. Type `/cheeky` → help prints in chat. `/cheeky off` → log out and back in → panel no longer shows.
4. Check `WTF\Account\<ACC>\SavedVariables\CheekyHUD.lua` exists and contains `showWelcome = false`.
5. If nothing appears: check the [debugging](#19-debugging) steps below.

> 📸 *Screenshot slot: the saved-variables file open in a text editor showing CheekyHUD_DB = { showWelcome = false } -> save as assets/shots/17-ui-addons-savedvars.png*

---

## End-to-end worked example: a server-driven Message of the Day

The addon above is client-only. The most-requested *real* feature crosses the boundary: a **MOTD whose text
lives on the server**, so you can change it any time without re-shipping the addon. This walks the full loop —
addon → engine → Eluna → engine → addon — in order, with the exact files and the expected in-game result. It
proves the golden rule: **the addon only requests and displays; the server decides.**

⬇ [CheekyMOTD.toc](files/17-ui-addons-CheekyMOTD.toc) · [CheekyMOTD.lua](files/17-ui-addons-CheekyMOTD.lua) ·
[motd-eluna.lua (server)](files/17-ui-addons-motd-eluna.lua)

**Step 1 — Client addon.** Create `Interface\AddOns\CheekyMOTD\` with these two files.

`CheekyMOTD.toc`:
```
## Interface: 30300
## Title: |cfff43438Cheeky|r MOTD
## Notes: Shows a server-driven Message of the Day.
## Author: YourName
## Version: 1.0.0

CheekyMOTD.lua
```

`CheekyMOTD.lua` (key parts — the download is fully commented):
```lua
local PREFIX = "CHEEKY_MOTD"

local function RequestMOTD()
  SendAddonMessage(PREFIX, "get", "WHISPER", UnitName("player"))  -- ask the server
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:RegisterEvent("CHAT_MSG_ADDON")
ev:SetScript("OnEvent", function(self, event, arg1, arg2)
  if event == "PLAYER_LOGIN" then
    RequestMOTD()
  elseif event == "CHAT_MSG_ADDON" then
    local prefix, message = arg1, arg2      -- 3.3.5 order: prefix, message, channel, sender
    if prefix ~= PREFIX then return end     -- ignore other addons' traffic — no prefix whitelist on 3.3.5
    CheekyMOTDFrame_Body:SetText(message)   -- show whatever the server sent
    CheekyMOTDFrame:Show()
  end
end)
```

**Step 2 — Server Eluna script.** Put `motd-eluna.lua` in your core's **`lua_scripts/`** folder:
```lua
local PREFIX = "CHEEKY_MOTD"
local function GetMOTD()
  return "Welcome to Cheeky Bugger! Double XP this weekend. Vote at wow.cheekybugger.net"
end
-- event 30 = PLAYER_EVENT_ON_ADDON_MESSAGE; sig: (event, sender, type, prefix, msg, target)
RegisterPlayerEvent(30, function(event, sender, msgType, prefix, msg, target)
  if prefix ~= PREFIX or msg ~= "get" then return end   -- only our request
  sender:SendAddonMessage(PREFIX, GetMOTD(), 7, sender)  -- 7 = WHISPER; reply to this player only
end)
```

**Step 3 — Load the server script.** Eluna does **not** auto-reload Lua on most builds. Either restart
`worldserver`, or if your core has it, run the GM command **`.reload eluna`** in the server console / in-game.
(Confirm the file path: AzerothCore and TrinityCore both default to `lua_scripts/`, configurable via the
`Eluna.ScriptPath` line in `mod-eluna` / Eluna config — see [Eluna](#05-lua).)

**Step 4 — Run it.** Log in. Sequence you should observe:
1. `PLAYER_LOGIN` fires → addon whispers `CHEEKY_MOTD / "get"` to itself.
2. The engine delivers it to the server; Eluna's `RegisterPlayerEvent(30, …)` fires with `prefix="CHEEKY_MOTD"`, `msg="get"`.
3. Eluna whispers back `CHEEKY_MOTD / "<the MOTD text>"`.
4. `CHAT_MSG_ADDON` fires on the client → the panel shows the server's text.

**Expected in-game result:** a "Server News" panel appears at the top of the screen a beat after login,
reading *"Welcome to Cheeky Bugger! Double XP this weekend…"* Type `/motd` to re-open it. Now edit the
`GetMOTD()` string on the server, `.reload eluna`, and `/motd` again — **the text changes with no client
update.** That is the whole point.

**Prove the trust boundary:** open `CheekyMOTD.lua` and change the request, or even hard-code a fake MOTD in
the addon — the server still only sends *its* text on the next `get`, and any privileged action (a real
store/vote) would be re-checked in `GetMOTD()`'s place. The client cannot make the server lie. See
[Security](#33-security).

> ⚠️ **If you get nothing back:** the prefix must match **byte-for-byte** on both sides (`CHEEKY_MOTD`), the
> Eluna script must actually be loaded (watch the worldserver console for Lua errors at startup), and
> `scriptErrors` must be on client-side so you'd see an addon typo. See the troubleshooting table below.

> 📸 *Screenshot slot: the "Server News" MOTD panel showing server-sent text in-world -> save as assets/shots/17-ui-addons-motd.png*

---

## Shipping it to players

Two routes — pick per addon (you can mix):

| Route | How | Best for |
|---|---|---|
| **Loose addon** | zip the `CheekyHUD\` folder; the player drops it in `Interface\AddOns\`. Better: your **launcher pushes it** via the manifest ([Packaging](#18-packaging)) straight into their AddOns folder, no manual step. | optional addons players can toggle/disable; tools; anything you might update often |
| **Baked into the MPQ** | place it at `Interface\AddOns\CheekyHUD\...` **inside `patch-MOD.MPQ`**. The client also loads addons from MPQ. | "always-on" server UI nobody can disable (mandatory branding, an anti-cheat helper UI) |

In the ModKit, lay the addon at `20-source/client/Interface/AddOns/CheekyHUD/...` and `build.ps1` packs it
into the patch MPQ for you. See the build pipeline in [Packaging](#18-packaging).

> 💡 Loose addons appear on the AddOns list and can be turned off; MPQ-baked addons are loaded by the engine
> and are far harder for a casual player to remove — choose based on whether the player *should* be able to
> disable it.

---

## Reskinning the DEFAULT UI (no addon needed)

Want new action-bar art, a custom login screen, restyled unit frames or tooltips? Those aren't addons —
they're **textures** the client already loads from `Interface\...`. Override them by shipping a `.blp` at the
**same virtual path** in your patch MPQ; your art wins. (Full BLP export + MPQ packing is in
[Textures](#02-texture).)

⬇ [Full default-UI reskin path reference](files/17-ui-addons-reskin-paths.txt)

| Path (inside the client's `Interface\`) | Skins |
|---|---|
| `Glues\MainMenu\*` | the **login screen** art / logo (the first thing players ever see) |
| `Glues\LoadingScreens\*` | the loading screens between zones |
| `Glues\CharacterCreate\*` | the character-creation backdrop/frames |
| `TargetingFrame\UI-TargetingFrame*` | the **target** unit portrait frame |
| `PlayerFrame\UI-PlayerFrame*` | your own portrait frame |
| `Buttons\UI-Quickslot*` | the **action-bar** slot art |
| `Buttons\UI-Panel-Button-*` | the gold-bordered dialog buttons |
| `Tooltips\UI-Tooltip-Background` / `UI-Tooltip-Border` | **tooltip** fill and border |
| `Minimap\MiniMap-TrackingBorder` | the round **minimap** ring |
| `Minimap\UI-Minimap-Background` | the minimap backdrop |
| `DialogFrame\UI-DialogBox-Background` / `-Border` | the parchment dialog (also used by addon `SetBackdrop`) |
| `CHATFRAME\ChatFrameBackground` | the chat window backdrop |
| `Icons\INV_*` / `Spellbook\*` | item and spell **icons** (override one icon by matching its exact name) |
| `WorldStateFrame\*` | the top-center battleground/objective banners |
| `Fonts\FRIZQT__.TTF` (a `Fonts\` `.ttf`, not under `Interface\`) | the **default UI font** — drop a replacement `.ttf` at the same path in the MPQ to reskin all text |
| `CharacterFrame\UI-Character*` | the player paperdoll/character sheet frame |
| `Common\*` (e.g. `Common\Indicator-*`) | shared widget chrome reused across many frames |

**Rules that make it work:** match the original's **dimensions** (power-of-two) and **alpha channel**, or the
UI stretches/garbles. Extract the original first (MPQ Editor / CASCExplorer) to learn its size, edit, export
back to BLP2/DXT, then place at the identical path under `patch-MOD.MPQ\Interface\...`.

> 💡 Editing `Glues\MainMenu` + `Glues\LoadingScreens` is the highest-impact, lowest-effort change: the very
> first screen and every zone load instantly say "this is *our* server."

> 📸 *Screenshot slot: a reskinned login screen with the server logo replacing Blizzard's -> save as assets/shots/17-ui-addons-loginreskin.png*

---

## Tools

| Tool | Use |
|---|---|
| A code editor (VS Code, Notepad++) | write `.toc` / `.lua` / `.xml` with real extension control + Lua syntax highlighting |
| **`/reload`** (in-game) | re-run all addon Lua without logging out — your main iteration loop |
| **`/console scriptErrors 1`** or the **!BugGrabber + BugSack** addons | surface Lua errors instead of failing silently |
| **`/framestack`** (the BlizzardDebugTools / DevTools) | hover any frame to learn its name/anchors — invaluable for placement & reskins |
| **`/dump expr`** and **`/run code`** | inspect values / run one-off Lua in-game |
| **MPQ Editor** (Ladik's) / **CASCExplorer** | extract default `Interface\` textures to reskin; pack baked addons |
| **WoWpedia / WoW UI source (WotLK)** | reference for every widget, event and method; read Blizzard's own `FrameXML` |
| A known WotLK addon (e.g. an old DBM/Recount) | a real-world example to learn structure from |

---

## Things to try
- **A "rules accepted" gate** — a `ScrollFrame` of server rules with an "I Accept" `Button` that, once
  clicked, stores `accepted = true` in SavedVariables and never shows again.
- **A custom cast bar** — a `StatusBar` driven by `UNIT_SPELLCAST_START`/`_STOP`, with an `OnUpdate` filling
  it by `elapsed`.
- **A vote/store request button** that `SendAddonMessage`s the server; have [Eluna](#05-lua) validate and act,
  then reply — proving the addon only *requests*, the server *decides*.
- **A minimap button** that toggles your panel (the classic "round icon by the minimap").
- **A welcome MOTD pulled from the server** — Eluna sends the message of the day on login via an addon
  message; the addon just displays it, so you can change it without re-shipping the addon.
- **A reskin pass** — swap the login screen and loading screens to your server's art (no Lua at all).

---

## Troubleshooting — if it didn't work

| Symptom | Likely cause | Fix |
|---|---|---|
| Addon never appears in the AddOns list | folder/`.toc`/`## Title` handle mismatch, or the file is `CheekyHUD.toc.txt` | Make folder name = `.toc` filename. Enable "show file extensions" in Explorer and rename so it's truly `.toc`. Restart the client (the list is only scanned at launch, not on `/reload`). |
| Listed but shows red **"Out of Date"** and won't load | `## Interface:` missing, wrong, or formatted (`3.3.5`, `v30300`) | Set exactly `## Interface: 30300`. As a one-off, tick **"Load out of date AddOns"** at the AddOns screen. MPQ-baked addons ignore this flag. |
| Listed, enabled, but the panel/code never runs | a Lua error during load aborted the file; or you built UI before `PLAYER_LOGIN` | Run `/console scriptErrors 1` (or install BugSack) and `/reload` — read the error and line number. Build/show UI inside `PLAYER_LOGIN`, not at file top before frames exist. |
| `attempt to call method 'SetText' (a nil value)` | called a FontString/Texture method on the **Frame** instead of the child object | Keep the return of `:CreateFontString` / `:CreateTexture` and call `SetText`/`SetTexture` on *that* handle. |
| `attempt to index global '…' (a nil value)` reading SavedVariables | read the saved table before `ADDON_LOADED` (it was still `nil`) | Only touch saved globals after `ADDON_LOADED` with `arg1 == "<YourAddon>"`; seed `DB = DB or {}` there. |
| SavedVariables reset every login | the addon name in `## SavedVariables:` doesn't match the global you write, or the client crashed before logout (file only writes on clean logout/`/reload`) | Make the `## SavedVariables` name identical to the global. Test by logging out cleanly, not by killing the client; for critical data also write on `PLAYER_LOGOUT`. |
| Slash command does nothing | handle mismatch between `SLASH_X1` and `SlashCmdList["X"]`, or it collides with an existing command | Make both handles identical and unique; pick a server-specific prefix; check the command isn't already taken. |
| `/reload` shows old code | you edited a different copy, edited the MPQ-baked one, or added a *new file* not yet in the `.toc` | Confirm you're editing the loose `Interface\AddOns\…` copy (MPQ wins over loose if both exist — see gotchas); `/reload` re-runs listed files but a *new* file needs a `.toc` line + full restart. |
| Addon message round-trip returns nothing (MOTD blank) | prefix mismatch, Eluna script not loaded, or you registered the wrong Eluna event id | Prefix must match byte-for-byte both sides; watch the worldserver console for the script loading without errors; addon-message player event is **id 30**; restart worldserver or `.reload eluna`. |
| Addon message arrives but you react to garbage | you didn't filter the prefix (3.3.5 has no prefix whitelist, so `CHAT_MSG_ADDON` fires for *every* addon) | `if prefix ~= "YOURPREFIX" then return end` as the first line of the handler. |
| Reskinned texture is stretched, garbled, or invisible | wrong dimensions (not power-of-two), missing/incorrect alpha channel, or wrong virtual path | Extract the original to learn exact size; match power-of-two dimensions + alpha; export to BLP2/DXT; place at the **identical** `Interface\…` path inside the patch MPQ. |
| Reskin/MPQ addon not picked up at all | the patch MPQ isn't in the load chain, or a higher-priority MPQ overrides it | Name it so it sorts late (e.g. `patch-Z.MPQ` / `patch-MOD.MPQ`); later patch letters/names win. Confirm the Data folder load order ([Packaging](#18-packaging)). |
| Frame appears but clicks fall through to the world | `EnableMouse(true)` not set on the frame | Call `:EnableMouse(true)` (Buttons get it implicitly; plain Frames don't). |
| `/reload` works for you but players "don't have the addon" | you shipped loose and they didn't enable it / didn't install it | Push it via the launcher into `Interface\AddOns\`, or bake it into the MPQ so it's always-on ([Packaging](#18-packaging)). |

---

## Common mistakes & gotchas

- **`.toc` saved as `.toc.txt`.** The single most common "it doesn't show up." Turn on file-extension display.
- **Three names must match:** folder, `.toc` filename, and the addon's internal name (used by `ADDON_LOADED`'s
  `arg1` and `GetAddOnMetadata`). The `## Title` can be decorated; the *handle* cannot.
- **`/reload` vs full restart.** `/reload` re-runs Lua and is your fast loop — but it does **not** re-scan the
  AddOns folder. Adding/renaming files, editing the `.toc`, or installing a brand-new addon needs a **full
  client restart**. (Server Eluna is a third thing: it needs a worldserver restart or `.reload eluna`.)
- **Reading SavedVariables too early.** They're `nil` until `ADDON_LOADED` for *your* addon. Reading at file
  top silently wipes the player's settings.
- **Calling child methods on a Frame.** `SetText`/`SetTexture`/`SetValue` belong to FontString/Texture/
  StatusBar, not the Frame. Keep the child handle.
- **`OnUpdate` as a firehose.** It runs every frame; never build strings or rebuild lists in it. Use the
  `elapsed` accumulator. **There is no `C_Timer.After` on 3.3.5** — that's a Cataclysm+ API.
- **Modern event/API names that don't exist on 3.3.5:** `GROUP_ROSTER_UPDATE` (use `PARTY_MEMBERS_CHANGED` /
  `RAID_ROSTER_UPDATE`), `C_Timer`, `RegisterAddonMessagePrefix`, `C_AddOns.*`, `hooksecurefunc` exists but
  many secure-frame restrictions are looser. Copy code from a WotLK addon, not a modern one.
- **No prefix whitelist for addon messages.** `CHAT_MSG_ADDON` fires for *every* prefix on 3.3.5; you must
  filter `prefix == "YOURS"` yourself or you'll act on other addons' traffic.
- **255-byte addon-message cap.** Longer payloads truncate silently. Chunk and reassemble.
- **Trusting the client.** An addon can be edited by anyone. Never let it *decide* gold/items/rewards — it
  only *requests*; the server re-validates ([Security](#33-security)). This is the same line as the Eluna
  warning at the top of the lesson, and the #1 way custom stores get exploited.
- **MPQ overrides loose files.** If the same addon exists both baked in the MPQ and loose in `AddOns\`, the
  MPQ copy generally wins — you'll edit the loose one and see no change. Pick one shipping route per addon.
- **Reskin dimensions/alpha.** A texture override must match the original's power-of-two size and alpha or the
  UI stretches/garbles. Always extract the original first to learn its exact size.
- **`## Interface: 30300` is a bare number.** No `v`, no dots, no quotes, or it reads as build 0.

---

## FAQ

**Q: Do I need to recompile the core or run any SQL to add an addon?**
No. A pure client addon is just files in `Interface\AddOns\` — no SQL, no compile, no DBC. The *only* time the
server is involved is if the addon talks to it via addon messages, and even then you write an **Eluna Lua
script** (no recompile) — see the MOTD example. Recompiling is only for C++ server modules ([Eluna](#05-lua)
is the no-compile path).

**Q: How do I force every player to have my UI, with no way to disable it?**
Bake the addon into your patch MPQ at `Interface\AddOns\<Name>\…`. The engine loads MPQ addons and they don't
appear on the toggleable AddOns list, so a casual player can't disable them. Loose addons (zipped or launcher-
pushed) *can* be toggled off — use those for optional tools. See [Packaging](#18-packaging).

**Q: Why does my saved setting reset even though I called `/reload`?**
SavedVariables are written to disk only on a **clean logout or `/reload`**, and read back only at the next
`ADDON_LOADED`. If the client crashed, or you read the table before `ADDON_LOADED`, the change is lost. Also
confirm the `## SavedVariables:` name exactly matches the global you assign.

**Q: I copied addon code from a current addon and it errors immediately. Why?**
It almost certainly uses post-WotLK APIs: `C_Timer.After`, `GROUP_ROSTER_UPDATE`, `C_AddOns`,
`RegisterAddonMessagePrefix`, the modern `EditMode`, etc. — none exist on 3.3.5 (build 30300). Use the
WotLK-era equivalents in this lesson's tables, or start from a known 3.3.5 addon (old DBM/Recount).

**Q: Can an addon give a player gold, items, or teleport them directly?**
No — and you must not design it to. The client can't change server state on its own; it can only *ask* the
server (via `SendAddonMessage`) and the server decides. Any addon that "gives" rewards client-side is either
a display illusion or a security hole. The server re-validates every request ([Security](#33-security)).

**Q: How do I change a frame's font, colour, or background image without a designer?**
Reuse Blizzard's assets: pass templates to `CreateFrame` (`"UIPanelButtonTemplate"`, `"InputBoxTemplate"`),
use `SetBackdrop` with the built-in `Interface\DialogFrame\…` art, set fonts with
`fs:SetFont("Fonts\\FRIZQT__.TTF", 14, "OUTLINE")`, and colour text with `\|cAARRGGBB…\|r` codes or
`fs:SetTextColor`. Use `/framestack` to discover any existing frame's name and anchors.

**Q: My addon works for me but players say it's "out of date" and grey.**
Your `## Interface:` line is wrong or they're on a slightly different build flag. Set it to exactly `30300` and
tell players to tick "Load out of date AddOns" once, or bake the addon into the MPQ where that flag is ignored.

**Q: Does the core (AzerothCore vs TrinityCore) change anything about addons?**
Not for the client side — it's the player's WoW client, identical on both. The only crossover is the **Eluna**
addon-message hook, which is the same engine on both cores (`RegisterPlayerEvent(30, …)`). See the section
below.

---

## AddOn troubleshooting checklist
- [ ] Folder, `.toc` filename, and `## Title` handle all consistent; folder is under `Interface\AddOns\`
- [ ] `.toc` is really `.toc` (not `.toc.txt`); `## Interface: 30300` present
- [ ] Files listed in the `.toc` in correct order (deps first, entry point last)
- [ ] Addon is **enabled** on the character-select AddOns screen ("Load out of date" ticked if needed)
- [ ] SavedVariables read **only** after `ADDON_LOADED` with `arg1 == "<YourAddon>"`; defaults seeded
- [ ] Slash handle matches in `SLASH_X1` and `SlashCmdList["X"]`; not colliding with existing commands
- [ ] No heavy work inside `OnUpdate`; timers use the `elapsed` accumulator (no `C_Timer` in 3.3.5)
- [ ] Lua errors visible (`/console scriptErrors 1` or BugSack) while developing
- [ ] Shipping path chosen: loose via launcher ([#18-packaging](#18-packaging)) **or** baked in `patch-MOD.MPQ`
- [ ] Reskin textures match original **dimensions + alpha**, placed at the identical `Interface\` path

---

## AzerothCore vs TrinityCore

The client UI API is **identical** on both — it's the player's WoW client, not the server core, so addons
and reskins behave the same regardless of which core you run. The only crossover is **server↔addon comms**,
and even there the differences are about *plumbing*, not behaviour:

| Concern | AzerothCore | TrinityCore |
|---|---|---|
| Eluna engine | shipped as the **`mod-eluna`** module you add to `modules/` and rebuild once | built in via the **`LuaEngine`** in core (or the Eluna submodule), depending on branch |
| Script folder | `lua_scripts/` (set by `Eluna.ScriptPath` in `mod_LUA_engine.conf` / worldserver config) | `lua_scripts/` (set by `Eluna.ScriptPath` in `worldserver.conf`) — same default name |
| Addon-message hook | `RegisterPlayerEvent(30, fn)` — **event id 30** = `PLAYER_EVENT_ON_ADDON_MESSAGE` | identical: same Eluna API, same event id 30, same `sender:SendAddonMessage(prefix, msg, type, target)` |
| Reload Lua without restart | `.reload eluna` (GM command) if enabled, else restart worldserver | `.reload eluna` likewise; otherwise restart worldserver |
| Whisper channel constant | `7` in `SendAddonMessage(prefix, msg, 7, target)` | `7` — same `ChatMsg` enum (WHISPER) |

So the **same `motd-eluna.lua` from the worked example runs unchanged on both cores** — you only differ in how
you *installed* Eluna (an AzerothCore module rebuild vs TrinityCore's bundled engine). As always the server
side must re-validate every request ([Security](#33-security)); the core you pick doesn't change that, and the
client addon never changes at all. For the Eluna install/setup specifics see [Scripting with Eluna](#05-lua),
and for getting the finished addon to players see [Packaging & Distribution](#18-packaging) and the texture
pipeline in [Textures & BLP](#02-texture).

---

## ✅ You learned
- An **AddOn** is client-side Lua/XML in `Interface\AddOns\<Name>\` — a *different world* from Eluna, and
  **never trusted** by the server.
- The addon folder layout and **every `.toc` directive** (`## Interface 30300`, Title, Notes, Author,
  Version, SavedVariables(+PerCharacter), Dependencies/OptionalDeps, LoadOnDemand/LoadWith, DefaultState, and
  the file-load order).
- The 3.3.5 **UI API**: `CreateFrame` and the full **widget table**, the **events** worth registering, the
  **SetScript handlers** (with the `OnUpdate` accumulator since 3.3.5 has no `C_Timer`), **slash commands**,
  and **SavedVariables** persistence and its lifecycle.
- A **complete working addon** (welcome panel + saved setting + slash command + tooltip) with steps to verify.
- **Two shipping routes** (loose via the launcher vs baked into the MPQ) and how to **reskin the default UI**
  by overriding textures at the right `Interface\` paths.

Next: [Packaging & Distribution](#18-packaging) — get all of this to your players automatically.
