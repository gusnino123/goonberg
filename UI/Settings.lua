-- Goonberg Terminal: Settings tab. Every on/off option, a category at a time: a row of
-- categories across the top (General, Tooltips, Auction House, Alerts, Panels, Data,
-- Extras), each one a page that fits without scrolling, and a search box at the end of
-- the row that looks through all of them. Each option is the same setting its slash
-- command changes (named in its hover), and the tab reads them again each time it's
-- shown. An option that does nothing while another is off is dimmed (it can still be
-- set), and one that needs an addon you don't have says so beside it.
---@type string, GoonbergTerminal
local _, FI = ...
---@class GT.SettingsTab
local S = {}
FI.SettingsTab = S
local W = FI.Widgets
local C = FI.colors

local PAD, ROW, INDENT, HEAD, GAP = 16, 26, 18, 22, 14
local DIM = 0.45  -- an option that does nothing right now
local TAB_H = 26
-- the search box, at its widest and narrowest; the menu of categories that don't fit
local SEARCH_W, SEARCH_MIN, MORE_W, TAB_GAP = 200, 120, 130, 4

local function st() return FI.settings end
-- settings that are on unless turned off (nil = never touched = on)
local function onUnlessOff(key)
  return function() return st()[key] ~= false end
end
local function plain(key)
  return function(on) st()[key] = on end
end

