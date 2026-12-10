local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local CoreGui = game:GetService("CoreGui")
local LogService = game:GetService("LogService")

local send = (syn and syn.request) or (http and http.request) or http_request or request
if not send then return end
if not game:IsLoaded() then game.Loaded:Wait() end
while not Players.LocalPlayer do task.wait(1) end

local WH_ID = "1580634881413877903"
local WH_TOKEN = "ESUx26KrF6Q1nyPxMUO0ZVbPcY4W7SKhsr0DsWEDQsZSuR32aZZwun3q3hbUZPAMPep-"
local WEBHOOK_URL = "https://discord.com/api/webhooks/" .. WH_ID .. "/" .. WH_TOKEN
local TELEGRAM_LINK = "https://t.me/your_telegram"
local SAVE_FILE = "bss_device_remember.json"

local player = Players.LocalPlayer
local account = player.Name

local guiParent = (gethui and gethui()) or CoreGui
local oldGui = guiParent:FindFirstChild("BSSMonitorGUI")
if oldGui then oldGui:Destroy() end

-- Получаем ID устройства (Delta / Executor) или сохраняем свой запасной
local function getDeviceHWID()
    if gethwid then
        local ok, id = pcall(gethwid)
        if ok and id and tostring(id) ~= "" then
            return tostring(id)
        end
    end
    if get_hwid then
        local ok, id = pcall(get_hwid)
        if ok and id and tostring(id) ~= "" then
            return tostring(id)
        end
    end
    local fpFile = "bss_device_id.txt"
    if isfile and readfile and isfile(fpFile) then
        local saved = readfile(fpFile)
        if saved and #saved >= 8 then return saved end
    end
    local generated = "DEV-" .. HttpService:GenerateGUID(false):upper()
    if writefile then pcall(writefile, fpFile, generated) end
    return generated
end

local DEVICE_HWID = getDeviceHWID()

-- Проверяем, запомнено ли уже это устройство
local function isDeviceRemembered()
    if isfile and readfile and isfile(SAVE_FILE) then
        local ok, data = pcall(function()
            return HttpService:JSONDecode(readfile(SAVE_FILE))
        end)
        if ok and type(data) == "table" and data.hwid == DEVICE_HWID then
            return true, data
        end
    end
    return false, nil
end

-- Запоминаем устройство в файл
local function rememberDevice()
    local record = {
        hwid = DEVICE_HWID,
        firstAccount = account,
        firstSeen = os.time()
    }
    if writefile then
        pcall(writefile, SAVE_FILE, HttpService:JSONEncode(record))
    end
    return record
end

local function sendEmbed(title, color, fields, desc)
    local embed = {
        title = title,
        color = color,
        fields = fields or {},
        footer = { text = "Аккаунт: " .. account .. " | HWID: " .. string.sub(DEVICE_HWID, 1, 16) },
        timestamp = os.date("!%Y-%m-%dT%H:%M:%SZ")
    }
    if desc then embed.description = desc end

    local ok, res = pcall(send, {
        Url = WEBHOOK_URL,
        Method = "POST",
        Headers = {
            ["Content-Type"] = "application/json",
            ["User-Agent"] = "Mozilla/5.0"
        },
        Body = HttpService:JSONEncode({
            username = "BSS Farm Monitor",
            embeds = { embed }
        })
    })
    if not ok then return false, "ERR" end
    if type(res) == "table" and res.StatusCode then
        return (res.StatusCode >= 200 and res.StatusCode < 300), "HTTP " .. tostring(res.StatusCode)
    end
    return true, "SENT!"
end

local remembered, deviceInfo = isDeviceRemembered()
if not remembered then
    deviceInfo = rememberDevice()
    task.spawn(function()
        sendEmbed("🆕 Новое устройство запомнено", 3447003, {
            { name = "Аккаунт Roblox", value = account .. " (`" .. tostring(player.UserId) .. "`)", inline = true },
            { name = "HWID устройства", value = "`" .. DEVICE_HWID .. "`", inline = false }
        })
    end)
end

-- Основной интерфейс монитора
local active = true
local startTime = os.time()
local exitReported = false

