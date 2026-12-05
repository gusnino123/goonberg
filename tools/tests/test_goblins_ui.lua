-- Opening a goblin case: the lockbox shakes and bursts before the strip rolls, the strip
-- rolls without reloading every card's model, and your goblin comes up out of it.
local loads = 0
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
env.wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
-- any frame: every method is a no-op returning another stand-in, except what's read back
local function stub()
  local o = { shown = true }
  return setmetatable(o, { __index = function(t, k)
    if k == "IsShown" or k == "IsVisible" then return function(self) return self.shown end end
    if k == "Show" then return function(self) self.shown = true end end
    if k == "Hide" then return function(self) self.shown = false end end
    if k == "SetShown" then return function(self, v) self.shown = not not v end end
    if k == "GetLeft" or k == "GetTop" or k == "GetWidth" or k == "GetHeight" then return function() return 100 end end
    if k == "SetDisplayInfo" then return function() loads = loads + 1 end end
    if k == "SetAlpha" then return function(self, a) self.alpha = a end end
    if k == "SetSize" then return function(self, w, h) self.w, self.h = w, h end end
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
fi.load("UI/Goblins")
local UI, G, GB, CS = fi.CasinoUI, fi.GoblinsUI, fi.Goblins, fi.Casino
CS:Data().chips = 1e6
local announced
GB.Market = GB.Market or {}
UI:Show(true)
UI.tab = "Goblins"
UI:Refresh()
G:Build(stub())
G.view = "Open"
G.market = setmetatable({ me = "Me", Announce = function(_, mint, card) announced = card end,
  List_ = function() return {} end }, { __index = function() return function() end end })

local BOX = 1.7
local function run(secs)
  for _ = 1, math.floor(secs * 20 + 0.5) do
    now = now + 0.05
    G:Animate(0.05)
    runTimers()
  end
end

assert(G.box.shown and not G.strip.shown, "waiting: the box should show, not the reel")
run(1)
for round = 1, 3 do
  local before = CS:Chips()
  G:Spin()
  local s = G.spin
  assert(s and s.phase == "box" and G.box.shown, "no lockbox before the roll")
  assert(CS:Chips() == before - GB.CASE_PRICE)
  local x0 = G.stripCards[1].x
  run(1.0)
  assert(G.spin.phase == "box" and G.stripCards[1].x == x0, "the strip rolled while the box was shut")
  assert(G.box.icon.x ~= 0 or G.box.icon.y ~= 0, "the lockbox didn't shake")
  run(0.8)
  assert(G.spin.phase == "roll" and not G.box.shown and G.strip.shown, "the box didn't open onto the reel")
  loads = 0
  run(5.6)
  assert(not G.spin, "the case never landed")
  -- (the strip passes about 40 cards: a frame each, not seven a card)
  assert(loads <= 50, "the roll reloaded models " .. loads .. " times")
  assert(G.show.shown and G.shown, "your goblin didn't come up")
  run(0.5)
  assert(G.show.card.w == 100 and G.show.card.h == 138, "it didn't grow to full size")
  assert(not G.strip.shown and not G.box.shown, "the reel or the box showed with your goblin")
  assert(announced == s.card, "the others weren't told")
  assert(G.result.text and G.result.text:find("You got"), "no result")
end
-- selling to the house: 100 chips at once, a Rare or better asks once more first
local function give(r, mint)
  GB:Add(GB.byRarity[r][1], mint, "case")
  return mint
end
local chips = CS:Chips()
local basic = give(1, "Me-901-0001")
G:QuickSell(basic, stub())
assert(not GB:Owned(basic) and CS:Chips() == chips + GB.QUICK_SELL, "a basic goblin didn't sell at once")
local rare = give(3, "Me-902-0002")
local btn = stub()
G:QuickSell(rare, btn)
assert(GB:Owned(rare) and CS:Chips() == chips + GB.QUICK_SELL, "a rare sold without asking")
G:QuickSell(rare, btn)
assert(not GB:Owned(rare) and CS:Chips() == chips + 2 * GB.QUICK_SELL, "a rare didn't sell on the second click")
-- a listed one comes off the market for everyone
local listedMint = give(1, "Me-903-0003")
GB.Market.Mine()[listedMint] = 5000
local unlisted
G.market.Unlisted = function(_, m) unlisted = m end
G:QuickSell(listedMint, stub())
assert(unlisted == listedMint and GB.Market.Mine()[listedMint] == nil, "a sold goblin stayed listed")
assert(not GB:QuickSell("Me-999-9999"), "sold a goblin you don't own")
-- straight after a case: sell from the reveal
G:Spin(); run(BOX + 6)
local pulled = G.shownMint
assert(pulled and GB:Owned(pulled))
local before = CS:Chips()
G:QuickSell(pulled, G.show.sell); G:QuickSell(pulled, G.show.sell)
assert(not GB:Owned(pulled) and CS:Chips() == before + GB.QUICK_SELL, "couldn't sell the goblin you just pulled")
assert(G.box.shown and not G.show.shown, "the box didn't come back after selling")

-- clicking your goblin brings the box back
G:Unshow()
assert(G.box.shown and not G.show.shown and not G.strip.shown, "the box didn't come back")
-- landing (the casino closing) puts it all away
G:Spin(); run(3)
G:Closed()
assert(not G.show.shown and G.box.shown and not G.strip.shown)
print("ok")
