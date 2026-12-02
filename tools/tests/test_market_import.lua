local fi, env = dofile("tools/tests/addon.lua")
local a, b = {items={}}, {items={}}
local market, price, newest = a, 50, 99
local frame = env.CreateFrame()
fi.db = {importSeen={["42"]=99}} -- account-wide cache from a previous release
fi.Market = function(_, which) assert(which == "home"); return market end
env.Auctionator = {Constants={SCAN_DAY_0=0}, Database={db={["42"]=true},
  GetPriceHistory=function() return {{rawDay=newest, minSeen=price, available=7}} end}}
fi.load("History")
env.CreateFrame = function() return frame end
fi.load("Import")
local function run(manual)
  fi.Import:Run(manual)
  frame:OnUpdate()
  assert(not fi.Import.running)
end
run(false)
assert(a.items[42] and a.items[42].mkt == 50)
market, price = b, 90
run(false)
assert(b.items[42] and b.items[42].mkt == 90 and a.items[42].mkt == 50)
local merges, merge = 0, fi.History.Merge
fi.History.Merge = function(...) merges = merges + 1; return merge(...) end
run(false)
market = a
run(false)
assert(merges == 0, "skip an unchanged day in each market")
run(true)
assert(merges == 1 and #a.items[42].h == 4, "manual refresh still deduplicates")
newest, price = 100, 60
run(false)
assert(a.items[42].mkt == 60 and #a.items[42].h == 8 and #b.items[42].h == 4)
