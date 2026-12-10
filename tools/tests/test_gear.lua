-- The Gear tab's loader: one row per wearable item, items the game hasn't got yet are
-- asked for again, ones it never sends are given up on, and a saved item isn't re-asked.
local fi, env = dofile("tools/tests/addon.lua")
local now, calls = 0, {}
env.GetTime = function() return now end
env.GetBuildInfo = function() return "1.0", "1" end
env.GetLocale = function() return "enUS" end
env.UnitClass = function() return "Warlock", "WARLOCK" end
env.UnitLevel = function() return 20 end
env.GetInventoryItemLink = function() return nil end
env.GetItemStats = function() return { ITEM_MOD_INTELLECT_SHORT = 5 } end
-- 1: cloth head, 2: plate head (not a warlock's), 3: arrives late, 4: never arrives,
-- 5: too high a level
local armor = { [1] = 1, [2] = 4, [3] = 1, [4] = 1, [5] = 1 }
fi.GetItemInfoInstant = function(id) return id, nil, nil, "INVTYPE_HEAD", nil, 4, armor[id] end
fi.GetItemInfo = function(id)
  calls[id] = (calls[id] or 0) + 1
  if id == 4 or (id == 3 and calls[id] == 1) then return nil end
  return "Item" .. id, "link" .. id, 2, 0, id == 5 and 60 or 10, nil, nil, nil, nil, nil, nil, nil, nil, 2
end
local realm = { items = { [1] = {}, [2] = {}, [3] = {}, [4] = {}, [5] = {} } }
fi.db = {}
function fi:Realm() return realm end
function fi:PriceAt() return 100, 1 end
fi.LootData = { dungeons = { { name = "Deadmines", bosses = {}, trash = { { 6 }, {} } } } }
armor[6] = 1
fi.load("Gear")

local function run()
  local rows, failed
  fi.Gear:Load(0, function() end, function(r, f) rows, failed = r, f end)
  for _ = 1, 20 do
    if rows then break end
    fi.Gear.worker.OnUpdate(fi.Gear.worker)
    now = now + 1
  end
  assert(rows, "the load never finished")
  table.sort(rows, function(a, b) return a.id < b.id end)
  return rows, failed
end

local rows, failed = run()
assert(#rows == 3 and rows[1].id == 1 and rows[2].id == 3 and rows[3].from == "Trash, Deadmines", "wearable, level-appropriate items only")
assert(failed == 1 and calls[4] == 3, "an item that never arrives is asked 3 times, then given up")
assert(not calls[2], "gear you can't wear is never asked for")
assert(rows[1].gain == 3 and rows[1].price == 100, "score and price")

calls = {}
rows = run()
assert(#rows == 3 and not calls[1] and not calls[3] and not calls[5], "saved items aren't asked for again")
print("ok: gear loader")
