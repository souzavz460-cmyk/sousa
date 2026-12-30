--[[
    SOUSA MODS v1.18.7  (Luau, mobile UI) - RGB / FPS / Skin / Prox Patch
    Versão sem Aimbot. ESP, HUD e avisos trazidos da versão completa.
]]

local genv = (type(getgenv) == "function" and getgenv()) or _G

local function main()

local Players           = game:GetService("Players")
local RunService        = game:GetService("RunService")
local UserInputService  = game:GetService("UserInputService")
local GuiService         = game:GetService("GuiService")
local Workspace         = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local HttpService       = game:GetService("HttpService")
local Lighting          = game:GetService("Lighting")

local LocalPlayer = Players.LocalPlayer
if not LocalPlayer then
    Players:GetPropertyChangedSignal("LocalPlayer"):Wait()
    LocalPlayer = Players.LocalPlayer
end

local VERSION = "1.18.7"
local BRAND = "Sousa Mods"
local unpack = table.unpack or unpack
local function pack(...) return { n = select("#", ...), ... } end
local function isFn(f) return type(f) == "function" end

local function clamp(v, lo, hi)
    if v < lo then return lo elseif v > hi then return hi end
    return v
end

local Toast = {}
local function notify(title, msg)
    print(string.format("[%s] %s: %s", BRAND, tostring(title), tostring(msg or "")))
    if Toast.show then pcall(Toast.show, title, msg) end
end

-- Acesso por função, liberado somente depois da validação da licença.
-- Keys antigas sem "permissions" mantêm as funções comuns; TP Tool sempre exige liberação explícita.
local FeatureAccess = { active = false, permissions = nil }
local function hasFeatureAccess(feature)
    if not FeatureAccess.active then return false end
    local permissions = FeatureAccess.permissions

    -- TP Tool é exclusiva: precisa estar marcada explicitamente como true
    -- no registro da key. Não herda acesso completo nem wildcard legado.
    if feature == "tptoolbreno" then
        return type(permissions) == "table" and permissions.tptoolbreno == true
    end

    -- Compatibilidade das keys antigas: se não houver objeto de permissões,
    -- as funções comuns continuam liberadas.
    if type(permissions) ~= "table" then return true end
    if permissions["*"] == true or permissions[feature] == true then return true end
    for _, value in ipairs(permissions) do
        if tostring(value) == feature then return true end
    end
    return false
end

local function requireFeatureAccess(feature, label)
    if hasFeatureAccess(feature) then return true end
    notify("Acesso restrito", (label or feature) .. " não está liberado nesta key.")
    return false
end

-- ============================================================
-- Capacidades do executor (tudo opcional, nada é assumido)
-- ============================================================
local Env = { dead = false }
local Cap = {
    newcclosure       = isFn(newcclosure),
    setnamecallmethod = isFn(setnamecallmethod),
    hook              = isFn(hookmetamethod) and isFn(getnamecallmethod) and isFn(checkcaller),
    rawhook           = isFn(getrawmetatable) and isFn(getnamecallmethod) and isFn(checkcaller)
                        and (isFn(setreadonly) or isFn(make_writeable)),
    clipboard         = isFn(setclipboard) or isFn(toclipboard),
    fs                = isFn(writefile) and isFn(readfile) and isFn(isfile),
    mouse1click       = isFn(mouse1click),
    checkcaller       = isFn(checkcaller),
    hookfunc          = isFn(hookfunction),
}
Cap.canHook = Cap.hook or Cap.rawhook
Cap.setFpsCap = isFn(setfpscap)
Cap.getFpsCap = isFn(getfpscap)
local wrapC = (Cap.newcclosure and newcclosure) or function(f) return f end

local FPSControl = { original = nil, changed = false, mode = "off" }
if Cap.getFpsCap then
    local ok, value = pcall(getfpscap)
    if ok and type(value) == "number" and value > 0 then
        FPSControl.original = value
    end
end

-- setfpscap define um teto alto; a taxa real continua limitada pelo aparelho.
function FPSControl.setMode(mode)
    if not Cap.setFpsCap then
        return false, "Este executor não oferece setfpscap."
    end
    local target
    if mode == "max" then
        target = 1000
    elseif mode == "120" then
        target = 120
    else
        target = FPSControl.original or 60
        mode = "off"
    end
    local ok, err = pcall(setfpscap, target)
    if not ok then
        return false, tostring(err)
    end
    FPSControl.mode = mode
    FPSControl.changed = mode ~= "off"
    return true, target
end

function FPSControl.restore()
    if FPSControl.changed and Cap.setFpsCap then
        pcall(setfpscap, FPSControl.original or 60)
        FPSControl.changed = false
        FPSControl.mode = "off"
    end
end

