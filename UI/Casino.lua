-- Goonberg Terminal: the Flight Path Casino's window. Opens when you take a flight path
-- (Options or /goon casino off to stop that) and folds away when you land; a hand of
-- blackjack still on then stands on what you have. /goon casino opens it any time.
---@type string, GoonbergTerminal
local _, FI = ...
local W = FI.Widgets
local C = FI.colors
local CS = FI.Casino

local UI = { tab = "Slots", bet = 10 }
FI.CasinoUI = UI

local WIDTH, HEIGHT = 440, 400
local REEL = 76
local RED = { 0.85, 0.15, 0.15 }
local INK = { 0.08, 0.08, 0.08 }
local SUIT_NAME = { s = "Spades", h = "Hearts", d = "Diamonds", c = "Clubs" }

-- Sounds: the game's own, at its volume; "Casino sounds" in Options mutes just these
local function sound(name)
  if FI.settings.casinoSound == false then return nil end
  local id = SOUNDKIT and SOUNDKIT[name]
  if not id or not PlaySound then return nil end
  local ok, willPlay, handle = pcall(PlaySound, id, "SFX")
  return ok and willPlay and handle or nil
end
local function stopSound(handle)
  if handle and StopSound then pcall(StopSound, handle, 200) end
end
UI.sound = sound

-- a win's sound, by how big it is
local function winSound(mult, jackpot)
  if jackpot then sound("UI_LEGENDARY_LOOT_TOAST")
  elseif mult >= 20 then sound("UI_EPICLOOT_TOAST")
  elseif mult > 1 then sound("LOOT_WINDOW_COIN_SOUND") end
end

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
local function card(parent)
  local f = W.Box(parent, { 0.95, 0.93, 0.88 }, { 0.3, 0.3, 0.3 }, 1, true)
  f:SetSize(40, 56)
  f.rank = W.Text(f, 18, INK, false, "")
  f.rank:SetPoint("CENTER", 0, 4)
  f.suit = W.Text(f, 11, INK)
  f.suit:SetPoint("BOTTOM", 0, 5)
  f.back = W.Tex(f, { 0.45, 0.08, 0.08 })
  f.back:SetPoint("TOPLEFT", 3, -3)
  f.back:SetPoint("BOTTOMRIGHT", -3, 3)
  return f
end

local function setCard(f, c, hidden)
  f:Show()
  if hidden then
    f.back:Show(); f.rank:SetText(""); f.suit:SetText("")
    return
  end
  f.back:Hide()
  local col = (c.s == 2 or c.s == 3) and RED or INK
  local suit = CS.SUITS[c.s]
  f.rank:SetText(CS.RANKS[c.r])
  f.rank:SetTextColor(col[1], col[2], col[3])
  f.suit:SetText(SUIT_NAME[suit]:sub(1, 1))
  f.suit:SetTextColor(col[1], col[2], col[3])
end

