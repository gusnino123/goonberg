-- Goonberg Terminal: chart tab (watchlist, candlestick chart, market depth, alerts)
---@type string, GoonbergTerminal
local _, FI = ...
---@class GT.ChartTab
local T = { tf = "1W", watchSort = { sort = "name", dir = 1 }, view = "Chart" }
FI.ChartTab = T
local W = FI.Widgets
local C = FI.colors
local H

local LEFT_W, RIGHT_W = 214, 256
local PAD = 18
local FLOW_H = 54 -- the buys / listings bar under the stats
-- Shift-clicking an item while one of our edit boxes has focus puts the link there
local focused
local function trackFocus(e)
  e:HookScript("OnEditFocusGained", function(self) focused = self end)
  e:HookScript("OnEditFocusLost", function(self) if focused == self then focused = nil end end)
end
if hooksecurefunc then
  hooksecurefunc("ChatEdit_InsertLink", function(link)
    if focused and focused:HasFocus() and link then focused:SetText(FI.Tr(link)) end
  end)
end

-- ---------------------------------------------------------------------------
-- Named watchlists: pick one, and New, Rename, Delete, Share, Import.
-- The side panel is 214 px wide: the picker on one row, then New/Rename/Delete and
-- Share/Import on two rows of buttons under it.
-- ---------------------------------------------------------------------------
local INNER_W = LEFT_W - 28
local WHY = {
  empty = "Give the watchlist a name.",
  long = "That name is too long: %d letters at most.",
  exists = "There's already a watchlist called that.",
  missing = "There's no watchlist called that.",
  last = "The last watchlist can't be deleted.",
}
local IMPORT_WHY = {
  version = "That watchlist code is from a newer Goonberg Terminal. Update to import it.",
  toomany = "That watchlist code has more than %d items.",
}
-- why a name wasn't taken, in English (shown through FI.Tr)
local function whyText(why)
  local text = WHY[why]
  if not text then return "" end
  if why == "long" then text = text:format(FI.Alerts.LIST_NAME_MAX) end
  return text
end
local IMPORT_BAD = "That isn't a working watchlist code: it may be cut off or changed. Copy the whole code again."

local submitListDialog

-- a small panel over the top of the list: a name to type (New, Rename), a code to copy
-- (Share) or to paste (Import)
local function buildListDialog(tab, side, listHolder)
  -- (the window's own colour: C.panel is see-through on the classic skin, and the rows
  -- under the panel would show through it)
  local d = W.Box(side, C.window, C.border, 1)
  d:SetPoint("TOPLEFT", listHolder, "TOPLEFT", 6, 0)
  d:SetPoint("TOPRIGHT", listHolder, "TOPRIGHT", -6, 0)
  d:SetHeight(150)
  -- over the list and its scrollbar (W.List puts the bar 10 levels above the list)
  d:SetFrameLevel(listHolder:GetFrameLevel() + 30)
  d:EnableMouse(true) -- clicks don't reach the rows under it
  d:Hide()
  tab.listDialog = d

  d.title = W.Text(d, 12, C.text)
  d.title:SetPoint("TOPLEFT", 10, -8)
  d.title:SetPoint("RIGHT", -10, 0)
  d.title:SetJustifyH("LEFT")

  -- a plain box (no search glass), and not one shift-clicked items go into: a list's
  -- name isn't an item link
  local box = W.EditBox(d, INNER_W - 20, "", true)
  box:SetPoint("TOPLEFT", 10, -28)
  d.box = box

  -- a share code, or a code to paste: several lines, selected for Ctrl+C, in a box that
  -- scrolls a long code as the Log window's text does
  local codeBg = W.Box(d, C.sunken, C.border, nil, true)
  codeBg:SetPoint("TOPLEFT", 10, -28)
  codeBg:SetSize(INNER_W - 20, 64)
  -- the game's scroll frame with its bar where the skin uses the game's art, else a bar
  -- of the skin's own (as Settings does)
  local scroll
  if W.HasTemplate("UIPanelScrollFrameTemplate") then
    scroll = CreateFrame("ScrollFrame", nil, codeBg, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 6, -5)
    scroll:SetPoint("BOTTOMRIGHT", -24, 5)
  else
    scroll = CreateFrame("ScrollFrame", nil, codeBg)
    scroll:SetPoint("TOPLEFT", 6, -5)
    scroll:SetPoint("BOTTOMRIGHT", -18, 5)
    d.codeBar = W.ScrollBar(scroll)
  end
  local code = CreateFrame("EditBox", nil, scroll)
  code:SetMultiLine(true)
  code:SetWidth(INNER_W - 50)
  code:SetAutoFocus(false)
  code:SetFont(W.FONT, W.Size(12), "")
  code:SetTextColor(C.text[1], C.text[2], C.text[3])
  code:SetScript("OnTextChanged", function()
    scroll:UpdateScrollChildRect()
    if d.codeBar and d.codeBar.Update then d.codeBar:Update() end
  end)
  scroll:SetScrollChild(code)
  d.codeBg, d.codeBox = codeBg, code -- (codeBox: a name tools/l10n/wrap.py leaves alone. A code is data, never translated.)

  d.note = W.Text(d, 11, C.muted)
  d.note:SetPoint("TOPLEFT", 10, -58)
  d.note:SetPoint("RIGHT", -10, 0)
  d.note:SetJustifyH("LEFT")
  d.note:SetWordWrap(true)

  d.ok = W.Button(d, "OK", 80, 22, "gold")
  d.ok:SetPoint("BOTTOMLEFT", 10, 8)
  d.cancel = W.Button(d, "Close", 80, 22, "pill")
  d.cancel:SetPoint("BOTTOMRIGHT", -10, 8)
  d.cancel:SetScript("OnClick", function() d:Hide() end)
  d.ok:SetScript("OnClick", function() submitListDialog(tab) end)
  box:SetScript("OnEnterPressed", function() submitListDialog(tab) end)
  box:SetScript("OnEscapePressed", function(self) self:ClearFocus(); d:Hide() end)
  code:SetScript("OnEscapePressed", function(self) self:ClearFocus(); d:Hide() end)
end

