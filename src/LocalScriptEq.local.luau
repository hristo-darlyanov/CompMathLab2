local screenGui = script:FindFirstAncestor("ScreenGui")

local StringCalculator = require(screenGui:WaitForChild("StringCalculator"))
local GraphController = require(screenGui:WaitForChild("GraphController"))

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local MethodsFolder = ReplicatedStorage:WaitForChild("NonLinearEquationMethods")

local ChordMethod = require(MethodsFolder:WaitForChild("ChordMethod"))
local SecantMethod = require(MethodsFolder:WaitForChild("SecantMethod"))
local SimpleIterationMethod = require(MethodsFolder:WaitForChild("SimpleIterationMethod"))
local NewtonMethod = require(MethodsFolder:WaitForChild("NewtonMethod"))

local frame = script.Parent

local equationsFrame = frame:WaitForChild("EquationsFrame")
local methodsFrame = frame:WaitForChild("MethodsFrame")
local confValuesFrame = frame:WaitForChild("ConfValuesFrame")
local resultsFrame = frame:WaitForChild("ResultsFrame")
local computeButton = frame:WaitForChild("ComputeButton")

local equation1Button = equationsFrame:WaitForChild("Equation1Button")
local equation2Button = equationsFrame:WaitForChild("Equation2Button")
local equation3Button = equationsFrame:WaitForChild("Equation3Button")
local equation4Button = equationsFrame:WaitForChild("Equation4Button")

local chordButton = methodsFrame:WaitForChild("ChordButton")
local secantButton = methodsFrame:WaitForChild("SecantButton")
local simpleIterationButton = methodsFrame:WaitForChild("SimpleIterationButton")
local netwonButton = methodsFrame:WaitForChild("NetwonButton")

local leftTextBox = confValuesFrame:WaitForChild("LeftTextBox")
local rightTextBox = confValuesFrame:WaitForChild("RightTextBox")
local epsilonTextBox = confValuesFrame:WaitForChild("EpsilonTextBox")

local rootLabel = resultsFrame:WaitForChild("RootLabel")
local functionInRootLabel = resultsFrame:WaitForChild("FunctionInRootLabel")
local iterationsLabel = resultsFrame:WaitForChild("IterationsLabel")

local SELECTED_STROKE_COLOR = Color3.fromRGB(0, 255, 120)
local DEFAULT_STROKE_COLOR = Color3.fromRGB(255, 255, 255)
local VALID_BUTTON_COLOR = Color3.fromRGB(45, 45, 45)
local INVALID_BUTTON_COLOR = Color3.fromRGB(180, 50, 50)

local selectedEquationButton = nil
local selectedMethodButton = nil

local equations = {
	[equation1Button] = "x^3 + 2.28*x^2 - 1.934*x - 3.907",
	[equation2Button] = "cos(x) - x",
	[equation3Button] = "sin(x) - 0.5*x",
	[equation4Button] = "exp(-x) - x",
}

local methods = {
	[chordButton] = {
		Name = "Chord",
		Solver = ChordMethod,
	},
	[secantButton] = {
		Name = "Secant",
		Solver = SecantMethod,
	},
	[simpleIterationButton] = {
		Name = "Simple Iteration",
		Solver = SimpleIterationMethod,
	},
	[netwonButton] = {
		Name = "Newton",
		Solver = NewtonMethod,
	},
}

local equationButtons = {
	equation1Button,
	equation2Button,
	equation3Button,
	equation4Button,
}

