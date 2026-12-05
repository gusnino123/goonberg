-- Goonberg Terminal: Settings tab. Every on/off option in one place, in two columns
-- that scroll: the look, tooltips, alerts, the AH panels and quick buy, data and
-- sharing, the casino and diagnostics. Each one is the same setting its slash command
-- changes (named in its hover), and the tab reads them again each time it's shown.
---@type string, GoonbergTerminal
local _, FI = ...
---@class GT.SettingsTab
local S = {}
FI.SettingsTab = S
local W = FI.Widgets
local C = FI.colors

local PAD, ROW, INDENT, HEAD, GAP = 16, 26, 18, 22, 14

local function st() return FI.settings end
-- settings that are on unless turned off (nil = never touched = on)
local function onUnlessOff(key)
  return function() return st()[key] ~= false end
end
local function plain(key)
  return function(on) st()[key] = on end
end

-- The sections, column by column: { heading, { entries } }. An entry is a toggle
-- { label, hint, get, set, indent? }, a button { button = label, hint, onClick } or a
-- dropdown { dropdown = entries, label, width, note, hint, get, set }.
local function sections()
  local tooltipLines = {}
  for _, line in ipairs(FI.TOOLTIP_LINES or {}) do
    tooltipLines[#tooltipLines + 1] = { line.label, line.hint,
      function()
        local lines = st().tooltipLines
        return not lines or lines[line.key] ~= false
      end,
      function(on)
        st().tooltipLines = st().tooltipLines or {}
        st().tooltipLines[line.key] = on
      end, true }
  end
  local tooltip = { { "Show Goonberg prices on item tooltips", "Off: Goonberg adds nothing to tooltips.\n\n/goon tooltip on|off",
    function() return st().tooltip and true or false end, plain("tooltip") } }
  for _, e in ipairs(tooltipLines) do tooltip[#tooltip + 1] = e end

  local left = {
    { "Appearance", {
      { dropdown = {
          { "The game's own", "classic" },
          { "Goonberg terminal", "goonberg" },
          { "Windows 95", "win95" },
          { "Windows 95, dark", "win95dark" },
        }, label = "Skin", width = 170, note = "Shows after a /reload.",
        hint = "The window's look.\n\nThe game's own: Blizzard's buttons, tabs and frames.\nGoonberg terminal: goonberg.io's style, IBM Plex Mono, amber labels, square everything.\nWindows 95: silver buttons with 3D edges, a navy title bar, white lists and black text.\nWindows 95, dark: the same in charcoal, with light text on near-black lists.\n\n/goon skin classic|goonberg|win95|win95dark",
        get = function() return FI:SkinName() end,
        set = function(v) FI:SetSkin(v) end },
    } },
    { "Window", {
      { "Open beside the Auction House", "The window opens next to the AH when you open it, and closes with it.\n\n/goon dock on|off",
        function() return st().dock and true or false end, plain("dock") },
      { "Scan when the Auction House opens", "A full scan starts by itself whenever Blizzard's limit allows one (every 15 minutes).\n\n/goon autoscan on|off",
        function() return st().autoScan and true or false end, plain("autoScan") },
      { "Minimap button", "The coin button under the minimap: click opens the window.\n\n/goon minimap on|off (reset puts it back under the minimap)",
        function() return st().minimapButton ~= false end,
        function(on) FI:SetMinimapButton(on) end },
      { button = "Reset window size and position", hint = "Back to the standard size, scale 1, in the middle of the screen (/goon scale reset).",
        onClick = function() FI.UI:ResetSize() end },
    } },
    { "Item Tooltip", tooltip },
    { "Price Data and Sharing", {
      { "Guild sync", "Swap scans with guildmates who run Goonberg: everyone's prices stay fresh from anyone's scan.\n\n/goon sync on|off",
        onUnlessOff("guildSync"), plain("guildSync") },
      { "Show my P&L on the guild leaderboard", "Guildmates see your P&L totals (today, 7 and 30 days), nothing else.\n\n/goon share on|off",
        function() return FI.Sync and FI.Sync:Sharing() and true or false end,
        function(on) FI.Sync:SetSharing(on) end },
      { "Goonberg Data (daily Blizzard prices)", "With the Goonberg Data addon installed, daily prices for every item on your market. Turning it back on may need a /reload.\n\n/goon data on|off",
        function() return st().pack ~= false end,
        function(on) FI.Pack:Command(on and "on" or "off") end },
      { "TradeSkillMaster prices", "With TSM installed: its market value on tooltips, and in crafting for anything Goonberg has no recent price for. Never saved or sent.\n\n/goon tsm on|off (or /goon tsm <price source>)",
        function() return st().tsm ~= false end,
        function(on) FI.TSM:Command(on and "on" or "off") end },
      { "Import Auctionator's history at login", function()
          if not FI.Import:Available() then return "Auctionator isn't loaded. With it installed, Goonberg adds every day of prices it remembers to your charts." end
          local last = FI.db.lastImport
          return "Adds every day of prices Auctionator remembers to your charts, never over a day you scanned yourself.\n\n/goon import on|off"
            .. (last and ("\n\nLast import: %s."):format(FI.Ago(last)) or "")
        end,
        onUnlessOff("importAuctionator"), plain("importAuctionator") },
      { button = "Import from Auctionator now", hint = "Reads Auctionator's price history again, every item (/goon import).",
        onClick = function() FI.Import:Run(true) end },
      { button = "Import a shared history file", hint = "Fills your charts from someone else's history on your market.\n\n1. They type /goon share and log out.\n2. They send you WTF\\Account\\<account>\\SavedVariables\\GoonbergShare.lua.\n3. With the game closed, put it in that folder on your PC (replacing yours).\n4. Log in and click this (/goon import file).\n\nOnly prices for your market are read. Your own scans and current prices are kept.",
        onClick = function() FI.Import:RunFile() end },
    } },
  }

  local right = {
    { "Alerts", {
      { "Alert sound", "A sound when a watched price or a deal alert fires.\n\n/goon sound on|off",
        function() return st().sound and true or false end, plain("sound") },
      { "Flash the screen", "The screen edge flashes when a watched price alert fires.",
        onUnlessOff("flash"), plain("flash") },
      { "Watchlist alerts in chat", "A chat line when an item you watch goes below or above your alert price.",
        onUnlessOff("chatAlerts"), plain("chatAlerts") },
      { "Deal pop-ups", "A pop-up after a scan when new deals add up to your threshold (/goon deals alert 10 sets it in gold).\n\n/goon deals alert on|off",
        onUnlessOff("dealAlerts"), plain("dealAlerts") },
      { "Also after a guildmate's scan", "Deal pop-ups for scans that come from guildmates too, not only your own.\n\n/goon deals guildalerts on|off",
        function() return st().guildDealAlerts and true or false end,
        function(on) st().guildDealAlerts = on or nil end, true },
      { "Rare find pop-ups", "A pop-up when a scan finds something far under its usual price (/goon rare sets how far).\n\n/goon rare on|off",
        onUnlessOff("rareAlerts"), plain("rareAlerts") },
      { "Sale messages in chat", "When one of your auctions sells, the chat line says how many and for how much.\n\n/goon sales on|off",
        onUnlessOff("saleAlerts"), plain("saleAlerts") },
    } },
    { "Auction House", {
      { "Quick sell panel", "The panel beside the AH: one click posts an item at its saved price and stack size.\n\n/goon sell panel on|off",
        onUnlessOff("sellPanel"), function(on) st().sellPanel = on; FI:Fire("FI_SELL_PRESETS") end },
      { "Quick search panel", "The panel under Quick sell: one click runs a saved search.\n\n/goon search panel on|off",
        onUnlessOff("searchPanel"), function(on) st().searchPanel = on; FI:Fire("FI_QUICK_SEARCH") end },
      { "Quick buy without the popup", "On: /click GoonBuy buys outright, no Buy popup. Off: it opens the game's Buy popup and a second press confirms (needs the 4-line macro, see /goon quickbuy).\n\n/goon quickbuy mode direct|popup",
        function() return FI.QuickBuy:Mode() == "direct" end,
        function(on) FI.QuickBuy:SetMode(on and "direct" or "popup") end },
      { "Quick buy everything under the cap", "On: one press buys every listing at or under your cap (as much as your gold covers). Off: only the cheapest listing.\n\n/goon quickbuy sweep on|off",
        function() return FI.QuickBuy:SweepEnabled() end,
        function(on) FI.QuickBuy:SetSweep(on and "on" or "off") end },
    } },
    { "Worth Panels", {
      { "Bags worth panel", "What your bags are worth at market, beside your backpack (Alt + drag moves it).\n\n/goon bags on|off",
        onUnlessOff("bagValue"), function(on) st().bagValue = on; if FI.BagValue then FI.BagValue:Refresh() end end },
      { "Bank worth panel", "What your bank is worth at market, on the bank window (Alt + drag moves it).\n\n/goon bank on|off",
        onUnlessOff("bankValue"), function(on) st().bankValue = on; if not on and FI.BankValue then FI.BankValue:Hide() end end },
    } },
    { "Disenchanting", {
      { "I disenchant at an Arcane Salvager", function()
          local boost, n = FI.Disenchant:SalvagerBoost()
          return boost and ("Disenchant values count the Salvager's boost: %+d%% materials, measured on %d of your disenchants there."):format(math.floor((boost - 1) * 100 + 0.5), n)
            or ("The Salvager's boost isn't known yet: %d of %d disenchants there measured. Disenchant at one and Goonberg works it out; values stay normal until then."):format(n, FI.Disenchant.SALVAGER_MIN)
        end,
        function() return st().deSalvager and true or false end,
        function(on) st().deSalvager = on; FI.Disenchant:ForgetCache(); FI.Deals:Run() end },
    } },
    { "Flight Path Casino", {
      { "Offer the casino on flight paths", "A small banner when you take a flight path: Play opens Goon Slots and Blackjack (play chips only, never gold). /goon casino opens it mid-flight too; it never opens on the ground.\n\n/goon casino on|off",
        onUnlessOff("casino"), plain("casino") },
      { "Casino sounds", "The reels, wins and the jackpot use the game's own sounds. Off: the casino is silent.",
        onUnlessOff("casinoSound"), plain("casinoSound"), true },
    } },
    { "Income", {
      { "Last week's report at the first login of a week", "A summary of last week's gold in and out, shown once each week.",
        onUnlessOff("weekReport"), function(on) st().weekReport = on and true or false end },
    } },
    { "Diagnostics", {
      { "Echo the diagnostic log in chat", "Every quick buy and auction read event also goes to chat as it happens.\n\n/goon log live on|off",
        function() return st().logLive and true or false end, plain("logLive") },
      { button = "Open the diagnostic log", hint = "What quick buy and your auction reads did, with the game's errors, ready to copy (/goon log).",
        onClick = function() FI.LogUI:Show() end },
    } },
  }
  return left, right
end

local function hover(region, hint)
  if not hint then return end
  region:HookScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine(type(hint) == "function" and hint() or hint, 1, 1, 1, true)
    GameTooltip:Show()
  end)
  region:HookScript("OnLeave", GameTooltip_Hide)
