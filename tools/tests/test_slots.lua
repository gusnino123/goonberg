-- Goon Slots: lines, wilds, coins and lockboxes pay as the paytable says, and over a
-- long run the reels pay back what Slots.lua's header says (about 95%, plus 1% to the pot).
local fi, env = dofile("tools/tests/addon.lua")
env.GetItemInfoInstant = function() return nil end
fi.GetItemInfoInstant = function() return nil end
function fi:ItemIcon() return 134400 end
fi.db, fi.settings = {}, {}
fi.load("Casino")
fi.load("Slots")
local CS, SL = fi.Casino, fi.Slots

-- strips keep coins and lockboxes apart (never two on one reel)
for r, strip in ipairs(SL.STRIPS) do
  local n = #strip
  for i = 1, n do
    for d = 1, 2 do
      local a, b = strip[i], strip[(i + d - 1) % n + 1]
      assert(not (a == b and (a == SL.COIN or a == SL.BOX or a == SL.WILD or a == SL.LOTUS)), "reel " .. r .. " repeats " .. a)
    end
  end
  for _, x in ipairs(strip) do
    if x == SL.WILD then assert(r >= 2 and r <= 4, "a wild on reel " .. r) end
    if x == SL.BOX then assert(r % 2 == 1, "a lockbox on reel " .. r) end
  end
end

-- a grid from columns (each reel top to bottom)
local function grid(cols) return cols end
local X = 6 -- (filler that never lines up: copper on reel 1 only)
local g = grid({ { 9, 2, 9 }, { 5, 2, 4 }, { 4, SL.WILD, 5 }, { 3, 2, 4 }, { 5, 4, 3 } })
local e = SL.Evaluate(g)
assert(#e.lines == 1 and e.lines[1].sym == 2 and e.lines[1].count == 4, "arcanite x4 with a wild")
assert(math.abs(e.lineMult - 60 / 9) < 1e-9)
assert(e.boxes == 2 and e.coins == 0)
-- the wild doesn't make a Lotus line
e = SL.Evaluate(grid({ { 5, 1, 4 }, { 4, 1, 5 }, { 3, SL.WILD, 4 }, { 5, 3, 4 }, { 3, 4, 5 } }))
assert(#e.lines == 0, "a wild stood in for Black Lotus")
-- five Lotus: the jackpot
e = SL.Evaluate(grid({ { 5, 1, 4 }, { 4, 1, 5 }, { 3, 1, 4 }, { 5, 1, 4 }, { 3, 1, 5 } }))
assert(e.jackpot)
-- coins anywhere
e = SL.Evaluate(grid({ { 8, 5, 4 }, { 4, 3, 5 }, { 3, 4, 8 }, { 5, 8, 4 }, { 3, 4, 5 } }))
assert(e.coins == 3 and e.coinMult == 2)

-- a long run: what comes back, and the pot
CS:Data().chips = 1e12
local seed = 12345
-- (xorshift: a plain LCG's low bits repeat, and the reels would follow them)
local bit = require("bit")
local function rand(n)
  seed = bit.bxor(seed, bit.lshift(seed, 13)); seed = bit.bxor(seed, bit.rshift(seed, 17)); seed = bit.bxor(seed, bit.lshift(seed, 5))
  return (seed % 4294967296) % n + 1
end
local bet, spins, back, freeRuns, boxes, pot0 = 90, 400000, 0, 0, 0, SL:Pot()
local paidIn = 0
for _ = 1, spins do
  local r = assert(SL:Spin(bet, rand))
  back = back + r.back
  paidIn = paidIn + bet
  if r.freeAwarded > 0 then freeRuns = freeRuns + 1 end
  if r.box then boxes = boxes + 1 end
end
local rtp = back / paidIn
print(("payback %.4f  free-spin runs 1 in %.0f  lockboxes 1 in %.0f  jackpots %d"):format(
  rtp, spins / freeRuns, spins / math.max(boxes, 1), SL.Data().jackpots or 0))
-- worked out exactly: 0.949 from the reels (+ jackpots won); a long run lands near it
assert(rtp > 0.90 and rtp < 1.02, "payback out of line: " .. rtp)
assert(spins / freeRuns > 55 and spins / freeRuns < 85, "free spins 1 in ~68")
assert(spins / boxes > 450 and spins / boxes < 680, "lockboxes 1 in ~555")
assert(CS:Data().chips == 1e12 - paidIn + back, "chips don't add up")
print("ok")
