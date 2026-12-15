--!strict

-- Single source of truth for all balance numbers in the game.
-- Nothing outside this module should hardcode a price, payout, or stat.

local Config = {
	StartingCash = 100,

	Cars = {
		Starter = {
			Price = 0,
			TopSpeed = 40,
		},
		Sports = {
			Price = 5000,
			TopSpeed = 90,
		},
		Super = {
			Price = 25000,
			TopSpeed = 140,
		},
	},

	UpgradeCosts = {
		Engine = 250,
		Tires = 150,
		Paint = 50,
	},
}

return Config
