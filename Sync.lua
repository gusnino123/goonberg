-- Goonberg Terminal: guild sync
-- Your scans go to guildmates running Goonberg, and theirs come to you, through the
-- game's addon messages (guild channel). Only your own scans are sent; prices you
-- received are never passed on, so nothing loops. Newcomers with little history ask
-- once at login and one guildmate whispers them up to 21 days of daily prices.
-- At login everyone also asks for the guild's newest scan, so Deals can fill without
-- waiting for someone to open the AH.
---@type string, GoonbergTerminal
local _, FI = ...
---@class GT.Sync
local Y = { peers = {}, sessions = {}, sent = {}, greeted = {} }
FI.Sync = Y
local PREFIX = "GoonbergSync"
-- Neutral auction house (Booty Bay...) scans travel on their own prefix: versions
-- before 0.32 don't listen to it, so they can't mix them into faction prices.
local NPREFIX = "GoonbergSyncN"
-- guild sync works with your faction's market; only neutral scans touch the other
local function home() return FI:Market("home") end
local PROTO = "1"
-- Kept deliberately light (Blizzard's addon policy: no harm to realm performance):
local MAX_ITEMS = 600          -- per broadcast scan, busiest first, changed items only
local MAX_GONE = 400           -- and as many items that aren't listed any more
local RESEND_AFTER = 2 * 3600  -- unchanged items are re-sent at most every 2 hours
local HISTORY_ITEMS = 250      -- items sent to a newcomer
local HISTORY_DAYS = 21
local MSG_MAX = 250
local H

local CI = C_ChatInfo
local function canSync()
  return Y.ready and CI and CI.SendAddonMessage and FI.settings and FI.settings.guildSync ~= false and IsInGuild()
end

-- ---------------------------------------------------------------------------
-- Compact numbers: base 36 keeps messages short
-- ---------------------------------------------------------------------------
local DIGITS = "0123456789abcdefghijklmnopqrstuvwxyz"
local function b36(n)
  n = math.floor(n or 0)
  if n <= 0 then return "0" end
  local s = ""
  while n > 0 do
    local r = n % 36
    s = DIGITS:sub(r + 1, r + 1) .. s
    n = math.floor(n / 36)
  end
  return s
end
local function n36(s) return s and tonumber(s, 36) end
Y.b36, Y.n36 = b36, n36

-- ---------------------------------------------------------------------------
-- Sending: a queue drained gently (the game throttles addon messages)
-- ---------------------------------------------------------------------------
local queue, tokens = {}, 8
-- Whispers (history and catch-up answers go to one guildmate) must stop the moment
-- that guildmate logs off: every whisper to someone offline makes the game print
-- "No player named ... is currently playing", so a half-sent answer used to spam it.
local gone = {}      -- name -> true: offline, don't whisper them
local whispered = {} -- name -> time of our last addon whisper to them
local function baseName(full) return full and (full:match("^([^%-]+)") or full) end
function Y:DropWhispers(name)
  name = baseName(name)
  if not name then return 0 end
  local n = 0
  for i = #queue, 1, -1 do
    if queue[i][2] == "WHISPER" and baseName(queue[i][3]) == name then table.remove(queue, i); n = n + 1 end
  end
  return n
end
-- the guild roster, when the game has it: is this guildmate online? Read into a
-- name list at most every few seconds (it used to be walked for every message of a
-- long whispered answer, a whole big guild each time).
local roster, identities, rosterAt = nil, nil, 0
local function realmName()
  local realm = GetNormalizedRealmName and GetNormalizedRealmName()
  if not realm or realm == "" then realm = GetRealmName and GetRealmName() end
  return realm and realm:gsub("%s", ""):lower() or nil
end

-- A stable, fully qualified identity for authorization. Display names stay exactly as
-- the roster supplies them, but comparisons include the realm and ignore only case.
local function canonicalIdentity(full)
  if type(full) ~= "string" then return nil end
  full = full:match("^%s*(.-)%s*$")
  local player, realm = full:match("^(.-)%-([^%-]+)$")
  if not player then player, realm = full, realmName() end
  realm = realm and realm:gsub("%s", ""):lower()
  if player == "" or not realm or realm == "" then return nil end
  return player:lower() .. "-" .. realm
end

local function readRoster()
  if not (IsInGuild and IsInGuild()) or not GetNumGuildMembers or not GetGuildRosterInfo then return nil end
  if not roster or GetTime() - rosterAt > 5 then
    roster, identities, rosterAt = {}, {}, GetTime()
    for i = 1, GetNumGuildMembers() or 0 do
      local full, _, _, _, _, _, _, _, online = GetGuildRosterInfo(i)
      if full then
        local isOnline = online and true or false
        roster[baseName(full)] = isOnline
        local id = canonicalIdentity(full)
        if id then identities[id] = { name = full, online = isOnline, base = baseName(full):lower() } end
      end
    end
  end
  return roster
end
local function offlineInGuild(name)
  local list = readRoster()
  if not list then return false end
  local online = list[name]
  if online == nil then return false end -- not in the roster we have: let the game decide
  return not online
end
FI:On("GUILD_ROSTER_UPDATE", function() roster, identities = nil, nil end)
-- Whispered price data is only taken from guildmates: anyone can whisper an addon
-- message, and while we wait for an answer (history, a catch-up, the newest scan) a
-- stranger could otherwise feed in made-up prices. A guildmate is someone on the roster,
-- or heard on the guild's addon channel this session (only the guild can send there).
-- No roster loaded yet and not heard from: refused, and the roster is asked for.
local guildSeen = {}
Y.guildSeen = guildSeen
local function fromGuildmate(name)
  if guildSeen[name] then return true end
  local list = readRoster()
  if list and next(list) then return list[name] ~= nil end
  if C_GuildInfo and C_GuildInfo.GuildRoster then C_GuildInfo.GuildRoster()
  elseif GuildRoster then GuildRoster() end
  return false
end
Y.FromGuildmate = fromGuildmate
-- What we just said to the guild, until we know how addon chat names us (see isMe)
local recentGuild = {}
local selfName
-- History and catch-up answers ("bulk") are hundreds of messages: everything else
-- (scans, scan replies, "I'm answering", hellos) goes out ahead of them, so a scan
-- never waits minutes behind someone's history.
local function nextIndex()
  for i = 1, #queue do
    -- ("ledger": a partner's trades, Partner.lua: as long as a history, and as patient)
    if queue[i][4] ~= "bulk" and queue[i][4] ~= "ledger" then return i end
  end
  return 1
end
local sender = CreateFrame("Frame")
sender:Hide()
sender.acc = 0
sender:SetScript("OnUpdate", function(self, e)
  self.acc = self.acc + e
  if self.acc >= 1 then
    tokens = math.min(8, tokens + math.floor(self.acc))
    self.acc = self.acc % 1
  end
  while tokens >= 1 and queue[1] do
    local m = table.remove(queue, nextIndex())
    local to = m[2] == "WHISPER" and baseName(m[3])
    if to and Y.RefreshRoster then Y.RefreshRoster() end
    local permitted = true
    if m[6] then
      local ok, result = pcall(m[6], m[3])
      permitted = ok and result == true
    end
    if not permitted then
      -- Authorization guards are checked when a queued whisper actually leaves, not
      -- only when it was queued. A stale partner transfer is silently discarded.
    elseif to and (gone[to] or offlineInGuild(to)) then
      gone[to] = true
      Y:DropWhispers(to) -- they left: drop the rest of their answer, send nothing
    else
      tokens = tokens - 1
      if to then whispered[to] = GetTime() end
      if m[2] == "GUILD" and not selfName then recentGuild[m[1]] = GetTime() end
      CI.SendAddonMessage(m[5] or PREFIX, m[1], m[2], m[3])
    end
  end
  if not queue[1] then self:Hide() end
end)

-- "X has gone offline." (guild) / "No player named 'X' is currently playing."
local function sysPattern(fmt)
  if not fmt then return nil end
  local p = fmt:gsub("([%(%)%.%+%-%*%?%[%]%^%$])", "%%%1"):gsub("%%s", "(.+)")
  return "^" .. p .. "$"
end
local OFFLINE = sysPattern(_G.ERR_FRIEND_OFFLINE_S or "%s has gone offline.")
local NOT_FOUND = sysPattern(_G.ERR_CHAT_PLAYER_NOT_FOUND_S or "No player named '%s' is currently playing.")
local ONLINE = sysPattern(_G.ERR_FRIEND_ONLINE_S or "%s has come online.")
local function strip(name) return baseName((name or ""):gsub("|H.-|h%[?(.-)%]?|h", "%1")) end
FI:On("CHAT_MSG_SYSTEM", function(_, msg)
  if not FI.Readable(msg) then return end -- (a battleground's secret lines: see FI.Readable)
  local who = OFFLINE and msg:match(OFFLINE)
  if not who and NOT_FOUND then who = msg:match(NOT_FOUND) end
  if who then
    who = strip(who)
    gone[who] = true
    Y:DropWhispers(who)
    return
  end
  local back = ONLINE and msg:match(ONLINE)
  if back then gone[strip(back)] = nil; return end
  -- (whatever the wording: a system message naming someone we whispered a moment
  -- ago is the game saying it couldn't deliver)
  local plain = msg:gsub("|H.-|h%[?(.-)%]?|h", "%1")
  for name, at in pairs(whispered) do
    if GetTime() - at < 10 and plain:find(name, 1, true) then
      gone[name] = true
      Y:DropWhispers(name)
    end
  end
end)
-- Hide "No player named ..." when it's about our own addon whispers (a few seconds
-- after we sent them one); for your own typed whispers it still shows.
local function ownWhisperNotice(msg)
  local who = NOT_FOUND and msg:match(NOT_FOUND)
  who = who and strip(who)
  if who and whispered[who] and GetTime() - whispered[who] < 10 then return true end
  -- other wordings: a system line naming someone we're whispering, while they're gone
  local plain = msg:gsub("|H.-|h%[?(.-)%]?|h", "%1")
  if not (ONLINE and msg:match(ONLINE)) and not (OFFLINE and msg:match(OFFLINE)) then
    for name, at in pairs(whispered) do
      if gone[name] and GetTime() - at < 10 and plain:find(name, 1, true) then return true end
    end
  end
  return false
end
if ChatFrame_AddMessageEventFilter then
  -- A chat filter runs inside the game's own chat code, unprotected: an error here
  -- would lose the line and pop an error for every system line (a battleground's
  -- start prints dozens). Lines we can't read pass untouched, and so does any line
  -- our check fails on.
  ChatFrame_AddMessageEventFilter("CHAT_MSG_SYSTEM", function(_, _, msg)
    if not FI.Readable(msg) then return false end
    local ok, hide = pcall(ownWhisperNotice, msg)
    return ok and hide == true
  end)
end

-- `first`: put it at the front of the line (short notices that must not wait)
local function send(msg, channel, target, tag, first, prefix, guard)
  local m = { msg, channel or "GUILD", target, tag, prefix, guard }
  if first then table.insert(queue, 1, m) else queue[#queue + 1] = m end
  sender:Show()
  return true
end

function Y:QueueLength() return #queue end

-- For Partner.lua: its whispers go out through this same gentle queue, on its own prefix
Y.Send = send
-- Take back everything still waiting under a tag (a transfer that's being started over)
function Y:DropTagged(tag)
  local n = 0
  for i = #queue, 1, -1 do
    if queue[i][4] == tag then table.remove(queue, i); n = n + 1 end
  end
  return n
end
-- Someone just whispered us on another prefix: they're online, so whispers reach them again
function Y:Heard(name)
  name = baseName(name)
  if name then gone[name] = nil end
end
-- A guildmate by the name you typed, as the guild roster spells it (some servers add a
-- surname, and typed names may differ in case): the roster's name and whether they're
-- online. nil when they aren't in the roster the game has given us.
function Y:GuildMember(name)
  name = baseName(name)
  if not name or name == "" then return nil end
  offlineInGuild(name) -- reads the roster again when our copy is old
  if not roster then return nil end
  local want = name:lower()
  for full, online in pairs(roster) do
    local have = full:lower()
    if have == want or have:sub(1, #want + 1) == want .. " " or want:sub(1, #have + 1) == have .. " " then
      return full, online
    end
  end
  return nil
end

-- The roster identity used by the private partner protocol. The fourth result says
-- whether a non-empty roster was available, so callers can distinguish "not a member"
-- from "membership cannot be checked yet" and fail closed in both cases.
-- With `exact`, a realm-qualified sender must match that exact roster identity. Without
-- it, a typed or legacy short name may resolve only when it identifies one roster row.
function Y:GuildMemberIdentity(name, exact)
  local list = readRoster()
  if not list or not next(list) or not identities then return nil, nil, nil, false end
  local id = canonicalIdentity(name)
  if id and identities[id] then
    local member = identities[id]
    return member.name, member.online, id, true
  end
  if exact or type(name) ~= "string" then return nil, nil, nil, true end
  local want = baseName(name):lower()
  local foundId, found
  for candidateId, member in pairs(identities) do
    local have = member.base
    if have == want or have:sub(1, #want + 1) == want .. " " or want:sub(1, #have + 1) == have .. " " then
      if found then return nil, nil, nil, true end -- ambiguous short name
      foundId, found = candidateId, member
    end
  end
  if found then return found.name, found.online, foundId, true end
  return nil, nil, nil, true
end

-- Packs "entry;entry;..." into messages under the size limit
local function packed(head, entries, channel, target, tag, prefix)
  if channel == "WHISPER" and Y.RefreshRoster then Y.RefreshRoster() end
  local cur = head
  for _, e in ipairs(entries) do
    if #cur + #e + 1 > MSG_MAX then
      send(cur, channel, target, tag, nil, prefix)
      cur = head
    end
    cur = (cur == head) and (cur .. e) or (cur .. ";" .. e)
  end
  if cur ~= head then send(cur, channel, target, tag, nil, prefix) end
end

-- ---------------------------------------------------------------------------
-- Broadcasting your scan
-- ---------------------------------------------------------------------------
-- Guildmates running Goonberg we've heard from in the last day
function Y:ActivePeers()
  local n, now = 0, time()
  for _, t in pairs(self.peers) do if now - t < 86400 then n = n + 1 end end
  return n
end

-- Has this item changed enough since we last sent it to be worth sending again?
local function changed(id, it, t)
  local last = Y.sent[id]
  if not last or t - last.t >= RESEND_AFTER then return true end
  if last.mkt > 0 and math.abs(it.mkt - last.mkt) / last.mkt >= 0.02 then return true end
  return math.abs((it.qty or 0) - last.qty) >= math.max(2, last.qty * 0.10)
end

-- busiest first: lists of { id, item, gold listed }, the weight worked out once each
local function byWeight(a, b) return a[3] > b[3] end
local function busiest(realm, keep)
  local list = {}
  for id, it in pairs(realm.items) do
    if keep(id, it) then list[#list + 1] = { id, it, it.mkt * (it.qty or 0) } end
  end
  table.sort(list, byWeight)
  return list
end

-- The items of scan t worth sending, busiest first. Each comes back as the entry
-- to send and the item ID. `keep` filters further (nil = all of them).
local function scanEntries(t, keep, realm)
  local list = {}
  for id, it in pairs((realm or home()).items) do
    if it.seen == t and it.mkt and (it.qty or 0) > 0 and (not keep or keep(id, it)) then list[#list + 1] = { id, it, it.mkt * it.qty } end
  end
  table.sort(list, byWeight)
  local entries, ids = {}, {}
  for i = 1, math.min(MAX_ITEMS, #list) do
    local id, it = list[i][1], list[i][2]
    entries[i] = table.concat({ b36(id), b36(it.mkt), b36(it.min or it.mkt), b36(it.qty), b36(it.cnt or 1) }, ",")
    ids[i] = id
  end
  return entries, ids
end

-- Before a long whispered answer: ask the server for a fresh guild roster, so the
-- sender sees within seconds if they log off (the online flags are otherwise old).
local lastRoster = 0
local function refreshRoster()
  if GetTime() - lastRoster < 10 then return end
  lastRoster = GetTime()
  if C_GuildInfo and C_GuildInfo.GuildRoster then C_GuildInfo.GuildRoster()
  elseif GuildRoster then GuildRoster() end
end
Y.RefreshRoster = refreshRoster

-- The items scan t found gone from the AH, most gold first: their IDs. Only what was
-- listed within the day, as nobody counts anything older as listed now.
local function goneEntries(t, realm)
  local list = {}
  for id, it in pairs(realm.items) do
    local h = it.h
    local n = h and #h or 0
    if n >= 8 and h[n - 3] == t and h[n - 1] == 0 and h[n - 5] > 0 and t - h[n - 7] < 86400 then
      list[#list + 1] = { id, it, (it.mkt or 0) * h[n - 5] }
    end
  end
  table.sort(list, byWeight)
  local entries, ids = {}, {}
  for i = 1, math.min(MAX_GONE, #list) do
    entries[i], ids[i] = b36(list[i][1]), list[i][1]
  end
  return entries, ids
end

local function sendScan(t, entries, channel, target, tag, prefix, goneItems)
  if channel == "WHISPER" then refreshRoster() end
  local tt = b36(t)
  send("S" .. PROTO .. ":" .. tt .. ":" .. b36(#entries), channel, target, tag, nil, prefix)
  packed("B" .. tt .. ":", entries, channel, target, tag, prefix)
  if goneItems then packed("X" .. tt .. ":", goneItems, channel, target, tag, prefix) end
  send("E" .. tt, channel, target, tag, nil, prefix)
end

function Y:BroadcastScan(t, market)
  if not canSync() then return end
  -- nobody in the guild runs Goonberg: send nothing at all
  if self:ActivePeers() == 0 then return end
  local neutral = market == "neutral"
  local realm = FI:Market(neutral and "neutral" or "home")
  -- (what was sent is remembered per market: the same item has two prices)
  local sent = neutral and self.sentN or self.sent
  local entries, ids
  if neutral then
    entries, ids = scanEntries(t, nil, realm)
  else
    entries, ids = scanEntries(t, function(id, it) return changed(id, it, t) end, realm)
  end
  for _, id in ipairs(ids) do
    local it = realm.items[id]
    sent[id] = { mkt = it.mkt, qty = it.qty or 0, t = t }
  end
  -- what isn't listed any more (versions before this ignore it); listed again, it's news
  local goneItems, goneIds = goneEntries(t, realm)
  for _, id in ipairs(goneIds) do sent[id] = nil end
  if #entries == 0 and #goneItems == 0 then return end
  -- a newer scan replaces one that's still going out
  local tag = neutral and "nscan" or "scan"
  for i = #queue, 1, -1 do if queue[i][4] == tag then table.remove(queue, i) end end
  sendScan(t, entries, "GUILD", nil, tag, neutral and NPREFIX or nil, goneItems)
  if not neutral then self.lastSent = t end
end
Y.sentN = {}

-- ---------------------------------------------------------------------------
-- Receiving
-- ---------------------------------------------------------------------------
-- The newest scan we hold listings for. A catch-up moves lastScan but brings no
-- listings, so it doesn't count. (Saved data from before liveScan existed: lastScan,
-- if its items still have listings.)
local function hasListings(realm, t)
  for _, it in pairs(realm.items) do
    if it.seen == t and it.min and (it.qty or 0) > 0 then return true end
  end
  return false
end

local function liveScan(realm)
  if realm.liveScan then return realm.liveScan end
  local t = realm.lastScan or 0
  return hasListings(realm, t) and t or 0
end

-- A scan arrives as S (start), B (batches), E (end). `key` tells sessions apart;
-- `reply` marks the scan we asked for at login (whispered, see below).
local function onStart(key, rest, reply, market)
  local proto, tt = rest:match("^(%d+):(%w+)")
  if proto ~= PROTO then return end
  local t = n36(tt)
  local realm = FI:Market(market or "home")
  -- ignore scans older than what we already have. A login catch-up may already have
  -- brought this scan's prices (but not its listings), so the reply is judged by
  -- the listings we hold.
  local have = reply and liveScan(realm) or (realm.lastScan or 0)
  if not t or t <= have or t > time() + 300 then return end
  -- prev: each received item's price in our previous scan (for the Goonberg Index),
  -- noted as its entry arrives rather than by walking every item up front
  Y.sessions[key] = { t = t, prev = {}, prevScan = realm.lastScan, items = 0, reply = reply, market = market or "home" }
end

-- A scan's items are held until its end, then checked and saved together (onEnd)
local function onBatch(key, rest)
  local tt, body = rest:match("^(%w+):(.*)$")
  local s = Y.sessions[key]
  if not s or not tt or n36(tt) ~= s.t then return end
  s.buf = s.buf or {}
  for entry in body:gmatch("[^;]+") do
    local a, b, c, d, e = entry:match("^(%w+),(%w+),(%w+),(%w+),(%w+)$")
    local id, mkt, mn, qty, cnt = n36(a), n36(b), n36(c), n36(d), n36(e)
    if id and mkt and mkt > 0 and qty then s.buf[#s.buf + 1] = { id, mkt, mn, qty, cnt } end
  end
end

-- What the scan found gone from the AH (saved with the rest, at its end)
local function onGone(key, rest)
  local tt, body = rest:match("^(%w+):(.*)$")
  local s = Y.sessions[key]
  if not s or not tt or n36(tt) ~= s.t then return end
  s.goneBuf = s.goneBuf or {}
  for v in body:gmatch("%w+") do
    local id = n36(v)
    if id then s.goneBuf[#s.goneBuf + 1] = id end
  end
end

-- Is this scan another auction house's? Booty Bay's scans saved as a faction AH's
-- (a guildmate's client that took one for the other) brought prices 1.2-1.6x too
-- high on a tenth of the quantity into the history of 1 scan in 50. Compared with
-- what we hold: 100+ items with under 30% of their listed quantity, priced higher.
local FOREIGN_MIN, FOREIGN_QTY, FOREIGN_PRICE = 100, 0.3, 1.1
function Y.LooksForeign(realm, entries)
  local q, p = {}, {}
  for _, e in ipairs(entries) do
    local it = realm.items[e[1]]
    if it and (it.qty or 0) > 0 and it.mkt and it.mkt > 0 then
      q[#q + 1] = e[4] / it.qty
      p[#p + 1] = e[2] / it.mkt
    end
  end
  if #q < FOREIGN_MIN then return false end
  table.sort(q); table.sort(p)
  local mid = math.floor((#q + 1) / 2)
  return q[mid] < FOREIGN_QTY and p[mid] > FOREIGN_PRICE
end

-- One item from a guildmate's scan that's far off what we have from the last 2 days:
-- priced over 3x (or under a third of) it, or over 5x as many listed. Skipped, the rest
-- of the scan kept: a bad or made-up line for one item no longer gets into the history.
-- (Y.LooksForeign checks the whole scan.)
Y.ODD_PRICE, Y.ODD_QTY = 3, 5
function Y.LooksOdd(old, t, mkt, qty)
  if not old or not old.seen or t - old.seen > 2 * 86400 or (old.qty or 0) <= 0 then return false end
  if mkt > 0 and old.mkt and old.mkt > 0 and (mkt > old.mkt * Y.ODD_PRICE or mkt < old.mkt / Y.ODD_PRICE) then return true end
  return qty > old.qty * Y.ODD_QTY and qty - old.qty > 50
end

local function save(s)
  local realm = FI:Market(s.market)
  for _, e in ipairs(s.buf or {}) do
    local id, mkt, mn, qty, cnt = e[1], e[2], e[3], e[4], e[5]
    local old = realm.items[id]
    if old and old.mkt and old.seen == s.prevScan and s.prev[id] == nil then s.prev[id] = old.mkt end
    if Y.LooksOdd(old, s.t, mkt, qty) then
      Y.odd = (Y.odd or 0) + 1
    else
      local ok = H.RecordShared(realm, id, s.t, mkt, mn, qty, cnt)
      local it = realm.items[id]
      if not ok and s.reply and it and (it.seen or 0) <= s.t then
        -- the catch-up got here first with this point: add the listings it lacked
        it.mkt, it.min, it.qty, it.cnt, it.seen, it.shared, it.src = mkt, mn, qty, cnt, s.t, true, nil
        ok = true
      end
      if ok then s.items = s.items + 1 end
    end
  end
  for _, id in ipairs(s.goneBuf or {}) do
    if H.RecordGone(realm, id, s.t) then s.gone = (s.gone or 0) + 1 end
  end
end

local function onEnd(key, from, rest)
  local s = Y.sessions[key]
  Y.sessions[key] = nil
  if not s or n36(rest) ~= s.t then return end
  local realm = FI:Market(s.market)
  if s.buf and Y.LooksForeign(realm, s.buf) then
    Y.foreign = (Y.foreign or 0) + 1
    if not Y.toldForeign then
      Y.toldForeign = true
      FI:Print("Ignored a scan from %s: it looks like another auction house's (much less listed, priced higher). Is their Goonberg up to date?", (from or "?"):gsub("%-.*", ""))
    end
    return
  end
  save(s)
  if s.items == 0 and not s.gone then return end
  local newer = s.t > (realm.lastScan or 0)
  if newer then
    realm.lastScan = s.t
    realm.scans = (realm.scans or 0) + 1
    realm.scanDays = realm.scanDays or {}
    realm.scanDays[math.floor(s.t / 86400)] = true
    H.UpdateIndex(realm, s.prev, s.t)
  end
  if newer or s.reply then
    realm.lastShared = { from = from, t = s.t, items = s.items }
    H.cache = nil
    if s.reply then Y.wantScan = false end
    FI:Fire("FI_SCAN_DONE", s.t, from, s.market)
  end
end

-- ---------------------------------------------------------------------------
-- Newest scan at login: whoever holds the guild's newest scan whispers it to you
-- ---------------------------------------------------------------------------
function Y:RequestScan(manual)
  if not canSync() then
    if manual then FI:Print("Guild sync needs a guild (and /goon sync on).") end
    return
  end
  self.wantScan = true
  send("N" .. PROTO .. ":" .. b36(liveScan(home())))
  if manual then FI:Print("Asked your guild for its newest scan...") end
end

-- ---------------------------------------------------------------------------
-- History for newcomers
-- ---------------------------------------------------------------------------
-- How much history we have: number of items with at least 3 days of data
local function historyDepth()
  local realm, now, n = home(), time(), 0
  for _, it in pairs(realm.items) do
    local h = it.h
    if h and h[1] and now - h[1] > 3 * 86400 then n = n + 1 end
  end
  return n
end

function Y:RequestHistory(manual)
  if not canSync() then
    if manual then FI:Print("Guild sync needs a guild (and /goon sync on).") end
    return
  end
  self.wantHistory = true
  send("Q" .. PROTO)
  if manual then FI:Print("Asked your guild for price history...") end
end

-- Daily closes of our busiest items, one message per item
local function sendHistory(target)
  local now = time()
  local list = busiest(home(), function(_, it) return it.mkt and it.h and it.h[1] end)
  local sent = 0
  for i = 1, math.min(HISTORY_ITEMS, #list) do
    local id, it = list[i][1], list[i][2]
    local days, h = {}, it.h
    for k = 1, #h, 4 do
      if h[k + 1] > 0 and now - h[k] <= HISTORY_DAYS * 86400 then
        days[math.floor(h[k] / 86400)] = { h[k + 1], h[k + 2] } -- last point of each day wins
      end
    end
    local entries = {}
    for d, v in pairs(days) do entries[#entries + 1] = b36(d) .. "," .. b36(v[1]) .. "," .. b36(v[2]) end
    if #entries > 0 then
      table.sort(entries)
      packed("H" .. b36(id) .. ":", entries, "WHISPER", target, "bulk")
      sent = sent + 1
    end
  end
  send("F" .. b36(sent), "WHISPER", target, "bulk")
end

-- One guildmate answers each request: everyone who could waits a moment, the one
-- whose wait ends first says so ("R"), and the others stand down. Fresher data
-- means a shorter wait, so the best-informed guildmate usually answers. A guildmate
-- already busy sending waits longer, so one with nothing to send answers instead.
-- "R" jumps the line: stuck behind other messages it used to arrive too late, and
-- three or four guildmates would all send the same history.
local responding = {}
local function answer(kind, from, fn, age)
  local key = kind .. ":" .. from
  responding[key] = false
  age = age or (time() - (home().lastScan or 0))
  local wait = 1 + math.min(5, age / 3600) + math.min(10, #queue / 20) + math.random() * 2
  C_Timer.After(wait, function()
    if responding[key] == false then
      responding[key] = true
      send("R" .. key, nil, nil, nil, true)
      fn()
    end
  end)
end

local function onRequest(from)
  if historyDepth() < 5 then return end
  answer("h", from, function() sendHistory(from) end)
end

local function onResponding(rest)
  -- someone else is already answering this request
  if responding[rest] == false then responding[rest] = nil end
end

-- Someone logged in and wants the newest scan: send ours if it's newer than theirs.
-- Whoever scanned it answers before guildmates who only received it.
local function onScanRequest(from, rest)
  local proto, h36 = rest:match("^(%d+):(%w+)$")
  local have = n36(h36)
  if proto ~= PROTO or not have then return end
  local realm = home()
  local t = liveScan(realm)
  if t <= have or not hasListings(realm, t) then return end
  local relayed = realm.lastShared and realm.lastShared.t == t
  answer("n", from, function()
    sendScan(t, (scanEntries(t, function(_, it) return it.min end)), "WHISPER", from, "reply", nil, (goneEntries(t, realm)))
  end, time() - t + (relayed and 1800 or 0))
end

-- ---------------------------------------------------------------------------
-- Catch-up: everything the guild saw since you logged off
-- ---------------------------------------------------------------------------
local CATCHUP_ITEMS, CATCHUP_POINTS = 250, 12

function Y:RequestCatchup(since, manual)
  if not canSync() then return end
  self.wantCatchup = true
  self.catchSince = since
  send("C" .. PROTO .. ":" .. b36(since))
  if manual then FI:Print("Asked your guild for prices since %s.", FI.Ago(since)) end
end

-- Points newer than `since` for our busiest items, at most 24 per item
local function sendCatchup(target, since)
  local list = busiest(home(), function(_, it) return it.mkt and it.seen and it.seen > since end)
  local sent = 0
  for i = 1, math.min(CATCHUP_ITEMS, #list) do
    local id, h = list[i][1], list[i][2].h
    local pts = {}
    for k = 1, #h, 4 do
      if h[k] > since and h[k + 1] > 0 then pts[#pts + 1] = { h[k], h[k + 1], h[k + 2] } end
    end
    if #pts > 0 then
      -- thin to one point per slot so long absences stay a few messages per item
      local span = pts[#pts][1] - since
      local width = math.max(3600, span / CATCHUP_POINTS)
      local keep, lastSlot = {}, nil
      for _, p in ipairs(pts) do
        local slot = math.floor((p[1] - since) / width)
        if slot == lastSlot then keep[#keep] = p else keep[#keep + 1] = p end
        lastSlot = slot
      end
      local entries = {}
      for _, p in ipairs(keep) do entries[#entries + 1] = b36(p[1]) .. "," .. b36(p[2]) .. "," .. b36(p[3]) end
      packed("K" .. b36(id) .. ":", entries, "WHISPER", target, "bulk")
      sent = sent + 1
    end
  end
  send("G" .. b36(sent), "WHISPER", target, "bulk")
end

local function onCatchupRequest(from, rest)
  local proto, s36 = rest:match("^(%d+):(%w+)$")
  local since = n36(s36)
  if proto ~= PROTO or not since then return end
  -- only answer if we actually saw something after they left
  if (home().lastScan or 0) <= since then return end
  answer("c", from, function() sendCatchup(from, since) end)
end

local function onCatchup(from, rest)
  if not Y.wantCatchup then return end
  local id36, body = rest:match("^(%w+):(.*)$")
  local id = n36(id36)
  if not id then return end
  local points = {}
  for entry in body:gmatch("[^;]+") do
    local t, p, q = entry:match("^(%w+),(%w+),(%w+)$")
    t, p, q = n36(t), n36(p), n36(q)
    -- only the gap we asked about, and nothing from the future
    if t and p and p > 0 and t > (Y.catchSince or 0) and t <= time() + 300 then points[#points + 1] = { t, p, q } end
  end
  table.sort(points, function(a, b) return a[1] < b[1] end)
  local realm = home()
  local added = H.Merge(realm, id, points, { fine = true })
  if added > 0 then
    Y.catchItems = (Y.catchItems or 0) + 1
    Y.catchPoints = (Y.catchPoints or 0) + added
    local newest = points[#points][1]
    if newest > (Y.catchNewest or 0) then Y.catchNewest = newest end
  end
end

local function onCatchupDone(from)
  if not Y.wantCatchup then return end
  Y.wantCatchup = false
  local realm = home()
  if (Y.catchItems or 0) > 0 then
    if (Y.catchNewest or 0) > (realm.lastScan or 0) then
      realm.lastScan = Y.catchNewest
      realm.lastShared = { from = from, t = Y.catchNewest, items = Y.catchItems }
    end
    H.cache = nil
    FI:Print("Caught up: %s price points for %s items from %s, covering the time you were away.",
      FI.Number(Y.catchPoints), FI.Number(Y.catchItems), from)
    FI:Fire("FI_DATA_MERGED", from)
  end
  Y.catchItems, Y.catchPoints, Y.catchNewest = 0, 0, 0
end

local function onHistory(from, rest)
  if not Y.wantHistory then return end
  local id36, body = rest:match("^(%w+):(.*)$")
  local id = n36(id36)
  if not id then return end
  local points = {}
  for entry in body:gmatch("[^;]+") do
    local d, p, q = entry:match("^(%w+),(%w+),(%w+)$")
    d, p, q = n36(d), n36(p), n36(q)
    if d and p and p > 0 then points[#points + 1] = { d * 86400 + 43200, p, q } end
  end
  table.sort(points, function(a, b) return a[1] < b[1] end)
  local added = H.Merge(home(), id, points, { source = "guild history" })
  Y.histItems = (Y.histItems or 0) + (added > 0 and 1 or 0)
  Y.histPoints = (Y.histPoints or 0) + added
end

local function onHistoryDone(from)
  if not Y.wantHistory then return end
  Y.wantHistory = false
  H.cache = nil
  FI:Print("Got %s days of price history for %s items from %s.", FI.Number(Y.histPoints or 0), FI.Number(Y.histItems or 0), from)
  Y.histPoints, Y.histItems = 0, 0
  FI:Fire("FI_DATA_MERGED", from)
end

-- ---------------------------------------------------------------------------
-- Wiring
-- ---------------------------------------------------------------------------
local function me()
  local name = UnitName("player")
  return name
end

-- Is this message our own, come back to us? The guild channel echoes what we send.
-- Some servers name players in addon chat with a surname ("Trenjamin Fentinyahoo")
-- while UnitName says "Trenjamin", so comparing names alone missed our own messages:
-- we answered our own requests (minutes of whispers to ourselves) and counted
-- ourselves as a guildmate. Our first guild message coming back, under a name that
-- starts with ours, tells us the name addon chat uses for us.
local function isMe(who, text, channel)
  local mine = me()
  if not who or who == mine or who == selfName then return true end
  if selfName or not mine or channel ~= "GUILD" then return false end
  local at = recentGuild[text]
  if at and GetTime() - at < 30 and who:sub(1, #mine + 1) == mine .. " " then
    selfName = who
    wipe(recentGuild)
    return true
  end
  return false
end

-- ---------------------------------------------------------------------------
-- Dungeon loot: one short message per boss kill, so everyone's drop chances
-- learn from the whole guild's kills. The corpse's ID means a kill looted by five
-- guildmates still counts once.
-- ---------------------------------------------------------------------------
function Y:ShareKill(guid, instance, key, boss, items)
  if not canSync() or self:ActivePeers() == 0 then return end
  local ids = {}
  for _, id in ipairs(items) do ids[#ids + 1] = b36(id) end
  local msg = table.concat({ "L" .. guid, key, boss or "", instance or "", table.concat(ids, ",") }, "^")
  if #msg > MSG_MAX then msg = msg:sub(1, MSG_MAX):gsub(",[^,]*$", "") end
  send(msg, "GUILD", nil, "loot")
end

local function onKill(rest)
  local guid, key, boss, instance, ids = strsplit("^", rest)
  if not guid or not key or key == "" then return end
  local items = {}
  for v in (ids or ""):gmatch("[^,]+") do
    local id = n36(v)
    if id and id > 0 then items[#items + 1] = id end
  end
  local L = FI.Loot
  if not L then return end
  local d = L.DB()
  local npc = L.NpcFromGUID(guid)
  if npc and not d.bossNpc[npc] then d.bossNpc[npc] = { key = key, name = boss, instance = instance } end
  L:Record(guid, instance ~= "" and instance or nil, key, boss ~= "" and boss or nil, items)
end

local function shortName(full)
  return (full and full:match("^([^%-]+)")) or full
end

FI:On("CHAT_MSG_ADDON", function(_, prefix, text, channel, from)
  if (prefix ~= PREFIX and prefix ~= NPREFIX) or not text or FI.settings.guildSync == false then return end
  local who = shortName(from)
  if channel ~= "GUILD" and channel ~= "WHISPER" then return end
  if isMe(who, text, channel) then return end
  if prefix == NPREFIX then
    -- a guildmate's scan of the neutral auction house: into the neutral market
    if channel ~= "GUILD" then return end
    H = H or FI.History
    local kind, rest = text:sub(1, 1), text:sub(2)
    Y.peers[who] = time()
    guildSeen[who] = true
    if kind == "S" then onStart("n:" .. who, rest, nil, "neutral")
    elseif kind == "B" then onBatch("n:" .. who, rest)
    elseif kind == "X" then onGone("n:" .. who, rest)
    elseif kind == "E" then onEnd("n:" .. who, who, rest)
    end
    return
  end
  H = H or FI.History
  local kind, rest = text:sub(1, 1), text:sub(2)
  Y.peers[who] = time()
  gone[who] = nil -- they're online
  if channel == "GUILD" then
    guildSeen[who] = true
    if kind == "S" then onStart(who, rest)
    elseif kind == "B" then onBatch(who, rest)
    elseif kind == "X" then onGone(who, rest)
    elseif kind == "E" then onEnd(who, who, rest)
    elseif kind == "Q" then if rest == PROTO then onRequest(who) end
    elseif kind == "N" then onScanRequest(who, rest)
    elseif kind == "C" then onCatchupRequest(who, rest)
    elseif kind == "R" then onResponding(rest)
    elseif kind == "L" then onKill(rest)
    elseif kind == "P" then Y:OnTotals(who, rest)
    elseif kind == "T" then Y:OnTotalsRequest(who, rest)
    elseif kind == "V" then
      Y:NoteVersion(who, rest)
      -- hello: say hello back so both sides know. Every time, not once a day: a hello
      -- means they just logged in or reloaded, which wiped their list of guildmates
      -- running Goonberg. Unanswered, they'd think nobody is listening and stop sending
      -- their scans to the guild. (Hellos only come at login: one whisper each.)
      if not Y.greeted[who] or time() - Y.greeted[who] > 60 then
        Y.greeted[who] = time()
        send("W" .. (FI.version or ""), "WHISPER", who)
      end
    end
  else
    -- (a version is no price data: noted from anyone who answers our hello)
    if kind == "W" then Y:NoteVersion(who, rest); return end
    if not fromGuildmate(who) then return end
    if kind == "H" then onHistory(who, rest)
    elseif kind == "F" then onHistoryDone(who)
    -- the newest scan we asked for at login
    elseif kind == "S" then if Y.wantScan then onStart("@" .. who, rest, true) end
    elseif kind == "B" then onBatch("@" .. who, rest)
    elseif kind == "X" then onGone("@" .. who, rest)
    elseif kind == "E" then onEnd("@" .. who, who, rest)
    elseif kind == "K" then onCatchup(who, rest)
    elseif kind == "G" then onCatchupDone(who) end
  end
end)

FI:On("FI_SCAN_DONE", function(_, t, from, market)
  local realm = FI:Market(market or "home")
  if t > (realm.liveScan or 0) then realm.liveScan = t end
  -- only our own scans are broadcast (shared ones carry a sender). A few seconds
  -- later, so picking what to send doesn't pile onto the frame the scan finished in.
  if from == nil and FI.Scanner and FI.Scanner.lastFinished == t then
    C_Timer.After(3, function() Y:BroadcastScan(t, market) end)
  end
end)

-- When we were last online (to know what to ask for at the next login)
local clock = CreateFrame("Frame")
clock.acc = 0
clock:SetScript("OnUpdate", function(self, e)
  self.acc = self.acc + e
  if self.acc >= 60 and FI.db then
    self.acc = 0
    home().lastOnline = time()
  end
end)
FI:On("PLAYER_LOGOUT", function() if FI.db then home().lastOnline = time() end end)

FI:On("PLAYER_LOGIN", function()
  H = FI.History
  if FI.settings.guildSync == nil then FI.settings.guildSync = true end
  if CI and CI.RegisterAddonMessagePrefix then
    CI.RegisterAddonMessagePrefix(PREFIX)
    CI.RegisterAddonMessagePrefix(NPREFIX)
  end
  Y.ready = true
  local realm = home()
  -- Guildmates heard from in the last day, kept across reloads and relogs: a scan is
  -- only sent when someone is listening, and an empty list after a /reload used to
  -- keep your scans to yourself until a guildmate happened to say something.
  local peers, now = realm.syncPeers or {}, time()
  for who, t in pairs(peers) do if now - t >= 86400 then peers[who] = nil end end
  for who, t in pairs(Y.peers) do peers[who] = math.max(peers[who] or 0, t) end
  realm.syncPeers, Y.peers = peers, peers
  local offlineSince = realm.lastOnline
  realm.lastOnline = time()
  -- a guildmate ran a newer Goonberg last time: remind at every login until you update
  C_Timer.After(20, function() Y:RemindUpdate() end)
  C_Timer.After(15, function()
    if not canSync() then return end
    send("V" .. (FI.version or ""))
    Y:RequestScan()
    if historyDepth() < 200 then
      Y:RequestHistory(false)
    elseif offlineSince and time() - offlineSince > 20 * 60 then
      Y:RequestCatchup(offlineSince, false)
    end
  end)
end)

-- Status for /goon sync
-- Guildmates' Goonberg versions (from their hellos). Versions before 0.28.1 keep
-- whispering a guildmate who logged off, which floods *their own* chat with
-- "No player named ... is currently playing": worth telling you who to nudge.
Y.versions = {}
local FIXED_SPAM = "0.28.1"
local function vnum(v)
  local a, b, c = tostring(v or ""):match("^(%d+)%.(%d+)%.?(%d*)")
  if not a then return nil end
  return tonumber(a) * 10000 + tonumber(b) * 100 + (tonumber(c) or 0)
end
-- A version as plain digits ("0.29.5"): nothing else a guildmate sends ends up in chat
local function vstr(v)
  local a, b, c = tostring(v or ""):match("^(%d+)%.(%d+)%.?(%d*)")
  if not a then return nil end
  return c ~= "" and (a .. "." .. b .. "." .. c) or (a .. "." .. b)
end

-- The newer version a guildmate runs, if we still don't have it
function Y:UpdateAvailable()
  local v = FI.db and FI.db.newestVersion
  local n, mine = vnum(v), vnum(FI.version)
  if n and mine and n > mine then return v end
end

function Y:RemindUpdate(who)
  local v = self:UpdateAvailable()
  if not v then return end
  FI:Print("|cff40c040Goonberg Terminal %s is out|r (you have %s%s). Update it with your addon manager (WowUp, CurseForge app) or from github.com/gusnino123/goonberg/releases, then /reload.",
    v, FI.version or "?", who and ("; " .. who .. " already runs it") or "")
end

function Y:NoteVersion(who, v)
  if not who or not v or v == "" then return end
  self.versions[who] = v
  local n, fixed = vnum(v), vnum(FIXED_SPAM)
  if n and fixed and n < fixed then
    self.warned = self.warned or {}
    if not self.warned[who] then
      self.warned[who] = true
      FI:Print("%s runs Goonberg %s, which spams \"No player named ... is currently playing\" in their chat when a guildmate logs off. Ask them to update (0.28.1 or newer).", who, v)
    end
  end
  -- A guildmate runs a newer Goonberg than ours: say so (once per new version) and
  -- remember it, so the window shows it and the next login reminds you until you update
  local mine, clean = vnum(FI.version), vstr(v)
  if n and mine and clean and n > mine and n > (vnum(FI.db and FI.db.newestVersion) or 0) then
    if FI.db then FI.db.newestVersion = clean end
    Y:RemindUpdate(who)
    FI:Fire("FI_UPDATE_AVAILABLE", clean)
  end
end

function Y:Status()
  local now, n = time(), 0
  local names = {}
  for who, t in pairs(self.peers) do
    if now - t < 86400 then n = n + 1; names[#names + 1] = who end
  end
  table.sort(names)
  local realm = home()
  FI:Print("Guild sync is %s. %d guildmate%s with Goonberg seen today%s.",
    FI.settings.guildSync == false and "off" or "on", n, n == 1 and "" or "s",
    n > 0 and (": " .. table.concat(names, ", ", 1, math.min(#names, 10))) or "")
  if realm.lastShared then
    FI:Print("Last guild scan: %s items from %s, %s.", FI.Number(realm.lastShared.items), realm.lastShared.from, FI.Ago(realm.lastShared.t))
  end
  if #queue > 0 then FI:Print("Sending your last scan: %d messages to go.", #queue) end
  local vs = {}
  for who, v in pairs(self.versions) do
    local old = (vnum(v) or 0) < (vnum(FIXED_SPAM) or 0)
    vs[#vs + 1] = (old and "|cfff0603a%s %s (update!)|r" or "%s %s"):format(who, v)
  end
  table.sort(vs)
  if #vs > 0 then FI:Print("Versions: %s  (you: %s)", table.concat(vs, ", "), FI.version or "?") end
  self:RemindUpdate()
end

-- ---------------------------------------------------------------------------
-- Leaderboard: who in the guild makes the most on the AH. Opt-in only: nothing is
-- sent unless you turn sharing on (/goon share on, or the button on the board).
-- What's shared: your P&L totals for today, 7 and 30 days (total made, flipping,
-- farming, number of sales). Never single trades, your gold or your bags.
--   P1:<today>|<7d>|<30d>   each "total,flip,farm,sales" (signed base 36)
--   P1:off                   stopped sharing: take me off
--   T1                       someone opened the board: sharers, send your totals
-- ---------------------------------------------------------------------------
local BOARD_KEEP = 30 * 86400
local SHARE_EVERY = 300 -- at most one update every 5 minutes (plus answers to requests)
local PERIODS = { "today", "week", "month" }
local function sb36(n) n = math.floor((n or 0) + 0.5); return n < 0 and ("-" .. b36(-n)) or b36(n) end
local function sn36(s)
  if not s then return nil end
  if s:sub(1, 1) == "-" then local v = n36(s:sub(2)); return v and -v end
  return n36(s)
end
Y.sb36, Y.sn36 = sb36, sn36

local function periodStart(p, now)
  now = now or time()
  if p == "today" then
    local d = date("*t", now)
    d.hour, d.min, d.sec = 0, 0, 0
    return time(d)
  end
  return now - (p == "week" and 7 or 30) * 86400
end
Y.PeriodStart = periodStart

-- your totals for the three periods
function Y:MyTotals()
  local out = {}
  for _, p in ipairs(PERIODS) do
    local s = FI.Ledger:Summary(periodStart(p))
    out[p] = { total = s.total, flip = s.net, farm = s.farmed, sales = (s.sales or 0) + (s.farmedSales or 0) }
  end
  return out
end

function Y:Board()
  local realm = home()
  realm.board = realm.board or {}
  local now = time()
  for who, e in pairs(realm.board) do
    if now - (e.t or 0) > BOARD_KEEP then realm.board[who] = nil end
  end
  return realm.board
end

function Y:Sharing() return FI.settings.sharePnl == true end

function Y:ShareTotals(force)
  if not self:Sharing() or not canSync() then return end
  local now = time()
  if not force and self.lastShare and now - self.lastShare < SHARE_EVERY then
    -- too soon: send once the wait is over
    if not self.sharePending then
      self.sharePending = true
      C_Timer.After(SHARE_EVERY - (now - self.lastShare) + 1, function()
        Y.sharePending = nil
        Y:ShareTotals(true)
      end)
    end
    return
  end
  self.lastShare = now
  local t, parts = self:MyTotals(), {}
  for _, p in ipairs(PERIODS) do
    local v = t[p]
    parts[#parts + 1] = table.concat({ sb36(v.total), sb36(v.flip), sb36(v.farm), sb36(v.sales) }, ",")
  end
  send("P" .. PROTO .. ":" .. table.concat(parts, "|"), "GUILD", nil, "board", true)
end

function Y:SetSharing(on)
  if on == self:Sharing() then return end
  FI.settings.sharePnl = on or nil
  if on then
    self.lastShare = nil
    self:ShareTotals(true)
  elseif canSync() then
    send("P" .. PROTO .. ":off", "GUILD", nil, "board", true)
  end
  FI:Fire("FI_BOARD_CHANGED")
end

function Y:OnTotals(who, rest)
  local proto, body = rest:match("^(%d+):(.*)$")
  if proto ~= PROTO or not body then return end
  local board = self:Board()
  if body == "off" then
    board[who] = nil
    return FI:Fire("FI_BOARD_CHANGED", who)
  end
  local e = { t = time(), v = self.versions and self.versions[who] }
  local i = 0
  for chunk in body:gmatch("[^|]+") do
    i = i + 1
    local a, b, c, d = chunk:match("^(%-?%w+),(%-?%w+),(%-?%w+),(%-?%w+)$")
    local p = PERIODS[i]
    if not p or not a then return end -- malformed: ignore it all
    e[p] = { total = sn36(a), flip = sn36(b), farm = sn36(c), sales = sn36(d) }
  end
  if i ~= #PERIODS then return end
  board[who] = e
  FI:Fire("FI_BOARD_CHANGED", who)
end

-- someone opened the board: sharers answer (a little apart, so not all at once)
function Y:OnTotalsRequest(who, rest)
  if rest ~= PROTO or not self:Sharing() then return end
  if self.lastShare and time() - self.lastShare < 60 then return end -- just did
  C_Timer.After(1 + math.random() * 4, function() Y:ShareTotals(true) end)
end

function Y:RequestTotals()
  if not canSync() then return false end
  local now = time()
  if self.lastAsk and now - self.lastAsk < 60 then return false end
  self.lastAsk = now
  send("T" .. PROTO, "GUILD", nil, "board", true)
  return true
end

-- keep yours current while you trade (at most every 5 minutes), and say it at login
FI:On("FI_LEDGER_CHANGED", function()
  if Y:Sharing() then FI:Debounce("shareTotals", 30, function() Y:ShareTotals() end) end
end)
FI:On("PLAYER_LOGIN", function()
  C_Timer.After(25, function() if Y:Sharing() then Y:ShareTotals(true) end end)
end)
