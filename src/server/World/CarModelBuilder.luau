--!strict

-- Builds a placeholder car model for CarBuildService: a tinted chassis
-- block plus four wheel cylinders, sized/colored by the built car's
-- stats. No drivetrain/physics here - driving comes in a later system.
-- Real art replaces this; nothing else should assume these exact parts.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

local CarModelBuilder = {}

-- Maps a stat's rough magnitude to a 0-1 visual intensity for tinting -
-- purely cosmetic, never used for anything that affects gameplay.
local function statColor(speed: number, acceleration: number, handling: number): Color3
	local total = math.max(speed + acceleration + handling, 1)
	local speedFrac = speed / total
	local handlingFrac = handling / total
	-- Fast builds skew red, nimble builds skew blue, balanced stays grey-green.
	return Color3.new(0.3 + speedFrac * 0.6, 0.35, 0.3 + handlingFrac * 0.6)
end

export type BuiltStats = {
	speed: number,
	acceleration: number,
	handling: number,
	value: number,
}

-- Builds a placeholder car at `cframe` (typically a plot's liftAnchor),
-- parented to `parent`. Returns the Model so the caller can track/destroy
-- it later.
function CarModelBuilder.Build(cframe: CFrame, stats: BuiltStats, parent: Instance): Model
	local model = Instance.new("Model")
	model.Name = "BuiltCar"

	local color = statColor(stats.speed, stats.acceleration, stats.handling)
	local chassisSize = Config.Car.ChassisSize

	local chassis = Instance.new("Part")
	chassis.Name = "Chassis"
	chassis.Size = chassisSize
	chassis.CFrame = cframe * CFrame.new(0, chassisSize.Y / 2 + Config.Car.WheelRadius, 0)
	chassis.Color = color
	chassis.Anchored = true
	chassis.Parent = model
	model.PrimaryPart = chassis

	local wheelRadius = Config.Car.WheelRadius
	local wheelWidth = Config.Car.WheelWidth
	local wheelOffsets = {
		Vector3.new(chassisSize.X / 2 + wheelWidth / 2, -chassisSize.Y / 2, chassisSize.Z / 2 - wheelRadius),
		Vector3.new(-(chassisSize.X / 2 + wheelWidth / 2), -chassisSize.Y / 2, chassisSize.Z / 2 - wheelRadius),
		Vector3.new(chassisSize.X / 2 + wheelWidth / 2, -chassisSize.Y / 2, -(chassisSize.Z / 2 - wheelRadius)),
		Vector3.new(-(chassisSize.X / 2 + wheelWidth / 2), -chassisSize.Y / 2, -(chassisSize.Z / 2 - wheelRadius)),
	}
	for i, offset in wheelOffsets do
		local wheel = Instance.new("Part")
		wheel.Name = "Wheel" .. i
		wheel.Shape = Enum.PartType.Cylinder
		wheel.Size = Vector3.new(wheelWidth, wheelRadius * 2, wheelRadius * 2)
		wheel.CFrame = chassis.CFrame * CFrame.new(offset) * CFrame.Angles(0, 0, math.rad(90))
		wheel.Color = Color3.fromRGB(30, 30, 30)
		wheel.Anchored = true
		wheel.Parent = model
	end

	model.Parent = parent
	return model
end

return CarModelBuilder
