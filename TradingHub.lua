-- TradingHub v1.9
-- RarityGradient detection + independent filters + event-driven card updates

local VERSION = "1.9"
local Players = game:GetService("Players")
local HttpService = game:GetService("HttpService")
local player = Players.LocalPlayer

local guiParent = game:GetService("CoreGui")
pcall(function()
    if gethui then guiParent = gethui() end
end)

local old = guiParent:FindFirstChild("TradingHub")
if old then old:Destroy() end

local VALUE_URL = "https://www.game.guide/toilet-tower-defense-value-list"
local CACHE_FILE = "TradingHub_cache.json"
local CACHE_TIME = 6 * 60 * 60
local WORKERS = 5
local FALLBACK_SCAN_INTERVAL = 12

local VALUES, SHINY_VALUES = {}, {}
local loading, loadedCount, totalPages = false, 0, 0
local dbReady, lastError = false, nil

local FILTERS = {
    Regular = true, Shiny = true,
    Common = true, Uncommon = true, Rare = true, Epic = true,
    Legendary = true, Mythic = true, Exclusive = true,
    Godly = true, Ultimate = true, Celestial = true
}

local RARITY_ORDER = {
    "Common", "Uncommon", "Rare", "Epic", "Legendary",
    "Mythic", "Exclusive", "Godly", "Ultimate", "Celestial"
}

local RARITY_COLORS = {
    Common = {{227,227,227}, {177,177,177}},
    Uncommon = {{0,255,0}, {0,177,0}},
    Rare = {{0,217,255}, {0,147,177}},
    Epic = {{217,0,255}, {147,0,177}},
    Legendary = {{255,255,0}, {177,157,0}},
    Mythic = {{255,0,0}, {177,0,0}},
    Exclusive = {{217,147,255}, {217,77,255}},
    Godly = {{0,0,150}, {0,0,255}},
    Ultimate = {{255,0,0}, {255,0,255}, {0,0,255}, {0,255,255}, {0,255,0}},
    Celestial = {{255,0,4}, {255,217,0}}
}

local function normalize(s)
    return tostring(s or ""):lower():gsub("%s+", ""):gsub("[^%w]", "")
end

local function parsePrice(s)
    if not s then return nil end
    s = tostring(s):upper():gsub(",", ""):gsub("%s+", "")
    if s == "" or s == "N/A" or s == "NA" then return nil end
    local number = tonumber(s:match("[%d%.]+"))
    if not number then return nil end
    local suffix = s:match("[KMBT]$")
    local mult = ({K=1e3, M=1e6, B=1e9, T=1e12})[suffix] or 1
    return math.floor(number * mult)
end

local function formatPrice(n)
    n = tonumber(n)
    if not n then return "N/A" end
    for _, unit in ipairs({{1e12,"T"},{1e9,"B"},{1e6,"M"},{1e3,"K"}}) do
        if n >= unit[1] then
            return (string.format("%.2f", n / unit[1]):gsub("0+$", ""):gsub("%.$", "")) .. unit[2]
        end
    end
    return tostring(math.floor(n))
end

local function httpGet(url)
    local ok, result = pcall(function() return game:HttpGet(url) end)
    if ok and type(result) == "string" and #result > 0 then return result end
    return nil
end

local function saveCache()
    if not writefile then return end
    pcall(function()
        writefile(CACHE_FILE, HttpService:JSONEncode({
            savedAt=os.time(),
            values=VALUES,
            shiny=SHINY_VALUES
        }))
    end)
end

local function loadCache()
    if not isfile or not readfile then return false end
    local ok, result = pcall(function()
        if not isfile(CACHE_FILE) then return nil end
        return HttpService:JSONDecode(readfile(CACHE_FILE))
    end)

    if not ok or type(result) ~= "table"
        or type(result.values) ~= "table"
        or type(result.shiny) ~= "table" then
        return false
    end

    VALUES, SHINY_VALUES = result.values, result.shiny
    dbReady = next(VALUES) ~= nil

    local age = os.time() - (tonumber(result.savedAt) or 0)
    return dbReady and age >= 0 and age < CACHE_TIME
