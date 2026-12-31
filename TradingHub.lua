
-- TradingHub v2.2
-- Inventory + Marketplace + Auction

local VERSION = "2.2"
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
local CACHE_TIME = 21600

local VALUES, SHINY_VALUES = {}, {}
local loading = false
local dbReady = false
local loadedCount, totalPages = 0, 0
local lastError

local FILTERS = {
    Regular = true, Shiny = true,
    Common = true, Uncommon = true, Rare = true,
    Epic = true, Legendary = true, Mythic = true,
    Exclusive = true, Godly = true, Ultimate = true,
    Celestial = true
}

local RARITY_COLORS = {
    Common = {{227,227,227},{177,177,177}},
    Uncommon = {{0,255,0},{0,177,0}},
    Rare = {{0,217,255},{0,147,177}},
    Epic = {{217,0,255},{147,0,177}},
    Legendary = {{255,255,0},{177,157,0}},
    Mythic = {{255,0,0},{177,0,0}},
    Exclusive = {{217,147,255},{217,77,255}},
    Godly = {{0,0,150},{0,0,255}},
    Ultimate = {
        {255,0,0},{255,0,255},{0,0,255},
        {0,255,255},{0,255,0}
    },
    Celestial = {{255,0,4},{255,217,0}}
}

local function normalize(s)
    return tostring(s or ""):lower():gsub("%s+",""):gsub("[^%w]","")
end

local function formatPrice(n)
    if not n then return "N/A" end

    local units = {
        {1e12,"T"},{1e9,"B"},{1e6,"M"},{1e3,"K"}
    }

    for _,v in ipairs(units) do
        if n >= v[1] then
            local result = string.format("%.2f",n/v[1])
            result = result:gsub("0+$",""):gsub("%.$","")
            return result .. v[2]
        end
    end

    return tostring(math.floor(n))
end

local function parsePrice(s)
    if not s then return nil end

    s = tostring(s):upper():gsub(",",""):gsub("%s+","")

    if s == "" or s == "N/A" or s == "NA" then
        return nil
    end

    local number = tonumber(s:match("[%d%.]+"))
    if not number then return nil end

    local suffix = s:match("[KMBT]$")
    local mult = ({K=1e3,M=1e6,B=1e9,T=1e12})[suffix] or 1

    return math.floor(number * mult)
end

local function httpGet(url)
    local ok,result = pcall(function()
        return game:HttpGet(url)
    end)

    if ok and type(result) == "string" and #result > 0 then
        return result
    end

    return nil
end

local function saveCache()
    if not writefile then return end

    pcall(function()
        writefile(CACHE_FILE,HttpService:JSONEncode({
            savedAt=os.time(),
            values=VALUES,
            shiny=SHINY_VALUES
        }))
    end)
end

local function loadCache()
    if not isfile or not readfile then return false end

    local ok,data = pcall(function()
        if not isfile(CACHE_FILE) then return nil end
        return HttpService:JSONDecode(readfile(CACHE_FILE))
    end)

    if not ok or type(data) ~= "table" then return false end
    if type(data.values) ~= "table" then return false end
    if type(data.shiny) ~= "table" then return false end

    VALUES = data.values
    SHINY_VALUES = data.shiny
    dbReady = next(VALUES) ~= nil

    local age = os.time() - (tonumber(data.savedAt) or 0)

    return dbReady and age >= 0 and age < CACHE_TIME
end

local function extractValue(html,label)
    local pos = html:find(label,1,true)
    if not pos then return nil end

    local part = html:sub(pos,pos+1500)

    local raw = part:match(">([%d][%d,%.]*%s*[KMBTkmbt]?)<")
    if not raw then
        raw = part:match(">(N/A)<")
    end

    return parsePrice(raw)
end

local function getSlug(url)
    url = url:gsub("^https?://www%.game%.guide/","")
    url = url:gsub("^https?://game%.guide/","")
    url = url:gsub("%?.*$","")
    url = url:gsub("/$","")
    url = url:gsub("%-value%-in%-toilet%-tower%-defense$","")
    url = url:gsub("%-value%-toilet%-tower%-defense$","")
    url = url:gsub("%-value$","")

    return normalize(url)
end

