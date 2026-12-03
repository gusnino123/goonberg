-- Goonberg Terminal: the Flight Path Casino. Goon Slots and Blackjack to pass a flight,
-- played for Goon Chips: play money only. Chips can't be bought, sold or traded, and
-- no gold is ever involved. The window opens when you take a flight path and folds
-- away when you land (UI/Casino.lua); /goon casino opens it any time.
---@type string, GoonbergTerminal
local _, FI = ...
---@class GT.Casino
local CS = {}
FI.Casino = CS

CS.START = 1000          -- chips you start with, and a refill tops you back up to
CS.BETS = { 10, 50, 100, 500 }

-- ---------------------------------------------------------------------------
-- Chips
-- ---------------------------------------------------------------------------
function CS:Data()
  local db = FI.db
  db.casino = db.casino or { chips = self.START, best = 0, spins = 0, hands = 0 }
  return db.casino
end

function CS:Chips() return self:Data().chips end

-- Broke (under the smallest bet)? Reset to the starting chips, as often as it takes.
function CS:CanRefill()
  return self:Data().chips < self.BETS[1]
end

function CS:Refill()
  if not self:CanRefill() then return false end
  local d = self:Data()
  d.chips, d.resets = self.START, (d.resets or 0) + 1
  return true
end

local function take(bet)
  local d = CS:Data()
  if type(bet) ~= "number" or bet <= 0 or bet > d.chips then return false end
  d.chips = d.chips - bet
  return true
end

CS.Take = function(_, bet) return take(bet) end

local function pay(amount, bet)
  local d = CS:Data()
  d.chips = d.chips + amount
  local won = amount - (bet or 0)
  if won > (d.best or 0) then d.best = won end
end

CS.Pay = function(_, amount, bet) return pay(amount, bet) end

-- ---------------------------------------------------------------------------
-- Goon Slots: three reels of AH icons. Pays the bet times the multiplier (bet
-- included). About 98% of bets come back over time: it's for fun.
-- ---------------------------------------------------------------------------
CS.SYMBOLS = {
  { id = 13468, name = "Black Lotus",  weight = 1, three = 400 },
  { id = 12360, name = "Arcanite Bar", weight = 2, three = 100 },
  { id = 14047, name = "Runecloth",    weight = 3, three = 50 },
  { id = 10620, name = "Thorium Ore",  weight = 4, three = 20 },
  { id = 2589,  name = "Linen Cloth",  weight = 5, three = 12 },
  { id = 2770,  name = "Copper Ore",   weight = 6, three = 9 },
}
CS.TWO_LOTUS, CS.ONE_LOTUS = 10, 1
local WEIGHT = 0
for _, s in ipairs(CS.SYMBOLS) do WEIGHT = WEIGHT + s.weight end

local function roll()
  local r = math.random(WEIGHT)
  for i, s in ipairs(CS.SYMBOLS) do
    r = r - s.weight
    if r <= 0 then return i end
  end
  return #CS.SYMBOLS
end

-- The multiplier for three symbol indexes, and what it's for
function CS.SlotsPays(a, b, c)
  if a == b and b == c then return CS.SYMBOLS[a].three, "Three " .. CS.SYMBOLS[a].name end
  local lotus = (a == 1 and 1 or 0) + (b == 1 and 1 or 0) + (c == 1 and 1 or 0)
  if lotus == 2 then return CS.TWO_LOTUS, "Two Black Lotus" end
  if lotus == 1 then return CS.ONE_LOTUS, "A Black Lotus: bet back" end
  return 0, nil
end

---A spin. Returns the reels { a, b, c }, the chips paid back and what for; nil if
---the bet can't be covered.
function CS:Spin(bet)
  if not take(bet) then return nil end
  local reels = { roll(), roll(), roll() }
  local mult, why = CS.SlotsPays(reels[1], reels[2], reels[3])
  local back = math.floor(bet * mult)
  if back > 0 then pay(back, bet) end
  local d = self:Data()
  d.spins = (d.spins or 0) + 1
  return reels, back, why
end

-- ---------------------------------------------------------------------------
-- Blackjack: a 6-deck shoe, the dealer stands on soft 17, blackjack pays 3:2, double
-- on your first two cards. No splitting (a flight is short).
-- ---------------------------------------------------------------------------
CS.RANKS = { "A", "2", "3", "4", "5", "6", "7", "8", "9", "10", "J", "Q", "K" }
CS.SUITS = { "s", "h", "d", "c" }
CS.DECKS = 6

