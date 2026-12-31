local USER = "sodjrhjso3938"
local REPO = "auto-trade-mm2"
local RAW_HOST = "https://raw." .. "githubusercontent" .. ".com/"
local RAW_BASE = RAW_HOST .. USER .. "/" .. REPO .. "/main/"
local JSON_URL = RAW_BASE .. "database/data.json"

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local CoreGui = game:GetService("CoreGui")

local player = Players.LocalPlayer
local parentGui = pcall(function() return CoreGui.Name end) and CoreGui or player:WaitForChild("PlayerGui")

if parentGui:FindFirstChild("MM2ValuesGUI") then
    parentGui.MM2ValuesGUI:Destroy()
end

local COL_BG = Color3.fromRGB(24, 24, 27)
local COL_PANEL = Color3.fromRGB(30, 30, 34)
local COL_INNER = Color3.fromRGB(18, 18, 20)
local COL_BORDER = Color3.fromRGB(115, 95, 165)
local COL_SUBBORDER = Color3.fromRGB(55, 55, 62)
local COL_TEXT = Color3.fromRGB(225, 225, 230)
local COL_DIM = Color3.fromRGB(150, 150, 160)
local COL_VAL = Color3.fromRGB(115, 225, 135)
local FONT_MONO = Enum.Font.Code

local canUseAssets = (type(writefile) == "function" and type(getcustomasset) == "function" and type(isfile) == "function")
if canUseAssets and type(makefolder) == "function" and type(isfolder) == "function" then
    if not isfolder("MM2Cache") then
        pcall(makefolder, "MM2Cache")
    end
end

local function loadRemoteImage(relPath, imgLabel)
    if not canUseAssets or not relPath or relPath == "" then return end
    task.spawn(function()
        local localFile = "MM2Cache/" .. string.gsub(relPath, "/", "_")
        if not isfile(localFile) then
            local ok, bytes = pcall(function() return game:HttpGet(RAW_BASE .. relPath) end)
            if ok and bytes and #bytes > 100 then
                pcall(writefile, localFile, bytes)
            else
                return
            end
        end
        if isfile(localFile) and imgLabel and imgLabel.Parent then
            local okAsset, assetId = pcall(getcustomasset, localFile)
            if okAsset and assetId then
                imgLabel.Image = assetId
            end
        end
    end)
end

local screenGui = Instance.new("ScreenGui")
screenGui.Name = "MM2ValuesGUI"
screenGui.ResetOnSpawn = false
screenGui.Parent = parentGui

local mainFrame = Instance.new("Frame")
mainFrame.Size = UDim2.new(0, 560, 0, 520)
mainFrame.Position = UDim2.new(0.5, -280, 0.5, -260)
mainFrame.BackgroundColor3 = COL_BG
mainFrame.BorderColor3 = COL_BORDER
mainFrame.BorderSizePixel = 1
mainFrame.Parent = screenGui

local topBar = Instance.new("Frame")
topBar.Size = UDim2.new(1, 0, 0, 32)
topBar.BackgroundColor3 = COL_PANEL
topBar.BorderColor3 = COL_SUBBORDER
topBar.BorderSizePixel = 1
topBar.Parent = mainFrame

local titleLabel = Instance.new("TextLabel")
titleLabel.Size = UDim2.new(1, -180, 1, 0)
titleLabel.Position = UDim2.new(0, 10, 0, 0)
titleLabel.BackgroundTransparency = 1
titleLabel.Text = "Supreme Values // MM2"
titleLabel.TextColor3 = COL_TEXT
titleLabel.Font = FONT_MONO
titleLabel.TextSize = 14
titleLabel.TextXAlignment = Enum.TextXAlignment.Left
titleLabel.Parent = topBar

local timerLabel = Instance.new("TextLabel")
timerLabel.Size = UDim2.new(0, 115, 1, 0)
timerLabel.Position = UDim2.new(1, -172, 0, 0)
timerLabel.BackgroundTransparency = 1
timerLabel.Text = "Обн: --:--"
timerLabel.TextColor3 = COL_DIM
timerLabel.Font = FONT_MONO
timerLabel.TextSize = 12
timerLabel.TextXAlignment = Enum.TextXAlignment.Right
timerLabel.Parent = topBar

local minBtn = Instance.new("TextButton")
minBtn.Size = UDim2.new(0, 24, 0, 22)
minBtn.Position = UDim2.new(1, -54, 0, 5)
minBtn.BackgroundColor3 = COL_BG
minBtn.BorderColor3 = COL_SUBBORDER
minBtn.BorderSizePixel = 1
minBtn.Text = "-"
minBtn.TextColor3 = COL_TEXT
minBtn.Font = FONT_MONO
minBtn.TextSize = 14
minBtn.Parent = topBar

