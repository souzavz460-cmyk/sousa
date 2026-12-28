--[[
    SOUSA MODS v1.17  (Luau, executor)
    Versão sem Aimbot. ESP e seleção do Silent com processamento independente.
    Correções herdadas: fallback de rigs, isolamento por jogador, alcance ilimitado e
    busca de visibilidade sem limite fixo de seis candidatos.
    Correção 1.16.1: box estável ancorada no root corporal, sem projeção dos cantos de
    acessórios/partes atravessando o plano da câmera; tolerância curta a respawn/carregamento.
    Mantém o modo Wide por FOV e o limite de FPS da versão 1.16.
    Novidades 1.17: Anti-recoil (não calibrado, reage a tiros do Triggerbot/Caça), Munição
    infinita (melhor esforço, só funciona se a Tool guardar a munição num Value local) e
    Caça automática (teleporta de um jogador válido pro próximo, aponta a câmera e força o
    Silent + Triggerbot ligados enquanto dura, restaurando o estado anterior ao desligar).
    Novidades 1.13: botão de Diagnóstico de jogadores na aba Scanner (mostra, pra cada
    jogador do servidor, se a ESP esconde ou o Silent ignora e por quê: sem char/root,
    time, amigo, forcefield ou distância) e polish visual (gradientes na janela e nos cards).

    · UI v2 (Luau puro, foco mobile) + lógica do v1.17 preservada
    · Fly: modo Híbrido (anda e anima normal, só a altura é controlada) ou Livre (voo completo)
    · Triggerbot, Silent Aim (FireServer / Raycast / FindPartOnRay / Mouse.Hit),
      com aprendizado inicial de remote e seleção manual pelo Scanner
    · ESP: box (cantos/completa), vida, nome, distância, tracer, skeleton, chams
    · Fly com o ANALÓGICO NATIVO do Roblox (ControlModule:GetMoveVector)
      + botões ▲▼ (ou Espaço / Shift no PC)
    · Speed, teleport, tools, scanner de remotes separado, HUD, config salva, Unload limpo
]]

local genv = (type(getgenv) == "function" and getgenv()) or _G

local Boot = { gui = nil, label = nil }

