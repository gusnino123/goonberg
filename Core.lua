-- Goonberg Terminal: core (saved data, helpers, events, slash commands)

-- The ---@ comments are type annotations for the Lua language server (editor
-- autocomplete and `lua-language-server --check .`). The game ignores them.

local ADDON, ns = ...
---The addon's shared table: `FI` in every file. Each module adds itself here.
---@class GoonbergTerminal
---@field db GT.DB                 saved data (GoonbergTerminalDB), set at ADDON_LOADED
---@field settings GT.Settings     FI.db.settings
---@field realmKey string?         "US PvP - Horde" (Markets.lua)
---@field neutralKey string?       "US PvP - Neutral AH"
---@field ahOpen boolean?
---@field SetMinimapButton fun(self: GoonbergTerminal, show: boolean)  UI/Minimap.lua
---@field NoDisenchant table<integer, true>  gear that can't be disenchanted (Disenchant/NoDE.lua, generated)
---@field LootData table           dungeon loot tables (Loot/Data.lua, generated)
---@field Alerts GT.Alerts
---@field Crafting GT.Crafting
---@field Deals GT.Deals
---@field Disenchant GT.Disenchant
---@field History GT.History
---@field Import GT.Import
---@field Ledger GT.Ledger
---@field Markets GT.Markets
---@field LedgerTab GT.LedgerTab
---@field Loot GT.Loot
---@field Looter GT.Looter
---@field LooterUI GT.LooterUI
---@field Partner GT.Partner
---@field Scanner GT.Scanner
---@field Seed GT.Seed
---@field Sync GT.Sync
---@field UI GT.UI
---@field Widgets GT.Widgets
---@field ChartView GT.ChartView
---@field ChartTab GT.ChartTab
---@field CraftTab GT.CraftTab
---@field DealsTab GT.DealsTab
---@field LootTab GT.LootTab
---@field OverviewTab GT.OverviewTab
---@field PnLTab GT.PnLTab
---@field PositionsView GT.PositionsView
local FI = ns
_G.GoonbergTerminal = FI

local GetMeta = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
FI.version = (GetMeta and GetMeta(ADDON, "Version")) or "dev"

FI.GetItemInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
FI.GetItemInfoInstant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
-- (WoW Forever is a modern client: these globals live in C_Item / C_Spell there)
FI.GetItemCount = (C_Item and C_Item.GetItemCount) or GetItemCount or function() return 0 end
function FI.SpellName(spellID)
  if not spellID then return nil end
  if C_Spell and C_Spell.GetSpellName then return C_Spell.GetSpellName(spellID) end
  return GetSpellInfo and (GetSpellInfo(spellID)) or nil
end

-- Text colors: the game's gold for headings, labels and what's selected; a warm off-white
-- for values (pure white on black glares over a long session); greys for the rest. Green
-- and red are a touch softer than pure, so a column of them stays easy on the eyes.
-- See-through blacks for panels, so the window's background shows through.
-- A 4th value is the color's alpha.
FI.colors = {
  gold   = { 1.00, 0.82, 0.00 }, -- the game's gold (NORMAL_FONT_COLOR)
  up     = { 0.40, 0.78, 0.38 },
  down   = { 1.00, 0.45, 0.40 },
  text   = { 0.90, 0.88, 0.82 },
  soft   = { 0.74, 0.72, 0.68 },
  muted  = { 0.62, 0.60, 0.56 },
  bg     = { 0.00, 0.00, 0.00, 0.60 },
  side   = { 0.00, 0.00, 0.00, 0.35 },
  panel  = { 0.00, 0.00, 0.00, 0.45 },
  raised = { 0.17, 0.17, 0.17 },
  border = { 0.29, 0.27, 0.24 },
  -- used by the goonberg skin; here only so code can ask for them in either skin
  window = { 0.06, 0.06, 0.06 },          -- the window's own background (flat look)
  sunken = { 0.00, 0.00, 0.00, 0.60 },    -- inside a text field
  control = { 0.29, 0.27, 0.24 },         -- the edge of a text field
  select = { 0.17, 0.17, 0.17 },          -- the picked row (flat look)
  head   = { 0.74, 0.72, 0.68 },          -- a column header that isn't the sorted one
  onAccent = { 0.08, 0.07, 0.04 },        -- text on a gold fill
  go     = { 1.00, 0.82, 0.00 },          -- the scan button's fill (gold, like any primary button)
  goText = { 0.08, 0.07, 0.04 },
  band   = { 0.00, 0.00, 0.00, 0 },       -- panel title bands (none in this skin)
  bandText = { 1.00, 0.82, 0.00 },
  ma7    = { 0.40, 0.68, 1.00 },          -- the chart's moving averages
  ma25   = { 0.75, 0.55, 0.98 },
}
FI.hex = { gold = "ffffd100", up = "ff66c761", down = "ffff7366", muted = "ff9e998f", soft = "ffbdb8ad", text = "ffe6e0d1" }