local methodButtons = {
	chordButton,
	secantButton,
	simpleIterationButton,
	netwonButton,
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

local function evaluateExpression(expression, x)
	local ok, result = pcall(function()
		return StringCalculator(expression, {
			x = x,
			pi = math.pi,
			e = math.exp(1),
		})
	end)

	if not ok or type(result) ~= "number" or result ~= result or result == math.huge or result == -math.huge then
		return nil
	end

	return result
end

local function getSelectedExpression()
	return equations[selectedEquationButton]
end

local function getSelectedMethodData()
	return methods[selectedMethodButton]
end

local function countRootsOnInterval(expression, leftValue, rightValue)
	local samples = 200
	local signChanges = 0
	local exactRoots = 0

	local previousY = evaluateExpression(expression, leftValue)

	for i = 1, samples do
		local x = leftValue + (rightValue - leftValue) * (i / samples)
		local y = evaluateExpression(expression, x)

		if y and math.abs(y) <= 1e-6 then
			exactRoots += 1
		end

		if previousY and y and previousY * y < 0 then
			signChanges += 1
		end

		previousY = y
	end

	local estimatedRoots = signChanges
	if exactRoots > 0 and estimatedRoots == 0 then
		estimatedRoots = 1
	end

	return estimatedRoots
end

local function validateInputs()
	local leftValue = parseNumber(leftTextBox.Text)
	local rightValue = parseNumber(rightTextBox.Text)
	local epsilonValue = parseNumber(epsilonTextBox.Text)
	local expression = getSelectedExpression()

	if not leftValue or not rightValue or not epsilonValue then
		return false
	end

	if leftValue >= rightValue then
		return false
	end

	if epsilonValue <= 0 then
		return false
	end

	if not expression then
		return false
	end

	local fLeft = evaluateExpression(expression, leftValue)
	local fRight = evaluateExpression(expression, rightValue)

	if fLeft == nil or fRight == nil then
		return false
	end

	return true
end

local function updateComputeButtonState()
	local isValid = validateInputs()
	computeButton.BackgroundColor3 = isValid and VALID_BUTTON_COLOR or INVALID_BUTTON_COLOR
	return isValid
end

local function setEquationSelection(button)
	selectedEquationButton = button
	for _, eqButton in ipairs(equationButtons) do
		setButtonSelected(eqButton, eqButton == selectedEquationButton)
	end
	updateComputeButtonState()
end

local function setMethodSelection(button)
	selectedMethodButton = button
	for _, methodButton in ipairs(methodButtons) do
		setButtonSelected(methodButton, methodButton == selectedMethodButton)
	end
	updateComputeButtonState()
end

local function setResults(rootText, functionValueText, iterationsText)
	rootLabel.Text = "Root: " .. rootText
	functionInRootLabel.Text = "Function in root: " .. functionValueText
	iterationsLabel.Text = "Iterations: " .. iterationsText
end

local function formatNumber(value)
	return string.format("%.6f", value)
end

local function connectSelectionButtons()
	for _, button in ipairs(equationButtons) do
		button.MouseButton1Click:Connect(function()
			setEquationSelection(button)
		end)
	end

	for _, button in ipairs(methodButtons) do
		button.MouseButton1Click:Connect(function()
			setMethodSelection(button)
		end)
	end
end

local function connectValidation()
	local function onChanged()
		updateComputeButtonState()
	end

	leftTextBox:GetPropertyChangedSignal("Text"):Connect(onChanged)
	rightTextBox:GetPropertyChangedSignal("Text"):Connect(onChanged)
	epsilonTextBox:GetPropertyChangedSignal("Text"):Connect(onChanged)
end

local function initializeUi()
	equation1Button.Text = "x^3 + 2.28*x^2 - 1.934*x - 3.907"
	equation2Button.Text = "cos(x) - x"
	equation3Button.Text = "sin(x) - 0.5*x"
	equation4Button.Text = "exp(-x) - x"

	leftTextBox.Text = "-4"
	rightTextBox.Text = "4"
	epsilonTextBox.Text = "0.01"

	setResults("-", "-", "-")

	setEquationSelection(equation1Button)
	setMethodSelection(chordButton)
	updateComputeButtonState()
end

computeButton.MouseButton1Click:Connect(function()
	if not updateComputeButtonState() then
		return
	end

	local expression = getSelectedExpression()
	local methodData = getSelectedMethodData()

	if not expression or not methodData then
		setResults("No selection", "No selection", "No selection")
		return
	end

	local leftValue = parseNumber(leftTextBox.Text)
	local rightValue = parseNumber(rightTextBox.Text)
	local epsilonValue = parseNumber(epsilonTextBox.Text)

	local rootCount = countRootsOnInterval(expression, leftValue, rightValue)
	if rootCount == 0 then
		setResults("No root on interval", "-", "-")
		return
	elseif rootCount > 1 then
		setResults("More than one root on interval", "-", "-")
		return
	end

	local function f(x)
		return evaluateExpression(expression, x)
	end

	local result, errorMessage = methodData.Solver.Solve(f, leftValue, rightValue, epsilonValue)

	if not result then
		setResults(errorMessage or "Computation failed", "-", "-")
		return
	end

	setResults(
		formatNumber(result.Root),
		formatNumber(result.FunctionValue),
		tostring(result.Iterations)
	)

	GraphController.ShowFunction(expression, leftValue, rightValue, Color3.fromRGB(255, 170, 0))
end)

connectSelectionButtons()
connectValidation()
initializeUi()