-- Goonberg Terminal: Goon Slots' window, inside the Flight Path Casino (UI/Casino.lua).
-- Five rolling reels, the winning lines drawn across them, the lockbox pick and the
-- free spins. The spin is already decided and paid when it starts (Slots.lua): this
-- only plays it out, and the balance shown holds back what hasn't been shown yet.
---@type string, GoonbergTerminal
local _, FI = ...
local W = FI.Widgets
local C = FI.colors
local CS = FI.Casino
local SL = FI.Slots
---@class GT.SlotsUI
local SU = {}
FI.SlotsUI = SU

local CELL, GAP = 50, 6
local SPEED = 16           -- cells a second while a reel rolls
local SETTLE = 0.28        -- seconds a reel takes to come to rest
local WHITE = "Interface\\Buttons\\WHITE8x8"
local LINE_COLORS = {
  { 1.00, 0.82, 0.20 }, { 0.30, 0.80, 1.00 }, { 1.00, 0.40, 0.40 },
  { 0.45, 1.00, 0.45 }, { 0.85, 0.45, 1.00 }, { 1.00, 0.60, 0.20 },
  { 0.40, 1.00, 0.90 }, { 1.00, 0.50, 0.80 }, { 0.80, 0.80, 0.80 },
}

local function CUI() return FI.CasinoUI end
local function sound(name) return CUI().sound(name) end
local function stopSound(h) if h and StopSound then pcall(StopSound, h, 200) end end

