--!strict
--[[
	Validator.luau
	Zero-trust server-side input validation for all remote payloads (Milestones 1–4).
	Rejects NaN, +-inf, wrong types, out-of-range coordinates, control characters, malformed figures,
	invalid furniture/style payloads, spoofed user IDs, invalid voucher/password/access payloads.
]]

local Validator = {}

function Validator.isFiniteNumber(value: any): boolean
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

function Validator.isIntegerInRange(value: any, minVal: number, maxVal: number): boolean
	if not Validator.isFiniteNumber(value) then
		return false
	end
	local n = value :: number
	return math.floor(n) == n and n >= minVal and n <= maxVal
end

function Validator.isBoundedString(value: any, minLen: number, maxLen: number): boolean
	if type(value) ~= "string" then
		return false
	end
	local len = #(value :: string)
	return len >= minLen and len <= maxLen
end

function Validator.sanitizePlainText(raw: string, maxLen: number): string
	local cleaned = string.gsub(raw, "[%c]", " ")
	cleaned = string.match(cleaned, "^%s*(.-)%s*$") or ""
	if #cleaned > maxLen then
		cleaned = string.sub(cleaned, 1, maxLen)
	end
	return cleaned
end

function Validator.validateWalkRequest(x: any, y: any, maxWidth: number, maxHeight: number): (boolean, number?, number?)
	if not Validator.isIntegerInRange(x, 0, maxWidth - 1) then
		return false, nil, nil
	end
	if not Validator.isIntegerInRange(y, 0, maxHeight - 1) then
		return false, nil, nil
	end
	return true, x :: number, y :: number
end

function Validator.validateRoomId(roomId: any): (boolean, string?)
	if not Validator.isBoundedString(roomId, 1, 64) then
		return false, nil
	end
	local s = roomId :: string
	if string.match(s, "^[%w_%-]+$") == nil then
		return false, nil
	end
	return true, s
end

function Validator.validateLookUpdate(figure: any, gender: any): (boolean, string?, ("M" | "F")?)
	if type(figure) ~= "string" or #figure ~= 25 then
		return false, nil, nil
	end
	if string.match(figure, "^%d%d%d%d%d%d%d%d%d%d%d%d%d%d%d%d%d%d%d%d%d%d%d%d%d$") == nil then
		return false, nil, nil
	end
	if gender ~= "M" and gender ~= "F" then
		return false, nil, nil
	end
	return true, figure, gender :: ("M" | "F")
end

function Validator.validateMotto(rawMotto: any): (boolean, string?)
	if type(rawMotto) ~= "string" then
		return false, nil
	end
	if #(rawMotto :: string) > 80 then
		return false, nil
	end
	return true, Validator.sanitizePlainText(rawMotto :: string, 60)
end

function Validator.validateBadgeSelection(badgeCode: any, visible: any): (boolean, string?, boolean?)
	if not Validator.isBoundedString(badgeCode, 1, 8) then
		return false, nil, nil
	end
	if string.match(badgeCode :: string, "^[%u%d_]+$") == nil then
		return false, nil, nil
	end
	if type(visible) ~= "boolean" then
		return false, nil, nil
	end
	return true, badgeCode :: string, visible :: boolean
end

function Validator.validateAvatarAction(actionType: any, param: any): (boolean, string?, number?)
	if actionType == "wave" or actionType == "sit" or actionType == "stand" or actionType == "drink" or actionType == "drop" then
		return true, actionType :: string, nil
	elseif actionType == "dance" then
		local style = if param == nil then 1 else param
		if not Validator.isIntegerInRange(style, 1, 4) then
			return false, nil, nil
		end
		return true, "dance", style :: number
	end
	return false, nil, nil
end

function Validator.validateCreateRoom(
	name: any,
	description: any,
	modelId: any,
	maxUsers: any
): (boolean, string?, string?, string?, number?)
	if not Validator.isBoundedString(name, 1, 48) then
		return false, nil, nil, nil, nil
	end
	local cleanName = Validator.sanitizePlainText(name :: string, 36)
	if #cleanName < 2 then
		return false, nil, nil, nil, nil
	end

	local rawDesc = if description == nil then "" else description
	if type(rawDesc) ~= "string" or #(rawDesc :: string) > 140 then
		return false, nil, nil, nil, nil
	end
	local cleanDesc = Validator.sanitizePlainText(rawDesc :: string, 100)

	local validModel, cleanModel = Validator.validateRoomId(modelId)
	if not validModel or cleanModel == nil then
		return false, nil, nil, nil, nil
	end

	local cap = if maxUsers == nil then 25 else maxUsers
	if not Validator.isIntegerInRange(cap, 10, 50) then
		return false, nil, nil, nil, nil
	end

	return true, cleanName, cleanDesc, cleanModel, cap :: number
