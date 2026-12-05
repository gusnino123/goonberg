-- Goonberg Terminal: multiplayer Blackjack for the Flight Path Casino. Tables for
-- everyone with Goonberg, over a chat channel the casino joins only while you're in the
-- lobby or at a table (UI/Casino.lua does the channel). Any player can host a table; up
-- to 5 seats each, and the lobby lists every table going. The host's game deals the
-- cards and runs the clock; everyone keeps their own Goon Chips (play money) and settles
-- their own hand from the cards everyone sees.
--
-- Splitting (0.63): the host says it can in its BT message (a 4th field, "s1", that
-- older versions don't read), so Split is only offered at a host that knows it. A split
-- goes out as SP; CD and TU carry which hand they're for as an extra field when a
-- player has more than one. Older versions keep playing and settling their own hand;
-- they just see a split seat's cards as one long hand.
--
-- A table here is an object: Table.New(me, send, now) and t:OnMessage(from, text),
-- t:Tick(), so several can be run against each other in a test. So is the lobby:
-- Table.Lobby(me, send, now).
---@type string, GoonbergTerminal
local _, FI = ...
local CS = FI.Casino
---@class GT.CasinoTable
local TB = {}
TB.__index = TB
FI.CasinoTable = TB

TB.SEATS = 5
TB.BET_SECS, TB.TURN_SECS, TB.PAUSE_SECS = 15, 20, 5
TB.JOIN_SECS = 6         -- a host that hasn't seated you in this long didn't hear you
TB.AD_SECS = 8           -- a host tells the lobby about its table this often
TB.HOST_QUIET = 30       -- a host not heard from in this long has gone
TB.LOBBY_STALE = 25      -- the lobby drops a table not heard from in this long
TB.MAX_LEN = 240
TB.SPAM = 40             -- messages from one player in 10 seconds before they're ignored
TB.IDLE_ROUNDS = 5       -- a player who sits out this many hands in a row gives up the seat
TB.ALL_IN_SECS = 1.5     -- once everyone sitting has bet, the cards come this soon
-- Reactions anyone sitting can show on their seat ("EM:host:n"; older versions ignore it).
-- A fixed few, not free text: the table is strangers.
TB.EMOTES = { "GG", "Nice!", "Ouch!", "Come on!" }
TB.EMOTE_SECS = 3        -- how long one shows
TB.EMOTE_GAP = 1.5       -- the soonest the same player's next one counts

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

-- the character's name without its realm ("Lou-Bert" and "Lou Bert" are Lou of Bert)
local function short(name) return (tostring(name or ""):match("^[^%s%-]+")) or "" end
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
  self.seats = {}          -- { name, bet, hands, hand, done }, in seat order
                           --   hands: { cards, doubled, split, aces, done, action }; hand: the one in play
  self.dealer = {}
  self.phase = "off"       -- off, joining, idle, betting, play, done
  self.round = 0
  self.turn, self.deadline = nil, nil
  self.heard, self.counts = {}, {}
  self.mine = nil          -- what your own hands cost, for settling: { round, bet }
  self.splits = false      -- the host deals splits (see the top)
  self.log = nil
  self.nextAd = nil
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
-- what the lobby shows of a table: its phase and who's sitting there
local function advertise(self)
  if not self.hosting then return end
  self.nextAd = self:Now() + TB.AD_SECS
  self.send(("AD:%s:%s"):format(self.phase, names(self.seats)))
end

-- your own table: you deal
function TB:Host()
  if self.phase ~= "off" then return end
  self.hosting, self.host = true, self.me
  self.splits = true
  self.phase = "idle"
  self.seats = { { name = self.me } }
  self:Note("You're hosting a table. Others can join from the lobby.")
  self:StartBetting()
  advertise(self)
end

-- sit down at someone's table (from the lobby)
function TB:Join(host)
  host = short(host)
  if self.phase ~= "off" or not validName(host) or host == self.me then return end
  self.host, self.lastHost = host, self:Now()
  self.phase = "joining"
  self.joinUntil = self:Now() + TB.JOIN_SECS
  self.send("JN:" .. host)
  changed(self)
end

-- the table's gone (closed, full, its host went quiet): back to the lobby
-- What comes back when the table goes before the dealer played: every chip on a hand
-- that's still alive, none on a hand that's already bust (that bet was lost when the
-- card came, whatever happens to the table after).
local function refundable(self, mine)
  if self.phase ~= "play" then return mine.bet end
  local s = self:MySeat()
  if not s or not s.hands then return mine.bet end
  local back, staked = 0, 0
  for _, h in ipairs(s.hands) do
    local stake = TB.Stake(s, h)
    staked = staked + stake
    if CS.Total(h.cards) <= 21 then back = back + stake end
  end
  -- chips put down for a double or split the host never dealt
  return math.max(0, back + mine.bet - staked)
end

local function gone(self, why)
  local mine = self.mine
  if mine and self.phase ~= "done" then
    local back = refundable(self, mine)
    if back > 0 then CS:Pay(back, mine.bet); why = why .. " Your bet came back." end
  end
  self:Reset()
  if self.onGone then self.onGone(why) end
  changed(self)
end

function TB:Close()
  if self.phase == "off" then return end
  if self.hosting then self.send("CL")
  elseif self.host then self.send("LV:" .. self.host) end
  -- a hand you leave mid-round is lost, like walking away from a real table
  self:Reset()
  changed(self)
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
  for _, s in ipairs(self.seats) do s.bet, s.hands, s.hand, s.done = nil, nil, nil, nil end
  self.deadline = self:Now() + TB.BET_SECS
  -- (a host sitting alone has no one to tell: an idle table was a message every 15
  -- seconds on top of its adverts; whoever sits down gets the next round's)
  if #self.seats > 1 then
    self.send(("BT:%d:%d:%s:s1"):format(self.round, TB.BET_SECS, names(self.seats)))
  end
  changed(self)
end

local function blackjack(cards) return #cards == 2 and CS.Total(cards) == 21 end
-- a blackjack dealt in the first two cards (one made after a split is just 21)
local function natural(h) return not h.split and blackjack(h.cards) end
local settleMine -- (below)

---A seat's hand being played (or the last one played)
function TB.Hand(s)
  return s and s.hands and s.hands[s.hand or 1]
end
local cur = TB.Hand

---What a hand has riding on it: the seat's bet, twice that once it doubled
function TB.Stake(s, h) return (s.bet or 0) * (h.doubled and 2 or 1) end

-- What each player did, for the window to show on their seat (everyone works it out
-- from the same messages)
local function mark(h, action)
  h.action = action
  h.actedAt = GetTime and GetTime() or 0
end
local function afterCard(h, move)
  local t = CS.Total(h.cards)
  if t > 21 then mark(h, "Bust")
  elseif t == 21 then mark(h, "21")
  else mark(h, move == "double" and "Double" or "Hit") end
end
-- a hand that ended without a card: they stood
local function turnOver(self, name)
  local h = name and cur(self:Seat(name))
  if h and CS.Total(h.cards) < 21 and h.action ~= "Double" and not h.aces then mark(h, "Stand") end
end

-- split hand i of a seat: the second card starts a new hand to its right, and each gets
-- one of `cards`. Split aces are done with their one card.
local function splitHand(s, i, cards)
  local h = s.hands[i]
  local aces = h.cards[1].r == 1
  local other = { cards = { h.cards[2], cards[2] }, split = true, aces = aces or nil }
  h.cards, h.split, h.aces = { h.cards[1], cards[1] }, true, aces or nil
  table.insert(s.hands, i + 1, other)
  for _, x in ipairs({ h, other }) do
    if aces or CS.Total(x.cards) >= 21 then x.done = true end
    mark(x, CS.Total(x.cards) == 21 and "21" or "Split")
  end
end

---How a hand did against the dealer's, for any seat: kind ("bj", "win", "push",
---"lose", "bust") and what it made or lost on its bet (doubled when it doubled).
---`split`: the hand came from a split (a 21 in two cards then isn't a blackjack).
---@return string kind, integer net
function TB.Outcome(cards, dealer, bet, doubled, split)
  bet = (bet or 0) * (doubled and 2 or 1)
  local p, pBJ = CS.Total(cards), not split and blackjack(cards)
  local d, dBJ = CS.Total(dealer), blackjack(dealer)
  if p > 21 then return "bust", -bet end
  if pBJ and not dBJ then return "bj", math.floor(bet * 1.5) end
  if dBJ and not pBJ then return "lose", -bet end
  if d > 21 or p > d then return "win", bet end
  if p < d then return "lose", -bet end
  return "push", 0
end

---The dealer's cards anyone may see: while hands are being played, only the first
---(the host holds the second one too, face down). The second value: a card is hidden.
function TB:DealerShown()
  if self.phase == "play" and #self.dealer > 0 then return { self.dealer[1] }, true end
  return self.dealer, false
end

-- whose turn it is, and which of their hands ("TU:round:name:secs:hand")
local function sendTurn(self, s)
  self.turn = s.name
  self.deadline = self:Now() + TB.TURN_SECS
  self.send(("TU:%d:%s:%d:%d"):format(self.round, s.name, TB.TURN_SECS, s.hand or 1))
end

local function nextTurn(self)
  for _, s in ipairs(self.seats) do
    if s.hands and not s.done then
      for i, h in ipairs(s.hands) do
        if not h.done then s.hand = i; break end
      end
      return sendTurn(self, s)
    end
  end
  -- everyone's done: the dealer plays (only if someone is still in it)
  self.turn = nil
  local anyIn = false
  for _, s in ipairs(self.seats) do
    for _, h in ipairs(s.hands or {}) do
      if CS.Total(h.cards) <= 21 and not natural(h) then anyIn = true end
    end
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

-- host: a player who's sat out IDLE_ROUNDS hands in a row (gone quiet, crashed, AFK)
-- gives up the seat, so ghosts don't fill the table
local function freeIdleSeats(self)
  local freed = {}
  for i = #self.seats, 1, -1 do
    local s = self.seats[i]
    if s.name ~= self.me then
      s.idle = s.bet and 0 or (s.idle or 0) + 1
      if s.idle >= TB.IDLE_ROUNDS then
        table.remove(self.seats, i)
        freed[#freed + 1] = s.name
      end
    end
  end
  if #freed > 0 then
    self.send("ST:" .. names(self.seats))
    -- (0.64 doesn't notice a seat list without it: "full" sends it back to the lobby)
    for _, n in ipairs(freed) do self.send("NO:" .. n) end
    self:Note(table.concat(freed, ", ") .. (" sat out %d hands: seat freed."):format(TB.IDLE_ROUNDS))
    advertise(self)
  end
end

-- host: everyone sitting has bet, so there's no need to wait out the clock
local function allIn(self)
  if self.phase ~= "betting" then return end
  for _, s in ipairs(self.seats) do if not s.bet then return end end
  self.deadline = math.min(self.deadline or 0, self:Now() + TB.ALL_IN_SECS)
end

local function deal(self)
  freeIdleSeats(self)
  local playing = {}
  for _, s in ipairs(self.seats) do if s.bet then playing[#playing + 1] = s end end
  if #playing == 0 then
    -- nobody bet: open betting again (the host's table idles until someone does)
    return self:StartBetting()
  end
  self.dealer = { draw(self), draw(self) }
  local parts = {}
  for _, s in ipairs(playing) do
    local h = { cards = { draw(self), draw(self) } }
    s.hands, s.hand = { h }, 1
    s.done = blackjack(h.cards) or nil
    h.done = s.done
    if s.done then mark(h, "Blackjack!") end
    parts[#parts + 1] = s.name .. "=" .. encodeAll(h.cards)
  end
  self.phase = "play"
  -- the dealer's second card stays hidden until the end, unless it's a blackjack
  local dealerBJ = blackjack(self.dealer)
  self.send(("DL:%d:%s:%s"):format(self.round, encode(self.dealer[1]), table.concat(parts, ",")))
  if dealerBJ then
    for _, s in ipairs(playing) do
      s.done = true
      for _, h in ipairs(s.hands) do h.done = true end
    end
  end
  nextTurn(self)
end

-- host: a player's move, on the hand they're playing
local function act(self, name, move)
  if self.phase ~= "play" or self.turn ~= name then return end
  local s = self:Seat(name)
  local h = cur(s)
  if not h then return end
  if move == "split" then
    -- (one the host can't deal is ignored: the player gets it back when the hand settles)
    if not CS.IsPair(h.cards) or h.aces or #s.hands >= CS.MAX_HANDS then return end
    local cards = { draw(self), draw(self) }
    self.send(("SP:%d:%s:%d:%s"):format(self.round, name, s.hand, encodeAll(cards)))
    splitHand(s, s.hand, cards)
  elseif move == "hit" or (move == "double" and #h.cards == 2) then
    local c = draw(self)
    h.cards[#h.cards + 1] = c
    -- (which hand only once there's more than one: an unsplit hand's CD reads as before)
    local which = #s.hands > 1 and (":" .. s.hand) or ""
    local x = move == "double" and ":x" or (which ~= "" and ":" or "")
    self.send(("CD:%d:%s:%s%s%s"):format(self.round, name, encode(c), x, which))
    if move == "double" then h.doubled, h.done = true, true end
    afterCard(h, move)
    if CS.Total(h.cards) >= 21 then h.done = true end
  else -- stand (or a double that isn't allowed)
    h.done = true
    mark(h, "Stand")
  end
  -- on to their next hand, or the next player
  if h.done then
    for i, x in ipairs(s.hands) do
      if not x.done then s.hand = i; return sendTurn(self, s) end
    end
    s.done = true
    return nextTurn(self)
  end
  sendTurn(self, s)
end

function TB:Tick()
  local now = self:Now()
  if self.phase == "joining" and now >= self.joinUntil then
    return gone(self, (self.host or "The host") .. " didn't answer: the table may have closed.")
  end
  if self.host and not self.hosting and self.lastHost and now - self.lastHost > TB.HOST_QUIET then
    return gone(self, self.host .. " has gone: the table closed.")
  end
  if self.hosting and self.nextAd and now >= self.nextAd then advertise(self) end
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
  -- base: the bet you put down, which your own game settles by (not what the host says)
  self.mine = { round = self.round, bet = amount, base = amount }
  self:MySeat().bet = amount
  if self.hosting then
    self.send(("BS:%d:%s:%d"):format(self.round, self.me, amount))
    allIn(self)
  else
    self.send(("BE:%s:%d:%d"):format(self.host, self.round, amount))
  end
  changed(self)
  return true
end

---Show reaction n on your seat, for everyone at the table
function TB:Emote(n)
  local s = self:MySeat()
  local now = self:Now()
  if not s or not TB.EMOTES[n] or self.phase == "joining" then return false end
  if s.emote and now - s.emote.at < TB.EMOTE_GAP then return false end
  s.emote = { n = n, at = now }
  self.send(("EM:%s:%d"):format(self.hosting and self.me or self.host, n))
  changed(self)
  return true
end

function TB:Move(move)
  if self.phase ~= "play" or self.turn ~= self.me then return false end
  local s = self:MySeat()
  -- a double or a split puts the bet down again
  if move == "double" or move == "split" then
    if move == "double" and not self:CanDouble() then return false end
    if move == "split" and not self:CanSplit() then return false end
    if not CS:Take(s.bet) then return false end
    self.mine.bet = self.mine.bet + s.bet
  end
  if self.hosting then act(self, self.me, move) else self.send(("AC:%s:%d:%s"):format(self.host, self.round, move)) end
  changed(self)
  return true
end

function TB:CanDouble()
  local s = self:MySeat()
  local h = cur(s)
  return self.phase == "play" and self.turn == self.me and h and not h.done and #h.cards == 2
    and s.bet and self.mine and CS:Chips() >= s.bet or false
end

function TB:CanSplit()
  local s = self:MySeat()
  local h = cur(s)
  return self.splits and self.phase == "play" and self.turn == self.me and h and not h.done
    and CS.IsPair(h.cards) and not h.aces and #s.hands < CS.MAX_HANDS
    and s.bet and self.mine and CS:Chips() >= s.bet or false
end

-- your hands against the dealer's, once the dealer has played
function settleMine(self)
  local s = self:MySeat()
  local mine = self.mine
  self.mine = nil
  if not s or not s.hands or not mine or mine.round ~= self.round then return end
  local back, staked, nets, result = 0, 0, {}, nil
  for i, h in ipairs(s.hands) do
    local stake = TB.Stake(s, h)
    local paid, r = CS.HandResult(h.cards, self.dealer, stake, h.split)
    back, staked = back + paid, staked + stake
    nets[i], result = paid - stake, r
  end
  -- chips put down for a double or split the host never dealt come back
  back = math.max(0, back + mine.bet - staked)
  if #s.hands > 1 then result = CS.HandsSummary(nets) end
  if back > 0 then CS:Pay(back, mine.bet) end
  local net = back - mine.bet
  if self.onSettle then self.onSettle(result, net) end
  self:Note(("%s (%s%s)"):format(result, net >= 0 and "+" or "-", FI.Number(math.abs(net))))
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

  -- a reaction from someone at your table
  if kind == "EM" then
    local s, n = self:Seat(from), tonumber(f[2])
    if f[1] == (self.hosting and self.me or self.host) and s and TB.EMOTES[n]
      and (not s.emote or now - s.emote.at >= TB.EMOTE_GAP) then
      s.emote = { n = n, at = now }
      changed(self)
    end
    return
  end

  -- the lobby asking which tables are going
  if kind == "HI" then
    -- (at most every 2 seconds, however many are asking)
    if self.hosting and (not self.nextAd or self.nextAd - now < TB.AD_SECS - 2) then advertise(self) end
    return
  end

  -- the host's side: players joining, betting, moving, leaving (each names the host it's
  -- for: other tables share the channel)
  if self.hosting then
    if f[1] ~= self.me then return end
    table.remove(f, 1)
    if kind == "JN" then
      if not self:Seat(from) and #self.seats < TB.SEATS then
        self.seats[#self.seats + 1] = { name = from }
        self.send("ST:" .. names(self.seats))
        -- betting's open: they can bet in this hand, not wait for the next
        if self.phase == "betting" and self.deadline then
          -- (time for them to bet, even if the clock was about to run out)
          self.deadline = math.max(self.deadline, now + TB.BET_SECS - 5)
          self.send(("BN:%d:%d:%s"):format(self.round, math.max(1, math.floor(self.deadline - now + 0.5)), names(self.seats)))
        end
        self:Note(from .. " sat down.")
        advertise(self)
      elseif not self:Seat(from) then
        self.send("NO:" .. from) -- full
      else
        self.send("ST:" .. names(self.seats)) -- (they missed it the first time)
      end
    elseif kind == "LV" then
      local s, i = self:Seat(from)
      if s then
        table.remove(self.seats, i)
        self.send("ST:" .. names(self.seats))
        self:Note(from .. " left.")
        if self.turn == from then nextTurn(self) end
        advertise(self)
      end
    elseif kind == "BE" then
      local s, amount = self:Seat(from), tonumber(f[2])
      if s and self.phase == "betting" and tonumber(f[1]) == self.round and not s.bet
        and amount and amount >= CS.BETS[1] and amount <= CS.BETS[#CS.BETS] and amount == math.floor(amount) then
        s.bet = amount
        self.send(("BS:%d:%s:%d"):format(self.round, from, amount))
        allIn(self)
        changed(self)
      end
    elseif kind == "AC" then
      local move = f[2]
      if tonumber(f[1]) == self.round and (move == "hit" or move == "stand" or move == "double" or move == "split") then act(self, from, move) end
    end
    changed(self)
    return
  end

  -- a player's side: only your host's word counts
  if from ~= self.host then return end
  self.lastHost = now
  if kind == "ST" or kind == "AD" then
    local list = kind == "ST" and f[1] or f[2]
    setSeats(self, list)
    if kind == "ST" and self.phase ~= "joining" and not self:MySeat() then
      return gone(self, ("You sat out %d hands at %s's table: the seat went back."):format(TB.IDLE_ROUNDS, from))
    end
    if self.phase == "joining" then
      if self:MySeat() then
        self.phase = "idle"
        self:Note(("Sat down at %s's table. You're in from the next hand."):format(from))
      elseif #self.seats >= TB.SEATS then
        return gone(self, from .. "'s table is full.")
      end
    end
  elseif kind == "NO" then
    if short(f[1]) == self.me then return gone(self, from .. "'s table is full.") end
  elseif kind == "CL" then
    return gone(self, from .. " closed the table.")
  elseif self.phase == "joining" then
    return -- (not seated yet)
  elseif kind == "BN" then
    -- betting's open now (you just sat down): bet in this hand
    local round = tonumber(f[1])
    if not round or self.phase ~= "idle" then return end
    self.round, self.phase, self.dealer = round, "betting", {}
    self.splits = true
    setSeats(self, f[3])
    self.deadline = now + (tonumber(f[2]) or TB.BET_SECS)
  elseif kind == "BT" then
    local round = tonumber(f[1])
    if not round then return end
    -- a bet the host never dealt (it missed it) comes back
    if self.mine and self.mine.round ~= round then CS:Pay(self.mine.bet, self.mine.bet); self.mine = nil end
    self.round, self.phase, self.dealer = round, "betting", {}
    self.splits = f[4] == "s1"
    setSeats(self, f[3])
    for _, s in ipairs(self.seats) do s.bet, s.hands, s.hand, s.done = nil, nil, nil, nil end
    self.deadline = now + (tonumber(f[2]) or TB.BET_SECS)
  elseif kind == "BS" then
    local s = tonumber(f[1]) == self.round and self:Seat(f[2])
    if s then
      -- your own seat keeps the bet you put down: settling goes by it, and a host that
      -- reported another amount could otherwise set what you win or lose
      if s.name == self.me and self.mine and self.mine.round == self.round then s.bet = self.mine.base
      else s.bet = tonumber(f[3]) end
    end
  elseif kind == "DL" then
    if tonumber(f[1]) ~= self.round then return end
    local up = decode(f[2])
    if not up then return end
    self.dealer = { up }
    for entry in (f[3] or ""):gmatch("[^,]+") do
      local n, cs = entry:match("^(.-)=(.+)$")
      local s, cards = n and self:Seat(n), decodeAll(cs)
      if s and cards and #cards == 2 then
        s.hands, s.hand = { { cards = cards } }, 1
        if blackjack(cards) then mark(s.hands[1], "Blackjack!") end
      end
    end
    -- you bet but weren't dealt in (the host missed it): your bet comes back
    local me = self:MySeat()
    if self.mine and (not me or not me.hands) then CS:Pay(self.mine.bet, self.mine.bet); self.mine = nil end
    self.phase = "play"
  elseif kind == "TU" then
    if tonumber(f[1]) ~= self.round then return end
    local s, hand = self:Seat(f[2]), tonumber(f[4]) or 1
    -- the hand before ended without a card: a stand (theirs, or another player's)
    if self.turn and (self.turn ~= f[2] or (s and s.hand ~= hand)) then turnOver(self, self.turn) end
    self.turn = f[2]
    if s and s.hands and s.hands[hand] then s.hand = hand end
    self.deadline = now + (tonumber(f[3]) or TB.TURN_SECS)
  elseif kind == "CD" then
    local s, c = tonumber(f[1]) == self.round and self:Seat(f[2]), decode(f[3])
    local h = s and s.hands and s.hands[tonumber(f[5]) or s.hand or 1]
    if h and c and #h.cards < 12 then
      h.cards[#h.cards + 1] = c
      if f[4] == "x" then h.doubled = true end
      afterCard(h, f[4] == "x" and "double" or "hit")
    end
  elseif kind == "SP" then
    local s, i, cards = tonumber(f[1]) == self.round and self:Seat(f[2]), tonumber(f[3]), decodeAll(f[4])
    local h = s and s.hands and i and s.hands[i]
    if h and cards and #cards == 2 and CS.IsPair(h.cards) and #s.hands < CS.MAX_HANDS then
      splitHand(s, i, cards)
    end
  elseif kind == "DR" then
    if tonumber(f[1]) ~= self.round then return end
    local cards = decodeAll(f[2])
    if not cards or #cards < 2 then return end
    -- (the up card is the one already on the table: the window doesn't deal it again)
    local up = self.dealer[1]
    if up and up.r == cards[1].r and up.s == cards[1].s then cards[1] = up end
    turnOver(self, self.turn)
    self.dealer, self.turn, self.phase = cards, nil, "done"
    settleMine(self)
  end
  changed(self)
end

-- ---------------------------------------------------------------------------
-- The lobby: every table going, from the hosts' AD messages
-- ---------------------------------------------------------------------------
local LB = {}
LB.__index = LB
TB.LobbyClass = LB

function TB.Lobby(me, send, now)
  local l = setmetatable({}, LB)
  l.me, l.send, l.clock = short(me), send, now or GetTime
  l.tables = {} -- host -> { host, phase, seats = { names }, heard }
  return l
end

function LB:Now() return self.clock() end

-- ask the hosts to say so (they also do every few seconds anyway)
function LB:Query()
  self.asked = self:Now()
  self.send("HI")
end

function LB:OnMessage(from, text)
  from = short(from)
  if from == self.me or not validName(from) or type(text) ~= "string" or #text > TB.MAX_LEN then return end
  local kind, rest = text:match("^(%u%u):?(.*)$")
  if kind == "AD" then
    local phase, list = rest:match("^(%a+):(.*)$")
    if not phase then return end
    local seats = {}
    for n in list:gmatch("[^,]+") do if validName(n) and #seats < TB.SEATS then seats[#seats + 1] = n end end
    if #seats == 0 then self.tables[from] = nil; return self:Changed() end
    self.tables[from] = { host = from, phase = phase, seats = seats, heard = self:Now() }
    self:Changed()
  elseif kind == "CL" and self.tables[from] then
    self.tables[from] = nil
    self:Changed()
  end
end

function LB:Changed() if self.onChange then self.onChange(self) end end

function LB:Tick()
  local now, any = self:Now(), false
  for host, t in pairs(self.tables) do
    if now - t.heard > TB.LOBBY_STALE then self.tables[host] = nil; any = true end
  end
  if any then self:Changed() end
end

-- the tables, ones with a free seat first, then by host
function LB:List()
  local out = {}
  for _, t in pairs(self.tables) do out[#out + 1] = t end
  table.sort(out, function(a, b)
    local fa, fb = #a.seats < TB.SEATS, #b.seats < TB.SEATS
    if fa ~= fb then return fa end
    return a.host < b.host
  end)
  return out
end
