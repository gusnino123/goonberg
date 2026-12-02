local fi, env = dofile("tools/tests/addon.lua")
local callbacks = {}
function fi:On(k,fn) callbacks[k]=fn end
function fi:Debounce(k,wait,fn) fn() end
fi.db,fi.settings={},{}
env.wipe = function(t) for k in pairs(t) do t[k]=nil end return t end
env.strsplit = function(sep, line)
  local t={}
  for part in (line..sep):gmatch("(.-)"..sep:gsub("(%W)","%%%1")) do t[#t+1]=part end
  return unpack(t)
end
env.C_Timer = {After=function() end}
env.GetTime = function() return 12345 end
env.GetInstanceInfo = function() return "Hall of Thanes", "party" end
env.GetNumLootItems = function() return 1 end
env.GetLootSlotLink = function() return "|Hitem:270227|h[Staff]|h" end
env.GetLootSourceInfo = function() return "Creature-0-1234-3065-1-261306-0000000001",1 end
fi.GetItemInfo=function() return "Staff",nil,3 end
fi.load("Loot/Data")
fi.load("Loot")
callbacks.PLAYER_LOGIN()
callbacks.LOOT_READY()
callbacks.LOOT_OPENED()
local enc = fi.Loot.DB().enc.n261306
assert(enc and enc.k==1 and enc.d[270227]==1, "the same local corpse should count exactly once")
assert(enc.n=="Faldrim Anvilmar" and enc.i=="Hall of Thanes")
local guid = "Creature-0-1234-3065-1-261306-0000000002"
local key, items = "n261306", {270227}
assert(not fi.Loot:RecordRemote("Ada-Realm", guid, key, items))
assert(enc.k == 1)
assert(not fi.Loot:RecordRemote("Ada-Realm", guid, key, items))
assert(fi.Loot:RecordRemote("Bea-Realm", guid, key, items))
assert(enc.k == 2 and enc.d[270227] == 2)
assert(not fi.Loot:RecordRemote("Cai-Realm", guid, key, items))
