-- Goonberg Terminal: Goon Slots, the Flight Path Casino's slot machine. Five reels,
-- three rows, nine lines. Play chips only: no gold, nothing to buy with money.
--
-- Your bet covers all nine lines; a line pays left to right for 3, 4 or 5 of a kind,
-- in multiples of the bet per line (bet / 9). On top of that:
--   Goblin Wild (reels 2-4)  stands in for any symbol on a line except Black Lotus
--   Gold coins (scatter)     3/4/5 anywhere pay 2x/5x/20x the bet and start 8/12/20
--                            free spins at the same bet, every win doubled (more coins
--                            in the free spins add more)
--   Lockboxes (reels 1,3,5)  all three: pick 3 of 9 lockboxes for 2x-25x the bet each
--   Goon Jackpot             1% of every bet goes into the pot (it starts at 5,000);
--                            five Black Lotus on a line wins all of it. The pot is
--                            shared: everyone with the casino open on your realm adds
--                            to the same one (SL.Net, below)
-- Worked out exactly (tools/tests/test_slots.lua checks it against a long run): about
-- 95% of bets come back from the reels, plus the 1% that goes to the pot.
--
-- Everything a spin pays (free spins, lockboxes, the pot) is worked out and paid the
-- moment you spin, so landing mid-spin can't lose it; the window then plays it out.
---@type string, GoonbergTerminal
local _, FI = ...
local CS = FI.Casino
---@class GT.Slots
local SL = {}
FI.Slots = SL

SL.ROWS, SL.REELS = 3, 5
SL.JACKPOT_SEED = 5000
SL.JACKPOT_SHARE = 0.01

-- id: an item whose icon the symbol shows (or icon: a texture)
SL.LOTUS, SL.WILD, SL.COIN, SL.BOX = 1, 7, 8, 9
SL.SYMBOLS = {
  { id = 13468, name = "Black Lotus",  pays = { [3] = 25, [4] = 100 } }, -- 5: the jackpot
  { id = 12360, name = "Arcanite Bar", pays = { [3] = 15, [4] = 60, [5] = 250 } },
  { id = 14047, name = "Runecloth",    pays = { [3] = 12, [4] = 40, [5] = 150 } },
  { id = 10620, name = "Thorium Ore",  pays = { [3] = 9,  [4] = 25, [5] = 100 } },
  { id = 2589,  name = "Linen Cloth",  pays = { [3] = 5,  [4] = 15, [5] = 60 } },
  { id = 2770,  name = "Copper Ore",   pays = { [3] = 4,  [4] = 10, [5] = 40 } },
  -- (the three specials get a coloured tile and a word on the reels: tag, tint)
  { id = 10646, name = "Goblin Wild",  wild = true, tag = "WILD", tint = { 1.00, 0.70, 0.10 } },
  { icon = "Interface\\Icons\\INV_Misc_Coin_01", name = "Gold Coin", scatter = true, tag = "FREE", tint = { 0.20, 0.85, 0.30 } },
  { id = 4632,  name = "Lockbox",      bonus = true, tag = "BONUS", tint = { 0.70, 0.35, 1.00 } },
}
SL.COIN_PAYS = { [3] = 2, [4] = 5, [5] = 20 }   -- times the whole bet
SL.COIN_SPINS = { [3] = 8, [4] = 12, [5] = 20 }
SL.FREE_MULT = 2
SL.BOX_PRIZES = { 2, 3, 3, 4, 5, 6, 8, 12, 25 } -- times the whole bet, 9 lockboxes
SL.BOX_PICKS = 3
SL.MAX_FREE = 200 -- (a free-spin run ends here, however many coins come)