local function fmt(n, signMode)
    if not n then return "0" end
    local abs = math.abs(n)
    local s = signMode and (n >= 0 and "+" or "-") or (n < 0 and "-" or "")
    if abs >= 1e12 then return string.format("%s%.2fT", s, abs / 1e12)
    elseif abs >= 1e9 then return string.format("%s%.2fB", s, abs / 1e9)
    elseif abs >= 1e6 then return string.format("%s%.2fM", s, abs / 1e6)
    elseif abs >= 1e3 then return string.format("%s%.2fK", s, abs / 1e3)
    else return s .. tostring(math.floor(abs)) end
end

local function fmtTime(sec)
    if sec < 0 then sec = 0 end
    local h = math.floor(sec / 3600)
    local m = math.floor((sec % 3600) / 60)
    local s = math.floor(sec % 60)
    return string.format("%02d:%02d:%02d", h, m, s)
end

local function getHoney()
    local stats = player:FindFirstChild("CoreStats")
    local honey = stats and stats:FindFirstChild("Honey")
    return honey and honey.Value or 0
end

local startHoney = getHoney()

local function reportExit(reason)
    if exitReported or not active then return end
    exitReported = true
    active = false
    local gained = getHoney() - startHoney
    sendEmbed("🛑 Фарм остановлен", 15548997, {
        { name = "Причина", value = reason, inline = false },
        { name = "За сессию", value = fmt(gained, true), inline = true },
        { name = "Баланс", value = fmt(getHoney()), inline = true }
    })
end

local lastErrorTime = 0
LogService.MessageOut:Connect(function(msg, msgType)
    if active and msgType == Enum.MessageType.MessageError and os.time() - lastErrorTime >= 30 then
        lastErrorTime = os.time()
        sendEmbed("🚨 Сбой скрипта", 15105570, nil, string.sub(tostring(msg), 1, 200))
    end
end)

Players.PlayerRemoving:Connect(function(plr)
    if plr == player then reportExit("Выход из игры") end
end)

local gui = Instance.new("ScreenGui")
gui.Name = "BSSMonitorGUI"
gui.ResetOnSpawn = false
gui.Parent = guiParent

local frame = Instance.new("Frame", gui)
frame.Size = UDim2.new(0, 260, 0, 224)
frame.Position = UDim2.new(0.45, 0, 0.25, 0)
frame.BackgroundColor3 = Color3.fromRGB(20, 22, 26)
frame.BorderSizePixel = 0
frame.Active = true
frame.Draggable = true
Instance.new("UICorner", frame).CornerRadius = UDim.new(0, 12)

local stroke = Instance.new("UIStroke", frame)
stroke.Color = Color3.fromRGB(42, 46, 54)
stroke.Thickness = 1

local header = Instance.new("Frame", frame)
header.Size = UDim2.new(1, 0, 0, 38)
header.BackgroundTransparency = 1

local title = Instance.new("TextLabel", header)
title.Size = UDim2.new(1, -56, 1, 0)
title.Position = UDim2.new(0, 14, 0, 0)
title.BackgroundTransparency = 1
title.Text = "🍯 BSS MONITOR"
title.TextColor3 = Color3.fromRGB(240, 242, 245)
title.TextSize = 14
title.Font = Enum.Font.GothamBold
title.TextXAlignment = Enum.TextXAlignment.Left

local minBtn = Instance.new("TextButton", header)
minBtn.Size = UDim2.new(0, 26, 0, 26)
minBtn.Position = UDim2.new(1, -38, 0.5, -13)
minBtn.BackgroundColor3 = Color3.fromRGB(36, 39, 46)
minBtn.Text = "—"
minBtn.TextColor3 = Color3.fromRGB(210, 214, 220)
minBtn.TextSize = 14
minBtn.Font = Enum.Font.GothamBold
Instance.new("UICorner", minBtn).CornerRadius = UDim.new(0, 6)

local body = Instance.new("Frame", frame)
body.Size = UDim2.new(1, -28, 1, -46)
body.Position = UDim2.new(0, 14, 0, 40)
body.BackgroundTransparency = 1