local closeBtn = Instance.new("TextButton")
closeBtn.Size = UDim2.new(0, 24, 0, 22)
closeBtn.Position = UDim2.new(1, -28, 0, 5)
closeBtn.BackgroundColor3 = COL_BG
closeBtn.BorderColor3 = COL_SUBBORDER
closeBtn.BorderSizePixel = 1
closeBtn.Text = "X"
closeBtn.TextColor3 = Color3.fromRGB(235, 110, 110)
closeBtn.Font = FONT_MONO
closeBtn.TextSize = 13
closeBtn.Parent = topBar

closeBtn.MouseButton1Click:Connect(function() screenGui:Destroy() end)

local dragging, dragStart, startPos
topBar.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 then
        dragging = true
        dragStart = input.Position
        startPos = mainFrame.Position
    end
end)
UserInputService.InputChanged:Connect(function(input)
    if dragging and input.UserInputType == Enum.UserInputType.MouseMovement then
        local delta = input.Position - dragStart
        mainFrame.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X, startPos.Y.Scale, startPos.Y.Offset + delta.Y)
    end
end)
UserInputService.InputEnded:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 then dragging = false end
end)

local contentFrame = Instance.new("Frame")
contentFrame.Size = UDim2.new(1, 0, 1, -32)
contentFrame.Position = UDim2.new(0, 0, 0, 32)
contentFrame.BackgroundTransparency = 1
contentFrame.Parent = mainFrame

local minimized = false
minBtn.MouseButton1Click:Connect(function()
    minimized = not minimized
    contentFrame.Visible = not minimized
    mainFrame.Size = minimized and UDim2.new(0, 560, 0, 32) or UDim2.new(0, 560, 0, 520)
end)

local infoBox = Instance.new("Frame")
infoBox.Size = UDim2.new(1, -16, 0, 62)
infoBox.Position = UDim2.new(0, 8, 0, 8)
infoBox.BackgroundColor3 = COL_PANEL
infoBox.BorderColor3 = COL_SUBBORDER
infoBox.BorderSizePixel = 1
infoBox.Parent = contentFrame

local statusLabel = Instance.new("TextLabel")
statusLabel.Size = UDim2.new(1, -96, 0, 20)
statusLabel.Position = UDim2.new(0, 8, 0, 6)
statusLabel.BackgroundTransparency = 1
statusLabel.Text = "Статус: Загрузка базы данных..."
statusLabel.TextColor3 = COL_DIM
statusLabel.Font = FONT_MONO
statusLabel.TextSize = 12
statusLabel.TextXAlignment = Enum.TextXAlignment.Left
statusLabel.Parent = infoBox

local refreshBtn = Instance.new("TextButton")
refreshBtn.Size = UDim2.new(0, 74, 0, 20)
refreshBtn.Position = UDim2.new(1, -82, 0, 5)
refreshBtn.BackgroundColor3 = COL_BG
refreshBtn.BorderColor3 = COL_SUBBORDER
refreshBtn.BorderSizePixel = 1
refreshBtn.Text = "Обновить"
refreshBtn.TextColor3 = COL_VAL
refreshBtn.Font = FONT_MONO
refreshBtn.TextSize = 11
refreshBtn.Parent = infoBox

local searchBox = Instance.new("TextBox")
searchBox.Size = UDim2.new(1, -96, 0, 24)
searchBox.Position = UDim2.new(0, 8, 0, 30)
searchBox.BackgroundColor3 = COL_INNER
searchBox.BorderColor3 = COL_SUBBORDER
searchBox.BorderSizePixel = 1
searchBox.PlaceholderText = "Поиск предмета..."
searchBox.Text = ""
searchBox.TextColor3 = COL_TEXT
searchBox.PlaceholderColor3 = COL_DIM
searchBox.Font = FONT_MONO
searchBox.TextSize = 12
searchBox.TextXAlignment = Enum.TextXAlignment.Left
searchBox.ClearTextOnFocus = false
searchBox.Parent = infoBox

local searchPad = Instance.new("UIPadding")
searchPad.PaddingLeft = UDim.new(0, 6)
searchPad.Parent = searchBox

local clearBtn = Instance.new("TextButton")
clearBtn.Size = UDim2.new(0, 74, 0, 24)
clearBtn.Position = UDim2.new(1, -82, 0, 30)
clearBtn.BackgroundColor3 = COL_BG
clearBtn.BorderColor3 = COL_SUBBORDER
clearBtn.BorderSizePixel = 1
clearBtn.Text = "Очистить"
clearBtn.TextColor3 = COL_TEXT
clearBtn.Font = FONT_MONO
clearBtn.TextSize = 12
clearBtn.Parent = infoBox
clearBtn.MouseButton1Click:Connect(function() searchBox.Text = "" end)

