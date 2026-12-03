local fi = dofile("tools/tests/addon.lua")
local day, base, id = 86400, 19500, 123
local home = { items = {} }
function fi:Realm() return home end
function fi:Market() return home end
fi.load("History")
fi.load("Pack")
local function check(qty, min)
  for _, view in ipairs({ fi:Item(id), fi.Pack:Walk(home, id, home.items[id]) }) do
    assert(view.qty == qty and view.min == min, "wrong stock or lowest listing")
    assert(view.mkt == 95 and fi:Price(id) == 95, "lost the newer local price")
  end
end
fi.History.Record(home, id, (base+3)*day, 95, 88, 8, 2)
local pack = { v=1, t=(base+4)*day, base=base, items={ [id]="0,0;1,2s,14" }, market="home" }
assert(fi.Pack:Use("home", pack, "home", pack.t))
check(0, nil)
fi.History.Record(home, id, (base+5)*day, 95, 88, 8, 2)
check(8, 88)