local function getPages()
    local html = httpGet(VALUE_URL)
    if not html then return {} end

    local pages,seen = {},{}

    for href in html:gmatch('href=["\']([^"\']+)["\']') do
        if href:find("value%-toilet%-tower%-defense")
            and not href:find("value%-list") then

            if href:sub(1,1) == "/" then
                href = "https://www.game.guide" .. href
            end

            local key = getSlug(href)

            if key ~= "" and not seen[key] then
                seen[key] = true
                table.insert(pages,{url=href,key=key})
            end
        end
    end

    return pages
end

local function refreshDatabase()
    if loading then return end
    loading = true
    lastError = nil

    task.spawn(function()
        local ok,err = pcall(function()
            local pages = getPages()

            if #pages == 0 then
                error("Не удалось получить список цен")
            end

            totalPages = #pages
            loadedCount = 0

            local nextIndex = 0
            local completed = 0

            local function worker()
                while true do
                    nextIndex += 1
                    local page = pages[nextIndex]

                    if not page then break end

                    local html = httpGet(page.url)

                    if html then
                        local regular = extractValue(html,"Current Value")
                        local shiny = extractValue(html,"Shiny Value")

                        if regular then
                            VALUES[page.key] = regular
                        end

                        if shiny then
                            SHINY_VALUES[page.key] = shiny
                        end
                    end

                    completed += 1
                    loadedCount = completed
                    task.wait(0.15)
                end
            end

            for i=1,5 do
                task.spawn(worker)
            end

            while completed < #pages do
                task.wait(0.25)
            end

            if next(VALUES) == nil then
                error("Цены не загрузились")
            end

            dbReady = true
            saveCache()
        end)

        if not ok then
            lastError = tostring(err)
            warn("[TradingHub] "..lastError)
        end

        loading = false
    end)
end

-- SHINY DETECTION
local function getShiny(card,name)
    if normalize(name):find("shiny",1,true) then
        return true
    end

    if not card then return false end

    for _,attr in ipairs({
        "Shiny","IsShiny","Is_Shiny","Variant","UnitVariant"
    }) do
        local value = card:GetAttribute(attr)

        if value == true then return true end

        if type(value) == "string"
            and value:lower():find("shiny",1,true) then
            return true
        end
    end

    for _,obj in ipairs(card:GetDescendants()) do
        if obj:IsA("TextLabel") or obj:IsA("TextButton") then
            if obj.Text:lower():find("shiny",1,true) then
                return true
            end
        end
    end

    return false
end

-- RARITY DETECTION
local function colorMatches(color,rgb)
    local r = math.floor(color.R*255+0.5)
    local g = math.floor(color.G*255+0.5)
    local b = math.floor(color.B*255+0.5)

    return math.abs(r-rgb[1]) <= 2
        and math.abs(g-rgb[2]) <= 2
        and math.abs(b-rgb[3]) <= 2
end

local function getRarity(card)
    local gradient = card:FindFirstChild("RarityGradient",true)

    if not gradient or not gradient:IsA("UIGradient") then
        return "Unknown"
    end

    local points = gradient.Color.Keypoints

    for rarity,expected in pairs(RARITY_COLORS) do
        if #points == #expected then
            local match = true

            for i,rgb in ipairs(expected) do
                if not colorMatches(points[i].Value,rgb) then
                    match = false
                    break
                end
            end

            if match then return rarity end
        end
    end

    return "Unknown"
end

local function getValue(name,card)
    local key = normalize(name):gsub("shiny","")

    if getShiny(card,name) then
        return SHINY_VALUES[key]
    end

    return VALUES[key]
end

local function isPriceVisible(card,name)
    local rarity = getRarity(card)

    if getShiny(card,name) then
        return FILTERS.Shiny and FILTERS[rarity] == true
    end

    return FILTERS.Regular and FILTERS[rarity] == true
end

-- GUI
local screen = Instance.new("ScreenGui")
screen.Name = "TradingHub"
screen.ResetOnSpawn = false
screen.Parent = guiParent

local function corner(obj,radius)
    local c = Instance.new("UICorner")
    c.CornerRadius = UDim.new(0,radius)
    c.Parent = obj
end

local function stroke(obj,color)
    local s = Instance.new("UIStroke")
    s.Color = color
    s.Thickness = 1
    s.Transparency = 0.25
    s.Parent = obj
end

-- Inventory total panel
local panel = Instance.new("Frame")
panel.Name = "InventoryTotal"
panel.Size = UDim2.new(0,250,0,68)
panel.Position = UDim2.new(0.5,-125,1,-90)
panel.BackgroundColor3 = Color3.fromRGB(19,20,27)
panel.BorderSizePixel = 0
panel.Visible = false
panel.Parent = screen
corner(panel,12)
stroke(panel,Color3.fromRGB(75,75,95))

