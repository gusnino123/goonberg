local fi = dofile("tools/tests/addon.lua")
local listing = function(dep) return { id=77, q=1, dep=dep } end
local home = { auctions = { Seller = { lists = { home={listing(10)}, neutral={listing(33)} } } } }
function fi:Market() return home end
fi.GetItemInfo = function() return nil,nil,nil,nil,nil,nil,nil,nil,nil,nil,100 end
fi.market = "home"
fi.load("Auctions")
local a = fi.Auctions
assert(a:DepositEach(42) == 10)
fi.marketOverride = "neutral"
assert(a:DepositEach(42) == 33, "neutral override used the home deposit")
assert(a:DepositEach(42, "home") == 10, "explicit market wins")
fi.marketOverride = nil
assert(a:DepositEach(42) == 10)
