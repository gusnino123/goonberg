local fi, env = dofile("tools/tests/addon.lua")
local home = {}
function fi:Market() return home end
env.UnitName = function() return "Seller" end
fi.load("Auctions")
local a = fi.Auctions
local function auction(aid, posted, qty)
  return {id=9, n="Ore", aid=aid, posted=posted, dep=posted, q=qty or 2, buy=(qty or 2)*10}
end
local function match(old, new)
  a:Data().lists.home = old
  a:Update("home", new)
  return new
end
local out = match({auction(1,11),auction(2,22)}, {auction(2),auction(1)})
assert(out[1].posted == 22 and out[1].dep == 22 and out[2].posted == 11, "reordered IDs swapped metadata")
out = match({auction(1,11),auction(nil,22)}, {auction(nil),auction(1)})
assert(out[1].posted == 22 and out[2].posted == 11)
out = match({auction(1,11)}, {auction(2)})
assert(not out[1].posted and not out[1].dep, "new auction inherited unrelated metadata")
out = match({auction(nil,33)}, {auction(3)})
assert(out[1].posted == 33 and out[1].dep == 33)
local old = auction(8,44,5)
old.sold, old.guessSold, old.soldAt = true, true, 100
out = match({old}, {auction(8,nil,3)})
assert(out[1].posted == 44 and not out[1].sold and not out[1].soldAt)
local sold = auction(8,nil,2)
sold.sold = true
local confirmed
function a:Confirm(e, market, whole)
  assert(market == "home" and not whole)
  confirmed = e
end
out = match({old}, {sold})
assert(confirmed == sold and not sold.dep and sold.posted == 44)
out = match({auction(nil,55,5)}, {auction(nil,nil,3)})
assert(out[1].posted == 55 and not out[1].sold)