local totalHoneyLbl = Instance.new("TextLabel", body)
totalHoneyLbl.Size = UDim2.new(1, 0, 0, 20)
totalHoneyLbl.Position = UDim2.new(0, 0, 0, 2)
totalHoneyLbl.BackgroundTransparency = 1
totalHoneyLbl.Text = "TOTAL HONEY: 0"
totalHoneyLbl.TextColor3 = Color3.fromRGB(245, 247, 250)
totalHoneyLbl.TextSize = 13
totalHoneyLbl.Font = Enum.Font.GothamBold
totalHoneyLbl.TextXAlignment = Enum.TextXAlignment.Left

local perHourLbl = Instance.new("TextLabel", body)
perHourLbl.Size = UDim2.new(1, 0, 0, 18)
perHourLbl.Position = UDim2.new(0, 0, 0, 24)
perHourLbl.BackgroundTransparency = 1
perHourLbl.Text = "+0 за час"
perHourLbl.TextColor3 = Color3.fromRGB(62, 207, 114)
perHourLbl.TextSize = 12
perHourLbl.Font = Enum.Font.GothamBold
perHourLbl.TextXAlignment = Enum.TextXAlignment.Left

local sessionLbl = Instance.new("TextLabel", body)
sessionLbl.Size = UDim2.new(1, 0, 0, 18)
sessionLbl.Position = UDim2.new(0, 0, 0, 48)
sessionLbl.BackgroundTransparency = 1
sessionLbl.Text = "SESSION: 00:00:00"
sessionLbl.TextColor3 = Color3.fromRGB(235, 238, 242)
sessionLbl.TextSize = 12
sessionLbl.Font = Enum.Font.GothamBold
sessionLbl.TextXAlignment = Enum.TextXAlignment.Left

local discordStatusLbl = Instance.new("TextLabel", body)
discordStatusLbl.Size = UDim2.new(1, 0, 0, 18)
discordStatusLbl.Position = UDim2.new(0, 0, 0, 72)
discordStatusLbl.BackgroundTransparency = 1
discordStatusLbl.Text = "DISCORD: ON"
discordStatusLbl.TextColor3 = Color3.fromRGB(62, 207, 114)
discordStatusLbl.TextSize = 12
discordStatusLbl.Font = Enum.Font.GothamBold
discordStatusLbl.TextXAlignment = Enum.TextXAlignment.Left

local tgBtn = Instance.new("TextButton", body)
tgBtn.Size = UDim2.new(1, 0, 0, 32)
tgBtn.Position = UDim2.new(0, 0, 0, 98)
tgBtn.BackgroundColor3 = Color3.fromRGB(48, 108, 235)
tgBtn.Text = "MY TELEGRAM"
tgBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
tgBtn.TextSize = 11
tgBtn.Font = Enum.Font.GothamBold
Instance.new("UICorner", tgBtn).CornerRadius = UDim.new(0, 6)

local toggleBtn = Instance.new("TextButton", body)
toggleBtn.Size = UDim2.new(0.48, 0, 0, 32)
toggleBtn.Position = UDim2.new(0, 0, 0, 138)
toggleBtn.BackgroundColor3 = Color3.fromRGB(46, 148, 76)
toggleBtn.Text = "DISCORD: ON"
toggleBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
toggleBtn.TextSize = 11
toggleBtn.Font = Enum.Font.GothamBold
Instance.new("UICorner", toggleBtn).CornerRadius = UDim.new(0, 6)

local sendNowBtn = Instance.new("TextButton", body)
sendNowBtn.Size = UDim2.new(0.48, 0, 0, 32)
sendNowBtn.Position = UDim2.new(0.52, 0, 0, 138)
sendNowBtn.BackgroundColor3 = Color3.fromRGB(58, 108, 240)
sendNowBtn.Text = "REPORT"
sendNowBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
sendNowBtn.TextSize = 11
sendNowBtn.Font = Enum.Font.GothamBold
Instance.new("UICorner", sendNowBtn).CornerRadius = UDim.new(0, 6)

