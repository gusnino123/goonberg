-- Exercise ordinary trading partners using only outbound messages made by the addon.
local now, packets, peers = 1700000000, {}, {}
local names = {"Ada", "Bea"}
local function peer(name)
  local fi, env = dofile("tools/tests/addon.lua")
  local events, home, ledger = {}, {}, {entries={{k="buy",i="Peacebloom",q=2,g=8,t=now-2},
    {k="sale",i="Ore",q=1,g=100,f=5,t=now-1}}}
  env.GetTime, env.time = function() return now end, function() return now end
  env.UnitName = function() return name end
  env.UnitFullName = function() return name, "Realm" end
  env.GetRealmName, env.GetNormalizedRealmName = function() return "Realm" end, function() return "Realm" end
  env.IsInGuild = function() return true end
  env.GetGuildInfo = function() return "Guild", "Member" end
  env.GetNumGuildMembers = function() return #names end
  env.GetGuildRosterInfo = function(i)
    return names[i].."-Realm", "Member", 1, 50, "Mage", "", "", "", true
  end
  env.C_ChatInfo = {SendAddonMessage=function() end}
  env.C_Timer = {After=function() end}
  fi.settings, fi.db = {}, {}
  fi.Ledger = {Data=function() return ledger end}
  function fi:Market() return home end
  function fi:Debounce(_,_,fn) fn() end
  function fi:On(k, fn) events[k]=events[k] or {}; table.insert(events[k],fn) end
  function fi:Fire(k,...) for _,fn in ipairs(events[k] or {}) do fn(k,...) end end
  fi.load("Sync")
  fi.load("Partner")
  fi.Sync.Send = function(msg,channel,to,tag,first,prefix,guard)
    assert(channel=="WHISPER")
    table.insert(packets, {to=to, from=name.."-Realm", prefix=prefix, msg=msg, guard=guard})
    return true
  end
  fi.Partner.ready, fi.Sync.ready = true,true
  peers[name]=fi
  return fi.Partner
end
local function deliver()
  local count=0
  while #packets>0 do
    local p=table.remove(packets,1)
    if not p.guard or p.guard(p.to) then
      peers[p.to:match("^[^-]+")]:Fire("CHAT_MSG_ADDON",p.prefix,p.msg,"WHISPER",p.from)
    end
    count=count+1
    assert(count<1000)
  end
end
local a,b=peer("Ada"),peer("Bea")
assert(a:Invite("Bea"))
deliver()
assert(b:Accept("Ada"))
deliver()
assert(a:Linked() and b:Linked())
a:Hello(true)
deliver()
for _,p in ipairs({a,b}) do
  local trades=p:Link().entries
  assert(#trades==2 and trades[1].q==2 and trades[2].g==100, "normal partner trades were lost")
end
now=now+10
assert(a:Pause())
deliver()
assert(b:InPause(now))
now=now+30
assert(b:Resume())
deliver()
assert(a:InPause(now-1) and not a:InPause(now), "pausing and resuming from opposite peers")
now = now + 60
assert(a:Pause())
deliver()
now = now + 10
assert(b:Resume())
now = now + 3600 -- Ada reconnects and receives Bea's last transition.
deliver()
assert(not a:InPause(now), "a delayed resume must not leave future trades paused")
-- Earlier versions saved an unqualified display name. It resolves against this
-- character's roster and keeps its trades and preferences.
a:Link().id, a:Link().name = nil, "Bea"
assert(a:ValidateLink() and a:Link().id and #a:Link().entries == 2)
-- A saved ledger can have gaps after a trade was removed. Normal chunking must
-- still deliver the remaining trades, even over multiple transfers.
local data = peers.Ada.Ledger:Data()
for i=3,72 do
  if i ~= 15 then
    data.entries[#data.entries+1] = {sn=i, k="buy", i="Ore", q=1, g=10, t=now}
  end
end
data.pairSeq = 72
b:Hello(true)
deliver()
assert(#b:Link().entries==71 and b:Link().have==72, "sparse saved trades should sync across chunks")
names = {"Ada"}
peers.Ada:Fire("GUILD_ROSTER_UPDATE")
assert(not a:AuthorizedLink() and a:Link().state == "suspended")
names = {"Ada", "Bea"}
peers.Ada:Fire("GUILD_ROSTER_UPDATE")
assert(not a:AuthorizedLink() and #a:Link().entries == 2)
