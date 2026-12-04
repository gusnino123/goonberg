-- Run from the repository root with luajit tools/tests/loot_rows.lua.
local worker, events, due = nil, {}, {}
local realm = { lastScan = 100, price = 10000 }
local loaded, lookups = false, {}
local fi = { db = {}, Realm = function() return realm end, ItemName = function() end }
function fi:On(key, cb) events[key] = cb end
function fi:Fire(key, ...) if events[key] then events[key](key, ...) end end
function fi:Debounce(key, _, cb) due[key] = cb end
function fi:WorkUntil() return 0 end -- one checkpoint at a time
function fi:Item(_, market) return { mkt = market.price, qty = 8 } end
function fi.GetItemInfo(id)
  lookups[id] = (lookups[id] or 0) + 1
  if id ~= 2 or loaded then return "Item " .. id, nil, 3, nil, 19, nil, nil, nil, "INVTYPE_HEAD", nil, 0, 4, nil, 2 end
end
-- luacheck: push ignore 111 121 122
debugprofilestop = function() return 1 end
CreateFrame = function()
  worker = { Hide = function(s) s.shown = false end, Show = function(s) s.shown = true end,
    SetScript = function(s, k, cb) s[k] = cb end }
  return worker
end
-- luacheck: pop
assert(loadfile("Loot.lua"))("GT", fi)
local loot = fi.Loot
loot.sources = {
  { name = "Boss A", key = "a", instance = "Dungeon", items = { 1, 2 }, listed = { [1] = .1 } },
  { name = "Boss B", key = "b", instance = "Dungeon", items = { 1 }, listed = { [1] = .2 } },
}
local function drain()
  for _ = 1, 200 do
    if not worker.shown then return end
    worker:OnUpdate()
  end
  error("loot build did not finish")
end
assert(loot:RowsAsync() == nil and not next(lookups))
while not lookups[2] do worker:OnUpdate() end
loaded = true
fi:Fire("GET_ITEM_INFO_RECEIVED", 2, true) -- arrives while the first pass is suspended
drain()
assert(#loot:RowsAsync() == 2 and loot.pendingItems == 1 and lookups[1] == 1)
assert(due.lootItems)()
due.lootItems = nil
assert(not loot:RowsAsync())
drain()
local rows = loot:RowsAsync()
assert(#rows == 3 and rows[1].chance == .1 and rows[3].chance == .2)
fi:Fire("FI_ITEM_LOADED", 999)
assert(not due.lootItems and loot:RowsAsync() == rows)

fi:Fire("FI_DATA_MERGED")
assert(not loot:RowsAsync())
worker:OnUpdate()
realm = { lastScan = 100, price = 20000 }
fi:Fire("FI_MARKET_CHANGED")
assert(not loot:RowsAsync())
drain()
assert(loot:Rows()[1].price == 20000 and loot:Dungeons()[1].perClear == 6000)

-- Drive the visible tab with eight unresolved IDs and repeated item-load signals.
local function widget()
  return {
    SetShown = function(s, value) s.shown = value end, Hide = function(s) s.shown = false end,
    SetText = function(s, value) s.text = value end, SetLabel = function(s, value) s.label = value end,
    SetCount = function(s, value) s.count = value end,
  }
end
local noop = function() end
fi.Widgets = { MoneyColumn = function() return { Fit = noop } end, SortRows = noop }
fi.Number = tostring
assert(loadfile("UI/Loot.lua"))("GT", fi)
local tab = fi.LootTab
tab.frame = { IsVisible = function() return true end }
for _, key in ipairs({ "itemHead", "dungeonHead", "filterChoice", "dungeonChip", "list", "collapseAll", "footer", "empty" }) do
  tab[key] = widget()
end
local function flush(key)
  local callback = due[key]
  due[key] = nil
  if callback then callback() end
end
local getInfo, available, probes = fi.GetItemInfo, {}, 0
function fi.GetItemInfo(id)
  if id <= 2 or available[id] then return getInfo(id) end
  probes = probes + 1
  fi:Fire("GET_ITEM_INFO_RECEIVED", id, true)
end
function fi:ItemName(id) self:Fire("FI_ITEM_LOADED", id) end -- even though full info still isn't readable
loot.sources[1].items = { 1, 2, 3, 4, 5, 6, 7, 8, 9, 10 }
loot.sources[2].items = { 1, 3 } -- one missing item drops from two bosses
fi:Fire("FI_DATA_MERGED")
tab:Refresh()
drain()
flush("lootRefresh")
local firstRows, firstFooter = loot.cache, tab.footer.text
assert(firstFooter:find("Item details unavailable for 8 items", 1, true))
assert(tab.collapseAll.shown and tab.list.count > 0)
flush("lootItems")
fi:Fire("GET_ITEM_INFO_RECEIVED", 3, false)
assert(not due.lootItems)
for _ = 1, 50 do
  for id = 3, 10 do
    fi:Fire("GET_ITEM_INFO_RECEIVED", id, false)
    fi:Fire("GET_ITEM_INFO_RECEIVED", id, true)
    fi:Fire("FI_ITEM_LOADED", id)
  end
  flush("lootItems")
  flush("lootRefresh")
  assert(loot.cache == firstRows and not loot.job, "unavailable item started a full loot rebuild")
  assert(tab.collapseAll.shown and tab.footer.text == firstFooter)
end
assert(loot.pendingItems == 8, "count pending item IDs once across sources")
-- On clients with a cache-only check, idle notifications need no additional lookups.
-- luacheck: ignore 111
C_Item = { IsItemDataCachedByID = function(id) return available[id] == true end }
local before = probes
for id = 3, 10 do fi:Fire("FI_ITEM_LOADED", id) end
flush("lootItems")
assert(probes == before and not due.lootItems)
available[3] = true
fi:Fire("GET_ITEM_INFO_RECEIVED", 3, true)
flush("lootItems")
flush("lootRefresh")
assert(loot.job and tab.collapseAll.shown and tab.footer.text == firstFooter)
tab.expanded.Dungeon = true
tab:Refresh()
assert(tab.collapseAll.label == "Collapse all" and tab.list.count == 4)
tab.view = "Dungeons"
tab:Refresh()
assert(not tab.collapseAll.shown and tab.list.count == 1)
tab.view = "Items"
drain()
flush("lootRefresh")
assert(loot.pendingItems == 7 and tab.list.count == 6 and tab.collapseAll.shown)
assert(tab.footer.text:find("Item details unavailable for 7 items", 1, true))
realm = { lastScan = 100, price = 30000 }
fi:Fire("FI_MARKET_CHANGED")
tab:Refresh()
assert(tab.list.count == 0 and not tab.collapseAll.shown, "previous market shown during a switch")
drain()
flush("lootRefresh")
assert(tab.list.count == 6 and loot:Rows()[1].price == 30000)
print("Loot item arrivals, steady controls during refreshes and market switches passed.")
