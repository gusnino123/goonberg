-- Run from the repo root with luajit tools/tests/reset_candidates.lua.
local recent, reads = 50000, 0
local fi = { Suffix = { Variants = function() end }, CutRate = function() return .05 end }
fi.History = {
  FairValue = function() return 100000 end,
  RecentValue = function() reads = reads + 1; return recent end,
}
assert(loadfile("Resets.lua"))("GT", fi)
local job = { realm = { items = { [1] = {} } }, now = 1800000000, market = "home", resets = {} }
local function consider(low)
  fi.Resets.Consider(job, 1, { low, 10 })
end
consider(80001)
consider(80000)
assert(reads == 0 and #job.resets == 0)
consider(40000)
assert(reads == 1 and #job.resets == 0)
consider(39999)
assert(reads == 2 and #job.resets == 1 and job.resets[1][4] == recent)
recent = nil
consider(79999)
assert(reads == 3 and #job.resets == 2 and job.resets[2][4] == 100000)
print("Reset screening skips impossible prices and respects a lower three-day value.")