-- ---------------------------------------------------------------------------
-- Skins: the whole look in one table each. "classic" is the game's own look (the
-- colours above, Blizzard's buttons, tabs and frames). "goonberg" is goonberg.io's
-- terminal ("strict cell"): IBM Plex Mono at one size, hierarchy by colour (amber
-- labels, white values), black panels, blue numbered title bands, inverse amber for
-- what's on, a green GO key, dark red for the picked row, square everything.
-- Picked with /goon skin and read once at login: widgets take their colours when
-- they're built, so a change asks for a /reload.
-- ---------------------------------------------------------------------------
local FONTS = "Interface\\AddOns\\" .. ADDON .. "\\Fonts\\" -- (ADDON: the folder's name)
local PLEX = FONTS .. "IBMPlexMono-Regular.ttf"
local PLEX_BOLD = FONTS .. "IBMPlexMono-SemiBold.ttf"

local function rgb(hex, a)
  return { tonumber(hex:sub(1, 2), 16) / 255, tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255, a }
end

local classic = { colors = {}, hex = {} }
for k, v in pairs(FI.colors) do classic.colors[k] = { v[1], v[2], v[3], v[4] } end
for k, v in pairs(FI.hex) do classic.hex[k] = v end

FI.SKINS = {
  classic = classic,
  goonberg = {
    -- flat: none of the game's templates or art (the flat look in UI/Widgets.lua)
    -- terminal: the site's own takes on it (bands, key caps, inverse sort, row rules)
    flat = true, terminal = true,
    font = PLEX, numFont = PLEX, boldFont = PLEX_BOLD,
    size = 11,      -- the one size: labels, values, headers, notes (big figures keep theirs)
    shadow = false, -- no glows
    colors = {
      gold   = rgb("ffa028"),     -- amber: every label, header and prompt
      up     = rgb("3fd170"),
      down   = rgb("ff5a4f"),
      text   = rgb("f0f0f0"),
      soft   = rgb("bdbdbd"),
      muted  = rgb("858585"),
      bg     = rgb("000000", 1),
      side   = rgb("000000", 1),
      panel  = rgb("000000", 1),
      raised = rgb("1a1a1a"),     -- ghost buttons, the current key
      border = rgb("262626"),
      window = rgb("000000"),
      sunken = rgb("0b0b0b", 1),  -- the command line
      control = rgb("6b6b6b"),
      select = rgb("3a1410"),     -- the addon's depth wall, as on the site
      head   = rgb("ffa028"),
      onAccent = rgb("000000"),
      go     = rgb("1a7f33"),
      goText = rgb("ffffff"),
      band   = rgb("16367a", 1),
      bandText = rgb("ffffff"),
      ma7    = rgb("60ccfc"),
      ma25   = rgb("9b5ad9"),
    },
    hex = { gold = "ffffa028", up = "ff3fd170", down = "ffff5a4f", muted = "ff858585", soft = "ffbdbdbd", text = "fff0f0f0" },
  },
  -- Windows 95: silver window and buttons with 3D edges, a navy title bar, white sunken
  -- lists and fields, black text, navy for what's picked. Arial for MS Sans Serif.
  win95 = {
    flat = true, win95 = true,
    light = true,   -- dark text on light panels: colours made for the dark window are darkened (UI/Widgets.lua)
    font = "Fonts\\ARIALN.TTF", numFont = "Fonts\\ARIALN.TTF", boldFont = "Fonts\\ARIALN.TTF",
    shadow = false,
    -- the 3D edges: the two lit lines (outer, inner) and the two shaded ones (inner, outer)
    bevel = { white = rgb("ffffff"), light = rgb("dfdfdf"), shadow = rgb("808080"), black = rgb("000000") },
    colors = {
      gold   = rgb("000080"),     -- navy: headings, labels, the sorted column
      up     = rgb("008000"),
      down   = rgb("b00000"),
      text   = rgb("000000"),
      soft   = rgb("404040"),
      muted  = rgb("6e6e6e"),
      bg     = rgb("ffffff", 1),
      side   = rgb("c0c0c0", 1),  -- table headers: a strip of raised buttons
      panel  = rgb("ffffff", 1),  -- panels: sunken white, like a list view
      raised = rgb("c0c0c0"),     -- button face
      border = rgb("808080"),
      window = rgb("c0c0c0"),
      sunken = rgb("ffffff", 1),
      control = rgb("808080"),
      select = rgb("a6caf0"),     -- the picked row (Windows' own sky blue)
      head   = rgb("000000"),
      onAccent = rgb("ffffff"),
      go     = rgb("c0c0c0"),
      goText = rgb("000000"),
      band   = rgb("000080", 1),  -- title bars
      bandText = rgb("ffffff"),
      ma7    = rgb("0000ff"),
      ma25   = rgb("800080"),
    },
    hex = { gold = "ff000080", up = "ff008000", down = "ffb00000", muted = "ff6e6e6e", soft = "ff404040", text = "ff000000" },
  },
  -- Windows 95 with the lights off: the same 3D edges, title bars and controls in
  -- charcoal, light text, lists sunken to near black, navy for what's picked.
  win95dark = {
    flat = true, win95 = true,
    font = "Fonts\\ARIALN.TTF", numFont = "Fonts\\ARIALN.TTF", boldFont = "Fonts\\ARIALN.TTF",
    shadow = false,
    bevel = { white = rgb("787878"), light = rgb("565656"), shadow = rgb("242424"), black = rgb("000000") },
    colors = {
      gold   = rgb("a6caf0"),     -- Windows' sky blue: headings, labels, the sorted column
      up     = rgb("40d060"),
      down   = rgb("ff6060"),
      text   = rgb("e4e4e4"),
      soft   = rgb("bcbcbc"),
      muted  = rgb("8e8e8e"),
      bg     = rgb("161616", 1),
      side   = rgb("3c3c3c", 1),  -- table headers
      panel  = rgb("161616", 1),  -- panels: sunken, near black
      raised = rgb("3c3c3c"),     -- button face
      border = rgb("5a5a5a"),
      window = rgb("3c3c3c"),
      sunken = rgb("101010", 1),
      control = rgb("5a5a5a"),
      select = rgb("000080"),     -- the picked row: navy, as in a Windows list
      head   = rgb("e4e4e4"),
      onAccent = rgb("ffffff"),
      go     = rgb("3c3c3c"),
      goText = rgb("e4e4e4"),
      band   = rgb("000080", 1),  -- title bars
      bandText = rgb("ffffff"),
      ma7    = rgb("60ccfc"),
      ma25   = rgb("c080ff"),
    },
    hex = { gold = "ffa6caf0", up = "ff40d060", down = "ffff6060", muted = "ff8e8e8e", soft = "ffbcbcbc", text = "ffe4e4e4" },
  },
}
FI.skin = classic

-- Copies a skin into FI.colors and FI.hex in place (files keep `local C = FI.colors`,
-- and some keep a color's own table), then tells the widgets.
function FI:ApplySkin(name)
  local skin = self.SKINS[name] or classic
  for k, v in pairs(skin.colors) do
    local t = self.colors[k]
    if not t then t = {}; self.colors[k] = t end
    t[1], t[2], t[3], t[4] = v[1], v[2], v[3], v[4]
  end
  for k, v in pairs(skin.hex) do self.hex[k] = v end
  self.skin = skin
  if self.Widgets and self.Widgets.ApplySkin then self.Widgets.ApplySkin(skin) end
end

-- The skin saved for next login ("classic", "goonberg", "win95" or "win95dark")
function FI:SkinName()
  return (self.settings and self.SKINS[self.settings.skin or ""]) and self.settings.skin or "classic"
end

-- Saves a skin; it shows after a /reload (the window is built once, in the old one).
-- Asks for the reload with the game's own confirm box when there is one.
function FI:SetSkin(name)
  if not self.SKINS[name] then return end
  self.settings.skin = name
  if self.skin == self.SKINS[name] then
    return self:Print("The %s skin is on.", name)
  end
  self:Print("Skin set to %s. Type /reload to see it.", name)
  local dialogs = _G.StaticPopupDialogs
  if dialogs and _G.StaticPopup_Show and _G.ReloadUI then
    dialogs.GOONBERG_RELOAD = dialogs.GOONBERG_RELOAD or {
      text = "Goonberg Terminal: reload the interface now to change the skin?",
      button1 = _G.ACCEPT or "Reload", button2 = _G.CANCEL or "Later",
      OnAccept = function() _G.ReloadUI() end,
      timeout = 0, whileDead = true, hideOnEscape = true,
    }
    _G.StaticPopup_Show("GOONBERG_RELOAD")
  end
end

-- ---------------------------------------------------------------------------
-- Events: a tiny dispatcher so every module can listen to game and own events
-- ---------------------------------------------------------------------------
local eventFrame = CreateFrame("Frame")
local handlers = {}
eventFrame:SetScript("OnEvent", function(_, event, ...)
  local list = handlers[event]
  if list then
    -- one broken handler must not stop the others (or leave a scan half done)
    for i = 1, #list do
      local ok, err = pcall(list[i], event, ...)
      if not ok then
        local handler = geterrorhandler and geterrorhandler()
        if handler then handler(err) else print("Goonberg Terminal error: " .. tostring(err)) end
      end
    end
  end
end)

---Listens to a game event, or one of our own (FI_...).
---@param event string
---@param fn fun(event: string, ...)
function FI:On(event, fn)
  if not handlers[event] then
    handlers[event] = {}
    -- Our own events are all upper case and start with FI_
    -- (unit events only for you: registered for every unit, each spell anyone nearby
    -- casts reached us, hundreds a second in a crowd, only to be ignored)
    if event:find("^UNIT_") and eventFrame.RegisterUnitEvent then
      pcall(eventFrame.RegisterUnitEvent, eventFrame, event, "player")
    elseif not event:find("^FI_") then
      pcall(eventFrame.RegisterEvent, eventFrame, event)
    end
  end
  table.insert(handlers[event], fn)
end

---@param event string  one of our own events (FI_...)
function FI:Fire(event, ...)
  local list = handlers[event]
  if list then
    -- one broken handler must not stop the others (or leave a scan half done)
    for i = 1, #list do
      local ok, err = pcall(list[i], event, ...)
      if not ok then
        local handler = geterrorhandler and geterrorhandler()
        if handler then handler(err) else print("Goonberg Terminal error: " .. tostring(err)) end
      end
    end
  end
end

-- Chat text an addon may read. In battlegrounds (the "has joined the battle" lines at
-- the start, for one) and other instances, this client hands addons some chat lines as
-- "secret" values: they can be passed on to the chat window, but reading, comparing or
-- using one as a table key is an error. Goonberg leaves those lines alone.
---@param msg any
---@return boolean
function FI.Readable(msg)
  if issecretvalue and issecretvalue(msg) then return false end
  return type(msg) == "string"
end

-- Runs fn once after `delay` seconds, however many times it is asked for meanwhile
local pending = {}
function FI:Pending(key) return pending[key] == true end
---@param key string
---@param delay number  seconds
---@param fn fun()
function FI:Debounce(key, delay, fn)
  if pending[key] then return end
  pending[key] = true
  C_Timer.After(delay, function()
    pending[key] = nil
    fn()
  end)
end

-- Background work (reading a scan, saving it, the overview, deals, imports) runs in
-- slices over many frames. Each job has its own limit per frame, and together they
-- share this one, so several running at once (after a scan) still cost one slice.
-- GetTime() is the same all frame long, which tells frames apart.
-- The share follows the frame rate: about a third of a frame (4 to 10 ms), so a scan
-- costs a 144 Hz screen no more of its smoothness than a 60 Hz one; 3 ms in combat.
local FRAME_MS, FRAME_MIN, FRAME_COMBAT = 10, 4, 3
local frameT, frameEnd = nil, 0
local function frameShare()
  if InCombatLockdown and InCombatLockdown() then return FRAME_COMBAT end
  local fps = GetFramerate and GetFramerate() or 0
  if not fps or fps <= 0 then return FRAME_MS end
  return math.max(FRAME_MIN, math.min(FRAME_MS, 350 / fps))
end
---When a background job should stop for this frame (a debugprofilestop() value):
---its own `ms` from now, or sooner if other jobs already used the frame's share.
---@param ms number
---@return number
function FI:WorkUntil(ms)
  local now = debugprofilestop()
  local t = GetTime()
  if t ~= frameT then frameT, frameEnd = t, now + frameShare() end
  return math.min(now + ms, frameEnd)
end

-- ---------------------------------------------------------------------------
-- Printing and formatting
-- ---------------------------------------------------------------------------
function FI:Print(msg, ...)
  if select("#", ...) > 0 then msg = msg:format(...) end
  -- (in the player's language: Locale.lua. After formatting, so a translation can put
  -- the parts in its own order.)
  msg = FI.Tr and FI.Tr(msg) or msg
  DEFAULT_CHAT_FRAME:AddMessage("|cffffd100Goonberg Terminal|r: " .. tostring(msg))
end

---"3g 50s" from copper; `full` always shows every unit ("3g 50s 00c").
---@param copper number?
---@param full boolean?
---@return string
function FI.Money(copper, full)
  if not copper then return "-" end
  copper = math.floor(copper + 0.5)
  local neg = copper < 0
  if neg then copper = -copper end
  local g = math.floor(copper / 10000)
  local s = math.floor((copper % 10000) / 100)
  local c = copper % 100
  local out
  if full then
    if g > 0 then out = ("%dg %02ds %02dc"):format(g, s, c)
    elseif s > 0 then out = ("%ds %02dc"):format(s, c)
    else out = ("%dc"):format(c) end
  else
    -- drop units that add nothing: "9g", "5s" rather than "9g 00s", "5s 00c"
    if g >= 1000 then out = ("%sg"):format(FI.Number(g))
    elseif g > 0 then out = s > 0 and ("%dg %02ds"):format(g, s) or ("%dg"):format(g)
    elseif s > 0 then out = c > 0 and ("%ds %02dc"):format(s, c) or ("%ds"):format(s)
    else out = ("%dc"):format(c) end
  end
  return neg and ("-" .. out) or out
end

-- The same amount with coin icons, the way the bags and the AH show money
-- ("34 [gold] 20 [silver] 49 [copper]", no zero padding). For the screen only: chat
-- messages sent to other players and edit boxes keep FI.Money's letters. The sale
-- line Goonberg shows in your own chat window uses the icons.
local function coinIcon(name) return "|TInterface\\MoneyFrame\\UI-" .. name .. "Icon:0:0:2:0|t" end
FI.COIN = { g = coinIcon("Gold"), s = coinIcon("Silver"), c = coinIcon("Copper") }
---@param copper number?
---@param full boolean?
---@return string
function FI.Coins(copper, full)
  local out = FI.Money(copper, full)
  if out == "-" then return out end
  out = out:gsub(" 0(%d)", " %1")
  return (out:gsub("(%d)([gsc])", function(d, u) return d .. FI.COIN[u] end))
end

---@param n number?
---@return string
function FI.Number(n)
  if not n then return "-" end
  local s = tostring(math.floor(n + 0.5))
  local k
  repeat s, k = s:gsub("^(-?%d+)(%d%d%d)", "%1,%2") until k == 0
  return s
end

---@param v number?  already in percent (12.5 = 12.5%)
---@return string
function FI.Percent(v)
  if not v then return "-" end
  return ("%s%.1f%%"):format(v >= 0 and "+" or "", v)
end

function FI.ChangeColor(v)
  if not v then return FI.colors.muted end
  return v >= 0 and FI.colors.up or FI.colors.down
end

function FI.ColoredPercent(v)
  if not v then return "|c" .. FI.hex.muted .. "-|r" end
  return ("|c%s%s|r"):format(v >= 0 and FI.hex.up or FI.hex.down, FI.Percent(v))
end

---@param sec number
---@return string
function FI.Duration(sec)
  sec = math.max(0, math.floor(sec))
  if sec < 60 then return sec .. "s" end
  if sec < 3600 then return math.floor(sec / 60) .. " min" end
  if sec < 86400 then return ("%dh %dm"):format(math.floor(sec / 3600), math.floor((sec % 3600) / 60)) end
  return math.floor(sec / 86400) .. "d"
end

---@param t integer?  a time() value
---@return string
function FI.Ago(t)
  if not t or t == 0 then return "never" end
  local d = time() - t
  if d < 60 then return "just now" end
  return FI.Duration(d) .. " ago"
end

-- "3g50s", "3g 50s 20c", "3.5" (gold), "350s", "75c" -> copper
---@param text string?
---@return integer? copper  nil when the text isn't a price
function FI.ParseMoney(text)
  if not text then return nil end
  text = text:lower():gsub("%s+", "")
  if text == "" then return nil end
  local plain = tonumber(text)
  if plain then return math.floor(plain * 10000 + 0.5) end
  local total, matched = 0, false
  for num, unit in text:gmatch("([%d%.]+)([gsc])") do
    local v = tonumber(num)
    if not v then return nil end
    matched = true
    if unit == "g" then total = total + v * 10000
    elseif unit == "s" then total = total + v * 100
    else total = total + v end
  end
  if not matched then return nil end
  -- Anything left over that isn't a number+unit pair means bad input
  if text:gsub("[%d%.]+[gsc]", "") ~= "" then return nil end
  return math.floor(total + 0.5)
end

-- ---------------------------------------------------------------------------
-- Items
-- ---------------------------------------------------------------------------
local pendingNames = {}

-- While the game is still loading an item it returns "Item <id>" and true; anything
-- that keeps the name should look it up again once FI_ITEM_LOADED fires.
---@param itemID integer
---@return string name
---@return boolean? loading
function FI:ItemName(itemID)
  local name = FI.GetItemInfo(itemID)
  if name then
    local realm = self:Realm()
    local it = realm and realm.items[itemID]
    if it and it.n ~= name then
      it.n = name
      if FI.Ledger then FI.Ledger:NoteName(name, itemID) end
    end
    return name
  end
  local realm = self:Realm()
  local it = realm and realm.items[itemID]
  if it and it.n then return it.n end
  if not pendingNames[itemID] and Item and Item.CreateFromItemID then
    pendingNames[itemID] = true
    local item = Item:CreateFromItemID(itemID)
    item:ContinueOnItemLoad(function()
      pendingNames[itemID] = nil
      FI:Fire("FI_ITEM_LOADED", itemID)
    end)
  end
  return "Item " .. itemID, true
end

function FI:ItemIcon(itemID)
  local _, _, _, _, icon = FI.GetItemInfoInstant(itemID)
  return icon or 134400 -- question mark
end

-- The last of your carried bags: the backpack is 0, then the four bags, then the
-- reagent bag (5) on clients that have one.
function FI.LastBag()
  local n = _G.NUM_TOTAL_EQUIPPED_BAG_SLOTS
  if type(n) == "number" then return n end
  return (_G.NUM_BAG_SLOTS or 4) + (_G.NUM_REAGENTBAG_SLOTS or 0)
end

function FI:ItemLink(itemID)
  local _, link = FI.GetItemInfo(itemID)
  return link
end

function FI:ItemQualityColor(itemID)
  local _, _, quality = FI.GetItemInfo(itemID)
  if quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality] then
    local c = ITEM_QUALITY_COLORS[quality]
    return c.r, c.g, c.b
  end
  return unpack(FI.colors.text)
end

---@param link string?
---@return integer?
function FI:ItemIDFromLink(link)
  if not link then return nil end
  local id = link:match("|Hitem:(%d+)") or link:match("item:(%d+)")
  return id and tonumber(id)
end

-- Category used by the overview filters
local tradeGoods = { [5] = "Cloth", [6] = "Leather", [7] = "Ore & Bars", [9] = "Herbs", [12] = "Enchanting" }
---@param itemID integer
---@return string
function FI:Category(itemID)
  local _, _, _, _, _, classID, subID = FI.GetItemInfoInstant(itemID)
  if classID == 7 then return tradeGoods[subID] or "Trade Goods" end
  if classID == 0 then return "Consumables" end
  if classID == 2 or classID == 4 then return "Gear" end
  if classID == 9 then return "Recipes" end
  if classID == 6 then return "Ammo" end -- arrows and bullets
  return "Other"
end
FI.categories = { "All", "Herbs", "Ore & Bars", "Cloth", "Leather", "Enchanting", "Trade Goods", "Consumables", "Gear", "Recipes", "Ammo", "Other" }

-- Accepts an item link, an item ID or (part of) a name the addon has seen
---@param text string?
---@return integer? itemID
function FI:FindItem(text)
  if not text or text == "" then return nil end
  local id = self:ItemIDFromLink(text) or tonumber(text)
  if id then return id end
  local realm = self:Realm()
  local needle = text:lower():gsub("^%s+", ""):gsub("%s+$", "")
  local prefix
  for itemID, it in pairs(realm.items) do
    local name = (FI.GetItemInfo(itemID)) or it.n
    if name then
      local lower = name:lower()
      if lower == needle then return itemID end
      if not prefix and lower:sub(1, #needle) == needle then prefix = itemID end
    end
  end
  return prefix
end

-- ---------------------------------------------------------------------------
-- Saved data
-- ---------------------------------------------------------------------------

---GoonbergTerminalDB, shared by every character on the account.
---@class GT.DB
---@field settings GT.Settings
---@field newestVersion string?   Sync.lua: the newest Goonberg version a guildmate runs
---@field realms table<string, GT.Realm>   by market: "US PvP - Horde" (Markets.lua)
---@field rulesets table<string, string>?  Markets.lua: the ruleset each character plays on
---@field lastFullScan integer
---@field window {point: string, relPoint: string, x: number, y: number}?
---@field size {w: integer, h: integer}?
---@field scale number?
---@field minimap {x: integer, y: integer}?
---@field vendor table<integer, integer>?    what an NPC charges for one, in copper
---@field deLearned table<integer, boolean>? found out in game: true = can be disenchanted, false = can't
---@field deYields table<string, {n: integer, out: table<integer, {h: integer, q: integer}>}>?  your disenchants by table row (GT.DEBand.key): n done, and per material how often it came (h) and how many in all (q)
---@field loot table?                        Loot.lua
---@field looter table<string, table>?       Looter.lua: per-character farming session
---@field gold table<string, GT.GoldChar>?   Gold.lua: each character's gold, by "Name - Realm"
---@field lastImport integer?
---@field lastScanRequest integer?
---@field indexVersion integer?

---@class GT.Settings
---@field autoScan boolean
---@field dock boolean
---@field sound boolean
---@field flash boolean
---@field chatAlerts boolean
---@field tooltip boolean
---@field tooltipLines table<string, boolean>   item tooltip lines by FI.TOOLTIP_LINES key; false hides one
---@field buyMinQty number   the smallest listing the quick-buy key takes (/goon quant); 1 takes any
---@field guildSync boolean?
---@field importAuctionator boolean?
---@field deSalvager boolean?  Disenchant.lua: values count the Arcane Salvager's measured boost
---@field tsm boolean?   TSM.lua: false turns TradeSkillMaster prices off
---@field tsmSource string?   TSM.lua: the TSM price used (default DBMarket)
---@field pack boolean?         daily Blizzard prices (nil = on)
---@field minimapButton boolean?
---@field dealAlerts boolean?
---@field guildDealAlerts boolean? pop-ups after a guildmate's scan too (off by default)
---@field dealAlertGold integer?   copper
---@field rareAlerts boolean?
---@field rarePct number?          0.20 = 20% under the usual price
---@field rareMinGold integer?     copper
---@field rareMinDays integer?
---@field dealCategory string?     the Deals tab's Category filter: a FI.Deals:Category key (nil = all)
---@field ownMats "free"|"market"|nil  how the P&L values your own materials
---@field looter boolean?              Looter.lua: GoonbergLooter overlay (off by default)
---@field looterPrice "value"|"market"|"vendor"?  Looter.lua: item price source
---@field looterFloor "vendor"|"disenchant"?  Looter.lua: least an item is valued at
---@field looterMinQuality integer?    Looter.lua: minimum item quality (0-4)
---@field looterMinPrice integer?      Looter.lua: minimum per-item value in copper
---@field looterCut boolean?           Looter.lua: subtract AH cut from AH-priced items
---@field looterVendorBtn boolean?     Looter.lua: Sell Greys button on MerchantFrame
---@field looterCollapsed boolean?     Looter.lua: compact HUD mode
---@field looterPos {x: number, y: number, moved: boolean}?  Looter.lua: saved window position

---One realm and faction's market.
---@class GT.Realm
---@field packHint boolean?     told once that the realm's kind isn't known
---@field claimHint boolean?    told once that its prices are set aside (Markets.lua)
---@field items table<integer, GT.Item>
---@field index number[]                Goonberg Index: flat time, level pairs
---@field watch table<integer, GT.Watch>
---@field watchlists GT.Watchlist[]?    named watchlists, in the order shown (Alerts.lua)
---@field activeWatchlist string?       the named watchlist /goon watch adds to
---@field lastScan integer
---@field scans integer
---@field lastFull integer?             time of your last complete scan of this market
---@field fullItems integer?            how many items your last full scan had
---@field scanDays table<integer, true>? days (time() / 86400) that anything was scanned
---@field indexAdds integer?
---@field lastOnline integer?
---@field liveScan integer?            the newest scan with listings (yours or a guildmate's), not a catch-up
---@field lastShared {from: string, t: integer, items: integer}?  the latest guildmate scan
---@field syncPeers table<string, integer>?  Sync.lua: guildmates running Goonberg, when last heard from
---@field ledger table?                 Ledger.lua
---@field partner table?                Partner.lua: per character, the linked guildmate and their trades
---@field recipes table?                Crafting.lua, per character
---@field marketBuilt integer?          0.46.0 saved Blizzard's prices in this market (Pack.lua removes them)
---@field seedBuilt integer?

---A watched item. Alert levels are in copper; nil means no alert that way.
---@class GT.Watch
---@field added integer
---@field below integer?
---@field above integer?
---@field belowFired boolean?
---@field aboveFired boolean?

---A named watchlist: its items, in the order they were added
---@class GT.Watchlist
---@field name string
---@field items integer[]

local defaults = {
  settings = {
    autoScan = true,   -- scan when the AH opens (if Blizzard's limit allows)
    dock = true,       -- open the window beside the AH
    sound = true,
    flash = true,
    chatAlerts = true,
    tooltip = true,
    -- which lines the item tooltip shows (Options in the window); see FI.TOOLTIP_LINES
    tooltipLines = { vendor = true, vendorEach = true, market = true, marketEach = true, tsm = true, de = true, cap = true, qty = true },
    -- the smallest listing the quick-buy key takes (/goon quant 20); 1 takes any
    buyMinQty = 1,
  },
  realms = {},
  lastFullScan = 0,
  window = nil,
}

local function fill(dst, src)
  for k, v in pairs(src) do
    if type(v) == "table" then
      if type(dst[k]) ~= "table" then dst[k] = {} end
      fill(dst[k], v)
    elseif dst[k] == nil then
      dst[k] = v
    end
  end
end

---This realm and faction's data (nil only before the addon has loaded).
---@return GT.Realm
-- ---------------------------------------------------------------------------
-- Markets. Your faction's auction house and the neutral one (Booty Bay, Gadgetzan,
-- Everlook) are separate markets with their own prices, so each keeps its own
-- prices and scans: "Realm - Horde" and "Realm - Neutral AH". Your own things
-- (P&L, recipes, watchlist, leaderboard, guildmates) live with your faction's
-- market and are the same whichever market you look at.
-- FI.market is the market the tabs show ("home" or "neutral").
-- ---------------------------------------------------------------------------
FI.market = "home"
local PERSONAL = { ledger = true, recipes = true, watch = true, watchlists = true, activeWatchlist = true, board = true, syncPeers = true, lastOnline = true, bank = true }

local function newMarket()
  return { items = {}, index = {}, watch = {}, lastScan = 0, scans = 0 }
end

---This realm's market: "home" (your faction's AH) or "neutral".
---@param which ("home"|"neutral")?
---@return GT.Realm
-- ---------------------------------------------------------------------------
-- Who you are
-- ---------------------------------------------------------------------------
-- WoW Forever characters have a first name and a surname ("Yoit Bert"), and only the
-- two together are one character: two of yours (or a guildmate and you) can share a
-- first name. UnitName("player") gives the first name alone, so everything kept per
-- character is kept under the whole name. (Elsewhere the game has no surnames, and
-- this is the plain name.)
local fullName
function FI:Me()
  if fullName then return fullName end
  local name, surname
  if UnitNameUnmodified then name, surname = UnitNameUnmodified("player") end
  name = name or (UnitName and UnitName("player"))
  if not name or name == "" or name == UNKNOWNOBJECT then return "?" end
  local full = (type(surname) == "string" and surname ~= "") and (name .. " " .. surname) or name
  if FI.loggedIn then fullName = full end -- (names can be missing before login)
  return full
end

---Your first name alone: what older versions kept your things under
function FI:FirstName() return (UnitName and UnitName("player")) or "?" end

function FI:Market(which)
  ---@diagnostic disable-next-line: return-type-mismatch
  if not self.db then return nil end
  if not self.realmKey then
    self.realmKey, self.neutralKey = FI.Markets.Keys()
  end
  local home = self.db.realms[self.realmKey]
  if not home then
    home = newMarket()
    self.db.realms[self.realmKey] = home
  end
  home.items = home.items or {}
  home.index = home.index or {}
  home.watch = home.watch or {}
  if which ~= "neutral" then return home end
  local n = self.db.realms[self.neutralKey]
  if not n then
    n = newMarket()
    n.watch = nil
    self.db.realms[self.neutralKey] = n
  end
  n.items = n.items or {}
  n.index = n.index or {}
  -- your own things come from (and go to) your faction's market
  if getmetatable(n) == nil then
    setmetatable(n, {
      __index = function(_, k) if PERSONAL[k] then return home[k] end end,
      __newindex = function(t, k, v) if PERSONAL[k] then home[k] = v else rawset(t, k, v) end end,
    })
  end
  return n
end

---The other faction's auction house, read only (Arbitrage's cross-faction routes): what
---an alt of yours saved there, with Goonberg Data's prices for it. Never saved to when
---you've no alt there (an empty market that isn't kept). nil when there's no faction.
function FI:OtherMarket()
  if not self.db then return nil end
  local f = UnitFactionGroup("player")
  local other = f == "Horde" and "Alliance" or f == "Alliance" and "Horde" or nil
  if not other then return nil end
  local name = FI.Markets.Name() or GetRealmName() or "Unknown"
  local key = name .. " - " .. other
  local m = self.db.realms[key]
  if m then m.items = m.items or {}; return m, other end
  self.otherTransient = self.otherTransient and self.otherTransient.key == key and self.otherTransient
    or { key = key, items = {}, index = {}, lastScan = 0, scans = 0 }
  return self.otherTransient, other
end

---The market the tabs are showing (a scan in progress uses its own, see Scanner.lua).
---@return GT.Realm
function FI:Realm()
  return self:Market(self.marketOverride or self.market)
end

-- Show the other market. Caches that depend on prices are dropped and the open tab
-- redraws (FI_MARKET_CHANGED).
-- The AH's cut of a sale: 5% at your faction's auction house, 15% at a neutral one
-- (Booty Bay). Everything that works out a profit asks for the market it's about.
function FI:CutRate(market)
  return (market or self.market) == "neutral" and 0.15 or 0.05
end

-- "5%" or "15%", for labels
function FI:CutText(market) return ("%d%%"):format(self:CutRate(market) * 100 + 0.5) end

function FI:SetMarket(which)
  which = which == "neutral" and "neutral" or "home"
  if which == self.market then return end
  self.market = which
  self:Fire("FI_MARKET_CHANGED", which)
end

function FI:MarketName(which)
  which = which or self.market
  if which == "neutral" then return "Neutral AH" end
  local f = UnitFactionGroup("player")
  return (f == "Horde" or f == "Alliance") and (f .. " AH") or "Your AH"
end

-- Is the auction house that's open the neutral one? The goblin auctioneers of
-- Booty Bay, Gadgetzan and Everlook belong to no faction; the zones say it too.
local NEUTRAL_ZONES = { [1434] = true, [1446] = true, [1452] = true } -- Stranglethorn, Tanaris, Winterspring
function FI:AtNeutralAH()
  if UnitExists and UnitExists("npc") then
    -- faction auctioneers are Alliance or Horde; the goblins are neither
    local f = UnitFactionGroup("npc")
    return f ~= "Alliance" and f ~= "Horde"
  end
  local map = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
  return map ~= nil and NEUTRAL_ZONES[map] == true
end

FI:On("ADDON_LOADED", function(_, name)
  if name ~= ADDON then return end
  if type(GoonbergTerminalDB) ~= "table" then GoonbergTerminalDB = {} end
  fill(GoonbergTerminalDB, defaults)
  FI.db = GoonbergTerminalDB
  FI.settings = FI.db.settings
  -- (item histories saved as strings unpack when first read: History.lua)
  if FI.History and FI.History.WatchPacked then FI.History.WatchPacked() end
  FI.settings.pnlHideOld = nil -- the "leave out trades from before 0.25" toggle is gone: they always count
  -- before anything is drawn: the window and panels take their colours when built
  FI:ApplySkin(FI:SkinName())
end)

FI:On("PLAYER_LOGIN", function()
  FI.loggedIn = true
  FI.Markets:Open()
  FI:Realm()
  FI:Fire("FI_READY")
end)

-- ---------------------------------------------------------------------------
-- Auction House open/close
-- ---------------------------------------------------------------------------
local function ahShown()
  FI.ahOpen = true
  -- at Booty Bay (and co.) the tabs show the neutral market while you're there
  FI.ahMarket = FI:AtNeutralAH() and "neutral" or "home"
  FI.marketBeforeAH = FI.market
  FI:SetMarket(FI.ahMarket)
  FI:Fire("FI_AH_OPEN")
end
local function ahHidden()
  FI.ahOpen = false
  if FI.marketBeforeAH and FI.market == FI.ahMarket then FI:SetMarket(FI.marketBeforeAH) end
  FI.marketBeforeAH = nil
  FI:Fire("FI_AH_CLOSED")
end
FI:On("AUCTION_HOUSE_SHOW", ahShown)
FI:On("AUCTION_HOUSE_CLOSED", ahHidden)

-- ---------------------------------------------------------------------------
-- Slash commands
-- ---------------------------------------------------------------------------
local function onOff(v, current)
  if v == "on" then return true elseif v == "off" then return false end
  return not current
end

local help = {
  "/goon  - open or close the window",
  "/goon overview  |  /goon chart <item>  |  /goon pnl",
  "/goon pnl use <item> [count]  - you're keeping it: out of your open positions, and not a loss",
  "/goon deals  - listings under what they're worth  |  /goon deals alert 10 | alert on|off",
  "/goon des <item>  - the item's profile page  |  /goon lab - test trading strategies on past prices",
  "/goon salvager  - the Arcane Salvager's measured disenchanting boost | on|off (use it for values) | here",
  "/goon share  - share your price history (prices only) so new players on your market start with charts",
  "/goon rare  - rare finds  |  /goon rare 30 (percent)  |  rare min 10 (gold)  |  rare days 4  |  rare on|off",
  "/goon2 (or /goon craft)  - crafting profit for your professions",
  "/goon scan  - full Auction House scan (AH must be open)",
  "/goon watch <item>  |  /goon unwatch <item>",
  "/goon watch export [<list>]  - a code for a watchlist to give someone, in a box to copy it from  |  /goon watch import <code>  - add a shared watchlist (a long code: the Chart tab's Import box)",
  "/goon alert <item> below|above <price>  (e.g. 3g50s)",
  "/goon alert <item> clear",
  "/goon post <item> [guild|party|raid|say]  - share a price",
  "/goon loot  - dungeon drops worth selling: where they drop, chance and value",
  "/goon looter  - GoonbergLooter farming overlay using Goonberg prices (on|off|start|pause|reset|price|floor|quality|min|cut|resetpos)",
  "/goon autoscan|dock|sound|tooltip on|off",
  "/goon options  - the Settings tab: every on/off option in one place (also Settings in the sidebar)",
  "/goon minimap on|off|reset  - the button under the minimap",
  "/goon bank  - your bank at market  |  bank on|off|reset (the panel on the bank window; Alt + drag moves it)",
  "/goon gold  - your gold on every character, and the total  |  gold forget <name> (drops one you deleted)",
  "/goon bags  - your bags at market  |  bags on|off|reset (the panel beside your backpack; Alt + drag moves it)",
  "/goon player stats on|off  |  player target on|off|reset  - dealings with a player (Alt + drag moves the panel)",
  "/goon de <item>  - what it disenchants into and is worth  |  /goon de watch",
  "/goon sync  - guild sync status  |  /goon sync on|off|history|catchup|scan",
  "/goon partner <guildmate>  - link ledgers: you both see each other's AH purchases and sales (/goon ledger)  |  partner accept|decline|unlink|sync|split 50|only <item>|pause|resume|paid 500g|got 500g|payments",
  "/goon sales on|off  - when one of your auctions sells, the game's chat line says how many and for how much",
  "/goon buycap 1g50s | off  - quick-buy cap for the item open at the AH (/goon quickbuy for the macro)",
  "/goon quantity 20 | 1  (or /goon quant)  - quick buy skips listings smaller than that (1 takes any size)",
  "/goon sell <item> <price each> [x20] [short|medium|long]  - post it at the AH in one press (put it in a macro)",
  "/goon sell save [<item> <price each> [x5]]  - keep a price and stack size: click it on the Quick sell panel at the AH, or /goon sell <item>  |  sell list|remove <item>|panel on|off|reset",
  "/goon search <item>  - search the AH for it  |  search add [<item>]  - keep it on the Quick search panel at the AH (the search box when you leave it out)  |  search list|remove <item>|panel on|off|reset",
  "/goon buypopup move  - drag a box to where the AH Buy popup should open (reset puts it back)",
  "/goon ladder  - buy and post from Market Depth on the Chart tab (AH open)  |  /goon ladder debug",
  "/goon price <item>  - every source behind its price  |  /goon share on|off  - your P&L totals on the guild leaderboard",
  "/goon data  - Goonberg Data: daily Blizzard prices for your market  |  on|off  |  normal|pvp|rp|rppvp|auto (your ruleset)",
  "/goon import  - pull price history from Auctionator (also automatic at login; /goon import off)",
  "/goon import file  - add the price history in a shared file (someone's GoonbergShare.lua)",
  "/goon goblins  - preview all 20 goblin cards (on a flight path; Flight Path Casino > Goblins)",
  "/goon casino  - the Flight Path Casino, on a flight path only: Goon Slots, Blackjack and Roulette for play chips (/goon casino off: no banner on flights)",
  "/goon tsm  - TradeSkillMaster prices on tooltips and in crafting | /goon tsm on|off|<price source>",
  "/goon scale 0.9  |  /goon scale reset  - window size (or drag its corner)",
  "/goon skin goonberg|win95|win95dark|classic  - the window's look: goonberg.io's terminal, Windows 95 (light or dark), or the game's own (after a /reload)",
}

SLASH_GOONBERG1 = "/goon"
SLASH_GOONBERG2 = "/goonberg"
-- /goon price: every source behind an item's price, so a wrong number can be traced
function FI:ExplainPrice(id, forgetVendor)
  local it = self:Item(id)
  local now = time()
  local function ago(t)
    if not t then return "never" end
    local a = now - t
    if a < 3600 then return math.floor(a / 60) .. " min ago" end
    if a < 86400 then return math.floor(a / 3600) .. " h ago" end
    return math.floor(a / 86400) .. " d ago"
  end
  self:Print("Price of %s (item %d):", self:ItemLink(id) or self:ItemName(id) or "?", id)
  if forgetVendor and self.Crafting:VendorPrice(id) then
    self.db.vendor = self.db.vendor or {}
    -- (false, not nil, for a built-in price: nil would bring the built-in one straight back)
    if self.Crafting.VENDOR_BASE[id] then self.db.vendor[id] = false else self.db.vendor[id] = nil end
    self:Print("  Vendor price forgotten.")
    self:Fire("FI_DATA_MERGED", "vendor")
  end
  if not it then
    self:Print("  Never seen on the AH.")
  else
    local src = self.Crafting.PriceSource and self.Crafting.PriceSource(it) or "?"
    self:Print("  Current market price: %s  (from %s, %s)", self.Money(it.mkt or 0),
      src == "scan" and "your scan" or src == "guild" and "a guildmate's scan"
        or src == self.Pack.SOURCE and "Blizzard's auction house data" or (src .. ", the lowest listing it saw that day"),
      ago(math.max(it.seen or 0, it.imported or 0)))
    if it.seen then
      self:Print("  Last seen listed: %s  ·  %s listed%s", ago(it.seen), self.Number(it.qty or 0),
        it.min and ("  ·  lowest " .. self.Money(it.min)) or "")
    end
    if it.d and it.dt and #it.d >= 2 then
      local lv = {}
      for i = 1, math.min(#it.d, 8), 2 do lv[#lv + 1] = ("%s x%d"):format(self.Money(it.d[i]), it.d[i + 1]) end
      self:Print("  Cheapest listings (%s): %s", ago(it.dt), table.concat(lv, ", "))
    end
    local h = it.h or {}
    local pts = {}
    for i = #h - 3, math.max(1, #h - 4 * 4 + 1), -4 do
      if h[i] then pts[#pts + 1] = ("%s %s"):format(date("%b %d %H:%M", h[i]), h[i + 1] > 0 and self.Money(h[i + 1]) or "none listed") end
    end
    if #pts > 0 then self:Print("  History (newest first): %s", table.concat(pts, "  ·  ")) end
  end
  local vendor, vendorFrom = self.Crafting:VendorPrice(id)
  if vendor then
    if vendorFrom == "seen" then
      self:Print("  Vendor price recorded: %s  (|cffe8b84acrafting uses it when it's cheaper than the AH|r; wrong? /goon price [item] forget vendor)", self.Money(vendor))
    else
      self:Print("  Vendor price, built in: %s  (|cffe8b84acrafting uses it when it's cheaper than the AH|r; open the vendor once and Goonberg reads your own; wrong? /goon price [item] forget vendor)", self.Money(vendor))
    end
  end
  local tsm = self.TSM:Price(id)
  if tsm then self:Print("  TradeSkillMaster (%s): %s", self.TSM:Source(), self.Money(tsm)) end
  local p, from, _, how = self.Crafting:ReagentPrice(id, 1)
  local sell = self.Crafting:SellPrice(id)
  self:Print("  Crafting uses: buying %s (%s)  ·  selling %s", p and self.Money(p) or "no price",
    from == "vendor" and "vendor" or (how or "-"), sell and self.Money(sell) or "no price")
end

SlashCmdList.GOONBERG = function(msg)
  msg = msg or ""
  local cmd, rest = msg:match("^%s*(%S*)%s*(.-)%s*$")
  cmd = (cmd or ""):lower()

  if cmd == "" then
    FI.UI:Toggle()
  elseif cmd == "overview" then
    FI.UI:Show("overview")
  elseif cmd == "rare" then
    local arg = rest:lower()
    local st = FI.settings
    if arg == "off" or arg == "on" then
      st.rareAlerts = arg == "on"
      return FI:Print("Rare find pop-ups are now %s.", arg)
    end
    local pct = arg:match("^(%d+)%%?$")
    local gold = tonumber(arg:match("^min%s+([%d%.]+)") or "") -- ("1..2" isn't a number)
    local days = arg:match("^days%s+(%d+)")
    if pct then st.rarePct = math.max(5, math.min(90, tonumber(pct))) / 100 end
    if gold then st.rareMinGold = math.floor(tonumber(gold) * 10000) end
    if days then st.rareMinDays = math.max(2, tonumber(days)) end
    local p, g, d = FI.Deals:RareSettings()
    FI:Print("Rare finds: at least %d%% under the usual price and under its cheapest-typical price, worth %s+, seen on %d+ days. Pop-ups %s.",
      math.floor(p * 100 + 0.5), FI.Money(g), d, st.rareAlerts == false and "off" or "on")
    if not (pct or gold or days) then FI.DealsTab.kind = "Rare"; FI.UI:Show("deals") end
  elseif cmd == "loot" then
    FI.UI:Show("loot")
  elseif cmd == "deals" then
    local arg = rest:lower()
    if arg == "alert on" or arg == "alert off" then
      FI.settings.dealAlerts = arg == "alert on"
      return FI:Print("Deal alerts are now %s.", arg:sub(7))
    end
    if arg == "guildalerts on" or arg == "guildalerts off" then
      FI.settings.guildDealAlerts = arg == "guildalerts on" or nil
      return FI:Print("Deal pop-ups after a guildmate's scan are now %s. (Your own scans always %s.)",
        arg:sub(13), FI.settings.dealAlerts == false and "stay quiet: deal alerts are off" or "pop up")
    end
    local gold = tonumber(arg:match("^alert%s+([%d%.]+)") or "") -- ("1..2" isn't a number)
    if gold then
      FI.settings.dealAlertGold = math.floor(tonumber(gold) * 10000)
      FI.settings.dealAlerts = true
      return FI:Print("Deal alerts fire when new deals add up to %s.", FI.Money(FI.settings.dealAlertGold))
    end
    FI.UI:Show("deals")
  elseif cmd == "craft" or cmd == "crafting" then
    FI.UI:Show("craft")
  elseif cmd == "pnl" and rest:lower() == "check" then
    -- count what you have now and write off what the P&L holds beyond it
    local n, why = FI.Ledger:Reconcile()
    if n then
      FI:Print(n > 0 and ("P&L check: wrote off %d item%s you no longer have."):format(n, n == 1 and "" or "s")
        or "P&L check: everything the P&L holds is in your bags, bank, mail or auctions.")
    else
      FI:Print("P&L check couldn't run: %s", why or "unknown")
    end
  elseif cmd == "pnl" and (rest:lower() == "use" or rest:lower():match("^use%s+")) then
    local arg = rest:match("^[Uu][Ss][Ee]%s*(.-)%s*$") or ""
    if arg == "" then
      return FI:Print("Usage: /goon pnl use <item> [count]")
    end
    local head, tail = arg:match("^(.-)%s+(%d+)$")
    local hasLink = head and head:find("%[.-%]")
    local ok, matched, qty
    if hasLink then
      ok, matched, qty = FI.Ledger:MarkUsed(head, tonumber(tail))
    else
      ok, matched, qty = FI.Ledger:MarkUsed(arg)
      if not ok and head and head ~= "" then
        ok, matched, qty = FI.Ledger:MarkUsed(head, tonumber(tail))
      end
    end
    if ok then
      FI:Print("P&L: %d %s marked as used yourself.", qty, matched)
    else
      FI:Print("%s", matched)
    end
  elseif cmd == "pnl" then
    FI.UI:Show("pnl")
  elseif cmd == "ledger" then
    FI.UI:Show("ledger")
  elseif cmd == "income" or cmd == "books" or cmd == "report" or cmd == "player" then
    FI.Books:Command(cmd, rest)
  elseif cmd == "partner" or cmd == "link" then
    -- a shared ledger with one guildmate: /goon partner <name> | accept | decline | unlink | sync | split 50
    FI.Partner:Command(rest)
  elseif cmd == "chart" then
    local id = FI:FindItem(rest)
    FI.ChartTab.view = "Chart"
    FI.UI:ShowItem(id)
  elseif cmd == "des" or cmd == "profile" then
    local id = FI:FindItem(rest)
    if rest ~= "" and not id then return FI:Print("Couldn't find that item. Shift-click it into the command, or scan the AH first.") end
    FI.ChartTab.view = "Profile"
    FI.UI:ShowItem(id)
  elseif cmd == "share" then
    -- /goon share on|off: the guild leaderboard. /goon share: price history (Share.lua)
    local arg = rest:lower()
    if arg == "on" or arg == "off" then
      FI.Sync:SetSharing(arg == "on")
      FI:Print(arg == "on" and "You're on your guild's leaderboard: guildmates see your P&L totals (today, 7 and 30 days), nothing else."
        or "Stopped sharing: your row is gone from your guild's leaderboard.")
    else
      FI.Share:Command()
    end
  elseif cmd == "salvager" then
    local D, arg = FI.Disenchant, (rest or ""):lower()
    if arg == "on" or arg == "off" then
      FI.settings.deSalvager = arg == "on"
      D:ForgetCache()
      FI:Print("Disenchant values %s.", arg == "on" and "now count the Arcane Salvager's boost (once measured)" or "are for normal disenchanting")
    elseif arg == "here" then
      FI.db.salvagerUntil = time() + 15 * 60
      FI:Print("Counting your disenchants in the next 15 minutes as at an Arcane Salvager.")
    end
    local boost, n = D:SalvagerBoost()
    if boost then
      FI:Print("Arcane Salvager: %+d%% materials, from %d of your disenchants there. Used for values: %s.",
        math.floor((boost - 1) * 100 + 0.5), n, FI.settings.deSalvager and "yes" or "no (/goon salvager on)")
    else
      FI:Print("Arcane Salvager: %d of %d disenchants there measured so far. Disenchant at one and Goonberg works out its boost.%s",
        n, D.SALVAGER_MIN, D:AtSalvager() and "" or " (Not at one now; if it isn't noticed, /goon salvager here.)")
    end
  elseif cmd == "lab" then
    FI.UI:Show("lab")
  elseif cmd == "scan" then
    FI.Scanner:Start(true)
  elseif cmd == "watch" and rest:lower():match("^export%f[%A]") then
    FI.Alerts:ExportCommand(rest:sub(7))
  elseif cmd == "watch" and rest:lower():match("^import%f[%A]") then
    FI.Alerts:ImportCommand(rest:sub(7))
  elseif cmd == "watch" or cmd == "unwatch" then
    local id = FI:FindItem(rest)
    -- (FindItem gives back any number typed: /goon watch 0 isn't an item)
    if not id or not FI.Alerts.ValidItem(id) then return FI:Print("Couldn't find that item. Shift-click it into the command, or scan the AH first.") end
    if cmd == "watch" then FI.Alerts:Watch(id) else FI.Alerts:Unwatch(id) end
  elseif cmd == "gold" then
    FI.Gold:Command(rest)
  elseif cmd == "bags" then
    -- the bags worth panel beside the game's backpack
    local arg = rest:lower()
    if arg == "on" or arg == "off" then
      FI.settings.bagValue = arg == "on" or false
    elseif arg == "reset" then
      FI.settings.bagValuePos = nil
    else
      return FI:Print("Your bags: %s at market (%s).", FI.Money(FI.Ledger:BagValue()), FI:MarketName())
    end
    if FI.BagValue then FI.BagValue:Refresh() end
    return FI:Print(arg == "reset" and "The bags worth panel is back beside your backpack."
      or ("The bags worth panel beside your backpack is now %s."):format(arg))
  elseif cmd == "bank" then
    -- what's in your bank (as of your last visit) at market prices
    if rest:lower() == "off" or rest:lower() == "on" then
      FI.settings.bankValue = rest:lower() == "on" or false
      if FI.settings.bankValue == false and FI.BankValue then FI.BankValue:Hide() end
      return FI:Print("The bank worth panel on the bank window is now %s.", rest:lower())
    end
    if rest:lower() == "reset" then
      FI.settings.bankValuePos = nil
      if FI.BankValue and FI.BankValue.frame and FI.BankValue.frame:IsShown() then FI.BankValue:Place() end
      return FI:Print("The bank worth panel is back under the bank window.")
    end
    local L = FI.Ledger
    local total, list, t = L:BankValue()
    if not total then return FI:Print("Open your bank at a banker once and it's counted from then on.") end
    FI:Print("Your bank: %s at market (%s), as of %s.", FI.Money(total), FI:MarketName(), FI.Ago and FI.Ago(t) or date("%b %d %H:%M", t))
    for i = 1, math.min(10, #list) do
      local e = list[i]
      FI:Print("  %s%s  %s", e.n > 1 and (e.n .. "x ") or "", FI:ItemLink(e.id) or FI:ItemName(e.id) or e.id, FI.Money(e.value))
    end
    local banks = L:Banks()
    if #banks > 1 then
      local sum = 0
      for _, b in ipairs(banks) do sum = sum + b.total end
      FI:Print("All your banks on this faction: %s (%d characters).", FI.Money(sum), #banks)
    end
  elseif cmd == "price" then
    -- where an item's price comes from: /goon price [item]  (add "forget vendor" to drop a vendor price)
    local forget = rest:lower():match("%s*forget vendor%s*$")
    if forget then rest = rest:gsub("%s*[Ff][Oo][Rr][Gg][Ee][Tt] [Vv][Ee][Nn][Dd][Oo][Rr]%s*$", "") end
    local id = FI:FindItem(rest)
    if not id then return FI:Print("Usage: /goon price [item]  (shift-click the item in)") end
    FI:ExplainPrice(id, forget)
  elseif cmd == "alert" then
    local itemText, dir, priceText = rest:match("^(.-)%s+(below)%s+(.+)$")
    if not itemText then itemText, dir, priceText = rest:match("^(.-)%s+(above)%s+(.+)$") end
    if not itemText then itemText, dir = rest:match("^(.-)%s+(clear)$") end
    local id = itemText and FI:FindItem(itemText)
    if not id then return FI:Print("Usage: /goon alert <item> below|above <price>, or /goon alert <item> clear") end
    if dir == "clear" then
      FI.Alerts:SetAlert(id, "below", nil)
      FI.Alerts:SetAlert(id, "above", nil)
      return FI:Print("Alerts cleared for %s.", FI:ItemName(id))
    end
    local copper = FI.ParseMoney(priceText)
    if not copper then return FI:Print("Couldn't read the price \"%s\". Try 3g50s or 3.5.", priceText) end
    FI.Alerts:SetAlert(id, dir, copper)
  elseif cmd == "post" then
    local itemText, channel = rest:match("^(.-)%s+(%a+)$")
    local chan = channel and channel:upper()
    if not (chan == "GUILD" or chan == "PARTY" or chan == "RAID" or chan == "SAY") then
      itemText, chan = rest, nil
    end
    FI.Alerts:Post(FI:FindItem(itemText), chan)
  elseif cmd == "scale" then
    local v = tonumber(rest)
    if rest:lower() == "reset" then
      FI.UI:ResetSize()
      return FI:Print("Window size, scale and position reset.")
    end
    if not v or v < 0.5 or v > 1.5 then return FI:Print("Usage: /goon scale 0.5 to 1.5 (now %.2f), or /goon scale reset", FI.db.scale or 1) end
    FI.UI:SetScale(v)
    FI:Print("Window scale set to %.2f.", v)
  elseif cmd == "de" or cmd == "disenchant" then
    if rest:lower() == "watch" then
      for _, id in ipairs(FI.Disenchant:Materials()) do FI.Alerts:Watch(id) end
      return FI:Print("Watching every disenchant material.")
    end
    local id = FI:FindItem(rest)
    if not id then return FI:Print("Usage: /goon de <item>  (or /goon de watch)") end
    local v, complete, parts = FI.Disenchant:Value(id, FI.Disenchant.LAST_KNOWN)
    if not parts then return FI:Print("%s can't be disenchanted.", FI:ItemName(id)) end
    FI:Print("%s disenchants for about %s%s:", FI:ItemLink(id) or FI:ItemName(id), FI.Money(v or 0), complete and "" or " (some materials not priced yet)")
    for _, p in ipairs(parts) do
      local pct = p.chance < 0.01 and ("%.1f"):format(p.chance * 100) or tostring(math.floor(p.chance * 100 + 0.5))
      local qty = p.qty % 1 == 0 and tostring(p.qty) or ("%.1f"):format(p.qty)
      local age = p.t and time() - p.t > 86400 and (" (price from " .. FI.Ago(p.t) .. ")") or ""
      DEFAULT_CHAT_FRAME:AddMessage(("   %s%%  %s x%s  %s%s%s"):format(pct, FI:ItemName(p.id), qty, p.price and FI.Money(p.price * p.qty) or "never priced", p.converted and " (as 3:1 essence)" or "", age))
    end
    local n = FI.Disenchant:Samples(id)
    DEFAULT_CHAT_FRAME:AddMessage(n > 0 and ("   Odds: the disenchanting table plus %d of your own disenchants of this kind of gear."):format(n)
      or "   Odds: the disenchanting table (your own disenchants refine them).")
  elseif cmd == "sync" then
    local arg = rest:lower()
    if arg == "on" or arg == "off" then
      FI.settings.guildSync = arg == "on"
      FI:Print("Guild sync is now %s.", arg)
    elseif arg == "history" then
      FI.Sync:RequestHistory(true)
    elseif arg == "catchup" then
      FI.Sync:RequestCatchup(FI:Realm().lastScan or (time() - 86400), true)
    elseif arg == "scan" then
      FI.Sync:RequestScan(true)
    else
      FI.Sync:Status()
    end
  elseif cmd == "sell" then
    FI.Sell:Command(rest)
  elseif cmd == "search" then
    FI.QuickSearch:Command(rest)
  elseif cmd == "buycap" then
    FI.QuickBuy:SetCap(rest)
  elseif cmd == "quant" or cmd == "quantity" or cmd == "buyqty" then
    FI.QuickBuy:SetMinQty(rest)
  elseif cmd == "ladder" then
    if rest:lower() == "debug" then
      FI.Ladder:Debug()
    else
      FI:Print("The price ladder is Market Depth on the Chart tab. With the Auction House open: click a price to buy everything up to it, right-click to post just under it. Gear is bought at the Auction House.")
    end
  elseif cmd == "quickbuy" then
    local sub, subArg = rest:match("^(%S+)%s*(.*)$")
    sub = (sub or ""):lower()
    if sub == "debug" then
      FI.QuickBuy:Debug()
    elseif sub == "mode" then
      FI.QuickBuy:SetMode(subArg)
    elseif sub == "sweep" then
      FI.QuickBuy:SetSweep(subArg)
    else
      FI:Print("Quick buy (%s mode, sweep %s): open any item at the AH, set a cap with /goon buycap 1g50s, and press a one-line macro:",
        FI.QuickBuy:Mode(), FI.QuickBuy:SweepEnabled() and "on" or "off")
      FI:Print("/click GoonBuy")
      FI:Print("Each press refreshes or, when there's something at or under your cap, buys it (all of it up to your cap, with sweep on).")
      FI:Print("Options: /goon quant 20, /goon quickbuy sweep on|off, /goon quickbuy mode direct|popup, /goon quickbuy debug, /goon log.")
      if FI.QuickBuy:Mode() == "popup" then
        FI:Print("Popup mode needs the longer macro: /click GoonBuy, /click GoonBuyRow LeftButton 1, /click GoonBuyBtn LeftButton 1, /click GoonBuyOk LeftButton 1.")
      end
    end
  elseif cmd == "log" or cmd == "diag" then
    local sub, subArg = rest:match("^(%S+)%s*(.*)$")
    sub = (sub or ""):lower()
    if sub == "clear" then
      FI.Log:Clear()
      FI:Print("Diagnostic log cleared.")
    elseif sub == "live" then
      FI.Log:SetLive(subArg)
    else
      FI.LogUI:Show(sub ~= "" and sub or nil)
    end
  elseif cmd == "buypopup" then
    if rest:lower() == "reset" then
      FI.AuctionPopups:Reset()
    elseif rest:lower() == "move" then
      FI.AuctionPopups:ShowPlacer()
    else
      FI:Print("Hold Alt and drag the Auction House's buy popup (or any popup at the AH) by its background; it opens there from then on. /goon buypopup reset puts them back.")
    end
  elseif cmd == "sales" then
    local arg = rest:lower()
    if arg == "on" or arg == "off" then
      FI.settings.saleAlerts = arg == "on"
      FI:Print("Sale messages in chat are now %s.", arg)
    elseif arg == "debug" then
      FI.settings.salesDebug = not FI.settings.salesDebug
      FI:Print("Auction chat debug is now %s: chat lines that mention an auction are shown raw.", FI.settings.salesDebug and "on" or "off")
    else
      FI:Print("Sale messages in chat are %s (/goon sales on|off).", FI.settings.saleAlerts == false and "off" or "on")
    end
  elseif cmd == "casino" then
    FI.CasinoUI:Command(rest)
  elseif cmd == "looter" then
    FI.Looter:Command(rest)
  elseif cmd == "goblins" then
    FI.CasinoUI:Command("goblins")
  elseif cmd == "admin" then
    FI.GoblinsUI:Admin(rest)
  elseif cmd == "tsm" then
    FI.TSM:Command(rest)
  elseif cmd == "import" then
    if rest:lower() == "off" or rest:lower() == "on" then
      FI.settings.importAuctionator = rest:lower() == "on"
      return FI:Print("Auctionator import at login is now %s.", rest:lower())
    end
    if rest:lower() == "file" then return FI.Import:RunFile() end
    FI.Import:Run(true)
  elseif cmd == "data" or cmd == "market" then
    FI.Pack:Command(rest)
  elseif cmd == "minimap" then
    local arg = rest:lower()
    if arg == "reset" then
      FI.db.minimap = nil
      FI:SetMinimapButton(false); FI:SetMinimapButton(true)
      return FI:Print("Minimap button moved back under the minimap.")
    end
    FI:SetMinimapButton(onOff(arg, FI.settings.minimapButton))
    FI:Print("Minimap button is now %s.", FI.settings.minimapButton and "shown" or "hidden")
  elseif cmd == "layout" then
    FI.UI:CheckLayout()
  elseif cmd == "options" then
    FI.UI:ShowOptions()
  elseif cmd == "language" or cmd == "lang" then
    local arg = rest:lower()
    local codes = { auto = "auto", en = "enUS", zh = "zhCN", cn = "zhCN", de = "deDE", es = "esES" }
    if codes[arg] then return FI:SetLanguage(codes[arg]) end
    FI.Tr("") -- (loads the language's table, if it hasn't been yet)
    local L = FI.Locale
    local pick = FI.settings.language or "auto"
    local line = ("Language: %s (picked: %s)"):format(FI:Language(), pick)
    if L.count then line = line .. (", %d phrases loaded"):format(L.count) end
    if L.problem then line = line .. ". English is shown because " .. L.problem end
    if pick ~= "auto" and pick ~= FI:Language() and not L.problem then line = line .. ". Type /reload to switch" end
    FI:Print(line .. ". /goon language auto (the game's), en, zh, de or es.")
  elseif cmd == "skin" or cmd == "theme" then
    local arg = rest:lower()
    if FI.SKINS[arg] then return FI:SetSkin(arg) end
    FI:Print("Skin: %s. /goon skin goonberg (goonberg.io's terminal look), /goon skin win95 (Windows 95), /goon skin win95dark (Windows 95, dark) or /goon skin classic (the game's own).", FI:SkinName())
  elseif cmd == "autoscan" or cmd == "dock" or cmd == "sound" or cmd == "tooltip" then
    local key = cmd == "autoscan" and "autoScan" or cmd
    FI.settings[key] = onOff(rest:lower(), FI.settings[key])
    FI:Print("%s is now %s.", cmd, FI.settings[key] and "on" or "off")
  else
    FI:Print("Commands:")
    for _, line in ipairs(help) do DEFAULT_CHAT_FRAME:AddMessage("  " .. line) end
  end
end

SLASH_GOONBERGCRAFT1 = "/goon2"
SlashCmdList.GOONBERGCRAFT = function() FI.UI:Show("craft") end

function GoonbergTerminal_OnAddonCompartmentClick()
  FI.UI:Toggle()
end