local function showListDialog(tab, mode)
  local d = tab.listDialog
  d.mode = mode
  d.note:SetText("")
  local A = FI.Alerts
  d.list = A:ActiveWatchlist()
  local share = mode == "share" or mode == "import"
  d.box:SetShown(mode == "new" or mode == "rename")
  d.codeBg:SetShown(share)
  d.note:ClearAllPoints()
  if mode == "delete" then
    d.note:SetPoint("TOPLEFT", 10, -30)
  else
    d.note:SetPoint("TOPLEFT", 10, share and -96 or -58)
  end
  d.note:SetPoint("RIGHT", -10, 0)
  d:SetHeight(share and 186 or (mode == "delete" and 110 or 150))
  d.ok:Show()
  local active = A:ActiveWatchlist()
  if mode == "new" then
    d.title:SetText(FI.Tr("New watchlist"))
    d.box:SetText("")
    d.ok:SetLabel("Create")
  elseif mode == "rename" then
    d.title:SetText(FI.Tr(("Rename %s"):format(active)))
    d.box:SetText(active)
    d.ok:SetLabel("Rename")
  elseif mode == "share" then
    d.title:SetText(FI.Tr(("Share %s"):format(active)))
    local code = A:ExportWatchlist(active)
    d.codeBox:SetText(code or "")
    if code then
      d.note:SetText(FI.Tr("Ctrl+A then Ctrl+C to copy, then paste it to someone."))
    else
      d.note:SetText(FI.Tr(("The watchlist %s has more than %d items: too many for one code."):format(active, A.SHARE_ITEMS_MAX)))
      d.ok:Hide()
    end
    d.ok:SetLabel("Select all")
  elseif mode == "import" then
    d.title:SetText(FI.Tr("Import a watchlist"))
    d.codeBox:SetText("")
    d.note:SetText(FI.Tr("Paste a watchlist code (Ctrl+V), then press Import."))
    d.ok:SetLabel("Import")
  elseif mode == "delete" then
    d.title:SetText(FI.Tr(("Delete %s?"):format(active)))
    if #A:WatchlistNames() == 1 then
      d.note:SetText(FI.Tr(whyText("last")))
      d.ok:Hide()
    else
      d.note:SetText(FI.Tr("Items on no other list stop being watched, with their alerts."))
      d.ok:SetLabel("Delete")
    end
  end
  d:Show()
  if mode == "new" or mode == "rename" then
    d.box:SetFocus()
    if mode == "rename" then d.box:HighlightText() end
  elseif share then
    d.codeBox:SetFocus()
    if mode == "share" then d.codeBox:HighlightText() end
  end
end

