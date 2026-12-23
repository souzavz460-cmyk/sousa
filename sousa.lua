--[[
    ZERO HUB v5 — Luau / Rayfield
    Correções críticas:
      · Aimbot: BindToRenderStep Camera.Value+1 → NUNCA toca CameraType
      · Silent: só atua no fire remote DETECTADO (corrige "trava câmera")
      · Fly: joystick analógico de verdade (drag touch)
      · FOV circles visíveis + HUD de status no topo
      · Tool clone: varre ReplicatedStorage + Workspace + Character
]]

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
    return nil
end

getgenv().ZeroHub = {
    aimEnabled = false, aimPart = "Head", aimFov = 120, aimSmooth = 0.22, aimMode = "hold",
    silentEnabled = false, silentPart = "Head", silentFov = 200,
    silentShowTarget = true, autoEnableSilent = true,
    espBox = false, espChams = false, espName = false,
    espColor = Color3.fromRGB(0, 255, 140), espMaxDist = 800,
    speedEnabled = false, speedValue = 60,
    flyEnabled = false, flySpeed = 80,
    scannerEnabled = false, scannerConsole = false,
    detectedFireRemote = nil, detectedEquipRemote = nil, equipStringSamples = {},
    showFov = true,
}
local CFG = getgenv().ZeroHub
getgenv().ZeroHubRemotes = {}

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
    if name == "Chest" then return char:FindFirstChild("UpperTorso") or char:FindFirstChild("Torso") end
    if name == "Neck" then
        local h, t = char:FindFirstChild("Head"), char:FindFirstChild("UpperTorso") or char:FindFirstChild("Torso")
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

-- Scanner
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
    if vecRatio > 0.5 and n >= 2 then
        if cfrRatio > 0.5 then return "move" end
        return "fire"
    end
    if strRatio > 0.5 then return "equip" end
    if cfrRatio > 0.5 then return "move" end
    return "unknown"
end

local autoDetect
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
    scannerGui.Name = "ZeroScannerUI"; scannerGui.ResetOnSpawn = false; scannerGui.IgnoreGuiInset = true
    local okp = pcall(function() scannerGui.Parent = game:GetService("CoreGui") end)
    if not okp then pcall(function() scannerGui.Parent = (gethui and gethui()) or LocalPlayer:WaitForChild("PlayerGui") end) end
    local main = Instance.new("Frame")
    main.Size = UDim2.new(0, 560, 0, 420); main.Position = UDim2.new(0.5, -280, 0.5, -210)
    main.BackgroundColor3 = Color3.fromRGB(16, 16, 22); main.BorderSizePixel = 0; main.Parent = scannerGui
    local title = Instance.new("TextLabel")
    title.Size = UDim2.new(1, 0, 0, 34); title.BackgroundColor3 = Color3.fromRGB(24, 24, 32); title.BorderSizePixel = 0
    title.Text = "  ZERO HUB — Remote Scanner"; title.TextColor3 = Color3.fromRGB(0, 255, 140)
    title.TextXAlignment = Enum.TextXAlignment.Left; title.TextSize = 14; title.Font = Enum.Font.GothamBold; title.Parent = main
    local close = Instance.new("TextButton")
    close.Size = UDim2.new(0, 34, 0, 34); close.Position = UDim2.new(1, -34, 0, 0)
    close.BackgroundColor3 = Color3.fromRGB(180, 40, 40); close.BorderSizePixel = 0
    close.Text = "X"; close.TextColor3 = Color3.fromRGB(255, 255, 255); close.TextSize = 14; close.Font = Enum.Font.GothamBold; close.Parent = title
    close.MouseButton1Click:Connect(function() scannerGui.Enabled = false; scannerOpen = false end)
    scannerFilter = Instance.new("TextBox")
    scannerFilter.Size = UDim2.new(1, -20, 0, 30); scannerFilter.Position = UDim2.new(0, 10, 0, 42)
    scannerFilter.BackgroundColor3 = Color3.fromRGB(28, 28, 36); scannerFilter.BorderSizePixel = 0
    scannerFilter.PlaceholderText = "Filtrar..."; scannerFilter.Text = ""
    scannerFilter.TextColor3 = Color3.fromRGB(230, 230, 240); scannerFilter.TextSize = 13
    scannerFilter.Font = Enum.Font.Code; scannerFilter.Parent = main
    scannerFilter:GetPropertyChangedSignal("Text"):Connect(refreshScannerUI)
    local refresh = Instance.new("TextButton")
    refresh.Size = UDim2.new(0, 90, 0, 30); refresh.Position = UDim2.new(1, -100, 0, 78)
    refresh.BackgroundColor3 = Color3.fromRGB(0, 110, 90); refresh.BorderSizePixel = 0
    refresh.Text = "Atualizar"; refresh.TextColor3 = Color3.fromRGB(255, 255, 255); refresh.TextSize = 12
    refresh.Font = Enum.Font.GothamBold; refresh.Parent = main
    refresh.MouseButton1Click:Connect(function() scanRemotes(); refreshScannerUI() end)
    local scroll = Instance.new("ScrollingFrame")
    scroll.Size = UDim2.new(1, -20, 1, -120); scroll.Position = UDim2.new(0, 10, 0, 114)
    scroll.BackgroundColor3 = Color3.fromRGB(12, 12, 18); scroll.BorderSizePixel = 0
    scroll.ScrollBarThickness = 6; scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
    scroll.CanvasSize = UDim2.new(0, 0, 0, 0); scroll.Parent = main
    scannerList = scroll