-- The reel strips, top to bottom (each reel stops at a random place on its strip and
-- shows three in a row). No two Lotus, Arcanite, Wilds, coins or lockboxes within two
-- places of each other, so a reel never shows two coins or two lockboxes.
SL.STRIPS = {
  { 2, 6, 5, 5, 5, 9, 2, 6, 4, 6, 5, 3, 3, 1, 3, 8, 4, 4, 6, 6, 4, 5, 6, 1 },
  { 8, 6, 4, 4, 5, 3, 6, 7, 2, 5, 4, 6, 6, 1, 4, 7, 6, 5, 5, 3, 5, 6, 2, 3, 1 },
  { 5, 5, 3, 7, 1, 6, 4, 9, 4, 3, 6, 5, 2, 1, 8, 7, 2, 6, 5, 4, 6, 3, 4, 5, 6, 6 },
  { 4, 2, 5, 8, 3, 3, 2, 6, 4, 6, 4, 6, 1, 3, 7, 1, 5, 6, 7, 6, 5, 4, 5, 6, 5 },
  { 3, 9, 4, 6, 4, 1, 6, 8, 5, 3, 4, 2, 5, 5, 5, 1, 4, 6, 3, 6, 6, 6, 2, 5 },
}

-- The nine lines: the row (1 top, 3 bottom) on each reel
SL.LINES = {
  { 2, 2, 2, 2, 2 },
  { 1, 1, 1, 1, 1 },
  { 3, 3, 3, 3, 3 },
  { 1, 2, 3, 2, 1 },
  { 3, 2, 1, 2, 3 },
  { 1, 1, 2, 3, 3 },
  { 3, 3, 2, 1, 1 },
  { 2, 1, 1, 1, 2 },
  { 2, 3, 3, 3, 2 },
}

function SL.Icon(sym)
  local s = SL.SYMBOLS[sym]
  if not s then return 134400 end
  return s.icon or FI:ItemIcon(s.id)
end

local function data()
  local d = CS:Data()
  d.slots = d.slots or {}
  return d.slots
end
SL.Data = data

-- ---------------------------------------------------------------------------
-- The shared Goon Jackpot. There's no server, so the pot is added up by everyone's
-- game: each player counts what their own bets have put in since the pot was last won
-- (an "epoch": when, and who won it), and tells the casino channel. The pot is the
-- seed plus everyone's shares. A share is believed from the player themself, or from
-- two others who agree (as with goblin counts), and never faster than bets could add
-- it. A win starts a new epoch, which everyone moves to.
-- Saved per market (realm, ruleset and faction): d.slots.shared[market]
-- ---------------------------------------------------------------------------
SL.MAX_SHARE_RATE = 6      -- chips a second a player's share can grow by (max bet 500 x 1% a spin, a spin a second at most)
SL.SHARE_GRACE = 600       -- seconds' worth more for a first report (clocks differ), once
SL.FIRST_SHARE = 20000     -- the most a player's first report can say, on a pot never won (no start time)
SL.MAX_PLAYERS = 300       -- shares kept per epoch
SL.MAX_HEARD = 1000        -- names anyone has reported, kept per epoch (agreed or not)

local function baseName(n) return (tostring(n or ""):match("^[^%s%-]+")) or "" end
local function me() return baseName(UnitName and UnitName("player") or "Me") end

local function jp()
  local d = data()
  d.shared = d.shared or {}
  local key = FI.realmKey or "?"
  local j = d.shared[key]
  if not j then
    -- (the pot a test build kept on its own before it was shared becomes your share)
    j = { t = 0, w = "", own = {}, heard = {} }
    if d.pot and d.pot > SL.JACKPOT_SEED then j.own[me()] = d.pot - SL.JACKPOT_SEED end
    d.pot = nil
    d.shared[key] = j
  end
  return j
end
SL.Jackpot = jp

local agreed = CS.Agreed

---Every player's share this epoch: { [name] = chips }
function SL:Shares()
  local j = jp()
  local out = {}
  for who, n in pairs(j.own) do out[who] = n end
  for who, r in pairs(j.heard) do
    local n = agreed(r)
    if n and n > (out[who] or 0) then out[who] = n end
  end
  return out
