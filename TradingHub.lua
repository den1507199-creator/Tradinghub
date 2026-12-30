
-- TradingHub v1.5
-- Automatic price database + compact UI

local Players = game:GetService("Players")
local player = Players.LocalPlayer

local guiParent = game:GetService("CoreGui")

pcall(function()
    if gethui then
        guiParent = gethui()
    end
end)

-- Remove old version
local old = guiParent:FindFirstChild("TradingHub")
if old then old:Destroy() end

-- =====================================
-- DATABASE
-- =====================================

local VALUES = {}
local SHINY_VALUES = {}

local VALUE_URL =
    "https://www.game.guide/toilet-tower-defense-value-list"

local function normalize(value)
    return tostring(value or "")
        :lower()
        :gsub("%s+", "")
        :gsub("[^%w]", "")
end

local function cleanHTML(value)
    value = value:gsub("<[^>]+>", "")
    value = value:gsub("&amp;", "&")
    value = value:gsub("&#39;", "'")
    value = value:gsub("&quot;", '"')
    value = value:gsub("&nbsp;", " ")
    return value
end

local function loadValues()
    local success, html = pcall(function()
        return game:HttpGet(VALUE_URL)
    end)

    if not success or type(html) ~= "string" then
        warn("[TradingHub] Не удалось загрузить Game.Guide")
        return false
    end

    local startPos = html:find("Complete value list", 1, true)

    if not startPos then
        warn("[TradingHub] Таблица цен не найдена")
        return false
    end

    local section = html:sub(startPos)
    local loaded = 0

    -- This parser is a best-effort attempt:
    -- the site's HTML structure may change.
    for name, price in section:gmatch(
        '<a[^>]*>(.-)</a>%s*([%d,]+)'
    ) do
        name = cleanHTML(name)
        name = name:gsub("^%s+", ""):gsub("%s+$", "")

        price = tonumber(price:gsub(",", ""))

        if name ~= "" and price then
            local key = normalize(name)
            VALUES[key] = price
            loaded = loaded + 1
        end
    end

    print("[TradingHub] Загружено цен:", loaded)

    return loaded > 0
end

-- =====================================
-- FORMAT PRICE
-- =====================================

local function formatPrice(n)
    n = tonumber(n) or 0

    if n < 1000 then
        return tostring(math.floor(n))
    end

    local function compact(value, suffix)
        local rounded = math.floor(value * 100 + 0.5) / 100
        local result = string.format("%.2f", rounded)
        result = result:gsub("0+$", ""):gsub("%.$", "")
        return result:gsub("%.", ",") .. suffix
    end

    if n < 1000000 then
        return compact(n / 1000, "к")
    elseif n < 1000000000 then
        return compact(n / 1000000, "м")
    else
        return compact(n / 1000000000, "млрд")
    end
end

-- =====================================
-- SHINY DETECTION
-- =====================================

local function getShiny(card, name)
    local key = normalize(name)

    if key:find("shiny", 1, true) then
        return true
    end

    for _, attr in ipairs({
        "Shiny",
        "IsShiny",
        "Is_Shiny",
        "Variant",
        "UnitVariant"
    }) do
        local value = card:GetAttribute(attr)

        if value == true then
            return true
        end

        if type(value) == "string"
            and value:lower():find("shiny", 1, true) then
            return true
        end
    end

    return false
end

local function getValue(name, card)
    local key = normalize(name)
    local shiny = getShiny(card, name)

    key = key:gsub("shiny", "")

    if shiny then
        return SHINY_VALUES[key]
    end

    return VALUES[key]
end

-- =====================================
-- GUI
-- =====================================

local screen = Instance.new("ScreenGui")
screen.Name = "TradingHub"
screen.ResetOnSpawn = false
screen.Parent = guiParent

local panel = Instance.new("Frame")
panel.Name = "InventoryPanel"
panel.Size = UDim2.new(0, 255, 0, 62)
panel.Position = UDim2.new(0.5, -127, 1, -85)
panel.BackgroundColor3 = Color3.fromRGB(17, 17, 21)
panel.BorderSizePixel = 0
panel.Parent = screen

local panelCorner = Instance.new("UICorner")
panelCorner.CornerRadius = UDim.new(0, 11)
panelCorner.Parent = panel

local panelStroke = Instance.new("UIStroke")
panelStroke.Color = Color3.fromRGB(75, 65, 43)
panelStroke.Thickness = 1
panelStroke.Parent = panel

