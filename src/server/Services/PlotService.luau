--!strict

-- Assigns each player one of Config.Plots.Count fixed plots, builds the
-- physical hub + plots once at server start, and reports world-click
-- events (bay stand / collect pad, which plot) to whoever is listening -
-- it does not decide what a "purchase" or "collect" means, that's
-- BayEconomyService's job. Plot assignment is runtime/session state (see
-- docs/DESIGN.md's Terminology section) - it never writes to DataService,
-- only reads it to drive visuals.

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local PlotBuilder = require(script.Parent.Parent.World.PlotBuilder)
local DataService = require(script.Parent.DataService)

export type Plot = PlotBuilder.Plot

local PlotService = {}

local plots: { Plot } = PlotBuilder.BuildHubAndPlots(Workspace)

local plotOwners: { [number]: Player } = {} -- plot index -> player
local playerPlotIndex: { [number]: number } = {} -- UserId -> plot index

local bayStandClickedEvent = Instance.new("BindableEvent")
local collectPadClickedEvent = Instance.new("BindableEvent")
PlotService.BayStandClicked = bayStandClickedEvent.Event :: RBXScriptSignal -- (player: Player, plotIndex: number)
PlotService.CollectPadClicked = collectPadClickedEvent.Event :: RBXScriptSignal -- (player: Player, plotIndex: number)

for _, plot in plots do
	local collectDetector = plot.collectPad:FindFirstChildOfClass("ClickDetector")
	if collectDetector then
		collectDetector.MouseClick:Connect(function(player: Player)
			collectPadClickedEvent:Fire(player, plot.index)
		end)
	end

	for _, stand in plot.bayStands do
		local detector = stand:FindFirstChildOfClass("ClickDetector")
		if detector then
			detector.MouseClick:Connect(function(player: Player)
				bayStandClickedEvent:Fire(player, plot.index)
			end)
		end
	end
end

local function findFreePlotIndex(): number?
	for index = 1, #plots do
		if not plotOwners[index] then
			return index
		end
	end
	return nil
end

function PlotService.GetPlot(player: Player): Plot?
	local index = playerPlotIndex[player.UserId]
	if not index then
		return nil
	end
	return plots[index]
end

function PlotService.GetPlotByIndex(index: number): Plot?
	return plots[index]
end

-- True if `player` is the current owner of `plotIndex`. Use this to guard
-- any plot-specific click before acting on it - a player can physically
-- walk to someone else's plot and click their buttons.
function PlotService.OwnsPlot(player: Player, plotIndex: number): boolean
	return playerPlotIndex[player.UserId] == plotIndex
end

-- Rebuilds this player's bay-stand/collect-pad visuals from their current
-- DataService economy state. Call after anything changes baysOwned or
-- pendingIncome.
function PlotService.RefreshPlotVisuals(player: Player)
	local plot = PlotService.GetPlot(player)
	if not plot then
		return
	end
	local economy = DataService.GetEconomy(player)
	if not economy then
		return
	end
	PlotBuilder.UpdateBayVisuals(plot, economy.baysOwned)
	PlotBuilder.UpdateCollectPadVisual(plot, economy.pendingIncome)
end

local function onPlayerAdded(player: Player)
	local index = findFreePlotIndex()
	if not index then
		warn(string.format("[PlotService] No free plot for %s - server is at capacity (%d plots)", player.Name, #plots))
		return
	end

	plotOwners[index] = player
	playerPlotIndex[player.UserId] = index
	player.RespawnLocation = plots[index].spawnPoint
end

local function onPlayerRemoving(player: Player)
	local index = playerPlotIndex[player.UserId]
	if not index then
		return
	end
	plotOwners[index] = nil
	playerPlotIndex[player.UserId] = nil
	PlotBuilder.ResetPlotVisuals(plots[index])
end

Players.PlayerAdded:Connect(onPlayerAdded)
Players.PlayerRemoving:Connect(onPlayerRemoving)

return PlotService
