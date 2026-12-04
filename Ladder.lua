-- Goonberg Terminal: the price ladder. The Chart tab's Market Depth, made tradable
-- while the Auction House is open:
--   live listings: every price level of the item, with yours marked, refreshed as you go
--   click a level        -> buy everything listed up to that price (stackable goods)
--   right-click a level  -> post yours 1c under it (at it, when the level is all yours)
-- Buying takes two clicks of your own. The first asks the game to price the purchase;
-- the game answers with its own quote (the listings may have moved since), and only a
-- second click, on that quote, buys. Nothing is bought without it.
-- Click-to-buy is commodities only (cloth, herbs, flasks...). Gear is listed one
-- auction at a time: the ladder shows those listings live, and you buy them at the AH.
---@type string, GoonbergTerminal
local _, FI = ...
---@class GT.Ladder
local L = {}
FI.Ladder = L

L.LIVE = 120          -- seconds live listings count as current
L.QUOTE_TIMEOUT = 20  -- a quote not confirmed by then is let go
L.AUTO_EVERY = 30     -- seconds between automatic loads of one item's listings
L.MOVED = 1.02        -- a quote this much over what the ladder showed is flagged

L.live = {}           -- itemID -> { t, levels = { { price, qty, own }, ... }, listed [, itemKey] }
L.order = nil         -- the purchase being priced or confirmed (see L:Buy)
L.asked = {}          -- itemID -> GetTime() its listings were last asked for

local function CA() return _G.C_AuctionHouse end