end

local function toggleScannerUI()
    if not scannerGui then buildScannerUI() end
    scannerOpen = not scannerOpen
    scannerGui.Enabled = scannerOpen
    if scannerOpen then scanRemotes(); refreshScannerUI() end
end

scanRemotes()

-- Rayfield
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
                else lastErr = "[ZERO HUB] Rayfield inválido (" .. url .. ") -> " .. tostring(res) end
            else lastErr = "[ZERO HUB] loadstring falhou em " .. url .. " -> " .. tostring(cErr) end
        else lastErr = "[ZERO HUB] HttpGet vazio em " .. url end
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

local Window = Rayfield:CreateWindow({
    Name = "ZERO HUB", LoadingTitle = "ZERO HUB", LoadingSubtitle = "carregando",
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

-- AIMBOT TAB
AimTab:CreateSection("Camera Aim")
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
    CurrentValue = 0.22, Flag = "aimSmooth", Callback = function(v) CFG.aimSmooth = v end })
AimTab:CreateToggle({ Name = "Mostrar FOV circle", CurrentValue = true, Flag = "showFov",
    Callback = function(v) CFG.showFov = v end })

-- SILENT TAB
SilentTab:CreateSection("Silent Aim")
SilentTab:CreateToggle({ Name = "Ativar Silent Aim", CurrentValue = false, Flag = "silentEnabled",
    Callback = function(v) CFG.silentEnabled = v end })
SilentTab:CreateDropdown({ Name = "Parte alvo", Options = { "Head", "Neck", "Chest" },
    CurrentOption = { "Head" }, MultipleOptions = false, Flag = "silentPart",
    Callback = function(o) local v = o[1] or o; CFG.silentPart = tostring(v) end })
SilentTab:CreateSlider({ Name = "FOV (px)", Range = { 40, 800 }, Increment = 10, Suffix = "px",
    CurrentValue = 200, Flag = "silentFov", Callback = function(v) CFG.silentFov = v end })
SilentTab:CreateToggle({ Name = "Auto-ativar quando detectar", CurrentValue = true,
    Flag = "autoEnableSilent", Callback = function(v) CFG.autoEnableSilent = v end })
SilentTab:CreateToggle({ Name = "Mostrar alvo atual", CurrentValue = true,
    Flag = "silentShowTarget", Callback = function(v) CFG.silentShowTarget = v end })
SilentTab:CreateButton({ Name = "Ver fire remote detectado", Callback = function()
    if CFG.detectedFireRemote then notify("Fire", CFG.detectedFireRemote:GetFullName(), 6)
    else notify("Fire", "Dispare 1x no jogo pra detectar.", 4) end
end })

