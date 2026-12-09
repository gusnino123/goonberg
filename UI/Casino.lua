-- Goonberg Terminal: the Flight Path Casino's window. Opens when you take a flight path
-- (Options or /goon casino off to stop that) and folds away when you land. A hand of
-- blackjack still being played then (solo or at a table), a goblin case still turning
-- or a roulette ball still rolling keeps it open until it's over. It only opens on a
-- flight path: /goon casino opens it mid-flight too, never on the ground.
---@type string, GoonbergTerminal
local _, FI = ...
local W = FI.Widgets
local C = FI.colors
local CS = FI.Casino

local UI = { tab = "Slots", bet = 10 }
FI.CasinoUI = UI

local WIDTH, HEIGHT = 440, 400
local SEAT_W = 80 -- a table seat (5 across)
local CHAT_W = 230 -- the table chat, beside the window
local SEAT_H = 104
local BTN_W = 76  -- the five buttons under a table (Deal/Bet, Hit, Stand, Double, Split)
local LOBBY_ROWS = 6
local RED = { 0.85, 0.15, 0.15 }
local INK = { 0.08, 0.08, 0.08 }

-- Sounds: the game's own, at its volume; "Casino sounds" in Options mutes just these
local function sound(name)
  if FI.settings.casinoSound == false then return nil end
  local id = SOUNDKIT and SOUNDKIT[name]
  if not id or not PlaySound then return nil end
  local ok, willPlay, handle = pcall(PlaySound, id, "SFX")
  return ok and willPlay and handle or nil
end
UI.sound = sound


-- A spin's payout is added to your chips the moment you spin (so landing mid-spin
-- can't lose it), but the balance shown holds it back until the reels stop: showing it
-- at once gave the result away, and then nothing changed when you won.
local function chipsText()
  local shown = CS:Chips() - (UI.pendingWin or 0)
  local gain = UI.gainUntil and GetTime() < UI.gainUntil and UI.gain or nil
  return ("Goon Chips: |c" .. FI.hex.gold .. "%s|r%s"):format(FI.Number(shown),
    gain and ("  |c" .. (FI.hex.up or "ff66c761") .. "+%s|r"):format(FI.Number(gain)) or "")
end
UI.ChipsText = chipsText

