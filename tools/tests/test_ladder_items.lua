-- Live ladder for gear (item search) and the commodity path it must leave alone.
-- From the repo root: lua5.1 tools/tests/test_ladder_items.lua
local handlers, prints, fired = {}, {}, {}
local fi = { ahOpen = true }
function fi:On(event, fn)
  handlers[event] = handlers[event] or {}
  handlers[event][#handlers[event] + 1] = fn
end
function fi:Fire(event, arg)
  fired[#fired + 1] = event .. ":" .. tostring(arg)
end
function fi:Print(msg, ...)
  if select("#", ...) > 0 then msg = msg:format(...) end
  prints[#prints + 1] = msg
end
function fi:ItemName(id)
  if id == 13040 then return "Heartseeking Crossbow" end
  if id == 2447 then return "Peacebloom" end
end
function fi:Item() return nil end
function fi.Number(n) return tostring(math.floor(n + 0.5)) end
function fi.Duration(sec) return math.floor(sec) .. "s" end
function fi.Money(copper) return tostring(copper) end

local function emit(event, ...)
  local list = handlers[event]
  assert(list, event)
  for i = 1, #list do list[i](event, ...) end
end
local function said(fragment)
  for i = 1, #prints do
    if prints[i]:find(fragment, 1, true) then return true end
  end
end

local now = 0
function GetTime() return now end
function GetMoney() return 1000000 end
C_Timer = { After = function() end }

local herb, gear = 2447, 13040
local herbRows = { { unitPrice = 100, quantity = 4 } }
local gearRows = {
  { buyoutAmount = 1000, quantity = 1, containsOwnerItem = true },
  { buyoutAmount = 1000, quantity = 1, containsOwnerItem = false },
  { buyoutAmount = 2500, quantity = 1, containsOwnerItem = false },
}
local full = true
local priced, posted
local commodityRefreshes, itemRefreshes, queries, refreshedKey = {}, 0, {}, nil

C_AuctionHouse = {
  MakeItemKey = function(id)
    return { itemID = id, itemLevel = 0, itemSuffix = 0, battlePetSpeciesID = 0 }
  end,
  SendSearchQuery = function(key) queries[#queries + 1] = key end,
  RefreshCommoditySearchResults = function(id)
    commodityRefreshes[id] = (commodityRefreshes[id] or 0) + 1
  end,
  RefreshItemSearchResults = function(key)
    itemRefreshes = itemRefreshes + 1
    refreshedKey = key
  end,
  GetNumCommoditySearchResults = function(id) assert(id == herb) return #herbRows end,
  GetCommoditySearchResultInfo = function(id, i) assert(id == herb) return herbRows[i] end,
  GetNumItemSearchResults = function(key)
    assert(key.itemID == gear and key.itemLevel == 56)
    return #gearRows
  end,
  GetItemSearchResultInfo = function(key, i)
    assert(key.itemLevel == 56)
    return gearRows[i]
  end,
  HasFullItemSearchResults = function(key)
    assert(key.itemLevel == 56)
    return full
  end,
  RequestMoreItemSearchResults = function() error("unexpected extra item page") end,
  StartCommoditiesPurchase = function(id, qty) priced = { id = id, qty = qty } end,
  ConfirmCommoditiesPurchase = function() error("purchase confirmed") end,
  CancelCommoditiesPurchase = function() end,
}

assert(loadfile("Ladder.lua"))("GoonbergTerminal", fi)
assert(loadfile("UI/Chart.lua"))("GoonbergTerminal", fi)
local ladder = fi.Ladder
fi.Sell = {
  Presets = function() return {} end,
  PostNow = function(_, id, price)
    assert(id == gear)
    posted = price
    return 1
  end,
}

assert(ladder:Load(gear, true), "first gear load")
assert(ladder:Load(herb, true), "first commodity load")
assert(#queries == 2 and queries[1].itemID == gear and queries[1].itemLevel == 0)
assert(itemRefreshes == 0 and not commodityRefreshes[gear])

local eventKey = { itemID = gear, itemLevel = 56, itemSuffix = 0, battlePetSpeciesID = 0 }
emit("ITEM_SEARCH_RESULTS_UPDATED", eventKey)
eventKey.itemLevel = 0
emit("COMMODITY_SEARCH_RESULTS_UPDATED", herb)

local gearLive = ladder:Live(gear)
assert(gearLive and gearLive.itemKey and gearLive.itemKey.itemLevel == 56, "stored the event's item key")
assert(gearLive.listed == 3, "chart lookup by itemID")
assert(gearLive.levels[1].price == 1000 and gearLive.levels[1].qty == 2 and gearLive.levels[1].own == 1)
assert(gearLive.levels[2].price == 2500 and gearLive.levels[2].qty == 1)
local qty, cost = ladder.UpTo(gearLive.levels, 2)
assert(qty == 2 and cost == 3500 and ladder.PostPrice(gearLive.levels, 1) == 999)
local levels, listed, isLive = ladder:Levels(gear)
assert(isLive and listed == 3 and levels[1].price == 1000)
assert(fired[#fired] == "FI_LADDER:" .. herb)
assert(fired[#fired - 1] == "FI_LADDER:" .. gear)

local herbLive = ladder:Live(herb)
assert(herbLive and not herbLive.itemKey and herbLive.listed == 4, "commodity ladder has no item key")

now = 10
assert(not ladder:Load(gear, true) and itemRefreshes == 0, "automatic gear load waits")
now = 30
assert(ladder:Load(gear, true) and itemRefreshes == 1, "gear refreshes as an item search")
assert(refreshedKey.itemLevel == 56 and refreshedKey ~= eventKey, "refresh uses the copied item key")
assert(not commodityRefreshes[gear], "gear was refreshed as a commodity")
assert(ladder:Load(herb, true) and commodityRefreshes[herb] == 1 and itemRefreshes == 1)

local ok, why = ladder:Buy(gear, 1)
assert(not ok and why == "Buy gear at the Auction House. The ladder only buys stackable goods.")
assert(not priced and not ladder.order, "gear click reached StartCommoditiesPurchase")

fi.ChartTab.itemID = gear
fi.ChartTab:LadderClick(1, "LeftButton")
assert(not priced, "chart click bought gear")
assert(said("Buy gear at the Auction House. The ladder only buys stackable goods."))
fi.ChartTab:LadderClick(1, "RightButton")
assert(posted == 999, "right-click still posts under the level")

ok = ladder:Buy(herb, 1)
assert(ok and priced.id == herb and priced.qty == 4 and ladder.order.state == "pricing")

now = 45
prints = {}
ladder:Debug()
assert(said("Item search: results yes, refresh yes, more yes."))
assert(said("Heartseeking Crossbow: item listings, 3 listed, 45s old."))
fi.ChartTab.itemID = herb
ladder:Debug()
assert(said("Peacebloom: commodity listings, 4 listed, 45s old."))
fi.ChartTab.itemID = nil
ladder:Debug()
assert(said("No item on the Chart."))
fi.ChartTab.itemID = gear

-- The 30s refresh above armed a follow-up. An empty read that is not the whole book,
-- or that belongs to some other itemKey, must leave the crossbow's rows in place.
local book = ladder.live[gear]
full = false
gearRows = {}
emit("ITEM_SEARCH_RESULTS_UPDATED", { itemID = gear, itemLevel = 56 })
assert(ladder.live[gear] == book and book.listed == 3, "unfinished empty read cleared the crossbow")
local numResults, fullResults = C_AuctionHouse.GetNumItemSearchResults, C_AuctionHouse.HasFullItemSearchResults
C_AuctionHouse.GetNumItemSearchResults = function(key)
  if (key.itemLevel or 0) ~= 56 then return 0 end
  return numResults(key)
end
C_AuctionHouse.HasFullItemSearchResults = function(key)
  if (key.itemLevel or 0) ~= 56 then return true end
  return fullResults(key)
end
emit("ITEM_SEARCH_RESULTS_UPDATED", { itemID = gear, itemLevel = 0 })
assert(ladder.live[gear] == book, "a different itemKey cleared the crossbow")
C_AuctionHouse.GetNumItemSearchResults = numResults
C_AuctionHouse.HasFullItemSearchResults = fullResults

-- That refresh then reports a finished empty list. Keep the rows and ask with a real search.
full = true
local beforeQueries = #queries
emit("ITEM_SEARCH_RESULTS_UPDATED", { itemID = gear, itemLevel = 56 })
assert(ladder.live[gear] == book and book.listed == 3, "finished empty refresh stored 0 listings")
assert(#queries == beforeQueries + 1 and queries[#queries].itemLevel == 56)

-- The same thing, as it happens inside RefreshItemSearchResults, and the new search
-- brings the rows back. A dropped cache skips the refresh and searches immediately.
local crossbow = {
  { buyoutAmount = 1000, quantity = 1, containsOwnerItem = true },
  { buyoutAmount = 1000, quantity = 1, containsOwnerItem = false },
  { buyoutAmount = 2500, quantity = 1, containsOwnerItem = false },
}
local function crossbowKey(key)
  return { itemID = key.itemID, itemLevel = key.itemLevel or 0, itemSuffix = key.itemSuffix or 0,
    battlePetSpeciesID = key.battlePetSpeciesID or 0 }
end
local function answer(key)
  gearRows = crossbow
  full = true
  emit("ITEM_SEARCH_RESULTS_UPDATED", crossbowKey(key))
end
C_AuctionHouse.RefreshItemSearchResults = function(key)
  itemRefreshes = itemRefreshes + 1
  refreshedKey = key
  gearRows = {}
  full = true
  emit("ITEM_SEARCH_RESULTS_UPDATED", crossbowKey(key))
end
C_AuctionHouse.SendSearchQuery = function(key)
  queries[#queries + 1] = key
  answer(key)
end
now = 75
local refreshesBefore = itemRefreshes
assert(ladder:Load(gear, true))
local kept = ladder:Live(gear)
assert(kept and kept.listed == 3 and kept.levels[1].price == 1000, "refresh replaced the crossbow with 0")
assert(queries[#queries].itemLevel == 56 and itemRefreshes == refreshesBefore + 1)
assert(not commodityRefreshes[gear])

C_AuctionHouse.HasSearchResults = function() return false end
C_AuctionHouse.RefreshItemSearchResults = function() error("refreshed a dropped item search") end
now = 105
refreshesBefore = itemRefreshes
assert(ladder:Load(gear, true))
assert(itemRefreshes == refreshesBefore and ladder:Live(gear).listed == 3, "dropped search refreshed")
assert(queries[#queries].itemLevel == 56)
C_AuctionHouse.HasSearchResults = nil
C_AuctionHouse.RefreshItemSearchResults = function(key)
  itemRefreshes = itemRefreshes + 1
  refreshedKey = key
end
C_AuctionHouse.SendSearchQuery = function(key) queries[#queries + 1] = key end
full = true

-- A stack's buyout is the whole auction. A bid with no buyout is not a price level.
gearRows = {
  { buyoutAmount = 500, quantity = 2, containsOwnerItem = false },
  { quantity = 1, minBid = 100 },
  { buyoutAmount = 500, quantity = 2, containsOwnerItem = true },
}
emit("ITEM_SEARCH_RESULTS_UPDATED", { itemID = gear, itemLevel = 56 })
gearLive = ladder:Live(gear)
assert(gearLive.listed == 4 and #gearLive.levels == 1)
assert(gearLive.levels[1].price == 250 and gearLive.levels[1].own == 2)

-- Nothing listed is a live empty book, still gear, so the chart stops spinning.
gearRows = {}
emit("ITEM_SEARCH_RESULTS_UPDATED", { itemID = gear, itemLevel = 56 })
gearLive = ladder:Live(gear)
assert(gearLive and gearLive.listed == 0 and gearLive.itemKey.itemLevel == 56)

-- A failed read leaves the book already stored.
local kept = gearLive
C_AuctionHouse.GetNumItemSearchResults = function() error("results unavailable") end
emit("ITEM_SEARCH_RESULTS_UPDATED", { itemID = gear, itemLevel = 56 })
assert(ladder:Live(gear) == kept, "unreadable item results replaced the ladder")

-- The next page arrives on ITEM_SEARCH_RESULTS_ADDED, including when that fires
-- inside the request. Getters return every row received so far.
gearRows = { { buyoutAmount = 1500, quantity = 1, containsOwnerItem = false } }
full = false
local moreCalls = 0
C_AuctionHouse.GetNumItemSearchResults = function(key)
  assert(key.itemLevel == 56)
  return #gearRows
end
C_AuctionHouse.RequestMoreItemSearchResults = function(key)
  moreCalls = moreCalls + 1
  gearRows[#gearRows + 1] = { buyoutAmount = 3000, quantity = 1, containsOwnerItem = false }
  full = true
  emit("ITEM_SEARCH_RESULTS_ADDED", key)
end
emit("ITEM_SEARCH_RESULTS_UPDATED", { itemID = gear, itemLevel = 56 })
assert(moreCalls == 1 and ladder:Live(gear).listed == 2, "stopped after the book was complete")
assert(ladder:Live(gear).levels[2].price == 3000)

-- A search that never reports a full book cannot recurse without a cap.
moreCalls = 0
full = false
C_AuctionHouse.HasFullItemSearchResults = function() return false end
C_AuctionHouse.RequestMoreItemSearchResults = function(key)
  moreCalls = moreCalls + 1
  emit("ITEM_SEARCH_RESULTS_ADDED", key)
end
emit("ITEM_SEARCH_RESULTS_UPDATED", { itemID = gear, itemLevel = 56 })
assert(moreCalls == 50, "item page cap")

-- No item refresh on this client: ask again with the same itemKey, not a commodity refresh.
local before = commodityRefreshes[gear] or 0
local seen
C_AuctionHouse.RefreshItemSearchResults = nil
C_AuctionHouse.SendSearchQuery = function(key) seen = key end
now = now + ladder.AUTO_EVERY
assert(ladder:Load(gear, true) and seen and seen.itemLevel == 56)
assert((commodityRefreshes[gear] or 0) == before)

-- Closing the AH drops a late item event.
local closed = ladder.live[gear]
fi.ahOpen = false
emit("ITEM_SEARCH_RESULTS_UPDATED", { itemID = gear, itemLevel = 56 })
assert(ladder.live[gear] == closed)

-- An empty commodity result stays a commodity (no itemKey), as before.
fi.ahOpen = true
herbRows = {}
emit("COMMODITY_SEARCH_RESULTS_UPDATED", herb)
herbLive = ladder:Live(herb)
assert(herbLive and herbLive.listed == 0 and not herbLive.itemKey)
