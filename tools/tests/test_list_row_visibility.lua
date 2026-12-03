-- New game frames start shown. A hovered row needs its item as soon as it is shown.
local noop = function() end
local methods = {
  SetPoint = noop, SetAllPoints = noop, SetColorTexture = noop, SetWidth = noop,
  SetHeight = noop, SetFrameLevel = noop, EnableMouseWheel = noop, EnableMouse = noop,
  SetScript = noop, SetShown = noop, GetFrameLevel = function() return 1 end,
  GetHeight = function() return 40 end,
}
function CreateFrame()
  return setmetatable({shown = true}, {__index = methods})
end
methods.CreateTexture = CreateFrame
function methods:Hide() self.shown = false end
function methods:Show()
  if not self.shown and self.enter then self:enter() end
  self.shown = true
end
local fi = {colors = {border = {}, muted = {}}}
assert(loadfile("UI/Widgets.lua"))("GoonbergTerminal", fi)
local w = fi.Widgets
w.Tex, w.RowHover = CreateFrame, noop
local items = {2447, 765}
local hovered
local list = w.List(nil, 2, 20, function()
  local row = CreateFrame()
  function row:enter() hovered = assert(self.itemID, "tooltip needs an item ID") end
  return row
end, function(row, index) row.itemID = items[index] end)

assert(not list.rows[1].shown, "an empty row can receive a hover before the first market build")
list:SetCount(1)
assert(hovered == 2447 and not list.rows[2].shown)
list:SetCount(0)
items[1] = 785
list:SetCount(1)
assert(hovered == 785, "reused row showed the previous item")
