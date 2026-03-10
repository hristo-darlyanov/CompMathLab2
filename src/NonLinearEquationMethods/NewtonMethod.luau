local NewtonMethod = {}

local MAX_ITERATIONS = 200
local DERIVATIVE_H = 1e-5

local function derivative(f, x)
	local h = DERIVATIVE_H
	return (f(x + h) - f(x - h)) / (2 * h)
end

function NewtonMethod.Solve(f, a, b, epsilon)
	local x = (a + b) / 2

	for i = 1, MAX_ITERATIONS do
		local fx = f(x)
		local dfx = derivative(f, x)

		if not fx or not dfx then
			return nil, "Could not evaluate function or derivative"
		end

		if math.abs(dfx) < 1e-12 then
			return nil, "Derivative is too close to zero"
		end

		local nextX = x - fx / dfx

		if math.abs(nextX - x) <= epsilon or math.abs(f(nextX)) <= epsilon then
			return {
				Root = nextX,
				FunctionValue = f(nextX),
				Iterations = i,
			}
		end

		x = nextX
	end

	return nil, "Iteration limit exceeded"
end

return NewtonMethod