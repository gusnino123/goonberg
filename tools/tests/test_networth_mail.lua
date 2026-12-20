-- Net worth tracks real mailbox contents (gold and non-COD item attachments) alongside
-- AH mail still in transit, without double-counting matured entries or wiping the saved
-- snapshot when the inbox is still loading or closing.
-- From the repo root: lua5.1 tools/tests/test_networth_mail.lua
local fi, env = dofile("tools/tests/addon.lua")
local now, name = 1700000000, "Main"
local inbox = {}
local inboxShown, inboxTotal = 0, 0
local markets = { home = {}, neutral = {} }
local prices = { [2770] = 1000, [2771] = 2000, [9999] = 5000 }
local cuts = { home = 0.05, neutral = 0.15 }
local timers, debounced = {}, {}
local mailChanged = 0

env.time = function() return now end
env.GetTime = function() return now end
env.GetMoney = function() return 10000 end
env.UnitName = function() return name end
env.ATTACHMENTS_MAX_RECEIVE = 16
env.C_Timer = { After = function(_, fn) timers[#timers + 1] = fn end }
env.GetInboxNumItems = function()
  local n = #inbox
  return inboxShown > 0 and inboxShown or n, inboxTotal > 0 and inboxTotal or n
end
env.GetInboxHeaderInfo = function(i)
  local m = inbox[i]
  if not m then return end
  return nil, nil, m.sender or "Friend", m.subject, m.money or 0, m.cod or 0, m.days or 29, m.attachments
end
env.GetInboxItem = function(i, a)
  local m = inbox[i]
  local att = m and m.items and m.items[a]
  if not att then return end
  return att.name, att.id, nil, att.q or 1
end
env.GetInboxItemLink = function(i, a)
  local m = inbox[i]
  local att = m and m.items and m.items[a]
  return att and att.link or nil
end

fi.db = { gold = {} }
fi.market = "home"
function fi:Market(which) return markets[which or "home"] end
function fi:ValuePrice(id) return prices[id] end
function fi:CutRate(which) return cuts[which or "home"] end
function fi:Debounce(key, _, fn) debounced[key] = fn end
function fi:ItemName(id) return "Item " .. tostring(id) end
function fi:ItemIDFromLink(link) return tonumber(type(link) == "string" and link:match("item:(%d+)")) end
fi.LastBag = function() return -1 end
fi:On("FI_MAIL_CHANGED", function() mailChanged = mailChanged + 1 end)

fi.load("Portfolio")
local P = fi.Portfolio
local home = markets.home
local function near(a, b) return math.abs(a - b) < 1e-6 end
local function flushDebounce(key)
  local fn = debounced[key]
  debounced[key] = nil
  if fn then fn() end
end

P:SaveGold()

-- 1. Before any mailbox visit, all a.incoming entries count as before (no regression).
home.auctions = {
  Main = {
    lists = {},
    incoming = {
      { id = 2770, q = 5, net = 50000, due = now - 60 },
      { expired = true, id = 2770, q = 2, due = now - 30 },
    },
  },
}
local c = P:Character("Main", "home")
assert(c.mailT == nil and c.mailPendingGold == 50000 and near(c.mailPendingItems, 2 * 1000 * 0.95))
assert(c.mailBoxGold == 0 and c.mailBoxItems == 0)

-- 2. Opening a mailbox saves gold and non-COD attachments (itemID direct and via link),
--    skips COD mail, and does not double-count matured or canceled a.incoming entries.
inbox = {
  { subject = "From alt", money = 120000, attachments = 2, items = {
    { name = "Copper Ore", id = 2770, q = 10 },
    -- slot 2 omits numeric itemID so the GetInboxItemLink fallback is exercised
    { name = "Silver Ore", id = nil, q = 3, link = "|cffffffff|Hitem:2771::::::::|h[Silver Ore]|h|r" },
  } },
  { subject = "COD package", money = 0, cod = 50000, attachments = 1, items = {
    { name = "Expensive Thing", id = 9999, q = 4 },
  } },
  { subject = "Auction successful: Copper Ore", money = 50000, attachments = 0 },
}
home.auctions.Main.incoming = {
  -- matured before mail snapshot -> already in inbox above, must NOT double-count
  { id = 2770, q = 5, net = 50000, due = now - 60 },
  -- canceled return due before mail snapshot -> must NOT double-count
  { expired = true, canceled = true, id = 2770, q = 10, due = now - 10 },
  -- still in transit (due after mail snapshot) -> MUST count
  { id = 2770, q = 4, net = 25000, due = now + 1800 },
  { expired = true, id = 2771, q = 1, due = now + 600 },
}
fi:Fire("MAIL_SHOW")
fi:Fire("MAIL_CLOSED")
assert(mailChanged == 1)
c = P:Character("Main", "home")
local wantBoxItems = 10 * 1000 * 0.95 + 3 * 2000 * 0.95
local wantPendingItems = 1 * 2000 * 0.95
assert(c.mailT == now and c.mailComplete == true)
assert(c.mailBoxGold == 170000, "got " .. c.mailBoxGold)
assert(near(c.mailBoxItems, wantBoxItems), "got " .. c.mailBoxItems)
assert(c.mailPendingGold == 25000, "got " .. c.mailPendingGold)
assert(near(c.mailPendingItems, wantPendingItems), "got " .. c.mailPendingItems)
assert(c.mailGold == 195000)
assert(near(c.mailItems, wantBoxItems + wantPendingItems))
assert(c.held[2770].mail == 10, "canceled/matured incoming double-counted: " .. c.held[2770].mail)
assert(c.held[2771].mail == 4, "link fallback + pending item mismatch: " .. c.held[2771].mail)
assert(c.held[9999] == nil, "COD item was counted")
assert(near(c.total, 10000 + 195000 + wantBoxItems + wantPendingItems))

-- 3. Unopened mail stays saved across alt switches and sums into P:All("home").
name = "Alt"
home.wealth.Alt = { gold = 5000, mail = { gold = 30000, items = { [2770] = 2 }, t = now, complete = true, shown = 1, total = 1 } }
local all = P:All("home")
assert(all.mailBoxGold == 200000 and all.mailPendingGold == 25000)
assert(near(all.mailBoxItems, wantBoxItems + 2 * 1000 * 0.95))
assert(all.held[2770].mail == 12)
name = "Main"

-- 4. An empty read on MAIL_SHOW (server still loading) does NOT wipe the saved snapshot.
now = now + 60
local savedBefore = home.wealth.Main.mail
inbox = {}
fi:Fire("MAIL_SHOW")
fi:Fire("MAIL_CLOSED")
assert(home.wealth.Main.mail == savedBefore, "loading 0 wiped saved mailbox")

-- 5. An unloaded attachment skips saving when allowPartial is false, and marks complete=false on close.
now = now + 60
inbox = { { subject = "Loading mail", money = 1000, attachments = 2, items = { { name = "Copper Ore", id = 2770, q = 1 } } } }
fi:Fire("MAIL_SHOW")
assert(home.wealth.Main.mail == savedBefore, "partial load overwrote complete mailbox on MAIL_SHOW")
fi:Fire("MAIL_CLOSED")
assert(home.wealth.Main.mail.complete == false and home.wealth.Main.mail.gold == 1000)
assert(home.wealth.Main.mail.items[2770] == 1)

-- 6. A capped inbox (shown < total) still saves visible mails with complete=false and counts.
now = now + 60
inbox = { { subject = "Full box", money = 7777, attachments = 0 } }
inboxShown, inboxTotal = 1, 80
fi:Fire("MAIL_SHOW")
fi:Fire("MAIL_CLOSED")
assert(home.wealth.Main.mail.complete == false)
assert(home.wealth.Main.mail.shown == 1 and home.wealth.Main.mail.total == 80)
assert(home.wealth.Main.mail.gold == 7777)
inboxShown, inboxTotal = 0, 0

-- 7. MAIL_CLOSED returning 0 after a non-empty visit must NOT wipe the saved snapshot.
now = now + 60
inbox = { { subject = "Keep me", money = 42000, attachments = 0 } }
fi:Fire("MAIL_SHOW")
assert(home.wealth.Main.mail.gold == 42000)
inbox = {}
-- simulate client tearing down inbox before MAIL_CLOSED without a MAIL_INBOX_UPDATE
fi:Fire("MAIL_CLOSED")
assert(home.wealth.Main.mail.gold == 42000, "empty MAIL_CLOSED wiped mailbox that was non-empty this visit")

-- 8. Looting the last mail fires MAIL_INBOX_UPDATE with 0,0 -> immediately saves empty mailbox.
now = now + 60
inbox = { { subject = "Last mail", money = 9000, attachments = 0 } }
fi:Fire("MAIL_SHOW")
assert(home.wealth.Main.mail.gold == 9000)
inbox = {}
fi:Fire("MAIL_INBOX_UPDATE")
assert(home.wealth.Main.mail.gold == 0 and next(home.wealth.Main.mail.items) == nil)
assert(home.wealth.Main.mail.complete == true)

-- 9. A truly empty mailbox open >= 1.5s then closed saves as empty.
home.wealth.Main.mail = { gold = 5555, items = { [2770] = 1 }, t = now - 100, complete = true, shown = 1, total = 1 }
inbox = {}
fi:Fire("MAIL_SHOW")
now = now + 2
fi:Fire("MAIL_CLOSED")
assert(home.wealth.Main.mail.gold == 0 and next(home.wealth.Main.mail.items) == nil)

-- 10. Debounced MAIL_INBOX_UPDATE after taking one of two mails updates snapshot accurately.
now = now + 60
inbox = {
  { subject = "One", money = 1000, attachments = 0 },
  { subject = "Two", money = 2000, attachments = 0 },
}
fi:Fire("MAIL_SHOW")
assert(home.wealth.Main.mail.gold == 3000)
table.remove(inbox, 1)
fi:Fire("MAIL_INBOX_UPDATE")
flushDebounce("worthMail")
assert(home.wealth.Main.mail.gold == 2000)
fi:Fire("MAIL_CLOSED")

-- 11. Real Auctions.lua + Portfolio.lua: opening mailbox moves matured AH mail off incoming
--     and into the saved inbox snapshot without losing its value.
do
  local fi2, env2 = dofile("tools/tests/addon.lua")
  local t = 1700001000
  local box2 = {}
  local mkt = { wealth = { Main = { gold = 1000, goldT = t } }, bank = {} }
  env2.time = function() return t end
  env2.GetTime = function() return t end
  env2.GetMoney = function() return 1000 end
  env2.UnitName = function() return "Main" end
  env2.C_Timer = { After = function() end }
  env2.GetInboxNumItems = function() return #box2, #box2 end
  env2.GetInboxHeaderInfo = function(i)
    local m = box2[i]
    if m then return nil, nil, "AH", m.subj, m.money or 0, 0, 29, m.att end
  end
  env2.GetInboxItem = function(i, a)
    local m = box2[i]
    if a == 1 and m and m.item then return m.item, m.id, nil, m.q end
  end
  fi2.db = { gold = {} }
  fi2.settings = {}
  fi2.market = "home"
  function fi2:Market() return mkt end
  function fi2:ValuePrice(id) return id == 2770 and 1000 or nil end
  function fi2:CutRate() return 0.05 end
  function fi2:Debounce() end
  fi2.LastBag = function() return -1 end
  fi2.load("Auctions")
  fi2.load("Portfolio")
  local a = fi2.Auctions:Data()
  a.incoming = {
    { id = 2770, n = "Copper Ore", q = 5, net = 47500, due = t - 10 },
    { id = 2770, n = "Copper Ore", q = 2, expired = true, due = t - 5 },
  }
  local before = fi2.Portfolio:Character("Main", "home")
  -- mailbox has the matured AH sale gold and expired item sitting unlooted
  box2 = {
    { subj = "Auction successful: Copper Ore", money = 47500, att = 0 },
    { subj = "Auction expired: Copper Ore", item = "Copper Ore", id = 2770, q = 2, att = 1 },
  }
  fi2:Fire("MAIL_SHOW")
  fi2:Fire("MAIL_CLOSED")
  assert(#a.incoming == 0, "Auctions.lua clears matured incoming on MAIL_SHOW")
  local after = fi2.Portfolio:Character("Main", "home")
  assert(near(after.mail, before.mail), ("net worth dropped on MAIL_SHOW: %s -> %s"):format(before.mail, after.mail))
  assert(after.mailBoxGold == 47500 and near(after.mailBoxItems, 2 * 1000 * 0.95))
end

print("ok")
