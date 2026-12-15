--!strict

-- Spawns/despawns the player's drivable car (SpawnCar) and lets them
-- right it after a flip (FlipReset). Network ownership of a spawned car
-- goes to its driver for responsive input; the server still polls every
-- active car's speed on a fixed interval and clamps it back to that
-- car's real stat-derived cap - never trusting the client's physics.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local DataService = require(script.Parent.DataService)
local PlotService = require(script.Parent.PlotService)
local VehicleBuilder = require(script.Parent.Parent.World.VehicleBuilder)
local RateLimiter = require(script.Parent.Parent.Util.RateLimiter)

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local spawnCarRemote = Remotes:WaitForChild("SpawnCar") :: RemoteFunction
local flipResetRemote = Remotes:WaitForChild("FlipReset") :: RemoteFunction

local DrivingService = {}

type SpawnCarResult = { success: boolean, reason: string? }
type FlipResetResult = { success: boolean, reason: string? }

local spawnLimiter = RateLimiter.new(Config.Vehicle.SpawnCooldownSeconds)
local flipResetLimiter = RateLimiter.new(Config.Vehicle.FlipResetCooldownSeconds)

-- The one active drivable car per player, if any. Runtime state only -
-- never persisted, never player data.
local activeVehicles: { [number]: Model } = {}

local function despawnCar(player: Player)
	local model = activeVehicles[player.UserId]
	if model then
		model:Destroy()
		activeVehicles[player.UserId] = nil
	end
end

local function spawnCar(player: Player): SpawnCarResult
	if not spawnLimiter:Check(player) then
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
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		return { success = false, reason = "NoCharacter" }
	end

	despawnCar(player) -- only one active car per player

	local spawnCFrame = plot.driveSpawnPad.CFrame + Vector3.new(0, 3, 0)
	local model = VehicleBuilder.Build(spawnCFrame, garage.builtCar.stats, plot.model)
	local seat = model.PrimaryPart :: VehicleSeat

	seat:SetNetworkOwner(player) -- responsive input for the driver; server still polls speed below
	seat:Sit(humanoid)

	activeVehicles[player.UserId] = model

	return { success = true }
end

local function flipReset(player: Player): FlipResetResult
	if not flipResetLimiter:Check(player) then
		return { success = false, reason = "RateLimited" }
	end

	local model = activeVehicles[player.UserId]
	local seat = model and (model.PrimaryPart :: VehicleSeat?)
	if not seat then
		return { success = false, reason = "NoActiveCar" }
	end

	local tiltAngle = math.deg(math.acos(math.clamp(seat.CFrame.UpVector:Dot(Vector3.yAxis), -1, 1)))
	if tiltAngle < Config.Vehicle.FlipResetUpAngleDegrees then
		return { success = false, reason = "NotFlipped" }
	end

	local flatLook = seat.CFrame.LookVector * Vector3.new(1, 0, 1)
	if flatLook.Magnitude < 0.01 then
		flatLook = Vector3.new(0, 0, -1)
	end
	local uprightPosition = seat.Position + Vector3.new(0, 2, 0)
	seat.CFrame = CFrame.lookAt(uprightPosition, uprightPosition + flatLook)
	seat.AssemblyLinearVelocity = Vector3.zero
	seat.AssemblyAngularVelocity = Vector3.zero

	return { success = true }
end

spawnCarRemote.OnServerInvoke = function(player: Player): SpawnCarResult
	return spawnCar(player)
end

flipResetRemote.OnServerInvoke = function(player: Player): FlipResetResult
	return flipReset(player)
end

Players.PlayerRemoving:Connect(despawnCar)

-- A respawning character leaves its old car behind with no driver; despawn
-- it rather than leak an abandoned vehicle. CharacterAdded fires for the
-- player's very first spawn too, when there's nothing to despawn yet.
Players.PlayerAdded:Connect(function(player: Player)
	player.CharacterAdded:Connect(function()
		despawnCar(player)
	end)
end)

-- Server-authoritative speed cap: the driver's client has network
-- ownership for responsive controls, but the server still periodically
-- clamps velocity back to that car's real stat-derived MaxSpeed (with a
-- small tolerance for slopes/momentum) so no client-side speed hack can
-- exceed what the car's actual build should allow.
--
-- The driver owns the network for responsive controls, so a cheating
-- client's own next physics replication could otherwise immediately
-- overwrite a plain velocity clamp. On a violation this also briefly
-- revokes network ownership back to the server (so the server's physics
-- step is the one actually authoritative for a moment) before handing
-- it back to the driver.
local NETWORK_OWNERSHIP_RECLAIM_SECONDS = 1

local function enforceSpeedCaps()
	for userId, model in activeVehicles do
		local seat = model.PrimaryPart :: VehicleSeat?
		if not seat or not seat.Parent then
			activeVehicles[userId] = nil
			continue
		end
		local cap = seat.MaxSpeed * Config.Vehicle.SpeedCapToleranceMultiplier
		local velocity = seat.AssemblyLinearVelocity
		if velocity.Magnitude > cap then
			seat:SetNetworkOwner(nil) -- reclaim authoritative physics for this correction
			seat.AssemblyLinearVelocity = velocity.Unit * cap
			task.delay(NETWORK_OWNERSHIP_RECLAIM_SECONDS, function()
				local player = Players:GetPlayerByUserId(userId)
				if player and seat.Parent and activeVehicles[userId] == model then
					seat:SetNetworkOwner(player)
				end
			end)
		end
	end
end

task.spawn(function()
	while true do
		task.wait(Config.Vehicle.SpeedCheckIntervalSeconds)
		enforceSpeedCaps()
	end
end)

return DrivingService
