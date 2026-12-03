local fi = dofile("tools/tests/addon.lua")
local noop = function() end
local widget = { Select=noop, ClearAllPoints=noop, SetPoint=noop, SetText=noop, SetCount=noop, Show=noop, Hide=noop, Fit=noop }
fi.Widgets = { MoneyColumn=function() return widget end, SortRows=noop }
fi.colors = {}
local realm, pack = {lastScan=1}, {}
function fi:Realm() return realm end
function fi:CutText() return "5%" end
fi.Pack = { Items=function() return pack end }
fi.load("Lab")
fi.load("UI/Lab")
local lab, tab = fi.Lab, fi.LabTab
tab.frame, tab.stratChoice, tab.basketChoice = widget, widget, widget
tab.weeklyCtl, tab.dipCtl = {}, {}
tab.list, tab.empty, tab.footer = widget, widget, widget
local runs = 0
function lab:Coverage() return 0 end
function lab:Run()
  runs = runs + 1
  self.running = {total=0, rows={}}
end
local function refresh(expected)
  tab:Refresh()
  assert(runs == expected, "expected " .. expected .. " runs, got " .. runs)
end
local function finish()
  lab.results, lab.running = lab.running, nil
end
refresh(1)
refresh(1)
finish()
refresh(1)
pack = {}
refresh(2) -- completed results used the old pack
pack = nil
refresh(3) -- the active run used a pack that was dropped
realm = {lastScan=1}
refresh(4) -- same scan time, different market
realm.lastScan = 2
refresh(5)
finish()
refresh(5)
