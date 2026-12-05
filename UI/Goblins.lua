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
-- Opening a case: the lockbox shakes and bursts (BOX_SECS), the strip rolls (SPIN_SECS),
-- then your goblin rises out of it (RISE_SECS) and stays up until the next case
local BOX_SECS, BURST_AT, RISE_SECS = 1.7, 1.3, 0.35
local LOCKBOX = 4632
local SHOW_W, SHOW_H = 100, 138
local TEX = "Interface\\AddOns\\GoonbergTerminal\\Textures\\Casino\\"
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
  -- the strip fades to dark at both ends
  for _, side in ipairs({ "LEFT", "RIGHT" }) do
    local e = markOver:CreateTexture(nil, "ARTWORK")
    e:SetColorTexture(1, 1, 1, 1)
    e:SetWidth(70)
    e:SetPoint("TOP" .. side, 0, 0)
    e:SetPoint("BOTTOM" .. side, 0, 0)
    local dark, clear = { 0, 0, 0, 0.85 }, { 0, 0, 0, 0 }
    local a, b = side == "LEFT" and dark or clear, side == "LEFT" and clear or dark
    if not (e.SetGradient and CreateColor
      and pcall(e.SetGradient, e, "HORIZONTAL", CreateColor(unpack(a)), CreateColor(unpack(b)))) then
      e:SetColorTexture(0, 0, 0, 0.35)
    end
  end
  -- gold pointers above and below the middle (outside the strip, so not clipped)
  local ptrs = CreateFrame("Frame", nil, open)
  self.ptrs = ptrs
  ptrs:SetAllPoints(strip)
  ptrs:SetFrameLevel(strip:GetFrameLevel() + 25)
  for _, top in ipairs({ true, false }) do
    local t = ptrs:CreateTexture(nil, "OVERLAY")
    t:SetTexture(TEX .. "Pointer")
    t:SetVertexColor(C.gold[1], C.gold[2], C.gold[3])
    t:SetSize(16, 16)
    if top then t:SetPoint("TOP", strip, "TOP", 0, 6)
    else t:SetPoint("BOTTOM", strip, "BOTTOM", 0, -6); t:SetTexCoord(0, 1, 1, 0) end
  end

  -- the lockbox, over the strip before it rolls
  local box = CreateFrame("Frame", nil, open)
  box:SetAllPoints(strip)
  box:SetFrameLevel(strip:GetFrameLevel() + 30)
  box:Hide()
  box.bg = W.Tex(box, { 0.02, 0.02, 0.02 }, 0.92, "BACKGROUND")
  box.bg:SetAllPoints()
  box.rays = box:CreateTexture(nil, "BORDER")
  box.rays:SetTexture(TEX .. "Rays")
  box.rays:SetSize(200, 200)
  box.rays:SetPoint("CENTER")
  box.rays:SetVertexColor(1, 0.8, 0.35)
  box.glow = box:CreateTexture(nil, "ARTWORK")
  box.glow:SetTexture(TEX .. "Glow")
  box.glow:SetSize(150, 150)
  box.glow:SetPoint("CENTER")
  box.glow:SetVertexColor(1, 0.75, 0.3)
  box.icon = box:CreateTexture(nil, "OVERLAY")
  box.icon:SetTexture(FI:ItemIcon(LOCKBOX) or "Interface\\Icons\\INV_Box_04")
  box.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  box.icon:SetPoint("CENTER")
  box.flash = box:CreateTexture(nil, "OVERLAY", nil, 7)
  box.flash:SetColorTexture(1, 0.95, 0.8, 1)
  box.flash:SetAllPoints()
  box.flash:SetAlpha(0)
  self.box = box

  -- your goblin, up out of the strip once it lands (not clipped by it)
  local show = CreateFrame("Frame", nil, open)
  show:SetAllPoints(strip)
  show:SetFrameLevel(strip:GetFrameLevel() + 35)
  show:Hide()
  show.rays = show:CreateTexture(nil, "BACKGROUND")
  show.rays:SetTexture(TEX .. "Rays")
  show.rays:SetSize(240, 240)
  show.rays:SetPoint("CENTER")
  show.glow = show:CreateTexture(nil, "BORDER")
  show.glow:SetTexture(TEX .. "Glow")
  show.glow:SetSize(190, 190)
  show.glow:SetPoint("CENTER")
  show.card = makeCard(show, CARD_W, CARD_H)
  show.card:SetPoint("CENTER")
  show.card:SetFrameLevel(show:GetFrameLevel() + 2)
  show.card:EnableMouse(true)
  show.card:SetScript("OnMouseUp", function() G:Unshow() end)
  local qs = W.Button(show, ("Sell  ·  %d"):format(GB.QUICK_SELL), 96, 22, "ghost")
  qs:SetPoint("LEFT", show.card, "RIGHT", 18, 0)
  qs:SetFrameLevel(show:GetFrameLevel() + 5)
  qs:SetScript("OnClick", function() if G.shownMint then G:QuickSell(G.shownMint, qs) end end)
  show.sell = qs
  local keep = W.Button(show, "Keep", 96, 22, "gold")
  keep:SetPoint("RIGHT", show.card, "LEFT", -18, 0)
  keep:SetFrameLevel(show:GetFrameLevel() + 5)
  keep:SetScript("OnClick", function() G:Unshow() end)
  self.show = show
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
  -- (two lines of odds, so no rarity wraps onto a line of its own)
  odds:SetText(table.concat(parts, "  ·  ", 1, 3) .. "\n" .. table.concat(parts, "  ·  ", 4, #parts)
    .. ("\nA case costs %s Goon Chips: win them at the slots and the tables."):format(FI.Number(GB.CASE_PRICE)))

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
  local sell = W.Button(det, ("Sell now  ·  %d chips"):format(GB.QUICK_SELL), 150, 22, "ghost")
  sell:SetPoint("BOTTOMLEFT", priceBox, "TOPLEFT", -4, 22)
  sell:SetScript("OnClick", function() if G.selected then G:QuickSell(G.selected.m, sell) end end)
  self.sellBtn = sell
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
  self:Idle()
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
  local n = #self.stripCards
  for i = first, first + n - 1 do
    -- (each frame keeps its place in the strip: as it rolls only the frame wrapping
    -- round to the far end gets a new goblin, so models aren't reloaded every card)
    local card = self.stripCards[i % n + 1]
    local x = i * STEP - offset + center - CARD_W / 2
    card:ClearAllPoints()
    card:SetPoint("TOPLEFT", self.strip, "TOPLEFT", x, -4)
    if card.slot ~= i or card.seq ~= seq then
      card.slot, card.seq = i, seq
      local which = seq and seq[i + 1] or GB.CARDS[((i % #GB.CARDS) + #GB.CARDS) % #GB.CARDS + 1].id
      setCard(card, which)
    end
  end
end

-- the reel only shows while it rolls
function G:ShowReel(on)
  self.strip:SetShown(on)
  self.ptrs:SetShown(on)
end

-- Waiting for the next case: just the lockbox, glowing
function G:Idle()
  if not self.box then return end
  self:ShowReel(false)
  self.box.icon:SetAlpha(1)
  self.box.flash:SetAlpha(0)
  self.box.bg:SetAlpha(0)
  self.box:Show()
  self.idleT = 0
end

-- your goblin goes away; the box is back
function G:Unshow()
  if self.show then self.show:Hide() end
  self.shownMint = nil
  self.shown = nil
  if not self.spin then self:Idle() end
end

-- the box waiting: a slow bob, a breathing glow, rays turning
function G:AnimateIdle(elapsed)
  local box = self.box
  self.idleT = (self.idleT or 0) + elapsed
  local t = self.idleT
  box.icon:SetSize(64, 64)
  box.icon:ClearAllPoints()
  box.icon:SetPoint("CENTER", 0, math.sin(t * 2) * 3)
  box.glow:SetAlpha(0.45 + 0.2 * math.sin(t * 2.5))
  box.glow:SetSize(170, 170)
  box.rays:SetAlpha(0.45)
  if box.rays.SetRotation then box.rays:SetRotation(t * 0.25) end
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
  -- (the last goblin goes away first: the box comes back, then opens)
  self:Unshow()
  self.spin = { t = 0, phase = "box", target = target, last = -1, card = card, mint = c.m, clicks = 0 }
  -- everyone else sees it as the case lands (and their minted count goes up)
  local market, mint = self.market, c.m
  C_Timer.After(BOX_SECS + SPIN_SECS, function() if market and G.market == market then market:Announce(mint, card) end end)
  self.result:SetText("")
  self:LayStrip(0)
  self.box:Show()
  sound("IG_BACKPACK_OPEN")
  self:Refresh()
end

-- the lockbox: comes up, shakes harder and harder, clicks, bursts open
local function easeOutBack(u)
  local k = 1.70158
  u = u - 1
  return 1 + u * u * ((k + 1) * u + k)
end

function G:AnimateBox(s)
  local box, t = self.box, s.t
  -- swells a little as you open it
  local size = 64 + 8 * easeOutBack(math.min(1, t / 0.3))
  local alpha = 1
  -- shakes: more and more, until it bursts
  local x, y = 0, 0
  if t > 0.3 and t < BURST_AT then
    local amp = 1 + 5 * (t - 0.3) / (BURST_AT - 0.3)
    x, y = math.sin(t * 47) * amp, math.cos(t * 31) * amp * 0.5
  end
  -- three clicks of the lock
  local clickAt = { 0.55, 0.85, 1.1 }
  if clickAt[s.clicks + 1] and t >= clickAt[s.clicks + 1] then
    s.clicks = s.clicks + 1
    sound("IG_BACKPACK_CLOSE")
  end
  if t >= BURST_AT then
    if not s.burst then
      s.burst = true
      sound("UI_BONUS_LOOT_ROLL_START")
      sound("IG_BACKPACK_OPEN")
    end
    local u = math.min(1, (t - BURST_AT) / (BOX_SECS - BURST_AT))
    size = 72 + 70 * u
    alpha = 1 - u
    box.flash:SetAlpha(0.85 * (1 - u))
  else
    box.flash:SetAlpha(0)
  end
  box.bg:SetAlpha(0)
  box.icon:SetSize(size, size)
  box.icon:ClearAllPoints()
  box.icon:SetPoint("CENTER", x, y)
  box.icon:SetAlpha(alpha)
  local pulse = 0.55 + 0.3 * math.sin(t * 9)
  box.glow:SetAlpha(alpha * pulse)
  box.glow:SetSize(120 + size, 120 + size)
  box.rays:SetAlpha(alpha * 0.6)
  if box.rays.SetRotation then box.rays:SetRotation(t * 0.8) end
end

-- your goblin rises out of the strip and turns on its rays
function G:AnimateShow(elapsed)
  local sh = self.shown
  if not sh then return end
  sh.t = sh.t + elapsed
  local show = self.show
  local u = math.min(1, sh.t / RISE_SECS)
  local e = easeOutBack(u)
  show.card:SetSize(CARD_W + (SHOW_W - CARD_W) * e, CARD_H + (SHOW_H - CARD_H) * e)
  show:SetAlpha(math.min(1, u * 2))
  if show.rays.SetRotation then show.rays:SetRotation(sh.t * 0.35) end
  show.glow:SetAlpha(0.55 + 0.25 * math.sin(sh.t * 3))
  sh.facing = (sh.facing or 0.35) + elapsed * 0.9
  pcall(show.card.model.SetFacing, show.card.model, sh.facing)
end

function G:Animate(elapsed)
  self:AnimateShow(elapsed)
  local s = self.spin
  if not s then
    if self.box and self.box:IsShown() then self:AnimateIdle(elapsed) end
    return
  end
  s.t = s.t + elapsed
  if s.phase == "box" then
    self:AnimateBox(s)
    if s.t < BOX_SECS then return end
    s.phase, s.t = "roll", 0
    self.box:Hide()
    self:ShowReel(true)
  end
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
    -- up it comes
    local show = self.show
    setCard(show.card, s.card)
    show.rays:SetVertexColor(r.color[1], r.color[2], r.color[3])
    show.rays:SetAlpha(c.r >= 3 and 0.85 or 0.45)
    show.glow:SetVertexColor(r.color[1], r.color[2], r.color[3])
    show.card:SetSize(CARD_W, CARD_H)
    show:SetAlpha(0)
    self.shownMint = s.mint
    self:ResetSell(show.sell)
    show:Show()
    self:ShowReel(false)
    self.shown = { t = 0 }
    self.result:SetText(("You got %s  |cff%s(%s)|r"):format(cardName(s.card), hex(r.color), r.name))
    if c.r >= 5 then sound("UI_LEGENDARY_LOOT_TOAST")
    elseif c.r >= 3 then sound("UI_EPICLOOT_TOAST")
    else sound("LOOT_WINDOW_COIN_SOUND") end
    -- the good pulls get a moment
    if c.r >= 3 then
      CUI:Celebrate(r.name:upper() .. " PULL!", r.color, c.name, c.r >= 5 and 3 or 2)
      if c.r >= 4 then CUI:CoinBurst(c.r >= 5 and 36 or 16) end
    end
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
  self:ResetSell(self.sellBtn)
  self.listBtn:SetLabel(listed and "Unlist" or "List for sale")
  self.detNote:SetText(listed and ("Listed for %s chips: players on your market can buy it while you're online."):format(FI.Number(listed)) or "")
  self.detail:Show()
end

-- Sell-now buttons: Rare and better ask once more first (it can't be undone)
local SELL_CONFIRM_RARITY, SELL_CONFIRM_SECS = 3, 4
function G:ResetSell(b)
  if not b then return end
  b.armed = nil
  b:SetLabel(b == self.sellBtn and ("Sell now  ·  %d chips"):format(GB.QUICK_SELL) or ("Sell  ·  %d"):format(GB.QUICK_SELL))
end

function G:QuickSell(mint, btn)
  local own = GB:Owned(mint)
  if not own then return end
  local c = GB.CARDS[own.g]
  if c.r >= SELL_CONFIRM_RARITY and not (btn and btn.armed and GetTime() < btn.armed) then
    if btn then
      btn.armed = GetTime() + SELL_CONFIRM_SECS
      btn:SetLabel("|cffff6060Sure? Click again|r")
      C_Timer.After(SELL_CONFIRM_SECS, function() if btn.armed and GetTime() >= btn.armed then G:ResetSell(btn) end end)
    end
    return
  end
  local sold, listed = GB:QuickSell(mint)
  if not sold then return end
  if listed and self.market then self.market:Unlisted(mint) end
  sound("LOOT_WINDOW_COIN_SOUND")
  local msg = ("Sold %s for %d chips."):format(cardName(sold.g), GB.QUICK_SELL)
  if self.shownMint == mint then
    self.shownMint = nil
    self:Unshow()
    self.result:SetText(msg)
  end
  if self.selected and self.selected.m == mint then
    self.selected = nil
    self.detail:Hide()
  end
  FI:Print(msg)
  if CUI.Refresh then CUI:Refresh() end
  self:Refresh()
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
  if self.market then
    -- back while a buy was still settling out of sight: it's open again
    if self.lingering and not self.market.open then
      self.lingering = nil
      self.market:Open()
    end
    return self.market
  end
  local ch = CUI.Channel
  ch.Join("market", PREFIX)
  local me = UnitName and UnitName("player") or "You"
  self.market = GB.Market.New(me, function(text) ch.Send(PREFIX, text) end)
  -- (a seller's listings arrive as a burst of messages: one redraw for the lot)
  local function redraw() G:Refresh() end
  self.market.onChange = function(note)
    if note then G.note = note end
    FI:Debounce("goblinsRefresh", 0.2, redraw)
  end
  -- someone else's mint: a line in chat (the market's note shows it too)
  self.market.onMinted = function(note) FI:Print(note) end
  self.market.onBought = function(card)
    local r = GB.CARDS[card].r
    sound(r >= 5 and "UI_LEGENDARY_LOOT_TOAST" or r >= 3 and "UI_EPICLOOT_TOAST" or "LOOT_WINDOW_COIN_SOUND")
  end
  ch.WhenReady(function() if G.market then G.market:Open() end end)
  return self.market
end

function G:LeaveMarket()
  local m = self.market
  if not m then return end
  if m:Pending() then
    -- A buy is still waiting for its seller: stay on the channel, out of sight, until
    -- they answer or it times out. Leaving now dropped their answer, and the card they
    -- had already handed over was lost.
    m.open = false
    if not self.lingering then
      -- (a wait of its own: back in the casino, or leaving again, stops this one)
      local token = {}
      self.lingering = token
      local function wait()
        if self.market ~= m or self.lingering ~= token then return end
        m:Tick()
        if m:Pending() then C_Timer.After(1, wait)
        else self.lingering = nil; self:LeaveMarket() end
      end
      C_Timer.After(1, wait)
    end
    return
  end
  self.lingering = nil
  m:Close()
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
  if v ~= "Open" and self.show then self:Unshow() end
  self.view = v
  self.detail:Hide()
  -- the market (and supply counts, and others' mints) need the channel: joined on every
  -- view, the case too (opening cases there used to leave everyone else none the wiser)
  self:EnsureMarket()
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
  if on then self:EnsureMarket(); self:Refresh() end
end

-- the casino closing: off the market
function G:Closed()
  -- a case still spinning is already yours: it's in the collection
  if self.spin then
    self.spin = nil
    if self.result then self.result:SetText("") end
  end
  if self.show then self:Unshow() end
  self:LeaveMarket()
  if self.detail then self.detail:Hide() end
end

-- /goon goblins preview: every card at once, to check the models in game
function G:Preview()
  -- (only reached on a flight, or in a developer's test install: see CasinoUI:Command)
  CUI:Show(UnitOnTaxi and UnitOnTaxi("player") or false)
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
