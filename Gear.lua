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

-- Where each dungeon item drops (first boss listed, else the dungeon's trash)
local drops
local function dropIndex()
  if drops then return drops end
  drops = {}
  for _, d in ipairs(FI.LootData and FI.LootData.dungeons or {}) do
    for _, boss in ipairs(d.bosses or {}) do
      for _, id in ipairs(boss[3]) do drops[id] = drops[id] or (boss[2] .. ", " .. d.name) end
    end
  end
  for _, d in ipairs(FI.LootData and FI.LootData.dungeons or {}) do
    for _, id in ipairs(d.trash and d.trash[1] or {}) do drops[id] = drops[id] or ("Trash, " .. d.name) end
  end
  return drops
end

-- ---------------------------------------------------------------------------
-- The list is built in the background, a few milliseconds a frame (FI:WorkUntil), and
-- each item is worked out once. Items the game doesn't have in memory are asked for a
-- batch at a time and tried again a moment later, a few times at most.
-- ---------------------------------------------------------------------------
local BATCH, TRIES, PAUSE = 250, 3, 1

-- Names, levels and stats, saved: asking the server for thousands of items is slow, so
-- that happens once per game version (and language: names are in it).
local function cache()
  local build = select(2, GetBuildInfo()) .. " " .. GetLocale()
  local c = FI.db.gearCache
  if not c or c.build ~= build then c = { build = build, items = {} }; FI.db.gearCache = c end
  return c.items
end

function G:HasPawn()
  return PawnIsReady and PawnIsReady() and PawnIsItemIDAnUpgrade and true or false
end

-- Pawn's "% upgrade" (the number on item tooltips): the best of your scales
local function pawnUpgrade(id)
  local ok, list = pcall(PawnIsItemIDAnUpgrade, id)
  local best
  for _, u in ipairs(ok and type(list) == "table" and list or {}) do
    if u.PercentUpgrade and (not best or u.PercentUpgrade > best) then best = u.PercentUpgrade end
  end
  return best
end

local function checkpoint(job)
  if debugprofilestop() >= job.stopAt then coroutine.yield() end
end

local function build(job)
  local class, level = playerClass(), UnitLevel("player")
  local maxLevel = level + job.ahead
  local weights = WEIGHTS[class] or CASTER
  local realm, info, from = FI:Realm(), cache(), dropIndex()
  local pawn = G:HasPawn()

  -- what could be listed: gear you can wear that's priced on the AH or drops somewhere
  local queue, seen = {}, {}
  local function consider(ids)
    for id in pairs(ids or {}) do
      checkpoint(job)
      if not seen[id] then
        seen[id] = true
        local _, _, _, equipLoc, _, classID, subID = FI.GetItemInfoInstant(id)
        if classID and usable(class, maxLevel, equipLoc, classID, subID) then
          local price, t = FI:PriceAt(id)
          if price or from[id] then queue[#queue + 1] = { id = id, equipLoc = equipLoc, price = price, priceT = t } end
        end
      end
    end
  end
  consider(realm.items)
  consider(FI.Pack and FI.Pack.Items and FI.Pack:Items(realm))
  consider(from)

  local worn = {}
  local function wornScore(slot)
    if not worn[slot] then worn[slot] = score(statsOf(GetInventoryItemLink("player", slot)), weights) end
    return worn[slot]
  end

  local rows, failed = {}, 0
  local function add(item, d)
    local price = d.bind ~= 1 and d.bind ~= 4 and item.price or nil
    if not price and not from[item.id] then return end
    local s = score(d.stats, weights)
    local up = pawn and pawnUpgrade(item.id) or nil
    if s <= 0 and not up then return end
    local slots = SLOTS[item.equipLoc]
    local have = wornScore(slots[1])
    if slots[2] then have = math.min(have, wornScore(slots[2])) end
    rows[#rows + 1] = { id = item.id, name = d.name, quality = d.quality, req = d.req, price = price,
      priceT = price and item.priceT, slot = _G[item.equipLoc] or "", piece = slots[1],
      from = from[item.id] or "Auction House", gain = s - have, pct = up }
  end

  while #queue > 0 do
    local waiting, asks = {}, 0
    for _, item in ipairs(queue) do
      checkpoint(job)
      local d = info[item.id]
      -- nothing to load: too high for now, or the saved details are all it takes
      if d and (d.req > maxLevel or not pawn) then
        if d.req <= maxLevel then add(item, d) end
      elseif asks >= BATCH then waiting[#waiting + 1] = item
      else
        -- (Pawn can only read an item the game has in memory, saved details or not)
        local name, link, quality, _, req, _, _, _, _, _, _, _, _, bind = FI.GetItemInfo(item.id)
        if name then
          if not d then
            d = { name = name, quality = quality, req = req or 0, bind = bind, stats = statsOf(link) }
            info[item.id] = d
          end
          if d.req <= maxLevel then add(item, d) end
        else
          asks = asks + 1
          item.tries = (item.tries or 0) + 1
          if item.tries < TRIES then waiting[#waiting + 1] = item
          elseif d then add(item, d)
          else failed = failed + 1 end
        end
      end
    end
    queue = waiting
    if #queue > 0 then
      job.progress(#queue)
      local resume = GetTime() + PAUSE
      repeat coroutine.yield() until GetTime() >= resume
    end
  end
  job.done(rows, failed)
end

local worker = CreateFrame("Frame")
worker:Hide()
G.worker = worker
worker:SetScript("OnUpdate", function(frame)
  local job = G.job
  if not job then frame:Hide() return end
  job.stopAt = FI:WorkUntil(3)
  local ok, err = coroutine.resume(job.thread, job)
  if not ok or coroutine.status(job.thread) == "dead" then
    if G.job == job then G.job = nil; frame:Hide() end
    if not ok then error(err) end
  end
end)

---Gear you can wear, priced on the AH or dropped in a dungeon. A new call replaces
---one still running.
---@param ahead integer levels above yours to include
---@param progress fun(left: integer)
---@param done fun(rows: table, failed: integer)
function G:Load(ahead, progress, done)
  self.job = { ahead = ahead, progress = progress, done = done, stopAt = 0, thread = coroutine.create(build) }
  worker:Show()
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