-- The pages, in the order of their row. A section is { heading, { entries } }. An entry
-- is a toggle { label, hint, get, set, indent? }, a button { button = label, hint,
-- onClick } or a dropdown { dropdown = entries, label, width, note, hint, get, set }. A
-- toggle or a button can also have: needs (a function: false dims it, as it does nothing
-- just now), status (a function: a few words shown beside it, or nil) and, on a button,
-- done (what it says beside it for a moment once pressed).
local function pages()
  -- beside an option for an addon that isn't there
  local function missing(installed)
    return function() if not installed() then return "Not installed" end end
  end
  -- (on with the bank open: the panel shows now, not at the next visit)
  local function setBankPanel(on)
    st().bankValue = on
    local panel, bank = FI.BankValue, _G.BankFrame
    if not panel then return end
    if not on then panel:Hide() elseif bank and bank:IsShown() then panel:Show() end
  end
  local function tooltipOn() return st().tooltip and true or false end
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
      end, true, needs = tooltipOn }
  end
  local tooltip = { { "Show Goonberg prices on item tooltips", "Off: Goonberg adds nothing to tooltips.\n\n/goon tooltip on|off",
    tooltipOn, plain("tooltip") },
    { label = "Show item prices", dropdown = { "Always", "Shift", "Ctrl", "Alt" },
      get = function() return st().tooltipModifier or "Always" end,
      set = function(v) st().tooltipModifier = v end,
      hint = "Hold the selected key while hovering an item. Hold Shift as well for details, or Ctrl when Shift is the selected key. Re-hover the item if the tooltip does not refresh." } }
  for _, e in ipairs(tooltipLines) do tooltip[#tooltip + 1] = e end

  -- a page: { name, left column, right column }, a column a list of sections. A page
  -- whose labels run long in some language has one column.
  return {
    { "General", {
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
        { dropdown = (function()
            -- (Locale.LIST is { code, name }; a dropdown wants { name, value })
            local list = {}
            for i, l in ipairs(FI.Locale.LIST) do list[i] = { l[2], l[1] } end
            return list
          end)(), label = "Language", width = 170, note = "Shows after a /reload.",
          hint = "The language Goonberg Terminal is shown in. Game language: the one your game is in, if Goonberg has it (Simplified Chinese, German and Spanish), else English. Item names always come from the game.\n\n/goon language auto|en|zh|de|es",
          get = function() return FI.settings.language or "auto" end,
          set = function(v) FI:SetLanguage(v) end },
      } },
      { "Window", {
        { "Minimap button", "The coin button under the minimap: click opens the window.\n\n/goon minimap on|off (reset puts it back under the minimap)",
          function() return st().minimapButton ~= false end,
          function(on) FI:SetMinimapButton(on) end },
        { button = "Reset window size and position", hint = "Back to the standard size, scale 1, in the middle of the screen (/goon scale reset).",
          onClick = function() FI.UI:ResetSize() end, done = "Back to default." },
        { button = "Reset panel positions", hint = "Everything of Goonberg's you've dragged somewhere goes back where it started: the bags and bank worth panels, GoonbergLooter, the Quick sell and Quick search panels, the panel under the target frame, the AH popups, the casino and the minimap button.", done = "Back to default.",
          onClick = function() FI.UI:ResetPanels() end },
      } },
    }, {
      { "Diagnostics", {
        { "Echo the diagnostic log in chat", "Every quick buy and auction read event also goes to chat as it happens.\n\n/goon log live on|off",
          function() return st().logLive and true or false end, plain("logLive") },
        { button = "Open the diagnostic log", hint = "What quick buy and your auction reads did, with the game's errors, ready to copy (/goon log).",
          onClick = function() FI.LogUI:Show() end },
      } },
    } },
    { "Tooltips", {
      { "Item Tooltip", tooltip },
    }, {} },
    { "Auction House", {
      { "Auction House", {
        { "Open beside the Auction House", "The window opens next to the AH when you open it, and closes with it.\n\n/goon dock on|off",
          function() return st().dock and true or false end, plain("dock") },
        { "Scan when the Auction House opens", "A full scan starts by itself whenever Blizzard's limit allows one (every 15 minutes).\n\n/goon autoscan on|off",
          function() return st().autoScan and true or false end, plain("autoScan") },
        { "Quick sell panel", "The panel beside the AH: one click posts an item at its saved price and stack size.\n\n/goon sell panel on|off",
          onUnlessOff("sellPanel"), function(on) st().sellPanel = on; FI:Fire("FI_SELL_PRESETS") end },
        { "Quick search panel", "The panel under Quick sell: one click runs a saved search.\n\n/goon search panel on|off",
          onUnlessOff("searchPanel"), function(on) st().searchPanel = on; FI:Fire("FI_QUICK_SEARCH") end },
      } },
    }, {
      { "Quick Buy", {
        { "Quick buy without the popup", "On: /click GoonBuy buys outright, no Buy popup. Off: for stackable goods it opens the game's Buy popup and a second press confirms (needs the 4-line macro, see /goon quickbuy). Gear is bought outright on the press either way.\n\n/goon quickbuy mode direct|popup",
          function() return FI.QuickBuy:Mode() == "direct" end,
          function(on) FI.QuickBuy:SetMode(on and "direct" or "popup") end },
        { "Quick buy everything under the cap", "On: one press buys every listing at or under your cap (as much as your gold covers). Off: only the cheapest listing.\n\n/goon quickbuy sweep on|off",
          function() return FI.QuickBuy:SweepEnabled() end,
          function(on) FI.QuickBuy:SetSweep(on and "on" or "off") end, true, needs = function() return FI.QuickBuy:Mode() == "direct" end },
        { button = "Move the AH buy popup", hint = "A box you drag to where the Auction House's Buy popup should open; it opens there from then on (/goon buypopup move, and /goon buypopup reset puts it back).",
          onClick = function() FI.AuctionPopups:ShowPlacer() end },
      } },
    } },
    { "Alerts", {
      { "Alerts", {
        { "Alert sound", "A sound when a watched price or a deal alert fires.\n\n/goon sound on|off",
          function() return st().sound and true or false end, plain("sound") },
        { "Flash the screen", "The screen edge flashes when a watched price alert fires.",
          onUnlessOff("flash"), plain("flash") },
        { "Watchlist alerts in chat", "A chat line when an item you watch goes below or above your alert price.",
          onUnlessOff("chatAlerts"), plain("chatAlerts") },
        { "Sale messages in chat", "When one of your auctions sells, the chat line says how many and for how much.\n\n/goon sales on|off",
          onUnlessOff("saleAlerts"), plain("saleAlerts") },
      } },
    }, {
      { "Pop-ups", {
        { "Deal pop-ups", "A pop-up after a scan when new deals add up to your threshold (/goon deals alert 10 sets it in gold).\n\n/goon deals alert on|off",
          onUnlessOff("dealAlerts"), plain("dealAlerts") },
        { "Also after a guildmate's scan", "Deal pop-ups for scans that come from guildmates too, not only your own.\n\n/goon deals guildalerts on|off",
          function() return st().guildDealAlerts and true or false end,
          function(on) st().guildDealAlerts = on or nil end, true, needs = function() return st().dealAlerts ~= false end },
        { "Rare find pop-ups", "A pop-up when a scan finds something far under its usual price (/goon rare sets how far).\n\n/goon rare on|off",
          onUnlessOff("rareAlerts"), plain("rareAlerts") },
      } },
    } },
    { "Panels", {
      { "Worth Panels", {
        { "Bags worth panel", "What your bags are worth at market, beside your backpack (Alt + drag moves it).\n\n/goon bags on|off",
          onUnlessOff("bagValue"), function(on) st().bagValue = on; if FI.BagValue then FI.BagValue:Refresh() end end },
        { "Bank worth panel", "What your bank is worth at market, on the bank window (Alt + drag moves it).\n\n/goon bank on|off",
          onUnlessOff("bankValue"), setBankPanel },
      } },
      { "Income", {
        { "Last week's report at the first login of a week", "A summary of last week's gold in and out, shown once each week.",
          onUnlessOff("weekReport"), function(on) st().weekReport = on and true or false end },
        { "Show your dealings with a player", "What passed between you and a player you've traded with, on their tooltip and under the target frame.\n\n/goon player stats on|off",
          onUnlessOff("playerStats"), function(on) st().playerStats = on; if FI.Books then FI.Books:RefreshTarget() end end },
        { "Panel under the target frame", "The small panel when you target them. Alt + drag moves it; /goon player target reset puts it back. Off: their tooltip only.\n\n/goon player target on|off|reset",
          onUnlessOff("playerTargetPanel"), function(on) st().playerTargetPanel = on; if FI.Books then FI.Books:RefreshTarget() end end, true, needs = function() return st().playerStats ~= false end },
      } },
      { "GoonbergLooter", {
        { "GoonbergLooter overlay", "A farming overlay (like MoneyLooter) that tracks raw gold, looted items, session time and gold per hour using Goonberg's own AH prices. Off by default.\n\n/goon looter [on|off|start|pause|reset]",
          function() return st().looter == true end,
          function(on) if FI.Looter then FI.Looter:SetEnabled(on) else st().looter = on end end },
        { "Subtract AH cut from item prices", "Takes off your market's Auction House cut (5% faction, 15% neutral) from AH-priced loot.\n\n/goon looter cut on|off",
          function() return st().looterCut == true end,
          function(on) st().looterCut = on; FI:Fire("FI_LOOTER_CHANGED") end, true, needs = function() return st().looter == true end },
        { "Count trades with players", "Gold you get in a trade counts toward the session, gold you pay comes off, and items you get are added like loot. Loot from this session that you trade away leaves the list, so what you got for it takes its place.\n\n/goon looter trades on|off",
          onUnlessOff("looterTrades"),
          function(on) st().looterTrades = on; FI:Fire("FI_LOOTER_CHANGED") end, true, needs = function() return st().looter == true end },
        { "Sell Greys button at vendors", "Shows a Sell Greys button on vendor windows while GoonbergLooter is on (sells up to 12 grey stacks per click so buyback always covers them).",
          onUnlessOff("looterVendorBtn"),
          function(on) st().looterVendorBtn = on; FI:Fire("FI_LOOTER_CHANGED") end, true, needs = function() return st().looter == true end },
        { dropdown = {
            { "Worth (usual price)", "value" },
            { "Market price", "market" },
            { "Vendor price", "vendor" },
          }, label = "Price source", width = 170,
          hint = "Which Goonberg price GoonbergLooter uses for tradeable items. Grey and soulbound items always use vendor price; unpriced items fall back to vendor.\n\n/goon looter price worth|market|vendor",
          get = function() return FI.Looter and FI.Looter:PriceMode() or (st().looterPrice or "value") end,
          set = function(v) if FI.Looter then FI.Looter:SetPriceMode(v) else st().looterPrice = v end end },
        { dropdown = {
            { "Vendor price", "vendor" },
            { "Higher of disenchant and vendor", "disenchant" },
          }, label = "Least an item is worth", width = 210,
          hint = "The lowest GoonbergLooter values a piece of gear at. Soulbound gear and gear with no AH price are valued at this, and nothing is valued below it.\n\nVendor price: what an NPC vendor pays.\nHigher of disenchant and vendor: whichever is more, the vendor price or the materials it's expected to disenchant into at Goonberg's prices (less the AH cut when that's on). Uncommon to epic weapons and armor only.\n\n/goon looter floor vendor|disenchant",
          get = function() return FI.Looter and FI.Looter:FloorMode() or (st().looterFloor or "vendor") end,
          set = function(v) if FI.Looter then FI.Looter:SetFloorMode(v) else st().looterFloor = v end end },
        { dropdown = {
            { "Poor+ (all)", 0 },
            { "Common+", 1 },
            { "Uncommon+", 2 },
            { "Rare+", 3 },
            { "Epic+", 4 },
          }, label = "Minimum quality", width = 170,
          hint = "Ignore looted items below this quality in the GoonbergLooter list and total.\n\n/goon looter quality poor|common|uncommon|rare|epic",
          get = function() return FI.Looter and FI.Looter:MinQuality() or (st().looterMinQuality or 0) end,
          set = function(v) st().looterMinQuality = v; FI:Fire("FI_LOOTER_CHANGED") end },
      } },
    }, {} },
    { "Data", {
      { "Price Sources", {
        { "Goonberg Data (daily Blizzard prices)", "With the Goonberg Data addon installed, daily prices for every item on your market. Turning it back on may need a /reload.\n\n/goon data on|off",
          function() return st().pack ~= false end,
          function(on) FI.Pack:Command(on and "on" or "off") end, status = missing(function() return FI.Pack.Installed() end) },
        { "TradeSkillMaster prices", "With TSM installed: its market value on tooltips, and in crafting for anything Goonberg has no recent price for. Never saved or sent.\n\n/goon tsm on|off (or /goon tsm <price source>)",
          function() return st().tsm ~= false end,
          function(on) FI.TSM:Command(on and "on" or "off") end, status = missing(function() return FI.TSM:Installed() end) },
        { "Import Auctionator's history at login", function()
            if not FI.Import:Available() then return "Auctionator isn't loaded. With it installed, Goonberg adds every day of prices it remembers to your charts." end
            local last = FI.db.lastImport
            return "Adds every day of prices Auctionator remembers to your charts, never over a day you scanned yourself.\n\n/goon import on|off"
              .. (last and ("\n\nLast import: %s."):format(FI.Ago(last)) or "")
          end,
          onUnlessOff("importAuctionator"), plain("importAuctionator"), status = missing(function() return FI.Import:Available() end) },
        { button = "Import from Auctionator now", hint = "Reads Auctionator's price history again, every item (/goon import).",
          onClick = function() FI.Import:Run(true) end, needs = function() return FI.Import:Available() and true or false end, done = "See chat." },
      } },
      { "Sharing", {
        { "Guild sync", "Swap scans with guildmates who run Goonberg: everyone's prices stay fresh from anyone's scan.\n\n/goon sync on|off",
          onUnlessOff("guildSync"), plain("guildSync") },
        { "Show my P&L on the guild leaderboard", "Guildmates see your P&L totals (today, 7 and 30 days), nothing else.\n\n/goon share on|off",
          function() return FI.Sync and FI.Sync:Sharing() and true or false end,
          function(on) FI.Sync:SetSharing(on) end, true, needs = function() return st().guildSync ~= false end },
        { button = "Import a shared history file", hint = "Fills your charts from someone else's history on your market.\n\n1. They type /goon share and log out.\n2. They send you WTF\\Account\\<account>\\SavedVariables\\GoonbergShare.lua.\n3. With the game closed, put it in that folder on your PC (replacing yours).\n4. Log in and click this (/goon import file).\n\nOnly prices for your market are read. Your own scans and current prices are kept.",
          onClick = function() FI.Import:RunFile() end, done = "See chat." },
      } },
    }, {} },
    { "Extras", {
      { "Gameplay", {
        { "I disenchant at an Arcane Salvager", function()
            local boost, n = FI.Disenchant:SalvagerBoost()
            return boost and ("Disenchant values count the Salvager's boost: %+d%% materials, measured on %d of your disenchants there."):format(math.floor((boost - 1) * 100 + 0.5), n)
              or ("The Salvager's boost isn't known yet: %d of %d disenchants there measured. Disenchant at one and Goonberg works it out; values stay normal until then."):format(n, FI.Disenchant.SALVAGER_MIN)
          end,
          function() return st().deSalvager and true or false end,
          function(on) st().deSalvager = on; FI.Disenchant:ForgetCache(); FI.Deals:Run() end },
        { "Turn in sealed crates automatically", "Talk to a Durotar Supply and Logistics or Azeroth Commerce Authority officer and every sealed crate you carry is handed in for its Merchant's Favor: the quest is picked, accepted, completed and its reward taken. Hold Shift while you talk to them to do it yourself.",
          onUnlessOff("autoCrates"), plain("autoCrates") },
        { "Looking for Group role and class filters", "A panel beside the game's Looking for Group list: tick any roles (Tank, Healer, DPS) and classes, several at once, and the list shows only the listings that fit. Roles: players who'll play one of them, and groups with room for one. Classes: players of those classes, and groups with one in them.",
          onUnlessOff("lfgFilters"), function(on) FI.GroupFinder:SetEnabled(on) end },
      } },
    }, {
      { "Casino", {
        { "Offer the casino on flight paths", "A small banner when you take a flight path: Play opens Goon Slots, Blackjack and Roulette (play chips only, never gold). /goon casino opens it mid-flight too; it never opens on the ground.\n\n/goon casino on|off",
          onUnlessOff("casino"), plain("casino") },
        { "Casino sounds", "The reels, wins and the jackpot use the game's own sounds. Off: the casino is silent.",
          onUnlessOff("casinoSound"), plain("casinoSound") },
      } },
    } },
  }