end

local function extractValue(html, label)
    local pos = html:find(label, 1, true)
    if not pos then return nil end

    local part = html:sub(pos, pos + 1100)
    local raw = part:match(">([%d][%d,%.]*%s*[KMBTkmbt]?)<")

    if not raw then
        raw = part:match(">(N/A)<")
    end

    return parsePrice(raw)
end

local function getSlug(url)
    url = url:gsub("^https?://www%.game%.guide/", "")
    url = url:gsub("^https?://game%.guide/", "")
    url = url:gsub("%?.*$", "")
    url = url:gsub("/$", "")
    url = url:gsub("%-value%-in%-toilet%-tower%-defense$", "")
    url = url:gsub("%-value%-toilet%-tower%-defense$", "")
    url = url:gsub("%-value$", "")
    return normalize(url)
end

local function getPages()
    local html = httpGet(VALUE_URL)
    if not html then return {} end

    local pages, seen = {}, {}

    for href in html:gmatch('href=["\']([^"\']+)["\']') do
        if href:find("value%-toilet%-tower%-defense")
            and not href:find("value%-list") then

            if href:sub(1,1) == "/" then
                href = "https://www.game.guide" .. href
            end

            local slug = getSlug(href)

            if slug ~= "" and not seen[slug] then
                seen[slug] = true
                table.insert(pages, {
                    url=href,
                    key=slug
                })
            end
        end
    end

    return pages
end

local function downloadPage(page)
    local html = httpGet(page.url)
    if not html then return false end

    local regular = extractValue(html, "Current Value")
    local shiny = extractValue(html, "Shiny Value")

    if regular then VALUES[page.key] = regular end
    if shiny then SHINY_VALUES[page.key] = shiny end

    return regular ~= nil or shiny ~= nil
end

local function refreshDatabase()
    if loading then return end

    loading, lastError = true, nil

    task.spawn(function()
        local ok, err = pcall(function()
            local pages = getPages()

            if #pages == 0 then
                error("Не удалось получить список страниц")
            end

            totalPages, loadedCount = #pages, 0

            local nextIndex, completed = 0, 0

            local function worker()
                while true do
                    nextIndex += 1
                    local page = pages[nextIndex]

                    if not page then break end

                    pcall(downloadPage, page)

                    completed += 1
                    loadedCount = completed

                    task.wait(0.12)
                end
            end

            for _ = 1, WORKERS do
                task.spawn(worker)
            end

            while completed < #pages do
                task.wait(0.25)
            end

            if next(VALUES) == nil then
                error("Не удалось загрузить цены")
            end

            dbReady = true
            saveCache()
        end)

        if not ok then
            lastError = tostring(err)
            warn("[TradingHub] Ошибка обновления: " .. lastError)
        end

        loading = false
    end)
end

local function getShiny(card, name)
    if normalize(name):find("shiny", 1, true) then
        return true
    end

    for _, attr in ipairs({
        "Shiny", "IsShiny", "Is_Shiny",
        "Variant", "UnitVariant"
    }) do
        local value = card:GetAttribute(attr)

        if value == true then return true end

        if type(value) == "string"
            and value:lower():find("shiny", 1, true) then
            return true
        end
    end

    for _, obj in ipairs(card:GetDescendants()) do
        if (obj:IsA("TextLabel") or obj:IsA("TextButton"))
            and obj.Text:lower():find("shiny", 1, true) then
            return true
        end
    end

    return false
end

local function colorMatches(color, rgb)
    local r = math.floor(color.R * 255 + 0.5)
    local g = math.floor(color.G * 255 + 0.5)
    local b = math.floor(color.B * 255 + 0.5)

    return math.abs(r-rgb[1]) <= 2
        and math.abs(g-rgb[2]) <= 2
        and math.abs(b-rgb[3]) <= 2
