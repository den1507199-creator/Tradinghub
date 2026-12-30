
-- TradingHub v1.1
-- Automatic inventory card price labels
-- Source: Game.Guide values

local Players = game:GetService("Players")
local player = Players.LocalPlayer

local guiParent = game:GetService("CoreGui")
pcall(function()
    if gethui then guiParent = gethui() end
end)

local old = guiParent:FindFirstChild("TradingHub")
if old then old:Destroy() end

local gui = Instance.new("ScreenGui")
gui.Name = "TradingHub"
gui.ResetOnSpawn = false
gui.Parent = guiParent

local VALUES = {
    ForcefieldSpeakerman = 30000,
    TrapMan = 1250,
    UpgradedTitanCameraman = 2000,
}

local function normalize(s)
    return tostring(s or ""):gsub("%s+", ""):lower()
end

local function getValue(unitName)
    local key = normalize(unitName)
    for name, value in pairs(VALUES) do
        if normalize(name) == key then
            return value
        end
    end
end

local function addPrice(card)
    if not card:IsA("GuiObject") then return end

    local unitName = card:GetAttribute("UnitName")
    if not unitName then return end

    local price = getValue(unitName)
    if not price then return end

    local title = card:FindFirstChild("TradingHubPrice")
    if not title then
        title = Instance.new("TextLabel")
        title.Name = "TradingHubPrice"
        title.BackgroundTransparency = 0.15
        title.BackgroundColor3 = Color3.fromRGB(20, 20, 25)
        title.TextColor3 = Color3.fromRGB(90, 255, 130)
        title.TextStrokeTransparency = 0.5
        title.TextSize = 12
        title.Font = Enum.Font.GothamBold
        title.Size = UDim2.new(1, -4, 0, 18)
        title.Position = UDim2.new(0, 2, 1, -20)
        title.ZIndex = 100
        title.Parent = card
    end

    title.Text = tostring(price) .. " Gems"
end

local function scan()
    local pg = player:FindFirstChild("PlayerGui")
    if not pg then return end

    local trading = pg:FindFirstChild("Trading")
    if not trading then return end

    local frame = trading:FindFirstChild("TradingFrame")
    if not frame then return end

    local menu = frame:FindFirstChild("TradeMenu")
    if not menu then return end

    local inventory = menu:FindFirstChild("Inventory")
    if not inventory then return end

    local units = inventory:FindFirstChild("YourUnits")
    if not units then return end

    for _, card in ipairs(units:GetChildren()) do
        addPrice(card)
    end
end

scan()

local pg = player:WaitForChild("PlayerGui")
pg.DescendantAdded:Connect(function(obj)
    task.wait(0.2)
    if obj:GetAttribute("UnitName") then
        addPrice(obj)
    end
end)

while task.wait(2) do
    pcall(scan)
end
