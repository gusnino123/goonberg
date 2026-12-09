-- Disenchant/Tables.lua (classic disenchant tables from the cMaNGOS classic-db): every
-- table the rules point at exists and its chances add up; classic items get their table
-- by quality, item level and weapon or armor (shields and off-hands count as armor);
-- WoW Forever's own items (past the classic IDs) keep the required-level band table.
local fi, env = dofile("tools/tests/addon.lua")
fi.settings = {}
fi.db = {}

-- itemID -> { classID, equipLoc, quality, item level, required level }
local items = {
  [100] = { 4, "INVTYPE_CHEST", 2, 30, 25 },      -- green armor, item level 30
  [101] = { 2, "INVTYPE_WEAPON", 2, 30, 25 },     -- green weapon, item level 30
  [102] = { 4, "INVTYPE_SHIELD", 2, 30, 25 },     -- green shield: an armor table
  [103] = { 4, "INVTYPE_HOLDABLE", 2, 12, 7 },    -- green off-hand, item level 12
  [104] = { 4, "INVTYPE_FINGER", 3, 72, 60 },     -- blue ring, item level 72
  [105] = { 2, "INVTYPE_2HWEAPON", 4, 70, 60 },   -- epic two-hander
  [106] = { 4, "INVTYPE_LEGS", 4, 48, 43 },       -- low epic: 2-4 shards
  [107] = { 4, "INVTYPE_CLOAK", 2, 99, 60 },      -- past the last range: the last table
  [108] = { 4, "INVTYPE_TABARD", 2, 30, 25 },     -- tabards never disenchant
  [109] = { 15, "", 2, 30, 25 },                  -- not gear
  [270227] = { 4, "INVTYPE_CHEST", 2, 26, 20 },   -- a WoW Forever item: band table
}
fi.GetItemInfoInstant = function(id)
  local e = items[id]
  if not e then return nil end
  return id, nil, nil, e[2], nil, e[1], 0
end
fi.GetItemInfo = function(id)
  local e = items[id]
  if not e then return nil end
  return "Item " .. id, nil, e[3], e[4], e[5]
end
fi.Crafting = { SellPrice = function() return nil end }

fi.load("Disenchant/NoDE")
fi.load("Disenchant/Tables")
fi.load("Disenchant")
local D, data = fi.Disenchant, fi.DisenchantData

-- 1. The data: rules point at tables that exist; chances are real and add up
assert(data and data.maxClassicID >= 25000, "classic item range")
for q, byKind in pairs(data.rules) do
  for kind, ranges in pairs(byKind) do
    local last = 0
    for _, r in ipairs(ranges) do
      assert(r[1] > last, ("rules %d%s not in order"):format(q, kind))
      last = r[1]
      assert(data.loot[r[2]], ("rules %d%s: table %d missing"):format(q, kind, r[2]))
    end
  end
end
for t, loot in pairs(data.loot) do
  local sum = 0
  for _, x in ipairs(loot) do
    assert(x[2] > 0 and x[2] <= 1 and x[3] >= 1 and x[4] >= x[3], "table " .. t .. " has a bad result")
    sum = sum + x[2]
  end
  -- grouped tables add up to 1; the epic shard tables (2-4 of one shard) are 1 too
  assert(math.abs(sum - 1) < 1e-6, ("table %d adds up to %s"):format(t, sum))
end
for id, t in pairs(data.items) do assert(data.loot[t], "item " .. id .. ": table missing") end

local function results(id)
  local r = D:Results(id)
  local by = {}
  for _, x in ipairs(r or {}) do by[x[1]] = { x[2], x[3] } end
  return by, r
end
local function near(a, b) return math.abs(a - b) < 1e-9 end

-- 2. Green armor, item level 30: table 4 (75% Soul Dust 1-2, 20% Greater Astral, 5% Large Glimmering)
local b = D:Band(100)
assert(b.key == "t4" and b.table == 4, "green armor 30: " .. tostring(b.key))
local r = results(100)
assert(near(r[11083][1], 0.75) and near(r[11083][2], 1.5))
assert(near(r[11082][1], 0.20) and near(r[11082][2], 1.5))
assert(near(r[11084][1], 0.05) and near(r[11084][2], 1))

-- 3. Weapons swap dust and essence; shields and off-hands use the armor tables
assert(D:Band(101).key == "t24")
assert(D:Band(102).key == "t4", "a shield disenchants like armor")
r = results(103)
assert(D:Band(103).key == "t1" and near(r[10940][1], 0.8) and near(r[10938][1], 0.2),
  "a low off-hand: mostly Strange Dust")

-- 3b. Epic armor at item level 50 is in the 46-50 band, like epic weapons
items[110] = { 4, "INVTYPE_CHEST", 4, 50, 45 }
assert(D:Band(110).key == "t62", "epic armor 50: 2-4 Large Radiant Shards")

-- 4. Blue item level 72: Large Brilliant Shard, rarely a Nexus Crystal (table 50 patched from 49)
r = results(104)
assert(D:Band(104).key == "t50" and near(r[14344][1], 0.995) and near(r[20725][1], 0.005))

-- 5. Epics: 1-2 Nexus Crystals at item level 61+, 2-4 shards at 46-50
r = results(105)
assert(D:Band(105).key == "t65" and near(r[20725][1], 1) and near(r[20725][2], 1.5))
r = results(106)
assert(near(r[11178][1], 1) and near(r[11178][2], 3), "low epic: 2-4 Large Radiant Shards")

-- 6. Past the last range: the last table; tabards and non-gear: never
assert(D:Band(107).key == "t11")
assert(D:Band(108) == nil and D:Results(108) == nil)
assert(D:Band(109) == nil)

-- 7. A WoW Forever item (past the classic IDs): the required-level band table
b = D:Band(270227)
assert(b.key == "2-20-a" and b.table == nil, "Forever item: " .. tostring(b.key))
r = results(270227)
assert(r[10940] and r[10998], "Forever green, required level 20: Strange Dust and Lesser Astral")

-- 8. Your own disenchants still move a classic table's numbers (by its "t" key)
fi.db.deYields = { t4 = { n = 20, out = { [11083] = { h = 20, q = 60 } } } }
D:ForgetCache()
r = results(100)
-- (0.75 * 20 + 20) / 40 = 0.875 ; amount (1.5 * 10 + 60) / 30 = 2.5
assert(near(r[11083][1], 0.875) and near(r[11083][2], 2.5), "learned yields blend in")

-- 9. Materials, and the FI_DISENCHANTED event a finished disenchant sends (GoonbergLooter)
assert(D.IsMaterial(11178) and D.IsMaterial(20725) and D.IsMaterial(10940), "materials")
assert(not D.IsMaterial(100) and not D.IsMaterial(2589), "gear isn't a material")
local sent = {}
fi:On("FI_DISENCHANTED", function(_, id) sent[#sent + 1] = id or "unknown" end)
env.GetTime = env.GetTime or function() return 100 end
fi.SpellName = fi.SpellName or function(id) return id == 13262 and "Disenchant" or "Fireball" end
env.C_Timer = env.C_Timer or { After = function() end }
fi:Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast", 13262)
assert(sent[1] == "unknown", "a disenchant with no item seen still says so")
fi:Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast", 133)
fi:Fire("UNIT_SPELLCAST_SUCCEEDED", "party1", "cast", 13262)
assert(#sent == 1, "only your own disenchants count")

print("ok")
