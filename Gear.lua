-- Goonberg Terminal: gear you can equip, scored for your class, and ranked consumables.
---@type string, GoonbergTerminal
local _, FI = ...
local G = {}
FI.Gear = G

-- Stat weights per class: rough leveling priorities, not a sim. Edit to taste.
local CASTER = { INTELLECT = 0.6, STAMINA = 0.5, SPIRIT = 0.3, SPELL_POWER = 1, SPELL_DAMAGE_DONE = 1 }
local MELEE = { STRENGTH = 1, AGILITY = 0.7, STAMINA = 0.5, ATTACK_POWER = 0.5, DPS = 3 }
local AGI = { AGILITY = 1, STAMINA = 0.4, STRENGTH = 0.4, ATTACK_POWER = 0.5, INTELLECT = 0.2, DPS = 2 }
local HYBRID = { INTELLECT = 0.7, STAMINA = 0.6, STRENGTH = 0.7, SPIRIT = 0.4, AGILITY = 0.4, SPELL_POWER = 0.7, DPS = 1.5 }
local WEIGHTS = {
  WARLOCK = CASTER, MAGE = CASTER, PRIEST = CASTER, WARRIOR = MELEE, ROGUE = AGI, HUNTER = AGI,
  PALADIN = HYBRID, SHAMAN = HYBRID, DRUID = HYBRID,
}

-- Armor (1 cloth, 2 leather, 3 mail, 4 plate, 6 shield) and weapon subclasses each class can use
local function set(...) local t = {} for i = 1, select("#", ...) do t[select(i, ...)] = true end return t end
local ARMOR = {
  WARLOCK = set(1), MAGE = set(1), PRIEST = set(1), ROGUE = set(1, 2), DRUID = set(1, 2),
  HUNTER = set(1, 2, 3), SHAMAN = set(1, 2, 3, 6), WARRIOR = set(1, 2, 3, 4, 6), PALADIN = set(1, 2, 3, 4, 6),
}
local AT_40 = { HUNTER = 3, SHAMAN = 3, WARRIOR = 4, PALADIN = 4 }
-- 0/1 axe, 2 bow, 3 gun, 4/5 mace, 6 polearm, 7/8 sword, 10 staff, 13 fist, 15 dagger, 16 thrown, 18 crossbow, 19 wand
local WEAPON = {
  WARLOCK = set(7, 10, 15, 19), MAGE = set(7, 10, 15, 19), PRIEST = set(4, 10, 15, 19),
  ROGUE = set(2, 3, 4, 7, 13, 15, 16, 18), DRUID = set(4, 5, 10, 13, 15),
  HUNTER = set(0, 1, 2, 3, 6, 7, 8, 10, 13, 15, 16, 18), SHAMAN = set(0, 1, 4, 5, 10, 13, 15),
  WARRIOR = set(0, 1, 2, 3, 4, 5, 6, 7, 8, 10, 13, 15, 16, 18), PALADIN = set(0, 1, 4, 5, 6, 7, 8),
}

local SLOTS = {
  INVTYPE_HEAD = { 1 }, INVTYPE_NECK = { 2 }, INVTYPE_SHOULDER = { 3 }, INVTYPE_CHEST = { 5 }, INVTYPE_ROBE = { 5 },
  INVTYPE_WAIST = { 6 }, INVTYPE_LEGS = { 7 }, INVTYPE_FEET = { 8 }, INVTYPE_WRIST = { 9 }, INVTYPE_HAND = { 10 },
  INVTYPE_FINGER = { 11, 12 }, INVTYPE_TRINKET = { 13, 14 }, INVTYPE_CLOAK = { 15 },
  INVTYPE_WEAPON = { 16 }, INVTYPE_2HWEAPON = { 16 }, INVTYPE_WEAPONMAINHAND = { 16 },
  INVTYPE_WEAPONOFFHAND = { 17 }, INVTYPE_SHIELD = { 17 }, INVTYPE_HOLDABLE = { 17 },
  INVTYPE_RANGED = { 18 }, INVTYPE_RANGEDRIGHT = { 18 }, INVTYPE_THROWN = { 18 },
}

local function playerClass()
  local _, class = UnitClass("player")
  return class
end

local function usable(class, level, equipLoc, classID, subID)
  if not SLOTS[equipLoc] then return false end
  if classID == 2 then return WEAPON[class] ~= nil and WEAPON[class][subID] == true end
  if classID ~= 4 then return false end
  if equipLoc == "INVTYPE_CLOAK" or subID == 0 then return true end -- cloaks, rings, off-hands
  if not (ARMOR[class] and ARMOR[class][subID]) then return false end
  return not (AT_40[class] == subID and level < 40)
end

local function statsOf(link)
  local get = (C_Item and C_Item.GetItemStats) or GetItemStats
  return get and link and get(link) or {}
