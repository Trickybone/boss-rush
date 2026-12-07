-- Server entry point. The other files in src/server are ModuleScripts
-- parented under this Script.

require(script.PlayerData).start()
require(script.CosmeticEffects).start()
require(script.DevMode).start()
require(script.Combat).start()
require(script.BossAbilities).start()
require(script.Gadgets).start()
require(script.DevLoadout).start() -- dev panel weapon/gadget swapping; needs Combat, Gadgets and DevMode
require(script.MovementCheck).start()
require(script.Skills).start()
require(script.Buffs).start()
require(script.Sprint).start() -- after Buffs (sprint speed goes through it)
require(script.Revive).start() -- after Gadgets, so Fake Death gets a lethal hit first
require(script.RoundStats).start()
require(script.Callouts).start()
require(script.Hazards).start()
require(script.SupplyDrops).start()
require(script.Queue).start() -- before RoundManager, which asks it who plays
require(script.RoundManager).start()
