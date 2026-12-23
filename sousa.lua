--[[
    ZERO HUB v4 — Luau / Rayfield
    · Aimbot (hold button mobile + right-click PC)
    · Silent Aim (auto-detecta fire remote, 3 heurísticas de direção)
    · Speed · Fly (D-pad mobile, sem WASD) · Teleport to nearest
    · Pull Weapons (clone ReplicatedStorage + move Workspace + equip remote)
    · Scanner com classificação automática (fire / equip / move)
]]

-- ============================================================
-- OVERLAY DE ERRO
-- ============================================================
local function showErrorOverlay(msg)
    pcall(function()
        local parent = (gethui and gethui()) or game:GetService("CoreGui") or game.Players.LocalPlayer:WaitForChild("PlayerGui")
        local sg = Instance.new("ScreenGui")
        sg.Name = "ZeroHubError"; sg.ResetOnSpawn = false; sg.IgnoreGuiInset = true
        sg.Parent = parent
        local lbl = Instance.new("TextLabel")
        lbl.Size = UDim2.new(1, -40, 0, 320); lbl.Position = UDim2.new(0, 20, 0, 20)
        lbl.BackgroundColor3 = Color3.fromRGB(40, 0, 0); lbl.BorderSizePixel = 0
        lbl.TextColor3 = Color3.fromRGB(255, 120, 120); lbl.TextSize = 13
        lbl.Font = Enum.Font.Code; lbl.TextWrapped = true
        lbl.TextXAlignment = Enum.TextXAlignment.Left; lbl.TextYAlignment = Enum.TextYAlignment.Top
        lbl.Text = "[ZERO HUB] Erro:\n\n" .. tostring(msg)
        lbl.Parent = sg
    end)
    warn("[ZERO HUB] " .. tostring(msg))
end