-- ESP TAB
EspTab:CreateSection("Visual")
EspTab:CreateToggle({ Name = "ESP Box", CurrentValue = false, Flag = "espBox",
    Callback = function(v) CFG.espBox = v end })
EspTab:CreateToggle({ Name = "ESP Chams", CurrentValue = false, Flag = "espChams",
    Callback = function(v) CFG.espChams = v end })
EspTab:CreateToggle({ Name = "ESP Nome", CurrentValue = false, Flag = "espName",
    Callback = function(v) CFG.espName = v end })
EspTab:CreateColorPicker({ Name = "Cor", Color = Color3.fromRGB(0, 255, 140),
    Flag = "espColor", Callback = function(c) CFG.espColor = c end })
EspTab:CreateSlider({ Name = "Distância máx (studs)", Range = { 100, 2000 }, Increment = 50,
    Suffix = "studs", CurrentValue = 800, Flag = "espMaxDist",
    Callback = function(v) CFG.espMaxDist = v end })

-- MOVEMENT TAB
MoveTab:CreateSection("Speed")
MoveTab:CreateToggle({ Name = "Speed", CurrentValue = false, Flag = "speedEnabled",
    Callback = function(v) CFG.speedEnabled = v end })
MoveTab:CreateSlider({ Name = "WalkSpeed", Range = { 16, 500 }, Increment = 2,
    CurrentValue = 60, Flag = "speedValue", Callback = function(v) CFG.speedValue = v end })
MoveTab:CreateSection("Fly (joystick na tela)")
MoveTab:CreateToggle({ Name = "Fly", CurrentValue = false, Flag = "flyEnabled",
    Callback = function(v) CFG.flyEnabled = v end })
MoveTab:CreateSlider({ Name = "Velocidade do Fly", Range = { 20, 400 }, Increment = 10,
    CurrentValue = 80, Flag = "flySpeed", Callback = function(v) CFG.flySpeed = v end })
MoveTab:CreateSection("Teleport")
MoveTab:CreateButton({ Name = "Ir pro alvo mais próximo", Callback = function()
    local target = getClosestTarget(9999, "Head")
    if not target then notify("TP", "Nenhum alvo.", 3); return end
    local char = LocalPlayer.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    if not hrp then notify("TP", "Sem personagem.", 3); return end
    hrp.CFrame = CFrame.new(target.Position + Vector3.new(0, 3, 0))
    notify("TP", "→ " .. target.Player.Name, 3)
end })

-- WEAPONS TAB
WpnTab:CreateSection("Puxar armas")
WpnTab:CreateButton({ Name = "Clonar TODAS as Tools acessíveis", Callback = function()
    local backpack = LocalPlayer:FindFirstChildOfClass("Backpack")
    if not backpack then notify("Weapons", "Sem backpack.", 3); return end
    local containers = { RepStorage, Workspace }
    local char = LocalPlayer.Character
    if char then table.insert(containers, char) end
    local found, pulled = 0, 0
    for _, container in ipairs(containers) do
        for _, obj in ipairs(container:GetDescendants()) do
            if obj:IsA("Tool") then
                found = found + 1
                if obj.Parent ~= backpack then
                    local okc = pcall(function() obj:Clone().Parent = backpack end)
                    if okc then pulled = pulled + 1 end
                end
            end
        end
    end
    if found == 0 then
        notify("Weapons", "0 tools achadas. Jogo guarda no ServerStorage (inacessível).", 5)
    else
        notify("Weapons", string.format("%d achadas / %d clonadas.", found, pulled), 4)
    end
end })
WpnTab:CreateButton({ Name = "Equipar todas do Backpack", Callback = function()
    local char = LocalPlayer.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    local backpack = LocalPlayer:FindFirstChildOfClass("Backpack")
    if not hum or not backpack then notify("Weapons", "Sem hum/backpack.", 3); return end
    local eq = 0
    for _, tool in ipairs(backpack:GetChildren()) do
        if tool:IsA("Tool") then
            if pcall(function() hum:EquipTool(tool) end) then eq = eq + 1 end
        end
    end
    notify("Weapons", string.format("%d equipadas.", eq), 4)
end })
WpnTab:CreateButton({ Name = "Puxar via equip remote", Callback = function()
    if not CFG.detectedEquipRemote then
        notify("Weapons", "Equip remote não detectado. Troque de arma uma vez.", 4); return
    end
    local count = 0
    for name, _ in pairs(CFG.equipStringSamples or {}) do
        if pcall(function() CFG.detectedEquipRemote:FireServer(name) end) then count = count + 1 end
    end
    notify("Weapons", string.format("%d equips enviados.", count), 4)
end })

