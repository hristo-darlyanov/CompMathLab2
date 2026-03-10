local NewtonSystemMethod = {}

local MAX_ITERATIONS = 100
local H = 1e-5

local function finite(value)
	return type(value) == "number"
		and value == value
		and value ~= math.huge
		and value ~= -math.huge
end

local function partialX(f, x, y)
	local a = f(x + H, y)
	local b = f(x - H, y)
	if not finite(a) or not finite(b) then
		return nil
	end
	return (a - b) / (2 * H)
end

local function partialY(f, x, y)
	local a = f(x, y + H)
	local b = f(x, y - H)
	if not finite(a) or not finite(b) then
		return nil
	end
	return (a - b) / (2 * H)
end

function NewtonSystemMethod.Solve(f1, f2, x0, y0, epsilon)
	local x = x0
	local y = y0

	for i = 1, MAX_ITERATIONS do
		local F1 = f1(x, y)
		local F2 = f2(x, y)

		if not finite(F1) or not finite(F2) then
			return nil, "Functions are undefined near current approximation"
		end

		local a11 = partialX(f1, x, y)
		local a12 = partialY(f1, x, y)
		local a21 = partialX(f2, x, y)
		local a22 = partialY(f2, x, y)

		if not finite(a11) or not finite(a12) or not finite(a21) or not finite(a22) then
			return nil, "Could not evaluate Jacobian"
		end

		local det = a11 * a22 - a12 * a21
		if math.abs(det) < 1e-12 then
			return nil, "Jacobian determinant is too close to zero"
		end

		local dx = (-F1 * a22 + a12 * F2) / det
		local dy = (-a11 * F2 + F1 * a21) / det

		local nextX = x + dx
		local nextY = y + dy

		local errX = math.abs(nextX - x)
		local errY = math.abs(nextY - y)

		x = nextX
		y = nextY

		local check1 = f1(x, y)
		local check2 = f2(x, y)

		if not finite(check1) or not finite(check2) then
			return nil, "Functions are undefined at computed point"
		end

		if math.max(errX, errY) <= epsilon then
			return {
				X = x,
				Y = y,
				Iterations = i,
				ErrorX = errX,
				ErrorY = errY,
				Check1 = check1,
				Check2 = check2,
			}
		end
	end

	return nil, "Iteration limit exceeded"
end

return NewtonSystemMethod