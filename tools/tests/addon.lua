-- A fresh addon namespace and private WoW globals for each offline test.
local function noop() end
local env = setmetatable({}, { __index = _G })
env._G = env
env.time, env.date = os.time, os.date
env.debugprofilestop = function() return 0 end
env.CreateFrame = function()
  return { Hide = noop, Show = noop, SetScript = function(f, event, fn) f[event] = fn end }
end
local addon = { On = noop, Fire = noop, Print = noop, Number = tostring,
  WorkUntil = function() return math.huge end }
function addon.load(file)
  setfenv(assert(loadfile(file .. ".lua")), env)("GoonbergTerminal", addon)
end
return addon, env