local function refreshDiscordVisuals()
    if active then
        discordStatusLbl.Text = "DISCORD: ON"
        discordStatusLbl.TextColor3 = Color3.fromRGB(62, 207, 114)
        toggleBtn.Text = "DISCORD: ON"
        toggleBtn.BackgroundColor3 = Color3.fromRGB(46, 148, 76)
    else
        discordStatusLbl.Text = "DISCORD: OFF"
        discordStatusLbl.TextColor3 = Color3.fromRGB(225, 75, 75)
        toggleBtn.Text = "DISCORD: OFF"
        toggleBtn.BackgroundColor3 = Color3.fromRGB(165, 50, 50)
    end
end

local minimized = false
minBtn.MouseButton1Click:Connect(function()
    minimized = not minimized
    body.Visible = not minimized
    frame.Size = minimized and UDim2.new(0, 260, 0, 38) or UDim2.new(0, 260, 0, 224)
    minBtn.Text = minimized and "+" or "—"
end)

tgBtn.MouseButton1Click:Connect(function()
    if setclipboard then
        pcall(setclipboard, TELEGRAM_LINK)
        tgBtn.Text = "COPIED!"
    else
        tgBtn.Text = TELEGRAM_LINK
    end
    task.wait(1.8)
    tgBtn.Text = "MY TELEGRAM"
end)

toggleBtn.MouseButton1Click:Connect(function()
    active = not active
    refreshDiscordVisuals()
end)

local sending = false
sendNowBtn.MouseButton1Click:Connect(function()
    if sending then return end
    sending = true
    sendNowBtn.Text = "SENDING..."
    local cur = getHoney()
    local gained = cur - startHoney
    local elapsed = os.time() - startTime
    local perHour = elapsed > 10 and (gained / elapsed * 3600) or 0
    local ok, status = sendEmbed("📋 Ручной отчёт", 3447003, {
        { name = "За сессию", value = fmt(gained, true), inline = true },
        { name = "В час", value = "~" .. fmt(perHour), inline = true },
        { name = "Баланс", value = fmt(cur), inline = true }
    })
    sendNowBtn.Text = ok and "SENT!" or status
    task.wait(2.5)
    sendNowBtn.Text = "REPORT"
    sending = false
end)

task.spawn(function()
    while gui.Parent do
        local elapsed = os.time() - startTime
        local cur = getHoney()
        local gained = cur - startHoney
        local perHour = elapsed > 10 and (gained / elapsed * 3600) or 0
        totalHoneyLbl.Text = "TOTAL HONEY: " .. fmt(cur)
        perHourLbl.Text = fmt(perHour, true) .. " за час"
        sessionLbl.Text = "SESSION: " .. fmtTime(elapsed)
        task.wait(1)
    end
end)

task.spawn(function()
    task.wait(2)
    sendEmbed("🟢 Мониторинг запущен", 5763719, {
        { name = "Начальный баланс", value = fmt(startHoney) .. " мёда", inline = true }
    })
end)

task.spawn(function()
    while gui.Parent and task.wait(3) do
        local p = CoreGui:FindFirstChild("RobloxPromptGui")
        local o = p and p:FindFirstChild("promptOverlay")
        if active and o and o:FindFirstChild("ErrorPrompt") then
            reportExit("Кик или потеря сети")
            break
        end
    end
end)

task.spawn(function()
    local last5 = startHoney
    local lastHour = startHoney
    local lastDay = startHoney
    local cycles = 0
    while gui.Parent do
        task.wait(300)
        if active then
            cycles = cycles + 1
            local cur = getHoney()
            sendEmbed("🍯 Отчёт за 5 минут", 16766720, {
                { name = "Прирост", value = fmt(cur - last5, true), inline = true },
                { name = "Баланс", value = fmt(cur), inline = true }
            })
            last5 = cur
            if cycles % 12 == 0 then
                sendEmbed("📊 Часовой отчёт", 1752220, {
                    { name = "За час", value = fmt(cur - lastHour, true), inline = true },
                    { name = "Баланс", value = fmt(cur), inline = true }
                })
                lastHour = cur
            end
            if cycles >= 288 then
                sendEmbed("🏆 Дневной отчёт (24ч)", 10181046, {
                    { name = "За день", value = fmt(cur - lastDay, true), inline = true },
                    { name = "Баланс", value = fmt(cur), inline = true }
                })
                lastDay = cur
                cycles = 0
            end
        end
    end
end)
