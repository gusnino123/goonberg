-- Goonberg Terminal: Auction House value on every item tooltip (bags, bank, mail, links...)
---@type string, GoonbergTerminal
local _, FI = ...

---The lowest listing of an item now (FI:Item's): its price; false when none are listed
---(the latest count, a scan's or Goonberg Data's, is 0); nil when some are listed but
---the lowest isn't known (a guildmate's scan or Goonberg Data carry no lowest price).
---(The tooltip and the item's Profile.)
function FI.LowestNow(it)
  if not it then return nil end
  -- (an Auctionator price from after the scan that found none says it was listed then)
  if it.qty == 0 and (it.packT or not (it.imported and it.imported > FI.History.StockTime(it))) then return false end
  if (it.qty or 0) > 0 and it.min then return it.min end
  return nil
end

local function vendorPrice(itemID)
  local sell = select(11, FI.GetItemInfo(itemID))
  return sell and sell > 0 and sell or nil
end

-- How many are in the hovered stack, when the tooltip is for a bag slot. The owner
-- can be any addon's button, with fields of any type under these names (a text label
-- called "count", a function called "Count"...): only numbers and real labels are
-- read, and nothing here may throw.
local function readCount(owner)
  if type(owner.count) == "number" then return owner.count end
  if owner.GetBagID and owner.GetID and C_Container and C_Container.GetContainerItemInfo then
    local info = C_Container.GetContainerItemInfo(owner:GetBagID(), owner:GetID())
    if type(info) == "table" and type(info.stackCount) == "number" then return info.stackCount end
  end
  -- (only a count you can see: a hidden one is left over from what the button showed before)
  local label = owner.Count
  if type(label) == "table" and type(label.GetText) == "function"
    and (type(label.IsShown) ~= "function" or label:IsShown()) then
    return tonumber(label:GetText() or "")
  end
