--!strict

-- Passive bay income (a background tick that credits pendingIncome per
-- owned bay) plus the PurchaseBay/CollectIncome remote handlers and their
-- in-world ClickDetector triggers. Everything here reads/writes player
-- data only through DataService's accessors - this module runs the game
-- logic, DataService only stores the result.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local DataService = require(script.Parent.DataService)
local PlotService = require(script.Parent.PlotService)
local PlayerDataSync = require(script.Parent.Parent.Util.PlayerDataSync)
local RateLimiter = require(script.Parent.Parent.Util.RateLimiter)

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local purchaseBayRemote = Remotes:WaitForChild("PurchaseBay") :: RemoteFunction
local collectIncomeRemote = Remotes:WaitForChild("CollectIncome") :: RemoteFunction

local BayEconomyService = {}

type PurchaseBayResult = {
	success: boolean,
	reason: string?,
	cash: number?,
	baysOwned: number?,
}

type CollectIncomeResult = {
	success: boolean,
	reason: string?,
	collected: number?,
	cash: number?,
}

local purchaseLimiter = RateLimiter.new(Config.RateLimits.PurchaseBay)
local collectLimiter = RateLimiter.new(Config.RateLimits.CollectIncome)

-- Always buys "the next" bay for `player` - there is no bay index argument
-- anywhere in this path (remote or click), so there is nothing for a
-- client to lie about beyond who they are, which Roblox already
-- authenticates for us via the `player` parameter.
local function purchaseNextBay(player: Player): PurchaseBayResult
	if not purchaseLimiter:Check(player) then
		return { success = false, reason = "RateLimited" }
	end

	local economy = DataService.GetEconomy(player)
	if not economy then
		return { success = false, reason = "NotLoaded" }
	end

	local nextBay = economy.baysOwned + 1
	if nextBay > Config.Bays.Count then
		return { success = false, reason = "AllBaysOwned" }
	end

	local cost = Config.Bays.Cost[nextBay]
	if not cost then
		return { success = false, reason = "NoCostConfigured" }
	end

	if not DataService.TrySpend(player, cost) then
		return { success = false, reason = "InsufficientFunds" }
	end

	DataService.SetBaysOwned(player, nextBay)
	PlotService.RefreshPlotVisuals(player)
	PlayerDataSync.Push(player)

	return {
		success = true,
		cash = DataService.GetCash(player),
		baysOwned = nextBay,
	}
end

local function collectPendingIncome(player: Player): CollectIncomeResult
	if not collectLimiter:Check(player) then
		return { success = false, reason = "RateLimited" }
	end

	local collected = DataService.CollectIncome(player)
	if collected <= 0 then
		return { success = false, reason = "NothingToCollect" }
	end

	PlotService.RefreshPlotVisuals(player)
	PlayerDataSync.Push(player)

	return {
		success = true,
		collected = collected,
		cash = DataService.GetCash(player),
	}
end

purchaseBayRemote.OnServerInvoke = function(player: Player): PurchaseBayResult
	return purchaseNextBay(player)
end

collectIncomeRemote.OnServerInvoke = function(player: Player): CollectIncomeResult
	return collectPendingIncome(player)
end

-- In-world "classic tycoon" buttons: clicking a bay stand or the collect
-- pad goes through the exact same validated, rate-limited functions as
-- the remotes above - a click is just another trigger, not a separate
-- code path. Only acts if the clicker actually owns that plot, since
-- anyone can physically walk up and click someone else's button.
PlotService.BayStandClicked:Connect(function(player: Player, plotIndex: number)
	if not PlotService.OwnsPlot(player, plotIndex) then
		return
	end
	purchaseNextBay(player)
end)

PlotService.CollectPadClicked:Connect(function(player: Player, plotIndex: number)
	if not PlotService.OwnsPlot(player, plotIndex) then
		return
	end
	collectPendingIncome(player)
end)

local function incomeTick()
	for _, player in Players:GetPlayers() do
		local economy = DataService.GetEconomy(player)
		if economy and economy.baysOwned > 0 then
			local amount = economy.baysOwned * Config.Bays.IncomePerBayPerTick
			DataService.AddPendingIncome(player, amount)
			PlotService.RefreshPlotVisuals(player)
			PlayerDataSync.Push(player)
		end
	end
end

local function incomeTickLoop()
	while true do
		task.wait(Config.Bays.TickSeconds)
		incomeTick()
	end
end

-- A newly-loaded player's plot visuals start from whatever PlotBuilder
-- built by default; refresh as soon as their real economy data is in.
DataService.PlayerDataLoaded:Connect(function(player: Player)
	PlotService.RefreshPlotVisuals(player)
	PlayerDataSync.Push(player)
end)

task.spawn(incomeTickLoop)

return BayEconomyService
