local PlotSampler = {}

local EVAL_CACHE_LIMIT = 120000
local RESULT_CACHE_LIMIT = 128

local EvalCache = {}
local EvalCacheOrder = {}

local ResultCache = {}
local ResultCacheOrder = {}

local function pushBounded(cache, order, key, value, limit)
	if cache[key] == nil then
		order[#order + 1] = key
	end

	cache[key] = value

	while #order > limit do
		local oldKey = table.remove(order, 1)
		cache[oldKey] = nil
	end
end

local function isFinite(n)
	return type(n) == "number" and n == n and n ~= math.huge and n ~= -math.huge
end

local function roundKey(n)
	return string.format("%.8f", n)
end

local function makeEvalKey(expression, vars)
	if vars.y ~= nil then
		return expression .. "|x=" .. roundKey(vars.x) .. "|y=" .. roundKey(vars.y)
	end

	return expression .. "|x=" .. roundKey(vars.x)
end

local function evalExpression(calculator, expression, vars)
	local cacheKey = makeEvalKey(expression, vars)
	local cached = EvalCache[cacheKey]

	if cached ~= nil then
		return cached == false and nil or cached
	end

	local ok, result = pcall(calculator, expression, vars)
	if ok and isFinite(result) then
		pushBounded(EvalCache, EvalCacheOrder, cacheKey, result, EVAL_CACHE_LIMIT)
		return result
	end

	pushBounded(EvalCache, EvalCacheOrder, cacheKey, false, EVAL_CACHE_LIMIT)
	return nil
end

local function lerpZero(aPos, aVal, bPos, bVal)
	if aVal == bVal then
		return (aPos + bPos) / 2
	end

	local t = aVal / (aVal - bVal)
	return aPos + (bPos - aPos) * t
end

local function makeWindowKey(window)
	return table.concat({
		roundKey(window.XMin),
		roundKey(window.XMax),
		roundKey(window.YMin),
		roundKey(window.YMax),
	}, "|")
end

local function cloneSegments(segments)
	local out = table.create(#segments)
	for i, seg in ipairs(segments) do
		out[i] = {
			x1 = seg.x1,
			y1 = seg.y1,
			x2 = seg.x2,
			y2 = seg.y2,
		}
	end
	return out
end

local function clonePoints(points)
	local out = table.create(#points)
	for i, p in ipairs(points) do
		out[i] = {
			x = p.x,
			y = p.y,
		}
	end
	return out
end

local function makeResultCacheKey(desc, window, options)
	return table.concat({
		desc.Mode,
		desc.Expression,
		makeWindowKey(window),
		tostring(options.FunctionSamples or 0),
		tostring(options.ImplicitResolutionX or 0),
		tostring(options.ImplicitResolutionY or 0),
	}, "||")
end

local function buildFunctionChunkPlan(window, samples, chunkSize)
	local ranges = {}

	local center = math.floor(samples / 2)
	local left = center
	local right = center + 1

	while left >= 0 or right <= samples do
		if left >= 0 then
			local a = math.max(0, left - chunkSize + 1)
			local b = left
			ranges[#ranges + 1] = { a = a, b = b }
			left = a - 1
		end

		if right <= samples then
			local a = right
			local b = math.min(samples, right + chunkSize - 1)
			ranges[#ranges + 1] = { a = a, b = b }
			right = b + 1
		end
	end

	return ranges
end

local function buildImplicitTilePlan(nx, ny, tileW, tileH)
	local tiles = {}

	local numTilesX = math.ceil(nx / tileW)
	local numTilesY = math.ceil(ny / tileH)

	local centerTileX = math.floor(numTilesX / 2)
	local centerTileY = math.floor(numTilesY / 2)

	local temp = {}

	for tx = 0, numTilesX - 1 do
		for ty = 0, numTilesY - 1 do
			local dx = math.abs(tx - centerTileX)
			local dy = math.abs(ty - centerTileY)
			temp[#temp + 1] = {
				tx = tx,
				ty = ty,
				dist = dx + dy,
			}
		end
	end

	table.sort(temp, function(a, b)
		if a.dist == b.dist then
			if a.ty == b.ty then
				return a.tx < b.tx
			end
			return a.ty < b.ty
		end
		return a.dist < b.dist
	end)

	for _, tile in ipairs(temp) do
		local x0 = tile.tx * tileW
		local y0 = tile.ty * tileH
		local x1 = math.min(nx - 1, x0 + tileW - 1)
		local y1 = math.min(ny - 1, y0 + tileH - 1)

		tiles[#tiles + 1] = {
			x0 = x0,
			x1 = x1,
			y0 = y0,
			y1 = y1,
		}
	end

	return tiles
end

local function createFunctionJob(desc, calculator, window, options)
	local samples = math.max(64, options.FunctionSamples or 900)
	local chunkSize = math.max(12, options.FunctionChunkSize or 36)

	local cachedKey = makeResultCacheKey(desc, window, options)
	local cached = ResultCache[cachedKey]
	if cached then
		return {
			Key = desc.Key,
			Entry = desc.Entry,
			Color = desc.Color,
			Label = desc.Label,
			Mode = "function",
			Done = true,
			Instant = true,
			CachedSegments = cloneSegments(cached.Segments),
			CachedPoints = clonePoints(cached.SamplePoints),
		}
	end

	local ranges = buildFunctionChunkPlan(window, samples, chunkSize)

	local state = {
		Key = desc.Key,
		Entry = desc.Entry,
		Color = desc.Color,
		Label = desc.Label,
		Mode = "function",
		Expression = desc.Expression,
		Samples = samples,
		Ranges = ranges,
		RangeIndex = 1,
		AllSegments = {},
		AllPoints = {},
		ResultCacheKey = cachedKey,
		Done = false,
	}

	function state:Step(chunkBudget)
		if self.Done then
			return nil
		end

		local updates = {
			Key = self.Key,
			Entry = self.Entry,
			Color = self.Color,
			Label = self.Label,
			Mode = self.Mode,
			Segments = {},
			SamplePoints = {},
		}

		local processed = 0
		while processed < chunkBudget and self.RangeIndex <= #self.Ranges do
			local range = self.Ranges[self.RangeIndex]
			self.RangeIndex += 1
			processed += 1

			local localPoints = {}
			local lastValid = nil

			for i = range.a, range.b do
				local x = window.XMin + (i / self.Samples) * (window.XMax - window.XMin)
				local y = evalExpression(calculator, self.Expression, {
					x = x,
					pi = math.pi,
					e = math.exp(1),
					TIME = os.time(),
				})

				if y then
					local currentPoint = { x = x, y = y }
					localPoints[#localPoints + 1] = currentPoint
					self.AllPoints[#self.AllPoints + 1] = currentPoint

					if lastValid then
						local dy = math.abs(currentPoint.y - lastValid.y)
						local yRange = math.abs(window.YMax - window.YMin)

						if dy <= yRange * 5 then
							local seg = {
								x1 = lastValid.x,
								y1 = lastValid.y,
								x2 = currentPoint.x,
								y2 = currentPoint.y,
							}
							updates.Segments[#updates.Segments + 1] = seg
							self.AllSegments[#self.AllSegments + 1] = seg
						end
					end

					lastValid = currentPoint
				else
					lastValid = nil
				end
			end

			for _, p in ipairs(localPoints) do
				updates.SamplePoints[#updates.SamplePoints + 1] = p
			end
		end

		if self.RangeIndex > #self.Ranges then
			self.Done = true
			pushBounded(ResultCache, ResultCacheOrder, self.ResultCacheKey, {
				Segments = cloneSegments(self.AllSegments),
				SamplePoints = clonePoints(self.AllPoints),
			}, RESULT_CACHE_LIMIT)
		end

		return updates
	end

	return state
end

local function createImplicitJob(desc, calculator, window, options)
	local nx = math.max(24, options.ImplicitResolutionX or 120)
	local ny = math.max(24, options.ImplicitResolutionY or 120)
	local tileW = math.max(4, options.ImplicitTileWidth or 8)
	local tileH = math.max(4, options.ImplicitTileHeight or 8)

	local cachedKey = makeResultCacheKey(desc, window, options)
	local cached = ResultCache[cachedKey]
	if cached then
		return {
			Key = desc.Key,
			Entry = desc.Entry,
			Color = desc.Color,
			Label = desc.Label,
			Mode = "implicit",
			Done = true,
			Instant = true,
			CachedSegments = cloneSegments(cached.Segments),
			CachedPoints = {},
		}
	end

	local tiles = buildImplicitTilePlan(nx, ny, tileW, tileH)

	local state = {
		Key = desc.Key,
		Entry = desc.Entry,
		Color = desc.Color,
		Label = desc.Label,
		Mode = "implicit",
		Expression = desc.Expression,
		NX = nx,
		NY = ny,
		Tiles = tiles,
		TileIndex = 1,
		ValueGrid = {},
		AllSegments = {},
		ResultCacheKey = cachedKey,
		Done = false,
	}

	local function evalGrid(self, ix, iy)
		local col = self.ValueGrid[ix]
		if not col then
			col = {}
			self.ValueGrid[ix] = col
		end

		if col[iy] ~= nil then
			return col[iy]
		end

		local x = window.XMin + (ix / self.NX) * (window.XMax - window.XMin)
		local y = window.YMin + (iy / self.NY) * (window.YMax - window.YMin)

		local v = evalExpression(calculator, self.Expression, {
			x = x,
			y = y,
			pi = math.pi,
			e = math.exp(1),
			TIME = os.time(),
		})

		col[iy] = v
		return v
	end

	function state:Step(chunkBudget)
		if self.Done then
			return nil
		end

		local updates = {
			Key = self.Key,
			Entry = self.Entry,
			Color = self.Color,
			Label = self.Label,
			Mode = self.Mode,
			Segments = {},
			SamplePoints = {},
		}

		local processed = 0
		while processed < chunkBudget and self.TileIndex <= #self.Tiles do
			local tile = self.Tiles[self.TileIndex]
			self.TileIndex += 1
			processed += 1

			for ix = tile.x0, tile.x1 do
				local x0 = window.XMin + (ix / self.NX) * (window.XMax - window.XMin)
				local x1 = window.XMin + ((ix + 1) / self.NX) * (window.XMax - window.XMin)

				for iy = tile.y0, tile.y1 do
					local y0 = window.YMin + (iy / self.NY) * (window.YMax - window.YMin)
					local y1 = window.YMin + ((iy + 1) / self.NY) * (window.YMax - window.YMin)

					local f00 = evalGrid(self, ix, iy)
					local f10 = evalGrid(self, ix + 1, iy)
					local f11 = evalGrid(self, ix + 1, iy + 1)
					local f01 = evalGrid(self, ix, iy + 1)

					if f00 and f10 and f11 and f01 then
						local intersections = {}

						local function addIntersection(ax, ay, av, bx, by, bv)
							if av == 0 and bv == 0 then
								return
							end

							if av == 0 then
								intersections[#intersections + 1] = { x = ax, y = ay }
								return
							end

							if bv == 0 then
								intersections[#intersections + 1] = { x = bx, y = by }
								return
							end

							if (av < 0 and bv > 0) or (av > 0 and bv < 0) then
								if ay == by then
									local x = lerpZero(ax, av, bx, bv)
									intersections[#intersections + 1] = { x = x, y = ay }
								else
									local y = lerpZero(ay, av, by, bv)
									intersections[#intersections + 1] = { x = ax, y = y }
								end
							end
						end

						addIntersection(x0, y0, f00, x1, y0, f10)
						addIntersection(x1, y0, f10, x1, y1, f11)
						addIntersection(x1, y1, f11, x0, y1, f01)
						addIntersection(x0, y1, f01, x0, y0, f00)

						if #intersections == 2 then
							local seg = {
								x1 = intersections[1].x,
								y1 = intersections[1].y,
								x2 = intersections[2].x,
								y2 = intersections[2].y,
							}
							updates.Segments[#updates.Segments + 1] = seg
							self.AllSegments[#self.AllSegments + 1] = seg
						elseif #intersections == 4 then
							local seg1 = {
								x1 = intersections[1].x,
								y1 = intersections[1].y,
								x2 = intersections[2].x,
								y2 = intersections[2].y,
							}
							local seg2 = {
								x1 = intersections[3].x,
								y1 = intersections[3].y,
								x2 = intersections[4].x,
								y2 = intersections[4].y,
							}
							updates.Segments[#updates.Segments + 1] = seg1
							updates.Segments[#updates.Segments + 1] = seg2
							self.AllSegments[#self.AllSegments + 1] = seg1
							self.AllSegments[#self.AllSegments + 1] = seg2
						end
					end
				end
			end
		end

		if self.TileIndex > #self.Tiles then
			self.Done = true
			pushBounded(ResultCache, ResultCacheOrder, self.ResultCacheKey, {
				Segments = cloneSegments(self.AllSegments),
				SamplePoints = {},
			}, RESULT_CACHE_LIMIT)
		end

		return updates
	end

	return state
end

function PlotSampler.CreateProgressiveJob(descriptors, calculator, window, options)
	options = options or {}

	local states = {}
	for _, desc in ipairs(descriptors) do
		if desc.Mode == "function" then
			states[#states + 1] = createFunctionJob(desc, calculator, window, options)
		elseif desc.Mode == "implicit" then
			states[#states + 1] = createImplicitJob(desc, calculator, window, options)
		end
	end

	local job = {
		States = states,
		Index = 1,
		Done = (#states == 0),
	}

	function job:Step(seriesBudget, chunkBudgetPerSeries)
		if self.Done then
			return {}
		end

		local updates = {}
		local processedSeries = 0

		while processedSeries < (seriesBudget or 2) and self.Index <= #self.States do
			local state = self.States[self.Index]

			if state.Instant then
				updates[#updates + 1] = {
					Key = state.Key,
					Entry = state.Entry,
					Color = state.Color,
					Label = state.Label,
					Mode = state.Mode,
					Segments = state.CachedSegments,
					SamplePoints = state.CachedPoints,
					Replace = true,
				}
				self.Index += 1
				processedSeries += 1
			else
				local update = state:Step(chunkBudgetPerSeries or 2)
				if update and (#update.Segments > 0 or #update.SamplePoints > 0) then
					update.Replace = false
					updates[#updates + 1] = update
				end

				if state.Done then
					self.Index += 1
				end

				processedSeries += 1
			end
		end

		if self.Index > #self.States then
			self.Done = true
		end

		return updates
	end

	return job
end

return PlotSampler