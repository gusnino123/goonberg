-- The Settings page: a row of categories with a page each, every option once, a page
-- that fits without scrolling, an option dimmed while what it depends on is off, "Not
-- installed" beside an addon's option, what a button says once pressed, a search across
-- all the categories, and a "More" menu for the categories a narrow window can't fit.
-- From the repo root: lua5.1 tools/tests/test_settings_page.lua
local timers = {}
C_Timer = { After = function(_, fn) timers[#timers + 1] = fn end }
local function runTimers()
  local due = timers
  timers = {}
  for _, fn in ipairs(due) do fn() end
end
GameTooltip_Hide = function() end
GameTooltip = {}

-- How wide a line of text comes out, near enough: the terminal's fixed-width letters
-- (the widest of the skins' fonts), and a full square for Chinese
local function textWidth(s)
  local w = 0
  for ch in (s or ""):gmatch("[%z\1-\127\194-\244][\128-\191]*") do
    w = w + (#ch >= 3 and 12 or 7.2)
  end
  return math.ceil(w)
end

-- A widget that keeps what a test reads: where it was put, its text, alpha, scripts
local made
local function fresh() made = { toggles = {}, buttons = {}, dropdowns = {}, texts = {}, headings = {}, bars = 0 } end
fresh()
local function widget(kind, label, parent)
  local w = { kind = kind, label = label, parent = parent, alpha = 1, scripts = {}, text = "", shown = true }
  function w:SetPoint(...) self.point = { ... } end
  function w:ClearAllPoints() self.point = nil end
  function w:SetAllPoints() end
  function w:SetSize(a, b) self.w, self.h = a, b end
  function w:SetWidth(a) self.w = a end
  function w:SetHeight(b) self.h = b end
  function w:GetWidth() return self.w or 0 end
  function w:GetHeight() return self.h or 0 end
  function w:SetAlpha(a) self.alpha = a end
  function w:SetText(t) self.text = t end
  function w:GetText() return self.text end
  function w:GetStringWidth() return textWidth(self.text) end
  function w:SetScript(k, fn) self.scripts[k] = fn end
  function w:HookScript(k, fn) self.scripts[k] = fn end
  function w:SetOn(on) self.on = on and true or false end
  function w:Select(v) self.value = v end
  function w:SetEntries(list) self.entries = list end
  function w:SetTooltip() end
  function w:SetScrollChild(c) self.child = c end
  function w:SetVerticalScroll(v) self.scrolled = v end
  function w:Show() self.shown = true end
  function w:Hide() self.shown = false end
  function w:SetShown(on) self.shown = on and true or false end
  function w:IsShown() return self.shown end
  -- on screen: itself and everything it sits in
  function w:Visible()
    local at = self
    while at do
      if not at.shown then return false end
      at = at.parent
    end
    return true
  end
  return w
end
CreateFrame = function(kind, _, parent) return widget(kind, nil, parent) end

local flat = false
local tr = function(s) return s end
local W = { SIZE = { hint = 11, label = 12 }, terminal = false, win95 = false }
function W.HasTemplate() return not flat end
function W.Text(parent) local t = widget("text", nil, parent); made.texts[#made.texts + 1] = t; return t end
function W.Heading(parent, text)
  local h = widget("heading", text, parent)
  made.headings[#made.headings + 1] = h
  return h
end
function W.Toggle(parent, label, onToggle)
  local t = widget("toggle", label, parent)
  t.w = textWidth(tr(label)) + 30
  t.click = function(on) t.on = on; onToggle(on) end
  made.toggles[#made.toggles + 1] = t
  return t
end
function W.Button(parent, label)
  local b = widget("button", label, parent)
  b.w = textWidth(tr(label)) + 24
  made.buttons[#made.buttons + 1] = b
  return b
end
function W.Dropdown(parent, entries, onPick, width, label, emptyText, labelWidth)
  local d = widget("dropdown", label, parent)
  d.labelWidth, d.entries, d.pick, d.emptyText, d.w = labelWidth, entries, onPick, emptyText, width
  made.dropdowns[#made.dropdowns + 1] = d
  return d
end
-- the row of categories: a button each, as wide as its name and a tab's edges
function W.Choice(parent, values, _, onPick)
  local g = widget("choice", nil, parent)
  g.buttons, g.values, g.pick = {}, values, onPick
  for _, v in ipairs(values) do
    local b = widget("tab", v, g)
    b.w = math.max(60, textWidth(tr(v)) + 24)
    g.buttons[v] = b
  end
  made.cats = g
  return g
end
function W.EditBox(parent, width, placeholder)
  local e = widget("editbox", placeholder, parent)
  e.w = width
  made.search = e
  return e
end
function W.ScrollBar() made.bars = made.bars + 1; return { Update = function() end } end

local reset, bankShown, tsm, auctionator = 0, 0, false, false
local fi = {
  settings = { tooltip = true, sound = true, flash = true },
  db = {},
  colors = { muted = {}, soft = {} },
  Widgets = W,
  Tr = function(s) return tr(s) end,
  Ago = function() return "just now" end,
  TOOLTIP_LINES = {},
  Locale = { LIST = { { "auto", "Game language" }, { "enUS", "English" } } },
  UI = { ResetPanels = function() reset = reset + 1 end, ResetSize = function() end },
  Sync = { Sharing = function() return false end, SetSharing = function() end },
  Pack = { Installed = function() return true end, Command = function() end },
  TSM = { Installed = function() return tsm end, Command = function() end },
  Import = { Available = function() return auctionator end, Run = function() end, RunFile = function() end },
  QuickBuy = { Mode = function() return "popup" end, SetMode = function() end,
    SweepEnabled = function() return false end, SetSweep = function() end },
  Disenchant = { SALVAGER_MIN = 20, SalvagerBoost = function() return nil, 3 end, ForgetCache = function() end },
  Deals = { Run = function() end },
  GroupFinder = { SetEnabled = function() end },
  Looter = { SetEnabled = function(_, on) fi.settings.looter = on end, PriceMode = function() return fi.settings.looterPrice or "value" end,
    SetPriceMode = function(_, v) fi.settings.looterPrice = v end, MinQuality = function() return fi.settings.looterMinQuality or 0 end,
    FloorMode = function() return fi.settings.looterFloor or "vendor" end, SetFloorMode = function(_, v) fi.settings.looterFloor = v end },
  BankValue = { Show = function() bankShown = bankShown + 1 end, Hide = function() bankShown = bankShown - 100 end },
  AuctionPopups = { ShowPlacer = function() end },
  LogUI = { Show = function() end },
}
for _, key in ipairs({ "vendor", "vendorEach", "market", "marketEach", "usual", "tsm", "de", "cap", "qty" }) do
  fi.TOOLTIP_LINES[#fi.TOOLTIP_LINES + 1] = { key = key, label = "line " .. key, hint = "hint" }
end
function fi:SkinName() return "classic" end
function fi:SetSkin() end
function fi:SetLanguage() end
function fi:SetMinimapButton() end
function fi:Fire() end

assert(loadfile("UI/Settings.lua"))("GoonbergTerminal", fi)
local S = fi.SettingsTab
-- the tab at the window's smallest size: 890 across beside the sidebar, 550 down
local SMALL_W, SMALL_H = 890, 550
local function build(width)
  fresh()
  S.found, S.more, S.query = nil, nil, nil
  S:Build(widget("parent"))
  S.frame.w = width or SMALL_W
  S.scroll.w, S.scroll.h = S.frame.w - 54, SMALL_H - 54 - 32
  S:Refresh()
end
local function find(list, label)
  local hit
  for _, w in ipairs(list) do
    if w.label == label then assert(not hit, "twice on the page: " .. label); hit = w end
  end
  return (assert(hit, "not on the page: " .. label))
end

build()
-- every option there was before, once each (35 switches, 9 tooltip lines, 6 buttons)
assert(#made.toggles == 35 + 9, "toggles: " .. #made.toggles)
find(made.toggles, "Count trades with players")
assert(#made.buttons == 6, "buttons: " .. #made.buttons)
assert(#made.dropdowns == 6, "dropdowns: " .. #made.dropdowns)
local reveal = find(made.dropdowns, "Show item prices")
assert(table.concat(reveal.entries, ", ") == "Always, Shift, Ctrl, Alt")
reveal.pick("Alt")
assert(fi.settings.tooltipModifier == "Alt")
assert(table.concat(made.cats.values, ", ") == "General, Tooltips, Auction House, Alerts, Panels, Data, Extras")
local heads = {}
for i, h in ipairs(made.headings) do heads[i] = h.label end
assert(table.concat(heads, ", ") == "Appearance, Window, Diagnostics, Item Tooltip, Auction House, Quick Buy, "
  .. "Alerts, Pop-ups, Worth Panels, Income, GoonbergLooter, Price Sources, Sharing, Gameplay, Casino", table.concat(heads, ", "))
-- the two dropdowns of a section share a label width, so their boxes line up
assert(made.dropdowns[1].labelWidth == made.dropdowns[2].labelWidth and made.dropdowns[1].labelWidth == textWidth("Language"))

-- one category at a time: the first to begin with, and each fits the smallest window
local function open() return made.cats.value end
local function onScreen(label) return find(made.toggles, label):Visible() end
assert(open() == "General" and onScreen("Minimap button") and not onScreen("Alert sound"))
for _, page in ipairs(S.pages) do
  assert(page.height + 12 <= S.scroll.h, page.name .. " needs scrolling: " .. page.height)
end
assert(S.child.h <= S.scroll.h, "a page that fits still scrolls")
made.cats.pick("Alerts")
assert(open() == "Alerts" and onScreen("Alert sound") and not onScreen("Minimap button"))
-- the category last open is the one the page opens on next time
assert(fi.db.settingsPage == "Alerts")
build()
assert(open() == "Alerts" and onScreen("Rare find pop-ups"))
fi.db.settingsPage = "A category that's gone"
build()
assert(open() == "General")

-- where things are
local function pageOf(w)
  local at = w
  while at do
    for _, page in ipairs(S.pages) do if page.frame == at then return page.name end end
    at = at.parent
  end
end
for label, page in pairs({ ["Open beside the Auction House"] = "Auction House", ["Sale messages in chat"] = "Alerts",
  ["Looking for Group role and class filters"] = "Extras", ["Bank worth panel"] = "Panels",
  ["Show your dealings with a player"] = "Panels", ["Guild sync"] = "Data", ["line vendor"] = "Tooltips" }) do
  assert(pageOf(find(made.toggles, label)) == page, label .. " is under " .. tostring(pageOf(find(made.toggles, label))))
end
-- the tooltip's lines: one to a row, indented under their switch
local a, b = find(made.toggles, "line vendor"), find(made.toggles, "line vendorEach")
assert(a.point[2] == 18 and b.point[2] == 18 and b.point[3] == a.point[3] - 26)

-- dimmed while what it depends on is off; still there to set
local last = find(made.toggles, "line qty")
assert(a.alpha == 1)
find(made.toggles, "Show Goonberg prices on item tooltips").click(false)
runTimers()
assert(a.alpha < 1 and last.alpha < 1, "tooltip lines stay lit with tooltips off")
fi.settings.tooltip = true
S:Refresh()
assert(a.alpha == 1)
local sweep = find(made.toggles, "Quick buy everything under the cap")
assert(sweep.alpha < 1 and sweep.point[2] == 18, "buying everything needs the direct mode")
local guildPops = find(made.toggles, "Also after a guildmate's scan")
assert(guildPops.alpha == 1)
fi.settings.dealAlerts = false
S:Refresh()
assert(guildPops.alpha < 1 and find(made.toggles, "Rare find pop-ups").alpha == 1, "rare finds are their own switch")
fi.settings.dealAlerts = nil

-- an addon that isn't there says so beside its option, and its button is dimmed
local tsmRow, importNow = find(made.toggles, "TradeSkillMaster prices"), find(made.buttons, "Import from Auctionator now")
assert(tsmRow.beside.text == "Not installed" and importNow.alpha < 1)
assert(find(made.toggles, "Goonberg Data (daily Blizzard prices)").beside.text == "")
tsm, auctionator = true, true
S:Refresh()
assert(tsmRow.beside.text == "" and importNow.alpha == 1)

-- a button says what it did, for a moment
local panels = find(made.buttons, "Reset panel positions")
panels.scripts.OnClick(panels)
assert(reset == 1 and panels.beside.text == "Back to default.")
runTimers()
assert(panels.beside.text == "", "the note beside a button stays")

-- the bank worth panel shows at once when turned on with the bank open
local bank = find(made.toggles, "Bank worth panel")
BankFrame = { IsShown = function() return true end }
bank.click(true)
assert(bankShown == 1 and fi.settings.bankValue == true)
BankFrame = { IsShown = function() return false end }
bank.click(true)
assert(bankShown == 1)
bank.click(false)
assert(bankShown == -99 and fi.settings.bankValue == false)
runTimers()
assert(made.bars == 0, "the game's look has its own scroll bar")

-- Search: what's typed is looked for in every category, and what matches is listed
-- under its category's name, ready to set
local function type_(text)
  made.search.text = text
  made.search.scripts.OnTextChanged(made.search)
end
local function results()
  local out = {}
  for _, group in ipairs(S.found.groups) do
    for _, it in ipairs(group.items) do
      if it.w:Visible() then out[#out + 1] = group.name .. ": " .. tostring(it.w.label) end
    end
  end
  return table.concat(out, "; ")
end
made.cats.pick("Data")
type_("popup")
assert(open() == nil, "a category stays picked while searching")
assert(not tsmRow:Visible(), "the page stays up behind what was found")
-- (the reset is found too: its hover says it moves the AH popups back)
assert(results() == "General: Reset panel positions; Auction House: Quick buy without the popup; "
  .. "Auction House: Move the AH buy popup", results())
local popHead
for _, group in ipairs(S.found.groups) do if group.name == "Auction House" then popHead = group.head end end
assert(popHead.shown and popHead.point[3] < 0, "what's found has its category's name over it")
-- by slash command, by several words in any order, in capitals
type_("/goon dock")
assert(results() == "Auction House: Open beside the Auction House", results())
type_("  Scan GUILDMATE'S deal ")
assert(results() == "Alerts: Also after a guildmate's scan", results())
-- a dropdown is found by one of its choices
type_("windows 95")
assert(results() == "General: Skin", results())
-- set from the list: the setting changes, and its copy on its page follows
type_("rare find")
local found
for _, group in ipairs(S.found.groups) do
  for _, it in ipairs(group.items) do if it.w:Visible() then found = it.w end end
end
assert(found.label == "Rare find pop-ups" and found.on == true)
found.click(false)
runTimers()
assert(fi.settings.rareAlerts == false and found.on == false)
fi.settings.rareAlerts = nil
-- nothing found says so
type_("zzzz")
assert(results() == "" and S.found.none.shown)
type_("rare")
assert(not S.found.none.shown)
-- cleared: the category that was open is back
type_("")
assert(open() == "Data" and tsmRow:Visible() and not S.found.frame.shown)
-- a category picked while searching puts the search away
type_("casino")
made.cats.pick("Extras")
assert(made.search.text == "" and open() == "Extras" and not S.found.frame.shown)
assert(#made.toggles == (35 + 9) * 2, "the list of what's found is made once")

-- A window too narrow for the row: the search box gives up width first, then the
-- categories that don't fit go into a "More" menu at the end of the row
build(SMALL_W)
assert(S.more == nil and made.search.w == 200, "the row fits the smallest window in English")
local function hiddenTabs()
  local out = {}
  for _, name in ipairs(made.cats.values) do
    if not made.cats.buttons[name].shown then out[#out + 1] = name end
  end
  return table.concat(out, ", ")
end
build(760)
assert(S.more == nil and hiddenTabs() == "" and made.search.w < 200 and made.search.w >= 120, "search: " .. made.search.w)
build(700)
assert(hiddenTabs() == "Panels, Data, Extras", hiddenTabs())
assert(S.more.shown and made.search.w == 120)
assert(#S.more.entries == 3 and S.more.entries[1][2] == "Panels" and S.more.emptyText == "More")
-- the row with the menu still fits
local used = 0
for _, name in ipairs(made.cats.values) do
  local tab = made.cats.buttons[name]
  if tab.shown then used = used + tab.w + 4 end
end
assert(used + S.more.w + 12 + made.search.w <= 700 - 32, "the row runs over: " .. used)
-- a category picked from the menu opens, and the menu names it
S.more.pick("Data")
assert(S.page == "Data" and S.more.value == "Data" and open() == "Data")
made.cats.pick("General")
assert(S.more.value == nil)
-- wide again: all of them back in the row
S.frame.w = SMALL_W
S:Refresh()
assert(hiddenTabs() == "" and not S.more.shown)

-- In each language Goonberg is shown in: the row fits the smallest window without the
-- menu, and no option's label runs out of its column
local function column(w)
  local page = S.byName[pageOf(w)]
  local half = S.scroll.w / 2
  if #page.right == 0 then return S.scroll.w - 8 end
  if w.parent.point[2] == S.child then return half - 12 end
  return half
end
for _, code in ipairs({ "enUS", "deDE", "esES", "zhCN" }) do
  local words = {}
  if code ~= "enUS" then
    GoonbergTerminalLocales = nil
    assert(loadfile("Addons/GoonbergTerminal_" .. code .. "/Strings.lua"))()
    words = GoonbergTerminalLocales[code]
  end
  tr = function(s) return words[s] or s end
  build(SMALL_W)
  assert(S.more == nil and hiddenTabs() == "", code .. ": the categories don't fit the smallest window")
  for _, list in ipairs({ made.toggles, made.buttons }) do
    for _, w in ipairs(list) do
      local room = column(w)
      local across = w.point[2] + w.w + (w.status and 8 + textWidth(tr("Not installed")) or 0)
      assert(across <= room, ("%s: \"%s\" is %d wide in a column of %d"):format(code, tr(w.label), across, room))
    end
  end
end
tr = function(s) return s end

-- a look without the game's templates gets a scroll bar of its own
flat, W.terminal = true, true
build()
assert(made.bars == 1, "no scroll bar in a flat look")

print("ok")