end

local function score(stats, weights)
  local total = 0
  for key, v in pairs(stats or {}) do
    local stat = key == "ITEM_MOD_DAMAGE_PER_SECOND_SHORT" and "DPS" or key:match("^ITEM_MOD_(.-)_SHORT$") or key:match("^ITEM_MOD_(.+)$")
    total = total + v * (weights[stat] or 0)
  end
  return total
end

-- Where each dungeon item drops (first boss listed)
local drops
local function dropIndex()
  if drops then return drops end
  drops = {}
  for _, d in ipairs(FI.LootData and FI.LootData.dungeons or {}) do
    for _, boss in ipairs(d.bosses or {}) do
      for _, id in ipairs(boss[3]) do drops[id] = drops[id] or (boss[2] .. ", " .. d.name) end
    end
  end
  return drops
end

-- Item details, kept once seen: the game forgets them again with this many, and asking
-- for everything every second never finished. Saved, so the slow load happens only
-- once per game version.
local tries, askedAt = {}, {}
local BATCH, TRIES, WAIT = 250, 3, 2

local function cache()
  local build = select(2, GetBuildInfo()) .. " " .. GetLocale() -- (names are kept too)
  local c = FI.db.gearCache
  if not c or c.build ~= build then c = { build = build, items = {} }; FI.db.gearCache = c end
  return c.items
end

---@return table? details
---@return boolean? pending still worth waiting for
local function details(id, budget, info)
  local d = info[id]
  if d then return d end
  local n, now = tries[id] or 0, GetTime()
  local recent = askedAt[id] and now - askedAt[id] < WAIT
  if not recent and n < TRIES and budget.left > 0 then
    budget.left = budget.left - 1
    local name, link, quality, _, req, _, _, _, _, _, _, _, _, bind = FI.GetItemInfo(id) -- asks the server if needed
    if name then
      info[id] = { name = name, quality = quality, req = req or 0, bind = bind, stats = statsOf(link) }
      return info[id]
    end
    tries[id], askedAt[id] = n + 1, now
    return nil, true
  end
  return nil, recent or n < TRIES
end

-- Pawn's "% upgrade" (the number on item tooltips), asked once per list load since it
-- depends on what you're wearing. Pawn can only read items the game has in memory.
local pct, pawnTries, pawnAsked = {}, {}, {}

function G:HasPawn()
  return PawnIsReady and PawnIsReady() and PawnIsItemIDAnUpgrade and true or false
end

function G:Forget()
  pct, pawnTries, pawnAsked = {}, {}, {}
end

---@return number|false|nil upgrade  best of your Pawn scales; false: not an upgrade
---@return boolean? pending
local function pawnUpgrade(id, budget)
  if pct[id] ~= nil then return pct[id] end
  local n, now = pawnTries[id] or 0, GetTime()
  local recent = pawnAsked[id] and now - pawnAsked[id] < WAIT
  if not recent and n < TRIES and budget.left > 0 then
    budget.left = budget.left - 1
    if FI.GetItemInfo(id) then
      local ok, list = pcall(PawnIsItemIDAnUpgrade, id)
      local best = false
      for _, u in ipairs(ok and type(list) == "table" and list or {}) do
        if u.PercentUpgrade and (not best or u.PercentUpgrade > best) then best = u.PercentUpgrade end
      end
      pct[id] = best
      return best
    end
    pawnTries[id], pawnAsked[id] = n + 1, now
    return nil, true
  end
  return nil, recent or n < TRIES
end

-- when the price was last seen on the AH (yours or shared)
local function priceTime(id)
  local it = FI:Item(id)
  local t = it and math.max(it.seen or 0, it.imported or 0) or 0
  return t > 0 and t or nil
end

