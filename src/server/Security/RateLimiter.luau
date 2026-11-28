--!strict
--[[
	RateLimiter.luau
	Per-player, per-action token-bucket rate limiter.
	Pure Luau with injectable timestamp for deterministic automated testing.
]]

export type BucketRule = {
	read capacity: number,
	read refillPerSec: number,
}

type BucketState = {
	tokens: number,
	lastRefill: number,
}

type RateLimiterState = {
	_rules: { [string]: BucketRule },
	_buckets: { [number]: { [string]: BucketState } },
}

export type RateLimiterInstance = {
	consume: (self: RateLimiterInstance, userId: number, action: string, nowSec: number, cost: number?) -> boolean,
	clearUser: (self: RateLimiterInstance, userId: number) -> (),
}

local RateLimiter = {}
RateLimiter.__index = RateLimiter

function RateLimiter.new(rules: { [string]: BucketRule }): RateLimiterInstance
	local self: RateLimiterState = {
		_rules = rules,
		_buckets = {},
	}
	setmetatable(self :: any, RateLimiter)
	return (self :: any) :: RateLimiterInstance
end

function RateLimiter.consume(
	self: RateLimiterState,
	userId: number,
	action: string,
	nowSec: number,
	cost: number?
): boolean
	local rule = self._rules[action]
	if rule == nil then
		return true
	end

	local spend = cost or 1
	local userBuckets = self._buckets[userId]
	if userBuckets == nil then
		userBuckets = {}
		self._buckets[userId] = userBuckets
	end

	local bucket = userBuckets[action]
	if bucket == nil then
		bucket = {
			tokens = rule.capacity,
			lastRefill = nowSec,
		}
		userBuckets[action] = bucket
	else
		local elapsed = math.max(0, nowSec - bucket.lastRefill)
		bucket.tokens = math.min(rule.capacity, bucket.tokens + elapsed * rule.refillPerSec)
		bucket.lastRefill = nowSec
	end

	if bucket.tokens + 1e-6 >= spend then
		bucket.tokens = math.max(0, bucket.tokens - spend)
		return true
	end

	return false
end

function RateLimiter.clearUser(self: RateLimiterState, userId: number)
	self._buckets[userId] = nil
end

return RateLimiter
