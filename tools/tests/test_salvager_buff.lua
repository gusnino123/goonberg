-- Disenchant.lua's D:AtSalvager: a placed Arcane Salvager gives you its buff,
-- "Boosted Disenchanting" (spell 1283701), while you stand near it. Its name has no
-- "Salvager" in it, so it's found by its spell ID, in any language and either way the
-- client lists buffs (C_UnitAuras, or the older UnitBuff).
-- From the repo root: lua5.1 tools/tests/test_salvager_buff.lua
local fi, env = dofile("tools/tests/addon.lua")
fi.settings = {}
fi.db = {}
fi.Crafting = { SellPrice = function() return nil end }
-- a value the client keeps secret can't be read or compared
local secret = {}
env.issecretvalue = function(v) return v == secret end
-- Core.lua's, as it is: readable chat text (not a number)
function fi.Readable(msg)
  if env.issecretvalue(msg) then return false end
  return type(msg) == "string"
end

-- your buffs: { name, spellID }
local buffs = {}
env.C_UnitAuras = {
  GetAuraDataByIndex = function(unit, i, filter)
    assert(unit == "player" and filter == "HELPFUL")
    local b = buffs[i]
    return b and { name = b[1], spellId = b[2] }
  end,
}

fi.load("Disenchant/NoDE")
fi.load("Disenchant/Tables")
fi.load("Disenchant")
local D = fi.Disenchant

local CAMP = { "Camp Benefits", 1 }
local BOOSTED = { "Boosted Disenchanting", 1283701 }

-- 1. No buffs, or others: not at one
assert(D:AtSalvager() == false, "no buffs")
buffs = { CAMP, { "Power Word: Fortitude", 1243 } }
assert(D:AtSalvager() == false, "other buffs")

-- 2. Next to a placed Salvager: its buff, among others
buffs = { CAMP, BOOSTED }
assert(D:AtSalvager() == true, "the Salvager's buff, Boosted Disenchanting")

-- 3. In another language: the same spell, its name translated
buffs = { { "Verstärktes Entzaubern", 1283701 } }
assert(D:AtSalvager() == true, "by its spell ID, whatever it's called")

-- 4. Only that spell counts, not a name: another buff called "...Salvager" isn't it
buffs = { { "Arcane Salvager", 999 } }
assert(D:AtSalvager() == false, "a name with Salvager in it isn't the Salvager's buff")

-- 4b. A buff without a spell ID doesn't end the list: the Salvager's after it is found
buffs = { { "Mystery", nil }, BOOSTED }
assert(D:AtSalvager() == true, "past a buff without a spell ID")

-- 5. A spell ID the client keeps secret isn't read (and doesn't break it)
buffs = { { "Boosted Disenchanting", secret } }
assert(D:AtSalvager() == false, "a secret spell ID: not known")

-- 6. A client without C_UnitAuras: UnitBuff's 10th value is the spell ID
env.C_UnitAuras = nil
env.UnitBuff = function(unit, i)
  assert(unit == "player")
  local b = buffs[i]
  if not b then return nil end
  return b[1], 136048, 0, nil, 0, 0, "player", false, false, b[2]
end
buffs = { CAMP, BOOSTED }
assert(D:AtSalvager() == true, "found through UnitBuff too")
buffs = { CAMP }
assert(D:AtSalvager() == false, "and not without it")

-- 7. /goon salvager here: 15 minutes counted as at one, buff or not
fi.db.salvagerUntil = os.time() + 60
assert(D:AtSalvager() == true, "/goon salvager here")
fi.db.salvagerUntil = os.time() - 1
assert(D:AtSalvager() == false, "until it runs out")

print("ok")
