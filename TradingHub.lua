
-- TradingHub v1.3
-- Compact prices + inventory total

local Players = game:GetService("Players")
local player = Players.LocalPlayer

local guiParent = game:GetService("CoreGui")
pcall(function()
    if gethui then guiParent = gethui() end
end)

local old = guiParent:FindFirstChild("TradingHub")
if old then old:Destroy() end

local VALUES = {
    forcefieldspeakerman = 30000,
    shinyforcefieldspeakerman = 95000,
    trapman = 1250,
    upgradedtitancameraman = 2000,
}

local function normalize(s)
    return tostring(s or ""):lower()
        :gsub("%s+", "")
        :gsub("[_%-]", "")
end

local function formatPrice(n)
    if n >= 1000000000 then
        return string.format("%.2fмлрд", n / 1000000000)
            :gsub("%.?0+$", ""):gsub("%.", ",")
    elseif n >= 1000000 then
        return string.format("%.2fм", n / 1000000)
            :gsub("%.?0+$", ""):gsub("%.", ",")
    elseif n >= 1000 then
        return string.format("%.2fк", n / 1000)
            :gsub("%.?0+$", ""):gsub("%.", ",")
    end
    return tostring(n)
end

local function getValue(name, card)
    local key = normalize(name)
    local shiny = key:find("shiny", 1, true) ~= nil

    if card then
        for _, attr in ipairs({"Shiny", "IsShiny", "Variant"}) do
            local value = card:GetAttribute(attr)
            if value == true or
                (type(value) == "string" and
                value:lower():find("shiny")) then
                shiny = true
            end
        end
    end

    key = key:gsub("shiny", "")
    if shiny then key = "shiny" .. key end

    return VALUES[key]
end

local function makeLabel(card, name, text, color)
    local label = card:FindFirstChild(name)

    if not label then
        label = Instance.new("TextLabel")
        label.Name = name
        label.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
        label.BackgroundTransparency = 0
        label.BorderSizePixel = 0
        label.TextColor3 = color
        label.Font = Enum.Font.GothamBold
        label.TextScaled = true
        label.TextWrapped = false
        label.ZIndex = card.ZIndex + 10
        label.Parent = card

        local corner = Instance.new("UICorner")
        corner.CornerRadius = UDim.new(1, 0)
        corner.Parent = label
    end

    return label
end

-- Общая панель стоимости
local totalGui = Instance.new("ScreenGui")
totalGui.Name = "TradingHub"
totalGui.ResetOnSpawn = false

pcall(function()
    totalGui.Parent = guiParent
end)

local totalLabel = Instance.new("TextLabel")
totalLabel.Name = "InventoryTotal"
totalLabel.Size = UDim2.new(0, 230, 0, 38)
totalLabel.Position = UDim2.new(0.5, -115, 1, -65)
totalLabel.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
totalLabel.BackgroundTransparency = 0.1
totalLabel.TextColor3 = Color3.fromRGB(255, 220, 70)
totalLabel.Text = "Инвентарь: считаю..."
totalLabel.Font = Enum.Font.GothamBold
totalLabel.TextScaled = true
totalLabel.Parent = totalGui

local corner = Instance.new("UICorner")
corner.CornerRadius = UDim.new(0, 10)
corner.Parent = totalLabel

local function scan()
    local pg = player:FindFirstChild("PlayerGui")
    if not pg then return end

    local total = 0
    local priced = 0
    local unknown = 0
    local seen = {}

    for _, card in ipairs(pg:GetDescendants()) do
        if card:IsA("GuiObject") then
            local name = card:GetAttribute("UnitName")

            if name then
                local price = getValue(name, card)

                local label = makeLabel(
                    card,
                    "TradingHubPrice",
                    "",
                    Color3.fromRGB(255, 220, 70)
                )

                label.Size = UDim2.new(0.82, 0, 0.24, 0)
                label.Position = UDim2.new(0.09, 0, 0.73, 0)

                if price then
                    label.Text = formatPrice(price) .. " 💎"

                    -- Считаем только карточки обычного инвентаря,
                    -- а не повторяющиеся карточки трейда.
                    if not seen[card] then
                        seen[card] = true
                        total = total + price
                        priced = priced + 1
                    end
                else
                    label.Text = "Нет цены"
                    label.TextColor3 = Color3.fromRGB(255, 100, 100)
                    unknown = unknown + 1
                end
            end
        end
    end

    totalLabel.Text = "Инвентарь: " ..
        formatPrice(total) .. " 💎 (" ..
        priced .. " с ценой, " .. unknown .. " без цены)"
end

print("TradingHub v1.3 запущен!")

while task.wait(2) do
    pcall(scan)
end
