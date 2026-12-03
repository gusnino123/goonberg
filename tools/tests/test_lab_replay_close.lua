-- Run with TZ=UTC so the replay days below start at UTC midnight.
local fi = dofile("tools/tests/addon.lua")
local day, base = 86400, 20000
local history = {}
local item = { h = history }
local realm = { items = { [42] = item } }
function fi:Realm() return realm end
function fi:CutRate() return 0.05 end
fi.Pack = { Walk = function(_, _, _, raw) return raw end }
fi.load("History")
fi.load("Lab")
local function scan(d, hour, price, qty, sold)
  local n = #history
  history[n+1], history[n+2], history[n+3], history[n+4] = (base+d)*day + hour*3600, price, qty, sold
end
local function replay(d) return fi.Lab:Series(42, (base+d)*day+23*3600) end

for d = -3, 0 do scan(d, 22, 200, 50, 0) end
scan(1, 22, 100, 50, 0)
scan(2, 22, 420, 1, 0)
assert(replay(2).price[base+2] == nil)
scan(3, 0, 420, 50, 0)
assert(replay(3).price[base+2] == nil, "tomorrow's listing changed yesterday's spike")
assert(replay(2).price[base+3] == nil, "replay included a later day")

scan(3, 23, 200, 40, 10)
scan(4, 0, 200, 50, 0)
assert(replay(4).sold[base+3] == 10, "tomorrow's restock changed yesterday's sales")
local chart = fi.History.CandleSeries(item, day, 0)
assert(chart[#chart-1].v == 0, "the regular chart still sees the restock")
assert(fi.History.CandleSeries(item, day, 0) == chart, "regular chart cache")
scan(4, 1, 250, 50, 0)
assert(fi.Lab:Series(42, (base+4)*day).price[base+4] == 200, "intraday replay looked past its end")
