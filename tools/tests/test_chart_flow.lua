-- The chart's buys / listings bar (History.Flow): units bought and newly listed in a
-- window, with their gold
local fi = dofile("tools/tests/addon.lua")
fi.load("History")
local H = fi.History
local D = H.DAILY
local G = 10000
local it = { h = {
  0,     100 * G, 100, 0,   -- before the window: 100 listed at 100g
  3600,  100 * G, 90,  10,  -- 10 bought (at 100g)
  18000, 110 * G, 120, 0,   -- 30 newly listed at 110g (over 3 hours on: the 10 stay bought)
  21600, 110 * G, 60,  60,  -- a scan that missed half: not bought...
  23400, 110 * G, 118, 0,   -- ...they're back: not new listings either
  25200, 120 * G, 118, D,   -- an imported daily point: neither
  27000, 120 * G, 125, 0,   -- 7 newly listed at 120g
} }
local bU, bG, lU, lG = H.Flow(it, 1, 30000)
assert(bU == 10 and bG == 10 * 100 * G, ("bought %s %s"):format(bU, bG))
assert(lU == 37 and lG == 30 * 110 * G + 7 * 120 * G, ("listed %s %s"):format(lU, lG))
-- the window is respected: from 5h on, only the 30 and the 7
bU, bG, lU = H.Flow(it, 17000, 30000)
assert(bU == 0 and lU == 37)
-- a gap over 12 hours unwatched isn't taken for new listings
it.h[#it.h + 1], it.h[#it.h + 2], it.h[#it.h + 3], it.h[#it.h + 4] = 27000 + 13 * 3600, 120 * G, 500, 0
bU, bG, lU = H.Flow(it, 1, 27000 + 14 * 3600)
assert(lU == 37, lU)
-- nothing to go on
assert(H.Flow({ h = {} }, 0, 10) == 0)
assert(H.Flow(nil, 0, 10) == 0)
print("ok: chart flow")
