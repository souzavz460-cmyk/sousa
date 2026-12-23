--[[
    ZERO HUB v3 — Luau / Rayfield
    Correções sobre a v2:
      · Loader: sirius.menu/rayfield (o /gen2 não existe) + fallback GitHub raw
      · CreateTab: posicional — Window:CreateTab("Nome", "icone")
      · CreateKeybind: recebe string; comparado com KeyCode.Name / UserInputType.Name
      · Overlay de erro: qualquer falha aparece em tela vermelha legível
      · httpGet com fallback (game.HttpGet → syn.request → request)
]]

-- ============================================================
-- OVERLAY DE ERRO (aparece se qualquer coisa falhar)
-- ============================================================
local function showErrorOverlay(msg)
    pcall(function()
        local parent = (gethui and gethui()) or game:GetService("CoreGui") or game.Players.LocalPlayer:WaitForChild("PlayerGui")
        local sg = Instance.new("ScreenGui")
        sg.Name = "ZeroHubError"
        sg.ResetOnSpawn = false
        sg.IgnoreGuiInset = true
        sg.Parent = parent
        local lbl = Instance.new("TextLabel")
        lbl.Size = UDim2.new(1, -40, 0, 260)
        lbl.Position = UDim2.new(0, 20, 0, 20)
        lbl.BackgroundColor3 = Color3.fromRGB(40, 0, 0)
        lbl.BorderSizePixel = 0
        lbl.TextColor3 = Color3.fromRGB(255, 120, 120)
        lbl.TextSize = 14
        lbl.Font = Enum.Font.Code
        lbl.TextWrapped = true
        lbl.TextXAlignment = Enum.TextXAlignment.Left
        lbl.TextYAlignment = Enum.TextYAlignment.Top
        lbl.Text = "[ZERO HUB] Erro:\n\n" .. tostring(msg)
        lbl.Parent = sg
    end)
    warn("[ZERO HUB] " .. tostring(msg))
end

