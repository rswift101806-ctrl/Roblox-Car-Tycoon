--!strict

-- The single source of truth for all player data. No other module may read
-- or write player cash/cars/garage/upgrades/economy directly - everything
-- goes through here. Schema: docs/DESIGN.md.
--
-- Persistence: DataStoreService with per-player session locking (so two
-- servers never both think they own a player's save), retries with
-- backoff on every DataStore call, autosave every AUTOSAVE_INTERVAL
-- seconds, a final save on PlayerRemoving / BindToClose, and versioned
-- migrations so the schema can keep changing without wiping old saves.
--
-- Studio note: DataStoreService calls need "Enable Studio Access to API
-- Services" on in Game Settings > Security, or every call below fails and
-- players get kicked on join. Also, every local Play-session in Studio
-- shares the same game.JobId ("" ), so the session lock can't detect two
-- *local* sessions fighting over the same save the way it would detect two
-- real servers - that's a Studio limitation, not a bug in the lock itself.

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")

local DATASTORE_NAME = "PlayerData_v1"
local AUTOSAVE_INTERVAL = 60 -- seconds
local SESSION_LOCK_TIMEOUT = 30 -- seconds; a lock older than this is treated as abandoned
local MAX_RETRIES = 5
local RETRY_BASE_DELAY = 1 -- seconds, multiplied by attempt number

-- Bump this whenever PlayerData's shape changes, and add a migrations[N]
-- entry (keyed by the version migrating FROM) to carry old saves forward.
-- Current history:
--   1 -> 2: added the Paint part slot.
--   2 -> 3: added the plot bay economy (baysOwned/pendingIncome).
local SCHEMA_VERSION = 3

local playerDataStore = DataStoreService:GetDataStore(DATASTORE_NAME)

export type PartSlot = "Engine" | "Tires" | "Body" | "Turbo" | "Paint"

export type GarageParts = { [PartSlot]: number } -- tier per slot; 0 = empty

export type CarStats = {
	speed: number,
	acceleration: number,
	handling: number,
	value: number,
}

export type BuiltCar = {
	stats: CarStats,
	partsSnapshot: GarageParts,
	builtAt: number,
}

export type GarageState = {
	parts: GarageParts,
	builtCar: BuiltCar?,
}

export type PlotEconomy = {
	baysOwned: number, -- 1-6; starts at 1 (the free starter bay)
	pendingIncome: number, -- accumulated cash sitting in the collector, uncollected
}

export type PlayerData = {
	cash: number,
	cars: { string },
	garage: GarageState,
	bestDragTime: number?,
	economy: PlotEconomy,
}

type SessionLock = {
	jobId: string,
	timestamp: number,
}

type SavedRecord = {
	schemaVersion: number,
	data: PlayerData,
	sessionLock: SessionLock?,
}

local DataService = {}

local function defaultData(): PlayerData
	return {
		cash = 100,
		cars = {},
		garage = {
			parts = { Engine = 0, Tires = 0, Body = 0, Turbo = 0, Paint = 0 },
			builtCar = nil,
		},
		bestDragTime = nil,
		economy = { baysOwned = 1, pendingIncome = 0 },
	}
end

-- Upgrades a raw (untyped) saved record one schema version at a time, from
-- whatever version it was written with up to SCHEMA_VERSION. Runs before
-- withDefaults(), so each step only needs to add/reshape fields - it
-- doesn't need to validate types, that's withDefaults()'s job.
local migrations: { [number]: (any) -> any } = {
	[1] = function(raw: any): any
		if type(raw) == "table" and type(raw.garage) == "table" and type(raw.garage.parts) == "table" then
			if raw.garage.parts.Paint == nil then
				raw.garage.parts.Paint = 0
			end
		end
		return raw
	end,
	[2] = function(raw: any): any
		if type(raw) == "table" and raw.economy == nil then
			raw.economy = { baysOwned = 1, pendingIncome = 0 }
		end
		return raw
	end,
}

local function migrate(raw: any, fromVersion: number): any
	local version = fromVersion
	while version < SCHEMA_VERSION do
		local step = migrations[version]
		if not step then
			break -- no migration registered for this gap; withDefaults() covers it
		end
		raw = step(raw)
		version += 1
	end
	return raw
end

-- Rebuilds a PlayerData from whatever migrate() produced. Never trust that
-- a save already has every field this schema expects - this is the one
-- place allowed to assume nothing about the shape of `raw`.
local function withDefaults(raw: any): PlayerData
	local defaults = defaultData()
	if type(raw) ~= "table" then
		return defaults
	end

	local cash = raw.cash
	if type(cash) ~= "number" then
		cash = defaults.cash
	end

	local cars = raw.cars
	if type(cars) ~= "table" then
		cars = defaults.cars
	end

	local parts = defaults.garage.parts
	local builtCar: BuiltCar? = nil
	local rawGarage = raw.garage
	if type(rawGarage) == "table" then
		local rawParts = rawGarage.parts
		if type(rawParts) == "table" then
			parts = {
				Engine = tonumber(rawParts.Engine) or 0,
				Tires = tonumber(rawParts.Tires) or 0,
				Body = tonumber(rawParts.Body) or 0,
				Turbo = tonumber(rawParts.Turbo) or 0,
				Paint = tonumber(rawParts.Paint) or 0,
			}
		end
		if type(rawGarage.builtCar) == "table" then
			builtCar = rawGarage.builtCar :: BuiltCar
		end
	end

	local bestDragTime = raw.bestDragTime
	if type(bestDragTime) ~= "number" then
		bestDragTime = nil
	end

	local baysOwned = defaults.economy.baysOwned
	local pendingIncome = defaults.economy.pendingIncome
	local rawEconomy = raw.economy
	if type(rawEconomy) == "table" then
		baysOwned = tonumber(rawEconomy.baysOwned) or defaults.economy.baysOwned
		pendingIncome = tonumber(rawEconomy.pendingIncome) or defaults.economy.pendingIncome
	end

	return {
		cash = cash,
		cars = cars,
		garage = {
			parts = parts,
			builtCar = builtCar,
		},
		bestDragTime = bestDragTime,
		economy = {
			baysOwned = baysOwned,
			pendingIncome = pendingIncome,
		},
	}
end

local playerData: { [number]: PlayerData } = {}

local function keyFor(player: Player): string
	return "Player_" .. tostring(player.UserId)
end

-- Wraps a single DataStore call with retries and backoff. Every
-- UpdateAsync call in this module goes through here. `transform` returns
-- the affected userIds as its second value (even on an unchanged/cancelled
-- update) so Roblox's automated right-to-be-forgotten deletion can find
-- this key - see get_best_practices' "User IDs in data store keys" entry.
local function updateWithRetries(
	key: string,
	transform: (SavedRecord?) -> (SavedRecord?, { number }?),
	description: string
): (boolean, SavedRecord?)
	local attempt = 0
	while attempt < MAX_RETRIES do
		attempt += 1
		local ok, result = pcall(function()
			return playerDataStore:UpdateAsync(key, transform)
		end)
		if ok then
			return true, result :: SavedRecord?
		end
		warn(
			string.format(
				"[DataService] %s failed (attempt %d/%d): %s",
				description,
				attempt,
				MAX_RETRIES,
				tostring(result)
			)
		)
		if attempt < MAX_RETRIES then
			task.wait(RETRY_BASE_DELAY * attempt)
		end
	end
	return false, nil
end

-- Atomically claims this server's right to own a player's save: rejects if
-- another, still-fresh session lock belongs to a different server.
-- Migrates and validates whatever was stored before handing it back.
local function claimSession(player: Player): (boolean, PlayerData?)
	local key = keyFor(player)
	local lockRejected = false

	local function transform(current: SavedRecord?): (SavedRecord?, { number }?)
		if current and current.sessionLock and current.sessionLock.jobId ~= game.JobId then
			local age = os.time() - current.sessionLock.timestamp
			if age < SESSION_LOCK_TIMEOUT then
				lockRejected = true
				return nil -- cancel the update; leave the other server's lock alone
			end
		end

		local storedVersion = (current and current.schemaVersion) or 1 -- saves from before versioning existed are all v1
		local rawData: any = current and (current.data :: any) or nil
		if rawData ~= nil then
			rawData = migrate(rawData, storedVersion)
		end
		local data = withDefaults(rawData)

		return {
			schemaVersion = SCHEMA_VERSION,
			data = data,
			sessionLock = { jobId = game.JobId, timestamp = os.time() },
		}, { player.UserId }
	end

	local ok, result = updateWithRetries(key, transform, "claim session for " .. player.Name)
	if not ok or lockRejected or not result then
		return false, nil
	end
	return true, result.data
end

-- Saves this server's in-memory copy of a player's data. `clearLock`
-- should be true whenever the player is leaving this server (so another
-- server can claim immediately), and false for an autosave where this
-- server keeps ownership.
local function saveData(player: Player, clearLock: boolean): boolean
	local data = playerData[player.UserId]
	if not data then
		return true -- never loaded (e.g. claim failed), nothing to save
	end
	local key = keyFor(player)

	local function transform(_current: SavedRecord?): (SavedRecord?, { number }?)
		local sessionLock: SessionLock? = nil
		if not clearLock then
			sessionLock = { jobId = game.JobId, timestamp = os.time() }
		end
		return {
			schemaVersion = SCHEMA_VERSION,
			data = data,
			sessionLock = sessionLock,
		}, { player.UserId }
	end

	local ok = updateWithRetries(key, transform, "save data for " .. player.Name)
	return ok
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

function DataService.GetGarage(player: Player): GarageState?
	local data = playerData[player.UserId]
	return data and data.garage
end

function DataService.SetGarageParts(player: Player, parts: GarageParts)
	local data = playerData[player.UserId]
	if not data then
		return
	end
	data.garage.parts = parts
end

function DataService.SetBuiltCar(player: Player, builtCar: BuiltCar?)
	local data = playerData[player.UserId]
	if not data then
		return
	end
	data.garage.builtCar = builtCar
end

function DataService.GetBestDragTime(player: Player): number?
	local data = playerData[player.UserId]
	if not data then
		return nil
	end
	return data.bestDragTime
end

-- Records `time` as the player's best drag strip run if it beats their
-- current best (or they have none yet). Returns whether it was a new best.
function DataService.TrySetBestDragTime(player: Player, time: number): boolean
	local data = playerData[player.UserId]
	if not data then
		return false
	end
	if data.bestDragTime == nil or time < data.bestDragTime then
		data.bestDragTime = time
		return true
	end
	return false
end

function DataService.GetEconomy(player: Player): PlotEconomy?
	local data = playerData[player.UserId]
	return data and data.economy
end

function DataService.AddPendingIncome(player: Player, amount: number)
	local data = playerData[player.UserId]
	if not data or amount <= 0 then
		return
	end
	data.economy.pendingIncome += amount
end

-- Moves any accumulated bay income into cash. Returns the amount collected.
function DataService.CollectIncome(player: Player): number
	local data = playerData[player.UserId]
	if not data then
		return 0
	end
	local amount = data.economy.pendingIncome
	if amount <= 0 then
		return 0
	end
	data.economy.pendingIncome = 0
	data.cash += amount
	return amount
end

function DataService.SetBaysOwned(player: Player, bays: number)
	local data = playerData[player.UserId]
	if not data then
		return
	end
	data.economy.baysOwned = bays
end

-- Forces an immediate save of this player's current data without
-- releasing the session lock. Exposed for admin tooling and tests; the
-- autosave loop and PlayerRemoving/BindToClose already call this path.
function DataService.Save(player: Player): boolean
	return saveData(player, false)
end

-- Fires (player: Player) once that player's data has finished loading and
-- DataService.Get(player) is safe to call. Other server modules should
-- wait for this instead of polling Get() in a loop.
local playerDataLoadedEvent = Instance.new("BindableEvent")
DataService.PlayerDataLoaded = playerDataLoadedEvent.Event

local function onPlayerAdded(player: Player)
	local claimed, data = claimSession(player)
	if not claimed or not data then
		player:Kick("Couldn't load your save - it may still be active in another server. Please rejoin in a moment.")
		return
	end
	playerData[player.UserId] = data
	playerDataLoadedEvent:Fire(player)
end

local function onPlayerRemoving(player: Player)
	saveData(player, true)
	playerData[player.UserId] = nil
end

local function autosaveLoop()
	while true do
		task.wait(AUTOSAVE_INTERVAL)
		for _, player in Players:GetPlayers() do
			if playerData[player.UserId] then
				saveData(player, false)
			end
		end
	end
end

Players.PlayerAdded:Connect(onPlayerAdded)
Players.PlayerRemoving:Connect(onPlayerRemoving)
task.spawn(autosaveLoop)

game:BindToClose(function()
	local players = Players:GetPlayers()
	local remaining = #players
	if remaining == 0 then
		return
	end

	for _, player in players do
		task.spawn(function()
			saveData(player, true)
			remaining -= 1
		end)
	end

	while remaining > 0 do
		task.wait(0.1)
	end
end)

return DataService
