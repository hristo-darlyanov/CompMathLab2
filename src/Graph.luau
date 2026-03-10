local UserInputService = game:GetService("UserInputService")
local GuiService = game:GetService("GuiService")

local Graph = {}

local Theme = {
	Name = "Dark",
	Background = Color3.fromRGB(35, 35, 40),
	Text = Color3.fromRGB(220, 220, 230),
	Axis = Color3.fromRGB(145, 145, 155),
	Grid = Color3.fromRGB(60, 60, 70),
	MinorGrid = Color3.fromRGB(48, 48, 56),
	PopupBackground = Color3.fromRGB(45, 45, 50),
	PopupStroke = Color3.fromRGB(95, 95, 105),
	Dot = Color3.fromRGB(255, 255, 255),
}

local AXIS_LABEL_TEXT_SIZE = 14
local SIDE_LABEL_TEXT_SIZE = 14
local TRACE_THRESHOLD_PX = 16
local DOT_CLICK_THRESHOLD_PX = 14
local DOT_SIZE_PX = 8

local function distance2(ax, ay, bx, by)
	local dx = ax - bx
	local dy = ay - by
	return dx * dx + dy * dy
end

local function drawLine(parent, x1, y1, x2, y2, color, thickness, zIndex)
	local dx = x2 - x1
	local dy = y2 - y1
	local distance = math.sqrt(dx * dx + dy * dy)

	if distance <= 0 then
		return nil
	end

	local line = Instance.new("Frame")
	line.AnchorPoint = Vector2.new(0.5, 0.5)
	line.BorderSizePixel = 0
	line.BackgroundColor3 = color
	line.ZIndex = zIndex or 10
	line.Size = UDim2.new(0, distance, 0, thickness or 2)
	line.Position = UDim2.new(0, (x1 + x2) / 2, 0, (y1 + y2) / 2)
	line.Rotation = math.deg(math.atan2(dy, dx))
	line.Parent = parent

	return line
end

local function drawPlotSegment(parent, x1, y1, x2, y2, color, zIndex)
	local dx = x2 - x1
	local dy = y2 - y1
	local distance = math.sqrt(dx * dx + dy * dy)

	if distance <= 0 then
		return nil
	end

	local holder = Instance.new("Folder")
	holder.Name = "PlotSegment"
	holder.Parent = parent

	local stepSpacing = 6
	local steps = math.max(1, math.ceil(distance / stepSpacing))

	for i = 0, steps do
		local t = i / steps
		local x = x1 + dx * t
		local y = y1 + dy * t

		local dot = Instance.new("Frame")
		dot.AnchorPoint = Vector2.new(0.5, 0.5)
		dot.BorderSizePixel = 0
		dot.BackgroundColor3 = color
		dot.ZIndex = zIndex or 10
		dot.Size = UDim2.new(0, 3, 0, 3)
		dot.Position = UDim2.new(0, x, 0, y)
		dot.Parent = holder
	end

	return holder
end

local function createLabel(parent, text, x, y, anchorPoint, size, textSize, color, zIndex, textXAlignment)
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = size
	label.AnchorPoint = anchorPoint
	label.Position = UDim2.new(0, x, 0, y)
	label.Text = text
	label.TextColor3 = color
	label.Font = Enum.Font.SourceSans
	label.TextSize = textSize
	label.ZIndex = zIndex or 5
	label.TextXAlignment = textXAlignment or Enum.TextXAlignment.Center
	label.Parent = parent
	return label
end

local function createPoint(parent, x, y, color, sizePx, zIndex)
	local point = Instance.new("Frame")
	point.AnchorPoint = Vector2.new(0.5, 0.5)
	point.Position = UDim2.new(0, x, 0, y)
	point.Size = UDim2.new(0, sizePx, 0, sizePx)
	point.BackgroundColor3 = color
	point.BorderSizePixel = 0
	point.ZIndex = zIndex or 20
	point.Parent = parent

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(1, 0)
	corner.Parent = point

	return point
end

