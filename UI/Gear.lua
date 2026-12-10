-- Goonberg Terminal: the Gear and Consumes tabs (one list layout, two sets of rows)
---@type string, GoonbergTerminal
local _, FI = ...
local W = FI.Widgets
local C = FI.colors

local function onClick(self, button)
  local row = self.row
  if not row or row.header then return end
  if IsModifiedClick("CHATLINK") then
    local link = FI:ItemLink(row.id)
    if link then ChatEdit_InsertLink(link) end
  elseif button == "RightButton" then
    FI.UI:ShowItem(row.id)
  else
    FI.DealsTab:FindOnAH(row.id)
  end
end

local function onEnter(self)
  if not self.row or self.row.header then return end
  GameTooltip:SetOwner(self, "ANCHOR_CURSOR_RIGHT")
  GameTooltip:SetItemByID(self.row.id)
  GameTooltip:AddLine(FI.Tr("|cff9e998fClick: find it on the AH. Right-click: chart. Shift-click: link.|r"))
  GameTooltip:Show()
end

-- name on the left; the rest are { key, label, x = offset from the right edge, w }
local function build(T, parent, cols, footer)
  local tab = CreateFrame("Frame", nil, parent)
  tab:SetAllPoints()
  T.frame = tab
  local tbl = W.Box(tab, C.panel, C.border)
  tbl:SetPoint("TOPLEFT", 16, -54)
  tbl:SetPoint("BOTTOMRIGHT", -16, 16)
  local head = W.TableHeader(tbl, 30)
  local function column(frame, color, col)
    local fs = W.Text(frame, 12, color)
    fs:SetPoint("LEFT", frame, "RIGHT", col.x, 0)
    fs:SetWidth(col.w)
    fs:SetJustifyH("LEFT")
    fs:SetWordWrap(false)
    return fs
  end
  local title = W.Text(head, 12, C.soft)
  title:SetPoint("LEFT", 14, 0)
  title:SetText(FI.Tr("Item"))
  for _, col in ipairs(cols) do column(head, C.soft, col):SetText(FI.Tr(col.label)) end

  local holder = CreateFrame("Frame", nil, tbl)
  holder:SetPoint("TOPLEFT", 1, -31)
  holder:SetPoint("BOTTOMRIGHT", -1, 30)
  T.list = W.List(holder, 30, 30, function(list)
    local r = CreateFrame("Button", nil, list)
    r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(20, 20)
    r.icon:SetPoint("LEFT", 12, 0)
    r.name = W.Text(r, 12, C.text)
    r.name:SetPoint("LEFT", r.icon, "RIGHT", 8, 0)
    r.name:SetPoint("RIGHT", r, "RIGHT", cols[1].x - 8, 0)
    r.name:SetJustifyH("LEFT")
    r.name:SetWordWrap(false)
    r.cells = {}
    for _, col in ipairs(cols) do r.cells[col.key] = column(r, C.soft, col) end
    r:SetScript("OnClick", onClick)
    r:SetScript("OnEnter", onEnter)
    r:SetScript("OnLeave", GameTooltip_Hide)
    return r
  end, function(r, i)
    local row = T.rows[i]
    r.row = row
    r.icon:SetShown(not row.header)
    if row.header then
      r.name:SetText(row.header)
      r.name:SetTextColor(C.gold[1], C.gold[2], C.gold[3])
      for _, col in ipairs(cols) do r.cells[col.key]:SetText("") end
      return
    end
    r.icon:SetTexture(FI:ItemIcon(row.id))
    r.name:SetText(FI.Tr((row.rank and (row.rank .. ".  ") or "") .. row.name))
    r.name:SetTextColor(FI:ItemQualityColor(row.id))
    for _, col in ipairs(cols) do r.cells[col.key]:SetText(FI.Tr(row.text[col.key])) end
  end, true)
  T.list:SetAllPoints(holder)

  T.footer = W.Text(tbl, 11, C.muted)
  T.footer:SetPoint("BOTTOMLEFT", 14, 10)
  T.footer:SetPoint("RIGHT", -14, 0)
  T.footer:SetJustifyH("LEFT")
  T.footer:SetWordWrap(false)
  T.note = footer
  T.rows = {}
  tab.Refresh = function() T:Refresh() end
  return tab
