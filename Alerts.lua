-- Goonberg Terminal: watchlist, price alerts (toast, sound, chat) and sharing prices
---@type string, GoonbergTerminal
local _, FI = ...
---@class GT.Alerts
local A = {}
FI.Alerts = A

-- ---------------------------------------------------------------------------
-- Named watchlists. realm.watch stays every watched item with its alerts, whichever
-- lists it's on: alerts, the Lab's "Your watchlist" and the chart read it as before.
-- realm.watchlists = { { name = "Watchlist", items = { itemID, ... } }, ... }, in the
-- order they're shown, and its items together are the items in realm.watch.
-- realm.activeWatchlist is the name of the list /goon watch and the Watch button add
-- to (a name, so deleting or merging lists can't point it at another list). It always
-- names a list there is: it's written whenever the lists are checked.
-- ---------------------------------------------------------------------------
A.LIST_NAME_MAX = 32 -- letters: a list's name in the chart's side panel (214 px wide)
A.LIST_NAME_BYTES = 128 -- and bytes: 32 letters of 4 bytes, the longest there are
A.ITEM_ID_MAX = 2147483647

-- Your watch list and alerts are your faction's auction house's (scans there set them
-- off, FI_SCAN_DONE below), whichever market is on screen: they're set, armed and
-- pointed against its prices, never the neutral AH's.
local function home() return FI:Market("home") end

-- an item ID as a list keeps it: a whole number from 1 up (/goon watch 0 gives 0)
local function validID(id)
  return type(id) == "number" and id >= 1 and id <= A.ITEM_ID_MAX and id == math.floor(id)
end
A.ValidItem = validID

-- text with only whole UTF-8 letters: a stray continuation byte or a letter cut short
-- is dropped (letters are counted by their first byte, so loose bytes would get a name
-- of any size past the cap)
local function validText(s)
  if not s:find("[\128-\255]") then return s end
  local out, i, n = {}, 1, #s
  while i <= n do
    local b = s:byte(i)
    local len = b < 128 and 1 or (b >= 194 and b <= 223) and 2 or (b >= 224 and b <= 239) and 3 or (b >= 240 and b <= 244) and 4 or 0
    local ok = len > 0 and i + len - 1 <= n
    if ok then
      for j = i + 1, i + len - 1 do
        local c = s:byte(j)
        if c < 128 or c > 191 then ok = false; break end
      end
    end
    if ok then
      out[#out + 1] = s:sub(i, i + len - 1)
      i = i + len
    else
      i = i + 1
    end
  end
  return table.concat(out)
end

-- spaces a name can't begin or end with, beside the plain ones: no-break space, the
-- full-width space of Chinese text, zero-width space, byte order mark (a name of only
-- these would look empty)
local SPACES = { "\194\160", "\227\128\128", "\226\128\139", "\239\187\191" }
local function trim(s)
  while true do
    local t = s:gsub("^%s+", ""):gsub("%s+$", "")
    for _, sp in ipairs(SPACES) do
      if t:sub(1, #sp) == sp then t = t:sub(#sp + 1) end
      if #t >= #sp and t:sub(-#sp) == sp then t = t:sub(1, -#sp - 1) end
    end
    if t == s then return s end
    s = t
  end
end

-- a list's name as it's kept and compared: whole letters only, no colour codes, pipes
-- or control characters, trimmed
local function cleanName(name)
  if type(name) ~= "string" then return "" end
  name = validText(name):gsub("%c", " ")
  -- "||" is a pipe someone typed (an edit box gives it doubled): set aside first, so
  -- "A||red" doesn't lose "|r" as a colour code. No pipe is kept: the game reads them.
  name = name:gsub("||", "\1"):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|", ""):gsub("\1", "")
  return trim(name)
end

local function nameKey(name) return cleanName(name):lower() end

-- the index of the list called `name`, or nil
local function findList(lists, name)
  local k = nameKey(name)
  if k == "" then return nil end
  for i, l in ipairs(lists) do
    if nameKey(l.name) == k then return i end
  end
end

-- letters, not bytes: a Chinese or accented name counts each letter once (on text
-- validText has been through, so every byte belongs to a counted letter)
local function nameLength(name)
  local n = 0
  for i = 1, #name do
    local b = name:byte(i)
    if b < 128 or b >= 192 then n = n + 1 end
  end
  return n
end

-- the first `letters` letters of a name, never cutting a letter in half
local function cutLetters(name, letters)
  local n, i = 0, 1
  while i <= #name do
    local b = name:byte(i)
    if b < 128 or b >= 192 then
      if n == letters then return name:sub(1, i - 1) end
      n = n + 1
    end
    i = i + 1
  end
  return name
end

-- cut a name to the name length cap, never in the middle of a letter
local function capName(name)
  name = cutLetters(name, A.LIST_NAME_MAX)
  return trim(name)
end

local function tooLong(name)
  return nameLength(name) > A.LIST_NAME_MAX or #name > A.LIST_NAME_BYTES
end

local function hasItem(l, itemID)
  for _, id in ipairs(l.items) do if id == itemID then return true end end
  return false
end

local function addItem(l, itemID)
  if hasItem(l, itemID) then return false end
  l.items[#l.items + 1] = itemID
  return true
end

local function removeItem(l, itemID)
  for i, id in ipairs(l.items) do
    if id == itemID then table.remove(l.items, i); return true end
  end
  return false
end

local function onAnyList(lists, itemID)
  for _, l in ipairs(lists) do if hasItem(l, itemID) then return true end end
  return false
end

-- Joins saved lists into `lists` (and `sets`, each list's items as a set, so a long
-- list isn't searched once per item): each list a name and item IDs, names unique (the
-- same name twice, as two saved copies can give, becomes one list)
local function joinLists(lists, sets, saved)
  for _, l in ipairs(saved) do
    if type(l) == "table" then
      local name = capName(cleanName(l.name))
      if name == "" then name = "Watchlist" end
      local at = findList(lists, name)
      if not at then
        lists[#lists + 1] = { name = name, items = {} }
        at = #lists
        sets[at] = {}
      end
      local items, seen = lists[at].items, sets[at]
      for _, id in ipairs(type(l.items) == "table" and l.items or {}) do
        if validID(id) and not seen[id] then
          seen[id] = true
          items[#items + 1] = id
        end
      end
    end
  end
  return lists
end

local function tidyLists(saved) return joinLists({}, {}, saved) end

-- two saved copies of the named lists (Markets.lua merges them at login): lists are
-- matched by name and joined, items in the first copy's order then the other's.
-- Always a new table, so the lists are checked against realm.watch again after it.
function A.MergeWatchlists(a, b)
  if type(a) ~= "table" and type(b) ~= "table" then return nil end
  local lists, sets = {}, {}
  if type(a) == "table" then joinLists(lists, sets, a) end
  if type(b) == "table" then joinLists(lists, sets, b) end
  return lists
end

---The one watchlist of a copy saved before named lists, as a list called "Watchlist":
---oldest first, so it reads in the order things were watched
function A.WatchlistFromWatch(watch)
  local items = {}
  for id in pairs(type(watch) == "table" and watch or {}) do
    if validID(id) then items[#items + 1] = id end
  end
  table.sort(items, function(a, b)
    local wa, wb = watch[a], watch[b]
    local ta = type(wa) == "table" and wa.added or 0
    local tb = type(wb) == "table" and wb.added or 0
    if ta ~= tb then return ta < tb end
    return a < b
  end)
  return { name = "Watchlist", items = items }
end

local function activeIndex(realm)
  return findList(realm.watchlists, realm.activeWatchlist) or 1
end

-- The lists, made on first use. Before named lists there was one watchlist, realm.watch:
-- it becomes a list called "Watchlist".
-- Checked once a session (and again when the saved table is replaced, as the login
-- merge does): after that every change to the lists and to realm.watch is made here,
-- together, so reads are just reads. The check: names and item IDs as they're kept; an
-- item on a list but not watched leaves the lists (only an older version, which doesn't
-- know the lists, can unwatch it); a watched item on no list goes on the active one;
-- and the active list's name is written, so it names a list there is.
local checked = setmetatable({}, { __mode = "k" }) -- [realm] = its lists, as checked
local function ensureLists(realm)
  local lists = realm.watchlists
  if lists ~= nil and checked[realm] == lists then return lists end
  if type(lists) ~= "table" then
    lists = { A.WatchlistFromWatch(realm.watch) }
  else
    lists = tidyLists(lists)
  end
  if #lists == 0 then lists[1] = { name = "Watchlist", items = {} } end
  realm.watchlists = lists
  local listed = {}
  for _, l in ipairs(lists) do
    local kept = {}
    for _, id in ipairs(l.items) do
      if realm.watch[id] then
        listed[id] = true
        kept[#kept + 1] = id
      end
    end
    l.items = kept
  end
  local active = lists[activeIndex(realm)]
  realm.activeWatchlist = active.name
  local missing = {}
  for id in pairs(realm.watch) do
    if validID(id) and not listed[id] then missing[#missing + 1] = id end
  end
  table.sort(missing)
  for _, id in ipairs(missing) do active.items[#active.items + 1] = id end
  checked[realm] = lists
  return lists
end

---Checks the lists against the saved data again on their next use (the tests, standing
---in for a new session)
function A.RecheckWatchlists() checked = setmetatable({}, { __mode = "k" }) end

---The names of your watchlists, in order
function A:WatchlistNames()
  local realm = home()
  local names = {}
  for i, l in ipairs(ensureLists(realm)) do names[i] = l.name end
  return names
end

---Your watchlists in order, each { name, count, active }: one read for the picker
function A:Watchlists()
  local realm = home()
  local lists = ensureLists(realm)
  local active = activeIndex(realm)
  local out = {}
  for i, l in ipairs(lists) do out[i] = { name = l.name, count = #l.items, active = i == active } end
  return out
end

---The name of the watchlist /goon watch and the Watch button add to
function A:ActiveWatchlist()
  local realm = home()
  return ensureLists(realm)[activeIndex(realm)].name
end

function A:SetActiveWatchlist(name)
  local realm = home()
  local at = findList(ensureLists(realm), name)
  if not at then return false end
  realm.activeWatchlist = realm.watchlists[at].name
  FI:Fire("FI_WATCH_CHANGED")
  return true
end

---The items on the watchlist called `name`, in the order they were added (nil: the
---active one). A copy: sorting it doesn't reorder the list.
function A:WatchlistItems(name)
  local realm = home()
  local lists = ensureLists(realm)
  local at = name == nil and activeIndex(realm) or findList(lists, name)
  local out = {}
  if at then for i, id in ipairs(lists[at].items) do out[i] = id end end
  return out
end

---Is the item on the watchlist called `name` (nil: the active one)?
function A:OnWatchlist(name, itemID)
  local realm = home()
  local lists = ensureLists(realm)
  local at = name == nil and activeIndex(realm) or findList(lists, name)
  return at ~= nil and hasItem(lists[at], itemID)
end

---The names of the watchlists an item is on, in order
function A:WatchlistsOf(itemID)
  local out = {}
  for _, l in ipairs(ensureLists(home())) do
    if hasItem(l, itemID) then out[#out + 1] = l.name end
  end
  return out
end

---A new, empty watchlist. Names are unique whatever their capitals.
---@return boolean ok
---@return string? why  "empty", "long" or "exists" when not
function A:CreateWatchlist(name)
  local realm = home()
  local lists = ensureLists(realm)
  name = cleanName(name)
  if name == "" then return false, "empty" end
  if tooLong(name) then return false, "long" end
  if findList(lists, name) then return false, "exists" end
  lists[#lists + 1] = { name = name, items = {} }
  FI:Fire("FI_WATCH_CHANGED")
  return true
end

function A:RenameWatchlist(name, newName)
  local realm = home()
  local lists = ensureLists(realm)
  local at = findList(lists, name)
  if not at then return false, "missing" end
  newName = cleanName(newName)
  if newName == "" then return false, "empty" end
  if tooLong(newName) then return false, "long" end
  local other = findList(lists, newName)
  if other and other ~= at then return false, "exists" end
  local wasActive = activeIndex(realm) == at
  lists[at].name = newName
  if wasActive then realm.activeWatchlist = newName end
  FI:Fire("FI_WATCH_CHANGED")
  return true
end

-- Items on no other list stop being watched, with their alerts; items on another list
-- keep theirs. The last list isn't deleted: there's always one to watch into.
function A:DeleteWatchlist(name)
  local realm = home()
  local lists = ensureLists(realm)
  local at = findList(lists, name)
  if not at then return false, "missing" end
  if #lists == 1 then return false, "last" end
  local wasActive = activeIndex(realm) == at
  local gone = table.remove(lists, at)
  local kept = {}
  for _, l in ipairs(lists) do
    for _, id in ipairs(l.items) do kept[id] = true end
  end
  for _, id in ipairs(gone.items) do
    if not kept[id] then realm.watch[id] = nil end
  end
  if wasActive then realm.activeWatchlist = lists[math.min(at, #lists)].name end
  FI:Fire("FI_WATCH_CHANGED")
  return true
end

---Puts an item on a watchlist (nil: the active one), and watches it
function A:AddToWatchlist(name, itemID)
  local realm = home()
  local lists = ensureLists(realm)
  local at = name == nil and activeIndex(realm) or findList(lists, name)
  if not at or not validID(itemID) then return false end
  local added = addItem(lists[at], itemID)
  if not realm.watch[itemID] then
    realm.watch[itemID] = { added = time() }
    added = true
  end
  if added then FI:Fire("FI_WATCH_CHANGED") end
  return true
end

-- Off this list only: an item on no other list stops being watched, with its alerts
-- (and says so, as /goon unwatch does)
function A:RemoveFromWatchlist(name, itemID)
  local realm = home()
  local lists = ensureLists(realm)
  local at = name == nil and activeIndex(realm) or findList(lists, name)
  if not at or not removeItem(lists[at], itemID) then return false end
  if not onAnyList(lists, itemID) and realm.watch[itemID] then
    realm.watch[itemID] = nil
    FI:Print("Stopped watching %s.", FI:ItemName(itemID))
  end
  FI:Fire("FI_WATCH_CHANGED")
  return true
end

-- ---------------------------------------------------------------------------
-- Share codes: a watchlist as a line of text to paste to someone else.
--   GTWL1:<check>:<item IDs in base 36, comma separated>:<list name>
-- The name comes last, so it may hold ":" or ",". <check> is a short checksum of
-- everything after it (version included), so a code cut off or changed on the way is
-- refused. Item IDs are in base 36 as guild sync sends numbers (Sync.lua).
-- ---------------------------------------------------------------------------
A.SHARE_VERSION = 1
A.SHARE_ITEMS_MAX = 1000 -- items in one code
A.SHARE_ID_MAX = A.ITEM_ID_MAX
A.SHARE_CODE_MAX = 16000 -- characters in one code

-- a short check of a text: polynomial hash, 5 base-36 characters. The modulus is a
-- prime (the largest under 36^5) and 131 is a primitive root of it, so every character
-- counts wherever it is: two changes only cancel out 60 million characters apart.
-- (33 and 36^5 share the factor 3: characters more than 10 from the end barely counted.)
local CHECK_MOD, CHECK_MUL = 60466169, 131
local function checksum(s)
  local h = 5381
  for i = 1, #s do
    h = (h * CHECK_MUL + s:byte(i)) % CHECK_MOD
  end
  local c = FI.Sync.b36(h)
  return ("00000" .. c):sub(-5)
end

---A watchlist (nil: the active one) as a share code
---@return string? code
---@return string? why  "missing", or "toomany" for a list of more items than one code takes
function A:ExportWatchlist(name)
  local realm = home()
  local lists = ensureLists(realm)
  local at = name == nil and activeIndex(realm) or findList(lists, name)
  if not at then return nil, "missing" end
  local l = lists[at]
  if #l.items > A.SHARE_ITEMS_MAX then return nil, "toomany" end
  local ids = {}
  for i, id in ipairs(l.items) do ids[i] = FI.Sync.b36(id) end
  local v = tostring(A.SHARE_VERSION)
  local rest = table.concat(ids, ",") .. ":" .. l.name
  return "GTWL" .. v .. ":" .. checksum(v .. ":" .. rest) .. ":" .. rest
end

-- a name no list has yet: "Flips", else "Flips (2)", "Flips (3)"... (cut to the name
-- length cap, letters counted)
local function freeName(lists, name)
  if not findList(lists, name) then return name end
  local n = 2
  while true do
    local suffix = " (" .. n .. ")"
    local base = trim(cutLetters(name, A.LIST_NAME_MAX - #suffix))
    local candidate = base .. suffix
    if not findList(lists, candidate) then return candidate end
    n = n + 1
  end
end

---Adds a shared watchlist as a new list. The code is someone else's text: anything
---malformed, changed or of an unknown version is refused, and nothing is added.
---Items not watched yet are watched, without alerts; items already watched keep theirs.
---@return boolean ok
---@return string nameOrWhy  the new list's name, or "bad", "version" (a newer version's code), "changed", "toomany" or "empty"
function A:ImportWatchlist(code)
  if type(code) ~= "string" or #code > A.SHARE_CODE_MAX then return false, "bad" end
  -- (spaces and line breaks around the code)
  code = code:gsub("^%s+", ""):gsub("%s+$", "")
  local prefix, version, check, body = code:match("^(%a+)(%d+):(%w+):(.*)$")
  if not prefix or prefix:upper() ~= "GTWL" then return false, "bad" end
  version = tonumber(version)
  -- (only a higher number is a newer version's: 0 or nonsense is just not a code)
  if version ~= A.SHARE_VERSION then return false, (version and version > A.SHARE_VERSION) and "version" or "bad" end
  if checksum(tostring(version) .. ":" .. body):lower() ~= check:lower() then return false, "changed" end
  local idsText, name = body:match("^([^:]*):(.*)$")
  if not idsText then return false, "bad" end
  name = capName(cleanName(name))
  if name == "" then return false, "empty" end
  local ids, seen = {}, {}
  if idsText ~= "" then
    for token in (idsText .. ","):gmatch("([^,]*),") do
      if not token:match("^%w+$") then return false, "bad" end
      local id = FI.Sync.n36(token)
      if not id or not validID(id) then return false, "bad" end
      if not seen[id] then
        seen[id] = true
        ids[#ids + 1] = id
        if #ids > A.SHARE_ITEMS_MAX then return false, "toomany" end
      end
    end
  end
  local realm = home()
  local lists = ensureLists(realm)
  name = freeName(lists, name)
  lists[#lists + 1] = { name = name, items = ids }
  for _, id in ipairs(ids) do
    if not realm.watch[id] then realm.watch[id] = { added = time() } end
  end
  FI:Fire("FI_WATCH_CHANGED")
  return true, name
end

---"Watchlist added: Flips (3 items)."
function A.AddedText(name, count)
  if count == 1 then return ("Watchlist added: %s (1 item)."):format(name) end
  return ("Watchlist added: %s (%d items)."):format(name, count)
end

-- /goon watch export [<list>]: the chat frame's text can't be copied, so the code is
-- shown in the Chart tab's Share box (selected, for Ctrl+C). Only without the window
-- (it couldn't be built) is the code printed.
function A:ExportCommand(name)
  name = cleanName(name)
  local realm = home()
  local lists = ensureLists(realm)
  local at = name ~= "" and findList(lists, name) or (name == "" and activeIndex(realm) or nil)
  if not at then return FI:Print("There's no watchlist called %s.", name) end
  local listName = lists[at].name
  local code, why = self:ExportWatchlist(listName)
  if not code then
    if why == "toomany" then return FI:Print("The watchlist %s has more than %d items: too many for one code.", listName, A.SHARE_ITEMS_MAX) end
    return FI:Print("There's no watchlist called %s.", listName)
  end
  local T = FI.ChartTab
  if T and T.ShareList then
    local ok, shown = pcall(T.ShareList, T, listName)
    if ok and shown then return end
  end
  FI:Print("Code for the watchlist %s. Copy the next line and paste it to someone:", listName)
  DEFAULT_CHAT_FRAME:AddMessage(code)
end

-- /goon watch import <code>. A chat line takes 255 characters, about 55 items' worth
-- of code: longer ones go in the Chart tab's Import box.
function A:ImportCommand(code)
  if not code or code:gsub("%s", "") == "" then
    FI:Print("Paste a watchlist code after it: /goon watch import GTWL1:...")
    return FI:Print("A long code doesn't fit on a chat line: paste it into Import under the Chart tab's watchlist instead.")
  end
  local ok, name = self:ImportWatchlist(code)
  if ok then return FI:Print(A.AddedText(name, #self:WatchlistItems(name))) end
  if name == "version" then
    FI:Print("That watchlist code is from a newer Goonberg Terminal. Update to import it.")
  elseif name == "toomany" then
    FI:Print("That watchlist code has more than %d items.", A.SHARE_ITEMS_MAX)
  else
    FI:Print("That isn't a working watchlist code: it may be cut off or changed. Copy the whole code again.")
    FI:Print("A long code doesn't fit on a chat line: paste it into Import under the Chart tab's watchlist instead.")
  end
end

---@return boolean ok  false for something that isn't an item ID
function A:Watch(itemID)
  if not validID(itemID) then return false end
  local realm = home()
  local lists = ensureLists(realm)
  local added = addItem(lists[activeIndex(realm)], itemID)
  if not realm.watch[itemID] then
    realm.watch[itemID] = { added = time() }
    FI:Print("Watching %s.", FI:ItemLink(itemID) or FI:ItemName(itemID))
    FI:Fire("FI_WATCH_CHANGED")
  elseif added then
    FI:Fire("FI_WATCH_CHANGED")
  end
  return true
end

function A:Unwatch(itemID)
  local realm = home()
  local lists = ensureLists(realm)
  local removed = false
  for _, l in ipairs(lists) do
    if removeItem(l, itemID) then removed = true end
  end
  if realm.watch[itemID] then
    realm.watch[itemID] = nil
    FI:Print("Stopped watching %s.", FI:ItemName(itemID))
    FI:Fire("FI_WATCH_CHANGED")
  elseif removed then
    FI:Fire("FI_WATCH_CHANGED")
  end
end

function A:IsWatched(itemID)
  return FI:Realm().watch[itemID] ~= nil
end

-- Sorted list of watched item IDs (by name)
function A:List()
  local list = {}
  for itemID in pairs(FI:Realm().watch) do list[#list + 1] = itemID end
  table.sort(list, function(a, b) return FI:ItemName(a) < FI:ItemName(b) end)
  return list
end

---Which way an alert at `copper` points: "below" when it's under the item's lowest
---price at your faction's AH now (or its market price), else "above".
function A:Direction(itemID, copper)
  local it = home().items[itemID]
  local ref = it and (it.min or it.mkt)
  return (ref and copper < ref) and "below" or "above"
end

-- dir: "below" or "above"; copper nil clears it
function A:SetAlert(itemID, dir, copper)
  local realm = home()
  local w = realm.watch[itemID]
  if not w then
    if not copper then return end
    w = { added = time() }
    realm.watch[itemID] = w
    -- watched now: on the active watchlist too
    local lists = ensureLists(realm)
    addItem(lists[activeIndex(realm)], itemID)
  end
  w[dir] = copper
  w[dir .. "Fired"] = nil
  if copper then
    FI:Print("Alert set: %s %s %s.", FI:ItemName(itemID), dir, FI.Money(copper))
    if FI.market == "neutral" then
      FI:Print("Alerts watch the %s's prices (its scans set them off), not the neutral AH's.", FI:MarketName("home"))
    end
    -- check right away against the data we already have (an alert already crossed
    -- doesn't go off at the next scan)
    self:Check(itemID, w, realm.items[itemID], true)
  end
  FI:Fire("FI_WATCH_CHANGED")
end

-- ---------------------------------------------------------------------------
-- The toast
-- ---------------------------------------------------------------------------
local toast
local function buildToast()
  local C = FI.colors
  toast = CreateFrame("Frame", "GoonbergTerminalToast", UIParent, "BackdropTemplate")
  toast:SetSize(360, 64)
  toast:SetPoint("TOP", UIParent, "TOP", 0, -140)
  toast:SetFrameStrata("DIALOG")
  toast:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
  toast:SetBackdropColor(C.panel[1], C.panel[2], C.panel[3], 0.97)
  toast:SetBackdropBorderColor(C.gold[1], C.gold[2], C.gold[3], 1)
  toast:Hide()

  toast.icon = toast:CreateTexture(nil, "ARTWORK")
  toast.icon:SetSize(40, 40)
  toast.icon:SetPoint("LEFT", 12, 0)

  toast.title = toast:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  toast.title:SetPoint("TOPLEFT", toast.icon, "TOPRIGHT", 12, -2)
  toast.title:SetPoint("RIGHT", -12, 0)
  toast.title:SetJustifyH("LEFT")
  toast.title:SetTextColor(unpack(C.text))

  toast.body = toast:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  toast.body:SetPoint("TOPLEFT", toast.title, "BOTTOMLEFT", 0, -6)
  toast.body:SetPoint("RIGHT", -12, 0)
  toast.body:SetJustifyH("LEFT")

  toast:EnableMouse(true)
  toast:SetScript("OnMouseUp", function(self)
    self:Hide()
    if self.onClick then self.onClick()
    elseif self.itemID then FI.UI:ShowItem(self.itemID) end
  end)
  toast:SetScript("OnUpdate", function(self)
    local age = GetTime() - self.shown
    if age > 8 then self:Hide()
    elseif age > 7 then self:SetAlpha(8 - age)
    else self:SetAlpha(1) end
  end)
end

function A:Toast(itemID, title, body, onClick)
  if not toast then buildToast() end
  toast.itemID = itemID
  toast.onClick = onClick
  toast.icon:SetTexture(FI:ItemIcon(itemID))
  toast.title:SetText(FI.Tr(title))
  toast.body:SetText(FI.Tr(body))
  toast.shown = GetTime()
  toast:SetAlpha(1)
  toast:Show()
  if FI.settings.sound and PlaySound then
    PlaySound((SOUNDKIT and SOUNDKIT.RAID_WARNING) or 8959, "Master")
  end
  if FI.settings.flash then A:Flash() end
end

-- A gold glow around the screen edges that fades out over a second
local flash
function A:Flash()
  if not flash then
    flash = CreateFrame("Frame", nil, UIParent)
    flash:SetAllPoints(UIParent)
    flash:SetFrameStrata("FULLSCREEN_DIALOG")
    flash:EnableMouse(false)
    local g = FI.colors.gold
    local function edge(p1, p2, w, h)
      local t = flash:CreateTexture(nil, "OVERLAY")
      t:SetColorTexture(g[1], g[2], g[3], 0.55)
      t:SetPoint(p1)
      t:SetPoint(p2)
      if w then t:SetWidth(w) end
      if h then t:SetHeight(h) end
    end
    edge("TOPLEFT", "TOPRIGHT", nil, 6)
    edge("BOTTOMLEFT", "BOTTOMRIGHT", nil, 6)
    edge("TOPLEFT", "BOTTOMLEFT", 6, nil)
    edge("TOPRIGHT", "BOTTOMRIGHT", 6, nil)
    flash:SetScript("OnUpdate", function(self)
      local a = 1 - (GetTime() - self.start)
      if a <= 0 then self:Hide() else self:SetAlpha(a) end
    end)
  end
  flash.start = GetTime()
  flash:SetAlpha(1)
  flash:Show()
end

-- ---------------------------------------------------------------------------
-- Checking alerts. Each alert fires once when the price crosses, and re-arms
-- when the price moves back.
-- ---------------------------------------------------------------------------
function A:Check(itemID, w, it, quiet)
  if not it or not it.min then return end
  local price = it.min
  local name = FI:ItemName(itemID)
  local fired = false
  for _, dir in ipairs({ "below", "above" }) do
    local target = w[dir]
    if target then
      local hit = (dir == "below" and price <= target) or (dir == "above" and price >= target)
      if hit and not w[dir .. "Fired"] then
        w[dir .. "Fired"] = true
        fired = true
        if not quiet then
          local s = FI.History.Stats(it, time())
          local title = ("%s is %s your alert"):format(name, dir == "below" and "below" or "above")
          local body = ("|c%s%s|r  -  alert at %s  -  24h %s"):format(FI.hex.gold, FI.Coins(price), FI.Coins(target), FI.ColoredPercent(s.c24))
          self:Toast(itemID, title, body)
          if FI.settings.chatAlerts then
            FI:Print("%s %s %s (lowest now %s).", FI:ItemLink(itemID) or name, dir == "below" and "dropped below" or "rose above", FI.Money(target), FI.Money(price))
          end
        end
      elseif not hit then
        w[dir .. "Fired"] = nil
      end
    end
  end
  return fired
end

-- (your alerts are about your faction's auction house: neutral scans don't fire them)
FI:On("FI_SCAN_DONE", function(_, _, _, market)
  if market == "neutral" then return end
  local realm = FI:Market("home")
  for itemID, w in pairs(realm.watch) do
    A:Check(itemID, w, realm.items[itemID], false)
  end
end)

-- ---------------------------------------------------------------------------
-- /goon post: one line to chat. Every share puts the addon's name in front of
-- other players.
-- ---------------------------------------------------------------------------
function A:Post(itemID, channel)
  if not itemID then return FI:Print("Usage: /goon post <item> [guild|party|raid|say]") end
  local it = FI:Realm().items[itemID] -- scans only: Blizzard's prices aren't ours to hand out
  if not it or not it.mkt then return FI:Print("No scanned prices for %s yet. Scan the AH first.", FI:ItemName(itemID)) end
  local s = FI.History.Stats(it, time())
  local parts = { ("[Goonberg] %s %s"):format(FI:ItemLink(itemID) or FI:ItemName(itemID), FI.Money(it.mkt)) }
  if s.c7 then parts[#parts + 1] = ("%s this week"):format(FI.Percent(s.c7)) end
  -- (only the listings of the scan the price is from: a guildmate's newer scan has none)
  if it.d and it.d[1] and it.dt == it.seen then
    local wallP, wallQ = it.d[1], it.d[2]
    for i = 1, #it.d, 2 do if it.d[i + 1] > wallQ then wallP, wallQ = it.d[i], it.d[i + 1] end end
    parts[#parts + 1] = ("wall of %d at %s"):format(wallQ, FI.Money(wallP))
  end
  local msg = table.concat(parts, " - ")
  if not channel then channel = IsInGuild() and "GUILD" or "SAY" end
  SendChatMessage(msg, channel)
end
