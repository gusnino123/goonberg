-- Run from the repo root with luajit tools/tests/deal_schedule.lua.
local events, timers, clock, builds = {}, {}, 0, 0
local home, neutral = { items = {}, lastScan = 1 }, { items = {}, lastScan = 1 }
local realm, runner = home, nil
local fi = { settings = {}, CutRate = function() return .05 end, Pack = {} }
function fi.Pack:Days() builds = builds + 1; return {} end
function fi:On(event, fn) events[event] = fn end
function fi:Fire(event, ...) if events[event] then events[event](event, ...) end end
function fi:Realm() return realm end
function fi:Market(which) return which == "home" and home or neutral end
-- luacheck: push ignore 111 121 122
GetTime = function() return clock end
time = function() return 10000 end
C_Timer = { After = function(delay, fn) timers[#timers + 1] = { at = clock + delay, fn = fn } end }
CreateFrame = function()
  runner = { Hide = function() end, Show = function() end, SetScript = function(s,k,f) s[k] = f end }
  return runner
end
-- luacheck: pop
local function advance(seconds)
  clock = clock + seconds
  for i = #timers, 1, -1 do
    if timers[i].at <= clock then table.remove(timers, i).fn() end
  end
end

assert(loadfile("Deals.lua"))("GT", fi)
local deals = fi.Deals
fi:Fire("FI_SCAN_DONE", 1, "Guildmate", "home")
assert(deals:Running() and not deals.job)
advance(.5)
assert(builds == 0)
home.lastScan = 2
fi:Fire("FI_SCAN_DONE", 2, nil, "home")
advance(.016)
assert(builds == 1 and deals.job.alert)
fi:Fire("FI_DISENCHANT_LEARNED")
deals:Run()
assert(builds == 2 and deals.job.alert)
runner:OnUpdate()
advance(3)
assert(builds == 2 and not deals:Running())

fi:Fire("FI_SCAN_DONE", 2, "Guildmate", "home")
advance(1)
assert(not deals.job)
advance(1)
assert(deals.job and not deals.job.alert)
runner:OnUpdate()
fi.settings.guildDealAlerts = true
fi:Fire("FI_SCAN_DONE", 2, "Guildmate", "home")
advance(2)
assert(deals.job.alert)
runner:OnUpdate()

fi:Fire("FI_SCAN_DONE", 2, nil, "home")
realm = neutral
fi:Fire("FI_MARKET_CHANGED")
advance(.016)
assert(not deals.job)
advance(.2)
assert(deals.job.realm == neutral and not deals.job.alert)
runner:OnUpdate()
fi:Fire("FI_SCAN_DONE", 2, nil, "home")
assert(not deals:Running())
print("Local scans start on the next tick, guild scans coalesce and alerts stay with their scan.")