local function createPopup(parent, text, x, y)
	local holder = Instance.new("Frame")
	holder.AnchorPoint = Vector2.new(0, 0.5)
	holder.Position = UDim2.new(0, x + 10, 0, y)
	holder.BackgroundColor3 = Theme.PopupBackground
	holder.BorderSizePixel = 0
	holder.AutomaticSize = Enum.AutomaticSize.XY
	holder.Size = UDim2.new(0, 0, 0, 0)
	holder.ZIndex = 30
	holder.Parent = parent

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 6)
	corner.Parent = holder

	local stroke = Instance.new("UIStroke")
	stroke.Color = Theme.PopupStroke
	stroke.Thickness = 1
	stroke.Parent = holder

	local padding = Instance.new("UIPadding")
	padding.PaddingTop = UDim.new(0, 4)
	padding.PaddingBottom = UDim.new(0, 4)
	padding.PaddingLeft = UDim.new(0, 7)
	padding.PaddingRight = UDim.new(0, 7)
	padding.Parent = holder

	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.AutomaticSize = Enum.AutomaticSize.XY
	label.Text = text
	label.TextColor3 = Theme.Text
	label.Font = Enum.Font.Code
	label.TextSize = 14
	label.ZIndex = 31
	label.Parent = holder

	return holder
end

