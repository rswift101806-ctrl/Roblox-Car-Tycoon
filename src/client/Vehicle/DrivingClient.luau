--!strict

-- Cosmetic-only driving feel for whichever VehicleSeat the local player is
-- currently sitting in: engine pitch, a simple speedometer, and the R-key
-- flip-reset request. Never computes or sends anything that affects
-- gameplay state - the server is the only thing that decides whether a
-- flip-reset is allowed, and nothing here feeds into scoring/economy.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage.Shared.Config)

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local flipResetRemote = Remotes:WaitForChild("FlipReset") :: RemoteFunction

local player = Players.LocalPlayer

local DrivingClient = {}

local function buildHud(): TextLabel
	local gui = Instance.new("ScreenGui")
	gui.Name = "DrivingHud"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.Enabled = false
	gui.Parent = player:WaitForChild("PlayerGui")

	local label = Instance.new("TextLabel")
	label.Name = "Speedometer"
	label.AnchorPoint = Vector2.new(1, 1)
	label.Position = UDim2.new(1, -24, 1, -24)
	label.Size = UDim2.new(0, 160, 0, 40)
	label.BackgroundTransparency = 0.4
	label.BackgroundColor3 = Color3.new(0, 0, 0)
	label.TextColor3 = Color3.new(1, 1, 1)
	label.Font = Enum.Font.GothamBold
	label.TextScaled = true
	label.Text = "0 studs/s"
	label.Parent = gui

	return label
end

local speedLabel = buildHud()
local hud = speedLabel.Parent :: ScreenGui

-- Config.Sounds.Engine is a placeholder ("rbxassetid://0") until real
-- audio lands; even assigning that id to SoundId triggers a failed-asset
-- warning, so leave it unset entirely until there's a real id to play.
local hasEngineSoundAsset = Config.Sounds.Engine ~= "" and Config.Sounds.Engine ~= "rbxassetid://0"

local engineSound = Instance.new("Sound")
engineSound.Name = "EngineSound"
if hasEngineSoundAsset then
	engineSound.SoundId = Config.Sounds.Engine
end
engineSound.Looped = true
engineSound.Volume = 0.4

local currentSeat: VehicleSeat? = nil

local function onSeatChanged(seat: VehicleSeat?)
	currentSeat = seat
	hud.Enabled = seat ~= nil
	if seat then
		engineSound.Parent = seat
		if hasEngineSoundAsset then
			engineSound:Play()
		end
	else
		engineSound:Stop()
		engineSound.Parent = nil
	end
end

local function watchCharacter(character: Model)
	local humanoid = character:WaitForChild("Humanoid") :: Humanoid
	humanoid:GetPropertyChangedSignal("SeatPart"):Connect(function()
		local seatPart = humanoid.SeatPart
		onSeatChanged(if seatPart and seatPart:IsA("VehicleSeat") then seatPart else nil)
	end)
end

if player.Character then
	watchCharacter(player.Character)
end
player.CharacterAdded:Connect(watchCharacter)

RunService.RenderStepped:Connect(function()
	local seat = currentSeat
	if not seat or not seat.Parent then
		return
	end

	local speed = seat.AssemblyLinearVelocity.Magnitude
	speedLabel.Text = string.format("%d studs/s", math.floor(speed))

	local pitchAlpha = math.clamp(speed / Config.Vehicle.EnginePitchSpeedRange, 0, 1)
	engineSound.PlaybackSpeed = Config.Vehicle.EnginePitchMin
		+ (Config.Vehicle.EnginePitchMax - Config.Vehicle.EnginePitchMin) * pitchAlpha
end)

local flipResetOnCooldown = false
UserInputService.InputBegan:Connect(function(input, gameProcessedEvent)
	if gameProcessedEvent or input.KeyCode ~= Enum.KeyCode.R then
		return
	end
	if not currentSeat or flipResetOnCooldown then
		return
	end
	flipResetOnCooldown = true
	flipResetRemote:InvokeServer()
	task.wait(Config.Vehicle.FlipResetCooldownSeconds)
	flipResetOnCooldown = false
end)

return DrivingClient
