-- Two saved copies of a market merged at login (Markets.lua's mergeMarket, the real one):
-- named watchlists are joined by name; the newer copy's active list is kept, also when
-- it never wrote one (it was on its first list then); a copy saved before named lists
-- has its watched items as its "Watchlist" list, not on whichever list is active; and
-- after the merge the lists and realm.watch hold the same items.
local fi = dofile("tools/tests/addon.lua")
fi.load("History")
fi.Pack = { Clean = function() end }
fi.load("Sync")
fi.load("Markets")
fi.load("Alerts")
local A, merge = fi.Alerts, fi.Markets.MergeMarket
assert(merge, "Markets.MergeMarket")
local home
function fi:Market() return home end
function fi:Realm() return home end
function fi:ItemName(id) return "Item " .. id end

local function join(t) return table.concat(t, ",") end
local function lists()
  local out = {}
  for i, name in ipairs(A:WatchlistNames()) do out[i] = name .. ": " .. join(A:WatchlistItems(name)) end
  return table.concat(out, " | ")
end
local function watch(...)
  local w = {}
  for i, id in ipairs({ ... }) do w[id] = { added = i } end
  return w
end
local function same()
  local on, n = {}, 0
  for _, l in ipairs(home.watchlists) do for _, id in ipairs(l.items) do on[id] = true end end
  for id in pairs(home.watch) do
    assert(on[id], "watched but on no list: " .. id)
    n = n + 1
  end
  for id in pairs(on) do assert(home.watch[id], "on a list but not watched: " .. id) end
end

-- --- both copies have lists: joined by name, the newer copy's first -------------------
local dst = { items = {}, lastScan = 100, watch = watch(1, 2, 3),
  watchlists = { { name = "Watchlist", items = { 1, 2 } }, { name = "Ores", items = { 3 } } }, activeWatchlist = "Ores" }
local src = { items = {}, lastScan = 200, watch = watch(2, 4, 5),
  watchlists = { { name = "Herbs", items = { 4 } }, { name = "watchlist", items = { 2, 5 } } }, activeWatchlist = "Herbs" }
merge(dst, src)
home = dst
assert(lists() == "Herbs: 4 | watchlist: 2,5,1 | Ores: 3", lists())
assert(A:ActiveWatchlist() == "Herbs", "the newer copy's active list: " .. A:ActiveWatchlist())
same()

-- --- the newer copy never switched lists (no active name saved): its first list -------
dst = { items = {}, lastScan = 100, watch = watch(1),
  watchlists = { { name = "Old A", items = {} }, { name = "Old B", items = { 1 } } }, activeWatchlist = "Old B" }
src = { items = {}, lastScan = 200, watch = watch(2),
  watchlists = { { name = "New A", items = { 2 } }, { name = "New B", items = {} } } }
merge(dst, src)
home = dst
assert(A:ActiveWatchlist() == "New A", "not the older copy's: " .. A:ActiveWatchlist())
assert(home.activeWatchlist == "New A")
same()
-- the older copy is the one merged in: the kept copy's active list stays
dst = { items = {}, lastScan = 300, watch = watch(1),
  watchlists = { { name = "Mine", items = { 1 } }, { name = "Mine 2", items = {} } }, activeWatchlist = "Mine 2" }
src = { items = {}, lastScan = 200, watch = watch(2), watchlists = { { name = "Theirs", items = { 2 } } }, activeWatchlist = "Theirs" }
merge(dst, src)
home = dst
assert(A:ActiveWatchlist() == "Mine 2" and lists() == "Mine: 1 | Mine 2:  | Theirs: 2", lists())

-- --- a copy from before named lists: its items are its "Watchlist" list ---------------
-- (they used to land on whichever list was active)
dst = { items = {}, lastScan = 300, watch = watch(1, 2),
  watchlists = { { name = "Watchlist", items = { 1 } }, { name = "Flips", items = { 2 } } }, activeWatchlist = "Flips" }
src = { items = {}, lastScan = 200, watch = watch(8, 9) }
merge(dst, src)
home = dst
assert(lists() == "Watchlist: 1,8,9 | Flips: 2", lists())
assert(A:ActiveWatchlist() == "Flips")
same()
-- the other way round: the copy without lists is the one kept
dst = { items = {}, lastScan = 100, watch = watch(8, 9) }
src = { items = {}, lastScan = 200, watch = watch(1, 2),
  watchlists = { { name = "Flips", items = { 2 } }, { name = "Bars", items = { 1 } } }, activeWatchlist = "Bars" }
merge(dst, src)
home = dst
assert(lists() == "Flips: 2 | Bars: 1 | Watchlist: 8,9", lists())
assert(A:ActiveWatchlist() == "Bars")
same()
-- with a list of that name already: joined into it
dst = { items = {}, lastScan = 100, watch = watch(8) }
src = { items = {}, lastScan = 200, watch = watch(1), watchlists = { { name = "WATCHLIST", items = { 1 } } } }
merge(dst, src)
home = dst
assert(lists() == "WATCHLIST: 1,8", lists())

-- --- neither copy has lists: none made by the merge (made on first use, from watch) ---
dst = { items = {}, lastScan = 100, watch = watch(1) }
src = { items = {}, lastScan = 200, watch = watch(2) }
merge(dst, src)
assert(dst.watchlists == nil)
home = dst
assert(A:WatchlistNames()[1] == "Watchlist" and #A:WatchlistItems() == 2)
same()

-- --- merged again in the same session: the lists are checked again --------------------
-- (the merge always gives a new table, so what was checked before isn't trusted)
local again = { items = {}, lastScan = 50, watch = watch(77), watchlists = { { name = "Late", items = { 77 } } } }
merge(dst, again)
assert(join(A:WatchlistNames()) == "Watchlist,Late" and join(A:WatchlistItems("Late")) == "77", lists())
same()

print("ok")
