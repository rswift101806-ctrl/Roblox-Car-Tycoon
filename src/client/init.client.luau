--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local DrivingClient = require(script.Vehicle.DrivingClient)

print(
	string.format(
		"[Client] Car Tycoon started (starting cash: %d, DrivingClient: %s)",
		Config.StartingCash,
		tostring(DrivingClient ~= nil)
	)
)