-- ============================================================
-- BODY — pcall protege tudo
-- ============================================================
local ok, err = pcall(function()

local Players           = game:GetService("Players")
local RunService        = game:GetService("RunService")
local UserInputService  = game:GetService("UserInputService")
local Workspace         = game:GetService("Workspace")
local LocalPlayer       = Players.LocalPlayer
local Camera            = Workspace.CurrentCamera

-- ============================================================
-- HTTP getter robusto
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
    aimEnabled = false, aimPart = "Head", aimFov = 120, aimSmooth = 0.18,
    aimKey = "MouseButton2",
    espBox = false, espChams = false, espName = false,
    espColor = Color3.fromRGB(0, 255, 140), espMaxDist = 800,
    magicEnabled = false, magicPart = "Head", magicFov = 200, magicShowTarget = true,
    scannerEnabled = false, scannerConsole = false,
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
-- SCANNER CORE
-- ============================================================
local remoteMap = {}
local scannerGui, scannerList, scannerFilter
local scannerOpen = false

local function buildRemoteEntry(remote, method, args)
    local entry = remoteMap[remote]
    if not entry then
        entry = {
            remote = remote, name = remote.Name, className = remote.ClassName,
            path = remote:GetFullName(), methods = {}, lastArgs = args, count = 0,
        }
        remoteMap[remote] = entry
        table.insert(getgenv().ZeroHubRemotes, entry)
    end
    entry.count = entry.count + 1
    entry.lastArgs = args
    if method then entry.methods[method] = (entry.methods[method] or 0) + 1 end
    return entry
end

local function scanRemotes()
    getgenv().ZeroHubRemotes = {}
    remoteMap = {}
    for _, obj in ipairs(game:GetDescendants()) do
        if obj:IsA("RemoteEvent")
            or obj:IsA("RemoteFunction")
            or obj:IsA("UnreliableRemoteEvent") then
            buildRemoteEntry(obj, nil, nil)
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
    table.sort(list, function(a, b) return (a.count or 0) > (b.count or 0) end)

    for _, entry in ipairs(list) do
        local hay = string.lower(entry.name .. " " .. entry.path)
        if filter == "" or string.find(hay, filter, 1, true) then
            local row = Instance.new("Frame")
            row.Size = UDim2.new(1, -10, 0, 46)
            row.BackgroundColor3 = Color3.fromRGB(24, 24, 32)
            row.BorderSizePixel = 0
            row.Parent = scannerList

            local title = Instance.new("TextLabel")
            title.Size = UDim2.new(1, -90, 0, 22)
            title.Position = UDim2.new(0, 6, 0, 3)
            title.BackgroundTransparency = 1
            title.Text = string.format("[%s] %s  (%d)", entry.className, entry.name, entry.count or 0)
            title.TextColor3 = Color3.fromRGB(0, 255, 140)
            title.TextXAlignment = Enum.TextXAlignment.Left
            title.TextSize = 13
            title.Font = Enum.Font.Code
            title.Parent = row

            local path = Instance.new("TextLabel")
            path.Size = UDim2.new(1, -90, 0, 18)
            path.Position = UDim2.new(0, 6, 0, 24)
            path.BackgroundTransparency = 1
            path.Text = entry.path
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
                if setclipboard then
                    setclipboard(entry.path)
                    pcall(function()
                        if Rayfield and Rayfield.Notify then
                            Rayfield:Notify({ Title = "Copiado", Content = entry.path, Duration = 3 })
                        end
                    end)
                end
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
    scannerFilter.PlaceholderText = "Filtrar por nome ou caminho..."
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
        scanRemotes()
        refreshScannerUI()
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
    if scannerOpen then
        scanRemotes()
        refreshScannerUI()
    end
end

scanRemotes()

-- ============================================================
-- CARREGA RAYFIELD — URL correta + fallback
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
                    Rayfield = res
                    break
                else
                    lastErr = "[ZERO HUB] Rayfield rodou mas retornou inválido (" .. url .. ") -> " .. tostring(res)
                end
            else
                lastErr = "[ZERO HUB] loadstring falhou em " .. url .. " -> " .. tostring(cErr)
            end
        else
            lastErr = "[ZERO HUB] HttpGet não retornou nada em " .. url
        end
    end
    if not Rayfield then
        error(lastErr or "[ZERO HUB] Rayfield não carregou em nenhuma fonte")
    end
end

local function notify(title, content, duration)
    pcall(function()
        if Rayfield and Rayfield.Notify then
            Rayfield:Notify({ Title = title, Content = content, Duration = duration or 4 })
        elseif Rayfield and Rayfield.NotifyWindow then
            Rayfield:NotifyWindow({ Title = title, Content = content, Duration = duration or 4 })
        end
    end)
end

-- ============================================================
-- WINDOW + TABS (CreateTab posicional — correção principal)
-- ============================================================
local Window = Rayfield:CreateWindow({
    Name = "ZERO HUB",
    LoadingTitle = "ZERO HUB",
    LoadingSubtitle = "carregando",
    ConfigurationSaving = { Enabled = false, FolderName = "ZeroHub", FileName = "cfg" },
})

local function makeTab(name, icon)
    local okT, tab = pcall(function() return Window:CreateTab(name, icon) end)
    if okT and tab then return tab end
    local okT2, tab2 = pcall(function() return Window:CreateTab({ Name = name, Icon = icon }) end)
    if okT2 and tab2 then return tab2 end
    error("[ZERO HUB] CreateTab falhou para '" .. name .. "' -> " .. tostring(tab))
end

local AimTab   = makeTab("Aimbot",       "crosshair")
local EspTab   = makeTab("ESP",          "eye")
local MagicTab = makeTab("Magic Bullet", "zap")
local ScanTab  = makeTab("Scanner",      "radio")

-- ============================================================
-- AIMBOT — controles
-- ============================================================
AimTab:CreateSection("Camera Aim")
AimTab:CreateToggle({ Name = "Ativar Aimbot", CurrentValue = false, Flag = "aimEnabled",
    Callback = function(v) CFG.aimEnabled = v end })
AimTab:CreateDropdown({ Name = "Parte alvo", Options = { "Head", "Neck", "Chest" },
    CurrentOption = { "Head" }, MultipleOptions = false, Flag = "aimPart",
    Callback = function(o) local v = o[1] or o; CFG.aimPart = tostring(v) end })
AimTab:CreateSlider({ Name = "FOV (px)", Range = { 40, 600 }, Increment = 5, Suffix = "px",
    CurrentValue = 120, Flag = "aimFov", Callback = function(v) CFG.aimFov = v end })
AimTab:CreateSlider({ Name = "Suavidade", Range = { 0.05, 1 }, Increment = 0.01,
    CurrentValue = 0.18, Flag = "aimSmooth", Callback = function(v) CFG.aimSmooth = v end })
AimTab:CreateKeybind({ Name = "Tecla de mira", CurrentKeybind = "MouseButton2",
    HoldToInteract = false, Flag = "aimKey",
    Callback = function(k) CFG.aimKey = tostring(k) end })

-- ============================================================
-- ESP — controles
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
EspTab:CreateSlider({ Name = "Distância máxima (studs)", Range = { 100, 2000 },
    Increment = 50, Suffix = "studs", CurrentValue = 800, Flag = "espMaxDist",
    Callback = function(v) CFG.espMaxDist = v end })

-- ============================================================
-- MAGIC BULLET — controles
-- ============================================================
MagicTab:CreateSection("Redirecionamento de projétil")
MagicTab:CreateToggle({ Name = "Ativar Magic Bullet", CurrentValue = false, Flag = "magicEnabled",
    Callback = function(v)
        CFG.magicEnabled = v
        if v then notify("Magic Bullet", "Hook ativo. Dispare — o projétil vai pro alvo.", 5) end
    end })
MagicTab:CreateDropdown({ Name = "Parte alvo", Options = { "Head", "Neck", "Chest" },
    CurrentOption = { "Head" }, MultipleOptions = false, Flag = "magicPart",
    Callback = function(o) local v = o[1] or o; CFG.magicPart = tostring(v) end })
MagicTab:CreateSlider({ Name = "FOV silencioso (px)", Range = { 40, 800 }, Increment = 10,
    Suffix = "px", CurrentValue = 200, Flag = "magicFov",
    Callback = function(v) CFG.magicFov = v end })
MagicTab:CreateToggle({ Name = "Mostrar alvo atual", CurrentValue = true, Flag = "magicShowTarget",
    Callback = function(v) CFG.magicShowTarget = v end })

-- ============================================================
-- SCANNER — controles
-- ============================================================
ScanTab:CreateSection("Remote Events / Functions")
ScanTab:CreateToggle({ Name = "Capturar chamadas em tempo real", CurrentValue = false,
    Flag = "scannerEnabled", Callback = function(v) CFG.scannerEnabled = v end })
ScanTab:CreateToggle({ Name = "Log no console (F9)", CurrentValue = false,
    Flag = "scannerConsole", Callback = function(v) CFG.scannerConsole = v end })
ScanTab:CreateButton({ Name = "Escanear agora", Callback = function()
    scanRemotes()
    notify("Scanner", string.format("%d remotes encontrados.", #(getgenv().ZeroHubRemotes or {})), 4)
end })
ScanTab:CreateButton({ Name = "Abrir lista de remotes", Callback = function()
    toggleScannerUI()
end })

-- ============================================================
-- MAGIC BULLET — reescrita de direção
-- ============================================================
local function rewriteDir(args, originHint)
    local target = getClosestTarget(CFG.magicFov, CFG.magicPart)
    if not target then return args end
    local pos = aimPosition(target.Character, CFG.magicPart)
    if not pos then return args end

    local vecIdx = {}
    for i, v in ipairs(args) do
        if typeof(v) == "Vector3" then vecIdx[#vecIdx + 1] = i end
    end
    if #vecIdx >= 2 then
        local origin = args[vecIdx[1]]
        local dir = pos - origin
        if dir.Magnitude > 1e-3 then args[vecIdx[2]] = dir.Unit * 1000 end
    elseif #vecIdx == 1 then
        local origin = originHint or Camera.CFrame.Position
        local dir = pos - origin
        if dir.Magnitude > 1e-3 then args[vecIdx[1]] = dir.Unit * 1000 end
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

    if CFG.scannerEnabled and (method == "FireServer" or method == "InvokeServer") then
        if self:IsA("RemoteEvent") or self:IsA("RemoteFunction") or self:IsA("UnreliableRemoteEvent") then
            buildRemoteEntry(self, method, args)
            if CFG.scannerConsole then
                print(string.format("[ZeroScanner] %s -> %s", self:GetFullName(), method), args)
            end
            if scannerOpen then refreshScannerUI() end
        end
    end

    if CFG.magicEnabled and method == "FireServer" and typeof(self) == "Instance"
        and (self:IsA("RemoteEvent") or self:IsA("UnreliableRemoteEvent")) then
        args = rewriteDir(args, nil)
        return oldNamecall(self, table.unpack(args))
    end

    if CFG.magicEnabled and method == "Raycast" then
        local origin, dir = args[1], args[2]
        if typeof(origin) == "Vector3" and typeof(dir) == "Vector3" then
            local target = getClosestTarget(CFG.magicFov, CFG.magicPart)
            if target then
                local pos = aimPosition(target.Character, CFG.magicPart)
                if pos then
                    local nd = pos - origin
                    if nd.Magnitude > 1e-3 then args[2] = nd.Unit * dir.Magnitude end
                end
            end
        end
        return oldNamecall(self, table.unpack(args))
    end

    if CFG.magicEnabled and method == "FindPartOnRayWithIgnoreList" then
        local ray = args[1]
        if typeof(ray) == "Ray" then
            local target = getClosestTarget(CFG.magicFov, CFG.magicPart)
            if target then
                local pos = aimPosition(target.Character, CFG.magicPart)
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
            warn("[ZERO HUB] hook __namecall falhou — magic bullet e scanner ficam inativos")
        end
    end
end

-- ============================================================
-- AIMBOT — input + loop
-- ============================================================
local aiming = false
UserInputService.InputBegan:Connect(function(input, gpe)
    if gpe then return end
    if input.KeyCode.Name == CFG.aimKey or input.UserInputType.Name == CFG.aimKey then
        aiming = true
    end
end)
UserInputService.InputEnded:Connect(function(input)
    if input.KeyCode.Name == CFG.aimKey or input.UserInputType.Name == CFG.aimKey then
        aiming = false
    end
end)

RunService.RenderStepped:Connect(function()
    if not CFG.aimEnabled or not aiming then return end
    local target = getClosestTarget(CFG.aimFov, CFG.aimPart)
    if not target then return end
    local camPos = Camera.CFrame.Position
    local goal = CFrame.new(camPos, target.Position)
    Camera.CFrame = Camera.CFrame:Lerp(goal, math.clamp(CFG.aimSmooth, 0.01, 1))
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
-- INDICADOR MAGIC BULLET
-- ============================================================
local targetIndicator = Instance.new("BillboardGui")
targetIndicator.Name = "ZeroMagicTarget"
targetIndicator.Size = UDim2.new(0, 140, 0, 24)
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
    if not CFG.magicEnabled or not CFG.magicShowTarget then
        targetIndicator.Adornee = nil
        return
    end
    local t = getClosestTarget(CFG.magicFov, CFG.magicPart)
    if t and t.Character then
        local p = getAimPart(t.Character, CFG.magicPart)
        targetIndicator.Adornee = p
        targetLabel.Text = "MAGIC: " .. t.Player.Name
    else
        targetIndicator.Adornee = nil
    end
end)

notify("ZERO HUB v3 carregado", "Aimbot · ESP · Magic Bullet · Scanner", 5)

end) -- fim do pcall

if not ok then
    showErrorOverlay(err)
end