---Gear this character can wear: everything priced on the AH plus dungeon drops.
---@param ahead integer levels above yours to include
---@return table rows
---@return integer loading items still being waited for
---@return integer failed items the server never sent
function G:Rows(ahead)
  local class, level = playerClass(), UnitLevel("player")
  local weights = WEIGHTS[class] or CASTER
  local realm = FI:Realm()
  local ids = {}
  for id in pairs(realm.items) do ids[id] = true end
  local pack = FI.Pack and FI.Pack.Items and FI.Pack:Items(realm)
  for id in pairs(pack or {}) do ids[id] = true end
  local from = dropIndex()
  for id in pairs(from) do ids[id] = true end

  local worn = {}
  local function wornScore(slot)
    if not worn[slot] then worn[slot] = score(statsOf(GetInventoryItemLink("player", slot)), weights) end
    return worn[slot]
  end

  local rows, loading, failed, budget = {}, 0, 0, { left = BATCH }
  local info = cache()
  for id in pairs(ids) do
    local _, _, _, equipLoc, _, classID, subID = FI.GetItemInfoInstant(id)
    -- (nothing to show for one that's neither on the AH nor a dungeon drop: don't load it)
    if classID and usable(class, level + ahead, equipLoc, classID, subID) and (from[id] or FI:Price(id)) then
      local d, pending = details(id, budget, info)
      if not d then
        if pending then loading = loading + 1 else failed = failed + 1 end
      elseif d.req <= level + ahead then
        local name, quality, req, bind = d.name, d.quality, d.req, d.bind
        local price = bind ~= 1 and bind ~= 4 and FI:Price(id) or nil
        if price or from[id] then
          local s = score(d.stats, weights)
          local slots = SLOTS[equipLoc]
          local have = wornScore(slots[1])
          if slots[2] then have = math.min(have, wornScore(slots[2])) end
          local up, waiting
          if G:HasPawn() then up, waiting = pawnUpgrade(id, budget) end
          if waiting then loading = loading + 1 end
          if s > 0 or up then
            rows[#rows + 1] = { id = id, name = name, quality = quality, req = req, price = price,
              slot = _G[equipLoc] or "", piece = slots[1], from = from[id] or "Auction House", gain = s - have,
              pct = up or nil, priceT = price and priceTime(id) }
          end
        end
      end
    end
  end
  return rows, loading, failed
end

-- ---------------------------------------------------------------------------
-- Consumables, best first within each role. Classic's list: hand-ranked opinion.
-- { itemID, kind, what it does }
-- ---------------------------------------------------------------------------
G.ROLES = { "Caster DPS", "Healer", "Melee DPS", "Hunter", "Tank" }
G.CONSUMES = {
  ["Caster DPS"] = {
    { 13512, "Flask", "Spell damage, lasts through death" }, { 13454, "Elixir", "Spell damage" },
    { 9264, "Elixir", "Shadow damage" }, { 21546, "Elixir", "Fire damage" }, { 20749, "Weapon oil", "Spell damage and crit" },
    { 9155, "Elixir", "Spell damage (cheaper)" }, { 20750, "Weapon oil", "Spell damage" }, { 6373, "Elixir", "Fire damage (low level)" },
    { 13931, "Food", "Mana regen" }, { 18254, "Food", "Intellect" }, { 12662, "Rune", "Mana for health, own cooldown" },
    { 13444, "Potion", "Mana" }, { 13446, "Potion", "Healing" }, { 20746, "Weapon oil", "Spell damage (mid level)" },
    { 20744, "Weapon oil", "Spell damage (low level)" }, { 14530, "Bandage", "Healing out of mana" },
  },
  Healer = {
    { 13511, "Flask", "Maximum mana" }, { 20007, "Elixir", "Mana regen" }, { 20748, "Weapon oil", "Mana regen and healing" },
    { 13931, "Food", "Mana regen" }, { 13444, "Potion", "Mana" }, { 12662, "Rune", "Mana for health, own cooldown" },
    { 13446, "Potion", "Healing" }, { 14530, "Bandage", "Healing out of mana" },
  },
  ["Melee DPS"] = {
    { 13452, "Elixir", "Agility and crit" }, { 9206, "Elixir", "Strength" }, { 12820, "Buff", "Attack power" },
    { 18262, "Weapon stone", "Crit" }, { 12404, "Weapon stone", "Weapon damage" }, { 20452, "Food", "Strength" },
    { 13442, "Potion", "Rage" }, { 5634, "Potion", "Breaks and blocks stuns" }, { 13446, "Potion", "Healing" },
    { 14530, "Bandage", "Healing" },
  },
  Hunter = {
    { 13452, "Elixir", "Agility and crit" }, { 13928, "Food", "Agility" }, { 13931, "Food", "Mana regen" },
    { 20007, "Elixir", "Mana regen" }, { 13444, "Potion", "Mana" }, { 13446, "Potion", "Healing" }, { 14530, "Bandage", "Healing" },
  },
  Tank = {
    { 13510, "Flask", "Maximum health, lasts through death" }, { 13455, "Potion", "Armor" }, { 13445, "Elixir", "Armor" },
    { 3825, "Elixir", "Health" }, { 13452, "Elixir", "Agility and crit" }, { 9206, "Elixir", "Strength" },
    { 3387, "Potion", "Brief physical immunity" }, { 13446, "Potion", "Healing" }, { 14530, "Bandage", "Healing" },
  },
}

function G:DefaultRole()
  local class = playerClass()
  if class == "WARRIOR" or class == "ROGUE" or class == "PALADIN" then return "Melee DPS" end
  if class == "HUNTER" then return "Hunter" end
  if class == "PRIEST" or class == "DRUID" or class == "SHAMAN" then return "Healer" end
  return "Caster DPS"
end
