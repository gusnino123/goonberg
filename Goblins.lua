-- Goonberg Terminal: Goblin cards for the Flight Path Casino. 5,000 Goon Chips opens
-- a case with one of 20 goblins in six rarities. Each card is
-- the game's own 3D goblin model (UI/Goblins.lua draws them), saved with a mint ID.
-- Cards and chips are play items: no gold, nothing to buy with money.
--
-- The market (GM, below) runs player to player over the casino's channel, so everyone
-- with Goonberg on your realm and faction sees the same listings while they're online.
---@type string, GoonbergTerminal
local _, FI = ...
---@class GT.Goblins
local GB = {}
FI.Goblins = GB

GB.CASE_PRICE = 5000       -- Goon Chips (cases, the market and admin grants all use chips)
-- Admin characters (WoW stamps every addon message with the sender's real name, so
-- these can't be faked): they can give themselves and others Goon Chips for testing.
GB.ADMINS = { ["yoit bert"] = true }
GB.MAX_GRANT = 1000000
GB.SUPPLY = 10000          -- goblins that can ever be minted on a market: ruleset and faction (best known)

-- Rarities, commonest first: name, colour, chance in a case (out of 1000)
GB.RARITY = {
  { key = "basic",     name = "Basic",     color = { 0.62, 0.62, 0.62 }, odds = 550 },
  { key = "uncommon",  name = "Uncommon",  color = { 0.12, 1.00, 0.00 }, odds = 250 },
  { key = "rare",      name = "Rare",      color = { 0.00, 0.44, 0.87 }, odds = 130 },
  { key = "epic",      name = "Epic",      color = { 0.64, 0.21, 0.93 }, odds = 55 },
  { key = "legendary", name = "Legendary", color = { 1.00, 0.50, 0.00 }, odds = 13 },
  { key = "foil",      name = "Foil",      color = { 1.00, 0.84, 0.30 }, odds = 2 },
}

-- The 20 goblins: card name, rarity (1-6), the game's creature display ID for its model
-- (from the goblin NPC named after it, as the game ships them), and a camera zoom.
GB.CARDS = {
  { name = "Pick-Swing Peon",     r = 1, model = 7201,  from = "Venture Co. Miner" },
  { name = "Lumber Grunt",        r = 1, model = 7198,  from = "Venture Co. Lumberjack" },
  { name = "Dock Bruiser",        r = 1, model = 7102,  from = "Booty Bay Bruiser" },
  { name = "Wharf Muscle",        r = 1, model = 7059,  from = "Ratchet Bruiser" },
  { name = "Bait Hustler",        r = 1, model = 7097,  from = "Kilxx" },
  { name = "The Barkeep",         r = 1, model = 7180,  from = "Nixxrax Fillamug" },
  { name = "Grease Monkey",       r = 2, model = 7204,  from = "Venture Co. Tinkerer" },
  { name = "The Innkeeper",       r = 2, model = 7105,  from = "Innkeeper Skindle" },
  { name = "Potion Peddler",      r = 2, model = 7529,  from = "Kixxle" },
  { name = "Sandstorm Enforcer",  r = 2, model = 11375, from = "Gadgetzan Bruiser" },
  { name = "Firework Fanatic",    r = 2, model = 7181,  from = "Crazk Sparks" },
  { name = "The Foreman",         r = 3, model = 7196,  from = "Venture Co. Foreman" },
  { name = "Brewmistress",        r = 3, model = 10745, from = "Evie Whirlbrew" },
  { name = "Vault Keeper",        r = 3, model = 7160,  from = "Viznik Goldgrubber" },
  { name = "Shady Fixer",         r = 3, model = 7164,  from = "Krazek" },
  { name = "Master Tinker",       r = 4, model = 7340,  from = "Nixx Sprocketspring" },
  { name = "Harbor Boss",         r = 4, model = 7052,  from = "Gazlowe" },
  { name = "Desert Mayor",        r = 4, model = 7185,  from = "Marin Noggenfogger" },
  { name = "The Baron",           r = 5, model = 7167,  from = "Baron Revilgaz" },
  { name = "Merchant Supreme",    r = 6, model = 7133,  from = "Zixil" },
}
GB.byRarity = {}
for i, c in ipairs(GB.CARDS) do
  c.id = i
  GB.byRarity[c.r] = GB.byRarity[c.r] or {}
  table.insert(GB.byRarity[c.r], i)
end

-- ---------------------------------------------------------------------------
-- Your chips and collection (FI.db.casino: chips, goblins = { {m = mint, g = card, t = when} })
-- ---------------------------------------------------------------------------
local CS = FI.Casino
local function data()
  local d = CS:Data()
  d.points = d.points or 0
  d.goblins = d.goblins or {}
  d.minted = d.minted or 0
  return d
end
GB.Data = data

-- Everything is in Goon Chips, the casino's one currency. (0.58 had separate Goon
-- Points: any left over become chips, 10 each, the rate they were earned at.)
local function convertPoints()
  local d = data()
  if (d.points or 0) > 0 then
    d.chips = (d.chips or 0) + d.points * 10
    d.points = 0
  end
