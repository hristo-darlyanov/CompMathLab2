local StringCalculator = {}

local Constants = {
	pi = math.pi,
	e = math.exp(1),
}

local Functions = {
	sin = { arity = 1, fn = function(a) return math.sin(a) end },
	cos = { arity = 1, fn = function(a) return math.cos(a) end },
	tan = { arity = 1, fn = function(a) return math.tan(a) end },
	asin = { arity = 1, fn = function(a) return math.asin(a) end },
	acos = { arity = 1, fn = function(a) return math.acos(a) end },
	atan = { arity = 1, fn = function(a) return math.atan(a) end },

	sqrt = { arity = 1, fn = function(a) return math.sqrt(a) end },
	abs = { arity = 1, fn = function(a) return math.abs(a) end },
	exp = { arity = 1, fn = function(a) return math.exp(a) end },

	floor = { arity = 1, fn = function(a) return math.floor(a) end },
	ceil = { arity = 1, fn = function(a) return math.ceil(a) end },

	ln = { arity = 1, fn = function(a) return math.log(a) end },
	log = { arity = 1, fn = function(a) return math.log10(a) end },

	round = { arity = 2, fn = function(a, b)
		local mult = 10 ^ (b or 0)
		return math.floor(a * mult + 0.5) / mult
	end },

	min = { arity = 2, fn = function(a, b) return math.min(a, b) end },
	max = { arity = 2, fn = function(a, b) return math.max(a, b) end },
	clamp = { arity = 3, fn = function(x, a, b) return math.clamp(x, a, b) end },
}

local OperatorInfo = {
	["+"] = { precedence = 1, assoc = "left" },
	["-"] = { precedence = 1, assoc = "left" },
	["*"] = { precedence = 2, assoc = "left" },
	["/"] = { precedence = 2, assoc = "left" },
	["%"] = { precedence = 2, assoc = "left" },
	["^"] = { precedence = 4, assoc = "right" },
	["u-"] = { precedence = 3, assoc = "right" },
	["!"] = { precedence = 5, assoc = "left" },
}

local function isDigit(c)
	return c:match("%d") ~= nil
end

local function isLetter(c)
	return c:match("[%a_]") ~= nil
end

