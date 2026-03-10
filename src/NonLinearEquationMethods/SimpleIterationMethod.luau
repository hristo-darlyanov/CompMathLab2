local SimpleIterationMethod = {}

local MAX_ITERATIONS = 200
local DERIVATIVE_H = 1e-5
local SAMPLE_COUNT = 80

local function derivative(f, x)
	local h = DERIVATIVE_H
	local f1 = f(x + h)
	local f2 = f(x - h)

	if not f1 or not f2 then
		return nil
	end

	return (f1 - f2) / (2 * h)
end

function SimpleIterationMethod.Solve(f, a, b, epsilon)
	local maxAbsDerivative = 0
	local middle = (a + b) / 2
	local derivativeAtMiddle = derivative(f, middle)

	if not derivativeAtMiddle then
		return nil, "Could not evaluate derivative"
	end

	for i = 0, SAMPLE_COUNT do
		local x = a + (b - a) * (i / SAMPLE_COUNT)
		local d = derivative(f, x)

		if not d then
			return nil, "Could not evaluate derivative on interval"
		end

		maxAbsDerivative = math.max(maxAbsDerivative, math.abs(d))
	end

	if maxAbsDerivative < 1e-12 then
		return nil, "Derivative is too small"
	end

	local lambda = -1 / maxAbsDerivative
	if derivativeAtMiddle < 0 then
		lambda = 1 / maxAbsDerivative
	end

	local x0 = middle

	for i = 1, MAX_ITERATIONS do
		local fx = f(x0)
		if not fx then
			return nil, "Function became undefined during iterations"
		end

		local x1 = x0 + lambda * fx
		local f1 = f(x1)

		if not f1 then
			return nil, "Function became undefined during iterations"
		end

		if math.abs(x1 - x0) <= epsilon or math.abs(f1) <= epsilon then
			return {
				Root = x1,
				FunctionValue = f1,
				Iterations = i,
			}
		end

		x0 = x1
	end

	return nil, "Iteration limit exceeded"
end

return SimpleIterationMethod