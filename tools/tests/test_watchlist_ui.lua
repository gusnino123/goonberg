-- The watchlist side panel with named lists, with stand-in frames: the picker shows
-- each list with its item count and switches the active list; the list shows the
-- active list's items, not every watched item; right-click a row and the Watch toggle
-- take an item off the list being viewed only; New, Rename, Delete (confirmed, and
-- refused for the last list), Share and Import through the panel over the list.
local fi, env = dofile("tools/tests/addon.lua")
local frames = {}
local function stub()
  local o = { shown = true, scripts = {} }
  frames[#frames + 1] = o
  return setmetatable(o, { __index = function(t, k)
    if k == "IsShown" or k == "IsVisible" then return function(self) return self.shown end end
    if k == "Show" then return function(self) self.shown = true end end
    if k == "Hide" then return function(self) self.shown = false end end
    if k == "SetShown" then return function(self, v) self.shown = not not v end end
    if k == "SetOn" then return function(self, v) self.on = not not v end end
    if k == "SetScript" or k == "HookScript" then return function(self, e, fn) self.scripts[e] = fn end end
    if k == "GetScript" then return function(self, e) return self.scripts[e] end end
    if k == "SetText" then return function(self, x) self.text = x end end
    if k == "GetText" then return function(self) return self.text or "" end end
    if k == "SetLabel" then return function(self, x) self.label = x end end
    if k == "GetFrameLevel" or k == "GetWidth" or k == "GetHeight" or k == "GetStringWidth" then return function() return 100 end end
    if not k:match("^%u") then return nil end
    return function() return stub() end
  end })
end
env.CreateFrame = function() return stub() end
env.UIParent = stub()
env.SlashCmdList = {}
fi.colors = setmetatable({}, { __index = function() return { 1, 1, 1, 1 } end })
fi.hex = setmetatable({}, { __index = function() return "ffffffff" end })
fi.Widgets = setmetatable({}, { __index = function(_, name)
  return function(...)
    local s = stub()
    s.widget = name
    if name == "Dropdown" then
      s.SetEntries = function(self, e) self.entries = e end
      s.Select = function(self, v) self.value = v end
      s.scripts.OnPick = select(3, ...)
    end
    if name == "EditBox" then s.placeholder = select(3, ...) end
    if name == "Toggle" then s.onToggle = select(3, ...) end
    if name == "List" then s.makeRow, s.update = select(4, ...), select(5, ...) end
    return s
  end
end })
local home = { items = {}, watch = {} }
-- a share code is data: it never goes through the translator (in another language a
-- list name that reads like a text with parts, "%s for %s", could be rewritten, and the
-- code would no longer match its checksum)
local translatedCodes = 0
function fi.Tr(s)
  if type(s) == "string" and s:find("^GTWL%d") then translatedCodes = translatedCodes + 1; return "TRANSLATED" end
  return s
end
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
local printed = {}
function fi:Print(fmt, ...) printed[#printed + 1] = fmt:format(...) end
fi.Ladder = setmetatable({}, { __index = function() return function() return {} end end })
fi.load("UI/ChartView")
fi.load("UI/Chart")
fi.load("UI/Profile")
local T = fi.ChartTab
T:Build(stub())
T.DrawDepth = function() end -- (the depth panel and ladder: not what this tests)
local tab = T.frame
local A = fi.Alerts

local function join(t) return table.concat(t, ",") end
local function shown() return join(T.watch) end
local function pickerTexts()
  local out = {}
  for i, e in ipairs(tab.listPicker.entries) do out[i] = e[1] end
  return join(out)
end
local function click(b) b.scripts.OnClick(b) end
local d = tab.listDialog

-- two lists: Watchlist with 2589 and 2592, Flips with 2592 and 2770
A:Watch(2589)
A:Watch(2592)
A:CreateWatchlist("Flips")
A:SetActiveWatchlist("Flips")
A:Watch(2592)
A:Watch(2770)
T:Refresh()
assert(pickerTexts() == "Watchlist (2),Flips (2)", pickerTexts())
assert(tab.listPicker.value == "Flips")
assert(shown() == "2592,2770" or shown() == "2770,2592", shown())

-- switching lists in the picker
tab.listPicker.scripts.OnPick("Watchlist")
assert(A:ActiveWatchlist() == "Watchlist")
assert(shown() == "2589,2592" or shown() == "2592,2589", shown())

-- the add box (Enter) puts the item on the list being viewed
local addBox
for _, f in ipairs(frames) do if f.placeholder == "Add item or shift-click" then addBox = f end end
assert(addBox, "add box found")
A:SetActiveWatchlist("Watchlist")
addBox:SetText("3030")
addBox.scripts.OnEnterPressed(addBox)
assert(join(A:WatchlistItems("Watchlist")):find("3030"), join(A:WatchlistItems("Watchlist")))
assert(not join(A:WatchlistItems("Flips")):find("3030"), join(A:WatchlistItems("Flips")))

-- right-click a row: off the list being viewed only
local row = tab.watchList.makeRow(stub())
tab.watchList.update(row, 1)
local rowID = row.itemID
row.scripts.OnClick(row, "RightButton")
assert(not T:OnActiveList(rowID))
assert(A:IsWatched(rowID) == (rowID == 2592), "2592 is on Flips too")
local left = join(A:WatchlistItems("Watchlist"))
assert(not left:find(tostring(rowID)) and left:find("2592") and left:find("3030"), left)
assert(shown() == left or shown() == "3030,2592", shown())

-- the Watch toggle: on and off the viewed list only
A:SetActiveWatchlist("Flips")
T.itemID = 2589
assert(not T:OnActiveList(2589))
tab.watchBtn.onToggle(true)
assert(T:OnActiveList(2589))
T:Refresh()
-- the toggle shows on when the item is on the viewed list
assert(tab.watchBtn.on == true, tostring(tab.watchBtn.on))
tab.watchBtn.onToggle(false)
assert(not T:OnActiveList(2589) and not A:IsWatched(2589))
-- 2592 is on both: off Flips, still watched through Watchlist
T.itemID = 2592
tab.watchBtn.onToggle(false)
assert(not T:OnActiveList(2592) and A:IsWatched(2592))

-- New: a name, Create; the new list is picked
click(tab.listNew)
assert(d:IsShown() and d.mode == "new")
d.box:SetText("Herbs")
click(d.ok)
assert(not d:IsShown(), "closed after Create")
assert(A:ActiveWatchlist() == "Herbs", A:ActiveWatchlist())
-- a name already used: the dialog stays and says why
click(tab.listNew)
d.box:SetText("herbs")
click(d.ok)
assert(d:IsShown() and d.note.text == "There's already a watchlist called that.", tostring(d.note.text))
click(d.cancel)
assert(not d:IsShown())

-- Rename
click(tab.listRename)
assert(d.box:GetText() == "Herbs")
d.box:SetText("Herbs & ore")
d.box.scripts.OnEnterPressed()
assert(not d:IsShown())
assert(A:ActiveWatchlist() == "Herbs & ore", A:ActiveWatchlist())

-- Delete: asks first; the last list is refused
click(tab.listDelete)
assert(d:IsShown() and d.mode == "delete" and d.title.text == "Delete Herbs & ore?")
assert(d.ok:IsShown())
click(d.ok)
assert(not d:IsShown())
assert(join(A:WatchlistNames()) == "Watchlist,Flips", join(A:WatchlistNames()))
A:DeleteWatchlist("Flips")
click(tab.listDelete)
assert(d:IsShown() and not d.ok:IsShown(), "the last list: no Delete button")
assert(d.note.text == "The last watchlist can't be deleted.", tostring(d.note.text))
click(d.cancel)

-- Share: the code of the list being viewed
click(tab.listShare)
assert(d:IsShown() and d.codeBox:GetText() == A:ExportWatchlist("Watchlist"))
assert(d.note.text == "Ctrl+A then Ctrl+C to copy, then paste it to someone.")
click(d.cancel)

-- Import: a pasted code, Import; errors in plain words
A:CreateWatchlist("Ores")
A:AddToWatchlist("Ores", 2772)
local code = A:ExportWatchlist("Ores")
click(tab.listImport)
d.codeBox:SetText(code)
click(d.ok)
assert(d:IsShown() and d.note.text == "Watchlist added: Ores (2) (1 item).", tostring(d.note.text))
assert(A:ActiveWatchlist() == "Ores (2)")
-- done: the box is emptied and Import put away, so a second press can't add "Ores (3)"
assert(d.codeBox:GetText() == "" and not d.ok:IsShown(), "import put away after success")
assert(join(A:WatchlistNames()) == "Watchlist,Ores,Ores (2)", join(A:WatchlistNames()))
click(d.cancel)
click(tab.listImport)
assert(d.ok:IsShown(), "Import is back when the panel is opened again")
d.codeBox:SetText(code:sub(1, -3))
click(d.ok)
assert(d.note.text == "That isn't a working watchlist code: it may be cut off or changed. Copy the whole code again.", tostring(d.note.text))
d.codeBox:SetText("")
click(d.ok)
assert(d.note.text == "That isn't a working watchlist code: it may be cut off or changed. Copy the whole code again.", tostring(d.note.text))
d.codeBox:SetText((code:gsub("^GTWL1", "GTWL2")))
click(d.ok)
assert(d.note.text == "That watchlist code is from a newer Goonberg Terminal. Update to import it.", tostring(d.note.text))
click(d.cancel)

-- a rename dialog closes when another list is picked
click(tab.listRename)
assert(d:IsShown())
tab.listPicker.scripts.OnPick("Watchlist")
assert(not d:IsShown(), "dialog for the old list closed")

-- a name too long: the cap in the message is the one the lists use
click(tab.listNew)
d.box:SetText(string.rep("n", 40))
click(d.ok)
assert(d.note.text == ("That name is too long: %d letters at most."):format(A.LIST_NAME_MAX), tostring(d.note.text))
click(d.cancel)

-- a list with more items than one code takes: Share says so, with no code to copy
A:CreateWatchlist("Huge")
for i = 1, A.SHARE_ITEMS_MAX + 1 do A:AddToWatchlist("Huge", 90000 + i) end
A:SetActiveWatchlist("Huge")
click(tab.listShare)
assert(d:IsShown() and d.codeBox:GetText() == "" and not d.ok:IsShown())
assert(d.note.text:find("too many for one code", 1, true), tostring(d.note.text))
click(d.cancel)
A:DeleteWatchlist("Huge")

-- Share shows exactly the list's code, whatever its name looks like to the translator
A:CreateWatchlist("%s for %s")
A:AddToWatchlist("%s for %s", 2589)
A:SetActiveWatchlist("%s for %s")
click(tab.listShare)
assert(d.codeBox:GetText() == A:ExportWatchlist("%s for %s"), d.codeBox:GetText())
assert(select(2, A:ImportWatchlist(d.codeBox:GetText())) == "%s for %s (2)")
click(d.cancel)
A:DeleteWatchlist("%s for %s (2)")
A:DeleteWatchlist("%s for %s")

-- /goon watch export opens Share on that list
fi.UI = { Show = function() end }
assert(T:ShareList("Ores") == true)
assert(d:IsShown() and d.mode == "share" and A:ActiveWatchlist() == "Ores" and d.codeBox:GetText() == A:ExportWatchlist("Ores"))
assert(T:ShareList("Nope") == false)
click(d.cancel)

-- the panel: opaque (the window's colour, not the see-through panel colour), above the
-- list's scrollbar, and its name box isn't one shift-clicked item links go into
assert(d.widget == "Box")
assert(translatedCodes == 0, "a share code went through FI.Tr " .. translatedCodes .. " times")

print("ok")
