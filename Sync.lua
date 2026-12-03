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
-- Request/reply messages have their own version: unlike ordinary guild broadcasts,
-- every reply is bound to one fresh request and the responder selected for it.
local REQUEST_PROTO = "2"
-- Kept deliberately light (Blizzard's addon policy: no harm to realm performance):
local MAX_ITEMS = 600          -- per broadcast scan, busiest first, changed items only
local MAX_GONE = 400           -- and as many items that aren't listed any more
local RESEND_AFTER = 2 * 3600  -- unchanged items are re-sent at most every 2 hours
local HISTORY_ITEMS = 250      -- items sent to a newcomer
local HISTORY_DAYS = 21
local MSG_MAX = 250
-- Receiver limits are protocol invariants, not just sender conventions.  They leave
-- room for every message an honest sender above can produce while bounding one peer.
local MAX_SCAN_BYTES = 128 * 1024
local MAX_SCAN_MESSAGES = 256
local MAX_SCAN_SESSIONS = 64
local SCAN_TTL = 180
local BULK_TTL = 20 * 60
local MAX_BULK_BYTES = 256 * 1024
local MAX_BULK_MESSAGES = 2048
local MAX_REALM_ITEMS = 20000
local MAX_QUEUE = 2048
local MAX_PEER_BULK_QUEUE = 1100
local MAX_WIRE_NUMBER = 9007199254740991 -- largest exactly represented Lua integer
local MAX_ITEM_ID = 10000000
local MAX_QUANTITY = 1000000
local MAX_PRICE = 1000000000000
local MAX_SCAN_AGE = 2 * 86400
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

local function whole(n, lo, hi)
  return type(n) == "number" and n == math.floor(n) and n >= lo and n <= hi
end
local function itemID(n) return whole(n, 1, MAX_ITEM_ID) end
local function wireNumber(n, positive)
  return whole(n, positive and 1 or 0, MAX_PRICE)
end
local function quantity(n) return whole(n, 0, MAX_QUANTITY) end

local function closeValue(a, b, ratio, absolute)
  if not a or not b or a <= 0 or b <= 0 then return false end
  return math.abs(a - b) <= math.max(absolute or 0, math.max(a, b) * (ratio - 1))
end

-- Two scans corroborate only when they describe effectively the same observation.
-- Sender identity comes from Blizzard's addon event, not from message text.
function Y.ObservationsAgree(a, b)
  return a and b and (a.gone or false) == (b.gone or false) and math.abs(a.t - b.t) <= 15 * 60
    and (a.gone or (closeValue(a.mkt, b.mkt, 1.02, 1)
      and closeValue(a.mn, b.mn, 1.02, 1)
      and closeValue(a.qty, b.qty, 1.10, 2)
      and closeValue(a.cnt, b.cnt, 1.20, 2)))
end

local function itemSlots(realm)
  local n = 0
  for _ in pairs(realm.items) do
    n = n + 1
    if n >= MAX_REALM_ITEMS then return 0 end
  end
  return MAX_REALM_ITEMS - n
end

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
local roster, rosterAt = nil, 0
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
    roster, rosterAt = {}, GetTime()
    for i = 1, GetNumGuildMembers() or 0 do
      local full, _, _, _, _, _, _, _, online = GetGuildRosterInfo(i)
      if full then roster[baseName(full)] = online and true or false end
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
FI:On("GUILD_ROSTER_UPDATE", function() roster = nil end)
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
local selfName, selfIdentity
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
    if to and (gone[to] or offlineInGuild(to)) then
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
local function send(msg, channel, target, tag, first, prefix)
  channel = channel or "GUILD"
  -- Keep control traffic usable under load, but never let queued work grow without a
  -- ceiling.  A first-class control message may replace one queued bulk message.
  if #queue >= MAX_QUEUE and first then
    for i = #queue, 1, -1 do
      if queue[i][4] == "bulk" or queue[i][4] == "ledger" then
        table.remove(queue, i)
        break
      end
    end
  end
  if #queue >= MAX_QUEUE then return false end
  if channel == "WHISPER" and (tag == "bulk" or tag == "ledger") then
    local to, queued = baseName(target), 0
    for _, m in ipairs(queue) do
      if m[2] == "WHISPER" and m[4] == tag and baseName(m[3]) == to then
        queued = queued + 1
        if queued >= MAX_PEER_BULK_QUEUE then return false end
      end
    end
  end
  local m = { msg, channel, target, tag, prefix }
  if first then table.insert(queue, 1, m) else queue[#queue + 1] = m end
  sender:Show()
  return true
end

-- A request is elected within 30 seconds, then has a bounded transfer window. Valid
-- data keeps an active transfer alive, but never beyond its hard deadline. One fresh
-- retry prevents a guildmate who volunteers and disappears from wedging sync forever.
local REQUEST_ELECTION_TIMEOUT = 30
local REQUEST_IDLE_TIMEOUT = 5 * 60
local REQUEST_HARD_TIMEOUT = 15 * 60
local REQUEST_RETRIES = 1
local requests, requestSequence = {}, 0
local wantField = { n = "wantScan", h = "wantHistory", c = "wantCatchup" }

local function newRequestNonce()
  requestSequence = requestSequence + 1
  local tick = math.floor(GetTime() * 1000) % 1679616 -- 36^4
  return table.concat({ b36(time()), b36(tick), b36(math.random(0, 1679615)),
    b36(math.random(0, 1679615)), b36(requestSequence) }, "-")
end

local function armRequestTimeout(kind, state)
  local delay = math.max(1, state.deadline - GetTime())
  C_Timer.After(delay, function()
    if requests[kind] ~= state then return end
    if GetTime() < state.deadline then return armRequestTimeout(kind, state) end
    requests[kind] = nil
    if state.sessionKey then Y.sessions[state.sessionKey] = nil end
    if state.retries < REQUEST_RETRIES and canSync() then
      state.retry(state.retries + 1)
    else
      Y[wantField[kind]] = false
    end
  end)
end

local function beginRequest(kind, retry, retries)
  local old = requests[kind]
  if old and old.sessionKey then Y.sessions[old.sessionKey] = nil end
  local state = {
    nonce = newRequestNonce(), retries = retries or 0, retry = retry,
    deadline = GetTime() + REQUEST_ELECTION_TIMEOUT,
  }
  Y[wantField[kind]] = true
  requests[kind] = state
  armRequestTimeout(kind, state)
  return state.nonce
end

local function touchRequest(state)
  local now = GetTime()
  state.deadline = math.min(state.hardDeadline or (now + REQUEST_IDLE_TIMEOUT), now + REQUEST_IDLE_TIMEOUT)
end

local function requestFrom(kind, from, nonce)
  local state = requests[kind]
  if not state or state.nonce ~= nonce or state.responder ~= from then return nil end
  return state
end

local function finishRequest(kind, state)
  if requests[kind] == state then requests[kind] = nil end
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
    if not it.shared and not it.src and it.seen == t and it.mkt and (it.qty or 0) > 0 and (not keep or keep(id, it)) then list[#list + 1] = { id, it, it.mkt * it.qty } end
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
    if it.ownSeen == t and it.ownQty == 0 and n >= 8 and h[n - 3] == t and h[n - 1] == 0 and h[n - 5] > 0 and t - h[n - 7] < 86400 then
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

local function sendScan(t, entries, channel, target, tag, prefix, goneItems, requestNonce)
  if channel == "WHISPER" then refreshRoster() end
  local tt = b36(t)
  local request = requestNonce and (requestNonce .. ":") or ""
  send("S" .. request .. PROTO .. ":" .. tt .. ":" .. b36(#entries), channel, target, tag, nil, prefix)
  packed("B" .. request .. tt .. ":", entries, channel, target, tag, prefix)
  if goneItems then packed("X" .. request .. tt .. ":", goneItems, channel, target, tag, prefix) end
  send("E" .. request .. tt, channel, target, tag, nil, prefix)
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
local scanBlocked = {}

local function pruneScanSessions(now)
  for key, s in pairs(Y.sessions) do
    if now > s.expires then Y.sessions[key] = nil end
  end
  for key, untilAt in pairs(scanBlocked) do
    if now >= untilAt then scanBlocked[key] = nil end
  end
end

local function rejectScan(key)
  Y.sessions[key] = nil
  scanBlocked[key] = GetTime() + 30
end

local function scanSession(key, bytes)
  local s = Y.sessions[key]
  local now = GetTime()
  if not s or now > s.expires then
    Y.sessions[key] = nil
    return nil
  end
  s.messages = s.messages + 1
  s.bytes = s.bytes + bytes
  if s.messages > MAX_SCAN_MESSAGES or s.bytes > MAX_SCAN_BYTES then
    rejectScan(key)
    return nil
  end
  return s
end

local function onStart(key, rest, reply, market)
  local proto, tt, nn = rest:match("^(%d+):(%w+):(%w+)$")
  if proto ~= PROTO then return end
  local t, expected = n36(tt), n36(nn)
  local realm = FI:Market(market or "home")
  -- ignore scans older than what we already have. A login catch-up may already have
  -- brought this scan's prices (but not its listings), so the reply is judged by
  -- the listings we hold.
  local have = reply and liveScan(realm) or (realm.lastScan or 0)
  if not whole(t, 1, MAX_WIRE_NUMBER) or t <= have or t < time() - MAX_SCAN_AGE or t > time() + 300
    or not whole(expected, 0, MAX_ITEMS) then return end
  local now = GetTime()
  pruneScanSessions(now)
  if scanBlocked[key] and now < scanBlocked[key] then return end
  if not Y.sessions[key] then
    local active = 0
    for _ in pairs(Y.sessions) do active = active + 1 end
    if active >= MAX_SCAN_SESSIONS then return end
  end
  -- prev: each received item's price in our previous scan (for the Goonberg Index),
  -- noted as its entry arrives rather than by walking every item up front
  Y.sessions[key] = {
    t = t, expected = expected, received = 0, goneCount = 0, ids = {},
    bytes = #rest, messages = 1, expires = now + SCAN_TTL,
    newSlots = itemSlots(realm), prev = {}, prevScan = realm.lastScan,
    items = 0, reply = reply, market = market or "home",
  }
end

-- A scan's items are held until its end, then checked and saved together (onEnd)
local function onBatch(key, rest)
  local tt, body = rest:match("^(%w+):(.*)$")
  local s = scanSession(key, #rest)
  if not s or not tt or n36(tt) ~= s.t then return end
  if body == "" or body:sub(1, 1) == ";" or body:sub(-1) == ";" or body:find(";;", 1, true) then
    return rejectScan(key)
  end
  local realm, entries = FI:Market(s.market), {}
  for entry in body:gmatch("[^;]+") do
    local a, b, c, d, e = entry:match("^(%w+),(%w+),(%w+),(%w+),(%w+)$")
    local id, mkt, mn, qty, cnt = n36(a), n36(b), n36(c), n36(d), n36(e)
    if not itemID(id) or not wireNumber(mkt, true) or not wireNumber(mn, true)
      or not whole(qty, 1, MAX_QUANTITY) or not whole(cnt, 1, qty) or s.ids[id] then return rejectScan(key) end
    if realm.items[id] == nil then
      if s.newSlots <= 0 then return rejectScan(key) end
      s.newSlots = s.newSlots - 1
    end
    s.ids[id] = true
    entries[#entries + 1] = { id, mkt, mn, qty, cnt }
  end
  if #entries == 0 or s.received + #entries > s.expected then return rejectScan(key) end
  s.buf = s.buf or {}
  for _, entry in ipairs(entries) do s.buf[#s.buf + 1] = entry end
  s.received = s.received + #entries
end

-- What the scan found gone from the AH (saved with the rest, at its end)
local function onGone(key, rest)
  local tt, body = rest:match("^(%w+):(.*)$")
  local s = scanSession(key, #rest)
  if not s or not tt or n36(tt) ~= s.t then return end
  if body == "" or body:sub(1, 1) == ";" or body:sub(-1) == ";" or body:find(";;", 1, true) then
    return rejectScan(key)
  end
  local gone = {}
  for v in body:gmatch("[^;]+") do
    if not v:match("^%w+$") then return rejectScan(key) end
    local id = n36(v)
    if not itemID(id) or s.ids[id] then return rejectScan(key) end
    s.ids[id] = true
    gone[#gone + 1] = id
  end
  if #gone == 0 or s.goneCount + #gone > MAX_GONE then return rejectScan(key) end
  s.goneBuf = s.goneBuf or {}
  for _, id in ipairs(gone) do s.goneBuf[#s.goneBuf + 1] = id end
  s.goneCount = s.goneCount + #gone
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

local pending = {
  home = { items = {}, order = {}, nextSlot = 1 },
  neutral = { items = {}, order = {}, nextSlot = 1 },
}
local PENDING_ITEMS, PENDING_PEERS = 1200, 4
local function senderPrincipal(name)
  return canonicalIdentity(name)
end
local function recentLocal(it, obs)
  if not it then return false end
  local t, mkt, mn, qty, cnt = it.ownSeen, it.ownMkt, it.ownMin, it.ownQty, it.ownCnt
  -- Saved data from before local provenance fields existed remains a valid local anchor
  -- when its current source is plainly a scan rather than guild or imported data.
  if not t and it.seen and not it.shared and not it.src then
    t, mkt, mn, qty, cnt = it.seen, it.mkt, it.min, it.qty, it.cnt
  end
  if not t or math.abs(obs.t - t) > 15 * 60 then return false end
  return Y.ObservationsAgree(obs, {
    t = t, mkt = mkt, mn = mn, qty = qty, cnt = cnt, gone = (qty or 0) == 0,
  })
end

local function pendingSlot(market, id)
  local state = pending[market]
  if state.items[id] then return state.items[id] end
  -- Fixed-size insertion order avoids walking the market for every new item.
  local i = state.nextSlot
  local old = state.order[i]
  if old then state.items[old] = nil end
  state.order[i], state.items[id] = id, {}
  state.nextSlot = i % PENDING_ITEMS + 1
  return state.items[id]
end

local function corroborate(market, realm, from, obs)
  if recentLocal(realm.items[obs.id], obs) then return obs end
  local list = pendingSlot(market, obs.id)
  local now = time()
  for i = #list, 1, -1 do
    local prior = list[i]
    if now - prior.received > 15 * 60 then
      table.remove(list, i)
    elseif senderPrincipal(prior.from) ~= senderPrincipal(from) and Y.ObservationsAgree(prior, obs) then
      pending[market].items[obs.id] = {}
      if obs.gone then return obs end
      return {
        id = obs.id, t = math.max(prior.t, obs.t),
        mkt = math.floor((prior.mkt + obs.mkt) / 2 + 0.5),
        mn = math.floor((prior.mn + obs.mn) / 2 + 0.5),
        qty = math.floor((prior.qty + obs.qty) / 2 + 0.5),
        cnt = math.floor((prior.cnt + obs.cnt) / 2 + 0.5),
      }
    end
  end
  for i = #list, 1, -1 do
    if senderPrincipal(list[i].from) == senderPrincipal(from) then table.remove(list, i) end
  end
  obs.from, obs.received = from, now
  list[#list + 1] = obs
  while #list > PENDING_PEERS do table.remove(list, 1) end
  return nil
end

local function save(s, from)
  local realm = FI:Market(s.market)
  for _, e in ipairs(s.buf or {}) do
    local obs = corroborate(s.market, realm, from, {
      id = e[1], t = s.t, mkt = e[2], mn = e[3], qty = e[4], cnt = e[5],
    })
    if obs then
      local id, mkt, mn, qty, cnt = obs.id, obs.mkt, obs.mn, obs.qty, obs.cnt
      local old = realm.items[id]
      if old and old.mkt and old.seen == s.prevScan and s.prev[id] == nil then s.prev[id] = old.mkt end
      if Y.LooksOdd(old, obs.t, mkt, qty) then
        Y.odd = (Y.odd or 0) + 1
      else
        local ok = H.RecordShared(realm, id, obs.t, mkt, mn, qty, cnt)
        local it = realm.items[id]
        if not ok and s.reply and it and (it.seen or 0) <= obs.t then
          -- a chart-only catch-up point may already occupy this time; corroboration
          -- allows its matching listings to become current without rewriting history.
          it.mkt, it.min, it.qty, it.cnt, it.seen, it.shared, it.sharedTrusted, it.src = mkt, mn, qty, cnt, obs.t, true, true, nil
          ok = true
        end
        if ok then
          s.items = s.items + 1
          s.savedT = math.max(s.savedT or 0, obs.t)
        end
      end
    end
  end
  for _, id in ipairs(s.goneBuf or {}) do
    local obs = corroborate(s.market, realm, from, { id = id, t = s.t, gone = true })
    if obs and H.RecordGone(realm, id, obs.t, true) then
      s.gone = (s.gone or 0) + 1
      s.savedT = math.max(s.savedT or 0, obs.t)
    end
  end
end

local function onEnd(key, from, rest)
  local s = Y.sessions[key]
  Y.sessions[key] = nil
  if not s or GetTime() > s.expires or n36(rest) ~= s.t or s.received ~= s.expected then return end
  local realm = FI:Market(s.market)
  local newItems = 0
  for _, entry in ipairs(s.buf or {}) do if realm.items[entry[1]] == nil then newItems = newItems + 1 end end
  if newItems > 0 and newItems > itemSlots(realm) then return end
  if s.buf and Y.LooksForeign(realm, s.buf) then
    Y.foreign = (Y.foreign or 0) + 1
    if not Y.toldForeign then
      Y.toldForeign = true
      FI:Print("Ignored a scan from %s: it looks like another auction house's (much less listed, priced higher). Is their Goonberg up to date?", (from or "?"):gsub("%-.*", ""))
    end
    return false
  end
  save(s, from)
  if s.reply then
    Y.wantScan = false
  end
  if s.items == 0 and not s.gone then return true end
  local savedT = s.savedT or s.t
  local newer = savedT > (realm.lastScan or 0)
  if newer then
    realm.lastScan = savedT
    realm.scans = (realm.scans or 0) + 1
    realm.scanDays = realm.scanDays or {}
    realm.scanDays[math.floor(savedT / 86400)] = true
    H.UpdateIndex(realm, s.prev, savedT)
  end
  H.cache = nil
  if newer or s.reply then
    realm.lastShared = { from = from, t = savedT, items = s.items }
    FI:Fire("FI_SCAN_DONE", savedT, from, s.market)
  else
    FI:Fire("FI_DATA_MERGED", from)
  end
  return true
end

-- ---------------------------------------------------------------------------
-- Newest scan at login: whoever holds the guild's newest scan whispers it to you
-- ---------------------------------------------------------------------------
local function requestScanAttempt(retries)
  local nonce = beginRequest("n", requestScanAttempt, retries)
  send("N" .. REQUEST_PROTO .. ":" .. b36(liveScan(home())) .. ":" .. nonce)
end

function Y:RequestScan(manual)
  if not canSync() then
    if manual then FI:Print("Guild sync needs a guild (and /goon sync on).") end
    return
  end
  self.wantScan = true
  requestScanAttempt(0)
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

local function newBulkState(realm)
  return {
    expires = GetTime() + BULK_TTL, bytes = 0, messages = 0,
    ids = {}, items = 0, points = 0, newSlots = itemSlots(realm),
  }
end

local function bulkMessage(state, from, rest)
  if not state or GetTime() > state.expires then return nil end
  if state.from and state.from ~= from then return nil end
  state.from = from
  state.bytes = state.bytes + #rest
  state.messages = state.messages + 1
  if state.bytes > MAX_BULK_BYTES or state.messages > MAX_BULK_MESSAGES then return nil end
  return state
end

local function bulkItem(state, realm, id, perItemMax)
  local rec = state.ids[id]
  if rec then return rec end
  if state.items >= HISTORY_ITEMS then return nil end
  if realm.items[id] == nil then
    if state.newSlots <= 0 then return nil end
    state.newSlots = state.newSlots - 1
  end
  rec = { id = id, n = 0, times = {}, points = {}, max = perItemMax }
  state.ids[id] = rec
  state.items = state.items + 1
  return rec
end

local function requestHistoryAttempt(retries)
  Y.historyRx = newBulkState(home())
  local nonce = beginRequest("h", requestHistoryAttempt, retries)
  send("Q" .. REQUEST_PROTO .. ":" .. nonce)
end

function Y:RequestHistory(manual)
  if not canSync() then
    if manual then FI:Print("Guild sync needs a guild (and /goon sync on).") end
    return
  end
  self.wantHistory = true
  requestHistoryAttempt(0)
  if manual then FI:Print("Asked your guild for price history...") end
end

-- Daily closes of our busiest items, one message per item. Preparing the list before
-- election lets the responder declare a count which completion must later satisfy.
local function historyEntries()
  local now = time()
  local list = busiest(home(), function(_, it) return it.mkt and it.h and it.h[1] end)
  local items = {}
  for i = 1, math.min(HISTORY_ITEMS, #list) do
    local id, it = list[i][1], list[i][2]
    local days, h = {}, H.TrustedHistory(it)
    for k = 1, #h, 4 do
      if h[k + 1] > 0 and now - h[k] <= HISTORY_DAYS * 86400 then
        days[math.floor(h[k] / 86400)] = { h[k + 1], h[k + 2] } -- last point of each day wins
      end
    end
    local entries = {}
    for d, v in pairs(days) do entries[#entries + 1] = b36(d) .. "," .. b36(v[1]) .. "," .. b36(v[2]) end
    if #entries > 0 then
      table.sort(entries)
      items[#items + 1] = { id = id, entries = entries }
    end
  end
  return items
end

local function sendHistory(target, nonce, items)
  for _, item in ipairs(items) do
    packed("H" .. nonce .. ":" .. b36(item.id) .. ":", item.entries, "WHISPER", target, "bulk")
  end
  send("F" .. nonce .. ":" .. b36(#items), "WHISPER", target, "bulk")
end

-- One guildmate answers each request: everyone who could waits a moment, the one
-- whose wait ends first says so ("R"), and the others stand down. Fresher data
-- means a shorter wait, so the best-informed guildmate usually answers. A guildmate
-- already busy sending waits longer, so one with nothing to send answers instead.
-- "R" jumps the line: stuck behind other messages it used to arrive too late, and
-- three or four guildmates would all send the same history.
local responding = {}
local answered = {}
local function allowAnswer(kind, from)
  local key = kind .. ":" .. from
  local now = GetTime()
  if answered[key] and now - answered[key] < 15 then return false end
  answered[key] = now
  return true
end
local function answer(kind, from, nonce, expected, fn, age)
  local key = kind .. ":" .. from .. ":" .. nonce
  local pending = { fn = fn, claim = newRequestNonce() }
  responding[key] = pending
  age = age or (time() - (home().lastScan or 0))
  local wait = 1 + math.min(5, age / 3600) + math.min(10, #queue / 20) + math.random() * 2
  C_Timer.After(wait, function()
    if responding[key] == pending then
      pending.claimed = true
      send("R" .. key .. ":" .. b36(expected) .. ":" .. pending.claim, nil, nil, nil, true)
      C_Timer.After(REQUEST_ELECTION_TIMEOUT, function()
        if responding[key] == pending then responding[key] = nil end
      end)
    end
  end)
end

local function onRequest(from, rest)
  local proto, nonce = rest:match("^(%d+):([%w%-]+)$")
  if proto ~= REQUEST_PROTO or not nonce then return end
  if not allowAnswer("h", from) then return end
  if historyDepth() < 5 then return end
  local items = historyEntries()
  answer("h", from, nonce, #items, function() sendHistory(from, nonce, items) end)
end

local function ownRequestName(name)
  local mine = canonicalIdentity(selfIdentity or selfName or UnitName("player"))
  return mine ~= nil and canonicalIdentity(name) == mine
end

-- The first valid claim is recorded by the requester. Only the requester's A message
-- can start the selected responder or stand the other candidates down.
local function onResponding(from, rest)
  local kind, requester, nonce, total, claim = rest:match("^([hnc]):(.-):([%w%-]+):(%w+):([%w%-]+)$")
  local expected = n36(total)
  local state = kind and requests[kind]
  local maxExpected = kind == "n" and MAX_ITEMS or HISTORY_ITEMS
  if not state or not expected or expected > maxExpected or not claim or not ownRequestName(requester)
      or state.nonce ~= nonce or state.responder then return end
  state.responder, state.expected, state.claim = from, expected, claim
  state.hardDeadline = GetTime() + REQUEST_HARD_TIMEOUT
  touchRequest(state)
  send("A" .. kind .. ":" .. requester .. ":" .. nonce .. ":" .. claim, nil, nil, nil, true)
end

local function onSelected(from, rest)
  local kind, requester, nonce, claim = rest:match("^([hnc]):(.-):([%w%-]+):([%w%-]+)$")
  if not kind or from ~= requester then return end
  local key = kind .. ":" .. requester .. ":" .. nonce
  local pending = responding[key]
  if not pending or not pending.claimed or pending.claim ~= claim then return end
  responding[key] = nil
  pending.fn()
end

-- Someone logged in and wants the newest scan: send ours if it's newer than theirs.
-- Whoever scanned it answers before guildmates who only received it.
local function onScanRequest(from, rest)
  local proto, h36, nonce = rest:match("^(%d+):(%w+):([%w%-]+)$")
  local have = n36(h36)
  if proto ~= REQUEST_PROTO or not have or not nonce then return end
  if not allowAnswer("n", from) then return end
  local realm = home()
  local t = liveScan(realm)
  if t <= have or not hasListings(realm, t) then return end
  if realm.lastShared and realm.lastShared.t == t then return end
  local entries = scanEntries(t, function(_, it) return it.min end)
  local goneItems = goneEntries(t, realm)
  answer("n", from, nonce, #entries, function()
    sendScan(t, entries, "WHISPER", from, "reply", nil, goneItems, nonce)
  end, time() - t)
end

-- ---------------------------------------------------------------------------
-- Catch-up: everything the guild saw since you logged off
-- ---------------------------------------------------------------------------
local CATCHUP_ITEMS, CATCHUP_POINTS = 250, 12

local function requestCatchupAttempt(since, retries)
  Y.catchRx = newBulkState(home())
  local nonce = beginRequest("c", function(nextRetry) requestCatchupAttempt(since, nextRetry) end, retries)
  send("C" .. REQUEST_PROTO .. ":" .. b36(since) .. ":" .. nonce)
end

function Y:RequestCatchup(since, manual)
  if not canSync() then return end
  self.wantCatchup = true
  self.catchSince = since
  requestCatchupAttempt(since, 0)
  if manual then FI:Print("Asked your guild for prices since %s.", FI.Ago(since)) end
end

-- Points newer than `since` for our busiest items, at most 24 per item
local function catchupEntries(since)
  local list = busiest(home(), function(_, it) return it.mkt and it.seen and it.seen > since end)
  local items = {}
  for i = 1, math.min(CATCHUP_ITEMS, #list) do
    local id, h = list[i][1], H.TrustedHistory(list[i][2])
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
      items[#items + 1] = { id = id, entries = entries }
    end
  end
  return items
end

local function sendCatchup(target, nonce, items)
  for _, item in ipairs(items) do
    packed("K" .. nonce .. ":" .. b36(item.id) .. ":", item.entries, "WHISPER", target, "bulk")
  end
  send("G" .. nonce .. ":" .. b36(#items), "WHISPER", target, "bulk")
end

local function onCatchupRequest(from, rest)
  local proto, s36, nonce = rest:match("^(%d+):(%w+):([%w%-]+)$")
  local since = n36(s36)
  if proto ~= REQUEST_PROTO or not since or not nonce then return end
  if not allowAnswer("c", from) then return end
  -- only answer if we actually saw something after they left
  if (home().lastScan or 0) <= since then return end
  local items = catchupEntries(since)
  answer("c", from, nonce, #items, function() sendCatchup(from, nonce, items) end)
end

local function onCatchup(from, rest)
  local nonce, id36, body = rest:match("^([%w%-]+):(%w+):(.*)$")
  local request = requestFrom("c", from, nonce)
  if not Y.wantCatchup or not request then return end
  local state = bulkMessage(Y.catchRx, from, rest)
  if not state then Y.wantCatchup, Y.catchRx = false, nil; return end
  touchRequest(request)
  local id = n36(id36)
  if not itemID(id) or body == "" or body:sub(1, 1) == ";" or body:sub(-1) == ";"
    or body:find(";;", 1, true) then Y.wantCatchup, Y.catchRx = false, nil; return end
  local realm = home()
  local rec = bulkItem(state, realm, id, CATCHUP_POINTS + 1)
  if not rec then Y.wantCatchup, Y.catchRx = false, nil; return end
  local points = {}
  for entry in body:gmatch("[^;]+") do
    local t, p, q = entry:match("^(%w+),(%w+),(%w+)$")
    t, p, q = n36(t), n36(p), n36(q)
    -- only the gap we asked about, and nothing from the future
    if not whole(t, 1, MAX_WIRE_NUMBER) or not wireNumber(p, true) or not quantity(q)
      or t <= (Y.catchSince or 0) or t > time() + 300 or rec.times[t]
      or rec.n + #points >= rec.max then Y.wantCatchup, Y.catchRx = false, nil; return end
    points[#points + 1] = { t, p, q }
  end
  if #points == 0 or state.points + #points > HISTORY_ITEMS * (CATCHUP_POINTS + 1) then
    Y.wantCatchup, Y.catchRx = false, nil
    return
  end
  for _, p in ipairs(points) do rec.times[p[1]] = true end
  rec.n = rec.n + #points
  state.points = state.points + #points
  table.sort(points, function(a, b) return a[1] < b[1] end)
  for _, point in ipairs(points) do rec.points[#rec.points + 1] = point end
end

local function onCatchupDone(from, rest)
  local nonce, count = rest:match("^([%w%-]+):(%w+)$")
  local request = requestFrom("c", from, nonce)
  if not Y.wantCatchup or not request or n36(count) ~= request.expected then return end
  local state, declared = Y.catchRx, n36(count)
  if state and state.from and state.from ~= from then return end
  if state and not state.from then state.from = from end
  if not state or GetTime() > state.expires or state.from ~= from
    or not whole(declared, 0, HISTORY_ITEMS) or declared ~= state.items or declared ~= request.expected then
    Y.wantCatchup, Y.catchRx = false, nil
    return
  end
  local realm = home()
  local newItems = 0
  for id in pairs(state.ids) do if realm.items[id] == nil then newItems = newItems + 1 end end
  if newItems > itemSlots(realm) then Y.wantCatchup, Y.catchRx = false, nil; return end
  for _, rec in pairs(state.ids) do
    local added = H.Merge(realm, rec.id, rec.points, { fine = true, untrusted = true, source = "guild catch-up" })
    if added > 0 then
      Y.catchItems = (Y.catchItems or 0) + 1
      Y.catchPoints = (Y.catchPoints or 0) + added
      table.sort(rec.points, function(a, b) return a[1] < b[1] end)
      local newest = rec.points[#rec.points][1]
      if newest > (Y.catchNewest or 0) then Y.catchNewest = newest end
    end
  end
  finishRequest("c", request)
  Y.wantCatchup = false
  Y.catchRx = nil
  if (Y.catchItems or 0) > 0 then
    H.cache = nil
    FI:Print("Caught up: %s price points for %s items from %s, covering the time you were away.",
      FI.Number(Y.catchPoints), FI.Number(Y.catchItems), from)
    FI:Fire("FI_DATA_MERGED", from)
  end
  Y.catchItems, Y.catchPoints, Y.catchNewest = 0, 0, 0
end

local function onHistory(from, rest)
  local nonce, id36, body = rest:match("^([%w%-]+):(%w+):(.*)$")
  local request = requestFrom("h", from, nonce)
  if not Y.wantHistory or not request then return end
  local state = bulkMessage(Y.historyRx, from, rest)
  if not state then Y.wantHistory, Y.historyRx = false, nil; return end
  touchRequest(request)
  local id = n36(id36)
  if not itemID(id) or body == "" or body:sub(1, 1) == ";" or body:sub(-1) == ";"
    or body:find(";;", 1, true) then Y.wantHistory, Y.historyRx = false, nil; return end
  local realm = home()
  local rec = bulkItem(state, realm, id, HISTORY_DAYS + 1)
  if not rec then Y.wantHistory, Y.historyRx = false, nil; return end
  local points = {}
  for entry in body:gmatch("[^;]+") do
    local d, p, q = entry:match("^(%w+),(%w+),(%w+)$")
    d, p, q = n36(d), n36(p), n36(q)
    local t = d and d * 86400 + 43200
    if not whole(d, 0, MAX_WIRE_NUMBER) or not wireNumber(p, true) or not quantity(q)
      or t < time() - (HISTORY_DAYS + 1) * 86400 or t > time() + 12 * 3600 + 300
      or rec.times[t] or rec.n + #points >= rec.max then
      Y.wantHistory, Y.historyRx = false, nil
      return
    end
    points[#points + 1] = { t, p, q }
  end
  if #points == 0 or state.points + #points > HISTORY_ITEMS * (HISTORY_DAYS + 1) then
    Y.wantHistory, Y.historyRx = false, nil
    return
  end
  for _, p in ipairs(points) do rec.times[p[1]] = true end
  rec.n = rec.n + #points
  state.points = state.points + #points
  table.sort(points, function(a, b) return a[1] < b[1] end)
  for _, point in ipairs(points) do rec.points[#rec.points + 1] = point end
end

local function onHistoryDone(from, rest)
  local nonce, count = rest:match("^([%w%-]+):(%w+)$")
  local request = requestFrom("h", from, nonce)
  if not Y.wantHistory or not request or n36(count) ~= request.expected then return end
  local state, declared = Y.historyRx, n36(count)
  if state and state.from and state.from ~= from then return end
  if state and not state.from then state.from = from end
  if not state or GetTime() > state.expires or state.from ~= from
    or not whole(declared, 0, HISTORY_ITEMS) or declared ~= state.items or declared ~= request.expected then
    Y.wantHistory, Y.historyRx = false, nil
    return
  end
  local realm = home()
  local newItems = 0
  for id in pairs(state.ids) do if realm.items[id] == nil then newItems = newItems + 1 end end
  if newItems > itemSlots(realm) then Y.wantHistory, Y.historyRx = false, nil; return end
  for _, rec in pairs(state.ids) do
    local added = H.Merge(realm, rec.id, rec.points, { source = "guild history", untrusted = true })
    Y.histItems = (Y.histItems or 0) + (added > 0 and 1 or 0)
    Y.histPoints = (Y.histPoints or 0) + added
  end
  finishRequest("h", request)
  Y.wantHistory = false
  Y.historyRx = nil
  H.cache = nil
  FI:Print("Got %s days of price history for %s items from %s.", FI.Number(Y.histPoints or 0), FI.Number(Y.histItems or 0), from)
  Y.histPoints, Y.histItems = 0, 0
  FI:Fire("FI_DATA_MERGED", from)
end

-- One small sweeper expires unfinished transfers even if their sender goes silent.
local receiveGuard = CreateFrame("Frame")
receiveGuard.acc = 0
receiveGuard:SetScript("OnUpdate", function(self, elapsed)
  self.acc = self.acc + elapsed
  if self.acc < 5 then return end
  self.acc = 0
  local now = GetTime()
  pruneScanSessions(now)
  for key, at in pairs(answered) do if now - at >= 15 then answered[key] = nil end end
  if Y.historyRx and now > Y.historyRx.expires then
    Y.historyRx, Y.wantHistory = nil, false
  end
  if Y.catchRx and now > Y.catchRx.expires then
    Y.catchRx, Y.wantCatchup = nil, false
  end
end)

local function onScanReply(kind, from, rest)
  local nonce, payload = rest:match("^([%w%-]+):(.*)$")
  local state = requestFrom("n", from, nonce)
  if not Y.wantScan or not state then return end
  local key = "@" .. nonce
  if kind == "S" then
    if state.started then return end
    onStart(key, payload, true)
    local session = Y.sessions[key]
    if not session or session.expected ~= state.expected then
      Y.sessions[key] = nil
      return
    end
    state.started = true
    state.sessionKey = key
    touchRequest(state)
  elseif not state.started then
    return
  elseif kind == "B" then
    onBatch(key, payload)
    touchRequest(state)
  elseif kind == "X" then
    onGone(key, payload)
    touchRequest(state)
  elseif kind == "E" and onEnd(key, from, payload) then
    finishRequest("n", state)
  end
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
local function isMe(who, text, channel, identity)
  local mine = me()
  if not who or who == mine or who == selfName then
    if who and channel == "GUILD" and recentGuild[text] then selfIdentity = identity or who end
    return true
  end
  if selfName or not mine or channel ~= "GUILD" then return false end
  local at = recentGuild[text]
  if at and GetTime() - at < 30 and who:sub(1, #mine + 1) == mine .. " " then
    selfName = who
    selfIdentity = identity or who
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
  local identity = from or who
  if channel ~= "GUILD" and channel ~= "WHISPER" then return end
  if isMe(who, text, channel, identity) then return end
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
    elseif kind == "E" then onEnd("n:" .. who, identity, rest)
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
    elseif kind == "E" then onEnd(who, identity, rest)
    elseif kind == "Q" then onRequest(identity, rest)
    elseif kind == "N" then onScanRequest(identity, rest)
    elseif kind == "C" then onCatchupRequest(identity, rest)
    elseif kind == "R" then onResponding(identity, rest)
    elseif kind == "A" then onSelected(identity, rest)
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
    if kind == "H" then onHistory(identity, rest)
    elseif kind == "F" then onHistoryDone(identity, rest)
    -- the newest scan we asked for at login
    elseif kind == "S" or kind == "B" or kind == "X" or kind == "E" then onScanReply(kind, identity, rest)
    elseif kind == "K" then onCatchup(identity, rest)
    elseif kind == "G" then onCatchupDone(identity, rest) end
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
