local fi, env = dofile("tools/tests/addon.lua")
local shifts = 0
env.table = setmetatable({remove=function(t, index)
  if index == 1 then shifts = shifts + #t-1 end
  return table.remove(t,index)
end}, {__index=table})
fi.load("Ledger")
local entries = {}
function fi.Ledger:Data() return {entries=entries} end
local function add(kind, t, q, g)
  local e = {k=kind, i="Ore", t=t, q=q, g=g, f=0}
  entries[#entries+1] = e
  return e
end
local n = 2000
for i=1,n do add("buy", i, 1, i) end
local sale = add("sale", n+1, n-1, n*n)
add("buy", n+2, 5, 50)
local use = add("use", n+3, 2, 0)
add("buy", n+4, 1, 3)
local s = fi.Ledger:Summary(0)
assert(s.saleCostOf[sale] == n*(n-1)/2 and s.usedCostOf[use] == n+10)
assert(s.holding == 43 and s.holdingUnits == 5)
assert(#s.lots.Ore == 2 and s.lots.Ore[1][1] == 4 and s.lots.Ore[2][2] == 3)
assert(shifts <= n, "consuming FIFO lots shifts the remaining inventory repeatedly")
add("sale", n+5, 5, 99)
assert(#fi.Ledger:Summary(0).lots.Ore == 0)
add("buy", n+6, 1, 5)
assert(fi.Ledger:Summary(0).holding == 5)
