--[[ Stash / viewer ------------------------------------------------------------

  Turns the offline view on and off and repaints Blizzard's BankFrame.

  No custom window is involved: the frame is the game's own, the data reaches it
  through the wrappers in shim.lua, and every FrameXML call below is guarded so
  a client that names things differently degrades instead of erroring.

-----------------------------------------------------------------------------]]

local pairs, ipairs = pairs, ipairs
local getn = table.getn

-- Other addons can register here to find out when the offline view opens or
-- closes, e.g. to repaint their own bag windows.
Stash.callbacks = {}

local function Fire(state)
  for _, callback in ipairs(Stash.callbacks) do
    callback(state, Stash.viewing)
  end
end

-- --------------------------------------------------------------------------
-- helpers
-- --------------------------------------------------------------------------

-- Case insensitive lookup so "/stash bank ana" finds "Ana".
local function ResolveName(name)
  if not name or name == "" then
    return UnitName("player")
  end

  for _, candidate in ipairs(Stash:GetCharNames()) do
    if string.lower(candidate) == string.lower(name) then
      return candidate
    end
  end

  return nil
end

local function Ago(stamp)
  if not stamp then
    return "unknown"
  end

  local seconds = time() - stamp
  if seconds < 120 then
    return "just now"
  elseif seconds < 7200 then
    return math.floor(seconds / 60) .. " minutes ago"
  elseif seconds < 172800 then
    return math.floor(seconds / 3600) .. " hours ago"
  end
  return math.floor(seconds / 86400) .. " days ago"
end

-- --------------------------------------------------------------------------
-- repaint
-- --------------------------------------------------------------------------

function Stash:RefreshBankFrame()
  if not BankFrame or not BankFrame:IsShown() then
    return
  end

  if BankFrameItemButton_Update then
    for slot = 1, (NUM_BANKGENERIC_SLOTS or 24) do
      local button = getglobal("BankFrameItem" .. slot)
      if button then
        BankFrameItemButton_Update(button)
      end
    end

    for bag = 1, (NUM_BANKBAGSLOTS or 6) do
      local button = getglobal("BankFrameBag" .. bag)
      if button then
        BankFrameItemButton_Update(button)
      end
    end
  end

  if UpdateBagSlotStatus then
    UpdateBagSlotStatus()
  end

  if BankFrame_UpdateCooldowns then
    BankFrame_UpdateCooldowns()
  end

  -- Say whose bank this is, and that it is a copy rather than the real thing.
  if BankFrameTitleText then
    if Stash.offline then
      BankFrameTitleText:SetText(Stash.viewing .. " |cffffcc00(cached)|r")
    else
      BankFrameTitleText:SetText(UnitName("player"))
    end
  end
end

-- --------------------------------------------------------------------------
-- offline mode
-- --------------------------------------------------------------------------

function Stash:ShowBank(name)
  if Stash:AtBank() then
    Stash:Print("you are standing at your bank - that is the real thing.")
    return
  end

  -- clicking again closes it
  if Stash.offline and BankFrame and BankFrame:IsShown() then
    HideUIPanel(BankFrame)
    return
  end

  local target = ResolveName(name)
  if not target then
    Stash:Error("no character called '" .. name .. "'. Try |cffffcc00/stash list|r.")
    return
  end

  local char = Stash:GetChar(target)
  if not char or not char.containers or not char.containers[Stash.BANK_CONTAINER] then
    Stash:Error("nothing cached for " .. target .. " yet - open a bank once on that character.")
    return
  end

  if not BankFrame then
    Stash:Error("BankFrame is missing; this client does not provide the default bank UI.")
    return
  end

  Stash.viewing = target
  Stash.offline = true

  if ShowUIPanel then
    ShowUIPanel(BankFrame)
  else
    BankFrame:Show()
  end

  Stash:RefreshBankFrame()
  Fire("open")

  local items = Stash:CountItems(target)
  Stash:Print(target .. "'s bank: |cff33ff33" .. items .. "|r items, saved " .. Ago(char.updated) .. ".")
end

-- Leaves the offline view. Never hides the frame itself - it is called from the
-- frame's own OnHide, and from BANKFRAME_OPENED when a real bank takes over.
function Stash:EndOffline()
  if not Stash.offline then
    return
  end

  Stash.offline = nil
  Stash.viewing = nil

  Stash:RefreshBankFrame()
  Fire("close")
end

-- --------------------------------------------------------------------------
-- frame hook
-- --------------------------------------------------------------------------

-- FrameXML is loaded before addons, so BankFrame already exists here. Chain the
-- existing handler rather than replacing it; 1.12 has no HookScript.
if BankFrame then
  local origOnHide = BankFrame:GetScript("OnHide")
  BankFrame:SetScript("OnHide", function()
    if origOnHide then
      origOnHide()
    end
    Stash:EndOffline()
  end)
end
