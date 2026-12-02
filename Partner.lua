-- Goonberg Terminal: partner link (a shared ledger)
-- Two guildmates who trade together link up. From then on each sees the other's Auction
-- House purchases and sales on the Ledger tab, beside their own and summed.
-- Both have to say yes: one asks (/goon partner <name>, or the Ledger tab), the other
-- accepts. Only AH purchases and sales are sent, only to that one player, by addon
-- whisper; nothing goes to the guild. Unlinking removes the other's trades from your
-- saved data. A link belongs to the character that made it.
--   I2:<nonce>             will you link with me? (the nonce binds this question)
--   A2:<nonce> / D2:<nonce> yes / no (also: the asker taking the question back)
--   U1                     the link is over
--   H1:<ledger>:<have>:<r> hello: "of your ledger <ledger> I hold trades up to number
--                          <have>". r = 1 asks for a hello back, so both sides catch up
--   S1:<ledger>:<from>:<through>:<count>   a chunk of trades starts
--   B<n,t,k,q,g,f,name;...>                trades (numbers in base 36; k: b bought, s sold)
--   E1:<through>           the chunk is complete: only now does the receiver keep it
--   C1:<ledger>:<have>:<t> sent with a hello: "your trade number <have> happened at <t>".
--                          If it didn't, the sender's ledger went back to an older save
--                          and starts over under a new name. Older clients ignore it
--   W1:<a>-<b>,...         the pauses: trades from a up to b (0: still paused) don't count.
--                          Sent with each hello and on pause / resume; older clients
--                          ignore it
---@type string, GoonbergTerminal
local _, FI = ...
---@class GT.Partner
local P = {}
FI.Partner = P
local Y = FI.Sync
local b36, n36 = Y.b36, Y.n36

local PREFIX = "GoonbergPair"
local PROTO = "1"
local LINK_PROTO = "2"
local MSG_MAX = 250
local CHUNK = 60                 -- trades per chunk: a lost message costs one chunk, not the whole transfer
local PAUSE_AHEAD_MAX = 7200     -- a pause from the partner can't start further ahead than this (0.43.0/0.43.1 started an hour late)
local PAUSE_RECEIVE_SKEW = 300   -- peer pause transitions cannot claim more than five minutes of history
local PAUSES_SENT = 10           -- the newest pauses each W message carries
local INVITE_KEEP = 7 * 86400    -- an unanswered question is forgotten after a week
local NAME_MAX = 100
local TRANSFER_TTL = 5 * 60
local MAX_TRANSFER_BYTES = 16 * 1024
local MAX_TRANSFER_MESSAGES = CHUNK
local MAX_RETAINED_ENTRIES = 10000
local MAX_PAUSES = 256
local MAX_SEQUENCE = 2147483647
local MAX_QUANTITY = 2147483647
local MAX_WIRE_NUMBER = 9007199254740991
P.MIN_VERSION = "0.54"           -- the first Goonberg with identity-bound linking

local CI = C_ChatInfo

local function me() return UnitName("player") or "?" end
local function short(full) return (full and full:match("^([^%-]+)")) or full end