local panelTitle = Instance.new("TextLabel")
panelTitle.Size = UDim2.new(1,-16,0,17)
panelTitle.Position = UDim2.new(0,9,0,5)
panelTitle.BackgroundTransparency = 1
panelTitle.Text = "TRADING HUB  •  v"..VERSION
panelTitle.TextColor3 = Color3.fromRGB(170,175,190)
panelTitle.Font = Enum.Font.GothamBold
panelTitle.TextSize = 10
panelTitle.TextXAlignment = Enum.TextXAlignment.Left
panelTitle.Parent = panel

local totalLabel = Instance.new("TextLabel")
totalLabel.Size = UDim2.new(1,-16,0,23)
totalLabel.Position = UDim2.new(0,9,0,23)
totalLabel.BackgroundTransparency = 1
totalLabel.Text = "Загрузка..."
totalLabel.TextColor3 = Color3.fromRGB(245,210,110)
totalLabel.Font = Enum.Font.GothamBold
totalLabel.TextSize = 16
totalLabel.TextXAlignment = Enum.TextXAlignment.Left
totalLabel.Parent = panel

local countLabel = Instance.new("TextLabel")
countLabel.Size = UDim2.new(1,-16,0,13)
countLabel.Position = UDim2.new(0,9,0,49)
countLabel.BackgroundTransparency = 1
countLabel.Text = ""
countLabel.TextColor3 = Color3.fromRGB(145,150,165)
countLabel.Font = Enum.Font.Gotham
countLabel.TextSize = 9
countLabel.TextXAlignment = Enum.TextXAlignment.Left
countLabel.Parent = panel

-- Settings button
local settingsButton = Instance.new("TextButton")
settingsButton.Size = UDim2.new(0,40,0,40)
settingsButton.Position = UDim2.new(1,-52,0,110)
settingsButton.BackgroundColor3 = Color3.fromRGB(24,25,32)
settingsButton.Text = "⚙"
settingsButton.TextColor3 = Color3.fromRGB(240,240,245)
settingsButton.TextSize = 21
settingsButton.Font = Enum.Font.GothamBold
settingsButton.Parent = screen
corner(settingsButton,12)
stroke(settingsButton,Color3.fromRGB(80,80,100))

-- Settings panel
local settings = Instance.new("Frame")
settings.Size = UDim2.new(0,225,0,350)
settings.Position = UDim2.new(1,-235,0,155)
settings.BackgroundColor3 = Color3.fromRGB(19,20,27)
settings.BorderSizePixel = 0
settings.Visible = false
settings.Parent = screen
corner(settings,12)
stroke(settings,Color3.fromRGB(75,75,95))

local settingsTitle = Instance.new("TextLabel")
settingsTitle.Size = UDim2.new(1,-16,0,30)
settingsTitle.Position = UDim2.new(0,9,0,5)
settingsTitle.BackgroundTransparency = 1
settingsTitle.Text = "НАСТРОЙКИ ЦЕН"
settingsTitle.TextColor3 = Color3.fromRGB(240,240,245)
settingsTitle.Font = Enum.Font.GothamBold
settingsTitle.TextSize = 12
settingsTitle.TextXAlignment = Enum.TextXAlignment.Left
settingsTitle.Parent = settings

local filterScroll = Instance.new("ScrollingFrame")
filterScroll.Size = UDim2.new(1,-12,1,-43)
filterScroll.Position = UDim2.new(0,6,0,38)
filterScroll.BackgroundTransparency = 1
filterScroll.BorderSizePixel = 0
filterScroll.ScrollBarThickness = 3
filterScroll.Parent = settings

local filterNames = {
    "Regular","Shiny","Common","Uncommon","Rare",
    "Epic","Legendary","Mythic","Exclusive",
    "Godly","Ultimate","Celestial"
}

local filterButtons = {}
local trackedCards = setmetatable({}, {__mode="k"})

local function refreshTracked()
    for card in pairs(trackedCards) do
        if card and card.Parent then
            task.defer(function()
                if card.Parent then
                    local name = card:GetAttribute("UnitName")
                    local label = card:FindFirstChild("TradingHubPrice")
                    if name and label then
                        label.Visible = isPriceVisible(card,name)
                    end
                end
            end)
        else
            trackedCards[card] = nil
        end
    end