local ok, err = pcall(function()

local Players          = game:GetService("Players")
local RunService       = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace        = game:GetService("Workspace")
local RepStorage       = game:GetService("ReplicatedStorage")
local LocalPlayer      = Players.LocalPlayer
local Camera           = Workspace.CurrentCamera

-- ============================================================
-- HTTP
-- ============================================================
local function httpGet(url)
    if game and game.HttpGet then
        local ok1, res = pcall(game.HttpGet, game, url)
        if ok1 and type(res) == "string" and #res > 0 then return res end
    end
    if syn and syn.request then
        local ok2, res = pcall(syn.request, { Url = url, Method = "GET" })
        if ok2 and res and res.Body then return res.Body end
    end
    if request then
        local ok3, res = pcall(request, { Url = url, Method = "GET" })
        if ok3 and res and res.Body then return res.Body end
    end
    if http_request then
        local ok4, res = pcall(http_request, { Url = url, Method = "GET" })
        if ok4 and res and res.Body then return res.Body end
    end
    return nil
end

-- ============================================================
-- CONFIG
-- ============================================================
getgenv().ZeroHub = {
    -- Aimbot
    aimEnabled = false, aimPart = "Head", aimFov = 120, aimSmooth = 0.18,
    aimMode = "hold",  -- "hold" (botão na tela) ou "toggle" (sempre)
    -- Silent Aim
    silentEnabled = false, silentPart = "Head", silentFov = 200,
    silentLimitDetected = false, autoEnableSilent = true, silentShowTarget = true,
    -- ESP
    espBox = false, espChams = false, espName = false,
    espColor = Color3.fromRGB(0, 255, 140), espMaxDist = 800,
    -- Movement
    speedEnabled = false, speedValue = 60,
    flyEnabled = false, flySpeed = 80,
    -- Scanner
    scannerEnabled = false, scannerConsole = false,
    -- Auto-detect
    detectedFireRemote = nil, detectedEquipRemote = nil,
    equipStringSamples = {},
}
local CFG = getgenv().ZeroHub
getgenv().ZeroHubRemotes = {}

-- ============================================================
-- UTILS
-- ============================================================
local function isAlive(plr)
    local char = plr.Character
    if not char then return false end
    local hum = char:FindFirstChildOfClass("Humanoid")
    return hum ~= nil and hum.Health > 0
end

local function isTeammate(plr)
    if plr == LocalPlayer then return true end
    local t = LocalPlayer.Team
    return t ~= nil and plr.Team == t
end

local function getAimPart(char, name)
    if not char then return nil end
    if name == "Head" then return char:FindFirstChild("Head") end
    if name == "Chest" then
        return char:FindFirstChild("UpperTorso") or char:FindFirstChild("Torso")
    end
    if name == "Neck" then
        local h, t = char:FindFirstChild("Head"),
                     char:FindFirstChild("UpperTorso") or char:FindFirstChild("Torso")
        if h and t then return { Position = (h.Position + t.Position) * 0.5 } end
        return h
    end
    return char:FindFirstChild("Head")
end

local function aimPosition(char, name)
    local p = getAimPart(char, name)
    return p and p.Position or nil
end

local function getClosestTarget(fov, partName)
    local center = Vector2.new(Camera.ViewportSize.X * 0.5, Camera.ViewportSize.Y * 0.5)
    local best, bestDist = nil, math.huge
    for _, plr in ipairs(Players:GetPlayers()) do
        if plr ~= LocalPlayer and not isTeammate(plr) and isAlive(plr) then
            local char = plr.Character
            local pos = aimPosition(char, partName)
            if pos then
                local s, on = Camera:WorldToViewportPoint(pos)
                if on and s.Z > 0 then
                    local d = (Vector2.new(s.X, s.Y) - center).Magnitude
                    if d <= fov and d < bestDist then
                        bestDist = d
                        best = { Player = plr, Character = char, Position = pos }
                    end
                end
            end
        end
    end
    return best
end

-- ============================================================
-- SCANNER — classificação automática
-- ============================================================
local remoteStats = {}
local scannerGui, scannerList, scannerFilter
local scannerOpen = false

local function analyzeArgs(args)
    local out = { hasVec = false, vecCount = 0, hasStr = false, hasCfr = false, hasInst = false }
    for _, v in ipairs(args) do
        local t = typeof(v)
        if t == "Vector3" then out.hasVec = true; out.vecCount = out.vecCount + 1
        elseif t == "string" then out.hasStr = true
        elseif t == "CFrame" then out.hasCfr = true
        elseif t == "Instance" then out.hasInst = true
        end
    end
    return out
end

local function recordRemote(remote, args)
    local s = remoteStats[remote]
    if not s then
        s = {
            remote = remote, name = remote.Name, path = remote:GetFullName(),
            className = remote.ClassName, count = 0,
            vecHits = 0, strHits = 0, cfrHits = 0, instHits = 0,
            lastArgs = args, strSamples = {},
        }
        remoteStats[remote] = s
        table.insert(getgenv().ZeroHubRemotes, s)
    end
    s.count = s.count + 1
    s.lastArgs = args
    local a = analyzeArgs(args)
    if a.hasVec then s.vecHits = s.vecHits + 1 end
    if a.hasStr then s.strHits = s.strHits + 1 end
    if a.hasCfr then s.cfrHits = s.cfrHits + 1 end
    if a.hasInst then s.instHits = s.instHits + 1 end
    for _, v in ipairs(args) do
        if type(v) == "string" and #v < 100 then s.strSamples[v] = true end
    end
    return s
end

local function classifyRemote(s)
    local n = s.count
    if n < 1 then return "unknown" end
    local vecRatio = s.vecHits / n
    local strRatio = s.strHits / n
    local cfrRatio = s.cfrHits / n
    if vecRatio > 0.5 and n >= 3 then
        if cfrRatio > 0.5 then return "move" end
        return "fire"
    end
    if strRatio > 0.5 then return "equip" end
    if cfrRatio > 0.5 then return "move" end
    return "unknown"
end

local autoDetect -- forward para hook
autoDetect = function()
    if not Rayfield then return end
    local bestFire, bestFireScore = nil, 0
    local bestEquip, bestEquipScore = nil, 0
    for _, s in pairs(remoteStats) do
        local cls = classifyRemote(s)
        if cls == "fire" then
            local score = s.count * (s.vecHits / s.count)
            if score > bestFireScore then bestFire, bestFireScore = s, score end
        elseif cls == "equip" then
            local score = s.count * (s.strHits / s.count)
            if score > bestEquipScore then bestEquip, bestEquipScore = s, score end
        end
    end
    if bestFire and bestFire.remote ~= CFG.detectedFireRemote then
        CFG.detectedFireRemote = bestFire.remote
        pcall(function()
            Rayfield:Notify({ Title = "Fire remote detectado", Content = bestFire.path, Duration = 4 })
        end)
        if CFG.autoEnableSilent then CFG.silentEnabled = true end
    end
    if bestEquip and bestEquip.remote ~= CFG.detectedEquipRemote then
        CFG.detectedEquipRemote = bestEquip.remote
        CFG.equipStringSamples = bestEquip.strSamples
        pcall(function()
            Rayfield:Notify({ Title = "Equip remote detectado", Content = bestEquip.path, Duration = 4 })
        end)
    end
end

local function scanRemotes()
    getgenv().ZeroHubRemotes = {}
    for _, obj in ipairs(game:GetDescendants()) do
        if obj:IsA("RemoteEvent") or obj:IsA("RemoteFunction") or obj:IsA("UnreliableRemoteEvent") then
            local s = remoteStats[obj]
            if not s then
                s = {
                    remote = obj, name = obj.Name, path = obj:GetFullName(),
                    className = obj.ClassName, count = 0,
                    vecHits = 0, strHits = 0, cfrHits = 0, instHits = 0,
                    lastArgs = nil, strSamples = {},
                }
                remoteStats[obj] = s
            end
            table.insert(getgenv().ZeroHubRemotes, s)
        end
    end
end

local function refreshScannerUI()
    if not scannerList then return end
    for _, c in ipairs(scannerList:GetChildren()) do
        if c:IsA("Frame") then c:Destroy() end
    end
    local filter = scannerFilter and string.lower(scannerFilter.Text or "") or ""
    local list = getgenv().ZeroHubRemotes or {}
    local sortable = {}
    for _, s in ipairs(list) do table.insert(sortable, s) end
    table.sort(sortable, function(a, b) return (a.count or 0) > (b.count or 0) end)

    for _, s in ipairs(sortable) do
        local hay = string.lower(s.name .. " " .. s.path)
        if filter == "" or string.find(hay, filter, 1, true) then
            local cls = classifyRemote(s)
            local clsColor = Color3.fromRGB(180, 180, 190)
            if cls == "fire" then clsColor = Color3.fromRGB(255, 80, 80)
            elseif cls == "equip" then clsColor = Color3.fromRGB(80, 180, 255)
            elseif cls == "move" then clsColor = Color3.fromRGB(255, 200, 80) end

            local row = Instance.new("Frame")
            row.Size = UDim2.new(1, -10, 0, 46)
            row.BackgroundColor3 = Color3.fromRGB(24, 24, 32)
            row.BorderSizePixel = 0
            row.Parent = scannerList

            local title = Instance.new("TextLabel")
            title.Size = UDim2.new(1, -90, 0, 22)
            title.Position = UDim2.new(0, 6, 0, 3)
            title.BackgroundTransparency = 1
            title.Text = string.format("[%s] %s (%d) %s", s.className, s.name, s.count or 0, cls:upper())
            title.TextColor3 = clsColor
            title.TextXAlignment = Enum.TextXAlignment.Left
            title.TextSize = 13
            title.Font = Enum.Font.Code
            title.Parent = row

            local path = Instance.new("TextLabel")
            path.Size = UDim2.new(1, -90, 0, 18)
            path.Position = UDim2.new(0, 6, 0, 24)
            path.BackgroundTransparency = 1
            path.Text = s.path
            path.TextColor3 = Color3.fromRGB(180, 180, 190)
            path.TextXAlignment = Enum.TextXAlignment.Left
            path.TextSize = 11
            path.Font = Enum.Font.Code
            path.Parent = row

            local copyBtn = Instance.new("TextButton")
            copyBtn.Size = UDim2.new(0, 76, 0, 28)
            copyBtn.Position = UDim2.new(1, -82, 0.5, -14)
            copyBtn.BackgroundColor3 = Color3.fromRGB(0, 120, 90)
            copyBtn.BorderSizePixel = 0
            copyBtn.Text = "Copiar"
            copyBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
            copyBtn.TextSize = 12
            copyBtn.Font = Enum.Font.GothamBold
            copyBtn.Parent = row
            copyBtn.MouseButton1Click:Connect(function()
                if setclipboard then setclipboard(s.path) end
            end)
        end
    end
end

local function buildScannerUI()
    scannerGui = Instance.new("ScreenGui")
    scannerGui.Name = "ZeroScannerUI"
    scannerGui.ResetOnSpawn = false
    scannerGui.IgnoreGuiInset = true
    local okp = pcall(function() scannerGui.Parent = game:GetService("CoreGui") end)
    if not okp then
        pcall(function() scannerGui.Parent = (gethui and gethui()) or LocalPlayer:WaitForChild("PlayerGui") end)
    end
    local main = Instance.new("Frame")
    main.Size = UDim2.new(0, 560, 0, 420)
    main.Position = UDim2.new(0.5, -280, 0.5, -210)
    main.BackgroundColor3 = Color3.fromRGB(16, 16, 22)
    main.BorderSizePixel = 0
    main.Parent = scannerGui

    local title = Instance.new("TextLabel")
    title.Size = UDim2.new(1, 0, 0, 34)
    title.BackgroundColor3 = Color3.fromRGB(24, 24, 32)
    title.BorderSizePixel = 0
    title.Text = "  ZERO HUB — Remote Scanner"
    title.TextColor3 = Color3.fromRGB(0, 255, 140)
    title.TextXAlignment = Enum.TextXAlignment.Left
    title.TextSize = 14
    title.Font = Enum.Font.GothamBold
    title.Parent = main

    local close = Instance.new("TextButton")
    close.Size = UDim2.new(0, 34, 0, 34)
    close.Position = UDim2.new(1, -34, 0, 0)
    close.BackgroundColor3 = Color3.fromRGB(180, 40, 40)
    close.BorderSizePixel = 0
    close.Text = "X"
    close.TextColor3 = Color3.fromRGB(255, 255, 255)
    close.TextSize = 14
    close.Font = Enum.Font.GothamBold
    close.Parent = title
    close.MouseButton1Click:Connect(function()
        scannerGui.Enabled = false
        scannerOpen = false
    end)

    scannerFilter = Instance.new("TextBox")
    scannerFilter.Size = UDim2.new(1, -20, 0, 30)
    scannerFilter.Position = UDim2.new(0, 10, 0, 42)
    scannerFilter.BackgroundColor3 = Color3.fromRGB(28, 28, 36)
    scannerFilter.BorderSizePixel = 0
    scannerFilter.PlaceholderText = "Filtrar..."
    scannerFilter.Text = ""
    scannerFilter.TextColor3 = Color3.fromRGB(230, 230, 240)
    scannerFilter.TextSize = 13
    scannerFilter.Font = Enum.Font.Code
    scannerFilter.Parent = main
    scannerFilter:GetPropertyChangedSignal("Text"):Connect(refreshScannerUI)

    local refresh = Instance.new("TextButton")
    refresh.Size = UDim2.new(0, 90, 0, 30)
    refresh.Position = UDim2.new(1, -100, 0, 78)
    refresh.BackgroundColor3 = Color3.fromRGB(0, 110, 90)
    refresh.BorderSizePixel = 0
    refresh.Text = "Atualizar"
    refresh.TextColor3 = Color3.fromRGB(255, 255, 255)
    refresh.TextSize = 12
    refresh.Font = Enum.Font.GothamBold
    refresh.Parent = main
    refresh.MouseButton1Click:Connect(function()
        scanRemotes(); refreshScannerUI()
    end)

    local scroll = Instance.new("ScrollingFrame")
    scroll.Size = UDim2.new(1, -20, 1, -120)
    scroll.Position = UDim2.new(0, 10, 0, 114)
    scroll.BackgroundColor3 = Color3.fromRGB(12, 12, 18)
    scroll.BorderSizePixel = 0
    scroll.ScrollBarThickness = 6
    scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
    scroll.CanvasSize = UDim2.new(0, 0, 0, 0)
    scroll.Parent = main
    scannerList = scroll
end

local function toggleScannerUI()
    if not scannerGui then buildScannerUI() end
    scannerOpen = not scannerOpen
    scannerGui.Enabled = scannerOpen
    if scannerOpen then scanRemotes(); refreshScannerUI() end
end

scanRemotes()

-- ============================================================
-- RAYFIELD
-- ============================================================
local Rayfield
do
    local candidates = {
        "https://sirius.menu/rayfield",
        "https://raw.githubusercontent.com/SiriusSoftwareLtd/Rayfield/main/init.lua",
    }
    local lastErr
    for _, url in ipairs(candidates) do
        local src = httpGet(url)
        if src and #src > 0 then
            local fn, cErr = loadstring(src)
            if fn then
                local ok2, res = pcall(fn)
                if ok2 and type(res) == "table" and res.CreateWindow then
                    Rayfield = res; break
                else
                    lastErr = "[ZERO HUB] Rayfield inválido (" .. url .. ") -> " .. tostring(res)
                end
            else
                lastErr = "[ZERO HUB] loadstring falhou em " .. url .. " -> " .. tostring(cErr)
            end
        else
            lastErr = "[ZERO HUB] HttpGet retornou vazio em " .. url
        end
    end
    if not Rayfield then error(lastErr or "[ZERO HUB] Rayfield não carregou") end
end

local function notify(title, content, duration)
    pcall(function()
        if Rayfield and Rayfield.Notify then
            Rayfield:Notify({ Title = title, Content = content, Duration = duration or 4 })
        end
    end)
end

-- ============================================================
-- WINDOW + TABS
-- ============================================================
local Window = Rayfield:CreateWindow({
    Name = "ZERO HUB",
    LoadingTitle = "ZERO HUB",
    LoadingSubtitle = "carregando",
    ConfigurationSaving = { Enabled = false },
})

local function makeTab(name, icon)
    local okT, tab = pcall(function() return Window:CreateTab(name, icon) end)
    if okT and tab then return tab end
    local okT2, tab2 = pcall(function() return Window:CreateTab({ Name = name, Icon = icon }) end)
    if okT2 and tab2 then return tab2 end
    error("[ZERO HUB] CreateTab falhou para '" .. name .. "' -> " .. tostring(tab))
end

local AimTab    = makeTab("Aimbot",       "crosshair")
local SilentTab = makeTab("Silent Aim",   "target")
local EspTab    = makeTab("ESP",          "eye")
local MoveTab   = makeTab("Movement",     "wind")
local WpnTab    = makeTab("Weapons",      "sword")
local ScanTab   = makeTab("Scanner",      "radio")

-- ============================================================
-- AIMBOT TAB
-- ============================================================
AimTab:CreateSection("Camera Aim (mobile: use botão AIM)")
AimTab:CreateToggle({ Name = "Ativar Aimbot", CurrentValue = false, Flag = "aimEnabled",
    Callback = function(v) CFG.aimEnabled = v end })
AimTab:CreateDropdown({ Name = "Modo", Options = { "hold", "toggle" },
    CurrentOption = { "hold" }, MultipleOptions = false, Flag = "aimMode",
    Callback = function(o) local v = o[1] or o; CFG.aimMode = tostring(v) end })
AimTab:CreateDropdown({ Name = "Parte alvo", Options = { "Head", "Neck", "Chest" },
    CurrentOption = { "Head" }, MultipleOptions = false, Flag = "aimPart",
    Callback = function(o) local v = o[1] or o; CFG.aimPart = tostring(v) end })
AimTab:CreateSlider({ Name = "FOV (px)", Range = { 40, 600 }, Increment = 5, Suffix = "px",
    CurrentValue = 120, Flag = "aimFov", Callback = function(v) CFG.aimFov = v end })
AimTab:CreateSlider({ Name = "Suavidade", Range = { 0.05, 1 }, Increment = 0.01,
    CurrentValue = 0.18, Flag = "aimSmooth", Callback = function(v) CFG.aimSmooth = v end })

-- ============================================================
-- SILENT AIM TAB
-- ============================================================
SilentTab:CreateSection("Silent Aim — sem mover câmera")
SilentTab:CreateToggle({ Name = "Ativar Silent Aim", CurrentValue = false, Flag = "silentEnabled",
    Callback = function(v) CFG.silentEnabled = v end })
SilentTab:CreateDropdown({ Name = "Parte alvo", Options = { "Head", "Neck", "Chest" },
    CurrentOption = { "Head" }, MultipleOptions = false, Flag = "silentPart",
    Callback = function(o) local v = o[1] or o; CFG.silentPart = tostring(v) end })
SilentTab:CreateSlider({ Name = "FOV (px)", Range = { 40, 800 }, Increment = 10, Suffix = "px",
    CurrentValue = 200, Flag = "silentFov", Callback = function(v) CFG.silentFov = v end })
SilentTab:CreateToggle({ Name = "Só no fire remote detectado", CurrentValue = false,
    Flag = "silentLimitDetected", Callback = function(v) CFG.silentLimitDetected = v end })
SilentTab:CreateToggle({ Name = "Auto-ativar ao detectar", CurrentValue = true,
    Flag = "autoEnableSilent", Callback = function(v) CFG.autoEnableSilent = v end })
SilentTab:CreateToggle({ Name = "Mostrar alvo atual", CurrentValue = true,
    Flag = "silentShowTarget", Callback = function(v) CFG.silentShowTarget = v end })
SilentTab:CreateButton({ Name = "Ver fire remote detectado", Callback = function()
    if CFG.detectedFireRemote then
        notify("Fire remote", CFG.detectedFireRemote:GetFullName(), 6)
    else
        notify("Fire remote", "Ainda não detectado. Dispare uma vez no jogo.", 4)
    end
end })

-- ============================================================
-- ESP TAB
-- ============================================================
EspTab:CreateSection("Visual")
EspTab:CreateToggle({ Name = "ESP Box", CurrentValue = false, Flag = "espBox",
    Callback = function(v) CFG.espBox = v end })
EspTab:CreateToggle({ Name = "ESP Chams", CurrentValue = false, Flag = "espChams",
    Callback = function(v) CFG.espChams = v end })
EspTab:CreateToggle({ Name = "ESP Nome + Distância", CurrentValue = false, Flag = "espName",
    Callback = function(v) CFG.espName = v end })
EspTab:CreateColorPicker({ Name = "Cor do ESP", Color = Color3.fromRGB(0, 255, 140),
    Flag = "espColor", Callback = function(c) CFG.espColor = c end })
EspTab:CreateSlider({ Name = "Distância máxima (studs)", Range = { 100, 2000 }, Increment = 50,
    Suffix = "studs", CurrentValue = 800, Flag = "espMaxDist",
    Callback = function(v) CFG.espMaxDist = v end })

-- ============================================================
-- MOVEMENT TAB
-- ============================================================
MoveTab:CreateSection("Speed")
MoveTab:CreateToggle({ Name = "Ativar Speed", CurrentValue = false, Flag = "speedEnabled",
    Callback = function(v) CFG.speedEnabled = v end })
MoveTab:CreateSlider({ Name = "WalkSpeed", Range = { 16, 500 }, Increment = 2,
    CurrentValue = 60, Flag = "speedValue", Callback = function(v) CFG.speedValue = v end })

MoveTab:CreateSection("Fly (mobile — D-pad na tela)")
MoveTab:CreateToggle({ Name = "Ativar Fly", CurrentValue = false, Flag = "flyEnabled",
    Callback = function(v) CFG.flyEnabled = v end })
MoveTab:CreateSlider({ Name = "Velocidade do Fly", Range = { 20, 400 }, Increment = 10,
    CurrentValue = 80, Flag = "flySpeed", Callback = function(v) CFG.flySpeed = v end })

MoveTab:CreateSection("Teleport")
MoveTab:CreateButton({ Name = "Teleport em cima do alvo mais próximo", Callback = function()
    local target = getClosestTarget(9999, "Head")
    if not target then notify("Teleport", "Nenhum alvo vivo próximo.", 3); return end
    local char = LocalPlayer.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    if not hrp then notify("Teleport", "Sem personagem.", 3); return end
    local dest = target.Position + Vector3.new(0, 3, 0)
    hrp.CFrame = CFrame.new(dest)
    notify("Teleport", "→ " .. target.Player.Name, 3)
end })

-- ============================================================
-- WEAPONS TAB
-- ============================================================
WpnTab:CreateSection("Puxar armas do jogo")
WpnTab:CreateButton({ Name = "Clonar todas as Tools de ReplicatedStorage", Callback = function()
    local backpack = LocalPlayer:FindFirstChildOfClass("Backpack")
    if not backpack then notify("Weapons", "Sem backpack.", 3); return end
    local pulled = 0
    for _, obj in ipairs(RepStorage:GetDescendants()) do
        if obj:IsA("Tool") then
            local okc = pcall(function() obj:Clone().Parent = backpack end)
            if okc then pulled = pulled + 1 end
        end
    end
    notify("Weapons", string.format("%d tools clonadas.", pulled), 4)
end })
WpnTab:CreateButton({ Name = "Mover Tools do Workspace pro Backpack", Callback = function()
    local backpack = LocalPlayer:FindFirstChildOfClass("Backpack")
    if not backpack then notify("Weapons", "Sem backpack.", 3); return end
    local pulled = 0
    for _, obj in ipairs(Workspace:GetDescendants()) do
        if obj:IsA("Tool") and obj.Parent ~= backpack then
            local okm = pcall(function() obj.Parent = backpack end)
            if okm then pulled = pulled + 1 end
        end
    end
    notify("Weapons", string.format("%d tools movidas.", pulled), 4)
end })
WpnTab:CreateButton({ Name = "Equipar todas as Tools do Backpack", Callback = function()
    local char = LocalPlayer.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    local backpack = LocalPlayer:FindFirstChildOfClass("Backpack")
    if not hum or not backpack then notify("Weapons", "Sem hum/backpack.", 3); return end
    local eq = 0
    for _, tool in ipairs(backpack:GetChildren()) do
        if tool:IsA("Tool") then
            local oke = pcall(function() hum:EquipTool(tool) end)
            if oke then eq = eq + 1 end
        end
    end
    notify("Weapons", string.format("%d tools equipadas.", eq), 4)
end })
WpnTab:CreateButton({ Name = "Puxar via equip remote (auto-detectado)", Callback = function()
    if not CFG.detectedEquipRemote then
        notify("Weapons", "Equip remote não detectado. Troque de arma uma vez.", 4); return
    end
    local count = 0
    for name, _ in pairs(CFG.equipStringSamples or {}) do
        local okf = pcall(function() CFG.detectedEquipRemote:FireServer(name) end)
        if okf then count = count + 1 end
    end
    notify("Weapons", string.format("%d equips enviados.", count), 4)
end })

-- ============================================================
-- SCANNER TAB
-- ============================================================
ScanTab:CreateSection("Remote Events / Functions")
ScanTab:CreateToggle({ Name = "Capturar em tempo real", CurrentValue = false, Flag = "scannerEnabled",
    Callback = function(v) CFG.scannerEnabled = v end })
ScanTab:CreateToggle({ Name = "Log no console", CurrentValue = false, Flag = "scannerConsole",
    Callback = function(v) CFG.scannerConsole = v end })
ScanTab:CreateButton({ Name = "Escanear agora", Callback = function()
    scanRemotes()
    notify("Scanner", string.format("%d remotes encontrados.", #(getgenv().ZeroHubRemotes or {})), 4)
end })
ScanTab:CreateButton({ Name = "Abrir lista", Callback = function() toggleScannerUI() end })
ScanTab:CreateButton({ Name = "Ver detecções automáticas", Callback = function()
    local fire = CFG.detectedFireRemote and CFG.detectedFireRemote:GetFullName() or "nenhum"
    local equip = CFG.detectedEquipRemote and CFG.detectedEquipRemote:GetFullName() or "nenhum"
    notify("Auto-detect", "Fire: " .. fire .. "\nEquip: " .. equip, 6)
end })

-- ============================================================
-- SILENT AIM — reescrita de direção (3 estratégias)
-- ============================================================
local function rewriteDirection(args)
    local target = getClosestTarget(CFG.silentFov, CFG.silentPart)
    if not target then return args end
    local targetPos = aimPosition(target.Character, CFG.silentPart)
    if not targetPos then return args end

    local vecIdx = {}
    local partIdx = nil
    for i, arg in ipairs(args) do
        local t = typeof(arg)
        if t == "Vector3" then vecIdx[#vecIdx + 1] = i
        elseif t == "Instance" and arg:IsA("BasePart") then partIdx = i end
    end

    if #vecIdx >= 2 then
        local origin = args[vecIdx[1]]
        local dir = targetPos - origin
        if dir.Magnitude > 1e-3 then args[vecIdx[2]] = dir.Unit * 1000 end
    elseif #vecIdx == 1 then
        local origin = Camera.CFrame.Position
        local dir = targetPos - origin
        if dir.Magnitude > 1e-3 then args[vecIdx[1]] = dir.Unit * 1000 end
    end

    if partIdx then
        local targetPart = getAimPart(target.Character, CFG.silentPart)
        if targetPart then args[partIdx] = targetPart end
    end

    return args
end

-- ============================================================
-- HOOK __namecall
-- ============================================================
local oldNamecall

local function onNamecall(self, ...)
    local method = getnamecallmethod()
    if checkcaller() then return oldNamecall(self, ...) end
    local args = { ... }

    -- Scanner
    if CFG.scannerEnabled and (method == "FireServer" or method == "InvokeServer") then
        if typeof(self) == "Instance" and (self:IsA("RemoteEvent") or self:IsA("RemoteFunction") or self:IsA("UnreliableRemoteEvent")) then
            recordRemote(self, args)
            if CFG.scannerConsole then
                print(string.format("[ZeroScanner] %s -> %s", self:GetFullName(), method), args)
            end
            if scannerOpen then refreshScannerUI() end
            autoDetect()
        end
    end

    -- Silent Aim
    if CFG.silentEnabled then
        if method == "FireServer" and typeof(self) == "Instance"
            and (self:IsA("RemoteEvent") or self:IsA("UnreliableRemoteEvent")) then
            local isFire = true
            if CFG.silentLimitDetected and CFG.detectedFireRemote then
                isFire = (self == CFG.detectedFireRemote)
            end
            if isFire then
                args = rewriteDirection(args)
                return oldNamecall(self, table.unpack(args))
            end
        end

        if method == "Raycast" then
            local origin, dir = args[1], args[2]
            if typeof(origin) == "Vector3" and typeof(dir) == "Vector3" then
                local target = getClosestTarget(CFG.silentFov, CFG.silentPart)
                if target then
                    local pos = aimPosition(target.Character, CFG.silentPart)
                    if pos then
                        local nd = pos - origin
                        if nd.Magnitude > 1e-3 then args[2] = nd.Unit * dir.Magnitude end
                    end
                end
            end
            return oldNamecall(self, table.unpack(args))
        end

        if method == "FindPartOnRayWithIgnoreList" or method == "FindPartOnRayWithWhitelist"
            or method == "FindPartOnRay" then
            local ray = args[1]
            if typeof(ray) == "Ray" then
                local target = getClosestTarget(CFG.silentFov, CFG.silentPart)
                if target then
                    local pos = aimPosition(target.Character, CFG.silentPart)
                    if pos then
                        local nd = pos - ray.Origin
                        if nd.Magnitude > 1e-3 then
                            args[1] = Ray.new(ray.Origin, nd.Unit * ray.Direction.Magnitude)
                        end
                    end
                end
            end
            return oldNamecall(self, table.unpack(args))
        end
    end

    return oldNamecall(self, ...)
end

do
    local okh, old = pcall(function()
        return hookmetamethod(game, "__namecall", newcclosure(onNamecall))
    end)
    if okh and old then
        oldNamecall = old
    else
        local mt = getrawmetatable(game)
        if mt and mt.__namecall then
            oldNamecall = mt.__namecall
            setreadonly(mt, false)
            mt.__namecall = newcclosure(onNamecall)
            setreadonly(mt, true)
        else
            warn("[ZERO HUB] hook __namecall falhou")
        end
    end
end

-- ============================================================
-- AIMBOT — hold button + right-click PC + toggle
-- ============================================================
local aimHoldDown = false
local aimHoldBtn = nil

local function createAimHoldBtn()
    if aimHoldBtn then return end
    local gui = Instance.new("ScreenGui")
    gui.Name = "ZeroAimBtn"
    gui.ResetOnSpawn = false
    gui.Parent = (gethui and gethui()) or LocalPlayer:WaitForChild("PlayerGui")
    local btn = Instance.new("TextButton")
    btn.Size = UDim2.new(0, 70, 0, 70)
    btn.Position = UDim2.new(1, -90, 0.5, -35)
    btn.BackgroundColor3 = Color3.fromRGB(0, 180, 120)
    btn.BackgroundTransparency = 0.25
    btn.BorderSizePixel = 0
    btn.Text = "AIM"
    btn.TextColor3 = Color3.fromRGB(255, 255, 255)
    btn.TextSize = 16
    btn.Font = Enum.Font.GothamBold
    btn.Parent = gui
    btn.MouseButton1Down:Connect(function() aimHoldDown = true end)
    btn.MouseButton1Up:Connect(function() aimHoldDown = false end)
    btn.MouseLeave:Connect(function() aimHoldDown = false end)
    aimHoldBtn = btn
end
createAimHoldBtn()

UserInputService.InputBegan:Connect(function(input, gpe)
    if gpe then return end
    if input.UserInputType == Enum.UserInputType.MouseButton2 then aimHoldDown = true end
end)
UserInputService.InputEnded:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton2 then aimHoldDown = false end
end)

RunService.RenderStepped:Connect(function()
    if not CFG.aimEnabled then
        if Camera.CameraType == Enum.CameraType.Scriptable then
            Camera.CameraType = Enum.CameraType.Custom
        end
        return
    end
    local shouldAim = (CFG.aimMode == "toggle") or aimHoldDown
    if not shouldAim then
        if Camera.CameraType == Enum.CameraType.Scriptable then
            Camera.CameraType = Enum.CameraType.Custom
        end
        return
    end
    Camera.CameraType = Enum.CameraType.Scriptable
    local target = getClosestTarget(CFG.aimFov, CFG.aimPart)
    if target then
        local camPos = Camera.CFrame.Position
        local goal = CFrame.new(camPos, target.Position)
        Camera.CFrame = Camera.CFrame:Lerp(goal, math.clamp(CFG.aimSmooth, 0.01, 1))
    end
end)

-- ============================================================
-- SPEED
-- ============================================================
RunService.Heartbeat:Connect(function()
    if not CFG.speedEnabled then return end
    local char = LocalPlayer.Character
    if not char then return end
    local hum = char:FindFirstChildOfClass("Humanoid")
    if hum then hum.WalkSpeed = CFG.speedValue end
end)

-- ============================================================
-- FLY — D-pad mobile (sem WASD)
-- ============================================================
local flyBV = nil
local flyGui = nil
local flyDirUp, flyDirDown, flyDirFwd, flyDirBack, flyDirLeft, flyDirRight = false, false, false, false, false, false

local function startFly()
    local char = LocalPlayer.Character
    if not char then return end
    local hrp = char:FindFirstChild("HumanoidRootPart")
    local hum = char:FindFirstChildOfClass("Humanoid")
    if not hrp or not hum then return end
    hum.PlatformStand = true
    flyBV = Instance.new("BodyVelocity")
    flyBV.Name = "ZeroFlyBV"
    flyBV.MaxForce = Vector3.new(math.huge, math.huge, math.huge)
    flyBV.Velocity = Vector3.zero
    flyBV.Parent = hrp
end

local function stopFly()
    if flyBV then flyBV:Destroy(); flyBV = nil end
    local char = LocalPlayer.Character
    if char then
        local hum = char:FindFirstChildOfClass("Humanoid")
        if hum then hum.PlatformStand = false end
    end
end

local function buildFlyGui()
    if flyGui then return end
    flyGui = Instance.new("ScreenGui")
    flyGui.Name = "ZeroFlyPad"
    flyGui.ResetOnSpawn = false
    flyGui.Parent = (gethui and gethui()) or LocalPlayer:WaitForChild("PlayerGui")

    local function mkBtn(pos, size, text, downFn, upFn)
        local b = Instance.new("TextButton")
        b.Size = size; b.Position = pos
        b.BackgroundColor3 = Color3.fromRGB(40, 40, 60)
        b.BackgroundTransparency = 0.35
        b.BorderSizePixel = 0
        b.Text = text
        b.TextColor3 = Color3.fromRGB(220, 220, 240)
        b.TextSize = 18
        b.Font = Enum.Font.GothamBold
        b.Parent = flyGui
        b.MouseButton1Down:Connect(downFn)
        b.MouseButton1Up:Connect(upFn)
        b.MouseLeave:Connect(upFn)
        return b
    end

    local sz = UDim2.new(0, 52, 0, 52)
    mkBtn(UDim2.new(0, 20, 0.5, -110), sz, "UP",
        function() flyDirUp = true end, function() flyDirUp = false end)
    mkBtn(UDim2.new(0, 20, 0.5, -50), sz, "DN",
        function() flyDirDown = true end, function() flyDirDown = false end)
    mkBtn(UDim2.new(1, -240, 0.5, -30), sz, "FWD",
        function() flyDirFwd = true end, function() flyDirFwd = false end)
    mkBtn(UDim2.new(1, -240, 0.5, 30), sz, "BACK",
        function() flyDirBack = true end, function() flyDirBack = false end)
    mkBtn(UDim2.new(1, -180, 0.5, -30), sz, "L",
        function() flyDirLeft = true end, function() flyDirLeft = false end)
    mkBtn(UDim2.new(1, -180, 0.5, 30), sz, "R",
        function() flyDirRight = true end, function() flyDirRight = false end)
end

RunService.Heartbeat:Connect(function(dt)
    if CFG.flyEnabled then
        if not flyBV then
            startFly()
            buildFlyGui()
            if flyGui then flyGui.Enabled = true end
        end
        if flyBV and flyBV.Parent then
            local camCF = Camera.CFrame
            local look = camCF.LookVector
            local right = camCF.RightVector
            local move = Vector3.zero
            if flyDirFwd then move = move + look end
            if flyDirBack then move = move - look end
            if flyDirRight then move = move + right end
            if flyDirLeft then move = move - right end
            if flyDirUp then move = move + Vector3.new(0, 1, 0) end
            if flyDirDown then move = move - Vector3.new(0, 1, 0) end
            if move.Magnitude > 0 then
                flyBV.Velocity = move.Unit * CFG.flySpeed
            else
                flyBV.Velocity = Vector3.zero
            end
        end
    else
        if flyBV then stopFly() end
        if flyGui and flyGui.Enabled then flyGui.Enabled = false end
    end
end)

LocalPlayer.CharacterAdded:Connect(function()
    task.wait(0.2)
    if CFG.flyEnabled then startFly() end
end)

-- ============================================================
-- ESP
-- ============================================================
local espFolder = Instance.new("Folder")
espFolder.Name = "ZeroESP"
do
    local okf = pcall(function() espFolder.Parent = game:GetService("CoreGui") end)
    if not okf then
        local okf2 = pcall(function()
            espFolder.Parent = (gethui and gethui()) or LocalPlayer:WaitForChild("PlayerGui")
        end)
        if not okf2 then espFolder.Parent = LocalPlayer:WaitForChild("PlayerGui") end
    end
end

local espObjects = {}
local function removeESP(plr)
    local o = espObjects[plr]
    if o then
        if o.box then o.box:Destroy() end
        if o.nameGui then o.nameGui:Destroy() end
        if o.highlight then o.highlight:Destroy() end
        espObjects[plr] = nil
    end
end

local function createESP(plr)
    if espObjects[plr] then return end
    local o = {}
    local box = Instance.new("Frame")
    box.BackgroundTransparency = 1
    box.BorderSizePixel = 0
    box.Visible = false
    box.Parent = espFolder
    box.ZIndex = 10
    local stroke = Instance.new("UIStroke")
    stroke.Color = CFG.espColor
    stroke.Thickness = 1.5
    stroke.Parent = box

    local nameGui = Instance.new("BillboardGui")
    nameGui.Name = "ZeroNameESP"
    nameGui.Size = UDim2.new(0, 200, 0, 36)
    nameGui.StudsOffset = Vector3.new(0, 2.6, 0)
    nameGui.AlwaysOnTop = true
    nameGui.Enabled = false
    nameGui.Parent = espFolder

    local nameLabel = Instance.new("TextLabel")
    nameLabel.Size = UDim2.new(1, 0, 0, 22)
    nameLabel.BackgroundTransparency = 1
    nameLabel.TextColor3 = CFG.espColor
    nameLabel.TextSize = 13
    nameLabel.Font = Enum.Font.Code
    nameLabel.TextStrokeTransparency = 0.5
    nameLabel.Parent = nameGui

    local distLabel = Instance.new("TextLabel")
    distLabel.Size = UDim2.new(1, 0, 0, 14)
    distLabel.Position = UDim2.new(0, 0, 0, 22)
    distLabel.BackgroundTransparency = 1
    distLabel.TextColor3 = Color3.fromRGB(220, 220, 220)
    distLabel.TextSize = 11
    distLabel.Font = Enum.Font.Code
    distLabel.Parent = nameGui

    o.box = box; o.stroke = stroke
    o.nameGui = nameGui; o.nameLabel = nameLabel; o.distLabel = distLabel
    espObjects[plr] = o
end

local function updateESP()
    for _, plr in ipairs(Players:GetPlayers()) do
        if plr == LocalPlayer or isTeammate(plr) or not isAlive(plr) then
            removeESP(plr)
        else
            if not espObjects[plr] then createESP(plr) end
            local o = espObjects[plr]
            local char = plr.Character
            local hrp = char and char:FindFirstChild("HumanoidRootPart")
            local head = char and char:FindFirstChild("Head")
            if not hrp then
                removeESP(plr)
            else
                local camPos = Camera.CFrame.Position
                local dist = (hrp.Position - camPos).Magnitude
                local inRange = dist <= CFG.espMaxDist

                if CFG.espBox and inRange then
                    local cf, size = char:GetBoundingBox()
                    local corners = {
                        cf:PointToWorldSpace(Vector3.new(-size.X/2, -size.Y/2, -size.Z/2)),
                        cf:PointToWorldSpace(Vector3.new( size.X/2, -size.Y/2, -size.Z/2)),
                        cf:PointToWorldSpace(Vector3.new(-size.X/2,  size.Y/2, -size.Z/2)),
                        cf:PointToWorldSpace(Vector3.new( size.X/2,  size.Y/2, -size.Z/2)),
                        cf:PointToWorldSpace(Vector3.new(-size.X/2, -size.Y/2,  size.Z/2)),
                        cf:PointToWorldSpace(Vector3.new( size.X/2, -size.Y/2,  size.Z/2)),
                        cf:PointToWorldSpace(Vector3.new(-size.X/2,  size.Y/2,  size.Z/2)),
                        cf:PointToWorldSpace(Vector3.new( size.X/2,  size.Y/2,  size.Z/2)),
                    }
                    local minX, minY = math.huge, math.huge
                    local maxX, maxY = -math.huge, -math.huge
                    local behind = false
                    for _, c in ipairs(corners) do
                        local s, on = Camera:WorldToViewportPoint(c)
                        if s.Z <= 0 then behind = true break end
                        if on then
                            minX = math.min(minX, s.X); minY = math.min(minY, s.Y)
                            maxX = math.max(maxX, s.X); maxY = math.max(maxY, s.Y)
                        end
                    end
                    if not behind and minX ~= math.huge then
                        o.box.Visible = true
                        o.box.Position = UDim2.fromOffset(minX, minY)
                        o.box.Size = UDim2.fromOffset(maxX - minX, maxY - minY)
                        o.stroke.Color = CFG.espColor
                    else
                        o.box.Visible = false
                    end
                else
                    o.box.Visible = false
                end

                if CFG.espChams and inRange then
                    if not o.highlight then
                        local h = Instance.new("Highlight")
                        h.Name = "ZeroChams"
                        h.FillColor = CFG.espColor
                        h.OutlineColor = CFG.espColor
                        h.FillTransparency = 0.55
                        h.OutlineTransparency = 0.15
                        h.Adornee = char
                        h.Parent = espFolder
                        o.highlight = h
                    else
                        o.highlight.Adornee = char
                        o.highlight.FillColor = CFG.espColor
                        o.highlight.OutlineColor = CFG.espColor
                    end
                elseif o.highlight then
                    o.highlight:Destroy()
                    o.highlight = nil
                end

                if CFG.espName and inRange and head then
                    o.nameGui.Adornee = head
                    o.nameGui.Enabled = true
                    o.nameLabel.Text = plr.DisplayName
                    o.distLabel.Text = string.format("%d studs", math.floor(dist))
                    o.nameLabel.TextColor3 = CFG.espColor
                else
                    o.nameGui.Enabled = false
                end
            end
        end
    end
end
RunService.RenderStepped:Connect(updateESP)

-- ============================================================
-- INDICADOR DE ALVO (silent aim)
-- ============================================================
local targetIndicator = Instance.new("BillboardGui")
targetIndicator.Name = "ZeroSilentTarget"
targetIndicator.Size = UDim2.new(0, 160, 0, 24)
targetIndicator.AlwaysOnTop = true
targetIndicator.Parent = espFolder
local targetLabel = Instance.new("TextLabel")
targetLabel.Size = UDim2.new(1, 0, 1, 0)
targetLabel.BackgroundTransparency = 1
targetLabel.TextColor3 = Color3.fromRGB(255, 80, 80)
targetLabel.TextSize = 13
targetLabel.Font = Enum.Font.Code
targetLabel.Text = ""
targetLabel.Parent = targetIndicator

RunService.RenderStepped:Connect(function()
    if not CFG.silentEnabled or not CFG.silentShowTarget then
        targetIndicator.Adornee = nil
        return
    end
    local t = getClosestTarget(CFG.silentFov, CFG.silentPart)
    if t and t.Character then
        local p = getAimPart(t.Character, CFG.silentPart)
        targetIndicator.Adornee = p
        targetLabel.Text = "SILENT: " .. t.Player.Name
    else
        targetIndicator.Adornee = nil
    end
end)

notify("ZERO HUB v4 carregado", "Aimbot · Silent · ESP · Movement · Weapons", 5)

end) -- fim pcall

if not ok then showErrorOverlay(err) end
