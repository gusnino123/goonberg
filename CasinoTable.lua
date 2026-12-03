-- Goonberg Terminal: multiplayer Blackjack for the Flight Path Casino. One public table
-- for everyone with Goonberg, over a chat channel the casino joins only while you sit
-- at it (UI/Casino.lua does the channel). Up to 5 seats. The first player there hosts:
-- the host's game deals the cards and runs the clock; everyone keeps their own Goon
-- Chips (play money) and settles their own hand from the cards everyone sees.
--
-- A table here is an object: Table.New(me, send, now) and t:OnMessage(from, text),
-- t:Tick(), so several can be run against each other in a test.
---@type string, GoonbergTerminal
local _, FI = ...
local CS = FI.Casino
---@class GT.CasinoTable
local TB = {}
TB.__index = TB
FI.CasinoTable = TB

TB.SEATS = 5
TB.BET_SECS, TB.TURN_SECS, TB.PAUSE_SECS = 15, 20, 5
TB.FIND_SECS = 2         -- listen this long for a host before hosting yourself
TB.HOST_QUIET = 45       -- a host not heard from in this long has gone
TB.MAX_LEN = 240
TB.SPAM = 40             -- messages from one player in 10 seconds before they're ignored

-- cards travel as two letters: rank 1-13 as 1-9,a,b,c,d and the suit
local RANK_CH = "123456789abcd"
local function encode(c) return RANK_CH:sub(c.r, c.r) .. CS.SUITS[c.s] end
local SUIT_OF = { s = 1, h = 2, d = 3, c = 4 }
local function decode(s)
  if type(s) ~= "string" or #s ~= 2 then return nil end
  local r = RANK_CH:find(s:sub(1, 1), 1, true)
  local su = SUIT_OF[s:sub(2, 2)]
  return r and su and { r = r, s = su } or nil
