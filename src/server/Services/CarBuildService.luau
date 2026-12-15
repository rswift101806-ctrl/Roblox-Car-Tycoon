--!strict

-- Turns the current garage part selection into a concrete placeholder car
-- on the lift (BuildCar), and turns a built car into cash at the
-- dealership pad (SellCar). Owns no player data of its own - everything
-- persisted goes through DataService; this module only owns the runtime
-- physical car instances it spawns, and cleans them up on rebuild, sell,
-- or the player leaving.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local DataService = require(script.Parent.DataService)
local PlotService = require(script.Parent.PlotService)
local CarModelBuilder = require(script.Parent.Parent.World.CarModelBuilder)
local PlayerDataSync = require(script.Parent.Parent.Util.PlayerDataSync)
local RateLimiter = require(script.Parent.Parent.Util.RateLimiter)

type CarStats = DataService.CarStats
type GarageParts = DataService.GarageParts

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local buildCarRemote = Remotes:WaitForChild("BuildCar") :: RemoteFunction
local sellCarRemote = Remotes:WaitForChild("SellCar") :: RemoteFunction

local CarBuildService = {}

type BuildCarResult = {
	success: boolean,
	reason: string?,
	stats: CarStats?,
}

type SellCarResult = {
	success: boolean,
	reason: string?,
	cashEarned: number?,
	cash: number?,
}

local buildLimiter = RateLimiter.new(Config.RateLimits.BuildCar)
local sellLimiter = RateLimiter.new(Config.RateLimits.SellCar)

-- The physical placeholder car model currently on each player's lift, if
-- any. The only state this module keeps - never player progression data.
local builtCarModels: { [number]: Model } = {}

local function destroyCarModel(player: Player)
	local model = builtCarModels[player.UserId]
	if model then
		model:Destroy()
		builtCarModels[player.UserId] = nil
	end
end

local function computeStats(parts: GarageParts): CarStats?
	local stats: CarStats = { speed = 0, acceleration = 0, handling = 0, value = 0 }
	for slotName, tier in parts do
		if tier < 1 then
			return nil -- a slot isn't equipped; caller is responsible for checking first
		end
		local tierConfig = Config.Parts[slotName][tier]
		if not tierConfig then
			return nil
		end
		stats.speed += tierConfig.Speed
		stats.acceleration += tierConfig.Acceleration
		stats.handling += tierConfig.Handling
		stats.value += tierConfig.Value
	end
	return stats
end

local function buildCar(player: Player): BuildCarResult
	if not buildLimiter:Check(player) then
		return { success = false, reason = "RateLimited" }
	end

	local garage = DataService.GetGarage(player)
	if not garage then
		return { success = false, reason = "NotLoaded" }
	end
	if garage.builtCar ~= nil then
		return { success = false, reason = "AlreadyBuilt" }
	end

	local stats = computeStats(garage.parts)
	if not stats then
		return { success = false, reason = "IncompleteParts" }
	end

	local plot = PlotService.GetPlot(player)
	if not plot then
		return { success = false, reason = "NoPlot" }
	end

	DataService.SetBuiltCar(player, {
		stats = stats,
		partsSnapshot = table.clone(garage.parts),
		builtAt = os.time(),
	})

	destroyCarModel(player) -- safety: shouldn't exist yet, but never leak one
	builtCarModels[player.UserId] = CarModelBuilder.Build(plot.liftAnchor.CFrame, stats, plot.model)

	PlayerDataSync.Push(player)

	return { success = true, stats = stats }
end

local function sellCar(player: Player): SellCarResult
	if not sellLimiter:Check(player) then
		return { success = false, reason = "RateLimited" }
	end

	local garage = DataService.GetGarage(player)
	if not garage or not garage.builtCar then
		return { success = false, reason = "NoCarBuilt" }
	end

	local plot = PlotService.GetPlot(player)
	if not plot then
		return { success = false, reason = "NoPlot" }
	end

	local character = player.Character
	local rootPart = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not rootPart then
		return { success = false, reason = "NoCharacter" }
	end
	local distance = (rootPart.Position - plot.dealershipPad.Position).Magnitude
	if distance > Config.Plots.DealershipRadius then
		return { success = false, reason = "NotAtDealership" }
	end

	local builtCar = garage.builtCar
	local sellPrice = math.floor(Config.SellPriceMultiplier * builtCar.stats.value)

	DataService.AddCar(
		player,
		string.format("Car sold %s for $%d", os.date("%Y-%m-%d %H:%M:%S", builtCar.builtAt), sellPrice)
	)
	DataService.AddCash(player, sellPrice)
	DataService.SetBuiltCar(player, nil)
	DataService.SetGarageParts(player, { Engine = 0, Tires = 0, Body = 0, Turbo = 0, Paint = 0 })
	destroyCarModel(player)

	PlayerDataSync.Push(player)

	return { success = true, cashEarned = sellPrice, cash = DataService.GetCash(player) }
end

buildCarRemote.OnServerInvoke = function(player: Player): BuildCarResult
	return buildCar(player)
end

sellCarRemote.OnServerInvoke = function(player: Player): SellCarResult
	return sellCar(player)
end

Players.PlayerRemoving:Connect(destroyCarModel)

return CarBuildService
