-- Goonberg Terminal: the Goblins tab of the Flight Path Casino. Open a case (a strip of
-- cards spins and lands on your goblin), look through your collection, and buy and sell
-- goblins with everyone on your realm (Goblins.lua). Cards show the game's own 3D
-- goblin models: nothing is copied into the addon.
---@type string, GoonbergTerminal
local _, FI = ...
local W = FI.Widgets
local C = FI.colors
local GB = FI.Goblins
local CUI = FI.CasinoUI

local G = { view = "Open", sort = "rarity", msort = "rarity", page = 1, mpage = 1 }
FI.GoblinsUI = G

local CARD_W, CARD_H, GAP = 80, 110, 6
local STEP = CARD_W + GAP
local SPIN_SECS = 5.5
local STRIP_LEN, LAND_AT = 44, 38   -- cards in a spin, and where yours sits
local PER_PAGE, MPER_PAGE = 10, 7
local PREFIX = "GoonGob"

local function sound(name) if CUI.sound then CUI.sound(name) end end
local function rarity(card) return GB.RARITY[GB.CARDS[card].r] end
local function hex(c) return ("%02x%02x%02x"):format(c[1] * 255, c[2] * 255, c[3] * 255) end
local function cardName(card)
  local c = GB.CARDS[card]
  return ("|cff%s%s|r"):format(hex(GB.RARITY[c.r].color), c.name)
end

-- ---------------------------------------------------------------------------
-- A card: the goblin's model on a rarity-coloured card. Foil cards get a moving shine.
-- ---------------------------------------------------------------------------
local shining = {}
local function makeCard(parent, w, h)
  local f = W.Box(parent, { 0.07, 0.07, 0.07 }, C.border, 1, true)
  f:SetSize(w, h)
  f.tint = W.Tex(f, { 1, 1, 1 }, 0.12, "BACKGROUND")
  f.tint:SetPoint("TOPLEFT", 1, -1)
  f.tint:SetPoint("BOTTOMRIGHT", -1, 1)
  local m = CreateFrame("PlayerModel", nil, f)
  m:SetPoint("TOPLEFT", 3, -3)
  m:SetPoint("BOTTOMRIGHT", -3, 26)
  f.model = m
  f.name = W.Text(f, 11, C.text)
  f.name:SetPoint("BOTTOMLEFT", 4, 13)
  f.name:SetPoint("BOTTOMRIGHT", -4, 13)
  f.name:SetJustifyH("CENTER")
  f.tier = W.Text(f, 11, C.muted)
  f.tier:SetPoint("BOTTOM", 0, 2)
  -- the shine sits above the model
  local over = CreateFrame("Frame", nil, f)
  over:SetAllPoints()
  over:SetFrameLevel(m:GetFrameLevel() + 3)
  if over.SetClipsChildren then over:SetClipsChildren(true) end
  local s = over:CreateTexture(nil, "OVERLAY")
  s:SetColorTexture(1, 1, 1, 1)
  s:SetSize(math.floor(w * 0.35), h * 1.6)
  if s.SetGradient and CreateColor then
    pcall(s.SetGradient, s, "HORIZONTAL", CreateColor(1, 1, 1, 0), CreateColor(1, 0.95, 0.75, 0.45))
  else
    s:SetAlpha(0.25)
  end
  if s.SetRotation then pcall(s.SetRotation, s, -0.5) end
  s:Hide()
  f.shine, f.over = s, over
  return f
end

local function setCard(f, card, facing)
  if not card or not GB.CARDS[card] then f:Hide(); return end
  local c = GB.CARDS[card]
  local r = GB.RARITY[c.r]
  f:Show()
  f:SetBackdropBorderColor(r.color[1], r.color[2], r.color[3], 1)
  f.tint:SetColorTexture(r.color[1], r.color[2], r.color[3], c.r >= 5 and 0.22 or 0.12)
  if f.card ~= card then
    f.card = card
    pcall(f.model.ClearModel, f.model)
    pcall(f.model.SetDisplayInfo, f.model, c.model)
    pcall(f.model.SetPortraitZoom, f.model, 0)
    pcall(f.model.SetCamDistanceScale, f.model, 1.15)
  end
  pcall(f.model.SetFacing, f.model, facing or 0.35)
  f.name:SetText(c.name)
  f.tier:SetText(r.name)
  f.tier:SetTextColor(r.color[1], r.color[2], r.color[3])
  if c.r == 6 then shining[f] = true; f.shine:Show() else shining[f] = nil; f.shine:Hide() end
