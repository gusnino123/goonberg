-- The casino channel is open to anyone: one player's made-up messages mustn't close the
-- goblin cases, lose a card mid-trade, or set what another player wins at blackjack.
local fi, env = dofile("tools/tests/addon.lua")
local clock = 1000
env.GetTime = function() return clock end
env.UnitName = function() return "Me" end
fi.db, fi.settings, fi.realmKey = {}, {}, "US Normal - Horde"
fi.load("Casino")
fi.load("Goblins")
fi.load("CasinoTable")
local CS, GB, TB = fi.Casino, fi.Goblins, fi.CasinoTable
CS:Data().chips = 100000

-- --- supply -------------------------------------------------------------------
local sent = {}
local m = GB.Market.New("Me", function(t) sent[#sent + 1] = t end, function() return clock end)
m:Open()
m:OnMessage("Faker", "MK:Ghost=10000,Ghost2=9999")
assert(GB:Supply() == 0, "one player's report about others counted: " .. GB:Supply())
assert(not GB:SoldOut())
m:OnMessage("Faker", "MK:Faker=10000")
assert(GB:Supply() == GB.MINT_FIRST, "a minter's own word is capped: " .. GB:Supply())
m:OnMessage("Faker", "MK:Faker=10000")
assert(GB:Supply() <= GB.MINT_FIRST + 1, "a minter's count grew faster than cases open")
assert(not GB:SoldOut(), "one player closed the cases")
m:OnMessage("Mal X", "MK:Mal X=50")
assert(not GB:Counts()["Mal X"], "a name with a space was taken")
-- (fresh table for the rest)
fi.db.casino.supply, fi.db.casino.heard = nil, nil
m:OnMessage("Alice", "MK:Bob=12")
assert(GB:Supply() == 0)
m:OnMessage("Carol", "MK:Bob=10")
assert(GB:Supply() == 10, "two reports agree on the lower count: " .. GB:Supply())
-- a listing of someone else's mint is only a report
m:OnMessage("Seller", "LS:Dave-500-abcd:1:100")
assert(GB:Counts()["Dave"] == nil, "a seller's listing set another player's count")

-- 0.64's mixed table starts over: an old count takes two reports again
fi.db.casino.supply = { ["US Normal - Horde"] = { Old = 40 } }
fi.db.casino.heard, fi.db.casino.supplyV = nil, nil
assert(GB:Supply() == 0)
m:OnMessage("Erin", "MK:Old=40")
assert(GB:Supply() == 0, "one report confirmed an old count")
m:OnMessage("Fay", "MK:Old=40")
assert(GB:Supply() == 40, "two reports didn't confirm an old count")

-- --- the mint count is this character's own ------------------------------------
fi.db.casino.minted = 77 -- (alts' mints, before)
local card, c = GB:Open()
assert(card and c.m:match("^Me%-1%-"), "mint count should start from this character's own: " .. tostring(c and c.m))

-- --- a seller's late answer still hands the card over ---------------------------
local chips = CS:Chips()
m.listings["Sel-3-0001"] = { mint = "Sel-3-0001", card = 2, price = 500, seller = "Sel", seen = clock }
assert(m:Buy("Sel-3-0001"))
assert(CS:Chips() == chips - 500 and m:Pending())
local by = sent[#sent]
local nonce = by:match("^BY:[^:]+:%d+:(%x+)$")
clock = clock + 30
m:Tick()
assert(not m:Pending() and CS:Chips() == chips, "chips came back after the wait")
m:OnMessage("Sel", ("SD:Sel-3-0001:Me:%s"):format(nonce))
assert(GB:Owned("Sel-3-0001"), "the card the seller handed over was lost")
assert(CS:Chips() == chips - 500, "a late card must be paid for")

-- --- blackjack: your bet is yours, a bust stays lost ----------------------------
local hostSent = {}
local t = TB.New("Me", function(x) hostSent[#hostSent + 1] = x end, function() return clock end)
t:Join("Host")
t:OnMessage("Host", "AD:betting:Host,Me")
t:OnMessage("Host", "ST:Host,Me")
t:OnMessage("Host", "BT:1:15:Host,Me:s1")
local before = CS:Chips()
assert(t:Bet(100), "couldn't bet")
t:OnMessage("Host", "BS:1:Me:100000")
assert(t:MySeat().bet == 100, "the host set your bet to " .. tostring(t:MySeat().bet))
-- dealt 10+6, hit a 9: bust. Then the host goes away.
t:OnMessage("Host", "DL:1:ah:Me=a" .. "h6s")
t:OnMessage("Host", "CD:1:Me:9c")
assert(t.phase == "play")
t:OnMessage("Host", "CL")
assert(CS:Chips() == before - 100, "a bust bet came back when the host left: " .. (CS:Chips() - before))
print("ok")
