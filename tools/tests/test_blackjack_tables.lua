-- Blackjack: a solo hand survives a /reload, and the tables keep moving: someone who
-- sits down while betting's open plays this hand, the cards come as soon as everyone
-- has bet, and a player who's gone quiet gives the seat back.
local clock = 1000

-- --- solo: the hand is kept with your chips --------------------------------------
do
  local db = {}
  local fi = dofile("tools/tests/addon.lua")
  fi.db, fi.settings = db, {}
  fi.load("Casino")
  local CS = fi.Casino
  CS:Data().chips = 1000
  -- (deal until it's a hand still to play, not a blackjack)
  repeat
    if CS:Table().state == "play" then CS:Stand() end
    assert(CS:Deal(100))
  until CS:Table().state == "play"
  local cards = #CS:Hand().cards
  -- /reload: the addon loads again on the same saved variables
  local fi2 = dofile("tools/tests/addon.lua")
  fi2.db, fi2.settings = db, {}
  fi2.load("Casino")
  local CS2 = fi2.Casino
  assert(CS2:Table().state == "play", "the hand was lost on a reload")
  assert(#CS2:Hand().cards == cards and CS2:Table().bet == 100)
  local before = CS2:Chips()
  CS2:Stand()
  assert(CS2:Table().state == "done" and CS2:Chips() == before + (CS2:Table().paid or 0),
    "a hand finished after a reload didn't pay")
end

-- --- tables ----------------------------------------------------------------------
local players, tables = {}, {}
local function player(name)
  local fi, env = dofile("tools/tests/addon.lua")
  env.GetTime = function() return clock end
  env.UnitName = function() return name end
  fi.db, fi.settings = {}, {}
  fi.Number = tostring
  fi.load("Casino")
  fi.load("CasinoTable")
  fi.Casino:Data().chips = 100000
  players[name] = fi
  tables[name] = fi.CasinoTable.New(name, function(text)
    for other, t in pairs(tables) do if other ~= name then t:OnMessage(name, text) end end
  end, function() return clock end)
  return tables[name]
end
local function tick(secs)
  for _ = 1, secs * 10 do
    clock = clock + 0.1
    for _, t in pairs(tables) do t:Tick() end
  end
end

local host, ann = player("Hal"), player("Ann")
host:Host()
assert(host.phase == "betting")
tick(3)
-- Ann sits down while betting's open: she can bet in this very hand
ann:Join("Hal")
assert(ann:MySeat() and ann.phase == "betting", "a player who sat down mid-betting has to wait a hand: " .. ann.phase)
assert(ann.deadline - clock >= 5, "not enough time left to bet")
-- both bet: the cards come straight away, not when the clock runs out
assert(host:Bet(100) and ann:Bet(100))
tick(2)
assert(host.phase ~= "betting" and ann.phase ~= "betting", "everyone had bet and the deal still waited")
-- play it out (everyone stands when it's their turn)
for _ = 1, 200 do
  for _, t in pairs(tables) do if t.turn == t.me and t.phase == "play" then t:Move("stand") end end
  tick(0.5)
  if host.phase == "betting" then break end
end
assert(host.phase == "betting", "the hand never finished")

-- reactions: everyone at the table sees them; not too often; not from outside it
assert(ann:Emote(2), "couldn't react")
assert(host:Seat("Ann").emote and host:Seat("Ann").emote.n == 2, "the host didn't see Ann's reaction")
assert(not ann:Emote(3), "a second reaction straight away counted")
assert(host:Emote(1) and ann:Seat("Hal").emote.n == 1, "Ann didn't see the host's reaction")
host:OnMessage("Stranger", "EM:Hal:4")
assert(not host:Seat("Stranger"), "a stranger's reaction sat them down")
ann:OnMessage("Stranger", "EM:Hal:9")
assert(ann:Seat("Hal").emote.n == 1)

-- Bob sits down and then goes quiet: after a few hands his seat is freed
local bob = player("Bob")
bob:Join("Hal")
tick(1)
assert(host:Seat("Bob"))
local gone
bob.onGone = function(why) gone = why end
for _ = 1, 400 do
  if host.phase == "betting" and not host:MySeat().bet then host:Bet(10) end
  if ann.phase == "betting" and not ann:MySeat().bet then ann:Bet(10) end
  for _, t in pairs(tables) do if t.turn == t.me and t.phase == "play" then t:Move("stand") end end
  tick(1)
  if not host:Seat("Bob") then break end
end
assert(not host:Seat("Bob"), "a quiet player kept his seat")
assert(host:Seat("Ann"), "a player who bets every hand lost her seat")
assert(gone and bob.phase == "off", "Bob wasn't told his seat went")
print("ok")