function submitListDialog(tab)
  local d = tab.listDialog
  local A = FI.Alerts
  if d.mode == "share" then
    d.codeBox:SetFocus()
    d.codeBox:HighlightText()
    return
  end
  if d.mode == "delete" then
    local ok, why = A:DeleteWatchlist(A:ActiveWatchlist())
    if ok then d:Hide() else d.note:SetText(FI.Tr(whyText(why))) end
    return
  end
  if d.mode == "import" then
    local ok, name = A:ImportWatchlist(d.codeBox:GetText())
    if ok then
      A:SetActiveWatchlist(name)
      -- done: the box is emptied and Import put away, so a second press can't add the
      -- same list again as "Name (2)"
      d.codeBox:SetText("")
      d.codeBox:ClearFocus()
      d.ok:Hide()
      d.note:SetText(FI.Tr(A.AddedText(name, #A:WatchlistItems(name))))
    elseif name == "toomany" then
      d.note:SetText(FI.Tr(IMPORT_WHY.toomany:format(A.SHARE_ITEMS_MAX)))
    else
      d.note:SetText(FI.Tr(IMPORT_WHY[name] or IMPORT_BAD))
    end
    return
  end
  local text = d.box:GetText()
  local ok, why
  if d.mode == "new" then
    ok, why = A:CreateWatchlist(text)
    if ok then A:SetActiveWatchlist(text) end
  else
    ok, why = A:RenameWatchlist(A:ActiveWatchlist(), text)
  end
  if ok then d:Hide() else d.note:SetText(FI.Tr(whyText(why))) end
end

local function buildListPicker(tab, side)
  local picker = W.Dropdown(side, {}, function(name) FI.Alerts:SetActiveWatchlist(name) end, INNER_W)
  picker:SetPoint("TOPLEFT", 14, -34)
  tab.listPicker = picker

  local gap = 4
  local w3 = math.floor((INNER_W - 2 * gap) / 3)
  local w2 = math.floor((INNER_W - gap) / 2)
  local function button(label, w, x, y)
    local b = W.Button(side, label, w, 22, "pill")
    b:SetPoint("TOPLEFT", 14 + x, y)
    return b
  end
  tab.listNew = button("New", w3, 0, -64)
  tab.listRename = button("Rename", w3, w3 + gap, -64)
  tab.listDelete = button("Delete", INNER_W - 2 * (w3 + gap), 2 * (w3 + gap), -64)
  tab.listShare = button("Share", w2, 0, -90)
  tab.listImport = button("Import", INNER_W - w2 - gap, w2 + gap, -90)
  tab.listNew:SetScript("OnClick", function() showListDialog(tab, "new") end)
  tab.listRename:SetScript("OnClick", function() showListDialog(tab, "rename") end)
  tab.listShare:SetScript("OnClick", function() showListDialog(tab, "share") end)
  tab.listImport:SetScript("OnClick", function() showListDialog(tab, "import") end)
  tab.listDelete:SetScript("OnClick", function() showListDialog(tab, "delete") end)
end

local function buildWatchlist(tab)
  local side = W.Box(tab, C.side, C.border)
  side:SetPoint("TOPLEFT", 0, 0)
  side:SetPoint("BOTTOMLEFT", 0, 0)
  side:SetWidth(LEFT_W)

  local head = W.PanelTitle(side, "Watchlist")
  head:SetPoint("TOPLEFT", 14, -14)

  buildListPicker(tab, side)

  local add = W.EditBox(side, LEFT_W - 28, "Add item or shift-click")
  add:SetPoint("TOPLEFT", 14, -116)
  trackFocus(add)
  add:SetScript("OnEnterPressed", function(self)
    local id = FI:FindItem(self:GetText())
    if id then
      FI.Alerts:Watch(id)
      T:SetItem(id)
      self:SetText("")
      self:ClearFocus()
    else
      FI:Print("Couldn't find \"%s\". Shift-click the item, or scan the AH first.", self:GetText())
    end
  end)

  -- click a header to sort the watchlist
  local hf = CreateFrame("Frame", nil, side)
  hf:SetPoint("TOPLEFT", 0, -146)
  hf:SetPoint("TOPRIGHT", 0, -146)
  hf:SetHeight(22)
  W.SortHeaders(hf, {
    { key = "name", label = "Item", x = 14, dir = 1 }, { key = "price", label = "Price", x = 110 },
    { key = "c7", label = "7d %", r = -12 },
  }, T.watchSort, function() T:Refresh() end)

  local listHolder = CreateFrame("Frame", nil, side)
  listHolder:SetPoint("TOPLEFT", 0, -170)
  listHolder:SetPoint("BOTTOMRIGHT", 0, 0)
  buildListDialog(tab, side, listHolder)

  local list = W.List(listHolder, 24, 44, function(parent)
    local r = CreateFrame("Button", nil, parent)
    r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    r.bg = W.RowSelect(r) -- the item on the chart
    r.line = W.Tex(r, C.border, 1, "BORDER")
    r.line:SetPoint("TOPLEFT"); r.line:SetPoint("TOPRIGHT"); r.line:SetHeight(1)
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(26, 26)
    r.icon:SetPoint("LEFT", 12, 0)
    r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    r.name = W.Text(r, 12, C.text)
    r.name:SetPoint("TOPLEFT", r.icon, "TOPRIGHT", 8, 0)
    r.name:SetPoint("RIGHT", -60, 0)
    r.price = W.Text(r, 12, C.text, true)
    r.price:SetPoint("BOTTOMLEFT", r.icon, "BOTTOMRIGHT", 8, 0)
    r.chg = W.Text(r, 12, C.up, true)
    r.chg:SetPoint("RIGHT", -12, 0)
    r.chg:SetJustifyH("RIGHT")
    r:SetScript("OnClick", function(self, button)
      -- off the list being viewed only (/goon unwatch takes it off every list)
      if button == "RightButton" then FI.Alerts:RemoveFromWatchlist(nil, self.itemID)
      elseif IsModifiedClick("CHATLINK") then ChatEdit_InsertLink(FI:ItemLink(self.itemID))
      else T:SetItem(self.itemID) end
    end)
    return r
  end, function(r, i)
    local id = T.watch[i]
    r.itemID = id
    r.on = id == T.itemID
    r.bg:SetAlpha(r.on and 1 or 0)
    r.icon:SetTexture(FI:ItemIcon(id))
    r.name:SetText(FI.Tr(FI:ItemName(id)))
    local it = FI:Item(id)
    if it and it.mkt then
      local s = H.Stats(it, time())
      r.price:SetText(FI.Tr(FI.Coins(it.mkt)))
      r.chg:SetText(FI.Tr(s.c7 and FI.Percent(s.c7) or ""))
      local c = FI.ChangeColor(s.c7)
      r.chg:SetTextColor(c[1], c[2], c[3])
    else
      r.price:SetText(FI.Tr("no data yet"))
      r.chg:SetText("")
    end
  end)
  list:SetAllPoints(listHolder)
  tab.watchList = list

  local empty = W.Text(side, 11, C.muted)
  empty:SetPoint("TOPLEFT", 14, -180)
  empty:SetPoint("RIGHT", -14, 0)
  empty:SetWordWrap(true)
  empty:SetText(FI.Tr("Add items to follow them here. Right-click an item to take it off this list."))
  tab.watchEmpty = empty
end

-- ---------------------------------------------------------------------------
-- Center: header, timeframe, chart, stats
-- ---------------------------------------------------------------------------
local function statBox(parent)
  local b = W.Box(parent, C.panel, C.border)
  b:SetHeight(50)
  b.label = W.Heading(b, "")
  b.label:SetPoint("TOPLEFT", 12, -9)
  b.label:SetPoint("RIGHT", -8, 0) -- never past the box's edge
  b.label:SetJustifyH("LEFT")
  b.label:SetWordWrap(false)
  b.value = W.Text(b, 15, C.text, true)
  b.value:SetPoint("BOTTOMLEFT", 12, 9)
  return b
end

local function buildCenter(tab)
  local center = CreateFrame("Frame", nil, tab)
  center:SetPoint("TOPLEFT", LEFT_W, 0)
  center:SetPoint("BOTTOMRIGHT", -RIGHT_W, 0)
  tab.center = center

  local icon = center:CreateTexture(nil, "ARTWORK")
  icon:SetSize(40, 40)
  icon:SetPoint("TOPLEFT", PAD, -PAD)
  icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  tab.icon = icon

  local name = W.Text(center, 18, C.text)
  name:SetPoint("TOPLEFT", icon, "TOPRIGHT", 12, 2)
  name:SetPoint("RIGHT", center, "RIGHT", -150, 0)
  tab.name = name

  local price = W.Text(center, 22, C.text, true)
  price:SetPoint("BOTTOMLEFT", icon, "BOTTOMRIGHT", 12, -4)
  tab.price = price

  -- the change, as colored text next to the price (green up, red down)
  local pill = CreateFrame("Frame", nil, center)
  pill:SetHeight(20)
  pill:SetPoint("LEFT", price, "RIGHT", 10, 0)
  pill.text = W.Text(pill, 15, C.up, true)
  pill.text:SetPoint("LEFT")
  tab.pill = pill

  local tfLabel = W.Text(center, 11, C.muted)
  tfLabel:SetPoint("TOPLEFT", center, "TOPLEFT", PAD, -72)
  tfLabel:SetPoint("RIGHT", center, "RIGHT", -PAD, 0)
  tab.tfLabel = tfLabel

  local watchBtn = W.Toggle(center, "Watch", function(on)
    if not T.itemID then return end
    -- on or off the list being viewed only (/goon unwatch takes it off every list)
    if on then FI.Alerts:Watch(T.itemID) else FI.Alerts:RemoveFromWatchlist(nil, T.itemID) end
  end)
  watchBtn:SetPoint("TOPRIGHT", -PAD, -PAD)
  tab.watchBtn = watchBtn

  -- Chart | Profile (UI/Profile.lua)
  local views = W.Choice(center, { "Chart", "Profile" }, "seg", function(v) T.view = v; T:Refresh() end, 26)
  -- (on the "past 7 days" line, so the item's name keeps the title row)
  views:SetPoint("TOPRIGHT", -PAD, -64)
  views:Select(T.view)
  tab.viewChoice = views
  tab.tfLabel:SetPoint("RIGHT", views, "LEFT", -12, 0)

  -- (timeframes live in the chart's own top bar, so the title row never overlaps)
  tab.name:SetPoint("RIGHT", watchBtn, "LEFT", -12, 0)

  -- Interactive chart (UI/ChartView.lua)
  local view = FI.ChartView:Create(center, { preset = T.tf, onDraw = function(info) T:OnChartDrawn(info) end })
  view.box:SetPoint("TOPLEFT", PAD, -96)
  view.box:SetPoint("RIGHT", center, "RIGHT", -PAD, 0)
  view.box:SetHeight(360)
  tab.view = view
  tab.box = view.box
  local box = view.box

  -- Stats row
  local stats = {}
  local labels = { "High", "Low", "Listed Now", "Est. Sold" }
  for i = 1, 4 do
    local s = statBox(center)
    s.label:SetText(FI.Tr(labels[i]))
    stats[i] = s
  end
  stats[1]:SetPoint("TOPLEFT", box, "BOTTOMLEFT", 0, -12)
  for i = 2, 4 do stats[i]:SetPoint("TOPLEFT", stats[i - 1], "TOPRIGHT", 10, 0) end
  center:SetScript("OnSizeChanged", function(self, w)
    local each = (w - PAD * 2 - 30) / 4
    for i = 1, 4 do stats[i]:SetWidth(each) end
  end)
  tab.stats = stats

  -- Flow: what was bought (green) against what was newly listed (red) in the chart's
  -- window, in units and gold, with a bar split by their gold
  local flow = W.Box(center, C.panel, C.border)
  flow:SetHeight(FLOW_H)
  flow:SetPoint("TOPLEFT", stats[1], "BOTTOMLEFT", 0, -10)
  flow:SetPoint("RIGHT", center, "RIGHT", -PAD, 0)
  local cols = {
    { "Volume", "LEFT", 0.00, "Gold bought plus gold newly listed in the chart's window." },
    { "Buys", "CENTER", 0.36, "Units bought (Est. sold) and what they cost: each at the price before it sold." },
    { "Listings", "CENTER", 0.64, "Units newly listed and their gold at the price they were scanned at. An expiry at the same scan hides as many, so this is a floor." },
    { "Change", "RIGHT", 1.00, "The price change over the chart's window." },
  }
  flow.cols = {}
  for k, c in ipairs(cols) do
    local col = CreateFrame("Frame", nil, flow)
    col:SetSize(150, 36)
    col.label = W.Heading(col, "")
    col.label:SetText(FI.Tr(c[1]))
    col.value = W.Text(col, 13, C.text, true)
    local pt = c[2] == "LEFT" and "LEFT" or c[2] == "RIGHT" and "RIGHT" or ""
    col.label:SetPoint("TOP" .. pt, col, "TOP" .. pt, 0, 0)
    col.value:SetPoint("BOTTOM" .. pt, col, "BOTTOM" .. pt, 0, 0)
    col.frac, col.anchor = c[3], c[2]
    col:EnableMouse(true)
    col:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_TOP")
      GameTooltip:AddLine(FI.Tr(c[1]), 1, 1, 1)
      GameTooltip:AddLine(FI.Tr(c[4]), nil, nil, nil, true)
      GameTooltip:Show()
    end)
    col:SetScript("OnLeave", function() GameTooltip:Hide() end)
    flow.cols[k] = col
  end
  -- the split bar along the bottom: green from the left, red from the right
  flow.buy = flow:CreateTexture(nil, "ARTWORK")
  flow.buy:SetPoint("BOTTOMLEFT", 12, 8)
  flow.buy:SetHeight(3)
  flow.buy:SetColorTexture(C.up[1], C.up[2], C.up[3], 1)
  flow.list = flow:CreateTexture(nil, "ARTWORK")
  flow.list:SetPoint("BOTTOMRIGHT", -12, 8)
  flow.list:SetHeight(3)
  flow.list:SetColorTexture(C.down[1], C.down[2], C.down[3], 1)
  flow:SetScript("OnSizeChanged", function(self) T:LayoutFlow() end)
  tab.flow = flow
end

-- Gold in short: 177.4k, 2.35m, 950
local function shortGold(copper)
  local g = (copper or 0) / 10000
  local txt
  if g >= 1e6 then txt = ("%.2fm"):format(g / 1e6)
  elseif g >= 1e3 then txt = ("%.1fk"):format(g / 1e3)
  elseif g >= 10 then txt = ("%d"):format(math.floor(g + 0.5))
  else txt = ("%.2f"):format(g) end
  return txt .. FI.COIN.g
end
local function shortNumber(n)
  if n >= 1e6 then return ("%.1fm"):format(n / 1e6) end
  if n >= 1e4 then return ("%.1fk"):format(n / 1e3) end
  return FI.Number(n)
end

-- Columns spread across the box; the bar split by bought and listed gold
function T:LayoutFlow()
  local flow = self.frame and self.frame.flow
  if not flow then return end
  local w = (flow:GetWidth() or 0) - 24
  if w < 40 then return end
  for _, col in ipairs(flow.cols) do
    col:ClearAllPoints()
    local x = 12 + w * col.frac
    if col.anchor == "LEFT" then col:SetPoint("TOPLEFT", flow, "TOPLEFT", x, -8)
    elseif col.anchor == "RIGHT" then col:SetPoint("TOPRIGHT", flow, "TOPLEFT", x, -8)
    else col:SetPoint("TOP", flow, "TOPLEFT", x, -8) end
  end
  local b, l = flow.bought or 0, flow.listedG or 0
  local share = (b + l) > 0 and b / (b + l) or 0.5
  local gap = 2
  flow.buy:SetWidth(math.max(1, w * share - gap / 2))
  flow.list:SetWidth(math.max(1, w * (1 - share) - gap / 2))
  local empty = (b + l) <= 0
  flow.buy:SetAlpha(empty and 0.25 or 1)
  flow.list:SetAlpha(empty and 0.25 or 1)
end

local function setFlow(tab, it, info)
  local flow = tab.flow
  if not flow then return end
  local bU, bG, lU, lG = 0, 0, 0, 0
  if it and info.startT then bU, bG, lU, lG = H.Flow(it, info.startT, info.endT) end
  flow.bought, flow.listedG = bG, lG
  local c = flow.cols
  c[1].value:SetText(FI.Tr(shortGold(bG + lG)))
  c[1].value:SetTextColor(C.text[1], C.text[2], C.text[3])
  local x = "|cff" .. "8a8f98" .. " | |r"
  c[2].value:SetText(FI.Tr(shortNumber(bU)) .. x .. FI.Tr(shortGold(bG)))
  c[2].value:SetTextColor(C.up[1], C.up[2], C.up[3])
  c[3].value:SetText(FI.Tr(shortNumber(lU)) .. x .. FI.Tr(shortGold(lG)))
  c[3].value:SetTextColor(C.down[1], C.down[2], C.down[3])
  local cc = FI.ChangeColor(info.change)
  c[4].value:SetText(FI.Tr(info.change and FI.Percent(info.change) or "-"))
  c[4].value:SetTextColor(cc[1], cc[2], cc[3])
  T:LayoutFlow()
end

-- ---------------------------------------------------------------------------
-- Right: depth and alerts
-- ---------------------------------------------------------------------------
local function buildRight(tab)
  local side = W.Box(tab, C.side, C.border)
  side:SetPoint("TOPRIGHT", 0, 0)
  side:SetPoint("BOTTOMRIGHT", 0, 0)
  side:SetWidth(RIGHT_W)
  tab.side = side

  local head = W.PanelTitle(side, "Market Depth")
  head:SetPoint("TOPLEFT", 14, -16)
  tab.listed = W.Text(side, 11, C.muted)
  tab.listed:SetPoint("TOPRIGHT", -14, -16)
  tab.listed:SetJustifyH("RIGHT")

  local cols = { { "Price", "LEFT", 22 }, { "Qty", "RIGHT", -86 }, { "Total", "RIGHT", -22 } }
  for _, c in ipairs(cols) do
    local fs = W.Text(side, 10, C.muted)
    fs:SetText(FI.Tr(c[1]))
    if c[2] == "LEFT" then fs:SetPoint("TOPLEFT", c[3], -38) else fs:SetPoint("TOPRIGHT", c[3], -38); fs:SetJustifyH("RIGHT") end
  end

  -- the price ladder: click a level to buy up to it, right-click to post under it
  -- (see Ladder.lua)
  tab.depthRows = {}
  for i = 1, 10 do
    local r = CreateFrame("Button", nil, side)
    r:SetSize(RIGHT_W - 28, 22)
    r:SetPoint("TOPLEFT", 14, -52 - (i - 1) * 24)
    r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    r.index = i
    r:SetScript("OnClick", function(self, button) T:LadderClick(self.index, button) end)
    r:SetScript("OnEnter", function(self) T:LadderTip(self) end)
    r:SetScript("OnLeave", GameTooltip_Hide)
    local bg = W.Tex(r, C.panel, 1, "BACKGROUND")
    bg:SetAllPoints()
    W.RowHover(r)
    r.bar = W.Tex(r, C.down, 0.22, "BORDER")
    r.bar:SetPoint("TOPLEFT"); r.bar:SetPoint("BOTTOMLEFT")
    -- a gold edge on levels where some of the listings are yours
    r.mine = W.Tex(r, C.gold, 1, "ARTWORK")
    r.mine:SetPoint("TOPLEFT"); r.mine:SetPoint("BOTTOMLEFT")
    r.mine:SetWidth(3)
    r.price = W.Text(r, 12, C.text, true)
    r.price:SetPoint("LEFT", 8, 0)
    r.qty = W.Text(r, 12, C.text, true)
    r.qty:SetPoint("RIGHT", -72, 0)
    r.qty:SetJustifyH("RIGHT")
    r.cum = W.Text(r, 12, C.muted, true)
    r.cum:SetPoint("RIGHT", -8, 0)
    r.cum:SetJustifyH("RIGHT")
    tab.depthRows[i] = r
  end
  -- while the AH is open, redraw every 10 s: keeps the listings loading (every 30 s at
  -- most) and drops "Live" once they're out of date
  local since = 0
  side:HookScript("OnUpdate", function(_, dt)
    since = since + dt
    if since < 10 then return end
    since = 0
    if FI.ahOpen and T.itemID and T.view ~= "Profile" then T:DrawDepth(FI:Item(T.itemID)) end
  end)
  tab.wall = W.Text(side, 11, C.soft)
  tab.wall:SetPoint("TOPLEFT", 14, -52 - 10 * 24 - 6)
  tab.wall:SetPoint("RIGHT", -14, 0)
  tab.wall:SetWordWrap(true)

  -- Alerts
  local box = W.Box(side, C.panel, C.border)
  box:SetPoint("BOTTOMLEFT", 14, 14)
  box:SetPoint("BOTTOMRIGHT", -14, 14)
  box:SetHeight(176)
  local ah = W.PanelTitle(box, "Price Alerts")
  ah:SetPoint("TOPLEFT", 12, -12)

  -- a ladder purchase waiting on your click: covers the alerts while it lasts
  local ob = W.Box(side, C.panel, C.gold)
  ob:SetAllPoints(box)
  ob:SetFrameLevel(box:GetFrameLevel() + 10)
  ob:EnableMouse(true)
  ob.head = W.Heading(ob, "Buy")
  ob.head:SetPoint("TOPLEFT", 12, -12)
  ob.text = W.Text(ob, 12, C.text)
  ob.text:SetPoint("TOPLEFT", 12, -34)
  ob.text:SetPoint("RIGHT", -12, 0)
  ob.text:SetJustifyH("LEFT")
  ob.text:SetWordWrap(true)
  ob.buy = W.Button(ob, "Buy", 90, 28, "gold")
  ob.buy:SetPoint("BOTTOMLEFT", 12, 12)
  ob.buy:SetScript("OnClick", function() FI.Ladder:Confirm() end)
  ob.cancel = W.Button(ob, "Cancel", 90, 28, "pill")
  ob.cancel:SetPoint("LEFT", ob.buy, "RIGHT", 8, 0)
  ob.cancel:SetScript("OnClick", function() FI.Ladder:Cancel() end)
  ob:Hide()
  tab.orderBox = ob

  local function alertRow(label, dir, y)
    local fs = W.Text(box, 12, C.text)
    fs:SetText(FI.Tr(label))
    fs:SetPoint("TOPLEFT", 12, y - 6)
    local e = W.EditBox(box, 96, "e.g. 3g50s", true)
    e:SetPoint("TOPRIGHT", -12, y)
    e:SetScript("OnEnterPressed", function(self)
      self:ClearFocus()
      if not T.itemID then return end
      local text = self:GetText()
      if text == "" then
        FI.Alerts:SetAlert(T.itemID, dir, nil)
      else
        local copper = FI.ParseMoney(text)
        if not copper then FI:Print("Couldn't read \"%s\". Try 3g50s or 3.5.", text); return end
        FI.Alerts:SetAlert(T.itemID, dir, copper)
      end
      T:Refresh()
    end)
    return e
  end
  tab.belowBox = alertRow("Notify below", "below", -34)
  tab.aboveBox = alertRow("Notify above", "above", -66)

  tab.alertState = W.Text(box, 11, C.muted)
  tab.alertState:SetPoint("TOPLEFT", 12, -102)
  tab.alertState:SetPoint("RIGHT", -12, 0)
  tab.alertState:SetWordWrap(true)
  local hint = W.Text(box, 10, C.muted)
  hint:SetPoint("BOTTOMLEFT", 12, 12)
  hint:SetPoint("RIGHT", -12, 0)
  hint:SetWordWrap(true)
  hint:SetText(FI.Tr("Checked on every scan against the lowest price. Enter to save, clear the box to remove."))
end

-- ---------------------------------------------------------------------------
function T:Build(parent)
  H = FI.History
  local tab = CreateFrame("Frame", nil, parent)
  tab:SetAllPoints()
  self.frame = tab
  self.watch = {}
  buildWatchlist(tab)
  buildCenter(tab)
  buildRight(tab)
  self:BuildProfile(tab)
  tab.Refresh = function() T:Refresh() end
  return tab
end

function T:SetItem(itemID)
  self.itemID = itemID
  if self.frame and self.frame:IsVisible() then self:Refresh() end
end

-- Pick something sensible to show when nothing is selected
local function defaultItem()
  local list = FI.Alerts:WatchlistItems()
  if list[1] then return list[1] end
  list = FI.Alerts:List()
  if list[1] then return list[1] end
  local best, bestV
  for id, it in pairs(FI:Realm().items) do
    local v = (it.mkt or 0) * (it.qty or 0)
    if (it.seen or it.imported) and (not bestV or v > bestV) then best, bestV = id, v end
  end
  return best
end

local function setChange(tab, v)
  local c = FI.ChangeColor(v)
  tab.pill.text:SetTextColor(c[1], c[2], c[3])
  tab.pill.text:SetText(FI.Tr(v and FI.Percent(v) or "new"))
  tab.pill:SetWidth(tab.pill.text:GetStringWidth() + 2)
end

-- The chart grows with the window: whatever height the stats row doesn't need
function T:FitChart()
  local tab = self.frame
  local h = tab.center:GetHeight()
  if not h or h < 200 then return end
  tab.box:SetHeight(math.max(240, h - 96 - 62 - 16 - FLOW_H - 10))
end

-- Header and stats follow whatever window the chart shows (preset, zoom or pan)
local PRESET_LABEL = {
  ["15M"] = "past 15 minutes", ["1H"] = "past hour", ["6H"] = "past 6 hours", ["12H"] = "past 12 hours",
  ["1D"] = "past 24 hours", ["1W"] = "past 7 days", ["1M"] = "past 30 days", ["All"] = "all history",
}
function T:OnChartDrawn(info)
  local tab = self.frame
  local view = tab.view
  self.tf = view.preset
  local it = self.itemID and FI:Item(self.itemID)
  if not it or not it.mkt then return end
  local label = view.customSpan and ("showing " .. FI.Duration(info.span)) or (PRESET_LABEL[view.preset] or "")
  if info.offset and info.offset > 0 then label = label .. ", ending " .. FI.Duration(info.offset) .. " ago" end
  local fromAtr = it.imported and (not it.seen or it.imported > it.seen)
  tab.tfLabel:SetText(FI.Tr(label .. "  ·  " .. (FI.Pack.Is(it) and ("Blizzard data " .. FI.Ago(it.packT))
    or fromAtr and ("from Auctionator " .. FI.Ago(it.imported)) or ("scanned " .. FI.Ago(it.seen)))))
  setChange(tab, info.change)
  tab.stats[1].value:SetText(FI.Tr(info.hi and info.hi > -math.huge and FI.Coins(info.hi) or "-"))
  tab.stats[2].value:SetText(FI.Tr(info.lo and info.lo < math.huge and FI.Coins(info.lo) or "-"))
  tab.stats[4].value:SetText(FI.Tr(info.sold and FI.Number(info.sold) or "-"))
  setFlow(tab, it, info)
end

-- Market Depth, as a price ladder: live listings while the AH is open (see Ladder.lua),
-- the last scan's otherwise
function T:DrawDepth(it)
  local tab = self.frame
  local id = self.itemID
  local levels, listed, live, depthT = FI.Ladder:Levels(id, it)
  self.ladder = levels
  local qmax, wallI = 0, nil
  for i, lv in ipairs(levels) do
    if i > #tab.depthRows then break end
    if lv.qty > qmax then qmax, wallI = lv.qty, i end
  end
  local cum, below = 0, 0
  for i, r in ipairs(tab.depthRows) do
    local lv = levels[i]
    if lv then
      cum = cum + lv.qty
      if wallI and i < wallI then below = below + lv.qty end
      r.price:SetText(FI.Tr(FI.Coins(lv.price)))
      r.qty:SetText(FI.Tr(FI.Number(lv.qty)))
      r.cum:SetText(FI.Tr(FI.Number(cum)))
      r.bar:SetWidth(math.max(1, lv.qty / qmax * r:GetWidth()))
      local wall = i == wallI
      r.bar:SetColorTexture(C.down[1], C.down[2], C.down[3], wall and 0.42 or 0.2)
      local qc = wall and C.gold or C.text
      r.qty:SetTextColor(qc[1], qc[2], qc[3])
      r.mine:SetShown(lv.own > 0)
      r:Show()
    else
      r:Hide()
    end
  end
  -- older than the price shown: say so (WoW has no buy orders, so this is only listings)
  local age = (not live and depthT and it and it.seen and depthT < it.seen) and ("|cffe8b84afrom your scan " .. FI.Ago(depthT) .. "|r") or nil
  tab.listed:SetText(FI.Tr((live and "|cff66c761Live|r  ·  " or "") .. (age or (listed and (FI.Number(listed) .. " listed") or ""))))
  local text
  if wallI and wallI > 1 and qmax >= 20 then
    text = ("Wall: |cffe6e0d1%s|r at %s. Only %s below it."):format(FI.Number(qmax), FI.Coins(levels[wallI].price), FI.Number(below))
  elseif levels[1] then
    text = "No big wall right now."
  else
    text = live and "Nothing listed right now." or "Nothing listed in the last scan."
  end
  if FI.ahOpen and id then
    local hint = "Loading live listings..."
    if live then
      local book = FI.Ladder:Live(id)
      hint = (book and book.itemKey) and "Buy gear at the Auction House. Right-click to post under a price."
        or "Click a price to buy up to it, right-click to post under it."
    end
    text = text .. "\n|cff9e998f" .. hint .. "|r"
    FI.Ladder:Load(id, true) -- keeps them current while you watch (every 30 s at most)
  end
  tab.wall:SetText(FI.Tr(text))
  self:DrawOrder()
end

-- the purchase waiting on your click, if any
function T:DrawOrder()
  local tab = self.frame
  local o = FI.Ladder.order
  local ob = tab.orderBox
  ob:SetShown(o ~= nil)
  if not o then return end
  local name = FI:ItemName(o.id) or ("item " .. o.id)
  if o.state == "pricing" then
    ob.text:SetText(FI.Tr(("%s x%s, up to %s each.\n|cff9e998fGetting the game's price...|r"):format(name, FI.Number(o.qty), FI.Coins(o.upTo))))
  elseif o.state == "ready" then
    local q = o.quote
    local moved = FI.Ladder.Moved(o) and ("\n|cffffb34dUp %s since the ladder: listings moved.|r"):format(FI.Money(q.total - o.est)) or ""
    -- (each: the average. The quote's unit price is its dearest tier's, not what each costs.)
    local each = o.qty > 0 and math.floor(q.total / o.qty + 0.5) or q.unit
    ob.text:SetText(FI.Tr(("%s x%s\nfor |cffffffff%s|r (%s each).%s"):format(name, FI.Number(o.qty), FI.Money(q.total), FI.Coins(each), moved)))
  else
    ob.text:SetText(FI.Tr(("%s x%s\n|cff9e998fBuying...|r"):format(name, FI.Number(o.qty))))
  end
  if o.state == "ready" then ob.buy:Enable() else ob.buy:Disable() end
  if o.state == "buying" then ob.cancel:Disable() else ob.cancel:Enable() end
end

function T:LadderClick(i, button)
  local id = self.itemID
  if not id then return end
  local L = FI.Ladder
  if not FI.ahOpen then return FI:Print("Open the Auction House to trade from the ladder.") end
  if not L:Live(id) then
    L:Load(id)
    return FI:Print("Loading live listings for %s: click again in a moment.", FI:ItemLink(id) or FI:ItemName(id))
  end
  if button == "RightButton" then return L:Post(id, i) end
  local ok, why = L:Buy(id, i)
  if not ok and why then FI:Print(why) end
end

function T:LadderTip(row)
  local lv = self.ladder and self.ladder[row.index]
  if not lv then return end
  local L = FI.Ladder
  GameTooltip:SetOwner(row, "ANCHOR_LEFT")
  GameTooltip:AddLine(FI.Tr(FI.Money(lv.price) .. " each"))
  GameTooltip:AddDoubleLine(FI.Tr("Listed at this price"), FI.Tr(FI.Number(lv.qty)), C.soft[1], C.soft[2], C.soft[3], 1, 1, 1)
  if lv.own > 0 then GameTooltip:AddDoubleLine(FI.Tr("Yours"), FI.Tr(FI.Number(lv.own)), C.soft[1], C.soft[2], C.soft[3], C.gold[1], C.gold[2], C.gold[3]) end
  local live = L:Live(self.itemID)
  if live then
    local qty, cost = L.UpTo(live.levels, row.index)
    GameTooltip:AddLine(" ")
    if live.itemKey then
      GameTooltip:AddLine(FI.Tr("Buy gear at the Auction House."), 0.55, 0.58, 0.64, true)
    elseif qty > 0 then
      GameTooltip:AddLine(FI.Tr(("Click: buy all %s up to here for %s (%s each on average)"):format(FI.Number(qty), FI.Money(cost), FI.Money(math.floor(cost / qty + 0.5)))), 0.4, 0.78, 0.38, true)
    end
    GameTooltip:AddLine(FI.Tr(("Right-click: post yours at %s"):format(FI.Money(L.PostPrice(live.levels, row.index)))), 0.94, 0.38, 0.23, true)
    if not live.itemKey then
      GameTooltip:AddLine(FI.Tr("Buying asks the game for its price first; nothing is bought until you click Buy."), 0.55, 0.58, 0.64, true)
    end
  elseif FI.ahOpen then
    GameTooltip:AddLine(FI.Tr("From the last scan. Click to load live listings."), 0.55, 0.58, 0.64, true)
  else
    GameTooltip:AddLine(FI.Tr("From the last scan. Open the Auction House to buy and post from this ladder."), 0.55, 0.58, 0.64, true)
  end
  GameTooltip:Show()
end

-- Is the item on the list being viewed?
function T:OnActiveList(id)
  return FI.Alerts:OnWatchlist(nil, id)
end

-- /goon watch export: the Chart tab with the list's code in the Share box, selected to
-- copy (the chat frame's text can't be copied)
---@return boolean shown
function T:ShareList(name)
  if not FI.Alerts:SetActiveWatchlist(name) then return false end
  FI.UI:Show("chart")
  local tab = self.frame
  if not tab or not tab.listDialog then return false end
  if self.view ~= "Chart" then self.view = "Chart"; self:Refresh() end
  showListDialog(tab, "share")
  return tab.listDialog:IsShown() and true or false
end

-- the picker: each list with how many items it has, the active one picked
function T:RefreshListPicker()
  local tab = self.frame
  if not tab or not tab.listPicker then return end
  local A = FI.Alerts
  local picker = tab.listPicker
  local entries, sig, active = {}, {}, nil
  for i, l in ipairs(A:Watchlists()) do
    entries[i] = { ("%s (%d)"):format(l.name, l.count), l.name }
    sig[i] = l.name .. "\n" .. l.count
    if l.active then active = l.name end
  end
  sig = table.concat(sig, "\n")
  -- Rebuilt only when a name or a count changed, never from inside its own pick: the
  -- game's menu is still handling the click then (Widgets.lua, W.Dropdown), and this
  -- runs from the pick (pick, the active list changes, FI_WATCH_CHANGED, Refresh).
  if sig ~= self.listSig then
    if picker.picking then
      FI:Debounce("chartLists", 0, function()
        if T.frame and T.frame:IsVisible() then T:Refresh() end
      end)
    else
      self.listSig = sig
      picker:SetEntries(entries)
    end
  end
  picker:Select(active)
  -- a dialog about one list (rename, delete, share) closes when another list is picked
  local d = tab.listDialog
  if d and d:IsShown() and d.mode ~= "new" and d.mode ~= "import" and d.list ~= active then d:Hide() end
end

function T:Refresh()
  local tab = self.frame
  if not tab then return end
  self:RefreshListPicker()
  local realm = FI:Realm()
  -- the watchlist, in the order picked by its headers
  local wrows, now = {}, time()
  for _, wid in ipairs(FI.Alerts:WatchlistItems()) do
    local wit = FI:Item(wid)
    wrows[#wrows + 1] = { id = wid, name = FI:ItemName(wid), price = wit and wit.mkt,
      c7 = wit and wit.mkt and H.Stats(wit, now).c7 or nil }
  end
  W.SortRows(wrows, self.watchSort.sort, self.watchSort.dir)
  self.watch = {}
  for i, w in ipairs(wrows) do self.watch[i] = w.id end
  tab.watchList:SetCount(#self.watch)
  tab.watchEmpty:SetShown(#self.watch == 0)

  if not self.itemID then
    self.itemID = defaultItem()
  end
  local id = self.itemID
  -- Chart or Profile: the profile takes the chart's and the depth panel's place
  local profile = self.view == "Profile"
  tab.viewChoice:Select(self.view)
  tab.box:SetShown(not profile)
  for _, s in ipairs(tab.stats) do s:SetShown(not profile) end
  tab.flow:SetShown(not profile)
  tab.side:SetShown(not profile)
  tab.profile:SetShown(profile)
  if profile then self:DrawProfile(id) end
  self:FitChart()
  if not id then
    tab.name:SetText(FI.Tr("No data yet"))
    tab.price:SetText("")
    tab.pill:Hide()
    tab.tfLabel:SetText(FI.Tr("Open the Auction House and scan to start."))
    tab.icon:SetTexture(nil)
    tab.watchBtn:Hide()
    tab.view:SetItem(nil)
    tab.view.empty:SetText(FI.Tr("Open the Auction House: Goonberg Terminal scans it and starts building charts."))
    self:DrawDepth(nil)
    return
  end
  local it = FI:Item(id)
  tab.watchBtn:Show()
  tab.watchBtn:SetOn(T:OnActiveList(id))
  tab.icon:SetTexture(FI:ItemIcon(id))
  tab.name:SetText(FI.Tr(FI:ItemName(id)))
  tab.name:SetTextColor(FI:ItemQualityColor(id))

  local w = realm.watch[id]
  tab.belowBox:SetText(w and w.below and FI.Money(w.below, true):gsub(" ", "") or "")
  tab.aboveBox:SetText(w and w.above and FI.Money(w.above, true):gsub(" ", "") or "")
  if w and (w.belowFired or w.aboveFired) then
    tab.alertState:SetText(FI.Tr("|c" .. FI.hex.gold .. "Triggered.|r Re-arms when the price moves back."))
  elseif w and (w.below or w.above) then
    tab.alertState:SetText(FI.Tr("|cff66c761Armed.|r"))
  else
    tab.alertState:SetText(FI.Tr("No alert set for this item."))
  end

  if not it or not it.mkt then
    tab.price:SetText("-")
    tab.pill:Hide()
    tab.tfLabel:SetText(FI.Tr("Not seen on the AH yet"))
    for _, s in ipairs(tab.stats) do s.value:SetText("-") end
    tab.view:SetItem(id)
    self:DrawDepth(nil)
    tab.watchList:Refresh()
    return
  end

  local s = H.Stats(it, now)
  tab.price:SetText(FI.Tr(FI.Coins(it.mkt)))
  tab.pill:Show()
  tab.stats[3].value:SetText(FI.Tr(FI.Number(s.qty)))
  tab.view:SetItem(id) -- draws, then OnChartDrawn fills the header and stats
  self:DrawDepth(it)
  tab.watchList:Refresh()
end

-- (IsVisible: the last tab stays "shown" inside the closed window, and opening the
-- window refreshes the tab anyway)
FI:On("FI_WATCH_CHANGED", function() if T.frame and T.frame:IsVisible() then T:Refresh() end end)
-- live listings arrived, or a ladder purchase moved on: redraw the ladder only
FI:On("FI_LADDER", function(_, what)
  if not (T.frame and T.frame:IsVisible() and T.view ~= "Profile") then return end
  if type(what) == "number" and what ~= T.itemID then return end
  T:DrawDepth(T.itemID and FI:Item(T.itemID))
end)
FI:On("FI_AH_OPEN", function() if T.frame and T.frame:IsVisible() then T:DrawDepth(T.itemID and FI:Item(T.itemID)) end end)
FI:On("FI_ITEM_LOADED", function()
  FI:Debounce("chart", 0.3, function()
    if T.frame and T.frame:IsVisible() then T:Refresh() end
  end)
end)