-- ============================================================
-- Janitor (tudo que precisa ser desfeito no Unload)
-- ============================================================
local Janitor = { items = {} }
function Janitor.add(item)
    Janitor.items[#Janitor.items + 1] = item
    return item
end
function Janitor.connect(signal, fn)
    return Janitor.add(signal:Connect(fn))
end
function Janitor.clean()
    local items = Janitor.items
    Janitor.items = {}
    for i = #items, 1, -1 do
        local it = items[i]
        local t = typeof(it)
        if t == "RBXScriptConnection" then
            pcall(function() it:Disconnect() end)
        elseif t == "Instance" then
            pcall(function() it:Destroy() end)
        elseif t == "function" then
            pcall(it)
        end
    end
end

local errLast = {}
local function safe(tag, fn, ...)
    local ok, e = pcall(fn, ...)
    if not ok then
        local now = os.clock()
        if not errLast[tag] or now - errLast[tag] > 8 then
            errLast[tag] = now
            warn("[" .. BRAND .. "] erro em " .. tag .. ": " .. tostring(e))
        end
    end
    return ok
end

-- ============================================================
-- Configuração
-- ============================================================
local DEFAULTS = {
    silentShowFov = true, silentMarker = true,
    espEnabled = false, espBox = true, espBoxStyle = "Corners", espHealth = true,
    espName = true, espDist = true, espTracer = false, espTracerFrom = "Bottom",
    espSkeleton = false, espChams = false, espTeamColor = false,
    espVisCheck = false, espColor = Color3.fromRGB(0, 255, 140),
    espVisColor = Color3.fromRGB(255, 80, 80), espTextSize = 13,
    flyShowButtons = UserInputService.TouchEnabled, hud = true, notifications = true,
    tgtTeamCheck = true, tgtIgnoreFF = true, tgtIgnoreFriends = false, tgtMaxDist = 0,
    fovCenter = "Screen",
    trigEnabled = false, trigDelay = 0.05, trigRate = 8, trigMaxDist = 600,
    trigToolOnly = true, trigMethod = "Tool",
    silentEnabled = false, silentPart = "Head", silentFov = 200, silentHitChance = 100,
    silentPredict = 0, silentWallCheck = true,
    silentRaycast = true, silentFindPart = true, silentMouse = true, silentRemote = true,
    silentRemoteFormat = "Auto", silentHookMethod = "Namecall",
    noRecoilEnabled = false, noRecoilStrength = 0.6,
    infiniteAmmoEnabled = false, infiniteAmmoValue = 999,
    noReloadEnabled = false, noReloadValue = 999,
    uiAccentColor = Color3.fromRGB(240, 52, 10),
    hitboxEnabled = false, hitboxScale = 1.5,
    proxEnabled = false, proxScale = 3, proxFov = 220, proxMaxDist = 1500,
    proxDistance = 500, proxPart = "Head", proxVisual = false,
    huntEnabled = false, huntDelay = 4, huntDistance = 6,
    espTeams = true, espMaxDist = 0,
    speedEnabled = false, speedValue = 60, speedMode = "WalkSpeed", speedRamp = 0,
    speedSprintKey = "None", speedSprintMult = 1.5,
    flyEnabled = false, flyMode = "Híbrido", flySpeed = 80, flyStyle = "Camera", flyGyro = true,
    flyKey = "None", flyHybridSpeed = 40, flyHybridHover = true,
    scannerCapture = false, scannerLog = false,
    fps120 = false, fpsMax = false, rgbTheme = false,
    screenStretchEnabled = false, screenStretchFov = 100,
}
local CFG = {}
for k, v in pairs(DEFAULTS) do CFG[k] = v end

-- Referência estática usada para restaurar a cor ao sair do RGB.
local RGBTheme = {
    enabled = false,
    baseColor = CFG.uiAccentColor,
    connection = nil,
    targets = {},
    accumulator = 0,
}
local setRGBTheme

local ScreenStretch = { enabled = false, states = setmetatable({}, { __mode = "k" }) }
function ScreenStretch.apply()
    if not ScreenStretch.enabled then return false end
    local cam = Workspace.CurrentCamera
    if not cam then return false end
    if not ScreenStretch.states[cam] then
        ScreenStretch.states[cam] = { fov = cam.FieldOfView }
    end
    local target = clamp(tonumber(CFG.screenStretchFov) or 100, 70, 120)
    return pcall(function() cam.FieldOfView = target end)
end
function ScreenStretch.restoreStored()
    for cam, state in pairs(ScreenStretch.states) do
        pcall(function()
            if cam and cam.Parent then cam.FieldOfView = state.fov end
        end)
    end
    ScreenStretch.states = setmetatable({}, { __mode = "k" })
end
function ScreenStretch.setEnabled(enabled)
    ScreenStretch.enabled = enabled and true or false
    if ScreenStretch.enabled then
        local ok = ScreenStretch.apply()
        return ok, ok and "Efeito Wide ativado." or "Câmera indisponível para aplicar o efeito."
    end
    ScreenStretch.restoreStored()
    return true, "FOV original restaurado."
end
function ScreenStretch.setFov(value)
    CFG.screenStretchFov = clamp(tonumber(value) or 100, 70, 120)
    if ScreenStretch.enabled then return ScreenStretch.apply() end
    return true
end
Janitor.connect(Workspace:GetPropertyChangedSignal("CurrentCamera"), function()
    if ScreenStretch.enabled then
        ScreenStretch.restoreStored()
        ScreenStretch.apply()
    end
end)

-- ============================================================
-- Helpers compartilhados
-- ============================================================
local function inputMatches(input, name)
    if not name or name == "None" then return false end
    local t = input.UserInputType
    if t == Enum.UserInputType.Keyboard then
        return input.KeyCode.Name == name
    end
    return t.Name == name
end

local function equippedTool()
    local c = LocalPlayer.Character
    return c and c:FindFirstChildOfClass("Tool")
end

local function findCharacterRoot(char)
    local candidates = {}
    local function add(part)
        if part and part:IsA("BasePart") then
            candidates[#candidates + 1] = part
        end
    end
    add(char:FindFirstChild("HumanoidRootPart", true))
    add(char.PrimaryPart)
    add(char:FindFirstChild("UpperTorso", true))
    add(char:FindFirstChild("LowerTorso", true))
    add(char:FindFirstChild("Torso", true))
    add(char:FindFirstChild("Head", true))
    if candidates[1] then return candidates[1] end
    local ok, part = pcall(function() return char:FindFirstChildWhichIsA("BasePart", true) end)
    return (ok and part) or nil
end

local function charParts(plr)
    local char = plr and plr.Character
    if not char or not char:IsA("Model") then return nil end
    local hum = char:FindFirstChildOfClass("Humanoid") or char:FindFirstChildWhichIsA("Humanoid", true)
    if not hum or hum.Health <= 0 then return nil end
    local root = findCharacterRoot(char)
    if not root then return nil end
    return char, hum, root
end

local function isTeammate(plr)
    if plr == LocalPlayer then return true end
    local mine, theirs = LocalPlayer.Team, plr.Team
    if mine == nil or theirs == nil then return false end
    return mine == theirs
end

local friendCache = {}
local function isFriend(plr)
    local c = friendCache[plr.UserId]
    if c == nil then
        friendCache[plr.UserId] = false
        task.spawn(function()
            local ok, res = pcall(function() return LocalPlayer:IsFriendsWith(plr.UserId) end)
            friendCache[plr.UserId] = (ok and res == true)
        end)
        return false
    end
    return c
end

local function targetParts(plr)
    if plr == LocalPlayer then return nil end
    local char, hum, root = charParts(plr)
    if not char then return nil end
    if CFG.tgtTeamCheck and isTeammate(plr) then return nil end
    if CFG.tgtIgnoreFF and char:FindFirstChildOfClass("ForceField") then return nil end
    if CFG.tgtIgnoreFriends and isFriend(plr) then return nil end
    return char, hum, root
end

local function pathOf(inst)
    local ok, p = pcall(function() return inst:GetFullName() end)
    return ok and p or tostring(inst)
end

local Diag = {}
function Diag.lineFor(plr)
    local cam = Workspace.CurrentCamera
    local camPos = cam and cam.CFrame.Position
    local char = plr.Character
    local hasChar = char ~= nil
    local hum = hasChar and (char:FindFirstChildOfClass("Humanoid") or char:FindFirstChildWhichIsA("Humanoid", true))
    local alive = hum ~= nil and hum.Health > 0
    local okRoot, root = pcall(findCharacterRoot, char)
    root = okRoot and root or nil
    local dist = (root and camPos) and (root.Position - camPos).Magnitude or nil
    local team = isTeammate(plr)
    local friend = isFriend(plr)
    local ff = hasChar and char:FindFirstChildOfClass("ForceField") ~= nil
    local espOk = hasChar and root ~= nil and alive and (CFG.espTeams or not team)
        and (CFG.espMaxDist <= 0 or not dist or dist <= CFG.espMaxDist)
    local silentOk = hasChar and root ~= nil and alive and not (CFG.tgtTeamCheck and team)
        and not (CFG.tgtIgnoreFF and ff) and not (CFG.tgtIgnoreFriends and friend)
        and (CFG.tgtMaxDist <= 0 or not dist or dist <= CFG.tgtMaxDist)
    local function yn(b) return b and "sim" or "não" end
    return string.format(
        "%s | char=%s vivo=%s root=%s dist=%s | time=%s amigo=%s forcefield=%s | ESP=%s Silent=%s",
        plr.Name, yn(hasChar), yn(alive), yn(root ~= nil), dist and string.format("%d", dist) or "?",
        yn(team), yn(friend), yn(ff), espOk and "mostra" or "ESCONDE", silentOk and "mira" or "IGNORA"
    ), espOk, silentOk
end

function Diag.report()
    if not requireFeatureAccess("scanner", "Diagnóstico") then return end
    local list = Players:GetPlayers()
    local lines, hidden = {}, 0
    for i = 1, #list do
        local plr = list[i]
        if plr ~= LocalPlayer then
            local ok, line, espOk, silentOk = pcall(Diag.lineFor, plr)
            if ok then
                print("[Sousa Mods][Diagnóstico] " .. line)
                lines[#lines + 1] = line
                if not espOk or not silentOk then hidden = hidden + 1 end
            else
                print("[Sousa Mods][Diagnóstico] " .. plr.Name .. " | erro ao checar: " .. tostring(line))
                hidden = hidden + 1
            end
        end
    end
    if #lines == 0 then
        notify("Diagnóstico", "Nenhum outro jogador no servidor agora.")
        return
    end
    notify("Diagnóstico (F9 pro detalhe)", #lines .. " jogador(es) listado(s), " .. hidden .. " com algum filtro ativo.")
end

-- ============================================================
-- Limpeza de uma sessão anterior
-- ============================================================
do
    pcall(function() RunService:UnbindFromRenderStep("ZeroAimbot") end)
    for _, g in ipairs({ "SousaMods", "ZeroHub" }) do
        local old = genv[g]
        if type(old) == "table" then
            if isFn(old.Unload) then
                pcall(old.Unload)
            else
                old.aimEnabled = false; old.silentEnabled = false; old.flyEnabled = false
                old.speedEnabled = false; old.scannerEnabled = false
            end
        end
        genv[g] = nil
    end
end

-- ============================================================
-- Seleção de alvo (compartilhada por Silent e Triggerbot)
-- ============================================================
local Targeting = {}
do
    local rayParams = RaycastParams.new()
    local okf = pcall(function() rayParams.FilterType = Enum.RaycastFilterType.Exclude end)
    if not okf then pcall(function() rayParams.FilterType = Enum.RaycastFilterType.Blacklist end) end
    rayParams.IgnoreWater = true
    Targeting.rayParams = rayParams

    local visCache = setmetatable({}, { __mode = "k" })
    local CLOSEST_SET = { "Head", "Chest", "Root" }

    function Targeting.ignoreList()
        local ig = {}
        local c = LocalPlayer.Character
        if c then ig[#ig + 1] = c end
        local cam = Workspace.CurrentCamera
        if cam then ig[#ig + 1] = cam end
        return ig
    end

    function Targeting.center(mode)
        if mode == "Mouse" and UserInputService.MouseEnabled then
            return UserInputService:GetMouseLocation()
        end
        local cam = Workspace.CurrentCamera
        local vs = (cam and cam.ViewportSize) or Vector2.new(800, 450)
        return Vector2.new(vs.X * 0.5, vs.Y * 0.5)
    end

    -- GetMouseLocation retorna coordenadas de tela; o centro da câmera usa viewport.
    function Targeting.rayFromCenter(cam, mode)
        local center = Targeting.center(mode)
        if mode == "Mouse" and UserInputService.MouseEnabled then
            return cam:ScreenPointToRay(center.X, center.Y)
        end
        return cam:ViewportPointToRay(center.X, center.Y)
    end

    local function firstBasePart(char, names)
        for i = 1, #names do
            local p = char:FindFirstChild(names[i], true)
            if p and p:IsA("BasePart") then return p end
        end
        return nil
    end

    function Targeting.pointOf(char, which)
        local head = firstBasePart(char, { "Head" })
        local torso = firstBasePart(char, { "UpperTorso", "Torso", "LowerTorso" })
        local root = findCharacterRoot(char)

        if which == "Head" then
            local p = head or torso or root
            if p then return p.Position, p end
        elseif which == "Chest" then
            local p = torso or root or head
            if p then return p.Position, p end
        elseif which == "Root" then
            local p = root or torso or head
            if p then return p.Position, p end
        elseif which == "Neck" then
            if head and torso then return (head.Position + torso.Position) * 0.5, head end
            local p = head or torso or root
            if p then return p.Position, p end
        end
        local fallback = firstBasePart(char, { "HumanoidRootPart", "Head", "UpperTorso", "Torso", "LowerTorso" })
        if not fallback then
            local ok, part = pcall(function() return char:FindFirstChildWhichIsA("BasePart", true) end)
            if ok then fallback = part end
        end
        if fallback then return fallback.Position, fallback end
        return nil
    end

    local function closestPoint(char, cam, center)
        local bestPos, bestPart, bestD = nil, nil, math.huge
        for i = 1, #CLOSEST_SET do
            local pos, part = Targeting.pointOf(char, CLOSEST_SET[i])
            if pos and part then
                local sp = cam:WorldToViewportPoint(pos)
                if sp.Z > 0 then
                    local dx, dy = sp.X - center.X, sp.Y - center.Y
                    local d = dx * dx + dy * dy
                    if d < bestD then bestD, bestPos, bestPart = d, pos, part end
                end
            end
        end
        return bestPos, bestPart
    end

    function Targeting.visible(origin, pos, char)
        local now = os.clock()
        local c = visCache[char]
        if c and now - c.t < 0.06
           and (c.origin - origin).Magnitude < 1
           and (c.pos - pos).Magnitude < 1 then
            return c.v
        end
        local ignore = Targeting.ignoreList()
        local dir = pos - origin
        local result = false
        for _ = 1, 32 do
            rayParams.FilterDescendantsInstances = ignore
            local hit = Workspace:Raycast(origin, dir, rayParams)
            if not hit then result = true; break end
            local inst = hit.Instance
            if inst:IsDescendantOf(char) then result = true; break end
            local okp, seeThru = pcall(function()
                return inst.Transparency >= 0.9 or not inst.CanCollide
            end)
            if okp and seeThru then
                ignore[#ignore + 1] = inst
            else
                break
            end
        end
        visCache[char] = { t = now, v = result, origin = origin, pos = pos }
        return result
    end

    function Targeting.pick(o)
        local cam = Workspace.CurrentCamera
        if not cam then return nil end
        local center = Targeting.center(o.center)
        local camPos = cam.CFrame.Position
        local cands = {}
        local list = Players:GetPlayers()

        for i = 1, #list do
            local plr = list[i]
            local okCandidate, candidate = pcall(function()
                local char, hum, root = targetParts(plr)
                if not char then return nil end

                local sticky = (o.sticky ~= nil and o.sticky == plr)
                local fov = sticky and (o.fov * 1.35) or o.fov
                local pos, part
                if o.part == "Closest" then
                    pos, part = closestPoint(char, cam, center)
                else
                    pos, part = Targeting.pointOf(char, o.part)
                end
                if not pos or not part then return nil end

                if o.predict and o.predict > 0 then
                    pos = pos + part.AssemblyLinearVelocity * o.predict
                end

                local sp = cam:WorldToViewportPoint(pos)
                if sp.Z <= 0 then return nil end
                local dx, dy = sp.X - center.X, sp.Y - center.Y
                local d2 = math.sqrt(dx * dx + dy * dy)
                local dist = (root.Position - camPos).Magnitude
                local withinMax = (o.maxDist == nil) or (o.maxDist <= 0) or (dist <= o.maxDist)
                if d2 > fov or not withinMax then return nil end

                local score
                if o.priority == "Distance" then score = dist
                elseif o.priority == "Health" then score = hum.Health
                else score = d2 end
                if sticky then score = score - 1e9 end

                return {
                    player = plr, char = char, hum = hum, root = root, pos = pos, part = part,
                    d2 = d2, dist = dist, score = score, screen = Vector2.new(sp.X, sp.Y),
                }
            end)
            if okCandidate and candidate then
                cands[#cands + 1] = candidate
            end
        end

        if #cands == 0 then return nil end
        table.sort(cands, function(a, b) return a.score < b.score end)
        for i = 1, #cands do
            local c = cands[i]
            if not o.wall then return c end
            local okVisible, isVisible = pcall(Targeting.visible, camPos, c.pos, c.char)
            if okVisible and isVisible then return c end
        end
        return nil
    end

    function Targeting.enemyOfInstance(inst)
        -- Alguns jogos colocam a peça atingida dentro de Models auxiliares.
        -- Sobe a hierarquia até encontrar o Model que realmente pertence ao Player.
        local node = inst
        while node and node ~= Workspace do
            if node:IsA("Model") then
                local plr = Players:GetPlayerFromCharacter(node)
                if plr then
                    local char = targetParts(plr)
                    if char then return plr, char end
                    return nil
                end
            end
            node = node.Parent
        end
        return nil
    end
end

-- ============================================================
-- Triggerbot, Anti-recoil, NoReload, Munição infinita e Caça automática
-- ============================================================
local Trig = { since = nil, target = nil, last = 0, vim = nil, vimTried = false }
local NoRecoil = { lastFireTime = 0, basePitch = nil }
function NoRecoil.onFire()
    NoRecoil.lastFireTime = os.clock()
end

function Trig.getVim()
    if not Trig.vimTried then
        Trig.vimTried = true
        local ok, v = pcall(function() return game:GetService("VirtualInputManager") end)
        if ok then Trig.vim = v end
    end
    return Trig.vim
end

local function triggerClickPosition()
    if CFG.fovCenter == "Mouse" and UserInputService.MouseEnabled then
        return UserInputService:GetMouseLocation()
    end
    local cam = Workspace.CurrentCamera
    local viewport = (cam and cam.ViewportSize) or Vector2.new(800, 450)
    local inset = GuiService:GetGuiInset()
    return Vector2.new(viewport.X * 0.5 + inset.X, viewport.Y * 0.5 + inset.Y)
end

function Trig.fire()
    local fired = false

    if CFG.trigMethod == "Tool" then
        local tool = equippedTool()
        if tool and tool.Enabled then
            local ok = pcall(function() tool:Activate() end)
            fired = ok
        end
    end

    -- mouse1click atua no cursor real; só serve quando o alvo é o próprio mouse.
    if not fired and Cap.mouse1click
        and CFG.fovCenter == "Mouse" and UserInputService.MouseEnabled then
        local ok = pcall(mouse1click)
        fired = ok
    end

    -- Último fallback para executores que expõem VirtualInputManager.
    if not fired then
        local vim = Trig.getVim()
        if vim then
            local c = triggerClickPosition()
            local ok = pcall(function()
                vim:SendMouseButtonEvent(c.X, c.Y, 0, true, game, 0)
            end)
            if ok then
                fired = true
                task.delay(0.03, function()
                    pcall(function() vim:SendMouseButtonEvent(c.X, c.Y, 0, false, game, 0) end)
                end)
            end
        end
    end

    if fired then NoRecoil.onFire() end
    return fired
end

function Trig.step()
    if not hasFeatureAccess("trigger") then
        CFG.trigEnabled = false
        Trig.since, Trig.target = nil, nil
        return
    end
    if not CFG.trigEnabled then
        Trig.since, Trig.target = nil, nil
        return
    end

    if CFG.trigToolOnly and not equippedTool() then
        Trig.since, Trig.target = nil, nil
        return
    end

    local cam = Workspace.CurrentCamera
    if not cam then
        Trig.since, Trig.target = nil, nil
        return
    end

    -- Mouse usa ScreenPointToRay; centro da tela usa ViewportPointToRay.
    local ray = Targeting.rayFromCenter(cam, CFG.fovCenter)
    local params = Targeting.rayParams
    local ignore = Targeting.ignoreList()
    local maxDist = clamp(tonumber(CFG.trigMaxDist) or 600, 1, 100000)
    local hit

    -- Ignora efeitos/peças invisíveis ou sem colisão antes de avaliar o alvo.
    for _ = 1, 16 do
        params.FilterDescendantsInstances = ignore
        hit = Workspace:Raycast(ray.Origin, ray.Direction * maxDist, params)
        if not hit then break end

        local hitPlayer = Targeting.enemyOfInstance(hit.Instance)
        if hitPlayer then break end

        local okSkip, shouldSkip = pcall(function()
            return hit.Instance.Transparency >= 0.95 or not hit.Instance.CanCollide
        end)
        if not okSkip or not shouldSkip then break end
        ignore[#ignore + 1] = hit.Instance
        hit = nil
    end

    local plr = hit and Targeting.enemyOfInstance(hit.Instance)
    if not plr then
        Trig.since, Trig.target = nil, nil
        return
    end

    local now = os.clock()
    if Trig.target ~= plr then
        Trig.target = plr
        Trig.since = now
    elseif not Trig.since then
        Trig.since = now
    end

    local delayRequired = math.max(tonumber(CFG.trigDelay) or 0, 0)
    local rate = math.max(tonumber(CFG.trigRate) or 8, 1)
    if now - Trig.since >= delayRequired and now - Trig.last >= 1 / rate then
        Trig.last = now
        Trig.fire()
    end
end

function NoRecoil.step(dt)
    if not hasFeatureAccess("weapons") then
        NoRecoil.basePitch = nil
        return
    end
    local cam = Workspace.CurrentCamera
    if not CFG.noRecoilEnabled or not cam then
        NoRecoil.basePitch = nil
        return
    end
    if os.clock() - NoRecoil.lastFireTime > 0.6 then
        NoRecoil.basePitch = nil
        return
    end
    local look = cam.CFrame.LookVector
    local curPitch = math.asin(clamp(look.Y, -1, 1))
    if not NoRecoil.basePitch then
        NoRecoil.basePitch = curPitch
        return
    end
    local strength = clamp(CFG.noRecoilStrength, 0, 1)
    local alpha = 1 - (1 - strength) ^ (clamp(dt, 0.001, 0.1) * 60)
    local correctedPitch = curPitch + (NoRecoil.basePitch - curPitch) * alpha
    local flat = Vector3.new(look.X, 0, look.Z)
    if flat.Magnitude < 0.001 then return end
    flat = flat.Unit
    local newLook = flat * math.cos(correctedPitch) + Vector3.new(0, math.sin(correctedPitch), 0)
    pcall(function() cam.CFrame = CFrame.lookAt(cam.CFrame.Position, cam.CFrame.Position + newLook) end)
end

local InfAmmo = { lastScan = 0, lastTool = nil, objects = {} }
local AMMO_VALUE_NAMES = {
    ammo = true, bullets = true, clip = true, currentammo = true,
    ammoinclip = true, magazine = true, magammo = true, clipammo = true,
    rounds = true, loadedammo = true, currentclip = true, ammocount = true,
}

local function isAmmoCounter(name)
    return AMMO_VALUE_NAMES[string.lower(tostring(name or ""))] == true
end

function InfAmmo.step()
    if not hasFeatureAccess("weapons") then return end
    if not CFG.infiniteAmmoEnabled and not CFG.noReloadEnabled then return end
    local tool = equippedTool()
    if not tool then
        InfAmmo.lastTool = nil
        InfAmmo.objects = {}
        return
    end

    local target = CFG.noReloadEnabled
        and (tonumber(CFG.noReloadValue) or 999)
        or (tonumber(CFG.infiniteAmmoValue) or 999)
    target = clamp(target, 1, 1000000)

    -- Atualiza a lista em intervalos curtos para capturar valores aninhados
    -- sem percorrer toda a árvore da Tool em cada frame.
    local now = os.clock()
    if InfAmmo.lastTool ~= tool or now - InfAmmo.lastScan >= 0.1 then
        InfAmmo.lastTool = tool
        InfAmmo.lastScan = now
        InfAmmo.objects = { tool }
        local descendants = tool:GetDescendants()
        for i = 1, #descendants do
            InfAmmo.objects[#InfAmmo.objects + 1] = descendants[i]
        end
    end

    local objects = InfAmmo.objects
    for i = 1, #objects do
        local obj = objects[i]
        if isAmmoCounter(obj.Name)
            and (obj:IsA("IntValue") or obj:IsA("NumberValue"))
            and obj.Value < target then
            pcall(function() obj.Value = target end)
        end

        -- Alguns sistemas guardam a munição como Attribute em vez de ValueBase.
        local okAttrs, attrs = pcall(function() return obj:GetAttributes() end)
        if okAttrs then
            for name, value in pairs(attrs) do
                if isAmmoCounter(name) and type(value) == "number" and value < target then
                    pcall(function() obj:SetAttribute(name, target) end)
                end
            end
        end
    end
end

local Hunt = { enabled = false, list = {}, idx = 0, current = nil, since = 0, lastListRefresh = 0,
               savedSilent = nil, savedTrig = nil }

function Hunt.setToggle(flag, value)
    CFG[flag] = value
    if flag == "silentEnabled" and value then
        pcall(function()
            if Silent and Silent.onEnabled then Silent.onEnabled() end
        end)
    end
end

function Hunt.start()
    if Hunt.enabled then return end
    Hunt.enabled = true
    Hunt.savedSilent, Hunt.savedTrig = CFG.silentEnabled, CFG.trigEnabled
    Hunt.setToggle("silentEnabled", true)
    Hunt.setToggle("trigEnabled", true)
    Hunt.idx, Hunt.current, Hunt.since = 0, nil, 0
end

function Hunt.stop(restore)
    if not Hunt.enabled then return end
    Hunt.enabled = false
    Hunt.current = nil
    if restore then
        if Hunt.savedSilent ~= nil then Hunt.setToggle("silentEnabled", Hunt.savedSilent) end
        if Hunt.savedTrig ~= nil then Hunt.setToggle("trigEnabled", Hunt.savedTrig) end
    end
    Hunt.savedSilent, Hunt.savedTrig = nil, nil
end

function Hunt.refreshList()
    local list, players = {}, Players:GetPlayers()
    for i = 1, #players do
        if targetParts(players[i]) then list[#list + 1] = players[i] end
    end
    Hunt.list = list
    Hunt.lastListRefresh = os.clock()
end

function Hunt.advance()
    if os.clock() - Hunt.lastListRefresh > 1 then Hunt.refreshList() end
    if #Hunt.list == 0 then
        Hunt.current = nil
        return
    end
    Hunt.idx = (Hunt.idx % #Hunt.list) + 1
    Hunt.current = Hunt.list[Hunt.idx]
    Hunt.since = os.clock()
end

function Hunt.step()
    if not hasFeatureAccess("trigger") then
        CFG.huntEnabled = false
        if Hunt.enabled then Hunt.stop(true) end
        return
    end
    if not CFG.huntEnabled then
        if Hunt.enabled then Hunt.stop(true) end
        return
    end
    if not Hunt.enabled then Hunt.start() end
    local _, _, myRoot = charParts(LocalPlayer)
    if not myRoot then return end

    local curValid = Hunt.current and targetParts(Hunt.current)
    if not curValid or (os.clock() - Hunt.since) >= math.max(CFG.huntDelay, 0.5) then
        Hunt.advance()
    end
    if not Hunt.current then return end

    local char, _, tRoot = targetParts(Hunt.current)
    if not tRoot then
        Hunt.advance()
        return
    end
    local headPart = char:FindFirstChild("Head")
    local lookAt = headPart and headPart.Position or (tRoot.Position + Vector3.new(0, 2, 0))

    local dist = clamp(CFG.huntDistance, 3, 30)
    local desired = tRoot.CFrame * CFrame.new(0, 0, dist)
    if (myRoot.Position - desired.Position).Magnitude > dist + 4 then
        pcall(function() myRoot.CFrame = desired end)
    end
    local cam = Workspace.CurrentCamera
    if cam then
        pcall(function() cam.CFrame = CFrame.lookAt(cam.CFrame.Position, lookAt) end)
    end
end

-- ============================================================
-- Scanner de remotes, "Aprender remote" e Silent Aim
-- ============================================================
local Scan = { stats = {}, list = {}, capture = false, learn = nil }
local Silent = {
    target = nil, fireRemote = nil, equipRemote = nil, mouse = nil,
    camPos = Vector3.new(0, 0, 0), rootPos = Vector3.new(0, 0, 0),
    rollT = 0, rollOk = true, learnedOnce = false,
}
local Hooks = {
    ncInstalled = false, idxInstalled = false, funcInstalled = false,
    funcFireInstalled = false, funcInvokeInstalled = false, funcRayInstalled = false,
}

local function newStat(remote)
    return { remote = remote, count = 0, posHits = 0, strHits = 0, instHits = 0, strings = {} }
end

function Scan.record(remote, args)
    local s = Scan.stats[remote]
    if not s then
        s = newStat(remote)
        Scan.stats[remote] = s
        Scan.list[#Scan.list + 1] = s
    end
    s.count = s.count + 1
    local hasPos, hasStr, hasInst = false, false, false
    for i = 1, args.n do
        local v = args[i]
        local tv = typeof(v)
        if tv == "Vector3" or tv == "CFrame" then
            hasPos = true
        elseif tv == "string" then
            hasStr = true
            if #v < 100 then s.strings[v] = true end
        elseif tv == "Instance" then
            hasInst = true
        end
    end
    if hasPos then s.posHits = s.posHits + 1 end
    if hasStr then s.strHits = s.strHits + 1 end
    if hasInst then s.instHits = s.instHits + 1 end
    local L = Scan.learn
    if L then
        if L.phase == "baseline" then
            L.baseline[remote] = true
        elseif not L.baseline[remote] then
            local match
            if L.kind == "fire" then match = hasPos or hasInst else match = hasStr end
            if match then L.hits[remote] = (L.hits[remote] or 0) + 1 end
        end
    end
end

function Scan.classify(s)
    local n = s.count
    if n < 1 then return "-" end
    if n >= 2 and s.posHits / n > 0.6 then return "FIRE?" end
    if s.strHits / n > 0.6 then return "EQUIP?" end
    return "-"
end

function Scan.refreshAll(done)
    if not requireFeatureAccess("scanner", "Scanner") then return end
    task.spawn(function()
        local ok, desc = pcall(function() return game:GetDescendants() end)
        if ok then
            for i = 1, #desc do
                local obj = desc[i]
                local okc, isRemote = pcall(function()
                    return obj:IsA("RemoteEvent") or obj:IsA("RemoteFunction") or obj:IsA("UnreliableRemoteEvent")
                end)
                if okc and isRemote and not Scan.stats[obj] then
                    local s = newStat(obj)
                    Scan.stats[obj] = s
                    Scan.list[#Scan.list + 1] = s
                end
                if i % 3000 == 0 then task.wait() end
            end
        end
        if done then pcall(done) end
    end)
end

function Scan.startLearn(kind)
    if not requireFeatureAccess("scanner", "Scanner") then return end
    if Scan.learn then
        notify("Aprender", "Já existe um aprendizado em andamento.")
        return
    end
    if not Cap.canHook then
        notify("Aprender", "Executor sem hookmetamethod/getnamecallmethod/checkcaller.")
        return
    end
    if not Hooks.ensureNamecall() then
        notify("Aprender", "Não foi possível instalar o hook do Scanner.")
        return
    end
    local L = { kind = kind, phase = "baseline", baseline = {}, hits = {} }
    Scan.learn = L
    notify("Aprendendo " .. kind, "Fique parado 2s e NÃO atire ainda...")
    task.delay(2, function()
        if Scan.learn ~= L then return end
        L.phase = "act"
        if kind == "fire" then
            notify("Agora!", "Atire algumas vezes (6s).")
        else
            notify("Agora!", "Troque de arma/item algumas vezes (6s).")
        end
        task.delay(6, function() Scan.finishLearn(L) end)
    end)
end

function Scan.finishLearn(L)
    if not hasFeatureAccess("scanner") then
        Scan.learn = nil
        return
    end
    if Scan.learn ~= L then return end
    Scan.learn = nil
    local best, bestN = nil, 0
    for remote, n in pairs(L.hits) do
        if n > bestN then best, bestN = remote, n end
    end
    if best then
        if L.kind == "fire" then Silent.fireRemote = best else Silent.equipRemote = best end
        notify("Remote detectado", pathOf(best) .. " (" .. bestN .. "x)")
    else
        notify("Nada detectado",
            "Nenhum remote novo apareceu. O jogo pode usar Raycast/Mouse (já cobertos) ou tente de novo.")
    end
end

function Silent.apply()
    if not hasFeatureAccess("silent") then return false end
    if not CFG.silentEnabled or not Silent.target then return false end
    local hc = CFG.silentHitChance
    if hc < 100 then
        local now = os.clock()
        if now - Silent.rollT > 0.2 then
            Silent.rollT = now
            Silent.rollOk = (math.random() * 100) <= hc
        end
        if not Silent.rollOk then return false end
    end
    return true
end

function Silent.redirect(origin, dir)
    local tgt = Silent.target
    if not tgt then return nil end
    local mag = dir.Magnitude
    if mag < 1 then return nil end
    if (origin - Silent.camPos).Magnitude > 40 and (origin - Silent.rootPos).Magnitude > 40 then return nil end
    local to = tgt.pos - origin
    if to.Magnitude < 0.01 then return nil end
    return to.Unit * mag
end

function Silent.step()
    if not hasFeatureAccess("silent") then
        CFG.silentEnabled = false
        Silent.target = nil
        return
    end
    local cam = Workspace.CurrentCamera
    if cam then Silent.camPos = cam.CFrame.Position end
    local _, _, root = charParts(LocalPlayer)
    if root then Silent.rootPos = root.Position end
    if not CFG.silentEnabled then
        Silent.target = nil
        return
    end
    Silent.target = Targeting.pick({
        part = CFG.silentPart, fov = CFG.silentFov, center = CFG.fovCenter, wall = CFG.silentWallCheck,
        predict = CFG.silentPredict, sticky = nil, priority = "Crosshair", maxDist = CFG.tgtMaxDist,
    })
end

local function nearPlayer(v)
    return (v - Silent.camPos).Magnitude < 60 or (v - Silent.rootPos).Magnitude < 60
end

local function rewriteRemote(args)
    local tgt = Silent.target
    if not tgt then return nil end
    local pos = tgt.pos
    local fmt = CFG.silentRemoteFormat
    local out = { n = args.n }
    local vecIdx = {}
    for i = 1, args.n do
        local v = args[i]
        out[i] = v
        local tv = typeof(v)
        if tv == "Vector3" then
            vecIdx[#vecIdx + 1] = i
        elseif tv == "CFrame" then
            if fmt == "Position" then
                out[i] = CFrame.new(pos)
            elseif fmt == "Direction" then
                out[i] = CFrame.lookAt(v.Position, pos)
            elseif nearPlayer(v.Position) then
                out[i] = CFrame.lookAt(v.Position, pos)
            else
                out[i] = CFrame.new(pos)
            end
        elseif tv == "Instance" then
            if v:IsA("BasePart") then
                out[i] = tgt.part
            elseif v:IsA("Humanoid") then
                out[i] = tgt.hum
            end
        end
    end
    local nv = #vecIdx
    if nv >= 1 then
        local originIdx = (nv >= 2) and vecIdx[1] or nil
        local origin = originIdx and args[originIdx] or Silent.camPos
        for k = 1, nv do
            local i = vecIdx[k]
            if i ~= originIdx then
                local v = args[i]
                local mag = v.Magnitude
                local unit = math.abs(mag - 1) < 0.05
                local asDir
                if fmt == "Direction" then asDir = true
                elseif fmt == "Position" then asDir = false
                else asDir = unit or (nv >= 2 and mag >= 300) end
                if asDir then
                    local d = pos - origin
                    if d.Magnitude > 0.01 then
                        out[i] = d.Unit * (unit and 1 or math.max(mag, 1))
                    end
                else
                    out[i] = pos
                end
            end
        end
    end
    return out
end

local function setNC(m)
    if Cap.setnamecallmethod then setnamecallmethod(m) end
end

function Hooks.ensureNamecall()
    if Hooks.ncInstalled then return true end
    if not Cap.canHook then return false end
    local old
    local function hook(self, ...)
        local method = getnamecallmethod()
        if Env.dead or checkcaller() then return old(self, ...) end

        if method == "FireServer" or method == "InvokeServer" then
            local args = pack(...)
            if hasFeatureAccess("scanner") and (Scan.capture or Scan.learn) then
                Scan.record(self, args)
                if Scan.capture and CFG.scannerLog then
                    local remote = self
                    task.defer(function()
                        print("[SousaScanner] " .. pathOf(remote) .. " -> " .. method, unpack(args, 1, args.n))
                    end)
                end
            end
            if CFG.silentHookMethod == "Namecall" and CFG.silentEnabled and CFG.silentRemote
               and Silent.fireRemote and self == Silent.fireRemote and Silent.apply() then
                local okr, out = pcall(rewriteRemote, args)
                if okr and out then
                    setNC(method)
                    return old(self, unpack(out, 1, out.n))
                end
            end
        elseif method == "Raycast" and CFG.silentHookMethod == "Namecall"
            and CFG.silentEnabled and CFG.silentRaycast and self == Workspace then
            local origin, direction, params = ...
            if typeof(origin) == "Vector3" and typeof(direction) == "Vector3" and Silent.apply() then
                local redirected = Silent.redirect(origin, direction)
                if redirected then
                    setNC(method)
                    return old(self, origin, redirected, params)
                end
            end
        elseif (method == "FindPartOnRay" or method == "FindPartOnRayWithIgnoreList"
            or method == "FindPartOnRayWithWhitelist") and CFG.silentHookMethod == "Namecall"
            and CFG.silentEnabled and CFG.silentFindPart and self == Workspace then
            local ray = ...
            if typeof(ray) == "Ray" and Silent.apply() then
                local redirected = Silent.redirect(ray.Origin, ray.Direction)
                if redirected then
                    setNC(method)
                    return old(self, Ray.new(ray.Origin, redirected), select(2, ...))
                end
            end
        end
        setNC(method)
        return old(self, ...)
    end

    if Cap.hook then
        local ok, res = pcall(hookmetamethod, game, "__namecall", wrapC(hook))
        if ok and res then old = res end
    else
        pcall(function()
            local mt = getrawmetatable(game)
            local orig = mt.__namecall
            if isFn(setreadonly) then setreadonly(mt, false) else make_writeable(mt) end
            mt.__namecall = wrapC(hook)
            if isFn(setreadonly) then setreadonly(mt, true) end
            old = orig
        end)
    end
    if old then
        Hooks.ncInstalled = true
        return true
    end
    notify("Hook falhou", "Não consegui hookar __namecall neste executor.")
    return false
end

function Hooks.ensureIndex()
    if Hooks.idxInstalled then return true end
    if not Cap.hook then return false end
    local old
    local function hook(self, key)
        if self == Silent.mouse and (key == "Hit" or key == "Target")
           and CFG.silentEnabled and CFG.silentMouse and not Env.dead and not checkcaller() then
            if Silent.apply() then
                local tgt = Silent.target
                if key == "Hit" then return CFrame.new(tgt.pos) end
                return tgt.part
            end
        end
        return old(self, key)
    end
    local ok, res = pcall(hookmetamethod, game, "__index", wrapC(hook))
    if ok and res then
        old = res
        Hooks.idxInstalled = true
    end
    return Hooks.idxInstalled
end

function Hooks.ensureFunctionHooks()
    if Hooks.funcInstalled then return true end
    if not (Cap.hookfunc and Cap.checkcaller) then return false end

    local reTmp = Instance.new("RemoteEvent")
    local rfTmp = Instance.new("RemoteFunction")
    local ok, err = pcall(function()
        if not Hooks.funcFireInstalled then
            local oldFire
            local function fireWrap(self, ...)
                if CFG.silentEnabled and CFG.silentRemote and Silent.fireRemote
                   and self == Silent.fireRemote and not Env.dead and not checkcaller()
                   and Silent.apply() then
                    local args = pack(...)
                    local okr, out = pcall(rewriteRemote, args)
                    if okr and out then return oldFire(self, unpack(out, 1, out.n)) end
                end
                return oldFire(self, ...)
            end
            oldFire = hookfunction(reTmp.FireServer, wrapC(fireWrap))
            if type(oldFire) ~= "function" then error("hookfunction FireServer não retornou a função original") end
            Hooks.funcFireInstalled = true
        end

        if not Hooks.funcInvokeInstalled then
            local oldInvoke
            local function invokeWrap(self, ...)
                if CFG.silentEnabled and CFG.silentRemote and Silent.fireRemote
                   and self == Silent.fireRemote and not Env.dead and not checkcaller()
                   and Silent.apply() then
                    local args = pack(...)
                    local okr, out = pcall(rewriteRemote, args)
                    if okr and out then return oldInvoke(self, unpack(out, 1, out.n)) end
                end
                return oldInvoke(self, ...)
            end
            oldInvoke = hookfunction(rfTmp.InvokeServer, wrapC(invokeWrap))
            if type(oldInvoke) ~= "function" then error("hookfunction InvokeServer não retornou a função original") end
            Hooks.funcInvokeInstalled = true
        end

        if not Hooks.funcRayInstalled then
            local oldRay
            local function rayWrap(self, origin, direction, params)
                if CFG.silentEnabled and CFG.silentRaycast and self == Workspace
                   and not Env.dead and not checkcaller()
                   and typeof(origin) == "Vector3" and typeof(direction) == "Vector3"
                   and Silent.apply() then
                    local redirected = Silent.redirect(origin, direction)
                    if redirected then return oldRay(self, origin, redirected, params) end
                end
                return oldRay(self, origin, direction, params)
            end
            oldRay = hookfunction(Workspace.Raycast, wrapC(rayWrap))
            if type(oldRay) ~= "function" then error("hookfunction Workspace.Raycast não retornou a função original") end
            Hooks.funcRayInstalled = true
        end
    end)
    pcall(function() reTmp:Destroy() end)
    pcall(function() rfTmp:Destroy() end)

    Hooks.funcInstalled = ok and Hooks.funcFireInstalled and Hooks.funcInvokeInstalled and Hooks.funcRayInstalled
    if not Hooks.funcInstalled then
        notify("Silent (Função)", "Falha ao instalar hookfunction: " .. tostring(err))
    end
    return Hooks.funcInstalled
end

function Silent.refreshHooks()
    if not CFG.silentEnabled then return end

    if CFG.silentHookMethod == "Namecall" then
        if not Cap.canHook then
            notify("Silent (Namecall)", "Este executor não expõe hookmetamethod/getnamecallmethod/checkcaller.")
        else
            Hooks.ensureNamecall()
        end
    else
        if not (Cap.hookfunc and Cap.checkcaller) then
            notify("Silent (Função)", "Este executor não expõe hookfunction/checkcaller.")
        else
            Hooks.ensureFunctionHooks()
        end
    end

    if CFG.silentMouse then
        if not Cap.hook then
            notify("Silent (Mouse)", "Mouse.Hit/Target requer hookmetamethod (__index).")
        else
            Hooks.ensureIndex()
        end
    end
end

function Silent.onEnabled()
    Silent.refreshHooks()
    if CFG.silentEnabled and CFG.silentRemote and not Silent.fireRemote
       and not Silent.learnedOnce and Cap.canHook then
        Silent.learnedOnce = true
        Scan.startLearn("fire")
    end
end

pcall(function() Silent.mouse = LocalPlayer:GetMouse() end)

-- ============================================================
-- Visuais: ESP, FOV/marcador do Silent, HUD e avisos (versão completa)
-- ============================================================
local C = {
    bg     = Color3.fromRGB(2, 3, 12),
    panel  = Color3.fromRGB(8, 12, 28),
    stroke = Color3.fromRGB(38, 46, 72),
    text   = Color3.fromRGB(228, 231, 238),
    sub    = Color3.fromRGB(126, 134, 158),
    white  = Color3.fromRGB(255, 255, 255),
}
local UI = { accent = CFG.uiAccentColor or Color3.fromRGB(240, 52, 10), toastN = 0 }
local function onAccent(fn) fn(UI.accent) end

-- A ESP não reutiliza os filtros de alvo do Silent. Personagens customizados
-- podem ser desenhados mesmo quando não têm HumanoidRootPart convencional.
local function espParts(plr)
    local char = plr and plr.Character
    if not char or not char:IsA("Model") or not char.Parent then return nil end
    local hum = char:FindFirstChildOfClass("Humanoid") or char:FindFirstChildWhichIsA("Humanoid", true)
    if hum and hum.Health <= 0 then return nil end

    -- A ESP prefere partes centrais conhecidas. PrimaryPart pode ser uma peça
    -- auxiliar/customizada enorme e deslocada, causando caixas inconsistentes.
    local rootNames = { "HumanoidRootPart", "UpperTorso", "Torso", "LowerTorso", "Head" }
    local root
    for i = 1, #rootNames do
        local candidate = char:FindFirstChild(rootNames[i], true)
        if candidate and candidate:IsA("BasePart") then
            root = candidate
            break
        end
    end
    if not root and char.PrimaryPart and char.PrimaryPart:IsA("BasePart") then
        root = char.PrimaryPart
    end
    if not root then
        local ok, candidate = pcall(function() return char:FindFirstChildWhichIsA("BasePart", true) end)
        if ok then root = candidate end
    end
    if not root then return nil end
    return char, hum, root
end

local function colorHex(c)
    return string.format("#%02x%02x%02x",
        math.floor(c.R * 255 + 0.5), math.floor(c.G * 255 + 0.5), math.floor(c.B * 255 + 0.5))
end

local function mk(class, props, parent)
    local o = Instance.new(class)
    if props then
        for k, v in pairs(props) do o[k] = v end
    end
    if parent then o.Parent = parent end
    return o
end
local function round(o, r)
    return mk("UICorner", { CornerRadius = UDim.new(0, r) }, o)
end
local function roundFull(o)
    return mk("UICorner", { CornerRadius = UDim.new(1, 0) }, o)
end
local function outline(o, color, th, tr)
    return mk("UIStroke", { Color = color, Thickness = th or 1, Transparency = tr or 0,
                            ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, o)
end
local function padding(o, l, t, r, b)
    return mk("UIPadding", { PaddingLeft = UDim.new(0, l), PaddingTop = UDim.new(0, t),
                             PaddingRight = UDim.new(0, r), PaddingBottom = UDim.new(0, b) }, o)
end
local function vlist(o, gap)
    return mk("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, gap or 6) }, o)
end
local function text(parent, props)
    local p = {
        BackgroundTransparency = 1, Font = Enum.Font.GothamMedium, TextSize = 13,
        TextColor3 = C.text, TextXAlignment = Enum.TextXAlignment.Left, Text = "",
    }
    for k, v in pairs(props) do p[k] = v end
    return mk("TextLabel", p, parent)
end
function Toast.show(title, msg, dur)
    if CFG.notifications == false then return end
    if not UI.toasts then return end
    UI.toastN = UI.toastN + 1
    local toast = mk("Frame", {
        Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y,
        BackgroundColor3 = C.panel, BorderSizePixel = 0, LayoutOrder = UI.toastN,
    }, UI.toasts)
    round(toast, 8)
    local st = outline(toast, UI.accent, 1)
    onAccent(function(c) st.Color = c end)
    padding(toast, 12, 8, 10, 8)
    vlist(toast, 2)
    local tl = text(toast, { Size = UDim2.new(1, 0, 0, 16), Text = tostring(title), Font = Enum.Font.GothamBold,
                             TextSize = 13, LayoutOrder = 1, TextTruncate = Enum.TextTruncate.AtEnd })
    onAccent(function(c) tl.TextColor3 = c end)
    text(toast, { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, Text = tostring(msg or ""),
                  TextWrapped = true, TextColor3 = C.sub, TextSize = 12, TextYAlignment = Enum.TextYAlignment.Top,
                  LayoutOrder = 2 })
    local frames = {}
    for _, k in ipairs(UI.toasts:GetChildren()) do
        if k:IsA("Frame") then frames[#frames + 1] = k end
    end
    if #frames > 4 then
        table.sort(frames, function(a, b) return a.LayoutOrder < b.LayoutOrder end)
        frames[1]:Destroy()
    end
    task.delay(dur or 4, function()
        if toast and toast.Parent then toast:Destroy() end
    end)
end

function UI.init()
    local parent = LocalPlayer:WaitForChild("PlayerGui")
    local function gui(name, order)
        local old = parent:FindFirstChild(name)
        if old then old:Destroy() end
        return Janitor.add(mk("ScreenGui", { Name = name, ResetOnSpawn = false, IgnoreGuiInset = true,
                                             DisplayOrder = order, ZIndexBehavior = Enum.ZIndexBehavior.Sibling }, parent))
    end
    -- a janela principal usa DisplayOrder 50
    UI.overlay = gui("SousaModsOverlay", 40)
    UI.gui = gui("SousaModsHud", 45)
    local toastGui = gui("SousaModsToasts", 60)

    -- notificações
    UI.toasts = mk("Frame", { Name = "Toasts", AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -12, 0, 10),
                              Size = UDim2.new(0, 260, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1 }, toastGui)
    vlist(UI.toasts, 6)

    -- HUD (faixa de status no topo)
    UI.hud = mk("Frame", { Name = "HUD", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 6),
                           Size = UDim2.fromOffset(0, 24), AutomaticSize = Enum.AutomaticSize.X,
                           BackgroundColor3 = C.bg, BackgroundTransparency = 0.25, BorderSizePixel = 0 }, UI.gui)
    roundFull(UI.hud)
    outline(UI.hud, C.stroke, 1, 0.3)
    padding(UI.hud, 12, 0, 12, 0)
    UI.hudLabel = text(UI.hud, { Size = UDim2.fromOffset(0, 24), AutomaticSize = Enum.AutomaticSize.X, RichText = true,
                                 TextSize = 12, Font = Enum.Font.GothamBold, TextXAlignment = Enum.TextXAlignment.Center })
    UI.hud.Visible = CFG.hud
end

local Overlay = {}

function Overlay.build()
    local function circle(color)
        local f = mk("Frame", { Name = "Fov", AnchorPoint = Vector2.new(0.5, 0.5), BackgroundTransparency = 1,
                                BorderSizePixel = 0, Visible = false, Size = UDim2.fromOffset(100, 100) }, UI.overlay)
        roundFull(f)
        return f, outline(f, color, 1.5)
    end
    local function dot(color)
        local f = mk("Frame", { Name = "Mark", AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(18, 18),
                                BackgroundColor3 = color, BorderSizePixel = 0, Visible = false }, UI.overlay)
        roundFull(f)
        outline(f, Color3.fromRGB(0, 0, 0), 2.5)
        return f
    end
    Overlay.silentCircle, Overlay.silentStroke = circle(Color3.fromRGB(255, 120, 120))
    Overlay.silentDot = dot(Color3.fromRGB(255, 90, 90))
end

-- Silent é definido depois; Overlay.update lê Silent.target por referência tardia
function Overlay.update()
    local center = Targeting.center(CFG.fovCenter)
    local showS = CFG.silentEnabled and CFG.silentShowFov
    Overlay.silentCircle.Visible = showS
    if showS then
        Overlay.silentCircle.Position = UDim2.fromOffset(center.X, center.Y)
        local size = CFG.silentFov * 2
        Overlay.silentCircle.Size = UDim2.fromOffset(size, size)
    end
    local sd = Overlay.silentDot
    local st = Overlay.silentTarget and Overlay.silentTarget()
    local cam = Workspace.CurrentCamera
    if CFG.silentEnabled and CFG.silentMarker and st and cam then
        local projected, onScreen = cam:WorldToViewportPoint(st.pos)
        sd.Visible = onScreen and projected.Z > 0
        if sd.Visible then
            sd.Position = UDim2.fromOffset(projected.X, projected.Y)
        end
    else
        sd.Visible = false
    end
end
Overlay.silentTarget = function() return Silent.target end

local ESP = { objs = {}, active = false }
do
    local R15 = {
        { "Head", "UpperTorso" }, { "UpperTorso", "LowerTorso" },
        { "UpperTorso", "LeftUpperArm" }, { "LeftUpperArm", "LeftLowerArm" }, { "LeftLowerArm", "LeftHand" },
        { "UpperTorso", "RightUpperArm" }, { "RightUpperArm", "RightLowerArm" }, { "RightLowerArm", "RightHand" },
        { "LowerTorso", "LeftUpperLeg" }, { "LeftUpperLeg", "LeftLowerLeg" }, { "LeftLowerLeg", "LeftFoot" },
        { "LowerTorso", "RightUpperLeg" }, { "RightUpperLeg", "RightLowerLeg" }, { "RightLowerLeg", "RightFoot" },
    }
    local R6 = {
        { "Head", "Torso" }, { "Torso", "Left Arm" }, { "Torso", "Right Arm" },
        { "Torso", "Left Leg" }, { "Torso", "Right Leg" },
    }
    local BLACK = Color3.fromRGB(0, 0, 0)

    local function frame(parent)
        local f = Instance.new("Frame")
        f.BorderSizePixel = 0
        f.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
        f.Visible = false
        f.Parent = parent
        return f
    end

    local function label(parent, anchorY)
        return mk("TextLabel", {
            BackgroundTransparency = 1, Font = Enum.Font.GothamBold, TextSize = 13, TextColor3 = Color3.fromRGB(255, 255, 255),
            TextStrokeTransparency = 0.3, TextStrokeColor3 = BLACK, Size = UDim2.fromOffset(220, 16),
            AnchorPoint = Vector2.new(0.5, anchorY), Visible = false, Text = "",
        }, parent)
    end

    local function setLine(f, ax, ay, bx, by, th)
        local dx, dy = bx - ax, by - ay
        f.Size = UDim2.fromOffset(math.sqrt(dx * dx + dy * dy), th)
        f.Position = UDim2.fromOffset((ax + bx) * 0.5, (ay + by) * 0.5)
        f.Rotation = math.deg(math.atan2(dy, dx))
        f.Visible = true
    end

    local function put(f, px, py, sx, sy, color)
        f.Position = UDim2.fromOffset(px, py)
        f.Size = UDim2.fromOffset(sx, sy)
        f.BackgroundColor3 = color
        f.Visible = true
    end

    local function create(plr)
        local o = { plr = plr, char = nil, shown = false, corners = nil, bones = nil, hl = nil, missingSince = nil, errorSince = nil }
        o.shadow = frame(UI.overlay)
        o.shadow.BackgroundTransparency = 1
        outline(o.shadow, BLACK, 3)
        o.box = frame(UI.overlay)
        o.box.BackgroundTransparency = 1
        o.boxStroke = outline(o.box, CFG.espColor, 1.5)
        o.hpBg = frame(UI.overlay)
        o.hpBg.BackgroundColor3 = BLACK
        o.hpBg.BackgroundTransparency = 0.35
        o.hpFill = frame(UI.overlay)
        o.name = label(UI.overlay, 1)
        o.info = label(UI.overlay, 0)
        o.tracer = frame(UI.overlay)
        o.tracer.AnchorPoint = Vector2.new(0.5, 0.5)
        return o
    end

    local function hide(o)
        if not o.shown then return end
        o.shown = false
        o.shadow.Visible = false
        o.box.Visible = false
        o.hpBg.Visible = false
        o.hpFill.Visible = false
        o.name.Visible = false
        o.info.Visible = false
        o.tracer.Visible = false
        if o.corners then for i = 1, #o.corners do o.corners[i].Visible = false end end
        if o.bones then for i = 1, #o.bones do o.bones[i].Visible = false end end
        if o.hl then o.hl.Enabled = false end
    end

    local BODY_NAMES = {
        "HumanoidRootPart", "Head", "UpperTorso", "LowerTorso", "Torso",
        "LeftUpperArm", "LeftLowerArm", "LeftHand", "RightUpperArm", "RightLowerArm", "RightHand",
        "LeftUpperLeg", "LeftLowerLeg", "LeftFoot", "RightUpperLeg", "RightLowerLeg", "RightFoot",
        "Left Arm", "Right Arm", "Left Leg", "Right Leg",
    }

    local function isBodyPart(part, char)
        if not part or not part:IsA("BasePart") then return false end
        local ancestor = part.Parent
        while ancestor and ancestor ~= char do
            if ancestor:IsA("Accessory") or ancestor:IsA("Tool") then return false end
            ancestor = ancestor.Parent
        end
        return ancestor == char
    end

    local function screenBounds(char, hum, root, cam)
        local viewport = cam.ViewportSize
        if viewport.X <= 1 or viewport.Y <= 1 then return nil, "viewport" end

        -- Project one stable anchor. Projecting all eight corners of animated limbs
        -- makes the box jump when individual corners cross the near-camera plane.
        local rootPoint = cam:WorldToViewportPoint(root.Position)
        if rootPoint.Z <= 0.05 then return nil, "behind" end

        local function bodyPart(name)
            local part = char:FindFirstChild(name, true)
            if part and isBodyPart(part, char) then return part end
            return nil
        end

        local head = bodyPart("Head")
        local torso = bodyPart("UpperTorso") or bodyPart("Torso") or bodyPart("LowerTorso") or root
        local topOffset = 3.0
        if head then
            topOffset = clamp(head.Position.Y + head.Size.Y * 0.5 - root.Position.Y, 2.0, 4.0)
        end

        local hip = (hum and tonumber(hum.HipHeight)) or 0
        local bottomOffset = hip > 0.5 and (hip + root.Size.Y * 0.5) or 3.0
        bottomOffset = clamp(bottomOffset, 2.5, 4.0)
        local worldHeight = clamp(topOffset + bottomOffset, 4.5, 7.5)
        local worldWidth = clamp(torso.Size.X + 0.75, 1.8, 3.0)

        local fov = clamp(cam.FieldOfView, 1, 120)
        local focal = viewport.Y / (2 * math.tan(math.rad(fov) * 0.5))
        -- A minimum projection depth prevents extreme sizes when the camera is
        -- almost touching the character. The screen-space caps are a final guard.
        local scale = focal / math.max(rootPoint.Z, 3.5)
        local width = worldWidth * scale
        local height = worldHeight * scale
        if width ~= width or height ~= height or width == math.huge or height == math.huge then
            return nil, "unstable"
        end

        local sizeScale = math.min(1, (viewport.X * 0.28) / math.max(width, 1),
                                      (viewport.Y * 0.58) / math.max(height, 1))
        width = math.max(6, width * sizeScale)
        height = math.max(10, height * sizeScale)

        local x = rootPoint.X - width * 0.5
        local y = rootPoint.Y - topOffset * scale * sizeScale
        local right = x + width
        local bottom = y + height

        -- Keep partially visible characters clipped to the viewport; only fully
        -- off-screen players are hidden. This avoids flicker along screen edges.
        if right <= 0 or x >= viewport.X or bottom <= 0 or y >= viewport.Y then
            return nil, "outside"
        end
        local minX = clamp(x, 0, viewport.X)
        local minY = clamp(y, 0, viewport.Y)
        local maxX = clamp(right, 0, viewport.X)
        local maxY = clamp(bottom, 0, viewport.Y)
        local clippedW, clippedH = maxX - minX, maxY - minY
        if clippedW <= 1 or clippedH <= 1 then return nil, "outside" end
        return minX, minY, clippedW, clippedH
    end

    local function draw(o, plr, char, hum, root, cam, camPos, dist, vs)
        if o.char ~= char then
            hide(o)
            o.char = char
            o.missingSince = nil
            o.errorSince = nil
        end
        local x, y, w, h = screenBounds(char, hum, root, cam)
        if not x then hide(o) return end
        local cx = x + w * 0.5
        o.shown = true

        local color = CFG.espColor
        if CFG.espTeamColor and plr.Team then color = plr.TeamColor.Color end
        if CFG.espVisCheck then
            local head = char:FindFirstChild("Head")
            if Targeting.visible(camPos, head and head.Position or root.Position, char) then color = CFG.espVisColor end
        end

        -- box
        if CFG.espBox and CFG.espBoxStyle == "Full" then
            local p, s = UDim2.fromOffset(x, y), UDim2.fromOffset(w, h)
            o.shadow.Visible = true; o.box.Visible = true
            o.shadow.Position = p; o.shadow.Size = s
            o.box.Position = p; o.box.Size = s
            o.boxStroke.Color = color
            if o.corners then for i = 1, #o.corners do o.corners[i].Visible = false end end
        elseif CFG.espBox then
            o.shadow.Visible = false; o.box.Visible = false
            if not o.corners then
                o.corners = {}
                for i = 1, 8 do o.corners[i] = frame(UI.overlay) end
            end
            local cs = o.corners
            local len = math.max(math.min(w, h) * 0.28, 4)
            local t = 2
            put(cs[1], x, y, len, t, color);                put(cs[2], x, y, t, len, color)
            put(cs[3], x + w - len, y, len, t, color);      put(cs[4], x + w - t, y, t, len, color)
            put(cs[5], x, y + h - t, len, t, color);        put(cs[6], x, y + h - len, t, len, color)
            put(cs[7], x + w - len, y + h - t, len, t, color); put(cs[8], x + w - t, y + h - len, t, len, color)
        else
            o.shadow.Visible = false; o.box.Visible = false
            if o.corners then for i = 1, #o.corners do o.corners[i].Visible = false end end
        end

        -- vida
        if CFG.espHealth and hum then
            local mh = hum.MaxHealth
            local f = (mh and mh > 0) and clamp(hum.Health / mh, 0, 1) or 0
            o.hpBg.Visible = true; o.hpFill.Visible = true
            o.hpBg.Position = UDim2.fromOffset(x - 6, y - 1)
            o.hpBg.Size = UDim2.fromOffset(4, h + 2)
            o.hpFill.Position = UDim2.fromOffset(x - 5, y + h * (1 - f))
            o.hpFill.Size = UDim2.fromOffset(2, h * f)
            o.hpFill.BackgroundColor3 = Color3.new(1 - f, f, 0.15)
        else
            o.hpBg.Visible = false; o.hpFill.Visible = false
        end

        -- nome e distância
        local ts = CFG.espTextSize
        if CFG.espName then
            o.name.Visible = true
            o.name.TextSize = ts
            o.name.Text = plr.DisplayName
            o.name.TextColor3 = color
            o.name.Position = UDim2.fromOffset(cx, y - 2)
        else
            o.name.Visible = false
        end
        if CFG.espDist then
            o.info.Visible = true
            o.info.TextSize = ts - 1
            o.info.Text = string.format("%d studs", math.floor(dist))
            o.info.Position = UDim2.fromOffset(cx, y + h + 2)
        else
            o.info.Visible = false
        end

        -- tracer
        if CFG.espTracer then
            local fx, fy = vs.X * 0.5, vs.Y
            if CFG.espTracerFrom == "Center" then fy = vs.Y * 0.5
            elseif CFG.espTracerFrom == "Top" then fy = 0 end
            o.tracer.BackgroundColor3 = color
            setLine(o.tracer, fx, fy, cx, y + h, 1.5)
        else
            o.tracer.Visible = false
        end

        -- skeleton
        if CFG.espSkeleton then
            local bones = char:FindFirstChild("UpperTorso") and R15 or R6
            if not o.bones then o.bones = {} end
            for i = 1, #bones do
                local f = o.bones[i]
                if not f then
                    f = frame(UI.overlay)
                    f.AnchorPoint = Vector2.new(0.5, 0.5)
                    o.bones[i] = f
                end
                local pa, pb = char:FindFirstChild(bones[i][1]), char:FindFirstChild(bones[i][2])
                local drawn = false
                if pa and pb then
                    local a = cam:WorldToViewportPoint(pa.Position)
                    local b = cam:WorldToViewportPoint(pb.Position)
                    if a.Z > 0 and b.Z > 0 then
                        f.BackgroundColor3 = color
                        setLine(f, a.X, a.Y, b.X, b.Y, 1.5)
                        drawn = true
                    end
                end
                if not drawn then f.Visible = false end
            end
            for i = #bones + 1, #o.bones do o.bones[i].Visible = false end
        elseif o.bones then
            for i = 1, #o.bones do o.bones[i].Visible = false end
        end

        -- chams
        if CFG.espChams then
            if not o.hl then
                local ok, hl = pcall(function()
                    local x = Instance.new("Highlight")
                    x.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
                    x.FillTransparency = 0.6
                    x.OutlineTransparency = 0
                    x.Parent = UI.overlay
                    return x
                end)
                if ok then o.hl = hl end
            end
            if o.hl then
                o.hl.Adornee = char
                o.hl.FillColor = color
                o.hl.OutlineColor = color
                o.hl.Enabled = true
            end
        elseif o.hl then
            o.hl.Enabled = false
        end
    end

    function ESP.remove(plr)
        local o = ESP.objs[plr]
        if not o then return end
        ESP.objs[plr] = nil
        local function kill(x) if x then pcall(function() x:Destroy() end) end end
        kill(o.shadow); kill(o.box); kill(o.hpBg); kill(o.hpFill)
        kill(o.name); kill(o.info); kill(o.tracer); kill(o.hl)
        if o.corners then for i = 1, #o.corners do kill(o.corners[i]) end end
        if o.bones then for i = 1, #o.bones do kill(o.bones[i]) end end
    end

    function ESP.hideAll()
        for _, o in pairs(ESP.objs) do hide(o) end
    end

    function ESP.clear()
        for plr in pairs(ESP.objs) do ESP.remove(plr) end
    end

    function ESP.update()
        if not hasFeatureAccess("esp") then
            CFG.espEnabled = false
            ESP.hideAll()
            return
        end
        if not CFG.espEnabled then
            if ESP.active then
                ESP.hideAll()
                ESP.active = false
            end
            return
        end
        ESP.active = true
        local cam = Workspace.CurrentCamera
        if not cam then return end
        local camPos = cam.CFrame.Position
        local vs = cam.ViewportSize
        local now = os.clock()
        local seen = {}
        local list = Players:GetPlayers()

        for i = 1, #list do
            local plr = list[i]
            if plr ~= LocalPlayer and plr.Parent == Players then
                seen[plr] = true
                local okPlayer, errPlayer = pcall(function()
                    local rawChar = plr.Character
                    local o = ESP.objs[plr]

                    -- CharacterAdded/respawn can expose the Model before its Humanoid
                    -- and root are parented. Do not destroy the overlay on that one frame.
                    if o and o.char ~= rawChar then
                        hide(o)
                        o.char = rawChar
                        o.missingSince = now
                        o.errorSince = nil
                    end

                    local char, hum, root = espParts(plr)
                    if not char or not root then
                        if o then
                            o.missingSince = o.missingSince or now
                            if now - o.missingSince > 0.40 then hide(o) end
                        end
                        return
                    end

                    if not o then
                        o = create(plr)
                        ESP.objs[plr] = o
                    end
                    o.char = char
                    o.missingSince = nil
                    o.errorSince = nil

                    -- Team and distance are intentional filters; unlike transient
                    -- rig loading, they hide immediately and predictably.
                    if not CFG.espTeams and isTeammate(plr) then
                        hide(o)
                        return
                    end
                    local dist = (root.Position - camPos).Magnitude
                    local maxDist = tonumber(CFG.espMaxDist) or 0
                    if maxDist > 0 and dist > maxDist then
                        hide(o)
                        return
                    end

                    draw(o, plr, char, hum, root, cam, camPos, dist, vs)
                end)
                if not okPlayer then
                    local o = ESP.objs[plr]
                    if o then
                        o.errorSince = o.errorSince or now
                        if now - o.errorSince > 0.25 then hide(o) end
                    end
                    if not ESP.errors then ESP.errors = setmetatable({}, { __mode = "k" }) end
                    if not ESP.errors[plr] then
                        ESP.errors[plr] = true
                        warn("[Sousa Mods] ESP encontrou erro temporário ao desenhar: " .. tostring(errPlayer))
                    end
                end
            end
        end

        for plr in pairs(ESP.objs) do
            if not seen[plr] or plr.Parent ~= Players then
                ESP.remove(plr)
            end
        end
    end
end

local Hud = { t = 0, frames = 0 }

local function richSafe(s)
    s = string.gsub(tostring(s), "&", "&amp;")
    s = string.gsub(s, "<", "&lt;")
    s = string.gsub(s, ">", "&gt;")
    return s
end

function Hud.update(dt)
    Hud.frames = Hud.frames + 1
    Hud.t = Hud.t + dt
    if Hud.t < 0.5 then return end
    local fps = math.floor(Hud.frames / Hud.t + 0.5)
    Hud.frames = 0
    Hud.t = 0
    if not CFG.hud or not UI.hudLabel then return end
    local acc = colorHex(UI.accent)
    local parts = {}
    local function on(name) parts[#parts + 1] = '<font color="' .. acc .. '">' .. name .. '</font>' end
    if CFG.silentEnabled then on("SILENT") end
    if CFG.trigEnabled then on("TRIGGER") end
    if CFG.espEnabled then on("ESP") end
    if CFG.flyEnabled then on("FLY") end
    if CFG.speedEnabled then on("SPEED") end
    local line = (#parts > 0) and table.concat(parts, "  ") or "SOUSA MODS"
    local tgt = Silent.target
    if tgt then
        line = line .. '  |  <font color="#ff5a5a">' .. richSafe(tgt.player.DisplayName) .. '</font>'
    end
    UI.hudLabel.Text = line .. '  <font color="#8f96b0">' .. fps .. ' fps</font>'
end

-- ============================================================
-- Movimento: Speed, Fly, Teleport
-- ============================================================
local Move = { origSpeed = setmetatable({}, { __mode = "k" }), curSpeed = nil, sprintHeld = false }
local Fly = {
    bv = nil, bg = nil, hum = nil, controls = nil, loading = false, lastTry = -10,
    up = false, down = false,
}

function Move.speedStep(dt)
    if not hasFeatureAccess("movement") then
        CFG.speedEnabled = false
        Move.speedRestore()
        Move.curSpeed = nil
        return
    end
    local char = LocalPlayer.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    local root = char and char:FindFirstChild("HumanoidRootPart")
    if not hum then return end
    if not CFG.speedEnabled then
        if CFG.speedMode == "WalkSpeed" then Move.speedRestore() end
        Move.curSpeed = nil
        return
    end
    local target = CFG.speedValue
    if CFG.speedSprintKey ~= "None" and Move.sprintHeld then target = target * CFG.speedSprintMult end
    if Move.curSpeed == nil then
        Move.curSpeed = (CFG.speedMode == "WalkSpeed") and hum.WalkSpeed or target
    end
    if CFG.speedRamp <= 0 then
        Move.curSpeed = target
    else
        local step = (CFG.speedValue / math.max(CFG.speedRamp, 0.01)) * clamp(dt or (1 / 60), 0.001, 0.25)
        if Move.curSpeed < target then Move.curSpeed = math.min(target, Move.curSpeed + step)
        elseif Move.curSpeed > target then Move.curSpeed = math.max(target, Move.curSpeed - step) end
    end
    if CFG.speedMode == "WalkSpeed" then
        if Move.origSpeed[hum] == nil then Move.origSpeed[hum] = hum.WalkSpeed end
        hum.WalkSpeed = Move.curSpeed
    elseif root then
        local md = hum.MoveDirection
        if md.Magnitude > 0.01 then
            local v = root.AssemblyLinearVelocity
            local horiz = md.Unit * Move.curSpeed
            root.AssemblyLinearVelocity = Vector3.new(horiz.X, v.Y, horiz.Z)
        end
    end
end

function Move.speedRestore()
    local char = LocalPlayer.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    if hum then
        local o = Move.origSpeed[hum]
        if o then
            hum.WalkSpeed = o
            Move.origSpeed[hum] = nil
        end
    end
end

function Move.bindInputs()
    Janitor.connect(UserInputService.InputBegan, function(input, gpe)
        if gpe then return end
        if inputMatches(input, CFG.speedSprintKey) then Move.sprintHeld = true end
    end)
    Janitor.connect(UserInputService.InputEnded, function(input)
        if inputMatches(input, CFG.speedSprintKey) then Move.sprintHeld = false end
    end)
end

function Fly.ensureControls()
    if Fly.controls or Fly.loading then return end
    local now = os.clock()
    if now - Fly.lastTry < 5 then return end
    Fly.lastTry = now
    Fly.loading = true
    task.spawn(function()
        local ok, res = pcall(function()
            local ps = LocalPlayer:WaitForChild("PlayerScripts", 5)
            local pm = ps and ps:WaitForChild("PlayerModule", 5)
            if not pm then return nil end
            return require(pm):GetControls()
        end)
        if ok and res then Fly.controls = res end
        Fly.loading = false
    end)
end

function Fly.moveVector(hum)
    local c = Fly.controls
    if c then
        local ok, v = pcall(c.GetMoveVector, c)
        if ok and typeof(v) == "Vector3" then return v end
    end
    local md = hum.MoveDirection
    if md.Magnitude > 0.01 then
        local cam = Workspace.CurrentCamera
        if cam then
            local rel = cam.CFrame:VectorToObjectSpace(md)
            return Vector3.new(rel.X, 0, rel.Z)
        end
    end
    return Vector3.new(0, 0, 0)
end

function Fly.stop()
    if Fly.bv then
        local x = Fly.bv
        Fly.bv = nil
        pcall(function() x:Destroy() end)
    end
    if Fly.bg then
        local x = Fly.bg
        Fly.bg = nil
        pcall(function() x:Destroy() end)
    end
    local hum = Fly.hum
    Fly.hum = nil
    if hum and hum.Parent then pcall(function() hum.PlatformStand = false end) end
    Fly.up = false
    Fly.down = false
end

function Fly.start(hum, root)
    Fly.stop()
    local bv = Instance.new("BodyVelocity")
    bv.Name = "SousaFlyBV"
    bv.MaxForce = Vector3.new(9e9, 9e9, 9e9)
    bv.Velocity = Vector3.new(0, 0, 0)
    bv.Parent = root
    Fly.bv = bv
    if CFG.flyGyro then
        local bg = Instance.new("BodyGyro")
        bg.Name = "SousaFlyBG"
        bg.MaxTorque = Vector3.new(9e9, 9e9, 9e9)
        bg.P = 9e4
        bg.CFrame = root.CFrame
        bg.Parent = root
        Fly.bg = bg
    end
    hum.PlatformStand = true
    Fly.hum = hum
end

function Fly.hybridStep()
    local char = LocalPlayer.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    local root = char and char:FindFirstChild("HumanoidRootPart")
    if not hum or not root or hum.Health <= 0 then return end
    local up = Fly.up or UserInputService:IsKeyDown(Enum.KeyCode.Space)
    local down = Fly.down or UserInputService:IsKeyDown(Enum.KeyCode.LeftShift)
        or UserInputService:IsKeyDown(Enum.KeyCode.LeftControl)
    local v = root.AssemblyLinearVelocity
    if up then
        root.AssemblyLinearVelocity = Vector3.new(v.X, CFG.flyHybridSpeed, v.Z)
    elseif down then
        root.AssemblyLinearVelocity = Vector3.new(v.X, -CFG.flyHybridSpeed, v.Z)
    elseif CFG.flyHybridHover then
        root.AssemblyLinearVelocity = Vector3.new(v.X, 0, v.Z)
    end
end

function Fly.step()
    if not hasFeatureAccess("movement") then
        CFG.flyEnabled = false
        if Fly.bv or Fly.bg then Fly.stop() end
        return
    end
    if not CFG.flyEnabled then
        if Fly.bv or Fly.bg then Fly.stop() end
        return
    end
    if CFG.flyMode == "Híbrido" then
        if Fly.bv or Fly.bg then Fly.stop() end
        Fly.hybridStep()
        return
    end
    Fly.ensureControls()
    local char = LocalPlayer.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    local root = char and char:FindFirstChild("HumanoidRootPart")
    local cam = Workspace.CurrentCamera
    if not hum or not root or not cam or hum.Health <= 0 then
        if Fly.bv or Fly.bg then Fly.stop() end
        return
    end
    if not Fly.bv or Fly.bv.Parent ~= root or Fly.hum ~= hum or (CFG.flyGyro and not Fly.bg)
       or (not CFG.flyGyro and Fly.bg) then
        Fly.start(hum, root)
    end
    local mv = Fly.moveVector(hum)
    local cf = cam.CFrame
    local look, right = cf.LookVector, cf.RightVector
    if CFG.flyStyle == "Horizontal" then
        look = Vector3.new(look.X, 0, look.Z)
        right = Vector3.new(right.X, 0, right.Z)
        look = look.Magnitude > 0.001 and look.Unit or Vector3.new(0, 0, 0)
        right = right.Magnitude > 0.001 and right.Unit or Vector3.new(0, 0, 0)
    end
    local dir = right * mv.X + look * (-mv.Z)
    if dir.Magnitude > 0.001 then
        dir = dir.Unit * math.min(mv.Magnitude, 1)
    end
    local vert = 0
    local up = Fly.up or UserInputService:IsKeyDown(Enum.KeyCode.Space)
    local down = Fly.down or UserInputService:IsKeyDown(Enum.KeyCode.LeftShift)
        or UserInputService:IsKeyDown(Enum.KeyCode.LeftControl)
    if up then vert = vert + 1 end
    if down then vert = vert - 1 end
    Fly.bv.Velocity = (dir + Vector3.new(0, vert, 0)) * CFG.flySpeed
    if Fly.bg then
        local flat = Vector3.new(cf.LookVector.X, 0, cf.LookVector.Z)
        if flat.Magnitude > 0.001 then
            Fly.bg.CFrame = CFrame.lookAt(Vector3.new(0, 0, 0), flat.Unit)
        end
    end
end

-- botões ▲ ▼ (celular). O movimento horizontal é SEMPRE o analógico nativo.
function Fly.buildButtons()
    local function mkBtn(label, pos, flag)
        local b = mk("TextButton", {
            Size = UDim2.fromOffset(58, 58), Position = pos, BackgroundColor3 = UI.accent, BackgroundTransparency = 0.45,
            BorderSizePixel = 0, Text = label, Font = Enum.Font.GothamBold, TextSize = 22, TextColor3 = C.white,
            AutoButtonColor = false, Visible = false,
        }, UI.gui)
        roundFull(b)
        local st = outline(b, UI.accent, 2)
        onAccent(function(c) b.BackgroundColor3 = c; st.Color = c end)
        b.InputBegan:Connect(function(input)
            local t = input.UserInputType
            if t ~= Enum.UserInputType.MouseButton1 and t ~= Enum.UserInputType.Touch then return end
            Fly[flag] = true
            b.BackgroundTransparency = 0.05
            local c
            c = input.Changed:Connect(function()
                if input.UserInputState == Enum.UserInputState.End then
                    c:Disconnect()
                    Fly[flag] = false
                    b.BackgroundTransparency = 0.45
                end
            end)
        end)
        return b
    end
    Fly.btnUp = mkBtn("▲", UDim2.new(1, -86, 0.5, -96), "up")
    Fly.btnDown = mkBtn("▼", UDim2.new(1, -86, 0.5, -30), "down")
end

function Fly.updateButtons()
    local vis = hasFeatureAccess("movement") and CFG.flyEnabled and CFG.flyShowButtons
    if Fly.btnUp then Fly.btnUp.Visible = vis and true or false end
    if Fly.btnDown then Fly.btnDown.Visible = vis and true or false end
end

function Fly.bindInputs()
    Janitor.connect(UserInputService.InputBegan, function(input, gpe)
        if gpe then return end
        if inputMatches(input, CFG.flyKey) then
            CFG.flyEnabled = not CFG.flyEnabled
            if CFG.flyEnabled then Fly.ensureControls() else Fly.stop() end
        end
    end)
end

local function getLocalCharacterRoot()
    local char = LocalPlayer.Character
    if not char then return nil, nil end
    local root = char:FindFirstChild("HumanoidRootPart") or findCharacterRoot(char)
    if not root or not root:IsA("BasePart") then return char, nil end
    return char, root
end

function Move.teleportTo(cframe, description, requiredPermission)
    requiredPermission = requiredPermission or "teleport"
    if not requireFeatureAccess(requiredPermission, requiredPermission == "tptoolbreno" and "TP Tool" or "Teleport") then
        return false
    end
    local char, root = getLocalCharacterRoot()
    if not char or not root then
        notify("Teleport", "Seu personagem ainda não carregou.")
        return false
    end
    local ok, err = pcall(function()
        root.AssemblyLinearVelocity = Vector3.zero
        root.AssemblyAngularVelocity = Vector3.zero
        char:PivotTo(cframe)
    end)
    if not ok then
        notify("Teleport", "Não foi possível teleportar: " .. tostring(err))
        return false
    end
    notify("Teleport", description or "Destino alcançado.")
    return true
end

function Move.savePosition()
    if not requireFeatureAccess("teleport", "Salvar posição") then return end
    local _, root = getLocalCharacterRoot()
    if not root then
        notify("Teleport", "Seu personagem ainda não carregou.")
        return
    end
    Move.savedTeleportCFrame = root.CFrame
    notify("Teleport", "Posição atual salva. Use 'Voltar à posição salva'.")
end

function Move.tpSaved()
    if not requireFeatureAccess("teleport", "Voltar à posição salva") then return end
    if not Move.savedTeleportCFrame then
        notify("Teleport", "Salve uma posição antes de voltar.")
        return
    end
    Move.teleportTo(Move.savedTeleportCFrame, "Você voltou à posição salva.")
end

function Move.tpPlayer(playerName)
    local canUseDedicated = hasFeatureAccess("tptoolbreno")
    local canUseGeneral = hasFeatureAccess("teleport")
    if not canUseDedicated and not canUseGeneral then
        notify("Acesso restrito", "TP Tool (tptoolbreno) não está liberado nesta key.")
        return false
    end
    local requiredPermission = canUseDedicated and "tptoolbreno" or "teleport"
    local target
    for _, plr in ipairs(Players:GetPlayers()) do
        if plr ~= LocalPlayer and (plr.Name == playerName or plr.DisplayName == playerName) then
            target = plr
            break
        end
    end
    local targetRoot
    if target then
        local _, _, foundRoot = charParts(target)
        targetRoot = foundRoot
    end
    if not targetRoot then
        notify("Teleport", "Jogador não encontrado ou sem personagem vivo.")
        return
    end
    return Move.teleportTo(
        targetRoot.CFrame * CFrame.new(0, 0, 4),
        "Teleportado até " .. target.Name .. ".",
        requiredPermission
    )
end

-- Alias explícito para a permissão individual configurada no keys.json.
Move.tptoolbreno = Move.tpPlayer

function Move.tpNearest()
    if not requireFeatureAccess("teleport", "Teleportar ao mais próximo") then return end
    local _, root = getLocalCharacterRoot()
    if not root then
        notify("Teleport", "Seu personagem ainda não carregou.")
        return
    end
    local best, bestD
    for _, plr in ipairs(Players:GetPlayers()) do
        local _, _, targetRoot = targetParts(plr)
        if targetRoot then
            local d = (targetRoot.Position - root.Position).Magnitude
            if not bestD or d < bestD then best, bestD = targetRoot, d end
        end
    end
    if not best then
        notify("Teleport", "Nenhum jogador válido encontrado.")
        return
    end
    Move.teleportTo(best.CFrame * CFrame.new(0, 0, 4), string.format("Teleportado até o mais próximo (%d studs).", math.floor(bestD)))
end

function Move.tpRandom()
    if not requireFeatureAccess("teleport", "Teleportar aleatoriamente") then return end
    local candidates = {}
    for _, plr in ipairs(Players:GetPlayers()) do
        local _, _, root = targetParts(plr)
        if root then candidates[#candidates + 1] = { player = plr, root = root } end
    end
    if #candidates == 0 then
        notify("Teleport", "Não há jogadores válidos para escolher.")
        return
    end
    local choice = candidates[math.random(1, #candidates)]
    Move.teleportTo(choice.root.CFrame * CFrame.new(0, 0, 4), "Destino aleatório: " .. choice.player.Name .. ".")
end

function Move.tpSpawn()
    if not requireFeatureAccess("teleport", "Teleportar para o Spawn") then return end
    local spawnPart
    local _, localRoot = getLocalCharacterRoot()
    local bestDistance = math.huge
    for _, obj in ipairs(Workspace:GetDescendants()) do
        if obj:IsA("SpawnLocation") then
            local d = localRoot and (obj.Position - localRoot.Position).Magnitude or 0
            if d < bestDistance then
                spawnPart, bestDistance = obj, d
            end
        end
    end
    if not spawnPart then
        notify("Teleport", "Nenhum SpawnLocation foi encontrado neste mapa.")
        return
    end
    Move.teleportTo(spawnPart.CFrame * CFrame.new(0, 4, 0), "Teleportado para o spawn.")
end

-- Expansão de hitbox apenas no cliente: a alteração não muda a autoridade do servidor.
local Hitbox = {
    originals = setmetatable({}, { __mode = "k" }),
    boxes = setmetatable({}, { __mode = "k" }),
    lastUpdate = 0,
}

function Hitbox.restoreAll()
    for part, originalSize in pairs(Hitbox.originals) do
        if part and part.Parent then
            pcall(function() part.Size = originalSize end)
        end
    end
    for _, box in pairs(Hitbox.boxes) do
        if box then pcall(function() box:Destroy() end) end
    end
    Hitbox.originals = setmetatable({}, { __mode = "k" })
    Hitbox.boxes = setmetatable({}, { __mode = "k" })
end

function Hitbox.step(force)
    if not hasFeatureAccess("hitbox") then
        CFG.hitboxEnabled = false
        Hitbox.restoreAll()
        return
    end
    if not CFG.hitboxEnabled then
        if next(Hitbox.originals) ~= nil or next(Hitbox.boxes) ~= nil then
            Hitbox.restoreAll()
        end
        return
    end
    local now = os.clock()
    if not force and now - Hitbox.lastUpdate < 0.12 then return end
    Hitbox.lastUpdate = now
    local scale = clamp(tonumber(CFG.hitboxScale) or 1.5, 0.5, 4)
    for _, plr in ipairs(Players:GetPlayers()) do
        if plr ~= LocalPlayer then
            local char = plr.Character
            local hum = char and char:FindFirstChildOfClass("Humanoid")
            local root = char and char:FindFirstChild("HumanoidRootPart")
            if hum and hum.Health > 0 and root and root:IsA("BasePart") then
                if not Hitbox.originals[root] then
                    Hitbox.originals[root] = root.Size
                end
                local baseSize = Hitbox.originals[root]
                pcall(function()
                    root.Size = baseSize * scale
                end)
                local box = Hitbox.boxes[root]
                if not box or not box.Parent then
                    box = Instance.new("SelectionBox")
                    box.Name = "SousaModsHitboxPreview"
                    box.Adornee = root
                    box.LineThickness = 0.035
                    box.SurfaceTransparency = 1
                    box.Parent = root
                    Hitbox.boxes[root] = box
                end
                box.Color3 = CFG.uiAccentColor or Color3.fromRGB(240, 52, 10)
            end
        end
    end
end


-- Proxy local: cria uma peça consultável dentro do Character do alvo e a posiciona
-- no ponto do retículo. Não desloca o rig original nem altera a autoridade do servidor.
local Prox = {
    player = nil,
    character = nil,
    part = nil,
    lastUpdate = 0,
    rayParams = RaycastParams.new(),
}
do
    local okFilter = pcall(function()
        Prox.rayParams.FilterType = Enum.RaycastFilterType.Exclude
    end)
    if not okFilter then
        pcall(function() Prox.rayParams.FilterType = Enum.RaycastFilterType.Blacklist end)
    end
    Prox.rayParams.IgnoreWater = true
end

function Prox.clear()
    if Prox.part then
        pcall(function() Prox.part:Destroy() end)
    end
    Prox.player = nil
    Prox.character = nil
    Prox.part = nil
end

function Prox.aimPoint(cam, scale)
    local viewport = cam.ViewportSize
    local ray = cam:ViewportPointToRay(viewport.X * 0.5, viewport.Y * 0.5)
    local ignored = {}
    if LocalPlayer.Character then
        ignored[#ignored + 1] = LocalPlayer.Character
    end
    for _, player in ipairs(Players:GetPlayers()) do
        if player.Character then
            ignored[#ignored + 1] = player.Character
        end
    end
    ignored[#ignored + 1] = cam
    Prox.rayParams.FilterDescendantsInstances = ignored

    local distance = clamp(tonumber(CFG.proxDistance) or 500, 50, 2000)
    local result = Workspace:Raycast(ray.Origin, ray.Direction * distance, Prox.rayParams)
    if result then
        -- Põe o centro um pouco antes da superfície, do lado de quem está mirando.
        local offset = clamp(0.12 + (scale * 0.025), 0.12, 0.45)
        return result.Position - ray.Direction * offset, ray.Direction
    end
    return ray.Origin + ray.Direction * distance, ray.Direction
end

function Prox.update(force)
    if not hasFeatureAccess("prox") then
        CFG.proxEnabled = false
        if Prox.part then Prox.clear() end
        return
    end
    if not CFG.proxEnabled then
        if Prox.part then Prox.clear() end
        return
    end
    local now = os.clock()
    if not force and now - Prox.lastUpdate < 0.03 then return end
    Prox.lastUpdate = now

    local cam = Workspace.CurrentCamera
    if not cam then Prox.clear(); return end

    local candidate = Targeting.pick({
        center = "Screen",
        part = CFG.proxPart or "Head",
        fov = clamp(tonumber(CFG.proxFov) or 220, 20, 800),
        maxDist = clamp(tonumber(CFG.proxMaxDist) or 1500, 0, 50000),
        priority = "FOV",
        wall = false,
    })
    if not candidate or not candidate.char or not candidate.hum
       or candidate.hum.Health <= 0 or not candidate.part then
        Prox.clear()
        return
    end

    if Prox.player ~= candidate.player or Prox.character ~= candidate.char
       or not Prox.part or not Prox.part.Parent then
        Prox.clear()
        local proxy = Instance.new("Part")
        proxy.Name = candidate.part.Name
        proxy.Shape = Enum.PartType.Block
        proxy.Anchored = true
        proxy.CanCollide = false
        proxy.CanTouch = false
        proxy.CanQuery = true
        proxy.Massless = true
        proxy.CastShadow = false
        proxy.Locked = true
        proxy.Material = Enum.Material.ForceField
        proxy:SetAttribute("SousaModsProxyHitbox", true)
        proxy:SetAttribute("SousaModsTargetUserId", candidate.player.UserId)
        proxy.Parent = candidate.char
        Prox.player = candidate.player
        Prox.character = candidate.char
        Prox.part = proxy
    end

    local scale = clamp(tonumber(CFG.proxScale) or 3, 1, 20)
    local point, direction = Prox.aimPoint(cam, scale)
    local proxy = Prox.part
    proxy.Name = candidate.part.Name
    proxy.Size = Vector3.new(2, 2, 2) * scale
    proxy.CFrame = CFrame.lookAt(point, point + direction)
    proxy.Color = CFG.uiAccentColor or Color3.fromRGB(240, 52, 10)
    proxy.Transparency = CFG.proxVisual and 0.58 or 1
end

-- ============================================================
-- Armas: clonar Tools, equipar, equip remote
-- ============================================================
local Weapons = { idx = 0 }

function Weapons.cloneAll()
    if not requireFeatureAccess("weapons", "Clonar Tools") then return end
    local backpack = LocalPlayer:FindFirstChildOfClass("Backpack")
    if not backpack then
        notify("Armas", "Backpack não encontrada.")
        return
    end
    task.spawn(function()
        local have = {}
        for _, t in ipairs(backpack:GetChildren()) do
            if t:IsA("Tool") then have[t.Name] = true end
        end
        local char = LocalPlayer.Character
        if char then
            for _, t in ipairs(char:GetChildren()) do
                if t:IsA("Tool") then have[t.Name] = true end
            end
        end
        local roots = { ReplicatedStorage, Workspace, Lighting }
        pcall(function() roots[#roots + 1] = game:GetService("StarterPack") end)
        pcall(function() roots[#roots + 1] = game:GetService("ReplicatedFirst") end)
        local found, cloned, k = 0, 0, 0
        for _, container in ipairs(roots) do
            local ok, desc = pcall(function() return container:GetDescendants() end)
            if ok then
                for i = 1, #desc do
                    local obj = desc[i]
                    k = k + 1
                    if k % 2500 == 0 then task.wait() end
                    if obj:IsA("Tool") and not have[obj.Name] then
                        local owner = obj:FindFirstAncestorOfClass("Model")
                        local mine = owner ~= nil and Players:GetPlayerFromCharacter(owner) ~= nil
                        if not mine then
                            found = found + 1
                            local okc = pcall(function() obj:Clone().Parent = backpack end)
                            if okc then
                                cloned = cloned + 1
                                have[obj.Name] = true
                            end
                        end
                    end
                end
            end
        end
        notify("Armas", cloned .. " tool(s) clonada(s) de " .. found .. " encontrada(s).")
    end)
end

function Weapons.equipNext()
    if not requireFeatureAccess("weapons", "Equipar Tool") then return end
    local char = LocalPlayer.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    local backpack = LocalPlayer:FindFirstChildOfClass("Backpack")
    if not hum or not backpack then
        notify("Armas", "Personagem ou Backpack indisponível.")
        return
    end
    local tools = {}
    for _, t in ipairs(backpack:GetChildren()) do
        if t:IsA("Tool") then tools[#tools + 1] = t end
    end
    if #tools == 0 then
        notify("Armas", "Backpack sem Tools.")
        return
    end
    Weapons.idx = (Weapons.idx % #tools) + 1
    local tool = tools[Weapons.idx]
    pcall(function() hum:EquipTool(tool) end)
    notify("Armas", "Equipada: " .. tool.Name)
end

function Weapons.useEquipRemote()
    if not requireFeatureAccess("weapons", "Equip remote") then return end
    local remote = Silent.equipRemote
    if not remote then
        notify("Armas", "Equip remote não definido.")
        return
    end
    local s = Scan.stats[remote]
    local n = 0
    if s then
        for name in pairs(s.strings) do
            n = n + 1
            task.spawn(function()
                pcall(function()
                    if remote:IsA("RemoteFunction") then
                        remote:InvokeServer(name)
                    else
                        remote:FireServer(name)
                    end
                end)
            end)
        end
    end
    notify("Armas", n .. " equip(s) enviado(s) para " .. remote.Name .. ".")
end

-- ============================================================
-- Config (salvar/carregar), loops principais e Unload
-- ============================================================
local Config = {}
local FILE = "SousaMods.json"

local function encodeValue(v)
    if typeof(v) == "Color3" then return { __c3 = { v.R, v.G, v.B } } end
    return v
end

local function decodeValue(default, v)
    if typeof(default) == "Color3" then
        if type(v) == "table" and type(v.__c3) == "table" then
            local r, g, b = tonumber(v.__c3[1]), tonumber(v.__c3[2]), tonumber(v.__c3[3])
            if r and g and b then
                return Color3.new(clamp(r, 0, 1), clamp(g, 0, 1), clamp(b, 0, 1))
            end
        end
        return nil
    end
    if type(v) == type(default) then return v end
    return nil
end

local function featureForConfigKey(key)
    key = tostring(key or "")
    if key:sub(1, 6) == "silent" or key == "fovCenter" then return "silent" end
    if key:sub(1, 4) == "trig" or key:sub(1, 4) == "hunt" or key:sub(1, 3) == "tgt" then return "trigger" end
    if key:sub(1, 3) == "esp" then return "esp" end
    if key:sub(1, 3) == "fly" or key:sub(1, 5) == "speed" then return "movement" end
    if key:sub(1, 6) == "hitbox" then return "hitbox" end
    if key:sub(1, 4) == "prox" then return "prox" end
    if key:sub(1, 8) == "noRecoil" or key:sub(1, 9) == "infiniteA" or key:sub(1, 8) == "noReload" then return "weapons" end
    if key:sub(1, 7) == "scanner" then return "scanner" end
    if key == "fps120" or key == "fpsMax" or key:sub(1, 13) == "screenStretch" then return "screen" end
    if key == "rgbTheme" or key == "uiAccentColor" then return "themes" end
    if key == "hud" or key == "notifications" then return "config" end
    return nil
end

function Config.apply(key, v)
    local requiredFeature = featureForConfigKey(key)
    if requiredFeature and not requireFeatureAccess(requiredFeature, requiredFeature) then
        return false
    end
    if key == "silentHookMethod" and v ~= "Namecall" and v ~= "Função" then
        v = "Namecall"
    end
    CFG[key] = v
    if key == "silentEnabled" and v then
        pcall(Silent.onEnabled)
    elseif key == "silentHookMethod" or key == "silentMouse" then
        pcall(Silent.refreshHooks)
    elseif key == "flyEnabled" then
        if v then Fly.ensureControls() else pcall(Fly.stop) end
    elseif key == "speedEnabled" and not v then
        pcall(Move.speedRestore)
    elseif key == "speedMode" then
        Move.curSpeed = nil
    elseif key == "scannerCapture" then
        Scan.capture = v and true or false
        if v and Cap.canHook then pcall(Hooks.ensureNamecall) end
    elseif key == "fps120" or key == "fpsMax" then
        local mode = CFG.fpsMax and "max" or (CFG.fps120 and "120" or "off")
        local ok, result = FPSControl.setMode(mode)
        if not ok and mode ~= "off" then
            notify("FPS", tostring(result))
        end
    elseif key == "rgbTheme" then
        if setRGBTheme then
            local ok, err = pcall(setRGBTheme, v and true or false)
            if not ok then notify("Temas", "Falha ao alternar RGB: " .. tostring(err)) end
        end
    elseif key == "screenStretchEnabled" then
        pcall(ScreenStretch.setEnabled, v)
    elseif key == "screenStretchFov" then
        pcall(ScreenStretch.setFov, v)
    elseif key == "hud" then
        if UI.hud then UI.hud.Visible = v and true or false end
    elseif key == "uiAccentColor" then
        if typeof(v) == "Color3" then
            UI.accent = v
            if UI.applyPanelAccent then pcall(UI.applyPanelAccent, v) end
        end
    elseif key == "hitboxEnabled" then
        if v then pcall(Hitbox.step, true) else pcall(Hitbox.restoreAll) end
    elseif key == "hitboxScale" then
        Hitbox.lastUpdate = 0
        if CFG.hitboxEnabled then pcall(Hitbox.step, true) end
    elseif key == "proxEnabled" then
        if v then pcall(Prox.update, true) else pcall(Prox.clear) end
    elseif key == "proxScale" or key == "proxFov" or key == "proxMaxDist"
        or key == "proxDistance" or key == "proxPart" or key == "proxVisual" then
        Prox.lastUpdate = 0
        if CFG.proxEnabled then pcall(Prox.update, true) end
    end
    return true
end

function Config.save()
    if not Cap.fs then
        notify("Config", "Seu executor não tem writefile/readfile.")
        return
    end
    local out = {}
    for k in pairs(DEFAULTS) do
        local value = CFG[k]
        if k == "uiAccentColor" and RGBTheme.enabled then
            value = RGBTheme.baseColor
        end
        out[k] = encodeValue(value)
    end
    local ok, err = pcall(function() writefile(FILE, HttpService:JSONEncode(out)) end)
    if ok then
        notify("Config", "Salva em " .. FILE)
    else
        notify("Config", "Falhou ao salvar: " .. tostring(err))
    end
end

function Config.load()
    if not Cap.fs then
        notify("Config", "Seu executor não tem writefile/readfile.")
        return
    end
    local okf, exists = pcall(isfile, FILE)
    if not okf or not exists then
        notify("Config", "Nenhuma config salva ainda.")
        return
    end
    local ok, data = pcall(function() return HttpService:JSONDecode(readfile(FILE)) end)
    if not ok or type(data) ~= "table" then
        notify("Config", "Arquivo de config inválido.")
        return
    end
    local n = 0
    for k, def in pairs(DEFAULTS) do
        -- O RGB é ligado por último, depois da cor-base ser restaurada.
        if k ~= "rgbTheme" and data[k] ~= nil then
            local raw = data[k]
            if k == "silentHookMethod" and raw == "Função" then raw = "Namecall" end
            if k == "espTeams" and raw == false then raw = true end
            if k == "espMaxDist" and (raw == 1500 or raw == 5000) then raw = 0 end
            if k == "tgtMaxDist" and raw == 2500 then raw = 0 end
            local v = decodeValue(def, raw)
            if v ~= nil then
                Config.apply(k, v)
                n = n + 1
            end
        end
    end
    if data.rgbTheme ~= nil then
        Config.apply("rgbTheme", data.rgbTheme == true)
        n = n + 1
    end
    notify("Config", n .. " opções carregadas.")
end

function Config.reset()
    Config.apply("rgbTheme", false)
    for k, def in pairs(DEFAULTS) do
        Config.apply(k, def)
    end
    notify("Config", "Padrões restaurados.")
end

local function startLoops()
    pcall(function() RunService:UnbindFromRenderStep("SousaAim") end)
    pcall(function() RunService:UnbindFromRenderStep("SousaAimLast") end)
    pcall(function() RunService:UnbindFromRenderStep("SousaBodyAlign") end)
    pcall(function() RunService:UnbindFromRenderStep("SousaSilent") end)
    RunService:BindToRenderStep("SousaSilent", Enum.RenderPriority.Camera.Value + 2,
        function() safe("silent", Silent.step) end)
    Janitor.add(function()
        pcall(function() RunService:UnbindFromRenderStep("SousaBodyAlign") end)
        pcall(function() RunService:UnbindFromRenderStep("SousaAimLast") end)
        pcall(function() RunService:UnbindFromRenderStep("SousaAim") end)
        pcall(function() RunService:UnbindFromRenderStep("SousaSilent") end)
    end)
    Janitor.connect(RunService.RenderStepped, function(dt)
        safe("overlay", Overlay.update)
        safe("esp", ESP.update)
        safe("prox", Prox.update)
        safe("fly", Fly.step, dt)
        safe("hunt", Hunt.step)
        safe("trigger", Trig.step)
        safe("norecoil", NoRecoil.step, dt)
        safe("flybuttons", Fly.updateButtons)
    end)
    Janitor.connect(RunService.Heartbeat, function(dt)
        safe("speed", Move.speedStep, dt)
        safe("infammo", InfAmmo.step)
        safe("hitbox", Hitbox.step)
        safe("hud", Hud.update, dt)
    end)
    Janitor.connect(Players.PlayerRemoving, function(p)
        ESP.remove(p)
        if Prox.player == p then Prox.clear() end
    end)
end

local function unload()
    if Env.dead then return end
    Env.dead = true
    Scan.learn = nil
    Scan.capture = false
    Silent.target = nil
    pcall(Hunt.stop, true)
    pcall(Fly.stop)
    pcall(Move.speedRestore)
    pcall(FPSControl.restore)
    pcall(ScreenStretch.setEnabled, false)
    pcall(Hitbox.restoreAll)
    pcall(Prox.clear)
    pcall(ESP.clear)
    Janitor.clean()
    if type(genv.SousaMods) == "table" and genv.SousaMods.Unload == unload then genv.SousaMods = nil end
    warn("[Sousa Mods] descarregado.")
end

-- ============================================================
-- Inicialização
-- ============================================================
UI.init()
Overlay.build()
Fly.buildButtons()
Fly.bindInputs()
Move.bindInputs()
startLoops()
Fly.ensureControls()
genv.SousaMods = {
    Unload = unload,
    Config = CFG,
    Version = VERSION,
    HasFeature = hasFeatureAccess,
    Diag = Diag,
    Scan = Scan,
    Move = Move,
    Hitbox = Hitbox,
    Prox = Prox,
    Weapons = Weapons,
    SaveConfig = Config.save,
    LoadConfig = Config.load,
    ResetConfig = Config.reset,
}
-- ============================================================
-- Interface (Sousa UI 1.18.4)
-- ============================================================
local uiOk = safe("interface v1.18.7", function()
local unloadMods = unload

-- Sousa Mods UI · Luau puro · foco mobile
-- Layout: barra lateral + cabeçalho + controles (conforme a referência)
-- Preservados: track, unload, makeDraggable, validarKey, abrirPainel
-- [FIX] Bloco "VALIDAÇÃO + ABRIR PAINEL" restaurado no fim do script.

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local OLD_NAME = "SousaModsUI"
local oldGui = playerGui:FindFirstChild(OLD_NAME)
if oldGui then
	oldGui:Destroy()
end

-- =====================
-- AJUSTES RÁPIDOS (cores, tamanhos, fonte)
-- =====================
local THEME = {
	window    = Color3.fromRGB(8, 12, 28),     -- fundo do painel
	sidebar   = Color3.fromRGB(4, 8, 21),
	bg        = Color3.fromRGB(2, 3, 12),      -- cabeçalho e aba ativa
	card      = Color3.fromRGB(22, 28, 45),    -- dropdowns e botões
	cardHover = Color3.fromRGB(34, 42, 66),
	stroke    = Color3.fromRGB(38, 46, 72),
	text      = Color3.fromRGB(228, 231, 238),
	muted     = Color3.fromRGB(126, 134, 158),
	accent    = CFG.uiAccentColor or Color3.fromRGB(240, 52, 10),
	accentDark = Color3.fromRGB(148, 32, 6),
	danger    = Color3.fromRGB(235, 70, 90),
	success   = Color3.fromRGB(94, 224, 148),
}

local LAYOUT = {
	width = 680, height = 620,
	compactWidth = 560, compactHeight = 500,
	sidebar = 94, tabHeight = 72,
}

-- Tipografia atualizada: Gotham, mais legível em telas mobile.
local FAMILY = Font.fromEnum(Enum.Font.Gotham).Family
local FONT = {
	regular = Font.new(FAMILY, Enum.FontWeight.Medium),
	bold = Font.new(FAMILY, Enum.FontWeight.Bold),
}
local WHITE = Color3.new(1, 1, 1)
local function darkenAccent(color)
	return Color3.new(color.R * 0.62, color.G * 0.62, color.B * 0.62)
end
THEME.accentDark = darkenAccent(THEME.accent)

-- =====================
-- BASE (lógica preservada)
-- =====================
local alive = true
local connections = {}

local function track(conn)
	table.insert(connections, conn)
	return conn
end

local function trim(s)
	return (tostring(s or ""):gsub("^%s+", ""):gsub("%s+$", ""))
end

-- ============================================================
-- LICENÇAS SOUSA MODS - validação pelo keys.json do GitHub
-- Nenhuma key é embutida no código. O JSON é a única lista válida.
-- Formato: { "keys": { ["AAAA-BBBB-CCC"] = { "status":"active", "expiresAt":null|unix } } }
-- ============================================================
local KEY_DB_URL = "https://raw.githubusercontent.com/souzavz460-cmyk/sousa/main/keys.json"
local LicenseState = {
    valid = false,
    key = nil,
    status = "not_validated",
    expiresAt = nil, -- nil = vitalícia
    checkedAt = nil,
    permissions = nil,
    userId = nil,
}

local function fetchKeysJson()
    local url = KEY_DB_URL .. "?cache=" .. tostring(os.time())
    local errors = {}
    local candidates = {}
    local seen = {}

    local function addRequest(name, fn)
        if type(fn) == "function" and not seen[fn] then
            seen[fn] = true
            candidates[#candidates + 1] = { name = name, fn = fn }
        end
    end

    -- Diferentes executores expõem nomes diferentes para a mesma API HTTP.
    addRequest("request", genv and genv.request)
    addRequest("http_request", genv and genv.http_request)
    addRequest("syn.request", genv and type(genv.syn) == "table" and genv.syn.request)
    addRequest("http.request", genv and type(genv.http) == "table" and genv.http.request)

    for _, candidate in ipairs(candidates) do
        local ok, response = pcall(candidate.fn, {
            Url = url,
            URL = url,
            Method = "GET",
            Headers = { ["Cache-Control"] = "no-cache" },
            Timeout = 12,
        })
        if ok then
            local body, statusCode
            if type(response) == "string" then
                body = response
            elseif type(response) == "table" then
                body = response.Body or response.body or response.ResponseBody
                statusCode = tonumber(response.StatusCode or response.Status or response.status_code)
            end
            if statusCode and (statusCode < 200 or statusCode >= 300) then
                errors[#errors + 1] = candidate.name .. " HTTP " .. tostring(statusCode)
            elseif type(body) == "string" and #body > 1 then
                return body
            else
                errors[#errors + 1] = candidate.name .. " não retornou Body válido"
            end
        else
            errors[#errors + 1] = candidate.name .. ": " .. tostring(response)
        end
    end

    -- Alternativas usadas por alguns ambientes que não expõem request().
    local okService, serviceBody = pcall(function() return HttpService:GetAsync(url) end)
    if okService and type(serviceBody) == "string" and #serviceBody > 1 then
        return serviceBody
    elseif not okService then
        errors[#errors + 1] = "HttpService:GetAsync: " .. tostring(serviceBody)
    end

    local okGame, gameBody = pcall(function() return game:HttpGet(url) end)
    if okGame and type(gameBody) == "string" and #gameBody > 1 then
        return gameBody
    elseif not okGame then
        errors[#errors + 1] = "game:HttpGet: " .. tostring(gameBody)
    end

    return nil, table.concat(errors, " | ")
end

local function validarKey(input)
    local k = string.upper(trim(input)):gsub("%s+", "")
    if not k:match("^[A-Z0-9][A-Z0-9][A-Z0-9][A-Z0-9]%-[A-Z0-9][A-Z0-9][A-Z0-9][A-Z0-9]%-[A-Z0-9][A-Z0-9][A-Z0-9]$") then
        return false, "Formato inválido. Use XXXX-XXXX-XXX.", "denied"
    end

    local raw, fetchError = fetchKeysJson()
    if not raw then
        return false, "Não foi possível baixar keys.json. " .. tostring(fetchError), "network"
    end
    raw = raw:gsub("^\239\187\191", "") -- remove BOM UTF-8, se existir

    local decodedOk, decodedOrError = pcall(function()
        return HttpService:JSONDecode(raw)
    end)
    if not decodedOk then
        local preview = raw:sub(1, 90):gsub("[%c]", " ")
        return false, "keys.json foi recebido, mas o JSON está inválido: " .. tostring(decodedOrError) .. " | início: " .. preview, "configuration"
    end

    local decoded = decodedOrError
    if type(decoded) ~= "table" or type(decoded.keys) ~= "table" then
        return false, "Formato do keys.json inválido. Esperado {\"keys\":{...}}.", "configuration"
    end

    local record = decoded.keys[k]
    if type(record) ~= "table" then
        LicenseState.valid = false
        LicenseState.key = nil
        LicenseState.status = "not_found"
        LicenseState.expiresAt = nil
        LicenseState.permissions = nil
        LicenseState.userId = nil
        FeatureAccess.active = false
        FeatureAccess.permissions = nil
        return false, "Key não encontrada no keys.json publicado.", "denied"
    end

    local status = string.lower(tostring(record.status or ""))
    if status ~= "active" then
        LicenseState.valid = false
        LicenseState.key = nil
        LicenseState.status = status
        LicenseState.expiresAt = nil
        LicenseState.permissions = nil
        LicenseState.userId = nil
        FeatureAccess.active = false
        FeatureAccess.permissions = nil
        local message = status == "paused" and "Esta key está pausada."
            or status == "banned" and "Esta key foi banida."
            or "Status da key inválido."
        return false, message, "denied"
    end

    local boundUserId = record.userId or record.UserId
    if boundUserId ~= nil then
        boundUserId = tonumber(boundUserId)
        if not boundUserId or boundUserId < 1 then
            return false, "userId inválido no registro desta key.", "configuration"
        end
        if boundUserId ~= LocalPlayer.UserId then
            FeatureAccess.active = false
            FeatureAccess.permissions = nil
            return false, "Esta key está vinculada a outra conta Roblox.", "denied"
        end
    end

    local permissions = record.permissions or record.features
    if permissions ~= nil and type(permissions) ~= "table" then
        return false, "Permissões inválidas no keys.json. Use um objeto com true/false.", "configuration"
    end

    local expiry = record.expiresAt
    if expiry ~= nil then
        expiry = tonumber(expiry)
        if not expiry or expiry ~= expiry or expiry < 1 then
            return false, "Validade incorreta no keys.json. Use null ou timestamp Unix.", "configuration"
        end
        expiry = math.floor(expiry)
        if os.time() >= expiry then
            LicenseState.valid = false
            LicenseState.key = nil
            LicenseState.status = "expired"
            LicenseState.expiresAt = expiry
            LicenseState.permissions = nil
            LicenseState.userId = boundUserId
            FeatureAccess.active = false
            FeatureAccess.permissions = nil
            return false, "Sua key expirou.", "denied"
        end
    end

    LicenseState.valid = true
    LicenseState.key = k
    LicenseState.status = "active"
    LicenseState.expiresAt = expiry
    LicenseState.checkedAt = os.time()
    LicenseState.permissions = permissions
    LicenseState.userId = boundUserId
    FeatureAccess.active = true
    FeatureAccess.permissions = permissions
    return true, "Key autorizada.", "success"
end

-- =====================
-- HELPERS VISUAIS
-- =====================
local function make(className, props, parent)
	local obj = Instance.new(className)
	for k, v in pairs(props) do
		obj[k] = v
	end
	if parent then
		obj.Parent = parent
	end
	return obj
end

local function with(defaults, props)
	for k, v in pairs(props or {}) do
		defaults[k] = v
	end
	return defaults
end

local function frame(parent, props)
	return make("Frame", with({ BorderSizePixel = 0 }, props), parent)
end

local function button(parent, props)
	return make("TextButton", with({
		BorderSizePixel = 0,
		AutoButtonColor = false,
		Text = "",
		BackgroundColor3 = THEME.card,
		FontFace = FONT.regular,
	}, props), parent)
end

local function label(parent, text, props)
	return make("TextLabel", with({
		Text = text,
		BackgroundTransparency = 1,
		TextColor3 = THEME.text,
		FontFace = FONT.regular,
		TextSize = 15,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, props), parent)
end

local function addCorner(parent, radius)
	return make("UICorner", { CornerRadius = UDim.new(0, radius or 8) }, parent)
end

local function addStroke(parent, color, thickness, transparency)
	return make("UIStroke", {
		Color = color or THEME.stroke,
		Thickness = thickness or 1,
		Transparency = transparency or 0.6,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	}, parent)
end

local function addGradient(parent, color1, color2, rotation)
	return make("UIGradient", {
		Color = ColorSequence.new(color1, color2),
		Rotation = rotation or 90,
	}, parent)
end

local accentGradients = {}
local function addAccentGradient(parent, rotation)
	local gradient = addGradient(parent, THEME.accentDark, THEME.accent, rotation)
	table.insert(accentGradients, gradient)
	return gradient
end

local function tween(obj, time, goal, style, direction)
	TweenService:Create(obj, TweenInfo.new(
		time,
		style or Enum.EasingStyle.Quad,
		direction or Enum.EasingDirection.Out
	), goal):Play()
end

-- =====================
-- SCREENGUI + UNLOAD
-- =====================
local screenGui = make("ScreenGui", {
	Name = OLD_NAME,
	ResetOnSpawn = false,
	IgnoreGuiInset = true,
	DisplayOrder = 50,
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
}, playerGui)

-- Efeitos cinematográficos locais: blur de transição e brilho suave.
-- São criados com nomes próprios e removidos no Unload.
local interfaceBlur = Instance.new("BlurEffect")
interfaceBlur.Name = "SousaMods_InterfaceBlur"
interfaceBlur.Size = 0
interfaceBlur.Enabled = true
interfaceBlur.Parent = Lighting

local interfaceBloom = Instance.new("BloomEffect")
interfaceBloom.Name = "SousaMods_InterfaceBloom"
interfaceBloom.Intensity = 0.22
interfaceBloom.Size = 22
interfaceBloom.Threshold = 1.35
interfaceBloom.Enabled = false
interfaceBloom.Parent = Lighting

local interfaceColor = Instance.new("ColorCorrectionEffect")
interfaceColor.Name = "SousaMods_InterfaceGlow"
interfaceColor.Brightness = 0.025
interfaceColor.Contrast = 0.045
interfaceColor.Saturation = 0.04
interfaceColor.TintColor = Color3.fromRGB(255, 247, 238)
interfaceColor.Enabled = false
interfaceColor.Parent = Lighting

local mainFrame -- forward declaration for the transition effect callback
local function setInterfaceLighting(open)
    if not interfaceBlur.Parent then return end
    interfaceBlur.Enabled = true
    TweenService:Create(interfaceBlur, TweenInfo.new(open and 0.28 or 0.22, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), {
        Size = open and 6 or 0,
    }):Play()
    interfaceBloom.Enabled = open
    interfaceColor.Enabled = open
    if not open then
        task.delay(0.26, function()
            if alive and (not mainFrame or not mainFrame.Visible) then
                interfaceBlur.Enabled = false
            end
        end)
    end
end

-- Perfil do usuário: criado aqui e reparentado para dentro da sidebar do painel.
local profileCard = frame(screenGui, {
    Name = "SousaUserProfile",
    Position = UDim2.fromOffset(6, 8),
    Size = UDim2.fromOffset(82, 104),
    BackgroundColor3 = THEME.card,
    Visible = true,
    ZIndex = 10,
})
addCorner(profileCard, 10)
addStroke(profileCard, Color3.fromRGB(255, 232, 192), 1.5, 0.14)
addGradient(profileCard, Color3.fromRGB(40, 48, 62), Color3.fromRGB(18, 28, 43), 90)
local profileImage = make("ImageLabel", {
    AnchorPoint = Vector2.new(0.5, 0),
    Position = UDim2.new(0.5, 0, 0, 7),
    Size = UDim2.fromOffset(44, 44),
    BackgroundColor3 = THEME.window,
    Image = "",
    ZIndex = 11,
}, profileCard)
addCorner(profileImage, 100)
local profileDisplay = label(profileCard, player.DisplayName or player.Name, {
    Position = UDim2.fromOffset(3, 54),
    Size = UDim2.new(1, -6, 0, 17),
    FontFace = FONT.bold,
    TextSize = 10,
    TextColor3 = THEME.text,
    TextXAlignment = Enum.TextXAlignment.Center,
    TextTruncate = Enum.TextTruncate.AtEnd,
    ZIndex = 11,
})
local profileUsername = label(profileCard, "@" .. player.Name, {
    Position = UDim2.fromOffset(3, 72),
    Size = UDim2.new(1, -6, 0, 15),
    TextSize = 9,
    TextXAlignment = Enum.TextXAlignment.Center,
    TextTruncate = Enum.TextTruncate.AtEnd,
    TextColor3 = THEME.muted,
    ZIndex = 11,
})
task.spawn(function()
    local ok, imageUrl = pcall(function()
        return Players:GetUserThumbnailAsync(player.UserId, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size100x100)
    end)
    if ok and profileImage and profileImage.Parent then profileImage.Image = imageUrl end
end)
local profileHoliday = label(profileCard, "🎅", {
    Position = UDim2.new(1, -20, 0, -9),
    Size = UDim2.fromOffset(23, 23),
    TextSize = 16,
    TextXAlignment = Enum.TextXAlignment.Center,
    ZIndex = 12,
})

local function applyAccent(color)
	if typeof(color) ~= "Color3" then return end
	local oldAccent = THEME.accent
	local oldDark = THEME.accentDark
	local oldHex = oldAccent:ToHex():lower()
	local newHex = color:ToHex():lower()
	local newDark = darkenAccent(color)

	THEME.accent = color
	THEME.accentDark = newDark
	UI.accent = color
	CFG.uiAccentColor = color
	if UI.updateThemeHex then pcall(UI.updateThemeHex, color) end

	local roots = { screenGui }
	if UI.overlay then roots[#roots + 1] = UI.overlay end
	if UI.gui then roots[#roots + 1] = UI.gui end
	if UI.toasts then roots[#roots + 1] = UI.toasts end
	for _, root in ipairs(roots) do
		for _, obj in ipairs(root:GetDescendants()) do
			if obj:IsA("GuiObject") then
				for _, property in ipairs({ "BackgroundColor3", "TextColor3", "ImageColor3" }) do
					local ok, current = pcall(function() return obj[property] end)
					if ok and current == oldAccent then
						pcall(function() obj[property] = color end)
					elseif ok and current == oldDark then
						pcall(function() obj[property] = newDark end)
					end
				end
			elseif obj:IsA("UIStroke") then
				if obj.Color == oldAccent then obj.Color = color
				elseif obj.Color == oldDark then obj.Color = newDark end
			elseif obj:IsA("UIGradient") then
				local points, changed = {}, false
				for _, point in ipairs(obj.Color.Keypoints) do
					local pointColor = point.Value
					if pointColor == oldAccent then pointColor, changed = color, true
					elseif pointColor == oldDark then pointColor, changed = newDark, true end
					points[#points + 1] = ColorSequenceKeypoint.new(point.Time, pointColor)
				end
				if changed then obj.Color = ColorSequence.new(points) end
			end

			if obj:IsA("TextLabel") or obj:IsA("TextButton") then
				local currentText = obj.Text
				if oldHex ~= newHex and string.find(string.lower(currentText), oldHex, 1, true) then
					obj.Text = currentText:gsub(oldHex, newHex):gsub(oldHex:upper(), newHex:upper())
				end
			end
		end
	end

	for i = #accentGradients, 1, -1 do
		local gradient = accentGradients[i]
		if gradient and gradient.Parent then
			gradient.Color = ColorSequence.new(newDark, color)
		else
			table.remove(accentGradients, i)
		end
	end
end

-- RGB de cor única: atualiza somente objetos de destaque já identificados.
-- Não percorre a árvore inteira da interface a cada frame e não reescreve HEX.
local function captureAccentTargets()
    local targets, seen = {}, {}
    local oldAccent, oldDark = THEME.accent, THEME.accentDark
    local roots = { screenGui }
    if UI.overlay then roots[#roots + 1] = UI.overlay end
    if UI.gui then roots[#roots + 1] = UI.gui end
    if UI.toasts then roots[#roots + 1] = UI.toasts end

    local function add(obj, property, isDark)
        if not seen[obj] then seen[obj] = {} end
        if seen[obj][property] then return end
        seen[obj][property] = true
        targets[#targets + 1] = { object = obj, property = property, dark = isDark }
    end

    for _, root in ipairs(roots) do
        for _, obj in ipairs(root:GetDescendants()) do
            if obj:IsA("GuiObject") then
                for _, property in ipairs({ "BackgroundColor3", "TextColor3", "ImageColor3" }) do
                    local ok, current = pcall(function() return obj[property] end)
                    if ok and current == oldAccent then add(obj, property, false)
                    elseif ok and current == oldDark then add(obj, property, true) end
                end
            elseif obj:IsA("UIStroke") then
                if obj.Color == oldAccent then add(obj, "Color", false)
                elseif obj.Color == oldDark then add(obj, "Color", true) end
            end
        end
    end
    return targets
end

setRGBTheme = function(enabled)
    enabled = enabled and true or false
    if enabled == RGBTheme.enabled then return true end

    if enabled then
        RGBTheme.baseColor = CFG.uiAccentColor or THEME.accent
        RGBTheme.targets = captureAccentTargets()
        RGBTheme.accumulator = 0
        RGBTheme.enabled = true
        if UI.updateThemeHex then UI.updateThemeHex("RGB") end
        RGBTheme.connection = RunService.Heartbeat:Connect(function(dt)
            if not alive or not RGBTheme.enabled then return end
            RGBTheme.accumulator = RGBTheme.accumulator + dt
            if RGBTheme.accumulator < 0.05 then return end
            RGBTheme.accumulator = 0

            local hue = (os.clock() * 0.14) % 1
            local color = Color3.fromHSV(hue, 0.92, 1)
            local dark = darkenAccent(color)
            THEME.accent, THEME.accentDark = color, dark
            UI.accent = color
            CFG.uiAccentColor = color

            for i = #RGBTheme.targets, 1, -1 do
                local target = RGBTheme.targets[i]
                local obj = target.object
                if obj and obj.Parent then
                    pcall(function()
                        obj[target.property] = target.dark and dark or color
                    end)
                else
                    table.remove(RGBTheme.targets, i)
                end
            end
            for i = #accentGradients, 1, -1 do
                local gradient = accentGradients[i]
                if gradient and gradient.Parent then
                    gradient.Color = ColorSequence.new(dark, color)
                else
                    table.remove(accentGradients, i)
                end
            end
        end)
        return true
    end

    RGBTheme.enabled = false
    if RGBTheme.connection then
        RGBTheme.connection:Disconnect()
        RGBTheme.connection = nil
    end
    RGBTheme.targets = {}
    local restoreColor = RGBTheme.baseColor or DEFAULTS.uiAccentColor
    applyAccent(restoreColor)
    RGBTheme.baseColor = restoreColor
    return true
end

UI.applyPanelAccent = applyAccent

local function unload()
	if not alive then return end
	alive = false
    RGBTheme.enabled = false
    if RGBTheme.connection then
        pcall(function() RGBTheme.connection:Disconnect() end)
        RGBTheme.connection = nil
    end
	for i = #connections, 1, -1 do
		local c = connections[i]
		if c and c.Connected then
			c:Disconnect()
		end
		connections[i] = nil
	end
	if screenGui and screenGui.Parent then
		screenGui:Destroy()
	end
    for _, effect in ipairs({ interfaceBlur, interfaceBloom, interfaceColor }) do
        if effect and effect.Parent then pcall(function() effect:Destroy() end) end
    end
	unloadMods()
end

Janitor.add(unload)

track(screenGui.Destroying:Connect(unload))

-- Arrasto seguro (lógica do Gemini mantida)
local function makeDraggable(handle, target, onTap)
	handle.Active = true
	local dragging = false
	local moved = false
	local activeInput = nil
	local startPos = nil
	local startFramePos = nil

	track(handle.InputBegan:Connect(function(input)
		if not alive then return end
		if input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch then
			dragging = true
			moved = false
			activeInput = input
			startPos = input.Position
			startFramePos = target.Position
		end
	end))

	track(UserInputService.InputChanged:Connect(function(input)
		if not alive or not dragging then return end
		if input == activeInput
			or (input.UserInputType == Enum.UserInputType.MouseMovement
				and activeInput.UserInputType == Enum.UserInputType.MouseButton1) then
			local delta = input.Position - startPos
			if delta.Magnitude > 8 then
				moved = true
			end
			target.Position = UDim2.new(
				startFramePos.X.Scale,
				startFramePos.X.Offset + delta.X,
				startFramePos.Y.Scale,
				startFramePos.Y.Offset + delta.Y
			)
		end
	end))

	track(UserInputService.InputEnded:Connect(function(input)
		if not alive or not dragging then return end
		if input == activeInput then
			dragging = false
			activeInput = nil
			if not moved and onTap then
				onTap()
			end
		end
	end))
end

-- =====================
-- TOQUE (um só InputEnded solta botões e sliders)
-- =====================
local releases = {}
local sliding = nil

local function isPress(input)
	return input.UserInputType == Enum.UserInputType.MouseButton1
		or input.UserInputType == Enum.UserInputType.Touch
end

local function onHold(obj, down, up)
	track(obj.InputBegan:Connect(function(input)
		if alive and isPress(input) then
			releases[input] = releases[input] or {}
			table.insert(releases[input], up)
			down(input)
		end
	end))
end

track(UserInputService.InputEnded:Connect(function(input)
	local list = releases[input]
	if list then
		releases[input] = nil
		if alive then
			for _, up in ipairs(list) do up() end
		end
	end
end))

track(UserInputService.InputChanged:Connect(function(input)
	if not alive or not sliding then return end
	if input == sliding.input
		or (input.UserInputType == Enum.UserInputType.MouseMovement
			and sliding.input.UserInputType == Enum.UserInputType.MouseButton1) then
		sliding.move(input.Position.X)
	end
end))

local function pressColor(obj, normal, pressed)
	onHold(obj, function()
		tween(obj, 0.08, { BackgroundColor3 = pressed })
	end, function()
		tween(obj, 0.2, { BackgroundColor3 = normal })
	end)
end

local function pressScale(obj)
	local scale = make("UIScale", {}, obj)
	onHold(obj, function()
		tween(scale, 0.08, { Scale = 0.92 })
	end, function()
		tween(scale, 0.22, { Scale = 1 }, Enum.EasingStyle.Back)
	end)
end

-- =====================
-- JANELA E ÍCONES (desenhados, sem assets)
-- =====================
local function makeWindow(name, width, height)
	local root = frame(screenGui, {
		Name = name,
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(width, height),
	})
	for i, alpha in ipairs({ 0.72, 0.86 }) do
		local shadow = frame(root, {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(0.5, 0, 0.5, 3),
			Size = UDim2.new(1, i * 10, 1, i * 10),
			BackgroundColor3 = Color3.new(0, 0, 0),
			BackgroundTransparency = alpha,
		})
		addCorner(shadow, 14 + i * 5)
	end
	local body = frame(root, {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = WHITE,
		Active = true,
		ZIndex = 2,
	})
	addCorner(body, 14)
	addGradient(body, THEME.window, THEME.sidebar, 90)
	-- Contorno discreto escuro; sem borda branca/dourada animada.
	addStroke(body, THEME.stroke, 1, 0.25)
	return root, body, make("UIScale", {}, root)
end

-- kind: "grid", "eye", "box" ou "gear"
local function makeIcon(kind, parent, props)
	local box = frame(parent, with({
		Size = UDim2.fromOffset(22, 22),
		BackgroundTransparency = 1,
	}, props))
	local fills, lines = {}, {}

	local function shape(x, y, w, h, radius, outline)
		local f = frame(box, {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(x / 22, y / 22),
			Size = UDim2.fromOffset(w, h),
			BackgroundColor3 = THEME.muted,
			BackgroundTransparency = outline and 1 or 0,
		})
		addCorner(f, radius)
		if outline then
			table.insert(lines, addStroke(f, THEME.muted, 1.6, 0))
		else
			table.insert(fills, f)
		end
	end

	if kind == "grid" then
		for _, x in ipairs({ 6, 16 }) do
			for _, y in ipairs({ 6, 16 }) do
				shape(x, y, 6, 6, 2, true)
			end
		end
	elseif kind == "eye" then
		shape(11, 11, 18, 12, 6, true)
		shape(11, 11, 6, 6, 3, false)
	elseif kind == "box" then
		shape(11, 11, 14, 16, 3, true)
		shape(11, 9, 14, 2, 0, false)
		shape(11, 6, 2, 5, 0, false)
	elseif kind == "info" then
		shape(11, 11, 18, 18, 9, true)
		shape(11, 6, 2.5, 2.5, 1.2, false)
		shape(11, 13, 2.5, 7, 1.2, false)
	else
		shape(11, 11, 10, 10, 5, true)
		for i = 0, 7 do
			local a = math.rad(i * 45)
			shape(11 + math.cos(a) * 8, 11 + math.sin(a) * 8, 3, 3, 1, false)
		end
	end

	local function paint(color)
		for _, f in ipairs(fills) do f.BackgroundColor3 = color end
		for _, s in ipairs(lines) do s.Color = color end
	end
	return box, paint
end

-- =====================
-- COMPONENTES
-- =====================
local closeDropdown = nil

local function addToggle(page, text, default, callback)
	local state = default == true
	local row = button(page, {
		Size = UDim2.new(1, 0, 0, 50),
		BackgroundTransparency = 1,
		LayoutOrder = #page:GetChildren(),
	})
	addCorner(row, 6)

	local switch = frame(row, {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 2, 0.5, 0),
		Size = UDim2.fromOffset(46, 26),
		BackgroundColor3 = THEME.card,
	})
	addCorner(switch, 13)
	addStroke(switch, THEME.stroke, 1, 0.2)

	local onFill = frame(switch, {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = WHITE,
		BackgroundTransparency = state and 0 or 1,
	})
	addCorner(onFill, 13)
	addAccentGradient(onFill, 0)

	local knob = frame(switch, {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, state and 23 or 3, 0.5, 0),
		Size = UDim2.fromOffset(20, 20),
		BackgroundColor3 = state and WHITE or THEME.muted,
		ZIndex = 2,
	})
	addCorner(knob, 10)

	label(row, text, {
		Position = UDim2.fromOffset(60, 0),
		Size = UDim2.new(1, -62, 1, 0),
	})

	onHold(row, function()
		tween(row, 0.08, { BackgroundTransparency = 0.4 })
	end, function()
		tween(row, 0.25, { BackgroundTransparency = 1 })
	end)

	track(row.Activated:Connect(function()
		state = not state
		tween(knob, 0.22, {
			Position = UDim2.new(0, state and 23 or 3, 0.5, 0),
			BackgroundColor3 = state and WHITE or THEME.muted,
		}, Enum.EasingStyle.Back)
		tween(onFill, 0.16, { BackgroundTransparency = state and 0 or 1 })
		if callback then callback(state) end
	end))
end

local function addDropdown(page, text, options, default, callback)
	local ITEM, CLOSED = 48, 70
	local selected = default or options[1]
	local open = false

	local holder = frame(page, {
		Size = UDim2.new(1, 0, 0, CLOSED),
		BackgroundTransparency = 1,
		ClipsDescendants = true,
		LayoutOrder = #page:GetChildren(),
	})
	label(holder, text, { Position = UDim2.fromOffset(2, 0), Size = UDim2.new(1, -2, 0, 16) })

	local box = button(holder, { Position = UDim2.fromOffset(1, 19), Size = UDim2.new(1, -2, 0, 48) })
	addCorner(box, 6)
	addStroke(box, THEME.stroke, 1, 0.5)
	pressColor(box, THEME.card, THEME.cardHover)

	local current = label(box, selected, {
		Position = UDim2.fromOffset(12, 0),
		Size = UDim2.new(1, -44, 1, 0),
	})

	local function dotPos(i, up)
		return UDim2.new(1, -20 + i, 0.5, (up and -1 or 1) * (2 - math.abs(i)))
	end
	local dots = {}
	for i = -4, 4 do
		dots[i] = frame(box, {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = dotPos(i, false),
			Size = UDim2.fromOffset(2, 2),
			BackgroundColor3 = THEME.muted,
		})
	end

	local list = frame(holder, {
		Position = UDim2.fromOffset(1, CLOSED + 3),
		Size = UDim2.new(1, -2, 0, #options * ITEM),
		BackgroundColor3 = THEME.card,
	})
	addCorner(list, 6)

	local setOpen
	local function close() setOpen(false) end

	function setOpen(value)
		if open == value then return end
		open = value
		if value then
			if closeDropdown then closeDropdown() end
			closeDropdown = close
		elseif closeDropdown == close then
			closeDropdown = nil
		end
		local height = value and CLOSED + 4 + #options * ITEM or CLOSED
		tween(holder, 0.22, { Size = UDim2.new(1, 0, 0, height) }, Enum.EasingStyle.Quint)
		for i, dot in pairs(dots) do
			tween(dot, 0.18, { Position = dotPos(i, value) })
		end
	end

	local items = {}
	for i, option in ipairs(options) do
		local item = button(list, {
			Position = UDim2.fromOffset(0, (i - 1) * ITEM),
			Size = UDim2.new(1, 0, 0, ITEM),
			BackgroundColor3 = THEME.cardHover,
			BackgroundTransparency = 1,
		})
		addCorner(item, 6)
		local itemText = label(item, option, {
			Position = UDim2.fromOffset(12, 0),
			Size = UDim2.new(1, -16, 1, 0),
			TextColor3 = option == selected and THEME.accent or THEME.muted,
		})
		items[option] = itemText

		onHold(item, function()
			tween(item, 0.08, { BackgroundTransparency = 0 })
		end, function()
			tween(item, 0.2, { BackgroundTransparency = 1 })
		end)

		track(item.Activated:Connect(function()
			if items[selected] then items[selected].TextColor3 = THEME.muted end
			selected = option
			itemText.TextColor3 = THEME.accent
			current.Text = option
			setOpen(false)
			if callback then callback(option) end
		end))
	end

	track(box.Activated:Connect(function()
		setOpen(not open)
	end))
end

local function addSlider(page, text, minVal, maxVal, default, step, suffix, callback)
	local RADIUS = 9
	local decimals = #(tostring(step):match("%.(%d+)") or "")
	local value = math.clamp(default, minVal, maxVal)

	local row = frame(page, {
		Size = UDim2.new(1, 0, 0, 64),
		BackgroundTransparency = 1,
		LayoutOrder = #page:GetChildren(),
	})
	local title = label(row, "", {
		Position = UDim2.fromOffset(2, 0),
		Size = UDim2.new(1, -2, 0, 18),
		RichText = true,
	})
	local bar = button(row, {
		Position = UDim2.fromOffset(0, 22),
		Size = UDim2.new(1, 0, 0, 40),
		BackgroundTransparency = 1,
	})
	local rail = frame(bar, {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.fromScale(0, 0.5),
		Size = UDim2.new(1, 0, 0, 4),
		BackgroundColor3 = THEME.card,
	})
	addCorner(rail, 2)
	local fill = frame(rail, { BackgroundColor3 = WHITE })
	addCorner(fill, 2)
	addAccentGradient(fill, 0)

	local knob = frame(bar, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(8, 8),
		BackgroundColor3 = THEME.window,
		ZIndex = 2,
	})
	addCorner(knob, 8)
	addStroke(knob, THEME.accent, 5, 0)
	local knobScale = make("UIScale", {}, knob)

	local function render(instant)
		local rel = (value - minVal) / (maxVal - minVal)
		local offset = math.floor(RADIUS - 2 * RADIUS * rel + 0.5)
		local fillSize = UDim2.new(rel, offset, 1, 0)
		local knobPos = UDim2.new(rel, offset, 0.5, 0)
		if instant then
			fill.Size, knob.Position = fillSize, knobPos
		else
			tween(fill, 0.08, { Size = fillSize })
			tween(knob, 0.08, { Position = knobPos })
		end
		title.Text = string.format(
			'%s  <font color="#%s">%.' .. decimals .. 'f%s</font>',
			text, THEME.accent:ToHex(), value, suffix
		)
	end

	local function move(x)
		local width = math.max(bar.AbsoluteSize.X - 2 * RADIUS, 1)
		local rel = math.clamp((x - bar.AbsolutePosition.X - RADIUS) / width, 0, 1)
		local steps = math.floor(rel * (maxVal - minVal) / step + 0.5)
		local newValue = math.clamp(minVal + steps * step, minVal, maxVal)
		if newValue ~= value then
			value = newValue
			render(false)
			if callback then callback(value) end
		end
	end

	onHold(bar, function(input)
		page.ScrollingEnabled = false
		sliding = { input = input, move = move }
		tween(knobScale, 0.1, { Scale = 1.3 })
		move(input.Position.X)
	end, function()
		page.ScrollingEnabled = true
		if sliding and sliding.move == move then sliding = nil end
		tween(knobScale, 0.18, { Scale = 1 })
	end)

	render(true)
end

local function addButton(page, text, color, callback)
	local b = button(page, {
		Size = UDim2.new(1, 0, 0, 50),
		Text = text,
		TextColor3 = color,
		TextSize = 17,
		FontFace = FONT.bold,
		LayoutOrder = #page:GetChildren(),
	})
	addCorner(b, 6)
	addStroke(b, color, 1, 0.55)
    pressColor(b, THEME.card, THEME.cardHover)
    track(b.Activated:Connect(callback))
    return b
end

-- =====================
-- 1. TELA DE KEY
-- =====================
local keyFrame, keyBody, keyScale = makeWindow("KeyFrame", 320, 216)
keyFrame.ZIndex = 3

local keyHeader = frame(keyBody, { Size = UDim2.new(1, 0, 0, 60), BackgroundTransparency = 1 })
label(keyHeader, "SOUSA MODS", {
	Position = UDim2.fromOffset(18, 12),
	Size = UDim2.new(1, -70, 0, 22),
	FontFace = FONT.bold,
	TextSize = 20,
	TextColor3 = THEME.accent,
})
label(keyHeader, "Insira sua key para continuar", {
	Position = UDim2.fromOffset(18, 36),
	Size = UDim2.new(1, -70, 0, 16),
	TextSize = 14,
	TextColor3 = THEME.muted,
})

local keyCloseBtn = button(keyHeader, {
	Position = UDim2.new(1, -48, 0, 11),
	Size = UDim2.fromOffset(38, 38),
	Text = "×",
	TextSize = 24,
	TextColor3 = THEME.muted,
})
addCorner(keyCloseBtn, 8)
pressColor(keyCloseBtn, THEME.card, THEME.cardHover)
track(keyCloseBtn.Activated:Connect(unload))
makeDraggable(keyHeader, keyFrame)

local inputWrap = frame(keyBody, {
	Position = UDim2.fromOffset(18, 66),
	Size = UDim2.new(1, -36, 0, 46),
	BackgroundColor3 = THEME.card,
})
addCorner(inputWrap, 8)
local inputStroke = addStroke(inputWrap, THEME.stroke, 1, 0.2)

local keyBox = make("TextBox", {
	Position = UDim2.fromOffset(12, 0),
	Size = UDim2.new(1, -24, 1, 0),
	BackgroundTransparency = 1,
	BorderSizePixel = 0,
	ClipsDescendants = true,
	ClearTextOnFocus = false,
	Text = "",
	PlaceholderText = "Cole sua key aqui...",
	PlaceholderColor3 = THEME.muted,
	TextColor3 = THEME.text,
	FontFace = FONT.regular,
	TextSize = 15,
	TextXAlignment = Enum.TextXAlignment.Left,
}, inputWrap)

track(keyBox.Focused:Connect(function()
	tween(inputStroke, 0.15, { Color = THEME.accent, Transparency = 0 })
end))
track(keyBox.FocusLost:Connect(function()
	tween(inputStroke, 0.15, { Color = THEME.stroke, Transparency = 0.2 })
end))

local statusLabel = label(keyBody, "Aguardando...", {
	Position = UDim2.fromOffset(18, 118),
	Size = UDim2.new(1, -36, 0, 18),
	TextSize = 13,
	TextColor3 = THEME.muted,
})

local validateBtn = button(keyBody, {
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.new(0.5, 0, 1, -39),
	Size = UDim2.new(1, -36, 0, 46),
	BackgroundColor3 = WHITE,
})
addCorner(validateBtn, 8)
addAccentGradient(validateBtn, 0)
label(validateBtn, "Validar", {
	Size = UDim2.fromScale(1, 1),
	FontFace = FONT.bold,
	TextSize = 17,
	TextColor3 = WHITE,
	TextXAlignment = Enum.TextXAlignment.Center,
})
pressScale(validateBtn)

-- =====================
-- 2. BOLHA FLUTUANTE
-- =====================
local bubble = button(screenGui, {
	Name = "Bubble",
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.new(0, 44, 0.5, 0),
	Size = UDim2.fromOffset(56, 56),
	BackgroundColor3 = THEME.window,
	Text = "SM",
	TextColor3 = THEME.text,
	TextSize = 20,
	FontFace = FONT.bold,
	Visible = false,
	ZIndex = 5,
})
addCorner(bubble, 100)
addAccentGradient(addStroke(bubble, WHITE, 2.5, 0), 45)

local glow = frame(bubble, {
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.5),
	Size = UDim2.new(1, 8, 1, 8),
	BackgroundTransparency = 1,
})
addCorner(glow, 100)
addStroke(glow, THEME.accentDark, 4, 0.72)
pressScale(bubble)

-- =====================
-- 3. PAINEL PRINCIPAL
-- =====================
local mainBody, mainScale
mainFrame, mainBody, mainScale = makeWindow("MainFrame", LAYOUT.width, LAYOUT.height)
mainFrame.ZIndex = 2
mainFrame.Visible = false

local SIDE = LAYOUT.sidebar
local sidebar = frame(mainBody, { Size = UDim2.new(0, SIDE, 1, 0), BackgroundColor3 = THEME.sidebar })
addCorner(sidebar, 14)
profileCard.Parent = sidebar
profileCard.Position = UDim2.fromOffset(6, 7)
profileCard.Size = UDim2.new(1, -12, 0, 96)
profileCard.Visible = true
frame(sidebar, {
	Position = UDim2.new(1, -14, 0, 0),
	Size = UDim2.new(0, 14, 1, 0),
	BackgroundColor3 = THEME.sidebar,
})
frame(mainBody, {
	Position = UDim2.fromOffset(SIDE, 0),
	Size = UDim2.new(0, 1, 1, 0),
	BackgroundColor3 = THEME.stroke,
	BackgroundTransparency = 0.55,
})

local tabList = make("ScrollingFrame", {
    Position = UDim2.fromOffset(0, 112),
	Size = UDim2.new(1, 0, 1, -148),
	BackgroundTransparency = 1,
	BorderSizePixel = 0,
	ScrollBarThickness = 0,
	ScrollingDirection = Enum.ScrollingDirection.Y,
	CanvasSize = UDim2.fromOffset(0, 0),
	ZIndex = 2,
}, sidebar)

local indicator = frame(tabList, {
	AnchorPoint = Vector2.new(1, 0),
	Position = UDim2.new(1, 0, 0, 17),
	Size = UDim2.fromOffset(3, 46),
	BackgroundColor3 = THEME.accent,
	ZIndex = 3,
})
addCorner(indicator, 2)

local brand = label(sidebar, "🎄 SOUSA\nMODS ❄", {
	AnchorPoint = Vector2.new(0.5, 1),
	Position = UDim2.new(0.5, 0, 1, -10),
	Size = UDim2.new(1, 0, 0, 28),
	FontFace = FONT.bold,
	TextSize = 12,
	TextColor3 = THEME.muted,
	TextXAlignment = Enum.TextXAlignment.Center,
	ZIndex = 2,
})

-- Pequenos detalhes de inverno/natal, sem interferir nos controles.
label(mainBody, "❄", {
    Position = UDim2.fromOffset(7, 5), Size = UDim2.fromOffset(18, 18),
    TextSize = 15, TextColor3 = Color3.fromRGB(120, 205, 255),
    TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 4,
})
label(mainFrame, "❄  ✦  🎄", {
    AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -8, 0, -12),
    Size = UDim2.fromOffset(78, 16), TextSize = 12,
    TextColor3 = Color3.fromRGB(245, 205, 95),
    TextXAlignment = Enum.TextXAlignment.Right, ZIndex = 4,
})

local header = frame(mainBody, {
	Position = UDim2.fromOffset(SIDE + 11, 26),
	Size = UDim2.new(1, -(SIDE + 21), 0, 46),
	BackgroundTransparency = 1,
})
local headerCard = frame(header, { Size = UDim2.new(1, -84, 1, 0), BackgroundColor3 = THEME.bg })
addCorner(headerCard, 8)
addStroke(headerCard, THEME.stroke, 1, 0.45)
local headerTitle = label(headerCard, "", {
	Position = UDim2.fromOffset(40, 0),
	Size = UDim2.new(0, 78, 1, 0),
	FontFace = FONT.bold,
	TextSize = 16,
	TextColor3 = THEME.accent,
})
local headerDivider = frame(headerCard, {
	Position = UDim2.fromOffset(121, 13),
	Size = UDim2.fromOffset(1, 20),
	BackgroundColor3 = THEME.stroke,
})
local headerDesc = label(headerCard, "", {
	Position = UDim2.fromOffset(130, 0),
	Size = UDim2.new(1, -136, 1, 0),
	TextSize = 13,
	TextWrapped = true,
})
makeDraggable(headerCard, mainFrame)

local function windowButton(text, x, color)
	local b = button(header, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(1, x, 0.5, 0),
		Size = UDim2.fromOffset(38, 38),
		Text = text,
		TextSize = 24,
		TextColor3 = color,
	})
	addCorner(b, 8)
	pressColor(b, THEME.card, THEME.cardHover)
	pressScale(b)
	return b
end
local minBtn = windowButton("−", -61, THEME.muted)
local unloadBtn = windowButton("×", -19, THEME.accent)

-- Aviso fixado: fica sempre visível enquanto o conteúdo das abas rola.
local patchNotice = frame(mainBody, {
    Name = "PinnedV118PatchNotice",
    Position = UDim2.fromOffset(SIDE + 11, 76),
    Size = UDim2.new(1, -(SIDE + 22), 0, 32),
    BackgroundColor3 = Color3.fromRGB(78, 28, 25),
    ZIndex = 8,
})
addCorner(patchNotice, 7)
addStroke(patchNotice, Color3.fromRGB(235, 190, 112), 1, 0.25)
addGradient(patchNotice, Color3.fromRGB(84, 26, 25), Color3.fromRGB(25, 61, 43), 0)
label(patchNotice, "📌  v1.18.7 PATCH  •  ASSETS 3D  •  TP TOOL  •  RGB LEVE  •  FPS MÁXIMO  •  SKIN FIX  •  PROX LOCAL  •  NATAL", {
    Position = UDim2.fromOffset(10, 0),
    Size = UDim2.new(1, -20, 1, 0),
    TextSize = 11,
    FontFace = FONT.bold,
    TextColor3 = Color3.fromRGB(255, 238, 205),
    TextXAlignment = Enum.TextXAlignment.Center,
    TextTruncate = Enum.TextTruncate.AtEnd,
    ZIndex = 9,
})

-- Cordão natalino com lâmpadas animadas no topo da janela.
local christmasTop = frame(mainBody, {
    Name = "ChristmasGarland",
    Position = UDim2.fromOffset(0, 0),
    Size = UDim2.new(1, 0, 0, 22),
    BackgroundTransparency = 1,
    ZIndex = 20,
})
local garlandGreen = Color3.fromRGB(32, 105, 64)
local garlandCord = frame(christmasTop, {
    Position = UDim2.new(0, 34, 0, 10),
    Size = UDim2.new(1, -68, 0, 2),
    BackgroundColor3 = garlandGreen,
    ZIndex = 20,
})
addCorner(garlandCord, 1)
for i = 1, 15 do
    local t = (i - 1) / 14
    local y = 10 + math.sin(t * math.pi * 2) * 3
    local strand = frame(christmasTop, {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.06 + t * 0.88, 0, 0, y),
        Size = UDim2.fromOffset(20, 3),
        Rotation = (i % 2 == 0) and 10 or -10,
        BackgroundColor3 = garlandGreen,
        ZIndex = 20,
    })
    addCorner(strand, 2)
end
local christmasLights = {}
local lightColors = {
    Color3.fromRGB(255, 71, 71), Color3.fromRGB(255, 207, 92),
    Color3.fromRGB(94, 225, 139), Color3.fromRGB(115, 190, 255),
}
for i = 1, 13 do
    local t = (i - 1) / 12
    local y = 12 + math.sin(t * math.pi * 2) * 3
    local bulb = frame(christmasTop, {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.08 + t * 0.84, 0, 0, y + 4),
        Size = UDim2.fromOffset(7, 7),
        BackgroundColor3 = lightColors[((i - 1) % #lightColors) + 1],
        ZIndex = 22,
    })
    addCorner(bulb, 100)
    addStroke(bulb, Color3.fromRGB(255, 245, 210), 1, 0.25)
    christmasLights[#christmasLights + 1] = bulb
end
label(christmasTop, "🎀", {
    Position = UDim2.fromOffset(7, -3), Size = UDim2.fromOffset(34, 26),
    TextSize = 22, TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 24,
})
label(christmasTop, "🎀", {
    Position = UDim2.new(0.38, -15, 0, -3), Size = UDim2.fromOffset(30, 24),
    TextSize = 19, TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 24,
})
label(christmasTop, "🔔", {
    Position = UDim2.new(0.56, -13, 0, -3), Size = UDim2.fromOffset(26, 25),
    TextSize = 17, TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 24,
})
label(christmasTop, "🎀", {
    Position = UDim2.new(0.78, -12, 0, -3), Size = UDim2.fromOffset(28, 24),
    TextSize = 18, TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 24,
})
label(christmasTop, "🍬", {
    Position = UDim2.new(1, -73, 0, -1), Size = UDim2.fromOffset(28, 24),
    TextSize = 17, TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 24,
})
label(christmasTop, "🎄", {
    Position = UDim2.new(1, -40, 0, -1), Size = UDim2.fromOffset(32, 24),
    TextSize = 18, TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 24,
})
-- Gorro de Papai Noel desenhado sobre o cordão: copa vermelha, faixa e pompom.
local santaHat = frame(christmasTop, {
    Position = UDim2.fromOffset(44, -5), Size = UDim2.fromOffset(25, 18),
    Rotation = -22, BackgroundColor3 = Color3.fromRGB(205, 38, 45), ZIndex = 26,
})
addCorner(santaHat, 6)
addGradient(santaHat, Color3.fromRGB(255, 76, 77), Color3.fromRGB(150, 15, 27), 90)
local santaBand = frame(christmasTop, {
    Position = UDim2.fromOffset(41, 8), Size = UDim2.fromOffset(29, 6),
    Rotation = -10, BackgroundColor3 = Color3.fromRGB(255, 250, 238), ZIndex = 27,
})
addCorner(santaBand, 5)
local santaPom = frame(christmasTop, {
    Position = UDim2.fromOffset(64, -7), Size = UDim2.fromOffset(9, 9),
    BackgroundColor3 = Color3.fromRGB(255, 255, 249), ZIndex = 28,
})
addCorner(santaPom, 100)
addStroke(santaPom, Color3.fromRGB(220, 229, 240), 1, 0.25)

do
-- Decoração de inverno: usa os IDs Image como primários e os IDs Decal
-- correspondentes como alternativa. Não cria painéis brancos quando um asset falha.
local SNOW_TOP = 128
local snowH = (LAYOUT and LAYOUT.height or 620)
local SNOW_ASSET = {
    left = {
        image = "rbxassetid://73904928591422", -- imageneve_monte_esquerda (Imagem)
        decal = "rbxassetid://122584938953338", -- imageneve_monte_esquerda (Adesivo)
    },
    right = {
        image = "rbxassetid://100300455829729", -- imageneve_monte_direita (Imagem)
        decal = "rbxassetid://120501610739973", -- imageneve_monte_direita (Adesivo)
    },
    soft = {
        image = "rbxassetid://100917954302801", -- imageneve_floco_macio (Imagem)
        decal = "rbxassetid://115706041812230", -- imageneve_floco_macio (Adesivo)
    },
    crystal = {
        image = "rbxassetid://82680769106853", -- imageneve_cristal (Imagem)
        decal = "rbxassetid://70649323934075", -- imageneve_cristal (Adesivo)
    },
}

local function panelHeight()
    local h = 0
    pcall(function() h = mainBody.AbsoluteSize.Y end)
    if type(h) ~= "number" or h < SNOW_TOP + 20 then
        h = (LAYOUT and LAYOUT.height) or 620
    end
    return h
end

local function imageLoaded(imageObject)
    local loaded = false
    pcall(function() loaded = imageObject.IsLoaded end)
    return loaded == true
end

local function bindRobloxImage(imageObject, assetPair, glyphFallback)
    task.spawn(function()
        local candidates = { assetPair.image, assetPair.decal }
        for _, assetId in ipairs(candidates) do
            if not alive or not imageObject.Parent then return end
            imageObject.Image = assetId
            for _ = 1, 40 do
                if not alive or not imageObject.Parent then return end
                if imageLoaded(imageObject) then
                    if glyphFallback and glyphFallback.Parent then
                        glyphFallback.Visible = false
                    end
                    return
                end
                task.wait(0.2)
            end
        end

        -- Sem imagem disponível: não desenha retângulo de fallback.
        imageObject.ImageTransparency = 1
        if glyphFallback and glyphFallback.Parent then
            glyphFallback.Visible = true
        else
            imageObject.Visible = false
        end
        warn("[" .. BRAND .. "] não foi possível carregar os IDs de imagem: "
            .. tostring(assetPair.image) .. " / " .. tostring(assetPair.decal))
    end)
end

-- Montanhas nas duas laterais inferiores do painel, sem caixas ou contornos extras.
local leftSnowImg = make("ImageLabel", {
    Name = "SnowLeftMountain",
    AnchorPoint = Vector2.new(0, 1),
    Position = UDim2.new(0, SIDE + 1, 1, -4),
    Size = UDim2.fromOffset(118, 150),
    BackgroundTransparency = 1,
    BorderSizePixel = 0,
    ScaleType = Enum.ScaleType.Fit,
    Image = SNOW_ASSET.left.image,
    ImageTransparency = 0,
    ImageColor3 = Color3.new(1, 1, 1),
    ZIndex = 2,
}, mainBody)

local rightSnowImg = make("ImageLabel", {
    Name = "SnowRightMountain",
    AnchorPoint = Vector2.new(1, 1),
    Position = UDim2.new(1, -2, 1, -4),
    Size = UDim2.fromOffset(118, 150),
    BackgroundTransparency = 1,
    BorderSizePixel = 0,
    ScaleType = Enum.ScaleType.Fit,
    Image = SNOW_ASSET.right.image,
    ImageTransparency = 0,
    ImageColor3 = Color3.new(1, 1, 1),
    ZIndex = 2,
}, mainBody)

bindRobloxImage(leftSnowImg, SNOW_ASSET.left, nil)
bindRobloxImage(rightSnowImg, SNOW_ASSET.right, nil)

-- Flocos e cristais usam os dois tipos de ativo como alternativas.
local snowflakes = {}
do
    local rng = Random.new(os.clock() * 1000)
    local layers = {
        { size = {9, 13},  speed = {55, 80}, alpha = {10, 25}, asset = SNOW_ASSET.soft,    glyph = "❄", amp = {2, 5},  count = 18 },
        { size = {14, 19}, speed = {35, 55}, alpha = {12, 30}, asset = SNOW_ASSET.soft,    glyph = "❄", amp = {4, 9},  count = 14 },
        { size = {20, 29}, speed = {20, 34}, alpha = {15, 32}, asset = SNOW_ASSET.crystal, glyph = "✦", amp = {6, 12}, count = 6  },
    }
    local n = 0
    for _, layer in ipairs(layers) do
        for _ = 1, layer.count do
            n = n + 1
            local size = rng:NextInteger(layer.size[1], layer.size[2])
            local baseAlpha = rng:NextInteger(layer.alpha[1], layer.alpha[2]) / 100
            local flake = make("ImageLabel", {
                Name = layer.asset == SNOW_ASSET.crystal and "CrystalParticle" or "SnowParticle",
                AnchorPoint = Vector2.new(0.5, 0.5),
                Size = UDim2.fromOffset(size, size),
                BackgroundTransparency = 1,
                BorderSizePixel = 0,
                Image = layer.asset.image,
                ImageTransparency = baseAlpha,
                ImageColor3 = Color3.new(1, 1, 1),
                ZIndex = 8,
            }, mainBody)
            local glyph = make("TextLabel", {
                Name = "ParticleFallback",
                BackgroundTransparency = 1,
                BorderSizePixel = 0,
                Size = UDim2.fromScale(1, 1),
                Text = layer.glyph,
                TextScaled = true,
                TextColor3 = Color3.fromRGB(220, 241, 255),
                TextStrokeColor3 = Color3.fromRGB(105, 160, 210),
                TextStrokeTransparency = 0.35,
                TextTransparency = 0.04,
                Font = Enum.Font.SourceSansBold,
                Visible = true,
                ZIndex = 9,
            }, flake)
            bindRobloxImage(flake, layer.asset, glyph)
            snowflakes[#snowflakes + 1] = {
                gui = flake,
                left = n % 2 == 0,
                base = rng:NextInteger(8, 48),
                amp = rng:NextInteger(layer.amp[1], layer.amp[2]),
                phase = rng:NextNumber(0, math.pi * 2),
                freq = rng:NextNumber(0.6, 1.6),
                speed = rng:NextInteger(layer.speed[1], layer.speed[2]),
                y = rng:NextInteger(SNOW_TOP, math.max(SNOW_TOP, snowH)),
            }
        end
    end
end

local function updateSnowLayout()
    snowH = panelHeight()
    local sideHeight = math.min(170, math.max(105, snowH * 0.28))
    leftSnowImg.Size = UDim2.fromOffset(sideHeight * 0.78, sideHeight)
    rightSnowImg.Size = UDim2.fromOffset(sideHeight * 0.78, sideHeight)
end

track(mainBody:GetPropertyChangedSignal("AbsoluteSize"):Connect(updateSnowLayout))
task.defer(updateSnowLayout)

task.spawn(function()
    while alive and mainBody.Parent do
        local dt = RunService.Heartbeat:Wait()
        if dt > 0.1 then dt = 0.1 end
        local bottom = snowH + 12
        local sideX = math.max(SIDE + 5, 12)
        local contentWidth = math.max(mainBody.AbsoluteSize.X - SIDE - 12, 80)
        for _, particle in ipairs(snowflakes) do
            local gui = particle.gui
            if gui.Parent then
                particle.y = particle.y + particle.speed * dt
                particle.phase = particle.phase + particle.freq * dt
                if particle.y > bottom then
                    particle.y = SNOW_TOP - 8
                    particle.phase = math.random() * math.pi * 2
                end
                local drift = math.sin(particle.phase) * particle.amp
                local x = particle.left and (sideX + particle.base + drift)
                    or (SIDE + contentWidth - particle.base - drift)
                gui.Position = UDim2.fromOffset(x, particle.y)
            end
        end
    end
end)
end

task.spawn(function()
    local tick = 0
    while alive and mainBody.Parent do
        tick = tick + 1
        for i, bulb in ipairs(christmasLights) do
            if bulb.Parent then
                local goal = (tick + i) % 2 == 0 and 0.03 or 0.58
                TweenService:Create(bulb, TweenInfo.new(0.38, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut), {
                    BackgroundTransparency = goal,
                }):Play()
            end
        end
        task.wait(0.38)
    end
end)
-- Reflexo animado no cordão para dar sensação de luz correndo pelo painel.
local garlandShimmer = addGradient(garlandCord, Color3.fromRGB(38, 104, 59), Color3.fromRGB(164, 208, 128), 0)
task.spawn(function()
    while alive and garlandShimmer.Parent do
        tween(garlandShimmer, 2.2, { Rotation = 180 }, Enum.EasingStyle.Sine)
        task.wait(2.2)
        if not alive or not garlandShimmer.Parent then break end
        tween(garlandShimmer, 2.2, { Rotation = 360 }, Enum.EasingStyle.Sine)
        task.wait(2.2)
    end
end)

local pages = frame(mainBody, {
	Position = UDim2.fromOffset(SIDE + 1, 116),
	Size = UDim2.new(1, -(SIDE + 1), 1, -122),
	BackgroundTransparency = 1,
	ClipsDescendants = true,
})

-- =====================
-- ABAS
-- =====================
local tabs = {}
local tabCount = 0
local currentTab = nil
local tabCanvasBottom = 0
local refreshTabAccess
local tpToolButton = nil
local normalTeleportButtons = {}
local selectedTeleportButton = nil
local refreshTeleportPlayersButton = nil

local TAB_FEATURES = {
    Aimbot = "aimbot", Silent = "silent", ESP = "esp", Trigger = "trigger",
    Teleport = "teleport", Mover = "movement", Prox = "prox", Hitbox = "hitbox",
    Armas = "weapons", Scanner = "scanner", Tela = "screen", Temas = "themes",
    Config = "config", Info = "info",
}

local function tabAllowed(name)
    if name == "Info" then return FeatureAccess.active end
    if name == "Teleport" then
        return hasFeatureAccess("teleport") or hasFeatureAccess("tptoolbreno")
    end
    return hasFeatureAccess(TAB_FEATURES[name] or string.lower(tostring(name)))
end

-- Ordem visual das abas na barra lateral (independe da ordem em que o código as cria).
-- Abas fora da lista (se surgirem novas) entram depois, na ordem de criação.
local TAB_ORDER = {
	"Aimbot", "Silent", "ESP", "Trigger", "Teleport", "Mover",
	"Prox", "Hitbox", "Armas", "Scanner", "Tela", "Temas", "Config",
	"Info",
}
local tabSlot = {}
for i, n in ipairs(TAB_ORDER) do tabSlot[n] = i end

local function selectTab(name)
    local tab = tabs[name]
    if not alive or not tab or not tabAllowed(name) then return false end
    if tab == currentTab then return true end
	currentTab = tab
	if closeDropdown then closeDropdown() end

	for _, t in pairs(tabs) do
		local on = t == tab
		t.page.Visible = on
		t.headerIcon.Visible = on
		t.title.TextColor3 = on and THEME.text or THEME.muted
		t.paint(on and THEME.text or THEME.muted)
		tween(t.button, 0.15, { BackgroundTransparency = on and 0 or 1 })
	end

	tween(indicator, 0.25, { Position = UDim2.new(1, 0, 0, tab.y + 9) }, Enum.EasingStyle.Quint)
	headerTitle.Text = string.upper(name)
	headerDesc.Text = tab.desc
	tab.page.Position = UDim2.fromOffset(0, 14)
    tween(tab.page, 0.22, { Position = UDim2.fromOffset(0, 0) })
    return true
end

local function createTab(name, icon, desc)
	tabCount = tabCount + 1
	local slot = tabSlot[name] or (#TAB_ORDER + tabCount)
	local y = 8 + (slot - 1) * LAYOUT.tabHeight

	local tabBtn = button(tabList, {
		Position = UDim2.fromOffset(0, y),
		Size = UDim2.new(1, 0, 0, LAYOUT.tabHeight),
		BackgroundColor3 = THEME.bg,
		BackgroundTransparency = 1,
		ZIndex = 2,
	})
    pressScale(tabBtn)
	local _, paint = makeIcon(icon, tabBtn, {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 10),
	})
	local title = label(tabBtn, name, {
		Position = UDim2.fromOffset(0, 38),
		Size = UDim2.new(1, 0, 0, 16),
		TextSize = 14,
		TextColor3 = THEME.muted,
		TextXAlignment = Enum.TextXAlignment.Center,
	})
	local headerIcon, paintHeader = makeIcon(icon, headerCard, {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 11, 0.5, 0),
		Visible = false,
	})
	paintHeader(THEME.accent)

	local page = make("ScrollingFrame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 3,
		ScrollBarImageColor3 = THEME.muted,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		CanvasSize = UDim2.fromOffset(0, 0),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		Visible = false,
	}, pages)
	make("UIListLayout", {
		Padding = UDim.new(0, 8),
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, page)
	make("UIPadding", {
		PaddingLeft = UDim.new(0, 10),
		PaddingRight = UDim.new(0, 10),
		PaddingTop = UDim.new(0, 2),
		PaddingBottom = UDim.new(0, 8),
	}, page)

    tabs[name] = {
        name = name, y = y, desc = desc, page = page, button = tabBtn,
        title = title, paint = paint, headerIcon = headerIcon,
    }
	tabCanvasBottom = math.max(tabCanvasBottom, y + LAYOUT.tabHeight + 4)
	tabList.CanvasSize = UDim2.fromOffset(0, tabCanvasBottom)
	track(tabBtn.Activated:Connect(function()
		selectTab(name)
	end))
    return page
end

refreshTabAccess = function()
    for name, tab in pairs(tabs) do
        local allowed = tabAllowed(name)
        tab.button.Visible = allowed
        if not allowed then tab.page.Visible = false end
    end

    -- Reorganiza a barra para não deixar espaços enormes quando uma key tem poucas abas.
    local y = 8
    for _, name in ipairs(TAB_ORDER) do
        local tab = tabs[name]
        if tab and tab.button.Visible then
            tab.y = y
            tab.button.Position = UDim2.fromOffset(0, y)
            y = y + LAYOUT.tabHeight
        end
    end
    tabCanvasBottom = math.max(8, y + 4)
    tabList.CanvasSize = UDim2.fromOffset(0, tabCanvasBottom)

    if tpToolButton then
        -- Só aparece quando o JSON dessa key tem permissions.tptoolbreno = true.
        local allowed = hasFeatureAccess("tptoolbreno")
        tpToolButton.Visible = allowed
        tpToolButton.Active = allowed
        tpToolButton.AutoButtonColor = allowed
    end
    for _, actionButton in ipairs(normalTeleportButtons) do
        actionButton.Visible = hasFeatureAccess("teleport")
    end
    if selectedTeleportButton then
        local canSelectTeleport = hasFeatureAccess("teleport") or hasFeatureAccess("tptoolbreno")
        selectedTeleportButton.Visible = canSelectTeleport
        selectedTeleportButton.Active = canSelectTeleport
        selectedTeleportButton.AutoButtonColor = canSelectTeleport
    end
    if refreshTeleportPlayersButton then
        local canSeeTeleportTab = hasFeatureAccess("teleport") or hasFeatureAccess("tptoolbreno")
        refreshTeleportPlayersButton.Visible = canSeeTeleportTab
        refreshTeleportPlayersButton.Active = canSeeTeleportTab
    end

    if currentTab and not tabAllowed(currentTab.name) then currentTab = nil end
    if not currentTab then
        for _, name in ipairs(TAB_ORDER) do
            if tabs[name] and tabAllowed(name) then
                selectTab(name)
                return
            end
        end
        if tabs.Info and tabAllowed("Info") then selectTab("Info") end
    end
end

-- =====================
-- RESPONSIVO, ABRIR E FECHAR
-- =====================
local compact = false

local function fitWindow(recenter)
	local screen = screenGui.AbsoluteSize
	if screen.X < 1 then return end
	local w = math.min(compact and LAYOUT.compactWidth or LAYOUT.width, screen.X - 16)
	local h = math.min(compact and LAYOUT.compactHeight or LAYOUT.height, screen.Y - 24)

	tween(mainFrame, 0.28, { Size = UDim2.fromOffset(w, h) }, Enum.EasingStyle.Quint)
	headerDesc.Visible = w >= 400
	headerDivider.Visible = w >= 400
	brand.Visible = h >= 310
    patchNotice.Visible = h >= 300
    patchNotice.Size = UDim2.new(1, -(SIDE + 22), 0, 32)

	if recenter then
		mainFrame.Position = UDim2.fromScale(0.5, 0.5)
		bubble.Position = UDim2.new(0, 44, 0.5, 0)
	end
end

track(screenGui:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
	fitWindow(true)
end))

local panelOpen = false
local panelToken = 0

track(mainFrame:GetPropertyChangedSignal("Visible"):Connect(function()
	if alive and mainFrame.Visible then
		panelOpen = true
        profileCard.Visible = true
        setInterfaceLighting(true)
		mainScale.Scale = 0.88
		tween(mainScale, 0.32, { Scale = 1 }, Enum.EasingStyle.Back)
    elseif alive then
        setInterfaceLighting(false)
	end
end))

local function setPanel(open)
	if not alive or open == panelOpen then return end
	panelOpen = open
	panelToken = panelToken + 1
	local token = panelToken

	if open then
		mainFrame.Visible = true
        setInterfaceLighting(true)
		tween(mainScale, 0.32, { Scale = 1 }, Enum.EasingStyle.Back)
	else
		tween(mainScale, 0.14, { Scale = 0.85 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		task.delay(0.14, function()
			if alive and token == panelToken then
				mainFrame.Visible = false
			end
		end)
	end
end

track(minBtn.Activated:Connect(function()
	setPanel(false)
end))
track(unloadBtn.Activated:Connect(unload))
makeDraggable(bubble, bubble, function()
	setPanel(not panelOpen)
end)

-- =====================
-- CONTEÚDO DAS ABAS (apenas visual)
-- =====================

local aimbot = createTab("Aimbot", "grid", "Em Breve!")
addButton(aimbot, "EM BREVE!", THEME.muted, function() end)

local hitbox = createTab("Hitbox", "box", "Ajuste visual local do tamanho do alvo.")
addToggle(hitbox, "Ativar hitbox local", CFG.hitboxEnabled, function(on)
    Config.apply("hitboxEnabled", on)
end)
addSlider(hitbox, "Aumentar / diminuir hitbox", 0.5, 4, CFG.hitboxScale, 0.1, "x", function(v)
    Config.apply("hitboxScale", v)
end)
addButton(hitbox, "Sobre a hitbox local", THEME.muted, function()
    notify("Hitbox local", "A alteração é apenas no cliente; o servidor ainda decide os acertos registrados.")
end)

local prox = createTab("Prox", "box", "Hitbox proxy local posicionada no retículo.")
addToggle(prox, "Ativar Hitbox Proxy", CFG.proxEnabled, function(on)
    Config.apply("proxEnabled", on)
end)
addToggle(prox, "Mostrar bloco da hitbox", CFG.proxVisual, function(on)
    Config.apply("proxVisual", on)
end)
addDropdown(prox, "Parte associada ao alvo", { "Head", "Chest", "Root", "Closest" }, CFG.proxPart, function(opt)
    Config.apply("proxPart", opt)
end)
addSlider(prox, "Tamanho do bloco", 1, 20, CFG.proxScale, 0.5, "x", function(v)
    Config.apply("proxScale", v)
end)
addSlider(prox, "FOV para selecionar alvo", 20, 800, CFG.proxFov, 10, "px", function(v)
    Config.apply("proxFov", v)
end)
addSlider(prox, "Distância máxima do alvo", 50, 5000, CFG.proxMaxDist, 50, " studs", function(v)
    Config.apply("proxMaxDist", v)
end)
addSlider(prox, "Alcance do ponto de mira", 50, 2000, CFG.proxDistance, 50, " studs", function(v)
    Config.apply("proxDistance", v)
end)
addButton(prox, "Como funciona", THEME.muted, function()
    notify("Prox local", "Cria uma peça consultável dentro do Character do alvo e a move para o ponto central da mira. Só é reconhecida por armas que consultam peças locais do personagem; o servidor pode validar e rejeitar o acerto.")
end)

local trig = createTab("Trigger", "grid", "Controles de disparo.")
addToggle(trig, "Ativar Triggerbot", false, function(on) Config.apply("trigEnabled", on) end)
addSlider(trig, "Delay antes do tiro", 0, 0.5, 0.05, 0.01, "s", function(v) Config.apply("trigDelay", v) end)
addSlider(trig, "Cliques por segundo", 1, 20, 8, 1, "", function(v) Config.apply("trigRate", v) end)
addSlider(trig, "Distância máxima", 50, 1500, 600, 10, " studs", function(v) Config.apply("trigMaxDist", v) end)
addToggle(trig, "Só com Tool equipada", true, function(on) Config.apply("trigToolOnly", on) end)
addDropdown(trig, "Método de disparo", { "Tool", "Click" }, "Tool", function(opt) Config.apply("trigMethod", opt) end)
addToggle(trig, "Ignorar aliados", true, function(on) Config.apply("tgtTeamCheck", on) end)
addToggle(trig, "Ignorar ForceField", true, function(on) Config.apply("tgtIgnoreFF", on) end)
addToggle(trig, "Ignorar amigos", false, function(on) Config.apply("tgtIgnoreFriends", on) end)
addSlider(trig, "Distância do alvo", 0, 50000, 0, 250, " studs", function(v) Config.apply("tgtMaxDist", v) end)
addToggle(trig, "Ativar Caça automática", false, function(on) Config.apply("huntEnabled", on) end)
addSlider(trig, "Tempo por alvo", 1, 15, 4, 0.5, "s", function(v) Config.apply("huntDelay", v) end)
addSlider(trig, "Distância do teleport", 3, 30, 6, 1, " studs", function(v) Config.apply("huntDistance", v) end)

local silent = createTab("Silent", "grid", "Seleção, FOV e orientação.")
local silentTips = frame(silent, {
    Size = UDim2.new(1, 0, 0, 62),
    BackgroundColor3 = THEME.card,
    BackgroundTransparency = 0.12,
    LayoutOrder = 1,
})
addCorner(silentTips, 7)
addStroke(silentTips, THEME.stroke, 1, 0.45)
label(silentTips, "DICAS DO SILENT", {
    Position = UDim2.fromOffset(10, 6),
    Size = UDim2.new(1, -20, 0, 16),
    FontFace = FONT.bold,
    TextSize = 11,
    TextColor3 = THEME.accent,
})
label(silentTips, "Ajuste o FOV e o centro da mira. Predição ajuda a acompanhar movimento; Checar parede filtra alvos sem visibilidade. O servidor do jogo continua validando os acertos.", {
    Position = UDim2.fromOffset(10, 23),
    Size = UDim2.new(1, -20, 0, 34),
    TextSize = 10,
    TextWrapped = true,
    TextYAlignment = Enum.TextYAlignment.Top,
    TextColor3 = THEME.muted,
})
addToggle(silent, "Ativar Silent", false, function(on) Config.apply("silentEnabled", on) end)
addDropdown(silent, "Parte do corpo", { "Head", "Neck", "Chest", "Root", "Closest" }, "Head", function(opt) Config.apply("silentPart", opt) end)
addSlider(silent, "FOV", 20, 800, 200, 10, "px", function(v) Config.apply("silentFov", v) end)
addDropdown(silent, "Centro do FOV", { "Screen", "Mouse" }, "Screen", function(opt) Config.apply("fovCenter", opt) end)
addSlider(silent, "Chance de acerto", 1, 100, 100, 1, "%", function(v) Config.apply("silentHitChance", v) end)
addSlider(silent, "Predição", 0, 0.4, 0, 0.01, "s", function(v) Config.apply("silentPredict", v) end)
addToggle(silent, "Checar parede", true, function(on) Config.apply("silentWallCheck", on) end)
addToggle(silent, "Mostrar círculo de FOV", true, function(on) Config.apply("silentShowFov", on) end)
addToggle(silent, "Marcador no alvo", true, function(on) Config.apply("silentMarker", on) end)

local esp = createTab("ESP", "eye", "Elementos na tela.")
addToggle(esp, "Ativar ESP", false, function(on) Config.apply("espEnabled", on) end)
addSlider(esp, "Distância máxima", 0, 50000, 0, 250, " studs", function(v) Config.apply("espMaxDist", v) end)
addSlider(esp, "Tamanho do texto", 10, 20, 13, 1, "px", function(v) Config.apply("espTextSize", v) end)
addToggle(esp, "Mostrar aliados", true, function(on) Config.apply("espTeams", on) end)
addToggle(esp, "Box", true, function(on) Config.apply("espBox", on) end)
addDropdown(esp, "Estilo do box", { "Corners", "Full" }, "Corners", function(opt) Config.apply("espBoxStyle", opt) end)
addToggle(esp, "Barra de vida", true, function(on) Config.apply("espHealth", on) end)
addToggle(esp, "Nome", true, function(on) Config.apply("espName", on) end)
addToggle(esp, "Distância", true, function(on) Config.apply("espDist", on) end)
addToggle(esp, "Tracer", false, function(on) Config.apply("espTracer", on) end)
addDropdown(esp, "Origem do tracer", { "Bottom", "Center", "Top" }, "Bottom", function(opt) Config.apply("espTracerFrom", opt) end)
addToggle(esp, "Skeleton", false, function(on) Config.apply("espSkeleton", on) end)
addToggle(esp, "Chams (Highlight)", false, function(on) Config.apply("espChams", on) end)
addToggle(esp, "Usar cor do time", false, function(on) Config.apply("espTeamColor", on) end)
addToggle(esp, "Mudar cor se visível", false, function(on) Config.apply("espVisCheck", on) end)

local mover = createTab("Mover", "box", "Movimento e posição.")
addToggle(mover, "Ativar Fly", false, function(on) Config.apply("flyEnabled", on) end)
addDropdown(mover, "Modo do Fly", { "Híbrido", "Livre" }, "Híbrido", function(opt) Config.apply("flyMode", opt) end)
addToggle(mover, "Botões ▲ ▼ na tela", CFG.flyShowButtons, function(on) Config.apply("flyShowButtons", on) end)
addSlider(mover, "Vel. vertical (Híbrido)", 5, 150, 40, 5, "", function(v) Config.apply("flyHybridSpeed", v) end)
addToggle(mover, "Pairar sem cair", true, function(on) Config.apply("flyHybridHover", on) end)
addSlider(mover, "Velocidade do Fly (Livre)", 10, 300, 80, 5, "", function(v) Config.apply("flySpeed", v) end)
addDropdown(mover, "Direção do voo", { "Camera", "Horizontal" }, "Camera", function(opt) Config.apply("flyStyle", opt) end)
addToggle(mover, "Alinhar com a câmera", true, function(on) Config.apply("flyGyro", on) end)
addToggle(mover, "Ativar Speed", false, function(on) Config.apply("speedEnabled", on) end)
addDropdown(mover, "Modo da velocidade", { "WalkSpeed", "Velocity" }, "WalkSpeed", function(opt) Config.apply("speedMode", opt) end)
addSlider(mover, "Velocidade alvo", 16, 250, 60, 1, "", function(v) Config.apply("speedValue", v) end)
addSlider(mover, "Rampa de aceleração", 0, 3, 0, 0.1, "s", function(v) Config.apply("speedRamp", v) end)
addSlider(mover, "Multiplicador sprint", 1, 3, 1.5, 0.1, "x", function(v) Config.apply("speedSprintMult", v) end)

local armas = createTab("Armas", "box", "Combate e Tools.")
addToggle(armas, "Anti-recoil", false, function(on) Config.apply("noRecoilEnabled", on) end)
addSlider(armas, "Força do anti-recoil", 0.1, 1, 0.6, 0.05, "", function(v) Config.apply("noRecoilStrength", v) end)
addToggle(armas, "Munição infinita", false, function(on) Config.apply("infiniteAmmoEnabled", on) end)
addSlider(armas, "Valor da munição", 50, 9999, 999, 50, "", function(v) Config.apply("infiniteAmmoValue", v) end)
addToggle(armas, "No Reload", false, function(on) Config.apply("noReloadEnabled", on) end)
addSlider(armas, "Munição mantida (No Reload)", 1, 9999, 999, 50, "", function(v) Config.apply("noReloadValue", v) end)
addButton(armas, "Clonar Tools", THEME.text, function() Weapons.cloneAll() end)
addButton(armas, "Equipar próxima Tool", THEME.text, function() Weapons.equipNext() end)

local teleport = createTab("Teleport", "box", "Selecione jogadores pela prévia 3D ou use a TP Tool.")

-- Seletor visual de jogadores com modelos 3D reais em ViewportFrames.
-- Os modelos são cópias locais apenas para visualização; não alteram o personagem do alvo.
local teleportSelector = frame(teleport, {
    Name = "Teleport3DPlayerSelector",
    Size = UDim2.new(1, 0, 0, 190),
    BackgroundColor3 = THEME.card,
    LayoutOrder = 1,
})
addCorner(teleportSelector, 8)
addStroke(teleportSelector, THEME.stroke, 1, 0.25)
label(teleportSelector, "SELECIONE UM JOGADOR  ·  PRÉVIA 3D", {
    Position = UDim2.fromOffset(10, 7),
    Size = UDim2.new(1, -20, 0, 18),
    FontFace = FONT.bold,
    TextSize = 12,
    TextColor3 = THEME.text,
})
local teleportSelectionStatus = label(teleportSelector, "Carregando jogadores...", {
    Position = UDim2.fromOffset(10, 26),
    Size = UDim2.new(1, -20, 0, 16),
    TextSize = 10,
    TextColor3 = THEME.muted,
})
local teleportPlayerList = make("ScrollingFrame", {
    Position = UDim2.fromOffset(8, 48),
    Size = UDim2.new(1, -16, 0, 132),
    BackgroundTransparency = 1,
    BorderSizePixel = 0,
    ScrollBarThickness = 3,
    ScrollBarImageColor3 = THEME.accent,
    ScrollingDirection = Enum.ScrollingDirection.X,
    AutomaticCanvasSize = Enum.AutomaticSize.X,
    CanvasSize = UDim2.fromOffset(0, 0),
}, teleportSelector)
local teleportPlayerLayout = make("UIListLayout", {
    FillDirection = Enum.FillDirection.Horizontal,
    SortOrder = Enum.SortOrder.LayoutOrder,
    Padding = UDim.new(0, 7),
}, teleportPlayerList)

local selectedTeleportPlayer = nil
local teleportPlayerCards = {}

local function cloneCharacterForViewport(target)
    local model
    local character = target and target.Character
    if character then
        local originalFlags = {}
        local okClone, result = pcall(function()
            originalFlags[#originalFlags + 1] = { object = character, value = character.Archivable }
            character.Archivable = true
            for _, descendant in ipairs(character:GetDescendants()) do
                originalFlags[#originalFlags + 1] = { object = descendant, value = descendant.Archivable }
                descendant.Archivable = true
            end
            return character:Clone()
        end)
        for i = #originalFlags, 1, -1 do
            local entry = originalFlags[i]
            pcall(function()
                if entry.object and entry.object.Parent then
                    entry.object.Archivable = entry.value
                end
            end)
        end
        if okClone then model = result end
    end

    -- Fallback: quando o personagem ainda não replicou, monta o avatar público pelo UserId.
    if not model and target then
        local okModel, result = pcall(function()
            return Players:CreateHumanoidModelFromUserIdAsync(target.UserId)
        end)
        if okModel then model = result end
    end
    return model
end

local function populateTeleportViewport(target, viewport, world, statusText)
    task.spawn(function()
        local model = cloneCharacterForViewport(target)
        if not viewport.Parent or not world.Parent then
            if model then pcall(function() model:Destroy() end) end
            return
        end
        if not model then
            statusText.Text = "Prévia indisponível"
            return
        end

        for _, obj in ipairs(model:GetDescendants()) do
            if obj:IsA("Script") or obj:IsA("LocalScript") then
                obj:Destroy()
            elseif obj:IsA("BasePart") then
                obj.Anchored = true
                obj.CanCollide = false
            elseif obj:IsA("Humanoid") then
                pcall(function() obj.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None end)
            end
        end

        model.Parent = world
        pcall(function() model:PivotTo(CFrame.new(0, 0, 0)) end)
        pcall(function() RunService.Heartbeat:Wait() end)

        if not viewport.Parent or not model.Parent then
            pcall(function() model:Destroy() end)
            return
        end

        local okBounds, boundsCFrame, boundsSize = pcall(function()
            return model:GetBoundingBox()
        end)
        if not okBounds or not boundsSize then
            statusText.Text = "Modelo sem partes visíveis"
            return
        end

        local camera = viewport.CurrentCamera
        if not camera then
            camera = Instance.new("Camera")
            camera.FieldOfView = 34
            camera.Parent = viewport
            viewport.CurrentCamera = camera
        end
        local focus = boundsCFrame.Position + Vector3.new(0, boundsSize.Y * 0.02, 0)
        local halfHeight = math.max(boundsSize.Y * 0.5, 1.5)
        local distance = math.max((halfHeight / math.tan(math.rad(camera.FieldOfView * 0.5))) * 1.35, 4.5)
        camera.CFrame = CFrame.lookAt(focus + Vector3.new(0, boundsSize.Y * 0.025, -distance), focus)
        statusText.Visible = false
    end)
end

local function updateTeleportCardSelection()
    for name, entry in pairs(teleportPlayerCards) do
        local selected = name == selectedTeleportPlayer
        if entry.stroke then
            entry.stroke.Color = selected and THEME.accent or THEME.stroke
            entry.stroke.Thickness = selected and 2 or 1
        end
        if entry.nameLabel then
            entry.nameLabel.TextColor3 = selected and THEME.accent or THEME.text
        end
    end
    local target
    for _, candidate in ipairs(Players:GetPlayers()) do
        if candidate.Name == selectedTeleportPlayer then target = candidate break end
    end
    teleportSelectionStatus.Text = target
        and ("Selecionado: " .. target.DisplayName .. "  (@" .. target.Name .. ")")
        or "Toque em uma prévia 3D para selecionar."
end

local function refreshTeleportPlayerCards()
    for _, child in ipairs(teleportPlayerList:GetChildren()) do
        if child ~= teleportPlayerLayout then child:Destroy() end
    end
    teleportPlayerCards = {}

    local candidates = {}
    for _, candidate in ipairs(Players:GetPlayers()) do
        if candidate ~= LocalPlayer then
            candidates[#candidates + 1] = candidate
        end
    end
    table.sort(candidates, function(a, b)
        return a.Name:lower() < b.Name:lower()
    end)

    if #candidates == 0 then
        selectedTeleportPlayer = nil
        local empty = frame(teleportPlayerList, {
            Size = UDim2.fromOffset(112, 124),
            BackgroundColor3 = THEME.window,
            LayoutOrder = 1,
        })
        addCorner(empty, 7)
        label(empty, "Nenhum\njogador", {
            Size = UDim2.fromScale(1, 1),
            TextSize = 11,
            TextColor3 = THEME.muted,
            TextXAlignment = Enum.TextXAlignment.Center,
            TextYAlignment = Enum.TextYAlignment.Center,
        })
        updateTeleportCardSelection()
        return
    end

    local foundSelected = false
    for _, candidate in ipairs(candidates) do
        if candidate.Name == selectedTeleportPlayer then foundSelected = true break end
    end
    if not foundSelected then selectedTeleportPlayer = candidates[1].Name end

    for index, target in ipairs(candidates) do
        local card = button(teleportPlayerList, {
            Size = UDim2.fromOffset(104, 124),
            BackgroundColor3 = THEME.window,
            BackgroundTransparency = 0,
            LayoutOrder = index,
        })
        addCorner(card, 7)
        local stroke = addStroke(card, target.Name == selectedTeleportPlayer and THEME.accent or THEME.stroke, 1.5, 0.08)

        local viewport = make("ViewportFrame", {
            Position = UDim2.fromOffset(5, 5),
            Size = UDim2.new(1, -10, 1, -27),
            BackgroundColor3 = Color3.fromRGB(12, 17, 29),
            BackgroundTransparency = 0,
            BorderSizePixel = 0,
            Ambient = Color3.fromRGB(220, 225, 238),
            LightColor = Color3.fromRGB(255, 244, 226),
            LightDirection = Vector3.new(-0.5, -0.8, -1),
            Active = false,
        }, card)
        addCorner(viewport, 6)
        local world = Instance.new("WorldModel")
        world.Parent = viewport
        local camera = Instance.new("Camera")
        camera.FieldOfView = 34
        camera.Parent = viewport
        viewport.CurrentCamera = camera

        local loading = label(viewport, "3D...", {
            Size = UDim2.fromScale(1, 1),
            TextSize = 10,
            TextColor3 = THEME.muted,
            TextXAlignment = Enum.TextXAlignment.Center,
            TextYAlignment = Enum.TextYAlignment.Center,
            ZIndex = 3,
        })
        local nameLabel = label(card, target.DisplayName, {
            Position = UDim2.new(0, 3, 1, -20),
            Size = UDim2.new(1, -6, 0, 15),
            TextSize = 9,
            TextColor3 = target.Name == selectedTeleportPlayer and THEME.accent or THEME.text,
            TextXAlignment = Enum.TextXAlignment.Center,
            TextTruncate = Enum.TextTruncate.AtEnd,
        })

        teleportPlayerCards[target.Name] = {
            stroke = stroke,
            nameLabel = nameLabel,
        }
        card.Activated:Connect(function()
            selectedTeleportPlayer = target.Name
            updateTeleportCardSelection()
        end)
        populateTeleportViewport(target, viewport, world, loading)
    end

    updateTeleportCardSelection()
end

track(Players.PlayerAdded:Connect(function()
    task.defer(refreshTeleportPlayerCards)
end))
track(Players.PlayerRemoving:Connect(function(leaving)
    if selectedTeleportPlayer == leaving.Name then selectedTeleportPlayer = nil end
    task.defer(refreshTeleportPlayerCards)
end))

refreshTeleportPlayersButton = addButton(teleport, "Atualizar prévias 3D dos jogadores", THEME.text, refreshTeleportPlayerCards)
selectedTeleportButton = addButton(teleport, "Teleportar para jogador selecionado", THEME.accent, function()
    if not selectedTeleportPlayer then
        notify("Teleport", "Selecione um jogador na prévia 3D primeiro.")
        return
    end
    Move.tpPlayer(selectedTeleportPlayer)
end)

-- A TP Tool é uma Tool real, local, sem Handle. Equipada, cada toque/clique
-- usa o ponto indicado pelo mouse (também funciona com toque em dispositivos móveis).
local function giveTPTool()
    if not requireFeatureAccess("tptoolbreno", "TP Tool") then return end
    local backpack = LocalPlayer:FindFirstChildOfClass("Backpack")
    if not backpack then
        notify("TP Tool", "Mochila ainda não está disponível.")
        return
    end
    local character = LocalPlayer.Character
    if character and character:FindFirstChild("TP Tool") then
        notify("TP Tool", "A TP Tool já está equipada.")
        return
    end
    if backpack:FindFirstChild("TP Tool") then
        notify("TP Tool", "A TP Tool já está na sua mochila.")
        return
    end

    local tool = Instance.new("Tool")
    tool.Name = "TP Tool"
    tool.ToolTip = "Equipe e toque/clique no local para teleportar."
    tool.RequiresHandle = false
    tool.CanBeDropped = false
    tool.Parent = backpack

    local mouse = LocalPlayer:GetMouse()
    track(tool.Activated:Connect(function()
        if not hasFeatureAccess("tptoolbreno") then
            tool:Destroy()
            notify("Acesso restrito", "TP Tool não está liberada nesta key.")
            return
        end
        local hit = mouse and mouse.Hit
        if not hit then
            notify("TP Tool", "Não foi possível identificar o ponto tocado.")
            return
        end
        local destination = hit.Position + Vector3.new(0, 3, 0)
        Move.teleportTo(CFrame.new(destination), "TP Tool: destino alcançado.", "tptoolbreno")
    end))
    notify("TP Tool", "Adicionada à mochila. Equipe e toque/clique onde deseja ir.")
end

tpToolButton = addButton(teleport, "Receber TP Tool · key autorizada", THEME.text, giveTPTool)
normalTeleportButtons[#normalTeleportButtons + 1] = addButton(teleport, "2 · Teleportar ao mais próximo", THEME.text, function()
    Move.tpNearest()
end)
normalTeleportButtons[#normalTeleportButtons + 1] = addButton(teleport, "3 · Teleportar a jogador aleatório", THEME.text, function()
    Move.tpRandom()
end)
normalTeleportButtons[#normalTeleportButtons + 1] = addButton(teleport, "4 · Teleportar para o Spawn", THEME.text, function()
    Move.tpSpawn()
end)
normalTeleportButtons[#normalTeleportButtons + 1] = addButton(teleport, "Salvar posição atual", THEME.accent, function()
    Move.savePosition()
end)
normalTeleportButtons[#normalTeleportButtons + 1] = addButton(teleport, "5 · Voltar à posição salva", THEME.text, function()
    Move.tpSaved()
end)
refreshTeleportPlayerCards()

local temas = createTab("Temas", "gear", "Identidade Sousa Mods, cores e seleção de skins.")
local creatorCard = frame(temas, {
    Size = UDim2.new(1, 0, 0, 62),
    BackgroundColor3 = THEME.card,
    LayoutOrder = 1,
})
addCorner(creatorCard, 8)
addStroke(creatorCard, THEME.stroke, 1, 0.35)
label(creatorCard, "SOUSA MODS  ·  v" .. VERSION, {
    Position = UDim2.fromOffset(12, 7),
    Size = UDim2.new(1, -24, 0, 20),
    FontFace = FONT.bold, TextSize = 15, TextColor3 = THEME.accent,
})
label(creatorCard, "Criador: Sousa  |  Obrigado por usar!", {
    Position = UDim2.fromOffset(12, 30),
    Size = UDim2.new(1, -24, 0, 18),
    TextSize = 12, TextColor3 = THEME.muted,
})

label(temas, "PERSONALIZAÇÃO DA INTERFACE", {
    Size = UDim2.new(1, 0, 0, 20), FontFace = FONT.bold,
    TextSize = 13, TextColor3 = THEME.text, LayoutOrder = 2,
})
local themeHexBox
local function chooseThemeColor(color)
    if RGBTheme.enabled and setRGBTheme then
        Config.apply("rgbTheme", false)
    end
    Config.apply("uiAccentColor", color)
    if themeHexBox then themeHexBox.Text = color:ToHex():upper() end
end
local colorPresets = {
    { name = "Vermelho · FF0000", color = Color3.fromRGB(255, 0, 0) },
    { name = "Roxo · 8B56FF", color = Color3.fromRGB(139, 86, 255) },
    { name = "Amarelo · FFD700", color = Color3.fromRGB(255, 215, 0) },
    { name = "Azul · 3791FF", color = Color3.fromRGB(55, 145, 255) },
    { name = "Verde · 2DC37D", color = Color3.fromRGB(45, 195, 125) },
    { name = "Laranja · FF8C00", color = Color3.fromRGB(255, 140, 0) },
}
for _, preset in ipairs(colorPresets) do
    local presetName, presetColor = preset.name, preset.color
    addButton(temas, "●  " .. presetName, presetColor, function()
        chooseThemeColor(presetColor)
    end)
end

local hexWrap = frame(temas, {
    Size = UDim2.new(1, 0, 0, 58),
    BackgroundTransparency = 1,
    LayoutOrder = #temas:GetChildren(),
})
label(hexWrap, "Cor personalizada (HEX)", {
    Position = UDim2.fromOffset(2, 0),
    Size = UDim2.new(1, -2, 0, 16),
})
local hexField = frame(hexWrap, {
    Position = UDim2.fromOffset(0, 20),
    Size = UDim2.new(1, 0, 0, 36),
    BackgroundColor3 = THEME.card,
})
addCorner(hexField, 6)
addStroke(hexField, THEME.stroke, 1, 0.35)
themeHexBox = make("TextBox", {
    Position = UDim2.fromOffset(10, 0),
    Size = UDim2.new(1, -20, 1, 0),
    BackgroundTransparency = 1,
    BorderSizePixel = 0,
    ClearTextOnFocus = false,
    Text = THEME.accent:ToHex():upper(),
    PlaceholderText = "FF0000",
    PlaceholderColor3 = THEME.muted,
    TextColor3 = THEME.text,
    FontFace = FONT.bold,
    TextSize = 14,
    TextXAlignment = Enum.TextXAlignment.Left,
}, hexField)
UI.updateThemeHex = function(value)
    if themeHexBox and themeHexBox.Parent then
        if typeof(value) == "Color3" then
            themeHexBox.Text = value:ToHex():upper()
        else
            themeHexBox.Text = tostring(value or "")
        end
    end
end
addButton(temas, "Aplicar código HEX", THEME.accent, function()
    local hex = trim(themeHexBox.Text):gsub("^#", "")
    if not hex:match("^%x%x%x%x%x%x$") then
        notify("Temas", "Digite seis caracteres HEX, por exemplo FF0000.")
        return
    end
    local color = Color3.fromRGB(
        tonumber(hex:sub(1, 2), 16),
        tonumber(hex:sub(3, 4), 16),
        tonumber(hex:sub(5, 6), 16)
    )
    chooseThemeColor(color)
end)
addButton(temas, "Restaurar cor padrão", THEME.text, function()
    chooseThemeColor(DEFAULTS.uiAccentColor)
end)
addToggle(temas, "RGB arco-íris (cor única dinâmica)", false, function(on)
    Config.apply("rgbTheme", on)
end)

label(temas, "VISUALIZAR / COPIAR SKIN", {
    Size = UDim2.new(1, 0, 0, 20), FontFace = FONT.bold,
    TextSize = 13, TextColor3 = THEME.text, LayoutOrder = #temas:GetChildren(),
})
local selectedSkinPlayer = nil

local skinCard = frame(temas, {
    Size = UDim2.new(1, 0, 0, 154),
    BackgroundColor3 = THEME.card,
    LayoutOrder = #temas:GetChildren(),
})
addCorner(skinCard, 8)
addStroke(skinCard, THEME.stroke, 1, 0.35)
local skinViewport = make("ViewportFrame", {
    Position = UDim2.fromOffset(7, 7),
    Size = UDim2.fromOffset(108, 140),
    BackgroundColor3 = THEME.window,
    BackgroundTransparency = 0.1,
    BorderSizePixel = 0,
    Ambient = Color3.fromRGB(225, 225, 235),
    LightColor = Color3.fromRGB(255, 244, 226),
    LightDirection = Vector3.new(-0.55, -0.85, -1),
}, skinCard)
addCorner(skinViewport, 6)
local skinWorld = Instance.new("WorldModel")
skinWorld.Parent = skinViewport
local skinCamera = Instance.new("Camera")
skinCamera.FieldOfView = 35
skinCamera.Parent = skinViewport
skinViewport.CurrentCamera = skinCamera
local skinNameLabel = label(skinCard, "Nenhum jogador selecionado", {
    Position = UDim2.fromOffset(124, 14),
    Size = UDim2.new(1, -132, 0, 32),
    FontFace = FONT.bold, TextSize = 13, TextWrapped = true,
})
local skinStatus = label(skinCard, "Escolha alguém para carregar a aparência.", {
    Position = UDim2.fromOffset(124, 48),
    Size = UDim2.new(1, -132, 0, 44),
    TextSize = 11, TextWrapped = true, TextColor3 = THEME.muted,
})
local skinLoadToken = 0
local skinPreviewModel = nil
local skinSpinConnection = nil
local function findPlayerByName(name)
    for _, plr in ipairs(Players:GetPlayers()) do
        if plr ~= player and plr.Name == name then return plr end
    end
    return nil
end
local function clearSkinPreview()
    if skinSpinConnection then
        skinSpinConnection:Disconnect()
        skinSpinConnection = nil
    end
    skinPreviewModel = nil
    for _, child in ipairs(skinWorld:GetChildren()) do
        pcall(function() child:Destroy() end)
    end
end
local function updateSkinPreview(name)
    selectedSkinPlayer = name
    skinLoadToken = skinLoadToken + 1
    local token = skinLoadToken
    local target = findPlayerByName(name)
    skinNameLabel.Text = target and (target.DisplayName .. "  (@" .. target.Name .. ")") or "Nenhum jogador selecionado"
    skinStatus.Text = target and "Carregando a skin que o jogador está usando..." or "Entre em um servidor com outros jogadores."
    clearSkinPreview()
    if not target then return end
    task.spawn(function()
        local model, previewError
        local targetCharacter = target.Character
        local targetHumanoid = targetCharacter and targetCharacter:FindFirstChildOfClass("Humanoid")

        -- Primeira opção: clona o personagem replicado de verdade, preservando a skin usada no servidor.
        if targetCharacter then
            local originalFlags = {}
            local okClone, cloneResult = pcall(function()
                originalFlags[#originalFlags + 1] = { object = targetCharacter, value = targetCharacter.Archivable }
                targetCharacter.Archivable = true
                for _, descendant in ipairs(targetCharacter:GetDescendants()) do
                    originalFlags[#originalFlags + 1] = { object = descendant, value = descendant.Archivable }
                    descendant.Archivable = true
                end
                return targetCharacter:Clone()
            end)
            for i = #originalFlags, 1, -1 do
                local entry = originalFlags[i]
                pcall(function()
                    if entry.object and entry.object.Parent then
                        entry.object.Archivable = entry.value
                    end
                end)
            end
            if okClone and cloneResult then
                model = cloneResult
            else
                previewError = tostring(cloneResult)
            end
        end

        -- Segunda opção: descrição aplicada no personagem dentro do jogo (inclui skin atual).
        if not model and targetHumanoid then
            local gotApplied, appliedDescription = pcall(function()
                return targetHumanoid:GetAppliedDescription()
            end)
            if gotApplied and appliedDescription then
                local okModel, result = pcall(function()
                    return Players:CreateHumanoidModelFromDescriptionAsync(appliedDescription, targetHumanoid.RigType)
                end)
                if okModel and result then model = result else previewError = tostring(result) end
            end
        end

        -- Terceira opção: API oficial que monta o avatar completo pelo UserId.
        if not model then
            local okUserModel, result = pcall(function()
                return Players:CreateHumanoidModelFromUserIdAsync(target.UserId)
            end)
            if okUserModel and result then model = result else previewError = tostring(result) end
        end

        -- Última opção: descrição pública do avatar.
        if not model then
            local okDescription, description = pcall(function()
                return Players:GetHumanoidDescriptionFromUserIdAsync(target.UserId)
            end)
            if okDescription and description then
                local rigType = targetHumanoid and targetHumanoid.RigType or Enum.HumanoidRigType.R15
                local okModel, result = pcall(function()
                    return Players:CreateHumanoidModelFromDescriptionAsync(description, rigType)
                end)
                if okModel and result then model = result else previewError = tostring(result) end
            else
                previewError = tostring(description)
            end
        end

        if token ~= skinLoadToken or not alive then
            if model then model:Destroy() end
            return
        end
        if not model then
            skinStatus.Text = "Falha ao carregar a skin. " .. string.sub(tostring(previewError or "API indisponível"), 1, 95)
            return
        end

        -- Remove scripts, coloca no WorldModel e espera um frame para os welds dos acessórios assentarem.
        for _, obj in ipairs(model:GetDescendants()) do
            if obj:IsA("Script") or obj:IsA("LocalScript") then
                obj:Destroy()
            elseif obj:IsA("BasePart") then
                obj.CanCollide = false
            end
        end
        model.Parent = skinWorld
        pcall(function() model:PivotTo(CFrame.new(0, 0, 0)) end)
        pcall(function() RunService.Heartbeat:Wait() end)
        if token ~= skinLoadToken or not alive or not model.Parent then
            pcall(function() model:Destroy() end)
            return
        end
        for _, obj in ipairs(model:GetDescendants()) do
            if obj:IsA("BasePart") then
                obj.Anchored = true
                obj.CanCollide = false
            elseif obj:IsA("Humanoid") then
                pcall(function() obj.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None end)
            end
        end
        pcall(function() model:PivotTo(CFrame.new(0, 0, 0)) end)
        local boundsCFrame, boundsSize = model:GetBoundingBox()
        local focus = boundsCFrame.Position + Vector3.new(0, boundsSize.Y * 0.02, 0)
        local halfHeight = math.max(boundsSize.Y * 0.5, 2)
        local distance = math.max((halfHeight / math.tan(math.rad(skinCamera.FieldOfView * 0.5))) * 1.18, 5.5)
        skinCamera.CFrame = CFrame.lookAt(focus + Vector3.new(0, boundsSize.Y * 0.03, distance), focus)
        skinPreviewModel = model
        local angle = 0
        skinSpinConnection = RunService.RenderStepped:Connect(function(dt)
            if not alive or token ~= skinLoadToken or not model.Parent then
                if skinSpinConnection then skinSpinConnection:Disconnect(); skinSpinConnection = nil end
                return
            end
            angle = (angle + dt * 0.32) % (math.pi * 2)
            pcall(function()
                model:PivotTo(CFrame.new(0, 0, 0) * CFrame.Angles(0, angle, 0))
            end)
        end)
        skinStatus.Text = "Prévia 3D carregada • modelo completo • toque em Copiar skin para aplicar."
    end)
end
-- Seletor de jogadores com retrato de avatar em cada quadradinho.
local skinTargetArea = frame(temas, {
    Size = UDim2.new(1, 0, 0, 132),
    BackgroundTransparency = 1,
    LayoutOrder = #temas:GetChildren(),
})
label(skinTargetArea, "ESCOLHA UM JOGADOR  ·  TOQUE NO AVATAR", {
    Position = UDim2.fromOffset(2, 0),
    Size = UDim2.new(1, -4, 0, 18),
    FontFace = FONT.bold,
    TextSize = 12,
    TextColor3 = THEME.muted,
})
local skinTargetList = make("ScrollingFrame", {
    Position = UDim2.fromOffset(0, 22),
    Size = UDim2.new(1, 0, 0, 106),
    BackgroundTransparency = 1,
    BorderSizePixel = 0,
    ScrollBarThickness = 3,
    ScrollBarImageColor3 = THEME.accent,
    ScrollingDirection = Enum.ScrollingDirection.X,
    AutomaticCanvasSize = Enum.AutomaticSize.X,
    CanvasSize = UDim2.fromOffset(0, 0),
}, skinTargetArea)
local skinTargetLayout = make("UIListLayout", {
    FillDirection = Enum.FillDirection.Horizontal,
    SortOrder = Enum.SortOrder.LayoutOrder,
    Padding = UDim.new(0, 7),
}, skinTargetList)
local skinCardLayout = skinCard.LayoutOrder
skinTargetArea.LayoutOrder = skinCardLayout
skinCard.LayoutOrder = skinCardLayout + 1
local skinTargetButtons = {}
local function refreshSkinPlayerCards()
    for _, child in ipairs(skinTargetList:GetChildren()) do
        if child ~= skinTargetLayout then child:Destroy() end
    end
    skinTargetButtons = {}
    local candidates = {}
    for _, plr in ipairs(Players:GetPlayers()) do
        if plr ~= player then candidates[#candidates + 1] = plr end
    end
    table.sort(candidates, function(a, b) return a.Name:lower() < b.Name:lower() end)
    if #candidates == 0 then
        local empty = frame(skinTargetList, {
            Size = UDim2.fromOffset(112, 96),
            BackgroundColor3 = THEME.card,
        })
        addCorner(empty, 7)
        label(empty, "Sem jogadores", {
            Size = UDim2.fromScale(1, 1),
            TextSize = 11,
            TextColor3 = THEME.muted,
            TextXAlignment = Enum.TextXAlignment.Center,
        })
        selectedSkinPlayer = nil
        updateSkinPreview(nil)
        return
    end
    for index, target in ipairs(candidates) do
        local card = button(skinTargetList, {
            Size = UDim2.fromOffset(92, 98),
            BackgroundColor3 = THEME.card,
            BackgroundTransparency = 0,
            LayoutOrder = index,
        })
        addCorner(card, 7)
        local stroke = addStroke(card, target.Name == selectedSkinPlayer and THEME.accent or THEME.stroke, 1.4, 0.1)
        local portrait = make("ImageLabel", {
            Position = UDim2.fromOffset(8, 5),
            Size = UDim2.fromOffset(76, 70),
            BackgroundColor3 = THEME.window,
            BorderSizePixel = 0,
            Image = "",
            ScaleType = Enum.ScaleType.Crop,
        }, card)
        addCorner(portrait, 6)
        local playerLabel = label(card, target.DisplayName, {
            Position = UDim2.fromOffset(2, 77),
            Size = UDim2.new(1, -4, 0, 16),
            TextSize = 10,
            TextColor3 = target.Name == selectedSkinPlayer and THEME.accent or THEME.text,
            TextXAlignment = Enum.TextXAlignment.Center,
            TextTruncate = Enum.TextTruncate.AtEnd,
        })
        task.spawn(function()
            local okThumb, imageUrl = pcall(function()
                return Players:GetUserThumbnailAsync(target.UserId, Enum.ThumbnailType.AvatarThumbnail, Enum.ThumbnailSize.Size100x100)
            end)
            if okThumb and portrait.Parent then portrait.Image = imageUrl end
        end)
        skinTargetButtons[target.Name] = { stroke = stroke, label = playerLabel }
        track(card.Activated:Connect(function()
            selectedSkinPlayer = target.Name
            for name, parts in pairs(skinTargetButtons) do
                local selected = name == target.Name
                parts.stroke.Color = selected and THEME.accent or THEME.stroke
                parts.label.TextColor3 = selected and THEME.accent or THEME.text
            end
            updateSkinPreview(target.Name)
        end))
    end
    if not selectedSkinPlayer or not findPlayerByName(selectedSkinPlayer) then
        selectedSkinPlayer = candidates[1].Name
        updateSkinPreview(selectedSkinPlayer)
    else
        updateSkinPreview(selectedSkinPlayer)
    end
end
track(Players.PlayerAdded:Connect(function()
    task.defer(refreshSkinPlayerCards)
end))
track(Players.PlayerRemoving:Connect(function(leaving)
    if selectedSkinPlayer == leaving.Name then selectedSkinPlayer = nil end
    task.defer(refreshSkinPlayerCards)
end))
addButton(temas, "Atualizar lista de jogadores", THEME.text, refreshSkinPlayerCards)
addButton(temas, "Atualizar prévia da skin", THEME.text, function()
    updateSkinPreview(selectedSkinPlayer)
end)
refreshSkinPlayerCards()
local function copyReplicatedAppearance(sourceCharacter, destinationCharacter, destinationHumanoid)
    if not sourceCharacter or not destinationCharacter or not destinationHumanoid then
        return false, "Personagem de origem ou destino indisponível."
    end

    local appearanceClasses = {
        Accessory = true,
        Shirt = true,
        Pants = true,
        ShirtGraphic = true,
        BodyColors = true,
        CharacterMesh = true,
    }
    local clones = {}
    for _, item in ipairs(sourceCharacter:GetChildren()) do
        if appearanceClasses[item.ClassName] then
            local ok, clone = pcall(function() return item:Clone() end)
            if ok and clone then
                clones[#clones + 1] = clone
            end
        end
    end

    local sourceHead = sourceCharacter:FindFirstChild("Head")
    local destinationHead = destinationCharacter:FindFirstChild("Head")
    local faceClones = {}
    if sourceHead and destinationHead then
        for _, decal in ipairs(sourceHead:GetChildren()) do
            if decal:IsA("Decal") and decal.Name:lower() == "face" then
                local ok, clone = pcall(function() return decal:Clone() end)
                if ok and clone then faceClones[#faceClones + 1] = clone end
            end
        end
    end

    if #clones == 0 and #faceClones == 0 then
        return false, "A aparência atual não foi replicada no personagem."
    end

    for _, item in ipairs(destinationCharacter:GetChildren()) do
        if appearanceClasses[item.ClassName] then
            pcall(function() item:Destroy() end)
        end
    end
    if destinationHead then
        for _, decal in ipairs(destinationHead:GetChildren()) do
            if decal:IsA("Decal") and decal.Name:lower() == "face" then
                pcall(function() decal:Destroy() end)
            end
        end
    end

    local applied = 0
    for _, clone in ipairs(clones) do
        local inserted = false
        if clone:IsA("Accessory") then
            local ok = pcall(function() destinationHumanoid:AddAccessory(clone) end)
            inserted = ok
            if not inserted then
                inserted = pcall(function() clone.Parent = destinationCharacter end)
            end
        else
            inserted = pcall(function() clone.Parent = destinationCharacter end)
        end
        if inserted then
            applied = applied + 1
        else
            pcall(function() clone:Destroy() end)
        end
    end
    if destinationHead then
        for _, clone in ipairs(faceClones) do
            local inserted = pcall(function() clone.Parent = destinationHead end)
            if inserted then applied = applied + 1 end
        end
    end
    return applied > 0, applied
end

local function applyDescriptionFallback(target, destinationHumanoid)
    local sourceHumanoid = target.Character and target.Character:FindFirstChildOfClass("Humanoid")
    local description
    if sourceHumanoid then
        local ok, result = pcall(function()
            return sourceHumanoid:GetAppliedDescription()
        end)
        if ok then description = result end
    end
    if not description then
        local ok, result = pcall(function()
            return Players:GetHumanoidDescriptionFromUserIdAsync(target.UserId)
        end)
        if ok then description = result end
    end
    if not description then
        return false, "Não consegui obter a descrição da aparência."
    end

    local lastError = "Nenhum método de aplicação disponível."
    for _, methodName in ipairs({
        "ApplyDescriptionReset",
        "ApplyDescription",
        "ApplyDescriptionResetAsync",
        "ApplyDescriptionAsync",
    }) do
        local method = destinationHumanoid[methodName]
        if type(method) == "function" then
            local ok, err = pcall(function()
                return method(destinationHumanoid, description)
            end)
            if ok then return true, methodName end
            lastError = tostring(err)
        end
    end
    return false, lastError
end

addButton(temas, "Copiar skin selecionada", THEME.accent, function()
    local target = findPlayerByName(selectedSkinPlayer)
    if not target then
        notify("Skin", "Selecione um jogador válido primeiro.")
        return
    end
    task.spawn(function()
        local sourceCharacter = target.Character
        local destinationCharacter = player.Character
        local destinationHumanoid = destinationCharacter and destinationCharacter:FindFirstChildOfClass("Humanoid")
        if not sourceCharacter or not destinationCharacter or not destinationHumanoid then
            notify("Skin", "Aguarde os dois personagens carregarem e tente novamente.")
            return
        end

        local copied, result = copyReplicatedAppearance(sourceCharacter, destinationCharacter, destinationHumanoid)
        if copied then
            notify("Skin", "Skin atual copiada localmente (" .. tostring(result) .. " itens).")
            return
        end

        local fallbackOk, fallbackResult = applyDescriptionFallback(target, destinationHumanoid)
        if fallbackOk then
            notify("Skin", "Skin aplicada pela descrição do avatar (" .. tostring(fallbackResult) .. ").")
        else
            notify("Skin", "Falha ao copiar: " .. tostring(fallbackResult or result))
        end
    end)
end)
updateSkinPreview(selectedSkinPlayer)

local scanner = createTab("Scanner", "box", "Diagnóstico.")
addButton(scanner, "Diagnóstico de jogadores", THEME.text, function() Diag.report() end)
addToggle(scanner, "Mostrar no console (F9)", false, function(on) Config.apply("scannerLog", on) Config.apply("scannerCapture", on) end)

local tela = createTab("Tela", "eye", "Desempenho e câmera.")
addToggle(tela, "Limite de 120 FPS", false, function(on) Config.apply("fps120", on) end)
addToggle(tela, "FPS máximo (teto 1000)", false, function(on) Config.apply("fpsMax", on) end)
addToggle(tela, "Efeito tela Wide", false, function(on) Config.apply("screenStretchEnabled", on) end)
addSlider(tela, "Intensidade Wide (FOV)", 70, 120, 100, 1, "°", function(v) Config.apply("screenStretchFov", v) end)

local config = createTab("Config", "gear", "Janela e sistema.")
addToggle(config, "HUD de status no topo", true, function(on) Config.apply("hud", on) end)
addToggle(config, "Notificações", true, function(on) Config.apply("notifications", on) end)
addToggle(config, "Modo Compacto", false, function(on)
	compact = on
	fitWindow(false)
end)
addSlider(config, "Tamanho da bolha", 48, 72, 56, 1, "px", function(v)
	bubble.Size = UDim2.fromOffset(v, v)
end)
addToggle(config, "Mostrar bolha flutuante", true, function(on)
	bubble.Visible = on
end)
addButton(config, "Centralizar janela", THEME.text, function()
	fitWindow(true)
end)
addButton(config, "Descarregar UI", THEME.danger, unload)

-- =====================
-- ABA INFO: dados da licença e contador regressivo
-- =====================
local info = createTab("Info", "info", "Informações da licença Sousa Mods.")
local infoCard = frame(info, {
    Size = UDim2.new(1, 0, 0, 182),
	BackgroundColor3 = THEME.card,
	LayoutOrder = 1,
})
addCorner(infoCard, 9)
addStroke(infoCard, THEME.stroke, 1, 0.3)
addGradient(infoCard, THEME.card, THEME.bg, 90)

label(infoCard, "LICENÇA SOUSA MODS", {
	Position = UDim2.fromOffset(13, 10),
	Size = UDim2.new(1, -26, 0, 20),
	FontFace = FONT.bold,
	TextSize = 14,
	TextColor3 = THEME.accent,
})
local infoKeyValue = label(infoCard, "KEY: aguardando validação", {
	Position = UDim2.fromOffset(13, 39),
	Size = UDim2.new(1, -26, 0, 20),
	TextSize = 12,
	TextTruncate = Enum.TextTruncate.AtEnd,
})
local infoStatusValue = label(infoCard, "STATUS: não validada", {
	Position = UDim2.fromOffset(13, 64),
	Size = UDim2.new(1, -26, 0, 20),
	TextSize = 12,
	TextColor3 = THEME.muted,
})
local infoExpiryValue = label(infoCard, "VALIDADE: --", {
	Position = UDim2.fromOffset(13, 89),
	Size = UDim2.new(1, -26, 0, 20),
	TextSize = 12,
	TextColor3 = THEME.muted,
})
local infoRemainingValue = label(infoCard, "TEMPO RESTANTE: --:--:--", {
    Position = UDim2.fromOffset(13, 116),
    Size = UDim2.new(1, -26, 0, 24),
    TextSize = 14,
    FontFace = FONT.bold,
    TextColor3 = Color3.fromRGB(255, 211, 125),
})
local infoAccessValue = label(infoCard, "ACESSO: aguardando validação", {
    Position = UDim2.fromOffset(13, 145),
    Size = UDim2.new(1, -26, 0, 25),
    TextSize = 11,
    TextColor3 = THEME.muted,
    TextTruncate = Enum.TextTruncate.AtEnd,
})

local infoHelpCard = frame(info, {
	Size = UDim2.new(1, 0, 0, 66),
	BackgroundColor3 = THEME.card,
	LayoutOrder = 2,
})
addCorner(infoHelpCard, 9)
addStroke(infoHelpCard, THEME.stroke, 1, 0.45)
label(infoHelpCard, "A licença é consultada no keys.json do GitHub.", {
	Position = UDim2.fromOffset(13, 8),
	Size = UDim2.new(1, -26, 0, 20),
	FontFace = FONT.bold,
	TextColor3 = THEME.text,
})
label(infoHelpCard, "O contador atualiza a cada segundo.", {
	Position = UDim2.fromOffset(13, 33),
	Size = UDim2.new(1, -26, 0, 18),
	TextSize = 11,
	TextColor3 = THEME.muted,
})

local function formatKeyCountdown(seconds)
	seconds = math.max(0, math.floor(seconds))
	local hours = math.floor(seconds / 3600)
	local minutes = math.floor((seconds % 3600) / 60)
	local secs = seconds % 60
	return string.format("%02d:%02d:%02d", hours, minutes, secs)
end

local function permissionSummary()
    if type(LicenseState.permissions) ~= "table" then return "ACESSO: completo" end
    local enabled = {}
    for name, value in pairs(LicenseState.permissions) do
        if type(name) == "string" and value == true then
            enabled[#enabled + 1] = name
        elseif type(name) == "number" and type(value) == "string" then
            enabled[#enabled + 1] = value
        end
    end
    table.sort(enabled)
    if #enabled == 0 then return "ACESSO: nenhuma função liberada" end
    return "ACESSO: " .. table.concat(enabled, ", ")
end

local function refreshLicenseInfo()
    if not LicenseState.valid then
        infoAccessValue.Text = "ACESSO: aguardando validação"
        infoKeyValue.Text = "KEY: aguardando validação"
		infoStatusValue.Text = "STATUS: não validada"
		infoStatusValue.TextColor3 = THEME.muted
		infoExpiryValue.Text = "VALIDADE: --"
		infoRemainingValue.Text = "TEMPO RESTANTE: --:--:--"
		infoRemainingValue.TextColor3 = THEME.muted
		return false
	end

	infoKeyValue.Text = "KEY: " .. tostring(LicenseState.key or "--")
    infoStatusValue.Text = "STATUS: ATIVA"
    infoStatusValue.TextColor3 = THEME.success
    infoAccessValue.Text = permissionSummary()
    infoAccessValue.TextColor3 = THEME.muted

    if not LicenseState.expiresAt then
		infoExpiryValue.Text = "VALIDADE: VITALÍCIA"
		infoRemainingValue.Text = "TEMPO RESTANTE: VITALÍCIO"
		infoRemainingValue.TextColor3 = THEME.success
		return false
	end

	local remaining = LicenseState.expiresAt - os.time()
	infoExpiryValue.Text = "VENCE EM: " .. os.date("%d/%m/%Y %H:%M:%S", LicenseState.expiresAt)
	if remaining <= 0 then
		infoStatusValue.Text = "STATUS: EXPIRADA"
		infoStatusValue.TextColor3 = THEME.danger
		infoRemainingValue.Text = "TEMPO RESTANTE: 00:00:00"
		infoRemainingValue.TextColor3 = THEME.danger
		return true
	end

	infoRemainingValue.Text = "TEMPO RESTANTE: " .. formatKeyCountdown(remaining)
	infoRemainingValue.TextColor3 = Color3.fromRGB(255, 211, 125)
	return false
end

-- Atualiza o contador a cada segundo e verifica alterações remotas a cada minuto.
task.spawn(function()
	local nextRemoteCheck = os.clock() + 60
	while alive do
		local expired = refreshLicenseInfo()
        if expired then
            LicenseState.valid = false
            FeatureAccess.active = false
            FeatureAccess.permissions = nil
            notify("Sousa Mods", "Sua licença expirou. A interface será fechada.")
			task.wait(1)
			if alive then unload() end
			break
		end

		if LicenseState.valid and os.clock() >= nextRemoteCheck then
			local valid, message, reason = validarKey(LicenseState.key)
			if not valid and reason ~= "network" then
				refreshLicenseInfo()
				notify("Licença revogada", message or "A key não está mais ativa.")
				task.wait(1)
				if alive then unload() end
				break
			end
			nextRemoteCheck = os.clock() + 60
		end
		task.wait(1)
	end
end)

-- =====================
-- VALIDAÇÃO + ABRIR PAINEL
-- Bloco final de validação e abertura do painel.
-- =====================
local function abrirPainel()
	if not alive then return end
	keyFrame.Visible = false
	bubble.Visible = true
	profileCard.Visible = true
	mainFrame.Visible = true
end

local validating = false
track(validateBtn.Activated:Connect(function()
	if not alive or validating then return end
	validating = true
	local ok, msg = validarKey(keyBox.Text)
	if ok then
        statusLabel.Text = msg or "OK"
        statusLabel.TextColor3 = THEME.success
        refreshLicenseInfo()
        if refreshTabAccess then refreshTabAccess() end
        task.delay(0.15, function()
            if alive then
                if refreshTabAccess then refreshTabAccess() end
                abrirPainel()
            end
        end)
	else
		statusLabel.Text = msg or "Key inválida."
		statusLabel.TextColor3 = THEME.danger
		validating = false
	end
end))

-- =====================
-- INIT
-- =====================
selectTab("Temas")
fitWindow(true)

end)
notify("Sousa Mods v" .. VERSION, uiOk and "Carregado com interface." or "Falha ao abrir a interface.")

end

local ok, err = xpcall(main, function(e)
    return tostring(e) .. "\n" .. tostring(debug.traceback())
end)
if not ok then
    warn("[Sousa Mods] ERRO AO CARREGAR: " .. tostring(err))
end
