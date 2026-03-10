local ReplicatedStorage = game:GetService("ReplicatedStorage")

local screenGui = script:FindFirstAncestor("ScreenGui")

local StringCalculator = require(screenGui:WaitForChild("StringCalculator"))
local GraphController = require(screenGui:WaitForChild("GraphController"))

local NewtonSystemMethod = require(
	ReplicatedStorage
		:WaitForChild("NonLinearSystemMethods")
		:WaitForChild("NewtonSystemMethod")
)

local frame = script.Parent

local confValuesFrame = frame:WaitForChild("ConfValuesFrame")
local equationsFrame = frame:WaitForChild("EquationsFrame")
local resultsFrame = frame:WaitForChild("ResultsFrame")
local computeButton = frame:WaitForChild("ComputeButton")

local epsilonTextBox = confValuesFrame:WaitForChild("EpsilonTextBox")
local xZeroTextBox = confValuesFrame:WaitForChild("XZeroTextBox")
local yZeroTextBox = confValuesFrame:WaitForChild("YZeroTextBox")

local equation1Button = equationsFrame:WaitForChild("Equation1Button")
local equation2Button = equationsFrame:WaitForChild("Equation2Button")

local errorLabel = resultsFrame:WaitForChild("ErrorLabel")
local iterationsLabel = resultsFrame:WaitForChild("IterationsLabel")
local unknownsLabel = resultsFrame:WaitForChild("UnknownsLabel")

local SELECTED_STROKE_COLOR = Color3.fromRGB(0, 255, 120)
local DEFAULT_STROKE_COLOR = Color3.fromRGB(255, 255, 255)
local VALID_BUTTON_COLOR = Color3.fromRGB(45, 45, 45)
local INVALID_BUTTON_COLOR = Color3.fromRGB(180, 50, 50)

local selectedEquationButton = nil

local systems = {
	[equation1Button] = {
		Name = "Variant 7",
		F1 = "2*x - sin(y - 0.5) - 1",
		F2 = "y + cos(x) - 1.5",
		Display1 = "2*x - sin(y - 0.5) = 1",
		Display2 = "y + cos(x) = 1.5",
		GraphWindow = {
			XMin = -2,
			XMax = 2,
			YMin = -2,
			YMax = 2,
		},
		DefaultX0 = "0.6",
		DefaultY0 = "0.7",
	},
	[equation2Button] = {
		Name = "Circle / parabola",
		F1 = "x^2 + y^2 - 1",
		F2 = "x^2 - y - 0.5",
		Display1 = "x^2 + y^2 = 1",
		Display2 = "x^2 - y = 0.5",
		GraphWindow = {
			XMin = -2,
			XMax = 2,
			YMin = -2,
			YMax = 2,
		},
		DefaultX0 = "0",
		DefaultY0 = "0",
	},
}

local equationButtons = {
	equation1Button,
	equation2Button,
}

local function getStroke(button)
	return button:FindFirstChildOfClass("UIStroke") or button:FindFirstChild("UIStroke")
end

local function setButtonSelected(button, isSelected)
	local stroke = getStroke(button)
	if stroke then
		stroke.Color = isSelected and SELECTED_STROKE_COLOR or DEFAULT_STROKE_COLOR
	end
end

local function parseNumber(text)
	text = tostring(text or ""):gsub(",", "."):gsub("%s+", "")
	local value = tonumber(text)

	if not value then
		return nil
	end

	if value ~= value or value == math.huge or value == -math.huge then
		return nil
	end

	return value
end

