
-- TradingHub v1.7
-- Fast cache + parallel loading + rarity filters

local Players = game:GetService("Players")
local HttpService = game:GetService("HttpService")
local player = Players.LocalPlayer

local guiParent = game:GetService("CoreGui")
pcall(function()
    if gethui then guiParent = gethui() end
end)

local old = guiParent:FindFirstChild("TradingHub")
if old then old:Destroy() end

-- =========================================
-- SETTINGS
-- =========================================

local VALUE_URL = "https://www.game.guide/toilet-tower-defense-value-list"
local CACHE_FILE = "TradingHub_cache.json"
local CACHE_TIME = 6 * 60 * 60
local WORKERS = 6

local VALUES = {}
local SHINY_VALUES = {}
local loading = false
local loadedCount = 0
local totalPages = 0
local dbReady = false

local FILTERS = {
    Regular = true,
    Shiny = true,
    Mythic = true,
    Legendary = true,
    Exclusive = true,
    Godly = true,
    Secret = true,
    Other = true
}

-- =========================================
-- HELPERS
-- =========================================

local function normalize(s)
    return tostring(s or "")
        :lower()
        :gsub("%s+", "")
        :gsub("[^%w]", "")
end

local function parsePrice(s)
    if not s then return nil end

    s = tostring(s):upper()
        :gsub(",", "")
        :gsub("%s+", "")

    if s == "" or s == "N/A" or s == "NA" then
        return nil
    end

    local number = tonumber(s:match("[%d%.]+"))
    if not number then return nil end

    local suffix = s:match("[KMBT]$")

    local multiplier = 1
    if suffix == "K" then multiplier = 1000 end
    if suffix == "M" then multiplier = 1000000 end
    if suffix == "B" then multiplier = 1000000000 end
    if suffix == "T" then multiplier = 1000000000000 end

    return math.floor(number * multiplier)
end

local function formatPrice(n)
    n = tonumber(n)
    if not n then return "N/A" end

    local units = {
        {1000000000000, "T"},
        {1000000000, "B"},
        {1000000, "M"},
        {1000, "K"}
    }

    for _, unit in ipairs(units) do
        if n >= unit[1] then
            local value = n / unit[1]
            return string.format("%.2f", value)
                :gsub("0+$", "")
                :gsub("%.$", "") .. unit[2]
        end
    end

    return tostring(math.floor(n))
end

local function cleanHTML(s)
    s = tostring(s or "")
    s = s:gsub("<[^>]+>", "")
    s = s:gsub("&amp;", "&")
    s = s:gsub("&#39;", "'")
    s = s:gsub("&quot;", '"')
    s = s:gsub("&nbsp;", " ")
    return s
end

local function httpGet(url)
    local ok, result = pcall(function()
        return game:HttpGet(url)
    end)

    if ok and type(result) == "string" then
        return result
    end

    return nil
end

-- =========================================
-- CACHE
-- =========================================

local function saveCache()
    if not writefile then return end

    local data = {
        savedAt = os.time(),
        values = VALUES,
        shiny = SHINY_VALUES
    }

    pcall(function()
        writefile(CACHE_FILE, HttpService:JSONEncode(data))
    end)
end

local function loadCache()
    if not isfile or not readfile then return false end

    local ok, result = pcall(function()
        if not isfile(CACHE_FILE) then
            return nil
        end

        return HttpService:JSONDecode(readfile(CACHE_FILE))
    end)

    if not ok or type(result) ~= "table" then
        return false
    end

    if type(result.values) ~= "table"
        or type(result.shiny) ~= "table" then
        return false
    end

    VALUES = result.values
    SHINY_VALUES = result.shiny

    local age = os.time() - (tonumber(result.savedAt) or 0)
    dbReady = next(VALUES) ~= nil

    return age < CACHE_TIME
end

-- =========================================
-- VALUE PAGE PARSER
-- =========================================

