-- Run from the repo root with luajit tools/tests/scan_expiry.lua.
local function replay(mode)
  local now = 1800000000
  local realm, neutral = { items = {}, index = {} }, { items = {}, index = {} }
  local fi = { db = {}, settings = {}, ahOpen = true, ahMarket = "home" }
  local frames, listeners, scans = {}, {}, 0
  local auctions = { { 10, 4, 0 }, { 10, 6, 1 }, { 10, 2, 2 }, { 20, 1, 3 } }
  function fi:Market(which) return which == "home" and realm or neutral end
  function fi:On(event, fn)
    listeners[event] = listeners[event] or {}
    table.insert(listeners[event], fn)
  end
  function fi:Fire(event, ...)
    for _, fn in ipairs(listeners[event] or {}) do fn(event, ...) end
  end
  function fi:WorkUntil() return 0 end -- force a yield at every budget check
  function fi:CutRate() return 0.05 end
  local reportedAuctions
  fi.Number = tostring
  function fi:Print(message, count)
    if message:match("^Scan done") then reportedAuctions = tonumber(count) end
  end
  function fi.GetItemInfoInstant(id) return nil, nil, nil, nil, nil, id == 20 and 4 or 7 end

  local function info(i)
    local a = assert(auctions[i])
    return nil, nil, a[2], nil, nil, nil, nil, nil, nil, a[2] * 100, nil, nil, nil, nil, nil, nil, a[1]
  end
  local function link() return "|Hitem:20:0:0:0:0:0:-4|h[Gear of the Owl]|h" end
  -- luacheck: push ignore 111 121 122
  time, GetTime, debugprofilestop = function() return now end, function() return now end, function() return 1 end
  C_Timer = { After = function() end }
  CreateFrame = function()
    local f = { Hide = function(self) self.shown = false end, Show = function(self) self.shown = true end,
      SetScript = function(self, key, fn) self[key] = fn end }
    frames[#frames + 1] = f
    return f
  end
  C_AuctionHouse = mode == "replicate" and {
    ReplicateItems = function() end, GetNumReplicateItems = function() return #auctions end,
    GetReplicateItemInfo = function(i) return info(i + 1) end,
    GetReplicateItemTimeLeft = function(i) return auctions[i + 1][3] end, GetReplicateItemLink = link,
  } or nil
  QueryAuctionItems = function() end
  GetNumAuctionItems = function() return #auctions end
  GetAuctionItemInfo = function(_, i) return info(i) end
  GetAuctionItemTimeLeft = function(_, i) return auctions[i][3] + 1 end
  GetAuctionItemLink = link
  -- luacheck: pop

  for _, file in ipairs({ "History.lua", "Suffix.lua", "Resets.lua", "Scanner.lua" }) do
    assert(loadfile(file))("GT", fi)
  end
  fi:On("FI_SCAN_DONE", function(_, stamp, sender, market)
    if sender then return end
    assert(fi.Scanner.state == "idle" and market == "home" and realm.lastScan >= stamp)
    assert(realm.index[#realm.index - 1] == realm.lastScan)
    scans = scans + 1
  end)
  local function scan(beforeFrame)
    local before = scans
    fi.market = "home"
    fi.Scanner:Start(true)
    fi:Fire(mode == "replicate" and "REPLICATE_ITEM_LIST_UPDATE" or "AUCTION_ITEM_LIST_UPDATE")
    fi.market = "neutral" -- only the displayed market changed
    for tick = 1, 150 do
      if beforeFrame then beforeFrame(tick) end
      for _, f in ipairs(frames) do if f.shown then f:OnUpdate() end end
      if fi.Scanner.state == "idle" then break end
      assert(scans == before)
    end
    assert(scans == before + 1 and not next(neutral.items) and reportedAuctions == #auctions)
  end

  scan()
  local it = realm.items[10]
  assert(it.xt == now and it.xs == 4 and it.xm == 6, "expiry bands lost")
  assert(realm.sfx[20][-4].qty == 1)
  assert(it.qty == 12 and it.d[1] == 100 and it.d[2] == 12)
  now = now + 3600
  auctions = { { 10, 2, 2 } }
  realm.fullItems = 500 -- a cut-off scan leaves missing gear and its suffix listed
  scan()
  assert(it.h[#it.h] == 4, "10 missing minus 6 likely expiries should give 4 estimated sales")
  assert(not it.xt and not it.xs and not it.xm)
  assert(realm.items[20].qty == 1 and realm.sfx[20][-4].qty == 1)
  realm.fullItems = 2
  now = now + 3600
  scan()
  assert(realm.items[20].qty == 0 and realm.sfx[20][-4].qty == 0 and not realm.sfx[20][-4].d)

  now = now + 3600
  local snapshot = now
  auctions = { { 10, 4, 0 }, { 10, 5, 1 }, { 20, 2, 3 }, { 30, 1, 2 } }
  local function guildScan(stamp)
    fi.History.UpdateIndex(realm, {}, stamp)
    realm.lastScan = stamp
    fi:Fire("FI_SCAN_DONE", stamp, "Guildmate", "home")
  end
  local soldPoints, listedPoints
  scan(function(tick)
    if tick == 1 then -- snapshot received, first auction read still pending
      now = snapshot + 2
      assert(fi.History.RecordShared(realm, 20, now, 220, 220, 30, 2))
      listedPoints = #realm.items[20].h
      guildScan(now)
    elseif tick == 2 then -- results read, local writes still pending
      assert(fi.Scanner.fin and fi.Scanner.fin.phase == "record")
      now = snapshot + 4
      assert(fi.History.RecordGone(realm, 10, now))
      soldPoints = #it.h
      guildScan(now)
    end
  end)
  assert(realm.lastScan == snapshot + 4 and realm.fullItems == 3)
  assert(it.qty == 0 and it.goneAt == snapshot + 4 and #it.h == soldPoints)
  assert(realm.items[20].min == 220 and realm.items[20].qty == 30 and #realm.items[20].h == listedPoints)
  assert(realm.sfx[20][-4].qty == 2 and realm.items[30].seen == snapshot)
  -- Older saves can lack goneAt. A later imported price is not a stock observation.
  it.goneAt = nil
  assert(fi.History.StockTime(it) == snapshot + 4)
  assert(fi.History.StockTime({ h = { snapshot + 60, 120, 0, 0 } }) == 0)
  realm.resets = { t = snapshot, list = { { 10, 1, 10, 100, 10, 0, 1, 100 } } }
  function fi:Realm() return realm end
  function fi:Item(id) return realm.items[id] end
  assert(#fi.Resets:Rows() == 0, "a later sellout invalidates an earlier reset")
end

replay("replicate")
replay("legacy")
print("Scan replay passed for modern and legacy auction APIs.")
