-- Run from the repo root with luajit tools/tests/deal_values.lua.
local fi = { On = function() end }
-- luacheck: push ignore 111 121 122
CreateFrame = function() return { Hide = function() end, SetScript = function() end } end
-- luacheck: pop
assert(loadfile("History.lua"))("GT", fi)
local H, day = fi.History, 86400
local now = 100 * day + day / 2
local it = { seen = now, h = {} }
local function point(daysAgo, offset, price)
  local h = it.h
  h[#h + 1], h[#h + 2], h[#h + 3], h[#h + 4] = now - daysAgo * day + offset, price, 10, 0
end

-- Each cutoff falls halfway through its first day. Older observations on that
-- day can still belong to a longer window. The latest scan is never a baseline.
point(60, -1, 5); point(60, 0, 150)
point(14, -1, 100); point(14, 0, 180)
point(9, 0, 9999) -- outlier in both the 60-day and 14-day windows
point(3, -1, 200); point(3, 0, 240)
point(1, -1, 220); point(1, 0, 260)
point(0, -1, 280); point(0, 0, 1)
local lt, recent, days = H.DealValues(it, now)
assert(lt.days == 5 and lt.historical == 220 and lt.typicalLow == 100)
assert(lt.market == 245 and H.FairValue(it, now) == lt.market)
assert(recent == 240 and days == 3 and H.RecentValue(it, now, 1) == 260)

-- The single-day cap can be below the three-day median, and a day discarded
-- as a longer-window outlier is still eligible in its own window.
it.h = {}
point(3, 0, 400); point(2, 0, 400); point(1, -1, 400)
point(0, -1, 50); point(0, 0, 1)
lt, recent, days = H.DealValues(it, now)
assert(lt.days == 3 and recent == 50 and days == 3)
it.h = {}
assert(H.DealValues(it, now) == nil)
point(0, -1, 100)
lt = H.DealValues(it, now)
assert(lt.days == 1 and lt.market == nil)
print("Deal values preserve partial days, outlier windows, the last-day cap and minimum coverage.")