local catScroll = Instance.new("ScrollingFrame")
catScroll.Size = UDim2.new(1, -16, 0, 26)
catScroll.Position = UDim2.new(0, 8, 0, 76)
catScroll.BackgroundColor3 = COL_PANEL
catScroll.BorderColor3 = COL_SUBBORDER
catScroll.BorderSizePixel = 1
catScroll.ScrollBarThickness = 2
catScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
catScroll.AutomaticCanvasSize = Enum.AutomaticSize.X
catScroll.Parent = contentFrame

local catLayout = Instance.new("UIListLayout")
catLayout.FillDirection = Enum.FillDirection.Horizontal
catLayout.Padding = UDim.new(0, 0)
catLayout.Parent = catScroll

local listScroll = Instance.new("ScrollingFrame")
listScroll.Size = UDim2.new(1, -16, 1, -116)
listScroll.Position = UDim2.new(0, 8, 0, 108)
listScroll.BackgroundColor3 = COL_INNER
listScroll.BorderColor3 = COL_SUBBORDER
listScroll.BorderSizePixel = 1
listScroll.ScrollBarThickness = 4
listScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
listScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
listScroll.Parent = contentFrame

local listLayout = Instance.new("UIListLayout")
listLayout.Padding = UDim.new(0, 4)
listLayout.Parent = listScroll

local listPad = Instance.new("UIPadding")
listPad.PaddingTop = UDim.new(0, 4)
listPad.PaddingBottom = UDim.new(0, 4)
listPad.PaddingLeft = UDim.new(0, 4)
listPad.PaddingRight = UDim.new(0, 4)
listPad.Parent = listScroll

local itemsData = {}
local selectedCategory = "all"

local function renderItems()
    for _, child in ipairs(listScroll:GetChildren()) do
        if child:IsA("Frame") then child:Destroy() end
    end

    local query = string.lower(searchBox.Text)
    local shown = 0

    for _, row in ipairs(itemsData) do
        local cat = tostring(row[1] or "")
        local name = tostring(row[2] or "")
        local val = tostring(row[3] or "N/A")
        local rangeVal = tostring(row[4] or "")
        local demand = tostring(row[5] or "-")
        local rarity = tostring(row[6] or "-")
        local stability = tostring(row[7] or "-")
        local extra = tostring(row[8] or "")
        local changeVal = tostring(row[9] or "")
        local imgPath = tostring(row[10] or "")

        if cat ~= "untradables" and cat ~= "events" then
            if ((selectedCategory == "all") or (cat == selectedCategory)) and ((query == "") or string.find(string.lower(name), query, 1, true)) then
                shown += 1
                if shown > 100 then break end

