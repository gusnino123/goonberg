local fi, env = dofile("tools/tests/addon.lua")
local day = 20000 * 86400
local morning, noon = day + 9 * 3600, day + 12 * 3600
env.time = function() return morning end
local loaded = {}
function fi:On(event, fn)
  if event == "ADDON_LOADED" then loaded[#loaded + 1] = fn end
end
fi.load("History")
local H, realm = fi.History, { items = {} }
local function scan(id, t, qty)
  return H.Record(realm, id, t, 80, 80, qty, 1)
end
for id, t in ipairs({ morning, noon, noon + 3600 }) do
  H.Merge(realm, id, {{noon, 100, 200}}, {source = "Auctionator"})
  local it = scan(id, t, 5)
  assert(#it.h == 4 and it.h[1] == t and H.PriceAt(it, t) == 80)
  assert(it.h[4] == 0, "an import is not a sale observation")
  scan(id, t + 600, 2)
  assert(it.h[8] == 3, "count actual sales between live scans")
end

-- A guild scan and a sold-out update also take precedence over today's daily sample.
H.Merge(realm, 4, {{noon, 100, 200}})
assert(H.RecordShared(realm, 4, morning, 80, 80, 5, 1))
assert(#realm.items[4].h == 4 and realm.items[4].h[4] == 0)
scan(5, day - 3600, 8)
H.Merge(realm, 5, {{noon, 100, 200}})
assert(H.RecordGone(realm, 5, morning))
assert(realm.items[5].h[8] == 8)

-- Old saved data with a future midday import has no explicit daily marker.
realm.items[6] = {h={noon, 100, 200, 0}, mkt=100, src="Auctionator", imported=morning}
assert(scan(6, morning, 5).h[1] == morning)
-- A previous day's imported quantity cannot generate sales either.
H.Merge(realm, 7, {{day - 3600, 100, 200}})
assert(scan(7, morning, 5).h[8] == 0)

local old = {h={noon,100,200,0, morning,80,5,195}, seen=morning, imported=morning-60}
local clean = {h={morning,80,5,0}}
local cleanHistory = clean.h
fi.db = {realms={older={items={old,clean}}}}
for _, fn in ipairs(loaded) do fn(nil,"GoonbergTerminal") end
assert(#old.h == 4 and old.h[4] == 0 and H.PriceAt(old, morning) == 80)
assert(clean.h == cleanHistory, "leave already-ordered history in place")

-- Expiring listings and two-scan price confirmation still use real scan data.
H.Record(realm, 8, day - 1800, 100, 100, 10, 1, nil, {4, 0})
H.Merge(realm, 8, {{noon, 1000, 200}})
local live = H.Record(realm, 8, day, 180, 180, 3, 1)
assert(live.h[8] == 3 and live.mkt == 100, "remove four expiries and defer the rise")
assert(H.RecordShared(realm, 8, day + 900, 170, 170, 3, 1))
assert(live.mkt == 170, "a guild scan can confirm a local rise")

-- Removing a daily sample must keep the two scans' order-book sale estimate.
H.Record(realm, 9, day - 600, 100, 100, 10, 2, {100, 5, 200, 5})
H.Merge(realm, 9, {{noon, 200, 50}})
local book = H.Record(realm, 9, day, 100, 100, 5, 1, {100, 5})
assert(book.h[8] == 0, "a listing pulled above the cheapest price was counted as sold")
