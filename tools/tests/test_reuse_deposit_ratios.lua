local fi, env = dofile("tools/tests/addon.lua")
local listings, candidates = {}, {}
for i=1,200 do listings[i] = {id=i, q=2, dep=10} end
for i=1,1000 do candidates[i] = {i,1,10,20,1,0,1} end
local home = {auctions={Seller={lists={home=listings}}}, resets={t=10,list=candidates}}
fi.market = "home"
function fi:Realm() return home end
function fi:Market() return home end
function fi:CutRate() return 0.05 end
function fi:Item() return {seen=1} end
fi.History = {Stats=function() return {} end}
local handlers = {}
function fi:On(event, fn) handlers[event] = fn end
local calls = 0
fi.GetItemInfo = function()
  calls = calls + 1
  return nil,nil,nil,nil,nil,nil,nil,nil,nil,nil,100
end
fi.load("Auctions")
fi.load("Resets")
local rows = fi.Resets:Rows()
assert(#rows == 1000 and rows[1].deposit == 5)
assert(calls <= 1200, ("1000 estimates made %d vendor lookups"):format(calls))
for _,e in ipairs(listings) do e.dep = 20 end
handlers.FI_AUCTIONS_CHANGED()
assert(fi.Resets:Rows()[1].deposit == 10)
home.auctions.Seller.lists.home = {}
handlers.FI_AUCTIONS_CHANGED()
assert(fi.Resets:Rows()[1].deposit == nil)
home.auctions.Seller.lists.neutral = {{id=77, q=1, dep=33}}
local ready = false
fi.GetItemInfo = function(id)
  if id == 77 and not ready then return end
  return nil,nil,nil,nil,nil,nil,nil,nil,nil,nil,100
end
fi.marketOverride = "neutral"
assert(fi.Auctions:DepositEach(10) == nil)
ready = true
handlers.GET_ITEM_INFO_RECEIVED("GET_ITEM_INFO_RECEIVED",77,true)
assert(fi.Auctions:DepositEach(10) == 33)
assert(fi.Auctions:DepositEach(10,"home") == nil)
