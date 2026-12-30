
-- TradingHub v1.6
-- Automatic Game.Guide Values
-- Regular + Shiny | 572 pages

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
if old then old:Destroy() end

-- =====================================
-- DATABASE
-- =====================================

local VALUES = {}
local SHINY_VALUES = {}

local VALUE_URL =
    "https://www.game.guide/toilet-tower-defense-value-list"

local loadedPages = 0
local totalPages = 0
local failedPages = 0
local loadingFinished = false

local function normalize(value)
    return tostring(value or "")
        :lower()
        :gsub("%s+", "")
        :gsub("[^%w]", "")
end

local function parsePrice(value)
    if not value then return nil end

    value = tostring(value)
        :gsub(",", "")
        :gsub("%s+", "")
        :upper()

    local number, suffix =
        value:match("^(%d+%.?%d*)([KMBT]?)$")

    number = tonumber(number)
    if not number then return nil end

    local multipliers = {
        K = 1000,
        M = 1000000,
        B = 1000000000,
        T = 1000000000000
    }

    local result = number * (multipliers[suffix] or 1)

    if result <= 0 then return nil end

    return result
end

local function extractValue(html, label)
    local pos = html:find(label, 1, true)
    if not pos then return nil end

    local part = html:sub(pos, pos + 500)

    local raw = part:match(
        ">([%d][%d,%.]*%s*[KMBTkmbt]?)<"
    )

    return parsePrice(raw)
end

local function getSlug(url)
    local slug = url:match("guide/([^/?#]+)")
    if not slug then return nil end

    slug = slug:gsub(
        "%-value%-toilet%-tower%-defense$", ""
    )

    slug = slug:gsub(
        "%-value%-in%-toilet%-tower%-defense$", ""
    )

    slug = slug:gsub("%-value$", "")

    return slug
end

local function loadValues(statusLabel)
    statusLabel.Text = "Получение списка юнитов..."

    local success, indexHTML = pcall(function()
        return game:HttpGet(VALUE_URL)
    end)

    if not success or type(indexHTML) ~= "string" then
        statusLabel.Text = "Ошибка загрузки списка"
        return false
    end

    local urls = {}
    local seen = {}

    for href in indexHTML:gmatch('href="([^"]+)"') do
        local slug =
            href:match("^https?://www%.game%.guide/([^/?#]+)")
            or href:match("^/([^/?#]+)")

        if slug
            and slug:find("value", 1, true)
            and not slug:find("value-list", 1, true) then

            local url = "https://www.game.guide/" .. slug

            if not seen[url] then
                seen[url] = true
                table.insert(urls, url)
            end
        end
    end

    totalPages = #urls

    if totalPages == 0 then
        statusLabel.Text = "Список юнитов пуст"
        return false
    end

    print("[TradingHub] Найдено страниц:", totalPages)

    local loaded = 0

    for i, url in ipairs(urls) do
        local slug = getSlug(url)

        if slug then
            local key = normalize(
                slug:gsub("%-", " ")
            )

            local ok, page = pcall(function()
                return game:HttpGet(url)
            end)

            if ok and type(page) == "string" then
                local regular =
                    extractValue(page, "Current Value")

                local shiny =
                    extractValue(page, "Shiny Value")

                if regular then
                    VALUES[key] = regular
                    loaded += 1
                end

                if shiny then
                    SHINY_VALUES[key] = shiny
                end
            else
                failedPages += 1
            end
        end

        loadedPages = i

        statusLabel.Text =
            "Загрузка: " .. i .. "/" .. totalPages ..
            "  •  Цен: " .. loaded

        if i % 25 == 0 then
            print(
                "[TradingHub] Прогресс:",
                i .. "/" .. totalPages,
                "Цен:",
                loaded
            )
        end

        -- Small pause to avoid flooding the website
        task.wait(0.25)
    end

    loadingFinished = true

    statusLabel.Text =
        "LIVE • Цен: " .. loaded ..
        " • Ошибок: " .. failedPages

    print("[TradingHub] Загрузка завершена")
    print("[TradingHub] Regular:", loaded)
    print("[TradingHub] Shiny:", (function()
        local count = 0
        for _ in pairs(SHINY_VALUES) do
            count += 1
        end
        return count
    end)())

    return loaded > 0
end

-- =====================================
-- PRICE FORMAT
-- =====================================

local function formatPrice(n)
    n = tonumber(n) or 0

    if n < 1000 then
        return tostring(math.floor(n))
    end

    local function compact(value, suffix)
        local rounded =
            math.floor(value * 100 + 0.5) / 100

        local result = string.format("%.2f", rounded)
        result = result:gsub("0+$", ""):gsub("%.$", "")

        return result:gsub("%.", ",") .. suffix
    end

    if n < 1000000 then
        return compact(n / 1000, "к")
    elseif n < 1000000000 then
        return compact(n / 1000000, "м")
    elseif n < 1000000000000 then
        return compact(n / 1000000000, "млрд")
    else
        return compact(n / 1000000000000, "трлн")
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
title.Text = "TRADING HUB  •  v1.6"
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
countLabel.Text = "Подключение..."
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
                found += 1

                pcall(function()
                    addPrice(card)
                end)

                if not isTradeCard(card, pg) then
                    local price = getValue(name, card)

                    if price then
                        total += price
                        priced += 1
                    else
                        unknown += 1
                    end
                end
            end
        end
    end

    totalLabel.Text =
        "Стоимость: " .. formatPrice(total) .. " 💎"

    if loadingFinished then
        countLabel.Text =
            "Найдено: " .. found ..
            " • С ценой: " .. priced ..
            " • Без цены: " .. unknown
    end
end

-- =====================================
-- START
-- =====================================

local pg = player:WaitForChild("PlayerGui")

print("[TradingHub] Запуск v1.6")

-- Start loading in background
task.spawn(function()
    loadValues(countLabel)
    scan()
end)

pg.DescendantAdded:Connect(function(obj)
    task.wait(0.25)

    if obj:IsA("GuiObject") then
        pcall(addPrice, obj)
    end
end)

-- Update inventory
while task.wait(2) do
    pcall(scan)
end
