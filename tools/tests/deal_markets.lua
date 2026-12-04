-- Run from the repo root with luajit tools/tests/deal_markets.lua.
local now = 1800000000
local function listing(usual)
  local h = {}
  for day = 11, 7, -1 do
    local n = #h
    h[n + 1], h[n + 2], h[n + 3], h[n + 4] = now - day * 86400, usual, 2, 0
  end
  local n = #h
  h[n + 1], h[n + 2], h[n + 3], h[n + 4] = now, 30000, 2, 0
  return { h = h, seen = now, min = 30000, qty = 2, mkt = 30000 }
end

local home = { items = { [1] = listing(31000) }, lastScan = now }
local neutral = { items = { [1] = listing(31000) }, lastScan = now }
local realm, alerts, events = home, {}, {}
local runner, timer
local fi = { settings = { dealAlertGold = 1 }, Coins = tostring, Pack = { Days = function() return {} end } }
function fi:Realm() return realm end
function fi:Item(id) return realm.items[id] end
function fi:ItemName(id) return tostring(id) end
function fi:CutRate() return realm == home and .05 or .15 end
function fi:WorkUntil() return 10 end
function fi:On(event, fn)
  events[event] = events[event] or {}
  table.insert(events[event], fn)
end
function fi:Fire(event, ...)
  for _, fn in ipairs(events[event] or {}) do fn(event, ...) end
end
function fi.GetItemInfo(id)
  return "Item", nil, nil, nil, nil, nil, nil, nil, nil, nil, id == 1 and 80000 or 0
end
function fi.GetItemInfoInstant() return nil, nil, nil, nil, nil, 7, 1 end
fi.Alerts = { Toast = function(_, id, title) alerts[#alerts + 1] = { id, title } end }
-- luacheck: push ignore 111 121 122
time = function() return now end
GetTime = function() return 1 end
debugprofilestop = function() return 1 end
C_Timer = { After = function(_, fn) timer = fn end }
CreateFrame = function()
  runner = { Show = function() end, Hide = function() end, SetScript = function(f, k, fn) f[k] = fn end }
  return runner
end
-- luacheck: pop
for _, name in ipairs({ "History", "Suffix", "Disenchant", "Deals" }) do
  assert(loadfile(name .. ".lua"))("GT", fi)
end
local deals = fi.Deals
local function drain()
  while deals.job do runner:OnUpdate() end
end
local function switch(to)
  realm = to
  fi:Fire("FI_MARKET_CHANGED")
  timer()
  drain()
end
local function live(expectedID, title)
  local before = #alerts
  deals:Run(nil, true)
  drain()
  if expectedID then
    assert(#alerts == before + 1 and alerts[#alerts][1] == expectedID and alerts[#alerts][2]:match(title))
  else
    assert(#alerts == before)
  end
end

live(1, "1 new deal")
switch(neutral)
live(1, "1 new deal")
switch(home)
live()

home.items[2], neutral.items[2] = listing(100000), listing(31000)
assert(#deals:Find(now) == 2)
switch(neutral)
assert(#deals:Latest() == 1 and #deals:Find(now) == 1, "faction rare valuation leaked into neutral")
switch(home)
live(2, "Rare find")
home.items[3], neutral.items[3] = listing(110000), listing(90000)
live(3, "Rare find")
switch(neutral)
live(3, "Rare find")
switch(home)
live()

local material = 10940
local parts = { { id = material, qty = 1, chance = 1, price = 100 } }
home.items[material], neutral.items[material] = { pace = 12 }, { pace = 2 }
local stats = fi.History.Stats
function fi.History.Stats(it, t)
  if it.pace then return { soldPerDay = it.pace } end
  return stats(it, t)
end
assert(fi.Disenchant:ItemsPerDay(parts, 100, now) == 12)
switch(neutral)
assert(fi.Disenchant:ItemsPerDay(parts, 100, now) == 2)
print("Deal values, regular and rare alerts, and disenchant sales stay with their market.")
