
-- TradingHub v1.4
-- Better design / exact prices / inventory counter
-- Marketplace temporarily disabled

local Players = game:GetService("Players")
local player = Players.LocalPlayer

local guiParent = game:GetService("CoreGui")

pcall(function()
    if gethui then
        guiParent = gethui()
    end
end)

-- Remove previous version
local old = guiParent:FindFirstChild("TradingHub")
if old then
    old:Destroy()
end

-- =====================================
-- PRICE DATABASE
-- =====================================

local VALUES = {
    forcefieldspeakerman = 30000,
    shinyforcefieldspeakerman = 95000,
    trapman = 1250,
    upgradedtitancameraman = 2000,
}

-- =====================================
-- HELPERS
-- =====================================

local function normalize(value)
    return tostring(value or "")
        :lower()
        :gsub("%s+", "")
        :gsub("[_%-]", "")
        :gsub("[^%w]", "")
end

local function formatPrice(n)
    n = tonumber(n) or 0

    if n < 1000 then
        return tostring(math.floor(n))
    end

    if n < 100000 then
        local whole = math.floor(n)
        local result = tostring(whole)
        local formatted = result:reverse():gsub("(%d%d%d)", "%1 "):reverse()
        return formatted:gsub("^ ", "")
    end

    local function compact(value, suffix)
        local rounded = math.floor(value * 100 + 0.5) / 100
        local text = string.format("%.2f", rounded)
        text = text:gsub("0+$", ""):gsub("%.$", "")
        return text:gsub("%.", ",") .. suffix
    end

    if n < 1000000 then
        return compact(n / 1000, "к")
    elseif n < 1000000000 then
        return compact(n / 1000000, "м")
    else
        return compact(n / 1000000000, "млрд")
    end
end

local function getShiny(card, name)
    local key = normalize(name)

    if key:find("shiny", 1, true) then
        return true
    end

    if card then
        for _, attr in ipairs({
            "Shiny",
            "IsShiny",
            "Is_Shiny",
            "Variant",
            "UnitVariant",
            "Rarity"
        }) do
            local value = card:GetAttribute(attr)

            if value == true then
                return true
            end

            if type(value) == "string" then
                local v = value:lower()
                if v:find("shiny", 1, true) then
                    return true
                end
            end
        end
    end

    return false
end

local function getValue(name, card)
    local key = normalize(name)
    local shiny = getShiny(card, name)

    key = key:gsub("shiny", "")

    if shiny then
        key = "shiny" .. key
    end

    return VALUES[key]
end

-- =====================================
-- GUI
-- =====================================

local screen = Instance.new("ScreenGui")
screen.Name = "TradingHub"
screen.ResetOnSpawn = false
screen.IgnoreGuiInset = false
screen.Parent = guiParent

local panel = Instance.new("Frame")
panel.Name = "InventoryPanel"
panel.Size = UDim2.new(0, 260, 0, 66)
panel.Position = UDim2.new(0.5, -130, 1, -90)
panel.BackgroundColor3 = Color3.fromRGB(18, 18, 22)
panel.BackgroundTransparency = 0.05
panel.BorderSizePixel = 0
panel.Parent = screen

local panelCorner = Instance.new("UICorner")
panelCorner.CornerRadius = UDim.new(0, 12)
panelCorner.Parent = panel

local panelStroke = Instance.new("UIStroke")
panelStroke.Color = Color3.fromRGB(70, 65, 45)
panelStroke.Thickness = 1
panelStroke.Parent = panel

local title = Instance.new("TextLabel")
title.Size = UDim2.new(1, -16, 0, 20)
title.Position = UDim2.new(0, 8, 0, 5)
title.BackgroundTransparency = 1
title.Text = "TRADING HUB  •  v1.4"
title.TextColor3 = Color3.fromRGB(170, 170, 180)
title.TextSize = 11
title.Font = Enum.Font.GothamBold
title.TextXAlignment = Enum.TextXAlignment.Left
title.Parent = panel

local totalLabel = Instance.new("TextLabel")
totalLabel.Size = UDim2.new(1, -16, 0, 25)
totalLabel.Position = UDim2.new(0, 8, 0, 25)
totalLabel.BackgroundTransparency = 1
totalLabel.Text = "Считаю инвентарь..."
totalLabel.TextColor3 = Color3.fromRGB(255, 215, 90)
totalLabel.TextSize = 17
totalLabel.Font = Enum.Font.GothamBold
totalLabel.TextXAlignment = Enum.TextXAlignment.Left
totalLabel.Parent = panel