end

local function show(T, rows, key, extra)
  T.rows = rows
  if key ~= T.listKey then T.listKey, T.list.offset = key, 0 end
  T.list:SetCount(#rows)
  T.footer:SetText(FI.Tr((#rows == 0 and (FI.Tr("Nothing matches.") .. "  ") or "") .. (extra or "") .. FI.Tr(T.note)))
end

-- ---------------------------------------------------------------------------
-- Gear
-- ---------------------------------------------------------------------------
local Gear = { show = "Upgrades", ahead = 0, search = "" }
FI.GearTab = Gear

function Gear:Build(parent)
  local tab = build(self, parent, {
    { key = "slot", label = "Slot", x = -625, w = 90 },
    { key = "req", label = "Req", x = -525, w = 36 },
    { key = "gain", label = "Upgrade", x = -485, w = 70 },
    { key = "price", label = "Last seen price", x = -410, w = 140 },
    { key = "from", label = "Source", x = -265, w = 255 },
  }, "Upgrade % is Pawn's (a rough score without Pawn). Prices are from the last scan, not live: it may have sold.")

  local which = W.Dropdown(tab, { "Upgrades", "All usable" }, function(v) self.show = v; self:Refresh() end, 130, "Show")
  which:SetPoint("TOPLEFT", 16, -16)
  which:Select(self.show)
  local levels = W.Dropdown(tab, { { "Now", 0 }, { "+3 levels", 3 }, { "+5 levels", 5 }, { "+10 levels", 10 } },
    function(v) self.ahead = v; self:Load() end, 120, "Level")
  levels:SetPoint("LEFT", which, "RIGHT", 60, 0)
  levels:Select(self.ahead)
  local search = W.EditBox(tab, 220, "Search item, slot, source")
  search:SetPoint("TOPRIGHT", -16, -16)
  search:HookScript("OnTextChanged", function(box)
    self.search = (box:GetText() or ""):lower()
    self:Refresh()
  end)
  tab:SetScript("OnShow", function() self:Load() end) -- you may have changed gear or level
  return tab
end

-- headings by inventory slot, top of the character sheet to the bottom
local PIECES = {
  { 1, "Head" }, { 2, "Neck" }, { 3, "Shoulders" }, { 15, "Back" }, { 5, "Chest" }, { 9, "Wrist" }, { 10, "Hands" },
  { 6, "Waist" }, { 7, "Legs" }, { 8, "Feet" }, { 11, "Rings" }, { 13, "Trinkets" }, { 16, "Weapons" },
  { 17, "Off hand" }, { 18, "Ranged / wand" },
}

-- what the list depends on: while this is the same, reopening the tab keeps it
local function loadKey(ahead)
  local parts = { ahead, UnitLevel("player"), tostring(FI.market), FI:Realm().lastScan or 0, tostring(FI.Gear:HasPawn()) }
  for slot = 1, 18 do parts[#parts + 1] = GetInventoryItemLink("player", slot) or "" end
  return table.concat(parts, "|")
end

-- Shows the list once, when it's all in, so it never reorders under your mouse
function Gear:Load()
  local key = loadKey(self.ahead)
  if key == self.key then return self:Refresh() end
  self.key = key
  self:Refresh()
  -- a list from before stays up while the new one is built, then is swapped in once
  local doing = self.all and "Updating" or "Loading items"
  self.footer:SetText(FI.Tr(doing .. "..."))
  FI.Gear:Load(self.ahead, function(left)
    self.footer:SetText(FI.Tr((doing .. ", %d to go..."):format(left)))
  end, function(rows, failed)
    self.all, self.missing = rows, failed
    self:Refresh()
  end)
end

function Gear:Refresh()
  if not self.frame then return end
  if not self.all then
    self.rows = {}
    self.list:SetCount(0)
    return
  end
  local byPiece, q = {}, self.search
  local pawn = FI.Gear:HasPawn()
  for _, r in ipairs(self.all) do
    local upgrade
    if pawn then upgrade = r.pct ~= nil else upgrade = r.gain > 0 end
    if (self.show ~= "Upgrades" or upgrade)
      and (q == "" or (r.name .. " " .. r.slot .. " " .. r.from):lower():find(q, 1, true)) then
      r.text = r.text or { slot = r.slot, req = r.req > 1 and tostring(r.req) or "-",
        -- (Pawn's 100 and up means an empty slot: it shows no number either)
        gain = r.pct and (r.pct >= 100 and "|cff4cd964new|r" or ("|cff4cd964+%.0f%%|r"):format(r.pct * 100))
          or (pawn and "-" or (r.gain > 0 and "|cff4cd964+" or "|cff9e998f") .. ("%.1f|r"):format(r.gain)),
        price = r.price and (FI.Coins(r.price) .. (r.priceT and (" |cff9e998f" .. FI.Ago(r.priceT) .. "|r") or "")) or "-",
        from = r.from }
      byPiece[r.piece] = byPiece[r.piece] or {}
      table.insert(byPiece[r.piece], r)
    end
  end
  local rows = {}
  for _, piece in ipairs(PIECES) do
    local items = byPiece[piece[1]]
    if items then
      table.sort(items, function(a, b)
        if (a.pct or -1) ~= (b.pct or -1) then return (a.pct or -1) > (b.pct or -1) end
        if a.gain ~= b.gain then return a.gain > b.gain end
        return a.id < b.id
      end)
      rows[#rows + 1] = { header = ("%s (%d)"):format(FI.Tr(piece[2]), #items) }
      for _, r in ipairs(items) do rows[#rows + 1] = r end
    end
  end
  show(self, rows, self.show .. self.ahead .. q,
    self.missing > 0 and (FI.Tr(("%d items never loaded."):format(self.missing)) .. "  ") or "")
end

-- ---------------------------------------------------------------------------
-- Consumes
-- ---------------------------------------------------------------------------
local Con = {}
FI.ConsumesTab = Con

function Con:Build(parent)
  local tab = build(self, parent, {
    { key = "kind", label = "Type", x = -560, w = 100 },
    { key = "what", label = "What it does", x = -450, w = 250 },
    { key = "have", label = "In bags", x = -190, w = 60 },
    { key = "price", label = "AH price", x = -120, w = 110 },
  }, "Ranked best first for the role (Classic's list). Red level: you can't use it yet.")
  self.role = self.role or FI.Gear:DefaultRole()
  local roles = W.Dropdown(tab, FI.Gear.ROLES, function(v) self.role = v; self:Refresh() end, 130, "Role")
  roles:SetPoint("TOPLEFT", 16, -16)
  roles:Select(self.role)
  return tab
end

function Con:Refresh()
  if not self.frame then return end
  local rows, level = {}, UnitLevel("player")
  local count = FI.GetItemCount
  for _, c in ipairs(FI.Gear.CONSUMES[self.role]) do
    local id = c[1]
    if FI.GetItemInfoInstant(id) then -- skip what this game doesn't have
      local name = FI:ItemName(id)
      local _, _, _, _, req = FI.GetItemInfo(id)
      local price = FI:Price(id)
      local kind = c[2]
      if req and req > level then kind = kind .. (" |cffff5555(%d)|r"):format(req) end
      rows[#rows + 1] = { id = id, rank = #rows + 1, name = name,
        text = { kind = kind, what = c[3], have = tostring(count(id) or 0), price = price and FI.Coins(price) or "-" } }
    end
  end
  show(self, rows, self.role)
end

FI:On("FI_ITEM_LOADED", function()
  if Con.frame and Con.frame:IsVisible() then FI:Debounce("consumeLoad", 0.3, function() Con:Refresh() end) end
end)
