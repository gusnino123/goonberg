-- The item tooltip (neon-math-deals C18 and nits 8, 9): the green "pays the most" line
-- can't be won by one troll listing; "Lowest now: none listed" shows on a real sell-out
-- and not when the lowest listing is just unknown; the import's source is named; a
-- sales pace under 1 a day isn't "0".
local fi, env = dofile("tools/tests/addon.lua")
local now = 1800000000
env.time = function() return now end
fi.load("History")
local realm = { items = {}, lastScan = now - 600 }
local items, usual, de = {}, {}, {}
fi.db, fi.settings = { repairedImports = true }, { tooltip = true }
function fi:Realm() return realm end
function fi:Item(id) return items[id] end
function fi:ValuePrice(id) return usual[id] or (items[id] and items[id].mkt) end
function fi:CutRate() return 0.05 end
function fi:CutText() return "5%" end
function fi:ItemName(id) return "Item " .. id end
fi.Suffix = { Variants = function() return nil end, FromLink = function() return nil end }
fi.Disenchant = { LAST_KNOWN = true, Value = function(_, id) return de[id], true, nil end,
  Samples = function() return 0 end, OldestPrice = function() return nil end }
fi.TSM = { Price = function() return nil end }
fi.Crafting = { SellPrice = function(_, id) local it = items[id]; return it and it.min and math.min(it.mkt, it.min) or it and it.mkt end }
fi.Pack = { Is = function(it) return it ~= nil and it.packT ~= nil end }
fi.colors = { soft = { 0.5, 0.5, 0.5 }, up = { 0, 1, 0 } }
fi.Coins = function(c) return tostring(math.floor(c + 0.5)) .. "c" end
fi.Ago = function(t) return tostring(now - t) .. "s ago" end
fi.ColoredPercent = function(p) return tostring(p) end
fi.Number = function(n) return tostring(math.floor(n + 0.5)) end
local vendor = {}
fi.GetItemInfo = function(id) return "Item " .. id, nil, nil, nil, nil, nil, nil, nil, nil, nil, vendor[id] end
local shift = false
env.IsShiftKeyDown = function() return shift end
local post
env.Enum = { TooltipDataType = { Item = 0 } }
env.TooltipDataProcessor = { AddTooltipPostCall = function(_, fn) post = fn end }
fi.load("Tooltip")
fi:Fire("PLAYER_LOGIN")
assert(post)

local function tip(id)
  local t = { lines = {} }
  t.GetOwner = function() return nil end
  t.AddLine = function(self, text) self.lines[#self.lines + 1] = { text } end
  t.AddDoubleLine = function(self, l, r, lr, lg, lb)
    self.lines[#self.lines + 1] = { l, r, green = (lr == 0 and lg == 1) }
  end
  env.GameTooltip = t
  post(t, { id = id })
  return t
end
local function line(t, label)
  for _, l in ipairs(t.lines) do if l[1] and l[1]:find(label, 1, true) then return l end end
end
local G, S = 10000, 100

-- --- the worked example: vendor 2g, disenchant 3g, usual 2g50s, one listing at 100g ----
items[1] = { mkt = 100 * G, min = 100 * G, qty = 1, seen = now - 600, h = {} }
usual[1], de[1], vendor[1] = 250 * S, 3 * G, 2 * G
local t = tip(1)
assert(line(t, "Worth"), "the Worth line")
assert(not line(t, "Market").green, "a troll listing shown as paying the most")
assert(line(t, "Disenchant").green, "Disenchant pays the most: 2.85g against 2.38g")
-- a real market price above the others still wins
items[2] = { mkt = 10 * G, min = 10 * G, qty = 40, seen = now - 600, h = {} }
de[2], vendor[2] = 3 * G, 2 * G
assert(line(tip(2), "Market").green)

-- --- Lowest now ---------------------------------------------------------------------
shift = true
-- sold out at the last scan (the item keeps its older "seen")
items[3] = { mkt = 5 * G, qty = 0, seen = now - 7200, goneAt = now - 600, h = {} }
local low = line(tip(3), "Lowest now")
assert(low and low[2] == "none listed", "a sell-out didn't say none listed")
-- a guildmate's scan: 500 listed, the lowest unknown
items[4] = { mkt = 5 * G, qty = 500, seen = now - 600, shared = true, h = {} }
realm.lastScan = now - 600
assert(not line(tip(4), "Lowest now"), "none listed shown with 500 listed")
-- Goonberg Data says 500 listed, no lowest
items[5] = { mkt = 5 * G, qty = 500, seen = now - 9000, imported = now - 600, packT = now - 600, h = {} }
assert(not line(tip(5), "Lowest now"))
-- listed with a lowest price
items[6] = { mkt = 5 * G, min = 4 * G, qty = 5, seen = now - 600, h = {} }
assert(line(tip(6), "Lowest now")[2] == "40000c")

-- --- the import's source --------------------------------------------------------------
items[7] = { mkt = 5 * G, qty = 5, seen = now - 9000, imported = now - 600, src = "guild history", h = {} }
local header = tip(7).lines[2]
assert(header[2]:find("guild history, 600s ago", 1, true), "source: " .. tostring(header[2]))
items[7].src = nil
assert(tip(7).lines[2][2]:find("Auctionator, ", 1, true))

-- --- est. sold under 1 a day ----------------------------------------------------------
-- 2 sold (at once) over 4 days of hourly scans: 0.5 a day
local h, q = {}, 10
for k = 96, 1, -1 do
  local sold = k == 50 and 2 or 0
  q = q - sold
  h[#h + 1], h[#h + 2], h[#h + 3], h[#h + 4] = now - k * 3600, 5 * G, q, sold
end
items[8] = { mkt = 5 * G, min = 5 * G, qty = q, seen = now - 3600, h = h }
local sold = line(tip(8), "Est. sold")
assert(sold and sold[2] == "0.5", "est. sold: " .. tostring(sold and sold[2]))

-- Optional modifiers affect only Goonberg's lines; existing Always is unchanged.
local ctrl, alt = false, false
env.IsControlKeyDown = function() return ctrl end
env.IsAltKeyDown = function() return alt end
shift = false
fi.settings.tooltipModifier = "Shift"
assert(#tip(6).lines == 0)
shift = true
assert(line(tip(6), "Goonberg") and not line(tip(6), "Lowest now"))
ctrl = true
assert(line(tip(6), "Lowest now"), "Shift+Ctrl should show details in Shift mode")
fi.settings.tooltipModifier = "Ctrl"
ctrl = false
assert(#tip(6).lines == 0, "Shift alone should not bypass Ctrl mode")
ctrl = true
assert(line(tip(6), "Lowest now"))
shift = false
assert(line(tip(6), "Goonberg") and not line(tip(6), "Lowest now"))
fi.settings.tooltipModifier = "Alt"
assert(#tip(6).lines == 0)
alt = true
assert(line(tip(6), "Goonberg") and not line(tip(6), "Lowest now"))
shift = true
assert(line(tip(6), "Lowest now"))
fi.settings.tooltipModifier = "Always"
fi.settings.tooltip = false
assert(#tip(6).lines == 0, "master switch should always win")
print("ok")
