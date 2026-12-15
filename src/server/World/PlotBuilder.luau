--!strict

-- Builds the hub + fixed plots once at server start: a baseplate, the 6
-- bay-stand placeholders, a collect pad, and placeholder anchors for the
-- lift/dealership pad that a later system (CarBuilder) builds behavior
-- onto. Pure world construction and visual state - no economy/ownership
-- logic lives here; see PlotService/BayEconomyService for that.

local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

export type Plot = {
	index: number,
	model: Model,
	spawnPoint: BasePart,
	bayStands: { BasePart }, -- 1..Config.Bays.Count
	collectPad: BasePart,
	liftAnchor: BasePart, -- placeholder; CarBuilder places the actual lift here
	dealershipPad: BasePart, -- placeholder; CarBuilder wires selling here
	driveSpawnPad: BasePart, -- where DrivingService spawns the player's drivable car
}

local PlotBuilder = {}

local BAY_COLOR_OWNED = Color3.fromRGB(70, 150, 90)
local BAY_COLOR_BUYABLE = Color3.fromRGB(230, 200, 60)
local BAY_COLOR_HIDDEN = Color3.fromRGB(60, 60, 65)
local COLLECT_PAD_COLOR = Color3.fromRGB(80, 140, 220)

local function newPart(name: string, size: Vector3, cframe: CFrame, color: Color3, parent: Instance): BasePart
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.CFrame = cframe
	part.Color = color
	part.Anchored = true
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = parent
	return part
end

local function addLabel(part: BasePart, text: string): TextLabel
	local billboard = Instance.new("BillboardGui")
	billboard.Name = "Label"
	billboard.Size = UDim2.new(4, 0, 2, 0)
	billboard.StudsOffset = Vector3.new(0, part.Size.Y / 2 + 1, 0)
	billboard.AlwaysOnTop = true
	billboard.Parent = part

	local label = Instance.new("TextLabel")
	label.Name = "Text"
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.TextScaled = true
	label.Font = Enum.Font.GothamBold
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextStrokeTransparency = 0.5
	label.Text = text
	label.Parent = billboard

	return label
end

local function getLabel(part: BasePart): TextLabel?
	local billboard = part:FindFirstChild("Label")
	if not billboard then
		return nil
	end
	return billboard:FindFirstChild("Text") :: TextLabel?
end

local function buildHub(parent: Instance)
	local hub = Instance.new("Model")
	hub.Name = "Hub"
	hub.Parent = parent

	local plaza = Instance.new("Part")
	plaza.Name = "Plaza"
	plaza.Shape = Enum.PartType.Cylinder
	-- A Cylinder's axis is its local X; rotate 90 degrees around Z so it
	-- lies flat with the axis pointing up (a disc, not a log).
	plaza.Size = Vector3.new(2, Config.Plots.HubRadius * 2, Config.Plots.HubRadius * 2)
	plaza.CFrame = CFrame.new(0, -1, 0) * CFrame.Angles(0, 0, math.rad(90))
	plaza.Color = Color3.fromRGB(120, 120, 130)
	plaza.Anchored = true
	plaza.Parent = hub

	-- Fallback spawn so the engine always has at least one SpawnLocation;
	-- PlotService overrides Player.RespawnLocation per-player once a plot
	-- is assigned, so this is only used before that (or for overflow
	-- players with no plot).
	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "FallbackSpawn"
	spawn.Size = Vector3.new(6, 1, 6)
	spawn.CFrame = CFrame.new(0, 0.5, 0)
	spawn.Anchored = true
	spawn.CanCollide = true
	spawn.Neutral = true
	spawn.Transparency = 0.5
	spawn.Color = Color3.fromRGB(150, 150, 160)
	spawn.Parent = hub
end