end

local function getRarity(card)
    local gradient = card:FindFirstChild("RarityGradient", true)

    if not gradient or not gradient:IsA("UIGradient") then
        return "Unknown"
    end

    local points = gradient.Color.Keypoints

    for rarity, expected in pairs(RARITY_COLORS) do
        if #points == #expected then
            local match = true

            for i, rgb in ipairs(expected) do
                if not colorMatches(points[i].Value, rgb) then
                    match = false
                    break
                end
            end

            if match then return rarity end
        end
    end

    return "Unknown"
end

local function getUnitKey(name)
    return normalize(name):gsub("shiny", "")
end

local function getValue(name, card)
    local key = getUnitKey(name)

    if getShiny(card, name) then
        return SHINY_VALUES[key]
    end

    return VALUES[key]
end

local function isPriceVisible(card, name)
    local shiny = getShiny(card, name)
    local rarity = getRarity(card)

    if shiny then
        return FILTERS.Shiny and FILTERS[rarity] == true
    end

    return FILTERS.Regular and FILTERS[rarity] == true
end

local screen = Instance.new("ScreenGui")
screen.Name = "TradingHub"
screen.ResetOnSpawn = false
screen.Parent = guiParent

local function corner(obj, radius)
    local c = Instance.new("UICorner")
    c.CornerRadius = UDim.new(0, radius)
    c.Parent = obj
end

local function stroke(obj, color)
    local s = Instance.new("UIStroke")
    s.Color = color
    s.Thickness = 1
    s.Transparency = 0.25
    s.Parent = obj
end

local panel = Instance.new("Frame")
panel.Name = "InventoryPanel"
panel.Size = UDim2.new(0, 245, 0, 66)
panel.Position = UDim2.new(0.5, -122, 1, -88)
panel.BackgroundColor3 = Color3.fromRGB(19,20,26)
panel.BorderSizePixel = 0
panel.Visible = false
panel.Parent = screen
corner(panel, 12)
stroke(panel, Color3.fromRGB(75,75,95))

local title = Instance.new("TextLabel")
title.Size = UDim2.new(1,-16,0,17)
title.Position = UDim2.new(0,9,0,5)
title.BackgroundTransparency = 1
title.Text = "TRADING HUB  •  v" .. VERSION
title.TextColor3 = Color3.fromRGB(170,175,190)
title.Font = Enum.Font.GothamBold
title.TextSize = 10
title.TextXAlignment = Enum.TextXAlignment.Left
title.Parent = panel

local totalLabel = Instance.new("TextLabel")
totalLabel.Size = UDim2.new(1,-16,0,22)
totalLabel.Position = UDim2.new(0,9,0,23)
totalLabel.BackgroundTransparency = 1
totalLabel.Text = "Подготовка базы..."
totalLabel.TextColor3 = Color3.fromRGB(245,210,110)
totalLabel.Font = Enum.Font.GothamBold
totalLabel.TextSize = 16
totalLabel.TextXAlignment = Enum.TextXAlignment.Left
totalLabel.Parent = panel

local countLabel = Instance.new("TextLabel")
countLabel.Size = UDim2.new(1,-16,0,13)
countLabel.Position = UDim2.new(0,9,0,47)
countLabel.BackgroundTransparency = 1
countLabel.Text = "Ожидание..."
countLabel.TextColor3 = Color3.fromRGB(145,150,165)
countLabel.Font = Enum.Font.Gotham
countLabel.TextSize = 9
countLabel.TextXAlignment = Enum.TextXAlignment.Left
countLabel.Parent = panel

