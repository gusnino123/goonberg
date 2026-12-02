local function visit(lastRequest)
  local fi, env = dofile("tools/tests/addon.lua")
  local events, timers = {}, {}
  function fi:On(name, fn) events[name] = fn end
  fi.ahOpen, fi.ahMarket, fi.db = true, "home", { lastScanRequest = lastRequest }
  env.time = function() return 100000 end
  env.GetTime = env.time
  env.C_Timer = { After = function(_, fn) timers[#timers+1] = fn end }
  env.C_AuctionHouse = { ReplicateItems = function() end, GetNumReplicateItems = function() return 1 end }
  fi.load("Scanner")
  return fi, events, timers, env
end

local fi, events, timers = visit()
fi.Scanner:Start()
events.FI_AH_CLOSED()
fi.ahMarket = "neutral"
events.REPLICATE_ITEM_LIST_UPDATE()
assert(fi.Scanner.state == "idle", "late faction results accepted at neutral AH")

fi, events, timers = visit()
fi.Scanner:Start()
timers[1]()
events.REPLICATE_ITEM_LIST_UPDATE()
assert(fi.Scanner.state == "processing" and fi.Scanner.market == "home")

fi, events = visit(99990)
events.REPLICATE_ITEM_LIST_UPDATE()
assert(fi.Scanner.state == "idle", "unattributed results after reload")
fi, events = visit()
fi.ahMarket = "neutral"
events.REPLICATE_ITEM_LIST_UPDATE()
assert(fi.Scanner.state == "processing" and fi.Scanner.market == "neutral")

local env
fi, events, timers, env = visit()
env.C_AuctionHouse.ReplicateItems = function() error("refused") end
fi.Scanner:Start()
assert(fi.Scanner.state == "idle" and fi.Scanner:CooldownLeft() == 0)