local function buildPlot(index: number, parent: Instance): Plot
	local count = Config.Plots.Count
	local angle = (index - 1) * (2 * math.pi / count)
	local center = Vector3.new(math.cos(angle) * Config.Plots.Radius, 0, math.sin(angle) * Config.Plots.Radius)
	-- LookVector points from center toward the origin, so local -Z faces
	-- the hub and local +Z is the back of the plot.
	local plotCFrame = CFrame.new(center, Vector3.new(0, 0, 0))

	local model = Instance.new("Model")
	model.Name = "Plot" .. index
	model.Parent = parent

	local width = Config.Plots.Width
	local depth = Config.Plots.Depth

	newPart(
		"Baseplate",
		Vector3.new(width, 1, depth),
		plotCFrame * CFrame.new(0, -0.5, 0),
		Color3.fromRGB(100, 100, 100),
		model
	)

	-- Bay stands, in a row near the back edge (away from the hub).
	local standSize = Config.Bays.StandSize
	local spacing = Config.Bays.Spacing
	local bayCount = Config.Bays.Count
	local rowStartX = -(spacing * (bayCount - 1)) / 2
	local bayStands: { BasePart } = {}
	for bayIndex = 1, bayCount do
		local localX = rowStartX + (bayIndex - 1) * spacing
		local localZ = depth / 2 - 8
		local stand = newPart(
			"Bay" .. bayIndex,
			standSize,
			plotCFrame * CFrame.new(localX, standSize.Y / 2, localZ),
			BAY_COLOR_OWNED,
			model
		)
		addLabel(stand, "Bay " .. bayIndex)
		local detector = Instance.new("ClickDetector")
		detector:SetAttribute("BayIndex", bayIndex)
		detector.Parent = stand
		table.insert(bayStands, stand)
	end

	local collectPad = newPart(
		"CollectPad",
		Vector3.new(8, 1, 8),
		plotCFrame * CFrame.new(0, 0.5, depth / 2 - 20),
		COLLECT_PAD_COLOR,
		model
	)
	addLabel(collectPad, "Collect\n$0")
	Instance.new("ClickDetector").Parent = collectPad

	local liftAnchor = newPart(
		"LiftAnchor",
		Vector3.new(10, 1, 14),
		plotCFrame * CFrame.new(0, 0.5, -10),
		Color3.fromRGB(90, 90, 100),
		model
	)
	addLabel(liftAnchor, "Lift")

	local dealershipPad = newPart(
		"DealershipPad",
		Vector3.new(8, 1, 8),
		plotCFrame * CFrame.new(-18, 0.5, -10),
		Color3.fromRGB(200, 90, 90),
		model
	)
	addLabel(dealershipPad, "Sell")

	local driveSpawnPad = newPart(
		"DriveSpawnPad",
		Vector3.new(8, 1, 10),
		plotCFrame * CFrame.new(18, 0.5, -10),
		Color3.fromRGB(90, 160, 200),
		model
	)
	addLabel(driveSpawnPad, "Drive")

	-- Player.RespawnLocation requires an actual SpawnLocation instance, not
	-- just any BasePart.
	local spawnPoint = Instance.new("SpawnLocation")
	spawnPoint.Name = "SpawnPoint"
	spawnPoint.Size = Vector3.new(6, 1, 6)
	spawnPoint.CFrame = plotCFrame * CFrame.new(0, 0.5, depth / 2 - 2)
	spawnPoint.Color = Color3.fromRGB(150, 150, 160)
	spawnPoint.Anchored = true
	spawnPoint.Neutral = false -- per-player via Player.RespawnLocation; not part of the global spawn pool
	spawnPoint.TeamColor = BrickColor.new("Medium stone grey")
	spawnPoint.Transparency = 0.7
	spawnPoint.Parent = model

	return {
		index = index,
		model = model,
		spawnPoint = spawnPoint,
		bayStands = bayStands,
		collectPad = collectPad,
		liftAnchor = liftAnchor,
		dealershipPad = dealershipPad,
		driveSpawnPad = driveSpawnPad,
	}
end

function PlotBuilder.BuildHubAndPlots(parent: Instance): { Plot }
	buildHub(parent)

	local plots: { Plot } = {}
	for index = 1, Config.Plots.Count do
		table.insert(plots, buildPlot(index, parent))
	end
	return plots
end

local function hideBayStand(stand: BasePart)
	stand.Transparency = 1
	stand.CanCollide = false
	stand.Color = BAY_COLOR_HIDDEN
end

-- Shows every bay up to `baysOwned` as solid/owned, the next unowned bay
-- (if any remain) as the buyable "next" stand - tweened in if it just
-- became visible - and every bay after that hidden. Each bay stand's
-- ClickDetector is permanent (created once in buildPlot); the actual
-- purchase handler is what decides whether a click does anything, so
-- hiding a stand here is presentation only, not the security boundary.
function PlotBuilder.UpdateBayVisuals(plot: Plot, baysOwned: number)
	for bayIndex, stand in plot.bayStands do
		local textLabel = getLabel(stand)

		if bayIndex <= baysOwned then
			stand.Transparency = 0
			stand.CanCollide = true
			stand.Color = BAY_COLOR_OWNED
			if textLabel then
				textLabel.Text = "Bay " .. bayIndex .. "\nOwned"
			end
		elseif bayIndex == baysOwned + 1 then
			local wasHidden = stand.Transparency >= 1
			stand.CanCollide = true
			stand.Color = BAY_COLOR_BUYABLE
			if textLabel then
				local cost = Config.Bays.Cost[bayIndex]
				textLabel.Text = "Bay " .. bayIndex .. "\n$" .. tostring(cost)
			end

			if wasHidden then
				stand.Transparency = 1
				local tween = TweenService:Create(
					stand,
					TweenInfo.new(Config.Tweens.ButtonAppear, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
					{ Transparency = 0 }
				)
				tween:Play()
			else
				stand.Transparency = 0
			end
		else
			hideBayStand(stand)
		end
	end
end

function PlotBuilder.UpdateCollectPadVisual(plot: Plot, pendingIncome: number)
	local textLabel = getLabel(plot.collectPad)
	if textLabel then
		textLabel.Text = string.format("Collect\n$%d", pendingIncome)
	end
end

-- Resets a plot to its unclaimed look when its player leaves: every bay
-- stand hidden (even bay 1 - there's no owner to grant it for free) and
-- the collector cleared.
function PlotBuilder.ResetPlotVisuals(plot: Plot)
	for _, stand in plot.bayStands do
		hideBayStand(stand)
	end
	PlotBuilder.UpdateCollectPadVisual(plot, 0)
end

return PlotBuilder
