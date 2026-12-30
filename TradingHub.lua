
-- TradingHub v1.2
-- Compact prices + inventory and trade cards + Shiny support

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

-- Цены в Gems
local VALUES = {
    forcefieldspeakerman = 30000,
    shinyforcefieldspeakerman = 95000,
    trapman = 1250,
    upgradedtitancameraman = 2000,
}

-- История пока заполняется только при наличии
-- подтверждённых процентов изменения цены.
local HISTORY = {
    -- ["forcefieldspeakerman"] = "+5% за 7 дней",
}

local function normalize(s)
    return tostring(s or "")
        :lower()
        :gsub("%s+", "")
        :gsub("[_%-]", "")
end

local function formatPrice(n)
    if n >= 1000000000 then
        return string.format("%.1fмлрд", n / 1000000000)
            :gsub("%.", ",")
    elseif n >= 1000000 then
        return string.format("%.1fм", n / 1000000)
            :gsub("%.", ",")
    elseif n >= 1000 then
        local v = n / 1000
        if v == math.floor(v) then
            return tostring(math.floor(v)) .. "к"
        end
        return string.format("%.1fк", v):gsub("%.", ",")
    end
    return tostring(n)
end

local function getValue(unitName, card)
    local key = normalize(unitName)

    -- Проверяем Shiny по названию
    local isShiny = key:find("shiny", 1, true) ~= nil

    -- Проверяем возможные атрибуты карточки
    if card then
        for _, attr in ipairs({
            "Shiny", "IsShiny", "Variant"
        }) do
            local value = card:GetAttribute(attr)
            if value == true or
                (type(value) == "string" and
                value:lower():find("shiny")) then
                isShiny = true
            end
        end
    end

    key = key:gsub("shiny", "")

    if isShiny then
        key = "shiny" .. key
    end

    return VALUES[key], HISTORY[key]
end

local function addPrice(card)
    if not card:IsA("GuiObject") then return end

    local unitName = card:GetAttribute("UnitName")
    if not unitName then return end

    local price, history = getValue(unitName, card)
    if not price then return end

    local label = card:FindFirstChild("TradingHubPrice")

    if not label then
        label = Instance.new("TextLabel")
        label.Name = "TradingHubPrice"
        label.BackgroundColor3 = Color3.fromRGB(20, 20, 25)
        label.BackgroundTransparency = 0.15
        label.TextColor3 = Color3.fromRGB(90, 255, 130)
        label.TextStrokeTransparency = 0.5
        label.TextSize = 12
        label.Font = Enum.Font.GothamBold
        label.Size = UDim2.new(1, -4, 0, 18)
        label.Position = UDim2.new(0, 2, 1, -20)
        label.ZIndex = 100
        label.Parent = card
    end

    label.Text = formatPrice(price)

    if history then
        label.Text = label.Text .. " (" .. history .. ")"
    end
end

local function scan()
    local pg = player:FindFirstChild("PlayerGui")
    if not pg then return end

    -- Ищем карточки не только в трейде,
    -- но и в других окнах инвентаря.
    for _, obj in ipairs(pg:GetDescendants()) do
        if obj:IsA("GuiObject") and
            obj:GetAttribute("UnitName") then
            pcall(addPrice, obj)
        end
    end
end

scan()

local pg = player:WaitForChild("PlayerGui")

pg.DescendantAdded:Connect(function(obj)
    task.wait(0.2)
    if obj:IsA("GuiObject") and
        obj:GetAttribute("UnitName") then
        pcall(addPrice, obj)
    end
end)

while task.wait(2) do
    pcall(scan)
end