end
GB.ConvertPoints = convertPoints

function GB:Points()
  convertPoints()
  return CS:Chips()
end
function GB:AddPoints(n)
  if type(n) ~= "number" or n <= 0 then return end
  convertPoints()
  local d = data()
  d.chips = (d.chips or 0) + math.floor(n)
  if self.onPoints then self.onPoints() end
end
local function spend(n)
  convertPoints()
  local d = data()
  if (d.chips or 0) < n then return false end
  d.chips = d.chips - n
  if GB.onPoints then GB.onPoints() end
  return true
end
GB.Spend = function(_, n) return spend(n) end

local function me() return (UnitName and UnitName("player") or "Me"):gsub("%-.*", "") end

-- A mint ID: who minted it, their running count, and a random tag. Unique enough that
-- the market can tell any two cards apart.
local function newMint()
  local d = data()
  d.minted = d.minted + 1
  return ("%s-%d-%04x"):format(me(), d.minted, math.random(0, 65535))
end
-- (WoW Forever names can have two parts, "Lou Bert": a space is fine, the separators aren't)
GB.ValidMint = function(m)
  return type(m) == "string" and #m <= 48 and m:match("^[^%-:,=%s][^%-:,=]*%-%d+%-%x%x%x%x$") ~= nil
end

-- ---------------------------------------------------------------------------
-- The realm's supply. Each mint ID says who minted it and their running count, so the
-- realm's total is the sum of every minter's highest count. Games share what they know
-- on the casino channel; a count only ever goes up. It's the best known total, not a
-- guarantee: two players minting at once, or one who's never online with others, can
-- go a little over.
-- ---------------------------------------------------------------------------
local function supplyTable()
  local d = data()
  d.supply = d.supply or {}
  local key = FI.realmKey or "?"
  d.supply[key] = d.supply[key] or {}
  return d.supply[key]
end
GB.SupplyTable = supplyTable

local function parseMint(m)
  if not GB.ValidMint(m) then return nil end
  local who, n = m:match("^(.-)%-(%d+)%-%x+$")
  return who, tonumber(n)
end
GB.ParseMint = parseMint

---Note a minter's count (from a mint ID or another player's report). true if it rose.
function GB:NoteMinter(who, n)
  if type(who) ~= "string" or #who < 2 or #who > 30 or who:find("[:,=]") or who:match("^%s") or who:match("%s$") then return false end
  if type(n) ~= "number" or n < 1 or n > self.SUPPLY or n ~= math.floor(n) then return false end
  local t = supplyTable()
  if (t[who] or 0) >= n then return false end
  t[who] = n
  return true
end
function GB:NoteMint(m)
  local who, n = parseMint(m)
  if who then return self:NoteMinter(who, n) end
  return false
end

function GB:Supply()
  local total = 0
  for _, n in pairs(supplyTable()) do total = total + n end
  return total
end
function GB:SoldOut() return self:Supply() >= self.SUPPLY end

function GB.IsAdmin(name) return type(name) == "string" and GB.ADMINS[name:lower()] == true end
function GB:Me() return me() end

-- every grant is written down: who gave how many to whom, and when
local function logGrant(from, to, n)
  local d = data()
  d.adminLog = d.adminLog or {}
  table.insert(d.adminLog, { t = time(), from = from, to = to, n = n })
  if #d.adminLog > 200 then table.remove(d.adminLog, 1) end
end
GB.LogGrant = logGrant

function GB:Owned(mint)
  for i, c in ipairs(data().goblins) do if c.m == mint then return c, i end end
end

function GB:Add(card, mint, how)
  local d = data()
  if self:Owned(mint) then return nil end
  local c = { m = mint, g = card, t = time(), how = how }
  table.insert(d.goblins, c)
  return c
