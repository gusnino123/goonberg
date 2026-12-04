-- Goonberg Terminal: imports price history from Auctionator, and picks up
-- Auctionator's full scans as they happen.
-- Auctionator keeps, per item and per day, the lowest price it saw and how many were
-- listed. Goonberg adds those days to its own history (never twice, never over a
-- day it scanned itself), so charts start with everything Auctionator remembers.
---@type string, GoonbergTerminal
local _, FI = ...
---@class GT.Import
local I = {}
FI.Import = I
local PER_FRAME = 250

function I:Available()
  local A = _G.Auctionator
  return A and A.Database and A.Database.db and A.Database.GetPriceHistory and A.Constants and A.Constants.SCAN_DAY_0
end

local worker = CreateFrame("Frame")
worker:Hide()

function I:Run(manual)
  if self.running then return end
  if not self:Available() then
    if manual then FI:Print("Auctionator isn't loaded, so there's nothing to import.") end
    return
  end
  local A = _G.Auctionator
  local keys = {}
  for key in pairs(A.Database.db) do
    -- plain item IDs only (gear with suffixes and battle pets use other keys)
    if type(key) == "string" and key:match("^%d+$") then keys[#keys + 1] = key end
  end
  self.keys, self.i, self.items, self.points = keys, 0, 0, 0
  -- what's been imported is noted per market: Auctionator's prices are the AH you were
  -- at, so a market you haven't imported into yet still gets them (account-wide notes
  -- from older versions are dropped: they couldn't say which market they were for)
  self.realm = FI:Market("home")
  self.realm.importSeen = self.realm.importSeen or {}
  FI.db.importSeen = nil
  self.newScanDay = false
  self.day0 = A.Constants.SCAN_DAY_0
  self.running = true
  if manual then FI:Print("Importing Auctionator's price history for %s items...", FI.Number(#keys)) end
  self.manual = manual
  worker:Show()
end

-- Work for at most ~6 ms per frame so login never stutters
local BUDGET_MS = 6
local clock = debugprofilestop

worker:SetScript("OnUpdate", function(self)
  local A = _G.Auctionator
  local realm = I.realm -- (the market the import started on, even if you change AH)
  local stopAt = FI:WorkUntil(BUDGET_MS)
  local last = math.min(#I.keys, I.i + PER_FRAME)
  for n = I.i + 1, last do
    if n > I.i + 10 and clock() > stopAt then last = n - 1; break end
    local key = I.keys[n]
    local ok, hist = pcall(A.Database.GetPriceHistory, A.Database, key)
    -- skip items whose newest Auctionator day was already imported last login
    local newest = ok and type(hist) == "table" and hist[1] and hist[1].rawDay
    local seen = realm.importSeen
    if newest and seen[key] == newest and not I.manual then ok = false end
    if ok and type(hist) == "table" and #hist > 0 then
      local points = {}
      for _, d in ipairs(hist) do
        local day = tonumber(d.rawDay)
        local price = d.minSeen or d.maxSeen
        if day and price and price > 0 then
          -- midday, so the point lands inside the right calendar day
          points[#points + 1] = { I.day0 + day * 86400 + 43200, price, d.available }
        end
      end
      table.sort(points, function(a, b) return a[1] < b[1] end)
      local added = FI.History.Merge(realm, tonumber(key), points, { source = "Auctionator" })
      -- noted only once its days are in: a day that had no usable price is tried again
      if newest and #points > 0 then seen[key] = newest end
      -- Auctionator scanned on these days too (used to judge how rare items are)
      realm.scanDays = realm.scanDays or {}
      for _, pt in ipairs(points) do
        local day = math.floor(pt[1] / 86400)
        if not realm.scanDays[day] then realm.scanDays[day], I.newScanDay = true, true end
      end
      if added > 0 then
        I.items = I.items + 1
        I.points = I.points + added
      end
    end
  end
  I.i = last
  if I.i >= #I.keys then
    self:Hide()
    I.running, I.realm = false, nil
    FI.db.lastImport = time()
    if I.points > 0 or I.manual then
      FI:Print("Imported %s days of price history for %s items from Auctionator.", FI.Number(I.points), FI.Number(I.items))
    end
    if I.points > 0 or I.newScanDay then
      FI.History.cache = nil
      FI:Fire("FI_DATA_MERGED", "Auctionator")
    end
  end
end)

-- Every login: catch up on whatever Auctionator recorded since last time
FI:On("PLAYER_ENTERING_WORLD", function(_, isLogin, isReload)
  if not (isLogin or isReload) then return end
  if FI.settings.importAuctionator == false then return end
  C_Timer.After(8, function() I:Run(false) end)
end)

-- ---------------------------------------------------------------------------
-- A shared history file: someone's GoonbergShare.lua (made with /goon share), put in
-- your own SavedVariables folder in place of yours while the game is closed. Only its
-- prices for your markets are read, each checked; days you already have are kept as
-- they are, and it never replaces a price from your own scans.
-- ---------------------------------------------------------------------------
I.MAX_PRICE = 99999999999 -- the most WoW lets an auction be listed for
I.FILE_DAYS = 60          -- as /goon share keeps

local function loadShare()
  local fn = (C_AddOns and C_AddOns.LoadAddOn) or _G.LoadAddOn
  if not fn then return false end
  local ok, loaded = pcall(fn, "GoonbergShare")
  return ok and loaded
end

-- One item's points from the file, checked: { { t, price, qty }, ... } or nil
local function readPoints(h, from, to)
  if type(h) ~= "table" or #h < 4 or #h % 4 ~= 0 or #h > 4 * 24 * 6 * I.FILE_DAYS then return nil end
  local pts = {}
  for i = 1, #h, 4 do
    local t, p, q = h[i], h[i + 1], h[i + 2]
    if type(t) ~= "number" or type(p) ~= "number" or type(q) ~= "number" then return nil end
    if t >= from and t <= to and p >= 1 and p <= I.MAX_PRICE and q >= 0 and q < 1e7 then
      pts[#pts + 1] = { math.floor(t), math.floor(p), math.floor(q) }
    end
  end
  return #pts > 0 and pts or nil
end

local fileWorker = CreateFrame("Frame")
fileWorker:Hide()
fileWorker:SetScript("OnUpdate", function(self)
  local job = I.fileJob
  local stopAt = FI:WorkUntil(BUDGET_MS)
  while true do
    job.i = job.i + 1
    local task = job.tasks[job.i]
    if not task then
      self:Hide()
      I.fileJob = nil
      FI.History.cache = nil
      FI:Print("Imported %s prices for %s items from the shared file.", FI.Number(job.points), FI.Number(job.items))
      FI:Fire("FI_DATA_MERGED", "shared file")
      return
    end
    local realm, id, pts = task[1], task[2], task[3]
    local it = realm.items[id]
    -- your own current price stays: only the history is filled in
    local keep = it and it.seen and { it.mkt, it.min, it.qty, it.cnt, it.seen, it.shared, it.src }
    local added = FI.History.Merge(realm, id, pts, { fine = true })
    if keep then it.mkt, it.min, it.qty, it.cnt, it.seen, it.shared, it.src = unpack(keep, 1, 7) end
    if added > 0 then
      job.items, job.points = job.items + 1, job.points + added
      realm.scanDays = realm.scanDays or {}
      for _, p in ipairs(pts) do realm.scanDays[math.floor(p[1] / 86400)] = true end
    end
    if debugprofilestop() > stopAt then return end
  end
end)

---/goon import file
function I:RunFile()
  if self.fileJob then return FI:Print("Already importing a shared file.") end
  if not loadShare() then
    return FI:Print("Goonberg Share isn't installed: it comes in the Goonberg Terminal download (a folder named GoonbergShare next to GoonbergTerminal).")
  end
  local db = _G.GoonbergShareDB
  if type(db) ~= "table" or db.v ~= 1 or type(db.realms) ~= "table" then
    return FI:Print("No shared file found. Put someone's GoonbergShare.lua (made with /goon share) in WTF\\Account\\<your account>\\SavedVariables while the game is closed, then log in and try again.")
  end
  FI:Market("neutral") -- (makes sure both of your markets exist)
  local mine = { [FI.realmKey] = FI:Market("home"), [FI.neutralKey] = FI:Market("neutral") }
  local now = time()
  local from, to = now - self.FILE_DAYS * 86400, now + 3600
  local tasks, markets = {}, {}
  for key, m in pairs(db.realms) do
    local realm = mine[key]
    if realm and type(m) == "table" and type(m.items) == "table" then
      local n = 0
      for id, e in pairs(m.items) do
        local pts = type(id) == "number" and id > 0 and id < 1e7 and type(e) == "table" and readPoints(e.h, from, to)
        if pts then tasks[#tasks + 1] = { realm, id, pts }; n = n + 1 end
      end
      if n > 0 then markets[#markets + 1] = key end
    end
  end
  if #tasks == 0 then
    local list = {}
    for key in pairs(db.realms) do list[#list + 1] = tostring(key) end
    table.sort(list)
    return FI:Print("The shared file has nothing for your market (%s). It has: %s.", FI.realmKey or "?", #list > 0 and table.concat(list, ", ") or "nothing")
  end
  table.sort(markets)
  FI:Print("Importing %s items from the shared file (%s)...", FI.Number(#tasks), table.concat(markets, ", "))
  self.fileJob = { tasks = tasks, i = 0, items = 0, points = 0 }
  fileWorker:Show()
end