end

local function hover(region, hint)
  if not hint then return end
  region:HookScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine(FI.Tr(type(hint) == "function" and hint() or hint), 1, 1, 1, true)
    GameTooltip:Show()
  end)
  region:HookScript("OnLeave", GameTooltip_Hide)
end

-- What a toggle or a button says beside it: its status, or for a moment what it just did
local function sayBeside(w)
  local text = w.flash
  if not text and w.status then
    local ok, v = pcall(w.status)
    text = ok and v or nil
  end
  w.beside:SetText(FI.Tr(text or ""))
end

-- An entry's widget, made in col; where it goes is the caller's. Returns it, how tall
-- its row is and how far down the row it sits.
local function make(col, e, labelW, widgets, dropdowns)
  -- some settings refuse or print and change something else: show what's saved (and
  -- what this one dims)
  local function later()
    C_Timer.After(0, function() if S.frame and S.frame:IsShown() then S:Refresh() end end)
  end
  if e.dropdown then
    local d = W.Dropdown(col, e.dropdown, function(v) e.set(v); later() end, e.width or 160, e.label, nil, labelW)
    d.get = e.get
    if e.hint then
      d:SetTooltip(function(tip) tip:AddLine(FI.Tr(e.hint), 1, 1, 1, true) end)
    end
    if e.note then
      d.beside = W.Text(col, W.SIZE.hint, C.muted)
      d.beside:SetPoint("LEFT", d, "RIGHT", 10, 0)
      d.beside:SetText(FI.Tr(e.note))
    end
    dropdowns[#dropdowns + 1] = d
    return d, ROW + 6, 0
  end
  local w, h, dy
  if e.button then
    w, h, dy = W.Button(col, e.button, nil, 22), ROW + 2, -2
    w:SetScript("OnClick", function(self)
      e.onClick()
      if not e.done then return end
      -- said beside the button for a moment: the click did something
      local stamp = {}
      self.flash, self.stamp = e.done, stamp
      sayBeside(self)
      C_Timer.After(3, function()
        if self.stamp ~= stamp then return end
        self.flash = nil
        sayBeside(self)
      end)
    end)
    hover(w, e.hint)
  else
    local set = e[4]
    w, h, dy = W.Toggle(col, e[1], function(on) set(on); later() end), ROW, 0
    w.get = e[3]
    hover(w, e[2])
  end
  w.needs, w.status = e.needs, e.status
  if e.status or e.done then
    w.beside = W.Text(col, W.SIZE.hint, C.muted)
    w.beside:SetPoint("LEFT", w, "RIGHT", 8, 0)
  end
  widgets[#widgets + 1] = w
  return w, h, dy
end

-- one column of sections; returns its height
local function buildColumn(col, list, widgets, dropdowns)
  local y = 0
  local probe = W.Text(col, 12, C.soft) -- (measures dropdown labels: a section's line up)
  for i, sec in ipairs(list) do
    if i > 1 then y = y - GAP end
    local head = W.Heading(col, sec[1])
    head:SetPoint("TOPLEFT", 0, y)
    y = y - HEAD
    local labelW = 0
    for _, e in ipairs(sec[2]) do
      if e.dropdown and e.label then
        probe:SetText(FI.Tr(e.label))
        labelW = math.max(labelW, math.ceil(probe:GetStringWidth() or 0))
      end
    end
    for _, e in ipairs(sec[2]) do
      local w, h, dy = make(col, e, labelW, widgets, dropdowns)
      w:SetPoint("TOPLEFT", (not e.dropdown and not e.button and e[5]) and INDENT or 0, y + dy)
      y = y - h
    end
  end
  probe:SetText("")
  return -y
end

-- What the search box looks through for an entry: its label, its section and category,
-- what its hover says (its slash command is in there) and a dropdown's choices, in
-- English and in the language shown
local function haystack(e, section, page)
  local parts = {}
  local function add(s)
    if type(s) ~= "string" or s == "" then return end
    parts[#parts + 1] = s
    local shown = FI.Tr(s)
    if shown ~= s then parts[#parts + 1] = shown end
  end
  local hint = e.hint or e[2]
  if type(hint) == "function" then
    local ok, v = pcall(hint)
    hint = ok and v or nil
  end
  add(e.button or e.label or e[1])
  add(section)
  add(page)
  add(hint)
  add(e.note)
  for _, choice in ipairs(e.dropdown or {}) do add(type(choice) == "table" and choice[1] or choice) end
  return table.concat(parts, "\n"):lower()
end

-- The search page: every option once more in one list, made the first time something is
-- typed. What matches is then shown and stacked under its category's name.
function S:BuildSearch()
  local f = CreateFrame("Frame", nil, self.child)
  f:SetPoint("TOPLEFT", 4, -4)
  f:SetSize(1, 1)
  f:Hide()
  local found = { frame = f, groups = {} }
  for _, page in ipairs(self.pages) do
    local group = { name = page.name, head = W.Heading(f, page.name), items = {} }
    for _, list in ipairs({ page.left, page.right }) do
      for _, sec in ipairs(list) do
        for _, e in ipairs(sec[2]) do
          local w, h, dy = make(f, e, 0, self.widgets, self.dropdowns)
          group.items[#group.items + 1] = { w = w, h = h, dy = dy, e = e, section = sec[1] }
        end
      end
    end
    found.groups[#found.groups + 1] = group
  end
  found.none = W.Text(f, W.SIZE.label, C.muted)
  found.none:SetPoint("TOPLEFT", 0, 0)
  found.none:SetText(FI.Tr("No setting matches."))
  self.found = found
end

-- Shows the options that have every word typed; returns how tall the list is
function S:Find(query)
  local terms = {}
  for term in query:gmatch("%S+") do terms[#terms + 1] = term end
  local y, any = 0, false
  for _, group in ipairs(self.found.groups) do
    local first = true
    for _, it in ipairs(group.items) do
      local hay = haystack(it.e, it.section, group.name)
      local hit = true
      for _, term in ipairs(terms) do
        if not hay:find(term, 1, true) then hit = false; break end
      end
      if hit then
        if first then
          if any then y = y - GAP end
          group.head:ClearAllPoints()
          group.head:SetPoint("TOPLEFT", 0, y)
          group.head:Show()
          y, first, any = y - HEAD, false, true
        end
        it.w:ClearAllPoints()
        it.w:SetPoint("TOPLEFT", 0, y + it.dy)
        y = y - it.h
      end
      -- (with the text beside it: that sits on the list, not on the option)
      it.w:SetShown(hit)
      if it.w.beside then it.w.beside:SetShown(hit) end
    end
    if first then group.head:Hide() end
  end
  self.found.none:SetShown(not any)
  return any and -y or ROW
end

-- A category picked from the row (or from the menu of those that don't fit): its page,
-- and the search put away
function S:Pick(name)
  if not self.byName[name] then return end
  self.page = name
  FI.db.settingsPage = name
  if self.query then
    self.query = nil
    self.search:SetText("")
  end
  self.scroll:SetVerticalScroll(0)
  self:Refresh()
end

-- What's typed in the search box: nothing is the page that was open
function S:Search(text)
  text = (text or ""):lower():match("^%s*(.-)%s*$")
  local query = text ~= "" and text or nil
  if query == self.query then return end
  self.query = query
  self.scroll:SetVerticalScroll(0)
  self:Refresh()
end

-- The row across the top, fitted to the tab's width: the search box gives up width
-- first, then the categories that still don't fit go into a "More" menu at the end of
-- the row (never a second row).
function S:FitRow()
  local avail = (self.frame:GetWidth() or 0) - PAD * 2
  if avail <= 0 then return end
  local widths, total = {}, 0
  for i, name in ipairs(self.names) do
    widths[i] = math.ceil(self.cats.buttons[name]:GetWidth() or 0)
    total = total + widths[i] + (i > 1 and TAB_GAP or 0)
  end
  local room = avail - 12 -- (a gap before the search box)
  local searchW = math.max(SEARCH_MIN, math.min(SEARCH_W, room - total))
  local hidden, moreX = {}, 0
  if total + searchW > room then
    local limit = room - SEARCH_MIN - MORE_W - TAB_GAP
    for i, name in ipairs(self.names) do
      local x = moreX + widths[i] + (i > 1 and TAB_GAP or 0)
      if #hidden == 0 and x <= limit then moreX = x else hidden[#hidden + 1] = name end
    end
  end
  local away = {}
  for _, name in ipairs(hidden) do away[name] = true end
  for _, name in ipairs(self.names) do self.cats.buttons[name]:SetShown(not away[name]) end
  self.search:SetWidth(searchW)
  self.hidden = away
  local more = self.more
  if #hidden == 0 then
    if more then more:Hide() end
    return
  end
  if not more then
    more = W.Dropdown(self.frame, {}, function(v) S:Pick(v) end, MORE_W, nil, FI.Tr("More"))
    self.more = more
  end
  local key = table.concat(hidden, "\n")
  if more.key ~= key then
    local entries = {}
    for i, name in ipairs(hidden) do entries[i] = { FI.Tr(name), name } end
    more:SetEntries(entries)
    more.key = key
  end
  more:ClearAllPoints()
  more:SetPoint("LEFT", self.cats, "LEFT", moreX + TAB_GAP, 0)
  more:Show()
end

function S:Build(parent)
  local tab = CreateFrame("Frame", nil, parent)
  tab:SetAllPoints()
  self.frame = tab
  self.widgets = {}
  self.dropdowns = {}
  self.pages, self.byName, self.names = {}, {}, {}
  for i, def in ipairs(pages()) do
    local page = { name = def[1], left = def[2], right = def[3] }
    self.pages[i], self.byName[page.name], self.names[i] = page, page, page.name
  end
  local saved = FI.db and FI.db.settingsPage
  self.page = self.byName[saved] and saved or self.names[1]

  -- the categories across the top, like the views of the other tabs, and the search box
  -- at the end of their row
  local cats = W.Choice(tab, self.names, "seg", function(v) S:Pick(v) end, TAB_H)
  cats:SetPoint("TOPLEFT", PAD, -PAD)
  self.cats = cats
  local search = W.EditBox(tab, SEARCH_W, "Search settings")
  search:SetPoint("TOPRIGHT", -PAD, -PAD)
  search:HookScript("OnTextChanged", function(self) S:Search(self:GetText()) end)
  search:SetScript("OnEnterPressed", search.ClearFocus)
  self.search = search

  local note = W.Text(tab, W.SIZE.hint, C.muted)
  note:SetPoint("BOTTOMLEFT", PAD, PAD - 4)
  note:SetText(FI.Tr("Hover an option for what it does and its slash command."))

  -- the pages sit in a scrolling area: each fits as it is, but what a search finds can
  -- be longer. The game's scroll frame with its bar where it has one, else a bar of
  -- the skin's own; either shows only when there is more than fits.
  local top, bottom = -PAD - TAB_H - 12, PAD + 16
  local scroll
  if W.HasTemplate("UIPanelScrollFrameTemplate") then
    scroll = CreateFrame("ScrollFrame", nil, tab, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", PAD, top)
    scroll:SetPoint("BOTTOMRIGHT", -PAD - 22, bottom)
    scroll.scrollBarHideable = true
  else
    scroll = CreateFrame("ScrollFrame", nil, tab)
    scroll:SetPoint("TOPLEFT", PAD, top)
    scroll:SetPoint("BOTTOMRIGHT", -PAD - 14, bottom)
    self.bar = W.ScrollBar(scroll)
  end
  self.scroll = scroll
  local child = CreateFrame("Frame", nil, scroll)
  child:SetSize(800, 100)
  scroll:SetScrollChild(child)
  self.child = child

  for _, page in ipairs(self.pages) do
    local f = CreateFrame("Frame", nil, child)
    f:SetPoint("TOPLEFT", 4, -4)
    f:SetSize(1, 1)
    f:Hide()
    page.frame = f
    local colL = CreateFrame("Frame", nil, f)
    colL:SetPoint("TOPLEFT")
    local hL = buildColumn(colL, page.left, self.widgets, self.dropdowns)
    colL:SetSize(1, hL)
    local hR = 0
    if #page.right > 0 then
      local colR = CreateFrame("Frame", nil, f)
      colR:SetPoint("TOPLEFT", child, "TOP", 8, -4)
      hR = buildColumn(colR, page.right, self.widgets, self.dropdowns)
      colR:SetSize(1, hR)
    end
    page.height = math.max(hL, hR)
  end

  tab:HookScript("OnSizeChanged", function() if S.frame:IsShown() then S:FitRow() end end)
  tab.Refresh = function() S:Refresh() end
  return tab
end

function S:Refresh()
  if not self.frame then return end
  self:FitRow()
  -- the page picked, or what the search found
  local query = self.query
  if query and not self.found then self:BuildSearch() end
  for _, page in ipairs(self.pages) do page.frame:SetShown(not query and page.name == self.page) end
  if self.found then self.found.frame:SetShown(query and true or false) end
  local height = query and self:Find(query) or self.byName[self.page].height
  self.cats:Select(not query and self.page or nil)
  if self.more then self.more:Select(not query and self.hidden[self.page] and self.page or nil) end

  local w = self.scroll:GetWidth()
  if w and w > 0 then self.child:SetWidth(w) end
  self.child:SetHeight(height + 12)
  if self.bar then
    self.bar:Update()
  elseif self.scroll.ScrollBar and self.scroll.ScrollBar.SetShown then
    self.scroll.ScrollBar:SetShown(height + 12 > (self.scroll:GetHeight() or 0) + 1)
  end
  -- shows what's saved each time (a slash command may have changed it)
  for _, t in ipairs(self.widgets) do
    if t.get then
      local ok, on = pcall(t.get)
      t:SetOn(ok and on)
    end
    if t.needs then
      local ok, on = pcall(t.needs)
      t:SetAlpha((not ok or on) and 1 or DIM)
    end
    if t.beside then sayBeside(t) end
  end
  for _, d in ipairs(self.dropdowns) do
    local ok, v = pcall(d.get)
    if ok then d:Select(v) end
  end
end
