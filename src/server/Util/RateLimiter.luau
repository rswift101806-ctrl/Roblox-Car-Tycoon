--!strict

-- A per-player cooldown gate for remote handlers. Call :Check(player)
-- before doing any work for a request; it returns true at most once per
-- `cooldownSeconds` per player, and false otherwise (a rejected check does
-- not reset the player's timer).

local RateLimiter = {}
RateLimiter.__index = RateLimiter

export type RateLimiter = typeof(setmetatable(
	{} :: { cooldownSeconds: number, lastRequest: { [number]: number } },
	RateLimiter
))

function RateLimiter.new(cooldownSeconds: number): RateLimiter
	return setmetatable({
		cooldownSeconds = cooldownSeconds,
		lastRequest = {},
	}, RateLimiter)
end

function RateLimiter.Check(self: RateLimiter, player: Player): boolean
	local now = os.clock()
	local last = self.lastRequest[player.UserId]
	if last and now - last < self.cooldownSeconds then
		return false
	end
	self.lastRequest[player.UserId] = now
	return true
end

function RateLimiter.Clear(self: RateLimiter, player: Player)
	self.lastRequest[player.UserId] = nil
end

return RateLimiter
