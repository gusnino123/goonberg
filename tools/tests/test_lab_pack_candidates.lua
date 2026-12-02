local fi, env = dofile("tools/tests/addon.lua")
local day, base = 86400, 19500
local now = (base+12)*day + day/2
env.time = function(t) return t and os.time(t) or now end
local home, neutral = {items={}}, {items={}}
function fi:Market(which) return which == "home" and home or neutral end
function fi:Realm() return home end
function fi:CutRate() return 0.05 end
fi.load("History")
fi.load("Pack")
fi.load("Lab")
local dates, points = {}, {}
for i=0,11 do
  local d = ("0123456789ab"):sub(i+1,i+1)
  dates[#dates+1] = d
  points[#points+1] = ";" .. d .. ",2s,1"
end
local entry = "2s,1" .. table.concat(points)
local pack = {v=1,t=now,base=base,days=table.concat(dates,",") .. ",c",items={[1]=entry,[2]=entry},market="home"}
assert(fi.Pack:Use("home",pack,"home",now))
fi.History.Record(home,2,now,100,100,1,1)
local lb = fi.Lab
assert(#lb:Series(1,now).days == 13)
lb:Run({basket="All"})
assert(lb.running.total == 2, "pack-only and mixed histories must each run once")
assert(lb.running.ids[1] ~= lb.running.ids[2])
assert(lb:Coverage() == 13, "coverage excludes pack dates")
fi.Alerts = {List=function() return {1} end}
lb:Run({basket="Your watchlist"})
assert(lb.running.total == 1 and lb.running.ids[1] == 1)
fi.Pack:Drop()
lb:Run({basket="All"})
assert(lb.running.total == 0 and lb:Coverage() == 1)
fi:Realm().items = {[3]={h={now-90*day,100,1,0}}}
assert(lb:Coverage() == 0)
