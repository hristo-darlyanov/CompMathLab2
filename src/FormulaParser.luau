local FormulaParser = {}

local function sanitize(input)
	input = tostring(input or "")
	input = input
		:gsub("%s+", "")
		:gsub("−", "-")
		:gsub("–", "-")
		:gsub("—", "-")

	return input
end

function FormulaParser.Parse(input)
	local trimmed = sanitize(input)

	if trimmed == "" then
		error("Input formula is empty")
	end

	local firstEq = string.find(trimmed, "=", 1, true)
	if firstEq then
		local secondEq = string.find(trimmed, "=", firstEq + 1, true)
		if secondEq then
			error("Only one '=' is supported")
		end

		local lhs = trimmed:sub(1, firstEq - 1)
		local rhs = trimmed:sub(firstEq + 1)

		if lhs == "" or rhs == "" then
			error("Invalid equation")
		end

		if lhs == "y" then
			return {
				Mode = "function",
				Expression = rhs,
				DisplayTitle = "y = " .. rhs,
				OriginalInput = trimmed,
			}
		else
			return {
				Mode = "implicit",
				Expression = "(" .. lhs .. ")-(" .. rhs .. ")",
				DisplayTitle = lhs .. " = " .. rhs,
				OriginalInput = trimmed,
			}
		end
	end

	return {
		Mode = "function",
		Expression = trimmed,
		DisplayTitle = "y = " .. trimmed,
		OriginalInput = trimmed,
	}
end

return FormulaParser