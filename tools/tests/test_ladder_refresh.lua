local events, now = {}, 0
local fi = {ahOpen = true, On = function(_, event, fn) events[event] = fn end, Fire = function() end}
GetTime = function() return now end
local item, cached, searches, refreshes = 2447, false, 0, 0
local rows = {{unitPrice = 100, quantity = 4}}
C_AuctionHouse = {
  MakeItemKey = function(id) return {itemID = id} end,
  HasSearchResults = function(key) return key.itemID == item and cached end,
  SendSearchQuery = function(key) assert(key.itemID == item); searches = searches + 1 end,
  RefreshCommoditySearchResults = function(id) assert(id == item); refreshes = refreshes + 1 end,
  GetNumCommoditySearchResults = function() return #rows end,
  GetCommoditySearchResultInfo = function(_, i) return rows[i] end,
}
assert(loadfile("Ladder.lua"))("GoonbergTerminal", fi)
local ladder = fi.Ladder
assert(ladder:Load(item, true) and searches == 1)
cached = true
events.COMMODITY_SEARCH_RESULTS_UPDATED(nil, item)
assert(ladder:Live(item).listed == 4)
now = ladder.AUTO_EVERY
assert(ladder:Load(item, true) and refreshes == 1)

-- The addon remembers the item longer than the game's search results.
cached, now = false, now + ladder.LIVE + 1
assert(not ladder:Live(item))
assert(ladder:Load(item, true) and searches == 2, "refreshing a discarded result never starts a new search")
assert(not ladder:Load(item, true), "duplicate automatic query")
cached = true
events.COMMODITY_SEARCH_RESULTS_UPDATED(nil, item)
rows[2] = {unitPrice = 105, quantity = 2, numOwnerItems = 1}
events.COMMODITY_SEARCH_RESULTS_ADDED(nil, item)
local live = ladder:Live(item)
assert(live.listed == 6 and ladder.UpTo(live.levels, 2) == 5)
assert(ladder.PostPrice(live.levels, 2) == 104)

-- Exercise the Chart clicks with the real ladder. Pricing the purchase is only
-- the first click, and posting uses the selected level.
assert(loadfile("UI/Chart.lua"))("GoonbergTerminal", fi)
local quoted, posted
C_Timer = {After = function() end}
C_AuctionHouse.StartCommoditiesPurchase = function(id, qty) assert(id == item); quoted = qty end
C_AuctionHouse.ConfirmCommoditiesPurchase = function() error("unexpected purchase confirmation") end
function fi:Item() return {} end
fi.Sell = {Presets = function() return {} end,
  PostNow = function(_, id, price) assert(id == item); posted = price end}
fi.ChartTab.itemID = item
fi.ChartTab:LadderClick(2, "LeftButton")
assert(quoted == 5 and ladder.order.state == "pricing")
fi.ChartTab:LadderClick(2, "RightButton")
assert(posted == 104)

-- A temporary read failure is not an empty auction house.
C_AuctionHouse.GetCommoditySearchResultInfo = function() error("results unavailable") end
events.COMMODITY_SEARCH_RESULTS_UPDATED(nil, item)
assert(not ladder:Live(item), "unreadable results became tradable")
rows = {}
events.COMMODITY_SEARCH_RESULTS_UPDATED(nil, item)
assert(ladder:Live(item).listed == 0, "a successful empty result should clear the ladder")

-- Older clients without the cache check can recover with a new search at expiry.
C_AuctionHouse.HasSearchResults = nil
now = now + ladder.LIVE + 1
assert(ladder:Load(item, true) and searches == 3)
