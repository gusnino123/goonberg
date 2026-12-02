local fi = dofile("tools/tests/addon.lua")
local day, home, neutral = 86400, {items={}}, {items={}}
function fi:Market(which) return which == "home" and home or neutral end
function fi:Realm() return home end
fi.load("History")
fi.load("Pack")
local id, base = 123, 19500
local function use(slot, entry)
  local stamp = (base + slot) * day
  assert(fi.Pack:Use("home", {v=1, t=stamp, base=base, items={[id]=entry}, market="test"}, "test", stamp))
end
local function check(price, qty, min)
  local own = home.items[id]
  for _, item in ipairs({fi:Item(id), fi.Pack:Walk(home, id, own)}) do
    assert(item.qty == qty, ("expected %d listed, got %s"):format(qty, tostring(item.qty)))
    assert(item.mkt == price and item.min == min)
  end
  assert(fi:Price(id) == price)
end
local h = fi.History
h.Record(home, id, base*day, 90, 85, 12, 3)
h.RecordGone(home, id, (base+2)*day)
use(1, "2s,14")
check(100, 0)
-- Reload a saved item from before the stock timestamp existed.
home.items[id].stockAt = nil
use(1, "2s,14")
check(100, 0)
h.Record(home, id, (base+3)*day, 95, 88, 8, 2)
check(95, 8, 88)
-- The pack's current snapshot has no listings. Its last price predates our restock.
use(4, "0,0;1,2s,14")
check(95, 0)
