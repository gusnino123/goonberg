local fi, env = dofile("tools/tests/addon.lua")
local home = {}
function fi:Market() return home end
function fi:CutRate() return 0.05 end
env.UnitName = function() return "Seller" end
fi.load("Auctions")
local a = fi.Auctions
local function row(id, q, sold)
  return { aid = id, id = 9, n = "Ore", q = q, buy = q*10, sold = sold }
end
local function read()
  local rows = { row(8, 2, true), row(9, 2, true), row(8, 3) }
  a:Update("home", rows)
  return rows
end
local original = row(8, 5)
original.posted, original.dep = 44, 10
a:Data().lists.home = { original }
for _ = 1, 2 do
  local rows = read()
  assert(rows[1].posted == 44, "sold part lost its posting time")
  assert(rows[2].posted == nil, "another auction inherited the time")
  assert(rows[3].posted == 44 and rows[3].dep == 10)
  assert(not rows[1].dep and #a:Data().incoming == 2, "sold parts counted twice")
end
-- The sale notice can mark the whole stack sold before the owner list splits it.
original.sold, original.guessSold = true, true
a:Data().lists.home = { original }
local part = row(8, 2, true)
a:Update("home", { part })
assert(part.posted == 44 and not part.dep)
