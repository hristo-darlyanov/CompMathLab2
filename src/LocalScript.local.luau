local GraphModule = script.Parent:WaitForChild("Graph")
local FormulaParserModule = script.Parent:WaitForChild("FormulaParser")
local PlotSamplerModule = script.Parent:WaitForChild("PlotSampler")
local StringCalculatorModule = script.Parent:WaitForChild("StringCalculator")

local GraphView = require(GraphModule)
local FormulaParser = require(FormulaParserModule)
local PlotSampler = require(PlotSamplerModule)
local StringCalculator = require(StringCalculatorModule)
local GraphController = require(script.Parent:WaitForChild("GraphController"))

local overallFrame = script.Parent:WaitForChild("Frame")
local graphFrame = overallFrame:WaitForChild("GraphFrame")
local equationsFrame = overallFrame:WaitForChild("EquationsFrame")

local templateRow = equationsFrame:WaitForChild("EquationHolderFrame")
local addButton = equationsFrame:WaitForChild("AddEquationButton")
local addButtonNumber = addButton:WaitForChild("EquationNumber")

local GraphHandler = GraphView.new(graphFrame)
GraphHandler:SetWindow(-10, 10, -10, 10)

local equationEntries = {}
local selectedEntry = nil
local focusedEntry = nil
local refreshVersion = 0

local DEFAULT_STROKE_COLOR = Color3.fromRGB(80, 80, 85)
local ACTIVE_STROKE_COLOR = Color3.fromRGB(255, 255, 255)
local ERROR_TEXT_COLOR = Color3.fromRGB(255, 120, 120)
local NORMAL_TEXT_COLOR = Color3.fromRGB(255, 255, 255)

local function randomBrightColor()
	return Color3.fromHSV(math.random(), 0.7, 1)
end

local function getRowParts(row)
	return {
		Color = row:WaitForChild("Color"),
		TextBox = row:WaitForChild("TextBox"),
		CloseButton = row:WaitForChild("CloseButton"),
		EquationNumber = row:WaitForChild("EquationNumber"),
		UIStroke = row:WaitForChild("UIStroke"),
	}
end

local function updateStroke(entry)
	if not entry or not entry.Parts or not entry.Parts.UIStroke then
		return
	end

	local isActive = (entry == selectedEntry) or (entry == focusedEntry)
	entry.Parts.UIStroke.Color = isActive and ACTIVE_STROKE_COLOR or DEFAULT_STROKE_COLOR
end

local function updateAllStrokes()
	for _, entry in ipairs(equationEntries) do
		updateStroke(entry)
	end
end

local function updateAddButtonNumber()
	addButtonNumber.Text = tostring(#equationEntries + 1)
end

local function renumberRows()
	for i, entry in ipairs(equationEntries) do
		entry.Index = i
		entry.Row.LayoutOrder = i
		entry.Parts.EquationNumber.Text = tostring(i)
	end
	updateAddButtonNumber()
end

local function clearSelection()
	selectedEntry = nil
	GraphHandler:SetSelectedSeriesKey(nil)
	updateAllStrokes()
end

local function refreshGraph()
	refreshVersion += 1
	local currentVersion = refreshVersion

	task.defer(function()
		if currentVersion ~= refreshVersion then
			return
		end
		GraphHandler:Refresh()
	end)
end

local function disconnectEntry(entry)
	for _, connection in ipairs(entry.Connections) do
		connection:Disconnect()
	end
	entry.Connections = {}
end

local function removeEntry(entry)
	local removeIndex = table.find(equationEntries, entry)
	if not removeIndex then
		return
	end

	if selectedEntry == entry then
		clearSelection()
	end
	if focusedEntry == entry then
		focusedEntry = nil
	end

	disconnectEntry(entry)
	table.remove(equationEntries, removeIndex)

	if entry.Row ~= templateRow then
		entry.Row:Destroy()
	else
		entry.Parts.TextBox.Text = ""
	end

	renumberRows()
	updateAllStrokes()
	GraphHandler:ClearOverlays()
	refreshGraph()
end

GraphHandler:SetJobFactory(function(window, pixelSize)
	local descriptors = {}

	for _, entry in ipairs(equationEntries) do
		local text = entry.Parts.TextBox.Text
		local trimmed = text and text:gsub("%s+", "") or ""

		if trimmed ~= "" then
			local ok, parsed = pcall(FormulaParser.Parse, text)
			if ok then
				table.insert(descriptors, {
					Key = entry.Key,
					Entry = entry,
					Color = entry.Color,
					Label = parsed.DisplayTitle,
					Mode = parsed.Mode,
					Expression = parsed.Expression,
				})
				entry.Parts.TextBox.TextColor3 = NORMAL_TEXT_COLOR
			else
				entry.Parts.TextBox.TextColor3 = ERROR_TEXT_COLOR
			end
		else
			entry.Parts.TextBox.TextColor3 = NORMAL_TEXT_COLOR
		end
	end

	return PlotSampler.CreateProgressiveJob(descriptors, StringCalculator, window, {
		FunctionSamples = 900,
		FunctionChunkSize = 36,
		ImplicitResolutionX = 120,
		ImplicitResolutionY = 120,
		ImplicitTileWidth = 8,
		ImplicitTileHeight = 8,
	})
end)

GraphHandler:SetOnSeriesPressed(function(series)
	if not series or not series.Entry then
		return
	end

	if selectedEntry ~= series.Entry then
		selectedEntry = series.Entry
		GraphHandler:SetSelectedSeriesKey(series.Key)
		updateAllStrokes()
		refreshGraph()
	end
end)

local function bindEntry(row, forcedColor)
	local parts = getRowParts(row)

	local entry = {
		Key = "eq_" .. tostring(os.clock()) .. "_" .. tostring(math.random(1000, 999999)),
		Row = row,
		Parts = parts,
		Color = forcedColor or randomBrightColor(),
		Connections = {},
		Index = 0,
	}

	parts.Color.BackgroundColor3 = entry.Color
	parts.UIStroke.Color = DEFAULT_STROKE_COLOR

	table.insert(entry.Connections, parts.TextBox.Focused:Connect(function()
		focusedEntry = entry
		clearSelection()
		GraphHandler:ClearOverlays()
		updateAllStrokes()
	end))

	table.insert(entry.Connections, parts.TextBox.FocusLost:Connect(function()
		if focusedEntry == entry then
			focusedEntry = nil
		end
		updateAllStrokes()
		refreshGraph()
	end))

	table.insert(entry.Connections, parts.TextBox:GetPropertyChangedSignal("Text"):Connect(function()
		clearSelection()
		GraphHandler:ClearOverlays()
		updateAllStrokes()
		refreshGraph()
	end))

	table.insert(entry.Connections, parts.CloseButton.MouseButton1Click:Connect(function()
		removeEntry(entry)
	end))

	table.insert(equationEntries, entry)
	renumberRows()
	updateAllStrokes()

	return entry
end

local function createNewRow()
	local row = templateRow:Clone()
	row.Name = "EquationHolderFrame"
	row.Parent = equationsFrame
	row.Visible = true

	local entry = bindEntry(row, randomBrightColor())
	entry.Parts.TextBox.Text = ""
	refreshGraph()
	return entry
end

local function initializeTemplateRow()
	templateRow.Visible = true
	bindEntry(templateRow, randomBrightColor())
	refreshGraph()
end

addButton.MouseButton1Click:Connect(function()
	createNewRow()
end)

initializeTemplateRow()
renumberRows()
updateAllStrokes()
GraphController.RegisterGraph(GraphHandler, FormulaParser, PlotSampler, StringCalculator)