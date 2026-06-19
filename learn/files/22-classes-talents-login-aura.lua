--[[ ==================================================================
  EXAMPLE - Class-wide passive granted on LOGIN via Eluna.

  Some "class re-theme" effects are easiest to deliver as an aura the
  server re-applies every time a character of that class logs in - no DBC
  edit, no spellbook entry, works on EXISTING characters instantly. This is
  the practical way to make "all Warlocks are now Necromancers with a
  permanent shadow aura" or "all Shamans passively regen faster".

  WHERE IT RUNS:  the worldserver, via Eluna (Lua engine - Lesson 05).
  WHERE TO PUT IT:
      AzerothCore : modules/mod-eluna/lua_scripts/   (or your lua dir)
      TrinityCore : lua_scripts/    (path set in your *.conf)
  HOW TO APPLY:   drop the file in, then in the worldserver console:
                      reload eluna
                  (no restart). Log a character out and back in to test.

  CLASS IDS: 1 Warrior 2 Paladin 3 Hunter 4 Rogue 5 Priest 6 DeathKnight
             7 Shaman 8 Mage 9 Warlock 11 Druid
  Player API: GetClass(), HasAura(id), AddAura(id, unit), CastSpell(...),
              LearnSpell(id), SendBroadcastMessage(text)
================================================================== ]]--

-- The passive aura spell ids to apply per class. Use real or custom spell
-- ids (custom ones can live in spell_dbc - Lesson 09). 0/none = skip.
local CLASS_PASSIVE = {
  [9]  = 800800,   -- Warlock -> "Necromancer" permanent shadow passive (custom)
  [7]  = 800801,   -- Shaman  -> faster regen passive (custom)
  -- [1] = 23582,  -- example: give Warriors a real existing buff
}

-- Spells to LEARN once (added to the spellbook permanently) per class.
-- Unlike auras, these persist; we guard with HasSpell so we only teach once.
local CLASS_LEARN = {
  [9]  = { 800810 },  -- Warlock learns a custom "Raise Dead" style ability
}

local function OnLogin(event, player)
  local class = player:GetClass()

  -- 1) Re-apply the class passive aura (auras drop on logout, so re-add).
  local auraId = CLASS_PASSIVE[class]
  if auraId and not player:HasAura(auraId) then
    player:AddAura(auraId, player)
  end

  -- 2) Teach class abilities once (persists - guard against re-teaching).
  local learnList = CLASS_LEARN[class]
  if learnList then
    for _, spellId in ipairs(learnList) do
      if not player:HasSpell(spellId) then
        player:LearnSpell(spellId)
        player:SendBroadcastMessage("You have learned a new class ability!")
      end
    end
  end
end

-- Event 3 = PLAYER_EVENT_ON_LOGIN
RegisterPlayerEvent(3, OnLogin)

--[[ ------------------------------------------------------------------
  VERIFY
    1) reload eluna   (worldserver console)
    2) Log a Warlock out and back in.
    3) Confirm the aura is present (.aura list, or look at the buff bar) and
       the learned ability is in the spellbook.
    4) Confirm a DIFFERENT class logging in does NOT get it.

  NOTES / GOTCHAS
    * Auras added this way disappear on logout - that is WHY we re-add on
      every login. For a TRULY permanent passive that shows in the spellbook,
      make it a passive spell and LearnSpell it instead (like CLASS_LEARN).
    * If the spell id does not exist on the server, AddAura/LearnSpell silently
      do nothing - create the spell first (Lesson 09).
    * Heavy logic in ON_LOGIN runs for every player - keep it light.
------------------------------------------------------------------ ]]--