end

for i,name in ipairs(filterNames) do
    local button = Instance.new("TextButton")
    button.Size = UDim2.new(1,-8,0,26)
    button.Position = UDim2.new(0,4,0,(i-1)*29)
    button.BackgroundColor3 = Color3.fromRGB(30,31,39)
    button.BorderSizePixel = 0
    button.Font = Enum.Font.GothamMedium
    button.TextSize = 11
    button.TextXAlignment = Enum.TextXAlignment.Left
    button.Parent = filterScroll
    corner(button,7)

    filterButtons[name] = button

    local function update()
        button.Text = (FILTERS[name] and "●  " or "○  ")..name
        button.TextColor3 = FILTERS[name]
            and Color3.fromRGB(125,220,165)
            or Color3.fromRGB(145,150,165)
    end

    update()

    button.MouseButton1Click:Connect(function()
        FILTERS[name] = not FILTERS[name]
        update()
        refreshTracked()
    end)
end

filterScroll.CanvasSize = UDim2.new(0,0,0,#filterNames*29)

settingsButton.MouseButton1Click:Connect(function()
    settings.Visible = not settings.Visible
end)

-- CARD PRICE LABEL
local function addPrice(card)
    if not card:IsA("GuiObject") then return end

    local name = card:GetAttribute("UnitName")
    if not name or tostring(name) == "" then return end

    trackedCards[card] = true

    local label = card:FindFirstChild("TradingHubPrice")

    if not label then
        label = Instance.new("TextLabel")
        label.Name = "TradingHubPrice"
        label.Parent = card
        corner(label,5)
        stroke(label,Color3.fromRGB(75,75,90))
    end

    label.AnchorPoint = Vector2.new(1,0)
    label.Position = UDim2.new(1,-3,0,3)
    label.Size = UDim2.new(0,58,0,16)
    label.BackgroundColor3 = Color3.fromRGB(14,15,20)
    label.BackgroundTransparency = 0.12
    label.BorderSizePixel = 0
    label.Font = Enum.Font.GothamBold
    label.TextSize = 9
    label.TextScaled = true
    label.TextWrapped = false
    label.ZIndex = card.ZIndex+10

    label.Visible = isPriceVisible(card,name)

    if not label.Visible then return end

    local price = getValue(name,card)

    if price then
        label.Text = formatPrice(price).." 💎"
        label.TextColor3 = getShiny(card,name)
            and Color3.fromRGB(205,155,255)
            or Color3.fromRGB(235,220,175)
    else
        label.Text = "Нет цены"
        label.TextColor3 = Color3.fromRGB(180,180,190)
    end
end

-- Find only the player's own inventory.
local function getInventoryContainer(pg)
    local preferred = pg:FindFirstChild("YourUnits",true)

    if preferred and preferred:IsA("GuiObject") then
        return preferred
    end

    for _,obj in ipairs(pg:GetDescendants()) do
        if obj:IsA("GuiObject") then
            local n = obj.Name:lower()

            if n == "inventory" or n == "inventoryframe"
                or n == "yourinventory" or n == "yourunits" then
                return obj
            end
        end
    end

    return nil
end

local function visibleThroughParents(obj,pg)
    local current = obj

    while current and current ~= pg do
        if current:IsA("GuiObject") and not current.Visible then
            return false
        end

        current = current.Parent
    end

    return true
end

local function isInside(card,container)
    local current = card

    while current do
        if current == container then return true end
        current = current.Parent
    end

    return false
end

-- MAIN SCAN
local function scan()
    local pg = player:FindFirstChild("PlayerGui")
    if not pg then return end

    local inventory = getInventoryContainer(pg)
    local inventoryOpen = inventory ~= nil
        and visibleThroughParents(inventory,pg)

    local total,priced,unknown,found = 0,0,0,0

    for _,card in ipairs(pg:GetDescendants()) do
        if card:IsA("GuiObject") then
            local name = card:GetAttribute("UnitName")

            if name then
                pcall(addPrice,card)

                if inventoryOpen and isInside(card,inventory) then
                    found += 1

                    local price = getValue(name,card)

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

    panel.Visible = inventoryOpen

    if inventoryOpen then
        if dbReady then
            totalLabel.Text = "Стоимость: "..formatPrice(total)
            countLabel.Text = "Юнитов: "..found
                .."  •  С ценой: "..priced
                .."  •  Без цены: "..unknown
        elseif loading then
            totalLabel.Text = "Загрузка базы..."
            countLabel.Text = loadedCount.." / "..totalPages
        elseif lastError then
            totalLabel.Text = "Ошибка загрузки"
            countLabel.Text = "Проверь подключение"
        else
            totalLabel.Text = "База пока недоступна"
            countLabel.Text = "Ожидание..."
        end
    end
end

-- ==========================================
-- v2.2 MARKETPLACE + AUCTION
-- ==========================================

local function findText(parent, name)
    if not parent then return nil end

    for _,obj in ipairs(parent:GetDescendants()) do
        if obj.Name == name
            and (obj:IsA("TextLabel") or obj:IsA("TextButton")) then
            return obj
        end
    end

    return nil
end

local function getTextPrice(obj)
    if not obj then return nil end
    return parsePrice(obj.Text)
end

local function isDuped(card)
    if not card then return false end

    local current = card

    while current do
        for _,attr in ipairs({
            "Duped","IsDuped","Is_Duped"
        }) do
            local value = current:GetAttribute(attr)

            if value == true then
                return true
            end

            if type(value) == "string"
                and value:lower() == "duped" then
                return true
            end
        end

        current = current.Parent
    end

    for _,obj in ipairs(card:GetDescendants()) do
        local value = ""

        if obj:IsA("TextLabel") or obj:IsA("TextButton") then
            value = obj.Text:lower()
        end

        if value == "duped" then
            return true
        end
    end

    return false
end

local function getBenefit(value, price)
    if not value or not price or price <= 0 then
        return nil
    end

    return ((value / price) - 1) * 100
end

local function formatBenefit(percent)
    if not percent then
        return "Нет данных"
    end

    local rounded = math.floor(percent * 10 + 0.5) / 10

    if rounded > 0 then
        return "▲ +" .. tostring(rounded) .. "%"
    elseif rounded < 0 then
        return "▼ " .. tostring(rounded) .. "%"
    end

    return "● 0%"
end

local function makeInfoLabel(parent, name, height)
    local label = parent:FindFirstChild(name)

    if not label then
        label = Instance.new("TextLabel")
        label.Name = name
        label.Parent = parent
        label.BackgroundColor3 = Color3.fromRGB(17,18,25)
        label.BackgroundTransparency = 0.08
        label.BorderSizePixel = 0
        label.TextColor3 = Color3.fromRGB(235,235,245)
        label.Font = Enum.Font.GothamBold
        label.TextSize = 11
        label.TextWrapped = true
        label.ZIndex = 50

        corner(label,7)
        stroke(label,Color3.fromRGB(75,80,105))
    end

    label.Size = UDim2.new(1,-12,0,height)
    label.Position = UDim2.new(0,6,1,-height-6)

    return label
end

-- AUCTION TRACKER
local function updateAuction()
    local pg = player:FindFirstChild("PlayerGui")
    if not pg then return end

    local auction = pg:FindFirstChild("AuctionBoardUI")
    if not auction then return end

    local main = auction:FindFirstChild("Main")
    if not main then return end

    local bidPanel = main:FindFirstChild("BidPanel")
    local unitPanel = main:FindFirstChild("UnitPanel")

    if not bidPanel or not unitPanel then return end

    local unitNameLabel = findText(unitPanel,"UnitName")
    local bidLabel = findText(bidPanel,"BestPrice")

    if not unitNameLabel or not bidLabel then return end

    local name = unitNameLabel.Text
    local bid = getTextPrice(bidLabel)

    if not name or name == "" or not bid then return end

    local info = makeInfoLabel(
        bidPanel,
        "TradingHubAuctionInfo",
        62
    )

    info.Visible = true

    if isDuped(unitPanel) then
        info.Text =
            "⚠ DUPED: нет подтверждённой цены\n" ..
            "Ставка: " .. formatPrice(bid) .. " 💎"

        info.TextColor3 = Color3.fromRGB(255,190,100)
        return
    end

    local value = getValue(name,unitPanel)

    if not value then
        info.Text =
            "Рынок: нет данных\n" ..
            "Текущая ставка: " .. formatPrice(bid) .. " 💎"

        info.TextColor3 = Color3.fromRGB(190,190,200)
        return
    end

    local benefit = getBenefit(value,bid)

    info.Text =
        "Рынок: " .. formatPrice(value) .. " 💎\n" ..
        "Ставка: " .. formatPrice(bid) .. " 💎\n" ..
        "Выгода: " .. formatBenefit(benefit)

    if bid >= value then
        info.TextColor3 = Color3.fromRGB(255,105,105)
    elseif benefit and benefit >= 20 then
        info.TextColor3 = Color3.fromRGB(110,235,160)
    else
        info.TextColor3 = Color3.fromRGB(240,210,120)
    end
end

-- MARKETPLACE TRACKER
local function findMarketplaceCard(unitLabel,mainFrame)
    local current = unitLabel.Parent

    while current and current ~= mainFrame do
        if current:IsA("GuiObject") then
            local bestPrice = findText(current,"BestPrice")

            if bestPrice then
                return current,bestPrice
            end
        end

        current = current.Parent
    end

    return nil
end

local function updateMarketplace()
    local pg = player:FindFirstChild("PlayerGui")
    if not pg then return end

    local lobby = pg:FindFirstChild("Lobby")
    if not lobby then return end

    local marketplace = lobby:FindFirstChild("MarketplaceFrame",true)
    if not marketplace then return end

    local mainFrame = marketplace:FindFirstChild("MainFrame",true)
    if not mainFrame then return end

    for _,obj in ipairs(mainFrame:GetDescendants()) do
        if obj:IsA("TextLabel") and obj.Name == "UnitName" then
            local name = obj.Text

            if name and name ~= "" then
                local card,priceLabel =
                    findMarketplaceCard(obj,mainFrame)

                if card and priceLabel then
                    local listingPrice = getTextPrice(priceLabel)

                    if listingPrice and listingPrice > 0 then
                        local info = makeInfoLabel(
                            card,
                            "TradingHubMarketplaceInfo",
                            42
                        )

                        info.Position = UDim2.new(0,6,1,-48)
                        info.Visible = true

                        if isDuped(card) then
                            info.Text =
                                "Выставлено: " ..
                                formatPrice(listingPrice) ..
                                " 💎\nDUPED: нет оценки"

                            info.TextColor3 =
                                Color3.fromRGB(255,185,100)
                        else
                            local value = getValue(name,card)
                            local benefit =
                                getBenefit(value,listingPrice)

                            if value then
                                info.Text =
                                    "Выставлено: " ..
                                    formatPrice(listingPrice) ..
                                    " 💎\nРынок: " ..
                                    formatPrice(value) ..
                                    " | " ..
                                    formatBenefit(benefit)

                                if benefit >= 0 then
                                    info.TextColor3 =
                                        Color3.fromRGB(110,235,160)
                                else
                                    info.TextColor3 =
                                        Color3.fromRGB(255,110,110)
                                end
                            else
                                info.Text =
                                    "Выставлено: " ..
                                    formatPrice(listingPrice) ..
                                    " 💎\nРыночная цена: нет данных"

                                info.TextColor3 =
                                    Color3.fromRGB(190,190,200)
                            end
                        end
                    end
                end
            end
        end
    end
end

-- START
print("[TradingHub] Запуск v"..VERSION)

local cacheFresh = loadCache()

if not cacheFresh then
    task.spawn(refreshDatabase)
else
    print("[TradingHub] Используется свежий кэш")
end

local pg = player:WaitForChild("PlayerGui")

-- Catch new cards
pg.DescendantAdded:Connect(function(obj)
    if obj:IsA("GuiObject") then
        task.delay(0.2,function()
            if obj.Parent then
                pcall(addPrice,obj)
            end
        end)
    end
end)

-- Catch UnitName attributes
pg.DescendantAdded:Connect(function(obj)
    if obj:IsA("GuiObject") then
        obj:GetAttributeChangedSignal("UnitName"):Connect(function()
            task.defer(function()
                if obj.Parent then
                    pcall(addPrice,obj)
                end
            end)
        end)
    end
end)

-- Inventory scan
task.spawn(function()
    while task.wait(12) do
        pcall(scan)
    end
end)

-- Marketplace and auction scan
task.spawn(function()
    while task.wait(1) do
        pcall(updateAuction)
        pcall(updateMarketplace)
    end
end)

task.defer(function()
    pcall(scan)
    pcall(updateAuction)
    pcall(updateMarketplace)
end)

print("[TradingHub] v"..VERSION.." запущен")
