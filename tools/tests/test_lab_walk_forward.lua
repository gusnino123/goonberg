local fi = dofile("tools/tests/addon.lua")
local day, base = 86400, 20000
local realm = {items={[42]={h={}}}}
fi.Realm = function() return realm end
fi.Pack = {Walk=function(_, _, _, raw) return raw end}
fi.CutRate = function() return 0.15 end
fi.Auctions = { DepositEach = function(_, id) assert(id == 42); return 2 end }
fi.load("History")
fi.load("Lab")
local lab = fi.Lab
local function append(d, price, qty)
  local h = realm.items[42].h
  h[#h+1], h[#h+2], h[#h+3], h[#h+4] = (base+d)*day+3600, price, qty or 50, 0
end
local function series(d) return lab:Series(42, (base+d)*day+7200) end
for d=0,6 do append(d, 100) end
append(7, 75)
local original = series(7)
for d=8,19 do append(d, 400) end
local later = series(19)
for d=0,7 do assert(later.price[base+d] == original.price[base+d], "future days rewrote a close") end
assert(later.price[base+8] == nil, "exclude a one-day jump")
assert(later.price[base+19] == 400, "adapt to a sustained change")
local trade = lab:Dip(later, 0.20, 7)
assert(trade and trade.trades[1].buyDay == base+7)
local first = trade.trades[1]
local expectedProfit = first.sell * 0.97 * 0.85 - first.buy - 2
assert(math.abs(first.profit - expectedProfit) < 0.00001, "apply undercut, neutral cut and deposit")
-- A later low-volume neighbor cannot retroactively change the spike decision.
realm.items[42].h = {}
for d=0,3 do append(d, 200) end
append(4, 100)
append(5, 420, 1)
local prefix = series(5)
append(6, 420)
local suffix = series(6)
assert(prefix.price[base+5] == nil and suffix.price[base+5] == nil)
-- Data beyond the chosen replay time cannot change a historical close.
assert(series(0).price[base+1] == nil)