end

function GB:Remove(mint)
  local _, i = self:Owned(mint)
  if i then return table.remove(data().goblins, i) end
end

-- One draw: a rarity by the odds, then a goblin of that rarity
function GB.Roll()
  local r, roll = 1, math.random(1000)
  for i, t in ipairs(GB.RARITY) do
    roll = roll - t.odds
    if roll <= 0 then r = i; break end
  end
  local list = GB.byRarity[r]
  return list[math.random(#list)]
end

---Open a case: spends the chips, returns the card and its mint (nil if too few chips)
function GB:Open()
  if self:SoldOut() then return nil, "soldout" end
  if not spend(self.CASE_PRICE) then return nil end
  local card = GB.Roll()
  local mint = newMint()
  self:NoteMint(mint)
  local c = self:Add(card, mint, "case")
  local d = data()
  d.opened = (d.opened or 0) + 1
  return card, c
end

-- Your collection as a list for the window: sort = "rarity" | "newest" | "name"
function GB:Collection(sort)
  local list = {}
  for _, c in ipairs(data().goblins) do
    if GB.CARDS[c.g] then list[#list + 1] = c end
  end
  table.sort(list, function(a, b)
    local ca, cb = GB.CARDS[a.g], GB.CARDS[b.g]
    if sort == "name" then
      if ca.name ~= cb.name then return ca.name < cb.name end
    elseif sort == "newest" then
      if a.t ~= b.t then return a.t > b.t end
    else
      if ca.r ~= cb.r then return ca.r > cb.r end
      if ca.id ~= cb.id then return ca.id < cb.id end
    end
    return a.m < b.m
  end)
  return list
end

-- How many of the 20 you have (at least one of)
function GB:Collected()
  local seen, n = {}, 0
  for _, c in ipairs(data().goblins) do
    if GB.CARDS[c.g] and not seen[c.g] then seen[c.g] = true; n = n + 1 end
  end
  return n, #GB.CARDS
end

-- ---------------------------------------------------------------------------
-- The market: listings travel on the casino channel. A table object (New) so several
-- can be tested against each other.
--   LQ                         who's selling? (sellers answer with their listings)
--   LS:<mint>:<card>:<price>   for sale
--   LC:<mint>                  no longer for sale
--   BY:<mint>:<price>:<nonce>  I'll buy it (the buyer's chips are held meanwhile)
--   SD:<mint>:<buyer>:<nonce>  sold to them (the seller hands it over)
-- A card changes hands only when its seller's game says so; the buyer pays only then.
-- ---------------------------------------------------------------------------
---@class GT.GoblinMarket
local GM = {}
GM.__index = GM
GB.Market = GM

GM.MAX_PRICE = 1000000
GM.MAX_LISTINGS = 20       -- per seller
GM.HOLD_SECS = 20          -- a buy not answered by then gives the chips back
GM.SPAM = 40               -- messages from one player in 10 seconds

local function short(n) return (tostring(n or ""):gsub("%-[^%-]*$", "")) end
local function validName(n)
  return type(n) == "string" and #n >= 2 and #n <= 30 and not n:find("[:,=]") and not n:match("^%s") and not n:match("%s$")
end
local function validPrice(p) return type(p) == "number" and p >= 1 and p <= GM.MAX_PRICE and p == math.floor(p) end

function GM.New(myName, send, clock)
  local m = setmetatable({}, GM)
  m.me, m.send, m.clock = short(myName), send, clock or GetTime
  m.listings = {}  -- others': [mint] = { mint, card, price, seller, seen }
  m.holds = {}     -- my pending buys: [nonce] = { mint, price, seller, card, at }
  m.counts = {}
  return m
end

function GM:Now() return self.clock() end
local function changed(self, note) if self.onChange then self.onChange(note) end end

-- my own listings live in the saved data, so they come back after a reload
local function myListings()
  local d = data()
  d.listed = d.listed or {}
  return d.listed
end
GM.Mine = function() return myListings() end

-- what we know of the realm's minters, in messages that fit: MK:name=count,name=count
local function supplyMessages()
  local out, cur = {}, "MK:"
  local list = {}
  for who, n in pairs(supplyTable()) do list[#list + 1] = who .. "=" .. n end
  table.sort(list)
  for _, e in ipairs(list) do
    if #cur + #e + 1 > 240 then out[#out + 1] = cur; cur = "MK:" end
    cur = cur == "MK:" and (cur .. e) or (cur .. "," .. e)
  end
  if cur ~= "MK:" then out[#out + 1] = cur end
  return out
end
GM.SupplyMessages = supplyMessages

function GM:Open()
  self.open = true
  self.send("LQ")
  self.send("MQ")
  -- (and our own count, in case nobody answers)
  local d = data()
  if d.minted > 0 then self.send(("MK:%s=%d"):format(me(), d.minted)) end
  for mint, price in pairs(myListings()) do
    local c = GB:Owned(mint)
    if c then self.send(("LS:%s:%d:%d"):format(mint, c.g, price)) else myListings()[mint] = nil end
  end
end

function GM:Close()
  self.open = false
  -- holds still waiting: chips back
  for nonce, h in pairs(self.holds) do GB:AddPoints(h.price); self.holds[nonce] = nil end
end

---List one of your goblins. false, why when it can't be.
function GM:List(mint, price)
  local c = GB:Owned(mint)
  if not c then return false, "You don't own that goblin." end
  if not validPrice(price) then return false, "Price must be 1 to 1,000,000 chips." end
  local n = 0
  for _ in pairs(myListings()) do n = n + 1 end
  if n >= GM.MAX_LISTINGS and not myListings()[mint] then return false, "You can list up to 20 goblins at once." end
  myListings()[mint] = price
  self.send(("LS:%s:%d:%d"):format(mint, c.g, price))
  changed(self)
  return true
end

function GM:Unlist(mint)
  if not myListings()[mint] then return end
  myListings()[mint] = nil
  self.send("LC:" .. mint)
  changed(self)
end

---Buy a listing. The chips are held until the seller's game confirms.
function GM:Buy(mint)
  local l = self.listings[mint]
  if not l then return false, "That listing is gone." end
  if l.seller == self.me then return false, "That's your own." end
  if GB:Owned(mint) then return false, "You already own it." end
  for _, h in pairs(self.holds) do if h.mint == mint then return false, "Already buying it..." end end
  if not GB:Spend(l.price) then return false, "Not enough Goon Chips." end
  local nonce = ("%06x"):format(math.random(0, 16777215))
  self.holds[nonce] = { mint = mint, price = l.price, seller = l.seller, card = l.card, at = self:Now() }
  self.send(("BY:%s:%d:%s"):format(mint, l.price, nonce))
  changed(self)
  return true
end

function GM:Tick()
  local now = self:Now()
  if self.answerAt and now >= self.answerAt then
    local skip = self.answered
    self.answerAt, self.answered = nil, nil
    if not skip then
      local msgs = supplyMessages()
      for i = 1, math.min(#msgs, 8) do self.send(msgs[i]) end
    end
  end
  for nonce, h in pairs(self.holds) do
    if now - h.at > GM.HOLD_SECS then
      self.holds[nonce] = nil
      GB:AddPoints(h.price)
      changed(self, "No answer from " .. h.seller .. ": your chips came back.")
    end
  end
  -- listings from sellers not heard from in 30 minutes are dropped (they've gone)
  for mint, l in pairs(self.listings) do
    if now - l.seen > 1800 then self.listings[mint] = nil end
  end
end

function GM:OnMessage(from, text)
  from = short(from)
  if from == self.me or not validName(from) or type(text) ~= "string" or #text > 200 then return end
  local now = self:Now()
  local c = self.counts[from]
  if not c or now - c.t > 10 then c = { t = now, n = 0 }; self.counts[from] = c end
  c.n = c.n + 1
  if c.n > GM.SPAM then return end
  local kind, rest = text:match("^(%u%u):?(.*)$")
  if not kind then return end
  local f = {}
  for part in (rest .. ":"):gmatch("([^:]*):") do f[#f + 1] = part end

  if kind == "GP" then
    -- Goon Chips from an admin: GP:<player>:<amount>:<nonce>
    local to, n, nonce = f[1], tonumber(f[2]), f[3]
    if not GB.IsAdmin(from) or not to or to:lower() ~= self.me:lower() then return end
    if not n or n < 1 or n > GB.MAX_GRANT or n ~= math.floor(n) or not nonce or #nonce > 8 then return end
    self.grants = self.grants or {}
    if self.grants[nonce] then return end
    self.grants[nonce] = true
    GB:AddPoints(n)
    logGrant(from, self.me, n)
    FI:Print("%s (Goonberg admin) gave you %s Goon Chips for testing.", from, FI.Number(n))
    changed(self)
    return
  elseif kind == "MQ" then
    -- someone asks what the realm has minted: one answer is enough, so wait a moment
    -- and skip it if another player answers first
    if not self.open then return end
    self.answerAt = now + 0.5 + math.random() * 2.5
    self.answered = false
    return
  elseif kind == "MK" then
    if self.answerAt then self.answered = true end
    local rose = false
    local n = 0
    for who, cnt in (rest or ""):gmatch("([^,=]+)=(%d+)") do
      n = n + 1
      if n > 40 then break end
      if GB:NoteMinter(who, tonumber(cnt)) then rose = true end
    end
    if rose then changed(self) end
    return
  elseif kind == "LQ" then
    if not self.open then return end
    for mint, price in pairs(myListings()) do
      local own = GB:Owned(mint)
      if own then self.send(("LS:%s:%d:%d"):format(mint, own.g, price)) end
    end
  elseif kind == "LS" then
    local mint, card, price = f[1], tonumber(f[2]), tonumber(f[3])
    if not GB.ValidMint(mint) or not card or not GB.CARDS[card] or not validPrice(price) then return end
    local n = 0
    for _, l in pairs(self.listings) do if l.seller == from then n = n + 1 end end
    local l = self.listings[mint]
    if l and l.seller ~= from then return end -- (someone else claiming a listed card)
    if not l and n >= GM.MAX_LISTINGS then return end
    self.listings[mint] = { mint = mint, card = card, price = price, seller = from, seen = now }
    GB:NoteMint(mint)
    changed(self)
  elseif kind == "LC" then
    local l = self.listings[f[1]]
    if l and l.seller == from then self.listings[f[1]] = nil; changed(self) end
  elseif kind == "BY" then
    -- someone buying one of mine
    local mint, price, nonce = f[1], tonumber(f[2]), f[3]
    local asked = myListings()[mint]
    if not asked or price ~= asked or not nonce or not nonce:match("^%x+$") or #nonce > 8 then return end
    local card = GB:Owned(mint)
    if not card then myListings()[mint] = nil; return end
    -- first buyer wins: the card leaves, the chips come in
    myListings()[mint] = nil
    GB:Remove(mint)
    GB:AddPoints(price)
    self.send(("SD:%s:%s:%s"):format(mint, from, nonce))
    local d = data()
    d.sold = (d.sold or 0) + 1
    changed(self, ("Sold %s to %s for %s chips."):format(GB.CARDS[card.g].name, from, FI.Number(price)))
  elseif kind == "SD" then
    local mint, buyer, nonce = f[1], f[2], f[3]
    local l = self.listings[mint]
    if l and l.seller == from then self.listings[mint] = nil end
    if buyer == self.me and nonce then
      local h = self.holds[nonce]
      if h and h.mint == mint and h.seller == from then
        self.holds[nonce] = nil
        GB:Add(h.card, mint, "bought")
        changed(self, ("Bought %s from %s!"):format(GB.CARDS[h.card].name, from))
        if self.onBought then self.onBought(h.card) end
        return
      end
    end
    changed(self)
  end
end

---Admin: send Goon Chips to a player on the channel. false, why if not allowed.
function GM:Grant(to, n)
  if not GB.IsAdmin(self.me) then return false, "You're not a Goonberg admin." end
  if not validName(to) then return false, "Who? Usage: /goon admin give <player name> <chips>" end
  if not n or n < 1 or n > GB.MAX_GRANT or n ~= math.floor(n) then return false, "Chips must be 1 to 1,000,000." end
  self.send(("GP:%s:%d:%06x"):format(to, n, math.random(0, 16777215)))
  logGrant(self.me, to, n)
  return true
end

-- Listings to show: { mint, card, price, seller }, sorted
function GM:List_(sort)
  local out = {}
  for _, l in pairs(self.listings) do out[#out + 1] = l end
  table.sort(out, function(a, b)
    if sort == "price" then
      if a.price ~= b.price then return a.price < b.price end
    else
      local ra, rb = GB.CARDS[a.card].r, GB.CARDS[b.card].r
      if ra ~= rb then return ra > rb end
      if a.price ~= b.price then return a.price < b.price end
    end
    return a.mint < b.mint
  end)
  return out
end