local function cardRow(parent, n)
  local row = {}
  for i = 1, n do
    row[i] = card(parent)
    row[i]:Hide()
  end
  return row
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
    local p, _, rp, x, y = s:GetPoint()
    FI.db.casinoPos = { p, rp, x, y }
  end)
  local pos = FI.db.casinoPos
  if pos then f:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4]) else f:SetPoint("CENTER", 0, 120) end
  f:Hide()
  self.frame = f

  local title = W.Text(f, 15, C.gold)
  title:SetPoint("TOPLEFT", 14, -12)
  title:SetText("Flight Path Casino")
  local close = W.Button(f, "X", 26, 22)
  close:SetPoint("TOPRIGHT", -8, -8)
  close:SetScript("OnClick", function() UI:Hide() end)
  self.chips = W.Text(f, 13, C.text)
  self.chips:SetPoint("RIGHT", close, "LEFT", -10, 0)

  -- the two games
  local slotsBtn = W.Button(f, "Goon Slots", 110, 24, "pill")
  slotsBtn:SetPoint("TOPLEFT", 12, -38)
  local bjBtn = W.Button(f, "Blackjack", 110, 24, "pill")
  bjBtn:SetPoint("LEFT", slotsBtn, "RIGHT", 6, 0)
  local gobBtn = W.Button(f, "Goblins", 110, 24, "pill")
  gobBtn:SetPoint("LEFT", bjBtn, "RIGHT", 6, 0)
  slotsBtn:SetScript("OnClick", function() UI.tab = "Slots"; UI:Refresh() end)
  bjBtn:SetScript("OnClick", function() UI.tab = "Blackjack"; UI:Refresh() end)
  gobBtn:SetScript("OnClick", function() UI.tab = "Goblins"; UI:Refresh() end)
  self.tabBtns = { Slots = slotsBtn, Blackjack = bjBtn, Goblins = gobBtn }

  -- the bet
  local betLabel = W.Text(f, 12, C.muted)
  self.betLabel = betLabel
  betLabel:SetPoint("TOPLEFT", 14, -74)
  betLabel:SetText("Bet")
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

  -- Goon Slots
  local slots = CreateFrame("Frame", nil, f)
  slots:SetPoint("TOPLEFT", 0, -100)
  slots:SetPoint("BOTTOMRIGHT")
  self.slots = slots
  self.reels = {}
  for i = 1, 3 do
    local box = W.Box(slots, C.panel, C.border, 1, true)
    box:SetSize(REEL + 8, REEL + 8)
    box:SetPoint("TOP", slots, "TOP", (i - 2) * (REEL + 20), -6)
    local icon = box:CreateTexture(nil, "ARTWORK")
    icon:SetPoint("TOPLEFT", 4, -4)
    icon:SetPoint("BOTTOMRIGHT", -4, 4)
    icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    box.icon = icon
    icon:SetTexture(FI:ItemIcon(CS.SYMBOLS[i].id))
    self.reels[i] = box
  end
  self.slotResult = W.Text(slots, 14, C.text)
  self.slotResult:SetPoint("TOP", slots, "TOP", 0, -(REEL + 24))
  self.slotResult:SetJustifyH("CENTER")
  local spin = W.Button(slots, "SPIN", 140, 30, "gold")
  spin:SetPoint("TOP", self.slotResult, "BOTTOM", 0, -10)
  spin:SetScript("OnClick", function() UI:Spin() end)
  self.spinBtn = spin
  local pays = W.Text(slots, 11, C.muted)
  pays:SetPoint("BOTTOMLEFT", 14, 12)
  pays:SetPoint("BOTTOMRIGHT", -14, 12)
  pays:SetJustifyH("CENTER")
  pays:SetWordWrap(true)
  local parts = {}
  for _, s in ipairs(CS.SYMBOLS) do parts[#parts + 1] = ("%s %dx"):format(s.name, s.three) end
  pays:SetText("Three of a kind: " .. table.concat(parts, " · ") .. "\nTwo Black Lotus 10x · one Black Lotus: bet back")

  -- Blackjack
  local bj = CreateFrame("Frame", nil, f)
  bj:SetPoint("TOPLEFT", 0, -100)
  bj:SetPoint("BOTTOMRIGHT")
  self.bjFrame = bj
  local soloBtn = W.Button(bj, "Solo", 70, 22, "pill")
  soloBtn:SetPoint("TOPRIGHT", -84, 2)
  local tableBtn = W.Button(bj, "Table", 70, 22, "pill")
  tableBtn:SetPoint("LEFT", soloBtn, "RIGHT", 4, 0)
  soloBtn:SetScript("OnClick", function() UI:SetMode("Solo") end)
  tableBtn:SetScript("OnClick", function() UI:SetMode("Table") end)
  tableBtn:HookScript("OnEnter", function(b)
    GameTooltip:SetOwner(b, "ANCHOR_RIGHT")
    GameTooltip:AddLine("The public table", 1, 0.82, 0)
    GameTooltip:AddLine("Play against one dealer with up to 4 other Goonberg players, wherever they are. Everyone bets their own Goon Chips.", 1, 1, 1, true)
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
  self.bjResult = W.Text(bj, 14, C.text)
  self.bjResult:SetPoint("TOPLEFT", 14, -168)
  local row = {}
  for _, a in ipairs({ { "Deal", "Deal" }, { "Hit", "Hit" }, { "Stand", "Stand" }, { "Double", "Double" } }) do
    local b = W.Button(bj, a[1], 92, 28, a[1] == "Deal" and "gold" or "ghost")
    b:SetScript("OnClick", function() UI:Act(a[2]) end)
    row[#row + 1] = b
  end
  row[1]:SetPoint("BOTTOMLEFT", 14, 14)
  for i = 2, #row do row[i]:SetPoint("LEFT", row[i - 1], "RIGHT", 8, 0) end
  self.bjBtns = { Deal = row[1], Hit = row[2], Stand = row[3], Double = row[4] }

  -- the public table
  local tv = CreateFrame("Frame", nil, self.bjFrame)
  tv:SetAllPoints()
  tv:Hide()
  self.tableView = tv
  self.tDealerLabel = W.Text(tv, 12, C.muted)
  self.tDealerLabel:SetPoint("TOPLEFT", 14, -4)
  self.tDealerCards = cardRow(tv, 8)
  for i = 1, 8 do self.tDealerCards[i]:SetPoint("TOPLEFT", 14 + (i - 1) * 46, -20) end
  self.tSeats = {}
  for i = 1, FI.CasinoTable.SEATS do
    local l = W.Text(tv, 12, C.text, true)
    l:SetPoint("TOPLEFT", 14, -82 - (i - 1) * 17)
    l:SetPoint("RIGHT", tv, "RIGHT", -14, 0)
    self.tSeats[i] = l
  end
  self.tStatus = W.Text(tv, 12, C.gold)
  self.tStatus:SetPoint("TOPLEFT", 14, -170)
  self.tStatus:SetPoint("RIGHT", tv, "RIGHT", -14, 0)
  self.tLog = W.Text(tv, 11, C.muted)
  self.tLog:SetPoint("TOPLEFT", 14, -188)
  self.tLog:SetPoint("RIGHT", tv, "RIGHT", -14, 0)
  local trow = {}
  for _, a in ipairs({ "Bet", "Hit", "Stand", "Double" }) do
    local b = W.Button(tv, a, 92, 28, a == "Bet" and "gold" or "ghost")
    b:SetScript("OnClick", function() UI:TableAct(a) end)
    trow[#trow + 1] = b
  end
  trow[1]:SetPoint("BOTTOMLEFT", 14, 14)
  for i = 2, #trow do trow[i]:SetPoint("LEFT", trow[i - 1], "RIGHT", 8, 0) end
  self.tBtns = { Bet = trow[1], Hit = trow[2], Stand = trow[3], Double = trow[4] }

  -- broke (under 10 chips): back to 1,000
  local refill = W.Button(f, "Reset to " .. FI.Number(CS.START), 120, 22, "gold")
  refill:SetPoint("TOPRIGHT", -12, -72)
  refill:SetScript("OnClick", function() CS:Refill(); UI:Refresh() end)
  self.refillBtn = refill

  -- the reels turn
  f:SetScript("OnUpdate", function(_, elapsed)
    UI:Animate(elapsed)
    UI:FlashTick()
    UI.tickIn = (UI.tickIn or 0) - elapsed
    if UI.tickIn <= 0 then
      UI.tickIn = 0.5
      if UI.table then UI.table:Tick(); UI:RefreshTable() end
    end
  end)
  return f
end

-- ---------------------------------------------------------------------------
-- Playing
-- ---------------------------------------------------------------------------
function UI:Spin()
  if self.spinning then return end
  local reels, back, why = CS:Spin(self.bet)
  if not reels then
    self.slotResult:SetText("|cffff6060Not enough chips for that bet.|r")
    return
  end
  self.spinning = { reels = reels, back = back, why = why, t = 0, stopped = 0 }
  self.pendingWin = back > 0 and back or nil
  sound("UI_BONUS_LOOT_ROLL_START")
  self.spinning.loop = sound("UI_BONUS_LOOT_ROLL_LOOP")
  self:Flash(false)
  self.slotResult:SetText("")
  self:Refresh()
end

function UI:Animate(elapsed)
  local s = self.spinning
  if not s then return end
  s.t = s.t + elapsed
  s.tick = (s.tick or 0) + elapsed
  local flip = s.tick > 0.07
  if flip then s.tick = 0 end
  for i = 1, 3 do
    local stopAt = 0.6 + 0.4 * (i - 1)
    if s.t >= stopAt then
      if s.stopped < i then
        s.stopped = i
        self.reels[i].icon:SetTexture(FI:ItemIcon(CS.SYMBOLS[s.reels[i]].id))
        if i == 3 then stopSound(s.loop) end
        sound("PUT_DOWN_SMALL_CHAIN")
      end
    elseif flip then
      self.reels[i].icon:SetTexture(FI:ItemIcon(CS.SYMBOLS[math.random(#CS.SYMBOLS)].id))
    end
  end
  if s.stopped == 3 then
    self.spinning = nil
    self.pendingWin = nil
    if s.back > 0 then self:ShowGain(s.back) end
    if s.back > 0 then
      local jackpot = s.reels[1] == 1 and s.reels[2] == 1 and s.reels[3] == 1
      self.slotResult:SetText(("|cff%s%s: +%s chips|r"):format(jackpot and FI.hex.gold:sub(3) or "66c761", jackpot and "JACKPOT! " .. s.why or s.why, FI.Number(s.back)))
      winSound(s.back / self.bet, jackpot)
      if jackpot then self:Flash(true) end
    else
      self.slotResult:SetText("|cff9e998fNo luck. Spin again?|r")
    end
    self:Refresh()
  end
end

function UI:Act(what)
  if what == "Deal" then
    if not CS:Deal(self.bet) then self.bjResult:SetText("|cffff6060Not enough chips for that bet.|r"); return end
  elseif what == "Hit" then CS:Hit()
  elseif what == "Stand" then CS:Stand()
  elseif what == "Double" then CS:Double() end
  local bj = CS:Table()
  if bj.state == "done" and (bj.paid or 0) > bj.bet then
    if bj.result == "Blackjack!" then sound("UI_EPICLOOT_TOAST") else sound("LOOT_WINDOW_COIN_SOUND") end
  end
  self:Refresh()
end

-- a win shows next to your balance for a few seconds
function UI:ShowGain(n)
  self.gain, self.gainUntil = n, GetTime() + 3
  C_Timer.After(3.1, function() if UI.frame and UI.frame:IsShown() then UI.chips:SetText(chipsText()) end end)
end

-- the jackpot: the reels' borders flash gold for a few seconds
function UI:Flash(on)
  self.flashUntil = on and (GetTime() + 4) or nil
  for _, r in ipairs(self.reels or {}) do r:SetBackdropBorderColor(C.border[1], C.border[2], C.border[3], 1) end
end
function UI:FlashTick()
  if not self.flashUntil then return end
  local now = GetTime()
  if now > self.flashUntil then return self:Flash(false) end
  local lit = math.floor(now * 6) % 2 == 0
  local c = lit and C.gold or C.border
  for _, r in ipairs(self.reels) do r:SetBackdropBorderColor(c[1], c[2], c[3], 1) end
end

-- ---------------------------------------------------------------------------
-- Drawing
-- ---------------------------------------------------------------------------
function UI:Refresh()
  if not self.frame then return end
  self.chips:SetText(chipsText())
  for name, b in pairs(self.tabBtns) do b:SetSelected(name == self.tab) end
  local bj = CS:Table()
  local busy = self.spinning ~= nil or bj.state == "play"
  for _, b in ipairs(self.betBtns) do
    b:SetSelected(b.amount == self.bet)
    b:SetEnabled(not busy)
  end
  self.refillBtn:SetShown(CS:CanRefill() and not busy)
  self.slots:SetShown(self.tab == "Slots")
  self.bjFrame:SetShown(self.tab == "Blackjack")
  -- the Goblins tab (UI/Goblins.lua) has no bet
  local goblins = self.tab == "Goblins"
  FI.GoblinsUI:Build(self.frame)
  for _, b in ipairs(self.betBtns) do b:SetShown(not goblins) end
  self.betLabel:SetShown(not goblins)
  if goblins then self.refillBtn:Hide() end
  FI.GoblinsUI:Show(goblins)
  self.mode = self.mode or "Solo"
  for name, b in pairs(self.modeBtns) do b:SetSelected(name == self.mode) end
  self.solo:SetShown(self.mode == "Solo")
  self.tableView:SetShown(self.mode == "Table")
  self.modeBtns.Table:SetEnabled(bj.state ~= "play")
  self:RefreshTable()
  local gobSpin = FI.GoblinsUI.spin ~= nil
  self.tabBtns.Slots:SetEnabled(bj.state ~= "play" and not gobSpin)
  self.tabBtns.Blackjack:SetEnabled(not self.spinning and not gobSpin)
  self.tabBtns.Goblins:SetEnabled(bj.state ~= "play" and not self.spinning)
  self.spinBtn:SetEnabled(not self.spinning and CS:Chips() >= self.bet)

  -- the table
  local playing = bj.state == "play"
  for i, f in ipairs(self.dealerCards) do
    local c = bj.dealer[i]
    if c then setCard(f, c, playing and i == 2) else f:Hide() end
  end
  for i, f in ipairs(self.playerCards) do
    local c = bj.player[i]
    if c then setCard(f, c) else f:Hide() end
  end
  if #bj.player > 0 then
    local pt = CS.Total(bj.player)
    local shown = playing and { bj.dealer[1] } or bj.dealer
    self.dealerLabel:SetText(("Dealer: %d%s"):format(CS.Total(shown), playing and " + ?" or ""))
    self.playerLabel:SetText(("You: %d  ·  bet %s"):format(pt, FI.Number(bj.bet)))
  else
    self.dealerLabel:SetText("Dealer")
    self.playerLabel:SetText("You")
  end
  if bj.state == "done" then
    local net = (bj.paid or 0) - bj.bet
    local col = net > 0 and "66c761" or net < 0 and "ff6060" or "c8c8c8"
    self.bjResult:SetText(("|cff%s%s%s|r"):format(col, bj.result,
      net ~= 0 and ("  (%s%s)"):format(net > 0 and "+" or "-", FI.Number(math.abs(net))) or ""))
  elseif playing then
    self.bjResult:SetText("Hit, stand or double?")
  else
    self.bjResult:SetText("Dealer stands on 17 · blackjack pays 3:2")
  end
  self.bjBtns.Deal:SetEnabled(not playing and CS:Chips() >= self.bet)
  self.bjBtns.Hit:SetEnabled(playing)
  self.bjBtns.Stand:SetEnabled(playing)
  self.bjBtns.Double:SetEnabled(CS:CanDouble())
end

-- ---------------------------------------------------------------------------
-- The public table
-- ---------------------------------------------------------------------------
local CHANNEL, PREFIX = "GoonCasino", "GoonCasino"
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
local outbox = {}
local function flush()
  local id = channelId()
  if not id or not (CI and CI.SendAddonMessage) then return end
  while #outbox > 0 do
    local m = table.remove(outbox, 1)
    pcall(CI.SendAddonMessage, m[1], m[2], "CHANNEL", tostring(id))
  end
end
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
  if first then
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
    wipe(outbox)
    if LeaveChannelByName then pcall(LeaveChannelByName, CHANNEL) end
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
  if mode == "Table" then self:JoinTable() else self:LeaveTable() end
  self:Refresh()
end

function UI:JoinTable()
  if self.table then return end
  Channel.Join("table", PREFIX)
  local me = UnitName and UnitName("player") or "You"
  self.table = FI.CasinoTable.New(me, send)
  self.table.onChange = function() UI:RefreshTable() end
  self.table.onSettle = function(result, net)
    if result == "Blackjack!" then sound("UI_EPICLOOT_TOAST") elseif net > 0 then sound("LOOT_WINDOW_COIN_SOUND") end
  end
  -- the channel takes a moment to join: say hello once it has
  Channel.WhenReady(function() if self.table then self.table:Open() end end)
end

function UI:LeaveTable()
  if not self.table then return end
  self.table:Close()
  flush()
  self.table = nil
  Channel.Leave("table")
end

FI:On("CHAT_MSG_ADDON", function(_, prefix, text, channel, sender)
  if prefix ~= PREFIX or channel ~= "CHANNEL" or not UI.table then return end
  UI.table:OnMessage(sender, text)
end)

local function cardText(cards, hideSecond)
  local t = {}
  for i, c in ipairs(cards or {}) do
    if hideSecond and i == 2 then t[i] = "?" else t[i] = CS.RANKS[c.r] end
  end
  return table.concat(t, " ")
end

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

function UI:RefreshTable()
  if not self.frame or self.mode ~= "Table" then return end
  self.chips:SetText(chipsText())
  local t = self.table
  if not t then return end
  local now = t:Now()
  local left = t.deadline and math.max(0, math.ceil(t.deadline - now)) or 0
  -- the dealer
  local playing = t.phase == "play"
  for i, f in ipairs(self.tDealerCards) do
    local c = t.dealer[i]
    if c then setCard(f, c) elseif playing and i == 2 and t.dealer[1] then setCard(f, nil, true) else f:Hide() end
  end
  self.tDealerLabel:SetText(#t.dealer > 0 and ("Dealer: %d%s"):format(CS.Total(t.dealer), playing and " + ?" or "")
    or ("Dealer" .. (t.host and ("  ·  hosted by " .. (t.hosting and "you" or t.host)) or "")))
  -- the seats
  for i, l in ipairs(self.tSeats) do
    local s = t.seats[i]
    if s then
      local me = s.name == t.me
      local turn = t.turn == s.name and playing
      local hand = s.cards and ("%s = %d"):format(cardText(s.cards), CS.Total(s.cards)) or ""
      local res = s.result and (("  ·  %s"):format(s.result)) or ""
      l:SetText(("%s%s%s|r  %s  %s%s"):format(turn and "|c" .. FI.hex.gold .. "> " or "  ", me and "|cff66c761" or "|cffe6e0d1",
        me and (s.name .. " (you)") or s.name, s.bet and ("bet " .. FI.Number(s.bet)) or "", hand, res))
      l:Show()
    else
      l:Hide()
    end
  end
  -- what's happening
  local status
  if t.phase == "finding" then status = "Looking for the table..."
  elseif t.phase == "betting" then status = ("Place your bets: %ds"):format(left)
  elseif playing and t.turn == t.me then status = ("Your turn: hit, stand or double (%ds)"):format(left)
  elseif playing and t.turn then status = ("%s's turn (%ds)"):format(t.turn, left)
  elseif t.phase == "done" then status = ("Next hand in %ds"):format(left)
  else status = "Waiting for players..." end
  self.tStatus:SetText(status)
  self.tLog:SetText(table.concat(t.log or {}, "\n"))
  local mine = t:MySeat()
  self.tBtns.Bet:SetEnabled(t.phase == "betting" and mine and not mine.bet and CS:Chips() >= self.bet or false)
  self.tBtns.Bet:SetLabel("Bet " .. FI.Number(self.bet))
  local myTurn = playing and t.turn == t.me
  self.tBtns.Hit:SetEnabled(myTurn)
  self.tBtns.Stand:SetEnabled(myTurn)
  self.tBtns.Double:SetEnabled(t:CanDouble())
  for _, b in ipairs(self.betBtns) do b:SetEnabled(t.phase ~= "play" and not (mine and mine.bet)) end
end

function UI:Show(byFlight)
  self:Build()
  self.byFlight = byFlight or nil
  self.frame:Show()
  self:Refresh()
end

function UI:Hide()
  if not self.frame then return end
  FI.GoblinsUI:Closed()
  if self.spinning then
    -- landing mid-spin: the reels stop where they were going to (the chips are already paid)
    stopSound(self.spinning.loop)
    self.spinning = nil
    self.pendingWin = nil
  end
  CS:Finish()
  if self.table then self:LeaveTable(); self.mode = "Solo" end
  self.byFlight = nil
  self.frame:Hide()
end

-- ---------------------------------------------------------------------------
-- Flights
-- ---------------------------------------------------------------------------
local function onTaxi() return UnitOnTaxi and UnitOnTaxi("player") end

local watcher = CreateFrame("Frame")
watcher:Hide()
local since = 0
watcher:SetScript("OnUpdate", function(self, elapsed)
  since = since + elapsed
  if since < 1 then return end
  since = 0
  if not onTaxi() then
    self:Hide()
    UI.flying = nil
    if UI.banner then UI.banner:Hide() end
    if UI.byFlight then
      UI:Hide()
      FI:Print("Landed with %s Goon Chips.", FI.Number(CS:Chips()))
    end
  end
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
    icon:SetTexture(FI:ItemIcon(CS.SYMBOLS[1].id))
    icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    b.icon = icon
    local title = W.Text(b, 13, C.gold)
    title:SetPoint("TOPLEFT", icon, "TOPRIGHT", 8, 1)
    title:SetText("Flight Path Casino")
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
  b.icon:SetTexture(FI:ItemIcon(CS.SYMBOLS[1].id))
  b.sub:SetText(("Slots & Blackjack · %s chips"):format(FI.Number(CS:Chips())))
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
  if rest == "goblins" or rest == "goblins preview" or rest == "preview" then return FI.GoblinsUI:Preview() end
  if self.frame and self.frame:IsShown() then return self:Hide() end
  self:Show(false)
end