-- Listings grouped into price levels, cheapest first. rows: the game's commodity
-- results ({ unitPrice, quantity, numOwnerItems }). own = how many at that price are yours.
function L.Group(rows)
  local by, levels, listed = {}, {}, 0
  for _, r in ipairs(rows) do
    local p, q = r.unitPrice, r.quantity or 0
    if p and p > 0 and q > 0 then
      local lv = by[p]
      if not lv then
        lv = { price = p, qty = 0, own = 0 }
        by[p] = lv
        levels[#levels + 1] = lv
      end
      lv.qty = lv.qty + q
      lv.own = lv.own + math.min(r.numOwnerItems or 0, q)
      listed = listed + q
    end
  end
  table.sort(levels, function(a, b) return a.price < b.price end)
  return levels, listed
end

-- What buying up to level i takes: how many (others' listings only: you can't buy
-- your own) and what they cost, cheapest first.
function L.UpTo(levels, i)
  local qty, cost = 0, 0
  for k = 1, math.min(i, #levels) do
    local lv = levels[k]
    local n = lv.qty - lv.own
    qty, cost = qty + n, cost + n * lv.price
  end
  return qty, cost
end

-- The price to post at for level i: 1c under it, or at it when every listing there
-- is yours already (undercutting yourself only loses money).
function L.PostPrice(levels, i)
  local lv = levels[i]
  if not lv then return nil end
  if lv.own >= lv.qty then return lv.price end
  return math.max(1, lv.price - 1)
end

-- this item's live listings, if they're current
function L:Live(id, now)
  local lv = id and self.live[id]
  if not lv or not FI.ahOpen then return nil end
  if (now or GetTime()) - lv.t > self.LIVE then return nil end
  return lv
end

-- The ladder to show: live listings when there are current ones, otherwise the last
-- scan's depth (it.d: price, qty pairs; whose they are isn't known there).
-- Returns levels, how many are listed, and whether they're live.
function L:Levels(id, it)
  local live = self:Live(id)
  if live then return live.levels, live.listed, true end
  local d, levels = it and it.d, {}
  if d then
    for i = 1, #d - 1, 2 do levels[#levels + 1] = { price = d[i], qty = d[i + 1], own = 0 } end
  end
  -- (the depth is from your last full scan: a guildmate's newer price may have come since,
  -- and then the quantity listed now isn't the depth's; the 4th value says when it's from)
  local stale = it and it.dt and it.seen and it.dt < it.seen
  return levels, (not stale) and it and it.qty or nil, false, it and it.dt
end

-- read the game's current results for this item
function L:Read(id)
  local ca = CA()
  if not (ca and ca.GetNumCommoditySearchResults and ca.GetCommoditySearchResultInfo) then return nil end
  local ok, n = pcall(ca.GetNumCommoditySearchResults, id)
  if not ok or not n or n == 0 then return nil end
  local rows = {}
  for i = 1, n do
    local ok2, info = pcall(ca.GetCommoditySearchResultInfo, id, i)
    if ok2 and info and info.unitPrice then rows[#rows + 1] = info end
  end
  local levels, listed = L.Group(rows)
  return levels, listed
end

-- One gear auction, shaped like a commodity row so L.Group can price it.
-- buyoutAmount is the auction's total. containsOwnerItem is how the item search
-- says the auction is yours (a commodity row says the same thing with numOwnerItems).
local function itemRow(info)
  local q, total = info.quantity, info.buyoutAmount
  if not q or q <= 0 or not total or total <= 0 then return nil end
  local unit = math.floor(total / q)
  if unit <= 0 then return nil end
  return { unitPrice = unit, quantity = q, numOwnerItems = info.containsOwnerItem and q or 0 }
end

-- The game's current item-search results for this itemKey. nil when they can't be read
-- (a real empty book is an empty ladder, so the chart stops waiting).
function L:ReadItem(itemKey)
  local ca = CA()
  if not (itemKey and ca and ca.GetNumItemSearchResults and ca.GetItemSearchResultInfo) then return nil end
  local ok, n = pcall(ca.GetNumItemSearchResults, itemKey)
  if not ok or type(n) ~= "number" then return nil end
  local rows = {}
  for i = 1, n do
    local ok2, info = pcall(ca.GetItemSearchResultInfo, itemKey, i)
    local row = ok2 and info and itemRow(info)
    if row then rows[#rows + 1] = row end
  end
  local levels, listed = L.Group(rows)
  return levels, listed
end

local function searchReady()
  local ca = CA()
  if ca and ca.IsThrottledMessageSystemReady then
    local ok, ready = pcall(ca.IsThrottledMessageSystemReady)
    return not ok or ready
  end
  return true
end

-- itemID -> true while RefreshItemSearchResults might still report an empty list.
-- Declared up here: the refresh can fire the results event before it returns.
local refreshAwait = {}

-- The itemKey a gear search came back with. Refresh that book only while the game
-- still has it; a dropped search is a new query. Never the commodity API.
function L:LoadItem(id, now)
  local ca = CA()
  local key = self.live[id] and self.live[id].itemKey
  if not (ca and key) then return false end
  local cached = true
  if ca.HasSearchResults then
    local ok, has = pcall(ca.HasSearchResults, key)
    if ok then cached = has and true or false end
  end
  local sent = false
  if cached and ca.RefreshItemSearchResults then
    -- Set before the call: the empty update can fire inside the refresh.
    refreshAwait[id] = true
    sent = pcall(ca.RefreshItemSearchResults, key)
    if not sent then refreshAwait[id] = nil end
  end
  if not sent and ca.SendSearchQuery then
    refreshAwait[id] = nil
    sent = pcall(ca.SendSearchQuery, key, {}, false)
  end
  if sent then self.asked[id] = now end
  return sent
end

-- Ask the AH for this item's listings. A stackable good answers with
-- COMMODITY_SEARCH_RESULTS_UPDATED; gear answers with ITEM_SEARCH_RESULTS_UPDATED.
-- auto: only if they haven't been asked for in the last AUTO_EVERY seconds.
function L:Load(id, auto)
  local ca = CA()
  if not (id and FI.ahOpen and ca) then return false end
  local now = GetTime()
  if auto and self.asked[id] and now - self.asked[id] < self.AUTO_EVERY then return false end
  if not searchReady() then return false end
  local lv = self.live[id]
  if lv and lv.itemKey then return self:LoadItem(id, now) end
  local sent = false
  if self.live[id] and ca.RefreshCommoditySearchResults then
    sent = pcall(ca.RefreshCommoditySearchResults, id)
  end
  if not sent and ca.SendSearchQuery and ca.MakeItemKey then
    local ok, key = pcall(ca.MakeItemKey, id)
    sent = ok and key ~= nil and pcall(ca.SendSearchQuery, key, {}, false) or false
  end
  if sent then self.asked[id] = now end
  return sent
end

FI:On("COMMODITY_SEARCH_RESULTS_UPDATED", function(_, id)
  if not id then return end
  local levels, listed = L:Read(id)
  if levels then
    L.live[id] = { t = GetTime(), levels = levels, listed = listed }
  else
    L.live[id] = { t = GetTime(), levels = {}, listed = 0 }
  end
  FI:Fire("FI_LADDER", id)
end)

-- Item searches arrive a page at a time. The added-results event can fire inside
-- the request for the next page, so a book that never says it is complete stops here.
local MAX_ITEM_PAGES = 50
local itemPages = 0

local function copyKey(key)
  if type(key) ~= "table" or type(key.itemID) ~= "number" then return nil end
  return {
    itemID = key.itemID,
    itemLevel = key.itemLevel or 0,
    itemSuffix = key.itemSuffix or 0,
    battlePetSpeciesID = key.battlePetSpeciesID or 0,
  }
end

local function sameKey(a, b)
  return a and b and a.itemID == b.itemID
    and (a.itemLevel or 0) == (b.itemLevel or 0)
    and (a.itemSuffix or 0) == (b.itemSuffix or 0)
    and (a.battlePetSpeciesID or 0) == (b.battlePetSpeciesID or 0)
end

local function itemFull(itemKey)
  local ca = CA()
  if not (ca and ca.HasFullItemSearchResults) then return true end
  local ok, full = pcall(ca.HasFullItemSearchResults, itemKey)
  return ok and full == true
end

local function cacheGone(itemKey)
  local ca = CA()
  if not (ca and ca.HasSearchResults) then return false end
  local ok, has = pcall(ca.HasSearchResults, itemKey)
  return ok and not has
end

-- keep, again: an empty read that must not replace a book which still has rows,
-- and whether that book should be fetched with SendSearchQuery.
local function emptyKeepsBook(prev, key, fromRefresh)
  if not sameKey(prev.itemKey, key) or not itemFull(key) then return true, false end
  if fromRefresh or cacheGone(key) then return true, true end
  return false, false
end

local function researchItem(id, key)
  local ca = CA()
  if not (ca and ca.SendSearchQuery and searchReady()) then return false end
  local sent = pcall(ca.SendSearchQuery, key, {}, false)
  if sent then L.asked[id] = GetTime() end
  return sent
end

local function requestMoreItems(itemKey)
  if itemPages >= MAX_ITEM_PAGES or not FI.ahOpen then return end
  local ca = CA()
  if not (ca and ca.HasFullItemSearchResults and ca.RequestMoreItemSearchResults) then return end
  if not searchReady() then return end
  local ok, full = pcall(ca.HasFullItemSearchResults, itemKey)
  if not ok or full ~= false then return end
  itemPages = itemPages + 1
  pcall(ca.RequestMoreItemSearchResults, itemKey)
end

-- key is the event's itemKey. Results are stored under itemID, which is what the Chart looks up.
-- A refresh often reports 0 rows (the cached search was cleared or dropped) before, or
-- instead of, the listings that are still on the house. Keep that book and ask again
-- with SendSearchQuery. A finished empty read that is not one of those refreshes is
-- a market with nothing listed.
local function itemResults(event, itemKey)
  if not FI.ahOpen then return end
  if event == "ITEM_SEARCH_RESULTS_UPDATED" then itemPages = 0 end
  local key = copyKey(itemKey)
  if not key then return end
  local levels, listed = L:ReadItem(key)
  if not levels then return end
  local id = key.itemID
  local prev = L.live[id]
  local fromRefresh = refreshAwait[id] and true or false
  if (listed or 0) == 0 and prev and (prev.listed or 0) > 0 then
    local keep, again = emptyKeepsBook(prev, key, fromRefresh)
    if keep then
      if again then
        refreshAwait[id] = nil
        if not researchItem(id, prev.itemKey) then refreshAwait[id] = true end
      end
      return
    end
  end
  refreshAwait[id] = nil
  L.live[id] = { t = GetTime(), levels = levels, listed = listed, itemKey = key }
  FI:Fire("FI_LADDER", id)
  requestMoreItems(key)
end
FI:On("ITEM_SEARCH_RESULTS_UPDATED", itemResults)
FI:On("ITEM_SEARCH_RESULTS_ADDED", itemResults)

-- ---------------------------------------------------------------------------
-- Buying: click a level (L:Buy), the game quotes, click Buy (L:Confirm)
-- ---------------------------------------------------------------------------
local function clear(why)
  L.order = nil
  FI:Fire("FI_LADDER", why)
end

function L:Cancel()
  local o = self.order
  if not o then return end
  local ca = CA()
  if o.state ~= "buying" and ca and ca.CancelCommoditiesPurchase then pcall(ca.CancelCommoditiesPurchase) end
  clear("cancelled")
end

-- First click: ask the game to price everything up to level i. Returns false and a
-- reason it can't.
function L:Buy(id, i)
  local ca = CA()
  if not FI.ahOpen then return false, "Open the Auction House to buy from the ladder." end
  if not (ca and ca.StartCommoditiesPurchase and ca.ConfirmCommoditiesPurchase) then
    return false, "This client can't buy from an addon's list. Buy at the Auction House itself."
  end
  local live = self:Live(id)
  if not live then return false, "Loading live listings first: click again in a moment." end
  if live.itemKey then return false, "Buy gear at the Auction House. The ladder only buys stackable goods." end
  local lv = live.levels[i]
  if not lv then return false, nil end
  local qty, cost = L.UpTo(live.levels, i)
  if qty <= 0 then return false, "Everything up to that price is yours." end
  if GetMoney and GetMoney() < cost then
    return false, ("That's %s for %s, more than you have (%s)."):format(FI.Money(cost), FI.Number(qty), FI.Money(GetMoney()))
  end
  if self.order then self:Cancel() end
  local ok = pcall(ca.StartCommoditiesPurchase, id, qty)
  if not ok then return false, "The game wouldn't price that purchase. Try again." end
  local o = { id = id, qty = qty, upTo = lv.price, est = cost, t = GetTime(), state = "pricing" }
  self.order = o
  FI:Fire("FI_LADDER", "pricing")
  -- a quote that sits unconfirmed is let go, so a later click can't buy at it
  C_Timer.After(self.QUOTE_TIMEOUT, function()
    if self.order == o and o.state ~= "buying" then self:Cancel() end
  end)
  return true
end

-- Second click, on the game's quote: buy. Must come from your own click.
function L:Confirm()
  local o = self.order
  if not (o and o.state == "ready") then return false end
  local ca = CA()
  local ok = pcall(ca.ConfirmCommoditiesPurchase, o.id, o.qty)
  if not ok then
    clear("failed")
    return false
  end
  o.state = "buying"
  FI:Fire("FI_LADDER", "buying")
  return true
end

-- has the price moved up since the ladder showed it?
function L.Moved(o)
  return o and o.quote and o.est and o.est > 0 and o.quote.total > o.est * L.MOVED or false
end

FI:On("COMMODITY_PRICE_UPDATED", function(_, unit, total)
  local o = L.order
  if not o or o.state == "buying" or type(unit) ~= "number" then return end
  o.quote = { unit = unit, total = type(total) == "number" and total or unit * o.qty }
  o.state = "ready"
  FI:Fire("FI_LADDER", "quote")
end)
FI:On("COMMODITY_PRICE_UNAVAILABLE", function()
  local o = L.order
  if not o or o.state == "buying" then return end
  FI:Print("%s: those listings are gone. The ladder is refreshing.", FI:ItemLink(o.id) or FI:ItemName(o.id))
  clear("gone")
  L:Load(o.id)
end)

local function done(event)
  local o = L.order
  if not o or o.state ~= "buying" then return end
  if event == "COMMODITY_PURCHASE_SUCCEEDED" then
    FI:Print("Bought %s x%s for %s.", FI:ItemLink(o.id) or FI:ItemName(o.id), FI.Number(o.qty),
      FI.Money(o.quote and o.quote.total or o.est))
  else
    FI:Print("Couldn't buy %s: the listings changed. The ladder is refreshing.", FI:ItemLink(o.id) or FI:ItemName(o.id))
  end
  clear(event == "COMMODITY_PURCHASE_SUCCEEDED" and "bought" or "failed")
  -- the list on screen is out of date now
  C_Timer.After(0.5, function() L:Load(o.id) end)
end
FI:On("COMMODITY_PURCHASE_SUCCEEDED", done)
FI:On("COMMODITY_PURCHASE_FAILED", done)

FI:On("FI_AH_CLOSED", function()
  L.order = nil
  wipe(L.live)
  wipe(L.asked)
  for k in pairs(refreshAwait) do refreshAwait[k] = nil end
  FI:Fire("FI_LADDER", "closed")
end)

-- ---------------------------------------------------------------------------
-- Posting: right-click a level
-- ---------------------------------------------------------------------------
-- Posts your stack of the item just under level i, with its sell preset's stack size
-- and duration if it has one (all of it, medium, otherwise). A price far under the
-- market price needs a second right-click, like /goon sell.
function L:Post(id, i)
  if not FI.ahOpen then return FI:Print("Open the Auction House to post from the ladder.") end
  local levels = self:Levels(id, FI:Item(id))
  local price = L.PostPrice(levels, i)
  if not price then return end
  local preset = FI.Sell:Presets()[id]
  local n = FI.Sell:PostNow(id, price, preset and preset.qty, preset and preset.dur or 2, true)
  if n then C_Timer.After(1, function() L:Load(id) end) end
end

-- /goon ladder debug: what the ladder can do on this client
function L:Debug()
  local ca = CA() or {}
  local function has(name) return ca[name] and "yes" or "no" end
  FI:Print("Ladder: AH %s; live results %s; buy %s/%s; refresh %s; search %s.", FI.ahOpen and "open" or "closed",
    has("GetCommoditySearchResultInfo"), has("StartCommoditiesPurchase"), has("ConfirmCommoditiesPurchase"),
    has("RefreshCommoditySearchResults"), has("SendSearchQuery"))
  FI:Print("Item search: results %s, refresh %s, more %s.",
    has("GetItemSearchResultInfo"), has("RefreshItemSearchResults"), has("RequestMoreItemSearchResults"))
  local id = FI.ChartTab and FI.ChartTab.itemID
  if not id then
    FI:Print("No item on the Chart.")
  else
    local live, name = self.live[id], FI:ItemName(id) or tostring(id)
    if not live then
      FI:Print("%s: no live listings stored.", name)
    else
      local age = math.max(0, GetTime() - (live.t or 0))
      FI:Print("%s: %s listings, %s listed, %s old.", name, live.itemKey and "item" or "commodity",
        FI.Number(live.listed or 0), FI.Duration(age))
    end
  end
  local o = self.order
  if o then
    FI:Print("Order: %s x%s up to %s, %s%s.", FI:ItemName(o.id) or o.id, o.qty, FI.Money(o.upTo), o.state,
      o.quote and (", quoted " .. FI.Money(o.quote.total)) or "")
  end
end