local function newShoe()
  local shoe = {}
  for _ = 1, CS.DECKS do
    for s = 1, 4 do for r = 1, 13 do shoe[#shoe + 1] = { r = r, s = s } end end
  end
  for i = #shoe, 2, -1 do
    local j = math.random(i)
    shoe[i], shoe[j] = shoe[j], shoe[i]
  end
  return shoe
end

local function draw(bj)
  -- a fresh shoe when three quarters are dealt (between hands only, see Deal)
  local c = table.remove(bj.shoe)
  if not c then bj.shoe = newShoe(); c = table.remove(bj.shoe) end
  return c
end

---The best total for some cards, and whether it's soft (an ace counted as 11)
function CS.Total(cards)
  local total, aces = 0, 0
  for _, c in ipairs(cards) do
    if c.r == 1 then aces = aces + 1; total = total + 1
    elseif c.r >= 10 then total = total + 10
    else total = total + c.r end
  end
  if aces > 0 and total + 10 <= 21 then return total + 10, true end
  return total, false
end

local function blackjack(cards) return #cards == 2 and CS.Total(cards) == 21 end

-- The table: CS.bj, { shoe, bet, player = {cards}, dealer = {cards}, state, result, paid }
-- state: "bet" (between hands), "play" (your turn), "done"
function CS:Table()
  local bj = self.bj
  if not bj then
    bj = { shoe = newShoe(), state = "bet", player = {}, dealer = {} }
    self.bj = bj
  end
  return bj
end

local function settle(bj)
  local p, pBJ = CS.Total(bj.player), blackjack(bj.player)
  local d, dBJ = CS.Total(bj.dealer), blackjack(bj.dealer)
  local back, result
  if p > 21 then back, result = 0, "Bust"
  elseif pBJ and not dBJ then
    back, result = math.floor(bj.bet * 2.5), "Blackjack!"
  elseif dBJ and not pBJ then back, result = 0, "Dealer blackjack"
  elseif d > 21 then back, result = bj.bet * 2, "Dealer busts: you win"
  elseif p > d then back, result = bj.bet * 2, "You win"
  elseif p < d then back, result = 0, "Dealer wins"
  else back, result = bj.bet, "Push: bet back" end
  if back > 0 then pay(back, bj.bet) end
  bj.state, bj.result, bj.paid = "done", result, back
  local data = CS:Data()
  data.hands = (data.hands or 0) + 1
  return result, back
end

local function dealerPlays(bj)
  -- only when you're still in it (not bust)
  if CS.Total(bj.player) <= 21 then
    while CS.Total(bj.dealer) < 17 do bj.dealer[#bj.dealer + 1] = draw(bj) end -- (stands on every 17)
  end
  return settle(bj)
end

---Deal a hand for `bet`. false if a hand is on or the bet can't be covered.
function CS:Deal(bet)
  local bj = self:Table()
  if bj.state == "play" then return false end
  if not take(bet) then return false end
  if #bj.shoe < 52 * CS.DECKS / 4 then bj.shoe = newShoe() end
  bj.bet, bj.result, bj.paid = bet, nil, nil
  bj.player = { draw(bj), draw(bj) }
  bj.dealer = { draw(bj), draw(bj) }
  bj.state = "play"
  -- a blackjack on either side ends it at once
  if blackjack(bj.player) or blackjack(bj.dealer) then settle(bj) end
  return true
end

function CS:Hit()
  local bj = self:Table()
  if bj.state ~= "play" then return end
  bj.player[#bj.player + 1] = draw(bj)
  local t = CS.Total(bj.player)
  if t > 21 then settle(bj) elseif t == 21 then dealerPlays(bj) end
end

function CS:Stand()
  local bj = self:Table()
  if bj.state ~= "play" then return end
  dealerPlays(bj)
end

function CS:CanDouble()
  local bj = self:Table()
  return bj.state == "play" and #bj.player == 2 and self:Chips() >= bj.bet
end

function CS:Double()
  local bj = self:Table()
  if not self:CanDouble() or not take(bj.bet) then return end
  bj.bet = bj.bet * 2
  bj.player[#bj.player + 1] = draw(bj)
  dealerPlays(bj)
end

-- Landing mid-hand: you stand on what you have
function CS:Finish()
  local bj = self.bj
  if bj and bj.state == "play" then dealerPlays(bj) end
end
