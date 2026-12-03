-- Three ordinary guild clients exchange only messages produced by their addon.
local names = {"Ada", "Bea", "Cai"}
local clients, frames, timers = {}, {}, {}
local now = 1700000000
local dropNextHistory, missedHistory = false, false
local function make(name)
  local fi, env = dofile("tools/tests/addon.lua")
  local event = {}
  local home, neutral = {items={}, index={}}, {items={}, index={}}
  local newFrame = env.CreateFrame
  env.CreateFrame = function(...)
    local frame = newFrame(...)
    frames[#frames+1] = frame
    function frame:Hide() self.hidden = true end
    function frame:Show() self.hidden = false end
    return frame
  end
  env.GetTime, env.time = function() return now end, function() return now end
  env.UnitName = function() return name end
  env.UnitFullName = function() return name, "Realm" end
  env.GetRealmName, env.GetNormalizedRealmName = function() return "Realm" end, function() return "Realm" end
  env.IsInGuild = function() return true end
  env.GetNumGuildMembers = function() return #names end
  env.GetGuildRosterInfo = function(i) return names[i].."-Realm",nil,nil,nil,nil,nil,nil,nil,true end
  env.wipe = function(t) for k in pairs(t) do t[k]=nil end return t end
  env.C_Timer={After=function(wait,fn) timers[#timers+1]={at=now+wait,fn=fn} end}
  env.C_ChatInfo={SendAddonMessage=function(prefix,msg,channel,target)
    for _,other in ipairs(names) do
      if other~=name and (channel=="GUILD" or target:match("^[^-]+")==other) then
        if other == "Cai" and channel == "WHISPER" and msg:sub(1,1) == "H" and dropNextHistory then
          dropNextHistory, missedHistory = false, true
        else
          clients[other]:Fire("CHAT_MSG_ADDON",prefix,msg,channel,name.."-Realm")
        end
      end
    end
  end}
  fi.settings, fi.db={},{}
  fi.Ago=tostring
  fi.GetItemInfoInstant=function() return nil end
  function fi:Market(which) return which=="neutral" and neutral or home end
  function fi:On(k,fn) event[k]=event[k] or {}; table.insert(event[k],fn) end
  function fi:Fire(k,...) for _,fn in ipairs(event[k] or {}) do fn(k,...) end end
  fi.load("History")
  fi.load("Sync")
  fi.Sync.ready=true
  for _,peer in ipairs(names) do if peer~=name then fi.Sync.peers[peer]=now end end
  clients[name]=fi
  return fi
end
local function drain(seconds)
  for _=1,seconds do
    now=now+1
    for i=#timers,1,-1 do if timers[i].at<=now then table.remove(timers,i).fn() end end
    for _,frame in ipairs(frames) do if not frame.hidden and frame.OnUpdate then frame:OnUpdate(1) end end
  end
end
local a,b,c=make("Ada"),make("Bea"),make("Cai")
local function scan(client, market, stamp)
  local realm=client:Market(market)
  for id=41,45 do
    for offset=3,0,-1 do
      client.History.Record(realm,id,stamp-offset*86400,100,100,3,1)
    end
  end
  realm.lastScan, realm.liveScan=stamp, stamp
  client.Sync:BroadcastScan(stamp, market)
end
scan(a,"home",now)
drain(15)
assert(not c:Market("home").items[42], "one guild scan cannot establish a trading price")
scan(b,"home",now)
drain(25)
local accepted=c:Market("home").items[42]
assert(accepted and accepted.mkt==100 and accepted.qty==3, "two ordinary compatible guild scans should supply a price")
-- One ordinary data message is lost on the wire. The partial transfer is
-- discarded and a fresh request delivers all of the items together.
dropNextHistory = true
c.Sync:RequestHistory(false)
drain(35)
assert(missedHistory and #accepted.h == 4, "an incomplete history must not partially update prices")
c.Sync:RequestHistory(false)
drain(35)
assert(not c.Sync.wantHistory and #accepted.h > 4, "a complete history request must commit its points")
c.Sync:RequestCatchup(now-5*86400,false)
drain(35)
assert(not c.Sync.wantCatchup, "catch-up request did not finish")
print("Ordinary guild scans, history and catch-up completed.")