-- ---------------------------------------------------------------------------
-- Building
-- ---------------------------------------------------------------------------
-- Cards: a rank and a small suit in the top corner (it stays in view when the next
-- card overlaps), a big suit in the middle, and a patterned back. Textures\Casino is
-- drawn by tools/textures/make_casino.py. (small: the table's seats, 26 x 36)
local TEX = "Interface\\AddOns\\GoonbergTerminal\\Textures\\Casino\\"
local function pip(f, size)
  local t = f:CreateTexture(nil, "ARTWORK")
  t:SetTexture(TEX .. "Suits")
  t:SetSize(size, size)
  return t
end

local function card(parent, small)
  local f = W.Box(parent, { 0.97, 0.96, 0.92 }, { 0.25, 0.25, 0.25 }, 1, true)
  f.w, f.h = small and 26 or 40, small and 36 or 56
  f:SetSize(f.w, f.h)
  f.rank = W.Text(f, small and 11 or 13, INK, false, "", true)
  f.rank:SetPoint("TOPLEFT", small and 2 or 3, small and -2 or -3)
  f.pipS = pip(f, small and 8 or 10)
  f.pipS:SetPoint("TOP", f.rank, "BOTTOM", 0, -1)
  f.pipL = pip(f, small and 13 or 22)
  f.pipL:SetPoint("CENTER", f, "CENTER", small and 3 or 4, small and -6 or -6)
  f.back = f:CreateTexture(nil, "OVERLAY")
  f.back:SetTexture(TEX .. "CardBack")
  f.back:SetPoint("TOPLEFT", 2, -2)
  f.back:SetPoint("BOTTOMRIGHT", -2, 2)
  return f
end

local function faceUp(f, c)
  local col = (c.s == 2 or c.s == 3) and RED or INK
  f.rank:SetText(FI.Tr(CS.RANKS[c.r]))
  f.rank:SetTextColor(col[1], col[2], col[3])
  f.rank:Show()
  local l = (c.s - 1) / 4
  for _, t in ipairs({ f.pipS, f.pipL }) do
    t:SetTexCoord(l, l + 0.25, 0, 1)
    t:SetVertexColor(col[1], col[2], col[3])
    t:Show()
  end
  f.back:Hide()
end

local function faceDown(f)
  f.rank:SetText("")
  f.pipS:Hide(); f.pipL:Hide()
  f.back:Show()
end

-- ---------------------------------------------------------------------------
-- Dealing: a card comes out of the shoe (top right of the table) and slides to its
-- place, one after another; the dealer's hidden card turns over, then the dealer's
-- draws come slower, one by one. What's drawn is already decided (and paid): this only
-- holds each card back until its turn. UI.revealUntil: when the last one is down.
-- ---------------------------------------------------------------------------
local DEAL_GAP, DEALER_GAP = 0.14, 0.5   -- between cards dealt; between the dealer's
local DEAL_TIME, FLIP_TIME = 0.2, 0.22
local moving = {}                         -- card frames still on their way

function UI:Slot(gap)
  local now = GetTime()
  local t = math.max(now, self.dealAt or 0)
  self.dealAt = t + gap
  return t
end

-- the shoe's place, from a card's parent (nil before the window's laid out)
local function shoeFrom(p)
  local shoe = UI.shoe
  if not shoe then return end
  local sl, st, pl, pt = shoe:GetLeft(), shoe:GetTop(), p:GetLeft(), p:GetTop()
  if not (sl and st and pl and pt) then return end
  return sl - pl, st - pt
end

local function landed(f) return f.key and (not f.anim or (f.anim.kind == "flip" and f.anim.faced)) end

---Card c at x, y in its parent (hidden: face down; c then only has to be the same table
---while it stays down). A new card is dealt from the shoe (gap: how long after the one
---before); one turning face up flips over. (Cards go by the table they are: a new hand's
---are new ones, even the same rank and suit.)
function UI:PutCard(f, c, hidden, x, y, gap)
  local key = (hidden and "?" or "") .. tostring(c)
  f.homeX, f.homeY = x, y
  if f.key == key then
    if not f.anim then f:ClearAllPoints(); f:SetPoint("TOPLEFT", x, y); f:Show() end
    return
  end
  local turning = f.down and not hidden and f:IsShown()
  f.key, f.down = key, hidden or nil
  if not self.dealing then
    -- (nothing to watch: straight there)
    if hidden then faceDown(f) else faceUp(f, c) end
    f.anim, moving[f] = nil, nil
    f:SetWidth(f.w)
    f:ClearAllPoints(); f:SetPoint("TOPLEFT", x, y); f:Show()
    return
  end
  local t0 = self:Slot(gap or DEAL_GAP)
  if turning then
    f.anim = { kind = "flip", t0 = t0, c = c }
    self.revealUntil = math.max(self.revealUntil or 0, t0 + FLIP_TIME)
  else
    if hidden then faceDown(f) else faceUp(f, c) end
    f:SetWidth(f.w)
    f.anim = { kind = "deal", t0 = t0 }
    f:Hide()
    self.revealUntil = math.max(self.revealUntil or 0, t0 + DEAL_TIME)
  end
  moving[f] = true
end

---A card frame with no card any more
function UI:DropCard(f)
  f.key, f.down, f.anim, moving[f] = nil, nil, nil, nil
  f:SetWidth(f.w)
  f:Hide()
end

-- the hand's over before the cards are down: wait for them
function UI:Revealing() return GetTime() < (self.revealUntil or 0) end

function UI:AfterReveal(fn)
  C_Timer.After(0, function()
    C_Timer.After(math.max(0, (UI.revealUntil or 0) - GetTime()), fn)
  end)
end

function UI:AnimateCards()
  if not next(moving) then return end
  local now, down = GetTime(), false
  for f in pairs(moving) do
    local a = f.anim
    if not a then
      moving[f] = nil
    elseif a.kind == "deal" then
      if now >= a.t0 then
        local u = math.min(1, (now - a.t0) / DEAL_TIME)
        local e = 1 - (1 - u) ^ 3
        local sx, sy = shoeFrom(f:GetParent())
        if not sx then sx, sy, e = f.homeX, f.homeY, 1 end
        f:ClearAllPoints()
        f:SetPoint("TOPLEFT", sx + (f.homeX - sx) * e, sy + (f.homeY - sy) * e)
        f:Show()
        if u >= 1 then f.anim, moving[f], down = nil, nil, true end
      end
    else -- flip: narrows to nothing showing its back, opens out showing its face
      local u = now >= a.t0 and math.min(1, (now - a.t0) / FLIP_TIME) or 0
      local w = math.max(1, f.w * math.abs(1 - 2 * u))
      if u >= 0.5 and not a.faced then
        a.faced = true
        faceUp(f, a.c)
        down = true
      end
      if a.faced then f.rank:SetShown(u >= 1); f.pipS:SetShown(u >= 1); f.pipL:SetShown(u >= 1) end
      f:SetWidth(w)
      f:ClearAllPoints()
      f:SetPoint("TOPLEFT", f.homeX + (f.w - w) / 2, f.homeY)
      if u >= 1 then
        f:SetWidth(f.w)
        f.anim, moving[f] = nil, nil
      end
    end
  end
  if down then
    sound("IG_MAINMENU_OPTION_CHECKBOX_ON")
    self:Refresh()
  end
end

-- the total of the cards that are down so far, and whether more are to come
local function shownTotal(frames, cards)
  local seen, more = {}, false
  for i, c in ipairs(cards) do
    local f = frames[i]
    if f and landed(f) and not f.down then seen[#seen + 1] = c else more = true end
  end
  return CS.Total(seen), more, #seen
end

-- some cards fanned left to right in `width`, overlapping when they must
local function fan(frames, cards, width, cardW, maxStep, top, left, gap)
  local n = math.min(#cards, #frames)
  local step = n > 1 and math.min(maxStep, (width - cardW) / (n - 1)) or 0
  for j, f in ipairs(frames) do
    if j <= n then
      UI:PutCard(f, cards[j], false, left + (j - 1) * step, top, gap)
    elseif f.key then
      UI:DropCard(f)
    else
      f:Hide()
    end
  end
end

-- ---------------------------------------------------------------------------
-- Chips: a stack for what's riding on a hand, in the casino's colours
-- ---------------------------------------------------------------------------
local CHIP_COLOR = {
  [500] = { 0.55, 0.25, 0.85 }, [100] = { 0.22, 0.22, 0.24 }, [50] = { 0.85, 0.18, 0.15 }, [10] = { 0.25, 0.55, 0.95 },
}
local CHIP_VALUES = { 500, 100, 50, 10 }
local MAX_CHIPS = 8

local function chipStack(parent, size)
  local st = CreateFrame("Frame", nil, parent)
  st:SetSize(size, size + MAX_CHIPS * 3)
  st.chips = {}
  for i = 1, MAX_CHIPS do
    local c = st:CreateTexture(nil, "ARTWORK", nil, math.min(7, i - 1))
    c:SetTexture(TEX .. "Chip")
    c:SetSize(size, size)
    c:SetPoint("BOTTOM", 0, (i - 1) * 3)
    c:Hide()
    st.chips[i] = c
  end
  st.text = W.Text(st, 11, C.text, true)
  st.text:SetPoint("TOP", st, "BOTTOM", 0, -2)
  return st
end

-- the biggest chips first, up to MAX_CHIPS of them
local function setStack(st, amount)
  local n = 0
  local left = amount or 0
  for _, v in ipairs(CHIP_VALUES) do
    while left >= v and n < MAX_CHIPS do
      n = n + 1
      local col = CHIP_COLOR[v]
      st.chips[n]:SetVertexColor(col[1], col[2], col[3])
      st.chips[n]:Show()
      left = left - v
    end
  end
  for i = n + 1, MAX_CHIPS do st.chips[i]:Hide() end
  st.text:SetText(FI.Tr(n > 0 and FI.Number(amount) or ""))
  st:SetShown(n > 0)
end

local function rgb(hex)
  return tonumber(hex:sub(1, 2), 16) / 255, tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255
end

local function cardRow(parent, n)
  local row = {}
  for i = 1, n do
    row[i] = card(parent)
    row[i]:SetFrameLevel(parent:GetFrameLevel() + i)
    row[i]:Hide()
  end
  return row
end

-- the cloth under the cards, and the shoe they come out of
local function feltUnder(parent)
  local felt = W.Box(parent, { 0.05, 0.25, 0.13 }, { 0.55, 0.42, 0.18 }, 1, true)
  felt:SetPoint("TOPLEFT", 6, 4)
  felt:SetPoint("BOTTOMRIGHT", -6, 48)
  felt:SetFrameLevel(math.max(0, parent:GetFrameLevel()))
  local cloth = felt:CreateTexture(nil, "BACKGROUND", nil, 1)
  cloth:SetTexture(TEX .. "Felt")
  cloth:SetPoint("TOPLEFT", 1, -1)
  cloth:SetPoint("BOTTOMRIGHT", -1, 1)
  -- the shoe: a few card backs, cards come out of the top one
  local shoe = CreateFrame("Frame", nil, felt)
  shoe:SetSize(26, 36)
  shoe:SetPoint("TOPRIGHT", felt, "TOPRIGHT", -98, -30)
  for i = 3, 1, -1 do
    local b = shoe:CreateTexture(nil, "ARTWORK", nil, 3 - i)
    b:SetTexture(TEX .. "CardBack")
    b:SetSize(26, 36)
    b:SetPoint("TOPLEFT", (i - 1) * 2, -(i - 1) * 2)
    b:SetVertexColor(1 - i * 0.12, 1 - i * 0.12, 1 - i * 0.12)
  end
  UI.shoe = shoe
  return felt
end

function UI:Build()
  if self.frame then return self.frame end
  local f = W.Box(UIParent, C.bg, C.gold, 0.97)
  f:SetSize(WIDTH, HEIGHT)
  f:SetFrameStrata("DIALOG")
  f:SetClampedToScreen(true)
  f:SetMovable(true)
  f:EnableMouse(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", f.StartMoving)
  f:SetScript("OnDragStop", function(s)
    s:StopMovingOrSizing()
    -- (a dragged frame is anchored to the screen, not UIParent: saved as it was, it
    -- came back shifted on a centred or scaled UI. This anchors it to UIParent first.)
    UI:SetCasinoScale(s:GetScale() or 1)
  end)
  -- Size: drag the corner grip to make the whole casino bigger or smaller. Everything
  -- scales together (reels, cards, text), so nothing can overlap or spill at any size;
  -- double-click the grip for the normal size. (Set before placing it: offsets are in
  -- the window's own scale.)
  f:SetScale(UI.ClampScale(FI.db.casinoScale or 1))
  local pos = FI.db.casinoPos
  if pos then f:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4]) else f:SetPoint("CENTER", 0, 120) end
  f:Hide()
  self.frame = f
  self:BuildGrip(f)

  local title = W.Text(f, 15, C.gold)
  title:SetPoint("TOPLEFT", 14, -12)
  title:SetText(FI.Tr("Flight Path Casino"))
  local close = W.Button(f, "X", 26, 22)
  close:SetPoint("TOPRIGHT", -8, -8)
  close:SetScript("OnClick", function() UI:Hide() end)
  self.chips = W.Text(f, 13, C.text)
  self.chips:SetPoint("RIGHT", close, "LEFT", -10, 0)

  -- the games
  local slotsBtn = W.Button(f, "Goon Slots", 98, 24, "pill")
  slotsBtn:SetPoint("TOPLEFT", 12, -38)
  local bjBtn = W.Button(f, "Blackjack", 98, 24, "pill")
  bjBtn:SetPoint("LEFT", slotsBtn, "RIGHT", 6, 0)
  local rouBtn = W.Button(f, "Roulette", 98, 24, "pill")
  rouBtn:SetPoint("LEFT", bjBtn, "RIGHT", 6, 0)
  local gobBtn = W.Button(f, "Goblins", 98, 24, "pill")
  gobBtn:SetPoint("LEFT", rouBtn, "RIGHT", 6, 0)
  slotsBtn:SetScript("OnClick", function() UI.tab = "Slots"; UI:Refresh() end)
  bjBtn:SetScript("OnClick", function() UI.tab = "Blackjack"; UI:Refresh() end)
  rouBtn:SetScript("OnClick", function() UI.tab = "Roulette"; UI:Refresh() end)
  gobBtn:SetScript("OnClick", function() UI.tab = "Goblins"; UI:Refresh() end)
  self.tabBtns = { Slots = slotsBtn, Blackjack = bjBtn, Roulette = rouBtn, Goblins = gobBtn }

  -- the bet
  local betLabel = W.Text(f, 12, C.muted)
  self.betLabel = betLabel
  betLabel:SetPoint("TOPLEFT", 14, -74)
  betLabel:SetText(FI.Tr("Bet"))
  self.betBtns = {}
  local prev = betLabel
  for _, b in ipairs(CS.BETS) do
    local btn = W.Button(f, FI.Number(b), 56, 22, "pill")
    btn:SetPoint("LEFT", prev, "RIGHT", prev == betLabel and 10 or 4, 0)
    btn:SetScript("OnClick", function() UI.bet = b; UI:Refresh() end)
    btn.amount = b
    self.betBtns[#self.betBtns + 1] = btn
    prev = btn
  end
  -- Goon Slots only: any bet you type, or every chip you have
  local box = W.EditBox(f, 64, "Custom", true)
  box:SetPoint("LEFT", prev, "RIGHT", 8, 0)
  if box.SetNumeric then box:SetNumeric(true) end
  if box.SetMaxLetters then box:SetMaxLetters(5) end
  -- the most you can bet: CS.MAX_BET, or every chip you have if that's less
  local function most() return math.max(1, math.min(CS.MAX_BET, math.floor(CS:Chips()))) end
  UI.MostBet = most
  local function useTyped()
    local n = math.floor(tonumber(box:GetText()) or 0)
    if n >= 1 then UI.bet = math.min(n, most()) end
    box:ClearFocus()
    UI:Refresh()
  end
  box:SetScript("OnEnterPressed", useTyped)
  box:SetScript("OnEscapePressed", function() box:ClearFocus(); UI:Refresh() end)
  box:HookScript("OnEditFocusLost", function() UI:Refresh() end)
  self.betBox = box
  local maxBtn = W.Button(f, "Max", 44, 22, "pill")
  maxBtn:SetPoint("LEFT", box, "RIGHT", 4, 0)
  maxBtn:SetScript("OnClick", function()
    UI.bet = most()
    box:ClearFocus()
    UI:Refresh()
  end)
  self.maxBtn = maxBtn

  -- Goon Slots (UI/Slots.lua)
  local slots = CreateFrame("Frame", nil, f)
  slots:SetPoint("TOPLEFT", 0, -100)
  slots:SetPoint("BOTTOMRIGHT")
  self.slots = slots
  FI.SlotsUI:Build(slots)
  self.slotSession = FI.SlotsUI.session

  -- Blackjack
  local bj = CreateFrame("Frame", nil, f)
  bj:SetPoint("TOPLEFT", 0, -100)
  bj:SetPoint("BOTTOMRIGHT")
  self.bjFrame = bj
  self.felt = feltUnder(bj)
  local soloBtn = W.Button(bj, "Solo", 70, 22, "pill")
  soloBtn:SetPoint("TOPRIGHT", -84, 2)
  local tableBtn = W.Button(bj, "Tables", 70, 22, "pill")
  tableBtn:SetPoint("LEFT", soloBtn, "RIGHT", 4, 0)
  soloBtn:SetScript("OnClick", function() UI:SetMode("Solo") end)
  tableBtn:SetScript("OnClick", function() UI:SetMode("Table") end)
  tableBtn:HookScript("OnEnter", function(b)
    GameTooltip:SetOwner(b, "ANCHOR_RIGHT")
    GameTooltip:AddLine(FI.Tr("Tables"), 1, 0.82, 0)
    GameTooltip:AddLine(FI.Tr("The lobby lists every Blackjack table going: join one, or host your own. Up to 5 Goonberg players a table, wherever they are. Everyone bets their own Goon Chips."), 1, 1, 1, true)
    GameTooltip:Show()
  end)
  tableBtn:HookScript("OnLeave", GameTooltip_Hide)
  self.modeBtns = { Solo = soloBtn, Table = tableBtn }
  local solo = CreateFrame("Frame", nil, bj)
  solo:SetAllPoints()
  self.solo = solo
  bj = solo
  self.dealerLabel = W.Text(bj, 12, C.muted)
  self.dealerLabel:SetPoint("TOPLEFT", 14, -4)
  self.dealerCards = cardRow(bj, 8)
  self.playerLabel = W.Text(bj, 12, C.muted)
  self.playerLabel:SetPoint("TOPLEFT", 14, -86)
  self.playerCards = cardRow(bj, 8)
  for i = 1, 8 do
    self.dealerCards[i]:SetPoint("TOPLEFT", 14 + (i - 1) * 46, -20)
    self.playerCards[i]:SetPoint("TOPLEFT", 14 + (i - 1) * 46, -102)
  end
  -- split hands: up to 4 boxes side by side where your cards go, each with its own
  -- label (total and bet, then how it did) and its cards fanned to fit
  self.handBoxes = {}
  for i = 1, CS.MAX_HANDS do
    local hb = W.Box(bj, { 0.07, 0.07, 0.06 }, C.border, 0.85, true)
    hb:SetHeight(80)
    hb.label = W.Text(hb, 11, C.muted)
    hb.label:SetPoint("TOPLEFT", 5, -4)
    hb.label:SetPoint("RIGHT", hb, "RIGHT", -4, 0)
    hb.label:SetWordWrap(false)
    hb.cards = {}
    for j = 1, 8 do
      local c = card(hb)
      c:SetFrameLevel(hb:GetFrameLevel() + j)
      c:Hide()
      hb.cards[j] = c
    end
    hb:Hide()
    self.handBoxes[i] = hb
  end
  self.bjResult = W.Text(bj, 14, C.text)
  self.bjResult:SetPoint("TOPLEFT", 14, -168)
  -- what's riding on it, to the right of your cards
  self.betStack = chipStack(bj, 24)
  self.betStack:SetPoint("BOTTOMRIGHT", bj, "TOPRIGHT", -30, -150)
  self.betStack:Hide()
  local row = {}
  for _, a in ipairs({ "Deal", "Hit", "Stand", "Double", "Split" }) do
    local b = W.Button(bj, a, BTN_W, 28, a == "Deal" and "gold" or "ghost")
    b:SetScript("OnClick", function() UI:Act(a) end)
    row[#row + 1] = b
  end
  row[1]:SetPoint("BOTTOMLEFT", 14, 14)
  for i = 2, #row do row[i]:SetPoint("LEFT", row[i - 1], "RIGHT", 8, 0) end
  self.bjBtns = { Deal = row[1], Hit = row[2], Stand = row[3], Double = row[4], Split = row[5] }
  row[5]:HookScript("OnEnter", function(b)
    GameTooltip:SetOwner(b, "ANCHOR_TOP")
    GameTooltip:AddLine(FI.Tr("Split"), 1, 0.82, 0)
    GameTooltip:AddLine(FI.Tr("Two cards of the same rank, or any two 10s, Js, Qs and Ks, become two hands, with the same bet again on the new one. Up to 4 hands; split aces get one card each."), 1, 1, 1, true)
    GameTooltip:Show()
  end)
  row[5]:HookScript("OnLeave", GameTooltip_Hide)
  self.bjSession = W.Text(bj, 11, C.soft)
  self.bjSession:SetPoint("BOTTOMLEFT", row[1], "TOPLEFT", 0, 8)
  self.bjSession:SetPoint("RIGHT", bj, "RIGHT", -14, 0)

  -- the public table
  local tv = CreateFrame("Frame", nil, self.bjFrame)
  tv:SetAllPoints()
  tv:Hide()
  self.tableView = tv
  self.tDealerLabel = W.Text(tv, 12, C.muted)
  self.tDealerLabel:SetPoint("TOPLEFT", 14, -4)
  self.tDealerCards = cardRow(tv, 8)
  for i = 1, 8 do self.tDealerCards[i]:SetPoint("TOPLEFT", 14 + (i - 1) * 46, -20) end
  -- a seat for each player: their cards, total, bet, and what they just did
  self.tSeats = {}
  for i = 1, FI.CasinoTable.SEATS do
    local col = W.Box(tv, { 0.07, 0.07, 0.06 }, C.border, 0.85, true)
    col:SetSize(SEAT_W, SEAT_H)
    col:SetPoint("TOPLEFT", 14 + (i - 1) * (SEAT_W + 3), -80)
    col.name = W.Text(col, 11, C.text)
    col.name:SetPoint("TOPLEFT", 4, -4)
    col.name:SetPoint("RIGHT", col, "RIGHT", -4, 0)
    -- click a player's name to whisper them
    col.nameBtn = UI:WhisperButton(col)
    col.nameBtn:SetPoint("TOPLEFT", 0, 0)
    col.nameBtn:SetPoint("TOPRIGHT", 0, 0)
    col.nameBtn:SetHeight(18)
    col.cards = {}
    for j = 1, 8 do
      local c = card(col, true)
      c:SetFrameLevel(col:GetFrameLevel() + j)
      c:Hide()
      col.cards[j] = c
    end
    -- one pill per hand once they split: its total, gold while it's played, then green,
    -- red or grey for how it did
    col.pills = {}
    for j = 1, CS.MAX_HANDS do
      local p = W.Box(col, { 0.1, 0.1, 0.09 }, C.border, 1, true)
      p:SetSize(17, 15)
      p:SetPoint("BOTTOMLEFT", 4 + (j - 1) * 18, 34)
      p:SetFrameLevel(col:GetFrameLevel() + 10)
      p.text = W.Text(p, 11, C.text, true)
      p.text:SetPoint("CENTER", 0, 0)
      p:Hide()
      col.pills[j] = p
    end
    -- every hand's cards and result, on hover
    col:EnableMouse(true)
    col:SetScript("OnEnter", function(self) UI:SeatTooltip(self) end)
    col:SetScript("OnLeave", GameTooltip_Hide)
    col.total = W.Text(col, 11, C.text, true)
    col.total:SetPoint("BOTTOMLEFT", 4, 20)
    col.bet = W.Text(col, 10, C.muted, true)
    col.bet:SetPoint("BOTTOMRIGHT", -4, 21)
    col.chip = col:CreateTexture(nil, "ARTWORK")
    col.chip:SetTexture(TEX .. "Chip")
    col.chip:SetSize(12, 12)
    col.chip:SetPoint("RIGHT", col.bet, "LEFT", -2, 0)
    col.chip:Hide()
    col.action = W.Text(col, 11, C.gold, false, nil, true)
    col.action:SetPoint("BOTTOMLEFT", 4, 5)
    col.action:SetPoint("BOTTOMRIGHT", -4, 5)
    col.action:SetJustifyH("CENTER")
    col:Hide()
    self.tSeats[i] = col
  end
  self.tStatus = W.Text(tv, 12, C.gold)
  self.tStatus:SetPoint("TOPLEFT", 14, -80 - SEAT_H - 8)
  self.tStatus:SetPoint("RIGHT", tv, "RIGHT", -118, 0)
  self.tLog = W.Text(tv, 11, C.muted)
  self.tLog:SetPoint("TOPLEFT", 14, -80 - SEAT_H - 25)
  self.tLog:SetPoint("RIGHT", tv, "RIGHT", -118, 0)
  -- reactions: shown on your seat for everyone at the table
  self.tEmotes = {}
  for i, word in ipairs(FI.CasinoTable.EMOTES) do
    local b = W.Button(tv, word, 50, 20, "pill")
    b:SetPoint("TOPRIGHT", tv, "TOPRIGHT", -14 - ((i - 1) % 2) * 54, -80 - SEAT_H - 6 - math.floor((i - 1) / 2) * 23)
    b:SetScript("OnClick", function() if UI.table and UI.table:Emote(i) then sound("IG_CHAT_EMOTE_BUTTON") end end)
    self.tEmotes[i] = b
  end
  local trow = {}
  for _, a in ipairs({ "Bet", "Hit", "Stand", "Double", "Split" }) do
    local b = W.Button(tv, a, BTN_W, 28, a == "Bet" and "gold" or "ghost")
    b:SetScript("OnClick", function() UI:TableAct(a) end)
    trow[#trow + 1] = b
  end
  trow[1]:SetPoint("BOTTOMLEFT", 14, 14)
  for i = 2, #trow do trow[i]:SetPoint("LEFT", trow[i - 1], "RIGHT", 8, 0) end
  self.tBtns = { Bet = trow[1], Hit = trow[2], Stand = trow[3], Double = trow[4], Split = trow[5] }
  local leave = W.Button(tv, "Leave table", 84, 20, "ghost")
  leave:SetPoint("TOPRIGHT", -14, -28)
  leave:SetFrameLevel(tv:GetFrameLevel() + 20)
  leave:SetScript("OnClick", function() UI:LeaveTable() end)
  self.tLeave = leave
  -- chat with the table, in a panel beside the window (shown while you're at a table)
  local chat = W.Box(tv, C.bg, C.gold, 0.97)
  chat:SetSize(CHAT_W, HEIGHT)
  chat:SetPoint("TOPLEFT", f, "TOPRIGHT", 4, 0)
  chat:EnableMouse(true)
  local ct = W.Text(chat, 12, C.gold, false, nil, true)
  ct:SetPoint("TOPLEFT", 12, -10)
  ct:SetText(FI.Tr("Table chat"))
  local lines = CreateFrame("ScrollingMessageFrame", nil, chat)
  lines:SetPoint("TOPLEFT", 12, -30)
  lines:SetPoint("BOTTOMRIGHT", -12, 42)
  lines:SetFontObject(GameFontHighlightSmall)
  lines:SetJustifyH("LEFT")
  lines:SetFading(false)
  lines:SetMaxLines(FI.CasinoTable.CHAT_KEEP)
  lines:EnableMouseWheel(true)
  lines:SetScript("OnMouseWheel", function(self, d) if d > 0 then self:ScrollUp() else self:ScrollDown() end end)
  self.tChat = lines
  local box = W.EditBox(chat, CHAT_W - 24, "Say something...", true)
  box:SetPoint("BOTTOMLEFT", 14, 8)
  box:SetMaxLetters(FI.CasinoTable.CHAT_LEN)
  box:SetScript("OnEnterPressed", function(self)
    local t = UI.table
    if self:GetText() == "" or (t and t:Say(self:GetText())) then
      self:SetText("")
      self:ClearFocus()
    end -- (too soon after your last line: it stays, to send again)
  end)
  box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  tv:HookScript("OnHide", function() box:ClearFocus() end)
  self.tChatBox = box

  -- the lobby: every table going
  local lv = CreateFrame("Frame", nil, self.bjFrame)
  lv:SetAllPoints()
  lv:Hide()
  self.lobbyView = lv
  local head = W.Text(lv, 12, C.muted)
  head:SetPoint("TOPLEFT", 14, -4)
  head:SetText(FI.Tr("Tables  ·  " .. FI.CasinoTable.SEATS .. " seats each"))
  self.lRows = {}
  for i = 1, LOBBY_ROWS do
    local r = W.Box(lv, { 0.07, 0.07, 0.06 }, C.border, 0.85, true)
    r:SetHeight(28)
    r:SetPoint("TOPLEFT", 14, -22 - (i - 1) * 31)
    r:SetPoint("RIGHT", lv, "RIGHT", -14, 0)
    r.host = W.Text(r, 12, C.gold)
    r.host:SetPoint("LEFT", 8, 0)
    r.host:SetWidth(96)
    r.host:SetJustifyH("LEFT")
    r.hostBtn = UI:WhisperButton(r)
    r.hostBtn:SetPoint("TOPLEFT", r.host, "TOPLEFT", -4, 6)
    r.hostBtn:SetPoint("BOTTOMRIGHT", r.host, "BOTTOMRIGHT", 0, -6)
    r.count = W.Text(r, 12, C.text, true)
    r.count:SetPoint("LEFT", 108, 0)
    r.phase = W.Text(r, 11, C.muted)
    r.phase:SetPoint("LEFT", 146, 0)
    r.phase:SetWidth(60)
    r.phase:SetJustifyH("LEFT")
    r.join = W.Button(r, "Join", 56, 20, "gold")
    r.join:SetPoint("RIGHT", -4, 0)
    r.join:SetScript("OnClick", function() if r.who then UI:SitAt(r.who) end end)
    r.players = W.Text(r, 10, C.soft)
    r.players:SetPoint("LEFT", 210, 0)
    r.players:SetPoint("RIGHT", r.join, "LEFT", -6, 0)
    r.players:SetJustifyH("LEFT")
    r.players:SetWordWrap(false)
    r:Hide()
    self.lRows[i] = r
  end
  self.lEmpty = W.Text(lv, 12, C.muted)
  self.lEmpty:SetWidth(WIDTH - 40)
  self.lEmpty:SetWordWrap(true)
  self.lEmpty:SetJustifyH("CENTER")
  self.lNote = W.Text(lv, 11, C.gold)
  self.lNote:SetPoint("BOTTOMLEFT", 14, 50)
  self.lNote:SetPoint("RIGHT", lv, "RIGHT", -14, 0)
  local hostBtn = W.Button(lv, "Host a table", 120, 28, "gold")
  hostBtn:SetPoint("BOTTOMLEFT", 14, 14)
  hostBtn:SetScript("OnClick", function() UI:HostTable() end)
  local refresh = W.Button(lv, "Refresh", 80, 28, "ghost")
  refresh:SetPoint("LEFT", hostBtn, "RIGHT", 8, 0)
  refresh:SetScript("OnClick", function() if UI.lobby then UI.lobby:Query() end end)
  local hint = W.Text(lv, 11, C.muted)
  hint:SetPoint("LEFT", refresh, "RIGHT", 10, 0)
  hint:SetPoint("RIGHT", lv, "RIGHT", -24, 0)
  hint:SetText(FI.Tr("Click a name to whisper them"))

  -- broke (under 10 chips): back to 1,000
  local refill = W.Button(f, "Reset to " .. FI.Number(CS.START), 120, 22, "gold")
  refill:SetPoint("TOPRIGHT", -12, -72)
  refill:SetScript("OnClick", function() CS:Refill(); UI:Refresh() end)
  self.refillBtn = refill

  -- the reels turn
  f:SetScript("OnUpdate", function(_, elapsed)
    UI:Animate(elapsed)
    UI.tickIn = (UI.tickIn or 0) - elapsed
    if UI.tickIn <= 0 then
      UI.tickIn = 0.5
      if UI.table then UI.table:Tick() end
      if UI.lobby then UI.lobby:Tick() end
      if UI.table or UI.lobby then UI:RefreshTable() end
    end
  end)
  return f
end

-- ---------------------------------------------------------------------------
-- Resizing
-- ---------------------------------------------------------------------------
UI.MIN_SCALE, UI.MAX_SCALE = 0.75, 1.8
function UI.ClampScale(s) return math.max(UI.MIN_SCALE, math.min(UI.MAX_SCALE, tonumber(s) or 1)) end

-- set the scale keeping the window's top-left corner where it is on screen
function UI:SetCasinoScale(s)
  local f = self.frame
  if not f then return end
  s = UI.ClampScale(s)
  local old = f:GetScale() or 1
  local left, top = f:GetLeft(), f:GetTop()
  f:SetScale(s)
  if left and top then
    local newScale = f.GetEffectiveScale and f:GetEffectiveScale()
    local uiScale = UIParent and UIParent.GetEffectiveScale and UIParent:GetEffectiveScale()
    local ratio = (newScale and newScale > 0 and uiScale) and (uiScale / newScale) or 1
    local uiLeft = (UIParent and UIParent.GetLeft and UIParent:GetLeft() or 0) * ratio
    local uiBottom = (UIParent and UIParent.GetBottom and UIParent:GetBottom() or 0) * ratio
    f:ClearAllPoints()
    f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left * old / s - uiLeft, top * old / s - uiBottom)
  end
  FI.db.casinoScale = s
  local p, _, rp, x, y = f:GetPoint()
  FI.db.casinoPos = { p, rp, x, y }
end

function UI:BuildGrip(f)
  local grip = CreateFrame("Button", nil, f)
  grip:SetSize(16, 16)
  grip:SetPoint("BOTTOMRIGHT", -3, 3)
  grip:SetFrameLevel(f:GetFrameLevel() + 40)
  grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
  grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
  grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
  local function cursor()
    local x, y = GetCursorPosition()
    local s = UIParent:GetEffectiveScale() or 1
    return x / s, y / s
  end
  grip:SetScript("OnMouseDown", function(self)
    local x = cursor()
    self.from = { x = x, scale = f:GetScale() or 1, width = f:GetWidth() or WIDTH }
  end)
  grip:SetScript("OnMouseUp", function(self) self.from = nil end)
  grip:SetScript("OnUpdate", function(self)
    local from = self.from
    if not from then return end
    local x = cursor()
    -- the window's right edge follows the mouse: width on screen = width x scale
    local want = (from.width * from.scale + (x - from.x)) / from.width
    if math.abs(want - (f:GetScale() or 1)) > 0.005 then UI:SetCasinoScale(want) end
  end)
  grip:SetScript("OnDoubleClick", function() UI:SetCasinoScale(1) end)
  grip:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine(FI.Tr("Resize the casino"), 1, 0.82, 0)
    GameTooltip:AddLine(FI.Tr("Drag to make it bigger or smaller. Double-click for the normal size. Drag the top to move it."), 1, 1, 1, true)
    GameTooltip:Show()
  end)
  grip:SetScript("OnLeave", GameTooltip_Hide)
  self.grip = grip
end

-- ---------------------------------------------------------------------------
-- Celebrations: a big word that pops and fades, and gold coins that burst out
-- ---------------------------------------------------------------------------
local fx
local function fxFrame()
  if fx then return fx end
  local f = UI.frame
  fx = CreateFrame("Frame", nil, f)
  fx:SetAllPoints()
  fx:SetFrameLevel(f:GetFrameLevel() + 60)
  fx.pop = CreateFrame("Frame", nil, fx)
  fx.pop:SetSize(f:GetWidth() or WIDTH, 64)
  -- a dark band behind the word, so it reads over anything (and hides what's under it)
  local band = W.Tex(fx.pop, { 0, 0, 0 }, 0.82, "BACKGROUND")
  band:SetAllPoints()
  local top = W.Tex(fx.pop, C.gold, 0.9, "BORDER")
  top:SetPoint("TOPLEFT"); top:SetPoint("TOPRIGHT"); top:SetHeight(1)
  local bottom = W.Tex(fx.pop, C.gold, 0.9, "BORDER")
  bottom:SetPoint("BOTTOMLEFT"); bottom:SetPoint("BOTTOMRIGHT"); bottom:SetHeight(1)
  fx.band, fx.top, fx.bottom = band, top, bottom
  fx.text = W.Text(fx.pop, 26, C.gold, false, "OUTLINE")
  fx.text:SetPoint("CENTER", 0, 7)
  fx.text:SetJustifyH("CENTER")
  fx.sub = W.Text(fx.pop, 13, C.text, false, "OUTLINE")
  fx.sub:SetPoint("TOP", fx.text, "BOTTOM", 0, -2)
  fx.sub:SetJustifyH("CENTER")
  fx.pop:Hide()
  fx.coins = {}
  fx:SetScript("OnUpdate", function(_, e) UI:FxTick(e) end)
  return fx
end

---A big word over the casino: text, colour, a smaller line under it, how long
function UI:Celebrate(text, color, sub, secs)
  if not self.frame then return end
  local x = fxFrame()
  color = color or C.gold
  x.text:SetText(FI.Tr(text))
  x.text:SetTextColor(color[1], color[2], color[3])
  x.top:SetColorTexture(color[1], color[2], color[3], 0.9)
  x.bottom:SetColorTexture(color[1], color[2], color[3], 0.9)
  x.sub:SetText(FI.Tr(sub or ""))
  x.pop:ClearAllPoints()
  x.pop:SetPoint("CENTER", self.frame, "CENTER", 0, 20)
  x.pop:SetAlpha(1)
  x.pop:SetScale(0.6)
  x.pop:Show()
  self.pop = { t = 0, secs = secs or 2.2 }
end

---Gold coins bursting from the middle of the casino (n of them)
function UI:CoinBurst(n)
  if not self.frame then return end
  local x = fxFrame()
  for i = 1, math.min(n or 12, 40) do
    local c = x.coins[i]
    if not c then
      c = x:CreateTexture(nil, "OVERLAY")
      c:SetTexture("Interface\\MoneyFrame\\UI-GoldIcon")
      x.coins[i] = c
    end
    local size = math.random(10, 16)
    c:SetSize(size, size)
    c.x, c.y = (math.random() - 0.5) * 60, 10
    c.vx, c.vy = (math.random() - 0.5) * 360, 160 + math.random() * 220
    c.life, c.age = 1.2 + math.random() * 0.6, 0
    c:SetAlpha(1)
    c:Show()
  end
  self.coinsLive = true
end

function UI:FxTick(e)
  local p = self.pop
  if p then
    p.t = p.t + e
    local pop = fx.pop
    -- grow past full size, settle, hold, fade
    local s = p.t < 0.18 and (0.6 + p.t / 0.18 * 0.6) or p.t < 0.3 and (1.2 - (p.t - 0.18) / 0.12 * 0.2) or 1
    pop:SetScale(s)
    pop:ClearAllPoints()
    pop:SetPoint("CENTER", self.frame, "CENTER", 0, 20 / s)
    if p.t > p.secs - 0.5 then pop:SetAlpha(math.max(0, (p.secs - p.t) / 0.5)) end
    if p.t >= p.secs then pop:Hide(); self.pop = nil end
  end
  if self.coinsLive then
    local any = false
    for _, c in ipairs(fx.coins) do
      if c:IsShown() then
        c.age = c.age + e
        if c.age >= c.life then c:Hide() else
          any = true
          c.vy = c.vy - 700 * e
          c.x, c.y = c.x + c.vx * e, c.y + c.vy * e
          c:ClearAllPoints()
          c:SetPoint("CENTER", self.frame, "CENTER", c.x, c.y)
          if c.age > c.life - 0.4 then c:SetAlpha((c.life - c.age) / 0.4) end
        end
      end
    end
    self.coinsLive = any
  end
end

-- what this sitting at the casino has done: spins, wins in a row, net chips, best win
local function session()
  UI.sess = UI.sess or { spins = 0, net = 0, best = 0, streak = 0 }
  return UI.sess
end
UI.Session = session

-- ---------------------------------------------------------------------------
-- Playing
-- ---------------------------------------------------------------------------
-- Goon Slots plays out in UI/Slots.lua
function UI:Animate(elapsed)
  FI.SlotsUI:Animate(elapsed)
  self:AnimateCards()
end

function UI:Act(what)
  if what == "Deal" then
    if not CS:Deal(self.bet) then self.bjResult:SetText(FI.Tr("|cffff6060Not enough chips for that bet.|r")); return end
  elseif what == "Hit" then CS:Hit()
  elseif what == "Stand" then CS:Stand()
  elseif what == "Double" then CS:Double()
  elseif what == "Split" then CS:Split() end
  local bj = CS:Table()
  self:Refresh()
  if bj.state == "done" and not bj.celebrated then
    bj.celebrated = true
    -- (the win shows in your chips when the dealer's cards are down)
    self.pendingWin = (bj.paid or 0) > 0 and bj.paid or nil
    local result, net = bj.result, (bj.paid or 0) - bj.bet
    self:AfterReveal(function()
      UI.pendingWin = nil
      UI:HandOver(result, net)
      UI:Refresh()
    end)
  end
end

-- a blackjack hand settled (solo or at the table): sounds, a word, coins, the streak
function UI:HandOver(result, net)
  -- (the casino closed while the dealer's cards were coming down: that sitting's over)
  if not (self.frame and self.frame:IsShown()) then return end
  local ss = session()
  ss.net = ss.net + net
  if net > 0 then
    ss.streak = ss.streak + 1
    ss.best = math.max(ss.best, net)
  elseif net < 0 then
    ss.streak = 0
  end
  if result == "Blackjack!" then
    sound("UI_EPICLOOT_TOAST")
    self:Celebrate("BLACKJACK!", C.gold, ("+%s chips"):format(FI.Number(net)))
    self:CoinBurst(20)
  elseif net > 0 then
    sound("LOOT_WINDOW_COIN_SOUND")
    self:Celebrate("YOU WIN", C.up, ("+%s chips"):format(FI.Number(net)), 1.4)
    self:CoinBurst(8)
  end
end

-- a win shows next to your balance for a few seconds
function UI:ShowGain(n)
  self.gain, self.gainUntil = n, GetTime() + 3
  C_Timer.After(3.1, function() if UI.frame and UI.frame:IsShown() then UI.chips:SetText(FI.Tr(chipsText())) end end)
end


-- ---------------------------------------------------------------------------
-- Drawing
-- ---------------------------------------------------------------------------
-- Split hands (solo): a box each across the row, the one being played in gold, the
-- ones still to come dimmed. Its label is its total and bet, then how it did.
local HAND_GAP = 6
function UI:DrawHands(bj)
  local hands, boxes = bj.hands, self.handBoxes
  local n = #hands
  if n <= 1 then
    for _, hb in ipairs(boxes) do
      if hb:IsShown() then for _, f in ipairs(hb.cards) do UI:DropCard(f) end end
      hb:Hide()
    end
    return
  end
  local w = math.floor((WIDTH - 28 - (n - 1) * HAND_GAP) / n)
  local playing, done = bj.state == "play", bj.state == "done"
  for i, hb in ipairs(boxes) do
    local h = hands[i]
    if h then
      hb:Show()
      hb:SetWidth(w)
      hb:ClearAllPoints()
      hb:SetPoint("TOPLEFT", 14 + (i - 1) * (w + HAND_GAP), -82)
      fan(hb.cards, h.cards, w - 10, 40, 46, -18, 5)
      local total = shownTotal(hb.cards, h.cards)
      local active = playing and i == bj.hand
      local text, hex, edge
      if done and h.paid and not self:Revealing() then
        local net = h.paid - h.bet
        if net > 0 then text, hex = ("WIN +%s"):format(FI.Number(net)), "66c761"
        elseif net < 0 then text, hex = ("%s -%s"):format(total > 21 and "BUST" or "LOSE", FI.Number(-net)), "ff6060"
        else text, hex = "PUSH", "c8c8c8" end
        edge = hex
      else
        text = ("%d  ·  %s"):format(total, FI.Number(h.bet))
        if total > 21 then text, hex = "BUST " .. total, "ff6060"
        elseif active then hex, edge = "ffd100", "ffd100"
        else hex = h.done and "e6e0d1" or "9e998f" end
      end
      hb.label:SetText(FI.Tr(("|cff%s%s|r"):format(hex, text)))
      if edge then hb:SetBackdropBorderColor(rgb(edge))
      else hb:SetBackdropBorderColor(C.border[1], C.border[2], C.border[3], C.border[4] or 1) end
      -- the hands still to come wait dimmed
      hb:SetAlpha((playing and not active and not h.done) and 0.6 or 1)
    else
      hb:Hide()
    end
  end
end

function UI:Refresh()
  if not self.frame then return end
  self.chips:SetText(FI.Tr(chipsText()))
  for name, b in pairs(self.tabBtns) do b:SetSelected(name == self.tab) end
  local bj = CS:Table()
  local RU = FI.RouletteUI
  local wheel = RU.spin ~= nil
  local busy = self.spinning ~= nil or bj.state == "play" or wheel
  -- a typed or Max bet is Goon Slots' alone: the other games go back to a chip of theirs
  local preset = false
  for _, v in ipairs(CS.BETS) do if v == self.bet then preset = true end end
  local slotsTab = self.tab == "Slots"
  if preset then self.presetBet = self.bet
  elseif not slotsTab and not busy then self.bet = self.presetBet or CS.BETS[1] end
  for _, b in ipairs(self.betBtns) do
    b:SetSelected(b.amount == self.bet)
    b:SetEnabled(not busy)
  end
  local broke = CS:CanRefill() and not busy
  local box = self.betBox
  box:SetShown(slotsTab and not broke)
  box:SetEnabled(not busy)
  if not box:HasFocus() then box:SetText(preset and "" or tostring(self.bet)) end
  self.maxBtn:SetShown(slotsTab and not broke)
  self.maxBtn:SetEnabled(not busy)
  self.maxBtn:SetSelected(not preset and self.bet == self.MostBet())
  self.refillBtn:SetShown(broke)
  self.slots:SetShown(self.tab == "Slots")
  self.bjFrame:SetShown(self.tab == "Blackjack")
  -- the Goblins tab (UI/Goblins.lua) has no bet
  local goblins = self.tab == "Goblins"
  FI.GoblinsUI:Build(self.frame)
  for _, b in ipairs(self.betBtns) do b:SetShown(not goblins) end
  self.betLabel:SetShown(not goblins)
  if goblins then self.refillBtn:Hide() end
  FI.GoblinsUI:Show(goblins)
  -- Roulette (UI/Roulette.lua): the bet buttons are the chip you put down
  self.betLabel:SetText(FI.Tr(self.tab == "Roulette" and "Chip" or "Bet"))
  self.mode = self.mode or "Solo"
  for name, b in pairs(self.modeBtns) do b:SetSelected(name == self.mode) end
  self.solo:SetShown(self.mode == "Solo")
  self.tableView:SetShown(self.mode == "Table" and self.table ~= nil)
  self.lobbyView:SetShown(self.mode == "Table" and self.table == nil)
  self.modeBtns.Table:SetEnabled(bj.state ~= "play")
  self:RefreshTable()
  local gobSpin = FI.GoblinsUI.spin ~= nil
  -- (the dealer's cards still coming down: the win shown in your chips waits on them)
  local revealing = self:Revealing()
  self.tabBtns.Slots:SetEnabled(bj.state ~= "play" and not gobSpin and not revealing and not wheel)
  self.tabBtns.Blackjack:SetEnabled(not self.spinning and not gobSpin and not wheel)
  self.tabBtns.Roulette:SetEnabled(bj.state ~= "play" and not self.spinning and not gobSpin and not revealing)
  self.tabBtns.Goblins:SetEnabled(bj.state ~= "play" and not self.spinning and not revealing and not wheel)
  FI.SlotsUI:Refresh()
  local ss = session()
  local line = ""
  if ss.spins > 0 or ss.net ~= 0 then
    local col = ss.net > 0 and FI.hex.up or ss.net < 0 and FI.hex.down or FI.hex.muted
    line = ("This sitting: |c%s%s%s chips|r"):format(col, ss.net > 0 and "+" or ss.net < 0 and "-" or "", FI.Number(math.abs(ss.net)))
    if ss.best > 0 then line = line .. ("  ·  best win +%s"):format(FI.Number(ss.best)) end
    if ss.streak >= 2 then line = line .. ("  ·  |c%s%d wins in a row!|r"):format(FI.hex.gold, ss.streak) end
  end
  self.slotSession:SetText(FI.Tr(line))
  self.bjSession:SetText(FI.Tr(line))
  self.sessionLine = line
  RU:Build(self.frame)
  RU:Show(self.tab == "Roulette")

  -- the table: your cards and the dealer's turn about, as they're dealt; once the hand's
  -- played the dealer's come slower
  self.dealing = self.solo:IsVisible()
  local playing = bj.state == "play"
  local hands = bj.hands
  local one = #hands <= 1
  local h1 = hands[1]
  local over = bj.state == "done"
  local dealerGap = over and DEALER_GAP or DEAL_GAP
  local function dealer(i)
    local d, f = bj.dealer[i], self.dealerCards[i]
    if d then self:PutCard(f, d, playing and i == 2, 14 + (i - 1) * 46, -20, dealerGap)
    elseif f.key then self:DropCard(f) else f:Hide() end
  end
  -- your cards and the dealer's go in turn for the first two; once the hand's over, every
  -- card of yours (the one that busts you, a double's, the split hands') comes down
  -- before the dealer's hole card turns over and the dealer draws
  for i = 1, #self.playerCards do
    local c = one and h1 and h1.cards[i]
    local f = self.playerCards[i]
    if c then self:PutCard(f, c, false, 14 + (i - 1) * 46, -102)
    elseif f.key then self:DropCard(f) else f:Hide() end
    if i == 1 or (i == 2 and not over) then dealer(i) end
  end
  self.playerLabel:SetShown(one)
  self:DrawHands(bj)
  if over then dealer(2) end
  for i = 3, #self.dealerCards do dealer(i) end
  -- (the split hands' labels wait on the dealer's cards just queued)
  if over then self:DrawHands(bj) end
  local revealing = self:Revealing()
  if h1 then
    local dt, more = shownTotal(self.dealerCards, bj.dealer)
    self.dealerLabel:SetText(FI.Tr(("Dealer: %d%s"):format(dt, more and " + ?" or "")))
    self.playerLabel:SetText(FI.Tr(("You: %d"):format((shownTotal(self.playerCards, h1.cards)))))
  else
    self.dealerLabel:SetText(FI.Tr("Dealer"))
    self.playerLabel:SetText(FI.Tr("You"))
  end
  local stake = 0
  for _, h in ipairs(hands) do stake = stake + (h.bet or 0) end
  setStack(self.betStack, (playing or bj.state == "done") and stake or 0)
  if bj.state == "done" and revealing then
    self.bjResult:SetText(FI.Tr("|cffc8c8c8Dealer plays...|r"))
  elseif bj.state == "done" then
    local net = (bj.paid or 0) - bj.bet
    local col = net > 0 and "66c761" or net < 0 and "ff6060" or "c8c8c8"
    self.bjResult:SetText(FI.Tr(("|cff%s%s%s|r"):format(col, bj.result,
      net ~= 0 and ("  (%s%s)"):format(net > 0 and "+" or "-", FI.Number(math.abs(net))) or "")))
  elseif playing then
    local moves = CS:CanSplit() and "Hit, stand, double or split?" or CS:CanDouble() and "Hit, stand or double?" or "Hit or stand?"
    self.bjResult:SetText(FI.Tr(one and moves or ("Hand %d of %d: %s"):format(bj.hand, #hands, moves:sub(1, 1):lower() .. moves:sub(2))))
  else
    self.bjResult:SetText(FI.Tr("Dealer stands on 17 · blackjack pays 3:2"))
  end
  -- (moves once your cards are down)
  self.bjBtns.Deal:SetEnabled(not playing and not revealing and CS:Chips() >= self.bet)
  self.bjBtns.Hit:SetEnabled(playing and not revealing)
  self.bjBtns.Stand:SetEnabled(playing and not revealing)
  self.bjBtns.Split:SetEnabled(CS:CanSplit() and not revealing)
  self.bjBtns.Double:SetEnabled(CS:CanDouble() and not revealing)
end

-- ---------------------------------------------------------------------------
-- The public table
-- ---------------------------------------------------------------------------
-- (the tables have their own prefix: older versions' single table can't mix with them)
local CHANNEL, PREFIX = "GoonCasino", "GoonTables"
local CI = C_ChatInfo

local function channelId()
  local id = GetChannelName and GetChannelName(CHANNEL)
  return type(id) == "number" and id > 0 and id or nil
end

-- the channel carries only the casino's hidden messages: it's taken off every chat window
local function hideChannel()
  for i = 1, (NUM_CHAT_WINDOWS or 10) do
    local cf = _G["ChatFrame" .. i]
    if cf then
      if cf.RemoveChannel then pcall(cf.RemoveChannel, cf, CHANNEL)
      elseif ChatFrame_RemoveChannel then pcall(ChatFrame_RemoveChannel, cf, CHANNEL) end
    end
  end
end

-- Messages wait here until the channel is joined. Each is { prefix, text }: the table
-- and the goblin market (UI/Goblins.lua) share the channel with their own prefixes.
-- They go out paced, like guild sync's: the server lets a prefix send a burst of about
-- ten, then about one a second, and silently drops the rest. Each prefix has its own
-- allowance (BURST at once, then one every REFILL seconds); what's over it waits for
-- the next, in order, with a small frame running only while something waits.
local outbox = {}
local BURST, REFILL = 8, 1
local tokens = {} -- prefix -> { n, t }
local function take(prefix)
  local b = tokens[prefix]
  local now = GetTime()
  if not b then b = { n = BURST, t = now }; tokens[prefix] = b end
  b.n = math.min(BURST, b.n + (now - b.t) / REFILL)
  b.t = now
  if b.n >= 1 then b.n = b.n - 1; return true end
  return false
end
local pacer = CreateFrame("Frame")
pacer:Hide()
local function flush()
  local id = channelId()
  if not id or not (CI and CI.SendAddonMessage) then return end
  local i = 1
  while i <= #outbox do
    local m = outbox[i]
    if take(m[1]) then
      table.remove(outbox, i)
      pcall(CI.SendAddonMessage, m[1], m[2], "CHANNEL", tostring(id))
    else
      i = i + 1 -- (another prefix may still have room)
    end
  end
  pacer:SetShown(#outbox > 0)
end
-- Leaving waits for what's still to go out ("I got up", "table closed": dropping them
-- left the others waiting for a timeout), for up to LEAVE_WAIT seconds
local LEAVE_WAIT = 5
local leaving -- (when to give up waiting)
local function leaveNow()
  leaving = nil
  wipe(outbox)
  if LeaveChannelByName then pcall(LeaveChannelByName, CHANNEL) end
end
local wait = 0
pacer:SetScript("OnUpdate", function(_, e)
  wait = wait + e
  if wait < 0.1 then return end
  wait = 0
  flush()
  if leaving then
    if #outbox == 0 or GetTime() > leaving then leaveNow() else pacer:Show() end
  end
end)
local function sendWith(prefix, text)
  outbox[#outbox + 1] = { prefix, text }
  if #outbox > 60 then table.remove(outbox, 1) end
  flush()
end
local function send(text) sendWith(PREFIX, text) end

-- Who's using the channel ("table", "market"): it's joined for the first and left
-- after the last.
local users = {}
local Channel = { Send = sendWith, Flush = flush, Id = channelId }
UI.Channel = Channel
function Channel.Join(who, prefix)
  if CI and CI.RegisterAddonMessagePrefix then pcall(CI.RegisterAddonMessagePrefix, prefix or PREFIX) end
  local first = next(users) == nil
  users[who] = true
  if first and leaving then
    leaving = nil -- (still in it: stay)
  elseif first then
    -- (a temporary channel where the client has them; WoW Forever's own UI joins with
    -- JoinPermanentChannel, and the casino leaves it again when you get up)
    local join = _G.JoinTemporaryChannel or _G.JoinPermanentChannel
    if join then pcall(join, CHANNEL) end
  end
  hideChannel()
end
function Channel.Leave(who)
  if not users[who] then return end
  users[who] = nil
  flush()
  if next(users) == nil then
    if #outbox == 0 then leaveNow()
    else leaving = GetTime() + LEAVE_WAIT; pacer:Show() end
  end
end
-- once the channel is joined (it takes a moment): fn() (gives up after 5 seconds)
function Channel.WhenReady(fn)
  local tries = 0
  local function check()
    tries = tries + 1
    if channelId() or tries > 10 then hideChannel(); flush(); fn() else C_Timer.After(0.5, check) end
  end
  check()
end

function UI:SetMode(mode)
  if mode == self.mode then return end
  if CS:Table().state == "play" then return end
  self.mode = mode
  if mode == "Table" then self:EnterLobby() else self:ExitTables() end
  self:Refresh()
end

local function myName() return UnitName and UnitName("player") or "You" end

-- the lobby: join the channel and ask which tables are going
function UI:EnterLobby()
  if not self.lobby then
    Channel.Join("table", PREFIX)
    self.lobby = FI.CasinoTable.Lobby(myName(), send)
    self.lobby.onChange = function() UI:RefreshTable() end
    -- the channel takes a moment to join: ask once it has
    Channel.WhenReady(function() if UI.lobby then UI.lobby:Query() end end)
  else
    self.lobby:Query()
  end
end

-- a table of your own, or a seat at someone's
local function newTable()
  local t = FI.CasinoTable.New(myName(), send)
  t.onChange = function() UI:RefreshTable() end
  t.onSettle = function(result, net) UI:AfterReveal(function() UI:HandOver(result, net) end) end
  t.onGone = function(why)
    -- back to the lobby
    if UI.table == t then UI.table = nil end
    UI.lobbyNote = why
    if UI.lobby then UI.lobby:Query() end
    UI:Refresh()
  end
  return t
end

function UI:HostTable()
  if self.table then return end
  self.lobbyNote = nil
  self.table = newTable()
  self.table:Host()
  self:Refresh()
end

function UI:SitAt(host)
  if self.table then return end
  self.lobbyNote = nil
  self.table = newTable()
  self.table:Join(host)
  self:Refresh()
end

-- get up from the table, back to the lobby
function UI:LeaveTable()
  if not self.table then return end
  local t = self.table
  self.table = nil
  t:Close()
  flush()
  if self.lobby then self.lobby:Query() end
  self:Refresh()
end

-- leave the tables altogether (Solo, or the casino closing)
function UI:ExitTables()
  self:LeaveTable()
  if self.lobby then
    self.lobby = nil
    self.lobbyNote = nil
    Channel.Leave("table")
  end
end

-- Whispers: a player's name as the game gave it (with the realm where it has one), for
-- the whisper; the table itself goes by the name alone
local fullName = {}
local function shortName(n) return (tostring(n or ""):match("^[^%s%-]+")) or "" end
function UI:Whisper(name)
  if not name or name == "" or shortName(name) == shortName(myName()) then return end
  local target = fullName[name] or name
  if ChatFrame_SendTell then ChatFrame_SendTell(target)
  elseif ChatFrame_OpenChat then ChatFrame_OpenChat("/w " .. name .. " ") end
end

-- an invisible button over a name: click to whisper whoever its .who is
function UI:WhisperButton(parent)
  local b = CreateFrame("Button", nil, parent)
  b:SetFrameLevel(parent:GetFrameLevel() + 15)
  b:SetScript("OnClick", function(self) UI:Whisper(self.who) end)
  b:SetScript("OnEnter", function(self)
    if not self.who or self.who == shortName(myName()) then return end
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:AddLine(FI.Tr(self.who), 1, 0.82, 0)
    GameTooltip:AddLine(FI.Tr("Click to whisper"), 1, 1, 1)
    GameTooltip:Show()
  end)
  b:SetScript("OnLeave", GameTooltip_Hide)
  return b
end

FI:On("CHAT_MSG_ADDON", function(_, prefix, text, channel, sender)
  if prefix ~= PREFIX or channel ~= "CHANNEL" then return end
  if type(sender) == "string" then fullName[shortName(sender)] = sender end
  if UI.lobby then UI.lobby:OnMessage(sender, text) end
  if UI.table then UI.table:OnMessage(sender, text) end
end)

function UI:TableAct(what)
  local t = self.table
  if not t then return end
  if what == "Bet" then
    if not t:Bet(self.bet) then FI:Print("Can't bet now (betting closed, or not enough chips).") end
  else
    t:Move(what:lower())
  end
  self:Refresh()
end

local ACTION_COLOR = {
  Hit = "e6e0d1", Stand = "9e998f", Double = "ffd100", Split = "ffd100", ["21"] = "66c761", ["Blackjack!"] = "ffd100", Bust = "ff6060",
}
local OUTCOME = {
  bj = { "BLACKJACK", "ffd100" }, win = { "WIN", "66c761" }, push = { "PUSH", "c8c8c8" },
  lose = { "LOSE", "ff6060" }, bust = { "BUST", "ff6060" },
}

local function cardText(c)
  local hex = (c.s == 2 or c.s == 3) and "ff6060" or "e6e0d1"
  return ("|cff%s%s%s|r"):format(hex, CS.RANKS[c.r], CS.SUITS[c.s])
end

-- one player's seat: name, the cards of the hand being played fanned to fit, a pill for
-- each hand once they split, total, bet, and what they did
function UI:DrawSeat(col, s, t, playing, done, left)
  local TB = FI.CasinoTable
  col:Show()
  col.seat, col.tbl = s, t
  local me = s.name == t.me
  local turn = playing and t.turn == s.name
  local gold = C.gold
  if turn then col:SetBackdropBorderColor(gold[1], gold[2], gold[3], 1)
  elseif me then col:SetBackdropBorderColor(0.4, 0.78, 0.38, 0.9)
  else col:SetBackdropBorderColor(C.border[1], C.border[2], C.border[3], C.border[4] or 1) end
  col.name:SetText(FI.Tr((me and "|cff66c761%s|r" or "%s"):format(me and "You" or s.name)))
  col.nameBtn.who = s.name
  local hands = s.hands or {}
  local h = TB.Hand(s)
  local cards = h and h.cards or {}
  fan(col.cards, cards, SEAT_W - 8, 26, 28, -19, 4)
  local total = shownTotal(col.cards, cards)
  col.total:SetText(FI.Tr(#cards > 0 and tostring(total) or ""))
  local cc = s.bet and CHIP_COLOR[s.bet]
  if cc then col.chip:SetVertexColor(cc[1], cc[2], cc[3]) end
  col.chip:SetShown(cc ~= nil)
  local staked = 0
  for _, x in ipairs(hands) do staked = staked + TB.Stake(s, x) end
  col.bet:SetText(FI.Tr(s.bet and FI.Number(math.max(staked, s.bet)) or ""))
  -- the hands: their totals, the one in play gold, then how each did
  local multi, net = #hands > 1, 0
  for j, p in ipairs(col.pills) do
    local x = multi and hands[j]
    if x then
      local total, hex, edge = CS.Total(x.cards), "e6e0d1", nil
      if done then
        local kind, n = TB.Outcome(x.cards, t.dealer, s.bet, x.doubled, x.split)
        hex, edge = OUTCOME[kind][2], OUTCOME[kind][2]
        net = net + n
      elseif turn and j == s.hand then hex, edge = "ffd100", "ffd100"
      elseif total > 21 then hex = "ff6060"
      elseif not x.done then hex = "9e998f" end
      p.text:SetText(FI.Tr(("|cff%s%d|r"):format(hex, total)))
      if edge then p:SetBackdropBorderColor(rgb(edge))
      else p:SetBackdropBorderColor(C.border[1], C.border[2], C.border[3], C.border[4] or 1) end
      p:Show()
    else
      p:Hide()
    end
  end
  -- what happened: the result once the dealer has played, else their last move
  local text, hex = "", "9e998f"
  if done and h then
    if multi then
      text, hex = net > 0 and "WIN" or net < 0 and "LOSE" or "PUSH", net > 0 and "66c761" or net < 0 and "ff6060" or "c8c8c8"
    else
      local kind, n = TB.Outcome(cards, t.dealer, s.bet, h.doubled, h.split)
      text, hex, net = OUTCOME[kind][1], OUTCOME[kind][2], n
    end
    -- what it made or lost, where the bet was
    col.bet:SetText(FI.Tr(net ~= 0 and ("|cff%s%s%s|r"):format(net > 0 and "66c761" or "ff6060", net > 0 and "+" or "-", FI.Number(math.abs(net))) or "0"))
  elseif turn then
    text, hex = me and "YOUR MOVE" or ("THINKING %ds"):format(left), "ffd100"
  elseif h and h.action then
    text, hex = h.action:upper(), ACTION_COLOR[h.action] or "e6e0d1"
  elseif t.phase == "betting" then
    text = s.bet and "Bet in" or "Betting..."
  elseif playing and h then
    text = "Waiting"
  elseif not s.bet and t.phase ~= "betting" then
    text = "Sitting out"
  end
  -- a reaction shows for a few seconds, over the rest
  local em = s.emote
  if em and t:Now() - em.at < TB.EMOTE_SECS then
    text, hex = ('"%s"'):format(TB.EMOTES[em.n]), "ffffff"
  end
  -- a fresh move shows bright for a moment
  local fresh = h and h.actedAt and GetTime() - h.actedAt < 1.2 and not done and not turn
  col.action:SetText(FI.Tr(("|cff%s%s|r"):format(fresh and "ffffff" or hex, text)))
end

-- hovering a seat: every hand's cards, total, bet and (once the dealer's played) result
function UI:SeatTooltip(col)
  local s, t = col.seat, col.tbl
  if not s or not s.hands or not t then return end
  local TB = FI.CasinoTable
  local done = t.phase == "done" and #t.dealer >= 2
  GameTooltip:SetOwner(col, "ANCHOR_TOP")
  GameTooltip:AddLine(FI.Tr(s.name == t.me and "You" or s.name), 1, 0.82, 0)
  for i, h in ipairs(s.hands) do
    local cs = {}
    for j, c in ipairs(h.cards) do cs[j] = cardText(c) end
    local right = FI.Number(TB.Stake(s, h))
    if done then
      local kind, net = TB.Outcome(h.cards, t.dealer, s.bet, h.doubled, h.split)
      local o = OUTCOME[kind]
      right = ("|cff%s%s %s%s|r"):format(o[2], o[1], net > 0 and "+" or net < 0 and "-" or "", net ~= 0 and FI.Number(math.abs(net)) or "")
    end
    local left = ("%s%s  =  %d"):format(#s.hands > 1 and ("Hand " .. i .. ":  ") or "", table.concat(cs, " "), CS.Total(h.cards))
    GameTooltip:AddDoubleLine(FI.Tr(left), FI.Tr(right), 1, 1, 1, 1, 1, 1)
  end
  GameTooltip:Show()
end

local PHASE_NAME = { idle = "Waiting", betting = "Betting", play = "Playing", done = "Playing" }

-- the lobby's list of tables
function UI:RefreshLobby()
  local list = self.lobby and self.lobby:List() or {}
  local max = FI.CasinoTable.SEATS
  for i, r in ipairs(self.lRows) do
    local t = list[i]
    if t then
      r:Show()
      r.who = t.host
      r.hostBtn.who = t.host
      r.host:SetText(FI.Tr(t.host))
      local full = #t.seats >= max
      r.count:SetText(FI.Tr(("|cff%s%d/%d|r"):format(full and "ff6060" or "66c761", #t.seats, max)))
      r.phase:SetText(FI.Tr(PHASE_NAME[t.phase] or t.phase))
      local others = {}
      for _, n in ipairs(t.seats) do if n ~= t.host then others[#others + 1] = n end end
      r.players:SetText(FI.Tr(table.concat(others, ", ")))
      r.join:SetEnabled(not full)
      r.join:SetLabel(full and "Full" or "Join")
    else
      r:Hide()
    end
  end
  if #list > #self.lRows then
    self.lEmpty:SetText(FI.Tr(("+%d more tables"):format(#list - #self.lRows)))
    self.lEmpty:ClearAllPoints()
    self.lEmpty:SetPoint("TOP", self.lRows[#self.lRows], "BOTTOM", 0, -4)
  else
    self.lEmpty:ClearAllPoints()
    self.lEmpty:SetPoint("TOP", self.lobbyView, "TOP", 0, -70)
    self.lEmpty:SetText(FI.Tr(#list == 0 and "No tables going yet.\nHost one and others with Goonberg can join." or ""))
  end
  self.lNote:SetText(FI.Tr(self.lobbyNote or ""))
end

function UI:RefreshTable()
  if not self.frame or self.mode ~= "Table" then return end
  self.chips:SetText(FI.Tr(chipsText()))
  local t = self.table
  self.lobbyView:SetShown(t == nil)
  self.tableView:SetShown(t ~= nil)
  if not t then return self:RefreshLobby() end
  local now = t:Now()
  local left = t.deadline and math.max(0, math.ceil(t.deadline - now)) or 0
  -- the dealer
  local playing = t.phase == "play"
  -- the dealer: while hands are played only the first card shows, the second face down
  -- (the host's copy of the game holds both: it must not show them)
  self.dealing = self.tableView:IsVisible()
  -- once the round's over, the seats' last cards come down before the dealer's (their
  -- labels are drawn again below, once the dealer's cards are queued)
  if t.phase == "done" then
    for i, col in ipairs(self.tSeats) do
      local s = t.seats[i]
      if s then self:DrawSeat(col, s, t, playing, false, left) end
    end
  end
  local shown, holeHidden = t:DealerShown()
  local gap = t.phase == "done" and DEALER_GAP or DEAL_GAP
  for i, f in ipairs(self.tDealerCards) do
    local c = shown[i]
    if c then self:PutCard(f, c, false, 14 + (i - 1) * 46, -20, gap)
    elseif holeHidden and i == 2 then
      -- (the host doesn't say what it is: one stand-in a round)
      if not self.tHole or self.tHole.round ~= t.round then self.tHole = { round = t.round } end
      self:PutCard(f, self.tHole, true, 14 + (i - 1) * 46, -20, gap)
    elseif f.key then self:DropCard(f) else f:Hide() end
  end
  local dt, more = shownTotal(self.tDealerCards, shown)
  self.tDealerLabel:SetText(FI.Tr(#shown > 0 and ("Dealer: %d%s"):format(dt, (more or holeHidden) and " + ?" or "")
    or ("Dealer" .. (t.host and ("  ·  hosted by " .. (t.hosting and "you" or t.host)) or ""))))
  -- the seats (how each did shows once the dealer's cards are down)
  local done = t.phase == "done" and #t.dealer >= 2 and not self:Revealing()
  for i, col in ipairs(self.tSeats) do
    local s = t.seats[i]
    if s then self:DrawSeat(col, s, t, playing, done, left) else col:Hide() end
  end
  -- what's happening
  local status
  if t.phase == "joining" then status = ("Sitting down at %s's table..."):format(t.host or "the")
  elseif t.phase == "betting" then status = ("Place your bets: %ds"):format(left)
  elseif playing and t.turn then
    local ts = t:Seat(t.turn)
    local n = ts and ts.hands and #ts.hands or 0
    local which = n > 1 and (" (hand %d of %d)"):format(ts.hand or 1, n) or ""
    if t.turn == t.me then
      local moves = t:CanSplit() and "hit, stand, double or split" or t:CanDouble() and "hit, stand or double" or "hit or stand"
      status = ("Your turn%s: %s (%ds)"):format(which, moves, left)
    else
      status = ("%s's turn%s (%ds)"):format(t.turn, which, left)
    end
  elseif t.phase == "done" then status = ("Next hand in %ds"):format(left)
  else status = "Waiting for players..." end
  self.tStatus:SetText(FI.Tr(status))
  -- (the last 3 lines: the seats are tall enough for split hands' pills)
  local log = t.log or {}
  self.tLog:SetText(FI.Tr(table.concat(log, "\n", math.max(1, #log - 2))))
  local mine = t:MySeat()
  self.tBtns.Bet:SetEnabled(t.phase == "betting" and mine and not mine.bet and CS:Chips() >= self.bet or false)
  self.tBtns.Bet:SetLabel("Bet " .. FI.Number(self.bet))
  local myTurn = playing and t.turn == t.me
  self.tBtns.Hit:SetEnabled(myTurn)
  self.tBtns.Stand:SetEnabled(myTurn)
  self.tBtns.Double:SetEnabled(t:CanDouble())
  self.tBtns.Split:SetEnabled(t:CanSplit())
  for _, b in ipairs(self.tEmotes) do b:SetEnabled(mine ~= nil) end
  self:RefreshChat(t)
  for _, b in ipairs(self.betBtns) do b:SetEnabled(t.phase ~= "play" and not (mine and mine.bet)) end
end

-- the table's new chat lines (all of them again for a new table); none from anyone
-- you've put on your ignore list
local function ignored(name)
  return C_FriendList and C_FriendList.IsIgnored and C_FriendList.IsIgnored(name) or false
end
function UI:RefreshChat(t)
  if self.chatFor ~= t then
    self.tChat:Clear()
    self.chatFor, self.chatSeen = t, 0
  end
  for _, m in ipairs(t.chat) do
    if m.seq > self.chatSeen then
      self.chatSeen = m.seq
      if m.from == t.me or not ignored(m.from) then
        self.tChat:AddMessage(("|cff%s%s:|r %s"):format(m.from == t.me and "9e998f" or "e8b84a", m.from, m.text), 1, 1, 1)
      end
    end
  end
  self.tChatBox:SetEnabled(t:MySeat() ~= nil and t.phase ~= "joining")
end

function UI:Show(byFlight)
  self:Build()
  self.byFlight = byFlight or nil
  self.frame:Show()
  FI.SlotsUI:Connect() -- (the shared jackpot)
  self:Refresh()
end

function UI:Hide()
  if not self.frame then return end
  FI.GoblinsUI:Closed()
  FI.RouletteUI:Closed()
  -- landing mid-spin: the reels just stop (everything the spin won is already paid)
  FI.SlotsUI:Stop()
  FI.SlotsUI:Disconnect()
  CS:Finish()
  if self.table or self.lobby then self:ExitTables(); self.mode = "Solo" end
  self.byFlight = nil
  self.sess = nil -- (a new sitting next time)
  if self.pop and fx then fx.pop:Hide(); self.pop = nil end
  self.frame:Hide()
end

-- ---------------------------------------------------------------------------
-- Flights
-- ---------------------------------------------------------------------------
local function onTaxi() return UnitOnTaxi and UnitOnTaxi("player") end

-- Something still going that landing mustn't cut short: a solo hand being played, a
-- bet of yours at a table that hasn't been settled, the hand you're dealing as a host
-- (closing would end it for everyone), a goblin case still turning or a roulette ball
-- still rolling.
function UI:MidHand()
  if CS:Table().state == "play" then return true end
  local t = self.table
  if t and (t.mine or (t.hosting and t.phase == "play")) then return true end
  if FI.GoblinsUI and FI.GoblinsUI.spin then return true end
  -- a goblin you're buying, still waiting for its seller's answer
  local m = FI.GoblinsUI and FI.GoblinsUI.market
  if m and m.Pending and m:Pending() then return true end
  if FI.RouletteUI and FI.RouletteUI.spin then return true end
  return false
end

local watcher = CreateFrame("Frame")
watcher:Hide()
local since = 0
watcher:SetScript("OnUpdate", function(self, elapsed)
  since = since + elapsed
  if since < 1 then return end
  since = 0
  if onTaxi() then UI.landedWait = nil; return end
  UI.flying = nil
  if UI.banner then UI.banner:Hide() end
  if UI.byFlight and UI.frame and UI.frame:IsShown() then
    -- landed mid-hand: stay open until it's over (checked every second)
    if UI:MidHand() then
      if not UI.landedWait then
        UI.landedWait = true
        FI:Print("Landed mid-hand: the casino stays open until it's over.")
      end
      return
    end
    UI.landedWait = nil
    UI:Hide()
    FI:Print("Landed with %s Goon Chips.", FI.Number(CS:Chips()))
  end
  UI.landedWait = nil
  self:Hide()
end)

-- A small banner in the middle of the screen when you take off: Play opens the casino,
-- X closes the banner. It goes away by itself when you land.
function UI:Banner()
  local b = self.banner
  if not b then
    b = W.Box(UIParent, C.bg, C.gold, 0.92)
    b:SetSize(360, 44)
    b:SetPoint("CENTER", UIParent, "CENTER", 0, 140)
    b:SetFrameStrata("DIALOG")
    b:EnableMouse(true)
    local icon = b:CreateTexture(nil, "ARTWORK")
    icon:SetSize(28, 28)
    icon:SetPoint("LEFT", 9, 0)
    icon:SetTexture(FI.Slots.Icon(FI.Slots.LOTUS))
    icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    b.icon = icon
    local title = W.Text(b, 13, C.gold)
    title:SetPoint("TOPLEFT", icon, "TOPRIGHT", 8, 1)
    title:SetText(FI.Tr("Flight Path Casino"))
    b.sub = W.Text(b, 11, C.muted)
    b.sub:SetPoint("BOTTOMLEFT", icon, "BOTTOMRIGHT", 8, 0)
    local close = W.Button(b, "X", 24, 22)
    close:SetPoint("RIGHT", -8, 0)
    close:SetScript("OnClick", function() b:Hide() end)
    local play = W.Button(b, "Play", 64, 24, "gold")
    play:SetPoint("RIGHT", close, "LEFT", -6, 0)
    play:SetScript("OnClick", function() b:Hide(); UI:Show(true) end)
    b.play = play
    self.banner = b
  end
  b.icon:SetTexture(FI.Slots.Icon(FI.Slots.LOTUS))
  b.sub:SetText(FI.Tr(("Slots, Blackjack & Roulette · %s chips"):format(FI.Number(CS:Chips()))))
  b:Show()
end

local function checkFlight()
  if FI.settings.casino == false or not onTaxi() then return end
  UI.flying = true
  if not (UI.frame and UI.frame:IsShown()) then UI:Banner() end
  watcher:Show()
end

-- taking off takes control away from you; the taxi starts a moment later
FI:On("PLAYER_CONTROL_LOST", function() C_Timer.After(1, checkFlight) end)
FI:On("PLAYER_ENTERING_WORLD", function() C_Timer.After(2, checkFlight) end)

---/goon casino [on|off]
function UI:Command(rest)
  rest = (rest or ""):lower()
  if rest == "on" or rest == "off" then
    FI.settings.casino = rest == "on"
    return FI:Print("The Flight Path Casino %s.", rest == "on" and "is offered on flight paths again" or "won't be offered on flight paths (/goon casino still opens it)")
  end
  -- a developer's test build only: /goon casino test free|box|wild|jackpot spins the
  -- slots until they show it (the bet is taken and paid as usual)
  local force = rest:match("^test%s+(%a+)$")
  if force and FI.devCasino then
    if not FI.Slots.FORCE[force] then return FI:Print("Test spins: free, box, wild, jackpot.") end
    if not (self.frame and self.frame:IsShown()) then self:Show(false) end
    self.tab = "Slots"
    self:Refresh()
    return FI.SlotsUI:Press(force)
  end
  local goblins = rest == "goblins" or rest == "goblins preview" or rest == "preview"
  if not goblins and self.frame and self.frame:IsShown() then return self:Hide() end
  -- On a flight it folds away when you land; opened on the ground with /goon casino it
  -- stays until you close it. (Only flights offer it unasked, with the banner.)
  local flying = onTaxi()
  if goblins then
    FI.GoblinsUI:Preview()
  else
    self:Show(flying)
  end
  if flying then
    -- folds away when you land, like the banner's Play (the landing watcher may not be
    -- running when the banner is turned off)
    UI.flying = true
    watcher:Show()
  end
end