local settingsButton = Instance.new("TextButton")
settingsButton.Name = "SettingsButton"
settingsButton.Size = UDim2.new(0,38,0,38)
settingsButton.Position = UDim2.new(1,-50,0,110)
settingsButton.BackgroundColor3 = Color3.fromRGB(24,25,32)
settingsButton.Text = "⚙"
settingsButton.TextColor3 = Color3.fromRGB(230,230,240)
settingsButton.TextSize = 21
settingsButton.Font = Enum.Font.GothamBold
settingsButton.Parent = screen
corner(settingsButton, 12)
stroke(settingsButton, Color3.fromRGB(80,80,100))

local settings = Instance.new("Frame")
settings.Name = "Filters"
settings.Size = UDim2.new(0,225,0,340)
settings.Position = UDim2.new(1,-235,0,155)
settings.BackgroundColor3 = Color3.fromRGB(19,20,26)
settings.BorderSizePixel = 0
settings.Visible = false
settings.Parent = screen
corner(settings, 13)
stroke(settings, Color3.fromRGB(75,75,95))

local settingsTitle = Instance.new("TextLabel")
settingsTitle.Size = UDim2.new(1,-20,0,30)
settingsTitle.Position = UDim2.new(0,10,0,7)
settingsTitle.BackgroundTransparency = 1
settingsTitle.Text = "НАСТРОЙКИ ЦЕН"
settingsTitle.TextColor3 = Color3.fromRGB(235,235,245)
settingsTitle.Font = Enum.Font.GothamBold
settingsTitle.TextSize = 12
settingsTitle.TextXAlignment = Enum.TextXAlignment.Left
settingsTitle.Parent = settings

local filterScroll = Instance.new("ScrollingFrame")
filterScroll.Size = UDim2.new(1,-12,1,-45)
filterScroll.Position = UDim2.new(0,6,0,39)
filterScroll.BackgroundTransparency = 1
filterScroll.BorderSizePixel = 0
filterScroll.ScrollBarThickness = 3
filterScroll.CanvasSize = UDim2.new(0,0,0,0)
filterScroll.Parent = settings

local updateTrackedPrices

local filterNames = {"Regular", "Shiny"}

for _, rarity in ipairs(RARITY_ORDER) do
    table.insert(filterNames, rarity)
end

local filterButtons = {}

local function updateFilterButton(name)
    local button = filterButtons[name]
    if not button then return end

    button.Text = (FILTERS[name] and "●  " or "○  ") .. name
    button.TextColor3 = FILTERS[name]
        and Color3.fromRGB(125,220,165)
        or Color3.fromRGB(145,150,165)
end

for i, name in ipairs(filterNames) do
    local button = Instance.new("TextButton")
    button.Size = UDim2.new(1,-8,0,26)
    button.Position = UDim2.new(0,4,0,(i-1)*29)
    button.BackgroundColor3 = Color3.fromRGB(29,30,38)
    button.BorderSizePixel = 0
    button.Font = Enum.Font.GothamMedium
    button.TextSize = 11
    button.TextXAlignment = Enum.TextXAlignment.Left
    button.Parent = filterScroll

    corner(button, 7)

    filterButtons[name] = button
    updateFilterButton(name)

    button.MouseButton1Click:Connect(function()
        FILTERS[name] = not FILTERS[name]
        updateFilterButton(name)
    end)
end

