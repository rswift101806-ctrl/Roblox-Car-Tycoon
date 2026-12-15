--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

print(string.format("[Client] Car Tycoon started (starting cash: %d)", Config.StartingCash))
