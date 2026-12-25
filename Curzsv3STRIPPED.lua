local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")
local HttpService = game:GetService("HttpService")
local TextService = game:GetService("TextService")
local CoreGui = game:GetService("CoreGui")
local SoundService = game:GetService("SoundService")
local ContentProvider = game:GetService("ContentProvider")

local okEnv, env = pcall(function()
	return getfenv(1)
end)
if not okEnv or type(env) ~= "table" then
	env = {}
end
local okGenv, genv = pcall(function()
	return type(env.getgenv) == "function" and env.getgenv() or env
end)
if not okGenv or type(genv) ~= "table" then
	genv = env
end
local function exec(name)
	local ok, fn = pcall(function()
		return env[name] or genv[name]
	end)
	if ok and type(fn) == "function" then
		return fn
	end
	return nil
end
local writefile = exec("writefile")
local readfile = exec("readfile")
local isfile = exec("isfile")
local isfolder = exec("isfolder")
local makefolder = exec("makefolder")
local delfile = exec("delfile")
local listfiles = exec("listfiles")
local gethui = exec("gethui")
local mousemoverel = exec("mousemoverel")

do
	local previous = genv.CurzsV3UI
	if type(previous) == "table" and type(previous.Unload) == "function" then
		pcall(previous.Unload, previous)
	end
end

local LocalPlayer = Players.LocalPlayer
local WHITE = Color3.new(1, 1, 1)
local BLACK = Color3.new(0, 0, 0)

local Assets = {
	Background = "122952835362504",
	Logo = "95889853031767",
	SubTab = "98471112752809",
	NotifyIcon = "91599051711511",
	NotifySound = "18595195017",
	Main = "135962296175199",
	Player = "132353928218632",
	Visuals = "136812801080702",
	Misc = "92721198018554",
	Settings = "77932102403882",
}

local Fonts = {
	Gotham = { Enum.Font.GothamMedium, Enum.Font.GothamBold },
	SourceSans = { Enum.Font.SourceSansSemibold, Enum.Font.SourceSansBold },
	Nunito = { Enum.Font.Nunito, Enum.Font.Nunito },
	Ubuntu = { Enum.Font.Ubuntu, Enum.Font.Ubuntu },
	Roboto = { Enum.Font.Roboto, Enum.Font.Roboto },
	Jura = { Enum.Font.Jura, Enum.Font.Jura },
	TitilliumWeb = { Enum.Font.TitilliumWeb, Enum.Font.TitilliumWeb },
}

local FontNames = { "Gotham", "SourceSans", "Nunito", "Ubuntu", "Roboto", "Jura", "TitilliumWeb" }

local Theme = {
	Accent = Color3.fromRGB(110, 140, 255),
	Text = Color3.fromRGB(238, 241, 252),
	Box = Color3.fromRGB(10, 12, 22),
	Font = "Gotham",
	Dim = 0.4,
	Outline = WHITE,
	OutlineTrans = 0.86,
	OutlineThick = 1,
	Edge = WHITE,
	EdgeTrans = 0.9,
	BoxTrans = 0.35,
	Radius = 18,
	UIScale = 1,
	Wallpaper = true,
	Sound = true,
	Volume = 0.6,
	NotifyTime = 2.5,
}

local Library = {
	Flags = {},
	Setters = {},
	Updaters = {},
	Connections = {},
	OnUnload = {},
	NoRestore = {},
	Loading = false,
}

pcall(function()
	genv.CurzsV3UI = Library
end)

local IsMobile = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled and not UserInputService.MouseEnabled
Library.IsMobile = IsMobile

local Root = "curzsV3/" .. tostring(LocalPlayer.UserId)

local hasFS = type(writefile) == "function"
	and type(readfile) == "function"
	and type(isfile) == "function"
	and type(isfolder) == "function"
	and type(makefolder) == "function"

local memoryStore = {}
local Storage = {}

function Storage.init()
	if not hasFS then
		return
	end
	for _, path in ipairs({ "curzsV3", Root, Root .. "/configs", Root .. "/uiconfigs" }) do
		if not isfolder(path) then
			pcall(makefolder, path)
		end
	end
end

function Storage.write(path, data)
	if hasFS then
		return pcall(writefile, path, data)
	end
	memoryStore[path] = data
	return true
end

function Storage.read(path)
	if hasFS then
		if isfile(path) then
			local ok, data = pcall(readfile, path)
			if ok then
				return data
			end
		end
		return nil
	end
	return memoryStore[path]
end

function Storage.remove(path)
	if hasFS then
		if type(delfile) == "function" and isfile(path) then
			pcall(delfile, path)
		end
		return
	end
	memoryStore[path] = nil
end

function Storage.list(folder)
	folder = folder or "configs"
	local names = {}
	if hasFS then
		if type(listfiles) == "function" then
			local ok, files = pcall(listfiles, Root .. "/" .. folder)
			if ok then
				for _, file in ipairs(files) do
					local name = file:match("([^/\\]+)%.json$")
					if name then
						table.insert(names, name)
					end
				end
			end
		end
	else
		for path in pairs(memoryStore) do
			local name = path:match("/" .. folder .. "/([^/]+)%.json$")
			if name then
				table.insert(names, name)
			end
		end
	end
	table.sort(names)
	return names
end

local function encode(mode)
	local source = {}
	for flag, value in pairs(Library.Flags) do
		local isUI = flag:sub(1, 3) == "ui_"
		if not ((mode == "ui" and not isUI) or (mode == "noui" and isUI)) then
			source[flag] = value
		end
	end
	local out = {}
	for flag, value in pairs(source) do
		if typeof(value) == "Color3" then
			out[flag] = { __color = true, r = value.R, g = value.G, b = value.B }
		else
			out[flag] = value
		end
	end
	return HttpService:JSONEncode(out)
end

local function apply(json)
	local ok, data = pcall(HttpService.JSONDecode, HttpService, json)
	if not ok or type(data) ~= "table" then
		return false
	end
	Library.Loading = true
	for flag, value in pairs(data) do
		local setter = not Library.NoRestore[flag] and Library.Setters[flag]
		if setter then
			if type(value) == "table" and value.__color then
				value = Color3.new(value.r, value.g, value.b)
			end
			pcall(setter, value)
		end
	end
	Library.Loading = false
	return true
end

local function queueSave()
end

local function cleanName(text)
	text = tostring(text or ""):gsub("[^%w_%- ]", "")
	return text:match("^%s*(.-)%s*$")
end

function Library:SaveNow()
end

function Library:LoadAutosave()
	local data = Storage.read(Root .. "/settings.json")
	if data then
		apply(data)
	end
end

function Library:GetConfigs()
	return Storage.list()
end

function Library:SaveConfig(name)
	name = cleanName(name)
	if name == "" then
		return false
	end
	Storage.write(Root .. "/configs/" .. name .. ".json", encode("noui"))
	return true
end

function Library:LoadConfig(name)
	name = cleanName(name)
	if name == "" then
		return false
	end
	local data = Storage.read(Root .. "/configs/" .. name .. ".json")
	if not data or not apply(data) then
		return false
	end
	Library:SaveNow()
	return true
end

function Library:DeleteConfig(name)
	name = cleanName(name)
	if name == "" then
		return false
	end
	Storage.remove(Root .. "/configs/" .. name .. ".json")
	memoryStore[Root .. "/configs/" .. name .. ".json"] = nil
	return true
end

function Library:GetUIConfigs()
	return Storage.list("uiconfigs")
end

function Library:SaveUIConfig(name)
	name = cleanName(name)
	if name == "" then
		return false
	end
	Storage.write(Root .. "/uiconfigs/" .. name .. ".json", encode("ui"))
	return true
end

function Library:LoadUIConfig(name)
	name = cleanName(name)
	if name == "" then
		return false
	end
	local data = Storage.read(Root .. "/uiconfigs/" .. name .. ".json")
	if not data or not apply(data) then
		return false
	end
	Library:SaveNow()
	return true
end

function Library:DeleteUIConfig(name)
	name = cleanName(name)
	if name == "" then
		return false
	end
	Storage.remove(Root .. "/uiconfigs/" .. name .. ".json")
	memoryStore[Root .. "/uiconfigs/" .. name .. ".json"] = nil
	return true
end

local function new(class, props, parent)
	local inst = Instance.new(class)
	for key, value in pairs(props) do
		inst[key] = value
	end
	inst.Parent = parent
	return inst
end

local function corner(parent, radius)
	return new("UICorner", { CornerRadius = UDim.new(0, radius) }, parent)
end

local function stroke(parent, transparency, color, thickness)
	return new("UIStroke", {
		Color = color or WHITE,
		Transparency = transparency,
		Thickness = thickness or 1,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	}, parent)
end

local function tween(inst, time, props, style, direction)
	local t = TweenService:Create(
		inst,
		TweenInfo.new(time, style or Enum.EasingStyle.Quint, direction or Enum.EasingDirection.Out),
		props
	)
	t:Play()
	return t
end

local function set(inst, props, instant, time, style)
	if instant then
		for key, value in pairs(props) do
			inst[key] = value
		end
	else
		tween(inst, time or 0.2, props, style)
	end
end

local function lift(amount)
	return Theme.Box:Lerp(WHITE, amount)
end

local function sub()
	return Theme.Text:Lerp(Theme.Box, 0.45)
end

local function themed(fn)
	fn()
	table.insert(Library.Updaters, fn)
end

local refreshQueued = false
local function refresh()
	if refreshQueued then
		return
	end
	refreshQueued = true
	task.defer(function()
		refreshQueued = false
		for _, fn in ipairs(Library.Updaters) do
			pcall(fn)
		end
	end)
end

local function connect(signal, fn)
	local connection = signal:Connect(fn)
	table.insert(Library.Connections, connection)
	return connection
end

local function label(parent, text, size, bold, dim)
	local l = new("TextLabel", {
		BackgroundTransparency = 1,
		Text = text,
		TextSize = size,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
	}, parent)
	themed(function()
		l.Font = Fonts[Theme.Font][bold and 2 or 1]
		l.TextColor3 = dim and sub() or Theme.Text
	end)
	return l
end

local function isPress(input)
	return input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch
end

local function isMove(input)
	return input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch
end

local function drag(area, callback, began, ended)
	local active = false
	area.InputBegan:Connect(function(input)
		if isPress(input) then
			active = true
			if began then
				began()
			end
			callback(input.Position)
		end
	end)
	connect(UserInputService.InputChanged, function(input)
		if active and isMove(input) then
			callback(input.Position)
		end
	end)
	connect(UserInputService.InputEnded, function(input)
		if active and isPress(input) then
			active = false
			if ended then
				ended()
			end
		end
	end)
end

local function register(flag, default, setter)
	if not flag then
		return
	end
	Library.Flags[flag] = default
	Library.Setters[flag] = setter
end

local visTokens = setmetatable({}, { __mode = "k" })

local function rowVisible(r, height, state, instant, clip)
	visTokens[r] = (visTokens[r] or 0) + 1
	local token = visTokens[r]
	if state then
		r.Visible = true
		if instant then
			r.Size = UDim2.new(1, 0, 0, height)
			r.ClipsDescendants = clip
			return
		end
		r.ClipsDescendants = true
		tween(r, 0.38, { Size = UDim2.new(1, 0, 0, height) })
		task.delay(0.4, function()
			if visTokens[r] == token and r.Parent then
				r.ClipsDescendants = clip
			end
		end)
	else
		if instant then
			r.Size = UDim2.new(1, 0, 0, 0)
			r.Visible = false
			return
		end
		r.ClipsDescendants = true
		tween(r, 0.3, { Size = UDim2.new(1, 0, 0, 0) })
		task.delay(0.32, function()
			if visTokens[r] == token and r.Parent then
				r.Visible = false
			end
		end)
	end
end

local function protectGui(gui)
	local placed = pcall(function()
		gui.Parent = type(gethui) == "function" and gethui() or CoreGui
	end)
	if not placed or not gui.Parent then
		gui.Parent = LocalPlayer:WaitForChild("PlayerGui")
	end
end

local function parseBind(value)
	if typeof(value) == "EnumItem" then
		if value.EnumType == Enum.KeyCode then
			return { Kind = "Key", Value = value }
		elseif value.EnumType == Enum.UserInputType then
			return { Kind = "Mouse", Value = value }
		end
		return nil
	end
	if type(value) ~= "string" then
		return nil
	end
	local kind, name = value:match("^(%a+):(.+)$")
	if kind == "Key" then
		local ok, found = pcall(function()
			return Enum.KeyCode[name]
		end)
		if ok and found then
			return { Kind = "Key", Value = found }
		end
	elseif kind == "Mouse" then
		local ok, found = pcall(function()
			return Enum.UserInputType[name]
		end)
		if ok and found then
			return { Kind = "Mouse", Value = found }
		end
	elseif kind == "Wheel" then
		return { Kind = "Wheel", Value = name == "Up" and 1 or -1 }
	end
	return nil
end

local function bindToString(bind)
	if not bind then
		return "None"
	end
	if bind.Kind == "Key" then
		return "Key:" .. bind.Value.Name
	elseif bind.Kind == "Mouse" then
		return "Mouse:" .. bind.Value.Name
	end
	return "Wheel:" .. (bind.Value > 0 and "Up" or "Down")
end

local function bindLabel(bind)
	if not bind then
		return "None"
	end
	if bind.Kind == "Wheel" then
		return bind.Value > 0 and "WheelUp" or "WheelDown"
	end
	local name = bind.Value.Name
	if bind.Kind == "Mouse" then
		name = name:gsub("MouseButton", "MB")
		return name
	end
	if name ~= "Left" and name ~= "Right" then
		name = name:gsub("^Left", "L")
		name = name:gsub("^Right", "R")
	end
	name = name:gsub("Control", "Ctrl")
	return name
end

local function ripple(host, position)
	local size = math.max(host.AbsoluteSize.X, host.AbsoluteSize.Y) * 2.6
	local ring = new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(position.X - host.AbsolutePosition.X, position.Y - host.AbsolutePosition.Y),
		Size = UDim2.fromOffset(0, 0),
		BackgroundColor3 = Theme.Accent,
		BackgroundTransparency = 0.55,
		BorderSizePixel = 0,
		ZIndex = 2,
	}, host)
	corner(ring, 1000)
	tween(ring, 0.6, { Size = UDim2.fromOffset(size, size), BackgroundTransparency = 1 })
	task.delay(0.65, function()
		ring:Destroy()
	end)
end

local function buildPicker(parent, position, onChange)
	local h, s, v = 0, 0, 1

	local body = new("Frame", {
		Position = position,
		Size = UDim2.new(1, 0, 0, 148),
		BackgroundTransparency = 1,
	}, parent)

	local sv = new("Frame", {
		Size = UDim2.new(1, -30, 0, 114),
		BorderSizePixel = 0,
	}, body)
	corner(sv, 7)
	local whiteLayer = new("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = WHITE,
		BorderSizePixel = 0,
	}, sv)
	corner(whiteLayer, 7)
	new("UIGradient", { Transparency = NumberSequence.new(0, 1) }, whiteLayer)
	local blackLayer = new("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = BLACK,
		BorderSizePixel = 0,
	}, sv)
	corner(blackLayer, 7)
	new("UIGradient", {
		Rotation = 90,
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(1, 0),
		}),
	}, blackLayer)
	local svCursor = new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(12, 12),
		BackgroundTransparency = 1,
		ZIndex = 3,
	}, sv)
	corner(svCursor, 6)
	stroke(svCursor, 0, WHITE, 2)

	local hue = new("Frame", {
		Position = UDim2.new(1, -20, 0, 0),
		Size = UDim2.fromOffset(20, 114),
		BackgroundColor3 = WHITE,
		BorderSizePixel = 0,
	}, body)
	corner(hue, 7)
	local stops = {}
	for i = 0, 6 do
		table.insert(stops, ColorSequenceKeypoint.new(i / 6, Color3.fromHSV(i / 6, 1, 1)))
	end
	new("UIGradient", { Rotation = 90, Color = ColorSequence.new(stops) }, hue)
	local hueCursor = new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.new(1, 4, 0, 4),
		BackgroundColor3 = WHITE,
		BorderSizePixel = 0,
		ZIndex = 3,
	}, hue)
	corner(hueCursor, 2)
	stroke(hueCursor, 0.4, BLACK)

	local hex = new("TextBox", {
		Position = UDim2.fromOffset(0, 122),
		Size = UDim2.new(1, 0, 0, 26),
		BorderSizePixel = 0,
		Text = "",
		PlaceholderText = "#FFFFFF",
		ClearTextOnFocus = false,
		TextSize = 13,
	}, body)
	corner(hex, 7)
	local hexEdge = stroke(hex, 0.92)
	themed(function()
		hex.Font = Fonts[Theme.Font][1]
		hex.TextColor3 = Theme.Text
		hex.PlaceholderColor3 = sub()
		hex.BackgroundColor3 = lift(0.1)
		hex.BackgroundTransparency = 0.3
	end)
	hex.Focused:Connect(function()
		tween(hexEdge, 0.2, { Color = Theme.Accent, Transparency = 0.35 })
	end)

	local function toHex(color)
		return string.format(
			"#%02X%02X%02X",
			math.round(color.R * 255),
			math.round(color.G * 255),
			math.round(color.B * 255)
		)
	end

	local function render()
		local color = Color3.fromHSV(h, s, v)
		sv.BackgroundColor3 = Color3.fromHSV(h, 1, 1)
		svCursor.Position = UDim2.fromScale(s, 1 - v)
		hueCursor.Position = UDim2.fromScale(0.5, h)
		hex.Text = toHex(color)
		return color
	end
	render()

	local function commit()
		onChange(render())
	end

	local picker = {}
	function picker:Load(color)
		h, s, v = color:ToHSV()
		render()
	end

	drag(sv, function(position)
		s = math.clamp((position.X - sv.AbsolutePosition.X) / sv.AbsoluteSize.X, 0, 1)
		v = 1 - math.clamp((position.Y - sv.AbsolutePosition.Y) / sv.AbsoluteSize.Y, 0, 1)
		commit()
	end, function()
		tween(svCursor, 0.2, { Size = UDim2.fromOffset(16, 16) }, Enum.EasingStyle.Back)
	end, function()
		tween(svCursor, 0.25, { Size = UDim2.fromOffset(12, 12) }, Enum.EasingStyle.Back)
	end)
	drag(hue, function(position)
		h = math.clamp((position.Y - hue.AbsolutePosition.Y) / hue.AbsoluteSize.Y, 0, 0.999)
		commit()
	end)

	hex.FocusLost:Connect(function()
		tween(hexEdge, 0.25, { Color = WHITE, Transparency = 0.92 })
		local text = hex.Text:gsub("#", "")
		local n = #text == 6 and tonumber(text, 16)
		if n then
			h, s, v = Color3.fromRGB(math.floor(n / 65536) % 256, math.floor(n / 256) % 256, n % 256):ToHSV()
			commit()
		else
			render()
		end
	end)

	return picker
end

local function makeButton(parent, text, callback)
	local hover = false

	local b = new("Frame", { BorderSizePixel = 0, ClipsDescendants = true }, parent)
	corner(b, 9)
	local edge = stroke(b, 0.9)
	local press = new("UIScale", {}, b)

	local sheen = new("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = WHITE,
		BorderSizePixel = 0,
		ZIndex = 1,
	}, b)
	new("UIGradient", {
		Rotation = 90,
		Transparency = NumberSequence.new(0.86, 1),
	}, sheen)
	corner(sheen, 9)

	local caption = new("TextLabel", {
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Text = text,
		TextSize = 13,
		ZIndex = 3,
	}, b)

	local underline = new("Frame", {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.fromScale(0.5, 1),
		Size = UDim2.new(0, 0, 0, 2),
		BorderSizePixel = 0,
		ZIndex = 3,
	}, b)

	local hit = new("TextButton", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Text = "",
		AutoButtonColor = false,
		ZIndex = 5,
	}, b)

	themed(function()
		caption.Font = Fonts[Theme.Font][1]
		caption.TextColor3 = Theme.Text
		underline.BackgroundColor3 = Theme.Accent
		b.BackgroundColor3 = lift(hover and 0.14 or 0.08)
		b.BackgroundTransparency = 0.25
		edge.Color = hover and Theme.Accent or WHITE
		edge.Transparency = hover and 0.35 or 0.9
	end)

	hit.MouseEnter:Connect(function()
		hover = true
		tween(b, 0.2, { BackgroundColor3 = lift(0.14) })
		tween(edge, 0.2, { Color = Theme.Accent, Transparency = 0.35 })
		tween(underline, 0.35, { Size = UDim2.new(0.5, 0, 0, 2) })
	end)
	hit.MouseLeave:Connect(function()
		hover = false
		tween(b, 0.25, { BackgroundColor3 = lift(0.08) })
		tween(edge, 0.25, { Color = WHITE, Transparency = 0.9 })
		tween(underline, 0.25, { Size = UDim2.new(0, 0, 0, 2) })
		tween(press, 0.3, { Scale = 1 }, Enum.EasingStyle.Back)
	end)
	hit.InputBegan:Connect(function(input)
		if isPress(input) then
			tween(press, 0.08, { Scale = 0.97 })
			ripple(b, input.Position)
		end
	end)
	hit.InputEnded:Connect(function(input)
		if isPress(input) then
			tween(press, 0.35, { Scale = 1 }, Enum.EasingStyle.Back)
		end
	end)
	hit.MouseButton1Click:Connect(function()
		if callback then
			task.spawn(callback)
		end
	end)
	return b
end

local mobileGui
local mobileSlots = 0

