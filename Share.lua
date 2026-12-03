-- Goonberg Terminal: sharing your price history, safely. /goon share copies your scans'
-- prices into a small separate addon, GoonbergShare, whose saved file then holds only
-- market names, item numbers, times, prices, quantities and sales. No character names,
-- trades, gold, guild or settings: your own save file is never what's shared. Log out,
-- zip WTF/Account/<account>/SavedVariables/GoonbergShare.lua and drop it into the
-- "Share price history" form on GitHub; it's checked and added to the history that
-- ships with Goonberg, so new players on your market start with charts.
---@type string, GoonbergTerminal
local _, FI = ...
---@class GT.Share
local SH = {}
FI.Share = SH

SH.DAYS = 60       -- how far back is shared
SH.FORMAT = 1
local DAY = 86400
-- a market key is shared only when it says its faction: "US PvP - Horde"
local function shareable(key) return type(key) == "string" and key:find(" %- [AHN]%a+$") ~= nil end

-- The prices to share: { [market] = { items = { [itemID] = { h = { t, price, qty, sold, ... } } } } }
-- Only scans (yours and your guild's): nothing from Blizzard's data or Auctionator.
function SH:Collect(now)
  now = now or time()
  local from = now - self.DAYS * DAY
  local out, items, points = {}, 0, 0
  for key, realm in pairs(FI.db.realms or {}) do
    if shareable(key) then
      local m = { items = {} }
      for id, it in pairs(realm.items or {}) do
        local h = FI.History.TrustedHistory(it)
        if type(id) == "number" and h and #h >= 4 then
          local keep = {}
          for i = 1, #h - 3, 4 do
            local t, p, q, s = h[i], h[i + 1], h[i + 2], h[i + 3]
            -- (imported days sit at midday UTC exactly: Auctionator's, the shipped history)
            if type(t) == "number" and t >= from and t <= now and type(p) == "number" and p >= 0
              and t % DAY ~= DAY / 2 then
              keep[#keep + 1] = math.floor(t); keep[#keep + 1] = math.floor(p)
              keep[#keep + 1] = math.floor(tonumber(q) or 0); keep[#keep + 1] = math.floor(tonumber(s) or 0)
            end
          end
          if #keep > 0 then
            m.items[id] = { h = keep }
            items, points = items + 1, points + #keep / 4
          end
        end
      end
      if next(m.items) then out[key] = m end
    end
  end
  return out, items, points
end

local function load(name)
  local fn = (C_AddOns and C_AddOns.LoadAddOn) or _G.LoadAddOn
  if not fn then return false end
  local ok, loaded = pcall(fn, name)
  return ok and loaded
end

---/goon share
function SH:Command()
  if not load("GoonbergShare") then
    return FI:Print("Goonberg Share isn't installed: it comes in the Goonberg Terminal download (a folder named GoonbergShare next to GoonbergTerminal).")
  end
  local now = time()
  local realms, items, points = self:Collect(now)
  if items == 0 then return FI:Print("No price history to share yet: scan the Auction House first.") end
  _G.GoonbergShareDB = { v = self.FORMAT, built = now, realms = realms }
  local list = {}
  for key in pairs(realms) do list[#list + 1] = key end
  table.sort(list)
  FI:Print("Ready to share: %s items, %s prices from %s. Only prices are in it: no names, trades or gold.",
    FI.Number(items), FI.Number(points), table.concat(list, ", "))
  FI:Print("Log out (or /reload), then zip WTF\\Account\\<your account>\\SavedVariables\\|cffffd100GoonbergShare.lua|r and drop it into the \"Share price history\" form at github.com/gusnino123/goonberg/issues. Thank you!")
end
