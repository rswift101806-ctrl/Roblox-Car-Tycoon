--!strict

local ServerScriptService = game:GetService("ServerScriptService")

local Server = ServerScriptService.Server

local DataService = require(Server.Services.DataService)
local PlotService = require(Server.Services.PlotService)
local BayEconomyService = require(Server.Services.BayEconomyService)

print(
	string.format(
		"[Server] Car Tycoon started (DataService: %s, PlotService: %s, BayEconomyService: %s)",
		tostring(DataService ~= nil),
		tostring(PlotService ~= nil),
		tostring(BayEconomyService ~= nil)
	)
)