local function extractValue(html, label)
    local pos = html:find(label, 1, true)
    if not pos then return nil end

    local part = html:sub(pos, pos + 600)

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

    url = url:gsub("%-value%-toilet%-tower%-defense$", "")
    url = url:gsub("%-value%-in%-toilet%-tower%-defense$", "")
    url = url:gsub("%-value$", "")

    return normalize(url)
end

local function getPages()
    local html = httpGet(VALUE_URL)
    if not html then return {} end

    local pages = {}
    local seen = {}

    for href in html:gmatch('href=["\']([^"\']+)["\']') do
        if href:find("value%-toilet%-tower%-defense")
            and not href:find("value%-list") then

            if href:sub(1, 1) == "/" then
                href = "https://www.game.guide" .. href
            end

            local slug = getSlug(href)

            if slug ~= "" and not seen[slug] then
                seen[slug] = true
                table.insert(pages, {
                    url = href,
                    key = slug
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

    if regular then
        VALUES[page.key] = regular
    end

    if shiny then
        SHINY_VALUES[page.key] = shiny
    end

    return regular ~= nil or shiny ~= nil
end

-- =========================================
-- PARALLEL DATABASE LOADER
-- =========================================

local function refreshDatabase()
    if loading then return end
    loading = true

    task.spawn(function()
        local pages = getPages()

        if #pages == 0 then
            warn("[TradingHub] Не удалось получить список страниц")
            loading = false
            return
        end

        totalPages = #pages
        loadedCount = 0

        local nextIndex = 0
        local completed = 0
        local lock = false

        local function getNext()
            while lock do task.wait() end
            lock = true

            nextIndex += 1
            local index = nextIndex

            lock = false
            return pages[index]
        end

        local workers = {}

        for worker = 1, WORKERS do
            table.insert(workers, task.spawn(function()
                while true do
                    local page = getNext()
                    if not page then break end

                    pcall(downloadPage, page)

                    completed += 1
                    loadedCount = completed

                    task.wait(0.12)
                end
            end))
        end

        while completed < #pages do
            task.wait(0.25)
        end

        dbReady = next(VALUES) ~= nil
        saveCache()

        loading = false

        print("[TradingHub] Обновление завершено:", completed)
    end)
end

-- =========================================
-- SHINY DETECTION
-- =========================================

local function getShiny(card, name)
    if normalize(name):find("shiny", 1, true) then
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

        if value == true then return true end

        if type(value) == "string"
            and value:lower():find("shiny", 1, true) then
            return true
        end
    end

    for _, obj in ipairs(card:GetDescendants()) do
        if obj:IsA("TextLabel") or obj:IsA("TextButton") then
            if obj.Text:lower():find("shiny", 1, true) then
                return true
            end
        end
    end

    return false
end

-- =========================================
-- RARITY DETECTION
-- =========================================

local function getRarity(card)
    local names = {
        "Mythic", "Legendary", "Exclusive",
        "Godly", "Secret"
    }

    for _, attr in ipairs({
        "Rarity",
        "UnitRarity",
        "Tier"
    }) do
        local value = card:GetAttribute(attr)

        if value then
            local text = tostring(value):lower()

            for _, rarity in ipairs(names) do
                if text:find(rarity:lower(), 1, true) then
                    return rarity
                end
            end
        end
    end

    for _, obj in ipairs(card:GetDescendants()) do
        if obj:IsA("TextLabel") or obj:IsA("TextButton") then
            local text = obj.Text:lower()

            for _, rarity in ipairs(names) do
                if text == rarity:lower() then
                    return rarity
                end
            end
        end
    end

    return "Other"
end

local function getCategory(card, name)
    if getShiny(card, name) then
        return "Shiny"
    end

    return getRarity(card)
end

-- =========================================
-- PRICE LOOKUP
-- =========================================

local function getValue(name, card)
    local key = normalize(name)
    key = key:gsub("shiny", "")

    if getShiny(card, name) then
        return SHINY_VALUES[key]
    end

    return VALUES[key]
end

-- =========================================
-- GUI
-- =========================================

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
panel.BackgroundColor3 = Color3.fromRGB(19, 20, 26)
panel.BorderSizePixel = 0
panel.Visible = false
panel.Parent = screen
corner(panel, 12)
stroke(panel, Color3.fromRGB(75, 75, 95))

local title = Instance.new("TextLabel")
title.Size = UDim2.new(1, -16, 0, 17)
title.Position = UDim2.new(0, 9, 0, 5)
title.BackgroundTransparency = 1
title.Text = "TRADING HUB  •  v1.7"
title.TextColor3 = Color3.fromRGB(170, 175, 190)
title.Font = Enum.Font.GothamBold
title.TextSize = 10
title.TextXAlignment = Enum.TextXAlignment.Left
title.Parent = panel

local totalLabel = Instance.new("TextLabel")
totalLabel.Size = UDim2.new(1, -16, 0, 22)
totalLabel.Position = UDim2.new(0, 9, 0, 23)
totalLabel.BackgroundTransparency = 1
totalLabel.Text = "Загрузка базы..."
totalLabel.TextColor3 = Color3.fromRGB(245, 210, 110)
totalLabel.Font = Enum.Font.GothamBold
totalLabel.TextSize = 16
totalLabel.TextXAlignment = Enum.TextXAlignment.Left
totalLabel.Parent = panel

local countLabel = Instance.new("TextLabel")
countLabel.Size = UDim2.new(1, -16, 0, 13)
countLabel.Position = UDim2.new(0, 9, 0, 47)
countLabel.BackgroundTransparency = 1
countLabel.Text = "Подготовка..."
countLabel.TextColor3 = Color3.fromRGB(145, 150, 165)
countLabel.Font = Enum.Font.Gotham
countLabel.TextSize = 9
countLabel.TextXAlignment = Enum.TextXAlignment.Left
countLabel.Parent = panel

-- =========================================
-- SETTINGS BUTTON AND FILTER PANEL
-- =========================================

local settingsButton = Instance.new("TextButton")
settingsButton.Name = "SettingsButton"
settingsButton.Size = UDim2.new(0, 38, 0, 38)
settingsButton.Position = UDim2.new(1, -50, 0, 110)
settingsButton.BackgroundColor3 = Color3.fromRGB(24, 25, 32)
settingsButton.Text = "⚙"
settingsButton.TextColor3 = Color3.fromRGB(230, 230, 240)
settingsButton.TextSize = 21
settingsButton.Font = Enum.Font.GothamBold
settingsButton.Parent = screen
corner(settingsButton, 12)
stroke(settingsButton, Color3.fromRGB(80, 80, 100))

local settings = Instance.new("Frame")
settings.Name = "Filters"
settings.Size = UDim2.new(0, 205, 0, 285)
settings.Position = UDim2.new(1, -215, 0, 155)
settings.BackgroundColor3 = Color3.fromRGB(19, 20, 26)
settings.BorderSizePixel = 0
settings.Visible = false
settings.Parent = screen
corner(settings, 13)
stroke(settings, Color3.fromRGB(75, 75, 95))

local settingsTitle = Instance.new("TextLabel")
settingsTitle.Size = UDim2.new(1, -20, 0, 30)
settingsTitle.Position = UDim2.new(0, 10, 0, 7)
settingsTitle.BackgroundTransparency = 1
settingsTitle.Text = "НАСТРОЙКИ ЦЕН"
settingsTitle.TextColor3 = Color3.fromRGB(235, 235, 245)
settingsTitle.Font = Enum.Font.GothamBold
settingsTitle.TextSize = 12
settingsTitle.TextXAlignment = Enum.TextXAlignment.Left
settingsTitle.Parent = settings

local filterNames = {
    "Regular",
    "Shiny",
    "Mythic",
    "Legendary",
    "Exclusive",
    "Godly",
    "Secret",
    "Other"
}

local filterButtons = {}

local function updateFilterButton(name)
    local button = filterButtons[name]
    if not button then return end

    button.Text = (FILTERS[name] and "●  " or "○  ") .. name
    button.TextColor3 = FILTERS[name]
        and Color3.fromRGB(125, 220, 165)
        or Color3.fromRGB(145, 150, 165)
end

for i, name in ipairs(filterNames) do
    local button = Instance.new("TextButton")
    button.Size = UDim2.new(1, -20, 0, 26)
    button.Position = UDim2.new(0, 10, 0, 39 + (i - 1) * 29)
    button.BackgroundColor3 = Color3.fromRGB(29, 30, 38)
    button.BorderSizePixel = 0
    button.Font = Enum.Font.GothamMedium
    button.TextSize = 11
    button.TextXAlignment = Enum.TextXAlignment.Left
    button.Parent = settings
    corner(button, 7)

    filterButtons[name] = button
    updateFilterButton(name)

    button.MouseButton1Click:Connect(function()
        FILTERS[name] = not FILTERS[name]
        updateFilterButton(name)
    end)
end

settingsButton.MouseButton1Click:Connect(function()
    settings.Visible = not settings.Visible
end)

-- =========================================
-- CARD PRICE LABEL
-- =========================================

local function addPrice(card)
    if not card:IsA("GuiObject") then return end

    local name = card:GetAttribute("UnitName")
    if not name then return end

    local category = getCategory(card, name)

    local label = card:FindFirstChild("TradingHubPrice")

    if not label then
        label = Instance.new("TextLabel")
        label.Name = "TradingHubPrice"

        -- Compact top-right placement.
        -- Does not cover the usual bottom dollar-price area.
        label.AnchorPoint = Vector2.new(1, 0)
        label.Position = UDim2.new(1, -3, 0, 3)
        label.Size = UDim2.new(0, 66, 0, 17)

        label.BackgroundColor3 = Color3.fromRGB(14, 15, 20)
        label.BackgroundTransparency = 0.12
        label.BorderSizePixel = 0
        label.Font = Enum.Font.GothamBold
        label.TextSize = 9
        label.TextScaled = true
        label.TextWrapped = false
        label.ZIndex = card.ZIndex + 10
        label.Parent = card

        corner(label, 5)
        stroke(label, Color3.fromRGB(75, 75, 90))
    end

    local enabled = FILTERS[category]
    label.Visible = enabled

    if not enabled then return end

    local price = getValue(name, card)

    if price then
        label.Text = formatPrice(price)

        if category == "Shiny" then
            label.TextColor3 = Color3.fromRGB(205, 155, 255)
        else
            label.TextColor3 = Color3.fromRGB(235, 220, 175)
        end
    else
        label.Text = "Нет цены"
        label.TextColor3 = Color3.fromRGB(180, 180, 190)
    end
end

-- =========================================
-- INVENTORY DETECTION
-- =========================================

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

local function isInventoryOpen(pg)
    local container = pg:FindFirstChild("YourUnits", true)

    if container and container:IsA("GuiObject") then
        return container.Visible
    end

    -- Fallback: search for visible inventory-related frames.
    for _, obj in ipairs(pg:GetDescendants()) do
        if obj:IsA("GuiObject") then
            local name = obj.Name:lower()

            if name:find("inventory") or name:find("yourunits") then
                if obj.Visible then return true end
            end
        end
    end

    return false
end

-- =========================================
-- SCANNER
-- =========================================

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
        countLabel.Text = loadedCount .. " / " .. totalPages
    else
        totalLabel.Text = "База недоступна"
        countLabel.Text = "Проверь подключение"
    end
end

-- =========================================
-- START
-- =========================================

print("[TradingHub] Запуск v1.7")

local cacheFresh = loadCache()

if cacheFresh then
    print("[TradingHub] Используется кэш цен")
else
    print("[TradingHub] Кэш отсутствует или устарел")
end

-- Start updating in background.
task.spawn(refreshDatabase)

local pg = player:WaitForChild("PlayerGui")

pg.DescendantAdded:Connect(function(obj)
    task.wait(0.15)

    if obj:IsA("GuiObject") then
        pcall(addPrice, obj)
    end
end)

-- Refresh visible cards and inventory total.
task.spawn(function()
    while task.wait(2) do
        pcall(scan)
    end
end)

print("[TradingHub] Интерфейс запущен")
