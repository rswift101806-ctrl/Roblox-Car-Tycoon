--!strict

-- Builds a drivable placeholder car: a VehicleSeat chassis with 4 wheels
-- on motorized HingeConstraints, tuned from a built car's stats via
-- Config.Vehicle. No BodyMovers anywhere - driving force comes entirely
-- from the seat's native Throttle/Steer/Torque/MaxSpeed/TurnSpeed, which
-- auto-detect hinge motors connected *rigidly* to the seat.
--
-- Deliberately no per-wheel spring suspension: VehicleSeat only forwards
-- Throttle/Steer to hinge motors reachable through a *rigid* connection
-- (see VehicleSeat.AreHingesDetected docs) - a spring between a wheel and
-- the chassis would break that detection. Suspension "feel" is out of
-- scope for this pass; see docs/PROGRESS.md.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

local VehicleBuilder = {}

export type BuiltStats = {
	speed: number,
	acceleration: number,
	handling: number,
	value: number,
}

local function statColor(speed: number, acceleration: number, handling: number): Color3
	local total = math.max(speed + acceleration + handling, 1)
	local speedFrac = speed / total
	local handlingFrac = handling / total
	return Color3.new(0.3 + speedFrac * 0.6, 0.35, 0.3 + handlingFrac * 0.6)
end

-- Builds a drivable car at `cframe` (facing the same direction as `cframe`'s
-- look vector), parented to `parent`. Returns the Model; its PrimaryPart is
-- the VehicleSeat.
function VehicleBuilder.Build(cframe: CFrame, stats: BuiltStats, parent: Instance): Model
	local VehicleConfig = Config.Vehicle
	local chassisSize = Config.Car.ChassisSize
	local wheelRadius = Config.Car.WheelRadius
	local wheelWidth = Config.Car.WheelWidth

	local model = Instance.new("Model")
	model.Name = "DrivableCar"

	local seat = Instance.new("VehicleSeat")
	seat.Name = "Seat"
	seat.Size = chassisSize
	seat.CFrame = cframe * CFrame.new(0, chassisSize.Y / 2 + wheelRadius, 0)
	seat.Color = statColor(stats.speed, stats.acceleration, stats.handling)
	seat.MaxSpeed = VehicleConfig.BaseMaxSpeed + stats.speed * VehicleConfig.MaxSpeedPerSpeedStat
	seat.Torque = VehicleConfig.BaseTorque + stats.acceleration * VehicleConfig.TorquePerAccelerationStat
	seat.TurnSpeed = VehicleConfig.BaseTurnSpeed + stats.handling * VehicleConfig.TurnSpeedPerHandlingStat
	seat.Parent = model
	model.PrimaryPart = seat

	local friction = VehicleConfig.BaseWheelFriction + stats.handling * VehicleConfig.WheelFrictionPerHandlingStat

	local wheelOffsets = {
		Vector3.new(chassisSize.X / 2 + wheelWidth / 2, -chassisSize.Y / 2, chassisSize.Z / 2 - wheelRadius),
		Vector3.new(-(chassisSize.X / 2 + wheelWidth / 2), -chassisSize.Y / 2, chassisSize.Z / 2 - wheelRadius),
		Vector3.new(chassisSize.X / 2 + wheelWidth / 2, -chassisSize.Y / 2, -(chassisSize.Z / 2 - wheelRadius)),
		Vector3.new(-(chassisSize.X / 2 + wheelWidth / 2), -chassisSize.Y / 2, -(chassisSize.Z / 2 - wheelRadius)),
	}

	for i, offset in wheelOffsets do
		local wheelCFrame = seat.CFrame * CFrame.new(offset) * CFrame.Angles(0, 0, math.rad(90))

		local wheel = Instance.new("Part")
		wheel.Name = "Wheel" .. i
		wheel.Shape = Enum.PartType.Cylinder
		wheel.Size = Vector3.new(wheelWidth, wheelRadius * 2, wheelRadius * 2)
		wheel.CFrame = wheelCFrame
		wheel.Color = Color3.fromRGB(30, 30, 30)
		wheel.CustomPhysicalProperties = PhysicalProperties.new(0.7, friction, 0.1, 1, 1)
		wheel.Parent = model

		local seatAttachment = Instance.new("Attachment")
		seatAttachment.Name = "WheelMount" .. i
		seatAttachment.CFrame = CFrame.new(offset) * CFrame.Angles(0, 0, math.rad(90))
		seatAttachment.Parent = seat

		local wheelAttachment = Instance.new("Attachment")
		wheelAttachment.Name = "Axle"
		wheelAttachment.Parent = wheel

		local hinge = Instance.new("HingeConstraint")
		hinge.Name = "DriveHinge" .. i
		hinge.Attachment0 = seatAttachment
		hinge.Attachment1 = wheelAttachment
		hinge.ActuatorType = Enum.ActuatorType.Motor
		-- Tie each wheel's own torque ceiling to this car's configured
		-- Torque, rather than a flat magic number: a huge, mismatched
		-- MotorMaxTorque makes the wheel snap to the seat's target
		-- angular velocity instantly, which both breaks any server-side
		-- velocity clamp (it gets overridden within one physics step) and
		-- makes acceleration feel like a teleport instead of a ramp.
		hinge.MotorMaxTorque = seat.Torque
		hinge.Parent = seat
	end

	model.Parent = parent
	return model
end

return VehicleBuilder
