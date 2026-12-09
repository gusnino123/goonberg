-- Watchlist share codes: GTWL1:<check>:<item IDs in base 36>:<list name>. A code
-- exported and imported gives the same list; a name already used gets " (2)"; a code
-- cut off, changed, of another version, too long or with hostile names or item IDs is
-- refused and adds nothing; importing never changes alerts on items already watched.
local fi, fi_env = dofile("tools/tests/addon.lua")
fi_env.SlashCmdList = {}
fi.load("Core")
fi.load("Sync")
fi.load("Alerts")
local A = fi.Alerts
local home = { items = {}, watch = {} }
function fi:Market() return home end
function fi:Realm() return home end

local function join(t) return table.concat(t, ",") end
local function count() return #A:WatchlistNames() end
-- a code with its checksum worked out again, to test what a well-formed code of
-- another shape does
local function resign(version, rest)
  local h = 5381
  local s = version .. ":" .. rest
  for i = 1, #s do h = (h * 131 + s:byte(i)) % 60466169 end
  return "GTWL" .. version .. ":" .. ("00000" .. fi.Sync.b36(h)):sub(-5) .. ":" .. rest
end

-- --- round trip -----------------------------------------------------------------------
A:CreateWatchlist("Flips: ore, herbs")
for _, id in ipairs({ 2589, 2592, 2770, 123456 }) do A:AddToWatchlist("Flips: ore, herbs", id) end
local code = A:ExportWatchlist("Flips: ore, herbs")
assert(code:match("^GTWL1:%w%w%w%w%w:1zx,200,24y,2n9c:Flips: ore, herbs$"), code)
local none, whyNone = A:ExportWatchlist("Nope")
assert(none == nil and whyNone == "missing")
local ok, name = A:ImportWatchlist(code)
assert(ok and name == "Flips: ore, herbs (2)", tostring(name))
assert(join(A:WatchlistItems(name)) == "2589,2592,2770,123456", join(A:WatchlistItems(name)))
-- pasted with spaces around it
ok, name = A:ImportWatchlist("  " .. code .. "\n")
assert(ok and name == "Flips: ore, herbs (3)", tostring(name))
-- the prefix in lower case
ok, name = A:ImportWatchlist("gtwl" .. code:sub(5))
assert(ok and name == "Flips: ore, herbs (4)", tostring(name))
-- an empty list
A:CreateWatchlist("Empty")
ok, name = A:ImportWatchlist(A:ExportWatchlist("Empty"))
assert(ok and name == "Empty (2)", tostring(name))
assert(#A:WatchlistItems(name) == 0)

-- --- collisions: " (2)", " (3)", and the suffix fits the name length cap ---------------
ok, name = A:ImportWatchlist(code)
assert(ok and name == "Flips: ore, herbs (5)", tostring(name))
local long = string.rep("L", 32)
A:CreateWatchlist(long)
ok, name = A:ImportWatchlist(A:ExportWatchlist(long))
assert(ok and name == string.rep("L", 28) .. " (2)", tostring(name))
local wide = string.rep("\228\184\173", 32) -- 32 Chinese characters
A:CreateWatchlist(wide)
ok, name = A:ImportWatchlist(A:ExportWatchlist(wide))
assert(ok and name == string.rep("\228\184\173", 28) .. " (2)", tostring(name))

-- --- alerts on items already watched are kept -----------------------------------------
home.watch[2589].below = 40
home.watch[2589].belowFired = true
local before = home.watch[2589]
ok = A:ImportWatchlist(code)
assert(ok and home.watch[2589] == before and before.below == 40 and before.belowFired == true)
-- a new item is watched without alerts
home.watch[2770] = nil
for _, l in ipairs(home.watchlists) do
  for i = #l.items, 1, -1 do if l.items[i] == 2770 then table.remove(l.items, i) end end
end
A:ImportWatchlist(code)
assert(home.watch[2770] and home.watch[2770].below == nil and home.watch[2770].above == nil)

-- --- tampered, truncated --------------------------------------------------------------
-- a refused code adds nothing: no list, no watched item
local function watchedCount()
  local n = 0
  for _ in pairs(home.watch) do n = n + 1 end
  return n
end
local before, beforeWatched = count(), watchedCount()
local function refused(c, why)
  local ok2, got = A:ImportWatchlist(c)
  assert(not ok2 and got == why, tostring(c) .. " -> " .. tostring(ok2) .. ", " .. tostring(got))
  assert(count() == before and watchedCount() == beforeWatched, "a refused code adds nothing: " .. tostring(c))
end
refused(code:sub(1, -3), "changed")                       -- cut off at the end
refused(code:sub(5), "bad")                               -- cut off at the front
local tampered = code:gsub("200", "201", 1)
refused(tampered, "changed")                              -- an item changed
refused(code:gsub("Flips", "Flipz"), "changed")           -- the name changed
refused("hello", "bad")
refused("", "bad")
refused(nil, "bad")
refused(resign("1", "1zx"), "bad")                        -- no name part
-- a newer version's code says so; any other number is just not a code
refused(resign("2", "1zx:Future"), "version")
refused(resign("17", "1zx:Future"), "version")
refused(code:gsub("^GTWL1", "GTWL2"), "version")          -- another version
refused(resign("0", "1zx:Zero"), "bad")
refused(resign("00", "1zx:Zero"), "bad")
-- two changes that cancelled out in the old checksum (h * 33 mod 36^5: characters more
-- than 10 from the end only counted mod 1024): +1 on one character, -1 on the one 32
-- places later. A long code, so both are far from the end.
do
  local many = {}
  for i = 1, 60 do many[i] = fi.Sync.b36(40000 + i) end
  local good = resign("1", table.concat(many, ",") .. ":Sixty")
  local okGood = A:ImportWatchlist(good)
  assert(okGood)
  before, beforeWatched = count(), watchedCount()
  local swapped = 0
  for at = 20, #good - 80 do
    local a, b = good:sub(at, at), good:sub(at + 32, at + 32)
    -- (characters that stay base-36 digits: the code stays well-formed)
    if a:match("[0-8a-y]") and b:match("[1-9b-z]") then
      local bad = good:sub(1, at - 1) .. string.char(a:byte() + 1) .. good:sub(at + 1, at + 31)
        .. string.char(b:byte() - 1) .. good:sub(at + 33)
      refused(bad, "changed")
      swapped = swapped + 1
    end
  end
  assert(swapped > 20, "pairs tried: " .. swapped)
  -- and any one character changed, anywhere in the items
  for at = 13, #good - 6 do
    local c = good:sub(at, at)
    if c:match("[0-8]") then
      refused(good:sub(1, at - 1) .. string.char(c:byte() + 1) .. good:sub(at + 1), "changed")
    end
  end
end
-- bad item IDs in a well-formed, correctly signed code
refused(resign("1", "0:Zero"), "bad")
refused(resign("1", "-1:Minus"), "bad")
refused(resign("1", "1zx,,200:Hole"), "bad")
refused(resign("1", "zzzzzzz:Big"), "bad")                -- 78 billion
refused(resign("1", "1.5:Dot"), "bad")

-- --- oversized --------------------------------------------------------------------------
local ids = {}
for i = 1, 1000 do ids[i] = fi.Sync.b36(1000 + i) end
ok, name = A:ImportWatchlist(resign("1", table.concat(ids, ",") .. ":Thousand"))
assert(ok, tostring(name))
ids[1001] = fi.Sync.b36(5000)
before, beforeWatched = count(), watchedCount()
refused(resign("1", table.concat(ids, ",") .. ":TooMany"), "toomany")
refused("GTWL1:aaaaa:" .. string.rep("1,", 20000) .. ":Huge", "bad")
-- a list of more items than a code takes isn't exported as a code nobody can import
A:CreateWatchlist("Over")
for i = 1, 1001 do A:AddToWatchlist("Over", 70000 + i) end
local over, whyOver = A:ExportWatchlist("Over")
assert(over == nil and whyOver == "toomany", tostring(whyOver))
A:DeleteWatchlist("Over")

-- --- hostile names ----------------------------------------------------------------------
ok, name = A:ImportWatchlist(resign("1", "1zx:|cffff0000Evil|r|Hitem:1|h"))
assert(ok and not name:find("|", 1, true), tostring(name))
ok, name = A:ImportWatchlist(resign("1", "1zx:Tab\there"))
assert(ok and not name:find("%c"), tostring(name))
ok, name = A:ImportWatchlist(resign("1", "1zx:" .. string.rep("N", 80)))
assert(ok and #name == 32, tostring(name))
-- a signed code with a 15,000-byte name of loose continuation bytes (each no letter, so
-- once past the 32-letter cap): the bytes are dropped
ok, name = A:ImportWatchlist(resign("1", "1zx:Pad" .. string.rep("\128", 15000)))
assert(ok and name == "Pad", ("%s (%d bytes)"):format(tostring(ok), #tostring(name)))
ok, name = A:ImportWatchlist(resign("1", "1zx:" .. string.rep("\240\159\152\128", 40)))
assert(ok and #name == 32 * 4, #name) -- 40 four-byte letters: cut to 32
for _, n in ipairs(A:WatchlistNames()) do assert(#n <= A.LIST_NAME_BYTES, n) end
-- only spaces of other kinds: no name
before, beforeWatched = count(), watchedCount()
refused(resign("1", "1zx:\194\160\227\128\128"), "empty")
-- duplicates in the code: one entry
ok, name = A:ImportWatchlist(resign("1", "1zx,1zx,200:Dupes"))
assert(ok and join(A:WatchlistItems(name)) == "2589,2592", join(A:WatchlistItems(name)))

print("ok")

-- --- slash commands: /goon watch export [<list>], /goon watch import <code> ---------
local chat = {}
DEFAULT_CHAT_FRAME = { AddMessage = function(_, m) chat[#chat + 1] = m end }
local printed = {}
fi.Print = function(_, fmt, ...) printed[#printed + 1] = fmt:format(...) end
fi.FindItem = function(_, text) return tonumber(text) end
fi.ItemLink = function() return nil end
fi.ItemName = function(_, id) return "Item " .. id end
local slash = fi_env.SlashCmdList.GOONBERG
chat, printed = {}, {}
-- the code goes to the Chart tab's Share box (chat text can't be copied)...
local shared = {}
fi.ChartTab = { ShareList = function(_, list) shared[#shared + 1] = list; return true end }
slash("watch export empty")
assert(shared[1] == "Empty" and #chat == 0 and #printed == 0, tostring(shared[1]))
-- ...and is printed only when there's no window to show it in
fi.ChartTab = { ShareList = function() return false end }
slash("watch export empty")
assert(chat[1] == A:ExportWatchlist("Empty"), tostring(chat[1]))
assert(printed[1] == "Code for the watchlist Empty. Copy the next line and paste it to someone:", tostring(printed[1]))
fi.ChartTab = { ShareList = function() error("window broken") end }
chat, printed = {}, {}
slash("watch export empty")
assert(chat[1] == A:ExportWatchlist("Empty"))
fi.ChartTab = nil
chat, printed = {}, {}
slash("watch export Nope")
assert(#chat == 0 and printed[1] == "There's no watchlist called Nope.", tostring(printed[1]))
printed = {}
slash("watch import " .. A:ExportWatchlist("Empty"))
assert(printed[1] == "Watchlist added: Empty (3) (0 items).", tostring(printed[1]))
printed = {}
slash("watch import")
assert(printed[1] == "Paste a watchlist code after it: /goon watch import GTWL1:...", tostring(printed[1]))
assert(printed[2]:find("Import under the Chart tab", 1, true), tostring(printed[2]))
-- one item: "1 item"
A:CreateWatchlist("Solo")
A:AddToWatchlist("Solo", 4141)
printed = {}
slash("watch import " .. A:ExportWatchlist("Solo"))
assert(printed[1] == "Watchlist added: Solo (2) (1 item).", tostring(printed[1]))
-- a code cut off by the chat line (255 characters): says where long codes go
A:CreateWatchlist("Sixty")
for i = 1, 60 do A:AddToWatchlist("Sixty", 50000 + i) end
local longCode = A:ExportWatchlist("Sixty")
assert(#("/goon watch import " .. longCode) > 255, #longCode)
printed = {}
slash(("watch import " .. longCode):sub(1, 255 - #"/goon "))
assert(printed[1]:find("isn't a working watchlist code", 1, true) and printed[2]:find("Import under the Chart tab", 1, true), join(printed))
-- /goon watch 0 isn't an item (FindItem gives back any number typed)
printed = {}
slash("watch 0")
assert(printed[1]:find("Couldn't find that item", 1, true) and not A:IsWatched(0), tostring(printed[1]))
assert(not join(A:WatchlistItems()):find("^0,") and join(A:WatchlistItems()) ~= "0")
-- /goon watch <item> is as before
slash("watch 4242")
assert(A:IsWatched(4242))