end
local function decodeAll(s)
  local out = {}
  if type(s) ~= "string" or #s % 2 ~= 0 or #s > 24 then return nil end
  for i = 1, #s, 2 do
    local c = decode(s:sub(i, i + 1))
    if not c then return nil end
    out[#out + 1] = c
  end
  return out
end
local function encodeAll(cards)
  local t = {}
  for i, c in ipairs(cards) do t[i] = encode(c) end
  return table.concat(t)
end
TB.encode, TB.decode, TB.decodeAll = encode, decode, decodeAll

local function short(name) return (tostring(name or ""):gsub("%-.*", "")) end
local function validName(n) return type(n) == "string" and #n >= 2 and #n <= 30 and not n:find("[:,=]") end

---@param me string    your character's name
---@param send fun(text: string)  broadcast to the table
---@param now fun(): number?      the clock (GetTime by default)
function TB.New(me, send, now)
  local t = setmetatable({}, TB)
  t.me, t.send, t.clock = short(me), send, now or GetTime
  t:Reset()
  return t
end

function TB:Now() return self.clock() end

function TB:Reset()
  self.host, self.hosting = nil, false
  self.seats = {}          -- { name, bet, cards, done, doubled }, in seat order
  self.dealer = {}
  self.phase = "off"       -- off, finding, idle, betting, play, done
  self.round = 0
  self.turn, self.deadline = nil, nil
  self.heard, self.counts = {}, {}
  self.mine = nil          -- what your own hand cost, for settling: { round, bet }
  self.log = nil
end

function TB:Seat(name)
  for i, s in ipairs(self.seats) do if s.name == name then return s, i end end
end

function TB:MySeat() return (self:Seat(self.me)) end

local function names(seats)
  local t = {}
  for i, s in ipairs(seats) do t[i] = s.name end
  return table.concat(t, ",")
end

-- what happened, for the window to show (the latest few lines)
function TB:Note(text)
  self.log = self.log or {}
  table.insert(self.log, text)
  if #self.log > 4 then table.remove(self.log, 1) end
  if self.onChange then self.onChange(self) end
end

local function changed(self) if self.onChange then self.onChange(self) end end

-- ---------------------------------------------------------------------------
-- Sitting down and getting up
-- ---------------------------------------------------------------------------
function TB:Open()
  if self.phase ~= "off" then return end
  self.phase = "finding"
  self.findUntil = self:Now() + TB.FIND_SECS
  self.send("HI")
  changed(self)
end

function TB:Close()
  if self.phase == "off" then return end
  if self.hosting then self.send("CL")
  elseif self.host then self.send("LV") end
  -- a hand you leave mid-round is lost, like walking away from a real table
  self:Reset()
  changed(self)
end

local function becomeHost(self)
  self.hosting, self.host = true, self.me
  self.phase = "idle"
  self.seats = { { name = self.me } }
  self.send("TB:idle:" .. self.me)
  self:Note("You're hosting the table. Waiting for players...")
  self:StartBetting()
end

-- ---------------------------------------------------------------------------
-- The host's side: the shoe, the clock
-- ---------------------------------------------------------------------------
local function draw(self)
  if not self.shoe or #self.shoe < 15 then
    local shoe = {}
    for _ = 1, CS.DECKS do for s = 1, 4 do for r = 1, 13 do shoe[#shoe + 1] = { r = r, s = s } end end end
    for i = #shoe, 2, -1 do local j = math.random(i); shoe[i], shoe[j] = shoe[j], shoe[i] end
    self.shoe = shoe
  end
  return table.remove(self.shoe)
end

function TB:StartBetting()
  if not self.hosting then return end
  self.round = self.round + 1
  self.phase = "betting"
  self.dealer = {}
  for _, s in ipairs(self.seats) do s.bet, s.cards, s.done, s.doubled = nil, nil, nil, nil end
  self.deadline = self:Now() + TB.BET_SECS
  self.send(("BT:%d:%d:%s"):format(self.round, TB.BET_SECS, names(self.seats)))
  changed(self)
end

local function blackjack(cards) return #cards == 2 and CS.Total(cards) == 21 end
local settleMine -- (below)

local function nextTurn(self)
  for _, s in ipairs(self.seats) do
    if s.cards and not s.done then
      self.turn = s.name
      self.deadline = self:Now() + TB.TURN_SECS
      self.send(("TU:%d:%s:%d"):format(self.round, s.name, TB.TURN_SECS))
      return
    end
  end
  -- everyone's done: the dealer plays (only if someone is still in it)
  self.turn = nil
  local anyIn = false
  for _, s in ipairs(self.seats) do
    if s.cards and CS.Total(s.cards) <= 21 and not blackjack(s.cards) then anyIn = true end
  end
  if anyIn then
    while CS.Total(self.dealer) < 17 do self.dealer[#self.dealer + 1] = draw(self) end
  end
  self.phase = "done"
  self.deadline = self:Now() + TB.PAUSE_SECS
  self.send(("DR:%d:%s"):format(self.round, encodeAll(self.dealer)))
  settleMine(self) -- (the host's own hand)
  changed(self)
end

local function deal(self)
  local playing = {}
  for _, s in ipairs(self.seats) do if s.bet then playing[#playing + 1] = s end end
  if #playing == 0 then
    -- nobody bet: open betting again (the host's table idles until someone does)
    return self:StartBetting()
  end
  self.dealer = { draw(self), draw(self) }
  local parts = {}
  for _, s in ipairs(playing) do
    s.cards = { draw(self), draw(self) }
    s.done = blackjack(s.cards) or nil
    parts[#parts + 1] = s.name .. "=" .. encodeAll(s.cards)
  end
  self.phase = "play"
  -- the dealer's second card stays hidden until the end, unless it's a blackjack
  local dealerBJ = blackjack(self.dealer)
  self.send(("DL:%d:%s:%s"):format(self.round, encode(self.dealer[1]), table.concat(parts, ",")))
  if dealerBJ then
    for _, s in ipairs(playing) do s.done = true end
  end
  nextTurn(self)
end

-- host: a player's move
local function act(self, name, move)
  if self.phase ~= "play" or self.turn ~= name then return end
  local s = self:Seat(name)
  if not s or not s.cards then return end
  if move == "hit" or (move == "double" and #s.cards == 2) then
    local c = draw(self)
    s.cards[#s.cards + 1] = c
    self.send(("CD:%d:%s:%s%s"):format(self.round, name, encode(c), move == "double" and ":x" or ""))
    if move == "double" then s.doubled, s.done = true, true end
    if CS.Total(s.cards) >= 21 then s.done = true end
  else -- stand (or a double that isn't allowed)
    s.done = true
  end
  if s.done then nextTurn(self) else
    self.deadline = self:Now() + TB.TURN_SECS
    self.send(("TU:%d:%s:%d"):format(self.round, name, TB.TURN_SECS))
  end
end

function TB:Tick()
  local now = self:Now()
  if self.phase == "finding" and now >= self.findUntil then
    if not self.host then becomeHost(self) end
    return
  end
  if self.host and not self.hosting and self.lastHost and now - self.lastHost > TB.HOST_QUIET then
    self:Note(self.host .. " has gone: the table closed.")
    self:Reset()
    self:Open() -- look for (or become) a new host
    return
  end
  if not self.hosting or not self.deadline or now < self.deadline then return end
  if self.phase == "betting" then deal(self)
  elseif self.phase == "play" and self.turn then act(self, self.turn, "stand") -- out of time
  elseif self.phase == "done" then self:StartBetting() end
end

-- ---------------------------------------------------------------------------
-- Your side: bets and moves (the host handles its own straight away)
-- ---------------------------------------------------------------------------
function TB:Bet(amount)
  if self.phase ~= "betting" or not self:MySeat() or self:MySeat().bet then return false end
  if not CS:Take(amount) then return false end
  self.mine = { round = self.round, bet = amount }
  self:MySeat().bet = amount
  if self.hosting then
    self.send(("BS:%d:%s:%d"):format(self.round, self.me, amount))
  else
    self.send(("BE:%d:%d"):format(self.round, amount))
  end
  changed(self)
  return true
end

function TB:Move(move)
  if self.phase ~= "play" or self.turn ~= self.me then return false end
  local s = self:MySeat()
  if move == "double" then
    if not s or #s.cards ~= 2 or not self.mine or not CS:Take(self.mine.bet) then return false end
    self.mine.bet = self.mine.bet * 2
  end
  if self.hosting then act(self, self.me, move) else self.send(("AC:%d:%s"):format(self.round, move)) end
  changed(self)
  return true
end

function TB:CanDouble()
  local s = self:MySeat()
  return self.phase == "play" and self.turn == self.me and s and s.cards and #s.cards == 2
    and self.mine and CS:Chips() >= self.mine.bet or false
end

-- your hand against the dealer's, once the dealer has played
function settleMine(self)
  local s = self:MySeat()
  local mine = self.mine
  self.mine = nil
  if not s or not s.cards or not mine or mine.round ~= self.round then return end
  local p, pBJ = CS.Total(s.cards), blackjack(s.cards)
  local d, dBJ = CS.Total(self.dealer), blackjack(self.dealer)
  local back, result
  if p > 21 then back, result = 0, "Bust"
  elseif pBJ and not dBJ then
    back, result = math.floor(mine.bet * 2.5), "Blackjack!"
  elseif dBJ and not pBJ then back, result = 0, "Dealer blackjack"
  elseif d > 21 then back, result = mine.bet * 2, "Dealer busts: you win"
  elseif p > d then back, result = mine.bet * 2, "You win"
  elseif p < d then back, result = 0, "Dealer wins"
  else back, result = mine.bet, "Push: bet back" end
  if back > 0 then CS:Pay(back, mine.bet) end
  s.result, s.net = result, back - mine.bet
  if self.onSettle then self.onSettle(result, back - mine.bet) end
  self:Note(("%s (%s%s)"):format(result, back - mine.bet >= 0 and "+" or "-", FI.Number(math.abs(back - mine.bet))))
end

-- ---------------------------------------------------------------------------
-- Messages
-- ---------------------------------------------------------------------------
local function setSeats(self, list)
  local old = {}
  for _, s in ipairs(self.seats) do old[s.name] = s end
  local seats = {}
  for n in (list or ""):gmatch("[^,]+") do
    if validName(n) and #seats < TB.SEATS then seats[#seats + 1] = old[n] or { name = n } end
  end
  self.seats = seats
end

function TB:OnMessage(from, text)
  from = short(from)
  if from == self.me or not validName(from) or type(text) ~= "string" or #text > TB.MAX_LEN then return end
  if self.phase == "off" then return end
  -- a player flooding the table is ignored for a while
  local now = self:Now()
  local c = self.counts[from]
  if not c or now - c.t > 10 then c = { t = now, n = 0 }; self.counts[from] = c end
  c.n = c.n + 1
  if c.n > TB.SPAM then return end

  local kind, rest = text:match("^(%u%u):?(.*)$")
  if not kind then return end
  local f = {}
  for part in (rest .. ":"):gmatch("([^:]*):") do f[#f + 1] = part end

  -- anyone: looking for a table
  if kind == "HI" then
    if self.hosting then self.send(("TB:%s:%s"):format(self.phase, names(self.seats))) end
    return
  end

  -- the host's side: players joining, betting, moving, leaving
  if self.hosting then
    if kind == "JN" then
      if not self:Seat(from) and #self.seats < TB.SEATS then
        self.seats[#self.seats + 1] = { name = from }
        self.send("ST:" .. names(self.seats))
        self:Note(from .. " sat down.")
      end
    elseif kind == "LV" then
      local s, i = self:Seat(from)
      if s then
        table.remove(self.seats, i)
        self.send("ST:" .. names(self.seats))
        self:Note(from .. " left.")
        if self.turn == from then nextTurn(self) end
      end
    elseif kind == "BE" then
      local s, amount = self:Seat(from), tonumber(f[2])
      if s and self.phase == "betting" and tonumber(f[1]) == self.round and not s.bet
        and amount and amount >= CS.BETS[1] and amount <= CS.BETS[#CS.BETS] and amount == math.floor(amount) then
        s.bet = amount
        self.send(("BS:%d:%s:%d"):format(self.round, from, amount))
        changed(self)
      end
    elseif kind == "AC" then
      local move = f[2]
      if tonumber(f[1]) == self.round and (move == "hit" or move == "stand" or move == "double") then act(self, from, move) end
    elseif kind == "TB" and validName(from) and from < self.me then
      -- two hosts at once: the one whose name sorts first keeps the table
      local mine = self.mine
      if mine then CS:Pay(mine.bet, mine.bet) end
      self:Reset()
      self.phase = "finding"; self.findUntil = now + TB.FIND_SECS
      self.host, self.lastHost = from, now
      self.send("JN")
      self:Note(from .. " is hosting: joined their table.")
    end
    changed(self)
    return
  end

  -- a player's side: only the host's word counts
  if kind == "TB" then
    if self.phase == "finding" or self.host == from then
      self.host, self.lastHost = from, now
      if self.phase == "finding" then
        self.phase = "idle"
        setSeats(self, f[2])
        self.send("JN")
        self:Note(from .. " is hosting. Sitting down...")
      end
    end
    changed(self)
    return
  end
  if from ~= self.host then return end
  self.lastHost = now
  if kind == "ST" then
    setSeats(self, f[1])
  elseif kind == "CL" then
    self:Note(from .. " closed the table.")
    local mine = self.mine
    if mine then CS:Pay(mine.bet, mine.bet); self:Note("Your bet came back.") end
    self:Reset()
    self:Open()
    return
  elseif kind == "BT" then
    local round = tonumber(f[1])
    if not round then return end
    -- a bet the host never dealt (it missed it) comes back
    if self.mine and self.mine.round ~= round then CS:Pay(self.mine.bet, self.mine.bet); self.mine = nil end
    self.round, self.phase, self.dealer = round, "betting", {}
    setSeats(self, f[3])
    for _, s in ipairs(self.seats) do s.bet, s.cards, s.done, s.result, s.net = nil, nil, nil, nil, nil end
    self.deadline = now + (tonumber(f[2]) or TB.BET_SECS)
  elseif kind == "BS" then
    local s = tonumber(f[1]) == self.round and self:Seat(f[2])
    if s then s.bet = tonumber(f[3]) end
  elseif kind == "DL" then
    if tonumber(f[1]) ~= self.round then return end
    local up = decode(f[2])
    if not up then return end
    self.dealer = { up }
    for entry in (f[3] or ""):gmatch("[^,]+") do
      local n, cs = entry:match("^(.-)=(.+)$")
      local s, cards = n and self:Seat(n), decodeAll(cs)
      if s and cards and #cards == 2 then s.cards = cards end
    end
    -- you bet but weren't dealt in (the host missed it): your bet comes back
    local me = self:MySeat()
    if self.mine and (not me or not me.cards) then CS:Pay(self.mine.bet, self.mine.bet); self.mine = nil end
    self.phase = "play"
  elseif kind == "TU" then
    if tonumber(f[1]) ~= self.round then return end
    self.turn = f[2]
    self.deadline = now + (tonumber(f[3]) or TB.TURN_SECS)
  elseif kind == "CD" then
    local s, c = tonumber(f[1]) == self.round and self:Seat(f[2]), decode(f[3])
    if s and s.cards and c and #s.cards < 12 then
      s.cards[#s.cards + 1] = c
      if f[4] == "x" then s.doubled = true end
    end
  elseif kind == "DR" then
    if tonumber(f[1]) ~= self.round then return end
    local cards = decodeAll(f[2])
    if not cards or #cards < 2 then return end
    self.dealer, self.turn, self.phase = cards, nil, "done"
    settleMine(self)
  end
  changed(self)
end