local countLabel = Instance.new("TextLabel")
countLabel.Size = UDim2.new(1, -16, 0, 12)
countLabel.Position = UDim2.new(0, 8, 0, 49)
countLabel.BackgroundTransparency = 1
countLabel.Text = "Поиск юнитов..."
countLabel.TextColor3 = Color3.fromRGB(150, 150, 160)
countLabel.TextSize = 10
countLabel.Font = Enum.Font.Gotham
countLabel.TextXAlignment = Enum.TextXAlignment.Left
countLabel.Parent = panel

-- =====================================
-- UNIT PRICE LABEL
-- =====================================

local function addPrice(card)
    if not card:IsA("GuiObject") then
        return
    end

    local name = card:GetAttribute("UnitName")
    if not name then
        return
    end

    local price = getValue(name, card)

    local label = card:FindFirstChild("TradingHubPrice")

    if not label then
        label = Instance.new("TextLabel")
        label.Name = "TradingHubPrice"

        label.AnchorPoint = Vector2.new(0.5, 1)
        label.Position = UDim2.new(0.5, 0, 0.97, 0)
        label.Size = UDim2.new(0.86, 0, 0.25, 0)

        label.BackgroundColor3 = Color3.fromRGB(8, 8, 10)
        label.BackgroundTransparency = 0
        label.BorderSizePixel = 0

        label.Font = Enum.Font.GothamBold
        label.TextSize = 12
        label.TextScaled = true
        label.TextWrapped = false

        label.TextColor3 = Color3.fromRGB(255, 215, 90)
        label.TextStrokeTransparency = 1

        label.ZIndex = card.ZIndex + 10
        label.Parent = card

        local corner = Instance.new("UICorner")
        corner.CornerRadius = UDim.new(0.5, 0)
        corner.Parent = label

        local stroke = Instance.new("UIStroke")
        stroke.Color = Color3.fromRGB(65, 58, 40)
        stroke.Thickness = 1
        stroke.Parent = label
    end

    if price then
        label.Text = formatPrice(price) .. " 💎"
        label.TextColor3 = Color3.fromRGB(255, 215, 90)
    else
        label.Text = "Нет цены"
        label.TextColor3 = Color3.fromRGB(255, 110, 110)
    end
end

-- =====================================
-- INVENTORY SCANNER
-- =====================================

local function isTradeCard(card)
    local current = card

    while current and current ~= player:FindFirstChild("PlayerGui") do
        local name = current.Name:lower()

        if name:find("marketplace")
            or name:find("tradingframe")
            or name:find("trademenu") then
            return true
        end

        current = current.Parent
    end

    return false
end

local function scan()
    local pg = player:FindFirstChild("PlayerGui")
    if not pg then
        return
    end

    local total = 0
    local priced = 0
    local unknown = 0
    local cardsFound = 0

    for _, card in ipairs(pg:GetDescendants()) do
        if card:IsA("GuiObject") then
            local name = card:GetAttribute("UnitName")

            if name then
                cardsFound = cardsFound + 1

                pcall(function()
                    addPrice(card)
                end)

                -- Don't count trade cards in inventory total
                if not isTradeCard(card) then
                    local price = getValue(name, card)

                    if price then
                        total = total + price
                        priced = priced + 1
                    else
                        unknown = unknown + 1
                    end
                end
            end
        end
    end

    totalLabel.Text = "Стоимость: " .. formatPrice(total) .. " 💎"

    countLabel.Text =
        "Найдено: " .. cardsFound ..
        "  •  С ценой: " .. priced ..
        "  •  Без цены: " .. unknown
end

-- =====================================
-- START
-- =====================================

local pg = player:WaitForChild("PlayerGui")

pg.DescendantAdded:Connect(function(obj)
    task.wait(0.25)

    if obj:IsA("GuiObject")
        and obj:GetAttribute("UnitName") then
        pcall(addPrice, obj)
    end
end)

print("TradingHub v1.4 started!")

while task.wait(2) do
    pcall(scan)
end
