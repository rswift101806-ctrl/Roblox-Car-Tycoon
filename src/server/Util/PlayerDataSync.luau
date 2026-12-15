--!strict

-- Pushes a player's own cash/garage/economy/bestDragTime to their client
-- over the PlayerDataUpdated RemoteEvent. Every system that changes a
-- player's data through DataService calls PlayerDataSync.Push(player)
-- afterward, instead of building its own payload/remote call - this is the
-- one place that shapes what the client receives.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local DataService = require(script.Parent.Parent.Services.DataService)

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local playerDataUpdated = Remotes:WaitForChild("PlayerDataUpdated") :: RemoteEvent

local PlayerDataSync = {}

function PlayerDataSync.Push(player: Player)
	local data = DataService.Get(player)
	if not data then
		return
	end
	playerDataUpdated:FireClient(player, {
		cash = data.cash,
		garage = data.garage,
		economy = data.economy,
		bestDragTime = data.bestDragTime,
	})
end

return PlayerDataSync