local title = Instance.new("TextLabel")
title.Size = UDim2.new(1, -16, 0, 17)
title.Position = UDim2.new(0, 8, 0, 4)
title.BackgroundTransparency = 1
title.Text = "TRADING HUB  •  v1.5"
title.TextColor3 = Color3.fromRGB(155, 155, 165)
title.Font = Enum.Font.GothamBold
title.TextSize = 10
title.TextXAlignment = Enum.TextXAlignment.Left
title.Parent = panel

local totalLabel = Instance.new("TextLabel")
totalLabel.Size = UDim2.new(1, -16, 0, 23)
totalLabel.Position = UDim2.new(0, 8, 0, 21)
totalLabel.BackgroundTransparency = 1
totalLabel.Text = "Загрузка..."
totalLabel.TextColor3 = Color3.fromRGB(255, 215, 85)
totalLabel.Font = Enum.Font.GothamBold
totalLabel.TextSize = 17
totalLabel.TextXAlignment = Enum.TextXAlignment.Left
totalLabel.Parent = panel

local countLabel = Instance.new("TextLabel")
countLabel.Size = UDim2.new(1, -16, 0, 12)
countLabel.Position = UDim2.new(0, 8, 0, 45)
countLabel.BackgroundTransparency = 1
countLabel.Text = "Поиск юнитов..."
countLabel.TextColor3 = Color3.fromRGB(145, 145, 155)
countLabel.Font = Enum.Font.Gotham
countLabel.TextSize = 9
countLabel.TextXAlignment = Enum.TextXAlignment.Left
countLabel.Parent = panel

-- =====================================
-- CARD PRICE LABEL
-- =====================================

local function addPrice(card)
    if not card:IsA("GuiObject") then return end

    local name = card:GetAttribute("UnitName")
    if not name then return end

    local price = getValue(name, card)

    local label = card:FindFirstChild("TradingHubPrice")

    if not label then
        label = Instance.new("TextLabel")
        label.Name = "TradingHubPrice"
        label.AnchorPoint = Vector2.new(0.5, 1)
        label.Position = UDim2.new(0.5, 0, 0.97, 0)
        label.Size = UDim2.new(0.84, 0, 0.22, 0)
        label.BackgroundColor3 = Color3.fromRGB(10, 10, 12)
        label.BackgroundTransparency = 0.08
        label.BorderSizePixel = 0
        label.Font = Enum.Font.GothamBold
        label.TextSize = 11
        label.TextScaled = true
        label.TextWrapped = false
        label.ZIndex = card.ZIndex + 10
        label.Parent = card

        local corner = Instance.new("UICorner")
        corner.CornerRadius = UDim.new(0, 5)
        corner.Parent = label

        local stroke = Instance.new("UIStroke")
        stroke.Color = Color3.fromRGB(65, 58, 40)
        stroke.Thickness = 1
        stroke.Parent = label
    end

    if price then
        label.Text = formatPrice(price) .. " 💎"
        label.TextColor3 = Color3.fromRGB(255, 215, 85)
    else
        label.Text = "Нет цены"
        label.TextColor3 = Color3.fromRGB(255, 100, 100)
    end
end

-- =====================================
-- INVENTORY SCANNER
-- =====================================

local function isTradeCard(card, pg)
    local current = card

    while current and current ~= pg do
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
    if not pg then return end

    local total = 0
    local priced = 0
    local unknown = 0
    local found = 0

    for _, card in ipairs(pg:GetDescendants()) do
        if card:IsA("GuiObject") then
            local name = card:GetAttribute("UnitName")

            if name then
                found = found + 1

                pcall(function()
                    addPrice(card)
                end)

                if not isTradeCard(card, pg) then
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

    totalLabel.Text =
        "Стоимость: " .. formatPrice(total) .. " 💎"

    countLabel.Text =
        "Найдено: " .. found ..
        "  •  С ценой: " .. priced ..
        "  •  Без цены: " .. unknown
end

-- =====================================
-- START
-- =====================================

local pg = player:WaitForChild("PlayerGui")

print("[TradingHub] Запуск v1.5")

loadValues()

pg.DescendantAdded:Connect(function(obj)
    task.wait(0.25)

    if obj:IsA("GuiObject") then
        pcall(addPrice, obj)
    end
end)

while task.wait(2) do
    pcall(scan)
end
