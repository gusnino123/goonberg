local fi, env = dofile("tools/tests/addon.lua")
local timers, events, home = {}, {}, {}
function fi:Market() return home end
function fi:On(name, fn) events[name] = fn end
fi.ahOpen, fi.ahMarket = true, "home"
env.UnitName = function() return "Seller" end
env.C_Timer = {After=function(_, fn) timers[#timers+1] = fn end}
local list
env.C_AuctionHouse = {GetOwnedAuctions=function() return list end}
function fi:ItemName(id) return "Item" .. id, false end
fi.load("Auctions")
local a = fi.Auctions
local data = a:Data()
data.lists.home, data.seen.home = {{id=1, n="Item1", q=5, buy=10}}, 10
local saved = data.lists.home
local function exhaust()
  a:Read()
  local attempts = 0
  while #timers > 0 do
    table.remove(timers,1)()
    attempts = attempts+1
    assert(attempts <= 3, "unbounded retry")
  end
  assert(data.lists.home == saved and data.seen.home == 10 and not a.readThisVisit, "incomplete read replaced snapshot")
end
exhaust()
list = {{itemKey={itemID=2}}, {}}
exhaust()
env.GetNumAuctionItems = function() error("owner list unavailable") end
env.GetAuctionItemInfo = function() end
exhaust()
env.GetNumAuctionItems = function() return nil end
exhaust()
env.GetNumAuctionItems = nil
list = nil
a:Read()
list = {{itemKey={itemID=2}, quantity=3}}
a:Read()
assert(a.readThisVisit and data.lists.home[1].q == 3)
list = {}
while #timers > 0 do table.remove(timers,1)() end
assert(#data.lists.home == 1, "a stale retry replaced a complete result")
a:Read()
assert(#data.lists.home == 0, "a complete empty list should clear the cache")
