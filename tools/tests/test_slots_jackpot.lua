-- The Goon Jackpot is one pot for everyone on the casino channel: shares add up, a win
-- starts a new pot for all, and one player's made-up numbers can't inflate it.
local now = 100000
local function player(name)
  local fi, env = dofile("tools/tests/addon.lua")
  env.UnitName = function() return name end
  env.time = function() return now end
  function fi:ItemIcon() return 1 end
  fi.db, fi.settings, fi.realmKey = {}, {}, "US Normal - Horde"
  fi.load("Casino")
  fi.load("Slots")
  fi.Casino:Data().chips = 1e9
  return fi
end
local A, B, C = player("Ann"), player("Bob"), player("Cy")
-- the channel: everything anyone sends reaches the others
local nets = {}
local clock = 0
for name, fi in pairs({ Ann = A, Bob = B, Cy = C }) do
  nets[name] = fi.Slots.Net.New(name, function(text)
    for other, n in pairs(nets) do if other ~= name then n:OnMessage(name, text) end end
  end, function() return clock end, function() return now end)
end
local function tick(secs)
  for _ = 1, secs * 2 do
    clock = clock + 0.5
    for _, n in pairs(nets) do n:Tick() end
  end
end
for _, n in pairs(nets) do n:Open() end
tick(5)
local seed = A.Slots.JACKPOT_SEED
assert(A.Slots:Pot() == seed and B.Slots:Pot() == seed)

-- Ann and Bob play: everyone's pot shows both
now = now + 3600
for _ = 1, 100 do A.Slots:Spin(500) end   -- 100 x 5 chips
for _ = 1, 40 do B.Slots:Spin(100) end    -- 40 x 1 chip
tick(20)
local want = seed + 500 + 40
for name, fi in pairs({ Ann = A, Bob = B, Cy = C }) do
  assert(fi.Slots:Pot() == want, name .. " sees " .. fi.Slots:Pot() .. ", not " .. want)
end

-- a made-up share: capped by what bets could have added; reports about others need two
nets.Cy.send("JC:0::99999999")
assert(A.Slots:Pot() <= want + A.Slots.FIRST_SHARE, "a made-up share went over the cap: " .. A.Slots:Pot())
-- and from then on it can only grow as fast as bets could
local capped = A.Slots:Pot()
nets.Cy.send("JC:0::99999999")
assert(A.Slots:Pot() - capped < 50, "a share grew faster than bets could add")
-- ...however often it's said: a minute of it adds no more than a minute of bets
for _ = 1, 60 do clock = clock + 1; now = now + 1; nets.Cy.send("JC:0::99999999") end
assert(A.Slots:Pot() - capped <= A.Slots.MAX_SHARE_RATE * 61, "repeating a made-up share kept adding: " .. (A.Slots:Pot() - capped))
-- one player naming a pot nobody won doesn't empty it for everyone
local pot = A.Slots:Pot()
nets.Cy.send(("JC:%d:zzz:0"):format(now))
assert(A.Slots:Pot() == pot, "one player's word started a new pot")
-- nor does a won-pot time that isn't a whole second
nets.Cy.send(("JW:%s:0"):format(now + 0.5))
assert(A.Slots:Pot() == pot and A.Slots.Jackpot().t == 0, "a fractional pot time was taken")
local before = A.Slots:Pot()
nets.Ann:OnMessage("Liar", "JS:0::Ghost=5000")
assert(A.Slots:Pot() == before, "one player's report about another counted")

-- Bob hits it: everyone moves to a new pot
B.Slots.onWon = function(t, chips) nets.Bob:Won(t, chips) end
local won
nets.Ann.onWon = function(who, chips) won = { who, chips } end
local r = B.Slots:Spin(100, nil, "jackpot")
assert(r.base.jackpot and r.base.jackpot >= want, "Bob's jackpot paid " .. tostring(r.base.jackpot))
assert(won and won[1] == "Bob", "Ann didn't hear Bob's win")
assert(A.Slots:Pot() == seed and C.Slots:Pot() == seed and B.Slots:Pot() == seed, ("the pot didn't start over: %s %s %s"):format(A.Slots:Pot(), B.Slots:Pot(), C.Slots:Pot()))

-- someone who missed the win catches up from anyone's next message
local D = player("Dee")
D.Slots.Jackpot().own.Dee = 900 -- (shares from the old pot)
D.Slots.Jackpot().t = 5
nets.Dee = D.Slots.Net.New("Dee", function(text)
  for other, n in pairs(nets) do if other ~= "Dee" then n:OnMessage("Dee", text) end end
end, function() return clock end, function() return now end)
local newPot = ("JC:%d:%s:0"):format(A.Slots.Jackpot().t, A.Slots.Jackpot().w)
nets.Dee:OnMessage("Ann", newPot)
assert(D.Slots:Pot() == seed + 900, "one player's word moved Dee to a new pot")
nets.Dee:OnMessage("Cy", newPot)
assert(D.Slots:Pot() == seed, "a player on an old pot didn't move to the new one")

-- made-up names (one reporter each) don't fill the places real players need
local E = player("Eve")
local ne = E.Slots.Net.New("Eve", function() end, function() return clock end, function() return now end)
for k = 1, 400 do
  ne:OnMessage("Liar", ("JS:%d:%s:Fake%d=10"):format(E.Slots.Jackpot().t, E.Slots.Jackpot().w, k))
  clock = clock + 1 -- (under the spam limit)
end
ne:OnMessage("Real", ("JC:%d:%s:7"):format(E.Slots.Jackpot().t, E.Slots.Jackpot().w))
assert(E.Slots:Shares().Real == 7, "made-up names kept a real player out")
print("ok")
