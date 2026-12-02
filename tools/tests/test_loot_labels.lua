local FI = {}
function FI:On() end

local loadLoot = assert(loadfile("Loot.lua"))
loadLoot("GoonbergTerminal", FI)
local Loot = assert(FI.Loot)

-- Ordinary protocol labels remain valid and render without alteration.
assert(Loot.ValidPeerLabel("The Deadmines"))
assert(Loot.ValidPeerLabel(""))
assert(Loot.LiteralText("The Deadmines") == "The Deadmines")

-- Invalid peer labels are rejected as complete values rather than truncated.
assert(not Loot.ValidPeerLabel(string.rep("a", 101)))
assert(not Loot.ValidPeerLabel("North | South"))
assert(not Loot.ValidPeerLabel("Upper\nLower"))
assert(not Loot.ValidPeerLabel("Boss^Wing"))

-- Previously saved labels remain readable without controlling UI formatting.
assert(Loot.LiteralText("North | South") == "North || South")
assert(Loot.LiteralText("Upper\nLower") == "Upper Lower")
assert(Loot.LiteralText(nil) == "")
