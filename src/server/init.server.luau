--!strict

local ServerScriptService = game:GetService("ServerScriptService")

local DataService = require(ServerScriptService.Server.Services.DataService)

print(string.format("[Server] Car Tycoon started (DataService loaded: %s)", tostring(DataService ~= nil)))