end
G.makeCard, G.setCard = makeCard, setCard

local shineT = 0
local function moveShines(elapsed)
  shineT = (shineT + elapsed * 0.6) % 1.6
  for f in pairs(shining) do
    if f:IsVisible() then
      local w = f:GetWidth() or CARD_W
      f.shine:ClearAllPoints()
      f.shine:SetPoint("CENTER", f, "LEFT", (shineT - 0.3) * w * 1.2, 0)
    end
  end
end

-- ---------------------------------------------------------------------------
-- Building
-- ---------------------------------------------------------------------------
function G:Build(parent)
  if self.frame then return self.frame end
  local f = CreateFrame("Frame", nil, parent)
  f:SetPoint("TOPLEFT", 0, -70)
  f:SetPoint("BOTTOMRIGHT")
  f:Hide()
  self.frame = f

  local views = {}
  local prev
  for _, v in ipairs({ { "Open", "Open a Case" }, { "Collection", "Collection" }, { "Market", "Market" } }) do
    local b = W.Button(f, v[2], 112, 22, "pill")
    if prev then b:SetPoint("LEFT", prev, "RIGHT", 4, 0) else b:SetPoint("TOPLEFT", 12, 0) end
    b:SetScript("OnClick", function() G:SetView(v[1]) end)
    views[v[1]] = b
    prev = b
  end
  self.viewBtns = views
  self.points = W.Text(f, 12, C.text)
  self.points:SetPoint("TOPRIGHT", -14, -28)
  self.supply = W.Text(f, 11, C.muted)
  self.supply:SetPoint("TOPLEFT", 14, -28)
  self.supply:SetPoint("RIGHT", self.points, "LEFT", -10, 0)
  -- (a text can't take the mouse: a frame over it shows what the count means)
  local hover = CreateFrame("Frame", nil, f)
  hover:SetAllPoints(self.supply)
  hover:EnableMouse(true)
  hover:SetScript("OnEnter", function(s)
    GameTooltip:SetOwner(s, "ANCHOR_BOTTOM")
    GameTooltip:AddLine("Your market's goblin supply", 1, 0.82, 0)
    GameTooltip:AddLine(("Only %s goblins can be minted on your market (your ruleset and faction). The count is what Goonberg players' games have shared with each other on the casino channel, so it's the best known total, not an exact one. When it's full, cases close and the Market is the only way to get goblins."):format(FI.Number(GB.SUPPLY)), 1, 1, 1, true)
    GameTooltip:Show()
  end)
  hover:SetScript("OnLeave", GameTooltip_Hide)

  -- Open a case
  local open = CreateFrame("Frame", nil, f)
  open:SetPoint("TOPLEFT", 0, -44)
  open:SetPoint("BOTTOMRIGHT")
  self.openView = open
  local strip = CreateFrame("Frame", nil, open)
  strip:SetPoint("TOPLEFT", 12, -4)
  strip:SetPoint("TOPRIGHT", -12, -4)
  strip:SetHeight(CARD_H + 8)
  if strip.SetClipsChildren then strip:SetClipsChildren(true) end
  local bg = W.Tex(strip, { 0.03, 0.03, 0.03 }, 1, "BACKGROUND")
  bg:SetAllPoints()
  self.strip = strip
  self.stripCards = {}
  for i = 1, 7 do self.stripCards[i] = makeCard(strip, CARD_W, CARD_H) end
  local mark = W.Tex(strip, C.gold, 1, "OVERLAY")
  mark:SetWidth(2)
  mark:SetPoint("TOP", 0, 0)
  mark:SetPoint("BOTTOM", 0, 0)
  local markOver = CreateFrame("Frame", nil, strip)
  markOver:SetAllPoints()
  markOver:SetFrameLevel(strip:GetFrameLevel() + 20)
  local mk = W.Tex(markOver, C.gold, 0.9, "OVERLAY")
  mk:SetWidth(2); mk:SetPoint("TOP"); mk:SetPoint("BOTTOM")
  self.result = W.Text(open, 14, C.text)
  self.result:SetPoint("TOP", strip, "BOTTOM", 0, -10)
  self.result:SetJustifyH("CENTER")
  local get = W.Button(open, ("Get Goblin  ·  %s chips"):format(FI.Number(GB.CASE_PRICE)), 200, 30, "gold")
  get:SetPoint("TOP", self.result, "BOTTOM", 0, -8)
  get:SetScript("OnClick", function() G:Spin() end)
  self.getBtn = get
  local odds = W.Text(open, 11, C.muted)
  odds:SetPoint("BOTTOMLEFT", 14, 12)
  odds:SetPoint("BOTTOMRIGHT", -14, 12)
  odds:SetJustifyH("CENTER")
  odds:SetWordWrap(true)
  local parts = {}
  for _, r in ipairs(GB.RARITY) do
    parts[#parts + 1] = ("|cff%s%s|r %s%%"):format(hex(r.color), r.name, (tostring(r.odds / 10):gsub("%.0$", "")))
  end
  odds:SetText(table.concat(parts, "  ·  ") .. ("\nA case costs %s Goon Chips: win them at the slots and the tables."):format(FI.Number(GB.CASE_PRICE)))

  -- Collection
  local col = CreateFrame("Frame", nil, f)
  col:SetPoint("TOPLEFT", 0, -44)
  col:SetPoint("BOTTOMRIGHT")
  col:Hide()
  self.colView = col
  local sorts = {}
  local sp
  for _, s in ipairs({ { "rarity", "Rarity" }, { "newest", "Newest" }, { "name", "Name" } }) do
    local b = W.Button(col, s[2], 66, 20, "pill")
    if sp then b:SetPoint("LEFT", sp, "RIGHT", 4, 0) else b:SetPoint("TOPLEFT", 14, 0) end
    b:SetScript("OnClick", function() G.sort = s[1]; G.page = 1; G:Refresh() end)
    sorts[s[1]] = b
    sp = b
  end
  self.sortBtns = sorts
  self.colCount = W.Text(col, 12, C.gold)
  self.colCount:SetPoint("TOPRIGHT", -14, -3)
  self.grid = {}
  for i = 1, PER_PAGE do
    local cell = makeCard(col, CARD_W - 2, CARD_H - 4)
    local row, column = math.floor((i - 1) / 5), (i - 1) % 5
    cell:SetPoint("TOPLEFT", 14 + column * (CARD_W + 4), -26 - row * (CARD_H + 2))
    cell:EnableMouse(true)
    cell:SetScript("OnMouseUp", function(selfCell) if selfCell.entry then G:Detail(selfCell.entry) end end)
    self.grid[i] = cell
  end
  local prevP = W.Button(col, "<", 30, 20)
  prevP:SetPoint("BOTTOMLEFT", 14, 8)
  prevP:SetScript("OnClick", function() G.page = math.max(1, G.page - 1); G:Refresh() end)
  local nextP = W.Button(col, ">", 30, 20)
  nextP:SetPoint("LEFT", prevP, "RIGHT", 4, 0)
  nextP:SetScript("OnClick", function() G.page = G.page + 1; G:Refresh() end)
  self.pageText = W.Text(col, 11, C.muted)
  self.pageText:SetPoint("LEFT", nextP, "RIGHT", 8, 0)
  self.emptyCol = W.Text(col, 12, C.muted)
  self.emptyCol:SetPoint("CENTER", 0, 10)
  self.emptyCol:SetText("No goblins yet. Win chips at the slots and the tables, then open a case!")

  -- A card up close (over the collection)
  local det = W.Box(f, C.bg, C.gold, 1)
  det:SetPoint("TOPLEFT", 8, -40)
  det:SetPoint("BOTTOMRIGHT", -8, 6)
  det:SetFrameLevel(col:GetFrameLevel() + 30)
  det:EnableMouse(true)
  det:Hide()
  self.detail = det
  self.bigCard = makeCard(det, 150, 205)
  self.bigCard:SetPoint("TOPLEFT", 12, -12)
  self.detInfo = W.Text(det, 12, C.text)
  self.detInfo:SetPoint("TOPLEFT", self.bigCard, "TOPRIGHT", 14, 0)
  self.detInfo:SetPoint("RIGHT", det, "RIGHT", -12, 0)
  self.detInfo:SetJustifyV("TOP")
  self.detInfo:SetWordWrap(true)
  local priceBox = CreateFrame("EditBox", nil, det, "InputBoxTemplate")
  priceBox:SetSize(90, 20)
  priceBox:SetAutoFocus(false)
  priceBox:SetNumeric(true)
  priceBox:SetPoint("BOTTOMLEFT", self.bigCard, "BOTTOMRIGHT", 20, 34)
  self.priceBox = priceBox
  local pl = W.Text(det, 11, C.muted)
  pl:SetPoint("BOTTOMLEFT", priceBox, "TOPLEFT", -4, 2)
  pl:SetText("Price in chips")
  local list = W.Button(det, "List for sale", 110, 22, "gold")
  list:SetPoint("LEFT", priceBox, "RIGHT", 8, 0)
  list:SetScript("OnClick", function() G:ListSelected() end)
  self.listBtn = list
  local back = W.Button(det, "Back", 70, 22)
  back:SetPoint("BOTTOMRIGHT", -10, 10)
  back:SetScript("OnClick", function() det:Hide(); G.selected = nil end)
  self.detNote = W.Text(det, 11, C.muted)
  self.detNote:SetPoint("BOTTOMLEFT", self.bigCard, "BOTTOMRIGHT", 14, 6)
  self.detNote:SetPoint("RIGHT", back, "LEFT", -8, 0)

  -- Market
  local mk2 = CreateFrame("Frame", nil, f)
  mk2:SetPoint("TOPLEFT", 0, -44)
  mk2:SetPoint("BOTTOMRIGHT")
  mk2:Hide()
  self.mktView = mk2
  local msorts = {}
  local mp
  for _, s in ipairs({ { "rarity", "Rarity" }, { "price", "Price" } }) do
    local b = W.Button(mk2, s[2], 66, 20, "pill")
    if mp then b:SetPoint("LEFT", mp, "RIGHT", 4, 0) else b:SetPoint("TOPLEFT", 14, 0) end
    b:SetScript("OnClick", function() G.msort = s[1]; G.mpage = 1; G:Refresh() end)
    msorts[s[1]] = b
    mp = b
  end
  self.msortBtns = msorts
  self.mktCount = W.Text(mk2, 11, C.muted)
  self.mktCount:SetPoint("TOPRIGHT", -14, -4)
  self.rows = {}
  for i = 1, MPER_PAGE do
    local r = CreateFrame("Frame", nil, mk2)
    r:SetPoint("TOPLEFT", 12, -26 - (i - 1) * 24)
    r:SetPoint("RIGHT", mk2, "RIGHT", -12, 0)
    r:SetHeight(22)
    r.bg = W.Tex(r, { 1, 1, 1 }, i % 2 == 0 and 0.03 or 0, "BACKGROUND")
    r.bg:SetAllPoints()
    r.swatch = W.Tex(r, C.border, 1)
    r.swatch:SetSize(4, 16)
    r.swatch:SetPoint("LEFT", 2, 0)
    r.name = W.Text(r, 12, C.text)
    r.name:SetPoint("LEFT", 12, 0)
    r.seller = W.Text(r, 11, C.muted)
    r.seller:SetPoint("LEFT", 170, 0)
    r.price = W.Text(r, 12, C.gold, true)
    r.price:SetPoint("RIGHT", -86, 0)
    r.btn = W.Button(r, "Buy", 74, 20, "gold")
    r.btn:SetPoint("RIGHT", 0, 0)
    r.btn:SetScript("OnClick", function() if r.listing then G:BuyOrCancel(r.listing) end end)
    self.rows[i] = r
  end
  local mprev = W.Button(mk2, "<", 30, 20)
  mprev:SetPoint("BOTTOMLEFT", 14, 8)
  mprev:SetScript("OnClick", function() G.mpage = math.max(1, G.mpage - 1); G:Refresh() end)
  local mnext = W.Button(mk2, ">", 30, 20)
  mnext:SetPoint("LEFT", mprev, "RIGHT", 4, 0)
  mnext:SetScript("OnClick", function() G.mpage = G.mpage + 1; G:Refresh() end)
  self.mpageText = W.Text(mk2, 11, C.muted)
  self.mpageText:SetPoint("LEFT", mnext, "RIGHT", 8, 0)
  self.mktNote = W.Text(mk2, 11, C.muted)
  self.mktNote:SetPoint("LEFT", self.mpageText, "RIGHT", 14, 0)
  self.mktNote:SetPoint("RIGHT", mk2, "RIGHT", -14, 0)
  self.emptyMkt = W.Text(mk2, 12, C.muted)
  self.emptyMkt:SetPoint("CENTER", 0, 10)
  self.emptyMkt:SetWidth(380)
  self.emptyMkt:SetWordWrap(true)
  self.emptyMkt:SetJustifyH("CENTER")

  f:SetScript("OnUpdate", function(_, elapsed)
    G:Animate(elapsed)
    moveShines(elapsed)
    if G.bigCard:IsVisible() then
      G.facing = ((G.facing or 0.35) + elapsed * 0.6) % (2 * math.pi)
      pcall(G.bigCard.model.SetFacing, G.bigCard.model, G.facing)
    end
    G.tickIn = (G.tickIn or 0) - elapsed
    if G.tickIn <= 0 then
      G.tickIn = 1
      if G.market then G.market:Tick() end
    end
  end)
  GB.onPoints = function() G:RefreshHeader() end
  self:LayStrip(0)
  return f
end

-- ---------------------------------------------------------------------------
-- The case
-- ---------------------------------------------------------------------------
function G:LayStrip(offset)
  local seq = self.seq
  local width = self.strip:GetWidth() or 416
  if width < 10 then width = 416 end
  local center = width / 2
  local first = math.floor((offset - center) / STEP)
  for k, card in ipairs(self.stripCards) do
    local i = first + k - 1
    local x = i * STEP - offset + center - CARD_W / 2
    card:ClearAllPoints()
    card:SetPoint("TOPLEFT", self.strip, "TOPLEFT", x, -4)
    local which = seq and seq[i + 1] or GB.CARDS[((i % #GB.CARDS) + #GB.CARDS) % #GB.CARDS + 1].id
    setCard(card, which)
  end
end

function G:Spin()
  if self.spin then return end
  local card, c = GB:Open()
  if not card then
    if c == "soldout" then
      self.result:SetText(("|cffff6060All %s goblins on your market are minted. Buy one on the Market!|r"):format(FI.Number(GB.SUPPLY)))
    else
      self.result:SetText(("|cffff6060Not enough chips: a case costs %s.|r"):format(FI.Number(GB.CASE_PRICE)))
    end
    return
  end
  local seq = {}
  for i = 1, STRIP_LEN do seq[i] = GB.Roll() end
  seq[LAND_AT + 1] = card
  self.seq = seq
  -- land somewhere inside the card, not dead centre every time
  local target = LAND_AT * STEP + (math.random() - 0.5) * (CARD_W * 0.7)
  self.spin = { t = 0, target = target, last = -1, card = card, mint = c.m }
  self.result:SetText("")
  sound("UI_BONUS_LOOT_ROLL_START")
  self:Refresh()
end

function G:Animate(elapsed)
  local s = self.spin
  if not s then return end
  s.t = s.t + elapsed
  local p = math.min(1, s.t / SPIN_SECS)
  local eased = 1 - (1 - p) ^ 4 -- fast, then a long slow stop
  local offset = s.target * eased
  self:LayStrip(offset)
  local passed = math.floor(offset / STEP + 0.5)
  if passed ~= s.last then
    s.last = passed
    sound("U_CHAT_SCROLL_BUTTON")
  end
  if p >= 1 then
    self.spin = nil
    local c = GB.CARDS[s.card]
    local r = GB.RARITY[c.r]
    self.result:SetText(("You got %s  |cff%s(%s)|r"):format(cardName(s.card), hex(r.color), r.name))
    if c.r >= 5 then sound("UI_LEGENDARY_LOOT_TOAST")
    elseif c.r >= 3 then sound("UI_EPICLOOT_TOAST")
    else sound("LOOT_WINDOW_COIN_SOUND") end
    self:Refresh()
  end
end

-- ---------------------------------------------------------------------------
-- Collection
-- ---------------------------------------------------------------------------
function G:Detail(entry)
  self.selected = entry
  local c = GB.CARDS[entry.g]
  setCard(self.bigCard, entry.g)
  local listed = GB.Market.Mine()[entry.m]
  self.detInfo:SetText(("%s\n|cff%s%s|r\n\nMint |cffe6e0d1#%s|r\n%s %s\n\n|cff9e998fModel: %s|r"):format(
    cardName(entry.g), hex(GB.RARITY[c.r].color), GB.RARITY[c.r].name, entry.m,
    entry.how == "bought" and "Bought" or "Opened", date("%b %d %H:%M", entry.t), c.from))
  self.priceBox:SetText(listed and tostring(listed) or "")
  self.listBtn:SetLabel(listed and "Unlist" or "List for sale")
  self.detNote:SetText(listed and ("Listed for %s chips: players on your market can buy it while you're online."):format(FI.Number(listed)) or "")
  self.detail:Show()
end

function G:ListSelected()
  local e = self.selected
  if not e then return end
  self:EnsureMarket()
  if GB.Market.Mine()[e.m] then
    self.market:Unlist(e.m)
  else
    local ok, why = self.market:List(e.m, tonumber(self.priceBox:GetText() or ""))
    if not ok then self.detNote:SetText("|cffff6060" .. why .. "|r"); return end
  end
  self:Detail(e)
  self:Refresh()
end

-- ---------------------------------------------------------------------------
-- Market
-- ---------------------------------------------------------------------------
function G:EnsureMarket()
  if self.market then return self.market end
  local ch = CUI.Channel
  ch.Join("market", PREFIX)
  local me = UnitName and UnitName("player") or "You"
  self.market = GB.Market.New(me, function(text) ch.Send(PREFIX, text) end)
  self.market.onChange = function(note)
    if note then G.note = note end
    G:Refresh()
  end
  self.market.onBought = function(card)
    local r = GB.CARDS[card].r
    sound(r >= 5 and "UI_LEGENDARY_LOOT_TOAST" or r >= 3 and "UI_EPICLOOT_TOAST" or "LOOT_WINDOW_COIN_SOUND")
  end
  ch.WhenReady(function() if G.market then G.market:Open() end end)
  return self.market
end

function G:LeaveMarket()
  if not self.market then return end
  self.market:Close()
  self.market = nil
  CUI.Channel.Leave("market")
end

FI:On("CHAT_MSG_ADDON", function(_, prefix, text, channel, sender)
  if prefix ~= PREFIX or channel ~= "CHANNEL" or not G.market then return end
  G.market:OnMessage(sender, text)
end)

function G:BuyOrCancel(l)
  if not self.market then return end
  if l.mine then
    self.market:Unlist(l.mint)
  else
    local ok, why = self.market:Buy(l.mint)
    self.note = ok and ("Buying " .. GB.CARDS[l.card].name .. " from " .. l.seller .. "...") or ("|cffff6060" .. why .. "|r")
  end
  self:Refresh()
end

-- ---------------------------------------------------------------------------
-- Drawing
-- ---------------------------------------------------------------------------
function G:SetView(v)
  self.view = v
  self.detail:Hide()
  -- the market (and supply counts) need the channel: joined while the casino is open
  if v ~= "Open" then self:EnsureMarket() end
  self:Refresh()
end

function G:RefreshHeader()
  if not self.frame then return end
  self.points:SetText("")
  -- (the casino's balance at the top is the one currency: keep it current)
  if CUI.frame and CUI.chips and CUI.ChipsText then CUI.chips:SetText(CUI.ChipsText()) end
  local supply = GB:Supply()
  self.supply:SetText(("Minted: %s / %s%s"):format(FI.Number(math.min(supply, GB.SUPPLY)), FI.Number(GB.SUPPLY),
    supply >= GB.SUPPLY and "  |cffff6060sold out|r" or ""))
end

function G:Refresh()
  if not self.frame or not self.frame:IsShown() then return end
  self:RefreshHeader()
  for name, b in pairs(self.viewBtns) do b:SetSelected(name == self.view) end
  self.openView:SetShown(self.view == "Open")
  self.colView:SetShown(self.view == "Collection")
  self.mktView:SetShown(self.view == "Market")
  self.getBtn:SetEnabled(not self.spin and GB:Points() >= GB.CASE_PRICE and not GB:SoldOut())
  for k, b in pairs(self.viewBtns) do b:SetEnabled(not self.spin or k == "Open") end

  -- collection
  local have, all = GB:Collected()
  self.viewBtns.Collection:SetLabel(("Collection %d/%d"):format(have, all))
  for k, b in pairs(self.sortBtns) do b:SetSelected(k == self.sort) end
  local list = GB:Collection(self.sort)
  local pages = math.max(1, math.ceil(#list / PER_PAGE))
  self.page = math.min(self.page, pages)
  self.colCount:SetText(("%d goblins  ·  %d of %d kinds"):format(#list, have, all))
  self.pageText:SetText(("Page %d / %d"):format(self.page, pages))
  local mine = GB.Market.Mine()
  for i, cell in ipairs(self.grid) do
    local e = list[(self.page - 1) * PER_PAGE + i]
    cell.entry = e
    if e then
      setCard(cell, e.g)
      if mine[e.m] then cell.tier:SetText("For sale") end
    else
      cell:Hide()
    end
  end
  self.emptyCol:SetShown(#list == 0)

  -- market
  for k, b in pairs(self.msortBtns) do b:SetSelected(k == self.msort) end
  local rows = {}
  if self.market then
    for _, l in ipairs(self.market:List_(self.msort)) do rows[#rows + 1] = l end
  end
  local me = self.market and self.market.me
  for mint, price in pairs(mine) do
    local own = GB:Owned(mint)
    if own then rows[#rows + 1] = { mint = mint, card = own.g, price = price, seller = me or "You", mine = true } end
  end
  local mpages = math.max(1, math.ceil(#rows / MPER_PAGE))
  self.mpage = math.min(self.mpage, mpages)
  self.mpageText:SetText(("Page %d / %d"):format(self.mpage, mpages))
  self.mktCount:SetText(("%d for sale on your market"):format(#rows))
  for i, r in ipairs(self.rows) do
    local l = rows[(self.mpage - 1) * MPER_PAGE + i]
    r.listing = l
    if l then
      local col = rarity(l.card).color
      r.swatch:SetColorTexture(col[1], col[2], col[3], 1)
      r.name:SetText(cardName(l.card))
      r.seller:SetText(l.mine and "|cff66c761you|r" or l.seller)
      r.price:SetText(FI.Number(l.price) .. " chips")
      r.btn:SetLabel(l.mine and "Unlist" or "Buy")
      r.btn:SetEnabled(l.mine or GB:Points() >= l.price)
      r:Show()
    else
      r:Hide()
    end
  end
  self.emptyMkt:SetText(#rows == 0 and "Nothing for sale from players online right now.\nList one of yours from your Collection: click a card." or "")
  self.mktNote:SetText(self.note or "")
end

function G:Show(on)
  if not self.frame then return end
  self.frame:SetShown(on)
  if on then self:Refresh() end
end

-- the casino closing: off the market
function G:Closed()
  -- a case still spinning is already yours: it's in the collection
  if self.spin then
    self.spin = nil
    if self.result then self.result:SetText("") end
  end
  self:LeaveMarket()
  if self.detail then self.detail:Hide() end
end

-- /goon goblins preview: every card at once, to check the models in game
function G:Preview()
  CUI:Show(false)
  CUI.tab = "Goblins"
  CUI:Refresh()
  local p = self.previewFrame
  if not p then
    p = W.Box(UIParent, C.bg, C.gold, 0.97)
    p:SetSize(5 * (CARD_W + 6) + 20, 4 * (CARD_H + 6) + 44)
    p:SetPoint("CENTER")
    p:SetFrameStrata("DIALOG")
    p:EnableMouse(true)
    local t = W.Text(p, 13, C.gold)
    t:SetPoint("TOPLEFT", 10, -10)
    t:SetText("All 20 goblins (check each model shows)")
    local x = W.Button(p, "X", 24, 20)
    x:SetPoint("TOPRIGHT", -6, -6)
    x:SetScript("OnClick", function() p:Hide() end)
    p.cards = {}
    for i = 1, #GB.CARDS do
      local c = makeCard(p, CARD_W, CARD_H)
      local row, column = math.floor((i - 1) / 5), (i - 1) % 5
      c:SetPoint("TOPLEFT", 10 + column * (CARD_W + 6), -34 - row * (CARD_H + 6))
      p.cards[i] = c
    end
    p:SetScript("OnUpdate", function(_, e) moveShines(e) end)
    self.previewFrame = p
  end
  for i, c in ipairs(p.cards) do setCard(c, i) end
  p:Show()
end

-- ---------------------------------------------------------------------------
-- /goon admin (admin characters only: Goblins.lua GB.ADMINS)
--   /goon admin chips <n>           give yourself n Goon Chips
--   /goon admin give <player> <n>   give a player n chips (they must be online with Goonberg)
--   /goon admin log                 what's been given
-- ---------------------------------------------------------------------------
function G:Admin(rest)
  local me = GB:Me()
  if not GB.IsAdmin(me) then return FI:Print("You're not a Goonberg admin.") end
  rest = rest or ""
  local cmd, args = rest:match("^(%S*)%s*(.-)%s*$")
  cmd = (cmd or ""):lower()
  if cmd == "chips" or cmd == "points" then
    local n = tonumber(args)
    if not n or n < 1 or n > GB.MAX_GRANT or n ~= math.floor(n) then return FI:Print("Usage: /goon admin chips <1 to 1,000,000>") end
    GB:AddPoints(n)
    GB.LogGrant(me, me, n)
    FI:Print("Gave yourself %s Goon Chips (now %s).", FI.Number(n), FI.Number(GB:Points()))
  elseif cmd == "give" then
    local who, n = args:match("^(.-)%s+(%d+)$")
    n = tonumber(n)
    if not who or who == "" or not n then return FI:Print("Usage: /goon admin give <player name> <chips>") end
    -- the chips travel on the casino channel: join it (if not on it) and send once ready
    CUI:Build()
    local market = self.frame and self:EnsureMarket() or nil
    if not market then
      self:Build(CUI.frame)
      market = self:EnsureMarket()
    end
    CUI.Channel.WhenReady(function()
      local ok, why = market:Grant(who, n)
      if ok then
        FI:Print("Sent %s Goon Chips to %s. They get them if they're online with Goonberg (it's in your /goon admin log).", FI.Number(n), who)
      else
        FI:Print(why)
      end
      -- off the channel again unless the casino is open
      C_Timer.After(5, function()
        if not (CUI.frame and CUI.frame:IsShown()) then G:LeaveMarket() end
      end)
    end)
  elseif cmd == "log" then
    local log = GB.Data().adminLog or {}
    if #log == 0 then return FI:Print("No chips given yet.") end
    FI:Print("Goon Chips given (latest last):")
    for i = math.max(1, #log - 14), #log do
      local e = log[i]
      FI:Print("  %s  %s -> %s: %s", date("%b %d %H:%M", e.t), e.from, e.to, FI.Number(e.n))
    end
  else
    FI:Print("Admin: /goon admin chips <n>  ·  /goon admin give <player> <n>  ·  /goon admin log")
  end
end
