-- Server entry point. The other files in src/server are ModuleScripts
-- parented under this Script.

require(script.PlayerData).start()
require(script.Combat).start()
require(script.BossAbilities).start()
require(script.RoundManager).start()