end

-- one column of sections; returns its height
local function buildColumn(col, list, toggles, dropdowns)
  local y = 0
  for i, sec in ipairs(list) do
    if i > 1 then y = y - GAP end
    local head = W.Heading(col, sec[1])
    head:SetPoint("TOPLEFT", 0, y)
    y = y - HEAD
    for _, e in ipairs(sec[2]) do
      if e.dropdown then
        local d = W.Dropdown(col, e.dropdown, function(v)
          e.set(v)
          C_Timer.After(0, function() if S.frame and S.frame:IsShown() then S:Refresh() end end)
        end, e.width or 160, e.label)
        d:SetPoint("TOPLEFT", 0, y)
        d.get = e.get
        if e.hint then
          d:SetTooltip(function(tip) tip:AddLine(e.hint, 1, 1, 1, true) end)
        end
        if e.note then
          local note = W.Text(col, W.SIZE.hint, C.muted)
          note:SetPoint("LEFT", d, "RIGHT", 10, 0)
          note:SetText(e.note)
        end
        dropdowns[#dropdowns + 1] = d
        y = y - ROW - 6
      elseif e.button then
        local b = W.Button(col, e.button, nil, 22)
        b:SetPoint("TOPLEFT", 0, y - 2)
        b:SetScript("OnClick", e.onClick)
        hover(b, e.hint)
        y = y - ROW - 2
      else
        local get, set = e[3], e[4]
        local t
        t = W.Toggle(col, e[1], function(on)
          set(on)
          -- some settings refuse or print and change something else: show what's saved
          C_Timer.After(0, function() if S.frame and S.frame:IsShown() then S:Refresh() end end)
        end)
        t:SetPoint("TOPLEFT", e[5] and INDENT or 0, y)
        t.get = get
        hover(t, e[2])
        toggles[#toggles + 1] = t
        y = y - ROW
      end
    end
  end
  return -y
end

function S:Build(parent)
  local tab = CreateFrame("Frame", nil, parent)
  tab:SetAllPoints()
  self.frame = tab
  self.toggles = {}
  self.dropdowns = {}

  local title = W.PanelTitle(tab, "Settings")
  title:SetPoint("TOPLEFT", PAD, -PAD)
  local note = W.Text(tab, W.SIZE.hint, C.muted)
  note:SetPoint("LEFT", title, "RIGHT", 14, 0)
  note:SetText("Hover an option for what it does and its slash command.")

  -- the scrolling area under the title: the game's scroll frame with its bar where it
  -- has one, else the mouse wheel alone
  local scroll
  if W.HasTemplate("UIPanelScrollFrameTemplate") then
    scroll = CreateFrame("ScrollFrame", nil, tab, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", PAD, -PAD - 30)
    scroll:SetPoint("BOTTOMRIGHT", -PAD - 22, PAD)
  else
    scroll = CreateFrame("ScrollFrame", nil, tab)
    scroll:SetPoint("TOPLEFT", PAD, -PAD - 30)
    scroll:SetPoint("BOTTOMRIGHT", -PAD, PAD)
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", function(self, delta)
      local max = math.max(0, (self:GetScrollChild():GetHeight() or 0) - (self:GetHeight() or 0))
      self:SetVerticalScroll(math.max(0, math.min(max, self:GetVerticalScroll() - delta * 40)))
    end)
  end
  self.scroll = scroll
  local child = CreateFrame("Frame", nil, scroll)
  child:SetSize(800, 100)
  scroll:SetScrollChild(child)
  self.child = child

  local left, right = sections()
  local colL = CreateFrame("Frame", nil, child)
  colL:SetPoint("TOPLEFT", 4, -4)
  local colR = CreateFrame("Frame", nil, child)
  colR:SetPoint("TOPLEFT", child, "TOP", 8, -4)
  local hL = buildColumn(colL, left, self.toggles, self.dropdowns)
  local hR = buildColumn(colR, right, self.toggles, self.dropdowns)
  colL:SetSize(1, hL)
  colR:SetSize(1, hR)
  self.contentHeight = math.max(hL, hR) + 12

  tab.Refresh = function() S:Refresh() end
  return tab
end

function S:Refresh()
  if not self.frame then return end
  local w = self.scroll:GetWidth()
  if w and w > 0 then self.child:SetWidth(w) end
  self.child:SetHeight(self.contentHeight)
  -- shows what's saved each time (a slash command may have changed it)
  for _, t in ipairs(self.toggles) do
    local ok, on = pcall(t.get)
    t:SetOn(ok and on)
  end
  for _, d in ipairs(self.dropdowns) do
    local ok, v = pcall(d.get)
    if ok then d:Select(v) end
  end
end