function Graph.new(Frame)
	if not Frame then
		error("Must give graph a frame")
	end

	local GraphHandler = {
		Frame = Frame,
		XMin = -10,
		XMax = 10,
		YMin = -10,
		YMax = 10,
		LineThickness = 3,
		JobFactory = nil,
		OnSeriesPressed = nil,
		SelectedSeriesKey = nil,
		CurrentRenderVersion = 0,
		RenderThread = nil,
	}

	local Background = Instance.new("Frame")
	Background.Name = "Background"
	Background.BackgroundColor3 = Theme.Background
	Background.Size = UDim2.new(1, 0, 1, 0)
	Background.BorderSizePixel = 0
	Background.Parent = Frame

	local PlotArea = Instance.new("Frame")
	PlotArea.Name = "PlotArea"
	PlotArea.Size = UDim2.new(1, 0, 1, 0)
	PlotArea.BackgroundTransparency = 1
	PlotArea.BorderSizePixel = 0
	PlotArea.ClipsDescendants = true
	PlotArea.Active = true
	PlotArea.Parent = Frame

	local GridLayer = Instance.new("Frame")
	GridLayer.Name = "GridLayer"
	GridLayer.BackgroundTransparency = 1
	GridLayer.Size = UDim2.new(1, 0, 1, 0)
	GridLayer.Parent = PlotArea

	local AxisLayer = Instance.new("Frame")
	AxisLayer.Name = "AxisLayer"
	AxisLayer.BackgroundTransparency = 1
	AxisLayer.Size = UDim2.new(1, 0, 1, 0)
	AxisLayer.Parent = PlotArea

	local DrawLayer = Instance.new("Frame")
	DrawLayer.Name = "DrawLayer"
	DrawLayer.BackgroundTransparency = 1
	DrawLayer.Size = UDim2.new(1, 0, 1, 0)
	DrawLayer.Parent = PlotArea

	local LabelLayer = Instance.new("Frame")
	LabelLayer.Name = "LabelLayer"
	LabelLayer.BackgroundTransparency = 1
	LabelLayer.Size = UDim2.new(1, 0, 1, 0)
	LabelLayer.Parent = PlotArea

	local OverlayLayer = Instance.new("Frame")
	OverlayLayer.Name = "OverlayLayer"
	OverlayLayer.BackgroundTransparency = 1
	OverlayLayer.Size = UDim2.new(1, 0, 1, 0)
	OverlayLayer.Parent = PlotArea

	local renderedSeries = {}
	local lastRenderSeriesMeta = {}
	local specialDots = {}
	local openDotPopups = {}
	local tracePopup = nil
	local traceDot = nil

	local interactionState = {
		mode = "none",
		startMouse = nil,
		startWindow = nil,
		activeSeries = nil,
	}

	local function clearChildren(frameObject)
		for _, child in ipairs(frameObject:GetChildren()) do
			child:Destroy()
		end
	end

	local function clearSeriesVisuals()
		clearChildren(DrawLayer)
		renderedSeries = {}
		lastRenderSeriesMeta = {}
	end

	local function clearOverlayLayer()
		clearChildren(OverlayLayer)
		specialDots = {}
		openDotPopups = {}
		tracePopup = nil
		traceDot = nil
	end
	
	local function isPlotAreaReady()
		local size = PlotArea.AbsoluteSize
		return size.X > 4 and size.Y > 4
	end

	local function worldToPixel(x, y)
		local size = PlotArea.AbsoluteSize
		if size.X <= 0 or size.Y <= 0 then
			return nil, nil
		end

		local xScale = (x - GraphHandler.XMin) / (GraphHandler.XMax - GraphHandler.XMin)
		local yScale = 1 - ((y - GraphHandler.YMin) / (GraphHandler.YMax - GraphHandler.YMin))
		return xScale * size.X, yScale * size.Y
	end

	local function pixelToWorld(px, py)
		local size = PlotArea.AbsoluteSize
		if size.X <= 0 or size.Y <= 0 then
			return nil, nil
		end

		local x = GraphHandler.XMin + (px / size.X) * (GraphHandler.XMax - GraphHandler.XMin)
		local y = GraphHandler.YMax - (py / size.Y) * (GraphHandler.YMax - GraphHandler.YMin)
		return x, y
	end

	local function enforceEqualScale()
		local size = PlotArea.AbsoluteSize
		if size.X <= 0 or size.Y <= 0 then
			return
		end

		local yCenter = (GraphHandler.YMin + GraphHandler.YMax) / 2
		local xRange = GraphHandler.XMax - GraphHandler.XMin
		local targetYRange = xRange * (size.Y / size.X)

		GraphHandler.YMin = yCenter - targetYRange / 2
		GraphHandler.YMax = yCenter + targetYRange / 2
	end

	local function getWindow()
		return {
			XMin = GraphHandler.XMin,
			XMax = GraphHandler.XMax,
			YMin = GraphHandler.YMin,
			YMax = GraphHandler.YMax,
		}
	end

	local function niceStep(range)
		local raw = range / 8
		if raw <= 0 then
			return 1
		end

		local power = 10 ^ math.floor(math.log(raw, 10))
		local scaled = raw / power

		if scaled < 1.5 then
			return 1 * power
		elseif scaled < 3 then
			return 2 * power
		elseif scaled < 7 then
			return 5 * power
		else
			return 10 * power
		end
	end

	local function formatAxisNumber(n)
		if math.abs(n) < 1e-9 then
			n = 0
		end

		if math.abs(n) >= 1000 or (math.abs(n) > 0 and math.abs(n) < 0.01) then
			return string.format("%.2e", n)
		end

		if math.abs(n - math.floor(n)) < 1e-9 then
			return tostring(math.floor(n))
		end

		return string.format("%.2f", n)
	end

	local function drawGrid()
		clearChildren(GridLayer)
		clearChildren(AxisLayer)
		clearChildren(LabelLayer)

		local size = PlotArea.AbsoluteSize
		if size.X <= 0 or size.Y <= 0 then
			return
		end

		local xRange = GraphHandler.XMax - GraphHandler.XMin
		local yRange = GraphHandler.YMax - GraphHandler.YMin
		if xRange == 0 or yRange == 0 then
			return
		end

		local xStep = niceStep(xRange)
		local yStep = niceStep(yRange)
		local xMinorStep = xStep / 2
		local yMinorStep = yStep / 2

		local startMinorX = math.ceil(GraphHandler.XMin / xMinorStep) * xMinorStep
		local startMinorY = math.ceil(GraphHandler.YMin / yMinorStep) * yMinorStep
		local startX = math.ceil(GraphHandler.XMin / xStep) * xStep
		local startY = math.ceil(GraphHandler.YMin / yStep) * yStep

		for x = startMinorX, GraphHandler.XMax, xMinorStep do
			local isMajor = math.abs((x / xStep) - math.round(x / xStep)) < 1e-7
			if not isMajor then
				local px = worldToPixel(x, 0)
				drawLine(GridLayer, px, 0, px, size.Y, Theme.MinorGrid, 1, 1)
			end
		end

		for y = startMinorY, GraphHandler.YMax, yMinorStep do
			local isMajor = math.abs((y / yStep) - math.round(y / yStep)) < 1e-7
			if not isMajor then
				local _, py = worldToPixel(0, y)
				drawLine(GridLayer, 0, py, size.X, py, Theme.MinorGrid, 1, 1)
			end
		end

		local xAxisVisible = GraphHandler.YMin <= 0 and GraphHandler.YMax >= 0
		local yAxisVisible = GraphHandler.XMin <= 0 and GraphHandler.XMax >= 0
		local xAxisPy = nil
		local yAxisPx = nil

		if xAxisVisible then
			_, xAxisPy = worldToPixel(0, 0)
		end
		if yAxisVisible then
			yAxisPx, _ = worldToPixel(0, 0)
		end

		for x = startX, GraphHandler.XMax, xStep do
			local px, _ = worldToPixel(x, 0)
			drawLine(GridLayer, px, 0, px, size.Y, Theme.Grid, 1, 1)

			if math.abs(x) > 1e-9 then
				if xAxisVisible then
					createLabel(LabelLayer, formatAxisNumber(x), px, xAxisPy + 2, Vector2.new(0.5, 0), UDim2.new(0, 80, 0, 18), AXIS_LABEL_TEXT_SIZE, Theme.Text, 5)
				else
					createLabel(LabelLayer, formatAxisNumber(x), px, size.Y - 2, Vector2.new(0.5, 1), UDim2.new(0, 80, 0, 18), SIDE_LABEL_TEXT_SIZE, Theme.Text, 5)
				end
			end
		end

		for y = startY, GraphHandler.YMax, yStep do
			local _, py = worldToPixel(0, y)
			drawLine(GridLayer, 0, py, size.X, py, Theme.Grid, 1, 1)

			if math.abs(y) > 1e-9 then
				if yAxisVisible then
					createLabel(LabelLayer, formatAxisNumber(y), yAxisPx - 4, py, Vector2.new(1, 0.5), UDim2.new(0, 60, 0, 18), AXIS_LABEL_TEXT_SIZE, Theme.Text, 5, Enum.TextXAlignment.Right)
				else
					createLabel(LabelLayer, formatAxisNumber(y), 2, py, Vector2.new(0, 0.5), UDim2.new(0, 60, 0, 18), SIDE_LABEL_TEXT_SIZE, Theme.Text, 5, Enum.TextXAlignment.Left)
				end
			end
		end

		if yAxisVisible then
			drawLine(AxisLayer, yAxisPx, 0, yAxisPx, size.Y, Theme.Axis, 2, 3)
		end

		if xAxisVisible then
			drawLine(AxisLayer, 0, xAxisPy, size.X, xAxisPy, Theme.Axis, 2, 3)
		end

		if xAxisVisible and yAxisVisible then
			createLabel(LabelLayer, "0", yAxisPx - 4, xAxisPy + 2, Vector2.new(1, 0), UDim2.new(0, 30, 0, 18), AXIS_LABEL_TEXT_SIZE, Theme.Text, 5, Enum.TextXAlignment.Right)
		end
	end

	local function getRenderedSeriesState(key)
		local state = renderedSeries[key]
		if state then
			return state
		end

		state = {
			Key = key,
			Frames = {},
			SamplePixels = {},
			SampleWorld = {},
			Mode = nil,
			Color = nil,
			Label = nil,
			Entry = nil,
		}
		renderedSeries[key] = state
		lastRenderSeriesMeta[#lastRenderSeriesMeta + 1] = state
		return state
	end

	local function rebuildMetaList()
		lastRenderSeriesMeta = {}
		for _, state in pairs(renderedSeries) do
			lastRenderSeriesMeta[#lastRenderSeriesMeta + 1] = state
		end
	end

	local function applySeriesUpdate(update)
		local state = getRenderedSeriesState(update.Key)
		state.Mode = update.Mode
		state.Color = update.Color
		state.Label = update.Label
		state.Entry = update.Entry

		if update.Replace then
			for _, frame in ipairs(state.Frames) do
				frame:Destroy()
			end
			state.Frames = {}
			state.SamplePixels = {}
			state.SampleWorld = {}
		end

		for _, seg in ipairs(update.Segments or {}) do
			local px1, py1 = worldToPixel(seg.x1, seg.y1)
			local px2, py2 = worldToPixel(seg.x2, seg.y2)

			if px1 and py1 and px2 and py2 then
				local frame = drawPlotSegment(
					DrawLayer,
					px1,
					py1,
					px2,
					py2,
					update.Color or Color3.new(1, 1, 1),
					10
				)

				if frame then
					state.Frames[#state.Frames + 1] = frame
				end
			end
		end

		for _, p in ipairs(update.SamplePoints or {}) do
			local px, py = worldToPixel(p.x, p.y)
			if px and py then
				state.SamplePixels[#state.SamplePixels + 1] = { x = px, y = py }
				state.SampleWorld[#state.SampleWorld + 1] = { x = p.x, y = p.y }
			end
		end

		rebuildMetaList()
	end

	local function findSeriesMetaByKey(key)
		if not key then
			return nil
		end

		for _, meta in ipairs(lastRenderSeriesMeta) do
			if meta.Key == key then
				return meta
			end
		end

		return nil
	end

	local function pointLabelText(worldPoint)
		return "(" .. string.format("%.4f", worldPoint.x) .. ", " .. string.format("%.4f", worldPoint.y) .. ")"
	end

	local function addSmartDot(worldPoint, color, popupText)
		local px, py = worldToPixel(worldPoint.x, worldPoint.y)
		local dot = createPoint(OverlayLayer, px, py, color, DOT_SIZE_PX, 22)

		specialDots[#specialDots + 1] = {
			World = worldPoint,
			Pixel = { x = px, y = py },
			Color = color,
			PopupText = popupText,
			Instance = dot,
			Popup = nil,
		}
	end

	local function buildSpecialDotsForSelectedSeries()
		local selectedMeta = findSeriesMetaByKey(GraphHandler.SelectedSeriesKey)
		if not selectedMeta or selectedMeta.Mode ~= "function" then
			return
		end

		local world = {}
		for _, p in ipairs(selectedMeta.SampleWorld) do
			world[#world + 1] = p
		end

		table.sort(world, function(a, b)
			return a.x < b.x
		end)

		if #world < 3 then
			return
		end

		local xMin = GraphHandler.XMin
		local xMax = GraphHandler.XMax
		local yMin = GraphHandler.YMin
		local yMax = GraphHandler.YMax

		local function insideWindow(pt)
			return pt.x >= xMin and pt.x <= xMax and pt.y >= yMin and pt.y <= yMax
		end

		local function addUniquePoint(pt)
			if not insideWindow(pt) then
				return
			end

			for _, existing in ipairs(specialDots) do
				if math.abs(existing.World.x - pt.x) < 1e-4 and math.abs(existing.World.y - pt.y) < 1e-4 then
					return
				end
			end

			addSmartDot(pt, selectedMeta.Color or Theme.Dot, pointLabelText(pt))
		end

		for i = 2, #world - 1 do
			local p0 = world[i - 1]
			local p1 = world[i]
			local p2 = world[i + 1]

			local s1 = p1.y - p0.y
			local s2 = p2.y - p1.y

			if math.abs(s1) > 1e-8 or math.abs(s2) > 1e-8 then
				local isPeak = s1 > 0 and s2 < 0
				local isValley = s1 < 0 and s2 > 0

				if isPeak or isValley then
					addUniquePoint({ x = p1.x, y = p1.y })
				end
			end
		end

		for i = 1, #world - 1 do
			local p1 = world[i]
			local p2 = world[i + 1]

			if p1.y == 0 then
				addUniquePoint({ x = p1.x, y = 0 })
			elseif (p1.y < 0 and p2.y > 0) or (p1.y > 0 and p2.y < 0) then
				local t = p1.y / (p1.y - p2.y)
				local x = p1.x + (p2.x - p1.x) * t
				addUniquePoint({ x = x, y = 0 })
			end
		end

		if xMin <= 0 and xMax >= 0 then
			for i = 1, #world - 1 do
				local p1 = world[i]
				local p2 = world[i + 1]

				if p1.x == 0 then
					addUniquePoint({ x = 0, y = p1.y })
					break
				elseif (p1.x < 0 and p2.x > 0) or (p1.x > 0 and p2.x < 0) then
					local t = p1.x / (p1.x - p2.x)
					local y = p1.y + (p2.y - p1.y) * t
					addUniquePoint({ x = 0, y = y })
					break
				end
			end
		end
	end

	local function rebuildOverlays()
		clearOverlayLayer()
		buildSpecialDotsForSelectedSeries()
	end

	local function clearTransientTrace()
		if tracePopup then
			tracePopup:Destroy()
			tracePopup = nil
		end
		if traceDot then
			traceDot:Destroy()
			traceDot = nil
		end
	end

	local function findClickedSpecialDot(localX, localY)
		local best = nil
		local bestDist2 = DOT_CLICK_THRESHOLD_PX * DOT_CLICK_THRESHOLD_PX

		for _, dot in ipairs(specialDots) do
			local d2 = distance2(localX, localY, dot.Pixel.x, dot.Pixel.y)
			if d2 <= bestDist2 then
				bestDist2 = d2
				best = dot
			end
		end

		return best
	end

	local function toggleDotPopup(dot)
		if not dot then
			return
		end

		if dot.Popup then
			dot.Popup:Destroy()
			dot.Popup = nil
			openDotPopups[dot] = nil
		else
			local popup = createPopup(OverlayLayer, dot.PopupText, dot.Pixel.x, dot.Pixel.y)
			dot.Popup = popup
			openDotPopups[dot] = popup
		end
	end

	local function findNearestSeriesSample(localX, localY, targetSeriesKey)
		local best = nil
		local bestDist2 = TRACE_THRESHOLD_PX * TRACE_THRESHOLD_PX

		for _, meta in ipairs(lastRenderSeriesMeta) do
			if meta.Mode == "function" and (not targetSeriesKey or meta.Key == targetSeriesKey) then
				for i, p in ipairs(meta.SamplePixels) do
					local d2 = distance2(localX, localY, p.x, p.y)
					if d2 <= bestDist2 then
						bestDist2 = d2
						best = {
							Series = meta,
							Index = i,
							Pixel = p,
							World = meta.SampleWorld[i],
						}
					end
				end
			end
		end

		return best
	end

	local function showTraceAtNearest(localX, localY, targetSeriesKey)
		clearTransientTrace()

		local best = findNearestSeriesSample(localX, localY, targetSeriesKey)
		if not best then
			return
		end

		traceDot = createPoint(OverlayLayer, best.Pixel.x, best.Pixel.y, best.Series.Color or Theme.Dot, DOT_SIZE_PX, 24)
		tracePopup = createPopup(OverlayLayer, pointLabelText(best.World), best.Pixel.x, best.Pixel.y)
	end

	local function clearAllOverlays()
		clearOverlayLayer()
	end

	local function cancelCurrentRender()
		GraphHandler.CurrentRenderVersion += 1
		if GraphHandler.RenderThread then
			task.cancel(GraphHandler.RenderThread)
			GraphHandler.RenderThread = nil
		end
	end

	local function zoomAround(worldX, worldY, zoomFactor)
		local oldXMin, oldXMax = GraphHandler.XMin, GraphHandler.XMax
		local oldYMin, oldYMax = GraphHandler.YMin, GraphHandler.YMax

		local newXMin = worldX - (worldX - oldXMin) * zoomFactor
		local newXMax = worldX + (oldXMax - worldX) * zoomFactor
		local newYMin = worldY - (worldY - oldYMin) * zoomFactor
		local newYMax = worldY + (oldYMax - worldY) * zoomFactor

		if math.abs(newXMax - newXMin) < 1e-6 or math.abs(newYMax - newYMin) < 1e-6 then
			return
		end

		GraphHandler.XMin = newXMin
		GraphHandler.XMax = newXMax
		GraphHandler.YMin = newYMin
		GraphHandler.YMax = newYMax

		enforceEqualScale()
		clearAllOverlays()
		GraphHandler:Refresh()
	end

	function GraphHandler:SetJobFactory(callback)
		self.JobFactory = callback
	end

	function GraphHandler:SetOnSeriesPressed(callback)
		self.OnSeriesPressed = callback
	end

	function GraphHandler:SetSelectedSeriesKey(key)
		self.SelectedSeriesKey = key
	end

	function GraphHandler:ClearOverlays()
		clearAllOverlays()
	end
	
	function GraphHandler:SetWindowRaw(xMin, xMax, yMin, yMax)
		assert(type(xMin) == "number" and type(xMax) == "number", "Invalid X window")
		assert(type(yMin) == "number" and type(yMax) == "number", "Invalid Y window")
		assert(xMin < xMax, "xMin must be less than xMax")
		assert(yMin < yMax, "yMin must be less than yMax")

		self.XMin = xMin
		self.XMax = xMax
		self.YMin = yMin
		self.YMax = yMax

		clearAllOverlays()

		task.defer(function()
			if self.Frame and self.Frame.Parent then
				self:Refresh()
			end
		end)
	end

	function GraphHandler:SetWindow(xMin, xMax, yMin, yMax)
		assert(type(xMin) == "number" and type(xMax) == "number", "Invalid X window")
		assert(type(yMin) == "number" and type(yMax) == "number", "Invalid Y window")
		assert(xMin < xMax, "xMin must be less than xMax")
		assert(yMin < yMax, "yMin must be less than yMax")

		self.XMin = xMin
		self.XMax = xMax
		self.YMin = yMin
		self.YMax = yMax

		enforceEqualScale()
		self:Refresh()
	end

	function GraphHandler:Refresh()
		cancelCurrentRender()

		if not isPlotAreaReady() then
			task.defer(function()
				if self.Frame and self.Frame.Parent then
					self:Refresh()
				end
			end)
			return
		end

		drawGrid()
		clearSeriesVisuals()
		clearAllOverlays()

		if not self.JobFactory then
			return
		end

		local version = self.CurrentRenderVersion
		local job = self.JobFactory(getWindow(), PlotArea.AbsoluteSize)
		if not job then
			return
		end

		self.RenderThread = task.spawn(function()
			while version == GraphHandler.CurrentRenderVersion and not job.Done do
				if not isPlotAreaReady() then
					task.wait()
					continue
				end

				local updates = job:Step(2, 2)

				for _, update in ipairs(updates) do
					if version ~= GraphHandler.CurrentRenderVersion then
						return
					end
					applySeriesUpdate(update)
				end

				task.wait()
			end

			if version ~= GraphHandler.CurrentRenderVersion then
				return
			end

			rebuildOverlays()
			GraphHandler.RenderThread = nil
		end)
	end

	function GraphHandler:Theme(newTheme)
		Theme = {
			Name = newTheme.Name or "Dark",
			Background = newTheme.Background or Theme.Background,
			Text = newTheme.Text or Theme.Text,
			Axis = newTheme.Axis or Theme.Axis,
			Grid = newTheme.Grid or Theme.Grid,
			MinorGrid = newTheme.MinorGrid or Theme.MinorGrid,
			PopupBackground = newTheme.PopupBackground or Theme.PopupBackground,
			PopupStroke = newTheme.PopupStroke or Theme.PopupStroke,
			Dot = newTheme.Dot or Theme.Dot,
		}

		Background.BackgroundColor3 = Theme.Background
		self:Refresh()
	end

	PlotArea.InputBegan:Connect(function(input)
		if input.UserInputType ~= Enum.UserInputType.MouseButton1 then
			return
		end

		local inset = GuiService:GetGuiInset()
		local mousePos = UserInputService:GetMouseLocation() - inset
		local plotPos = PlotArea.AbsolutePosition
		local localX = mousePos.X - plotPos.X
		local localY = mousePos.Y - plotPos.Y

		local clickedDot = findClickedSpecialDot(localX, localY)
		if clickedDot then
			toggleDotPopup(clickedDot)
			interactionState.mode = "none"
			return
		end

		local nearest = findNearestSeriesSample(localX, localY, nil)
		if nearest then
			if GraphHandler.OnSeriesPressed then
				GraphHandler.OnSeriesPressed(nearest.Series)
			end

			interactionState.mode = "tracing"
			interactionState.activeSeries = nearest.Series
			showTraceAtNearest(localX, localY, nearest.Series.Key)
			return
		end

		clearAllOverlays()

		interactionState.mode = "panning"
		interactionState.startMouse = Vector2.new(localX, localY)
		interactionState.startWindow = {
			XMin = GraphHandler.XMin,
			XMax = GraphHandler.XMax,
			YMin = GraphHandler.YMin,
			YMax = GraphHandler.YMax,
		}
	end)

	PlotArea.InputChanged:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseWheel then
			local inset = GuiService:GetGuiInset()
			local mousePos = UserInputService:GetMouseLocation() - inset
			local plotPos = PlotArea.AbsolutePosition
			local localX = mousePos.X - plotPos.X
			local localY = mousePos.Y - plotPos.Y

			if localX < 0 or localX > PlotArea.AbsoluteSize.X or localY < 0 or localY > PlotArea.AbsoluteSize.Y then
				return
			end

			local worldX, worldY = pixelToWorld(localX, localY)
			local direction = input.Position.Z

			if direction > 0 then
				zoomAround(worldX, worldY, 0.9)
			elseif direction < 0 then
				zoomAround(worldX, worldY, 1.1)
			end
			return
		end

		if input.UserInputType ~= Enum.UserInputType.MouseMovement then
			return
		end

		local inset = GuiService:GetGuiInset()
		local mousePos = UserInputService:GetMouseLocation() - inset
		local plotPos = PlotArea.AbsolutePosition
		local localX = mousePos.X - plotPos.X
		local localY = mousePos.Y - plotPos.Y

		if interactionState.mode == "tracing" and interactionState.activeSeries then
			showTraceAtNearest(localX, localY, interactionState.activeSeries.Key)
		elseif interactionState.mode == "panning" and interactionState.startMouse and interactionState.startWindow then
			local delta = Vector2.new(localX, localY) - interactionState.startMouse
			local size = PlotArea.AbsoluteSize
			if size.X <= 0 or size.Y <= 0 then
				return
			end

			local xRange = interactionState.startWindow.XMax - interactionState.startWindow.XMin
			local yRange = interactionState.startWindow.YMax - interactionState.startWindow.YMin

			local worldDeltaX = -(delta.X / size.X) * xRange
			local worldDeltaY = (delta.Y / size.Y) * yRange

			GraphHandler.XMin = interactionState.startWindow.XMin + worldDeltaX
			GraphHandler.XMax = interactionState.startWindow.XMax + worldDeltaX
			GraphHandler.YMin = interactionState.startWindow.YMin + worldDeltaY
			GraphHandler.YMax = interactionState.startWindow.YMax + worldDeltaY

			enforceEqualScale()
			clearAllOverlays()
			GraphHandler:Refresh()
		end
	end)

	PlotArea.InputEnded:Connect(function(input)
		if input.UserInputType ~= Enum.UserInputType.MouseButton1 then
			return
		end

		if interactionState.mode == "tracing" then
			clearTransientTrace()
			rebuildOverlays()
		end

		interactionState.mode = "none"
		interactionState.startMouse = nil
		interactionState.startWindow = nil
		interactionState.activeSeries = nil
	end)

	Frame:GetPropertyChangedSignal("Size"):Connect(function()
		task.wait()
		enforceEqualScale()
		clearAllOverlays()
		GraphHandler:Refresh()
	end)

	Frame:GetPropertyChangedSignal("AbsolutePosition"):Connect(function()
		task.wait()
		clearAllOverlays()
		GraphHandler:Refresh()
	end)

	return GraphHandler
end

return Graph