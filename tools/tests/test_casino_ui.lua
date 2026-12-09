-- The casino window's blackjack, with stand-in frames: cards are dealt from the shoe one
-- after another, the result and the win wait until the dealer's cards are down, and a
-- table's hands draw without errors.
local fi, env = dofile("tools/tests/addon.lua")
local now = 0
env.GetTime = function() return now end
local timers = {}
env.C_Timer = {
  After = function(secs, fn) timers[#timers + 1] = { at = now + secs, fn = fn } end,
  NewTicker = function() return { Cancel = function() end } end,
}
local function runTimers()
  local i = 1
  while i <= #timers do
    if timers[i].at <= now then table.remove(timers, i).fn() else i = i + 1 end
  end
end
env.GameTooltip = setmetatable({}, { __index = function() return function() end end })
env.GameTooltip_Hide = function() end
env.UIParent = {}
env.UnitName = function() return "Me" end
env.UnitOnTaxi = function() return true end
env.SOUNDKIT = {}
-- any frame: every method is a no-op returning another stand-in, except what's read back
local function stub()
  local o = { shown = true }
  return setmetatable(o, { __index = function(t, k)
    if k == "IsShown" or k == "IsVisible" then return function(self) return self.shown end end
    if k == "Show" then return function(self) self.shown = true end end
    if k == "Hide" then return function(self) self.shown = false end end
    if k == "SetShown" then return function(self, v) self.shown = not not v end end
    if k == "GetLeft" or k == "GetTop" or k == "GetWidth" or k == "GetHeight" then return function() return 100 end end
    if k == "SetEnabled" then return function(self, v) self.enabled = not not v end end
    if k == "GetFrameLevel" then return function() return 1 end end
    if k == "GetPoint" then return function() return "CENTER", nil, "CENTER", 0, 0 end end
    if k == "SetText" or k == "SetLabel" then return function(self, x) self.text = x end end
    if k == "GetText" then return function(self) return self.text end end
    if k == "SetPoint" then return function(self, _, a, b, c, d)
      -- (TOPLEFT, x, y) or (TOPLEFT, parent, TOPLEFT, x, y)
      if type(a) == "number" then self.x, self.y = a, b else self.x, self.y = c, d end
    end end
    if not k:match("^%u") then return nil end -- (fields: only what's been set)
    return function() return stub() end
  end })
end
env.CreateFrame = function() return stub() end
fi.colors = setmetatable({}, { __index = function() return { 1, 1, 1, 1 } end })
fi.hex = setmetatable({}, { __index = function() return "ffffffff" end })
fi.Widgets = setmetatable({}, { __index = function() return function() return stub() end end })
function fi:ItemIcon() return 1 end
fi.db, fi.settings, fi.realmKey = {}, {}, "US Normal - Horde"
fi.load("Casino")
fi.load("Slots")
fi.load("Goblins")
fi.load("CasinoTable")
fi.load("UI/Casino")
fi.SlotsUI = stub()
fi.SlotsUI.session = stub()
-- (Roulette has its own window parts: a stand-in with no ball rolling)
fi.RouletteUI = setmetatable({}, { __index = function(t, k)
  if k == "spin" then return nil end
  return function() return stub() end
end })
fi.GoblinsUI = setmetatable({ spin = nil }, { __index = function(t, k)
  if k == "spin" then return nil end
  return function() return stub() end
end })
local UI, CS = fi.CasinoUI, fi.Casino
CS:Data().chips = 100000
UI:Show(true)
UI.tab, UI.mode = "Blackjack", "Solo"
UI:Refresh()

local function run(secs)
  for _ = 1, secs * 20 do
    now = now + 0.05
    UI:Animate(0.05)
    runTimers()
  end
end

-- a hand: the cards come out one after another
local celebrated = 0
local realHandOver = UI.HandOver
UI.HandOver = function(self, result, net) celebrated = celebrated + 1; return realHandOver(self, result, net) end
for _ = 1, 40 do
  run(3)
  UI.bet = 100
  UI:Act("Deal")
  local bj = CS:Table()
  local f1, f2 = UI.playerCards[1], UI.playerCards[2]
  assert(f1.anim and f2.anim and f2.anim.t0 > f1.anim.t0, "the cards weren't dealt one after another")
  assert(not f1.shown, "a card showed before it came out of the shoe")
  if bj.state == "done" then
    -- a blackjack either side: nothing's said until the cards are down
    assert(UI.bjResult.text:find("Dealer plays"), "the result showed before the cards: " .. tostring(UI.bjResult.text))
    assert(UI.pendingWin == ((bj.paid or 0) > 0 and bj.paid or nil), "the win showed in the chips before the cards")
  else
    assert(not UI.bjBtns.Hit.enabled, "Hit before your cards were down")
    run(1.5)
    assert(f1.shown and not f1.anim and f1.x == 14 and f1.y == -102, "a card didn't land in its place")
    assert(UI.dealerCards[2].down, "the dealer's second card should be face down")
    assert(UI.bjBtns.Hit.enabled and UI.bjBtns.Stand.enabled, "no moves once the cards were down")
    local before = celebrated
    UI:Act("Stand")
    assert(bj.state == "done")
    assert(UI.dealerCards[2].anim and UI.dealerCards[2].anim.kind == "flip", "the dealer's card didn't turn over")
    assert(celebrated == before, "the hand was over before the dealer's cards were down")
    run(1 + 0.5 * #bj.dealer)
    assert(not UI.dealerCards[2].down and UI.dealerCards[2].rank.shown ~= false, "the turned card shows no rank")
  end
  run(3)
  assert(UI.pendingWin == nil, "the win never showed in the chips")
  assert(not UI:Revealing())
end
assert(celebrated == 40, "hands celebrated: " .. celebrated)

-- the card that ends your hand (a bust, a double) comes down before the dealer's turns over
local checked = 0
for _ = 1, 200 do
  run(3)
  UI.bet = 100
  UI:Act("Deal")
  local bj = CS:Table()
  if bj.state == "play" then
    run(1.5)
    while bj.state == "play" and not UI:Revealing() do
      UI:Act(CS:CanDouble() and checked % 2 == 0 and "Double" or "Hit")
      if bj.state == "play" then run(1) end
    end
    local n = #bj.hands[1].cards
    local last, hole = UI.playerCards[n], UI.dealerCards[2]
    if #bj.hands == 1 and n >= 3 and last.anim and hole.anim then
      assert(hole.anim.t0 > last.anim.t0, "the dealer's card turned over before your last card came down")
      for i = 3, #bj.dealer do
        local d = UI.dealerCards[i].anim
        assert(d and d.t0 > hole.anim.t0, "the dealer drew before turning the hole card over")
      end
      checked = checked + 1
    end
  end
end
assert(checked > 10, "hands that ended on your card: " .. checked)
run(3)

-- the table view draws a hand without errors (host, alone)
UI:SetMode("Table")
UI:HostTable()
local t = UI.table
assert(t and t.phase == "betting")
assert(t:Bet(100))
for _ = 1, 400 do
  t:Tick()
  if t.turn == t.me and t.phase == "play" and not UI:Revealing() then t:Move("stand") end
  run(0.1)
  UI:RefreshTable()
  if t.phase == "done" then break end
end
assert(t.phase == "done", "the table hand didn't finish")
run(4)
UI:LeaveTable()
-- the most a typed or Max bet can be: 10,000, or every chip you have if that's less
CS:Data().chips = 100000
assert(UI.MostBet() == CS.MAX_BET and CS.MAX_BET == 10000, "max bet: " .. UI.MostBet())
CS:Data().chips = 2500
assert(UI.MostBet() == 2500)
CS:Data().chips = 0
assert(UI.MostBet() == 1)
-- /goon casino opens it on the ground too (not folded away by a landing: it wasn't
-- opened by a flight), and closes it again
env.UnitOnTaxi = function() return false end
UI:Hide()
assert(not UI.frame:IsShown())
UI:Command("")
assert(UI.frame:IsShown() and not UI.byFlight, "/goon casino didn't open it on the ground")
UI:Command("")
assert(not UI.frame:IsShown())
print("ok")
