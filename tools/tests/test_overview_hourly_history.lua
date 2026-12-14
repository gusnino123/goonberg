-- Real scan history through the Overview data builder: an hour's change requires
-- a usable baseline 60–120 minutes before the item's latest observed price.
local fi = dofile("tools/tests/addon.lua")
fi.Pack = { Walk = function(_, _, _, it) return it end }
function fi:Category() return "Trade Goods" end
fi.load("History")
local H, realm = fi.History, { items = {} }
local start = 20000 * 86400 + 36000
local function scan(minute, price)
  local t = start + minute * 60
  realm.lastScan = t
  H.Record(realm, 1, t, price, price, 12, 6)
  local row = H.Overview(realm, t).rows[1]
  assert(row.onAH and row.qty == 12, "listing depth is not the reason for blank change")
  return row
end
scan(0, 100)
scan(15, 103)
scan(30, 105)
local row = scan(45, 108)
assert(row.c1 == nil and row.c15, "four scans in 45 minutes do not make an hour")
row = scan(60, 110)
assert(math.abs(row.c1 - 10) < 1e-9, "a live baseline exactly 60 minutes old qualifies")
assert(row.soldPerDay == nil, "1h price change can exist before Volume is measurable")
row = scan(195, 115)
assert(row.c1 == nil, "an AH gap can make a previously visible hourly change disappear")
scan(210, 118)
scan(225, 119)
row = scan(255, 125)
assert(math.abs(row.c1 - (125 / 115 - 1) * 100) < 1e-9, "a new hour of history restores the change")
print("ok")
