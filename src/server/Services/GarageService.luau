--!strict

-- Buying/equipping parts into the 5 garage slots (SelectPart). Slots lock
-- once a car is built - see CarBuildService for Build/Sell, which is the
-- only thing allowed to clear a builtCar and unlock slots again.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local DataService = require(script.Parent.DataService)
local PlayerDataSync = require(script.Parent.Parent.Util.PlayerDataSync)
local RateLimiter = require(script.Parent.Parent.Util.RateLimiter)

type PartSlot = DataService.PartSlot

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local selectPartRemote = Remotes:WaitForChild("SelectPart") :: RemoteFunction

local GarageService = {}

type SelectPartResult = {
	success: boolean,
	reason: string?,
	cash: number?,
	garage: DataService.GarageState?,
}

local VALID_SLOTS: { [string]: boolean } = {
	Engine = true,
	Tires = true,
	Body = true,
	Turbo = true,
	Paint = true,
}

local selectPartLimiter = RateLimiter.new(Config.RateLimits.SelectPart)

local function selectPart(player: Player, slot: unknown, tier: unknown): SelectPartResult
	if not selectPartLimiter:Check(player) then
		return { success = false, reason = "RateLimited" }
	end

	if type(slot) ~= "string" or not VALID_SLOTS[slot] then
		return { success = false, reason = "InvalidSlot" }
	end
	if type(tier) ~= "number" or tier ~= math.floor(tier) or tier < 1 or tier > #Config.TierNames then
		return { success = false, reason = "InvalidTier" }
	end

	local garage = DataService.GetGarage(player)
	if not garage then
		return { success = false, reason = "NotLoaded" }
	end
	if garage.builtCar ~= nil then
		return { success = false, reason = "CarAlreadyBuilt" }
	end

	local partSlot = slot :: PartSlot
	if garage.parts[partSlot] == tier then
		return { success = false, reason = "AlreadyEquipped" }
	end

	local tierConfig = Config.Parts[partSlot][tier]
	if not tierConfig then
		return { success = false, reason = "InvalidTier" }
	end

	if not DataService.TrySpend(player, tierConfig.Cost) then
		return { success = false, reason = "InsufficientFunds" }
	end

	local newParts = table.clone(garage.parts)
	newParts[partSlot] = tier
	DataService.SetGarageParts(player, newParts)
	PlayerDataSync.Push(player)

	return {
		success = true,
		cash = DataService.GetCash(player),
		garage = DataService.GetGarage(player),
	}
end

selectPartRemote.OnServerInvoke = function(player: Player, slot: unknown, tier: unknown): SelectPartResult
	return selectPart(player, slot, tier)
end

return GarageService
