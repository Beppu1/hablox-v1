--!strict
--[[
	TestHarness.luau
	Lightweight deterministic assertion & suite runner for standalone official Luau VM.
]]

export type TestHarnessInstance = {
	suite: (self: TestHarnessInstance, name: string, fn: () -> ()) -> (),
	test: (self: TestHarnessInstance, name: string, fn: () -> ()) -> (),
	assertTrue: (self: TestHarnessInstance, cond: boolean, msg: string?) -> (),
	assertEqual: (self: TestHarnessInstance, actual: any, expected: any, msg: string?) -> (),
	assertNear: (self: TestHarnessInstance, actual: number, expected: number, eps: number?, msg: string?) -> (),
	assertNil: (self: TestHarnessInstance, value: any, msg: string?) -> (),
	assertNotNil: (self: TestHarnessInstance, value: any, msg: string?) -> (),
	summary: (self: TestHarnessInstance) -> (number, number),
}

type HarnessState = {
	_currentSuite: string,
	_passed: number,
	_failed: number,
	_failures: { string },
}

local TestHarness = {}
TestHarness.__index = TestHarness

function TestHarness.new(): TestHarnessInstance
	local self: HarnessState = {
		_currentSuite = "Root",
		_passed = 0,
		_failed = 0,
		_failures = {},
	}
	setmetatable(self :: any, TestHarness)
	return (self :: any) :: TestHarnessInstance
end

function TestHarness.suite(self: HarnessState, name: string, fn: () -> ())
	self._currentSuite = name
	print(string.format("\n[SUITE] %s", name))
	fn()
end

function TestHarness.test(self: HarnessState, name: string, fn: () -> ())
	local ok, err = pcall(fn)
	if ok then
		self._passed += 1
		print(string.format("  PASS  %s", name))
	else
		self._failed += 1
		local label = string.format("%s :: %s -> %s", self._currentSuite, name, tostring(err))
		table.insert(self._failures, label)
		print(string.format("  FAIL  %s -> %s", name, tostring(err)))
	end
end

function TestHarness.assertTrue(_self: HarnessState, cond: boolean, msg: string?)
	if not cond then
		error(msg or "Expected condition to be true", 2)
	end
end

function TestHarness.assertEqual(_self: HarnessState, actual: any, expected: any, msg: string?)
	if actual ~= expected then
		error(
			string.format(
				"%s (expected %s, got %s)",
				msg or "Values not equal",
				tostring(expected),
				tostring(actual)
			),
			2
		)
	end
end

function TestHarness.assertNear(_self: HarnessState, actual: number, expected: number, eps: number?, msg: string?)
	local tol = eps or 1e-4
	if math.abs(actual - expected) > tol then
		error(
			string.format(
				"%s (expected %.6f +/- %.6f, got %.6f)",
				msg or "Number out of tolerance",
				expected,
				tol,
				actual
			),
			2
		)
	end
end

function TestHarness.assertNil(_self: HarnessState, value: any, msg: string?)
	if value ~= nil then
		error(string.format("%s (expected nil, got %s)", msg or "Expected nil", tostring(value)), 2)
	end
end

function TestHarness.assertNotNil(_self: HarnessState, value: any, msg: string?)
	if value == nil then
		error(msg or "Expected non-nil value", 2)
	end
end

function TestHarness.summary(self: HarnessState): (number, number)
	print("\n============================================================")
	print(string.format("TEST SUMMARY: %d passed, %d failed", self._passed, self._failed))
	if #self._failures > 0 then
		print("FAILURES:")
		for _, f in self._failures do
			print("  - " .. f)
		end
	end
	print("============================================================")
	return self._passed, self._failed
end

return TestHarness
