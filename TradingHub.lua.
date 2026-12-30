-- TradingHub v1.0
-- Trade value calculator

local Players = game:GetService("Players")
local player = Players.LocalPlayer
local guiParent = game:GetService("CoreGui")

pcall(function()
    if gethui then
        guiParent = gethui()
    end
end)

local old = guiParent:FindFirstChild("TradingHub")
if old then old:Destroy() end

local gui = Instance.new("ScreenGui")
gui.Name = "TradingHub"
gui.ResetOnSpawn = false
gui.Parent = guiParent

local main = Instance.new("Frame", gui)
main.Size = UDim2.new(0, 310, 0, 390)
main.Position = UDim2.new(0.5, -155, 0.5, -195)
main.BackgroundColor3 = Color3.fromRGB(25, 25, 35)
main.Active = true
main.Draggable = true

local function label(parent, text, pos, size)
    local l = Instance.new("TextLabel", parent)
    l.Size = size
    l.Position = pos
    l.BackgroundTransparency = 1
    l.Text = text
    l.TextColor3 = Color3.new(1,1,1)
    l.TextScaled = true
    return l
end

label(main, "TradingHub", UDim2.new(0,0,0,5), UDim2.new(1,0,0,30))

local nameBox = Instance.new("TextBox", main)
nameBox.PlaceholderText = "Название юнита"
nameBox.Text = ""
nameBox.Position = UDim2.new(0,10,0,45)
nameBox.Size = UDim2.new(1,-20,0,35)
nameBox.TextScaled = true

local minBox = Instance.new("TextBox", main)
minBox.PlaceholderText = "Минимальная цена"
minBox.Text = ""
minBox.Position = UDim2.new(0,10,0,85)
minBox.Size = UDim2.new(1,-20,0,35)
minBox.TextScaled = true

local maxBox = Instance.new("TextBox", main)
maxBox.PlaceholderText = "Максимальная цена"
maxBox.Text = ""
maxBox.Position = UDim2.new(0,10,0,125)
maxBox.Size = UDim2.new(1,-20,0,35)
maxBox.TextScaled = true

local your = {}
local their = {}

local function total(t)
    local a,b = 0,0
    for _,v in ipairs(t) do
        a = a + v[1]
        b = b + v[2]
    end
    return a,b
end

local result = label(main, "Твоя сторона: 0\nДругая сторона: 0\nВыгода: 0", 
    UDim2.new(0,10,0,180), UDim2.new(1,-20,0,90))

local function update()
    local a,b = total(your)
    local c,d = total(their)
    result.Text = "Ты отдаёшь: "..a.." - "..b..
        "\nДругой отдаёт: "..c.." - "..d..
        "\nВыгода: "..(c-b).." - "..(d-a)
end

local function add(list)
    local name = nameBox.Text
    local mn = tonumber(minBox.Text)
    local mx = tonumber(maxBox.Text)

    if name == "" or not mn or not mx or mn < 0 or mx < mn then
        result.Text = "Проверь название и цены!"
        return
    end

    table.insert(list, {mn,mx})
    nameBox.Text = ""
    minBox.Text = ""
    maxBox.Text = ""
    update()
end

local function button(text, y, callback)
    local b = Instance.new("TextButton", main)
    b.Size = UDim2.new(0.48,0,0,35)
    b.Position = UDim2.new(y == 320 and 0.02 or 0.50,0,0,y)
    b.Text = text
    b.TextScaled = true
    b.BackgroundColor3 = Color3.fromRGB(65,65,100)
    b.TextColor3 = Color3.new(1,1,1)
    b.MouseButton1Click:Connect(callback)
end

button("Добавить себе", 280, function()
    add(your)
end)

button("Добавить другому", 320, function()
    add(their)
end)

local clear = Instance.new("TextButton", main)
clear.Size = UDim2.new(0.96,0,0,30)
clear.Position = UDim2.new(0.02,0,0,360)
clear.Text = "Очистить всё"
clear.TextScaled = true
clear.MouseButton1Click:Connect(function()
    table.clear(your)
    table.clear(their)
    update()
end)
