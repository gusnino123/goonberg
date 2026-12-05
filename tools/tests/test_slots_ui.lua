-- Goon Slots' window plays a spin out to the end (reels, lockbox picks, free spins)
-- and shows exactly what the spin paid, with stand-in frames for the game's.
local fi, env = dofile("tools/tests/addon.lua")
local now = 0
env.GetTime = function() return now end
env.C_Timer = { After = function(_, fn) fn() end }
env.GameTooltip = setmetatable({}, { __index = function() return function() end end })
-- any frame: every method is a no-op, except the few the window reads back
local function stub()
  local o = {}
  return setmetatable(o, { __index = function(t, k)
    if k == "IsEnabled" then return function(self) return not self.disabled end end
    if k == "Disable" then return function(self) self.disabled = true end end
    if k == "Enable" then return function(self) self.disabled = nil end end
    if k == "GetFrameLevel" then return function() return 1 end end
    if k == "SetText" or k == "SetLabel" then return function(self, x) self.text = x end end
    return function() return stub() end
  end })
end
env.CreateFrame = function() return stub() end
fi.colors = setmetatable({}, { __index = function() return { 1, 1, 1 } end })
fi.Widgets = {
  Box = function() return stub() end, Text = function() return stub() end,
  Button = function() return stub() end, Line = function() return stub() end,
  Pool = function(create) return { Get = function() return create() end, Reset = function() end } end,
}
function fi:ItemIcon() return 1 end
fi.Number = tostring
fi.db, fi.settings = {}, {}
fi.load("Casino")
fi.load("Slots")
local shown = { gain = 0 }
fi.CasinoUI = {
  bet = 90, sound = function() end, Celebrate = function() end, CoinBurst = function() end,
  ShowGain = function(_, n) shown.gain = shown.gain + n end, Refresh = function() end,
  ChipsText = function() return "" end, chips = stub(),
  Session = function() fi.sess = fi.sess or { spins = 0, net = 0, best = 0, streak = 0 }; return fi.sess end,
}
fi.load("UI/Slots")
local SU, SL, CS = fi.SlotsUI, fi.Slots, fi.Casino
SU:Build(stub())
CS:Data().chips = 1e9

local function play(forceCoins, forceBoxes)
  local real = SL.Spin
  if forceCoins or forceBoxes then
    -- a spin that shows coins / lockboxes: try seeds until one does
    SL.Spin = function(self, bet)
      for _ = 1, 100000 do
        local snapshot = CS:Data().chips
        local r = real(self, bet)
        if (not forceCoins or r.freeAwarded > 0) and (not forceBoxes or r.box) then return r end
        CS:Data().chips = snapshot -- (undo the ones we don't want)
      end
    end
  end
  shown.gain = 0
  SU:Press()
  local res = SU.st.res
  SL.Spin = real
  local steps = 0
  while SU.st and steps < 200000 do
    now = now + 0.05
    SU:Animate(0.05)
    if SU.st and SU.st.phase == "box" then
      for i = 1, 9 do SU:PickBox(i) end
    end
    steps = steps + 1
  end
  assert(not SU.st, "the spin never finished")
  assert(shown.gain == res.back, ("showed %d of %d won"):format(shown.gain, res.back))
  assert(fi.CasinoUI.pendingWin == nil and fi.CasinoUI.spinning == nil)
  return res
end
for _ = 1, 30 do play() end
local r = play(true)
assert(#r.free > 0)
r = play(false, true)
assert(r.box)
-- STOP and SKIP mid-spin still show everything
shown.gain = 0
SU:Press(); local res = SU.st.res
SU:Press()
while SU.st do now = now + 0.05; SU:Animate(0.05); if SU.st and SU.st.phase == "free" then SU:Press() end
  if SU.st and SU.st.phase == "box" then for i = 1, 9 do SU:PickBox(i) end end end
assert(shown.gain == res.back)
-- the handle: pulling it starts one spin when it reaches the bottom, once
local spins = CS:Data().spins or 0
SU:Pull()
assert(not SU.st, "the spin started before the handle came down")
for _ = 1, 6 do now = now + 0.05; SU:Animate(0.05) end
assert(SU.st, "the handle came down and nothing spun")
for _ = 1, 400 do now = now + 0.05; SU:Animate(0.05); if SU.st and SU.st.phase == "box" then for i = 1, 9 do SU:PickBox(i) end end end
assert((CS:Data().spins or 0) == spins + 1, "one pull spun " .. ((CS:Data().spins or 0) - spins) .. " times")
assert(not SU.lever.pull and SU.lever.a == 0, "the handle didn't come back up")
-- a pull with the button pressed on the way down is still one spin
spins = CS:Data().spins
SU:Pull(); now = now + 0.05; SU:Animate(0.05); SU:Press()
for _ = 1, 400 do now = now + 0.05; SU:Animate(0.05); if SU.st and SU.st.phase == "box" then for i = 1, 9 do SU:PickBox(i) end end end
assert(CS:Data().spins == spins + 1, "the handle and the button spun twice")
-- a pull cut short by the casino closing doesn't spin when it opens again
spins = CS:Data().spins
SU:Pull(); now = now + 0.05; SU:Animate(0.05)
SU:Stop()
for _ = 1, 40 do now = now + 0.05; SU:Animate(0.05) end
assert(CS:Data().spins == spins and not SU.st, "a pull cut short spun later")
print("ok")
