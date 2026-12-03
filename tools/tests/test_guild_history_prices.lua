local fi, env = dofile("tools/tests/addon.lua")
local now = 1700000000 -- well past midnight, so yesterday and an hour ago are different days
env.time = function() return now end
fi.load("History")
fi.load("Share")
local H = fi.History
local realm = {items = {}}
fi.db = {realms = {["Realm - Horde"] = realm}}
local function history(t, price)
  assert(H.Merge(realm, 42, {{t, price, 2}}, {untrusted=true, fine=true}) == 1)
end
history(now - 3600, 110)
local it = realm.items[42]
assert(#it.h == 4 and not H.PriceAt(it, now) and not it.mkt)
local _, _, exported = fi.Share:Collect(now)
assert(exported == 0, "one guild history must stay out of exports")
assert(H.Merge(realm, 42, {{now - 86400, 90, 3}}, {source="import"}) == 1)
assert(it.mkt == 90 and H.PriceAt(it, now) == 90, "an import selects the latest trusted price")
H.Record(realm, 42, now - 3600, 100, 99, 2, 1)
assert(#it.h == 8 and H.PriceAt(it, now) == 100, "a local scan replaces the chart row at the same time")
history(now - 1500, 105)
assert(H.Merge(realm, 42, {{now - 1500, 101, 2}}, {fine=true}) == 1)
assert(it.mkt == 101 and H.PriceAt(it,now)==101)
local t = math.floor(now / 86400) * 86400 - 21 * 86400
local points = {t,100,3,1, t+1,110,4,0, t+2,0,0,2}
local compacted = H.Compact(points, now, 4, 4, {[t+1]=true})
assert(compacted[1]==t+2 and compacted[2]==100 and compacted[4]==3)