-- The same player? Addon chat on some servers adds a surname ("Bob Smith" for "Bob").
local function same(a, b)
  if not a or not b then return false end
  a, b = short(a), short(b)
  a, b = a:lower(), b:lower()
  return a == b or a:sub(1, #b + 1) == b .. " " or b:sub(1, #a + 1) == a .. " "
end

local function whole(n, lo, hi)
  return type(n) == "number" and n == math.floor(n) and n >= lo and n <= hi
end

local function changed(...) FI:Fire("FI_PARTNER_CHANGED", ...) end

-- ---------------------------------------------------------------------------
-- Saved data: per character, with your faction's market (FI:Market("home"))
--   link = { name, id, state = "invited"|"linked"|"suspended", at, split,
--            epoch, have, entries, synced,   -- the partner's trades we hold
--            off = { { a, b }, ... },        -- pauses (P:Pause), shared with the partner
--            paid = { { t, d = "out"|"in", g, via = "trade"|"mail"|"typed" }, ... } }
--                                            -- gold between the two of you (P:Payments)
--   invites = { [identity] = { name, id, nonce, at } }
--   only = { [lowercase item name] = item name }  -- the items the totals count (none: all)
-- ---------------------------------------------------------------------------
function P:Data()
  local realm = FI:Market("home")
  realm.partner = realm.partner or {}
  local who = me()
  local d = realm.partner[who]
  if not d then
    d = { invites = {} }
    realm.partner[who] = d
  end
  d.invites = d.invites or {}
  return d
end

function P:Link() return self:Data().link end

function P:Linked()
  local link = self:Link()
  return link ~= nil and link.state == "linked"
end

-- Can we whisper at all? (a partner is a guildmate, so no guild means no link)
function P:Ready()
  return self.ready == true and CI ~= nil and CI.SendAddonMessage ~= nil and IsInGuild() and true or false
end

local function requestRoster()
  if Y.RefreshRoster then Y.RefreshRoster() end
end

local function guildIdentity(name, exact)
  local member, online, id, available = Y:GuildMemberIdentity(name, exact)
  if not available then requestRoster() end
  return member, online, id, available
end

local function newNonce()
  local parts = {}
  for i = 1, 6 do
    local part = b36(math.random(0, 46655))
    parts[i] = ("000" .. part):sub(-3)
  end
  return table.concat(parts)
end

local function validNonce(value)
  return type(value) == "string" and #value == 18 and value:match("^[0-9a-z]+$") ~= nil
end

local function findInvite(data, name)
  local foundKey, found, newest, looseKey, loose, ambiguous
  local wanted = name and name ~= "" and name:lower() or nil
  for key, invite in pairs(data.invites) do
    if type(invite) == "table" and type(invite.name) == "string" and type(invite.id) == "string"
        and validNonce(invite.nonce) and type(invite.at) == "number" then
      if wanted then
        if tostring(key):lower() == wanted or invite.id:lower() == wanted or invite.name:lower() == wanted then
          return key, invite
        elseif same(invite.name, name) then
          if loose then ambiguous = true else looseKey, loose = key, invite end
        end
      elseif not newest or invite.at > newest then
        foundKey, found, newest = key, invite, invite.at
      end
    end
  end
  if wanted then return not ambiguous and looseKey or nil, not ambiguous and loose or nil end
  return foundKey, found
end

-- The newest unanswered question, or the one from `name`. Legacy timestamp-only
-- questions are deliberately not accepted because they were never identity-bound.
function P:Asker(name)
  local _, invite = findInvite(self:Data(), name)
  return invite and invite.name or nil
end

local function suspend(link)
  if not link or link.state ~= "linked" then return end
  link.state, link.suspended = "suspended", time()
  P.session, P.sentThrough = nil, nil
  Y:DropTagged("ledger")
  FI:Print("The ledger link with %s is suspended because they are no longer in your guild roster. Saved trades remain, but linking again requires both of you to consent.", link.name)
  changed()
end

-- Revalidates an existing link against a non-empty roster. Legacy links are upgraded
-- only when their saved name uniquely resolves; absent peers are suspended, never
-- silently resumed, so leaving and returning requires a new invitation and acceptance.
function P:ValidateLink()
  local link = self:Link()
  if not link or link.state ~= "linked" then return false end
  local member, _, id, available = guildIdentity(link.id or link.name, link.id ~= nil)
  if not available then return false end
  if not member or (link.id and id ~= link.id) then suspend(link); return false end
  if link.id ~= id or link.name ~= member then
    link.id, link.name = id, member
    changed()
  end
  return true
end

function P:AuthorizedLink()
  if not self:Ready() or not self:ValidateLink() then return nil end
  return self:Link()
end

local function whisper(msg, to, tag, first)
  local member, _, id, available = guildIdentity(to, true)
  if not available or not member or not id then return false end

  local kind = msg:sub(1, 1)
  local association, requiredState, requiredNonce
  if kind == "I" then
    association, requiredState, requiredNonce = P:Link(), "invited", msg:match("^I%d+:(.+)$")
  elseif kind == "A" or kind == "H" or kind == "S" or kind == "B" or kind == "E" or kind == "W" or kind == "C" then
    association, requiredState = P:Link(), "linked"
  end
  if association and association.id ~= id then return false end
  if requiredState and (not association or association.state ~= requiredState) then return false end

  local function stillAuthorized(target)
    local _, _, currentId, rosterAvailable = Y:GuildMemberIdentity(target, true)
    if not rosterAvailable or currentId ~= id then
      if association and association.state == "linked" then P:ValidateLink() end
      return false
    end
    if not association then return true end
    if P:Link() ~= association or association.state ~= requiredState or association.id ~= id then return false end
    return not requiredNonce or association.nonce == requiredNonce
  end
  return Y.Send(msg, "WHISPER", member, tag or "pair", first, PREFIX, stillAuthorized)
end

-- ---------------------------------------------------------------------------
-- Your own trades, numbered. Each AH purchase and sale gets a running number the
-- first time it's shared, so a partner can say "I have yours up to 412" and get only
-- what's new. The numbers belong to this saved ledger (its name is a random one): if
-- the ledger is wiped or restored from a backup, it gets a new name and the partner
-- starts over.
-- ---------------------------------------------------------------------------
local function shareable(e)
  return (e.k == "buy" or e.k == "sale") and e.i ~= nil and e.t ~= nil
end

local function newEpoch(d)
  d.pairEpoch = b36(time()) .. b36(math.random(1, 46655))
  d.pairSeq = 0
  for _, e in ipairs(d.entries) do e.sn = nil end
  P.numberedData, P.numberedCount, P.numberedEntries = nil, nil, nil
end

function P:Numbered()
  local d = FI.Ledger:Data()
  if not d.pairEpoch then newEpoch(d) end
  if self.numberedData == d and self.numberedCount == #d.entries
    and self.numberedSeq == (d.pairSeq or 0) then return d end
  local seq = d.pairSeq or 0
  local numbered = {}
  for _, e in ipairs(d.entries) do
    if not e.sn and shareable(e) then
      seq = seq + 1
      e.sn = seq
    end
    if e.sn and shareable(e) then numbered[#numbered + 1] = e end
  end
  table.sort(numbered, function(a, b) return a.sn < b.sn end)
  d.pairSeq = seq
  self.numberedData, self.numberedCount, self.numberedSeq, self.numberedEntries = d, #d.entries, seq, numbered
  return d
end

-- One trade as text. The name goes last, so it may hold commas; ";" separates trades.
local function encode(e)
  local name = tostring(e.i):gsub("[;%c]", " "):sub(1, NAME_MAX)
  return table.concat({ b36(e.sn), b36(e.t), e.k == "buy" and "b" or "s", b36(e.q or 1), b36(e.g or 0), b36(e.f or 0), name }, ",")
end

-- ...and back. Whatever arrives is someone else's text: nothing in a name may act as
-- a color, a texture or a link when it's drawn, and no number may be absurd.
local function decode(s)
  local a, t, k, q, g, f, name = s:match("^(%w+),(%w+),([bs]),(%w+),(%w+),(%w+),(.+)$")
  local sn, when = n36(a), n36(t)
  local qty, gross, fee = n36(q), n36(g), n36(f)
  if not whole(sn, 1, MAX_SEQUENCE) or not whole(when, 1, MAX_WIRE_NUMBER)
    or when > time() + 86400 or not whole(qty, 1, MAX_QUANTITY)
    or not whole(gross, 0, MAX_WIRE_NUMBER) or not whole(fee, 0, gross) then return nil end
  name = name:gsub("|", ""):gsub("%c", " "):sub(1, NAME_MAX)
  if name:gsub("%s", "") == "" then return nil end
  return { sn = sn, t = when, k = k == "b" and "buy" or "sale", q = qty, g = gross, f = fee, i = name }
end
P.Encode, P.Decode = encode, decode

-- ---------------------------------------------------------------------------
-- Sending
-- ---------------------------------------------------------------------------
-- When the partner's trade numbered `have` happened, as we hold it, or nil if we can't
-- tell. (Trades received before 0.43.3 carry no number; they arrive in order, so when
-- we hold exactly `have` of them the last one is number `have`.)
local function heldLast(link)
  local list, have = link.entries or {}, link.have or 0
  local e = list[#list]
  if not e or have <= 0 then return nil end
  if e.sn then return e.sn == have and e.t or nil end
  return #list == have and e.t or nil
end

function P:Hello(wantReply)
  local link = self:AuthorizedLink()
  if not link then return false end
  local sent = whisper(("H%s:%s:%s:%s"):format(PROTO, link.epoch or "0", b36(link.have or 0), wantReply and "1" or "0"), link.name, "pair", true)
  -- queued in front of the hello, so it's read first
  local t = heldLast(link)
  if t then whisper(("C%s:%s:%s:%s"):format(PROTO, link.epoch or "0", b36(link.have), b36(t)), link.name, "pair", true) end
  return sent == true
end

-- The next chunk of your trades numbered above `from`.  The receiver asks for the next
-- chunk after committing this one, so an accepted partner cannot queue the whole ledger
-- repeatedly and each side still eventually receives every ordinary trade.
function P:SendFrom(from)
  local link = self:AuthorizedLink()
  if not link then return end
  local d = self:Numbered()
  local list = {}
  local entries = self.numberedEntries
  local first, after = 1, #entries + 1
  while first < after do
    local mid = math.floor((first + after) / 2)
    if entries[mid].sn <= from then first = mid + 1 else after = mid end
  end
  for i = first, math.min(first + CHUNK - 1, #entries) do list[#list + 1] = entries[i] end
  if Y.RefreshRoster then Y.RefreshRoster() end
  local to = link.name
  local through = #list < CHUNK and d.pairSeq or list[#list].sn
  whisper(("S%s:%s:%s:%s:%s"):format(PROTO, d.pairEpoch, b36(from), b36(through), b36(#list)), to, "ledger")
  local cur = "B"
  for _, entry in ipairs(list) do
    local text = encode(entry)
    if #cur + #text + 1 > MSG_MAX then
      whisper(cur, to, "ledger")
      cur = "B"
    end
    cur = (cur == "B") and (cur .. text) or (cur .. ";" .. text)
  end
  if cur ~= "B" then whisper(cur, to, "ledger") end
  whisper("E" .. PROTO .. ":" .. b36(through), to, "ledger")
  self.sentThrough = through
end

-- ---------------------------------------------------------------------------
-- Pauses: stretches of time when you aren't working together. Trades in a pause
-- (yours and your partner's) are left out of the Ledger tab on both sides. A pause
-- starts the moment it's pressed and resuming counts again at once. (A partner on
-- 0.43.0 or 0.43.1 sends pauses that start an hour after their press.) A pause is never deleted, only closed: one
-- resumed before it began becomes empty (b == a), so both sides can merge their lists.
-- ---------------------------------------------------------------------------
local function pauses(link)
  link.off = link.off or {}
  return link.off
end

function P:SendPauses()
  local link = self:AuthorizedLink()
  if not link then return end
  local list = pauses(link)
  local parts = {}
  for i = math.max(1, #list - PAUSES_SENT + 1), #list do
    parts[#parts + 1] = b36(list[i].a) .. "-" .. b36(list[i].b or 0)
  end
  whisper("W" .. PROTO .. ":" .. table.concat(parts, ","), link.name, "pair", true)
end

-- A peer may only introduce or change a pause when its transition is live (or in the
-- legacy ahead window). This keeps local saved pauses working, but delayed or forged W
-- messages cannot rewrite settled rows.
local function currentPauseTransition(link, t, now)
  local earliest = now - PAUSE_RECEIVE_SKEW
  if link.at then earliest = math.max(earliest, link.at) end
  return t >= earliest and t < now + PAUSE_AHEAD_MAX
end

-- Their list into ours: the same pause (same start) closed on either side is closed.
local function onPauses(link, body)
  local list, grew = pauses(link), false
  local byStart = {}
  for _, w in ipairs(list) do byStart[w.a] = w end
  local now = time()
  if body == "" then return end
  if body:sub(1, 1) == "," or body:sub(-1) == "," or body:find(",,", 1, true) then return end
  local incoming, incomingStarts, additions = {}, {}, 0
  for text in body:gmatch("[^,]+") do
    local a36, b36s = text:match("^(%w+)%-(%w+)$")
    local a, b = n36(a36), n36(b36s)
    if not whole(a, 1, MAX_WIRE_NUMBER) or not whole(b, 0, MAX_WIRE_NUMBER)
      or a >= now + PAUSE_AHEAD_MAX or (b ~= 0 and b < a) or incomingStarts[a] then return end
    incomingStarts[a] = true
    incoming[#incoming + 1] = { a, b }
    if #incoming > PAUSES_SENT then return end
    if not byStart[a] then additions = additions + 1 end
  end
  if #list < MAX_PAUSES and #list + additions > MAX_PAUSES then return end
  if #list >= MAX_PAUSES and additions > 0 then return end
  for _, incomingPause in ipairs(incoming) do
    local a, b = incomingPause[1], incomingPause[2]
    local w = byStart[a]
    if not w then
      if currentPauseTransition(link, a, now) and (b == 0 or currentPauseTransition(link, b, now)) then
        w = { a = a, b = b ~= 0 and b or nil }
        list[#list + 1], byStart[a], grew = w, w, true
      end
    elseif b ~= 0 and not w.b and b < now + PAUSE_AHEAD_MAX then
      -- A partner may have resumed while we were offline. Close the known
      -- open pause on receipt without changing previously settled history.
      w.b, grew = currentPauseTransition(link, b, now) and b or now, true
    end
  end
  if grew then
    table.sort(list, function(x, y) return x.a < y.a end)
    changed()
  end
end

-- The open pause, if any: { a = when it starts (maybe still ahead), b = nil }
function P:Paused()
  local link = self:Link()
  if not link or link.state ~= "linked" then return nil end
  for _, w in ipairs(pauses(link)) do
    if not w.b then return w end
  end
end

-- Is a trade at time t in a pause?
function P:InPause(t)
  local link = self:Link()
  if not link or link.state ~= "linked" or not link.off then return false end
  for _, w in ipairs(link.off) do
    if t >= w.a and (not w.b or t < w.b) then return true end
  end
  return false
end

function P:Pause()
  local link = self:AuthorizedLink()
  if not link then return false, "You aren't linked with an available guildmate." end
  local open = self:Paused()
  if open then return false, ("Already paused from %s. /goon partner resume counts trades again."):format(date("%H:%M", open.a)) end
  local a = time()
  local list = pauses(link)
  if #list >= MAX_PAUSES then
    return false, "The saved pause history is full, so another pause cannot be started."
  end
  list[#list + 1] = { a = a }
  self:SendPauses()
  changed()
  return true, ("Paused: trades from now on don't count, for you and %s. Resume when you work together again."):format(link.name)
end

function P:Resume()
  local link = self:AuthorizedLink()
  if not link then return false, "You aren't linked with an available guildmate." end
  local now, any, began = time(), false, false
  for _, w in ipairs(pauses(link)) do
    if not w.b then
      w.b = math.max(w.a, now)
      any, began = true, began or now > w.a
    end
  end
  if not any then return false, "You aren't paused." end
  self:SendPauses()
  changed()
  if not began then return true, ("Pause called off before it began: every trade counts, for you and %s."):format(link.name) end
  return true, ("Resumed: trades from now on count again, for you and %s."):format(link.name)
end

-- "Send me yours again from where I am": after a chunk that didn't add up, at most
-- every 20 seconds so two confused sides can't keep each other busy
local function resync()
  local now = GetTime()
  if P.lastResync and now - P.lastResync < 20 then return end
  P.lastResync = now
  P:Hello(false)
end

-- ---------------------------------------------------------------------------
-- Receiving a partner's trades
-- ---------------------------------------------------------------------------
-- "The trade of yours I hold as number <have> happened at <t>". If our trade with that
-- number happened at another time, our ledger went back to an older save (the game
-- closed without saving) after those trades were sent, and newer trades have since
-- taken their numbers. The partner would keep trades we no longer have and never get
-- the ones that reused the numbers. A new name makes them drop what they hold, and
-- the hello that follows sends everything again.
local function onCheck(body)
  local epoch, a, b = body:match("^(%w+):(%w+):(%w+)$")
  local have, t = n36(a), n36(b)
  local d = FI.Ledger:Data()
  if not epoch or #epoch > 64 or not whole(have, 1, MAX_SEQUENCE)
    or not whole(t, 1, MAX_WIRE_NUMBER) or epoch ~= d.pairEpoch
    or have > (d.pairSeq or 0) then return end
  local now = GetTime()
  if P.lastEpochReset and now - P.lastEpochReset < 300 then return end
  for _, e in ipairs(d.entries) do
    if e.sn == have then
      if math.floor(e.t or 0) == t then return end
      break
    end
  end
  P.lastEpochReset = now
  newEpoch(d)
end

local function onHello(body)
  local epoch, have, reply = body:match("^(%w+):(%w+):([01])$")
  local from = n36(have)
  if not epoch or #epoch > 64 or not whole(from, 0, MAX_SEQUENCE) then return end
  local d = FI.Ledger:Data()
  if epoch ~= d.pairEpoch then
    from = 0
  elseif from > (d.pairSeq or 0) then
    -- they hold more of this ledger than exists: ours was restored from an older
    -- copy. A new name makes them drop what they hold and take it all again.
    -- (Checked before new trades get numbers, or they'd hide the gap.)
    local now = GetTime()
    if P.lastEpochReset and now - P.lastEpochReset < 300 then return end
    P.lastEpochReset = now
    newEpoch(d)
    from = 0
  end
  P:Numbered()
  Y:DropTagged("ledger") -- whatever was still going out is replaced by this answer
  P:SendFrom(from)
  P:SendPauses()
  if reply == "1" then P:Hello(false) end
end

local function onStart(link, body)
  P.session = nil
  local epoch, a, b, c = body:match("^(%w+):(%w+):(%w+):(%w+)$")
  local from, through, count = n36(a), n36(b), n36(c)
  local now = GetTime()
  if P.blockedUntil and now < P.blockedUntil then return end
  if not epoch or #epoch > 64 or not whole(from, 0, MAX_SEQUENCE)
    or not whole(through, from, MAX_SEQUENCE) or not whole(count, 0, CHUNK)
    or through - from < count then return end
  local fresh = epoch ~= link.epoch
  -- a ledger we don't hold must start at the beginning; one we do hold must carry on
  -- from where we are (or before: trades we already have are skipped)
  if fresh and from ~= 0 then return resync() end
  if not fresh and from > (link.have or 0) then return resync() end
  P.session = {
    epoch = epoch, from = from, through = through, count = count,
    got = {}, seen = 0, fresh = fresh, bytes = #body, messages = 0,
    expires = now + TRANSFER_TTL,
  }
end

local function rejectTransfer()
  P.session = nil
  P.blockedUntil = GetTime() + 20
  P.resyncAt = P.blockedUntil
end

local function onBatch(body)
  local s = P.session
  if not s then return end
  if GetTime() > s.expires or body == "" or body:sub(1, 1) == ";"
    or body:sub(-1) == ";" or body:find(";;", 1, true) then return rejectTransfer() end
  s.bytes = s.bytes + #body
  s.messages = s.messages + 1
  if s.bytes > MAX_TRANSFER_BYTES or s.messages > MAX_TRANSFER_MESSAGES then return rejectTransfer() end
  for text in body:gmatch("[^;]+") do
    local e = decode(text)
    local previous = s.seen > 0 and s.got[s.seen].sn or s.from
    if not e or s.seen >= s.count or e.sn <= previous or e.sn > s.through then
      return rejectTransfer()
    end
    s.seen = s.seen + 1
    s.got[#s.got + 1] = e
  end
end

local function onEnd(link, body)
  local s = P.session
  P.session = nil
  if not s or GetTime() > s.expires or n36(body) ~= s.through then return end
  if s.seen ~= s.count or #s.got ~= s.count then return resync() end -- a message went missing: ask again
  local have, added = s.fresh and 0 or (link.have or 0), 0
  for _, e in ipairs(s.got) do if e.sn > have then added = added + 1 end end
  local retained = s.fresh and 0 or #(link.entries or {})
  if retained + added > MAX_RETAINED_ENTRIES then return end
  if s.fresh then link.entries, link.have, link.epoch = {}, 0, s.epoch end
  link.entries = link.entries or {}
  have, added = link.have or 0, 0
  for _, e in ipairs(s.got) do
    if e.sn > have and e.sn <= s.through then
      link.entries[#link.entries + 1] = { sn = e.sn, t = e.t, k = e.k, i = e.i, q = e.q, g = e.g, f = e.f }
      added = added + 1
    end
  end
  link.have = math.max(have, s.through)
  link.synced = time()
  changed(added)
  if s.count > 0 then P:Hello(false) end
end

local transferGuard = CreateFrame("Frame")
transferGuard.acc = 0
transferGuard:SetScript("OnUpdate", function(self, elapsed)
  self.acc = self.acc + elapsed
  if self.acc < 5 then return end
  self.acc = 0
  if P.session and GetTime() > P.session.expires then P.session = nil; resync() end
  if P.blockedUntil and GetTime() >= P.blockedUntil then
    P.blockedUntil = nil
    if P.resyncAt then P.resyncAt = nil; resync() end
  end
end)

-- ---------------------------------------------------------------------------
-- Linking up
-- ---------------------------------------------------------------------------
local function onInvite(data, who, id, nonce)
  if not validNonce(nonce) then return end
  local link = data.link
  if link and link.id == id and (link.state == "invited" or link.state == "linked") then
    -- we already said yes to them (their side started over), or we asked them and
    -- our questions crossed: either way it's a yes
    local was = link.state
    link.name, link.state = who, "linked"
    if was ~= "linked" then link.at = time() end
    whisper("A" .. LINK_PROTO .. ":" .. nonce, link.name, "pair", true)
    if was ~= "linked" then FI:Print("%s and you are now linked: your AH purchases and sales show on each other's Ledger tab.", link.name) end
    return changed()
  end
  local before = data.invites[id]
  data.invites[id] = { name = who, id = id, nonce = nonce, at = time() }
  if type(before) ~= "table" or time() - (before.at or 0) > 60 then
    FI:Print("%s wants to link ledgers with you: you'd both see each other's AH purchases and sales. Accept on the Ledger tab or with /goon partner accept (decline: /goon partner decline).", who)
  end
  changed()
end

local function onAccept(data, who, id, nonce)
  local link = data.link
  if link and link.id == id and link.nonce == nonce and validNonce(nonce) then
    if link.state == "invited" then
      link.name, link.state, link.at = who, "linked", time()
      link.relink = nil
      FI:Print("%s accepted: you're linked. Your AH purchases and sales now show on each other's Ledger tab.", link.name)
      changed()
    end
    if link.state ~= "linked" then return end
    link.nonce = nil
    return P:Hello(true)
  end
end

local function onDecline(data, who, id, nonce)
  local link = data.link
  if link and link.state == "invited" and link.id == id and link.nonce == nonce and validNonce(nonce) then
    if link.relink then
      link.state, link.nonce, link.relink = "suspended", nil, nil
    else
      data.link = nil
    end
    FI:Print("%s declined to link ledgers.", link.name)
    return changed()
  end
  local invite = data.invites[id]
  if type(invite) == "table" and invite.nonce == nonce then
    data.invites[id] = nil
    changed()
  end
end

local function onUnlink(data, who, id)
  local link = data.link
  data.invites[id] = nil
  if not link or link.id ~= id then return end
  data.link = nil
  P.session, P.sentThrough = nil, nil
  Y:DropTagged("ledger")
  if link.state == "linked" then
    FI:Print("%s ended the link: their trades are gone from your Ledger tab, and yours no longer go to them.", link.name)
  end
  changed()
end

local unlinkTold = {}
FI:On("CHAT_MSG_ADDON", function(_, prefix, text, channel, from)
  if prefix ~= PREFIX or channel ~= "WHISPER" or type(text) ~= "string" or text == "" or not P.ready then return end
  local who, _, id, rosterAvailable = guildIdentity(from, true)
  if not rosterAvailable or not who or not id then return end
  local _, _, myId = guildIdentity(me(), false)
  if id == myId then return end
  local kind, rest = text:sub(1, 1), text:sub(2)
  local data = P:Data()
  if data.link and data.link.state == "linked" then P:ValidateLink() end
  local link = data.link
  local partner = link ~= nil and link.id == id
  if partner then
    Y:Heard(who)
    Y:Heard(link.name)
  end
  if kind == "B" then
    if partner and link.state == "linked" and P:ValidateLink() then onBatch(rest) end
    return
  end
  local proto, body = rest:match("^(%d+):?(.*)$")
  if kind == "I" and proto == LINK_PROTO then onInvite(data, who, id, body)
  elseif kind == "A" and proto == LINK_PROTO then onAccept(data, who, id, body)
  elseif kind == "D" and proto == LINK_PROTO then onDecline(data, who, id, body)
  elseif kind == "U" and proto == PROTO then onUnlink(data, who, id)
  elseif proto == PROTO and (kind == "H" or kind == "S" or kind == "E" or kind == "W" or kind == "C") then
    if partner and link.state == "linked" and P:ValidateLink() then
      if kind == "H" then onHello(body)
      elseif kind == "C" then onCheck(body)
      elseif kind == "S" then onStart(link, body)
      elseif kind == "E" then onEnd(link, body)
      else onPauses(link, body) end
    elseif not partner and kind ~= "E" and kind ~= "W" and kind ~= "C" then
      -- they still think we're linked (we unlinked while they were away): tell them,
      -- once a minute at most
      local now = GetTime()
      if not unlinkTold[id] or now - unlinkTold[id] > 60 then
        unlinkTold[id] = now
        whisper("U" .. PROTO, who, "pair", true)
      end
    end
  end
end)

-- Each of these returns ok, and a sentence for the player
function P:Invite(name)
  name = (name or ""):match("^%s*(.-)%s*$")
  if name == "" then return false, "Type a guildmate's name: /goon partner <name>" end
  if not self:Ready() then return false, "Linking ledgers needs a guild: your partner has to be a guildmate." end
  local data = self:Data()
  local link = data.link
  if link and link.state == "linked" then
    return false, ("You're already linked with %s. Unlink first: /goon partner unlink"):format(link.name)
  end
  local member, online, id, rosterAvailable = guildIdentity(name, false)
  if not rosterAvailable then
    return false, "Your guild roster is still loading. Try again in a few seconds."
  end
  if not member then
    requestRoster()
    return false, ("%s isn't in your guild's roster. Check the spelling, or try again in a few seconds if you've just logged in."):format(name)
  end
  local _, _, myId = guildIdentity(me(), false)
  if id == myId then return false, "That's you. Name the guildmate you trade with." end
  if not online then return false, ("%s is offline. They have to be online to accept."):format(member) end
  -- they asked us already: this is the yes
  local _, invite = findInvite(data, id)
  if invite then return self:Accept(invite.name) end
  if link and link.state == "suspended" and not link.id and same(link.name, member) then
    link.name, link.id = member, id
  end
  if link and link.state == "suspended" and link.id ~= id then
    return false, ("Your saved link with %s is suspended. Unlink it before choosing someone else."):format(link.name)
  end
  if link and link.state == "invited" and link.id == id and validNonce(link.nonce) then
    return false, ("You're already waiting for %s to accept."):format(link.name)
  end
  if link and link.state == "invited" and link.id and link.id ~= id and validNonce(link.nonce) then
    whisper("D" .. LINK_PROTO .. ":" .. link.nonce, link.name, "pair", true)
  end
  local relink = link and link.state == "suspended" and link.id == id
  if not relink then link = {} end
  link.name, link.id, link.state, link.at = member, id, "invited", time()
  link.nonce, link.relink = newNonce(), relink or nil
  data.link = link
  if not whisper("I" .. LINK_PROTO .. ":" .. link.nonce, member, "pair", true) then
    if relink then link.state, link.nonce, link.relink = "suspended", nil, nil else data.link = nil end
    return false, "Your guild roster changed before the invitation could be sent. Try again."
  end
  changed()
  return true, ("Asked %s to link ledgers. It starts when they accept (they need Goonberg %s or newer)."):format(member, self.MIN_VERSION)
end

function P:Accept(name)
  local data = self:Data()
  local key, invite = findInvite(data, name)
  if not invite then return false, "Nobody has asked to link ledgers with you." end
  if not self:Ready() then return false, "Linking ledgers needs a guild: your partner has to be a guildmate." end
  local who, _, id, rosterAvailable = guildIdentity(invite.id, true)
  if not rosterAvailable then return false, "Your guild roster is still loading. Try again in a few seconds." end
  if not who or id ~= invite.id then
    data.invites[key] = nil
    changed()
    return false, ("%s is no longer in your guild roster. They need to ask again after they return."):format(invite.name)
  end
  local link = data.link
  if link and link.id ~= id then
    if link.state == "linked" then
      return false, ("You're already linked with %s. Unlink first: /goon partner unlink"):format(link.name)
    end
    if link.state == "suspended" then
      return false, ("Your saved link with %s is suspended. Unlink it before choosing someone else."):format(link.name)
    end
    if validNonce(link.nonce) then whisper("D" .. LINK_PROTO .. ":" .. link.nonce, link.name, "pair", true) end
  end
  if not link or link.id ~= id then link = {} end
  data.invites[key] = nil
  link.name, link.id, link.state, link.at = who, id, "linked", time()
  link.nonce, link.relink, link.suspended = nil, nil, nil
  data.link = link
  self.session, self.sentThrough = nil, nil
  whisper("A" .. LINK_PROTO .. ":" .. invite.nonce, who, "pair", true)
  changed()
  return true, ("Linked with %s. Your AH purchases and sales now show on each other's Ledger tab."):format(who)
end

function P:Decline(name)
  local data = self:Data()
  local key, invite = findInvite(data, name)
  if not invite then return false, "Nobody has asked to link ledgers with you." end
  data.invites[key] = nil
  if self:Ready() then whisper("D" .. LINK_PROTO .. ":" .. invite.nonce, invite.name, "pair", true) end
  changed()
  return true, ("Declined %s."):format(invite.name)
end

-- Ends the link, or takes back a question nobody answered yet
function P:Unlink()
  local data = self:Data()
  local link = data.link
  if not link then return false, "You aren't linked with anyone." end
  if self:Ready() then
    if link.state == "invited" and validNonce(link.nonce) then
      whisper("D" .. LINK_PROTO .. ":" .. link.nonce, link.name, "pair", true)
    elseif link.state == "linked" or link.state == "suspended" then
      whisper("U" .. PROTO, link.name, "pair", true)
    end
  end
  Y:DropTagged("ledger")
  if link.state == "invited" and link.relink then
    link.state, link.nonce, link.relink = "suspended", nil, nil
    self.session, self.sentThrough = nil, nil
    changed()
    return true, ("Took back the new question to %s; the saved link remains suspended."):format(link.name)
  end
  data.link = nil
  self.session, self.sentThrough = nil, nil
  changed()
  if link.state == "invited" then return true, ("Took back your question to %s."):format(link.name) end
  if link.state == "suspended" then return true, ("Removed the suspended link with %s and its saved partner data."):format(link.name) end
  return true, ("Unlinked from %s: their trades are gone from your Ledger tab, and yours no longer go to them."):format(link.name)
end

function P:SyncNow()
  if not self:Linked() then return false, "You aren't linked with anyone." end
  local now = GetTime()
  if self.lastSyncNow and now - self.lastSyncNow < 10 then return false, "Already asked a moment ago." end
  self.lastSyncNow = now
  if not self:Hello(true) then return false, "Can't reach your guild right now." end
  return true, ("Asked %s for their newest trades and sent yours. It only works while you're both online."):format(self:Link().name)
end

-- Removes stale questions and stops active authorization as soon as a complete roster
-- proves the peer is gone. Suspended links retain their entries and payment history,
-- but this function never turns them back on automatically.
function P:ValidateMemberships()
  local data, altered = self:Data(), false
  for key, invite in pairs(data.invites) do
    if type(invite) ~= "table" or type(invite.id) ~= "string" or not validNonce(invite.nonce) then
      data.invites[key], altered = nil, true
    else
      local member, _, id, available = guildIdentity(invite.id, true)
      if available and (not member or id ~= invite.id) then
        data.invites[key], altered = nil, true
      elseif member and invite.name ~= member then
        invite.name, altered = member, true
      end
    end
  end

  local link = data.link
  if link and link.state == "linked" then
    self:ValidateLink()
  elseif link and link.state == "invited" then
    if type(link.id) ~= "string" or not validNonce(link.nonce) then
      data.link, altered = nil, true
    else
      local member, _, id, available = guildIdentity(link.id, true)
      if available and (not member or id ~= link.id) then
        if link.relink then
          link.state, link.nonce, link.relink = "suspended", nil, nil
        else
          data.link = nil
        end
        altered = true
      elseif member and link.name ~= member then
        link.name, altered = member, true
      end
    end
  end
  if altered then changed() end
end

-- Your share of what the two of you make, in percent (the partner gets the rest).
-- Kept on your side only: it changes the "settling up" line, nothing that is sent.
function P:SetSplit(pct)
  local link = self:Link()
  if not link then return false, "You aren't linked with anyone." end
  pct = tonumber(pct)
  if not pct or pct < 0 or pct > 100 then return false, "Usage: /goon partner split 50  (your share in percent, 0 to 100)" end
  link.split = pct ~= 50 and pct or nil
  changed()
  return true, ("Settling up now splits what you make together %d / %d (you / %s)."):format(pct, 100 - pct, link.name)
end

function P:Split()
  local link = self:Link()
  return link and link.split or 50
end

-- ---------------------------------------------------------------------------
-- Which items the totals count. Empty means every item. Like the split it is kept
-- on your side only: the lists still show every trade, and nothing is sent.
-- ---------------------------------------------------------------------------
-- an item link ("|cff...|Hitem:...|h[Name]|h|r") or a typed name, as the ledger's name
local function itemName(s)
  s = tostring(s or "")
  s = s:match("%[(.-)%]") or s
  return (s:gsub("|", ""):match("^%s*(.-)%s*$"))
end

function P:Only()
  local d = self:Data()
  if d.only and next(d.only) == nil then d.only = nil end
  return d.only
end

-- Is this item counted in the totals?
function P:Counted(name)
  local only = self:Only()
  return not only or (name ~= nil and only[tostring(name):lower()] ~= nil)
end

-- The picked items, sorted
function P:OnlyList()
  local list = {}
  for _, name in pairs(self:Only() or {}) do list[#list + 1] = name end
  table.sort(list)
  return list
end

-- Adds an item to the counted ones, or takes it out again
function P:ToggleOnly(name)
  name = itemName(name)
  if name == "" then return false, "Usage: /goon partner only <item>  (again to take it out; /goon partner only clear counts every item)" end
  local d = self:Data()
  d.only = d.only or {}
  local key = name:lower()
  local msg
  if d.only[key] then
    d.only[key] = nil
    msg = next(d.only) and ("%s is no longer counted in the Ledger totals."):format(name)
      or ("%s taken out: the Ledger totals count every item again."):format(name)
  else
    d.only[key] = name
    msg = ("The Ledger totals now count only %s."):format(table.concat(self:OnlyList(), ", "))
  end
  self:Only()
  changed()
  return true, msg
end

function P:ClearOnly()
  if not self:Only() then return true, "The Ledger totals already count every item." end
  self:Data().only = nil
  changed()
  return true, "The Ledger totals count every item again."
end

-- ---------------------------------------------------------------------------
-- Both ledgers together, for the Ledger tab
-- ---------------------------------------------------------------------------
local function row(e, mine, who)
  local q = math.max(1, e.q or 1)
  local gross, fee = e.g or 0, e.f or 0
  local sale = e.k == "sale"
  return {
    mine = mine, who = who, t = e.t, kind = e.k, name = e.i, q = q,
    each = gross / q, gross = gross, fee = fee,
    total = sale and (gross - fee) or -gross, -- what it did to that player's gold
  }
end

-- Every AH purchase and sale since `since`: yours and, when linked, your partner's,
-- except those in a pause. The second result is how many a pause left out.
function P:Trades(since)
  since = since or 0
  local rows, paused = {}, 0
  local function add(e, mine, who)
    if e.t < since then return end
    if self:InPause(e.t) then paused = paused + 1 else rows[#rows + 1] = row(e, mine, who) end
  end
  for _, e in ipairs(FI.Ledger:Data().entries) do
    if shareable(e) then add(e, true, "You") end
  end
  local link = self:Link()
  if link and link.state == "linked" then
    for _, e in ipairs(link.entries or {}) do add(e, false, link.name) end
  end
  return rows, paused
end

local function side() return { spent = 0, sold = 0, fees = 0, net = 0, buys = 0, sales = 0 } end
local function count(s, r)
  if r.kind == "sale" then
    s.sold, s.fees, s.sales = s.sold + r.gross, s.fees + r.fee, s.sales + 1
  else
    s.spent, s.buys = s.spent + r.gross, s.buys + 1
  end
  s.net = s.net + r.total
end

-- { me, them, both }, each { spent, sold (before the AH cut), fees, net, buys, sales },
-- over the counted items only (P:Counted)
function P:Totals(rows)
  local t = { me = side(), them = side(), both = side() }
  for _, r in ipairs(rows) do
    if self:Counted(r.name) then
      count(r.mine and t.me or t.them, r)
      count(t.both, r)
    end
  end
  return t
end

-- The same trades by item: what each of you paid and got for it
function P:Items(rows)
  local by, list = {}, {}
  for _, r in ipairs(rows) do
    local it = by[r.name]
    if not it then
      it = { name = r.name, mine = 0, theirs = 0, paid = 0, sold = 0, net = 0,
        myQty = 0, theirQty = 0, mySoldQty = 0, theirSoldQty = 0, mySold = 0, theirSold = 0 }
      by[r.name] = it
      list[#list + 1] = it
    end
    if r.kind == "sale" then
      it.sold = it.sold + r.total
      if r.mine then it.mySold, it.mySoldQty = it.mySold + r.total, it.mySoldQty + r.q
      else it.theirSold, it.theirSoldQty = it.theirSold + r.total, it.theirSoldQty + r.q end
    else
      it.paid = it.paid + r.gross
      if r.mine then it.mine, it.myQty = it.mine + r.gross, it.myQty + r.q
      else it.theirs, it.theirQty = it.theirs + r.gross, it.theirQty + r.q end
    end
    it.net = it.net + r.total
  end
  return list
end

-- ---------------------------------------------------------------------------
-- Gold between the two of you: trade window gold, mailed gold and amounts you type.
-- Each side writes down what it sees itself (both see a trade; the sender sees a
-- mail go, the receiver sees its gold taken), so nothing about payments is sent.
-- Pauses and the item pick don't apply: a payment always settles.
-- ---------------------------------------------------------------------------
local PAID_MAX = 500

function P:AddPayment(dir, copper, via, t)
  local link = self:Link()
  if not link or link.state ~= "linked" then return false end
  copper = math.floor(tonumber(copper) or 0)
  if copper <= 0 or (dir ~= "out" and dir ~= "in") then return false end
  link.paid = link.paid or {}
  link.paid[#link.paid + 1] = { t = t or time(), d = dir, g = copper, via = via or "typed" }
  while #link.paid > PAID_MAX do table.remove(link.paid, 1) end
  changed()
  return true
end

-- The payments since `since`, oldest first, and what they add to what you owe:
-- gold you gave counts against it, gold you got adds to it
function P:Payments(since)
  local link = self:Link()
  local list, out, inn = {}, 0, 0
  if not link or link.state ~= "linked" then return list, 0, 0 end
  for _, p in ipairs(link.paid or {}) do
    if p.t >= (since or 0) then
      list[#list + 1] = p
      if p.d == "out" then out = out + p.g else inn = inn + p.g end
    end
  end
  return list, out, inn
end

-- Who owes whom so each ends up with their share of what you made together, after
-- the gold already passed between you. More than 0: you owe your partner that much;
-- less: they owe you.
function P:Settle(totals, pct, since)
  pct = pct or self:Split()
  local _, out, inn = self:Payments(since)
  return totals.me.net - totals.both.net * pct / 100 - out + inn
end

-- /goon partner paid 500g | got 500g: a payment the addon didn't see
function P:TypedPayment(dir, text)
  local link = self:Link()
  if not link or link.state ~= "linked" then return false, "You aren't linked with anyone." end
  local copper = FI.ParseMoney(text)
  if not copper or copper <= 0 then
    return false, ("Usage: /goon partner %s 500g  (gold you %s %s outside a trade or mail)"):format(dir == "out" and "paid" or "got", dir == "out" and "gave" or "got from", link.name)
  end
  self:AddPayment(dir, copper, "typed")
  return true, (dir == "out" and "Noted: you paid %s %s." or "Noted: %s paid you %s."):format(link.name, FI.Coins(copper))
end

function P:UndoPayment()
  local link = self:Link()
  local p = link and link.state == "linked" and link.paid and link.paid[#link.paid]
  if not p then return false, "No payments to take back." end
  table.remove(link.paid)
  changed()
  return true, ("Took back the last payment: %s %s %s on %s."):format(p.d == "out" and "you paid" or "you got", FI.Coins(p.g), p.d == "out" and "to " .. link.name or "from " .. link.name, date("%b %d %H:%M", p.t))
end

function P:PrintPayments()
  local link = self:Link()
  if not link or link.state ~= "linked" then return FI:Print("You aren't linked with anyone.") end
  local list, out, inn = self:Payments(0)
  if #list == 0 then
    return FI:Print("No gold between you and %s yet. Trades and mail with them are noted by themselves; /goon partner paid 500g notes one the addon didn't see.", link.name)
  end
  FI:Print("Gold between you and %s: you paid %s, you got %s.", link.name, FI.Coins(out), FI.Coins(inn))
  for i = math.max(1, #list - 9), #list do
    local p = list[i]
    FI:Print("  %s  %s %s  (%s)", date("%b %d %H:%M", p.t), p.d == "out" and "paid" or "got", FI.Coins(p.g), p.via)
  end
  FI:Print("/goon partner payments undo takes back the last one.")
end

-- ---------------------------------------------------------------------------
-- /goon partner
-- ---------------------------------------------------------------------------
function P:Status()
  local data = self:Data()
  local link = data.link
  if link and link.state == "linked" then
    local n = #(link.entries or {})
    FI:Print("Linked with %s since %s. You hold %s of their trades%s.", link.name, date("%b %d", link.at or time()),
      FI.Number(n), link.synced and (", updated " .. FI.Ago(link.synced)) or " (none yet: they arrive when you're both online)")
    FI:Print("Settling up splits what you make together %d / %d (you / %s): /goon partner split 60 changes your share.", self:Split(), 100 - self:Split(), link.name)
    local only = self:OnlyList()
    if #only > 0 then FI:Print("The totals count only %s: /goon partner only clear counts every item.", table.concat(only, ", ")) end
    local open = self:Paused()
    if open then
      FI:Print("%s from %s: later trades don't count until /goon partner resume.", time() < open.a and "Pausing" or "Paused", date("%b %d %H:%M", open.a))
    end
  elseif link and link.state == "suspended" then
    FI:Print("The ledger link with %s is suspended. Saved partner data remains, but sharing stays off until you link again and they accept.", link.name)
  elseif link then
    FI:Print("Waiting for %s to accept your question (asked %s). /goon partner unlink takes it back.", link.name, FI.Ago(link.at))
  else
    FI:Print("Not linked. /goon partner <guildmate> asks them to link ledgers: you both see each other's AH purchases and sales on the Ledger tab.")
  end
  local asker = self:Asker()
  if asker then FI:Print("%s wants to link ledgers with you: /goon partner accept  |  /goon partner decline", asker) end
end

function P:Command(rest)
  rest = (rest or ""):match("^%s*(.-)%s*$")
  local word, arg = rest:match("^(%S*)%s*(.-)$")
  word = (word or ""):lower()
  local ok, msg
  if word == "" or word == "status" then
    return self:Status()
  elseif word == "accept" then ok, msg = self:Accept(arg)
  elseif word == "decline" then ok, msg = self:Decline(arg)
  elseif word == "unlink" or word == "cancel" then ok, msg = self:Unlink()
  elseif word == "sync" then ok, msg = self:SyncNow()
  elseif word == "split" then ok, msg = self:SetSplit(arg)
  elseif word == "paid" then ok, msg = self:TypedPayment("out", arg)
  elseif word == "got" then ok, msg = self:TypedPayment("in", arg)
  elseif word == "payments" then
    if arg:lower() == "undo" then ok, msg = self:UndoPayment() else return self:PrintPayments() end
  elseif word == "pause" then ok, msg = self:Pause()
  elseif word == "resume" then ok, msg = self:Resume()
  elseif word == "only" then
    if arg:lower() == "clear" or arg:lower() == "all" then ok, msg = self:ClearOnly()
    elseif arg == "" then
      local only = self:OnlyList()
      msg = #only > 0 and ("The Ledger totals count only %s. /goon partner only <item> adds or takes one out; /goon partner only clear counts every item."):format(table.concat(only, ", "))
        or "The Ledger totals count every item. /goon partner only <item> counts only the items you pick (or click them on the Ledger tab's By item view)."
      ok = true
    else ok, msg = self:ToggleOnly(arg) end
  else ok, msg = self:Invite(rest) end
  if msg then FI:Print(msg) end
  return ok
end

-- ---------------------------------------------------------------------------
-- Wiring
-- ---------------------------------------------------------------------------
FI:On("PLAYER_LOGIN", function()
  if CI and CI.RegisterAddonMessagePrefix then CI.RegisterAddonMessagePrefix(PREFIX) end
  P.ready = true
  local data, now = P:Data(), time()
  for key, invite in pairs(data.invites) do
    if type(invite) ~= "table" or type(invite.at) ~= "number" or now - invite.at > INVITE_KEEP then
      data.invites[key] = nil
    end
  end
  P:ValidateMemberships()
  -- say hello once the guild roster is in: each side then sends what the other lacks
  C_Timer.After(22, function() P:Hello(true) end)
end)

FI:On("GUILD_ROSTER_UPDATE", function() P:ValidateMemberships() end)
FI:On("PLAYER_GUILD_UPDATE", function(_, unit)
  if unit and unit ~= "player" then return end
  if IsInGuild() then return P:ValidateMemberships() end
  local data, link = P:Data(), P:Link()
  local altered, didSuspend = next(data.invites) ~= nil, false
  data.invites = {}
  if link and link.state == "linked" then
    suspend(link)
    didSuspend = true
  elseif link and link.state == "invited" then
    if link.relink then
      link.state, link.nonce, link.relink = "suspended", nil, nil
    else
      data.link = nil
    end
    altered = true
  end
  if altered and not didSuspend then changed() end
end)

-- New trades (you opened a mailbox) go to a partner who's been heard from since login.
-- If they've logged off meanwhile the whispers are dropped, and their next hello says
-- where to pick up.
FI:On("FI_LEDGER_CHANGED", function()
  P.numberedData, P.numberedCount, P.numberedEntries = nil, nil, nil
  if not P.sentThrough or not P:Linked() then return end
  FI:Debounce("partnerSend", 8, function()
    if not P.sentThrough or not P:Linked() then return end
    local d = P:Numbered()
    if (d.pairSeq or 0) > P.sentThrough then P:SendFrom(P.sentThrough) end
  end)
end)

-- Gold between partners, as it happens
-- The trade window: the amounts each side has put in, kept up to date while it's open,
-- written down when the game says the trade went through
local trade
local function readTrade()
  if not trade then return end
  trade.give = GetPlayerTradeMoney and GetPlayerTradeMoney() or 0
  trade.take = GetTargetTradeMoney and GetTargetTradeMoney() or 0
end
FI:On("TRADE_SHOW", function()
  local link = P:Link()
  local who = UnitName("NPC")
  trade = (link and link.state == "linked" and same(who, link.name)) and { give = 0, take = 0 } or nil
end)
FI:On("TRADE_MONEY_CHANGED", readTrade)
FI:On("TRADE_PLAYER_ITEM_CHANGED", readTrade)
FI:On("TRADE_TARGET_ITEM_CHANGED", readTrade)
FI:On("TRADE_ACCEPT_UPDATE", readTrade)
FI:On("UI_INFO_MESSAGE", function(_, kind, msg)
  if not trade then return end
  local done = (msg ~= nil and msg == _G.ERR_TRADE_COMPLETE)
    or (kind ~= nil and _G.LE_GAME_ERR_TRADE_COMPLETE ~= nil and kind == _G.LE_GAME_ERR_TRADE_COMPLETE)
  if not done then return end
  local t = trade
  trade = nil
  local name = P:Link() and P:Link().name or "your partner"
  if t.give > 0 and P:AddPayment("out", t.give, "trade") then
    FI:Print("Noted for Settling Up: you traded %s %s.", name, FI.Coins(t.give))
  end
  if t.take > 0 and P:AddPayment("in", t.take, "trade") then
    FI:Print("Noted for Settling Up: %s traded you %s.", name, FI.Coins(t.take))
  end
end)
-- (a trade that's cancelled never sends the complete message; the next window starts over)

-- Mail: gold you send them counts when the game says the mail went; gold from them
-- counts when you take it (a returned mail of yours counts as gold coming back)
local sending, lastSetMoney
if hooksecurefunc and _G.SetSendMailMoney then
  hooksecurefunc("SetSendMailMoney", function(m) lastSetMoney = tonumber(m) end)
end
if hooksecurefunc and _G.SendMail then
  hooksecurefunc("SendMail", function(to)
    local link = P:Link()
    -- (this runs after the send call: the amount set on the mail backs up the live one)
    local money = math.max(GetSendMailMoney and GetSendMailMoney() or 0, lastSetMoney or 0)
    lastSetMoney = nil
    local cod = GetSendMailCOD and GetSendMailCOD() or 0
    sending = (link and link.state == "linked" and money > 0 and cod == 0 and same(short(to), link.name)) and money or nil
  end)
end
FI:On("MAIL_SEND_SUCCESS", function()
  local money = sending
  sending = nil
  if money and P:AddPayment("out", money, "mail") then
    FI:Print("Noted for Settling Up: you mailed %s %s.", P:Link().name, FI.Coins(money))
  end
end)
FI:On("MAIL_FAILED", function() sending = nil end)

-- the inbox as last seen: this runs after the take call, when the mail may already
-- show no gold
local inbox, taken = {}, {}
local function header(index)
  local _, _, sender, subject, money, cod, daysLeft = GetInboxHeaderInfo(index)
  return { sender = sender, subject = subject, money = money or 0, cod = cod or 0, daysLeft = daysLeft or 0 }
end
FI:On("MAIL_INBOX_UPDATE", function()
  inbox = {}
  if not GetInboxNumItems or not GetInboxHeaderInfo then return end
  for i = 1, (GetInboxNumItems()) do inbox[i] = header(i) end
end)
local function taking(index)
  local link = P:Link()
  if not link or link.state ~= "linked" or not GetInboxHeaderInfo then return end
  local h = header(index)
  if h.money <= 0 and inbox[index] then h = inbox[index] end
  local sender, subject, money, cod, daysLeft = h.sender, h.subject, h.money, h.cod, h.daysLeft
  if not money or money <= 0 or (cod or 0) > 0 or not same(short(sender), link.name) then return end
  -- the same mail clicked twice before the game empties it is one payment
  local key = table.concat({ tostring(sender), tostring(subject), money, ("%.3f"):format(daysLeft or 0) }, "|")
  local now = GetTime()
  if taken[key] and now - taken[key] < 30 then return end
  taken[key] = now
  if P:AddPayment("in", money, "mail") then
    FI:Print("Noted for Settling Up: %s mailed you %s.", link.name, FI.Coins(money))
  end
end
if hooksecurefunc then
  if _G.TakeInboxMoney then hooksecurefunc("TakeInboxMoney", taking) end
  if _G.AutoLootMailItem then hooksecurefunc("AutoLootMailItem", taking) end
end