local function tokenize(input)
	local tokens = {}
	local i = 1

	while i <= #input do
		local c = input:sub(i, i)

		if c:match("%s") then
			i += 1

		elseif isDigit(c) or (c == "." and i < #input and isDigit(input:sub(i + 1, i + 1))) then
			local start = i
			i += 1

			while i <= #input do
				local ch = input:sub(i, i)
				if ch == "." or isDigit(ch) then
					i += 1
				else
					break
				end
			end

			local num = tonumber(input:sub(start, i - 1))
			if not num then
				error("Invalid number near '" .. input:sub(start, i - 1) .. "'")
			end

			table.insert(tokens, { type = "number", value = num })

		elseif isLetter(c) then
			local start = i
			i += 1

			while i <= #input do
				local ch = input:sub(i, i)
				if ch:match("[%w_]") then
					i += 1
				else
					break
				end
			end

			local ident = input:sub(start, i - 1)
			table.insert(tokens, { type = "ident", value = ident })

		elseif c == "(" then
			table.insert(tokens, { type = "lparen", value = c })
			i += 1

		elseif c == ")" then
			table.insert(tokens, { type = "rparen", value = c })
			i += 1

		elseif c == "," then
			table.insert(tokens, { type = "comma", value = c })
			i += 1

		elseif c == "+" or c == "-" or c == "*" or c == "/" or c == "%" or c == "^" or c == "!" then
			table.insert(tokens, { type = "op", value = c })
			i += 1

		else
			error("Unexpected character '" .. c .. "'")
		end
	end

	return tokens
end

local function isValueEnd(token)
	if not token then return false end
	return token.type == "number"
		or token.type == "ident"
		or token.type == "rparen"
		or (token.type == "op" and token.value == "!")
end

local function isValueStart(token)
	if not token then return false end
	return token.type == "number"
		or token.type == "ident"
		or token.type == "lparen"
end

local function insertImplicitMultiplication(tokens)
	local out = {}

	for _, token in ipairs(tokens) do
		local prev = out[#out]

		if prev and isValueEnd(prev) and isValueStart(token) then
			local skip = false

			if prev.type == "ident" and token.type == "lparen" and Functions[prev.value] then
				skip = true
			end

			if not skip then
				table.insert(out, { type = "op", value = "*" })
			end
		end

		table.insert(out, token)
	end

	return out
end

local function toRPN(tokens)
	local output = {}
	local stack = {}
	local prev = nil

	local function pushOperator(op)
		local info = OperatorInfo[op]
		if not info then
			error("Unknown operator: " .. tostring(op))
		end

		while #stack > 0 do
			local top = stack[#stack]

			if top.type == "op" then
				local topInfo = OperatorInfo[top.value]
				local shouldPop =
					(info.assoc == "left" and info.precedence <= topInfo.precedence)
					or (info.assoc == "right" and info.precedence < topInfo.precedence)

				if shouldPop then
					table.insert(output, table.remove(stack))
				else
					break
				end
			elseif top.type == "func" then
				table.insert(output, table.remove(stack))
			else
				break
			end
		end

		table.insert(stack, { type = "op", value = op })
	end

	local i = 1
	while i <= #tokens do
		local token = tokens[i]
		local nextToken = tokens[i + 1]

		if token.type == "number" then
			table.insert(output, token)

		elseif token.type == "ident" then
			if nextToken and nextToken.type == "lparen" and Functions[token.value] then
				table.insert(stack, { type = "func", value = token.value })
			else
				table.insert(output, token)
			end

		elseif token.type == "comma" then
			while #stack > 0 and stack[#stack].type ~= "lparen" do
				table.insert(output, table.remove(stack))
			end

			if #stack == 0 then
				error("Misplaced comma")
			end

		elseif token.type == "lparen" then
			table.insert(stack, token)

		elseif token.type == "rparen" then
			while #stack > 0 and stack[#stack].type ~= "lparen" do
				table.insert(output, table.remove(stack))
			end

			if #stack == 0 then
				error("Mismatched parentheses")
			end

			table.remove(stack)

			if #stack > 0 and stack[#stack].type == "func" then
				table.insert(output, table.remove(stack))
			end

		elseif token.type == "op" then
			local op = token.value

			if op == "-" then
				if not prev or prev.type == "op" or prev.type == "lparen" or prev.type == "comma" then
					op = "u-"
				end
			end

			if op == "+" then
				if not prev or prev.type == "op" or prev.type == "lparen" or prev.type == "comma" then
					op = nil
				end
			end

			if op then
				pushOperator(op)
			end
		else
			error("Unexpected token type: " .. tostring(token.type))
		end

		prev = token
		i += 1
	end

	while #stack > 0 do
		local top = table.remove(stack)
		if top.type == "lparen" or top.type == "rparen" then
			error("Mismatched parentheses")
		end
		table.insert(output, top)
	end

	return output
end

local function factorial(n)
	if n < 0 then
		error("Factorial is only defined for non-negative values")
	end

	local rounded = math.floor(n + 0.5)
	if math.abs(rounded - n) > 1e-10 then
		error("Factorial requires an integer")
	end

	local result = 1
	for i = 2, rounded do
		result *= i
	end
	return result
end

local function evalRPN(rpn, vars)
	local stack = {}

	local function pop()
		local value = stack[#stack]
		if value == nil then
			error("Invalid expression")
		end
		stack[#stack] = nil
		return value
	end

	for _, token in ipairs(rpn) do
		if token.type == "number" then
			table.insert(stack, token.value)

		elseif token.type == "ident" then
			local value = vars[token.value]
			if value == nil then
				value = Constants[token.value]
			end
			if value == nil then
				error("Unknown variable/function: " .. token.value)
			end
			table.insert(stack, value)

		elseif token.type == "op" then
			local op = token.value

			if op == "u-" then
				local a = pop()
				table.insert(stack, -a)
			elseif op == "!" then
				local a = pop()
				table.insert(stack, factorial(a))
			else
				local b = pop()
				local a = pop()

				if op == "+" then
					table.insert(stack, a + b)
				elseif op == "-" then
					table.insert(stack, a - b)
				elseif op == "*" then
					table.insert(stack, a * b)
				elseif op == "/" then
					table.insert(stack, a / b)
				elseif op == "%" then
					table.insert(stack, a % b)
				elseif op == "^" then
					table.insert(stack, a ^ b)
				else
					error("Unknown operator: " .. tostring(op))
				end
			end

		elseif token.type == "func" then
			local info = Functions[token.value]
			if not info then
				error("Unknown function: " .. token.value)
			end

			local args = table.create(info.arity)
			for i = info.arity, 1, -1 do
				args[i] = pop()
			end

			local result = info.fn(table.unpack(args))
			table.insert(stack, result)
		else
			error("Unexpected RPN token type: " .. tostring(token.type))
		end
	end

	if #stack ~= 1 then
		error("Formula could not be calculated")
	end

	return stack[1]
end

return function(formula, localVars)
	if type(formula) ~= "string" then
		error("Formula must be a string")
	end

	localVars = localVars or {}

	formula = formula
		:gsub("%s+", "")
		:gsub("−", "-")
		:gsub("–", "-")
		:gsub("—", "-")

	if formula == "" then
		error("Formula is empty")
	end

	if tonumber(formula) then
		return tonumber(formula)
	end

	local tokens = tokenize(formula)
	tokens = insertImplicitMultiplication(tokens)

	local rpn = toRPN(tokens)
	return evalRPN(rpn, localVars)
end