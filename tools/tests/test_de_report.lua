-- /goon de (D:Report): an item the game hasn't loaded yet this session waits for it,
-- then shows what it disenchants into, instead of saying it can't be disenchanted. An
-- item that really can't be disenchanted says so at once. An item still loading after
-- the wait says so. One wait per item, and each wait reports once.
-- From the repo root: lua5.1 tools/tests/test_de_report.lua
local fi, env = dofile("tools/tests/addon.lua")
fi.settings = {}
fi.db = {}

-- itemID -> { classID, equipLoc, quality, item level, required level }
local items = {
  [100] = { 4, "INVTYPE_CHEST", 2, 30, 25 },  -- green armor, item level 30
  [101] = { 4, "INVTYPE_CHEST", 2, 30, 25 },  -- calls back, but still has no details
  [102] = { 4, "INVTYPE_CHEST", 2, 30, 25 },  -- never loads: no callback at all
  [103] = { 4, "INVTYPE_CHEST", 2, 30, 25 },  -- asked for twice while loading
  [104] = { 4, "INVTYPE_CHEST", 2, 30, 25 },  -- calls back at once, still no details
  [105] = { 4, "INVTYPE_CHEST", 2, 30, 25 },  -- no Item API on this client
  [108] = { 4, "INVTYPE_TABARD", 2, 30, 25 }, -- tabards never disenchant
}
local loaded = {} -- what the game has loaded: GetItemInfo knows only these
fi.GetItemInfoInstant = function(id)
  local e = items[id]
  if not e then return nil end
  return id, nil, nil, e[2], nil, e[1], 0
end
fi.GetItemInfo = function(id)
  local e = items[id]
  if not e or not loaded[id] then return nil end
  return "Item " .. id, nil, e[3], e[4], e[5]
end
fi.Crafting = { SellPrice = function() return 100 end }
fi.Item = function() return nil end
fi.Money = function(c) return tostring(math.floor(c + 0.5)) end
fi.Ago = function() return "a while ago" end
function fi:ItemName(id) return "Item " .. id end
function fi:ItemLink() return nil end

local out = {}
function fi:Print(msg, ...)
  if select("#", ...) > 0 then msg = msg:format(...) end
  out[#out + 1] = msg
end
env.DEFAULT_CHAT_FRAME = { AddMessage = function(_, msg) out[#out + 1] = msg end }

-- Item:CreateFromItemID(id):ContinueOnItemLoad(fn): runs fn once the game has the item
-- (at once when it already does). An item that fails to load never runs fn.
local waiting, callsAtOnce = {}, {}
local ItemAPI = {
  CreateFromItemID = function(_, id)
    return {
      ContinueOnItemLoad = function(_, fn)
        if loaded[id] or callsAtOnce[id] then return fn() end
        waiting[id] = waiting[id] or {}
        table.insert(waiting[id], fn)
      end,
    }
  end,
}
env.Item = ItemAPI
local function callBack(id)
  for _, fn in ipairs(waiting[id] or {}) do fn() end
  waiting[id] = nil
end
local function load(id)
  loaded[id] = true
  callBack(id)
end
-- C_Timer.After: kept until the test lets the time pass
local timers = {}
env.C_Timer = { After = function(_, fn) timers[#timers + 1] = fn end }
local function timePasses()
  local due = timers
  timers = {}
  for _, fn in ipairs(due) do fn() end
end

fi.load("Disenchant/NoDE")
fi.load("Disenchant/Tables")
fi.load("Disenchant")
local D = fi.Disenchant

local function count(text)
  local n = 0
  for _, line in ipairs(out) do
    if line:find(text, 1, true) then n = n + 1 end
  end
  return n
end
-- green armor 30 is table 4: a header, three materials and the odds line
local REPORT_LINES = 5
local function still(id) return ("The game is still loading Item %d: try again in a moment."):format(id) end

-- 1. Not loaded yet: nothing printed, no "can't be disenchanted"; it waits for the item
D:Report(100)
assert(#out == 0, "printed before the item loaded: " .. tostring(out[1]))
assert(waiting[100] and #waiting[100] == 1 and #timers == 1, "waits for the item")

-- 2. The item loads: what it disenchants into, once (Soul Dust first)
load(100)
assert(count("Item 100 disenchants for about") == 1, "one report after loading")
assert(count("75%  Item 11083 x1.5") == 1, "75% Soul Dust")
assert(#out == REPORT_LINES and count("can't be disenchanted") == 0, "nothing else printed")
-- ...and the timer, when it runs later, prints nothing more
timePasses()
assert(#out == REPORT_LINES, "the timer after a report: nothing more")

-- 3. Already loaded: the report comes at once, without waiting or a timer
out = {}
D:Report(100)
assert(#out == REPORT_LINES and not waiting[100] and #timers == 0, "a loaded item: at once")

-- 4. A tabard can't be disenchanted, loaded or not: said at once, no waiting
out = {}
D:Report(108)
assert(#out == 1 and out[1] == "Item 108 can't be disenchanted." and not waiting[108] and #timers == 0,
  "a tabard: at once")

-- 5. The game calls back but still has no details: it's still loading, said once
out = {}
D:Report(101)
callBack(101)
assert(#out == 1 and out[1] == still(101), "after the wait: still loading")
timePasses()
assert(#out == 1, "the timer after that: nothing more")

-- 6. The item never loads (no callback): the timer says it's still loading, once
out = {}
D:Report(102)
assert(#out == 0, "waits first")
timePasses()
assert(#out == 1 and out[1] == still(102), "the timer answers")
callBack(102) -- (a late callback prints nothing more)
assert(#out == 1, "one answer only")
-- ...and asking again starts a new wait
D:Report(102)
assert(#out == 1 and #timers == 1, "a new wait")
load(102)
assert(#out == 1 + REPORT_LINES and count("Item 102 disenchants for about") == 1, "then the report")
timePasses()

-- 7. Asked for twice while loading: one wait, one report
out = {}
D:Report(103)
D:Report(103)
assert(#waiting[103] == 1 and #timers == 1, "one wait for both")
load(103)
timePasses()
assert(#out == REPORT_LINES and count("Item 103 disenchants for about") == 1, "one report")

-- 8. A callback that comes at once with no details yet: said once, no loop
out = {}
callsAtOnce[104] = true
D:Report(104)
assert(#out == 1 and out[1] == still(104), "still loading, once")
timePasses()
assert(#out == 1, "the timer: nothing more")

-- 9. No Item API on this client: answered at once, as before
out = {}
env.Item = nil
D:Report(105)
assert(#out == 1 and out[1] == "Item 105 can't be disenchanted." and #timers == 0, "no Item API: at once")
env.Item = ItemAPI

print("ok")