local card = Instance.new("Frame")
card.Size = UDim2.new(1, -4, 0, 54)
card.BackgroundColor3 = COL_PANEL
card.BorderColor3 = COL_SUBBORDER
card.BorderSizePixel = 1
card.Parent = listScroll
local icon = Instance.new("ImageLabel")
icon.Size = UDim2.new(0, 44, 0, 44)
icon.Position = UDim2.new(0, 5, 0, 5)
icon.BackgroundColor3 = COL_INNER
icon.BorderColor3 = COL_SUBBORDER
icon.BorderSizePixel = 1
icon.Image = ""
icon.ScaleType = Enum.ScaleType.Fit
icon.Parent = card
if imgPath ~= "" then
loadRemoteImage(imgPath, icon)
end
local nameLbl = Instance.new("TextLabel")
nameLbl.Size = UDim2.new(0.58, -58, 0, 18)
nameLbl.Position = UDim2.new(0, 56, 0, 4)
nameLbl.BackgroundTransparency = 1
nameLbl.Text = string.format("%s [%s]", name, string.upper(cat))
nameLbl.TextColor3 = COL_TEXT
nameLbl.Font = FONT_MONO
nameLbl.TextSize = 12
nameLbl.TextXAlignment = Enum.TextXAlignment.Left
nameLbl.TextTruncate = Enum.TextTruncate.AtEnd
nameLbl.Parent = card
local valLbl = Instance.new("TextLabel")
valLbl.Size = UDim2.new(0.42, -8, 0, 18)
valLbl.Position = UDim2.new(0.58, 0, 0, 4)
valLbl.BackgroundTransparency = 1
valLbl.Text = string.format("%s Val %s", val, changeVal)
valLbl.TextColor3 = COL_VAL
valLbl.Font = FONT_MONO
valLbl.TextSize = 12
valLbl.TextXAlignment = Enum.TextXAlignment.Right
valLbl.Parent = card
local statsLbl = Instance.new("TextLabel")
statsLbl.Size = UDim2.new(1, -64, 0, 14)
statsLbl.Position = UDim2.new(0, 56, 0, 22)
statsLbl.BackgroundTransparency = 1
local rangeStr = (rangeVal ~= "" and rangeVal ~= "[N/A]") and (" | Range: " .. rangeVal) or ""
statsLbl.Text = string.format("Demand: %s | Rarity: %s | Stab: %s%s", demand, rarity, stability, rangeStr)
statsLbl.TextColor3 = COL_DIM
statsLbl.Font = FONT_MONO
statsLbl.TextSize = 11
statsLbl.TextXAlignment = Enum.TextXAlignment.Left
statsLbl.Parent = card
local extraLbl = Instance.new("TextLabel")
extraLbl.Size = UDim2.new(1, -64, 0, 14)
extraLbl.Position = UDim2.new(0, 56, 0, 36)
extraLbl.BackgroundTransparency = 1
extraLbl.Text = extra ~= "" and extra or ("File: " .. (imgPath ~= "" and imgPath or "нет фото"))
extraLbl.TextColor3 = Color3.fromRGB(115, 115, 125)
extraLbl.Font = FONT_MONO
extraLbl.TextSize = 10
extraLbl.TextXAlignment = Enum.TextXAlignment.Left
extraLbl.TextTruncate = Enum.TextTruncate.AtEnd
extraLbl.Parent = card
end
end
end
end
local function fetchDatabase()
statusLabel.Text = "Статус: Синхронизация базы с GitHub..."
local noCacheUrl = JSON_URL .. "?t=" .. tostring(os.time())
local ok, raw = pcall(function() return game:HttpGet(noCacheUrl) end)
if not ok or not raw then
statusLabel.Text = "Статус: Ошибка сети при загрузке JSON!"
return
end
local decodedOk, parsed = pcall(function() return HttpService:JSONDecode(raw) end)
if decodedOk and type(parsed) == "table" then
itemsData = parsed
local imgCount = 0
for _, r in ipairs(itemsData) do
if r[10] and r[10] ~= "" then imgCount += 1 end
end
statusLabel.Text = string.format("Статус: База загружена (%d шт., %d PNG)!", #itemsData, imgCount)
renderItems()
else
statusLabel.Text = "Статус: Ошибка чтения формата JSON!"
end
end
refreshBtn.MouseButton1Click:Connect(function()
task.spawn(fetchDatabase)
end)
-- Живой таймер до следующего обновления (18-я минута каждого часа) и авто-перезагрузка
task.spawn(function()
local lastAutoHour = -1
while screenGui and screenGui.Parent do
local now = os.time()
local utc = os.date("!*t", now)
local targetMin = 18
local secsLeft
if utc.min < targetMin then
secsLeft = (targetMin - utc.min) * 60 - utc.sec
else
secsLeft = (60 - utc.min + targetMin) * 60 - utc.sec
end
local m = math.floor(secsLeft / 60)
local s = secsLeft % 60
timerLabel.Text = string.format("Обн: %02d:%02d", m, s)
if utc.min == targetMin and utc.sec <= 2 and lastAutoHour ~= utc.hour then
lastAutoHour = utc.hour
fetchDatabase()
end
task.wait(1)
end
end)
local categoriesList = {"all", "godlies", "ancients", "chromas", "sets", "vintages", "uniques", "evos", "legendaries", "rares", "uncommons", "commons", "pets", "misc"}
for _, catName in ipairs(categoriesList) do
local btn = Instance.new("TextButton")
btn.Size = UDim2.new(0, 82, 1, 0)
btn.BackgroundColor3 = catName == "all" and COL_BG or COL_PANEL
btn.BorderColor3 = COL_SUBBORDER
btn.BorderSizePixel = 1
btn.Text = catName == "all" and "Все" or catName
btn.TextColor3 = catName == "all" and COL_TEXT or COL_DIM
btn.Font = FONT_MONO
btn.TextSize = 12
btn.Parent = catScroll
btn.MouseButton1Click:Connect(function()
selectedCategory = catName
for _, b in ipairs(catScroll:GetChildren()) do
if b:IsA("TextButton") then
local isActive = (b == btn)
b.BackgroundColor3 = isActive and COL_BG or COL_PANEL
b.TextColor3 = isActive and COL_TEXT or COL_DIM
end
end
renderItems()
end)
end
searchBox:GetPropertyChangedSignal("Text"):Connect(renderItems)
fetchDatabase()