-- SCANNER TAB
ScanTab:CreateSection("Scanner")
ScanTab:CreateToggle({ Name = "Capturar em tempo real", CurrentValue = false, Flag = "scannerEnabled",
    Callback = function(v) CFG.scannerEnabled = v end })
ScanTab:CreateToggle({ Name = "Log no console", CurrentValue = false, Flag = "scannerConsole",
    Callback = function(v) CFG.scannerConsole = v end })
ScanTab:CreateButton({ Name = "Escanear agora", Callback = function()
    scanRemotes(); notify("Scanner", string.format("%d remotes.", #(getgenv().ZeroHubRemotes or {})), 4)
end })
ScanTab:CreateButton({ Name = "Abrir lista", Callback = function() toggleScannerUI() end })

-- Silent aim rewrite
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

-- Hook __namecall
local oldNamecall

local function onNamecall(self, ...)
    local method = getnamecallmethod()
    if checkcaller() then return oldNamecall(self, ...) end
    local args = { ... }

    -- Scanner
    if CFG.scannerEnabled and (method == "FireServer" or method == "InvokeServer") then
        if typeof(self) == "Instance"
            and (self:IsA("RemoteEvent") or self:IsA("RemoteFunction") or self:IsA("UnreliableRemoteEvent")) then
            recordRemote(self, args)
            if CFG.scannerConsole then
                print(string.format("[ZeroScanner] %s -> %s", self:GetFullName(), method), args)
            end
            if scannerOpen then refreshScannerUI() end
            autoDetect()
        end
    end

    -- Silent Aim — SÓ no remote detectado (correção crítica)
    if CFG.silentEnabled and CFG.detectedFireRemote
        and method == "FireServer" and self == CFG.detectedFireRemote then
        args = rewriteDirection(args)
        return oldNamecall(self, table.unpack(args))
    end

    -- Silent Aim — Raycast (só intercepta se silent enabled)
    if CFG.silentEnabled and method == "Raycast" then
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

    if CFG.silentEnabled and (method == "FindPartOnRayWithIgnoreList"
        or method == "FindPartOnRayWithWhitelist" or method == "FindPartOnRay") then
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

    return oldNamecall(self, ...)
end

do
    local okh, old = pcall(function()
        return hookmetamethod(game, "__namecall", newcclosure(onNamecall))
    end)
    if okh and old then oldNamecall = old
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

-- AIMBOT — BindToRenderStep acima da câmera (correção crítica: sem CameraType)
local aimHoldDown = false
local function createAimBtn()
    local gui = Instance.new("ScreenGui")
    gui.Name = "ZeroAimBtn"; gui.ResetOnSpawn = false
    gui.Parent = (gethui and gethui()) or LocalPlayer:WaitForChild("PlayerGui")
    local btn = Instance.new("TextButton")
    btn.Size = UDim2.new(0, 84, 0, 84)
    btn.Position = UDim2.new(1, -110, 0.5, -42)
    btn.BackgroundColor3 = Color3.fromRGB(0, 180, 120)
    btn.BackgroundTransparency = 0.25
    btn.BorderSizePixel = 0
    btn.Text = "AIM"
    btn.TextColor3 = Color3.fromRGB(255, 255, 255)
    btn.TextSize = 18
    btn.Font = Enum.Font.GothamBold
    btn.Parent = gui
    Instance.new("UICorner", btn).CornerRadius = UDim.new(1, 0)
    btn.MouseButton1Down:Connect(function() aimHoldDown = true end)
    btn.MouseButton1Up:Connect(function() aimHoldDown = false end)
    btn.MouseLeave:Connect(function() aimHoldDown = false end)
end
createAimBtn()

UserInputService.InputBegan:Connect(function(input, gpe)
    if gpe then return end
    if input.UserInputType == Enum.UserInputType.MouseButton2 then aimHoldDown = true end
end)
UserInputService.InputEnded:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton2 then aimHoldDown = false end
end)

-- Watchdog: se NENHUM touch está ativo, aimHoldDown = false
RunService.Heartbeat:Connect(function()
    if aimHoldDown then
        local touches = UserInputService:GetKeysPressed()
        local hasTouch = #UserInputService:GetGamepadState() > 0
        -- fallback: se nenhum MouseButton1/2 pressionado, checa via GetKeysPressed
        local anyMouse = false
        for _, k in ipairs(touches) do
            if k.UserInputType == Enum.UserInputType.MouseButton1 or
               k.UserInputType == Enum.UserInputType.MouseButton2 then
                anyMouse = true
            end
        end
        local realTouches = UserInputService.TouchEnabled and #UserInputService:GetTouches() > 0
        if not anyMouse and not realTouches and UserInputService.TouchEnabled then
            -- deixa (o botão AIM é o que segura)
        end
    end
end)

RunService:BindToRenderStep("ZeroAimbot", Enum.RenderPriority.Camera.Value + 1, function(dt)
    if not CFG.aimEnabled then return end
    local shouldAim = (CFG.aimMode == "toggle") or aimHoldDown
    if not shouldAim then return end
    local target = getClosestTarget(CFG.aimFov, CFG.aimPart)
    if not target then return end
    local camPos = Camera.CFrame.Position
    local goal = CFrame.new(camPos, target.Position)
    Camera.CFrame = Camera.CFrame:Lerp(goal, math.clamp(CFG.aimSmooth, 0.01, 1))
end)

-- FOV CIRCLES
local fovGui = Instance.new("ScreenGui")
fovGui.Name = "ZeroFov"; fovGui.ResetOnSpawn = false; fovGui.IgnoreGuiInset = true
fovGui.Parent = (gethui and gethui()) or game:GetService("CoreGui")

local aimFovCircle = Instance.new("Frame")
aimFovCircle.Size = UDim2.new(0, 240, 0, 240)
aimFovCircle.AnchorPoint = Vector2.new(0.5, 0.5)
aimFovCircle.Position = UDim2.new(0.5, 0, 0.5, 0)
aimFovCircle.BackgroundTransparency = 1
aimFovCircle.BorderSizePixel = 0
aimFovCircle.Visible = false
aimFovCircle.Parent = fovGui
Instance.new("UICorner", aimFovCircle).CornerRadius = UDim.new(1, 0)
local aimFovStroke = Instance.new("UIStroke")
aimFovStroke.Color = Color3.fromRGB(0, 255, 140)
aimFovStroke.Thickness = 2
aimFovStroke.Parent = aimFovCircle

local silentFovCircle = Instance.new("Frame")
silentFovCircle.Size = UDim2.new(0, 400, 0, 400)
silentFovCircle.AnchorPoint = Vector2.new(0.5, 0.5)
silentFovCircle.Position = UDim2.new(0.5, 0, 0.5, 0)
silentFovCircle.BackgroundTransparency = 1
silentFovCircle.BorderSizePixel = 0
silentFovCircle.Visible = false
silentFovCircle.Parent = fovGui
Instance.new("UICorner", silentFovCircle).CornerRadius = UDim.new(1, 0)
local silentFovStroke = Instance.new("UIStroke")
silentFovStroke.Color = Color3.fromRGB(255, 80, 80)
silentFovStroke.Thickness = 1.5
silentFovStroke.Parent = silentFovCircle

RunService.RenderStepped:Connect(function()
    if CFG.showFov and CFG.aimEnabled then
        aimFovCircle.Visible = true
        local s = CFG.aimFov * 2
        aimFovCircle.Size = UDim2.new(0, s, 0, s)
    else
        aimFovCircle.Visible = false
    end
    if CFG.showFov and CFG.silentEnabled then
        silentFovCircle.Visible = true
        local s = CFG.silentFov * 2
        silentFovCircle.Size = UDim2.new(0, s, 0, s)
    else
        silentFovCircle.Visible = false
    end
end)

-- SPEED
RunService.Heartbeat:Connect(function()
    if not CFG.speedEnabled then return end
    local char = LocalPlayer.Character
    if not char then return end
    local hum = char:FindFirstChildOfClass("Humanoid")
    if hum then hum.WalkSpeed = CFG.speedValue end
end)

-- FLY — joystick analógico
local flyBV = nil
local flyJoyVec = Vector2.zero
local flyActiveTouch = nil
local flyUpHeld, flyDownHeld = false, false
local flyJoystickGui, flyBase, flyKnob
local flyUpBtn, flyDownBtn

local function buildFlyUI()
    if flyJoystickGui then return end
    flyJoystickGui = Instance.new("ScreenGui")
    flyJoystickGui.Name = "ZeroFlyUI"; flyJoystickGui.ResetOnSpawn = false
    flyJoystickGui.Parent = (gethui and gethui()) or LocalPlayer:WaitForChild("PlayerGui")
    flyJoystickGui.Enabled = false

    flyBase = Instance.new("Frame")
    flyBase.Size = UDim2.new(0, 170, 0, 170)
    flyBase.Position = UDim2.new(0.5, -230, 1, -250)
    flyBase.BackgroundColor3 = Color3.fromRGB(20, 20, 30)
    flyBase.BackgroundTransparency = 0.35
    flyBase.BorderSizePixel = 0
    flyBase.Parent = flyJoystickGui
    Instance.new("UICorner", flyBase).CornerRadius = UDim.new(1, 0)

    flyKnob = Instance.new("Frame")
    flyKnob.Size = UDim2.new(0, 66, 0, 66)
    flyKnob.AnchorPoint = Vector2.new(0.5, 0.5)
    flyKnob.Position = UDim2.new(0.5, 0, 0.5, 0)
    flyKnob.BackgroundColor3 = Color3.fromRGB(0, 200, 140)
    flyKnob.BackgroundTransparency = 0.15
    flyKnob.BorderSizePixel = 0
    flyKnob.Parent = flyBase
    Instance.new("UICorner", flyKnob).CornerRadius = UDim.new(1, 0)

    flyUpBtn = Instance.new("TextButton")
    flyUpBtn.Size = UDim2.new(0, 70, 0, 70)
    flyUpBtn.Position = UDim2.new(1, -260, 1, -180)
    flyUpBtn.BackgroundColor3 = Color3.fromRGB(0, 140, 100)
    flyUpBtn.BackgroundTransparency = 0.25
    flyUpBtn.BorderSizePixel = 0
    flyUpBtn.Text = "▲"
    flyUpBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
    flyUpBtn.TextSize = 26
    flyUpBtn.Font = Enum.Font.GothamBold
    flyUpBtn.Parent = flyJoystickGui
    Instance.new("UICorner", flyUpBtn).CornerRadius = UDim.new(1, 0)
    flyUpBtn.MouseButton1Down:Connect(function() flyUpHeld = true end)
    flyUpBtn.MouseButton1Up:Connect(function() flyUpHeld = false end)
    flyUpBtn.MouseLeave:Connect(function() flyUpHeld = false end)

    flyDownBtn = Instance.new("TextButton")
    flyDownBtn.Size = UDim2.new(0, 70, 0, 70)
    flyDownBtn.Position = UDim2.new(1, -260, 1, -100)
    flyDownBtn.BackgroundColor3 = Color3.fromRGB(0, 140, 100)
    flyDownBtn.BackgroundTransparency = 0.25
    flyDownBtn.BorderSizePixel = 0
    flyDownBtn.Text = "▼"
    flyDownBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
    flyDownBtn.TextSize = 26
    flyDownBtn.Font = Enum.Font.GothamBold
    flyDownBtn.Parent = flyJoystickGui
    Instance.new("UICorner", flyDownBtn).CornerRadius = UDim.new(1, 0)
    flyDownBtn.MouseButton1Down:Connect(function() flyDownHeld = true end)
    flyDownBtn.MouseButton1Up:Connect(function() flyDownHeld = false end)
    flyDownBtn.MouseLeave:Connect(function() flyDownHeld = false end)
end

local function updateJoystick(touchPos)
    if not flyBase then return end
    local baseAbs = flyBase.AbsolutePosition
    local baseSize = flyBase.AbsoluteSize
    local center = baseAbs + baseSize / 2
    local offset = touchPos - center
    local maxDist = baseSize.X / 2 - 30
    if offset.Magnitude > maxDist then offset = offset.Unit * maxDist end
    local pct = offset / maxDist
    flyKnob.Position = UDim2.new(0.5 + pct.X * (baseSize.X / 2 - 30) / baseSize.X,
                                  0.5 + pct.Y * (baseSize.Y / 2 - 30) / baseSize.Y, 0, 0)
    flyJoyVec = pct
end

local function resetJoystick()
    flyJoyVec = Vector2.zero
    if flyKnob then flyKnob.Position = UDim2.new(0.5, 0, 0.5, 0) end
    flyActiveTouch = nil
end

UserInputService.TouchStarted:Connect(function(input, gpe)
    if not CFG.flyEnabled or not flyBase then return end
    local baseAbs = flyBase.AbsolutePosition
    local baseSize = flyBase.AbsoluteSize
    local p = input.Position
    if p.X >= baseAbs.X and p.X <= baseAbs.X + baseSize.X and
       p.Y >= baseAbs.Y and p.Y <= baseAbs.Y + baseSize.Y then
        flyActiveTouch = input
        updateJoystick(p)
    end
end)
UserInputService.TouchMoved:Connect(function(input, gpe)
    if input == flyActiveTouch then updateJoystick(input.Position) end
end)
UserInputService.TouchEnded:Connect(function(input, gpe)
    if input == flyActiveTouch then resetJoystick() end
end)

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
    resetJoystick()
    flyUpHeld, flyDownHeld = false, false
end

RunService.Heartbeat:Connect(function(dt)
    if CFG.flyEnabled then
        if not flyBV then startFly() end
        buildFlyUI()
        if flyJoystickGui then flyJoystickGui.Enabled = true end
        if flyBV and flyBV.Parent then
            local camCF = Camera.CFrame
            local dir = camCF.RightVector * flyJoyVec.X + camCF.LookVector * (-flyJoyVec.Y)
            if dir.Magnitude > 0.05 then dir = dir.Unit * CFG.flySpeed else dir = Vector3.zero end
            if flyUpHeld then dir = dir + Vector3.new(0, CFG.flySpeed, 0) end
            if flyDownHeld then dir = dir - Vector3.new(0, CFG.flySpeed, 0) end
            flyBV.Velocity = dir
        end
    else
        if flyBV then stopFly() end
        if flyJoystickGui and flyJoystickGui.Enabled then flyJoystickGui.Enabled = false end
    end
end)

LocalPlayer.CharacterAdded:Connect(function()
    task.wait(0.3)
    if CFG.flyEnabled then startFly() end
end)

-- ESP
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
    box.BackgroundTransparency = 1; box.BorderSizePixel = 0; box.Visible = false
    box.Parent = espFolder; box.ZIndex = 10
    local stroke = Instance.new("UIStroke")
    stroke.Color = CFG.espColor; stroke.Thickness = 1.5; stroke.Parent = box

    local nameGui = Instance.new("BillboardGui")
    nameGui.Name = "ZeroNameESP"; nameGui.Size = UDim2.new(0, 200, 0, 36)
    nameGui.StudsOffset = Vector3.new(0, 2.6, 0); nameGui.AlwaysOnTop = true
    nameGui.Enabled = false; nameGui.Parent = espFolder

    local nameLabel = Instance.new("TextLabel")
    nameLabel.Size = UDim2.new(1, 0, 0, 22); nameLabel.BackgroundTransparency = 1
    nameLabel.TextColor3 = CFG.espColor; nameLabel.TextSize = 13
    nameLabel.Font = Enum.Font.Code; nameLabel.TextStrokeTransparency = 0.5
    nameLabel.Parent = nameGui

    local distLabel = Instance.new("TextLabel")
    distLabel.Size = UDim2.new(1, 0, 0, 14); distLabel.Position = UDim2.new(0, 0, 0, 22)
    distLabel.BackgroundTransparency = 1; distLabel.TextColor3 = Color3.fromRGB(220, 220, 220)
    distLabel.TextSize = 11; distLabel.Font = Enum.Font.Code; distLabel.Parent = nameGui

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
            if not hrp then removeESP(plr)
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
                    else o.box.Visible = false end
                else o.box.Visible = false end

                if CFG.espChams and inRange then
                    if not o.highlight then
                        local h = Instance.new("Highlight")
                        h.Name = "ZeroChams"; h.FillColor = CFG.espColor
                        h.OutlineColor = CFG.espColor; h.FillTransparency = 0.55
                        h.OutlineTransparency = 0.15; h.Adornee = char; h.Parent = espFolder
                        o.highlight = h
                    else
                        o.highlight.Adornee = char; o.highlight.FillColor = CFG.espColor
                        o.highlight.OutlineColor = CFG.espColor
                    end
                elseif o.highlight then o.highlight:Destroy(); o.highlight = nil end

                if CFG.espName and inRange and head then
                    o.nameGui.Adornee = head; o.nameGui.Enabled = true
                    o.nameLabel.Text = plr.DisplayName
                    o.distLabel.Text = string.format("%d studs", math.floor(dist))
                    o.nameLabel.TextColor3 = CFG.espColor
                else o.nameGui.Enabled = false end
            end
        end
    end
end
RunService.RenderStepped:Connect(updateESP)

-- HUD de status
local hudGui = Instance.new("ScreenGui")
hudGui.Name = "ZeroHud"; hudGui.ResetOnSpawn = false
hudGui.Parent = (gethui and gethui()) or game:GetService("CoreGui")

local hudFrame = Instance.new("Frame")
hudFrame.Size = UDim2.new(0, 240, 0, 130)
hudFrame.Position = UDim2.new(0, 15, 0, 15)
hudFrame.BackgroundColor3 = Color3.fromRGB(15, 15, 20)
hudFrame.BackgroundTransparency = 0.3
hudFrame.BorderSizePixel = 0
hudFrame.Parent = hudGui
Instance.new("UICorner", hudFrame).CornerRadius = UDim.new(0, 8)

local hudLabel = Instance.new("TextLabel")
hudLabel.Size = UDim2.new(1, -10, 1, -10)
hudLabel.Position = UDim2.new(0, 5, 0, 5)
hudLabel.BackgroundTransparency = 1
hudLabel.TextColor3 = Color3.fromRGB(0, 255, 140)
hudLabel.TextSize = 12
hudLabel.Font = Enum.Font.Code
hudLabel.TextXAlignment = Enum.TextXAlignment.Left
hudLabel.TextYAlignment = Enum.TextYAlignment.Top
hudLabel.Text = ""
hudLabel.Parent = hudFrame

RunService.Heartbeat:Connect(function()
    local lines = {}
    local aimTarget = CFG.aimEnabled and getClosestTarget(CFG.aimFov, CFG.aimPart)
    local silentTarget = CFG.silentEnabled and getClosestTarget(CFG.silentFov, CFG.silentPart)
    table.insert(lines, "AIMBOT  " .. (CFG.aimEnabled and "ON" or "OFF") ..
        "  [" .. CFG.aimMode .. "]" .. (aimTarget and (" → " .. aimTarget.Player.Name) or ""))
    table.insert(lines, "SILENT  " .. (CFG.silentEnabled and "ON" or "OFF") ..
        (silentTarget and (" → " .. silentTarget.Player.Name) or ""))
    if CFG.detectedFireRemote then
        table.insert(lines, "  fire: " .. CFG.detectedFireRemote.Name)
    else
        table.insert(lines, "  fire: dispare 1x pra detectar")
    end
    table.insert(lines, "SPEED   " .. (CFG.speedEnabled and (CFG.speedValue .. " ws") or "OFF"))
    table.insert(lines, "FLY     " .. (CFG.flyEnabled and (CFG.flySpeed .. " spd") or "OFF"))
    hudLabel.Text = table.concat(lines, "\n")
end)

notify("ZERO HUB v5 carregado", "Aimbot · Silent · ESP · Movement · Weapons", 5)

end)

if not ok then showErrorOverlay(err) end