local function evaluateExpression(expression, x, y)
	local ok, result = pcall(function()
		return StringCalculator(expression, {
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

local function getSelectedSystem()
	return systems[selectedEquationButton]
end

local function setResults(unknownsText, iterationsText, errorText)
	unknownsLabel.Text = "Unknowns: " .. unknownsText
	iterationsLabel.Text = "Iterations: " .. iterationsText
	errorLabel.Text = "Error: " .. errorText
end

local function formatNumber(value)
	return string.format("%.6f", value)
end

local function validateInputs()
	local systemData = getSelectedSystem()
	local x0 = parseNumber(xZeroTextBox.Text)
	local y0 = parseNumber(yZeroTextBox.Text)
	local epsilon = parseNumber(epsilonTextBox.Text)

	if not systemData or not x0 or not y0 or not epsilon then
		return false
	end

	if epsilon <= 0 then
		return false
	end

	local f1 = evaluateExpression(systemData.F1, x0, y0)
	local f2 = evaluateExpression(systemData.F2, x0, y0)

	if f1 == nil or f2 == nil then
		return false
	end

	return true
end

local function updateComputeButtonState()
	local isValid = validateInputs()
	computeButton.BackgroundColor3 = isValid and VALID_BUTTON_COLOR or INVALID_BUTTON_COLOR
	return isValid
end

local function updateGraphForSelectedSystem()
	local systemData = getSelectedSystem()
	if not systemData then
		return
	end

	GraphController.ShowExpressions(
		{
			{
				Expression = systemData.Display1,
				Color = Color3.fromRGB(255, 120, 120),
			},
			{
				Expression = systemData.Display2,
				Color = Color3.fromRGB(120, 170, 255),
			},
		},
		systemData.GraphWindow
	)
end

local function setEquationSelection(button)
	selectedEquationButton = button

	for _, eqButton in ipairs(equationButtons) do
		setButtonSelected(eqButton, eqButton == selectedEquationButton)
	end

	local systemData = getSelectedSystem()
	if systemData then
		xZeroTextBox.Text = systemData.DefaultX0
		yZeroTextBox.Text = systemData.DefaultY0
	end

	updateComputeButtonState()
	updateGraphForSelectedSystem()
end

for _, button in ipairs(equationButtons) do
	button.MouseButton1Click:Connect(function()
		setEquationSelection(button)
	end)
end

local function onInputChanged()
	updateComputeButtonState()
end

xZeroTextBox:GetPropertyChangedSignal("Text"):Connect(onInputChanged)
yZeroTextBox:GetPropertyChangedSignal("Text"):Connect(onInputChanged)
epsilonTextBox:GetPropertyChangedSignal("Text"):Connect(onInputChanged)

computeButton.MouseButton1Click:Connect(function()
	if not updateComputeButtonState() then
		return
	end

	local systemData = getSelectedSystem()
	if not systemData then
		setResults("-", "-", "No system selected")
		return
	end

	local x0 = parseNumber(xZeroTextBox.Text)
	local y0 = parseNumber(yZeroTextBox.Text)
	local epsilon = parseNumber(epsilonTextBox.Text)

	local function f1(x, y)
		return evaluateExpression(systemData.F1, x, y)
	end

	local function f2(x, y)
		return evaluateExpression(systemData.F2, x, y)
	end

	local result, errorMessage = NewtonSystemMethod.Solve(f1, f2, x0, y0, epsilon)

	if not result then
		setResults("-", "-", errorMessage or "Computation failed")
		updateGraphForSelectedSystem()
		return
	end

	local unknownsText = "(" .. formatNumber(result.X) .. ", " .. formatNumber(result.Y) .. ")"
	local errorText = "(" .. formatNumber(result.ErrorX) .. ", " .. formatNumber(result.ErrorY) .. ")"
		.. "; Check: ("
		.. formatNumber(result.Check1)
		.. ", "
		.. formatNumber(result.Check2)
		.. ")"

	setResults(
		unknownsText,
		tostring(result.Iterations),
		errorText
	)

	updateGraphForSelectedSystem()
end)

equation1Button.Text = "2*x - sin(y - 0.5) = 1; y + cos(x) = 1.5"
equation2Button.Text = "x^2 + y^2 = 1; x^2 - y = 0.5"

epsilonTextBox.Text = "0.01"
setResults("-", "-", "-")
setEquationSelection(equation1Button)