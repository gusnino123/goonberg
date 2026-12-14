-- Positions show the steps of a mail between your characters ("Sent", "Received"), a
-- position closed by mailing it all away reads "Sent", and a step of a kind this
-- version doesn't know can't break the table.
local events = {}
local realm = { items = {}, bank = {}, wealth = {} }
local me = "Banky Alt"
-- anything the UI asks of a frame or widget: a frame that takes whatever it's given
local mt = {}
local function frame() return setmetatable({}, mt) end
mt.__index = function() return frame() end
mt.__call = function() return frame() end
local made, update
local W = setmetatable({ SIZE = { cell = 12 } }, { __index = function(_, k)
  if k == "List" then
    return function(_, _, _, m, u) made, update = m, u; return frame() end
  end
  if k == "SortRows" then return function() end end
  return function() return frame() end
end })
local white = { 1, 1, 1 }
local fi = { db = {}, settings = {}, Print = function() end, Widgets = W,
  colors = setmetatable({}, { __index = function() return white end }) }
function fi.Coins(v) return tostring(v) .. "c" end
function fi.Tr(s) return s end
function fi.Percent(v) return tostring(v) .. "%" end
function fi:Market() return realm end
function fi:Realm() return realm end
function fi:Me() return me end
function fi:ItemName(id) return "Item " .. tostring(id), true end
function fi.LastBag() return 0 end
function fi:Debounce() end
function fi:CutRate() return 0.05 end
function fi:CutText() return "5%" end
function fi:Price() return nil end
function fi:ValuePrice() return nil end
function fi.GetItemInfo() return nil end
function fi:ItemIDFromLink() return nil end
function fi:On(event, fn)
  events[event] = events[event] or {}
  table.insert(events[event], fn)
end
function fi:Fire(event, ...)
  for _, fn in ipairs(events[event] or {}) do fn(event, ...) end
end
-- luacheck: push ignore 111 121 122
time = function() return 100000 end
date = os.date
CreateFrame = function() return frame() end
C_Timer = { After = function() end }
GameTooltip = frame()
GameTooltip_Hide = function() end
-- luacheck: pop
assert(loadfile("Ledger.lua"))("GT", fi)
fi.PnLTab = { PERIODS = {}, period = "All", since = function() return 0 end }
assert(loadfile("UI/Positions.lua"))("GT", fi)
local L, V = fi.Ledger, fi.PositionsView

realm.ledger = {
  ["Banky Alt"] = { seen = {}, entries = {
    { t = 100, k = "buy", i = "Copper Ore", q = 20, g = 20000, f = 0, v = 2 },
    { t = 200, k = "sent", i = "Copper Ore", q = 20, to = "Main", g = 0, f = 0, v = 3 },
    { t = 300, k = "buy", i = "Tin Ore", q = 5, g = 500, f = 0, v = 2 },
    { t = 310, k = "zzz", i = "Tin Ore", q = 1 }, -- (a kind from a newer version)
  } },
  Main = { seen = {}, entries = {
    { t = 200, k = "got", i = "Copper Ore", q = 20, c = 20000, p = { { n = 20, c = 20000 } }, from = "Banky Alt", g = 0, f = 0, v = 3 },
    { t = 400, k = "sale", i = "Copper Ore", q = 10, g = 20000, f = 1000, v = 2 },
  } },
}
fi:Fire("FI_LEDGER_CHANGED")

local function render()
  V.cache = nil
  for _, g in ipairs((L:Positions(0))) do V.expanded[g.opened .. "|" .. g.name] = true end
  V:Refresh()
  local r = made(frame())
  for i = 1, #V.rows do update(r, i) end
  return V.rows
end
V:Build(frame())
local rows = render()
local sawSent
for _, row in ipairs(rows) do
  if row.kind == "step" and row.st.kind == "sent" then sawSent = true end
end
assert(sawSent, "no Sent step on the alt")
local alt = L:Positions(0)
local ore
for _, g in ipairs(alt) do if g.name == "Copper Ore" then ore = g end end
assert(ore and ore.status == "closed" and ore.sentCost == 20000 and ore.realized == 0)

me = "Main"
rows = render()
local sawGot
for _, row in ipairs(rows) do
  if row.kind == "step" and row.st.kind == "got" then sawGot = true end
end
assert(sawGot, "no Received step on Main")
local main = L:Positions(0)
assert(#main == 1 and main[1].from == "Banky Alt" and main[1].cost == 20000 and main[1].status == "open")
assert(main[1].realized == 19000 - 10000 and main[1].openUnits == 10)
-- an unknown step kind is drawn as "?", not an error
update(made(frame()), 1)
V.rows = { { kind = "step", st = { kind = "zzz", q = 1, cost = 0, e = { t = 1, i = "Tin Ore" } }, g = main[1] } }
update(made(frame()), 1)
-- The combined tab preserves each ledger's FIFO and transferred acquisition cost.
local combined = L:AccountPositions(0)
local total, held, owners = 0, 0, {}
for _, g in ipairs(combined) do
  total, held = total + g.realizedIn, held + g.openUnits
  owners[g.character] = true
end
assert(#combined == 3 and owners.Main and owners["Banky Alt"])
assert(total == 9000 and held == 15)
assert(main[1].character == nil, "aggregate must not modify cached character positions")
V.scope = "All characters"
V:Refresh()
local seen = {}
for _, row in ipairs(V.rows) do
  if row.kind == "pos" then seen[row.g.character] = true end
end
assert(seen.Main and seen["Banky Alt"])
V.scope = "This character"
V:Refresh()
assert(#V.cache.list == 1 and V.cache.list[1].character == nil)
print("ok")