local function guiCandidates()
	local out, seen = {}, {}
	local function add(parent)
		if parent and not seen[parent] then
			seen[parent] = true
			out[#out + 1] = parent
		end
	end
	pcall(function()
		if type(gethui) == "function" then add(gethui()) end
	end)
	pcall(function()
		local players = game:GetService("Players")
		local lp = players.LocalPlayer
		if lp then add(lp:FindFirstChildOfClass("PlayerGui") or lp:WaitForChild("PlayerGui", 5)) end
	end)
	pcall(function() add(game:GetService("CoreGui")) end)
	return out
end

local function bootStatus(message, isError)
	local ok = pcall(function()
		if not Boot.gui or not Boot.gui.Parent then
			for _, parent in ipairs(guiCandidates()) do
				local success, gui = pcall(function()
					local g = Instance.new("ScreenGui")
					g.Name = "SousaModsBootStatus"
					g.ResetOnSpawn = false
					g.IgnoreGuiInset = true
					g.DisplayOrder = 10001
					g.Parent = parent
					return g
				end)
				if success and gui then
					Boot.gui = gui
					local panel = Instance.new("Frame")
					panel.Name = "Status"
					panel.AnchorPoint = Vector2.new(0.5, 0)
					panel.Position = UDim2.new(0.5, 0, 0, 8)
					panel.Size = UDim2.fromOffset(340, 42)
					panel.BackgroundColor3 = Color3.fromRGB(18, 20, 27)
					panel.BorderSizePixel = 0
					panel.Parent = gui
					local corner = Instance.new("UICorner")
					corner.CornerRadius = UDim.new(0, 8)
					corner.Parent = panel
					local label = Instance.new("TextLabel")
					label.Name = "Message"
					label.BackgroundTransparency = 1
					label.Position = UDim2.fromOffset(10, 4)
					label.Size = UDim2.new(1, -20, 1, -8)
					label.Font = Enum.Font.Code
					label.TextSize = 12
					label.TextWrapped = true
					label.TextColor3 = Color3.fromRGB(120, 255, 180)
					label.Text = tostring(message)
					label.Parent = panel
					Boot.label = label
					break
				end
			end
		end
		if Boot.label and Boot.label.Parent then
			Boot.label.Text = tostring(message)
			Boot.label.TextColor3 = isError and Color3.fromRGB(255, 125, 125) or Color3.fromRGB(120, 255, 180)
		end
	end)
	return ok and Boot.gui ~= nil
end

local function fatal(msg)
	msg = tostring(msg)
	warn("[Sousa Mods] ERRO AO CARREGAR: " .. msg)
	bootStatus("SOUSA MODS - ERRO AO CARREGAR\n" .. string.sub(msg, 1, 700), true)
	for _, parent in ipairs(guiCandidates()) do
		local ok = pcall(function()
			local sg = Instance.new("ScreenGui")
			sg.Name = "SousaModsError"
			sg.ResetOnSpawn = false
			sg.IgnoreGuiInset = true
			sg.DisplayOrder = 10000
			sg.Parent = parent
			local panel = Instance.new("Frame")
			panel.Size = UDim2.new(1, -30, 0, 220)
			panel.Position = UDim2.fromOffset(15, 15)
			panel.BackgroundColor3 = Color3.fromRGB(40, 0, 0)
			panel.BorderSizePixel = 0
			panel.Parent = sg
			local lbl = Instance.new("TextLabel")
			lbl.Size = UDim2.new(1, -20, 1, -20)
			lbl.Position = UDim2.fromOffset(10, 10)
			lbl.BackgroundTransparency = 1
			lbl.TextColor3 = Color3.fromRGB(255, 150, 150)
			lbl.TextSize = 12
			lbl.Font = Enum.Font.Code
			lbl.TextWrapped = true
			lbl.TextXAlignment = Enum.TextXAlignment.Left
			lbl.TextYAlignment = Enum.TextYAlignment.Top
			lbl.Text = "[Sousa Mods] Erro ao carregar:\n\n" .. string.sub(msg, 1, 1600)
			lbl.Parent = panel
			task.delay(45, function() pcall(function() sg:Destroy() end) end)
		end)
		if ok then return end
	end
end

local function main()

local Players           = game:GetService("Players")
local RunService        = game:GetService("RunService")
local UserInputService  = game:GetService("UserInputService")
local Workspace         = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService      = game:GetService("TweenService")
local HttpService       = game:GetService("HttpService")
local Lighting          = game:GetService("Lighting")

local LocalPlayer = Players.LocalPlayer
if not LocalPlayer then
	Players:GetPropertyChangedSignal("LocalPlayer"):Wait()
	LocalPlayer = Players.LocalPlayer
end

local VERSION = "1.17"
local BRAND = "Sousa Mods"
local unpack = table.unpack or unpack
local function pack(...) return { n = select("#", ...), ... } end
local function isFn(f) return type(f) == "function" end
local function clamp(v, lo, hi)
	if v < lo then return lo elseif v > hi then return hi end
	return v
end

-- ============================================================
-- Capacidades do executor (tudo opcional, nada é assumido)
-- ============================================================
local Env = { dead = false }
local Cap = {
	gethui            = isFn(gethui),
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

local FPSControl = { original = nil, changed = false }
if Cap.getFpsCap then
	local ok, value = pcall(getfpscap)
	if ok and type(value) == "number" and value > 0 then
		FPSControl.original = value
	end
end
function FPSControl.set120(enabled)
	if not Cap.setFpsCap then
		return false, "Este executor não oferece setfpscap."
	end
	local target = enabled and 120 or (FPSControl.original or 60)
	local ok, err = pcall(setfpscap, target)
	if not ok then
		return false, tostring(err)
	end
	FPSControl.changed = enabled and true or false
	return true, target
end
function FPSControl.restore()
	if FPSControl.changed and Cap.setFpsCap then
		pcall(setfpscap, FPSControl.original or 60)
		FPSControl.changed = false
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
			if Env.notifyError then pcall(Env.notifyError, tag, tostring(e)) end
		end
	end
	return ok
end

-- ============================================================
-- Configuração (fonte única de verdade; a UI lê e grava aqui)
-- ============================================================
local touch = UserInputService.TouchEnabled
local DEFAULTS = {
	-- filtros de alvo (valem para Silent e Triggerbot)
	tgtTeamCheck = true, tgtIgnoreFF = true, tgtIgnoreFriends = false, tgtMaxDist = 0,
	fovCenter = "Screen",
	-- triggerbot
	trigEnabled = false, trigDelay = 0.05, trigRate = 8, trigMaxDist = 600,
	trigToolOnly = true, trigMethod = "Tool",
	-- silent aim
	silentEnabled = false, silentPart = "Head", silentFov = 200, silentHitChance = 100,
	silentPredict = 0, silentWallCheck = true, silentShowFov = true, silentMarker = true,
	silentRaycast = true, silentFindPart = true, silentMouse = true, silentRemote = true,
	silentRemoteFormat = "Auto", silentHookMethod = "Namecall",
	-- anti-recoil, munição infinita e caça automática (teleport + silent + trigger)
	noRecoilEnabled = false, noRecoilStrength = 0.6,
	infiniteAmmoEnabled = false, infiniteAmmoValue = 999,
	huntEnabled = false, huntDelay = 4, huntDistance = 6,
	-- esp
	espEnabled = false, espBox = true, espBoxStyle = "Corners", espHealth = true,
	espName = true, espDist = true, espTracer = false, espTracerFrom = "Bottom",
	espSkeleton = false, espChams = false, espTeams = true, espTeamColor = false,
	espVisCheck = false, espColor = Color3.fromRGB(0, 255, 140),
	espVisColor = Color3.fromRGB(255, 80, 80), espMaxDist = 0, espTextSize = 13,
	-- movimento
	speedEnabled = false, speedValue = 60, speedMode = "WalkSpeed", speedRamp = 0,
	speedSprintKey = "None", speedSprintMult = 1.5,
	flyEnabled = false, flyMode = "Híbrido", flySpeed = 80, flyStyle = "Camera", flyGyro = true,
	flyShowButtons = touch, flyKey = "None", flyHybridSpeed = 40, flyHybridHover = true,
	-- scanner
	scannerCapture = false, scannerLog = false,
	-- interface
	menuKey = "RightShift", hud = true, notifications = true, fps120 = false, screenStretchEnabled = false, screenStretchFov = 100,
	accent = Color3.fromRGB(240, 52, 10), moveButtons = false,
	uiScale = 1.0, uiBubbleSize = 56, uiShowBubble = true,
}
local CFG = {}
for k, v in pairs(DEFAULTS) do CFG[k] = v end
local NOSAVE = { moveButtons = true }

local ScreenStretch = { enabled = false, states = setmetatable({}, { __mode = "k" }) }
function ScreenStretch.apply()
	if not ScreenStretch.enabled then return false end
	local cam = Workspace.CurrentCamera
	if not cam then return false end
	if not ScreenStretch.states[cam] then
		ScreenStretch.states[cam] = { fov = cam.FieldOfView }
	end
	local target = clamp(tonumber(CFG.screenStretchFov) or 100, 70, 120)
	local ok = pcall(function() cam.FieldOfView = target end)
	return ok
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

local function espParts(plr)
	local char = plr and plr.Character
	if not char or not char:IsA("Model") or not char.Parent then return nil end
	local hum = char:FindFirstChildOfClass("Humanoid") or char:FindFirstChildWhichIsA("Humanoid", true)
	if hum and hum.Health <= 0 then return nil end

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

local function colorHex(c)
	return string.format("#%02x%02x%02x",
		math.floor(c.R * 255 + 0.5), math.floor(c.G * 255 + 0.5), math.floor(c.B * 255 + 0.5))
end

local function pathOf(inst)
	local ok, p = pcall(function() return inst:GetFullName() end)
	return ok and p or tostring(inst)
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
				old.speedEnabled = false; old.espBox = false; old.espChams = false
				old.espName = false; old.scannerEnabled = false
			end
		end
		genv[g] = nil
	end
	local names = { "SousaModsError", "SousaModsUI", "SousaModsOverlay",
	                "ZeroHubError", "ZeroScannerUI", "ZeroAimBtn", "ZeroFov", "ZeroFlyUI",
	                "ZeroESP", "ZeroHud", "ZeroHubUI", "ZeroHubOverlay", "Rayfield" }
	local parents = {}
	pcall(function() parents[#parents + 1] = game:GetService("CoreGui") end)
	if Cap.gethui then pcall(function() parents[#parents + 1] = gethui() end) end
	pcall(function() parents[#parents + 1] = LocalPlayer:FindFirstChildOfClass("PlayerGui") end)
	for _, p in ipairs(parents) do
		for _, n in ipairs(names) do
			pcall(function()
				local guard = 0
				local o = p:FindFirstChild(n)
				while o and guard < 6 do
					o:Destroy()
					guard = guard + 1
					o = p:FindFirstChild(n)
				end
			end)
		end
	end
end

-- ============================================================
-- SOUSA MODS UI V2 (interface completa + integração com lógica 1.17)
-- ============================================================
local THEME = {
	window    = Color3.fromRGB(8, 12, 28),
	sidebar   = Color3.fromRGB(4, 8, 21),
	bg        = Color3.fromRGB(2, 3, 12),
	card      = Color3.fromRGB(22, 28, 45),
	cardHover = Color3.fromRGB(34, 42, 66),
	stroke    = Color3.fromRGB(38, 46, 72),
	text      = Color3.fromRGB(228, 231, 238),
	muted     = Color3.fromRGB(126, 134, 158),
	accent    = Color3.fromRGB(240, 52, 10),
	purple    = Color3.fromRGB(139, 86, 255),
	danger    = Color3.fromRGB(235, 70, 90),
	success   = Color3.fromRGB(94, 224, 148),
}

local LAYOUT = {
	width = 440, height = 352,
	compactWidth = 372, compactHeight = 296,
	sidebar = 82, tabHeight = 64,
}

local FAMILY = Font.fromEnum(Enum.Font.RobotoCondensed).Family
local FONT = {
	regular = Font.new(FAMILY, Enum.FontWeight.Regular),
	bold = Font.new(FAMILY, Enum.FontWeight.Bold),
}
local WHITE = Color3.new(1, 1, 1)

local uiAlive = true
local uiConnections = {}
local function uiTrack(conn)
	table.insert(uiConnections, conn)
	return conn
end

local function trim(s)
	return (tostring(s or ""):gsub("^%s+", ""):gsub("%s+$", ""))
end

local function validarKey(input)
	local k = trim(input)
	if #k == 0 then
		return false, "Digite uma key antes de validar."
	end
	return true, "Key aceita."
end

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

local function tween(obj, time, goal, style, direction)
	TweenService:Create(obj, TweenInfo.new(
		time,
		style or Enum.EasingStyle.Quad,
		direction or Enum.EasingDirection.Out
	), goal):Play()
end

local UI = {
	controls = {},
	visible = false,
	moveMode = false,
	toastN = 0,
	overlay = nil,
	gui = nil,
	main = nil,
	bubble = nil,
	toasts = nil,
	hud = nil,
	hudLabel = nil,
	notify = nil,
	setVisible = nil,
}

local function guiParent()
	for _, parent in ipairs(guiCandidates()) do
		local probe
		local ok = pcall(function()
			probe = Instance.new("ScreenGui")
			probe.Name = "SousaModsParentProbe"
			probe.Parent = parent
		end)
		if ok and probe and probe.Parent then
			pcall(function() probe:Destroy() end)
			return parent
		end
		pcall(function() if probe then probe:Destroy() end end)
	end
	error("Não foi possível criar ScreenGui em gethui, PlayerGui ou CoreGui. Confira as permissões do executor.")
end

local function getGuiRoot()
	return UI.gui
end

local screenGui = make("ScreenGui", {
	Name = "SousaModsUI",
	ResetOnSpawn = false,
	IgnoreGuiInset = true,
	DisplayOrder = 50,
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
}, guiParent())
UI.gui = screenGui
Janitor.add(screenGui)

local overlayGui = make("ScreenGui", {
	Name = "SousaModsOverlay",
	ResetOnSpawn = false,
	IgnoreGuiInset = true,
	DisplayOrder = 49,
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
}, guiParent())
UI.overlay = overlayGui
Janitor.add(overlayGui)

local unload -- atribuído adiante após a definição da função unload()

local function uiUnload()
	if not uiAlive then return end
	uiAlive = false
	for i = #uiConnections, 1, -1 do
		local c = uiConnections[i]
		if c and c.Connected then
			c:Disconnect()
		end
		uiConnections[i] = nil
	end
	if screenGui and screenGui.Parent then
		screenGui:Destroy()
	end
	if overlayGui and overlayGui.Parent then
		overlayGui:Destroy()
	end
	if unload then
		unload()
	end
end

uiTrack(screenGui.Destroying:Connect(function()
	if uiAlive then
		uiAlive = false
		if unload then unload() end
	end
end))

local function makeDraggable(handle, target, onTap)
	handle.Active = true
	local dragging = false
	local moved = false
	local activeInput = nil
	local startPos = nil
	local startFramePos = nil

	uiTrack(handle.InputBegan:Connect(function(input)
		if not uiAlive then return end
		if input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch then
			dragging = true
			moved = false
			activeInput = input
			startPos = input.Position
			startFramePos = target.Position
		end
	end))

	uiTrack(UserInputService.InputChanged:Connect(function(input)
		if not uiAlive or not dragging then return end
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

	uiTrack(UserInputService.InputEnded:Connect(function(input)
		if not uiAlive or not dragging then return end
		if input == activeInput then
			dragging = false
			activeInput = nil
			if not moved and onTap then
				onTap()
			end
		end
	end))
end

local releases = {}
local sliding = nil

local function isPress(input)
	return input.UserInputType == Enum.UserInputType.MouseButton1
		or input.UserInputType == Enum.UserInputType.Touch
end

local function onHold(obj, down, up)
	uiTrack(obj.InputBegan:Connect(function(input)
		if uiAlive and isPress(input) then
			releases[input] = releases[input] or {}
			table.insert(releases[input], up)
			down(input)
		end
	end))
end

uiTrack(UserInputService.InputEnded:Connect(function(input)
	local list = releases[input]
	if list then
		releases[input] = nil
		if uiAlive then
			for _, up in ipairs(list) do up() end
		end
	end
end))

uiTrack(UserInputService.InputChanged:Connect(function(input)
	if not uiAlive or not sliding then return end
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
	addStroke(body, THEME.stroke, 1, 0.2)
	return root, body, make("UIScale", {}, root)
end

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
-- COMPONENTES V2
-- =====================
local closeDropdown = nil

local function addToggle(page, text, default, callback, flag)
	local state = default == true
	local row = button(page, {
		Size = UDim2.new(1, 0, 0, 44),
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
	addGradient(onFill, THEME.purple, THEME.accent, 0)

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

	local function applyState(nextState, quiet)
		state = nextState and true or false
		if flag then CFG[flag] = state end
		tween(knob, 0.22, {
			Position = UDim2.new(0, state and 23 or 3, 0.5, 0),
			BackgroundColor3 = state and WHITE or THEME.muted,
		}, Enum.EasingStyle.Back)
		tween(onFill, 0.16, { BackgroundTransparency = state and 0 or 1 })
		if callback and not quiet then callback(state) end
	end

	uiTrack(row.Activated:Connect(function()
		applyState(not state, false)
	end))

	local ctl = {
		set = function(v, quiet) applyState(v, quiet) end,
		get = function() return state end,
	}
	if flag then UI.controls[flag] = ctl end
	return ctl
end

local function addDropdown(page, text, options, default, callback, flag)
	local ITEM, CLOSED = 40, 64
	local selected = default or options[1]
	local open = false

	local holder = frame(page, {
		Size = UDim2.new(1, 0, 0, CLOSED),
		BackgroundTransparency = 1,
		ClipsDescendants = true,
		LayoutOrder = #page:GetChildren(),
	})
	label(holder, text, { Position = UDim2.fromOffset(2, 0), Size = UDim2.new(1, -2, 0, 16) })

	local box = button(holder, { Position = UDim2.fromOffset(1, 19), Size = UDim2.new(1, -2, 0, 44) })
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

		uiTrack(item.Activated:Connect(function()
			if items[selected] then items[selected].TextColor3 = THEME.muted end
			selected = option
			if flag then CFG[flag] = option end
			itemText.TextColor3 = THEME.accent
			current.Text = option
			setOpen(false)
			if callback then callback(option) end
		end))
	end

	uiTrack(box.Activated:Connect(function()
		setOpen(not open)
	end))

	local ctl = {
		set = function(v, quiet)
			if items[selected] then items[selected].TextColor3 = THEME.muted end
			selected = v
			if flag then CFG[flag] = v end
			if items[v] then items[v].TextColor3 = THEME.accent end
			current.Text = tostring(v)
			if callback and not quiet then callback(v) end
		end,
		get = function() return selected end,
	}
	if flag then UI.controls[flag] = ctl end
	return ctl
end

local function addSlider(page, text, minVal, maxVal, default, step, suffix, callback, flag)
	local RADIUS = 9
	local decimals = #(tostring(step):match("%.(%d+)") or "")
	local value = math.clamp(default, minVal, maxVal)

	local row = frame(page, {
		Size = UDim2.new(1, 0, 0, 56),
		BackgroundTransparency = 1,
		LayoutOrder = #page:GetChildren(),
	})
	local title = label(row, "", {
		Position = UDim2.fromOffset(2, 0),
		Size = UDim2.new(1, -2, 0, 18),
		RichText = true,
	})
	local bar = button(row, {
		Position = UDim2.fromOffset(0, 20),
		Size = UDim2.new(1, 0, 0, 36),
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
	addGradient(fill, Color3.fromRGB(190, 32, 8), THEME.accent, 0)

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

	local function setVal(newValue, quiet)
		newValue = math.clamp(newValue, minVal, maxVal)
		local steps = math.floor((newValue - minVal) / step + 0.5)
		newValue = tonumber(string.format("%.4f", math.clamp(minVal + steps * step, minVal, maxVal)))
		local changed = newValue ~= value
		value = newValue
		if flag then CFG[flag] = value end
		render(false)
		if callback and not quiet and changed then callback(value) end
	end

	local function move(x)
		local width = math.max(bar.AbsoluteSize.X - 2 * RADIUS, 1)
		local rel = math.clamp((x - bar.AbsolutePosition.X - RADIUS) / width, 0, 1)
		local steps = math.floor(rel * (maxVal - minVal) / step + 0.5)
		local newValue = math.clamp(minVal + steps * step, minVal, maxVal)
		setVal(newValue, false)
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

	local ctl = {
		set = function(v, quiet) setVal(v, quiet) end,
		get = function() return value end,
	}
	if flag then UI.controls[flag] = ctl end
	return ctl
end

local function addButton(page, text, color, callback)
	local b = button(page, {
		Size = UDim2.new(1, 0, 0, 44),
		Text = text,
		TextColor3 = color,
		TextSize = 16,
		FontFace = FONT.bold,
		LayoutOrder = #page:GetChildren(),
	})
	addCorner(b, 6)
	addStroke(b, color, 1, 0.55)
	pressColor(b, THEME.card, THEME.cardHover)
	uiTrack(b.Activated:Connect(function()
		if callback then callback() end
	end))
	return b
end

-- =====================
-- 1. TELA DE KEY (V2)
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
uiTrack(keyCloseBtn.Activated:Connect(uiUnload))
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

uiTrack(keyBox.Focused:Connect(function()
	tween(inputStroke, 0.15, { Color = THEME.accent, Transparency = 0 })
end))
uiTrack(keyBox.FocusLost:Connect(function()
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
addGradient(validateBtn, THEME.purple, THEME.accent, 0)
label(validateBtn, "Validar", {
	Size = UDim2.fromScale(1, 1),
	FontFace = FONT.bold,
	TextSize = 17,
	TextColor3 = WHITE,
	TextXAlignment = Enum.TextXAlignment.Center,
})
pressScale(validateBtn)

-- =====================
-- 2. BOLHA FLUTUANTE (V2)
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
addGradient(addStroke(bubble, WHITE, 2.5, 0), THEME.purple, THEME.accent, 45)

local glow = frame(bubble, {
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.5),
	Size = UDim2.new(1, 8, 1, 8),
	BackgroundTransparency = 1,
})
addCorner(glow, 100)
addStroke(glow, THEME.purple, 4, 0.72)
pressScale(bubble)
UI.bubble = bubble

-- =====================
-- 3. PAINEL PRINCIPAL (V2)
-- =====================
local mainFrame, mainBody, mainScale = makeWindow("MainFrame", LAYOUT.width, LAYOUT.height)
mainFrame.ZIndex = 2
mainFrame.Visible = false
UI.main = mainFrame

local SIDE = LAYOUT.sidebar
local sidebar = frame(mainBody, { Size = UDim2.new(0, SIDE, 1, 0), BackgroundColor3 = THEME.sidebar })
addCorner(sidebar, 14)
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
	Size = UDim2.fromScale(1, 1),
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

local brand = label(sidebar, "SOUSA\nMODS", {
	AnchorPoint = Vector2.new(0.5, 1),
	Position = UDim2.new(0.5, 0, 1, -10),
	Size = UDim2.new(1, 0, 0, 28),
	FontFace = FONT.bold,
	TextSize = 12,
	TextColor3 = THEME.muted,
	TextXAlignment = Enum.TextXAlignment.Center,
	ZIndex = 2,
})

local header = frame(mainBody, {
	Position = UDim2.fromOffset(SIDE + 11, 10),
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

local pages = frame(mainBody, {
	Position = UDim2.fromOffset(SIDE + 1, 64),
	Size = UDim2.new(1, -(SIDE + 1), 1, -70),
	BackgroundTransparency = 1,
	ClipsDescendants = true,
})

-- HUD e Notificações acopladas ao ScreenGui do V2
UI.toasts = make("Frame", {
	Name = "Toasts",
	AnchorPoint = Vector2.new(1, 0),
	Position = UDim2.new(1, -12, 0, 10),
	Size = UDim2.new(0, 260, 0, 0),
	AutomaticSize = Enum.AutomaticSize.Y,
	BackgroundTransparency = 1,
	ZIndex = 10,
}, screenGui)
make("UIListLayout", {
	SortOrder = Enum.SortOrder.LayoutOrder,
	Padding = UDim.new(0, 6),
}, UI.toasts)

UI.hud = make("Frame", {
	Name = "HUD",
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.new(0.5, 0, 0, 6),
	Size = UDim2.fromOffset(0, 24),
	AutomaticSize = Enum.AutomaticSize.X,
	BackgroundColor3 = THEME.bg,
	BackgroundTransparency = 0.25,
	BorderSizePixel = 0,
	Visible = CFG.hud,
	ZIndex = 8,
}, screenGui)
addCorner(UI.hud, 12)
addStroke(UI.hud, THEME.stroke, 1, 0.3)
make("UIPadding", {
	PaddingLeft = UDim.new(0, 12),
	PaddingRight = UDim.new(0, 12),
}, UI.hud)
UI.hudLabel = label(UI.hud, "", {
	Size = UDim2.fromOffset(0, 24),
	AutomaticSize = Enum.AutomaticSize.X,
	RichText = true,
	TextSize = 12,
	FontFace = FONT.bold,
	TextXAlignment = Enum.TextXAlignment.Center,
})

function UI.notify(title, msg, dur, force)
	if CFG.notifications == false and not force then return end
	if not UI.toasts or not uiAlive then return end
	UI.toastN = UI.toastN + 1
	local toast = frame(UI.toasts, {
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundColor3 = THEME.window,
		LayoutOrder = UI.toastN,
	})
	addCorner(toast, 8)
	addStroke(toast, THEME.accent, 1, 0.2)
	make("UIPadding", {
		PaddingLeft = UDim.new(0, 12),
		PaddingRight = UDim.new(0, 10),
		PaddingTop = UDim.new(0, 8),
		PaddingBottom = UDim.new(0, 8),
	}, toast)
	make("UIListLayout", {
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, 2),
	}, toast)
	label(toast, tostring(title), {
		Size = UDim2.new(1, 0, 0, 16),
		FontFace = FONT.bold,
		TextSize = 13,
		TextColor3 = THEME.accent,
		LayoutOrder = 1,
	})
	label(toast, tostring(msg or ""), {
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		TextWrapped = true,
		TextColor3 = THEME.muted,
		TextSize = 12,
		LayoutOrder = 2,
	})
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

-- =====================
-- ABAS (V2)
-- =====================
local tabs = {}
local tabCount = 0
local currentTab = nil

local function selectTab(name)
	local tab = tabs[name]
	if not uiAlive or not tab or tab == currentTab then return end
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
end

local function createTab(name, icon, desc)
	local y = 8 + tabCount * LAYOUT.tabHeight
	tabCount = tabCount + 1

	local tabBtn = button(tabList, {
		Position = UDim2.fromOffset(0, y),
		Size = UDim2.new(1, 0, 0, LAYOUT.tabHeight),
		BackgroundColor3 = THEME.bg,
		BackgroundTransparency = 1,
		ZIndex = 2,
	})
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
		y = y, desc = desc, page = page, button = tabBtn,
		title = title, paint = paint, headerIcon = headerIcon,
	}
	tabList.CanvasSize = UDim2.fromOffset(0, y + LAYOUT.tabHeight + 4)
	uiTrack(tabBtn.Activated:Connect(function()
		selectTab(name)
	end))
	return page
end

-- =====================
-- RESPONSIVO, ABRIR E FECHAR (V2)
-- =====================
local compact = false

local function fitWindow(recenter)
	local screen = screenGui.AbsoluteSize
	if screen.X < 1 then return end
	local w = math.min(compact and LAYOUT.compactWidth or LAYOUT.width, screen.X - 16)
	local h = math.min(compact and LAYOUT.compactHeight or LAYOUT.height, screen.Y - 24)

	tween(mainFrame, 0.2, { Size = UDim2.fromOffset(w, h) })
	headerDesc.Visible = w >= 400
	headerDivider.Visible = w >= 400
	brand.Visible = h >= 310

	if recenter then
		mainFrame.Position = UDim2.fromScale(0.5, 0.5)
		bubble.Position = UDim2.new(0, 44, 0.5, 0)
	end
end

uiTrack(screenGui:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
	fitWindow(true)
end))

local panelOpen = false
local panelToken = 0

uiTrack(mainFrame:GetPropertyChangedSignal("Visible"):Connect(function()
	if uiAlive and mainFrame.Visible then
		panelOpen = true
		UI.visible = true
		mainScale.Scale = 0.9
		tween(mainScale, 0.25, { Scale = 1 }, Enum.EasingStyle.Back)
	elseif uiAlive and not mainFrame.Visible then
		panelOpen = false
		UI.visible = false
	end
end))

local function setPanel(open)
	if not uiAlive or open == panelOpen then return end
	panelOpen = open
	UI.visible = open
	panelToken = panelToken + 1
	local token = panelToken

	if open then
		mainFrame.Visible = true
		tween(mainScale, 0.25, { Scale = 1 }, Enum.EasingStyle.Back)
	else
		tween(mainScale, 0.14, { Scale = 0.85 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		task.delay(0.14, function()
			if uiAlive and token == panelToken then
				mainFrame.Visible = false
			end
		end)
	end
end
UI.setVisible = setPanel

uiTrack(minBtn.Activated:Connect(function()
	setPanel(false)
end))
uiTrack(unloadBtn.Activated:Connect(uiUnload))
makeDraggable(bubble, bubble, function()
	setPanel(not panelOpen)
end)

uiTrack(UserInputService.InputBegan:Connect(function(input, gpe)
	if not uiAlive or gpe then return end
	if inputMatches(input, CFG.menuKey) and keyFrame.Visible == false then
		setPanel(not panelOpen)
	end
end))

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
		local model = inst:FindFirstAncestorOfClass("Model")
		if not model then return nil end
		local plr = Players:GetPlayerFromCharacter(model)
		if not plr then return nil end
		local char = targetParts(plr)
		if char then return plr, char end
		return nil
	end
end

-- ============================================================
-- Diagnóstico por jogador
-- ============================================================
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
		UI.notify("Diagnóstico", "Nenhum outro jogador no servidor agora.", 4, true)
		return
	end
	UI.notify("Diagnóstico (F9 pro detalhe)", #lines .. " jogador(es) listado(s), " .. hidden .. " com algum filtro ativo.", 7, true)
end

-- ============================================================
-- Elementos visuais restantes e Triggerbot (sem Aimbot)
-- ============================================================
local Overlay = {}
local Trig = { since = nil, last = 0, vim = nil, vimTried = false }
local NoRecoil = { lastFireTime = 0, basePitch = nil }
function NoRecoil.onFire()
	NoRecoil.lastFireTime = os.clock()
end

function Overlay.build()
	local function circle(color)
		local f = make("Frame", {
			Name = "Fov",
			AnchorPoint = Vector2.new(0.5, 0.5),
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			Visible = false,
			Size = UDim2.fromOffset(100, 100),
		}, UI.overlay)
		addCorner(f, 100)
		return f, addStroke(f, color, 1.5, 0)
	end
	local function dot(color)
		local f = make("Frame", {
			Name = "Mark",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Size = UDim2.fromOffset(10, 10),
			BackgroundColor3 = color,
			BorderSizePixel = 0,
			Visible = false,
		}, UI.overlay)
		addCorner(f, 100)
		addStroke(f, Color3.fromRGB(0, 0, 0), 1.5, 0)
		return f
	end
	Overlay.silentCircle, Overlay.silentStroke = circle(Color3.fromRGB(255, 120, 120))
	Overlay.silentDot = dot(Color3.fromRGB(255, 90, 90))
end

function Overlay.update()
	if not Overlay.silentCircle or not Overlay.silentDot then return end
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

function Trig.getVim()
	if not Trig.vimTried then
		Trig.vimTried = true
		local ok, v = pcall(function() return game:GetService("VirtualInputManager") end)
		if ok then Trig.vim = v end
	end
	return Trig.vim
end

function Trig.fire()
	NoRecoil.onFire()
	if CFG.trigMethod == "Tool" then
		local tool = equippedTool()
		if tool then
			pcall(function() tool:Activate() end)
			return
		end
	end
	if Cap.mouse1click then
		pcall(mouse1click)
		return
	end
	local vim = Trig.getVim()
	if vim then
		local c = Targeting.center(CFG.fovCenter)
		pcall(function() vim:SendMouseButtonEvent(c.X, c.Y, 0, true, game, 0) end)
		task.delay(0.03, function()
			pcall(function() vim:SendMouseButtonEvent(c.X, c.Y, 0, false, game, 0) end)
		end)
	end
end

function Trig.step()
	if not CFG.trigEnabled then
		Trig.since = nil
		return
	end
	if CFG.trigToolOnly and not equippedTool() then
		Trig.since = nil
		return
	end
	local cam = Workspace.CurrentCamera
	if not cam then return end
	local c = Targeting.center(CFG.fovCenter)
	local ray = cam:ViewportPointToRay(c.X, c.Y)
	local params = Targeting.rayParams
	params.FilterDescendantsInstances = Targeting.ignoreList()
	local hit = Workspace:Raycast(ray.Origin, ray.Direction * CFG.trigMaxDist, params)
	local plr = hit and Targeting.enemyOfInstance(hit.Instance)
	if not plr then
		Trig.since = nil
		return
	end
	local now = os.clock()
	if not Trig.since then Trig.since = now end
	if now - Trig.since >= CFG.trigDelay and now - Trig.last >= 1 / math.max(CFG.trigRate, 1) then
		Trig.last = now
		Trig.fire()
	end
end

function NoRecoil.step(dt)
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

local InfAmmo = {}
local AMMO_VALUE_NAMES = { "Ammo", "Bullets", "Clip", "CurrentAmmo", "AmmoInClip", "Magazine", "MagAmmo", "ClipAmmo", "Rounds" }
function InfAmmo.step()
	if not CFG.infiniteAmmoEnabled then return end
	local tool = equippedTool()
	if not tool then return end
	local target = tonumber(CFG.infiniteAmmoValue) or 999
	for i = 1, #AMMO_VALUE_NAMES do
		local v = tool:FindFirstChild(AMMO_VALUE_NAMES[i])
		if v and (v:IsA("IntValue") or v:IsA("NumberValue")) and v.Value < target then
			pcall(function() v.Value = target end)
		end
	end
end

local Hunt = {
	enabled = false, list = {}, idx = 0, current = nil, since = 0, lastListRefresh = 0,
	savedSilent = nil, savedTrig = nil,
}

function Hunt.setToggle(flag, value)
	local ctl = UI.controls and UI.controls[flag]
	if ctl then ctl.set(value, true) else CFG[flag] = value end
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
	if Scan.learn then
		UI.notify("Aprender", "Já existe um aprendizado em andamento.", 3)
		return
	end
	if not Cap.canHook then
		UI.notify("Aprender", "Executor sem hookmetamethod/getnamecallmethod/checkcaller.", 6, true)
		return
	end
	if not Hooks.ensureNamecall() then
		UI.notify("Aprender", "Não foi possível instalar o hook do Scanner.", 6, true)
		return
	end
	local L = { kind = kind, phase = "baseline", baseline = {}, hits = {} }
	Scan.learn = L
	UI.notify("Aprendendo " .. kind, "Fique parado 2s e NÃO atire ainda...", 3)
	task.delay(2, function()
		if Scan.learn ~= L then return end
		L.phase = "act"
		if kind == "fire" then
			UI.notify("Agora!", "Atire algumas vezes (6s).", 5)
		else
			UI.notify("Agora!", "Troque de arma/item algumas vezes (6s).", 5)
		end
		task.delay(6, function() Scan.finishLearn(L) end)
	end)
end

function Scan.finishLearn(L)
	if Scan.learn ~= L then return end
	Scan.learn = nil
	local best, bestN = nil, 0
	for remote, n in pairs(L.hits) do
		if n > bestN then best, bestN = remote, n end
	end
	if best then
		if L.kind == "fire" then Silent.fireRemote = best else Silent.equipRemote = best end
		UI.notify("Remote detectado", pathOf(best) .. " (" .. bestN .. "x)", 7)
	else
		UI.notify("Nada detectado",
			"Nenhum remote novo apareceu. O jogo pode usar Raycast/Mouse (já cobertos) ou tente de novo.", 7)
	end
end

function Silent.apply()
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
Overlay.silentTarget = function() return Silent.target end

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
			if Scan.capture or Scan.learn then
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
	UI.notify("Hook falhou", "Não consegui hookar __namecall neste executor.", 6, true)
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
		UI.notify("Silent (Função)", "Falha ao instalar hookfunction: " .. tostring(err), 7, true)
	end
	return Hooks.funcInstalled
end

function Silent.refreshHooks()
	if not CFG.silentEnabled then return end

	if CFG.silentHookMethod == "Namecall" then
		if not Cap.canHook then
			UI.notify("Silent (Namecall)", "Este executor não expõe hookmetamethod/getnamecallmethod/checkcaller.", 7, true)
		else
			Hooks.ensureNamecall()
		end
	else
		if not (Cap.hookfunc and Cap.checkcaller) then
			UI.notify("Silent (Função)", "Este executor não expõe hookfunction/checkcaller.", 7, true)
		else
			Hooks.ensureFunctionHooks()
		end
	end

	if CFG.silentMouse then
		if not Cap.hook then
			UI.notify("Silent (Mouse)", "Mouse.Hit/Target requer hookmetamethod (__index).", 6, true)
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
-- ESP (frames na tela: funciona em qualquer executor, sem Drawing API)
-- ============================================================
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

	local function espFrame(parent)
		local f = Instance.new("Frame")
		f.BorderSizePixel = 0
		f.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
		f.Visible = false
		f.Parent = parent
		return f
	end

	local function espLabel(parent, anchorY)
		return make("TextLabel", {
			BackgroundTransparency = 1,
			Font = Enum.Font.GothamBold,
			TextSize = 13,
			TextColor3 = Color3.fromRGB(255, 255, 255),
			TextStrokeTransparency = 0.3,
			TextStrokeColor3 = BLACK,
			Size = UDim2.fromOffset(220, 16),
			AnchorPoint = Vector2.new(0.5, anchorY),
			Visible = false,
			Text = "",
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
		o.shadow = espFrame(UI.overlay)
		o.shadow.BackgroundTransparency = 1
		addStroke(o.shadow, BLACK, 3, 0)
		o.box = espFrame(UI.overlay)
		o.box.BackgroundTransparency = 1
		o.boxStroke = addStroke(o.box, CFG.espColor, 1.5, 0)
		o.hpBg = espFrame(UI.overlay)
		o.hpBg.BackgroundColor3 = BLACK
		o.hpBg.BackgroundTransparency = 0.35
		o.hpFill = espFrame(UI.overlay)
		o.name = espLabel(UI.overlay, 1)
		o.info = espLabel(UI.overlay, 0)
		o.tracer = espFrame(UI.overlay)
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
				for i = 1, 8 do o.corners[i] = espFrame(UI.overlay) end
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

		if CFG.espTracer then
			local fx, fy = vs.X * 0.5, vs.Y
			if CFG.espTracerFrom == "Center" then fy = vs.Y * 0.5
			elseif CFG.espTracerFrom == "Top" then fy = 0 end
			o.tracer.BackgroundColor3 = color
			setLine(o.tracer, fx, fy, cx, y + h, 1.5)
		else
			o.tracer.Visible = false
		end

		if CFG.espSkeleton then
			local bones = char:FindFirstChild("UpperTorso") and R15 or R6
			if not o.bones then o.bones = {} end
			for i = 1, #bones do
				local f = o.bones[i]
				if not f then
					f = espFrame(UI.overlay)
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

-- ============================================================
-- Movimento: Speed, Fly com o analógico NATIVO do Roblox, Teleport
-- ============================================================
local Move = { origSpeed = setmetatable({}, { __mode = "k" }), curSpeed = nil, sprintHeld = false }
local Fly = {
	bv = nil, bg = nil, hum = nil, controls = nil, loading = false, lastTry = -10,
	up = false, down = false, btnUp = nil, btnDown = nil,
}

function Move.speedStep(dt)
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

function Fly.buildButtons()
	local function mkBtn(txt, pos, flag)
		local b = button(screenGui, {
			Size = UDim2.fromOffset(58, 58),
			Position = pos,
			BackgroundColor3 = THEME.accent,
			BackgroundTransparency = 0.45,
			Text = txt,
			FontFace = FONT.bold,
			TextSize = 22,
			TextColor3 = WHITE,
			Visible = false,
			ZIndex = 6,
		})
		addCorner(b, 100)
		addStroke(b, THEME.accent, 2, 0)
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
	local vis = UI.moveMode or (CFG.flyEnabled and CFG.flyShowButtons)
	if Fly.btnUp then Fly.btnUp.Visible = vis and true or false end
	if Fly.btnDown then Fly.btnDown.Visible = vis and true or false end
end

function Fly.bindInputs()
	Janitor.connect(UserInputService.InputBegan, function(input, gpe)
		if gpe then return end
		if inputMatches(input, CFG.flyKey) and UI.controls.flyEnabled then
			UI.controls.flyEnabled.set(not CFG.flyEnabled)
		end
	end)
end

function Move.tpNearest()
	local char = LocalPlayer.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if not root then
		UI.notify("Teleport", "Seu personagem não está carregado.", 3)
		return
	end
	local best, bestD
	local list = Players:GetPlayers()
	for i = 1, #list do
		local c, _, r = targetParts(list[i])
		if c then
			local d = (r.Position - root.Position).Magnitude
			if not bestD or d < bestD then best, bestD = r, d end
		end
	end
	if not best then
		UI.notify("Teleport", "Nenhum inimigo válido encontrado.", 3)
		return
	end
	root.CFrame = best.CFrame * CFrame.new(0, 0, 4)
	UI.notify("Teleport", string.format("Teleportado (%d studs).", math.floor(bestD)), 3)
end

-- ============================================================
-- Armas: clonar Tools, equipar, equip remote
-- ============================================================
local Weapons = { idx = 0 }

function Weapons.cloneAll()
	local backpack = LocalPlayer:FindFirstChildOfClass("Backpack")
	if not backpack then
		UI.notify("Armas", "Backpack não encontrada.", 4)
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
		UI.notify("Armas", cloned .. " tool(s) clonada(s) de " .. found .. " encontrada(s).", 5)
	end)
end

function Weapons.equipNext()
	local char = LocalPlayer.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local backpack = LocalPlayer:FindFirstChildOfClass("Backpack")
	if not hum or not backpack then
		UI.notify("Armas", "Personagem ou Backpack indisponível.", 3)
		return
	end
	local tools = {}
	for _, t in ipairs(backpack:GetChildren()) do
		if t:IsA("Tool") then tools[#tools + 1] = t end
	end
	if #tools == 0 then
		UI.notify("Armas", "Backpack sem Tools.", 3)
		return
	end
	Weapons.idx = (Weapons.idx % #tools) + 1
	local tool = tools[Weapons.idx]
	pcall(function() hum:EquipTool(tool) end)
	UI.notify("Armas", "Equipada: " .. tool.Name, 2)
end

function Weapons.useEquipRemote()
	local remote = Silent.equipRemote
	if not remote then
		UI.notify("Armas", "Equip remote não definido. Use 'Aprender equip remote' ou escolha no Scanner.", 5)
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
	UI.notify("Armas", n .. " equip(s) enviado(s) para " .. remote.Name .. ".", 4)
end

-- ============================================================
-- Config (salvar/carregar), HUD, loops principais e Unload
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

function Config.apply(key, v)
	if key == "silentHookMethod" and v ~= "Namecall" and v ~= "Função" then
		v = "Namecall"
	end
	local ctl = UI.controls[key]
	if ctl then ctl.set(v) else CFG[key] = v end
end

function Config.save()
	if not Cap.fs then
		UI.notify("Config", "Seu executor não tem writefile/readfile.", 4, true)
		return
	end
	local out = {}
	for k in pairs(DEFAULTS) do
		if not NOSAVE[k] then out[k] = encodeValue(CFG[k]) end
	end
	local ok, err = pcall(function() writefile(FILE, HttpService:JSONEncode(out)) end)
	if ok then
		UI.notify("Config", "Salva em " .. FILE, 4, true)
	else
		UI.notify("Config", "Falhou ao salvar: " .. tostring(err), 5, true)
	end
end

function Config.load()
	if not Cap.fs then
		UI.notify("Config", "Seu executor não tem writefile/readfile.", 4, true)
		return
	end
	local okf, exists = pcall(isfile, FILE)
	if not okf or not exists then
		UI.notify("Config", "Nenhuma config salva ainda.", 4, true)
		return
	end
	local ok, data = pcall(function() return HttpService:JSONDecode(readfile(FILE)) end)
	if not ok or type(data) ~= "table" then
		UI.notify("Config", "Arquivo de config inválido.", 5, true)
		return
	end
	local n = 0
	for k, def in pairs(DEFAULTS) do
		if not NOSAVE[k] and data[k] ~= nil then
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
	UI.notify("Config", n .. " opções carregadas.", 4, true)
end

function Config.reset()
	for k, def in pairs(DEFAULTS) do
		if not NOSAVE[k] then Config.apply(k, def) end
	end
	UI.notify("Config", "Padrões restaurados.", 3, true)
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
	if not CFG.hud or not UI.hud or not UI.hudLabel then return end
	UI.hud.Visible = CFG.hud == true
	local acc = colorHex(THEME.accent)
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
		safe("fly", Fly.step, dt)
		safe("hunt", Hunt.step)
		safe("trigger", Trig.step)
		safe("norecoil", NoRecoil.step, dt)
		safe("flybuttons", Fly.updateButtons)
	end)
	Janitor.connect(RunService.Heartbeat, function(dt)
		safe("speed", Move.speedStep, dt)
		safe("infammo", InfAmmo.step)
		safe("hud", Hud.update, dt)
	end)
	Janitor.connect(Players.PlayerRemoving, function(p) ESP.remove(p) end)
end

unload = function()
	if Env.dead then return end
	Env.dead = true
	uiAlive = false
	Scan.learn = nil
	Scan.capture = false
	Silent.target = nil
	pcall(Hunt.stop, true)
	pcall(Fly.stop)
	pcall(Move.speedRestore)
	pcall(FPSControl.restore)
	pcall(ScreenStretch.setEnabled, false)
	pcall(ESP.clear)
	Janitor.clean()
	if type(genv.SousaMods) == "table" and genv.SousaMods.Unload == unload then genv.SousaMods = nil end
	warn("[Sousa Mods] descarregado.")
end

-- ============================================================
-- Conteúdo das abas na UI v2 (ligado às funções do v1.17)
-- ============================================================
local aimbot = createTab("Aimbot", "grid", "Em manutenção.")
addButton(aimbot, "Temporariamente indisponível", THEME.muted, function() end)

local trig = createTab("Trigger", "grid", "Controles de disparo.")
addToggle(trig, "Ativar Triggerbot", CFG.trigEnabled, function(on) end, "trigEnabled")
addSlider(trig, "Delay antes do tiro", 0, 0.5, CFG.trigDelay, 0.01, "s", function(v) end, "trigDelay")
addSlider(trig, "Cliques por segundo", 1, 20, CFG.trigRate, 1, "", function(v) end, "trigRate")
addSlider(trig, "Distância máxima", 50, 1500, CFG.trigMaxDist, 10, " studs", function(v) end, "trigMaxDist")
addToggle(trig, "Só com Tool equipada", CFG.trigToolOnly, function(on) end, "trigToolOnly")
addDropdown(trig, "Método de disparo", { "Tool", "Click" }, CFG.trigMethod, function(opt) end, "trigMethod")
addToggle(trig, "Ignorar aliados", CFG.tgtTeamCheck, function(on) end, "tgtTeamCheck")
addToggle(trig, "Ignorar ForceField", CFG.tgtIgnoreFF, function(on) end, "tgtIgnoreFF")
addToggle(trig, "Ignorar amigos", CFG.tgtIgnoreFriends, function(on) end, "tgtIgnoreFriends")
addSlider(trig, "Distância do alvo", 0, 50000, CFG.tgtMaxDist, 250, " studs", function(v) end, "tgtMaxDist")
addToggle(trig, "Ativar Caça automática", CFG.huntEnabled, function(on) end, "huntEnabled")
addSlider(trig, "Tempo por alvo", 1, 15, CFG.huntDelay, 0.5, "s", function(v) end, "huntDelay")
addSlider(trig, "Distância do teleport", 3, 30, CFG.huntDistance, 1, " studs", function(v) end, "huntDistance")

local silent = createTab("Silent", "grid", "Seleção e FOV.")
addToggle(silent, "Ativar Silent", CFG.silentEnabled, function(on) if on then Silent.onEnabled() end end, "silentEnabled")
addDropdown(silent, "Parte do corpo", { "Head", "Neck", "Chest", "Root", "Closest" }, CFG.silentPart, function(opt) end, "silentPart")
addSlider(silent, "FOV", 20, 800, CFG.silentFov, 10, "px", function(v) end, "silentFov")
addDropdown(silent, "Centro do FOV", { "Screen", "Mouse" }, CFG.fovCenter, function(opt) end, "fovCenter")
addSlider(silent, "Chance de acerto", 1, 100, CFG.silentHitChance, 1, "%", function(v) end, "silentHitChance")
addSlider(silent, "Predição", 0, 0.4, CFG.silentPredict, 0.01, "s", function(v) end, "silentPredict")
addToggle(silent, "Checar parede", CFG.silentWallCheck, function(on) end, "silentWallCheck")
addToggle(silent, "Mostrar círculo de FOV", CFG.silentShowFov, function(on) end, "silentShowFov")
addToggle(silent, "Marcador no alvo", CFG.silentMarker, function(on) end, "silentMarker")
addDropdown(silent, "Método de hook", { "Namecall", "Função" }, CFG.silentHookMethod, function(opt) Silent.refreshHooks() end, "silentHookMethod")
addToggle(silent, "Raycast", CFG.silentRaycast, function(on) end, "silentRaycast")
addToggle(silent, "FindPartOnRay", CFG.silentFindPart, function(on) end, "silentFindPart")
addToggle(silent, "Mouse.Hit / Target", CFG.silentMouse, function(on) Silent.refreshHooks() end, "silentMouse")
addToggle(silent, "Remote de tiro", CFG.silentRemote, function(on) end, "silentRemote")
addDropdown(silent, "Formato do remote", { "Auto", "Position", "Direction" }, CFG.silentRemoteFormat, function(opt) end, "silentRemoteFormat")
addButton(silent, "Aprender remote de tiro", THEME.text, function() Scan.startLearn("fire") end)
addButton(silent, "Ver fire remote atual", THEME.text, function()
	if Silent.fireRemote then
		UI.notify("Fire remote", pathOf(Silent.fireRemote), 6, true)
	else
		UI.notify("Fire remote", "Nenhum definido (Raycast e Mouse funcionam sem ele).", 5, true)
	end
end)
addButton(silent, "Limpar fire remote", THEME.danger, function()
	Silent.fireRemote = nil
	Silent.learnedOnce = false
	UI.notify("Fire remote", "Removido.", 4, true)
end)

local esp = createTab("ESP", "eye", "Elementos na tela.")
addToggle(esp, "Ativar ESP", CFG.espEnabled, function(on) end, "espEnabled")
addSlider(esp, "Distância máxima", 0, 50000, CFG.espMaxDist, 250, " studs", function(v) end, "espMaxDist")
addSlider(esp, "Tamanho do texto", 10, 20, CFG.espTextSize, 1, "px", function(v) end, "espTextSize")
addToggle(esp, "Mostrar aliados", CFG.espTeams, function(on) end, "espTeams")
addToggle(esp, "Box", CFG.espBox, function(on) end, "espBox")
addDropdown(esp, "Estilo do box", { "Corners", "Full" }, CFG.espBoxStyle, function(opt) end, "espBoxStyle")
addToggle(esp, "Barra de vida", CFG.espHealth, function(on) end, "espHealth")
addToggle(esp, "Nome", CFG.espName, function(on) end, "espName")
addToggle(esp, "Distância", CFG.espDist, function(on) end, "espDist")
addToggle(esp, "Tracer", CFG.espTracer, function(on) end, "espTracer")
addDropdown(esp, "Origem do tracer", { "Bottom", "Center", "Top" }, CFG.espTracerFrom, function(opt) end, "espTracerFrom")
addToggle(esp, "Skeleton", CFG.espSkeleton, function(on) end, "espSkeleton")
addToggle(esp, "Chams (Highlight)", CFG.espChams, function(on) end, "espChams")
addToggle(esp, "Usar cor do time", CFG.espTeamColor, function(on) end, "espTeamColor")
addToggle(esp, "Mudar cor se visível", CFG.espVisCheck, function(on) end, "espVisCheck")

local mover = createTab("Mover", "box", "Movimento e posição.")
addToggle(mover, "Ativar Fly", CFG.flyEnabled, function(on) if on then Fly.ensureControls() else Fly.stop() end end, "flyEnabled")
addDropdown(mover, "Modo do Fly", { "Híbrido", "Livre" }, CFG.flyMode, function(opt) end, "flyMode")
addToggle(mover, "Botões ▲ ▼ na tela", CFG.flyShowButtons, function(on) Fly.updateButtons() end, "flyShowButtons")
addSlider(mover, "Vel. vertical (Híbrido)", 5, 150, CFG.flyHybridSpeed, 5, "", function(v) end, "flyHybridSpeed")
addToggle(mover, "Pairar sem cair", CFG.flyHybridHover, function(on) end, "flyHybridHover")
addSlider(mover, "Velocidade do Fly (Livre)", 10, 300, CFG.flySpeed, 5, "", function(v) end, "flySpeed")
addDropdown(mover, "Direção do voo", { "Camera", "Horizontal" }, CFG.flyStyle, function(opt) end, "flyStyle")
addToggle(mover, "Alinhar com a câmera", CFG.flyGyro, function(on) end, "flyGyro")
addToggle(mover, "Ativar Speed", CFG.speedEnabled, function(on) if not on then Move.speedRestore() end end, "speedEnabled")
addDropdown(mover, "Modo da velocidade", { "WalkSpeed", "Velocity" }, CFG.speedMode, function(opt) Move.curSpeed = nil end, "speedMode")
addSlider(mover, "Velocidade alvo", 16, 250, CFG.speedValue, 1, "", function(v) end, "speedValue")
addSlider(mover, "Rampa de aceleração", 0, 3, CFG.speedRamp, 0.1, "s", function(v) end, "speedRamp")
addSlider(mover, "Multiplicador sprint", 1, 3, CFG.speedSprintMult, 0.1, "x", function(v) end, "speedSprintMult")
addButton(mover, "Teleportar mais próximo", THEME.text, Move.tpNearest)

local armas = createTab("Armas", "box", "Combate e Tools.")
addToggle(armas, "Anti-recoil", CFG.noRecoilEnabled, function(on) end, "noRecoilEnabled")
addSlider(armas, "Força do anti-recoil", 0.1, 1, CFG.noRecoilStrength, 0.05, "", function(v) end, "noRecoilStrength")
addToggle(armas, "Munição infinita", CFG.infiniteAmmoEnabled, function(on) end, "infiniteAmmoEnabled")
addSlider(armas, "Valor da munição", 50, 9999, CFG.infiniteAmmoValue, 50, "", function(v) end, "infiniteAmmoValue")
addButton(armas, "Clonar Tools", THEME.text, Weapons.cloneAll)
addButton(armas, "Equipar próxima Tool", THEME.text, Weapons.equipNext)
addButton(armas, "Aprender equip remote", THEME.text, function() Scan.startLearn("equip") end)
addButton(armas, "Equipar via remote", THEME.text, Weapons.useEquipRemote)

local scanner = createTab("Scanner", "box", "Diagnóstico.")
addButton(scanner, "Diagnóstico de jogadores", THEME.text, Diag.report)
addToggle(scanner, "Capturar remotes", CFG.scannerCapture, function(v)
	Scan.capture = v
	if v then
		if Cap.canHook then
			Hooks.ensureNamecall()
		else
			UI.notify("Scanner", "Executor sem hookmetamethod/getnamecallmethod/checkcaller.", 7, true)
		end
	end
end, "scannerCapture")
addToggle(scanner, "Mostrar no console (F9)", CFG.scannerLog, function(on) end, "scannerLog")
addButton(scanner, "Listar todos os remotes", THEME.text, function()
	Scan.refreshAll(function()
		UI.notify("Scanner", #Scan.list .. " remote(s) catalogado(s).", 4, true)
	end)
end)

local tela = createTab("Tela", "eye", "Desempenho e câmera.")
addToggle(tela, "Limite de 120 FPS", CFG.fps120, function(enabled)
	local ok, result = FPSControl.set120(enabled)
	if not ok then
		UI.notify("120 FPS", tostring(result), 6, true)
		if enabled then
			task.defer(function()
				if UI.controls.fps120 then UI.controls.fps120.set(false, true) end
			end)
		end
	else
		UI.notify("120 FPS", enabled and "Limite configurado em 120 FPS." or ("Limite restaurado: " .. tostring(result) .. " FPS."), 4, true)
	end
end, "fps120")
addToggle(tela, "Efeito tela Wide", CFG.screenStretchEnabled, function(enabled)
	local ok, message = ScreenStretch.setEnabled(enabled)
	UI.notify("Tela Wide", message, 4, true)
	if not ok and enabled then
		task.defer(function()
			if UI.controls.screenStretchEnabled then UI.controls.screenStretchEnabled.set(false, true) end
		end)
	end
end, "screenStretchEnabled")
addSlider(tela, "Intensidade Wide (FOV)", 70, 120, CFG.screenStretchFov, 1, "°", function(value)
	ScreenStretch.setFov(value)
end, "screenStretchFov")

local config = createTab("Config", "gear", "Janela e sistema.")
addToggle(config, "HUD de status no topo", CFG.hud, function(on)
	if UI.hud then UI.hud.Visible = on end
end, "hud")
addToggle(config, "Notificações", CFG.notifications, function(on) end, "notifications")
addToggle(config, "Modo Compacto", compact, function(on)
	compact = on
	fitWindow(false)
end)
addSlider(config, "Tamanho da bolha", 48, 72, CFG.uiBubbleSize, 1, "px", function(v)
	CFG.uiBubbleSize = v
	bubble.Size = UDim2.fromOffset(v, v)
	bubble.TextSize = math.floor(v * 0.36)
end, "uiBubbleSize")
addToggle(config, "Mostrar bolha flutuante", CFG.uiShowBubble, function(on)
	CFG.uiShowBubble = on
	bubble.Visible = on
end, "uiShowBubble")
addButton(config, "Salvar config", THEME.text, Config.save)
addButton(config, "Carregar config", THEME.text, Config.load)
addButton(config, "Restaurar padrões", THEME.text, Config.reset)
addButton(config, "Centralizar janela", THEME.text, function()
	fitWindow(true)
end)
addButton(config, "Descarregar UI", THEME.danger, uiUnload)

-- =====================
-- [FIX] VALIDAÇÃO + ABRIR PAINEL (V2)
-- =====================
local function abrirPainel()
	if not uiAlive then return end
	keyFrame.Visible = false
	bubble.Visible = CFG.uiShowBubble ~= false
	setPanel(true)
end

local validating = false
uiTrack(validateBtn.Activated:Connect(function()
	if not uiAlive or validating then return end
	validating = true
	local ok, msg = validarKey(keyBox.Text)
	if ok then
		statusLabel.Text = msg or "OK"
		statusLabel.TextColor3 = THEME.success
		task.delay(0.15, function()
			if uiAlive then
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
-- INICIALIZAÇÃO
-- =====================
bootStatus("SOUSA MODS v1.17 - montando recursos...")
Env.notifyError = function(tag, e)
	UI.notify("Erro: " .. tag, string.sub(e, 1, 150), 6, true)
end
Overlay.build()
Fly.buildButtons()
Fly.bindInputs()
Move.bindInputs()
bootStatus("SOUSA MODS v1.17 - conectando atualizações...")
startLoops()
Fly.ensureControls()
genv.SousaMods = { Unload = uiUnload, Config = CFG, Version = VERSION }
selectTab("Trigger")
fitWindow(true)
UI.notify("Sousa Mods v" .. VERSION, "Interface V2 carregada.", 5, true)
bootStatus("SOUSA MODS v1.17 - CARREGADO. Menu pronto.")
task.delay(2, function() pcall(function() if Boot.gui then Boot.gui:Destroy() end end) end)

end

bootStatus("SOUSA MODS v1.17 - iniciando...")
warn("[Sousa Mods] v1.16: início da execução")
local ok, err = xpcall(main, function(e)
	return tostring(e) .. "\n" .. tostring(debug.traceback())
end)
if not ok then fatal(err) end
```[cite: 1, 2]
