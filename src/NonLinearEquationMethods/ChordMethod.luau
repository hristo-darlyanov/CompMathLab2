local ChordMethod = {}

local MAX_ITERATIONS = 200

function ChordMethod.Solve(f, a, b, epsilon)
	local fa = f(a)
	local fb = f(b)

	if not fa or not fb then
		return nil, "Could not evaluate function on interval"
	end

	if fa == 0 then
		return {
			Root = a,
			FunctionValue = fa,
			Iterations = 0,
		}
	end

	if fb == 0 then
		return {
			Root = b,
			FunctionValue = fb,
			Iterations = 0,
		}
	end

	if fa * fb > 0 then
		return nil, "No guaranteed root on interval"
	end

	local c, fc, x0

	c = a
	fc = fa
	x0 = b

	for i = 1, MAX_ITERATIONS do
		local fx0 = f(x0)

		if not fx0 then
			return nil, "Function became undefined during iterations"
		end

		if math.abs(fx0) <= epsilon then
			return {
				Root = x0,
				FunctionValue = fx0,
				Iterations = i - 1,
			}
		end

		local denominator = fx0 - fc
		if math.abs(denominator) < 1e-12 then
			return nil, "Denominator is too close to zero"
		end

		local x1 = x0 - fx0 * (x0 - c) / denominator
		local fx1 = f(x1)

		if not fx1 then
			return nil, "Function became undefined during iterations"
		end

		if math.abs(x1 - x0) <= epsilon or math.abs(fx1) <= epsilon then
			return {
				Root = x1,
				FunctionValue = fx1,
				Iterations = i,
			}
		end

		x0 = x1
	end

	return nil, "Iteration limit exceeded"
end

return ChordMethod