end

-- =========================================================================
-- Milestone 3: Furniture & Room Building Validators
-- =========================================================================

function Validator.validateFurniId(itemId: any): (boolean, string?)
	if not Validator.isBoundedString(itemId, 1, 64) then
		return false, nil
	end
	local s = itemId :: string
	if string.match(s, "^[%w_%-]+$") == nil then
		return false, nil
	end
	return true, s
end

function Validator.validateDefId(defId: any): (boolean, string?)
	if not Validator.isBoundedString(defId, 1, 48) then
		return false, nil
	end
	local s = defId :: string
	if string.match(s, "^[%l%d_]+$") == nil then
		return false, nil
	end
	return true, s
end

function Validator.validateFurniCoords(
	x: any,
	y: any,
	dir: any,
	maxWidth: number,
	maxHeight: number
): (boolean, number?, number?, number?)
	if not Validator.isIntegerInRange(x, 0, maxWidth - 1) then
		return false, nil, nil, nil
	end
	if not Validator.isIntegerInRange(y, 0, maxHeight - 1) then
		return false, nil, nil, nil
	end
	if not Validator.isIntegerInRange(dir, 0, 7) then
		return false, nil, nil, nil
	end
	return true, x :: number, y :: number, dir :: number
end

function Validator.validateStyleId(styleId: any): (boolean, string?)
	if not Validator.isBoundedString(styleId, 1, 16) then
		return false, nil
	end
	local s = styleId :: string
	if string.match(s, "^[%w_%-]+$") == nil then
		return false, nil
	end
	return true, s
end

-- =========================================================================
-- Milestone 4: Persistence, Economy, Trading, Friends & Room Permissions
-- =========================================================================

function Validator.validateUserId(userId: any): (boolean, number?)
	if not Validator.isFiniteNumber(userId) then
		return false, nil
	end
	local n = userId :: number
	if math.floor(n) ~= n or n == 0 or math.abs(n) > 1e15 then
		return false, nil
	end
	return true, n
end

function Validator.validateVoucherCode(rawCode: any): (boolean, string?)
	if not Validator.isBoundedString(rawCode, 3, 24) then
		return false, nil
	end
	local clean = string.upper(Validator.sanitizePlainText(rawCode :: string, 24))
	if string.match(clean, "^[%u%d_%-]+$") == nil then
		return false, nil
	end
	return true, clean
end

function Validator.validatePrivateMessage(rawText: any): (boolean, string?)
	if not Validator.isBoundedString(rawText, 1, 240) then
		return false, nil
	end
	local clean = Validator.sanitizePlainText(rawText :: string, 200)
	if #clean == 0 then
		return false, nil
	end
	return true, clean
end

function Validator.validateRoomAccess(
	accessMode: any,
	rawPassword: any
): (boolean, ("open" | "doorbell" | "password")?, string?)
	if accessMode ~= "open" and accessMode ~= "doorbell" and accessMode ~= "password" then
		return false, nil, nil
	end
	local mode = accessMode :: ("open" | "doorbell" | "password")
	if mode == "password" then
		if not Validator.isBoundedString(rawPassword, 1, 32) then
			return false, nil, nil
		end
		local cleanPass = Validator.sanitizePlainText(rawPassword :: string, 32)
		if #cleanPass < 1 then
			return false, nil, nil
		end
		return true, mode, cleanPass
	end
	return true, mode, nil
end

function Validator.validateRoomPasswordAttempt(rawPassword: any): string?
	if rawPassword == nil then
		return nil
	end
	if type(rawPassword) ~= "string" or #(rawPassword :: string) > 32 then
		return nil
	end
	return Validator.sanitizePlainText(rawPassword :: string, 32)
end

return table.freeze(Validator)
