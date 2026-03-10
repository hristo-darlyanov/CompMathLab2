local SecantMethod = {}

local MAX_ITERATIONS = 200

function SecantMethod.Solve(f, a, b, epsilon)
	local x0 = a
	local x1 = b
	local f0 = f(x0)
	local f1 = f(x1)

	if not f0 or not f1 then
		return nil, "Could not evaluate function on interval"
	end

	for i = 1, MAX_ITERATIONS do
		local denominator = (f1 - f0)
		if math.abs(denominator) < 1e-12 then
			return nil, "Division by zero in secant method"
		end

		local x2 = x1 - f1 * (x1 - x0) / denominator
		local f2 = f(x2)

		if not f2 then
			return nil, "Function became undefined during iterations"
		end

		if math.abs(x2 - x1) <= epsilon or math.abs(f2) <= epsilon then
			return {
				Root = x2,
				FunctionValue = f2,
				Iterations = i,
			}
		end

		x0, x1 = x1, x2
		f0, f1 = f1, f2
	end

	return nil, "Iteration limit exceeded"
end

return SecantMethod