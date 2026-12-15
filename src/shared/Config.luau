--!strict

-- Single source of truth for every balance number and placeholder
-- asset/sound/particle id in the game. Nothing outside this module should
-- hardcode a price, payout, stat, or asset id. See docs/DESIGN.md for the
-- systems these numbers drive and the progression curve they're meant to
-- produce - every number here is a first-pass balance guess, not final;
-- retune after real playtesting.

local Config = {
	StartingCash = 100,

	Plots = {
		Count = 8, -- fixed plots around the hub; extra joiners queue/spectate in MVP
		HubRadius = 24, -- studs; the central spawn plaza
		Radius = 100, -- studs from world origin to each plot's center
		Width = 50, -- studs, facing the hub
		Depth = 50, -- studs, front-to-back
		DealershipRadius = 12, -- studs; how close a player must be to SellCar
	},

	Bays = {
		Count = 6, -- 1 free starter bay + 5 purchasable
		-- Cost to unlock bay N (index 2-6; bay 1 is free and always owned).
		Cost = { [2] = 250, [3] = 750, [4] = 2000, [5] = 5000, [6] = 12000 },
		IncomePerBayPerTick = 5, -- cash added to the collector per owned bay, per tick
		TickSeconds = 10,
		StandSize = Vector3.new(6, 8, 6), -- studs; placeholder bay-stand block
		Spacing = 9, -- studs between bay-stand centers, in a row
	},

	-- Tier display names, in order. Index == the tier number used everywhere else.
	TierNames = { "Junk", "Street", "Sport", "Race", "Legendary" },

	-- Every slot has exactly 5 tiers: {Cost, Speed, Acceleration, Handling, Value}.
	-- Speed/Acceleration/Handling feed the car's physical drivetrain (drag
	-- strip performance). Value feeds the dealership sell price. Paint is
	-- cosmetic/rarity only - it contributes solely to Value. Turbo trades
	-- handling for speed/acceleration on purpose.
	Parts = {
		Engine = {
			[1] = { Cost = 0, Speed = 10, Acceleration = 10, Handling = 0, Value = 20 },
			[2] = { Cost = 300, Speed = 25, Acceleration = 20, Handling = 0, Value = 60 },
			[3] = { Cost = 900, Speed = 45, Acceleration = 35, Handling = 0, Value = 150 },
			[4] = { Cost = 2500, Speed = 70, Acceleration = 55, Handling = 0, Value = 400 },
			[5] = { Cost = 7000, Speed = 100, Acceleration = 80, Handling = 0, Value = 1000 },
		},
		Tires = {
			[1] = { Cost = 0, Speed = 0, Acceleration = 5, Handling = 10, Value = 20 },
			[2] = { Cost = 250, Speed = 0, Acceleration = 10, Handling = 25, Value = 55 },
			[3] = { Cost = 700, Speed = 0, Acceleration = 18, Handling = 45, Value = 140 },
			[4] = { Cost = 1800, Speed = 0, Acceleration = 28, Handling = 70, Value = 360 },
			[5] = { Cost = 5000, Speed = 0, Acceleration = 40, Handling = 100, Value = 900 },
		},
		Body = {
			[1] = { Cost = 0, Speed = 5, Acceleration = 0, Handling = 5, Value = 20 },
			[2] = { Cost = 200, Speed = 12, Acceleration = 0, Handling = 12, Value = 50 },
			[3] = { Cost = 600, Speed = 22, Acceleration = 0, Handling = 22, Value = 130 },
			[4] = { Cost = 1600, Speed = 35, Acceleration = 0, Handling = 35, Value = 340 },
			[5] = { Cost = 4500, Speed = 50, Acceleration = 0, Handling = 50, Value = 850 },
		},
		Turbo = {
			[1] = { Cost = 0, Speed = 8, Acceleration = 8, Handling = -5, Value = 20 },
			[2] = { Cost = 350, Speed = 20, Acceleration = 20, Handling = -8, Value = 65 },
			[3] = { Cost = 1000, Speed = 38, Acceleration = 38, Handling = -10, Value = 160 },
			[4] = { Cost = 2800, Speed = 60, Acceleration = 60, Handling = -12, Value = 420 },
			[5] = { Cost = 7500, Speed = 90, Acceleration = 90, Handling = -15, Value = 1050 },
		},
		Paint = {
			[1] = { Cost = 0, Speed = 0, Acceleration = 0, Handling = 0, Value = 10 },
			[2] = { Cost = 100, Speed = 0, Acceleration = 0, Handling = 0, Value = 40 },
			[3] = { Cost = 300, Speed = 0, Acceleration = 0, Handling = 0, Value = 120 },
			[4] = { Cost = 900, Speed = 0, Acceleration = 0, Handling = 0, Value = 350 },
			[5] = { Cost = 2500, Speed = 0, Acceleration = 0, Handling = 0, Value = 900 },
		},
	},

	SellPriceMultiplier = 1.0, -- sell price = multiplier * sum(Value across equipped parts)

	-- Minimum seconds between two accepted requests from the same player on
	-- each remote, enforced server-side - not how often the action can
	-- succeed (cost/ownership checks handle that), just how fast a client
	-- can spam the request at all.
	RateLimits = {
		PurchaseBay = 0.5,
		CollectIncome = 0.5,
		SelectPart = 0.5,
		BuildCar = 1,
		SellCar = 1,
	},

	-- Car model placeholder geometry (CarBuildService). Real art comes later.
	Car = {
		ChassisSize = Vector3.new(6, 2, 12),
		WheelRadius = 1.5,
		WheelWidth = 1,
	},

	-- Drivable vehicle tuning (VehicleBuilder/DrivingService). Maps a built
	-- car's stats to VehicleSeat/constraint physics - every stat->physics
	-- constant lives here, never inline in the physics code.
	Vehicle = {
		BaseMaxSpeed = 40, -- studs/sec at stats.speed == 0
		MaxSpeedPerSpeedStat = 0.45,
		BaseTorque = 6000, -- at stats.acceleration == 0
		TorquePerAccelerationStat = 120,
		BaseTurnSpeed = 4,
		TurnSpeedPerHandlingStat = 0.03,
		BaseWheelFriction = 1.2,
		WheelFrictionPerHandlingStat = 0.01,
		SpeedCapToleranceMultiplier = 1.15, -- allowed overshoot (downhill etc.) before the server clamps
		SpeedCheckIntervalSeconds = 0.2,
		SpawnCooldownSeconds = 3,
		FlipResetCooldownSeconds = 3,
		FlipResetUpAngleDegrees = 35, -- only allow a manual reset if tipped past this
		EnginePitchMin = 0.8,
		EnginePitchMax = 1.6,
		EnginePitchSpeedRange = 80, -- studs/sec of speed over which pitch ramps from min to max
	},

	DragStrip = {
		LeaderboardSize = 10,
	},

	-- Placeholder asset ids - swap for real ones when art/audio lands.
	Sounds = {
		Purchase = "rbxassetid://0",
		Sell = "rbxassetid://0",
		BayUnlocked = "rbxassetid://0",
		Engine = "rbxassetid://0",
	},
	Particles = {
		Purchase = "rbxassetid://0",
		Sell = "rbxassetid://0",
	},

	Tweens = {
		ButtonAppear = 0.25, -- seconds
		CashCountUp = 0.4, -- seconds to count from old cash to new cash
		MoneyPopup = 0.8, -- seconds a floating "+$123" label lives
	},
}

return Config
