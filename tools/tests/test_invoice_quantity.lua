local fi, env = dofile("tools/tests/addon.lua")
local realm, inbox = {}, {}
env.UnitName = function() return "Tester" end
env.time = function() return 20000 * 86400 end
env.GetInboxNumItems = function() return #inbox end
env.GetInboxHeaderInfo = function() return nil, nil, nil, "Auction won: Ore", nil, nil, 29 end
env.GetInboxInvoiceInfo = function(i)
  return "buyer", "Ore", "Seller", 20000, nil, 0, 0, nil, nil, nil, tonumber(inbox[i])
end
fi.Realm = function() return realm end
fi.load("Ledger")
local ledger = fi.Ledger
local function read(qtys, units, cost)
  inbox = qtys
  ledger:ReadInbox()
  local s = ledger:Summary(0)
  assert(s.holdingUnits == units, ("expected %d held, got %d"):format(units, s.holdingUnits))
  assert(s.holding == cost, "invoice cost counted more than once")
end
read({"?"}, 1, 20000)
read({20}, 20, 20000)
read({20}, 20, 20000)
-- A previously read mail may temporarily lose its attachment details.
read({"?"}, 20, 20000)
-- Separate identical mails and mixed quantities still count individually.
read({20,20,1,"?"}, 42, 80000)
read({1,20,20,5}, 46, 80000)
read({1,20,20,5}, 46, 80000)
read({20}, 46, 80000)
assert(#ledger:Data().entries == 4)
-- Upgrade a provisional entry saved by the previous release.
local t = env.time() - 86400
realm.ledger.Tester = {seen={["buyer|Ore|20000|0|1"]={{t=t,n=1}}},
  entries={{t=t,k="buy",i="Ore",q=1,g=20000,f=0,v=2,qGuess=true}}}
read({20}, 20, 20000)
assert(not ledger:Data().entries[1].qGuess)

-- The mailbox also supplies the P&L inventory check, including an empty inbox
-- once the game has had time to load it.
env.GetInboxItem = function()
  if #inbox > 0 then return "Ore", 2770, nil, 20 end
end
env.ATTACHMENTS_MAX_RECEIVE = 1
read({20}, 20, 20000)
assert(ledger:Data().mailbox.items.Ore == 20)
ledger.mailShownAt = env.time()
read({}, 20, 20000)
assert(ledger:Data().mailbox.items.Ore == 20)
ledger.mailShownAt = env.time() - 3
read({}, 20, 20000)
assert(ledger:Data().mailbox.complete and next(ledger:Data().mailbox.items) == nil)