filterScroll.CanvasSize = UDim2.new(0,0,0,#filterNames*29)

settingsButton.MouseButton1Click:Connect(function()
    settings.Visible = not settings.Visible
end)

local trackedCards = setmetatable({}, {__mode="k"})

local function addPrice(card)
    if not card:IsA("GuiObject") then return end

    local name = card:GetAttribute("UnitName")
    if not name then return end

    trackedCards[card] = true

    local label = card:FindFirstChild("TradingHubPrice")

    if not label then
        label = Instance.new("TextLabel")
        label.Name = "TradingHubPrice"
        label.Parent = card
        corner(label, 5)
        stroke(label, Color3.fromRGB(75,75,90))
    end

    label.AnchorPoint = Vector2.new(1,0)
    label.Position = UDim2.new(1,-3,0,3)
    label.Size = UDim2.new(0,58,0,15)
    label.BackgroundColor3 = Color3.fromRGB(14,15,20)
    label.BackgroundTransparency = 0.12
    label.BorderSizePixel = 0
    label.Font = Enum.Font.GothamBold
    label.TextSize = 9
    label.TextScaled = true
    label.TextWrapped = false
    label.ZIndex = card.ZIndex + 10
    label.Visible = isPriceVisible(card, name)

    if not label.Visible then return end

    local price = getValue(name, card)

    if price then
        label.Text = formatPrice(price) .. " 💎"
        label.TextColor3 = getShiny(card, name)
            and Color3.fromRGB(205,155,255)
            or Color3.fromRGB(235,220,175)
    else
        label.Text = "Нет цены"
        label.TextColor3 = Color3.fromRGB(180,180,190)
    end
end

local function isTradeCard(card, pg)
    local current = card

    while current and current ~= pg do
        local n = current.Name:lower()

        if n:find("marketplace")
            or n:find("tradingframe")
            or n:find("trademenu") then
            return true
        end

        current = current.Parent
    end

    return false
end

local function isInventoryOpen(pg)
    local container = pg:FindFirstChild("YourUnits", true)

    if container and container:IsA("GuiObject") then
        return container.Visible
    end

    for _, obj in ipairs(pg:GetDescendants()) do
        if obj:IsA("GuiObject") then
            local n = obj.Name:lower()

            if (n:find("inventory") or n:find("yourunits"))
                and obj.Visible then
                return true
            end
        end
    end

    return false
end

updateTrackedPrices = function()
    for card in pairs(trackedCards) do
        if card and card.Parent then
            pcall(addPrice, card)
        else
            trackedCards[card] = nil
        end
    end
end

local function scan()
    local pg = player:FindFirstChild("PlayerGui")
    if not pg then return end

    local total, priced, unknown, found = 0,0,0,0

    for _, card in ipairs(pg:GetDescendants()) do
        if card:IsA("GuiObject") then
            local name = card:GetAttribute("UnitName")

            if name then
                found += 1
                pcall(addPrice, card)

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

    panel.Visible = isInventoryOpen(pg)

    if dbReady then
        totalLabel.Text = "Стоимость: " .. formatPrice(total)
        countLabel.Text = "Юнитов: " .. found
            .. "  •  С ценой: " .. priced
            .. "  •  Без цены: " .. unknown
    elseif loading then
        totalLabel.Text = "Загрузка базы..."
        countLabel.Text = loadedCount .. " / " .. totalPages .. " страниц"
    elseif lastError then
        totalLabel.Text = "Ошибка загрузки"
        countLabel.Text = "Проверь подключение"
    else
        totalLabel.Text = "База недоступна"
        countLabel.Text = "Ожидание базы"
    end
end

print("[TradingHub] Запуск v" .. VERSION)

local cacheFresh = loadCache()

if cacheFresh then
    print("[TradingHub] Используется свежий кэш")
else
    print("[TradingHub] Кэш отсутствует или устарел; обновление в фоне")
    task.spawn(refreshDatabase)
end

local pg = player:WaitForChild("PlayerGui")

pg.DescendantAdded:Connect(function(obj)
    if obj:IsA("GuiObject") then
        task.delay(0.15, function()
            if obj.Parent then
                pcall(addPrice, obj)
            end
        end)
    end
end)

for _, button in pairs(filterButtons) do
    button.MouseButton1Click:Connect(function()
        task.defer(updateTrackedPrices)
    end)
end

task.spawn(function()
    while task.wait(FALLBACK_SCAN_INTERVAL) do
        pcall(scan)
    end
end)

task.defer(function()
    pcall(scan)
end)

print("[TradingHub] Интерфейс v" .. VERSION .. " запущен")