-- ---------------------------------------------------------------------------
-- Building
-- ---------------------------------------------------------------------------
function SU:Build(parent)
  if self.frame then return self.frame end
  local f = CreateFrame("Frame", nil, parent)
  f:SetAllPoints()
  self.frame = f

  self.pot = W.Text(f, 13, C.gold)
  self.pot:SetPoint("TOP", f, "TOP", 0, 2)

  local mw, mh = SL.REELS * CELL + (SL.REELS - 1) * GAP, SL.ROWS * CELL
  local machine = W.Box(f, C.panel, C.border, 1, true)
  machine:SetSize(mw + 12, mh + 12)
  machine:SetPoint("TOP", f, "TOP", 0, -16)
  self.machine = machine
  self.reels, self.cells = {}, {}
  for r = 1, SL.REELS do
    local clip = CreateFrame("Frame", nil, machine)
    clip:SetSize(CELL, mh)
    clip:SetPoint("TOPLEFT", 6 + (r - 1) * (CELL + GAP), -6)
    local canClip = clip.SetClipsChildren ~= nil
    if canClip then clip:SetClipsChildren(true) end
    local bg = clip:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0, 0, 0, 0.35)
    local reel = { clip = clip, icons = {}, canClip = canClip, pos = 1 }
    reel.tiles, reel.tags = {}, {}
    for k = 0, SL.ROWS do
      -- a special symbol sits on a coloured tile with its word under it
      local tile = clip:CreateTexture(nil, "BORDER")
      tile:SetSize(CELL - 2, CELL - 2)
      reel.tiles[k] = tile
      local t = clip:CreateTexture(nil, "ARTWORK")
      t:SetSize(CELL - 6, CELL - 6)
      t:SetTexCoord(0.07, 0.93, 0.07, 0.93)
      reel.icons[k] = t
      local tag = W.Text(clip, 10, C.text)
      tag:SetPoint("BOTTOM", t, "BOTTOM", 0, 2)
      tag:SetShadowColor(0, 0, 0, 1)
      tag:SetShadowOffset(1, -1)
      reel.tags[k] = tag
    end
    self.reels[r] = reel
    self.cells[r] = {}
    for row = 1, SL.ROWS do
      -- the cell's frame: lit when it's part of a win
      local hl = CreateFrame("Frame", nil, machine, "BackdropTemplate")
      hl:SetSize(CELL, CELL)
      hl:SetPoint("TOPLEFT", clip, "TOPLEFT", 0, -(row - 1) * CELL)
      hl:SetFrameLevel(clip:GetFrameLevel() + 3)
      hl:SetBackdrop({ edgeFile = WHITE, edgeSize = 2 })
      hl:SetBackdropBorderColor(0, 0, 0, 0)
      self.cells[r][row] = hl
    end
  end
  -- the winning lines, drawn over the reels
  local overlay = CreateFrame("Frame", nil, machine)
  overlay:SetAllPoints()
  overlay:SetFrameLevel(machine:GetFrameLevel() + 10)
  self.overlay = overlay
  self.lines = W.Pool(function() return W.Line(overlay, C.gold, 3) end)

  -- the lockbox pick, over the reels
  local pick = W.Box(machine, C.bg, C.gold, 0.96, true)
  pick:SetAllPoints()
  pick:SetFrameLevel(machine:GetFrameLevel() + 20)
  pick:Hide()
  self.pick = pick
  pick.title = W.Text(pick, 13, C.gold)
  pick.title:SetPoint("TOP", 0, -4)
  pick.boxes = {}
  local bw = 44
  for i = 1, #SL.BOX_PRIZES do
    local col, row = (i - 1) % 3, math.floor((i - 1) / 3)
    local b = CreateFrame("Button", nil, pick)
    b:SetSize(bw, bw - 8)
    b:SetPoint("TOP", pick, "TOP", (col - 1) * (bw + 30), -22 - row * (bw - 4))
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetAllPoints()
    b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    b.prize = W.Text(b, 12, C.gold)
    b.prize:SetPoint("LEFT", b, "RIGHT", 2, 0)
    b:SetScript("OnClick", function() SU:PickBox(i) end)
    pick.boxes[i] = b
  end

  self.free = W.Text(f, 12, C.up)
  self.free:SetPoint("TOP", machine, "BOTTOM", 0, -2)
  self.result = W.Text(f, 14, C.text)
  self.result:SetPoint("TOP", self.free, "BOTTOM", 0, -2)
  self.result:SetJustifyH("CENTER")
  local spin = W.Button(f, "SPIN", 140, 30, "gold")
  spin:SetPoint("TOP", self.result, "BOTTOM", 0, -6)
  spin:SetScript("OnClick", function() SU:Press() end)
  self.spinBtn = spin

  local pays = W.Text(f, 10, C.muted)
  pays:SetPoint("BOTTOMLEFT", 10, 6)
  pays:SetPoint("BOTTOMRIGHT", -10, 6)
  pays:SetJustifyH("CENTER")
  pays:SetWordWrap(true)
  pays:SetText("9 lines, left to right. |cffffb31aWILD|r (reels 2-4) stands in for all but Black Lotus. "
    .. "3+ |cff33d94dFREE|r coins anywhere: free spins, wins x2. 3 |cffb359ffBONUS|r lockboxes: pick 3 for prizes. Five Black Lotus on a line: the Goon Jackpot.")
  self.session = W.Text(f, 11, C.soft)
  self.session:SetPoint("BOTTOMLEFT", pays, "TOPLEFT", 0, 4)
  self.session:SetPoint("BOTTOMRIGHT", pays, "TOPRIGHT", 0, 4)
  self.session:SetJustifyH("CENTER")
  self:BuildLever(machine)
  -- (a pay table on hover)
  spin:HookScript("OnEnter", function() SU:PayTip(spin) end)
  spin:HookScript("OnLeave", function() GameTooltip:Hide() end)

  -- a still machine to start with
  for r, reel in ipairs(self.reels) do reel.pos = math.random(#SL.STRIPS[r]); self:DrawReel(r) end
  return f
end

function SU:PayTip(owner)
  GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
  GameTooltip:AddLine("Goon Slots pays (times the bet per line)")
  for i = 1, 6 do
    local s = SL.SYMBOLS[i]
    GameTooltip:AddDoubleLine(s.name, ("3: %dx   4: %dx   5: %s"):format(s.pays[3], s.pays[4],
      i == SL.LOTUS and "JACKPOT" or (s.pays[5] .. "x")), 1, 1, 1, 1, 0.82, 0.2)
  end
  GameTooltip:AddLine(" ")
  GameTooltip:AddLine("Your bet covers all 9 lines (bet per line = bet / 9).", 0.8, 0.8, 0.8, true)
  GameTooltip:AddLine("Gold coins: 3 / 4 / 5 pay 2x / 5x / 20x the bet and give 8 / 12 / 20 free spins.", 0.8, 0.8, 0.8, true)
  GameTooltip:AddLine(("Lockboxes: pick 3 of 9, each %dx to %dx the bet."):format(SL.BOX_PRIZES[1], SL.BOX_PRIZES[#SL.BOX_PRIZES]), 0.8, 0.8, 0.8, true)
  GameTooltip:AddLine("1% of every bet goes into the Goon Jackpot.", 0.8, 0.8, 0.8, true)
  GameTooltip:Show()
end

-- ---------------------------------------------------------------------------
-- Drawing
-- ---------------------------------------------------------------------------
function SU:DrawReel(r)
  local reel = self.reels[r]
  local strip = SL.STRIPS[r]
  local n = #strip
  local p = (reel.pos - 1) % n
  local base = math.floor(p)
  local frac = p - base
  for k = 0, SL.ROWS do
    local t, tile, tag = reel.icons[k], reel.tiles[k], reel.tags[k]
    local sym = strip[(base + k) % n + 1]
    local s = SL.SYMBOLS[sym]
    t:SetTexture(SL.Icon(sym))
    t:ClearAllPoints()
    local y = (frac - k) * CELL
    t:SetPoint("TOP", reel.clip, "TOP", 0, y - 3)
    tile:ClearAllPoints()
    tile:SetPoint("TOP", reel.clip, "TOP", 0, y - 1)
    if s.tint then
      tile:SetColorTexture(s.tint[1], s.tint[2], s.tint[3], 0.55)
      tag:SetText(s.tag)
      tag:SetTextColor(math.min(1, s.tint[1] + 0.3), math.min(1, s.tint[2] + 0.3), math.min(1, s.tint[3] + 0.3))
    else
      tile:SetColorTexture(0, 0, 0, 0)
      tag:SetText("")
    end
    -- without clipping, a part-shown icon would spill over the machine's edge
    if not reel.canClip then
      local inside = y <= 0.5 and y >= -(SL.ROWS - 1) * CELL - 0.5
      t:SetShown(inside); tile:SetShown(inside); tag:SetShown(inside)
    end
  end
end

function SU:ClearWins()
  self.lines:Reset()
  for r = 1, SL.REELS do
    for row = 1, SL.ROWS do self.cells[r][row]:SetBackdropBorderColor(0, 0, 0, 0) end
  end
  self.litCells = nil
end

local function cellCenter(self, r, row)
  return 6 + (r - 1) * (CELL + GAP) + CELL / 2, -6 - (row - 1) * CELL - CELL / 2
end

-- the winning lines across the reels and their symbols lit
function SU:ShowWins(round)
  self:ClearWins()
  local lit = {}
  for _, w in ipairs(round.eval.lines) do
    local rows = SL.LINES[w.line]
    local col = w.jackpot and C.gold or LINE_COLORS[w.line]
    for r = 1, SL.REELS - 1 do
      local l = self.lines:Get()
      if l then
        local x1, y1 = cellCenter(self, r, rows[r])
        local x2, y2 = cellCenter(self, r + 1, rows[r + 1])
        l:SetColorTexture(col[1], col[2], col[3], 0.85)
        l:SetStartPoint("TOPLEFT", self.machine, x1, y1)
        l:SetEndPoint("TOPLEFT", self.machine, x2, y2)
        l:Show()
      end
    end
    for r = 1, w.count do lit[#lit + 1] = { r, rows[r], col } end
  end
  -- coins and lockboxes that paid light up too
  local ev = round.eval
  for r = 1, SL.REELS do
    for row = 1, SL.ROWS do
      local s = SL.SYMBOLS[round.grid[r][row]]
      if (s.scatter and ev.coins >= 3) or (s.bonus and ev.boxes >= 3) then lit[#lit + 1] = { r, row, C.gold } end
    end
  end
  self.litCells = lit
  self:PulseCells(1)
end

function SU:PulseCells(a)
  for _, c in ipairs(self.litCells or {}) do
    self.cells[c[1]][c[2]]:SetBackdropBorderColor(c[3][1], c[3][2], c[3][3], a)
  end
end

-- ---------------------------------------------------------------------------
-- Playing it out
-- ---------------------------------------------------------------------------
local function fmt(n) return FI.Number(n) end

-- start the reels for one round (fast: the free spins)
function SU:Roll(round, fast)
  local st = self.st
  st.round, st.t, st.fast = round, 0, fast
  st.reels = {}
  for r = 1, SL.REELS do
    st.reels[r] = { stopAt = (fast and 0.35 or 0.55) + (fast and 0.14 or 0.24) * (r - 1) }
  end
  st.rolling = true
  self:ClearWins()
  stopSound(st.loop)
  st.loop = sound("UI_BONUS_LOOT_ROLL_LOOP")
  self:Refresh()
end

-- ---------------------------------------------------------------------------
-- The handle on the side: pull it down and the reels go when it hits the bottom
-- ---------------------------------------------------------------------------
local ARM = 46             -- pivot to knob
local PULL_DOWN, PULL_BACK = 0.2, 0.5

function SU:BuildLever(machine)
  local lv = CreateFrame("Button", nil, machine)
  lv:SetSize(40, ARM * 2 + 30)
  lv:SetPoint("LEFT", machine, "RIGHT", -2, 0)
  lv:SetFrameLevel(machine:GetFrameLevel() + 2)
  self.lever = lv
  -- the arm comes out of the machine through a bracket
  local bracket = lv:CreateTexture(nil, "BACKGROUND")
  bracket:SetSize(12, 8)
  bracket:SetPoint("LEFT", lv, "LEFT", 0, 0)
  bracket:SetColorTexture(0.35, 0.33, 0.30, 1)
  local hub = lv:CreateTexture(nil, "BORDER")
  hub:SetSize(14, 26)
  hub:SetPoint("CENTER", lv, "LEFT", 16, 0)
  hub:SetColorTexture(0.55, 0.50, 0.42, 1)
  local hubShade = lv:CreateTexture(nil, "ARTWORK")
  hubShade:SetSize(4, 26)
  hubShade:SetPoint("RIGHT", hub, "RIGHT", 0, 0)
  hubShade:SetColorTexture(0.25, 0.23, 0.20, 1)
  lv.pivotX = 16
  local shaft = lv:CreateTexture(nil, "ARTWORK")
  shaft:SetWidth(5)
  shaft:SetColorTexture(0.78, 0.78, 0.82, 1)
  lv.shaft = shaft
  local shine = lv:CreateTexture(nil, "OVERLAY")
  shine:SetWidth(1)
  shine:SetColorTexture(1, 1, 1, 0.7)
  lv.shine = shine
  local ball = lv:CreateTexture(nil, "OVERLAY", nil, 2)
  ball:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask")
  ball:SetVertexColor(0.85, 0.08, 0.06)
  lv.ball = ball
  local gleam = lv:CreateTexture(nil, "OVERLAY", nil, 3)
  gleam:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask")
  gleam:SetVertexColor(1, 0.75, 0.7, 0.8)
  lv.gleam = gleam
  lv.a, lv.pull, lv.hot = 0, false, false
  lv:SetScript("OnMouseDown", function(_, button) if button == "LeftButton" then SU:Pull() end end)
  lv:SetScript("OnEnter", function()
    lv.hot = true
    SU:DrawLever()
    GameTooltip:SetOwner(lv, "ANCHOR_RIGHT")
    GameTooltip:SetText("Pull to spin")
    GameTooltip:Show()
  end)
  lv:SetScript("OnLeave", function() lv.hot = false; SU:DrawLever(); GameTooltip:Hide() end)
  self:DrawLever()
end

-- a = 0 standing up, pi pulled all the way down (the knob swings toward you)
function SU:DrawLever()
  local lv = self.lever
  if not lv then return end
  local a = lv.a or 0
  local y = ARM * math.cos(a)
  local toward = math.sin(a)
  local x = lv.pivotX + 4 * toward
  local shaft = lv.shaft
  shaft:ClearAllPoints()
  if y >= 0 then
    shaft:SetPoint("BOTTOM", lv, "LEFT", x, 0)
  else
    shaft:SetPoint("TOP", lv, "LEFT", x, 0)
  end
  shaft:SetHeight(math.max(1, math.abs(y)))
  lv.shine:ClearAllPoints()
  lv.shine:SetPoint("TOPLEFT", shaft, "TOPLEFT", 1, 0)
  lv.shine:SetPoint("BOTTOMLEFT", shaft, "BOTTOMLEFT", 1, 0)
  local size = 16 + 5 * toward
  local glow = lv.hot and 1.25 or 1
  lv.ball:SetSize(size, size)
  lv.ball:ClearAllPoints()
  lv.ball:SetPoint("CENTER", lv, "LEFT", x, y)
  lv.ball:SetVertexColor(math.min(1, 0.85 * glow), 0.08 * glow, 0.06 * glow)
  lv.gleam:SetSize(size * 0.35, size * 0.35)
  lv.gleam:ClearAllPoints()
  lv.gleam:SetPoint("CENTER", lv.ball, "CENTER", -size * 0.18, size * 0.18)
end

---Pull the handle: the spin starts when it reaches the bottom. While the reels roll it
---works like the button (STOP / SKIP).
function SU:Pull()
  local lv = self.lever
  if not lv or lv.pull then return end
  if self.st or CS:Chips() < CUI().bet then
    lv.pull = { t = 0, depth = 0.5, fired = true } -- (a short tug)
    if self.st then self:Press() end
    return
  end
  lv.pull = { t = 0, depth = math.pi, fired = false }
  sound("UI_BONUS_LOOT_ROLL_START")
end

local function easeIn(u) return u * u end
-- springs back past upright and settles
local function spring(u) return 1 - (1 - u) * (1 - u) * (1 + 2.5 * u) end

function SU:AnimateLever(e)
  local lv = self.lever
  local p = lv and lv.pull
  if not p then return end
  p.t = p.t + e
  local down = PULL_DOWN * p.depth / math.pi + 0.05
  if p.t < down then
    lv.a = p.depth * easeIn(p.t / down)
  else
    if not p.fired then
      p.fired = true
      self:Press()
    end
    local u = math.min(1, (p.t - down) / PULL_BACK)
    local back = spring(u)
    lv.a = p.depth * (1 - back)
    if u >= 1 then lv.pull, lv.a = false, 0 end
  end
  self:DrawLever()
end

function SU:Press(force)
  local st = self.st
  if st and st.rolling then
    -- STOP: every reel comes to rest now
    for r, rs in ipairs(st.reels) do
      if not rs.settleFrom then rs.stopAt = math.min(rs.stopAt, st.t + 0.04 * (r - 1)) end
    end
    return
  end
  if st and st.phase == "free" then st.skip = true; return end
  if st then return end
  local bet = CUI().bet
  local res = SL:Spin(bet, nil, force)
  if not res then
    self.result:SetText("|cffff6060Not enough chips for that bet.|r")
    return
  end
  self.st = { res = res, phase = "base", shown = 0 }
  local lv = self.lever
  if lv and lv.pull then lv.pull.fired = true -- (already going: it mustn't press again)
  elseif lv then lv.pull = { t = 0, depth = math.pi, fired = true } end
  CUI().spinning = self.st
  CUI().pendingWin = res.back > 0 and res.back or nil
  sound("UI_BONUS_LOOT_ROLL_START")
  self.result:SetText("")
  self.free:SetText("")
  self:Roll(res.base, false)
  CUI():Refresh()
end

-- what's been shown so far comes into the balance
local function reveal(self, n)
  if n <= 0 then return end
  local ui = CUI()
  ui.pendingWin = math.max(0, (ui.pendingWin or 0) - n)
  if ui.pendingWin == 0 then ui.pendingWin = nil end
  ui:ShowGain(n)
  ui.chips:SetText(ui.ChipsText())
end

-- the win line under the reels counts up
local function countUp(self, label, n, color)
  self.count = { label = label, n = n, t = 0, color = color or "66c761" }
end

local function bigWin(self, win, bet, jackpot)
  local ui = CUI()
  local mult = win / bet
  if jackpot then
    sound("UI_LEGENDARY_LOOT_TOAST")
    ui:Celebrate("GOON JACKPOT!", C.gold, ("+%s chips"):format(fmt(win)), 3.5)
    ui:CoinBurst(40)
    self:Shake(1.2, 7)
    self.flashUntil = GetTime() + 4
  elseif mult >= 60 then
    sound("UI_LEGENDARY_LOOT_TOAST")
    ui:Celebrate("MEGA WIN!", { 1, 0.3, 0.9 }, ("+%s chips"):format(fmt(win)), 3)
    ui:CoinBurst(36)
    self:Shake(0.9, 6)
  elseif mult >= 25 then
    sound("UI_EPICLOOT_TOAST")
    ui:Celebrate("HUGE WIN!", { 1, 0.5, 0 }, ("+%s chips"):format(fmt(win)), 2.4)
    ui:CoinBurst(26)
    self:Shake(0.6, 4)
  elseif mult >= 10 then
    sound("UI_EPICLOOT_TOAST")
    ui:Celebrate("BIG WIN!", C.up, ("+%s chips"):format(fmt(win)), 1.8)
    ui:CoinBurst(14)
  elseif win > 0 then
    sound("LOOT_WINDOW_COIN_SOUND")
  end
end

function SU:Shake(secs, px)
  self.shake = { untilT = GetTime() + secs, px = px }
end

-- a round's reels have all stopped: its wins
function SU:Landed()
  local st = self.st
  local round = st.round
  st.rolling = false
  stopSound(st.loop)
  st.loop = nil
  self:ShowWins(round)
  local bet = st.res.bet
  if st.phase == "base" then
    if round.win > 0 then
      local why
      local l = round.eval.lines
      if round.jackpot then why = "GOON JACKPOT"
      elseif #l == 1 then why = ("%d %s"):format(l[1].count, SL.SYMBOLS[l[1].sym].name)
      elseif #l > 1 then why = ("%d lines"):format(#l)
      else why = ("%d gold coins"):format(round.eval.coins) end
      countUp(self, why, round.win, round.jackpot and "ffd100" or nil)
      reveal(self, round.win)
      bigWin(self, round.win, bet, round.jackpot)
    else
      self.result:SetText(round.eval.coins == 2 and "|cff9e998fTwo gold coins... so close!|r"
        or "|cff9e998fNo luck. Spin again?|r")
    end
    st.wait = round.win > 0 and 1.4 or 0.2
    st.after = "base"
  else
    -- a free spin
    st.freeWon = (st.freeWon or 0) + round.win
    if round.win > 0 then
      reveal(self, round.win)
      if round.jackpot then bigWin(self, round.win, bet, true)
      elseif round.win / bet >= 10 then sound("UI_EPICLOOT_TOAST")
      else sound("LOOT_WINDOW_COIN_SOUND") end
    end
    if round.more and round.more > 0 then
      sound("UI_EPICLOOT_TOAST")
      CUI():Celebrate(("+%d FREE SPINS"):format(round.more), C.up, nil, 1.4)
    end
    self.result:SetText(("|cff66c761Free spins: +%s chips|r"):format(fmt(st.freeWon)))
    st.wait = st.skip and 0 or (round.win > 0 and 0.9 or 0.35)
    st.after = "free"
  end
  CUI():Refresh()
end

-- what comes after the base spin: the lockboxes, then the free spins, then done
function SU:Next()
  local st = self.st
  local res = st.res
  if st.after == "base" then
    if res.box and not st.boxDone then return self:OpenBoxes() end
    if #res.free > 0 then
      st.phase, st.freeIdx, st.freeWon = "free", 0, 0
      sound("UI_EPICLOOT_TOAST")
      CUI():Celebrate("FREE SPINS!", C.up, ("%d spins, every win x%d"):format(res.freeAwarded, SL.FREE_MULT), 1.8)
      st.wait, st.after = 1.6, "free"
      return
    end
    return self:Done()
  end
  if st.after == "free" then
    st.freeIdx = st.freeIdx + 1
    local r = res.free[st.freeIdx]
    if not r then
      -- every free spin played
      if (st.freeWon or 0) > 0 then bigWin(self, st.freeWon, res.bet) end
      countUp(self, "Free spins", st.freeWon or 0)
      return self:Done(1.6)
    end
    if st.skip then
      -- SKIP: the rest at once, the last one on the reels
      for i = st.freeIdx, #res.free do
        local x = res.free[i]
        st.freeWon = (st.freeWon or 0) + x.win
        reveal(self, x.win)
      end
      local last = res.free[#res.free]
      for rr, reel in ipairs(self.reels) do reel.pos = last.stops[rr]; self:DrawReel(rr) end
      self:ShowWins(last)
      st.freeIdx = #res.free
      if st.freeWon > 0 then bigWin(self, st.freeWon, res.bet) end
      countUp(self, "Free spins", st.freeWon)
      return self:Done(1.6)
    end
    local total = #res.free
    self.free:SetText(("FREE SPIN %d of %d  ·  wins x%d"):format(st.freeIdx, total, SL.FREE_MULT))
    self:Roll(r, true)
  end
end

function SU:Done(hold)
  local st = self.st
  st.phase = "done"
  st.after = nil
  st.wait = hold or 0
  st.finish = true
end

function SU:Finish()
  local st = self.st
  if not st then return end
  self.st = nil
  local ui = CUI()
  ui.spinning = nil
  ui.pendingWin = nil
  self.free:SetText("")
  local res = st.res
  local ss = ui.Session()
  ss.spins = ss.spins + 1
  ss.net = ss.net + res.back - res.bet
  if res.back > res.bet then
    ss.streak = ss.streak + 1
    ss.best = math.max(ss.best, res.back - res.bet)
  elseif res.back < res.bet then
    ss.streak = 0
  end
  if res.back > 0 and (res.box or #res.free > 0) then
    self.result:SetText(("|cffffd100This spin paid +%s chips in all|r"):format(fmt(res.back)))
  end
  ui:Refresh()
end

-- ---------------------------------------------------------------------------
-- Lockboxes
-- ---------------------------------------------------------------------------
function SU:OpenBoxes()
  local st = self.st
  st.phase = "box"
  st.picked = {}
  local p = self.pick
  p.title:SetText(("LOCKBOX BONUS: pick %d"):format(SL.BOX_PICKS))
  for _, b in ipairs(p.boxes) do
    b.icon:SetTexture(SL.Icon(SL.BOX))
    b.icon:SetDesaturated(false)
    b.icon:SetAlpha(1)
    b.prize:SetText("")
    b:Enable()
  end
  p:Show()
  sound("UI_EPICLOOT_TOAST")
  CUI():Refresh()
end

function SU:PickBox(i)
  local st = self.st
  if not st or st.phase ~= "box" or st.picked[i] then return end
  local n = 0
  for _ in pairs(st.picked) do n = n + 1 end
  if n >= SL.BOX_PICKS then return end
  n = n + 1
  local prizes = st.res.box.prizes
  -- the boxes were dealt at random: the n-th box you open holds the n-th prize
  st.picked[i] = prizes[n]
  local b = self.pick.boxes[i]
  b.prize:SetText(("x%d"):format(prizes[n]))
  b:Disable()
  sound("LOOT_WINDOW_COIN_SOUND")
  if n == SL.BOX_PICKS then
    -- the rest show what they held
    local k = SL.BOX_PICKS
    for j, bj in ipairs(self.pick.boxes) do
      if not st.picked[j] then
        k = k + 1
        bj.prize:SetText(("|cff808080x%d|r"):format(prizes[k]))
        bj.icon:SetDesaturated(true)
        bj.icon:SetAlpha(0.5)
        bj:Disable()
      end
    end
    local win = st.res.box.win
    reveal(self, win)
    countUp(self, "Lockbox bonus", win, "ffd100")
    bigWin(self, win, st.res.bet)
    if win < st.res.bet * 10 then CUI():Celebrate("LOCKBOX BONUS", C.gold, ("+%s chips"):format(fmt(win)), 1.6) end
    st.boxDone = true
    C_Timer.After(2.2, function()
      if self.st == st then
        self.pick:Hide()
        st.phase = "base"
        st.after = "base"
        st.wait = 0
        st.waiting = true
      end
    end)
  end
end

-- ---------------------------------------------------------------------------
-- The clock (UI/Casino.lua's OnUpdate)
-- ---------------------------------------------------------------------------
local function easeOut(u) u = 1 - u; return 1 - u * u * u end

function SU:Animate(e)
  self:AnimateLever(e)
  if self.net then
    self.netIn = (self.netIn or 0) - e
    if self.netIn <= 0 then self.netIn = 0.5; self.net:Tick() end
  end
  -- the count-up under the reels
  local c = self.count
  if c then
    c.t = c.t + e
    local u = math.min(1, c.t / 0.8)
    self.result:SetText(("|cff%s%s: +%s chips|r"):format(c.color, c.label, fmt(math.floor(c.n * u))))
    if u >= 1 then self.count = nil end
  end
  -- winning cells pulse; the jackpot flashes the machine gold
  if self.litCells then self:PulseCells(0.55 + 0.45 * math.abs(math.sin(GetTime() * 4))) end
  if self.flashUntil then
    if GetTime() > self.flashUntil then
      self.flashUntil = nil
      self.machine:SetBackdropBorderColor(C.border[1], C.border[2], C.border[3], 1)
    else
      local lit = math.floor(GetTime() * 6) % 2 == 0
      local col = lit and C.gold or C.border
      self.machine:SetBackdropBorderColor(col[1], col[2], col[3], 1)
    end
  end
  -- a big win shakes the machine
  local sh = self.shake
  if sh then
    self.machine:ClearAllPoints()
    if GetTime() > sh.untilT then
      self.shake = nil
      self.machine:SetPoint("TOP", self.frame, "TOP", 0, -16)
    else
      self.machine:SetPoint("TOP", self.frame, "TOP", (math.random() - 0.5) * 2 * sh.px, -16 + (math.random() - 0.5) * 2 * sh.px)
    end
  end

  local st = self.st
  if not st then return end
  if st.rolling then
    st.t = st.t + e
    local all = true
    for r, rs in ipairs(st.reels) do
      local reel = self.reels[r]
      local target = st.round.stops[r]
      if rs.done then
        -- (resting)
      elseif st.t < rs.stopAt then
        reel.pos = reel.pos - SPEED * e
        all = false
      else
        -- coming to rest: from 3 cells above, easing onto where it stops
        if not rs.settleFrom then rs.settleFrom = st.t end
        local u = math.min(1, (st.t - rs.settleFrom) / SETTLE)
        reel.pos = target + 3 * (1 - easeOut(u))
        if u >= 1 then
          reel.pos = target
          rs.done = true
          sound("PUT_DOWN_SMALL_CHAIN")
        else
          all = false
        end
      end
      self:DrawReel(r)
    end
    if all then self:Landed() end
    return
  end
  if st.wait then
    st.wait = st.wait - e
    if st.wait > 0 then return end
    st.wait = nil
    if st.finish then return self:Finish() end
    if st.phase ~= "box" then self:Next() end
  elseif st.waiting then
    st.waiting = nil
    self:Next()
  end
end

-- landing, or the window closed: the chips are already paid, so just stop
function SU:Stop()
  -- a pull that hadn't reached the bottom doesn't spin when the casino opens again
  local lv = self.lever
  if lv and lv.pull then lv.pull, lv.a = false, 0; self:DrawLever() end
  local st = self.st
  if not st then return end
  stopSound(st.loop)
  self.st = nil
  -- (nothing of it left on the machine: lines, lit cells, the free spins line)
  self:ClearWins()
  if self.free then self.free:SetText("") end
  self.count, self.shake, self.flashUntil = nil, nil, nil
  if self.pick then self.pick:Hide() end
  if self.machine then
    self.machine:ClearAllPoints()
    self.machine:SetPoint("TOP", self.frame, "TOP", 0, -16)
  end
  local ui = CUI()
  ui.spinning, ui.pendingWin = nil, nil
end

-- ---------------------------------------------------------------------------
-- The shared jackpot: on the casino channel while the casino is open
-- ---------------------------------------------------------------------------
local PREFIX = "GoonSlots"

function SU:Connect()
  if self.net then return end
  local ch = CUI().Channel
  ch.Join("slots", PREFIX)
  local net = SL.Net.New(UnitName and UnitName("player") or "Me", function(text) ch.Send(PREFIX, text) end)
  self.net = net
  net.onChange = function() SU:Refresh() end
  net.onWon = function(who, chips)
    FI:Print("|cffffd100%s won the Goon Jackpot: %s chips!|r A new pot starts at %s.", who, fmt(chips), fmt(SL.JACKPOT_SEED))
    if CUI().frame and CUI().frame:IsShown() then
      CUI():Celebrate("JACKPOT WON", C.gold, ("%s won %s chips"):format(who, fmt(chips)), 2.5)
    end
    SU:Refresh()
  end
  ch.WhenReady(function() if SU.net == net then net:Open() end end)
end

function SU:Disconnect()
  if not self.net then return end
  self.net:SendShare()
  self.net:Close()
  self.net = nil
  CUI().Channel.Leave("slots")
end

-- your own jackpot: the channel hears it (Slots.lua calls this from the spin)
SL.onWon = function(t, chips)
  if SU.net then SU.net:Won(t, chips) end
end

FI:On("CHAT_MSG_ADDON", function(_, prefix, text, channel, sender)
  if prefix ~= PREFIX or channel ~= "CHANNEL" or not SU.net then return end
  SU.net:OnMessage(sender, text)
end)

function SU:Refresh()
  if not self.frame then return end
  local shares = 0
  for _, n in pairs(SL:Shares()) do if n >= 1 then shares = shares + 1 end end
  self.pot:SetText(("GOON JACKPOT  %s%s"):format(fmt(SL:Pot()),
    shares > 1 and ("  |cff9e998f(%d players' bets)|r"):format(shares) or ""))
  local st = self.st
  local b = self.spinBtn
  if st and st.rolling then
    b:SetLabel("STOP"); b:SetEnabled(true)
  elseif st and st.phase == "free" then
    b:SetLabel("SKIP"); b:SetEnabled(not st.skip)
  elseif st and st.phase == "box" then
    b:SetLabel("PICK!"); b:SetEnabled(false)
  elseif st then
    b:SetLabel("SPIN"); b:SetEnabled(false)
  else
    b:SetLabel("SPIN"); b:SetEnabled(CS:Chips() >= CUI().bet)
  end
end
