-- The watchlist picker with the real W.Dropdown (UI/Widgets.lua) on the game's dropdown
-- (MenuUtil.CreateRadioMenu): picking a list runs pick -> SetActiveWatchlist ->
-- FI_WATCH_CHANGED -> T:Refresh from inside the game's menu click, and the menu must
-- not be rebuilt there (Widgets.lua, W.Dropdown). The picker's entries are rebuilt only
-- when a list's name or item count changed, and never while a pick is being handled:
-- then it's put off to the next frame.
local fi, env = dofile("tools/tests/addon.lua")
local function stub()
  local o = { shown = true, scripts = {} }
  return setmetatable(o, { __index = function(_, k)
    if k == "IsShown" or k == "IsVisible" then return function(self) return self.shown end end
    if k == "Show" then return function(self) self.shown = true end end
    if k == "Hide" then return function(self) self.shown = false end end
    if k == "SetShown" then return function(self, v) self.shown = not not v end end
    if k == "SetScript" or k == "HookScript" then return function(self, e, fn) self.scripts[e] = fn end end
    if k == "GetScript" then return function(self, e) return self.scripts[e] end end
    if k == "SetText" then return function(self, x) self.text = x end end
    if k == "GetText" then return function(self) return self.text or "" end end
    if k == "GetFrameLevel" or k == "GetWidth" or k == "GetHeight" or k == "GetStringWidth" then return function() return 100 end end
    if not k:match("^%u") then return nil end
    return function() return stub() end
  end })
end
env.CreateFrame = function() return stub() end
env.UIParent = stub()
env.SlashCmdList = {}
-- next frame: run by hand
local later = {}
env.C_Timer = { After = function(_, fn) later[#later + 1] = fn end }
local function nextFrame()
  local run = later
  later = {}
  for _, fn in ipairs(run) do fn() end
end
-- the game's dropdown: its template is there, and MenuUtil builds the menu
env.C_XMLUtil = { GetTemplateInfo = function(name) return name == "WowStyle1DropdownTemplate" and {} or nil end }
local builds, inClick, menuPick = 0, false, nil
env.MenuUtil = { CreateRadioMenu = function(_, _, pick)
  assert(not inClick, "the menu was rebuilt from inside its own click")
  builds = builds + 1
  menuPick = pick
end }
fi.colors = setmetatable({}, { __index = function() return { 1, 1, 1, 1 } end })
fi.hex = setmetatable({}, { __index = function() return "ffffffff" end })
local home = { items = {}, watch = {} }
fi.load("History")
fi.load("Core")
fi.load("Sync")
fi.load("Alerts")
function fi:Market() return home end
function fi:Realm() return home end
function fi:Item(id) return home.items[id] end
function fi:ItemName(id) return "Item " .. id end
function fi:ItemIcon() return 1 end
function fi:ItemLink(id) return "link" .. id end
function fi:ItemQualityColor() return 1, 1, 1 end
function fi:Print() end
fi.Ladder = setmetatable({}, { __index = function() return function() return {} end end })
-- the real dropdown; every other widget a stand-in
fi.load("UI/Widgets")
local real = fi.Widgets
assert(real.HasTemplate("WowStyle1DropdownTemplate"), "the game's dropdown is used")
fi.Widgets = setmetatable({}, { __index = function(_, name)
  if name == "Dropdown" then return real.Dropdown end
  return function() return stub() end
end })
fi.load("UI/ChartView")
fi.load("UI/Chart")
fi.load("UI/Profile")
local T = fi.ChartTab
T:Build(stub())
T.DrawDepth = function() end
local A = fi.Alerts
local picker = T.frame.listPicker
assert(picker.native and picker.isDropdown, "the real W.Dropdown, on the game's menu")

A:Watch(2589)
A:CreateWatchlist("Flips")
A:AddToWatchlist("Flips", 2770)
T:Refresh()
local function texts()
  local out = {}
  for i, e in ipairs(picker.entries) do out[i] = e.text end
  return table.concat(out, ",")
end
assert(texts() == "Watchlist (1),Flips (1)", texts())
assert(picker.value == "Watchlist")

-- refreshing again with nothing changed doesn't rebuild the menu
local before = builds
for _ = 1, 5 do T:Refresh() end
assert(builds == before, ("rebuilt %d times with nothing changed"):format(builds - before))

-- a pick from the game's menu: the active list changes, the tab refreshes inside the
-- click, and the menu isn't rebuilt there (the stand-in MenuUtil asserts that)
local function clickMenu(value)
  inClick = true
  menuPick(value)
  inClick = false
end
clickMenu("Flips")
assert(A:ActiveWatchlist() == "Flips" and picker.value == "Flips")
assert(builds == before, "no rebuild for a pick: names and counts are the same")
assert(T.watch[1] == 2770 and #T.watch == 1, "the list shows the picked list's items")
nextFrame()
assert(builds == before)

-- a count changes: rebuilt, once
A:Watch(2592)
assert(builds == before + 1 and texts() == "Watchlist (1),Flips (2)", texts())
T:Refresh()
assert(builds == before + 1)

-- the lists change while a pick is being handled (a refresh from inside the click finds
-- another count): the rebuild waits for the next frame
before = builds
local onPick = picker.picking
assert(not onPick)
picker.picking = true
A:Watch(2771)
assert(builds == before, "not rebuilt while a pick is handled")
assert(texts() == "Watchlist (1),Flips (2)", "the old entries until then: " .. texts())
picker.picking = nil
nextFrame()
assert(builds == before + 1 and texts() == "Watchlist (1),Flips (3)", texts())

-- renamed, created, deleted: rebuilt each time
before = builds
A:RenameWatchlist("Flips", "Flipping")
assert(builds == before + 1 and texts() == "Watchlist (1),Flipping (3)" and picker.value == "Flipping", texts())
A:CreateWatchlist("Third")
assert(builds == before + 2 and texts() == "Watchlist (1),Flipping (3),Third (0)", texts())
A:DeleteWatchlist("Third")
assert(builds == before + 3 and texts() == "Watchlist (1),Flipping (3)", texts())

print("ok")
