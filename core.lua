--[[ Stash --------------------------------------------------------------------

  Remembers what is in your bank (and guild bank, where the client has one) so
  you can look at it from anywhere.

  The contents are replayed through Blizzard's own BankFrame rather than a
  custom window. That is done by wrapping the container and inventory API: while
  the offline view is up, GetContainerItemInfo and friends answer from the cache
  for bank containers. Blizzard's frame reads those functions, so it renders the
  cache without knowing anything about this addon - and so does any other bag
  addon that asks the same questions.

  Files
    core.lua       saved variables, shared helpers, slash commands
    cache.lua      captures the bank when it is opened, changed and closed
    shim.lua       the container/inventory API wrappers
    viewer.lua     turns the offline view on and off, drives BankFrame
    guildbank.lua  the same for the guild bank, if this client has one
    minimap.lua    the button

-----------------------------------------------------------------------------]]

Stash = {}

local pairs, ipairs = pairs, ipairs
local getn, sort = table.getn, table.sort

Stash.version = "1.0.0"

-- Containers that make up the bank. -1 is the bank window itself, 5 to 10 are
-- the six purchasable bank bags.
Stash.BANK_CONTAINER = -1
Stash.FIRST_BANK_BAG = 5
Stash.LAST_BANK_BAG = 10

Stash.bankbags = { [-1] = true, [5] = true, [6] = true, [7] = true, [8] = true, [9] = true, [10] = true }

-- --------------------------------------------------------------------------
-- saved variables
-- --------------------------------------------------------------------------

local DBVERSION = 1

function Stash:InitDB()
  if not StashDB or StashDB.version ~= DBVERSION then
    StashDB = { version = DBVERSION, realms = {} }
  end

  local realm = GetRealmName()
  StashDB.realms[realm] = StashDB.realms[realm] or { chars = {}, guilds = {} }

  local player = UnitName("player")
  local chars = StashDB.realms[realm].chars
  if not chars[player] then
    chars[player] = { containers = {} }
  end

  local _, class = UnitClass("player")
  chars[player].class = class

  return chars[player]
end

function Stash:GetRealm()
  local realm = GetRealmName()
  return StashDB and StashDB.realms and StashDB.realms[realm]
end

-- The cache entry for a character, defaulting to the one that is logged in.
function Stash:GetChar(name)
  local realm = Stash:GetRealm()
  if not realm then
    return nil
  end
  return realm.chars[name or UnitName("player")]
end

function Stash:GetCharNames()
  local names = {}
  local realm = Stash:GetRealm()

  if realm then
    for name in pairs(realm.chars) do
      names[getn(names) + 1] = name
    end
    sort(names)
  end

  return names
end

-- --------------------------------------------------------------------------
-- output
-- --------------------------------------------------------------------------

function Stash:Print(msg)
  DEFAULT_CHAT_FRAME:AddMessage("|cffffcc00Stash|r: " .. msg)
end

function Stash:Error(msg)
  DEFAULT_CHAT_FRAME:AddMessage("|cffffcc00Stash|r: |cffff5555" .. msg .. "|r")
end

-- --------------------------------------------------------------------------
-- helpers
-- --------------------------------------------------------------------------

-- true while the player is standing at a real bank
function Stash:AtBank()
  return Stash.atbank and true or nil
end

-- The cached container record for a bank bag, or nil when nothing is stored.
function Stash:GetContainer(bag, name)
  local char = Stash:GetChar(name or Stash.viewing)
  if not char or not char.containers then
    return nil
  end
  return char.containers[bag]
end

function Stash:CountItems(name)
  local char = Stash:GetChar(name)
  if not char or not char.containers then
    return 0, 0
  end

  local items, slots = 0, 0
  for _, container in pairs(char.containers) do
    slots = slots + (container.size or 0)
    for _ in pairs(container.items or {}) do
      items = items + 1
    end
  end

  return items, slots
end

-- --------------------------------------------------------------------------
-- slash commands
-- --------------------------------------------------------------------------

SLASH_STASH1 = "/stash"
SlashCmdList["STASH"] = function(msg)
  msg = string.lower(msg or "")
  local _, _, cmd, rest = string.find(msg, "^(%a*)%s*(.*)$")

  if cmd == "" or cmd == "bank" then
    Stash:ShowBank(rest ~= "" and rest or nil)
  elseif cmd == "guild" then
    Stash:ShowGuildBank()
  elseif cmd == "list" then
    local names = Stash:GetCharNames()
    if getn(names) == 0 then
      Stash:Print("nothing cached yet - visit a bank once.")
    end
    for _, name in ipairs(names) do
      local items, slots = Stash:CountItems(name)
      Stash:Print(name .. ": |cff33ff33" .. items .. "|r items in " .. slots .. " slots")
    end
  elseif cmd == "probe" then
    Stash:ProbeGuildBank()
  elseif cmd == "reset" then
    StashDB = nil
    Stash:InitDB()
    Stash:Print("cache cleared.")
  else
    Stash:Print("commands:")
    Stash:Print("  |cffffcc00/stash|r - show your cached bank")
    Stash:Print("  |cffffcc00/stash bank <name>|r - show another character's cached bank")
    Stash:Print("  |cffffcc00/stash guild|r - show the cached guild bank")
    Stash:Print("  |cffffcc00/stash list|r - what is cached")
    Stash:Print("  |cffffcc00/stash probe|r - report this client's guild bank support")
    Stash:Print("  |cffffcc00/stash reset|r - wipe the cache")
  end
end

-- --------------------------------------------------------------------------
-- init
-- --------------------------------------------------------------------------

local init = CreateFrame("Frame")
init:RegisterEvent("ADDON_LOADED")
init:RegisterEvent("PLAYER_LOGIN")
init:SetScript("OnEvent", function()
  if event == "ADDON_LOADED" and arg1 ~= "Stash" then
    return
  end

  Stash:InitDB()

  if event == "PLAYER_LOGIN" then
    Stash:CaptureMoney()
  end
end)
