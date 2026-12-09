-- Named watchlists: the one watchlist saved before (realm.watch) becomes a list called
-- "Watchlist"; lists are created, renamed and deleted by name; an item on another list
-- keeps its alerts when it's taken off one; /goon watch adds to the active list and
-- /goon unwatch takes an item off every list; the lists together are realm.watch.
local fi, env = dofile("tools/tests/addon.lua")
local now = 1800000000
env.time = function() return now end
local home = { items = {}, watch = {} }
local neutral = setmetatable({ items = {} }, {
  __index = function(_, k) if k == "watch" or k == "watchlists" or k == "activeWatchlist" then return home[k] end end,
})
function fi:Market(which) return which == "neutral" and neutral or home end
function fi:Realm() return self:Market(self.market) end
function fi:ItemName(id) return "Item " .. id end
function fi:ItemLink() return nil end
local printed = {}
function fi:Print(fmt, ...) printed[#printed + 1] = fmt:format(...) end
fi.Money = function(c) return tostring(c) .. "c" end
fi.load("Alerts")
local A = fi.Alerts

local function join(t) return table.concat(t, ",") end
local function union()
  local seen, out = {}, {}
  for _, l in ipairs(home.watchlists or {}) do
    for _, id in ipairs(l.items) do
      if not seen[id] then seen[id] = true; out[#out + 1] = id end
    end
  end
  table.sort(out)
  return join(out)
end
local function watched()
  local out = {}
  for id in pairs(home.watch) do out[#out + 1] = id end
  table.sort(out)
  return join(out)
end
local function same(what)
  assert(union() == watched(), ("%s: lists hold [%s], realm.watch [%s]"):format(what, union(), watched()))
end

-- --- migration: the old single watchlist ------------------------------------------
home.watch = { [2589] = { added = now - 300 }, [2592] = { added = now - 900, below = 50 }, [4306] = { added = now - 600 } }
assert(join(A:WatchlistNames()) == "Watchlist", join(A:WatchlistNames()))
assert(join(A:WatchlistItems()) == "2592,4306,2589", "oldest first: " .. join(A:WatchlistItems()))
assert(A:ActiveWatchlist() == "Watchlist")
assert(home.watch[2592].below == 50, "migration keeps alerts")
same("migration")

-- --- create, rename: names trimmed, unique whatever their capitals -----------------
assert(A:CreateWatchlist("  Flips  "))
local ok, why = A:CreateWatchlist("flips")
assert(not ok and why == "exists", tostring(why))
ok, why = A:CreateWatchlist("   ")
assert(not ok and why == "empty", tostring(why))
ok, why = A:CreateWatchlist(string.rep("x", 33))
assert(not ok and why == "long", tostring(why))
assert(A:CreateWatchlist(string.rep("x", 32)))
assert(A:CreateWatchlist("|cffff0000Herbs|r"))
assert(join(A:WatchlistNames()) == "Watchlist,Flips," .. string.rep("x", 32) .. ",Herbs", join(A:WatchlistNames()))
ok, why = A:RenameWatchlist("Herbs", "FLIPS")
assert(not ok and why == "exists", tostring(why))
ok, why = A:RenameWatchlist("Nope", "X")
assert(not ok and why == "missing", tostring(why))
assert(A:RenameWatchlist("herbs", "Herbs & ore"))
assert(A:RenameWatchlist("flips", "Flips")) -- its own name in other capitals
assert(join(A:WatchlistNames()) == "Watchlist,Flips," .. string.rep("x", 32) .. ",Herbs & ore", join(A:WatchlistNames()))

-- --- active list: /goon watch adds to it ------------------------------------------
assert(A:SetActiveWatchlist("flips"))
assert(A:ActiveWatchlist() == "Flips")
assert(not A:SetActiveWatchlist("Nope"))
printed = {}
A:Watch(2589) -- watched already, on "Watchlist": now on "Flips" too
assert(#printed == 0, "already watched: no second chat line")
A:Watch(2770)
assert(#printed == 1 and printed[1] == "Watching Item 2770.", join(printed))
assert(join(A:WatchlistItems("Flips")) == "2589,2770", join(A:WatchlistItems("Flips")))
assert(join(A:WatchlistsOf(2589)) == "Watchlist,Flips", join(A:WatchlistsOf(2589)))
same("/goon watch")

-- renaming the active list keeps it active
assert(A:RenameWatchlist("Flips", "Flipping"))
assert(A:ActiveWatchlist() == "Flipping")

-- an alert on an item not watched yet watches it, on the active list
A:SetAlert(2771, "below", 100)
assert(join(A:WatchlistItems("Flipping")) == "2589,2770,2771", join(A:WatchlistItems("Flipping")))
same("alert")

-- --- taken off one list: still watched, alerts kept --------------------------------
home.watch[2589].above = 900
assert(A:RemoveFromWatchlist("Watchlist", 2589))
assert(A:IsWatched(2589) and home.watch[2589].above == 900, "on Flipping still: watched, alert kept")
assert(join(A:WatchlistsOf(2589)) == "Flipping")
assert(not A:RemoveFromWatchlist("Watchlist", 2589))
-- off its last list: not watched any more
assert(A:RemoveFromWatchlist("Flipping", 2589))
assert(not A:IsWatched(2589))
same("remove from list")

-- --- delete a list ------------------------------------------------------------------
assert(A:AddToWatchlist("Watchlist", 2589))
assert(A:AddToWatchlist("Watchlist", 2772))
home.watch[2589].above = 900
ok, why = A:DeleteWatchlist("Flipping")
assert(ok, tostring(why))
-- 2770 and 2771 were only on Flipping; 2589 is on Watchlist and stays watched
assert(not A:IsWatched(2770) and not A:IsWatched(2771), "only on the deleted list")
assert(A:IsWatched(2589) and home.watch[2589].above == 900)
assert(A:ActiveWatchlist() == string.rep("x", 32), "the active list was deleted: the one after it, " .. A:ActiveWatchlist())
same("delete list")

-- the last list stays
assert(A:DeleteWatchlist(string.rep("x", 32)))
assert(A:DeleteWatchlist("Herbs & ore"))
ok, why = A:DeleteWatchlist("Watchlist")
assert(not ok and why == "last", tostring(why))
assert(join(A:WatchlistNames()) == "Watchlist")

-- --- /goon unwatch takes an item off every list -------------------------------------
assert(A:CreateWatchlist("Second"))
assert(A:AddToWatchlist("Second", 2772))
assert(join(A:WatchlistsOf(2772)) == "Watchlist,Second")
printed = {}
A:Unwatch(2772)
assert(#printed == 1 and printed[1] == "Stopped watching Item 2772.", join(printed))
assert(join(A:WatchlistsOf(2772)) == "", join(A:WatchlistsOf(2772)))
assert(not A:IsWatched(2772))
same("/goon unwatch")

-- the neutral AH on screen: the same lists (they're your faction's)
fi.market = "neutral"
assert(join(A:WatchlistNames()) == "Watchlist,Second")
fi.market = "home"

-- a copy of a list's items: sorting it doesn't reorder the saved list
local copy = A:WatchlistItems("Watchlist")
table.sort(copy, function(a, b) return a > b end)
assert(join(A:WatchlistItems("Watchlist")) == "2592,4306,2589", join(A:WatchlistItems("Watchlist")))

-- --- two saved copies merged at login (Markets.lua) --------------------------------
-- lists go by name: "Watchlist" in both copies is one list; each copy's other list stays
local merged = A.MergeWatchlists(
  { { name = "Watchlist", items = { 1, 2 } }, { name = "Ores", items = { 3 } } },
  { { name = "Herbs", items = { 4 } }, { name = "watchlist", items = { 2, 5 } } })
local names, items = {}, {}
for i, l in ipairs(merged) do names[i] = l.name; items[i] = l.name .. ": " .. join(l.items) end
assert(join(names) == "Watchlist,Ores,Herbs", join(names))
assert(join(items) == "Watchlist: 1,2,5,Ores: 3,Herbs: 4", join(items))
-- one copy without lists: the other's, as a new table (so they're checked against
-- realm.watch again), and nothing at all from two copies without
local function flat(lists)
  local out = {}
  for i, l in ipairs(lists) do out[i] = l.name .. ": " .. join(l.items) end
  return join(out)
end
local alone = A.MergeWatchlists(nil, merged)
assert(alone ~= merged and flat(alone) == flat(merged), flat(alone))
alone = A.MergeWatchlists(merged, nil)
assert(alone ~= merged and flat(alone) == flat(merged), flat(alone))
assert(A.MergeWatchlists(nil, nil) == nil)

-- the older copy never had named lists: its watched items are on no list, and go on
-- the active list the next time the lists are read
home.watchlists = { { name = "Watchlist", items = { 2592 } }, { name = "Second", items = { 4306 } } }
home.activeWatchlist = "Second"
home.watch = { [2592] = { added = 1 }, [4306] = { added = 2 }, [2770] = { added = 3, below = 5 } }
A.RecheckWatchlists() -- (a new session: the saved data was changed from outside)
assert(join(A:WatchlistItems("Second")) == "4306,2770", join(A:WatchlistItems("Second")))
assert(home.watch[2770].below == 5)
same("merged copies")

-- an older version of the add-on unwatched an item: it's off realm.watch, so it leaves
-- the lists too
home.watch[4306] = nil
A.RecheckWatchlists()
assert(join(A:WatchlistItems("Second")) == "2770", join(A:WatchlistItems("Second")))
same("unwatched by an older version")

-- --- the lists are checked once a session, not on every read ------------------------
-- (five 1,000-item lists took 42 ms a read when every read rebuilt them)
local big = {}
home.watch = {}
for n = 1, 5 do
  local items = {}
  for i = 1, 1000 do
    local id = n * 10000 + i
    items[i] = id
    home.watch[id] = { added = i }
  end
  -- (and every item twice, as two saved copies joined can leave them)
  for i = 1, 1000 do items[1000 + i] = items[i] end
  big[n] = { name = "Big " .. n, items = items }
end
home.watchlists, home.activeWatchlist = big, nil
A.RecheckWatchlists()
assert(#A:WatchlistItems("Big 3") == 1000, "duplicates dropped: " .. #A:WatchlistItems("Big 3"))
local kept = home.watchlists
assert(kept ~= big, "checked into a table of its own")
local items3 = kept[3].items
for _ = 1, 50 do
  A:WatchlistNames(); A:ActiveWatchlist(); A:Watchlists(); A:OnWatchlist(nil, 10001); A:WatchlistsOf(30001)
end
assert(home.watchlists == kept and kept[3].items == items3, "reads don't rebuild the lists")
assert(A:AddToWatchlist("Big 3", 77) and home.watchlists == kept and #kept[3].items == 1001)
same("big lists")
local sum = A:Watchlists()
assert(#sum == 5 and sum[3].name == "Big 3" and sum[3].count == 1001 and sum[1].active and not sum[3].active)
assert(A:OnWatchlist("Big 3", 77) and not A:OnWatchlist("Big 2", 77) and not A:OnWatchlist("Nope", 77))

-- --- the active list is always written, and names a list there is ---------------------
assert(home.activeWatchlist == "Big 1", "written on the first check: " .. tostring(home.activeWatchlist))
home.watchlists = { { name = "One", items = {} }, { name = "Two", items = {} } }
home.activeWatchlist, home.watch = "Gone", {}
A.RecheckWatchlists()
assert(A:ActiveWatchlist() == "One" and home.activeWatchlist == "One", tostring(home.activeWatchlist))
-- a list of the stale name made later isn't suddenly the active one
assert(A:CreateWatchlist("Gone"))
assert(A:ActiveWatchlist() == "One", A:ActiveWatchlist())

-- --- item IDs: whole numbers from 1 up -------------------------------------------------
printed = {}
assert(A:Watch(0) == false and A:Watch(-5) == false and A:Watch(1.5) == false and A:Watch("12") == false)
assert(not A:AddToWatchlist("One", 0) and not A:AddToWatchlist("One", 2.5) and not A:AddToWatchlist("One", 2 ^ 40))
assert(#printed == 0 and next(home.watch) == nil and #A:WatchlistItems("One") == 0, "nothing watched")
-- and what a saved copy holds that isn't one is dropped
home.watchlists = { { name = "One", items = { 0, 5, "x", 5.5, 6, -1 } } }
home.watch = { [5] = { added = 1 }, [6] = { added = 2 }, [0] = { added = 3 } }
A.RecheckWatchlists()
assert(join(A:WatchlistItems("One")) == "5,6", join(A:WatchlistItems("One")))

-- --- off its last list from the side panel: says so, as /goon unwatch does -------------
assert(A:CreateWatchlist("Two") and A:AddToWatchlist("Two", 5))
printed = {}
assert(A:RemoveFromWatchlist("One", 5))
assert(#printed == 0 and A:IsWatched(5), "still on Two: nothing to say")
assert(A:RemoveFromWatchlist("Two", 5))
assert(#printed == 1 and printed[1] == "Stopped watching Item 5.", join(printed))
assert(not A:IsWatched(5))

-- --- names: whole letters, a byte cap, typed pipes, spaces that aren't the plain one ---
home.watchlists, home.watch = { { name = "Watchlist", items = {} } }, {}
A.RecheckWatchlists()
-- continuation bytes alone aren't letters: they don't get a name past the cap
ok, why = A:CreateWatchlist("A" .. string.rep("\128", 15000))
assert(ok and join(A:WatchlistNames()) == "Watchlist,A", join(A:WatchlistNames()))
ok, why = A:CreateWatchlist(string.rep("\228\184\173", 33))
assert(not ok and why == "long", tostring(why))
assert(A:CreateWatchlist(string.rep("\228\184\173", 32)))
-- a letter cut short is dropped, not kept as half a letter
assert(A:CreateWatchlist("Caf\195"))
assert(A:WatchlistNames()[4] == "Caf", A:WatchlistNames()[4])
for _, name in ipairs(A:WatchlistNames()) do assert(#name <= A.LIST_NAME_BYTES, #name) end
-- "||" is a typed pipe: "A||red" isn't "A" + the colour code "|r" + "ed"
assert(A:CreateWatchlist("B||red"))
assert(A:WatchlistNames()[5] == "Bred", A:WatchlistNames()[5])
assert(A:CreateWatchlist("|cff00ff00Green|r tea"))
assert(A:WatchlistNames()[6] == "Green tea", A:WatchlistNames()[6])
-- only no-break or full-width spaces: empty
ok, why = A:CreateWatchlist("\194\160\194\160")
assert(not ok and why == "empty", tostring(why))
ok, why = A:CreateWatchlist(" \227\128\128 \226\128\139")
assert(not ok and why == "empty", tostring(why))
-- and trimmed off the ends, kept inside
assert(A:CreateWatchlist("\227\128\128\228\184\173\227\128\128\230\150\135\194\160"))
assert(A:WatchlistNames()[7] == "\228\184\173\227\128\128\230\150\135", A:WatchlistNames()[7])
-- a saved copy's oversized name is cut to the cap
home.watchlists = { { name = string.rep("y", 500), items = {} } }
A.RecheckWatchlists()
assert(A:WatchlistNames()[1] == string.rep("y", 32))

print("ok")