end

function SL:Pot()
  local total = SL.JACKPOT_SEED
  for _, n in pairs(self:Shares()) do total = total + n end
  return math.floor(total)
end

-- The most a player's share can be by now. The first we believe of them: what bets could
-- have added since the pot began (and some grace for clocks), or FIRST_SHARE on a pot
-- never won. After that: only what bets could add since then (j.at[who] = { share, when }
-- first believed: the grace isn't given again, so repeating a made-up share gains nothing).
local function maxShare(j, who, now)
  j.at = j.at or {}
  local first = j.at[who]
  if first then return first[1] + SL.MAX_SHARE_RATE * math.max(0, now - first[2]) end
  if j.t > 0 then return SL.MAX_SHARE_RATE * (math.max(0, now - j.t) + SL.SHARE_GRACE) end
  return SL.FIRST_SHARE
end
local function believed(j, who, n, now)
  j.at = j.at or {}
  j.at[who] = j.at[who] or { n, now }
end

-- the players with a share: their own word, or two reports that agree (a name only one
-- player mentions doesn't take a place)
local function players(j)
  local n = 0
  for _ in pairs(j.own) do n = n + 1 end
  for who, r in pairs(j.heard) do if not j.own[who] and agreed(r) then n = n + 1 end end
  return n
end

---A share as its player says it. true if the pot changed.
function SL:NoteShare(who, n, now)
  local j = jp()
  if type(n) ~= "number" or n < 0 or n ~= n or who == "" then return false end
  now = now or time()
  n = math.min(n, maxShare(j, who, now))
  if (j.own[who] or 0) >= n then return false end
  if not j.own[who] and players(j) >= SL.MAX_PLAYERS then return false end
  j.own[who] = n
  believed(j, who, n, now)
  return true
end

---Another player's share as `reporter` says it. true if the pot changed.
function SL:NoteHeard(who, n, reporter, now)
  local j = jp()
  if type(n) ~= "number" or n <= 0 or n ~= n or who == "" or who == me() or reporter == who then return false end
  now = now or time()
  n = math.min(n, maxShare(j, who, now))
  local r = j.heard[who]
  if not r then
    local names = 0
    for _ in pairs(j.heard) do names = names + 1 end
    if names >= SL.MAX_HEARD then return false end
    r = {}
    j.heard[who] = r
  end
  local before = self:Pot()
  local count = 0
  for _ in pairs(r) do count = count + 1 end
  if not r[reporter] and count >= 8 then return false end
  local was, old = agreed(r), r[reporter]
  r[reporter] = math.max(old or 0, n)
  local ok = agreed(r)
  -- (a name newly agreed on needs a free place)
  if ok and not was and not j.own[who] and players(j) > SL.MAX_PLAYERS then
    r[reporter] = old
    return false
  end
  if ok then believed(j, who, math.max(ok, j.own[who] or 0), now) end
  return self:Pot() ~= before
end

-- epochs in order: when it began, then the winner's name
local function newer(t, w, j) return t > j.t or (t == j.t and w > j.w) end

---Move to a newer epoch (the pot was won). false if it isn't newer, or from the future.
function SL:NewEpoch(t, w, now)
  local j = jp()
  now = now or time()
  if type(t) ~= "number" or t ~= math.floor(t) or t > now + 300 or type(w) ~= "string" or #w > 30
    or w:find("[^%w]") or not newer(t, w, j) then return false end
  j.t, j.w, j.own, j.heard, j.at = t, w, {}, {}, {}
  return true
end

-- your own bets add to your share
local function addMine(chips)
  local j = jp()
  local m = me()
  j.own[m] = (j.own[m] or 0) + chips
end

---Where each reel stops: { stop1..stop5 } -> grid[reel][row] = symbol
function SL.Grid(stops)
  local g = {}
  for r = 1, SL.REELS do
    local strip = SL.STRIPS[r]
    g[r] = {}
    for row = 1, SL.ROWS do
      g[r][row] = strip[(stops[r] + row - 2) % #strip + 1]
    end
  end
  return g
end

local function randomStops(rand)
  local stops = {}
  for r = 1, SL.REELS do stops[r] = rand(#SL.STRIPS[r]) end
  return stops
end

---What a grid pays, in multiples of the whole bet (the jackpot apart).
---Returns { lines = { {line, sym, count, mult} }, lineMult, coins, coinMult, boxes, jackpot }
function SL.Evaluate(g)
  local out = { lines = {}, lineMult = 0, coins = 0, boxes = 0, jackpot = false }
  for li, rows in ipairs(SL.LINES) do
    local first = g[1][rows[1]]
    local s = SL.SYMBOLS[first]
    if s and s.pays then
      local n = 1
      for r = 2, SL.REELS do
        local x = g[r][rows[r]]
        if x == first or (SL.SYMBOLS[x].wild and first ~= SL.LOTUS) then n = n + 1 else break end
      end
      if first == SL.LOTUS and n == SL.REELS then
        out.jackpot = true
        out.lines[#out.lines + 1] = { line = li, sym = first, count = n, mult = 0, jackpot = true }
      elseif n >= 3 and s.pays[n] then
        local mult = s.pays[n] / #SL.LINES
        out.lines[#out.lines + 1] = { line = li, sym = first, count = n, mult = mult }
        out.lineMult = out.lineMult + mult
      end
    end
  end
  for r = 1, SL.REELS do
    for row = 1, SL.ROWS do
      local s = SL.SYMBOLS[g[r][row]]
      if s.scatter then out.coins = out.coins + 1 end
      if s.bonus then out.boxes = out.boxes + 1 end
    end
  end
  out.coinMult = SL.COIN_PAYS[out.coins] or 0
  return out
end

-- one round of the reels: the grid, what it shows and pays (chips, before the pot)
local function round(bet, rand, free)
  local stops = randomStops(rand)
  local g = SL.Grid(stops)
  local ev = SL.Evaluate(g)
  local mult = (ev.lineMult + ev.coinMult) * (free and SL.FREE_MULT or 1)
  return { stops = stops, grid = g, eval = ev, win = math.floor(bet * mult + 0.5) }
end

---Shuffle the 9 lockbox prizes; the first BOX_PICKS are what the picks get (the boxes
---are dealt at random, so whichever three you click, you get three random prizes).
function SL.Boxes(rand)
  local p = {}
  for i, v in ipairs(SL.BOX_PRIZES) do p[i] = v end
  for i = #p, 2, -1 do local j = rand(i); p[i], p[j] = p[j], p[i] end
  return p
end

-- For testing in a developer's build only (UI/Casino.lua: /goon casino test ...): the
-- reels are spun again until they show what's asked for. Never used in play.
SL.FORCE = {
  free = function(r) return r.eval.coins >= 3 end,
  box = function(r) return r.eval.boxes >= 3 end,
  wild = function(r)
    for _, w in ipairs(r.eval.lines) do
      for c = 2, w.count do if r.grid[c][SL.LINES[w.line][c]] == SL.WILD then return true end end
    end
  end,
  jackpot = function(r) return r.eval.jackpot end,
}

---Spin. Takes the bet, works out everything it leads to and pays it all now.
---Returns nil if the bet can't be covered, else
---{ bet, base = round, free = { rounds }, box = { prizes, win }, jackpot = chips, back }
---(rand: for tests; math.random by default)
function SL:Spin(bet, rand, force)
  rand = rand or math.random
  if not CS:Take(bet) then return nil end
  local d = data()
  addMine(bet * SL.JACKPOT_SHARE)
  local cd = CS:Data()
  cd.spins = (cd.spins or 0) + 1
  local res = { bet = bet, free = {}, back = 0 }
  local function jackpot(r)
    if not r.eval.jackpot then return end
    local pot = SL:Pot()
    r.jackpot = pot
    r.win = r.win + pot
    -- a new pot, as of now, won by you: the channel hears it (SL.onWon)
    local t = math.max(time(), jp().t + 1)
    SL:NewEpoch(t, me())
    d.jackpots = (d.jackpots or 0) + 1
    if SL.onWon then SL.onWon(t, pot) end
  end
  local base = round(bet, rand, false)
  local want = force and SL.FORCE[force]
  if want then
    for _ = 1, 2000000 do
      if want(base) then break end
      base = round(bet, rand, false)
    end
  end
  jackpot(base)
  res.base = base
  local total = base.win
  -- lockboxes: on the reels you paid for, not in free spins
  if base.eval.boxes >= 3 then
    local prizes = SL.Boxes(rand)
    local mult = 0
    for i = 1, SL.BOX_PICKS do mult = mult + prizes[i] end
    res.box = { prizes = prizes, win = bet * mult }
    total = total + res.box.win
  end
  -- free spins, played out now (the window shows them one by one)
  local left = SL.COIN_SPINS[base.eval.coins] or 0
  res.freeAwarded = left
  while left > 0 and #res.free < SL.MAX_FREE do
    left = left - 1
    local r = round(bet, rand, true)
    jackpot(r)
    local more = SL.COIN_SPINS[r.eval.coins] or 0
    r.more = more
    left = left + more
    res.free[#res.free + 1] = r
    total = total + r.win
  end
  res.back = total
  if total > 0 then CS:Pay(total, bet) end
  d.biggest = math.max(d.biggest or 0, total)
  return res
end

-- ---------------------------------------------------------------------------
-- The jackpot on the casino channel (UI/Slots.lua joins it while the casino is open)
--   JQ                       what's the pot? (one player answers with JS)
--   JC:<t>:<w>:<share>       my share this epoch (epoch: when it began, who won)
--   JS:<t>:<w>:<n>=<s>,...   the shares I know of (others': a report)
--   JW:<t>:<chips>           I won the pot (chips); the new epoch is <t>, me
-- An object (New), like the goblin market, so tests can run several against each other.
-- ---------------------------------------------------------------------------
---@class GT.SlotsNet
local NET = {}
NET.__index = NET
SL.Net = NET
NET.SEND_EVERY = 15        -- seconds between telling the channel your share
NET.SPAM = 30              -- messages from one player in 10 seconds

function NET.New(myName, send, clock, now)
  local n = setmetatable({}, NET)
  n.me, n.send = baseName(myName), send
  n.clock = clock or GetTime
  n.now = now or time
  n.counts = {}
  n.votes, n.voteCount = {}, 0 -- newer pots others say they're on: who says so
  n.sentAt, n.sentShare = -math.huge, -1
  return n
end

local function epochOf(f1, f2) return tonumber(f1), f2 or "" end

function NET:Open()
  self.open = true
  self.send("JQ")
  self:SendShare(true)
end
function NET:Close() self.open = false end

function NET:SendShare(force)
  local j = jp()
  local mine = math.floor(j.own[self.me] or 0)
  if not force and mine == self.sentShare then return end
  self.sentShare, self.sentAt = mine, self.clock()
  self.send(("JC:%d:%s:%d"):format(j.t, j.w, mine))
end

-- the shares we believe, in messages that fit
function NET:StateMessages()
  local j = jp()
  local head = ("JS:%d:%s:"):format(j.t, j.w)
  local out, cur, list = {}, head, {}
  for who, n in pairs(SL:Shares()) do
    if n >= 1 then list[#list + 1] = who .. "=" .. math.floor(n) end
  end
  table.sort(list)
  for _, e in ipairs(list) do
    if #cur + #e + 1 > 240 then out[#out + 1] = cur; cur = head end
    cur = cur == head and (cur .. e) or (cur .. "," .. e)
  end
  if cur ~= head or #out == 0 then out[#out + 1] = cur end
  return out
end

function NET:Tick()
  local now = self.clock()
  if self.answerAt and now >= self.answerAt then
    local skip = self.answered
    self.answerAt, self.answered = nil, nil
    if not skip then
      local msgs = self:StateMessages()
      for i = 1, math.min(#msgs, 6) do self.send(msgs[i]) end
    end
  end
  if now - self.sentAt >= NET.SEND_EVERY then self:SendShare() end
end

-- A message about epoch (t, w): move to it if it's newer, and say whether it's ours now.
-- Someone's on a newer pot: we missed its win (we weren't in the casino). The winner's
-- own word moves us; anyone else's needs a second player on it too, so one player can't
-- empty the pot for everyone by naming a pot nobody won.
local function sameEpoch(self, t, w, from)
  local j = jp()
  if t == j.t and w == j.w then return true end
  if not t or not newer(t, w, j) then return false end
  if w ~= from then
    local key = t .. ":" .. w
    local v = self.votes[key]
    if not v then
      if next(self.votes) and self.voteCount >= 20 then self.votes, self.voteCount = {}, 0 end
      v = {}
      self.votes[key], self.voteCount = v, self.voteCount + 1
    end
    v[from] = true
    local n = 0
    for _ in pairs(v) do n = n + 1 end
    if n < 2 then return false end
  end
  if SL:NewEpoch(t, w, self.now()) then
    self.votes, self.voteCount = {}, 0
    if self.onChange then self.onChange() end
    return true
  end
  return false
end

function NET:OnMessage(from, text)
  from = baseName(from)
  if from == self.me or from == "" or #from > 30 or type(text) ~= "string" or #text > 255 then return end
  local now = self.clock()
  local c = self.counts[from]
  if not c or now - c.t > 10 then c = { t = now, n = 0 }; self.counts[from] = c end
  c.n = c.n + 1
  if c.n > NET.SPAM then return end
  local kind, rest = text:match("^(%u%u):?(.*)$")
  if not kind then return end
  local f = {}
  for part in (rest .. ":"):gmatch("([^:]*):") do f[#f + 1] = part end
  local changed = false

  if kind == "JQ" then
    if not self.open then return end
    self.answerAt = now + 0.5 + math.random() * 2.5
    self.answered = false
    self.asker = from
    -- (their share comes with their question, as a JC)
    return
  elseif kind == "JC" then
    local t, w = epochOf(f[1], f[2])
    local share = tonumber(f[3])
    if not t or not share then return end
    if sameEpoch(self, t, w, from) then changed = SL:NoteShare(from, share, self.now()) end
  elseif kind == "JS" then
    if self.answerAt and from ~= self.asker then self.answered = true end
    local t, w = epochOf(f[1], f[2])
    if not t or not sameEpoch(self, t, w, from) then return end
    local n = 0
    for who, cnt in (f[3] or ""):gmatch("([^,=]+)=(%d+)") do
      n = n + 1
      if n > 40 then break end
      who = baseName(who)
      local up
      if who == from then up = SL:NoteShare(who, tonumber(cnt), self.now())
      else up = SL:NoteHeard(who, tonumber(cnt), from, self.now()) end
      changed = changed or up
    end
  elseif kind == "JW" then
    local t, chips = tonumber(f[1]), tonumber(f[2])
    if not t or not chips or chips < 0 then return end
    if SL:NewEpoch(t, from, self.now()) then
      changed = true
      if self.onWon then self.onWon(from, math.floor(chips)) end
    end
  end
  if changed and self.onChange then self.onChange() end
end

---You won: tell the channel (the epoch is already new: Slots' spin made it)
function NET:Won(t, chips)
  self.send(("JW:%d:%d"):format(t, math.floor(chips)))
  self.sentShare = -1
end
