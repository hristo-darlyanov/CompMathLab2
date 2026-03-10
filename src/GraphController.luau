local GraphController = {}

GraphController._graphHandler = nil
GraphController._formulaParser = nil
GraphController._plotSampler = nil
GraphController._stringCalculator = nil

GraphController._currentExpressions = {}

local function evaluateExpression(calculator, expression, x, y)
	local ok, result = pcall(function()
		return calculator(expression, {
			x = x,
			y = y,
			pi = math.pi,
			e = math.exp(1),
		})
	end)

	if not ok or type(result) ~= "number" or result ~= result or result == math.huge or result == -math.huge then
		return nil
	end

	return result
end

local function sampleFunctionYBounds(calculator, expressions, leftValue, rightValue)
	local samples = 250
	local minY = math.huge
	local maxY = -math.huge
	local validCount = 0

	for _, item in ipairs(expressions) do
		local text = item.Expression or ""
		if not string.find(text, "=", 1, true) then
			for i = 0, samples do
				local x = leftValue + (rightValue - leftValue) * (i / samples)
				local y = evaluateExpression(calculator, text, x, nil)
				if y then
					minY = math.min(minY, y)
					maxY = math.max(maxY, y)
					validCount += 1
				end
			end
		end
	end

	if validCount == 0 then
		return -3, 3
	end

	if math.abs(maxY - minY) < 1e-6 then
		local pad = math.max(1, math.abs(maxY) * 0.25)
		return minY - pad, maxY + pad
	end

	local pad = (maxY - minY) * 0.15
	return minY - pad, maxY + pad
end

function GraphController.RegisterGraph(graphHandler, formulaParser, plotSampler, stringCalculator)
	GraphController._graphHandler = graphHandler
	GraphController._formulaParser = formulaParser
	GraphController._plotSampler = plotSampler
	GraphController._stringCalculator = stringCalculator

	GraphController._graphHandler:SetJobFactory(function(window, pixelSize)
		local descriptors = {}

		for index, item in ipairs(GraphController._currentExpressions) do
			local ok, parsed = pcall(GraphController._formulaParser.Parse, item.Expression)
			if ok and parsed then
				table.insert(descriptors, {
					Key = "controlled_expression_" .. tostring(index),
					Color = item.Color,
					Label = parsed.DisplayTitle,
					Mode = parsed.Mode,
					Expression = parsed.Expression,
				})
			end
		end

		return GraphController._plotSampler.CreateProgressiveJob(
			descriptors,
			GraphController._stringCalculator,
			window,
			{
				FunctionSamples = 900,
				FunctionChunkSize = 36,
				ImplicitResolutionX = 120,
				ImplicitResolutionY = 120,
				ImplicitTileWidth = 8,
				ImplicitTileHeight = 8,
			}
		)
	end)
end

function GraphController.ShowFunction(expression, leftValue, rightValue, color)
	GraphController.ShowExpressions(
		{
			{
				Expression = expression,
				Color = color or Color3.fromRGB(255, 170, 0),
			},
		},
		{
			XMin = leftValue,
			XMax = rightValue,
		}
	)
end

function GraphController.ShowExpressions(expressions, window)
	if not GraphController._graphHandler then
		return
	end

	GraphController._currentExpressions = expressions or {}

	local xMin = window and window.XMin or -3
	local xMax = window and window.XMax or 3
	local yMin = window and window.YMin
	local yMax = window and window.YMax

	if yMin == nil or yMax == nil then
		yMin, yMax = sampleFunctionYBounds(
			GraphController._stringCalculator,
			GraphController._currentExpressions,
			xMin,
			xMax
		)
	end

	GraphController._graphHandler:ClearOverlays()
	GraphController._graphHandler:SetSelectedSeriesKey(nil)
	GraphController._graphHandler:SetWindowRaw(xMin, xMax, yMin, yMax)
end

function GraphController.Clear()
	if not GraphController._graphHandler then
		return
	end

	GraphController._currentExpressions = {}
	GraphController._graphHandler:ClearOverlays()
	GraphController._graphHandler:SetSelectedSeriesKey(nil)
	GraphController._graphHandler:Refresh()
end

return GraphController