function Library:MobileButton(title, imageId, handlers)
	if not mobileGui then
		mobileGui = new("ScreenGui", {
			Name = HttpService:GenerateGUID(false),
			ResetOnSpawn = false,
			IgnoreGuiInset = true,
			ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
			DisplayOrder = 997,
		})
		protectGui(mobileGui)
		table.insert(Library.OnUnload, function()
			if mobileGui then
				mobileGui:Destroy()
				mobileGui = nil
			end
		end)
	end
	mobileSlots += 1
	local view = workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize or Vector2.new(800, 400)
	local slot = mobileSlots - 1
	local btn = new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(view.X - 48 - math.floor(slot / 4) * 72, 60 + (slot % 4) * 84),
		Size = UDim2.fromOffset(54, 54),
		BackgroundTransparency = 0.25,
		BorderSizePixel = 0,
		Active = true,
	}, mobileGui)
	corner(btn, 27)
	local edge = stroke(btn, 0.4, WHITE, 2)
	local scale = new("UIScale", {}, btn)
	new("ImageLabel", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(34, 34),
		BackgroundTransparency = 1,
		Image = "rbxassetid://" .. imageId,
	}, btn)
	local caption = label(btn, title, 11, true)
	caption.AnchorPoint = Vector2.new(0.5, 0)
	caption.Position = UDim2.new(0.5, 0, 1, 2)
	caption.Size = UDim2.fromOffset(84, 14)
	caption.TextXAlignment = Enum.TextXAlignment.Center
	caption.TextStrokeTransparency = 0.6
	themed(function()
		btn.BackgroundColor3 = Theme.Box
	end)

	local object = { Frame = btn }
	local active = false
	function object:SetVisible(state)
		btn.Visible = state
	end
	function object:SetActive(state)
		active = state
		tween(edge, 0.2, { Color = state and Theme.Accent or WHITE, Transparency = state and 0 or 0.4 })
	end
	function object:Destroy()
		btn:Destroy()
	end
	object:SetVisible(true)


	local current, pressedAt, startPos, startOffset, dragging = nil, 0, Vector2.zero, Vector2.zero, false
	btn.InputBegan:Connect(function(input)
		if not isPress(input) or current then
			return
		end
		current = input
		pressedAt = os.clock()
		startPos = Vector2.new(input.Position.X, input.Position.Y)
		startOffset = Vector2.new(btn.Position.X.Offset, btn.Position.Y.Offset)
		dragging = false
		if handlers.IsHold and handlers.IsHold() and handlers.Down then
			handlers.Down()
		end
	end)
	connect(UserInputService.InputChanged, function(input)
		if not current or not isMove(input) then
			return
		end
		local pos = Vector2.new(input.Position.X, input.Position.Y)
		if not dragging then
			if os.clock() - pressedAt >= 0.45 and (pos - startPos).Magnitude > 10 then
				dragging = true
				startPos = pos
				if handlers.IsHold and handlers.IsHold() and handlers.Up then
					handlers.Up()
				end
				tween(scale, 0.2, { Scale = 1.15 }, Enum.EasingStyle.Back)
			end
		else
			local size = workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize or Vector2.new(800, 400)
			local goal = startOffset + (pos - startPos)
			btn.Position = UDim2.fromOffset(math.clamp(goal.X, 30, size.X - 30), math.clamp(goal.Y, 30, size.Y - 40))
		end
	end)
	connect(UserInputService.InputEnded, function(input)
		if not current or not isPress(input) then
			return
		end
		local wasDragging = dragging
		local held = os.clock() - pressedAt
		current, dragging = nil, false
		tween(scale, 0.2, { Scale = 1 })
		if wasDragging then
			return
		end
		if handlers.IsHold and handlers.IsHold() then
			if handlers.Up then
				handlers.Up()
			end
		elseif held < 0.45 and handlers.Tap then
			handlers.Tap()
		end
	end)
	return object
end

