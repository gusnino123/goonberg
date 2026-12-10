-- Goonberg Terminal: small UI building blocks. Where the game has its own piece (red
-- buttons, tabs, search boxes) we use it, so the addon looks like part of the game.
-- The flat look is the fallback for a client without those templates.
---@type string, GoonbergTerminal
local _, FI = ...
---@class GT.Widgets
local W = {}
FI.Widgets = W
local C = FI.colors

W.FONT = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
W.NUMFONT = "Fonts\\ARIALN.TTF"
W.BOLDFONT = W.FONT
local WHITE = "Interface\\Buttons\\WHITE8X8"
W.WHITE = WHITE
local NATIVE_BUTTON = "UIPanelButtonTemplate"
local NATIVE_DROPDOWN = "WowStyle1DropdownTemplate"

-- The skin (FI.SKINS in Core.lua), set at login before anything is built.
--   W.flat: draw everything ourselves, none of the game's templates or art
--   W.terminal: goonberg.io's take on the flat look (bands, key caps, inverse sort)
--   W.win95: Windows 95's take on it (3D edges, title bars)
--   W.light: a skin with dark text on light panels (Windows 95's own colours)
W.skin, W.flat, W.terminal, W.win95, W.light = FI.skin, false, false, false, false
-- Can the client load this font file? (a missing one leaves text with no font at all,
-- and setting text on that is an error: the skin's own files fall back to the game's)
local probes = 0
local function loads(path)
  if not path then return false end
  if not CreateFont then return true end
  probes = probes + 1
  local probe = CreateFont("GoonbergFontProbe" .. probes)
  probe:SetFont(path, 12, "")
  return probe:GetFont() ~= nil
end
function W.ApplySkin(skin)
  W.skin = skin
  W.flat, W.terminal = skin.flat and true or false, skin.terminal and true or false
  W.win95 = skin.win95 and true or false
  W.light = skin.light and true or false
  -- the skin's own colours for the 3D edges (a dark Windows has dark ones)
  for k, v in pairs(skin.bevel or {}) do
    local c = W.W95[k]
    if c then c[1], c[2], c[3] = v[1], v[2], v[3] end
  end
  local game = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
  W.FONT = loads(skin.font) and skin.font or game
  W.NUMFONT = loads(skin.numFont) and skin.numFont or (skin.font and W.FONT or "Fonts\\ARIALN.TTF")
  W.BOLDFONT = loads(skin.boldFont) and skin.boldFont or W.FONT
  -- Chinese (and the like) needs a font that has its characters: the skin's own fonts
  -- and Arial Narrow don't. The first of the game's fonts that actually draws them is
  -- used (W.CJKFont); with none, the language falls back to English (Locale.lua).
  local code = FI.Language and FI:Language()
  if code and FI.Locale.CJK[code] then
    local cjk = W.CJKFont()
    if cjk then W.FONT, W.NUMFONT, W.BOLDFONT = cjk, cjk, cjk end
  end
end

-- A font of the game's that draws Chinese characters, or nil. The game's own text
-- falls back to a Chinese font for Chinese characters (its fonts are families, one
-- file per alphabet): that file is asked for, so it's the one this client really has.
-- (A missing glyph draws as a box, which has a width too: measuring can't tell.)
local cjkFont
function W.CJKFont()
  if cjkFont ~= nil then return cjkFont or nil end
  cjkFont = false
  -- a Chinese client's own font draws them
  if GetLocale and (GetLocale() == "zhCN" or GetLocale() == "zhTW") and STANDARD_TEXT_FONT then
    cjkFont = STANDARD_TEXT_FONT
    return cjkFont
  end
  for _, name in ipairs({ "GameFontNormal", "GameFontHighlight", "GameFontHighlightSmall", "ChatFontNormal",
      "SystemFont_Shadow_Med1", "GameTooltipText" }) do
    local fo = _G[name]
    if fo and fo.GetFontObjectForAlphabet then
      local ok, member = pcall(fo.GetFontObjectForAlphabet, fo, "simplifiedchinese")
      local file = ok and member and member.GetFont and member:GetFont()
      if file then cjkFont = file; return cjkFont end
    end
  end
  return nil
end

-- Does the client have this Blizzard template? (making a frame from a missing one is an
-- error). Every template asked about here is for the game's look, so a flat skin says no
-- to all of them and gets the flat look throughout.
local templates = {}
---@param name string
---@return boolean
function W.HasTemplate(name)
  if W.flat then return false end
  if templates[name] == nil then
    if C_XMLUtil and C_XMLUtil.GetTemplateInfo then
      templates[name] = C_XMLUtil.GetTemplateInfo(name) ~= nil
    else
      templates[name] = DoesTemplateExist and DoesTemplateExist(name) and true or false
    end
  end
  return templates[name]
end

-- Does the client have this piece of interface art (an atlas)? (a flat skin uses none)
local function hasAtlas(name)
  if W.flat then return false end
  return C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(name) ~= nil
end

-- One of the game's interface sounds, by its SOUNDKIT name (skipped if the client lacks it)
---@param name string
function W.Sound(name)
  local id = SOUNDKIT and SOUNDKIT[name]
  if id then PlaySound(id) end
end

-- Does the client have the game's own UI pieces? (The flat look is for one without.)
function W.Native() return W.HasTemplate(NATIVE_BUTTON) end

-- Panels and cards get the game's tooltip edge (rounded, bevelled); the flat look, and
-- small tags (flat = true), get a 1px line. Colors can carry a 4th value, their alpha
-- (the see-through panel colors do). The plain border color means the tooltip's grey.
local PANEL_EDGE = "Interface\\Tooltips\\UI-Tooltip-Border"
local PANEL_GREY = { 0.62, 0.62, 0.62 }

-- Windows 95's 3D edges: rings of 1px lines just inside a frame's edge, each lit on the
-- top and left and shaded on the bottom and right (raised), or the other way round
-- (sunken). Each ring is { top-left colour, bottom-right colour }, outermost first.
local W95 = { white = { 1, 1, 1 }, light = { 0.875, 0.875, 0.875 }, shadow = { 0.5, 0.5, 0.5 }, black = { 0, 0, 0 }, navy = { 0, 0, 0.5 } }
W.W95 = W95
local BEVELS = {
  raised  = { { W95.white, W95.black }, { W95.light, W95.shadow } },  -- a button
  pressed = { { W95.black, W95.white }, { W95.shadow, W95.light } },  -- a button held down, or on
  window  = { { W95.light, W95.black }, { W95.white, W95.shadow } },  -- a window's frame
  sunken  = { { W95.shadow, W95.white }, { W95.black, W95.light } },  -- a list, a text field
  -- the default button (Enter presses it) has a black ring round it
  default = { { W95.black, W95.black }, { W95.white, W95.black }, { W95.light, W95.shadow } },
  defaultPressed = { { W95.black, W95.black }, { W95.shadow, W95.shadow } },
}
function W.Bevel(f, kind)
  local bv = { rings = {} }
  for i = 1, 3 do
    local o = i - 1
    local top, left = f:CreateTexture(nil, "BORDER", nil, 7), f:CreateTexture(nil, "BORDER", nil, 7)
    local bottom, right = f:CreateTexture(nil, "BORDER", nil, 7), f:CreateTexture(nil, "BORDER", nil, 7)
    top:SetPoint("TOPLEFT", o, -o); top:SetPoint("TOPRIGHT", -o - 1, -o); top:SetHeight(1)
    left:SetPoint("TOPLEFT", o, -o); left:SetPoint("BOTTOMLEFT", o, o + 1); left:SetWidth(1)
    bottom:SetPoint("BOTTOMLEFT", o, o); bottom:SetPoint("BOTTOMRIGHT", -o, o); bottom:SetHeight(1)
    right:SetPoint("TOPRIGHT", -o, -o); right:SetPoint("BOTTOMRIGHT", -o, o); right:SetWidth(1)
    bv.rings[i] = { top, left, bottom, right }
  end
  function bv:Set(k)
    if self.kind == k then return end
    self.kind = k
    local rings = BEVELS[k]
    for i, r in ipairs(self.rings) do
      local ring = rings[i]
      for j, t in ipairs(r) do
        if ring then
          local c = ring[j <= 2 and 1 or 2]
          t:SetColorTexture(c[1], c[2], c[3], 1)
          t:Show()
        else
          t:Hide()
        end
      end
    end
  end
  bv:Set(kind)
  return bv
end

function W.Box(parent, bg, border, alpha, flat)
  local f = CreateFrame("Frame", nil, parent, "BackdropTemplate")
  bg = bg or C.panel
  border = border or C.border
  f.isPanel = true -- the layout check (/goon layout) keeps content inside it
  -- Windows 95: the window gets its frame, panels the sunken edge of a list view (small
  -- tags keep their 1px line). The edge sits above the panel's content, as below.
  if W.win95 and (bg == C.window or not flat) then
    f:SetBackdrop({ bgFile = WHITE })
    f:SetBackdropColor(bg[1], bg[2], bg[3], alpha or bg[4] or 1)
    -- (not f.edge: that's the game's own edge, and the P&L card dresses it in gold)
    local rim = CreateFrame("Frame", nil, f)
    rim:SetAllPoints()
    rim:SetFrameLevel(f:GetFrameLevel() + 20)
    f.rim = rim
    f.bevel = W.Bevel(rim, bg == C.window and "window" or "sunken")
    function f:SetBackdropBorderColor() end -- (the bevel is its edge)
    return f
  end
  if flat or not W.Native() then
    f:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
    f:SetBackdropColor(bg[1], bg[2], bg[3], alpha or bg[4] or 1)
    f:SetBackdropBorderColor(border[1], border[2], border[3], border[4] or 1)
    return f
  end
  f:SetBackdrop({ bgFile = WHITE, insets = { left = 3, right = 3, top = 3, bottom = 3 } })
  f:SetBackdropColor(bg[1], bg[2], bg[3], alpha or bg[4] or 1)
  -- the edge is its own frame above the panel's content, so a table header or a row
  -- running to the panel's side can't cover it
  local edge = CreateFrame("Frame", nil, f, "BackdropTemplate")
  edge:SetAllPoints()
  edge:SetFrameLevel(f:GetFrameLevel() + 20)
  edge:SetBackdrop({ edgeFile = PANEL_EDGE, edgeSize = 14 })
  local c = border == C.border and PANEL_GREY or border
  edge:SetBackdropBorderColor(c[1], c[2], c[3], c[4] or 1)
  f.edge = edge
  function f:SetBackdropBorderColor(r, g, b, a) self.edge:SetBackdropBorderColor(r, g, b, a) end
  return f
end

function W.Tex(parent, color, alpha, layer)
  local t = parent:CreateTexture(nil, layer or "ARTWORK")
  t:SetColorTexture(color[1], color[2], color[3], alpha or color[4] or 1)
  return t
end

-- Nothing smaller than 11: below that the game's fonts get hard to read
W.MIN_SIZE = 11
-- The sizes the tabs use, so the same kind of text is the same size everywhere
W.SIZE = {
  cell = 13,    -- numbers and names in a table row
  label = 12,   -- headings, column headers, a dropdown's label
  hint = 11,    -- notes and explanations, in grey
}

-- Named font objects ("GoonbergNum14", "GoonbergText12"...), one per typeface, size and
-- outline. Every piece of text of a kind shares one, with the game's small drop shadow
-- (none in a skin without glows).
local fonts = {}
local function shade(f)
  if W.skin.shadow == false then
    f:SetShadowOffset(0, 0)
    f:SetShadowColor(0, 0, 0, 0)
  else
    f:SetShadowOffset(1, -1)
    f:SetShadowColor(0, 0, 0, 1)
  end
end
---@param size number
---@param num boolean?  the number font (Arial Narrow, whose digits all have one width)
---@param flags string?  "OUTLINE" and the like
---@param bold boolean?  the skin's bold face (the game font has one weight: the same)
function W.Font(size, num, flags, bold)
  flags = flags or ""
  -- (the skin's own fonts get their own names: one made before the skin was set stays as it was)
  local name = ("Goonberg%s%s%d%s"):format(W.skin.font and "Skin" or "", bold and "Bold" or num and "Num" or "Text", size, (flags:gsub("%W", "")))
  local f = fonts[name]
  if f == nil then
    f = CreateFont and CreateFont(name) or false
    if f then
      f:SetFont(bold and W.BOLDFONT or num and W.NUMFONT or W.FONT, size, flags)
      shade(f)
    end
    fonts[name] = f
  end
  return f or nil
end

-- The size text of a kind is drawn at. The terminal has one size for everything up to
-- 14 (hierarchy by colour, not size); bigger figures keep theirs.
function W.Size(size, num)
  size = math.max(size or 12, W.MIN_SIZE)
  if W.skin.size then return size <= 14 and W.skin.size or size end
  -- Arial Narrow runs small next to the game font: one point up keeps numbers level with words
  if num then size = size + 1 end
  return size
end

-- Windows 95 has black text on grey and white. The tabs were made for a dark window, so
-- their light colours (greys, the game's gold, bright greens, item colours in |c codes)
-- are darkened as they're set: a light grey turns dark grey, a bright colour keeps its
-- hue at about half the brightness. Dark colours are kept. fs.raw = true keeps a colour
-- as given (white on a navy title bar).
local function ink(r, g, b)
  if 0.299 * r + 0.587 * g + 0.114 * b <= 0.5 then return r, g, b end
  local hi, lo = math.max(r, g, b), math.min(r, g, b)
  if hi - lo < 0.15 then
    local v = 1.05 - hi
    return v, v, v
  end
  local k = 0.55 / hi
  return r * k, g * k, b * k
end
-- the game's gold, its green and red, and the link blue: Windows' own colours for them
local inked = { ffd100 = "000080", ["66c761"] = "008000", ff7366 = "b00000", ["66adff"] = "0000c0" }
local function inkCode(alpha, hex)
  hex = hex:lower()
  local out = inked[hex]
  if not out then
    local r, g, b = ink(tonumber(hex:sub(1, 2), 16) / 255, tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255)
    out = ("%02x%02x%02x"):format(math.floor(r * 255 + 0.5), math.floor(g * 255 + 0.5), math.floor(b * 255 + 0.5))
    inked[hex] = out
  end
  return "|c" .. alpha .. out
end
local function darkText(fs)
  local setColor, setText = fs.SetTextColor, fs.SetText
  function fs:SetTextColor(r, g, b, a)
    if not self.raw then r, g, b = ink(r, g, b) end
    setColor(self, r, g, b, a)
  end
  function fs:SetText(t)
    if not self.raw and type(t) == "string" and t:find("|c", 1, true) then
      t = t:gsub("|c(%x%x)(%x%x%x%x%x%x)", inkCode)
    end
    setText(self, t)
  end
end

function W.Text(parent, size, color, num, flags, bold)
  local fs = parent:CreateFontString(nil, "OVERLAY")
  if W.light then darkText(fs) end
  size = W.Size(size, num)
  local font = W.Font(size, num, flags, bold)
  if font then
    fs:SetFontObject(font)
  else
    fs:SetFont(bold and W.BOLDFONT or num and W.NUMFONT or W.FONT, size, flags or "")
    shade(fs)
  end
  color = color or C.text
  fs:SetTextColor(color[1], color[2], color[3])
  fs:SetJustifyH("LEFT")
  fs:SetWordWrap(false)
  return fs
end

-- The game's red button, a little shorter than asked so it sits centered in the same row.
-- A selected one (in a group of choices) is lit up with white text.
-- Only PreClick and On* scripts the template doesn't use are set here: the template
-- swaps its own textures in OnMouseDown/OnDisable and friends.
local function nativeButton(parent, label, width, height)
  local b = CreateFrame("Button", nil, parent, NATIVE_BUTTON)
  b.native = true
  b:SetHeight(math.max(20, (height or 26) - 4))
  b:SetText(FI.Tr(label or ""))
  b.label = b:GetFontString() or b.Text
  b:SetWidth(width or math.max(40, b:GetTextWidth() + 24))
  function b:SetSelected(on)
    self.selected = on
    self:Refresh()
  end
  function b:SetLabel(text)
    self:SetText(FI.Tr(text))
  end
  function b:Refresh()
    if self.selected then
      self:LockHighlight()
      self:SetNormalFontObject(GameFontHighlight)
    else
      self:UnlockHighlight()
      self:SetNormalFontObject(GameFontNormal)
    end
  end
  b:SetScript("PreClick", function() W.Sound("IG_MAINMENU_OPTION") end)
  return b
end

-- A button. Uses the game's red button when the client has it; otherwise flat, with
-- style: "gold" (filled), "pill" (outlined, gold when selected), "seg" (segment), "ghost"
function W.Button(parent, label, width, height, style)
  if W.HasTemplate(NATIVE_BUTTON) then
    local nb = nativeButton(parent, label, width, height)
    nb.style = style or "ghost"
    return nb
  end
  local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
  b:SetSize(width or 80, height or 26)
  b:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
  b.style = style or "ghost"
  -- the terminal's buttons are bold, like the site's
  b.label = W.Text(b, 12, C.soft, nil, nil, W.terminal)
  b.label:SetPoint("CENTER")
  b.label:SetJustifyH("CENTER")
  b.label:SetText(FI.Tr(label or ""))
  if not width then b:SetWidth(math.max(40, b.label:GetStringWidth() + 22)) end
  if W.win95 then
    -- where the label sits (a held button's moves a pixel down and right, as in Windows)
    b.labelAt = { "CENTER", 0 }
    if b.style == "combo" or b.style == "item" then
      b.labelAt = { "LEFT", 5 }
      b.label:SetJustifyH("LEFT")
    end
    if b.style ~= "item" then b.bevel = W.Bevel(b, "raised") end
    b:SetScript("OnMouseDown", function(self) self.down = self:IsEnabled() or nil; self:Refresh() end)
    b:SetScript("OnMouseUp", function(self) self.down = nil; self:Refresh() end)
  end

  function b:SetSelected(on)
    self.selected = on
    self:Refresh()
  end
  function b:SetLabel(text)
    self.label:SetText(FI.Tr(text))
  end
  function b:Refresh()
    local s, hover, on = self.style, self:IsMouseOver(), self.selected
    local bg, bd, tx, ba = C.panel, C.border, C.soft, 0 -- luacheck: ignore 311 (fallback if a style misses one)
    if W.win95 then
      -- silver with 3D edges, pushed in while held or while on; a menu's rows are flat
      -- and turn navy under the mouse; a dropdown's face is a sunken white field
      local kind
      bg, tx, ba = C.raised, self:IsEnabled() and C.text or C.muted, 1
      if s == "item" then
        bg, tx, ba = C.band, hover and C.bandText or C.text, hover and 1 or 0
      elseif s == "combo" then
        bg, kind = C.sunken, "sunken"
      else
        local held = (self.down and hover) or on
        if s == "gold" or s == "go" then
          kind = held and "defaultPressed" or "default"
        else
          kind = held and "pressed" or "raised"
        end
      end
      self:SetBackdropColor(bg[1], bg[2], bg[3], ba)
      self:SetBackdropBorderColor(0, 0, 0, 0)
      if self.bevel and kind then self.bevel:Set(kind) end
      local push = (kind == "pressed" or kind == "defaultPressed") and 1 or 0
      self.label:ClearAllPoints()
      self.label:SetPoint(self.labelAt[1], self.labelAt[2] + push, -push)
      if s == "combo" then self.label:SetPoint("RIGHT", -22, 0) end
      self.label.raw = (s == "item" and hover) or nil
      self.label:SetTextColor(tx[1], tx[2], tx[3])
      return
    end
    if W.terminal then
      -- goonberg.io's buttons: square fills, no edges; inverse amber for the one that's on
      local off = not self:IsEnabled()
      if s == "gold" or s == "go" then
        local fill, ink = C.gold, C.onAccent
        if s == "go" then fill, ink = C.go, C.goText end
        bg, tx, ba = fill, ink, hover and 0.85 or 1
      elseif on then
        bg, tx, ba = C.gold, C.onAccent, 1
      elseif s == "seg" then
        bg, tx, ba = C.text, C.gold, hover and 0.08 or 0
      else -- ghost and pill: dark grey, white text that turns amber under the mouse
        bg, tx, ba = C.raised, hover and C.gold or C.text, 1
      end
      if off then bg, tx, ba = C.raised, C.muted, 1 end
      self:SetBackdropColor(bg[1], bg[2], bg[3], ba)
      self:SetBackdropBorderColor(0, 0, 0, 0)
      self.label:SetTextColor(tx[1], tx[2], tx[3])
      return
    end
    if s == "go" then s = "gold" end
    if s == "gold" then
      bg, bd, tx, ba = C.gold, C.gold, { 0.08, 0.07, 0.04 }, hover and 0.85 or 1
      if not self:IsEnabled() then bg, bd, tx, ba = C.raised, C.border, C.muted, 1 end
    elseif s == "pill" then
      if on then bg, bd, tx, ba = C.gold, C.gold, { 0.08, 0.07, 0.04 }, 1
      else bg, bd, tx, ba = C.raised, hover and C.muted or C.border, C.soft, hover and 1 or 0 end
    elseif s == "seg" then
      bd = on and C.raised or C.panel
      bg, tx, ba = C.raised, on and C.text or C.muted, on and 1 or (hover and 0.5 or 0)
      if not on then bd = C.panel end
    else
      bg, bd, tx, ba = C.raised, hover and C.muted or C.border, hover and C.text or C.soft, hover and 1 or 0
    end
    self:SetBackdropColor(bg[1], bg[2], bg[3], ba)
    self:SetBackdropBorderColor(bd[1], bd[2], bd[3], (s == "seg") and 0 or 1)
    self.label:SetTextColor(tx[1], tx[2], tx[3])
  end
  b:SetScript("OnEnter", b.Refresh)
  b:SetScript("OnLeave", b.Refresh)
  b:SetScript("OnEnable", b.Refresh)
  b:SetScript("OnDisable", b.Refresh)
  b:Refresh()
  return b
end

-- The game's small tabs (the kind that sit on top of a panel), bottoms on the group's
-- bottom edge. Same interface as W.Choice. A selected tab is disabled, so it can't be re-clicked.
local NATIVE_SUBTAB = "TabButtonTemplate"
local function nativeTabs(parent, values, onPick, height)
  local g = CreateFrame("Frame", nil, parent)
  g.buttons, g.native = {}, true
  local x, prev = 0, nil
  for _, v in ipairs(values) do
    local t = CreateFrame("Button", nil, g, NATIVE_SUBTAB)
    t.native = true
    t:SetText(FI.Tr(v))
    t:SetScript("OnShow", function(self)
      PanelTemplates_TabResize(self, 10, nil, 60)
      if self.selected then PanelTemplates_SelectTab(self) else PanelTemplates_DeselectTab(self) end
    end)
    t:GetScript("OnShow")(t)
    if prev then
      t:SetPoint("BOTTOMLEFT", prev, "BOTTOMRIGHT", 4, 0)
      x = x + 4
    else
      t:SetPoint("BOTTOMLEFT", g, "BOTTOMLEFT", 0, 0)
    end
    x = x + t:GetWidth()
    t:SetScript("OnClick", function()
      W.Sound("IG_MAINMENU_OPTION")
      g:Select(v)
      onPick(v)
    end)
    function t:SetSelected(on)
      self.selected = on
      if on then PanelTemplates_SelectTab(self) else PanelTemplates_DeselectTab(self) end
    end
    g.buttons[v] = t
    prev = t
  end
  g:SetSize(math.max(1, x), height or 32)
  function g:Select(value)
    self.value = value
    for v, t in pairs(self.buttons) do t:SetSelected(v == value) end
  end
  return g
end

-- Can the game's small tabs be built and switched here? (tried once: an old client's
-- tab code wants named frames)
local subTabsOK
local function subTabsWork()
  if subTabsOK == nil then
    subTabsOK = W.HasTemplate(NATIVE_SUBTAB) and PanelTemplates_TabResize and PanelTemplates_SelectTab
      and pcall(function()
        local t = CreateFrame("Button", nil, UIParent, NATIVE_SUBTAB)
        t:Hide()
        PanelTemplates_TabResize(t, 10, nil, 60)
        PanelTemplates_SelectTab(t)
        PanelTemplates_DeselectTab(t)
      end) or false
  end
  return subTabsOK
end

-- ---------------------------------------------------------------------------
-- The window's sidebar: buttons in groups with a heading each, drawn like the category
-- list on the left of the game's Auction House. That list loads only with the Auction
-- House, so its art is used here, not its template.
-- ---------------------------------------------------------------------------
local NAV_W, NAV_H, NAV_PAD = 132, 22, 7
local NAV_ATLAS = "auctionhouse-nav-button"
W.NAV_WIDTH = NAV_W + NAV_PAD * 2

-- The terminal's sidebar button: an amber key cap with its number, then the label in
-- amber; the current one on dark grey with white text, like the site's function keys.
local function keyButton(parent, label, n)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(NAV_W, NAV_H)
  local bg = W.Tex(b, C.raised, 1, "BACKGROUND")
  bg:SetAllPoints()
  bg:Hide()
  local hl = W.Tex(b, C.text, 0.06, "BORDER")
  hl:SetAllPoints()
  hl:Hide()
  local cap = W.Tex(b, C.gold, 1, "ARTWORK")
  cap:SetSize(16, 16)
  cap:SetPoint("LEFT", 6, 0)
  local num = W.Text(b, 11, C.onAccent, nil, nil, true)
  num:SetPoint("CENTER", cap, "CENTER", 0, 0)
  num:SetText(FI.Tr(tostring(n % 10)))
  local text = W.Text(b, W.SIZE.label, C.gold)
  text:SetPoint("LEFT", cap, "RIGHT", 7, 0)
  text:SetPoint("RIGHT", -6, 0)
  text:SetText(FI.Tr(label))
  b:SetScript("OnEnter", function(self) if not self.selected then hl:Show() end end)
  b:SetScript("OnLeave", function() hl:Hide() end)
  function b:SetSelected(on)
    self.selected = on
    bg:SetShown(on)
    if on then hl:Hide() end
    local c = on and C.text or C.gold
    text:SetTextColor(c[1], c[2], c[3])
  end
  return b
end

local function navButton(parent, label, n)
  if W.terminal then return keyButton(parent, label, n) end
  if W.win95 then
    -- a row of Windows buttons, labels at the left; the current one stays pushed in
    local b = W.Button(parent, label, NAV_W, NAV_H, "seg")
    b.labelAt = { "LEFT", 9 }
    b.label:SetJustifyH("LEFT")
    b:Refresh()
    return b
  end
  local b = CreateFrame("Button", nil, parent)
  b.native = true
  b:SetSize(NAV_W, NAV_H)
  local function tex(layer, atlas, file)
    local t = b:CreateTexture(nil, layer)
    if hasAtlas(atlas) then t:SetAtlas(atlas, false) else t:SetTexture(file) end
    return t
  end
  local bg = tex("BACKGROUND", NAV_ATLAS, "Interface\\AuctionFrame\\UI-AuctionFrame-FilterBg")
  bg:SetPoint("TOPLEFT", -2, 0)
  if hasAtlas(NAV_ATLAS) then
    -- the art is taller than the button it's for (32 for 21): its shadow hangs below
    bg:SetSize(NAV_W + 4, NAV_H * 32 / 21)
  else
    bg:SetTexCoord(0, 0.53125, 0, 0.625)
    bg:SetSize(NAV_W + 4, NAV_H)
  end
  local sel = tex("BORDER", NAV_ATLAS .. "-select", "Interface\\PaperDollInfoFrame\\UI-Character-Tab-Highlight")
  sel:SetAllPoints()
  sel:SetBlendMode("ADD")
  sel:Hide()
  -- shown by hand: the HIGHLIGHT layer would draw over the label
  local hl = tex("BORDER", NAV_ATLAS .. "-highlight", "Interface\\PaperDollInfoFrame\\UI-Character-Tab-Highlight")
  hl:SetAllPoints()
  hl:SetBlendMode(hasAtlas(NAV_ATLAS .. "-highlight") and "BLEND" or "ADD")
  hl:Hide()
  b:SetScript("OnEnter", function() hl:Show() end)
  b:SetScript("OnLeave", function() hl:Hide() end)
  local text = W.Text(b, W.SIZE.label, C.gold)
  text:SetPoint("LEFT", 10, 0)
  text:SetPoint("RIGHT", -6, 0)
  text:SetText(FI.Tr(label))
  function b:SetSelected(on)
    self.selected = on
    sel:SetShown(on)
    local c = on and { 1, 1, 1 } or C.gold
    text:SetTextColor(c[1], c[2], c[3])
  end
  return b
end

-- groups: { { "Heading", { { key, label }, ... } }, ... }. onPick(key), g:Select(key)
function W.Sidebar(parent, groups, onPick)
  local g = CreateFrame("Frame", nil, parent, W.HasTemplate("InsetFrameTemplate") and "InsetFrameTemplate" or nil)
  g.isPanel = true
  g.buttons = {}
  g:SetWidth(W.NAV_WIDTH)
  if hasAtlas("auctionhouse-background-categories") then
    local bg = g:CreateTexture(nil, "BACKGROUND", nil, 2)
    bg:SetAtlas("auctionhouse-background-categories", false)
    bg:SetPoint("TOPLEFT", 3, -3)
    bg:SetPoint("BOTTOMRIGHT", -3, 3)
  end
  if W.win95 then
    -- an etched line between the sidebar and the body: grey, then white
    for i, c in ipairs({ W95.shadow, W95.white }) do
      local rule = W.Tex(g, c, 1, "BORDER")
      rule:SetPoint("TOPRIGHT", i - 2, 0); rule:SetPoint("BOTTOMRIGHT", i - 2, 0); rule:SetWidth(1)
    end
  elseif W.flat then
    -- no inset art: the sidebar is a column of the window, ruled off from the body
    local rule = W.Tex(g, C.border, 1, "BORDER")
    rule:SetPoint("TOPRIGHT"); rule:SetPoint("BOTTOMRIGHT"); rule:SetWidth(1)
  end
  local y, n = -10, 0
  for _, group in ipairs(groups) do
    local head = W.Heading(g, group[1])
    if W.terminal then head:SetTextColor(C.muted[1], C.muted[2], C.muted[3]) end -- the keys are the amber
    head:SetPoint("TOPLEFT", NAV_PAD + 2, y)
    y = y - 19
    for _, entry in ipairs(group[2]) do
      local key = entry[1]
      n = n + 1
      local b = navButton(g, entry[2], n)
      b:SetPoint("TOPLEFT", NAV_PAD, y)
      y = y - NAV_H - 2
      b:SetScript("OnClick", function(self)
        if self.selected then return end
        W.Sound("IG_CHARACTER_INFO_TAB")
        g:Select(key)
        onPick(key)
      end)
      g.buttons[key] = b
    end
    y = y - 6
  end
  function g:Select(key)
    self.value = key
    for k, b in pairs(self.buttons) do b:SetSelected(k == key) end
  end
  return g
end

-- A group of mutually exclusive buttons. onPick(value)
-- style: "seg" (a view switch: the game's small tabs), or a button style for a row of buttons
function W.Choice(parent, values, style, onPick, height)
  if style == "seg" and subTabsWork() then
    return nativeTabs(parent, values, onPick, height)
  end
  local native = W.HasTemplate(NATIVE_BUTTON)
  local g = CreateFrame("Frame", nil, parent, "BackdropTemplate")
  g.buttons = {}
  local x = 0
  local inset = (style == "seg" and not native and not W.terminal and not W.win95) and 3 or 0
  local gap
  if native then
    gap = (style == "seg") and 2 or 4
  else
    gap = (style == "seg") and 2 or 6
  end
  if inset > 0 then
    g:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
    g:SetBackdropColor(C.bg[1], C.bg[2], C.bg[3], 1)
    g:SetBackdropBorderColor(C.border[1], C.border[2], C.border[3], 1)
    x = inset
  end
  for _, v in ipairs(values) do
    local b = W.Button(g, v, nil, (height or 26) - inset * 2, style)
    b:SetPoint("LEFT", g, "LEFT", x, 0)
    b:SetScript("OnClick", function() g:Select(v); onPick(v) end)
    x = x + b:GetWidth() + gap
    g.buttons[v] = b
  end
  g:SetSize(math.max(1, x - gap + inset), height or 26)
  function g:Select(value)
    self.value = value
    for v, b in pairs(self.buttons) do b:SetSelected(v == value) end
  end
  return g
end

-- An on/off option: the game's checkbox with its label to the right (click either),
-- or a pill button in the flat look. onToggle(on). t:SetOn(on), t.on
function W.Toggle(parent, label, onToggle)
  if W.Native() and W.HasTemplate("UICheckButtonTemplate") then
    local t = CreateFrame("Frame", nil, parent)
    local cb = CreateFrame("CheckButton", nil, t, "UICheckButtonTemplate")
    cb:SetSize(24, 24)
    cb:SetPoint("LEFT", -2, 0)
    local own = cb.Text or cb.text
    if own then own:SetText("") end
    t.check = cb
    t.label = W.Text(t, W.SIZE.label, C.text)
    t.label:SetPoint("LEFT", cb, "RIGHT", 1, 0)
    function t:SetLabel(text)
      self.label:SetText(FI.Tr(text))
      local w = math.ceil(self.label:GetStringWidth() or 0)
      self:SetSize(22 + 1 + w + 4, 24)
      cb:SetHitRectInsets(0, -(w + 4), 0, 0) -- the label clicks too
    end
    function t:SetOn(on)
      self.on = on and true or false
      cb:SetChecked(self.on)
    end
    cb:SetScript("OnClick", function(self)
      W.Sound(self:GetChecked() and "IG_MAINMENU_OPTION_CHECKBOX_ON" or "IG_MAINMENU_OPTION_CHECKBOX_OFF")
      t.on = self:GetChecked() and true or false
      onToggle(t.on)
    end)
    -- tooltips set on the toggle show from the box as well
    cb:SetScript("OnEnter", function() local f = t:GetScript("OnEnter"); if f then f(t) end end)
    cb:SetScript("OnLeave", function() local f = t:GetScript("OnLeave"); if f then f(t) end end)
    t:SetLabel(label)
    return t
  end
  if W.win95 then
    -- Windows' checkbox: a small sunken white box with a black tick, the label beside it
    local t = CreateFrame("Button", nil, parent)
    local box = CreateFrame("Frame", nil, t, "BackdropTemplate")
    box:SetSize(13, 13)
    box:SetPoint("LEFT", 1, 0)
    box:SetBackdrop({ bgFile = WHITE })
    box:SetBackdropColor(C.sunken[1], C.sunken[2], C.sunken[3], 1)
    W.Bevel(box, "sunken")
    local tick = CreateFrame("Frame", nil, box)
    tick:SetAllPoints()
    local a, b2 = W.Line(tick, C.text, 2), W.Line(tick, C.text, 2)
    if a then
      a:SetStartPoint("TOPLEFT", tick, 3, -6); a:SetEndPoint("TOPLEFT", tick, 5.5, -9)
      b2:SetStartPoint("TOPLEFT", tick, 5.5, -9); b2:SetEndPoint("TOPLEFT", tick, 10, -3.5)
    else
      local x = W.Text(tick, 11, C.text, nil, nil, true)
      x:SetPoint("CENTER", 0, 0)
      x:SetText("x")
    end
    t.label = W.Text(t, W.SIZE.label, C.text)
    t.label:SetPoint("LEFT", box, "RIGHT", 6, 0)
    function t:SetLabel(text)
      self.label:SetText(FI.Tr(text))
      self:SetSize(13 + 6 + math.ceil(self.label:GetStringWidth() or 0) + 4, 24)
    end
    function t:SetOn(on)
      self.on = on and true or false
      tick:SetShown(self.on)
    end
    t.SetSelected = t.SetOn
    t:SetScript("OnClick", function(self)
      self:SetOn(not self.on)
      W.Sound(self.on and "IG_MAINMENU_OPTION_CHECKBOX_ON" or "IG_MAINMENU_OPTION_CHECKBOX_OFF")
      onToggle(self.on)
    end)
    t:SetLabel(label)
    t:SetOn(false)
    return t
  end
  local b = W.Button(parent, label, nil, 24, "pill")
  function b:SetOn(on)
    self.on = on and true or false
    self:SetSelected(self.on)
  end
  b:SetScript("OnClick", function(self) self:SetOn(not self.on); onToggle(self.on) end)
  return b
end

-- The arrow on a flat dropdown: the game's little arrow, or a chevron in the terminal
function W.DropArrow(dd)
  if W.win95 then
    -- a combo box's button: a small raised square in the field with a black arrow
    local box = CreateFrame("Frame", nil, dd, "BackdropTemplate")
    box:SetPoint("TOPRIGHT", -2, -2)
    box:SetPoint("BOTTOMRIGHT", -2, 2)
    box:SetWidth(17)
    box:SetBackdrop({ bgFile = WHITE })
    box:SetBackdropColor(C.raised[1], C.raised[2], C.raised[3], 1)
    W.Bevel(box, "raised")
    local ch = W.Chevron(box)
    ch:SetPoint("CENTER", 0, -1)
    ch:SetDown(true)
    for _, l in ipairs({ ch.a or false, ch.b or false }) do
      if l then l:SetColorTexture(C.text[1], C.text[2], C.text[3], 1) end
    end
    return box
  end
  if W.terminal then
    local ch = W.Chevron(dd)
    ch:SetPoint("RIGHT", -8, 0)
    ch:SetDown(true)
    return ch
  end
  local arrow = dd:CreateTexture(nil, "OVERLAY")
  arrow:SetTexture("Interface\\Buttons\\Arrow-Down-Up")
  arrow:SetSize(12, 12)
  arrow:SetPoint("RIGHT", -6, -2)
  return arrow
end

-- A dropdown for picking one of several options (a filter, a time frame). It stays the
-- same width whatever is picked, so a row of them can't run off its panel the way a row
-- of buttons can. The game's own dropdown when the client has it; else a button that
-- opens a list. Same interface as W.Choice: g:Select(value), g.value.
--   entries: strings, or { text, value } when the text shown differs from the value
--   label: optional text to its left, part of the returned frame
--   emptyText: shown when the value isn't one of the entries (a chart zoomed by hand)
function W.Dropdown(parent, entries, onPick, width, label, emptyText, labelWidth)
  local g = CreateFrame("Frame", nil, parent)
  g.isDropdown, g.emptyText = true, emptyText or ""
  local x = 0
  if label then
    g.label = W.Text(g, 12, C.soft)
    g.label:SetText(FI.Tr(label))
    g.label:SetPoint("LEFT")
    -- (labelWidth: the same for the dropdowns of a column, so their boxes line up)
    x = math.max(labelWidth or 0, math.ceil(g.label:GetStringWidth() or 0)) + 8
  end

  local function find(value)
    for _, e in ipairs(g.entries or {}) do if e.value == value then return e end end
  end
  local function pick(value)
    g.value = value
    if not g.native then g:UpdateText() end -- the game's dropdown updates its own text
    -- while the game's menu is still handling the click, don't rebuild it from inside
    -- onPick (a refresh that calls g:Select)
    g.picking = true
    local ok, err = pcall(onPick, value)
    g.picking = nil
    if not ok then geterrorhandler()(err) end
  end

  local dd
  if W.HasTemplate(NATIVE_DROPDOWN) and MenuUtil and MenuUtil.CreateRadioMenu then
    dd = CreateFrame("DropdownButton", nil, g, NATIVE_DROPDOWN)
    dd.native, g.native = true, true
    if dd.SetDefaultText then dd:SetDefaultText(g.emptyText) end
  else
    dd = W.Button(g, "", width, 26, W.win95 and "combo" or "pill")
    W.DropArrow(dd)
    -- the list of options, opened under the button
    local list = CreateFrame("Frame", nil, dd, "BackdropTemplate")
    list:SetFrameStrata("DIALOG")
    list:SetPoint("TOPLEFT", dd, "BOTTOMLEFT", 0, -2)
    list:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
    local lb = (W.terminal or W.win95) and C.sunken or { 0.05, 0.05, 0.05, 0.97 }
    list:SetBackdropColor(lb[1], lb[2], lb[3], lb[4] or 1)
    local le = W.win95 and W95.black or C.border
    list:SetBackdropBorderColor(le[1], le[2], le[3], 1)
    list.rows = {}
    list:Hide()
    g.list = list
    dd:SetScript("OnClick", function() list:SetShown(not list:IsShown()) end)
    g:SetScript("OnHide", function() list:Hide() end)
  end
  dd:SetWidth(width)
  dd:SetPoint("LEFT", g, "LEFT", x, 0)
  g.button = dd
  g:SetSize(x + width, math.max(26, dd:GetHeight() or 0))

  function g:UpdateText()
    local e = find(self.value)
    if self.native then
      dd:GenerateMenu() -- re-reads which option is picked and shows its text
      if not e and dd.Text and not dd.SetDefaultText then dd.Text:SetText(FI.Tr(self.emptyText)) end
    else
      dd:SetLabel(e and e.text or self.emptyText)
    end
  end

  function g:SetEntries(list)
    local es = {}
    for i, e in ipairs(list) do
      if type(e) == "table" then es[i] = { text = e[1], value = e[2] } else es[i] = { text = e, value = e } end
    end
    self.entries = es
    if self.native then
      local args = {}
      for i, e in ipairs(es) do args[i] = { e.text, e.value } end
      MenuUtil.CreateRadioMenu(dd, function(v) return v == g.value end, pick, unpack(args))
    else
      local rows = self.list.rows
      for i, e in ipairs(es) do
        local r = rows[i] or W.Button(self.list, "", width - 4, 22, "item")
        rows[i] = r
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", 2, -2 - (i - 1) * 22)
        r:SetLabel(e.text)
        r:SetScript("OnClick", function() self.list:Hide(); pick(e.value) end)
        r:Show()
      end
      for i = #es + 1, #rows do rows[i]:Hide() end
      self.list:SetSize(width, #es * 22 + 4)
    end
    self:UpdateText()
  end

  function g:Select(value)
    self.value = value
    if not (self.picking and self.native) then self:UpdateText() end
  end

  -- a tooltip on the dropdown: fn(tooltip) adds the lines
  function g:SetTooltip(fn)
    dd:HookScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
      fn(GameTooltip)
      GameTooltip:Show()
    end)
    dd:HookScript("OnLeave", GameTooltip_Hide)
  end

  g:SetEntries(entries)
  return g
end

-- A dropdown of checkboxes, for picking any number of options (categories to hide).
-- The menu stays open while you tick, on the game's dropdown and on the fallback.
--   isOn(value) -> bool; toggle(value) flips it; textFn() -> the button's text
function W.CheckDropdown(parent, entries, isOn, toggle, width, label, textFn)
  local g = CreateFrame("Frame", nil, parent)
  local x = 0
  if label then
    g.label = W.Text(g, 12, C.soft)
    g.label:SetText(FI.Tr(label))
    g.label:SetPoint("LEFT")
    x = math.ceil(g.label:GetStringWidth() or 0) + 8
  end
  local dd
  local native = W.HasTemplate(NATIVE_DROPDOWN) and MenuUtil and MenuUtil.CreateCheckboxMenu
  if native then
    dd = CreateFrame("DropdownButton", nil, g, NATIVE_DROPDOWN)
    local args = {}
    for i, e in ipairs(entries) do args[i] = { e, e } end
    MenuUtil.CreateCheckboxMenu(dd, isOn, function(v)
      toggle(v)
      g:UpdateText()
    end, unpack(args))
  else
    dd = W.Button(g, "", width, 26, W.win95 and "combo" or "pill")
    W.DropArrow(dd)
    local list = CreateFrame("Frame", nil, dd, "BackdropTemplate")
    list:SetFrameStrata("DIALOG")
    list:SetPoint("TOPLEFT", dd, "BOTTOMLEFT", 0, -2)
    list:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
    local lb = (W.terminal or W.win95) and C.sunken or { 0.05, 0.05, 0.05, 0.97 }
    list:SetBackdropColor(lb[1], lb[2], lb[3], lb[4] or 1)
    local le = W.win95 and W95.black or C.border
    list:SetBackdropBorderColor(le[1], le[2], le[3], 1)
    list:SetSize(width, #entries * 22 + 4)
    list:Hide()
    local rows = {}
    local function rowText(e) return (isOn(e) and ("|c" .. FI.hex.gold .. "[x]|r ") or "[  ] ") .. e end
    for i, e in ipairs(entries) do
      local r = W.Button(list, rowText(e), width - 4, 22, "item")
      r:SetPoint("TOPLEFT", 2, -2 - (i - 1) * 22)
      r:SetScript("OnClick", function()
        toggle(e)
        for j, e2 in ipairs(entries) do rows[j]:SetLabel(rowText(e2)) end
        g:UpdateText()
      end)
      rows[i] = r
    end
    dd:SetScript("OnClick", function()
      for j, e2 in ipairs(entries) do rows[j]:SetLabel(rowText(e2)) end
      list:SetShown(not list:IsShown())
    end)
    g:SetScript("OnHide", function() list:Hide() end)
  end
  dd:SetWidth(width)
  dd:SetPoint("LEFT", g, "LEFT", x, 0)
  g.button = dd
  g:SetSize(x + width, math.max(26, dd:GetHeight() or 0))
  function g:UpdateText()
    local t = textFn()
    if native then
      if dd.SetDefaultText then dd:SetDefaultText(t) end
      if dd.OverrideText then
        dd:OverrideText(t)
      else
        if dd.SetSelectionText then dd:SetSelectionText(function() return t end) end
        if dd.GenerateMenu then dd:GenerateMenu() end
        if dd.Text then dd.Text:SetText(FI.Tr(t)) end
      end
    else
      dd:SetLabel(t)
    end
  end
  g:UpdateText()
  return g
end

-- A text field: the game's search box (magnifier, clear button, grey hint), or with
-- plain = true its plain input box. Hook OnTextChanged, don't set it: the search box
-- needs its own handler to hide the hint and show the clear button.
function W.EditBox(parent, width, placeholder, plain)
  local template = plain and "InputBoxTemplate" or "SearchBoxTemplate"
  if W.HasTemplate(template) then
    local e = CreateFrame("EditBox", nil, parent, template)
    e:SetSize(width, 26) -- the template's art is 20 high, centered in the row
    e:SetAutoFocus(false)
    e.native = true
    if e.Instructions then
      e.Instructions:SetText(FI.Tr(placeholder or ""))
      e.Instructions:SetWordWrap(false) -- one line, cut short with "..." if it must be
    elseif placeholder then
      e.ph = W.Text(e, 12, C.muted)
      e.ph:SetPoint("LEFT", 2, 0)
      e.ph:SetText(FI.Tr(placeholder))
      e:HookScript("OnTextChanged", function(self) self.ph:SetShown(self:GetText() == "") end)
    end
    return e
  end
  local e = CreateFrame("EditBox", nil, parent, "BackdropTemplate")
  e:SetSize(width, 26)
  e:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
  -- (the terminal's field: the command line's sunken black, a grey edge, amber when typing)
  local fill, edge = W.terminal and C.sunken or C.bg, W.terminal and C.control or C.border
  e:SetBackdropColor(fill[1], fill[2], fill[3], 1)
  e:SetBackdropBorderColor(edge[1], edge[2], edge[3], 1)
  if W.win95 then
    -- Windows' text field: sunken white, the same whether typing or not
    e:SetBackdropBorderColor(0, 0, 0, 0)
    W.Bevel(e, "sunken")
    edge = { 0, 0, 0, 0 }
  end
  e:SetFont(W.FONT, W.Size(12), "")
  e:SetTextColor(C.text[1], C.text[2], C.text[3])
  e:SetTextInsets(8, 8, 0, 0)
  e:SetAutoFocus(false)
  e:SetScript("OnEscapePressed", e.ClearFocus)
  e:SetScript("OnEditFocusGained", function(self) if not W.win95 then self:SetBackdropBorderColor(C.gold[1], C.gold[2], C.gold[3], 1) end end)
  e:SetScript("OnEditFocusLost", function(self) self:SetBackdropBorderColor(edge[1], edge[2], edge[3], edge[4] or 1) end)
  if placeholder then
    e.ph = W.Text(e, 12, C.muted)
    e.ph:SetPoint("LEFT", 8, 0)
    e.ph:SetText(FI.Tr(placeholder))
    e:HookScript("OnTextChanged", function(self) self.ph:SetShown(self:GetText() == "") end)
  end
  return e
end

-- A heading, in the game's gold (Title Case, like the game's own column headers)
function W.Heading(parent, text)
  local fs = W.Text(parent, W.SIZE.label, C.gold)
  fs:SetText(FI.Tr(text))
  return fs
end

-- The heading of a whole panel (Watchlist, Market Depth...). Place it like a heading.
-- In the terminal it's the site's title band: white bold text on a blue band across the
-- panel, numbered 1), 2)... per tab like a terminal menu. The band follows the text up
-- and down and spans the panel side to side.
function W.PanelTitle(panel, text)
  if not (W.terminal or W.win95) then return W.Heading(panel, text) end
  local fs = W.Text(panel, W.SIZE.label, C.bandText, nil, nil, true)
  local band = W.Tex(panel, C.band, 1, "ARTWORK")
  band:SetPoint("TOP", fs, "TOP", 0, 5)
  band:SetPoint("BOTTOM", fs, "BOTTOM", 0, -5)
  local inset = W.win95 and 2 or 1 -- (inside a Windows panel's sunken edge)
  band:SetPoint("LEFT", panel, "LEFT", inset, 0)
  band:SetPoint("RIGHT", panel, "RIGHT", -inset, 0)
  fs.band = band
  if W.win95 then
    -- a window title: white on navy, not numbered
    fs.raw = true
    fs:SetTextColor(C.bandText[1], C.bandText[2], C.bandText[3])
    fs:SetText(FI.Tr(text))
    return fs
  end
  -- its number: the next one in the tab it's on (the tabs sit on the window's body)
  local body, root = FI.UI and FI.UI.body, panel
  while root and root:GetParent() and root:GetParent() ~= body do root = root:GetParent() end
  local prefix = ""
  if root and body and root:GetParent() == body then
    root.panelCount = (root.panelCount or 0) + 1
    prefix = ("|c%s%d)|r "):format(FI.hex.gold, root.panelCount)
  end
  local set = fs.SetText
  function fs:SetText(t) set(self, prefix .. (t or "")) end
  fs:SetText(FI.Tr(text))
  return fs
end

-- A straight line using the Line API when present (sparklines), else nothing
function W.Line(parent, color, thickness)
  if not parent.CreateLine then return nil end
  local l = parent:CreateLine(nil, "ARTWORK")
  l:SetColorTexture(color[1], color[2], color[3], 1)
  l:SetThickness(thickness or 1.5)
  return l
end

-- Pools of textures/lines so charts can be redrawn without leaking objects
function W.Pool(create)
  local p = { items = {}, used = 0 }
  function p:Get()
    self.used = self.used + 1
    local o = self.items[self.used]
    if not o then
      o = create()
      self.items[self.used] = o
    end
    o:Show()
    return o
  end
  function p:Reset()
    for i = 1, #self.items do self.items[i]:Hide() end
    self.used = 0
  end
  return p
end

-- ---------------------------------------------------------------------------
-- Table rows: background, hover, money columns
-- ---------------------------------------------------------------------------
-- A row's own background (a selected row, a group's header row): hidden until the
-- row raises its alpha. The color itself is solid, so SetAlpha(1) shows all of it.
function W.RowBg(r, color)
  local t = W.Tex(r, color or C.raised, nil, "BACKGROUND")
  t:SetAllPoints()
  t:SetAlpha(0)
  return t
end

-- The selected row (the item on the chart, the open recipe): the game's own selection
-- highlight, else a solid band. Hidden at first, like W.RowBg: SetAlpha(1) to show.
local SELECT_ATLAS = "auctionhouse-ui-row-select"
local SELECT_FILE = "Interface\\QuestFrame\\UI-QuestLogTitleHighlight"
function W.RowSelect(r)
  if not W.Native() then return W.RowBg(r, C.select) end
  local t = r:CreateTexture(nil, "BACKGROUND", nil, 6)
  t:SetAllPoints()
  if hasAtlas(SELECT_ATLAS) then
    t:SetAtlas(SELECT_ATLAS)
  else
    t:SetTexture(SELECT_FILE)
    t:SetVertexColor(1, 0.82, 0.3, 0.55)
  end
  t:SetBlendMode("ADD")
  t:SetAlpha(0)
  return t
end

-- The Auction House's own row highlight when the client has it, else a warm tint
local HOVER_ATLAS = "auctionhouse-ui-row-highlight"

-- The row under the mouse: its plain text (grey or off-white) turns white. Colored text
-- (green, red, an item's quality) keeps its color, so the meaning stays.
local function light(r)
  r.lit = {}
  for _, region in ipairs({ r:GetRegions() }) do
    if region:GetObjectType() == "FontString" then
      local cr, cg, cb = region:GetTextColor()
      local hi = math.max(cr, cg, cb)
      if hi >= 0.65 and hi - math.min(cr, cg, cb) < 0.15 then
        r.lit[region] = { cr, cg, cb }
        region:SetTextColor(1, 1, 1)
      end
    end
  end
end
local function unlight(r)
  if not r.lit then return end
  for fs, c in pairs(r.lit) do fs:SetTextColor(c[1], c[2], c[3]) end
  r.lit = nil
end

-- Gives a row the hover highlight. Rows in a W.List get it by themselves.
function W.RowHover(r)
  if r.hover then return end
  local hl = r:CreateTexture(nil, "BACKGROUND", nil, 7)
  hl:SetAllPoints()
  if hasAtlas(HOVER_ATLAS) then
    hl:SetAtlas(HOVER_ATLAS)
    hl:SetBlendMode("ADD")
  elseif W.win95 then
    if W.light then hl:SetColorTexture(0, 0, 0.5, 0.08) else hl:SetColorTexture(1, 1, 1, 0.07) end
  elseif W.terminal then
    hl:SetColorTexture(1, 1, 1, 0.05) -- the site's row tint
  else
    hl:SetColorTexture(0.32, 0.28, 0.20, 0.55)
  end
  hl:Hide()
  r.hover = hl
  r:HookScript("OnEnter", function(self) self.hover:Show(); light(self) end)
  r:HookScript("OnLeave", function(self) self.hover:Hide(); unlight(self) end)
end

-- Refills a row that the mouse may be on: its old colors go back first, then the new
-- ones light up (a refresh or a scroll under a still mouse).
function W.RefillRow(r, fill, ...)
  local lit = r.lit
  if lit then unlight(r) end
  fill(r, ...)
  if lit then light(r) end
end

-- A money column: each amount is one right-aligned piece of text, so every row ends on
-- the column's edge, with the unit letters in grey so the digits stand out. One
-- W.MoneyColumn is shared by that column's cells in every row: it shows copper only
-- when nothing in the column reaches 1 gold.

function W.MoneyColumn()
  local col = { copper = true }
  -- Looks at every row, not just the ones on screen, so it holds while scrolling.
  -- get: a field name, or get(row) returning the amount
  function col:Fit(rows, get)
    local top = 0
    for _, row in ipairs(rows) do
      local v
      if type(get) == "function" then v = get(row) else v = row[get] end
      if type(v) == "number" then
        top = math.max(top, math.abs(v))
        if top >= 10000 then break end -- (that settles it: no need to look further)
      end
    end
    self.copper = top < 10000
  end
  return col
end

-- right: the column's right edge (offset from the row's right side)
function W.MoneyCell(r, right, column, size)
  local fs = W.Text(r, size or W.SIZE.cell, C.text, true)
  fs:SetPoint("RIGHT", r, "RIGHT", right, 0)
  fs:SetJustifyH("RIGHT")
  fs.column = column or { copper = true }
  -- sign: true puts a + on gains (a loss always gets its -)
  function fs:SetMoney(copper, sign)
    if not copper then return self:SetText("-") end
    copper = math.floor(copper + 0.5)
    local pre = copper < 0 and "-" or (sign and "+" or "")
    copper = math.abs(copper)
    local gv, sv, cv = math.floor(copper / 10000), math.floor((copper % 10000) / 100), copper % 100
    local out
    if gv >= 1000 then
      out = FI.Number(gv) .. FI.COIN.g
    elseif gv > 0 then
      out = gv .. FI.COIN.g .. (sv > 0 and (" " .. sv .. FI.COIN.s) or "")
    elseif sv > 0 then
      out = sv .. FI.COIN.s .. ((self.column.copper and cv > 0) and (" " .. cv .. FI.COIN.c) or "")
    else
      out = cv .. FI.COIN.c
    end
    -- (digits and coin icons: nothing to translate)
    self:SetText(pre .. out)
  end
  return fs
end

-- Mouse-wheel list. Builds `rowCount` rows; shows as many as fit the frame's height,
-- so a taller window shows more rows. onDemand builds expensive rows as they become visible.
function W.List(parent, rowCount, rowHeight, makeRow, update, onDemand)
  local l = CreateFrame("Frame", nil, parent)
  l.rows, l.offset, l.count, l.visible = {}, 0, 0, rowCount
  local function createRow(i)
    local r = makeRow(l, i)
    r:Hide() -- the first data build can finish after the window opens
    r:SetHeight(rowHeight)
    -- a stripe on every other row, under the row's own hover/selection, so the eye
    -- stays on one row across a wide table (the terminal rules each row off instead)
    r.zebra = r:CreateTexture(nil, "BACKGROUND", nil, -8)
    if W.terminal then
      r.zebra:SetPoint("TOPLEFT"); r.zebra:SetPoint("TOPRIGHT"); r.zebra:SetHeight(1)
      r.zebra:SetColorTexture(1, 1, 1, 0.07)
    else
      r.zebra:SetAllPoints()
      r.zebra:SetColorTexture(1, 0.95, 0.85, 0.05)
    end
    W.RowHover(r)
    r:SetPoint("TOPLEFT", l, "TOPLEFT", 0, -(i - 1) * rowHeight)
    r:SetPoint("RIGHT", l, "RIGHT")
    l.rows[i] = r
  end
  -- Rows are made when there's something to show in them: a list of 40 in a window that
  -- shows 13 made 27 rows nobody saw, each a dozen pieces, on the tab's first frame.
  -- (Those that already fit are made now. onDemand also spreads the making over frames.)
  if not onDemand then
    local h = l:GetHeight() or 0
    for i = 1, math.min(rowCount, math.floor(h / rowHeight)) do createRow(i) end
  end
  function l:Fit()
    local h = self:GetHeight()
    if h and h > rowHeight then self.visible = math.max(1, math.min(rowCount, math.floor(h / rowHeight))) end
  end
  function l:SetCount(n)
    self:Fit()
    self.count = n
    self.offset = math.max(0, math.min(self.offset, n - self.visible))
    self:Refresh()
  end
  -- (shown once it's filled: an unfilled row under the mouse has no item for its tooltip)
  local function fillRow(r, idx)
    r.zebra:SetShown(not W.win95 and (W.terminal or idx % 2 == 0))
    W.RefillRow(r, update, idx)
    r:Show()
  end
  local function growVisible(self)
    local stopAt = FI:WorkUntil(2)
    for i = #self.rows + 1, math.min(self.count, self.visible) do
      createRow(i)
      fillRow(self.rows[i], self.offset + i)
      if debugprofilestop() >= stopAt then return end
    end
    self:SetScript("OnUpdate", nil)
  end
  function l:Refresh()
    local want = math.min(self.count, self.visible)
    if onDemand then
      if #self.rows < want then self:SetScript("OnUpdate", growVisible) end
    else
      for i = #self.rows + 1, want do createRow(i) end
    end
    for i, r in ipairs(self.rows) do
      local idx = self.offset + i
      if i <= self.visible and idx <= self.count then
        fillRow(r, idx)
      else
        r:Hide()
      end
    end
    self:UpdateBar()
  end
  function l:ScrollTo(offset)
    self.offset = math.max(0, math.min(math.floor(offset + 0.5), self.count - self.visible))
    self:Refresh()
  end
  l:EnableMouseWheel(true)
  l:SetScript("OnMouseWheel", function(self, delta)
    local step = IsShiftKeyDown() and self.visible or 3
    self:ScrollTo(self.offset - delta * step)
  end)

  -- Scroll bar on the right. The game's look: arrows at both ends and its knob; the
  -- flat look: a thin track whose thumb's size is how much of the list you see. Drag
  -- the thumb, click an arrow for a row, or click the track to jump a page.
  local native = W.Native()
  local arrow = native and 12 or 0 -- room each arrow takes at the ends
  local bar = CreateFrame("Button", nil, l)
  bar:SetPoint("TOPRIGHT", l, "TOPRIGHT", native and -1 or -3, native and -1 or -3)
  bar:SetPoint("BOTTOMRIGHT", l, "BOTTOMRIGHT", native and -1 or -3, native and 1 or 3)
  bar:SetWidth(native and 12 or 7)
  bar:SetFrameLevel((l:GetFrameLevel() or 1) + 10)
  bar.track = W.Tex(bar, native and C.bg or C.border, native and 0.6 or 0.55, "BACKGROUND")
  if W.win95 then bar.track:SetColorTexture(W95.light[1], W95.light[2], W95.light[3], 1) end
  bar.track:SetPoint("TOPLEFT", 0, -arrow)
  bar.track:SetPoint("BOTTOMRIGHT", 0, arrow)
  local thumb = CreateFrame("Frame", nil, bar)
  thumb:SetWidth(native and 12 or 7)
  thumb:SetPoint("TOP", bar, "TOP", 0, -arrow)
  thumb:EnableMouse(true)
  if native then
    thumb.tex = thumb:CreateTexture(nil, "ARTWORK")
    thumb.tex:SetTexture("Interface\\Buttons\\UI-ScrollBar-Knob")
    thumb.tex:SetTexCoord(0.2, 0.8, 0.125, 0.875)
  else
    thumb.tex = W.Tex(thumb, C.muted, 0.9, "ARTWORK")
  end
  thumb.tex:SetAllPoints()
  if W.win95 then W.Bevel(thumb, "raised") end
  local function thumbLit(on)
    if W.win95 then
      thumb.tex:SetColorTexture(C.raised[1], C.raised[2], C.raised[3], 1)
    elseif native then
      local v = on and 1 or 0.85
      thumb.tex:SetVertexColor(v, v, v)
    elseif on then
      thumb.tex:SetColorTexture(C.soft[1], C.soft[2], C.soft[3], 1)
    else
      thumb.tex:SetColorTexture(C.muted[1], C.muted[2], C.muted[3], 0.9)
    end
  end
  thumbLit(false)
  bar.thumb = thumb
  l.bar = bar
  if native then
    local function arrowButton(dir, step)
      local b = CreateFrame("Button", nil, bar)
      b:SetSize(12, 12)
      b:SetPoint(dir == "Up" and "TOP" or "BOTTOM")
      local base = "Interface\\Buttons\\UI-ScrollBar-Scroll" .. dir .. "Button-"
      for _, kind in ipairs({ "Normal", "Pushed", "Disabled", "Highlight" }) do
        local file = base .. (kind == "Normal" and "Up" or kind == "Pushed" and "Down" or kind)
        local set = b["Set" .. kind .. "Texture"]
        if kind == "Highlight" then set(b, file, "ADD") else set(b, file) end
        local t = b["Get" .. kind .. "Texture"](b)
        if t then t:SetTexCoord(0.2, 0.8, 0.25, 0.75) end
      end
      b:SetScript("OnClick", function() l:ScrollTo(l.offset + step) end)
      return b
    end
    bar.up = arrowButton("Up", -1)
    bar.down = arrowButton("Down", 1)
  end
  local function travel()
    local trackH = (bar:GetHeight() or 0) - 2 * arrow
    return trackH, math.max(0, trackH - (thumb:GetHeight() or 0)), math.max(1, l.count - l.visible)
  end
  function l:UpdateBar()
    if self.count <= self.visible then bar:Hide(); return end
    bar:Show()
    if bar.up then
      bar.up:SetEnabled(self.offset > 0)
      bar.down:SetEnabled(self.offset < self.count - self.visible)
    end
    local trackH = travel()
    if trackH <= 0 then return end
    -- the game's knob keeps its shape; the flat thumb shows how much is in view
    thumb:SetHeight(native and math.min(18, trackH) or math.max(24, trackH * self.visible / self.count))
    local _, room, maxOff = travel()
    thumb:ClearAllPoints()
    thumb:SetPoint("TOP", bar, "TOP", 0, -arrow - room * math.min(1, self.offset / maxOff))
  end
  local function cursorY()
    local _, y = GetCursorPosition()
    return (y or 0) / ((bar.GetEffectiveScale and bar:GetEffectiveScale()) or 1)
  end
  thumb:SetScript("OnEnter", function() thumbLit(true) end)
  thumb:SetScript("OnLeave", function() if not bar.dragging then thumbLit(false) end end)
  thumb:SetScript("OnMouseDown", function()
    bar.dragging = { y = cursorY(), offset = l.offset }
  end)
  thumb:SetScript("OnMouseUp", function()
    bar.dragging = nil
    thumbLit(false)
  end)
  bar:SetScript("OnUpdate", function()
    local d = bar.dragging
    if not d then return end
    if IsMouseButtonDown and not IsMouseButtonDown("LeftButton") then
      bar.dragging = nil
      thumbLit(false)
      return
    end
    local _, room, maxOff = travel()
    if room <= 0 then return end
    l:ScrollTo(d.offset + (d.y - cursorY()) / room * maxOff)
  end)
  bar:SetScript("OnClick", function()
    -- a page towards where you clicked
    local top = thumb:GetTop() or 0
    local bottom = thumb:GetBottom() or 0
    local y = cursorY()
    if y > top then l:ScrollTo(l.offset - l.visible) elseif y < bottom then l:ScrollTo(l.offset + l.visible) end
  end)
  bar:Hide()
  l:SetScript("OnSizeChanged", function(self)
    if onDemand then self:SetCount(self.count) else self:Fit(); self:UpdateBar() end
  end)
  return l
end

-- A scroll bar for a plain scroll frame in the flat looks (the game's look has its own
-- template): a list's thin track, its thumb's size how much of the page you see. Drag
-- the thumb, click the track for a page, or use the wheel. It sits against the scroll
-- frame's right edge, in the room left for it. bar:Update() after the page or the frame
-- changes size.
function W.ScrollBar(scroll)
  local bar = CreateFrame("Button", nil, scroll:GetParent())
  bar:SetPoint("TOPLEFT", scroll, "TOPRIGHT", 6, 0)
  bar:SetPoint("BOTTOMLEFT", scroll, "BOTTOMRIGHT", 6, 0)
  bar:SetWidth(7)
  bar.track = W.Tex(bar, C.border, 0.55, "BACKGROUND")
  if W.win95 then bar.track:SetColorTexture(W95.light[1], W95.light[2], W95.light[3], 1) end
  bar.track:SetAllPoints()
  local thumb = CreateFrame("Frame", nil, bar)
  thumb:SetWidth(7)
  thumb:SetPoint("TOP")
  thumb:EnableMouse(true)
  thumb.tex = W.Tex(thumb, C.muted, 0.9, "ARTWORK")
  thumb.tex:SetAllPoints()
  if W.win95 then W.Bevel(thumb, "raised") end
  local function lit(on)
    if W.win95 then
      thumb.tex:SetColorTexture(C.raised[1], C.raised[2], C.raised[3], 1)
    elseif on then
      thumb.tex:SetColorTexture(C.soft[1], C.soft[2], C.soft[3], 1)
    else
      thumb.tex:SetColorTexture(C.muted[1], C.muted[2], C.muted[3], 0.9)
    end
  end
  lit(false)
  bar.thumb = thumb
  -- how far the page can scroll, and how tall the frame is
  local function range()
    local child = scroll:GetScrollChild()
    local h = scroll:GetHeight() or 0
    return math.max(0, ((child and child:GetHeight()) or 0) - h), h
  end
  function bar:Update()
    local max, h = range()
    if max <= 0 or h <= 0 then self:Hide(); return end
    self:Show()
    local at = math.min(max, scroll:GetVerticalScroll() or 0)
    if at ~= (scroll:GetVerticalScroll() or 0) then scroll:SetVerticalScroll(at) end -- (the page got shorter)
    thumb:SetHeight(math.max(24, h * h / (h + max)))
    thumb:ClearAllPoints()
    thumb:SetPoint("TOP", self, "TOP", 0, -math.max(0, h - thumb:GetHeight()) * at / max)
  end
  function bar:ScrollTo(v)
    local max = range()
    scroll:SetVerticalScroll(math.max(0, math.min(max, v)))
    self:Update()
  end
  scroll:EnableMouseWheel(true)
  scroll:SetScript("OnMouseWheel", function(self, delta)
    bar:ScrollTo((self:GetVerticalScroll() or 0) - delta * 40)
  end)
  local function cursorY()
    local _, y = GetCursorPosition()
    return (y or 0) / ((bar.GetEffectiveScale and bar:GetEffectiveScale()) or 1)
  end
  thumb:SetScript("OnEnter", function() lit(true) end)
  thumb:SetScript("OnLeave", function() if not bar.dragging then lit(false) end end)
  thumb:SetScript("OnMouseDown", function()
    bar.dragging = { y = cursorY(), at = scroll:GetVerticalScroll() or 0 }
  end)
  thumb:SetScript("OnMouseUp", function()
    bar.dragging = nil
    lit(false)
  end)
  bar:SetScript("OnUpdate", function()
    local d = bar.dragging
    if not d then return end
    if IsMouseButtonDown and not IsMouseButtonDown("LeftButton") then
      bar.dragging = nil
      lit(false)
      return
    end
    local max, h = range()
    local room = h - (thumb:GetHeight() or 0)
    if room <= 0 then return end
    bar:ScrollTo(d.at + (d.y - cursorY()) / room * max)
  end)
  bar:SetScript("OnClick", function()
    -- a page towards where you clicked
    local _, h = range()
    local y = cursorY()
    local at = scroll:GetVerticalScroll() or 0
    if y > (thumb:GetTop() or 0) then bar:ScrollTo(at - h) elseif y < (thumb:GetBottom() or 0) then bar:ScrollTo(at + h) end
  end)
  scroll:HookScript("OnSizeChanged", function() bar:Update() end)
  bar:Hide()
  return bar
end

-- ---------------------------------------------------------------------------
-- Sortable column headers (click to sort, click again to reverse)
-- ---------------------------------------------------------------------------
function W.Chevron(parent)
  local f = CreateFrame("Frame", nil, parent)
  f:SetSize(8, 5)
  f.a = W.Line(f, C.gold, 1.5)
  f.b = W.Line(f, C.gold, 1.5)
  -- pointing right (a closed section): ">"
  function f:SetRight()
    if not self.a then return end
    self:SetSize(5, 8)
    self.a:SetStartPoint("TOPLEFT", self, 0, 0); self.a:SetEndPoint("RIGHT", self, 0, 0)
    self.b:SetStartPoint("RIGHT", self, 0, 0); self.b:SetEndPoint("BOTTOMLEFT", self, 0, 0)
  end
  function f:SetDown(down)
    if not self.a then return end
    self:SetSize(8, 5)
    if down then
      self.a:SetStartPoint("TOPLEFT", self, 0, 0); self.a:SetEndPoint("BOTTOM", self, 0, 0)
      self.b:SetStartPoint("BOTTOM", self, 0, 0); self.b:SetEndPoint("TOPRIGHT", self, 0, 0)
    else
      self.a:SetStartPoint("BOTTOMLEFT", self, 0, 0); self.a:SetEndPoint("TOP", self, 0, 0)
      self.b:SetStartPoint("TOP", self, 0, 0); self.b:SetEndPoint("BOTTOMRIGHT", self, 0, 0)
    end
  end
  return f
end

-- The open/closed mark on a group row: the quest log's +/- in the game's look, else a
-- chevron. Same calls as W.Chevron: SetRight() closed, SetDown(true) open.
local PLUS = "Interface\\Buttons\\UI-PlusButton-Up"
local MINUS = "Interface\\Buttons\\UI-MinusButton-Up"
function W.Expander(parent)
  if not W.Native() then return W.Chevron(parent) end
  local t = parent:CreateTexture(nil, "ARTWORK")
  t:SetSize(14, 14)
  t:SetTexture(PLUS)
  function t:SetRight() self:SetTexture(PLUS) end
  function t:SetDown(down) self:SetTexture(down and MINUS or PLUS) end
  return t
end

-- Shows whether a column header is the sorted one: gold with its arrow, or in the
-- terminal the site's inverse amber (black on an amber block, the arrow inside it).
-- b: a header button with .text and maybe .arrow (a W.Chevron); down: highest first
function W.MarkSort(b, on, down)
  local c = on and C.gold or C.head
  if W.terminal and on then c = C.onAccent end
  b.text:SetTextColor(c[1], c[2], c[3])
  if not b.arrow then return end
  b.arrow:SetShown(on)
  if on then b.arrow:SetDown(down) end
  if not W.terminal then return end
  if not b.block then
    b.block = W.Tex(b, C.gold, 1, "BACKGROUND")
    b.block:SetPoint("TOPLEFT", b.text, "TOPLEFT", -4, 3)
    b.block:SetPoint("BOTTOMRIGHT", b.arrow, "BOTTOMRIGHT", 4, -4)
  end
  b.block:SetShown(on)
  local ink = on and C.onAccent or C.gold
  for _, l in ipairs({ b.arrow.a, b.arrow.b }) do l:SetColorTexture(ink[1], ink[2], ink[3], 1) end
end

-- cols: { key, label, x = offset from the left edge | r = offset from the right edge
--         | at = offset from the right edge for a left-aligned column, dir = 1 (A-Z) or
--         -1 (highest first, the default), nosort = true }
-- state: a table with .sort (key) and .dir; onChange() is called after a click.
function W.SortHeaders(head, cols, state, onChange)
  local hs = { buttons = {}, state = state }
  for _, col in ipairs(cols) do
    local b = CreateFrame("Button", nil, head)
    b:SetHeight(head:GetHeight() > 0 and head:GetHeight() or 30)
    b.text = W.Heading(b, col.label)
    b.col = col
    b.left = col.x ~= nil or col.at ~= nil
    if col.x then
      b:SetPoint("LEFT", head, "LEFT", col.x, 0)
    elseif col.at then
      b:SetPoint("LEFT", head, "RIGHT", col.at, 0)
    else
      b:SetPoint("RIGHT", head, "RIGHT", col.r or -14, 0)
    end
    b.text:SetPoint(b.left and "LEFT" or "RIGHT")
    if not b.left then b.text:SetJustifyH("RIGHT") end
    b:SetWidth(b.text:GetStringWidth() + 14)
    if not col.nosort then
      b.arrow = W.Chevron(b)
      b.arrow:SetPoint("LEFT", b.text, "RIGHT", 4, 0)
      b.arrow:Hide()
      b:SetScript("OnClick", function()
        if state.sort == col.key then
          state.dir = -(state.dir or -1)
        else
          state.sort, state.dir = col.key, col.dir or -1
        end
        hs:Update()
        onChange()
      end)
      b:SetScript("OnEnter", function(self)
        -- the sorted header keeps its black-on-amber in the terminal
        if not (W.terminal and state.sort == col.key) then self.text:SetTextColor(C.text[1], C.text[2], C.text[3]) end
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:AddLine(FI.Tr(state.sort == col.key and "Click to reverse the order" or ("Click to sort by " .. col.label:lower())), C.soft[1], C.soft[2], C.soft[3])
        GameTooltip:Show()
      end)
      b:SetScript("OnLeave", function() hs:Update(); GameTooltip_Hide() end)
    end
    hs.buttons[col.key] = b
  end
  function hs:Update()
    for key, b in pairs(self.buttons) do
      local on = key == state.sort
      W.MarkSort(b, on, (state.dir or -1) < 0)
      if b.arrow then
        if not b.left then
          -- right-aligned: make room for the arrow so it sits beside its own column
          b.text:ClearAllPoints()
          b.text:SetPoint("RIGHT", b, "RIGHT", on and -12 or 0, 0)
        end
      end
    end
  end
  function hs:SetLabel(key, text)
    local b = self.buttons[key]
    if not b then return end
    b.col.label = text
    b.text:SetText(FI.Tr(text))
    b:SetWidth(b.text:GetStringWidth() + 14)
  end
  hs:Update()
  return hs
end

-- Sorts rows by a field (or get(row) for computed values). Missing values go last
-- either way; ties fall back to the name, so the order never jumps around.
function W.SortRows(rows, key, dir, get)
  dir = dir or -1
  local function val(r)
    if get then return get(r) end
    return r[key]
  end
  -- Numbers (most columns): each row becomes one number, value and position together,
  -- and the plain numbers are sorted without a comparison function, many times faster
  -- on long tables. Equal values keep the order the rows came in; empty ones go last.
  local numeric, n = true, #rows
  for i = 1, n do
    local v = val(rows[i])
    if v ~= nil and type(v) ~= "number" then numeric = false; break end
  end
  if numeric and n > 0 and n < 1000000 then
    local keys, byKey, missing = {}, {}, {}
    for i = 1, n do
      local r = rows[i]
      local v = val(r)
      if v == nil or v ~= v then
        missing[#missing + 1] = r
      else
        local k = (dir < 0 and -v or v) * 1000000 + i
        keys[#keys + 1] = k
        byKey[k] = r
      end
    end
    -- (two rows can only share a key when their values differ by less than a millionth)
    local count = 0
    for _ in pairs(byKey) do count = count + 1 end
    if count == #keys then
      table.sort(keys)
      for i = 1, #keys do rows[i] = byKey[keys[i]] end
      for i = 1, #missing do rows[#keys + i] = missing[i] end
      return rows
    end
  end
  -- each row's value and lowercase name worked out once, not on every comparison
  local cache, names = {}, {}
  for i = 1, #rows do
    local r = rows[i]
    local v = val(r)
    if type(v) == "string" then v = v:lower() end
    if v == nil then v = false end -- (a missing value; "v == nil and false or v" would give nil back)
    cache[r] = v
    names[r] = tostring(r.name or ""):lower()
  end
  table.sort(rows, function(a, b)
    local va, vb = cache[a], cache[b]
    if va == vb then return names[a] < names[b] end
    if va == false then return false end
    if vb == false then return true end
    if dir < 0 then return va > vb else return va < vb end
  end)
  return rows
end

-- ---------------------------------------------------------------------------
-- The goblin: the game's own goblin NPC models. The first one the client can
-- load is used; if none load, `fallback` (a texture) is shown instead.
-- portrait = true frames just the head, for the logo.
-- ---------------------------------------------------------------------------
W.GOBLINS = { 3391, 8738, 2496 }

-- onReady(model) runs once a goblin has loaded.
function W.Goblin(parent, portrait, onFail, onReady)
  local m = CreateFrame("PlayerModel", nil, parent)
  local function try(i)
    local id = W.GOBLINS[i]
    if not id then
      m:Hide()
      if onFail then onFail() end
      return
    end
    m:ClearModel()
    m:SetCreature(id)
    C_Timer.After(0.6, function()
      local loaded = true
      if m.GetModelFileID then loaded = m:GetModelFileID() ~= nil end
      if not loaded then return try(i + 1) end
      if portrait then
        m:SetPortraitZoom(1)
        m:SetCamDistanceScale(1)
        m:SetFacing(0)
      else
        m:SetPortraitZoom(0)
        m:SetCamDistanceScale(1.15)
        m:SetFacing(-0.35)
      end
      m:Show()
      if onReady then onReady(m) end
    end)
  end
  m.Load = function() if not m.loaded then m.loaded = true; try(1) end end
  return m
end

-- A soft shadow around a frame (two dark layers just outside its edges)
function W.Shadow(f)
  if W.terminal or W.win95 then return end -- square, no glow
  for i, a in ipairs({ 0.35, 0.18 }) do
    local sh = CreateFrame("Frame", nil, f, "BackdropTemplate")
    sh:SetPoint("TOPLEFT", -3 * i, 3 * i)
    sh:SetPoint("BOTTOMRIGHT", 3 * i, -3 * i)
    sh:SetFrameLevel(math.max(0, f:GetFrameLevel() - 1))
    sh:SetBackdrop({ edgeFile = WHITE, edgeSize = 3 })
    sh:SetBackdropBorderColor(0, 0, 0, a)
  end
end

-- Header band for tables: slightly darker strip with a hairline under it
function W.TableHeader(parent, height)
  local head = CreateFrame("Frame", nil, parent)
  local inset = W.win95 and 2 or 1 -- (inside a Windows panel's sunken edge)
  head:SetPoint("TOPLEFT", inset, -inset)
  head:SetPoint("TOPRIGHT", -inset, -inset)
  head:SetHeight(height or 30)
  local bg = head:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints()
  bg:SetColorTexture(C.side[1], C.side[2], C.side[3], C.side[4] or 1)
  local line = head:CreateTexture(nil, "BORDER")
  line:SetColorTexture(C.border[1], C.border[2], C.border[3], 1)
  line:SetPoint("BOTTOMLEFT"); line:SetPoint("BOTTOMRIGHT"); line:SetHeight(1)
  if W.win95 then
    line:Hide()
    W.Bevel(head, "raised")
  end
  return head
end
