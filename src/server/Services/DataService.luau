--!strict

-- The single source of truth for all player data. No other module may read
-- or write player cash/cars/upgrades directly - everything goes through here.

local Players = game:GetService("Players")

export type PlayerData = {
	cash: number,
	cars: { string },
}

local DataService = {}

local DEFAULT_DATA: PlayerData = {
	cash = 100,
	cars = {},
}

local playerData: { [number]: PlayerData } = {}

local function copyDefaultData(): PlayerData
	return {
		cash = DEFAULT_DATA.cash,
		cars = {},
	}
end

function DataService.Get(player: Player): PlayerData?
	return playerData[player.UserId]
end

function DataService.GetCash(player: Player): number
	local data = playerData[player.UserId]
	if not data then
		return 0
	end
	return data.cash
end

function DataService.AddCash(player: Player, amount: number): number
	local data = playerData[player.UserId]
	if not data then
		return 0
	end
	data.cash += amount
	return data.cash
end

function DataService.TrySpend(player: Player, amount: number): boolean
	local data = playerData[player.UserId]
	if not data or amount <= 0 or data.cash < amount then
		return false
	end
	data.cash -= amount
	return true
end

function DataService.AddCar(player: Player, carName: string)
	local data = playerData[player.UserId]
	if not data then
		return
	end
	table.insert(data.cars, carName)
end

local function onPlayerAdded(player: Player)
	-- TODO: load saved data from a DataStore instead of defaults.
	playerData[player.UserId] = copyDefaultData()
end

local function onPlayerRemoving(player: Player)
	-- TODO: persist playerData[player.UserId] to a DataStore before clearing.
	playerData[player.UserId] = nil
end

Players.PlayerAdded:Connect(onPlayerAdded)
Players.PlayerRemoving:Connect(onPlayerRemoving)

return DataService