function Library:CreateWindow(config)
	config = config or {}
	Storage.init()

	local gui = new("ScreenGui", {
		Name = HttpService:GenerateGUID(false),
		ResetOnSpawn = false,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		DisplayOrder = 999,
	})
	protectGui(gui)
	self.Gui = gui

	local window = { Tabs = {}, Visible = false }
	local W, H = 860, 560

	local function screen()
		local size = gui.AbsoluteSize
		if size.X < 10 then
			size = workspace.CurrentCamera.ViewportSize
		end
		return size
	end

	local function fit()
		local size = screen()
		return math.min(1, (size.X - 40) / W, (size.Y - 40) / H) * (IsMobile and 0.85 or 1)
	end

	local main = new("CanvasGroup", {
		Name = "Main",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(W, H),
		BackgroundTransparency = 1,
		GroupTransparency = 1,
		Visible = false,
		Active = true,
	}, gui)
	local scale = new("UIScale", { Scale = 0.94 }, main)
	local mainCorner = corner(main, 18)
	local mainStroke = stroke(main, 0.86)

	new("ImageLabel", {
		Name = "Background",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Image = "rbxassetid://" .. Assets.Background,
		ScaleType = Enum.ScaleType.Crop,
	}, main)

	local dim = new("Frame", { Size = UDim2.fromScale(1, 1), BorderSizePixel = 0 }, main)
	themed(function()
		dim.BackgroundColor3 = Theme.Box
		dim.BackgroundTransparency = Theme.Dim
	end)

	local wallpaper = main:FindFirstChild("Background")
	themed(function()
		mainCorner.CornerRadius = UDim.new(0, Theme.Radius)
		mainStroke.Color = Theme.Outline
		mainStroke.Transparency = Theme.OutlineTrans
		mainStroke.Thickness = Theme.OutlineThick
		if wallpaper then
			wallpaper.Visible = Theme.Wallpaper
		end
	end)
	themed(function()
		if window.Visible then
			tween(scale, 0.25, { Scale = fit() * Theme.UIScale })
		end
	end)

	local top = new("Frame", {
		Size = UDim2.new(1, 0, 0, 60),
		BackgroundTransparency = 1,
	}, main)
	new("ImageLabel", {
		Position = UDim2.fromOffset(18, 13),
		Size = UDim2.fromOffset(34, 34),
		BackgroundTransparency = 1,
		Image = "rbxassetid://" .. Assets.Logo,
	}, top)
	local title = label(top, config.Title or "curzs V3", 18, true)
	title.Position = UDim2.fromOffset(62, 0)
	title.Size = UDim2.new(1, -80, 1, 0)

	local line = new("Frame", {
		Position = UDim2.new(0, 18, 1, -1),
		Size = UDim2.new(1, -36, 0, 1),
		BorderSizePixel = 0,
	}, top)
	new("UIGradient", {
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.1),
			NumberSequenceKeypoint.new(1, 1),
		}),
	}, line)
	themed(function()
		line.BackgroundColor3 = Theme.Accent
	end)


	local strip = new("Frame", {
		Position = UDim2.fromOffset(18, 66),
		Size = UDim2.new(1, -36, 0, 44),
		BackgroundTransparency = 1,
	}, main)

	local content = new("Frame", {
		Position = UDim2.fromOffset(18, 116),
		Size = UDim2.new(1, -36, 1, -202),
		BackgroundTransparency = 1,
	}, main)

	local bar = new("Frame", {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -16),
		Size = UDim2.fromOffset(0, 60),
		AutomaticSize = Enum.AutomaticSize.X,
		BorderSizePixel = 0,
	}, main)
	corner(bar, 30)
	local barStroke = stroke(bar, 0.88)
	themed(function()
		bar.BackgroundColor3 = Theme.Box
		bar.BackgroundTransparency = 0.25
		barStroke.Color = Theme.Edge
		barStroke.Transparency = Theme.EdgeTrans
	end)
	new("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		VerticalAlignment = Enum.VerticalAlignment.Center,
		Padding = UDim.new(0, 6),
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, bar)
	new("UIPadding", {
		PaddingLeft = UDim.new(0, 7),
		PaddingRight = UDim.new(0, 7),
	}, bar)

	local target = screen() / 2
	local current = target
	main.Position = UDim2.fromOffset(current.X, current.Y)

	connect(RunService.RenderStepped, function(dt)
		if (current - target).Magnitude < 0.05 then
			if current ~= target then
				current = target
				main.Position = UDim2.fromOffset(current.X, current.Y)
			end
			return
		end
		current = current:Lerp(target, 1 - math.exp(-dt * 12))
		main.Position = UDim2.fromOffset(current.X, current.Y)
	end)

	local dragging = false
	local dragStart = Vector2.zero
	local startTarget = target

	top.InputBegan:Connect(function(input)
		if isPress(input) then
			dragging = true
			dragStart = Vector2.new(input.Position.X, input.Position.Y)
			startTarget = target
		end
	end)
	connect(UserInputService.InputChanged, function(input)
		if dragging and isMove(input) then
			local delta = Vector2.new(input.Position.X, input.Position.Y) - dragStart
			local size = screen()
			target = Vector2.new(
				math.clamp(startTarget.X + delta.X, 80, size.X - 80),
				math.clamp(startTarget.Y + delta.Y, 30, size.Y - 30)
			)
		end
	end)
	connect(UserInputService.InputEnded, function(input)
		if isPress(input) then
			dragging = false
		end
	end)

	function window:SetVisible(state)
		window.Visible = state
		local base = fit() * Theme.UIScale
		if state then
			main.Visible = true
			scale.Scale = base * 0.92
			bar.Position = UDim2.new(0.5, 0, 1, 30)
			tween(main, 0.35, { GroupTransparency = 0 })
			tween(scale, 0.5, { Scale = base }, Enum.EasingStyle.Back)
			task.delay(0.12, function()
				tween(bar, 0.55, { Position = UDim2.new(0.5, 0, 1, -16) }, Enum.EasingStyle.Back)
			end)
		else
			tween(main, 0.22, { GroupTransparency = 1 })
			tween(scale, 0.25, { Scale = base * 0.94 })
			task.delay(0.25, function()
				if not window.Visible then
					main.Visible = false
				end
			end)
		end
	end

	function window:Toggle()
		window:SetVisible(not window.Visible)
	end

	if IsMobile then
		Library:MobileButton("Menu", "74522573654858", {
			Tap = function()
				window:Toggle()
			end,
		})
	end


	local toasts = new("Frame", {
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -18, 1, -18),
		Size = UDim2.fromOffset(264, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
	}, gui)
	new("UIListLayout", {
		Padding = UDim.new(0, 8),
		VerticalAlignment = Enum.VerticalAlignment.Bottom,
		HorizontalAlignment = Enum.HorizontalAlignment.Right,
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, toasts)

	local notifyTemplate = new("Sound", {
		Name = "CurzsNotifySound",
		SoundId = "rbxassetid://" .. Assets.NotifySound,
		Volume = 0.6,
	}, SoundService)
	Library.NotifyTemplate = notifyTemplate

	local soundWarned = false
	local function warnSound()
		if not soundWarned then
			soundWarned = true
			warn("[curzs V3] Notify sound " .. Assets.NotifySound .. " did not load (the audio may be private or not allowed in this game).")
		end
	end


	task.spawn(function()
		pcall(function()
			ContentProvider:PreloadAsync({ notifyTemplate })
		end)
	end)

	local function playNotifySound()
		if not Theme.Sound then
			return
		end
		task.spawn(function()
			local ok = pcall(function()
				local snd = notifyTemplate:Clone()
				snd.Volume = math.max(Theme.Volume, 0.05)
				snd.Parent = SoundService

				local waited = 0
				while not snd.IsLoaded and waited < 4 do
					task.wait(0.05)
					waited += 0.05
				end
				if not snd.IsLoaded then
					warnSound()
					snd:Destroy()
					return
				end

				snd:Play()
				task.wait(0.15)
				if not snd.IsPlaying then
					pcall(function()
						SoundService:PlayLocalSound(snd)
					end)
				end
				task.delay(math.max(snd.TimeLength, 1) + 1, function()
					snd:Destroy()
				end)
			end)
			if not ok then
				warnSound()
			end
		end)
	end

	function Library:Notify(text, duration)
		duration = duration or Theme.NotifyTime
		if #toasts:GetChildren() > 7 then
			return
		end
		playNotifySound()

		local holder = new("Frame", {
			Size = UDim2.fromOffset(264, 46),
			BackgroundTransparency = 1,
		}, toasts)

		local toast = new("CanvasGroup", {
			Position = UDim2.fromOffset(44, 0),
			Size = UDim2.fromScale(1, 1),
			BackgroundColor3 = Theme.Box,
			BackgroundTransparency = 0.08,
			BorderSizePixel = 0,
			GroupTransparency = 1,
		}, holder)
		corner(toast, 14)
		stroke(toast, 0.9)

		local icon = new("ImageLabel", {
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0, 14, 0.5, -3),
			Size = UDim2.fromOffset(24, 24),
			BackgroundTransparency = 1,
			Image = "rbxassetid://" .. Assets.NotifyIcon,
			ScaleType = Enum.ScaleType.Fit,
		}, toast)
		local iconScale = new("UIScale", { Scale = 0.4 }, icon)
		tween(iconScale, 0.6, { Scale = 1 }, Enum.EasingStyle.Back)

		new("TextLabel", {
			Position = UDim2.fromOffset(48, 0),
			Size = UDim2.new(1, -62, 1, -8),
			BackgroundTransparency = 1,
			Text = text,
			TextSize = 13,
			Font = Fonts[Theme.Font][1],
			TextColor3 = Theme.Text,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextTruncate = Enum.TextTruncate.AtEnd,
		}, toast)

		local track = new("Frame", {
			AnchorPoint = Vector2.new(0, 1),
			Position = UDim2.new(0, 14, 1, -7),
			Size = UDim2.new(1, -28, 0, 2),
			BackgroundColor3 = WHITE,
			BackgroundTransparency = 0.93,
			BorderSizePixel = 0,
		}, toast)
		corner(track, 1)
		local fill = new("Frame", {
			Size = UDim2.fromScale(1, 1),
			BackgroundColor3 = Theme.Accent,
			BorderSizePixel = 0,
		}, track)
		corner(fill, 1)

		tween(toast, 0.5, { GroupTransparency = 0, Position = UDim2.fromOffset(0, 0) }, Enum.EasingStyle.Quint)
		tween(fill, duration, { Size = UDim2.fromScale(0, 1) }, Enum.EasingStyle.Linear)

		task.delay(duration, function()
			tween(toast, 0.35, { GroupTransparency = 1, Position = UDim2.fromOffset(30, 0) }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
			task.wait(0.35)
			tween(holder, 0.25, { Size = UDim2.fromOffset(264, 0) })
			task.wait(0.27)
			holder:Destroy()
		end)
	end


	local function showPage(subTab)
		local page = subTab.Page
		subTab.Shown = true
		page.Visible = true
		page.GroupTransparency = 1
		page.Position = UDim2.fromOffset(0, 12)
		tween(page, 0.45, { GroupTransparency = 0, Position = UDim2.fromOffset(0, 0) })
	end

	local function hidePage(subTab)
		if not subTab.Shown then
			return
		end
		subTab.Shown = false
		tween(subTab.Page, 0.15, { GroupTransparency = 1 })
		task.delay(0.15, function()
			if not subTab.Shown then
				subTab.Page.Visible = false
			end
		end)
	end

	function window:Select(tab)
		if window.Current == tab then
			return
		end
		local old = window.Current
		window.Current = tab
		if old then
			old.Style()
			if old.CurrentSub then
				hidePage(old.CurrentSub)
			end
			tween(old.SubBar, 0.15, { GroupTransparency = 1 })
			task.delay(0.15, function()
				if window.Current ~= old then
					old.SubBar.Visible = false
				end
			end)
		end
		tab.SubBar.Visible = true
		tab.SubBar.GroupTransparency = 1
		tab.SubBar.Position = UDim2.fromOffset(0, 8)
		tween(tab.SubBar, 0.45, { GroupTransparency = 0, Position = UDim2.fromOffset(0, 0) })
		if tab.CurrentSub then
			showPage(tab.CurrentSub)
		end
		tab.Style()
	end

	function window:AddTab(name, assetId)
		local tab = { Name = name, Subs = {}, SubX = 0 }
		local hovered = false

		local btn = new("TextButton", {
			Size = UDim2.fromOffset(46, 46),
			Text = "",
			AutoButtonColor = false,
			BorderSizePixel = 0,
			ClipsDescendants = true,
			LayoutOrder = #window.Tabs + 1,
		}, bar)
		corner(btn, 23)

		local icon = new("ImageLabel", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(0, 23, 0.5, 0),
			Size = UDim2.fromOffset(24, 24),
			BackgroundTransparency = 1,
			Image = "rbxassetid://" .. assetId,
		}, btn)

		local caption = label(btn, name, 13, true)
		caption.AnchorPoint = Vector2.new(0, 0.5)
		caption.Position = UDim2.new(0, 50, 0.5, 0)
		caption.Size = UDim2.new(1, -56, 0, 18)
		caption.TextTransparency = 1
		caption.TextTruncate = Enum.TextTruncate.None

		local function style(instant)
			local selected = window.Current == tab
			btn.BackgroundColor3 = Theme.Accent
			set(btn, { BackgroundTransparency = selected and 0.8 or (hovered and 0.9 or 1) }, instant)
			set(icon, { ImageTransparency = (selected or hovered) and 0 or 0.4 }, instant)
		end
		tab.Style = style
		themed(function()
			style(true)
		end)

		btn.MouseEnter:Connect(function()
			hovered = true
			local width = TextService:GetTextSize(name, 13, Fonts[Theme.Font][2], Vector2.new(300, 20)).X
			tween(btn, 0.4, { Size = UDim2.fromOffset(50 + width + 20, 46) }, Enum.EasingStyle.Back)
			tween(icon, 0.35, { Size = UDim2.fromOffset(28, 28) }, Enum.EasingStyle.Back)
			tween(caption, 0.3, { TextTransparency = 0, Position = UDim2.new(0, 46, 0.5, 0) })
			style()
		end)
		btn.MouseLeave:Connect(function()
			hovered = false
			tween(btn, 0.3, { Size = UDim2.fromOffset(46, 46) })
			tween(icon, 0.25, { Size = UDim2.fromOffset(24, 24) })
			tween(caption, 0.15, { TextTransparency = 1, Position = UDim2.new(0, 50, 0.5, 0) })
			style()
		end)
		btn.MouseButton1Click:Connect(function()
			window:Select(tab)
		end)


		local subBar = new("CanvasGroup", {
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			Visible = false,
			GroupTransparency = 1,
		}, strip)
		tab.SubBar = subBar

		local pill = new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.new(0.5, 0, 0, 2),
			Size = UDim2.fromOffset(0, 40),
			AutomaticSize = Enum.AutomaticSize.X,
			BorderSizePixel = 0,
		}, subBar)
		corner(pill, 20)
		local pillStroke = stroke(pill, 0.88)
		themed(function()
			pill.BackgroundColor3 = Theme.Box
			pill.BackgroundTransparency = 0.25
			pillStroke.Color = Theme.Edge
			pillStroke.Transparency = Theme.EdgeTrans
		end)
		new("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			Padding = UDim.new(0, 4),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}, pill)
		new("UIPadding", {
			PaddingLeft = UDim.new(0, 4),
			PaddingRight = UDim.new(0, 4),
		}, pill)

		local function selectSub(subTab)
			if tab.CurrentSub == subTab then
				return
			end
			local old = tab.CurrentSub
			tab.CurrentSub = subTab
			if old then
				old.Style()
				hidePage(old)
			end
			subTab.Style()
			if window.Current == tab then
				showPage(subTab)
			end
		end
		tab.SelectSub = selectSub

		function tab:AddSubTab(subName, iconId)
			local subTab = { Name = subName, Next = 1, Sections = {}, Shown = false }
			local subHovered = false

			local textWidth = TextService:GetTextSize(subName, 13, Fonts[Theme.Font][2], Vector2.new(300, 20)).X
			local openWidth = 34 + textWidth + 14

			local sbtn = new("TextButton", {
				Size = UDim2.fromOffset(32, 32),
				Text = "",
				AutoButtonColor = false,
				BorderSizePixel = 0,
				ClipsDescendants = true,
				LayoutOrder = #tab.Subs + 1,
			}, pill)
			corner(sbtn, 16)

			local sicon = new("ImageLabel", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.new(0, 16, 0.5, 0),
				Size = UDim2.fromOffset(16, 16),
				BackgroundTransparency = 1,
				Image = "rbxassetid://" .. (iconId or Assets.SubTab),
			}, sbtn)

			local scaption = label(sbtn, subName, 13, true)
			scaption.AnchorPoint = Vector2.new(0, 0.5)
			scaption.Position = UDim2.new(0, 38, 0.5, 0)
			scaption.Size = UDim2.new(1, -40, 0, 18)
			scaption.TextTransparency = 1
			scaption.TextTruncate = Enum.TextTruncate.None

			local function substyle(instant)
				local selected = tab.CurrentSub == subTab
				local open = selected or subHovered
				local iconSize = open and 18 or 16
				sbtn.BackgroundColor3 = Theme.Accent
				set(sbtn, { BackgroundTransparency = selected and 0.8 or (subHovered and 0.9 or 1) }, instant, 0.25)
				set(sbtn, { Size = UDim2.fromOffset(open and openWidth or 32, 32) }, instant, 0.4, Enum.EasingStyle.Back)
				set(sicon, { ImageTransparency = open and 0 or 0.4 }, instant, 0.25)
				set(sicon, { Size = UDim2.fromOffset(iconSize, iconSize) }, instant, 0.35, Enum.EasingStyle.Back)
				set(scaption, {
					TextTransparency = open and 0 or 1,
					Position = open and UDim2.new(0, 34, 0.5, 0) or UDim2.new(0, 38, 0.5, 0),
				}, instant, 0.3)
			end
			subTab.Style = substyle
			themed(function()
				substyle(true)
			end)

			sbtn.MouseEnter:Connect(function()
				subHovered = true
				substyle()
			end)
			sbtn.MouseLeave:Connect(function()
				subHovered = false
				substyle()
			end)
			sbtn.MouseButton1Click:Connect(function()
				selectSub(subTab)
			end)


			local page = new("CanvasGroup", {
				Size = UDim2.fromScale(1, 1),
				BackgroundTransparency = 1,
				Visible = false,
				GroupTransparency = 1,
			}, content)
			subTab.Page = page

			local scroller = new("ScrollingFrame", {
				Size = UDim2.fromScale(1, 1),
				BackgroundTransparency = 1,
				BorderSizePixel = 0,
				ScrollBarThickness = 2,
				CanvasSize = UDim2.new(),
				AutomaticCanvasSize = Enum.AutomaticSize.Y,
				ScrollingDirection = Enum.ScrollingDirection.Y,
			}, page)
			themed(function()
				scroller.ScrollBarImageColor3 = Theme.Accent
			end)
			new("UIPadding", {
				PaddingRight = UDim.new(0, 10),
				PaddingBottom = UDim.new(0, 8),
			}, scroller)

			local columns = {}
			local columnCount = { 0, 0 }
			for i = 1, 2 do
				local column = new("Frame", {
					BackgroundTransparency = 1,
					Position = UDim2.new(i == 1 and 0 or 0.5, i == 1 and 0 or 8, 0, 0),
					Size = UDim2.new(0.5, -8, 0, 0),
					AutomaticSize = Enum.AutomaticSize.Y,
				}, scroller)
				new("UIListLayout", {
					Padding = UDim.new(0, 16),
					SortOrder = Enum.SortOrder.LayoutOrder,
				}, column)
				columns[i] = column
			end

			function subTab:AddSection(title, side)
				local index = side or subTab.Next
				subTab.Next = subTab.Next == 1 and 2 or 1
				columnCount[index] += 1

				local holder = new("Frame", {
					BackgroundTransparency = 1,
					Size = UDim2.new(1, 0, 0, 0),
					AutomaticSize = Enum.AutomaticSize.Y,
					LayoutOrder = columnCount[index],
				}, columns[index])
				table.insert(subTab.Sections, holder)
				new("UIPadding", {
					PaddingTop = UDim.new(0, 1),
					PaddingBottom = UDim.new(0, 1),
					PaddingLeft = UDim.new(0, 1),
					PaddingRight = UDim.new(0, 1),
				}, holder)
				new("UIListLayout", {
					Padding = UDim.new(0, 7),
					SortOrder = Enum.SortOrder.LayoutOrder,
				}, holder)

				local heading = label(holder, title, 13, true)
				heading.Size = UDim2.new(1, 0, 0, 18)
				heading.LayoutOrder = 1
				new("UIPadding", { PaddingLeft = UDim.new(0, 4) }, heading)

				local box = new("Frame", {
					Size = UDim2.new(1, 0, 0, 0),
					AutomaticSize = Enum.AutomaticSize.Y,
					BorderSizePixel = 0,
					LayoutOrder = 2,
				}, holder)
				corner(box, 12)
				local boxStroke = stroke(box, 0.9)
				themed(function()
					box.BackgroundColor3 = Theme.Box
					box.BackgroundTransparency = Theme.BoxTrans
					boxStroke.Color = Theme.Edge
					boxStroke.Transparency = Theme.EdgeTrans
				end)
				new("UIPadding", {
					PaddingTop = UDim.new(0, 12),
					PaddingBottom = UDim.new(0, 12),
					PaddingLeft = UDim.new(0, 12),
					PaddingRight = UDim.new(0, 12),
				}, box)
				new("UIListLayout", {
					Padding = UDim.new(0, 10),
					SortOrder = Enum.SortOrder.LayoutOrder,
				}, box)

				local sec = {}
				local count = 0
				local flagPrefix = tab.Name .. "." .. subName .. "." .. title

				local function row(height)
					count += 1
					return new("Frame", {
						BackgroundTransparency = 1,
						Size = UDim2.new(1, 0, 0, height),
						LayoutOrder = count,
					}, box)
				end

				local function flagFor(opts)
					if opts.Flag == false then
						return nil
					end
					return opts.Flag or (flagPrefix .. "." .. opts.Name)
				end

				function sec:AddLabel(text)
					local r = row(20)
					local l = label(r, text, 13, false, true)
					l.Size = UDim2.fromScale(1, 1)
					local object = {}
					function object:Set(value)
						l.Text = value
					end
					return object
				end

				function sec:AddButton(opts)
					local r = row(36)
					local b = makeButton(r, opts.Name, opts.Callback)
					b.Size = UDim2.fromScale(1, 1)
				end

				function sec:AddButtons(list)
					local r = row(36)
					new("UIListLayout", {
						FillDirection = Enum.FillDirection.Horizontal,
						Padding = UDim.new(0, 8),
						SortOrder = Enum.SortOrder.LayoutOrder,
					}, r)
					local n = #list
					for i, item in ipairs(list) do
						local b = makeButton(r, item.Name, item.Callback)
						b.LayoutOrder = i
						b.Size = UDim2.new(1 / n, -8 * (n - 1) / n, 1, 0)
					end
				end







				function sec:AddToggle(opts)
					local flag = flagFor(opts)
					local state = opts.Default == true
					local object = {}
					local kb = opts.Keybind
					local afterSet = nil

					local r = row(30)
					local head = r
					if kb then
						r.ClipsDescendants = true
						head = new("Frame", {
							Size = UDim2.new(1, 0, 0, 30),
							BackgroundTransparency = 1,
						}, r)
					end

					local l = label(head, opts.Name, 13)
					l.Size = UDim2.new(1, kb and -184 or -58, 1, 0)
					local track = new("TextButton", {
						AnchorPoint = Vector2.new(1, 0.5),
						Position = UDim2.fromScale(1, 0.5),
						Size = UDim2.fromOffset(44, 24),
						Text = "",
						AutoButtonColor = false,
						BorderSizePixel = 0,
					}, head)
					corner(track, 12)
					local edge = stroke(track, 0.92)
					local knob = new("Frame", {
						AnchorPoint = Vector2.new(0, 0.5),
						Position = UDim2.new(0, 4, 0.5, 0),
						Size = UDim2.fromOffset(16, 16),
						BackgroundColor3 = WHITE,
						BorderSizePixel = 0,
					}, track)
					corner(knob, 8)

					local pressedKnob = false
					local running = {}

					local function play(inst, time, props, style, instant)
						local old = running[inst]
						if old then
							old:Cancel()
							running[inst] = nil
						end
						if instant then
							for key, value in pairs(props) do
								inst[key] = value
							end
						else
							running[inst] = tween(inst, time, props, style)
						end
					end

					local function knobGoal()
						local w = pressedKnob and 22 or 16
						return {
							Size = UDim2.fromOffset(w, 16),
							Position = state and UDim2.new(1, -4 - w, 0.5, 0) or UDim2.new(0, 4, 0.5, 0),
						}
					end

					local function paint(instant)
						play(track, 0.3, { BackgroundColor3 = state and Theme.Accent or lift(0.16) }, nil, instant)
						play(edge, 0.3, {
							Color = state and Theme.Accent or WHITE,
							Transparency = state and 0.5 or 0.92,
						}, nil, instant)
						play(knob, 0.4, knobGoal(), Enum.EasingStyle.Back, instant)
					end
					themed(function()
						paint(true)
					end)

					function object:Set(value)
						state = value == true
						if flag then
							Library.Flags[flag] = state
						end
						paint(false)
						queueSave()
						if afterSet then
							afterSet()
						end
						if opts.Callback then
							task.spawn(opts.Callback, state)
						end
					end
					function object:Get()
						return state
					end

					function object:IsActive()
						return state and (object.KeyActive == nil or object.KeyActive)
					end
					function object:SetVisible(visible, instant)
						rowVisible(r, 30, visible, instant, kb ~= nil)
					end

					track.InputBegan:Connect(function(input)
						if isPress(input) then
							pressedKnob = true
							play(knob, 0.15, knobGoal())
						end
					end)
					track.InputEnded:Connect(function(input)
						if isPress(input) then
							pressedKnob = false
							play(knob, 0.3, knobGoal(), Enum.EasingStyle.Back)
						end
					end)
					track.MouseLeave:Connect(function()
						pressedKnob = false
						play(knob, 0.3, knobGoal(), Enum.EasingStyle.Back)
					end)
					track.Activated:Connect(function()
						object:Set(not state)
					end)
					register(flag, state, function(value)
						object:Set(value)
					end)

					if kb then
						local MODES = { "Toggle", "Always", "Hold" }
						local bind = parseBind(kb.Default)
						local mode = table.find(MODES, kb.Mode) and kb.Mode or "Toggle"
						local listening, menuOpen = false, false
						local held = false
						local skipClick, skipMenu = false, false
						local wheelStamp = 0
						local keyActive = mode ~= "Hold"
						local lastEffective = false
						local refreshEffective
						local mobileBtn
						local keyFlag = flag and (flag .. "_key")
						local modeFlag = flag and (flag .. "_mode")

						local chip = new("TextButton", {
							AnchorPoint = Vector2.new(1, 0.5),
							Position = UDim2.new(1, -52, 0.5, 0),
							Size = UDim2.fromOffset(120, 24),
							BorderSizePixel = 0,
							TextSize = 12,
							AutoButtonColor = false,
							Text = "",
							TextTruncate = Enum.TextTruncate.AtEnd,
						}, head)
						corner(chip, 7)
						local chipEdge = stroke(chip, 0.92)

						local function paintChip()
							chip.Text = listening and "..." or ((IsMobile and "Button" or bindLabel(bind)) .. " | " .. mode)
							chip.Font = Fonts[Theme.Font][1]
							chip.TextColor3 = listening and Theme.Accent or (keyActive and Theme.Text or sub())
							chip.BackgroundColor3 = lift(0.1)
							chip.BackgroundTransparency = 0.3
							chipEdge.Color = (listening or menuOpen) and Theme.Accent or WHITE
							chipEdge.Transparency = (listening or menuOpen) and 0.35 or 0.92
						end
						themed(paintChip)


						function refreshEffective()
							object.KeyActive = keyActive
							local effective = state and keyActive
							if effective ~= lastEffective then
								lastEffective = effective
								if kb.OnActive then
									task.spawn(kb.OnActive, effective)
								end
							end
							paintChip()
						end
						local baseRefresh = refreshEffective
						refreshEffective = function()
							baseRefresh()
							if mobileBtn then
								mobileBtn:SetVisible(state)
								mobileBtn:SetActive(state and keyActive)
							end
						end
						afterSet = refreshEffective
						object.KeyActive = keyActive


						local menu = new("Frame", {
							Position = UDim2.fromOffset(0, 36),
							Size = UDim2.new(1, 0, 0, 30),
							BorderSizePixel = 0,
							BackgroundTransparency = 0.3,
						}, r)
						corner(menu, 9)
						stroke(menu, 0.92)
						new("UIPadding", {
							PaddingTop = UDim.new(0, 3),
							PaddingBottom = UDim.new(0, 3),
							PaddingLeft = UDim.new(0, 3),
							PaddingRight = UDim.new(0, 3),
						}, menu)
						themed(function()
							menu.BackgroundColor3 = lift(0.08)
						end)
						local modePill = new("Frame", {
							Size = UDim2.fromScale(1 / 3, 1),
							BorderSizePixel = 0,
						}, menu)
						corner(modePill, 7)
						themed(function()
							modePill.BackgroundColor3 = Theme.Accent
						end)

						local modeButtons = {}
						local setMenu
						for i, name in ipairs(MODES) do
							local b = new("TextButton", {
								Position = UDim2.fromScale((i - 1) / 3, 0),
								Size = UDim2.fromScale(1 / 3, 1),
								BackgroundTransparency = 1,
								AutoButtonColor = false,
								Text = name,
								TextSize = 12,
							}, menu)
							modeButtons[name] = b
							b.MouseButton1Click:Connect(function()
								object:SetMode(name)
								setMenu(false)
							end)
						end

						local function paintMenu(instant)
							local index = table.find(MODES, mode) or 1
							set(modePill, { Position = UDim2.fromScale((index - 1) / 3, 0) }, instant, 0.35)
							for name, b in pairs(modeButtons) do
								local on = name == mode
								b.Font = Fonts[Theme.Font][on and 2 or 1]
								set(b, { TextColor3 = on and WHITE or sub() }, instant, 0.25)
							end
						end
						themed(function()
							paintMenu(true)
						end)

						setMenu = function(state2)
							menuOpen = state2
							tween(r, 0.35, { Size = UDim2.new(1, 0, 0, state2 and 66 or 30) })
							if state2 then
								menu.BackgroundTransparency = 1
								modePill.BackgroundTransparency = 1
								tween(menu, 0.3, { BackgroundTransparency = 0.3 })
								tween(modePill, 0.3, { BackgroundTransparency = 0 })
								for i, name in ipairs(MODES) do
									local b = modeButtons[name]
									b.TextTransparency = 1
									task.delay(0.05 * (i - 1) + 0.05, function()
										tween(b, 0.25, { TextTransparency = 0 })
									end)
								end
							end
							paintChip()
						end

						function object:SetBind(newBind)
							bind = newBind
							if keyFlag then
								Library.Flags[keyFlag] = bindToString(bind)
							end

							if not bind and mode ~= "Hold" then
								keyActive = true
							end
							refreshEffective()
							queueSave()
						end
						function object:SetMode(newMode)
							if not table.find(MODES, newMode) then
								return
							end
							local previous = mode
							mode = newMode
							if modeFlag then
								Library.Flags[modeFlag] = mode
							end
							held = false
							if mode == "Always" then
								keyActive = true
							elseif mode == "Hold" then
								keyActive = false
							elseif previous == "Hold" then
								keyActive = true
							end
							paintMenu(false)
							refreshEffective()
							queueSave()
						end
						function object:GetBind()
							return bind
						end
						function object:GetMode()
							return mode
						end

						local function matches(input)
							if not bind then
								return false
							end
							if bind.Kind == "Key" then
								return input.KeyCode == bind.Value
							elseif bind.Kind == "Mouse" then
								return input.UserInputType == bind.Value
							end
							return false
						end

						local function pressed()
							held = true
							if mode == "Toggle" then
								keyActive = not keyActive
							else
								keyActive = true
							end
							refreshEffective()
							if kb.OnPress then
								task.spawn(kb.OnPress, keyActive)
							end
						end

						if IsMobile then
							mobileBtn = Library:MobileButton(kb.Title or opts.Name, kb.Image or "80066181348863", {
								IsHold = function()
									return mode == "Hold"
								end,
								Down = function()
									pressed()
								end,
								Up = function()
									held = false
									if mode == "Hold" then
										keyActive = false
										refreshEffective()
									end
								end,
								Tap = function()
									pressed()
								end,
							})
							mobileBtn:SetVisible(state)
						end

						chip.MouseButton1Click:Connect(function()
							if IsMobile then
								setMenu(not menuOpen)
								return
							end
							if skipClick then
								skipClick = false
								return
							end
							listening = true
							paintChip()
						end)
						chip.MouseButton2Click:Connect(function()
							if skipMenu then
								skipMenu = false
								return
							end
							if listening then
								return
							end
							setMenu(not menuOpen)
						end)

						connect(UserInputService.InputBegan, function(input, processed)
							if listening then
								local t = input.UserInputType
								local captured, newBind = false, nil
								if t == Enum.UserInputType.Keyboard then
									if input.KeyCode == Enum.KeyCode.Escape then
										listening = false
										paintChip()
										return
									elseif input.KeyCode == Enum.KeyCode.Backspace then
										captured = true
									else
										captured, newBind = true, { Kind = "Key", Value = input.KeyCode }
									end
								elseif
									t == Enum.UserInputType.MouseButton1
									or t == Enum.UserInputType.MouseButton2
									or t == Enum.UserInputType.MouseButton3
								then
									captured, newBind = true, { Kind = "Mouse", Value = t }
									if t == Enum.UserInputType.MouseButton1 then
										skipClick = true
										task.delay(1, function()
											skipClick = false
										end)
									elseif t == Enum.UserInputType.MouseButton2 then
										skipMenu = true
										task.delay(1, function()
											skipMenu = false
										end)
									end
								elseif t.Name:find("^Gamepad") and input.KeyCode ~= Enum.KeyCode.Unknown then
									captured, newBind = true, { Kind = "Key", Value = input.KeyCode }
								end
								if captured then
									listening = false
									object:SetBind(newBind)
								end
								return
							end
							if processed or not bind then
								return
							end
							if matches(input) then
								pressed()
							end
						end)
						connect(UserInputService.InputEnded, function(input)
							if held and bind and bind.Kind ~= "Wheel" and matches(input) then
								held = false
								if mode == "Hold" then
									keyActive = false
									refreshEffective()
								end
							end
						end)
						connect(UserInputService.InputChanged, function(input, processed)
							if input.UserInputType ~= Enum.UserInputType.MouseWheel then
								return
							end
							local dir = input.Position.Z > 0 and 1 or -1
							if listening then
								listening = false
								object:SetBind({ Kind = "Wheel", Value = dir })
								return
							end
							if processed or not bind or bind.Kind ~= "Wheel" or bind.Value ~= dir then
								return
							end
							pressed()
							held = false
							if mode == "Hold" then

								local stamp = os.clock()
								wheelStamp = stamp
								task.delay(0.25, function()
									if wheelStamp == stamp then
										keyActive = false
										refreshEffective()
									end
								end)
							end
						end)

						if keyFlag then
							register(keyFlag, bindToString(bind), function(value)
								object:SetBind(parseBind(value))
							end)
							register(modeFlag, mode, function(value)
								object:SetMode(value)
							end)
						end
						paintMenu(true)
					end

					return object
				end

				function sec:AddSlider(opts)
					local flag = flagFor(opts)
					local min, max = opts.Min or 0, opts.Max or 100
					local step = opts.Increment or 1
					local suffix = opts.Suffix == nil and "%" or opts.Suffix
					local value = math.clamp(opts.Default or min, min, max)
					local object = {}
					local sliding, hovering = false, false

					local r = row(48)
					local l = label(r, opts.Name, 13)
					l.Size = UDim2.new(1, -68, 0, 20)
					local readout = label(r, "", 13, true, true)
					readout.AnchorPoint = Vector2.new(1, 0)
					readout.Position = UDim2.new(1, 0, 0, 0)
					readout.Size = UDim2.fromOffset(64, 20)
					readout.TextXAlignment = Enum.TextXAlignment.Right

					local hit = new("TextButton", {
						Position = UDim2.fromOffset(0, 26),
						Size = UDim2.new(1, 0, 0, 20),
						BackgroundTransparency = 1,
						Text = "",
						AutoButtonColor = false,
					}, r)
					local track = new("Frame", {
						AnchorPoint = Vector2.new(0, 0.5),
						Position = UDim2.fromScale(0, 0.5),
						Size = UDim2.new(1, 0, 0, 6),
						BorderSizePixel = 0,
					}, hit)
					corner(track, 3)
					local fill = new("Frame", { Size = UDim2.fromScale(0, 1), BorderSizePixel = 0 }, track)
					corner(fill, 3)
					local knob = new("Frame", {
						AnchorPoint = Vector2.new(0.5, 0.5),
						Position = UDim2.fromScale(0, 0.5),
						Size = UDim2.fromOffset(12, 12),
						BackgroundColor3 = WHITE,
						BorderSizePixel = 0,
						ZIndex = 2,
					}, track)
					corner(knob, 100)
					themed(function()
						track.BackgroundColor3 = lift(0.16)
						fill.BackgroundColor3 = Theme.Accent
					end)

					local function knobSize()
						local size = sliding and 18 or (hovering and 15 or 12)
						tween(knob, 0.25, { Size = UDim2.fromOffset(size, size) }, Enum.EasingStyle.Back)
					end

					local function show(instant)
						local alpha = (value - min) / (max - min)
						set(fill, { Size = UDim2.fromScale(alpha, 1) }, instant, 0.12)
						set(knob, { Position = UDim2.fromScale(alpha, 0.5) }, instant, 0.12)
						readout.Text = tostring(math.round(value * 100) / 100) .. suffix
					end
					show(true)

					function object:Set(v)
						v = math.clamp(tonumber(v) or min, min, max)
						value = math.clamp(math.floor((v - min) / step + 0.5) * step + min, min, max)
						if flag then
							Library.Flags[flag] = value
						end
						show(false)
						queueSave()
						if opts.Callback then
							task.spawn(opts.Callback, value)
						end
					end
					function object:Get()
						return value
					end
					function object:SetVisible(visible, instant)
						rowVisible(r, 48, visible, instant, false)
					end

					hit.MouseEnter:Connect(function()
						hovering = true
						knobSize()
					end)
					hit.MouseLeave:Connect(function()
						hovering = false
						knobSize()
					end)
					drag(hit, function(position)
						local alpha = math.clamp((position.X - track.AbsolutePosition.X) / track.AbsoluteSize.X, 0, 1)
						object:Set(min + (max - min) * alpha)
					end, function()
						sliding = true
						knobSize()
					end, function()
						sliding = false
						knobSize()
					end)
					register(flag, value, function(v)
						object:Set(v)
					end)
					return object
				end

				function sec:AddSelector(opts)
					local flag = flagFor(opts)
					local options = opts.Options
					local value = opts.Default or options[1]
					local object = {}
					local indexOf = {}
					local n = #options

					local r = row(62)
					local l = label(r, opts.Name, 13)
					l.Size = UDim2.new(1, 0, 0, 20)
					local rail = new("Frame", {
						Position = UDim2.fromOffset(0, 26),
						Size = UDim2.new(1, 0, 0, 36),
						BorderSizePixel = 0,
					}, r)
					corner(rail, 10)
					stroke(rail, 0.92)
					new("UIPadding", {
						PaddingTop = UDim.new(0, 3),
						PaddingBottom = UDim.new(0, 3),
						PaddingLeft = UDim.new(0, 3),
						PaddingRight = UDim.new(0, 3),
					}, rail)
					themed(function()
						rail.BackgroundColor3 = lift(0.08)
						rail.BackgroundTransparency = 0.3
					end)
					local pill = new("Frame", {
						Size = UDim2.fromScale(1 / n, 1),
						BorderSizePixel = 0,
					}, rail)
					corner(pill, 8)
					themed(function()
						pill.BackgroundColor3 = Theme.Accent
					end)

					local buttons = {}
					for i, option in ipairs(options) do
						indexOf[option] = i
						local b = new("TextButton", {
							Position = UDim2.fromScale((i - 1) / n, 0),
							Size = UDim2.fromScale(1 / n, 1),
							BackgroundTransparency = 1,
							AutoButtonColor = false,
							Text = option,
							TextSize = 13,
						}, rail)
						buttons[option] = b
						b.MouseButton1Click:Connect(function()
							object:Set(option)
						end)
					end

					local function paint(instant)
						local index = indexOf[value] or 1
						set(pill, { Position = UDim2.fromScale((index - 1) / n, 0) }, instant, 0.4)
						for option, b in pairs(buttons) do
							local on = option == value
							b.Font = Fonts[Theme.Font][on and 2 or 1]
							set(b, { TextColor3 = on and WHITE or sub() }, instant, 0.25)
						end
					end
					themed(function()
						paint(true)
					end)

					function object:Set(v)
						if not buttons[v] then
							return
						end
						value = v
						if flag then
							Library.Flags[flag] = value
						end
						paint(false)
						queueSave()
						if opts.Callback then
							task.spawn(opts.Callback, value)
						end
					end
					function object:Get()
						return value
					end
					function object:SetVisible(visible, instant)
						rowVisible(r, 62, visible, instant, false)
					end
					register(flag, value, function(v)
						object:Set(v)
					end)
					return object
				end

				function sec:AddDropdown(opts)
					local flag = flagFor(opts)
					local options = opts.Options or {}
					local value = opts.Default
					if value == nil then
						value = options[1]
					end
					local open = false
					local hovering = false
					local itemHeight = 28
					local object = {}
					local items = {}
					local itemList = {}

					local r = row(36)
					r.ClipsDescendants = true
					local head = new("TextButton", {
						Size = UDim2.new(1, 0, 0, 36),
						BorderSizePixel = 0,
						Text = "",
						AutoButtonColor = false,
					}, r)
					corner(head, 9)
					local edge = stroke(head, 0.92)
					local l = label(head, opts.Name, 13)
					l.Position = UDim2.fromOffset(12, 0)
					l.Size = UDim2.new(0.5, -12, 1, 0)
					local currentLabel = label(head, "", 13, false, true)
					currentLabel.AnchorPoint = Vector2.new(1, 0)
					currentLabel.Position = UDim2.new(1, -30, 0, 0)
					currentLabel.Size = UDim2.new(0.5, -34, 1, 0)
					currentLabel.TextXAlignment = Enum.TextXAlignment.Right
					local arrow = label(head, ">", 15, true, true)
					arrow.AnchorPoint = Vector2.new(0.5, 0.5)
					arrow.Position = UDim2.new(1, -16, 0.5, 0)
					arrow.Size = UDim2.fromOffset(14, 14)
					arrow.TextXAlignment = Enum.TextXAlignment.Center

					local list = new("ScrollingFrame", {
						Position = UDim2.fromOffset(0, 40),
						BackgroundTransparency = 1,
						BorderSizePixel = 0,
						ScrollBarThickness = 2,
						CanvasSize = UDim2.new(),
						AutomaticCanvasSize = Enum.AutomaticSize.Y,
					}, r)
					new("UIListLayout", {
						Padding = UDim.new(0, 2),
						SortOrder = Enum.SortOrder.LayoutOrder,
					}, list)

					local function openHeight()
						return 40 + math.min(#options, 5) * (itemHeight + 2)
					end

					local function edgeState()
						local active = open or hovering
						tween(edge, 0.25, {
							Color = active and Theme.Accent or WHITE,
							Transparency = active and 0.4 or 0.92,
						})
					end

					local function paint()
						head.BackgroundColor3 = lift(0.1)
						head.BackgroundTransparency = 0.3
						currentLabel.Text = tostring(value == nil and "None" or value)
						list.ScrollBarImageColor3 = Theme.Accent
						for option, b in pairs(items) do
							local on = option == value
							b.Font = Fonts[Theme.Font][on and 2 or 1]
							b.TextColor3 = on and Theme.Accent or sub()
						end
					end
					themed(paint)

					local function setOpen(state)
						open = state
						tween(r, 0.3, { Size = UDim2.new(1, 0, 0, open and openHeight() or 36) })
						tween(arrow, 0.3, { Rotation = open and 90 or 0 }, Enum.EasingStyle.Back)
						edgeState()
						if open then
							for i, b in ipairs(itemList) do
								b.TextTransparency = 1
								task.delay(0.04 * (i - 1) + 0.05, function()
									tween(b, 0.25, { TextTransparency = 0 })
								end)
							end
						end
					end

					local function build()
						for _, b in pairs(items) do
							b:Destroy()
						end
						items = {}
						itemList = {}
						for i, option in ipairs(options) do
							local b = new("TextButton", {
								Size = UDim2.new(1, 0, 0, itemHeight),
								BackgroundColor3 = WHITE,
								BackgroundTransparency = 1,
								BorderSizePixel = 0,
								Text = tostring(option),
								TextSize = 13,
								TextXAlignment = Enum.TextXAlignment.Left,
								AutoButtonColor = false,
								LayoutOrder = i,
							}, list)
							corner(b, 7)
							new("UIPadding", { PaddingLeft = UDim.new(0, 12) }, b)
							b.MouseEnter:Connect(function()
								tween(b, 0.15, { BackgroundTransparency = 0.92 })
							end)
							b.MouseLeave:Connect(function()
								tween(b, 0.15, { BackgroundTransparency = 1 })
							end)
							b.MouseButton1Click:Connect(function()
								object:Set(option)
								setOpen(false)
							end)
							items[option] = b
							itemList[i] = b
						end
						list.Size = UDim2.new(1, 0, 0, math.min(#options, 5) * (itemHeight + 2))
						paint()
						if open then
							r.Size = UDim2.new(1, 0, 0, openHeight())
						end
					end
					build()

					function object:Set(v)
						if v == nil then
							return
						end
						if #options > 0 and not table.find(options, v) then
							return
						end
						value = v
						if flag then
							Library.Flags[flag] = value
						end
						paint()
						queueSave()
						if opts.Callback then
							task.spawn(opts.Callback, value)
						end
					end
					function object:Get()
						return value
					end
					function object:SetOptions(newOptions)
						options = newOptions
						if not table.find(options, value) then
							value = options[1]
						end
						build()
					end
					function object:SetVisible(visible, instant)
						if not visible and open then
							open = false
							edgeState()
						end
						rowVisible(r, 36, visible, instant, true)
					end

					head.MouseEnter:Connect(function()
						hovering = true
						edgeState()
					end)
					head.MouseLeave:Connect(function()
						hovering = false
						edgeState()
					end)
					head.MouseButton1Click:Connect(function()
						setOpen(not open)
					end)
					register(flag, value, function(v)
						object:Set(v)
					end)
					return object
				end


				function sec:AddContainer()
					count += 1
					local c = new("Frame", {
						BackgroundTransparency = 1,
						Size = UDim2.new(1, 0, 0, 0),
						AutomaticSize = Enum.AutomaticSize.Y,
						LayoutOrder = count,
					}, box)
					new("UIListLayout", {
						Padding = UDim.new(0, 6),
						SortOrder = Enum.SortOrder.LayoutOrder,
					}, c)
					return c
				end



				function sec:AddMultiDropdown(opts)
					local flag = flagFor(opts)
					local options = opts.Options or {}
					local selected = {}
					for _, v in ipairs(opts.Default or {}) do
						selected[v] = true
					end
					local exclusive = opts.Exclusive
					local open, hovering = false, false
					local itemHeight = 28
					local object = {}
					local items, itemList = {}, {}

					local r = row(36)
					r.ClipsDescendants = true
					local head = new("TextButton", {
						Size = UDim2.new(1, 0, 0, 36),
						BorderSizePixel = 0,
						Text = "",
						AutoButtonColor = false,
					}, r)
					corner(head, 9)
					local edge = stroke(head, 0.92)
					local l = label(head, opts.Name, 13)
					l.Position = UDim2.fromOffset(12, 0)
					l.Size = UDim2.new(0.4, -12, 1, 0)
					local summaryLabel = label(head, "", 13, false, true)
					summaryLabel.AnchorPoint = Vector2.new(1, 0)
					summaryLabel.Position = UDim2.new(1, -30, 0, 0)
					summaryLabel.Size = UDim2.new(0.6, -34, 1, 0)
					summaryLabel.TextXAlignment = Enum.TextXAlignment.Right
					local arrow = label(head, ">", 15, true, true)
					arrow.AnchorPoint = Vector2.new(0.5, 0.5)
					arrow.Position = UDim2.new(1, -16, 0.5, 0)
					arrow.Size = UDim2.fromOffset(14, 14)
					arrow.TextXAlignment = Enum.TextXAlignment.Center

					local list = new("ScrollingFrame", {
						Position = UDim2.fromOffset(0, 40),
						BackgroundTransparency = 1,
						BorderSizePixel = 0,
						ScrollBarThickness = 2,
						CanvasSize = UDim2.new(),
						AutomaticCanvasSize = Enum.AutomaticSize.Y,
					}, r)
					new("UIListLayout", {
						Padding = UDim.new(0, 2),
						SortOrder = Enum.SortOrder.LayoutOrder,
					}, list)

					local function openHeight()
						return 40 + math.max(1, math.min(#options, 5)) * (itemHeight + 2)
					end
					local function edgeState()
						local active = open or hovering
						tween(edge, 0.25, {
							Color = active and Theme.Accent or WHITE,
							Transparency = active and 0.4 or 0.92,
						})
					end
					local function toList()
						local out = {}
						for _, o in ipairs(options) do
							if selected[o] then
								table.insert(out, o)
							end
						end
						return out
					end
					local function paint()
						head.BackgroundColor3 = lift(0.1)
						head.BackgroundTransparency = 0.3
						local names = toList()
						summaryLabel.Text = #names == 0 and "None" or (#names <= 2 and table.concat(names, ", ") or (#names .. " selected"))
						list.ScrollBarImageColor3 = Theme.Accent
						for option, b in pairs(items) do
							local on = selected[option] == true
							b.Text = (on and "[x]  " or "[  ]  ") .. tostring(option)
							b.Font = Fonts[Theme.Font][on and 2 or 1]
							b.TextColor3 = on and Theme.Accent or sub()
						end
					end
					themed(paint)

					local function setOpen(state)
						open = state
						tween(r, 0.3, { Size = UDim2.new(1, 0, 0, open and openHeight() or 36) })
						tween(arrow, 0.3, { Rotation = open and 90 or 0 }, Enum.EasingStyle.Back)
						edgeState()
						if open then
							for i, b in ipairs(itemList) do
								b.TextTransparency = 1
								task.delay(0.03 * (i - 1) + 0.05, function()
									tween(b, 0.25, { TextTransparency = 0 })
								end)
							end
						end
					end

					local function commit()
						if flag then
							Library.Flags[flag] = toList()
						end
						paint()
						queueSave()
						if opts.Callback then
							local copy = {}
							for k, v in pairs(selected) do
								copy[k] = v
							end
							task.spawn(opts.Callback, copy)
						end
					end

					local function toggleOption(option)
						if selected[option] then
							selected[option] = nil
						else
							if exclusive then
								if option == exclusive then
									selected = {}
								else
									selected[exclusive] = nil
								end
							end
							selected[option] = true
						end
						if exclusive and next(selected) == nil then
							selected[exclusive] = true
						end
						commit()
					end

					local function build()
						for _, b in pairs(items) do
							b:Destroy()
						end
						items, itemList = {}, {}
						for i, option in ipairs(options) do
							local b = new("TextButton", {
								Size = UDim2.new(1, 0, 0, itemHeight),
								BackgroundColor3 = WHITE,
								BackgroundTransparency = 1,
								BorderSizePixel = 0,
								Text = tostring(option),
								TextSize = 13,
								TextXAlignment = Enum.TextXAlignment.Left,
								AutoButtonColor = false,
								LayoutOrder = i,
							}, list)
							corner(b, 7)
							new("UIPadding", { PaddingLeft = UDim.new(0, 12) }, b)
							b.MouseEnter:Connect(function()
								tween(b, 0.15, { BackgroundTransparency = 0.92 })
							end)
							b.MouseLeave:Connect(function()
								tween(b, 0.15, { BackgroundTransparency = 1 })
							end)
							b.MouseButton1Click:Connect(function()
								toggleOption(option)
							end)
							items[option] = b
							itemList[i] = b
						end
						list.Size = UDim2.new(1, 0, 0, math.max(1, math.min(#options, 5)) * (itemHeight + 2))
						paint()
						if open then
							r.Size = UDim2.new(1, 0, 0, openHeight())
						end
					end
					build()

					function object:Get()
						local copy = {}
						for k, v in pairs(selected) do
							copy[k] = v
						end
						return copy
					end
					function object:Set(listOrSet)
						selected = {}
						for k, v in pairs(listOrSet or {}) do
							if v == true then
								selected[k] = true
							elseif type(v) == "string" then
								selected[v] = true
							end
						end
						if exclusive and next(selected) == nil then
							selected[exclusive] = true
						end
						commit()
					end
					function object:Clear()
						selected = {}
						if exclusive then
							selected[exclusive] = true
						end
						commit()
					end
					function object:SetOptions(newOptions)
						options = newOptions
						for k in pairs(selected) do
							if not table.find(options, k) then
								selected[k] = nil
							end
						end
						build()
					end
					function object:SetVisible(visible, instant)
						if not visible and open then
							open = false
							edgeState()
						end
						rowVisible(r, 36, visible, instant, true)
					end

					head.MouseEnter:Connect(function()
						hovering = true
						edgeState()
					end)
					head.MouseLeave:Connect(function()
						hovering = false
						edgeState()
					end)
					head.MouseButton1Click:Connect(function()
						setOpen(not open)
					end)
					register(flag, toList(), function(v)
						object:Set(v)
					end)
					return object
				end

				function sec:AddColorPicker(opts)
					local flag = flagFor(opts)
					local value = opts.Default or WHITE
					local h, s, v = value:ToHSV()
					local open = false
					local object = {}

					local r = row(30)
					r.ClipsDescendants = true
					local head = new("TextButton", {
						Size = UDim2.new(1, 0, 0, 30),
						BackgroundTransparency = 1,
						Text = "",
						AutoButtonColor = false,
					}, r)
					local l = label(head, opts.Name, 13)
					l.Size = UDim2.new(1, -56, 1, 0)
					local swatch = new("Frame", {
						AnchorPoint = Vector2.new(1, 0.5),
						Position = UDim2.fromScale(1, 0.5),
						Size = UDim2.fromOffset(38, 20),
						BorderSizePixel = 0,
					}, head)
					corner(swatch, 6)
					stroke(swatch, 0.75)
					local swatchScale = new("UIScale", {}, swatch)
					head.MouseEnter:Connect(function()
						tween(swatchScale, 0.25, { Scale = 1.08 }, Enum.EasingStyle.Back)
					end)
					head.MouseLeave:Connect(function()
						tween(swatchScale, 0.25, { Scale = 1 })
					end)

					local body = new("Frame", {
						Position = UDim2.fromOffset(0, 36),
						Size = UDim2.new(1, 0, 0, 148),
						BackgroundTransparency = 1,
					}, r)

					local sv = new("Frame", {
						Size = UDim2.new(1, -30, 0, 114),
						BorderSizePixel = 0,
					}, body)
					corner(sv, 7)
					local whiteLayer = new("Frame", {
						Size = UDim2.fromScale(1, 1),
						BackgroundColor3 = WHITE,
						BorderSizePixel = 0,
					}, sv)
					corner(whiteLayer, 7)
					new("UIGradient", { Transparency = NumberSequence.new(0, 1) }, whiteLayer)
					local blackLayer = new("Frame", {
						Size = UDim2.fromScale(1, 1),
						BackgroundColor3 = BLACK,
						BorderSizePixel = 0,
					}, sv)
					corner(blackLayer, 7)
					new("UIGradient", {
						Rotation = 90,
						Transparency = NumberSequence.new({
							NumberSequenceKeypoint.new(0, 1),
							NumberSequenceKeypoint.new(1, 0),
						}),
					}, blackLayer)
					local svCursor = new("Frame", {
						AnchorPoint = Vector2.new(0.5, 0.5),
						Size = UDim2.fromOffset(12, 12),
						BackgroundTransparency = 1,
						ZIndex = 3,
					}, sv)
					corner(svCursor, 6)
					stroke(svCursor, 0, WHITE, 2)

					local hue = new("Frame", {
						Position = UDim2.new(1, -20, 0, 0),
						Size = UDim2.fromOffset(20, 114),
						BackgroundColor3 = WHITE,
						BorderSizePixel = 0,
					}, body)
					corner(hue, 7)
					local stops = {}
					for i = 0, 6 do
						table.insert(stops, ColorSequenceKeypoint.new(i / 6, Color3.fromHSV(i / 6, 1, 1)))
					end
					new("UIGradient", { Rotation = 90, Color = ColorSequence.new(stops) }, hue)
					local hueCursor = new("Frame", {
						AnchorPoint = Vector2.new(0.5, 0.5),
						Size = UDim2.new(1, 4, 0, 4),
						BackgroundColor3 = WHITE,
						BorderSizePixel = 0,
						ZIndex = 3,
					}, hue)
					corner(hueCursor, 2)
					stroke(hueCursor, 0.4, BLACK)

					local hex = new("TextBox", {
						Position = UDim2.fromOffset(0, 122),
						Size = UDim2.new(1, 0, 0, 26),
						BorderSizePixel = 0,
						Text = "",
						PlaceholderText = "#FFFFFF",
						ClearTextOnFocus = false,
						TextSize = 13,
					}, body)
					corner(hex, 7)
					local hexEdge = stroke(hex, 0.92)
					themed(function()
						hex.Font = Fonts[Theme.Font][1]
						hex.TextColor3 = Theme.Text
						hex.PlaceholderColor3 = sub()
						hex.BackgroundColor3 = lift(0.1)
						hex.BackgroundTransparency = 0.3
					end)
					hex.Focused:Connect(function()
						tween(hexEdge, 0.2, { Color = Theme.Accent, Transparency = 0.35 })
					end)

					local function toHex(color)
						return string.format(
							"#%02X%02X%02X",
							math.round(color.R * 255),
							math.round(color.G * 255),
							math.round(color.B * 255)
						)
					end

					local function show()
						value = Color3.fromHSV(h, s, v)
						swatch.BackgroundColor3 = value
						sv.BackgroundColor3 = Color3.fromHSV(h, 1, 1)
						svCursor.Position = UDim2.fromScale(s, 1 - v)
						hueCursor.Position = UDim2.fromScale(0.5, h)
						hex.Text = toHex(value)
					end
					show()

					local function commit()
						show()
						if flag then
							Library.Flags[flag] = value
						end
						queueSave()
						if opts.Callback then
							task.spawn(opts.Callback, value)
						end
					end

					function object:Set(color)
						if typeof(color) ~= "Color3" then
							return
						end
						h, s, v = color:ToHSV()
						commit()
					end
					function object:Get()
						return value
					end

					drag(sv, function(position)
						s = math.clamp((position.X - sv.AbsolutePosition.X) / sv.AbsoluteSize.X, 0, 1)
						v = 1 - math.clamp((position.Y - sv.AbsolutePosition.Y) / sv.AbsoluteSize.Y, 0, 1)
						commit()
					end, function()
						tween(svCursor, 0.2, { Size = UDim2.fromOffset(16, 16) }, Enum.EasingStyle.Back)
					end, function()
						tween(svCursor, 0.25, { Size = UDim2.fromOffset(12, 12) }, Enum.EasingStyle.Back)
					end)
					drag(hue, function(position)
						h = math.clamp((position.Y - hue.AbsolutePosition.Y) / hue.AbsoluteSize.Y, 0, 0.999)
						commit()
					end)

					hex.FocusLost:Connect(function()
						tween(hexEdge, 0.25, { Color = WHITE, Transparency = 0.92 })
						local text = hex.Text:gsub("#", "")
						local n = #text == 6 and tonumber(text, 16)
						if n then
							object:Set(Color3.fromRGB(math.floor(n / 65536) % 256, math.floor(n / 256) % 256, n % 256))
						else
							show()
						end
					end)

					head.MouseButton1Click:Connect(function()
						open = not open
						tween(r, 0.35, { Size = UDim2.new(1, 0, 0, open and 184 or 30) })
					end)

					register(flag, value, function(color)
						object:Set(color)
					end)
					return object
				end



				function sec:AddColorRow(opts)
					local flag = flagFor(opts)
					local defaults = opts.Defaults
					local n = #defaults
					local values = {}
					local swatches = {}
					local strokes = {}
					local selected = nil
					local open = false
					local object = {}
					local picker

					local r = row(30)
					r.ClipsDescendants = true
					local head = new("Frame", {
						Size = UDim2.new(1, 0, 0, 30),
						BackgroundTransparency = 1,
					}, r)
					local l = label(head, opts.Name, 13)
					l.Size = UDim2.new(1, -(n * 44 + 4), 1, 0)

					local function paintSelection()
						for i, edge in ipairs(strokes) do
							local on = open and selected == i
							tween(edge, 0.2, { Transparency = on and 0 or 0.75 })
						end
					end

					for i = 1, n do
						values[i] = defaults[i]
						local sw = new("TextButton", {
							AnchorPoint = Vector2.new(1, 0.5),
							Position = UDim2.new(1, -(n - i) * 44, 0.5, 0),
							Size = UDim2.fromOffset(38, 20),
							BackgroundColor3 = values[i],
							BorderSizePixel = 0,
							Text = "",
							AutoButtonColor = false,
						}, head)
						corner(sw, 6)
						strokes[i] = stroke(sw, 0.75)
						local swScale = new("UIScale", {}, sw)
						swatches[i] = sw
						sw.MouseEnter:Connect(function()
							tween(swScale, 0.25, { Scale = 1.1 }, Enum.EasingStyle.Back)
						end)
						sw.MouseLeave:Connect(function()
							tween(swScale, 0.25, { Scale = 1 })
						end)
						sw.MouseButton1Click:Connect(function()
							if open and selected == i then
								open = false
							else
								open = true
								selected = i
								picker:Load(values[i])
							end
							paintSelection()
							tween(r, 0.35, { Size = UDim2.new(1, 0, 0, open and 184 or 30) })
						end)
					end

					picker = buildPicker(r, UDim2.fromOffset(0, 36), function(color)
						if selected then
							object:Set(selected, color, true)
						end
					end)

					function object:Set(i, color, fromPicker)
						if typeof(color) ~= "Color3" or not values[i] then
							return
						end
						values[i] = color
						swatches[i].BackgroundColor3 = color
						if flag then
							Library.Flags[flag .. "_" .. i] = color
						end
						if selected == i and not fromPicker then
							picker:Load(color)
						end
						queueSave()
						if opts.Callback then
							task.spawn(opts.Callback, table.clone(values))
						end
					end
					function object:Get()
						return values
					end
					function object:SetVisible(visible, instant)
						if not visible and open then
							open = false
							selected = nil
							paintSelection()
						end
						rowVisible(r, 30, visible, instant, true)
					end

					for i = 1, n do
						register(flag and (flag .. "_" .. i), values[i], function(color)
							object:Set(i, color)
						end)
					end
					return object
				end

				function sec:AddKeybind(opts)
					local flag = flagFor(opts)
					local key = opts.Default
					local listening = false
					local object = {}

					local r = row(30)
					local l = label(r, opts.Name, 13)
					l.Size = UDim2.new(1, -96, 1, 0)
					local b = new("TextButton", {
						AnchorPoint = Vector2.new(1, 0.5),
						Position = UDim2.fromScale(1, 0.5),
						Size = UDim2.fromOffset(88, 26),
						BorderSizePixel = 0,
						TextSize = 12,
						AutoButtonColor = false,
						Text = "",
					}, r)
					corner(b, 7)
					local edge = stroke(b, 0.92)

					local function paint()
						b.Text = listening and "..." or (key and key.Name or "None")
						b.Font = Fonts[Theme.Font][1]
						b.TextColor3 = listening and Theme.Accent or Theme.Text
						b.BackgroundColor3 = lift(0.1)
						b.BackgroundTransparency = 0.3
						edge.Color = listening and Theme.Accent or WHITE
						edge.Transparency = listening and 0.35 or 0.92
					end
					themed(paint)

					function object:Set(value)
						if type(value) == "string" then
							local ok, found = pcall(function()
								return Enum.KeyCode[value]
							end)
							key = ok and found or nil
						else
							key = value
						end
						if flag then
							Library.Flags[flag] = key and key.Name or "None"
						end
						paint()
						queueSave()
					end
					function object:Get()
						return key
					end

					b.MouseButton1Click:Connect(function()
						listening = true
						paint()
					end)
					connect(UserInputService.InputBegan, function(input, processed)
						if listening then
							if input.UserInputType == Enum.UserInputType.Keyboard then
								listening = false
								if input.KeyCode ~= Enum.KeyCode.Escape then
									object:Set(input.KeyCode)
								else
									paint()
								end
							end
							return
						end
						if not processed and key and input.KeyCode == key and opts.Callback then
							task.spawn(opts.Callback)
						end
					end)
					register(flag, key and key.Name or "None", function(value)
						object:Set(value)
					end)
					return object
				end

				function sec:AddTextbox(opts)
					local flag = flagFor(opts)
					local value = opts.Default or ""
					local object = {}
					local r = row(36)
					local input = new("TextBox", {
						Size = UDim2.fromScale(1, 1),
						BorderSizePixel = 0,
						Text = value,
						PlaceholderText = opts.Placeholder or opts.Name,
						ClearTextOnFocus = false,
						TextSize = 13,
						TextXAlignment = Enum.TextXAlignment.Left,
					}, r)
					corner(input, 9)
					local edge = stroke(input, 0.92)
					new("UIPadding", {
						PaddingLeft = UDim.new(0, 12),
						PaddingRight = UDim.new(0, 12),
					}, input)
					themed(function()
						input.Font = Fonts[Theme.Font][1]
						input.TextColor3 = Theme.Text
						input.PlaceholderColor3 = sub()
						input.BackgroundColor3 = lift(0.1)
						input.BackgroundTransparency = 0.3
					end)

					function object:Set(text)
						value = tostring(text)
						input.Text = value
						if flag then
							Library.Flags[flag] = value
						end
						queueSave()
						if opts.Callback then
							task.spawn(opts.Callback, value)
						end
					end
					function object:Get()
						return value
					end
					input.Focused:Connect(function()
						tween(edge, 0.25, { Color = Theme.Accent, Transparency = 0.35 })
					end)
					input.FocusLost:Connect(function()
						tween(edge, 0.3, { Color = WHITE, Transparency = 0.92 })
						object:Set(input.Text)
					end)
					register(flag, value, function(text)
						object:Set(text)
					end)
					return object
				end

				return sec
			end

			table.insert(tab.Subs, subTab)
			if not tab.CurrentSub then
				selectSub(subTab)
			end
			return subTab
		end

		table.insert(window.Tabs, tab)
		if not window.Current then
			window:Select(tab)
		end
		return tab
	end

	return window
end

function Library:Unload()
	for _, fn in ipairs(self.OnUnload or {}) do
		pcall(fn)
	end
	self.OnUnload = {}
	for _, connection in ipairs(self.Connections) do
		pcall(function()
			connection:Disconnect()
		end)
	end
	self.Connections = {}
	self.Updaters = {}
	if self.NotifyTemplate then
		pcall(function()
			self.NotifyTemplate:Destroy()
		end)
		self.NotifyTemplate = nil
	end
	if self.Gui then
		self.Gui:Destroy()
	end
end

local window = Library:CreateWindow({ Title = "curzs V3" })

local built, buildError = pcall(function()

local function safe(name, fn)
	local ok, err = pcall(fn)
	if not ok then
		warn("[curzs V3] " .. name .. " failed: " .. tostring(err))
		pcall(function()
			Library:Notify(name .. " failed to load")
		end)
	end
end

local mainTab = window:AddTab("Main", Assets.Main)
local playerTab = window:AddTab("Player", Assets.Player)
local visualsTab = window:AddTab("Visuals", Assets.Visuals)
local miscTab = window:AddTab("Misc", Assets.Misc)
local settingsTab = window:AddTab("UI Settings", Assets.Settings)

local aimbotTab = mainTab:AddSubTab("Aimbot")
local rageTab = mainTab:AddSubTab("Rage")

local whiteTab = playerTab:AddSubTab("Whitelist")
local blackTab = playerTab:AddSubTab("Blacklist")

local espTab = visualsTab:AddSubTab("Player Visuals")

local autoTab = miscTab:AddSubTab("Auto Buy")

local uiTab = settingsTab:AddSubTab("UI Settings")
local cfgTab = settingsTab:AddSubTab("Config")


local Core = {
	Lists = { white = { ids = {}, feat = {} }, black = { ids = {}, feat = {} } },
}

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude

Core.PartOptions = {
	"Closest", "Head", "UpperTorso", "LowerTorso", "HumanoidRootPart",
	"LeftUpperArm", "LeftLowerArm", "LeftHand", "RightUpperArm", "RightLowerArm", "RightHand",
	"LeftUpperLeg", "LeftLowerLeg", "LeftFoot", "RightUpperLeg", "RightLowerLeg", "RightFoot",
	"Torso", "Left Arm", "Right Arm", "Left Leg", "Right Leg",
}

Core.Fallback = {
	UpperTorso = "Torso", LowerTorso = "Torso", Torso = "UpperTorso",
	LeftUpperArm = "Left Arm", LeftLowerArm = "Left Arm", LeftHand = "Left Arm",
	RightUpperArm = "Right Arm", RightLowerArm = "Right Arm", RightHand = "Right Arm",
	LeftUpperLeg = "Left Leg", LeftLowerLeg = "Left Leg", LeftFoot = "Left Leg",
	RightUpperLeg = "Right Leg", RightLowerLeg = "Right Leg", RightFoot = "Right Leg",
	["Left Arm"] = "LeftUpperArm", ["Right Arm"] = "RightUpperArm",
	["Left Leg"] = "LeftUpperLeg", ["Right Leg"] = "RightUpperLeg",
}

function Core.alive(player, minHp)
	local char = player.Character
	if not char then
		return nil
	end
	local hum = char:FindFirstChildOfClass("Humanoid")
	if not hum or hum.Health <= (minHp or 0) then
		return nil
	end
	return char, hum
end

function Core.toScreen(c, pos)
	local p, on = c:WorldToViewportPoint(pos)
	return Vector2.new(p.X, p.Y), on and p.Z > 0
end

function Core.matches(name, set)
	for sel in pairs(set) do
		if sel == name or Core.Fallback[sel] == name then
			return true
		end
	end
	return false
end

function Core.pickPart(c, char, origin, set)
	local all = set.Closest or next(set) == nil
	local best, bestD
	for _, part in ipairs(char:GetChildren()) do
		if part:IsA("BasePart") then
			local ok
			if all then
				ok = part.Name ~= "HumanoidRootPart"
			else
				ok = Core.matches(part.Name, set)
			end
			if ok then
				local sp, on = Core.toScreen(c, part.Position)
				if on then
					local d = (sp - origin).Magnitude
					if not bestD or d < bestD then
						best, bestD = part, d
					end
				end
			end
		end
	end
	return best, bestD
end

function Core.visible(c, part, char)
	rayParams.FilterDescendantsInstances = { LocalPlayer.Character, char }
	local origin = c.CFrame.Position
	return workspace:Raycast(origin, part.Position - origin, rayParams) == nil
end

function Core.canTarget(player, feature)
	local w, b = Core.Lists.white, Core.Lists.black
	local id = player.UserId
	if w.feat[feature] and w.ids[id] then
		return false
	end
	if (b.feat[feature] or b.feat.All) and next(b.ids) and not b.ids[id] then
		return false
	end
	return true
end

function Core.isKnocked(char)
	local be = char and char:FindFirstChild("BodyEffects")
	local ko = be and be:FindFirstChild("K.O")
	return ko ~= nil and ko.Value == true
end

-- "black" wins when a player is on both lists
function Core.listStatus(player)
	local id = player.UserId
	if Core.Lists.black.ids[id] then
		return "black"
	end
	if Core.Lists.white.ids[id] then
		return "white"
	end
	return nil
end

function Core.nearestTarget(cfg, feature, c, center)
	local bestPlayer, bestD
	for _, player in ipairs(Players:GetPlayers()) do
		if player ~= LocalPlayer and Core.canTarget(player, feature) then
			local char = Core.alive(player, 2)
			if char and not (cfg.knock and Core.isKnocked(char)) then
				local part, d = Core.pickPart(c, char, center, cfg.parts)
				if part and d <= cfg.fovRef.Size and (not cfg.wall or Core.visible(c, part, char)) then
					if not bestD or d < bestD then
						bestPlayer, bestD = player, d
					end
				end
			end
		end
	end
	return bestPlayer
end

Core.PuppetReq = {}
local puppet = { real = nil, set = false }
connect(RunService.Heartbeat, function()
	local best
	for _, req in pairs(Core.PuppetReq) do
		if not best or req.pri > best.pri then
			best = req
		end
	end
	if not best then
		return
	end
	local ch = LocalPlayer.Character
	local root = ch and ch:FindFirstChild("HumanoidRootPart")
	if not root then
		return
	end
	puppet.real = root.CFrame
	puppet.set = true
	local ok, cf = pcall(best.fn, puppet.real)
	if ok and cf then
		root.CFrame = cf
	end
end)
local puppetBind = "CurzsPuppet" .. HttpService:GenerateGUID(false)
RunService:BindToRenderStep(puppetBind, Enum.RenderPriority.First.Value, function()
	if puppet.set then
		puppet.set = false
		local ch = LocalPlayer.Character
		local root = ch and ch:FindFirstChild("HumanoidRootPart")
		if root and puppet.real then
			root.CFrame = puppet.real
		end
	end
end)

Core.flickSaved = nil
function Core.flick(pos)
	local c = workspace.CurrentCamera
	if not c then
		return
	end
	if Core.flickSaved then
		c.CFrame = Core.flickSaved
	end
	local real = c.CFrame
	local mouse = UserInputService:GetMouseLocation()
	local ray = c:ViewportPointToRay(mouse.X, mouse.Y).Direction.Unit
	local origin = real.Position
	local toTarget = (pos - origin).Unit
	local axis = ray:Cross(toTarget)
	if axis.Magnitude < 1e-5 then
		return
	end
	local angle = math.acos(math.clamp(ray:Dot(toTarget), -1, 1))
	Core.flickSaved = real
	Core.flickTime = os.clock()
	c.CFrame = CFrame.new(origin) * CFrame.fromAxisAngle(axis.Unit, angle) * real.Rotation
end

function Core.flickAt(camPos, pos)
	local c = workspace.CurrentCamera
	if not c then
		return
	end
	if Core.flickSaved then
		c.CFrame = Core.flickSaved
	end
	local real = c.CFrame
	local base = CFrame.lookAt(camPos, pos)
	c.CFrame = base
	local mouse = UserInputService:GetMouseLocation()
	local ray = c:ViewportPointToRay(mouse.X, mouse.Y).Direction.Unit
	local toTarget = (pos - camPos).Unit
	local axis = ray:Cross(toTarget)
	Core.flickSaved = real
	Core.flickTime = os.clock()
	if axis.Magnitude >= 1e-5 then
		local angle = math.acos(math.clamp(ray:Dot(toTarget), -1, 1))
		c.CFrame = CFrame.new(camPos) * CFrame.fromAxisAngle(axis.Unit, angle) * base.Rotation
	end
end
function Core.unflick()
	if Core.flickSaved then
		local c = workspace.CurrentCamera
		if c then
			c.CFrame = Core.flickSaved
		end
		Core.flickSaved = nil
	end
end
local flickBind = "CurzsFlick" .. HttpService:GenerateGUID(false)
RunService:BindToRenderStep(flickBind, Enum.RenderPriority.First.Value, Core.unflick)
table.insert(Library.OnUnload, function()
	Core.PuppetReq = {}
	pcall(RunService.UnbindFromRenderStep, RunService, puppetBind)
	pcall(RunService.UnbindFromRenderStep, RunService, flickBind)
	pcall(Core.unflick)
	local ch = LocalPlayer.Character
	local root = ch and ch:FindFirstChild("HumanoidRootPart")
	if puppet.set and root and puppet.real then
		root.CFrame = puppet.real
	end
end)

local camHold = { n = 0, cf = nil, kind = nil }
local camHoldBind = "CurzsCamHold" .. HttpService:GenerateGUID(false)
function Core.holdCamera(on)
	if on then
		camHold.n += 1
		if camHold.n == 1 then
			local c = workspace.CurrentCamera
			if c then
				camHold.cf, camHold.kind = c.CFrame, c.CameraType
				c.CameraType = Enum.CameraType.Scriptable
				RunService:BindToRenderStep(camHoldBind, Enum.RenderPriority.Camera.Value + 10, function()
					local cam = workspace.CurrentCamera
					if cam and camHold.cf then
						cam.CFrame = camHold.cf
					end
				end)
			end
		end
	else
		camHold.n = math.max(camHold.n - 1, 0)
		if camHold.n == 0 and camHold.cf then
			pcall(RunService.UnbindFromRenderStep, RunService, camHoldBind)
			local c = workspace.CurrentCamera
			if c then
				c.CameraType = camHold.kind or Enum.CameraType.Custom
				c.CFrame = camHold.cf
			end
			camHold.cf = nil
		end
	end
end
table.insert(Library.OnUnload, function()
	camHold.n = 1
	Core.holdCamera(false)
end)

local ReplicatedStorageCore = game:GetService("ReplicatedStorage")
function Core.sendAim(pos)
	local ev = ReplicatedStorageCore:FindFirstChild("MainEvent")
	if ev then
		pcall(ev.FireServer, ev, "UpdateMousePos", pos)
	end
end

function Core.setGroup(rows, state, instant)
	for i, object in ipairs(rows) do
		if instant then
			object:SetVisible(state, true)
		else
			task.delay((i - 1) * 0.06, function()
				object:SetVisible(state)
			end)
		end
	end
end

function Core.seq(colors)
	return ColorSequence.new({
		ColorSequenceKeypoint.new(0, colors[1]),
		ColorSequenceKeypoint.new(0.5, colors[2]),
		ColorSequenceKeypoint.new(1, colors[3]),
	})
end

local fovGui = new("ScreenGui", {
	Name = HttpService:GenerateGUID(false),
	ResetOnSpawn = false,
	IgnoreGuiInset = true,
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	DisplayOrder = 998,
})
protectGui(fovGui)
table.insert(Library.OnUnload, function()
	fovGui:Destroy()
end)

function Core.makeFov(outline, fill)
	local f = { Show = false, FillOn = false, Opacity = 25, Speed = 60, Size = 150, Outline = outline, Fill = fill }
	local frame = new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(300, 300),
		BackgroundColor3 = WHITE,
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Visible = false,
	}, fovGui)
	corner(frame, 1000)
	local st = stroke(frame, 0, WHITE, 2)
	local strokeGrad = new("UIGradient", {}, st)
	local fillGrad = new("UIGradient", {}, frame)
	function f:Apply()
		strokeGrad.Color = Core.seq(f.Outline)
		fillGrad.Color = Core.seq(f.Fill)
	end
	function f:Update(pos)
		if not f.Show then
			frame.Visible = false
			return
		end
		frame.Visible = true
		frame.Size = UDim2.fromOffset(f.Size * 2, f.Size * 2)
		frame.Position = UDim2.fromOffset(pos.X, pos.Y)
		local t = os.clock()

		strokeGrad.Rotation = (t * f.Speed) % 360
		strokeGrad.Offset = Vector2.new(math.sin(t * 0.9) * 0.3, math.cos(t * 0.7) * 0.3)
		fillGrad.Rotation = (-t * f.Speed * 0.6) % 360
		fillGrad.Offset = Vector2.new(math.cos(t * 0.6) * 0.3, math.sin(t * 0.8) * 0.3)
		st.Thickness = 2 + math.sin(t * 2) * 0.35
		frame.BackgroundTransparency = f.FillOn and (1 - f.Opacity / 100) or 1
	end
	function f:Destroy()
		frame:Destroy()
	end
	table.insert(Library.OnUnload, function()
		pcall(frame.Destroy, frame)
	end)
	f:Apply()
	return f
end

function Core.fovUI(sec, f, prefix)
	sec:AddToggle({
		Name = "Show FOV",
		Flag = prefix .. "_showfov",
		Callback = function(state)
			f.Show = state
		end,
	})
	local sizeSlider = sec:AddSlider({
		Name = "FOV Size",
		Min = 20,
		Max = 600,
		Default = f.Size,
		Suffix = "px",
		Flag = prefix .. "_fovsize",
		Callback = function(value)
			f.Size = value
		end,
	})
	sec:AddColorRow({
		Name = "Outline",
		Defaults = f.Outline,
		Flag = prefix .. "_fovout",
		Callback = function(colors)
			f.Outline = colors
			f:Apply()
		end,
	})
	sec:AddToggle({
		Name = "Fill FOV",
		Flag = prefix .. "_fillfov",
		Callback = function(state)
			f.FillOn = state
		end,
	})
	sec:AddColorRow({
		Name = "Fill",
		Defaults = f.Fill,
		Flag = prefix .. "_fovfill",
		Callback = function(colors)
			f.Fill = colors
			f:Apply()
		end,
	})
	sec:AddSlider({
		Name = "Fill Opacity",
		Min = 0,
		Max = 100,
		Default = f.Opacity,
		Flag = prefix .. "_fillop",
		Callback = function(value)
			f.Opacity = value
		end,
	})
	sec:AddSlider({
		Name = "Animation Speed",
		Min = 0,
		Max = 360,
		Default = f.Speed,
		Suffix = "",
		Flag = prefix .. "_fovspeed",
		Callback = function(value)
			f.Speed = value
		end,
	})
	return sizeSlider
end

function Core.hitUI(sec, cfg, prefix, defaultPart)
	defaultPart = defaultPart or "Closest"
	return sec:AddMultiDropdown({
		Name = "Hit Part",
		Options = Core.PartOptions,
		Default = { defaultPart },
		Exclusive = defaultPart,
		Flag = prefix .. "_parts",
		Callback = function(set)
			cfg.parts = set
		end,
	})
end

safe("Aimbot", function()
	local mousemoverel = exec("mousemoverel")
	local fov = Core.makeFov(
		{ Color3.fromRGB(255, 90, 150), Color3.fromRGB(170, 110, 255), Color3.fromRGB(90, 200, 255) },
		{ Color3.fromRGB(255, 90, 150), Color3.fromRGB(150, 100, 255), Color3.fromRGB(80, 190, 255) }
	)
	local cfg = {
		parts = { Head = true },
		fovRef = fov,
		wall = false,
		knock = false,
		sticky = true,
		enabled = false,
		locked = nil,
		lockTime = 0,
		acc = Vector2.zero,
		smR = 35, smL = 35, smJ = 45,
		stR = 100, stL = 100, stJ = 100,
		humanize = 0,
		shaky = false,
		shR = 2, shL = 2, shJ = 2,
	}

	local function alphaFor(percent, dt)
		local s = math.clamp(percent / 100, 0, 1)
		local a60 = 1 - s * 0.98
		return 1 - (1 - a60) ^ (dt * 60)
	end


	local function resolve(c, player)
		local char = Core.alive(player, 0)
		if not char then
			return nil
		end

		local all = cfg.parts.Closest or next(cfg.parts) == nil
		local center = c.ViewportSize / 2
		local best, bestD
		for _, part in ipairs(char:GetChildren()) do
			if part:IsA("BasePart") then
				local ok = all and part.Name ~= "HumanoidRootPart" or Core.matches(part.Name, cfg.parts)
				if ok then
					local sp = c:WorldToViewportPoint(part.Position)
					local d = (Vector2.new(sp.X, sp.Y) - center).Magnitude
					if not bestD or d < bestD then
						best, bestD = part, d
					end
				end
			end
		end
		return best and char or nil, best
	end

	local warned = false

	local function step(dt)
		local c = workspace.CurrentCamera
		if not c then
			return
		end
		fov:Update(UserInputService:GetMouseLocation())
		if not cfg.enabled then
			cfg.locked = nil
			cfg.acc = Vector2.zero
			return
		end

		-- Acquire once, then retain the same Player object until Aimbot is disabled.
		local player = cfg.locked
		if player and cfg.knock and Core.isKnocked(player.Character) then
			player = nil -- knocked target: drop the lock and look for someone standing
		end
		if not player or player.Parent ~= Players then
			player = Core.nearestTarget(cfg, "Aimbot", c, c.ViewportSize / 2)
			cfg.locked = player
			cfg.lockTime = os.clock()
			cfg.acc = Vector2.zero
		end
		if not player then
			return
		end

		-- If the target is dead/respawning, keep the Player lock and resume when
		-- their next character becomes alive. Do not select someone else.
		local char, part = resolve(c, player)
		if not (char and part) then
			return
		end

		if cfg.wall and not Core.visible(c, part, char) then
			return
		end

		local hum = char:FindFirstChildOfClass("Humanoid")
		local root = char:FindFirstChild("HumanoidRootPart") or part
		local vel = root.AssemblyLinearVelocity
		local side = vel:Dot(c.CFrame.RightVector)
		local air = math.abs(vel.Y) > 7
		if hum then
			local st = hum:GetState()
			air = air or st == Enum.HumanoidStateType.Jumping or st == Enum.HumanoidStateType.Freefall
		end

		local smX, stX, shX = (cfg.smR + cfg.smL) / 2, (cfg.stR + cfg.stL) / 2, (cfg.shR + cfg.shL) / 2
		if side > 3 then
			smX, stX, shX = cfg.smR, cfg.stR, cfg.shR
		elseif side < -3 then
			smX, stX, shX = cfg.smL, cfg.stL, cfg.shL
		end
		local smY, stY, shY = smX, stX, shX
		if air then
			smY, stY, shY = cfg.smJ, cfg.stJ, cfg.shJ
		else
			smY, stY, shY = (cfg.smR + cfg.smL) / 2, (cfg.stR + cfg.stL) / 2, (cfg.shR + cfg.shL) / 2
		end

		local h = cfg.humanize / 100
		local t = os.clock()
		local ramp, breathe = 1, 1
		local drift = Vector2.zero
		if h > 0 then
			ramp = math.clamp((t - cfg.lockTime) / (0.06 + 0.4 * h), 0, 1)
			breathe = 1 - 0.5 * h * (0.5 + 0.5 * math.noise(t * 1.3, 0.5, 0))
			drift = Vector2.new(math.noise(t * 2.1, 1.5, 0), math.noise(t * 1.7, 7.5, 0)) * h * 9
		end
		local ax = alphaFor(smX, dt) * (stX / 100) * ramp * breathe
		local ay = alphaFor(smY, dt) * (stY / 100) * ramp * breathe

		local off = drift
		if cfg.shaky then
			off += Vector2.new((math.random() - 0.5) * 2 * shX * 2.2, (math.random() - 0.5) * 2 * shY * 2.2)
		end

		-- Camera mode: rotate the camera directly, regardless of mouse position
		-- or whether the target has moved outside the screen/FOV.
		local cf = c.CFrame
		local delta = part.Position - cf.Position
		if delta.Magnitude < 1e-4 then
			return
		end
		local function yp(v)
			return math.atan2(-v.X, -v.Z), math.asin(math.clamp(v.Y, -1, 1))
		end
		local cy, cp = yp(cf.LookVector)
		local gy, gp = yp(delta.Unit)
		local dy = ((gy - cy + math.pi) % (2 * math.pi)) - math.pi
		local viewport = c.ViewportSize
		local vFov = math.rad(c.FieldOfView)
		local aspect = viewport.X / math.max(viewport.Y, 1)
		local hFov = 2 * math.atan(math.tan(vFov / 2) * aspect)
		local offYaw = off.X / math.max(viewport.X, 1) * hFov
		local offPitch = -off.Y / math.max(viewport.Y, 1) * vFov
		c.CFrame = CFrame.new(cf.Position)
			* CFrame.Angles(0, cy + dy * ax + offYaw, 0)
			* CFrame.Angles(math.clamp(cp + (gp - cp) * ay + offPitch, -1.5, 1.5), 0, 0)
	end

	local bindName = "CurzsAimbot" .. HttpService:GenerateGUID(false)
	RunService:BindToRenderStep(bindName, Enum.RenderPriority.Camera.Value + 1, function(dt)
		local ok, err = pcall(step, dt)
		if not ok then
			warn("[curzs V3] aimbot: " .. tostring(err))
		end
	end)
	table.insert(Library.OnUnload, function()
		pcall(RunService.UnbindFromRenderStep, RunService, bindName)
	end)


	local ctl = {}
	local blatantObj, wallObj, shakyObj, hitDrop, fovSize
	local function slider(sec, name, key, flag, min, max, default, suffix)
		ctl[key] = sec:AddSlider({
			Name = name,
			Min = min,
			Max = max,
			Default = default,
			Suffix = suffix,
			Flag = flag,
			Callback = function(value)
				cfg[key] = value
			end,
		})
	end

	local main = aimbotTab:AddSection("Aimbot", 1)
	main:AddToggle({
		Name = "Enable",
		Flag = "aim_enable",
		Keybind = {
			Mode = "Toggle",
			Title = "Aimbot",
			OnActive = function(active)
				cfg.enabled = active
				cfg.locked = nil
				cfg.lockTime = os.clock()
			end,
		},
	})
	local PRESETS = {
		Legit = { smR = 65, smL = 65, smJ = 75, stR = 60, stL = 60, stJ = 60, humanize = 60, shaky = true, shR = 1, shL = 1, shJ = 1, wall = true, fov = 80, part = "UpperTorso" },
		Mid = { smR = 35, smL = 35, smJ = 45, stR = 85, stL = 85, stJ = 85, humanize = 30, shaky = false, shR = 2, shL = 2, shJ = 2, wall = true, fov = 150, part = "Head" },
		Rage = { smR = 0, smL = 0, smJ = 0, stR = 100, stL = 100, stJ = 100, humanize = 0, shaky = false, shR = 2, shL = 2, shJ = 2, wall = false, fov = 600, part = "Head" },
	}
	local function applyPreset(name)
		local p = PRESETS[name]
		if not p then
			return
		end
		if blatantObj and blatantObj:Get() then
			blatantObj:Set(false) -- restore its backup first so the preset wins
		end
		for _, key in ipairs({ "smR", "smL", "smJ", "stR", "stL", "stJ", "humanize", "shR", "shL", "shJ" }) do
			ctl[key]:Set(p[key])
		end
		shakyObj:Set(p.shaky)
		wallObj:Set(p.wall)
		fovSize:Set(p.fov)
		hitDrop:Set({ p.part })
		Library:Notify("Aimbot preset: " .. name)
	end
	main:AddDropdown({
		Name = "Preset",
		Options = { "Custom", "Legit", "Mid", "Rage" },
		Default = "Custom",
		Flag = false,
		Callback = applyPreset,
	})

	main:AddToggle({
		Name = "Sticky Aim",
		Flag = "aim_sticky",
		Callback = function(state)
			cfg.sticky = state
		end,
	})
	wallObj = main:AddToggle({
		Name = "Wall Check",
		Flag = "aim_wall",
		Callback = function(state)
			cfg.wall = state
		end,
	})
	main:AddToggle({
		Name = "Knocked Check",
		Flag = "aim_knock",
		Callback = function(state)
			cfg.knock = state
			cfg.locked = nil
		end,
	})
	local backup
	blatantObj = main:AddToggle({
		Name = "Blatant Config",
		Flag = "aim_blatant",
		Callback = function(state)
			if state then
				backup = {}
				for key, object in pairs(ctl) do
					backup[key] = object:Get()
				end
				backup.shaky = cfg.shaky
				for _, key in ipairs({ "smR", "smL", "smJ" }) do
					ctl[key]:Set(0)
				end
				for _, key in ipairs({ "stR", "stL", "stJ" }) do
					ctl[key]:Set(100)
				end
				ctl.humanize:Set(0)
				cfg.shaky = false
			elseif backup then
				for key, value in pairs(backup) do
					if ctl[key] then
						ctl[key]:Set(value)
					end
				end
				cfg.shaky = backup.shaky
				backup = nil
			end
		end,
	})
	hitDrop = Core.hitUI(aimbotTab:AddSection("Hit Part", 1), cfg, "aim", "Head")
	fovSize = Core.fovUI(aimbotTab:AddSection("FOV", 1), fov, "aim")

	local smooth = aimbotTab:AddSection("Smoothness", 2)
	slider(smooth, "Right Smoothness", "smR", "aim_sm_r", 0, 100, 35)
	slider(smooth, "Left Smoothness", "smL", "aim_sm_l", 0, 100, 35)
	slider(smooth, "Jump Smoothness", "smJ", "aim_sm_j", 0, 100, 45)

	local strength = aimbotTab:AddSection("Strength", 2)
	slider(strength, "Right Strength", "stR", "aim_st_r", 0, 100, 100)
	slider(strength, "Left Strength", "stL", "aim_st_l", 0, 100, 100)
	slider(strength, "Jump Strength", "stJ", "aim_st_j", 0, 100, 100)

	local human = aimbotTab:AddSection("Humanize", 2)
	slider(human, "Humanize (high = human, low = AI)", "humanize", "aim_human", 0, 100, 0)

	local shake = aimbotTab:AddSection("Shaky Aim", 2)
	local shRows = {}
	shakyObj = shake:AddToggle({
		Name = "Shaky Aim",
		Flag = "aim_shaky",
		Callback = function(state)
			cfg.shaky = state
			Core.setGroup(shRows, state)
		end,
	})
	slider(shake, "Right Shake", "shR", "aim_sh_r", 1, 5, 2, "")
	slider(shake, "Left Shake", "shL", "aim_sh_l", 1, 5, 2, "")
	slider(shake, "Jump Shake", "shJ", "aim_sh_j", 1, 5, 2, "")
	shRows = { ctl.shR, ctl.shL, ctl.shJ }
	Core.setGroup(shRows, false, true)
end)

local function myChar()
	local ch = LocalPlayer.Character
	return ch, ch and ch:FindFirstChildOfClass("Humanoid"), ch and ch:FindFirstChild("HumanoidRootPart")
end

local function buildList(tab, key, noun, features)
	local L = Core.Lists[key]
	local entries = {}
	local optionMap = {}
	local selected = {}
	local flagName = "list_" .. key

	local pickSec = tab:AddSection(noun .. " Players", 1)
	local picker = pickSec:AddMultiDropdown({
		Name = "Players",
		Options = {},
		Flag = false,
		Callback = function(set)
			selected = set
		end,
	})
	local listSec = tab:AddSection(noun .. "ed", 1)
	local holder = listSec:AddContainer()

	local function render()
		for _, child in ipairs(holder:GetChildren()) do
			if child:IsA("Frame") then
				child:Destroy()
			end
		end
		for i, e in ipairs(entries) do
			local rowFrame = new("Frame", {
				Size = UDim2.new(1, 0, 0, 46),
				BorderSizePixel = 0,
				LayoutOrder = i,
			}, holder)
			corner(rowFrame, 10)
			themed(function()
				rowFrame.BackgroundColor3 = lift(0.08)
				rowFrame.BackgroundTransparency = 0.3
			end)
			local avatar = new("ImageLabel", {
				Position = UDim2.fromOffset(6, 6),
				Size = UDim2.fromOffset(34, 34),
				BackgroundTransparency = 1,
				Image = string.format("rbxthumb://type=AvatarHeadShot&id=%d&w=48&h=48", e.id),
			}, rowFrame)
			corner(avatar, 17)
			local display = label(rowFrame, e.display, 13, true)
			display.Position = UDim2.fromOffset(48, 5)
			display.Size = UDim2.new(1, -96, 0, 18)
			local uname = label(rowFrame, "@" .. e.name, 12, false, true)
			uname.Position = UDim2.fromOffset(48, 23)
			uname.Size = UDim2.new(1, -96, 0, 16)
			local x = new("TextButton", {
				AnchorPoint = Vector2.new(1, 0.5),
				Position = UDim2.new(1, -8, 0.5, 0),
				Size = UDim2.fromOffset(26, 26),
				Text = "X",
				TextSize = 13,
				AutoButtonColor = false,
				BorderSizePixel = 0,
				BackgroundColor3 = Color3.fromRGB(200, 60, 70),
				BackgroundTransparency = 0.4,
			}, rowFrame)
			corner(x, 8)
			themed(function()
				x.Font = Fonts[Theme.Font][2]
				x.TextColor3 = Theme.Text
			end)
			x.MouseButton1Click:Connect(function()
				for n, entry in ipairs(entries) do
					if entry.id == e.id then
						table.remove(entries, n)
						break
					end
				end
				L.ids[e.id] = nil
				Library.Flags[flagName] = entries
				queueSave()
				render()
			end)
		end
	end

	local function rebuildIds()
		L.ids = {}
		for _, e in ipairs(entries) do
			L.ids[e.id] = true
		end
	end

	register(flagName, entries, function(list)
		entries = {}
		for _, e in ipairs(type(list) == "table" and list or {}) do
			if type(e) == "table" and e.id then
				table.insert(entries, { id = e.id, name = tostring(e.name), display = tostring(e.display) })
			end
		end
		Library.Flags[flagName] = entries
		rebuildIds()
		render()
	end)

	local lastKey
	local function refreshPlayers()
		optionMap = {}
		local names = {}
		for _, p in ipairs(Players:GetPlayers()) do
			if p ~= LocalPlayer then
				local text = p.DisplayName .. " (@" .. p.Name .. ")"
				optionMap[text] = p
				table.insert(names, text)
			end
		end
		table.sort(names)
		local key = table.concat(names, "|")
		if key ~= lastKey then
			lastKey = key
			picker:SetOptions(names)
		end
	end
	refreshPlayers()
	task.spawn(function()
		while Library.Gui and Library.Gui.Parent do
			task.wait(2)
			refreshPlayers()
		end
	end)
	connect(Players.PlayerAdded, refreshPlayers)
	connect(Players.PlayerRemoving, function()
		task.delay(0.2, refreshPlayers)
	end)

	pickSec:AddButton({
		Name = noun,
		Callback = function()
			local added = 0
			for text in pairs(selected) do
				local p = optionMap[text]
				if p and not L.ids[p.UserId] then
					table.insert(entries, { id = p.UserId, name = p.Name, display = p.DisplayName })
					L.ids[p.UserId] = true
					added += 1
				end
			end
			if added > 0 then
				picker:Clear()
				selected = {}
				Library.Flags[flagName] = entries
				queueSave()
				render()
			else
				Library:Notify("Pick a player first")
			end
		end,
	})

	local applies = tab:AddSection("Applies To", 2)
	for _, f in ipairs(features) do
		applies:AddToggle({
			Name = f[2],
			Flag = flagName .. "_" .. f[1],
			Callback = function(state)
				L.feat[f[1]] = state
			end,
		})
	end
	render()
end

safe("Whitelist", function()
	buildList(whiteTab, "white", "Whitelist", {
		{ "Aimbot", "Aimbot" },
		{ "ESP", "ESP" },
	})
end)
safe("Blacklist", function()
	buildList(blackTab, "black", "Blacklist", {
		{ "Aimbot", "Aimbot" },
		{ "ESP", "ESP" },
		{ "Ragebot", "Ragebot" },
		{ "All", "All" },
	})
end)

safe("Ragebot", function()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local VIM
	pcall(function()
		VIM = game:GetService("VirtualInputManager")
	end)
	local GUNS = { "[Double-Barrel SG]", "[Revolver]", "[TacticalShotgun]" }

	local MAG = { ["[Double-Barrel SG]"] = 2, ["[Revolver]"] = 6, ["[TacticalShotgun]"] = 5 }
	local STOMP_HEIGHT = 2.5
	local STOMP_SETTLE = 1.2 -- seconds to let the server register the teleport before Stomp Time starts counting
	local STOMP_MIN = 2.2 -- shortest total time on the target that the server reliably accepts a stomp in
	local stompCamBind = "CurzsStompCam" .. HttpService:GenerateGUID(false)
	local ATTACK_TIME, VOID_TIME = 1, 1
	local VOID_Y = 1e6
	local SWING = 10000
	local rb = {
		on = false, gun = GUNS[1], selected = "CLOSEST", waiting = false,
		reloading = false, reloadAt = 0, shots = 0, lastShot = 0, warnedGun = false,
		arrive = 0, phase = "attack", phaseT = 0, flip = 1, pull = true,
		stomp = false,
		autoswap = false, swapEvery = 1, swapCount = 0,
		closest = true, picked = {}, height = 8, stompTime = 1, lastTarget = nil,
	}
	local rstate = { on = false, origin = nil, mouseIcon = nil, mouseBehavior = nil }
	local stompS = { active = false, t0 = 0, camFree = false, heldN = 0, target = nil }
	local stompDone = setmetatable({}, { __mode = "k" }) -- targets already stomped for their current KO
	local stompTries = setmetatable({}, { __mode = "k" }) -- failed stomp trips for a target's current KO
	local gunShots, gunReloadAt = {}, {} -- Autoswap: per-gun shot count and last reload time

	local function isKnocked(char)
		local be = char and char:FindFirstChild("BodyEffects")
		local ko = be and be:FindFirstChild("K.O")
		return ko ~= nil and ko.Value == true
	end



	local pulledRoot, pulledCF = nil, nil
	local function releasePull()
		if pulledRoot then
			pcall(function()
				pulledRoot.Anchored = false
			end)
			pulledRoot, pulledCF = nil, nil
		end
	end
	connect(RunService.RenderStepped, function()
		if pulledRoot and pulledCF and pulledRoot.Parent then
			pulledRoot.CFrame = pulledCF
		end
	end)

	local rageMouseBind = "CurzsRageMouse" .. HttpService:GenerateGUID(false)
	local function showRageMouse()
		pcall(function()
			UserInputService.MouseIconEnabled = true
			UserInputService.MouseBehavior = Enum.MouseBehavior.Default
		end)
	end
	local function setRageMouseLock(active)
		if active then
			pcall(function()
				RunService:BindToRenderStep(rageMouseBind, Enum.RenderPriority.Last.Value, showRageMouse)
			end)
			showRageMouse()
		else
			pcall(function()
				RunService:UnbindFromRenderStep(rageMouseBind)
			end)
		end
	end

	local function enterReal(root)
		if rstate.on then
			showRageMouse()
			return
		end
		rstate.on = true
		rstate.origin = root.CFrame
		pcall(function()
			rstate.mouseIcon = UserInputService.MouseIconEnabled
			rstate.mouseBehavior = UserInputService.MouseBehavior
		end)
		setRageMouseLock(true)
		local _, hum0 = myChar()
		if hum0 then
			hum0.PlatformStand = true
		end
		Core.holdCamera(true)
	end
	local function leaveReal()
		if not rstate.on then
			return
		end
		rstate.on = false
		local _, hum1, root = myChar()
		if root and rstate.origin then
			root.CFrame = rstate.origin
			root.AssemblyLinearVelocity = Vector3.zero
		end
		rstate.origin = nil
		if hum1 and not Core.FlyOn then
			hum1.PlatformStand = false
		end
		Core.holdCamera(false)
		setRageMouseLock(false)
		pcall(function()
			if rstate.mouseIcon ~= nil then
				UserInputService.MouseIconEnabled = rstate.mouseIcon
			end
			if rstate.mouseBehavior ~= nil then
				UserInputService.MouseBehavior = rstate.mouseBehavior
			end
		end)
		rstate.mouseIcon, rstate.mouseBehavior = nil, nil
	end
	local function clearReq()
		stompS.active, stompS.target = false, nil
		stompS.camFree, stompS.heldN, stompS.savedCF = false, 0, nil
		pcall(RunService.UnbindFromRenderStep, RunService, stompCamBind)
		Core.RageOn = false
		releasePull()
		leaveReal()
	end

	local function blacklistMode()
		return Core.Lists.black.feat.Ragebot or Core.Lists.black.feat.All
	end

	-- A player can be attacked if alive, or (with Auto Stomp on) knocked and not stomped yet.
	local function usable(p)
		local ch = p.Character
		local hum = ch and ch:FindFirstChildOfClass("Humanoid")
		local r = ch and ch:FindFirstChild("HumanoidRootPart")
		if not (hum and r) then
			return false
		end
		if isKnocked(ch) then
			return (rb.stomp or rb.autoswap) and not stompDone[p]
		end
		return hum.Health > 2
	end

	local function pickTarget()
		if stompS.active and stompS.target and stompS.target.Parent == Players and usable(stompS.target) then
			return stompS.target
		end
		local _, _, root = myChar()
		local ref = rstate.origin and rstate.origin.Position or (root and root.Position)
		if not ref then
			return nil
		end
		local pool = {}
		if blacklistMode() then
			for id in pairs(Core.Lists.black.ids) do
				local p = Players:GetPlayerByUserId(id)
				if p and p ~= LocalPlayer then
					table.insert(pool, p)
				end
			end
		elseif rb.closest then
			for _, p in ipairs(Players:GetPlayers()) do
				if p ~= LocalPlayer then
					table.insert(pool, p)
				end
			end
		else
			for p in pairs(rb.picked) do
				if p.Parent == Players then
					table.insert(pool, p)
				end
			end
		end
		-- nearest living target; a knocked target waiting for its stomp goes first
		local best, bestD, ko, koD
		for _, p in ipairs(pool) do
			if usable(p) then
				local d = (ref - p.Character.HumanoidRootPart.Position).Magnitude
				if isKnocked(p.Character) then
					if not koD or d < koD then
						ko, koD = p, d
					end
				elseif not bestD or d < bestD then
					best, bestD = p, d
				end
			end
		end
		return ko or best
	end

	local function findGun()
		local ch = LocalPlayer.Character
		local bp = LocalPlayer:FindFirstChildOfClass("Backpack")
		return (ch and ch:FindFirstChild(rb.gun)) or (bp and bp:FindFirstChild(rb.gun))
	end

	local function ammoOf(tool)
		for _, n in ipairs({ "Ammo", "CurrentAmmo", "Clip" }) do
			local v = tool:FindFirstChild(n)
			if v and v:IsA("ValueBase") then
				return tonumber(v.Value)
			end
		end
		local a = tool:GetAttribute("Ammo")
		return type(a) == "number" and a or nil
	end

	local function fireReload(tool)
		pcall(function()
			local ev = ReplicatedStorage:FindFirstChild("MainEvent")
			if ev then
				ev:FireServer("Reload", tool)
			end
		end)
		if VIM then
			pcall(function()
				VIM:SendKeyEvent(true, Enum.KeyCode.R, false, game)
				task.delay(0.05, function()
					VIM:SendKeyEvent(false, Enum.KeyCode.R, false, game)
				end)
			end)
		end
	end

	local function visibleFrom(origin, part, char)
		rayParams.FilterDescendantsInstances = { LocalPlayer.Character, char }
		return workspace:Raycast(origin, part.Position - origin, rayParams) == nil
	end


	local function goVoid(root)
		releasePull()
		rb.flip = -rb.flip
		root.CFrame = CFrame.new(rstate.origin.Position + Vector3.new(SWING * rb.flip, VOID_Y, 0))
		root.AssemblyLinearVelocity = Vector3.zero
	end

	-- Auto Stomp helpers
	-- The ragebot freezes the camera while you are teleported. For the stomp we
	-- release that freeze so the camera follows your character and mouse.
	local function stompCamFree()
		if stompS.camFree then
			return
		end
		stompS.camFree = true
		stompS.heldN = camHold.n
		stompS.savedCF = camHold.cf -- where the camera was before the stomp trip
		if camHold.n > 0 then
			camHold.n = 1
			Core.holdCamera(false)
		end
		-- Enforce the follow every frame, so nothing (a re-applied hold, a Scriptable
		-- camera type, a lost CameraSubject) can leave the camera behind.
		pcall(RunService.UnbindFromRenderStep, RunService, stompCamBind)
		RunService:BindToRenderStep(stompCamBind, Enum.RenderPriority.Camera.Value + 11, function()
			if not stompS.active then
				return
			end
			local c = workspace.CurrentCamera
			local _, hum = myChar()
			if not (c and hum) then
				return
			end
			if camHold.n > 0 then
				camHold.n = 1
				Core.holdCamera(false)
			end
			if c.CameraType ~= Enum.CameraType.Custom then
				c.CameraType = Enum.CameraType.Custom
			end
			if c.CameraSubject ~= hum then
				c.CameraSubject = hum
			end
		end)
	end
	local function stompCamRestore()
		if not stompS.camFree then
			return
		end
		stompS.camFree = false
		pcall(RunService.UnbindFromRenderStep, RunService, stompCamBind)
		local n = stompS.heldN
		stompS.heldN = 0
		for _ = 1, n do
			Core.holdCamera(true)
		end
		-- freeze the camera where it was before the trip, not at the stomp spot
		if n > 0 and stompS.savedCF and camHold.cf then
			camHold.cf = stompS.savedCF
		end
		stompS.savedCF = nil
	end
	local function sendStomp()
		local remotes = ReplicatedStorage:FindFirstChild("MainRemotes")
		local ev = (remotes and remotes:FindFirstChild("MainRemoteEvent")) or ReplicatedStorage:FindFirstChild("MainEvent")
		if ev then
			pcall(ev.FireServer, ev, "Stomp")
		elseif not stompS.warned then
			stompS.warned = true
			Library:Notify("Stomp remote not found", 3)
		end
	end

	-- Autoswap: rotate guns so the server's spawn protection (which holds a target at
	-- 1hp until you change weapon) can't stall the kill. Swaps after every N shots,
	-- skips empty guns, and reloads a gun right before leaving it when it runs dry.
	local function gunTool(name)
		local ch = LocalPlayer.Character
		local bp = LocalPlayer:FindFirstChildOfClass("Backpack")
		return (ch and ch:FindFirstChild(name)) or (bp and bp:FindFirstChild(name))
	end
	local function gunEmpty(name, tool, shots)
		local a = ammoOf(tool)
		if a ~= nil then
			return a <= 0
		end
		return (shots or gunShots[name] or 0) >= (MAG[name] or 5)
	end
	local function gunIndex(name)
		for i, n in ipairs(GUNS) do
			if n == name then
				return i
			end
		end
		return 1
	end
	local function pickSwapGun(now)
		for _, n in ipairs(GUNS) do
			if gunReloadAt[n] and now - gunReloadAt[n] > 2.8 then
				gunShots[n], gunReloadAt[n] = 0, nil
			end
		end
		if rb.reloading then
			return
		end
		local cur = rb.gun
		local curTool = gunTool(cur)
		local curEmpty = (not curTool) or gunEmpty(cur, curTool, rb.shots)
		if curTool and not curEmpty and rb.swapCount < rb.swapEvery then
			return
		end
		if curTool and curEmpty and not gunReloadAt[cur] then
			gunReloadAt[cur] = now
			fireReload(curTool) -- start reloading before we leave it
		end
		local start = gunIndex(cur)
		for i = 1, #GUNS do
			local n = GUNS[((start - 1 + i) % #GUNS) + 1]
			local t = gunTool(n)
			if t and not gunEmpty(n, t) then
				if n ~= cur then
					gunShots[cur] = rb.shots
					rb.gun, rb.shots = n, gunShots[n] or 0
				end
				rb.swapCount = 0
				return
			end
		end
		-- every gun is empty: move on so the normal reload below refills each one in turn
		local nextName = GUNS[start % #GUNS + 1]
		if nextName ~= cur then
			gunShots[cur] = rb.shots
			rb.gun, rb.shots = nextName, gunShots[nextName] or 0
		end
		rb.swapCount = 0
	end

	local function step()
		if not rb.on then
			clearReq()
			return
		end
		if Core.TripBusy then
			return
		end
		for p in pairs(stompDone) do
			if p.Parent ~= Players or not isKnocked(p.Character) then
				stompDone[p] = nil -- they got up / died, so a new KO can be stomped again
			end
		end
		for p in pairs(stompTries) do
			if p.Parent ~= Players or not isKnocked(p.Character) then
				stompTries[p] = nil
			end
		end
		local target = pickTarget()
		local tch = target and target.Character
		local thum = tch and tch:FindFirstChildOfClass("Humanoid")
		local troot = tch and tch:FindFirstChild("HumanoidRootPart")
		if not (thum and troot) then
			clearReq()
			return
		end

		-- Auto Stomp: one trip per KO. Go to the knocked target, stomp, return, and
		-- don't go back to them until they are knocked again.
		do
			local _, shum, sroot = myChar()
			local now0 = os.clock()
			local knocked = isKnocked(tch)
			if sroot and shum and shum.Health > 0
				and (stompS.active or ((rb.stomp or rb.autoswap) and knocked and not stompDone[target])) then
				if not stompS.active then
					stompS.active, stompS.t0, stompS.target = true, now0, target
					releasePull()
					Core.RageOn = true
					enterReal(sroot) -- saves the original spot in rstate.origin
					stompCamFree()
					Library:Notify("Stomping " .. target.DisplayName, 1.5)
				end
				showRageMouse()
				local elapsed = now0 - stompS.t0
				-- never cut the trip shorter than STOMP_MIN; it still ends the moment they stop being knocked
				local stompCap = math.max(STOMP_SETTLE + rb.stompTime, STOMP_MIN)
				if knocked and elapsed < stompCap then
					-- A pulled target's HumanoidRootPart is left where you pulled it, while the
					-- visible body is where they actually went down. The stomp needs the body, so
					-- spend most of the trip there and only the last quarter on the root.
					local spot = troot.Position
					local body = tch:FindFirstChild("UpperTorso") or tch:FindFirstChild("Torso")
					if body and (body.Position - troot.Position).Magnitude > 3
						and elapsed < stompCap * 0.75 then
						spot = body.Position
					end
					sroot.CFrame = CFrame.new(spot + Vector3.new(0, STOMP_HEIGHT, 0)) -- world-space offset
					sroot.AssemblyLinearVelocity = Vector3.zero
					for _ = 1, 3 do
						sendStomp()
					end
					return
				end
				-- finished (time up or they're no longer knocked): mark done, go back
				local who = stompS.target or target
				if knocked and (stompTries[who] or 0) < 1 then
					stompTries[who] = (stompTries[who] or 0) + 1 -- still not finished: one more trip
				else
					stompDone[who] = true
				end
				stompS.active, stompS.target = false, nil
				stompCamRestore()
				if rstate.origin then
					sroot.CFrame = rstate.origin
					sroot.AssemblyLinearVelocity = Vector3.zero
				end
				return
			end
		end

		local ch, hum, root = myChar()
		if not (ch and hum and root) or hum.Health <= 0 then
			clearReq()
			return
		end
		if rb.autoswap then
			pickSwapGun(os.clock())
		end
		local tool = findGun()
		if not tool then
			if not rb.warnedGun then
				rb.warnedGun = true
				Library:Notify("Couldn't find " .. rb.gun)
			end
			clearReq()
			return
		end
		rb.warnedGun = false
		if tool.Parent ~= ch then
			hum:EquipTool(tool)
		end
		Core.RageOn = true
		enterReal(root)
		showRageMouse()
		local now = os.clock()
		if rb.lastTarget ~= target then
			rb.lastTarget = target
			if rb.phase == "void" and not rb.reloading then
				-- new target: start attacking right away instead of finishing the void phase
				rb.phase, rb.phaseT, rb.arrive = "attack", now, now - 1
			end
		end
		local ammo = ammoOf(tool)


		if rb.reloading then
			goVoid(root)
			local be = ch:FindFirstChild("BodyEffects")
			local reloadFlag = be and be:FindFirstChild("Reload")
			local stillReloading = reloadFlag ~= nil and reloadFlag.Value == true
			local timeout = now - rb.reloadAt > (ammo == nil and 2.8 or 6)
			if (ammo ~= nil and ammo > 0 and now - rb.reloadAt > 0.3 and not stillReloading) or timeout then
				rb.reloading, rb.shots = false, 0
				rb.phase, rb.phaseT, rb.arrive = "attack", now, now
			end
			return
		end
		local empty = (ammo ~= nil and ammo <= 0) or (ammo == nil and rb.shots >= (MAG[rb.gun] or 5))
		if empty then
			rb.reloading, rb.reloadAt = true, now
			fireReload(tool)
			goVoid(root)
			return
		end


		if rb.phase == "void" then
			goVoid(root)
			if now - rb.phaseT >= VOID_TIME then
				rb.phase, rb.phaseT, rb.arrive = "attack", now, now
			end
			return
		end
		if now - rb.phaseT >= ATTACK_TIME then
			rb.phase, rb.phaseT = "void", now
			goVoid(root)
			return
		end



		local pos, tp
		if rb.pull then
			local my = rstate.origin
			root.CFrame = my
			root.AssemblyLinearVelocity = Vector3.zero
			local front = my * CFrame.new(0, 0, -12)
			if pulledRoot ~= troot then
				releasePull()
			end
			pulledRoot = troot
			pulledCF = CFrame.lookAt(front.Position, my.Position)
			troot.Anchored = true
			troot.CFrame = pulledCF
			troot.AssemblyLinearVelocity = Vector3.zero
			pos, tp = my.Position, front.Position
		else
			releasePull()
			tp = troot.Position
			pos = tp + Vector3.new(0, rb.height, 0)
			root.CFrame = CFrame.lookAt(pos, tp, Vector3.xAxis)
			root.AssemblyLinearVelocity = Vector3.zero
		end

		local gate = rb.pull and 0.05 or 0.12
		if now - rb.arrive >= gate and tool.Parent == ch and now - rb.lastShot > 0.03 and visibleFrom(pos + Vector3.new(0, 1.5, 0), troot, tch) then
			local head = tch:FindFirstChild("Head")
			local ap = head and head.Position or tp
			for _ = 1, 3 do
				Core.sendAim(ap)
			end
			Core.flickAt(pos + Vector3.new(0, 1.5, 0), ap)
			tool:Activate()
			tool:Activate()
			Core.sendAim(ap)
			rb.lastShot = now
			rb.shots += 1
			rb.swapCount += 1
		end
	end

	connect(RunService.Heartbeat, function()
		local ok, err = pcall(step)
		if not ok then
			warn("[curzs V3] ragebot: " .. tostring(err))
			pcall(Core.unflick)
		end
	end)
	table.insert(Library.OnUnload, function()
		rb.on = false
		clearReq()
	end)


	local optionMap, lastKey = {}, nil
	local targetDrop
	local function applyTargets(set)
		rb.picked, rb.closest = {}, false
		for text in pairs(set or {}) do
			if text == "Closest" then
				rb.closest = true
			else
				local p = optionMap[text]
				if p then
					rb.picked[p] = true
				end
			end
		end
		if next(rb.picked) == nil then
			rb.closest = true
		end
	end
	local function refreshTargets()
		optionMap = {}
		local names = {}
		for _, p in ipairs(Players:GetPlayers()) do
			if p ~= LocalPlayer then
				local text = p.DisplayName .. " (@" .. p.Name .. ")"
				optionMap[text] = p
				table.insert(names, text)
			end
		end
		table.sort(names)
		table.insert(names, 1, "Closest")
		local key = table.concat(names, "|")
		if key ~= lastKey then
			lastKey = key
			targetDrop:SetOptions(names)
		end
		local set = targetDrop:Get()
		if next(set) == nil then
			targetDrop:Set({ "Closest" }) -- fires the callback
			return
		end
		applyTargets(set)
	end

	local main = rageTab:AddSection("Ragebot", 1)
	main:AddToggle({
		Name = "Ragebot",
		Flag = "rage_enable",
		Keybind = {
			Mode = "Toggle",
			Title = "Ragebot",
			OnActive = function(active)
				rb.on = active
				rb.reloading, rb.waiting = false, false
				rb.phase, rb.phaseT = "attack", os.clock()
				if not active then
					clearReq()
				end
			end,
		},
	})
	main:AddDropdown({
		Name = "Gun",
		Options = GUNS,
		Default = GUNS[1],
		Flag = "rage_gun",
		Callback = function(value)
			rb.gun = value
			rb.shots, rb.reloading = 0, false
		end,
	})
	main:AddToggle({
		Name = "Pull Target",
		Default = true,
		Flag = "rage_pull",
		Callback = function(state)
			rb.pull = state
			if not state then
				releasePull()
			end
		end,
	})
	main:AddSlider({
		Name = "Hover Height (no pull)",
		Min = 3,
		Max = 30,
		Default = 8,
		Suffix = "",
		Flag = "rage_height",
		Callback = function(value)
			rb.height = value
		end,
	})
	main:AddSlider({
		Name = "Stomp Time",
		Min = 0.5,
		Max = 3,
		Increment = 0.1,
		Default = 1,
		Suffix = "s",
		Flag = "rage_stomptime",
		Callback = function(value)
			rb.stompTime = value
		end,
	})
	main:AddToggle({
		Name = "Auto Stomp",
		Default = false,
		Flag = "rage_stomp",
		Callback = function(state)
			rb.stomp = state
			if not state then
				stompS.active = false
				stompCamRestore()
			end
		end,
	})
	main:AddToggle({
		Name = "Autoswap",
		Default = false,
		Flag = "rage_autoswap",
		Callback = function(state)
			rb.autoswap = state
			rb.swapCount = 0
			gunShots, gunReloadAt = {}, {}
			rb.shots, rb.reloading = 0, false
		end,
	})
	main:AddSlider({
		Name = "Swap Every (shots)",
		Min = 1,
		Max = 6,
		Increment = 1,
		Default = 1,
		Suffix = "",
		Flag = "rage_swapevery",
		Callback = function(value)
			rb.swapEvery = value
		end,
	})
	targetDrop = main:AddMultiDropdown({
		Name = "Targets",
		Options = { "Closest" },
		Default = { "Closest" },
		Exclusive = "Closest",
		Flag = false,
		Callback = applyTargets,
	})
	main:AddLabel("Blacklist > Ragebot ON uses blacklisted players")
	refreshTargets()
	task.spawn(function()
		while Library.Gui and Library.Gui.Parent do
			task.wait(2)
			pcall(refreshTargets)
		end
	end)
end)

safe("Rage Support", function()
	-- No UI. Keeps the ragebot stable: no seating while it teleports, stuck camera /
	-- aim cleanup, and a way back from the void if a trip ends with you stranded.
	local safeCF, safeAt = nil, 0
	local seatOff, seatChar = false, nil

	connect(RunService.Heartbeat, function()
		local ch, hum, root = myChar()
		if not (ch and hum and root) or hum.Health <= 0 then
			return
		end
		local now = os.clock()
		local pos = root.Position
		local busy = Core.RageOn or Core.TripBusy or next(Core.PuppetReq) ~= nil
		if not busy and root.AssemblyLinearVelocity.Magnitude < 120 and pos.Y > -250 and pos.Y < 5000 and now - safeAt > 0.3 then
			safeCF, safeAt = root.CFrame, now
		end
		Core.SafeCF = safeCF

		local wantOff = Core.RageOn or false
		if seatChar ~= ch then
			seatChar, seatOff = ch, false
		end
		if wantOff ~= seatOff then
			seatOff = wantOff
			pcall(hum.SetStateEnabled, hum, Enum.HumanoidStateType.Seated, not wantOff)
		end
		if wantOff and hum.Sit then
			hum.Sit = false
			hum:ChangeState(Enum.HumanoidStateType.Jumping)
		end
	end)

	local oldDestroyHeight
	pcall(function()
		oldDestroyHeight = workspace.FallenPartsDestroyHeight
		workspace.FallenPartsDestroyHeight = -1e9
	end)
	table.insert(Library.OnUnload, function()
		if oldDestroyHeight ~= nil then
			pcall(function()
				workspace.FallenPartsDestroyHeight = oldDestroyHeight
			end)
		end
	end)

	local since = {}
	task.spawn(function()
		while Library.Gui and Library.Gui.Parent do
			task.wait(1)
			pcall(function()
				local using = Core.RageOn or Core.TripBusy
				if camHold.n > 0 and not using then
					since.cam = since.cam or os.clock()
					if os.clock() - since.cam > 2 then
						since.cam = nil
						camHold.n = 1
						Core.holdCamera(false)
					end
				else
					since.cam = nil
				end
				if Core.PuppetReq.glide and not Core.TripBusy then
					Core.PuppetReq.glide = nil
				end
				if (Core.PuppetReq.rage or Core.PuppetReq.rbvoid) and not Core.RageOn then
					Core.PuppetReq.rage, Core.PuppetReq.rbvoid = nil, nil
				end
				if Core.flickSaved and os.clock() - (Core.flickTime or 0) > 0.3 then
					Core.unflick()
				end
				local _, _, root = myChar()
				if root and not (using or next(Core.PuppetReq)) and root.Position.Y > 50000 then
					root.AssemblyLinearVelocity = Vector3.zero
					root.CFrame = Core.SafeCF or CFrame.new(root.Position.X, 100, root.Position.Z)
				end
			end)
		end
	end)
end)

safe("Auto Buy", function()
	local armor = { on = false, thr = 200 }
	local stim = { on = false, thr = 50 }
	local fireclick = exec("fireclickdetector")
	local fireprompt = exec("fireproximityprompt")
	local T = { busy = false, armorCool = 0, stimCool = 0, stockCool = 0 }
	local LIGHT = 1e6
	local cache = {}

	local function armorValue()
		local ch = LocalPlayer.Character
		local be = ch and ch:FindFirstChild("BodyEffects")
		local a = be and be:FindFirstChild("Armor")
		return a and tonumber(a.Value)
	end
	local function healthPct()
		local _, hum = myChar()
		if hum and hum.Health > 0 then
			return hum.Health / math.max(hum.MaxHealth, 1) * 100
		end
	end
	local function stimTool()
		for _, holder in ipairs({ LocalPlayer:FindFirstChildOfClass("Backpack"), LocalPlayer.Character }) do
			if holder then
				for _, t in ipairs(holder:GetChildren()) do
					if t:IsA("Tool") and t.Name:find("Stim", 1, true) then
						return t
					end
				end
			end
		end
	end
	local function useStim(tool)
		local _, hum = myChar()
		if hum then
			hum:EquipTool(tool)
			local t0 = os.clock()
			while tool.Parent ~= LocalPlayer.Character and os.clock() - t0 < 0.3 do
				RunService.Heartbeat:Wait()
			end
			tool:Activate()
			tool:Activate()
		end
	end


	local function getItem(pattern)
		local hit = cache[pattern]
		if hit and hit.part.Parent then
			return hit
		end
		if cache.miss and cache.miss[pattern] and os.clock() < cache.miss[pattern] then
			return nil
		end
		local ig = workspace:FindFirstChild("Ignored")
		local item
		local shop = ig and ig:FindFirstChild("Shop")
		if shop then
			for _, d in ipairs(shop:GetChildren()) do
				if d.Name:find(pattern, 1, true) then
					item = d
					break
				end
			end
		end
		if not item then
			for _, d in ipairs((ig or workspace):GetDescendants()) do
				if (d:IsA("Model") or d:IsA("BasePart")) and d.Name:find(pattern, 1, true) then
					item = d
					break
				end
			end
		end
		if not item then
			cache.miss = cache.miss or {}
			cache.miss[pattern] = os.clock() + 5
			return nil
		end
		local part = item:IsA("BasePart") and item or item:FindFirstChild("Head") or item.PrimaryPart or item:FindFirstChildWhichIsA("BasePart", true)
		if not part then
			return nil
		end
		hit = {
			part = part,
			cd = item:FindFirstChildWhichIsA("ClickDetector", true),
			pp = item:FindFirstChildWhichIsA("ProximityPrompt", true),
		}
		cache[pattern] = hit
		return hit
	end



	local function runTrip(pattern, doneFn)
		local info = getItem(pattern)
		if not info then
			if os.clock() - (T.lastNotify or 0) > 5 then
				T.lastNotify = os.clock()
				Library:Notify("Shop item not found: " .. pattern, 3)
			end
			return false
		end
		local _, _, root = myChar()
		if not root then
			return false
		end
		local origin = root.CFrame
		local dest = CFrame.new(info.part.Position + Vector3.new(0, 3, 0))
		Core.holdCamera(true)
		pcall(function()
			local t1 = os.clock()
			local nextFire = 0
			while not doneFn() and os.clock() - t1 < 3 do
				local _, _, r = myChar()
				if not r then
					break
				end
				r.CFrame = dest
				r.AssemblyLinearVelocity = Vector3.zero


				local now = os.clock()
				if now >= nextFire then
					nextFire = now -- fire every frame (was every 0.1s)
					for _ = 1, 6 do
						if info.cd and fireclick then
							pcall(fireclick, info.cd)
						end
						if info.pp and fireprompt then
							pcall(fireprompt, info.pp)
						end
					end
				end
				RunService.Heartbeat:Wait()
			end
		end)
		local _, _, back = myChar()
		if back then
			back.CFrame = origin
			back.AssemblyLinearVelocity = Vector3.zero
		end
		Core.holdCamera(false)
		return doneFn()
	end

	local function trip(pattern, doneFn)
		local ok, res = pcall(runTrip, pattern, doneFn)
		if not ok then
			warn("[curzs V3] shop trip: " .. tostring(res))
			return false
		end
		return res
	end

	local function begin(job)
		T.busy = true
		Core.TripBusy = true
		task.spawn(function()
			local ok, err = pcall(job)
			if not ok then
				warn("[curzs V3] auto buy: " .. tostring(err))
			end
			Core.PuppetReq.glide = nil
			T.busy = false
			Core.TripBusy = false
		end)
	end

	local function armorFull()
		local v = armorValue()
		return v ~= nil and v >= 200
	end
	local function haveStim()
		return stimTool() ~= nil
	end

	local function autoBuyTick()
		if T.busy then
			return
		end
		local now = os.clock()
		if armor.on and now > T.armorCool then
			local a = armorValue()
			if a and a < armor.thr and a < (T.cap or math.huge) then
				begin(function()
					local startA = armorValue() or 0
					local last, lastChange, stalled = startA, os.clock(), false
					local function done()
						local v = armorValue() or 0
						local t = os.clock()
						if v ~= last then
							last, lastChange = v, t
						end
						if v >= armor.thr or v >= 200 then
							return true
						end

						if t - lastChange > (v > startA and 0.25 or 0.5) then
							stalled = true
							return true
						end
						return false
					end
					trip("[Full Armor]", done)
					local v = armorValue() or 0
					if stalled and v > 0 then
						T.cap = v
					end
					T.armorCool = os.clock() + (v > startA and 0 or 1)
				end)
				return
			end
		end
		if stim.on and now > T.stockCool and not haveStim() and healthPct() then

			begin(function()
				trip("[Stim]", haveStim)
				T.stockCool = os.clock() + 1.5
			end)
			return
		end
		if stim.on and now > T.stimCool then
			local pct = healthPct()
			if pct and pct < stim.thr then
				begin(function()
					if not haveStim() then
						trip("[Stim]", haveStim)
					end
					local tool = stimTool()
					if tool then
						useStim(tool)

						if not haveStim() then
							trip("[Stim]", haveStim)
						end
					end
					T.stimCool = os.clock() + 0.3
				end)
			end
		end
	end
	-- Check as early in the frame as possible (Stepped) and again on Heartbeat, so a
	-- hit is reacted to on the very first frame the new armor/health value is seen.
	connect(RunService.Stepped, autoBuyTick)
	connect(RunService.Heartbeat, autoBuyTick)
	table.insert(Library.OnUnload, function()
		armor.on, stim.on = false, false
		Core.PuppetReq.glide = nil
		Core.TripBusy = false
	end)

	local armorSec = autoTab:AddSection("Auto Armor", 1)
	armorSec:AddToggle({
		Name = "Auto Armor",
		Flag = "auto_armor",
		Callback = function(state)
			armor.on = state
			if state then
				task.spawn(getItem, "[Full Armor]")
			end
		end,
	})
	armorSec:AddSlider({
		Name = "Buy below",
		Min = 0,
		Max = 200,
		Default = 200,
		Suffix = "",
		Flag = "auto_armor_thr",
		Callback = function(value)
			armor.thr = value
			T.cap = nil
		end,
	})
	local stimSec = autoTab:AddSection("Auto Stim", 2)
	stimSec:AddToggle({
		Name = "Auto Stim",
		Flag = "auto_stim",
		Callback = function(state)
			stim.on = state
			if state then
				task.spawn(getItem, "[Stim]")
			end
		end,
	})
	stimSec:AddSlider({
		Name = "Use below health",
		Min = 0,
		Max = 100,
		Default = 50,
		Flag = "auto_stim_thr",
		Callback = function(value)
			stim.thr = value
		end,
	})
end)

safe("ESP", function()
	local rnd = Random.new()
	local function randColors()
		local h = rnd:NextNumber()
		return {
			Color3.fromHSV(h, 0.75, 1),
			Color3.fromHSV((h + 0.14) % 1, 0.8, 1),
			Color3.fromHSV((h + 0.32) % 1, 0.85, 1),
		}
	end

	-- Listed players always get a solid-colored name tag, independent of the ESP toggles.
	local LIST_COLORS = {
		black = Color3.fromRGB(255, 60, 60),
		white = Color3.fromRGB(70, 255, 120),
	}

	local E = {
		alive = true,
		dirty = true,
		main = false,
		name = false,
		display = true,
		nameFont = "Gotham",
		cName = randColors(),
	}

	local gui = new("ScreenGui", {
		Name = HttpService:GenerateGUID(false),
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		DisplayOrder = 997,
	})
	protectGui(gui)
	table.insert(Library.OnUnload, function()
		E.alive = false
		gui:Destroy()
	end)

	local objs = {}

	local function newObj(player)
		local nameL = new("TextLabel", {
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(160, 14),
			AnchorPoint = Vector2.new(0.5, 0),
			TextSize = 13,
			TextColor3 = WHITE,
			TextStrokeTransparency = 0.5,
			Visible = false,
			Text = "",
		}, gui)
		local nameGrad = new("UIGradient", {}, nameL)
		local o = { player = player, nameL = nameL, nameGrad = nameGrad }
		objs[player] = o
		return o
	end

	local function update()
		local c = workspace.CurrentCamera
		if not c then
			return
		end
		local spin = (os.clock() * 70) % 360
		for player, o in pairs(objs) do
			if E.dirty then
				o.nameGrad.Color = Core.seq(E.cName)
			end
			local char = Core.alive(player)
			local status = Core.listStatus(player)
			local show, cx, topY = false, 0, 0
			if char and (status or (E.main and E.name and Core.canTarget(player, "ESP"))) then
				local root = char:FindFirstChild("HumanoidRootPart") or char.PrimaryPart
				if root then
					local scale = 1
					pcall(function()
						scale = char:GetScale()
					end)
					local top = c:WorldToViewportPoint(root.Position + Vector3.new(0, 2.7 * scale, 0))
					local bot = c:WorldToViewportPoint(root.Position - Vector3.new(0, 3.1 * scale, 0))
					if top.Z > 0 and bot.Z > 0 then
						show = true
						cx = (top.X + bot.X) / 2
						topY = math.min(top.Y, bot.Y)
					end
				end
			end
			if show then
				local label = o.nameL
				label.Font = Fonts[E.nameFont][2]
				label.Text = E.display and player.DisplayName or player.Name
				label.Position = UDim2.fromOffset(cx, topY - 16)
				if status then
					o.nameGrad.Enabled = false
					label.TextColor3 = LIST_COLORS[status]
				else
					o.nameGrad.Enabled = true
					o.nameGrad.Rotation = spin
					label.TextColor3 = WHITE
				end
				label.Visible = true
			else
				o.nameL.Visible = false
			end
		end
		E.dirty = false
	end
	connect(RunService.RenderStepped, function()
		local ok, err = pcall(update)
		if not ok then
			warn("[curzs V3] esp: " .. tostring(err))
		end
	end)

	local function watchPlayer(player)
		if player == LocalPlayer or objs[player] then
			return
		end
		newObj(player)
		E.dirty = true
	end
	for _, p in ipairs(Players:GetPlayers()) do
		watchPlayer(p)
	end
	connect(Players.PlayerAdded, watchPlayer)
	connect(Players.PlayerRemoving, function(player)
		local o = objs[player]
		if o then
			objs[player] = nil
			pcall(o.nameL.Destroy, o.nameL)
		end
	end)

	local mainSec = espTab:AddSection("Main ESP", 1)
	mainSec:AddToggle({
		Name = "Main ESP",
		Flag = "esp_main",
		Callback = function(state)
			E.main = state
		end,
	})

	local nameSec = espTab:AddSection("Name", 2)
	nameSec:AddToggle({
		Name = "Name",
		Flag = "esp_name",
		Callback = function(state)
			E.name = state
		end,
	})
	nameSec:AddColorRow({
		Name = "Colors",
		Defaults = E.cName,
		Flag = "esp_name_col",
		Callback = function(colors)
			E.cName = colors
			E.dirty = true
		end,
	})
	nameSec:AddDropdown({
		Name = "Font",
		Options = FontNames,
		Default = "Gotham",
		Flag = "esp_name_font",
		Callback = function(value)
			E.nameFont = value
		end,
	})
	nameSec:AddToggle({
		Name = "Display",
		Default = true,
		Flag = "esp_display",
		Callback = function(state)
			E.display = state
		end,
	})
	nameSec:AddLabel("Blacklisted = red, whitelisted = green, always shown")
end)

safe("UI Settings", function()

local interface = uiTab:AddSection("Interface")
interface:AddColorPicker({
	Name = "Accent Color",
	Default = Theme.Accent,
	Flag = "ui_accent",
	Callback = function(color)
		Theme.Accent = color
		refresh()
	end,
})
interface:AddColorPicker({
	Name = "Font Color",
	Default = Theme.Text,
	Flag = "ui_text",
	Callback = function(color)
		Theme.Text = color
		refresh()
	end,
})
interface:AddColorPicker({
	Name = "Panel Color",
	Default = Theme.Box,
	Flag = "ui_panel",
	Callback = function(color)
		Theme.Box = color
		refresh()
	end,
})
interface:AddDropdown({
	Name = "Font",
	Options = FontNames,
	Default = Theme.Font,
	Flag = "ui_font",
	Callback = function(name)
		Theme.Font = name
		refresh()
	end,
})
interface:AddSlider({
	Name = "Background Dim",
	Min = 0,
	Max = 100,
	Default = 60,
	Flag = "ui_opacity",
	Callback = function(value)
		Theme.Dim = 1 - value / 100
		refresh()
	end,
})
interface:AddSlider({
	Name = "Section Opacity",
	Min = 0,
	Max = 100,
	Default = 65,
	Flag = "ui_boxop",
	Callback = function(value)
		Theme.BoxTrans = 1 - value / 100
		refresh()
	end,
})

local outlines = uiTab:AddSection("Outlines")
outlines:AddColorPicker({
	Name = "Window Outline",
	Default = Theme.Outline,
	Flag = "ui_outline",
	Callback = function(color)
		Theme.Outline = color
		refresh()
	end,
})
outlines:AddSlider({
	Name = "Window Outline Opacity",
	Min = 0,
	Max = 100,
	Default = 14,
	Flag = "ui_outline_op",
	Callback = function(value)
		Theme.OutlineTrans = 1 - value / 100
		refresh()
	end,
})
outlines:AddSlider({
	Name = "Window Outline Thickness",
	Min = 0,
	Max = 4,
	Increment = 0.5,
	Default = 1,
	Suffix = "px",
	Flag = "ui_outline_th",
	Callback = function(value)
		Theme.OutlineThick = value
		refresh()
	end,
})
outlines:AddColorPicker({
	Name = "Panel Outline",
	Default = Theme.Edge,
	Flag = "ui_edge",
	Callback = function(color)
		Theme.Edge = color
		refresh()
	end,
})
outlines:AddSlider({
	Name = "Panel Outline Opacity",
	Min = 0,
	Max = 100,
	Default = 10,
	Flag = "ui_edge_op",
	Callback = function(value)
		Theme.EdgeTrans = 1 - value / 100
		refresh()
	end,
})

local windowSec = uiTab:AddSection("Window")
windowSec:AddSlider({
	Name = "Corner Radius",
	Min = 0,
	Max = 28,
	Default = 18,
	Suffix = "px",
	Flag = "ui_radius",
	Callback = function(value)
		Theme.Radius = value
		refresh()
	end,
})
windowSec:AddSlider({
	Name = "UI Scale",
	Min = 70,
	Max = 110,
	Default = 100,
	Flag = "ui_scale",
	Callback = function(value)
		Theme.UIScale = value / 100
		refresh()
	end,
})
windowSec:AddToggle({
	Name = "Wallpaper",
	Default = true,
	Flag = "ui_wallpaper",
	Callback = function(state)
		Theme.Wallpaper = state
		refresh()
	end,
})

local notifySec = uiTab:AddSection("Notifications")
notifySec:AddToggle({
	Name = "Sound",
	Default = true,
	Flag = "ui_sound",
	Callback = function(state)
		Theme.Sound = state
	end,
})
notifySec:AddSlider({
	Name = "Volume",
	Min = 0,
	Max = 100,
	Default = 60,
	Flag = "ui_volume",
	Callback = function(value)
		Theme.Volume = value / 100
	end,
})
notifySec:AddSlider({
	Name = "Duration",
	Min = 1,
	Max = 10,
	Increment = 0.5,
	Default = 2.5,
	Suffix = "s",
	Flag = "ui_notifytime",
	Callback = function(value)
		Theme.NotifyTime = value
	end,
})
notifySec:AddButton({
	Name = "Test Notification",
	Callback = function()
		Library:Notify("This is a test notification")
	end,
})

local menu = uiTab:AddSection("Menu")
menu:AddKeybind({
	Name = "Menu Key",
	Default = Enum.KeyCode.RightShift,
	Flag = "ui_menukey",
	Callback = function()
		window:Toggle()
	end,
})
menu:AddButton({
	Name = "Unload UI",
	Callback = function()
		Library:Unload()
	end,
})

local presets = {
	{ Name = "Midnight", Accent = Color3.fromRGB(110, 140, 255), Box = Color3.fromRGB(10, 12, 22), Text = Color3.fromRGB(238, 241, 252) },
	{ Name = "Amethyst", Accent = Color3.fromRGB(148, 118, 255), Box = Color3.fromRGB(14, 12, 24), Text = Color3.fromRGB(240, 238, 250) },
	{ Name = "Sakura", Accent = Color3.fromRGB(255, 126, 179), Box = Color3.fromRGB(22, 12, 18), Text = Color3.fromRGB(252, 238, 245) },
	{ Name = "Emerald", Accent = Color3.fromRGB(72, 214, 150), Box = Color3.fromRGB(8, 18, 15), Text = Color3.fromRGB(234, 250, 243) },
	{ Name = "Crimson", Accent = Color3.fromRGB(255, 82, 98), Box = Color3.fromRGB(20, 9, 11), Text = Color3.fromRGB(252, 236, 238) },
	{ Name = "Ice", Accent = Color3.fromRGB(96, 208, 255), Box = Color3.fromRGB(8, 16, 24), Text = Color3.fromRGB(236, 248, 254) },
	{ Name = "Sunset", Accent = Color3.fromRGB(255, 160, 90), Box = Color3.fromRGB(22, 14, 10), Text = Color3.fromRGB(253, 242, 232) },
	{ Name = "Mono", Accent = Color3.fromRGB(230, 230, 238), Box = Color3.fromRGB(12, 12, 14), Text = Color3.fromRGB(240, 240, 242) },
}

local function applyPreset(preset)
	local values = {
		ui_accent = preset.Accent,
		ui_text = preset.Text,
		ui_panel = preset.Box,
		ui_outline = preset.Accent,
		ui_outline_op = 30,
	}
	Library.Loading = true
	for flag, value in pairs(values) do
		local setter = Library.Setters[flag]
		if setter then
			pcall(setter, value)
		end
	end
	Library.Loading = false
	Library:SaveNow()
	Library:Notify("Applied " .. preset.Name)
end

local presetsSec = cfgTab:AddSection("UI Presets")
for i = 1, #presets, 2 do
	local a, b = presets[i], presets[i + 1]
	local row = {
		{ Name = a.Name, Callback = function() applyPreset(a) end },
	}
	if b then
		table.insert(row, { Name = b.Name, Callback = function() applyPreset(b) end })
	end
	presetsSec:AddButtons(row)
end

local uiConfigs = cfgTab:AddSection("UI Configs")
local uiConfigName = uiConfigs:AddTextbox({ Name = "UI Config Name", Placeholder = "UI config name", Flag = false })
local uiConfigList = uiConfigs:AddDropdown({
	Name = "Saved UI Configs",
	Options = Library:GetUIConfigs(),
	Flag = false,
})

local function pickUIName()
	local name = cleanName(uiConfigName:Get())
	if name == "" then
		name = cleanName(uiConfigList:Get())
	end
	return name
end

uiConfigs:AddButtons({
	{
		Name = "Save UI",
		Callback = function()
			local name = pickUIName()
			if name == "" then
				Library:Notify("Enter a UI config name")
				return
			end
			Library:SaveUIConfig(name)
			uiConfigList:SetOptions(Library:GetUIConfigs())
			uiConfigList:Set(name)
			Library:Notify("Saved UI " .. name)
		end,
	},
	{
		Name = "Load UI",
		Callback = function()
			local name = pickUIName()
			if name ~= "" and Library:LoadUIConfig(name) then
				Library:Notify("Loaded UI " .. name)
			else
				Library:Notify("UI config not found")
			end
		end,
	},
})
uiConfigs:AddButtons({
	{
		Name = "Delete UI",
		Callback = function()
			local name = pickUIName()
			if name == "" then
				Library:Notify("Select a UI config")
				return
			end
			Library:DeleteUIConfig(name)
			uiConfigList:SetOptions(Library:GetUIConfigs())
			Library:Notify("Deleted UI " .. name)
		end,
	},
	{
		Name = "Refresh",
		Callback = function()
			uiConfigList:SetOptions(Library:GetUIConfigs())
			Library:Notify("Refreshed")
		end,
	},
})

local configs = cfgTab:AddSection("Configs")
local configName = configs:AddTextbox({ Name = "Config Name", Placeholder = "Config name", Flag = false })
local configList = configs:AddDropdown({
	Name = "Saved Configs",
	Options = Library:GetConfigs(),
	Flag = false,
})

local function pickName()
	local name = cleanName(configName:Get())
	if name == "" then
		name = cleanName(configList:Get())
	end
	return name
end

configs:AddButtons({
	{
		Name = "Save",
		Callback = function()
			local name = pickName()
			if name == "" then
				Library:Notify("Enter a config name")
				return
			end
			Library:SaveConfig(name)
			configList:SetOptions(Library:GetConfigs())
			configList:Set(name)
			Library:Notify("Saved " .. name)
		end,
	},
	{
		Name = "Load",
		Callback = function()
			local name = pickName()
			if name ~= "" and Library:LoadConfig(name) then
				Library:Notify("Loaded " .. name)
			else
				Library:Notify("Config not found")
			end
		end,
	},
})
configs:AddButtons({
	{
		Name = "Delete",
		Callback = function()
			local name = pickName()
			if name == "" then
				Library:Notify("Select a config")
				return
			end
			Library:DeleteConfig(name)
			configList:SetOptions(Library:GetConfigs())
			Library:Notify("Deleted " .. name)
		end,
	},
	{
		Name = "Refresh",
		Callback = function()
			configList:SetOptions(Library:GetConfigs())
			Library:Notify("Refreshed")
		end,
	},
})

end)

end)
if not built then
	warn("[curzs V3] UI build error: " .. tostring(buildError))
end

window:SetVisible(true)

task.delay(0.8, function()
	Library:Notify("UI made by Harve " .. utf8.char(0x1F528), 4)
end)

return Library