end
local function stackCount(tooltip)
  local owner = tooltip.GetOwner and tooltip:GetOwner()
  if type(owner) ~= "table" then return 1 end
  -- a Need/Greed roll: ask the game how many are in it (the roll window is reused,
  -- and its icon can still carry an earlier roll's count)
  local okP, parent = pcall(function() return owner.GetParent and owner:GetParent() end)
  local rollID = type(owner.rollID) == "number" and owner.rollID
    or (okP and type(parent) == "table" and type(parent.rollID) == "number" and parent.rollID) or nil
  if rollID and GetLootRollItemInfo then
    local ok, _, _, n = pcall(GetLootRollItemInfo, rollID)
    return (ok and type(n) == "number" and n > 1) and n or 1
  end
  local ok, count = pcall(readCount, owner)
  count = ok and tonumber(count) or nil
  return (count and count > 1) and math.floor(count) or 1
end

-- The lines you can turn on and off (Options in the Goonberg window), in the order
-- they show. Saved in settings.tooltipLines; a line is on unless it's set to false.
FI.TOOLTIP_LINES = {
  { key = "vendor", label = "Vendor", hint = "What a vendor pays for the whole stack" },
  { key = "vendorEach", label = "Vendor (ea)", hint = "What a vendor pays for one (shown on stacks)" },
  { key = "market", label = "Market", hint = "The AH market price of the whole stack" },
  { key = "marketEach", label = "Market (ea)", hint = "The AH market price of one (shown on stacks)" },
  { key = "usual", label = "Worth", hint = "What it's usually worth (its last 3 days), shown when the market price right now is far above that: one odd listing can't make it look valuable. Net Worth counts this." },
  { key = "tsm", label = "TSM", hint = "TradeSkillMaster's price for the whole stack, when TSM is installed (/goon tsm picks which)" },
  { key = "de", label = "Disenchant", hint = "What its disenchant materials are worth" },
  { key = "cap", label = "Buy cap", hint = "Your quick-buy cap for the item, if you set one" },
  { key = "qty", label = "Buy quantity", hint = "The smallest listing your quick-buy key takes (/goon quantity), shown under a buy cap" },
}

-- The item each tooltip already has Goonberg's lines for, forgotten when the tooltip
-- is cleared, so a post-call that runs twice on the same lines doesn't add them twice.
-- (It used to be "same item, same frame": but the game can clear and rebuild a tooltip
-- twice in one frame, and the rebuild then came out without the lines: they flickered.)
-- Kept here rather than as fields on the game's tooltips: Goonberg keeps its notes off
-- Blizzard's frames (whatever an addon writes there is tainted).
local lastAdded = setmetatable({}, { __mode = "k" })
local watched = setmetatable({}, { __mode = "k" })
local function watch(tooltip)
  if watched[tooltip] or not tooltip.HookScript then return end
  watched[tooltip] = true
  tooltip:HookScript("OnTooltipCleared", function(self) lastAdded[self] = nil end)
end

-- A few clean lines: Vendor, Market, Disenchant (for the whole stack), the price of
-- one on a stack, and your buy cap. The one that pays most is green. Hold Shift for
-- the details. resize: call Show() to fit the new lines, only for the old hook. The
-- game lays out a tooltip itself after its post-calls run, and a Show() from inside
-- one competes with that and with the Equipped comparison: the tooltips flicker.
local function addLines(tooltip, itemID, link, resize)
  if not FI.db or not FI.settings.tooltip or not itemID then return end
  local mode = FI.settings.tooltipModifier
  local shift = IsShiftKeyDown()
  local ctrl = (mode == "Shift" or mode == "Ctrl") and IsControlKeyDown and IsControlKeyDown()
  if (mode == "Shift" and not shift) or (mode == "Ctrl" and not ctrl)
      or (mode == "Alt" and not (IsAltKeyDown and IsAltKeyDown())) then return end
  -- If Shift reveals the tooltip, keep the first press compact. The extra Ctrl
  -- is only needed in this mode, so default Shift-for-details stays the same.
  local details = shift and (mode ~= "Shift" or ctrl)
  watch(tooltip)
  if lastAdded[tooltip] == itemID then return end
  local realm = FI:Realm()
  local it = realm and FI:Item(itemID)
  local market = it and it.mkt
  -- gear with random suffixes: this suffix's own price ("of the Owl"), not the mix of
  -- every suffix; when this suffix hasn't been seen, say the price is for any suffix
  local variants = realm and FI.Suffix:Variants(realm, itemID)
  local suffix = variants and FI.Suffix.FromLink(link)
  local variant = suffix and variants[suffix]
  local marketLabel = "Market"
  if variant then
    market = variant.mkt
    marketLabel = "Market |cff9e998f" .. (FI.Suffix:Label(itemID, variant) or "this suffix") .. "|r"
  elseif variants then
    marketLabel = "Market |cff9e998f(any suffix)|r"
  end
  local vendor = vendorPrice(itemID)
  -- last known material prices, however old (the line says so when they're over a day)
  local de, deComplete, deParts = FI.Disenchant:Value(itemID, FI.Disenchant.LAST_KNOWN)
  -- your quick-buy cap for this item, if you set one (/goon buycap)
  local cap = FI.QuickBuy and FI.QuickBuy:Caps()[itemID]
  local on = FI.settings.tooltipLines or {}
  -- TradeSkillMaster's price, when it's installed (only shown: never saved)
  local tsm = on.tsm ~= false and FI.TSM:Price(itemID) or nil
  if not (market or vendor or de or cap or tsm) then return end
  local count = stackCount(tooltip)
  local soft, up = FI.colors.soft, FI.colors.up

  -- the lines you've left on: { label, key, value, prefix, each, text }. each: the price
  -- of one, not of the whole stack. text: shown as it is, for a line that isn't money.
  -- With nothing to show, Goonberg adds nothing at all.
  local stack = count > 1
  local rows, any = {}, false
  local function add(setting, label, key, value, prefix, each, text)
    if on[setting] == false then return end
    rows[#rows + 1] = { label, key, value, prefix, each, text }
    any = any or value ~= nil
  end
  add("vendor", "Vendor", "vendor", vendor)
  if stack and vendor then add("vendorEach", "Vendor (ea)", "vendor", vendor, nil, true) end
  add("market", marketLabel, "market", market)
  if stack and market then add("marketEach", "Market (ea)", "market", market, nil, true) end
  -- the market right now far above what it usually goes for (one odd listing on a thin
  -- market): what it's really worth, the value Net Worth and the bag total use
  local usual = market and not variant and FI:ValuePrice(itemID, realm) or nil
  if usual then
    if usual < market * 0.67 then
      add("usual", "Worth |cff9e998f(usual price)|r", "market", usual)
    end
  end
  if tsm then
    local src = FI.TSM:Source()
    add("tsm", src == FI.TSM.DEFAULT_SOURCE and "TSM market" or ("TSM |cff9e998f" .. src .. "|r"), "tsm", tsm)
  end
  if de then
    local oldest = deParts and FI.Disenchant:OldestPrice(deParts)
    local old = oldest and time() - oldest > 86400
    add("de", old and ("Disenchant |cff9e998f(mats %s)|r"):format(FI.Ago(oldest)) or "Disenchant", "de", de, "~")
  end
  -- a cap is always a price each
  if cap then
    add("cap", stack and "Buy cap (ea)" or "Buy cap", "cap", cap, nil, true)
    -- ...and the smallest listing the quick-buy key takes goes with it (/goon quantity:
    -- one number for every item)
    local min = FI.QuickBuy:MinQty()
    add("qty", "Buy quantity", "qty", nil, nil, nil, min > 1 and (FI.Number(min) .. " or more") or "any")
  end
  if not any then return end

  -- what each way actually pays you: the vendor pays in full, the AH pays what
  -- you'd sell for (cheapest listing or market, whichever is lower) minus its 5% cut,
  -- and never more than its usual price (the Worth line): one troll listing made the
  -- AH look like it paid more than disenchanting or the vendor
  local sell = market and (variant and market or FI.Crafting:SellPrice(itemID) or market)
  if sell and usual and usual < sell then sell = usual end
  local net = {
    vendor = vendor,
    market = sell and sell * (1 - FI:CutRate()),
    de = de and de * (1 - FI:CutRate()),
  }
  local best, bestV
  for k, v in pairs(net) do
    if v and (not bestV or v > bestV) then best, bestV = k, v end
  end

  -- header: name on the left, how fresh the price is on the right
  local age
  if variant then
    age = "scanned " .. FI.Ago(variant.seen)
  elseif it and FI.Pack.Is(it) then
    age = "Blizzard, " .. FI.Ago(it.packT)
  elseif it and it.imported and (not it.seen or it.imported > it.seen) then
    -- where the import came from (Auctionator, a guildmate's history...)
    local src = it.src == "import" and "imported" or it.src or "Auctionator"
    age = src .. ", " .. FI.Ago(it.imported)
  elseif it and it.seen then
    age = "scanned " .. FI.Ago(it.seen)
  elseif not market then
    age = "not seen on the AH"
  end
  tooltip:AddLine(" ")
  tooltip:AddDoubleLine(FI.Tr("|cffffd100Goonberg|r" .. (count > 1 and ("  |cff9e998fx%d|r"):format(count) or "")),
    FI.Tr(age and ("|cff9e998f%s|r"):format(age) or ""))

  for _, row in ipairs(rows) do
    local label, key, value, prefix, each = row[1], row[2], row[3], row[4], row[5]
    local r, g, b = soft[1], soft[2], soft[3]
    local vr, vg, vb = 1, 1, 1
    if best == key then r, g, b = up[1], up[2], up[3]; vr, vg, vb = up[1], up[2], up[3] end
    local text = row[6] or (value and ((prefix or "") .. FI.Coins(value * (each and 1 or count))) or "|cff9e998f-|r")
    tooltip:AddDoubleLine(FI.Tr(label), FI.Tr(text), r, g, b, vr, vg, vb)
  end

  if details then
    local function detail(label, value)
      tooltip:AddDoubleLine(FI.Tr("   " .. label), FI.Tr(value), soft[1], soft[2], soft[3], soft[1], soft[2], soft[3])
    end
    if variant and (on.market ~= false or on.marketEach ~= false) then
      detail("Lowest now", (variant.qty or 0) > 0 and variant.min and FI.Coins(variant.min) or "none listed")
      local usual = FI.Suffix:Value(variant, time())
      if usual then detail("Usual (14 days)", FI.Coins(usual)) end
      detail("Priced by this suffix only", "")
    elseif it and market and (on.market ~= false or on.marketEach ~= false) then
      local st = FI.History.Stats(it, time())
      -- none listed: the latest count says so (a sell-out keeps its older scan time, so
      -- "seen at the last scan" missed it). Listed with no lowest price known (a
      -- guildmate's scan, Goonberg Data): no line, rather than "none listed".
      local low = FI.LowestNow(it)
      if low == false then detail("Lowest now", "none listed")
      elseif low then detail("Lowest now", FI.Coins(low)) end
      if st.c7 then detail("7 day change", FI.ColoredPercent(st.c7)) end
      -- (under 10 a day with one decimal, as everywhere else: 0.4 isn't "0")
      local spd = st.soldPerDay
      if spd then detail("Est. sold / day", spd < 10 and (("%.1f"):format(spd):gsub("%.0$", "")) or FI.Number(spd)) end
    end
    if de and deParts and on.de ~= false then
      for _, p in ipairs(deParts) do
        local qty = p.qty % 1 == 0 and tostring(p.qty) or ("%.1f"):format(p.qty)
        local pct = p.chance < 0.01 and ("%.1f"):format(p.chance * 100) or math.floor(p.chance * 100 + 0.5)
        local priceAge = p.t and time() - p.t > 86400 and (" |cff9e998f(" .. FI.Ago(p.t) .. ")|r") or ""
        detail(("%s%%  %s x%s%s"):format(pct, FI:ItemName(p.id), qty, p.converted and " (3:1 essence)" or ""),
          p.price and (FI.Coins(p.price * p.qty) .. priceAge) or "no price")
      end
      if not deComplete then detail("Some materials have no AH price yet", "") end
      local n = FI.Disenchant:Samples(itemID)
      if n > 0 then detail(("Odds include %d of your disenchants"):format(n), "") end
    end
    tooltip:AddLine(FI.Tr("|cff9e998fGreen pays the most after the " .. FI:CutText() .. " AH cut.|r"))
  end
  lastAdded[tooltip] = itemID
  if resize then tooltip:Show() end
end

-- the item and its link (the link carries a random suffix)
local function itemFromTooltip(tooltip, data)
  local link
  if tooltip.GetItem then
    local ok, _, l = pcall(tooltip.GetItem, tooltip)
    if ok then link = l end
  end
  if not link and data and type(data.hyperlink) == "string" then link = data.hyperlink end
  if data and data.id then return data.id, link end
  return FI:ItemIDFromLink(link), link
end

-- This runs on every hover, with any addon's tooltip owners: a mistake here used to be
-- an error on every hover (99 in one session). It's caught and reported once a session.
local reported
local function safeAdd(tooltip, data, resize)
  local ok, err = pcall(function()
    local id, link = itemFromTooltip(tooltip, data)
    addLines(tooltip, id, link, resize)
  end)
  if not ok and not reported then
    reported = true
    geterrorhandler()(err)
  end
end

FI:On("PLAYER_LOGIN", function()
  if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tooltip, data)
      if tooltip == GameTooltip or tooltip == ItemRefTooltip or tooltip == ShoppingTooltip1 then
        safeAdd(tooltip, data)
      end
    end)
  else
    for _, tip in ipairs({ GameTooltip, ItemRefTooltip }) do
      tip:HookScript("OnTooltipSetItem", function(self) safeAdd(self, nil, true) end)
    end
  end
end)
