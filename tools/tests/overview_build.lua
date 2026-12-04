-- Run from the repo root with luajit tools/tests/overview_build.lua.
local realm, frame, timer, budgets = { items = {}, lastScan = 10000 }, nil, nil, {}
local events = {}
local fi = { Category = function() return "Gear" end }
function fi:On(event, fn) events[event] = fn end
function fi:Fire(event) if events[event] then events[event](event) end end
function fi:Realm() return realm end
function fi:ItemName(id) return ("Item %04d"):format(id) end
function fi:WorkUntil(ms) budgets[ms] = true; return 0 end
fi.Pack = { Walk = function(_, _, _, it) return it end }

-- luacheck: push ignore 111 121 122
time = function() return 10000 end
debugprofilestop = function() return 1 end
C_Timer = { After = function(_, fn) timer = fn end }
CreateFrame = function()
  frame = { Hide = function(f) f.shown = false end, Show = function(f) f.shown = true end,
    SetScript = function(f, key, fn) f[key] = fn end }
  return frame
end
-- luacheck: pop

assert(loadfile("History.lua"))("GT", fi)
local history = fi.History
for id = 1, 517 do
  local sold = id % 9
  realm.items[id] = { mkt = 100, qty = 10, seen = 10000, h = { 9900, 100, 10 + sold, 0, 10000, 100, 10, sold } }
end
local function warm()
  fi:Fire("FI_READY")
  assert(timer)()
end
local function finish()
  local ticks = 0
  while frame.shown do
    frame:OnUpdate()
    ticks = ticks + 1
    assert(ticks < 2000)
  end
  return assert(history.cache)
end
warm()
frame:OnUpdate()
local first = history.building
assert(first and first.i == 1 and budgets[1])
local preview, busy = history.OverviewAsync(realm, 10001)
assert(not preview and busy and history.building == first)
frame:OnUpdate()
assert(budgets[4])
local data = finish()
assert(not data.warmAt and #data.defaultOrder == #data.rows and #data.rows == 517)
local sorted = {}
for i, row in ipairs(data.rows) do sorted[i] = row end
table.sort(sorted, function(a, b)
  if a.sold24 == b.sold24 then return a.name < b.name end
  return a.sold24 > b.sold24
end)
for i, row in ipairs(sorted) do assert(data.defaultOrder[i] == row) end

history.cache = nil
warm()
local warmed = finish()
assert(warmed.warmAt == 10000)
preview, busy = history.OverviewAsync(realm, 10100)
assert(preview == warmed and busy and history.building.now == 10100)
local other = { items = {}, lastScan = 10000 }
realm = other
preview, busy = history.OverviewAsync(realm, 10100)
assert(not preview and busy)
assert(finish().realm == other and #history.cache.defaultOrder == 0)
print("Overview warmup, first open, sliced ordering, stale windows and market isolation passed.")
