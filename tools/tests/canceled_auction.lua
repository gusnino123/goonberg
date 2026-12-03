-- Run from the repository root with luajit tools/tests/canceled_auction.lua.
local events, hooks = {}, {}
local realm = { bank = { Tester = { items = {} } } }
local now, bagCount, inbox, total = 100, 0, {}, 0
local item, id, gold = "Copper Ore", 2770, 10000
local fi = { db = {}, settings = {} }
function fi:Market() return realm end
function fi:Realm() return realm end
function fi:ItemName() return item end
function fi.LastBag() return 0 end
function fi:Debounce() end
function fi:On(event, fn)
  events[event] = events[event] or {}
  table.insert(events[event], fn)
end
function fi:Fire(event, ...)
  for _, fn in ipairs(events[event] or {}) do fn(event, ...) end
end

-- luacheck: push ignore 111 121 122
UnitName = function() return "Tester" end
time = function() return now end
C_Container = {
  GetContainerNumSlots = function() return 1 end,
  GetContainerItemInfo = function()
    if bagCount > 0 then return { itemID = id, stackCount = bagCount } end
  end,
}
GetInboxNumItems = function() return #inbox, total end
GetInboxInvoiceInfo = function() end
GetInboxHeaderInfo = function(i) return nil, nil, nil, inbox[i] end
GetInboxItem = function(_, slot)
  if slot == 1 then return item, id, nil, 4 end
end
AUCTION_REMOVED_MAIL_SUBJECT = "Cancelled auction of %s"
CancelAuction = function() end
GetAuctionItemInfo = function()
  return item, nil, 4, nil, nil, nil, nil, nil, nil, 100 * gold, nil, nil, nil, nil, nil, 0, id
end
C_AuctionHouse = { CancelAuction = function() end }
hooksecurefunc = function(target, name, fn)
  hooks[target] = fn or name
end
-- luacheck: pop

assert(loadfile("Ledger.lua"))("GT", fi)
assert(loadfile("Auctions.lua"))("GT", fi)
local ledger, auctions = fi.Ledger, fi.Auctions
local d, a = ledger:Data(), auctions:Data()
local function listing(aid, dep)
  return { aid = aid, n = item, id = id, m = "home", q = 4, buy = 100 * gold, dep = dep }
end

d.entries = { { t = now, k = "buy", i = item, q = 4, g = 40 * gold, f = 0 } }
ledger:SnapshotMail(true)
a.lists.home = { listing(12, gold) }
local function checkHoldings(fees)
  assert(ledger:Reconcile() == 0, "reconciliation wrote off the stack")
  local s = ledger:Summary(0)
  assert(s.holding == 40 * gold and s.open[item] == 4, "40g cost basis lost")
  assert(s.written == 0 and s.spent == 0 and s.sales == 0, "unexpected disposal")
  assert(s.fees == fees and s.total == -fees, "incorrect cancellation expense")
end

checkHoldings(0)
now = 200
fi:Fire("AUCTION_CANCELED", 12)
checkHoldings(gold)
auctions:Update("home", { listing(12, gold) }) -- stale owner list
fi:Fire("AUCTION_CANCELED", 12)
assert(#a.lists.home == 0 and #a.incoming == 1)
assert(a.incoming[1].q == 4 and not a.incoming[1].net)
checkHoldings(gold)
assert(ledger:Summary(now + 1).fees == 0, "fee outside selected period")

fi:Fire("MAIL_SHOW") -- still loading
checkHoldings(gold)
total = 2
inbox = { "Gift" } -- unrelated attachment, same item and stack size, partial inbox
ledger:ReadInbox()
assert(#a.incoming == 1)
total = 1
ledger:ReadInbox()
assert(#a.incoming == 1)
total, inbox = 0, {}
ledger:SnapshotMail(true) -- mailbox loaded before the return arrived
checkHoldings(gold)

total, inbox = 1, { "Cancelled auction of " .. item }
fi:Fire("MAIL_INBOX_UPDATE")
assert(#a.incoming == 0 and d.mailbox.items[item] == 4, "return handoff failed")
ledger:ReadInbox()
checkHoldings(gold)
total, inbox, bagCount = 0, {}, 4
ledger:SnapshotMail(true)
checkHoldings(gold)
assert(#d.entries == 2)

-- Relist and cancel again. This time the owner list updates before confirmation.
bagCount, now = 0, 300
a.lists.home = { listing(13, gold) }
hooks[C_AuctionHouse](13)
auctions:Update("home", {})
fi:Fire("AUCTION_CANCELED", 13)
fi:Fire("AUCTION_CANCELED", 13)
checkHoldings(2 * gold)
assert(#a.incoming == 1)

-- A legacy cancellation returns the item even with an unknown deposit.
a.lists.home = { listing(nil, nil) }
hooks.CancelAuction(1)
auctions:Update("home", {})
auctions:Update("home", {})
assert(#a.incoming == 2 and #d.entries == 3)
checkHoldings(2 * gold)
total, inbox = 1, { "Cancelled auction of " .. item }
ledger:ReadInbox()
ledger:ReadInbox()
assert(#a.incoming == 1, "one attachment acknowledged two returns")

-- Modern cancel button with a legacy owner list and per-unit modern buyout.
a.lists.home = { listing(nil, gold) }
-- luacheck: ignore 122
C_AuctionHouse.GetOwnedAuctions = function()
  return { { auctionID = 14, status = 0, itemKey = { itemID = id }, quantity = 4, buyoutAmount = 25 * gold } }
end
hooks[C_AuctionHouse](14)
auctions:Update("home", { listing(nil, nil) })
fi:Fire("AUCTION_CANCELED", 14)
assert(#a.lists.home == 0 and #a.incoming == 2)
checkHoldings(3 * gold)

-- Selling those four units later still uses the original purchase cost.
d.entries[#d.entries + 1] = { t = now + 1, k = "sale", i = item, q = 4, g = 100 * gold, f = 5 * gold }
local sold = ledger:Summary(0)
assert(sold.holding == 0 and sold.spent == 40 * gold and sold.fees == 8 * gold and sold.total == 52 * gold)

-- Legacy saves look identical if the 40g stack returned, or if it really was
-- lost and the player later cancelled a listing of four farmed copies.
local oldLoss = { t = 101, k = "gone", i = item, q = 4, g = 0, f = 0, v = 3 }
d.entries = { { t = 100, k = "buy", i = item, q = 4, g = 40 * gold, f = 0 }, oldLoss }
d.mailbox = { t = 200, items = {}, complete = true }
a.lists, a.incoming = {}, {}
bagCount, total, inbox = 0, 1, { "Cancelled auction of " .. item }
fi:Fire("MAIL_SHOW")
ledger:ReadInbox()
assert(ledger:Reconcile() == 0)
local historical = ledger:Summary(0)
assert(historical.goneCostOf[oldLoss] == 40 * gold and historical.written == 40 * gold)
assert(historical.holding == 0 and historical.fees == 0 and #d.entries == 2)
print("Cancelled auction regression passed")
