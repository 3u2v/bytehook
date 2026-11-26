--[[
	BuffyUI v2.0
	A full-featured, single-file Roblox UI library.

	Features
		Elements ...... button, toggle, checkbox, slider, dropdown, multi-dropdown,
		                color picker, keybind, textbox, number input, label, paragraph,
		                divider, image, viewport, progress bar, search box, ESP preview
		Layout ........ window, tabs, sub-tabs, sections, collapsible sections,
		                groupboxes (nested), tab boxes, columns, scroll areas
		Extras ........ notifications + history, toasts, tooltips, context menus,
		                command palette, element search, watermark, FPS/ping/clock,
		                loading screen, custom cursor, modal/confirm dialogs
		Config ........ save / load / delete / create / reset / import / export,
		                autosave, autoload, config preview
		Theme ......... 5 presets, accent + per-key colour overrides, fonts,
		                corner radius, transparency, UI scale, light/dark
		Unsafe ........ opt-in executor helpers (FFlags, hooks, loadstring, ...)

	Usage
		local Library = loadstring(game:HttpGet("https://your.host/BuffyUI.lua"))()
		local Window  = Library:CreateWindow({ Title = "My Script" })
		local Tab     = Window:AddTab("Main")
		local Section = Tab:AddSection("General")
		Section:AddToggle({ Name = "Example", Flag = "Example" })

	The library is plain Lua (no Luau-only syntax) so it runs in any Roblox
	executor as well as in Studio.
]]

local Library = {}
local Internal = {}

Internal.Version = "2.0.0"
Internal.Library = Library

Internal.Services = {
	Players = game:GetService("Players"),
	UserInputService = game:GetService("UserInputService"),
	TweenService = game:GetService("TweenService"),
	RunService = game:GetService("RunService"),
	HttpService = game:GetService("HttpService"),
	Lighting = game:GetService("Lighting"),
	TextService = game:GetService("TextService"),
	GuiService = game:GetService("GuiService"),
	Stats = game:GetService("Stats"),
	Workspace = workspace,
}

Internal.State = {
	Flags = {},
	Extras = {},
	Elements = {},
	ElementsByFlag = {},
	Windows = {},
	Connections = {},
	Commands = {},
	NotificationHistory = {},
	Popup = nil,
	Theme = nil,
}

Internal.Util = {}
do
	local U = Internal.Util
	local Services = Internal.Services
	local State = Internal.State

	------------------------------------------------------------------
	-- Instances
	------------------------------------------------------------------

	function U.New(class, props)
		local inst = Instance.new(class)
		for key, value in pairs(props or {}) do
			if key ~= "Parent" then
				inst[key] = value
			end
		end
		if props and props.Font and Internal.Theme then
			if props.Font == Internal.Theme.Font then
				inst:SetAttribute("BuffyFont", "normal")
			elseif props.Font == Internal.Theme.FontBold then
				inst:SetAttribute("BuffyFont", "bold")
			end
		end
		if props and props.Parent then
			inst.Parent = props.Parent
		end
		return inst
	end

	function U.Corner(inst, radius)
		local corner = Instance.new("UICorner")
		if Internal.Theme.Flat then
			corner.CornerRadius = UDim.new(0, 0)
		elseif radius then
			corner.CornerRadius = type(radius) == "number" and UDim.new(0, radius) or radius
		else
			Internal.Theme:Bind(corner, "CornerRadius", "CornerRadius")
		end
		corner.Parent = inst
		return corner
	end

	-- flat, 2px black border + 1px outline stroke (Thugsense look)
	function U.Outline(inst, thickness)
		inst.BorderSizePixel = 2
		Internal.Theme:Bind(inst, "BorderColor3", "Border")
		local stroke = Instance.new("UIStroke")
		stroke.Thickness = thickness or 1
		stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		stroke.LineJoinMode = Enum.LineJoinMode.Miter
		Internal.Theme:Bind(stroke, "Color", "Outline")
		stroke.Parent = inst
		return stroke
	end

	function U.TextStroke(label, thickness)
		local stroke = Instance.new("UIStroke")
		stroke.Thickness = thickness or 1
		stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
		stroke.LineJoinMode = Enum.LineJoinMode.Miter
		Internal.Theme:Bind(stroke, "Color", "TextBorder")
		stroke.Parent = label
		return stroke
	end

	function U.Stroke(inst, key, thickness, transparency)
		local stroke = Instance.new("UIStroke")
		stroke.Thickness = thickness or 1
		stroke.Transparency = transparency or 0
		stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		Internal.Theme:Bind(stroke, "Color", key or "Outline")
		stroke.Parent = inst
		return stroke
	end

	function U.Padding(inst, all, horizontal, vertical)
		horizontal = horizontal or all or 0
		vertical = vertical or all or 0
		return U.New("UIPadding", {
			PaddingLeft = UDim.new(0, horizontal),
			PaddingRight = UDim.new(0, horizontal),
			PaddingTop = UDim.new(0, vertical),
			PaddingBottom = UDim.new(0, vertical),
			Parent = inst,
		})
	end

	function U.List(parent, padding, horizontal, align)
		return U.New("UIListLayout", {
			FillDirection = horizontal and Enum.FillDirection.Horizontal or Enum.FillDirection.Vertical,
			Padding = UDim.new(0, padding or 6),
			SortOrder = Enum.SortOrder.LayoutOrder,
			HorizontalAlignment = align or Enum.HorizontalAlignment.Left,
			VerticalAlignment = Enum.VerticalAlignment.Top,
			Parent = parent,
		})
	end

	function U.Styled(inst, map)
		for prop, key in pairs(map) do
			Internal.Theme:Bind(inst, prop, key)
		end
		return inst
	end

	------------------------------------------------------------------
	-- Numbers / colours
	------------------------------------------------------------------

	function U.Clamp(value, min, max)
		if value < min then return min end
		if value > max then return max end
		return value
	end

	function U.Round(value, decimals)
		local mult = 10 ^ (decimals or 0)
		return math.floor(value * mult + 0.5) / mult
	end

	function U.Lerp(a, b, t)
		return a + (b - a) * t
	end

	function U.LerpColor(a, b, t)
		return a:Lerp(b, t)
	end

	function U.Luminance(color)
		return 0.2126 * color.R + 0.7152 * color.G + 0.0722 * color.B
	end

	function U.FormatHex(color)
		return string.format(
			"#%02X%02X%02X",
			math.floor(U.Clamp(color.R, 0, 1) * 255 + 0.5),
			math.floor(U.Clamp(color.G, 0, 1) * 255 + 0.5),
			math.floor(U.Clamp(color.B, 0, 1) * 255 + 0.5)
		)
	end

	function U.FromHex(hex)
		hex = tostring(hex or ""):gsub("#", "")
		if #hex == 3 then
			hex = hex:sub(1, 1) .. hex:sub(1, 1) .. hex:sub(2, 2) .. hex:sub(2, 2) .. hex:sub(3, 3) .. hex:sub(3, 3)
		end
		local r = tonumber(hex:sub(1, 2), 16) or 0
		local g = tonumber(hex:sub(3, 4), 16) or 0
		local b = tonumber(hex:sub(5, 6), 16) or 0
		return Color3.fromRGB(r, g, b)
	end

	function U.FormatNumber(value, decimals)
		if decimals and decimals > 0 then
			return string.format("%." .. decimals .. "f", value)
		end
		return tostring(value)
	end

	------------------------------------------------------------------
	-- Signals / animation
	------------------------------------------------------------------

	function U.Connect(signal, callback)
		local connection = signal:Connect(callback)
		table.insert(State.Connections, connection)
		return connection
	end

	function U.DisconnectAll()
		for _, connection in ipairs(State.Connections) do
			pcall(function()
				connection:Disconnect()
			end)
		end
		State.Connections = {}
	end

	function U.Tween(inst, props, duration, style, direction)
		if Internal.AnimationsEnabled == false then
			for key, value in pairs(props) do
				pcall(function()
					inst[key] = value
				end)
			end
			return nil
		end
		local info = TweenInfo.new(
			duration or 0.15,
			style or Enum.EasingStyle.Quad,
			direction or Enum.EasingDirection.Out
		)
		local ok, tween = pcall(function()
			return Services.TweenService:Create(inst, info, props)
		end)
		if ok and tween then
			tween:Play()
			return tween
		end
	end

	function U.Ripple(frame)
		local ok = pcall(function()
			frame.ClipsDescendants = true
		end)
		if not ok then return end
		U.Connect(frame.InputBegan, function(input)
			if input.UserInputType ~= Enum.UserInputType.MouseButton1
				and input.UserInputType ~= Enum.UserInputType.Touch then
				return
			end
			local point = input.Position
			local relative = Vector2.new(
				point.X - frame.AbsolutePosition.X,
				point.Y - frame.AbsolutePosition.Y
			)
			local ripple = U.New("Frame", {
				Size = UDim2.fromOffset(8, 8),
				Position = UDim2.fromOffset(relative.X - 4, relative.Y - 4),
				BackgroundColor3 = Internal.Theme:GetColor("Accent"),
				BackgroundTransparency = 0.75,
				BorderSizePixel = 0,
				ZIndex = frame.ZIndex + 2,
				Parent = frame,
			})
			U.Corner(ripple, 999)
			U.Tween(ripple, {
				Size = UDim2.fromOffset(120, 120),
				Position = UDim2.fromOffset(relative.X - 60, relative.Y - 60),
				BackgroundTransparency = 1,
			}, 0.45)
			task.delay(0.5, function()
				if ripple then ripple:Destroy() end
			end)
		end)
	end

	function U.Hover(frame, normalKey, hoverKey)
		U.Styled(frame, { BackgroundColor3 = normalKey })
		U.Connect(frame.MouseEnter, function()
			U.Tween(frame, { BackgroundColor3 = Internal.Theme:GetColor(hoverKey) }, 0.12)
		end)
		U.Connect(frame.MouseLeave, function()
			U.Tween(frame, { BackgroundColor3 = Internal.Theme:GetColor(normalKey) }, 0.12)
		end)
	end

	------------------------------------------------------------------
	-- Input helpers
	------------------------------------------------------------------

	function U.KeyName(key)
		if key == nil then return "None" end
		if typeof(key) == "EnumItem" then return key.Name end
		return tostring(key)
	end

	function U.KeyFromName(name)
		if typeof(name) == "EnumItem" then return name end
		if type(name) ~= "string" then return nil end
		local ok, value = pcall(function()
			return Enum.KeyCode[name]
		end)
		if ok then return value end
		return nil
	end

	function U.IsKeyDown(key)
		local ok, pressed = pcall(function()
			return Services.UserInputService:IsKeyDown(key)
		end)
		return ok and pressed or false
	end

	function U.InputIsMouse(input)
		return input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.MouseButton2
			or input.UserInputType == Enum.UserInputType.MouseButton3
	end

	function U.GetInputName(input)
		if U.InputIsMouse(input) then
			return input.UserInputType.Name
		end
		return input.KeyCode.Name
	end

	------------------------------------------------------------------
	-- Tables / strings
	------------------------------------------------------------------

	function U.Count(tbl)
		local n = 0
		for _ in pairs(tbl) do n = n + 1 end
		return n
	end

	function U.DeepCopy(value)
		if type(value) ~= "table" then return value end
		local out = {}
		for k, v in pairs(value) do
			out[k] = U.DeepCopy(v)
		end
		return out
	end

	function U.Truncate(text, max)
		text = tostring(text or "")
		if #text > max then
			return text:sub(1, max - 1) .. "..."
		end
		return text
	end

	function U.NormalizeOptions(options)
		local out = {}
		if type(options) ~= "table" then return out end
		-- array part first so the declared order is kept
		for _, value in ipairs(options) do
			if type(value) == "table" then
				table.insert(out, {
					Value = value.Value ~= nil and value.Value or value[1],
					Name = value.Name ~= nil and value.Name or value.Title or tostring(value.Value or value[1]),
				})
			else
				table.insert(out, { Value = value, Name = tostring(value) })
			end
		end
		-- then dictionary entries ({ [name] = value })
		for key, value in pairs(options) do
			if type(key) ~= "number" then
				local optionValue = type(value) == "table" and (value.Value ~= nil and value.Value or value[1]) or value
				local optionName = type(value) == "table" and (value.Name or value.Title) or tostring(key)
				table.insert(out, { Value = optionValue, Name = optionName })
			end
		end
		return out
	end

	function U.FindOption(options, value)
		for _, option in ipairs(options) do
			if option.Value == value then return option end
		end
		return nil
	end

	function U.SafeCall(callback, ...)
		if type(callback) ~= "function" then return false end
		local results = { pcall(callback, ...) }
		if not results[1] then
			warn("[BuffyUI] callback error: " .. tostring(results[2]))
			return false
		end
		return true, unpack(results, 2)
	end

	------------------------------------------------------------------
	-- Files
	------------------------------------------------------------------

	function U.HasFileSystem()
		return type(writefile) == "function"
			and type(readfile) == "function"
			and type(isfile) == "function"
	end

	function U.EnsureFolder(path)
		if type(makefolder) ~= "function" then return false end
		local current = ""
		for part in string.gmatch(path, "[^/]+") do
			current = current == "" and part or (current .. "/" .. part)
			pcall(function()
				makefolder(current)
			end)
		end
		return true
	end

	function U.WriteFile(path, data)
		if not U.HasFileSystem() then return false, "no file system" end
		local folder = path:match("^(.*)/[^/]+$")
		if folder then U.EnsureFolder(folder) end
		local ok, err = pcall(function()
			writefile(path, data)
		end)
		return ok, err
	end

	function U.ReadFile(path)
		if not U.HasFileSystem() then return false, "no file system" end
		if type(isfile) == "function" and not isfile(path) then
			return false, "missing file"
		end
		local ok, data = pcall(function()
			return readfile(path)
		end)
		return ok, data
	end

	function U.DeleteFile(path)
		if type(delfile) ~= "function" then return false end
		local ok, err = pcall(function()
			delfile(path)
		end)
		return ok, err
	end

	function U.ListFiles(path)
		if type(listfiles) ~= "function" then return {} end
		local ok, files = pcall(function()
			return listfiles(path)
		end)
		if ok and type(files) == "table" then return files end
		return {}
	end

	function U.CopyText(text)
		if type(setclipboard) == "function" then
			pcall(function()
				setclipboard(tostring(text))
			end)
			return true
		end
		return false
	end

	------------------------------------------------------------------
	-- Serialization
	------------------------------------------------------------------

	function U.EncodeValue(value)
		local kind = typeof(value)
		if kind == "Color3" then
			return { __type = "Color3", r = value.R, g = value.G, b = value.B }
		elseif kind == "ColorSequence" then
			return nil
		elseif kind == "table" then
			local out = {}
			for key, item in pairs(value) do
				local encoded = U.EncodeValue(item)
				if encoded ~= nil then
					out[key] = encoded
				end
			end
			return out
		elseif kind == "number" or kind == "string" or kind == "boolean" then
			return value
		elseif kind == "nil" then
			return nil
		else
			return tostring(value)
		end
	end

	function U.DecodeValue(value)
		if type(value) ~= "table" then
			return value
		end
		if value.__type == "Color3" then
			return Color3.new(tonumber(value.r) or 0, tonumber(value.g) or 0, tonumber(value.b) or 0)
		end
		local out = {}
		for key, item in pairs(value) do
			out[key] = U.DecodeValue(item)
		end
		return out
	end

	function U.JSONEncode(value)
		local ok, data = pcall(function()
			return Services.HttpService:JSONEncode(value)
		end)
		return ok, data
	end

	function U.JSONDecode(data)
		local ok, value = pcall(function()
			return Services.HttpService:JSONDecode(data)
		end)
		return ok, value
	end

	------------------------------------------------------------------
	-- Small UI helpers
	------------------------------------------------------------------

	function U.Chevron(parent, size)
		local holder = U.New("Frame", {
			Size = UDim2.fromOffset(size or 10, size or 10),
			BackgroundTransparency = 1,
			Parent = parent,
		})
		for _, rotation in ipairs({ 45, -45 }) do
			local bar = U.New("Frame", {
				Size = UDim2.fromOffset(5, 1.5),
				Position = UDim2.fromOffset(rotation > 0 and 1 or 4, 4),
				Rotation = rotation,
				BorderSizePixel = 0,
				Parent = holder,
			})
			Internal.Theme:Bind(bar, "BackgroundColor3", "TextMuted")
		end
		holder.Rotation = -90
		function holder:SetOpen(open)
			U.Tween(self, { Rotation = open and 0 or -90 }, 0.18)
		end
		return holder
	end

	function U.Cross(parent, size)
		local holder = U.New("Frame", {
			Size = UDim2.fromOffset(size or 10, size or 10),
			BackgroundTransparency = 1,
			Parent = parent,
		})
		for _, rotation in ipairs({ 45, -45 }) do
			local bar = U.New("Frame", {
				Size = UDim2.fromOffset(size or 10, 1.5),
				Position = UDim2.fromOffset(0, ((size or 10) - 1.5) / 2),
				AnchorPoint = Vector2.new(0.5, 0.5),
				Rotation = rotation,
				BorderSizePixel = 0,
				Parent = holder,
			})
			bar.Position = UDim2.fromOffset((size or 10) / 2, (size or 10) / 2)
			Internal.Theme:Bind(bar, "BackgroundColor3", "TextMuted")
		end
		return holder
	end

	function U.Bar(parent, width)
		local bar = U.New("Frame", {
			Size = UDim2.fromOffset(width or 9, 1.5),
			BorderSizePixel = 0,
			Parent = parent,
		})
		Internal.Theme:Bind(bar, "BackgroundColor3", "TextMuted")
		return bar
	end

	function U.IconButton(parent, kind, callback)
		local button = U.New("TextButton", {
			Size = UDim2.fromOffset(24, 24),
			BackgroundTransparency = 1,
			Text = "",
			AutoButtonColor = false,
			Parent = parent,
		})
		U.Corner(button, 6)
		if kind == "close" then
			U.Cross(button, 9)
		else
			U.Bar(button, 9)
		end
		U.Connect(button.MouseEnter, function()
			U.Tween(button, { BackgroundTransparency = 0, BackgroundColor3 = Internal.Theme:GetColor("SurfaceHigh") }, 0.12)
		end)
		U.Connect(button.MouseLeave, function()
			U.Tween(button, { BackgroundTransparency = 1 }, 0.12)
		end)
		U.Connect(button.MouseButton1Click, function()
			U.SafeCall(callback)
		end)
		return button
	end
end

------------------------------------------------------------------
-- Theme
------------------------------------------------------------------
do
	local U = Internal.Util
	local Theme = {
		Preset = "Dark",
		Colors = {},
		Bindings = {},
		Funcs = {},
		Font = Enum.Font.Gotham,
		FontBold = Enum.Font.GothamBold,
		CornerRadius = UDim.new(0, 8),
		Transparency = 0,
	}

	Theme.Presets = {
		Dark = {
			Background = "#0E0F13",
			Surface = "#15171E",
			SurfaceAlt = "#1C1F28",
			SurfaceHigh = "#232734",
			Outline = "#2B303D",
			Text = "#EDEFF5",
			TextMuted = "#8B92A6",
			Accent = "#7C5CFF",
			Danger = "#FF5D5D",
			Success = "#3DDC97",
			Warning = "#FFB648",
		},
		Midnight = {
			Background = "#080B14",
			Surface = "#0F1524",
			SurfaceAlt = "#152033",
			SurfaceHigh = "#1B2A42",
			Outline = "#223350",
			Text = "#E8F0FA",
			TextMuted = "#7D8FA9",
			Accent = "#38BDF8",
			Danger = "#FF5D5D",
			Success = "#3DDC97",
			Warning = "#FFB648",
		},
		Light = {
			Background = "#F2F3F8",
			Surface = "#FFFFFF",
			SurfaceAlt = "#ECEFF6",
			SurfaceHigh = "#E1E6F0",
			Outline = "#D5DAE6",
			Text = "#151821",
			TextMuted = "#6A7186",
			Accent = "#5B4CF5",
			Danger = "#E5484D",
			Success = "#1F9D63",
			Warning = "#C77700",
		},
		Rose = {
			Background = "#120D13",
			Surface = "#1B131C",
			SurfaceAlt = "#241A26",
			SurfaceHigh = "#2E2130",
			Outline = "#3B2A3E",
			Text = "#F8EDF5",
			TextMuted = "#A98BA6",
			Accent = "#FF6FA9",
			Danger = "#FF5D5D",
			Success = "#3DDC97",
			Warning = "#FFB648",
		},
		Emerald = {
			Background = "#0B1210",
			Surface = "#111B18",
			SurfaceAlt = "#172521",
			SurfaceHigh = "#1E3029",
			Outline = "#284135",
			Text = "#E9F5F0",
			TextMuted = "#82A294",
			Accent = "#3DDC97",
			Danger = "#FF5D5D",
			Success = "#3DDC97",
			Warning = "#FFB648",
		},
	}

	Theme.Presets.Thugsense = {
		Background = "#0F0F14",
		Inline = "#141419",
		PageBackground = "#1E1E23",
		Border = "#0A0A0A",
		Outline = "#1B1B20",
		Accent = "#EB9DFF",
		AccentText = "#0F0F14",
		Element = "#212124",
		HoveredElement = "#28282B",
		Text = "#D7D7D7",
		TextMuted = "#8A8A8F",
		TextBorder = "#000000",
		Danger = "#FF5F5F",
		Success = "#6BE38B",
		Warning = "#FFC46B",
		Surface = "#141419",
		SurfaceAlt = "#1E1E23",
		SurfaceHigh = "#212124",
	}

	Internal.Theme = Theme

	function Theme:GetColor(key)
		local value = self.Colors[key]
		if value then return value end
		return Color3.fromRGB(255, 255, 255)
	end

	function Theme:Value(key)
		local color = self.Colors[key]
		if color ~= nil then return color end
		local value = self[key]
		if value ~= nil then return value end
		return nil
	end

	function Theme:Bind(instance, prop, key)
		table.insert(self.Bindings, { obj = instance, prop = prop, key = key })
		local value = self:Value(key)
		if value ~= nil then
			pcall(function()
				instance[prop] = value
			end)
		end
		return instance
	end

	function Theme:BindFunc(fn)
		table.insert(self.Funcs, fn)
		U.SafeCall(fn)
	end

	function Theme:Apply()
		for _, binding in ipairs(self.Bindings) do
			local value = self:Value(binding.key)
			if value ~= nil then
				pcall(function()
					binding.obj[binding.prop] = value
				end)
			end
		end
		for _, fn in ipairs(self.Funcs) do
			U.SafeCall(fn)
		end
	end

	function Theme:SetPreset(name)
		local preset = self.Presets[name]
		if not preset then return false end
		self.Preset = name
		self.Colors = {}
		for key, hex in pairs(preset) do
			self.Colors[key] = U.FromHex(hex)
		end

		-- aliases so custom/new themes stay complete
		self.Colors.Inline = self.Colors.Inline or self.Colors.Surface
		self.Colors.Surface = self.Colors.Surface or self.Colors.Inline
		self.Colors.PageBackground = self.Colors.PageBackground or self.Colors.SurfaceAlt or self.Colors.Surface
		self.Colors.SurfaceAlt = self.Colors.SurfaceAlt or self.Colors.PageBackground
		self.Colors.Element = self.Colors.Element or self.Colors.SurfaceHigh or self.Colors.PageBackground
		self.Colors.SurfaceHigh = self.Colors.SurfaceHigh or self.Colors.Element
		self.Colors.HoveredElement = self.Colors.HoveredElement or self.Colors.SurfaceHigh
		self.Colors.Border = self.Colors.Border or self.Colors.Outline
		self.Colors.Outline = self.Colors.Outline or self.Colors.Border
		self.Colors.TextBorder = self.Colors.TextBorder or self.Colors.Background
		self.Colors.TextMuted = self.Colors.TextMuted or self.Colors.Text

		self.Flat = name == "Thugsense"
		self.CornerRadius = self.Flat and UDim.new(0, 0) or UDim.new(0, 8)
		self.AccentText = U.Luminance(self:GetColor("Accent")) < 0.55 and Color3.new(1, 1, 1) or Color3.new(0.05, 0.05, 0.08)
		self:Apply()
		return true
	end

	function Theme:SetAccent(color)
		self.Colors.Accent = color
		self.AccentText = U.Luminance(color) < 0.55 and Color3.new(1, 1, 1) or Color3.new(0.05, 0.05, 0.08)
		self:Apply()
	end

	function Theme:SetColor(key, color)
		self.Colors[key] = color
		self:Apply()
	end

	function Theme:SetFont(name)
		local font = Internal.Util.Fonts[name]
		if not font then return false end
		self.Font = font
		self.FontBold = Internal.Util.Fonts[name .. "Bold"] or font
		self:Apply()
		local roots = {}
		if Internal.GlobalGui then table.insert(roots, Internal.GlobalGui) end
		for _, win in ipairs(Internal.State.Windows) do
			if type(win) == "table" and win.ScreenGui then
				table.insert(roots, win.ScreenGui)
			end
		end
		for _, root in ipairs(roots) do
			for _, descendant in ipairs(root:GetDescendants()) do
				if descendant:IsA("TextLabel") or descendant:IsA("TextButton") or descendant:IsA("TextBox") then
					local role = descendant:GetAttribute("BuffyFont")
					local target = role == "bold" and self.FontBold or self.Font
					pcall(function()
						descendant.Font = target
					end)
				end
			end
		end
		return true
	end

	function Theme:SetCornerRadius(radius)
		self.CornerRadius = UDim.new(0, radius)
		self.Flat = (tonumber(radius) or 0) <= 0
		self:Apply()
	end

	function Theme:SetTransparency(value)
		self.Transparency = U.Clamp(value, 0, 1)
		self:Apply()
	end

	function Theme:ToggleMode()
		self:SetPreset(self.Preset == "Light" and "Dark" or "Light")
	end

	Internal.Util.Fonts = {
		Gotham = Enum.Font.Gotham,
		GothamBold = Enum.Font.GothamBold,
		GothamMedium = Enum.Font.GothamMedium,
		SourceSans = Enum.Font.SourceSans,
		SourceSansBold = Enum.Font.SourceSansBold,
		Code = Enum.Font.Code,
	}

	Theme:SetPreset("Thugsense")
end
--[[ BuffyUI / primitives: gui containers, notifications, tooltips, modals,
     context menus, status HUD, custom cursor, loading screen ]]
do
	local U = Internal.Util
	local Theme = Internal.Theme
	local Services = Internal.Services
	local State = Internal.State

	------------------------------------------------------------------
	-- GUI containers
	------------------------------------------------------------------

	function Internal.NewScreenGui(name, displayOrder)
		local gui = Instance.new("ScreenGui")
		gui.Name = "BuffyUI_" .. tostring(name)
		gui.ResetOnSpawn = false
		gui.IgnoreGuiInset = true
		gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
		gui.DisplayOrder = displayOrder or 9999
		gui.Enabled = true
		local parent
		if type(gethui) == "function" then
			local ok, hidden = pcall(gethui)
			if ok and hidden then parent = hidden end
		end
		if not parent then
			local player = Services.Players.LocalPlayer
			parent = player and player:FindFirstChild("PlayerGui") or game:GetService("CoreGui")
		end
		gui.Parent = parent
		return gui
	end

	function Internal.GetGlobalGui()
		if Internal.GlobalGui and Internal.GlobalGui.Parent then
			return Internal.GlobalGui
		end
		Internal.GlobalGui = Internal.NewScreenGui("Global", 10000)
		return Internal.GlobalGui
	end

	------------------------------------------------------------------
	-- Tooltip
	------------------------------------------------------------------

	function Internal.HideTooltip()
		if Internal.TooltipFrame then
			local frame = Internal.TooltipFrame
			Internal.TooltipFrame = nil
			U.Tween(frame, { BackgroundTransparency = 1 }, 0.1)
			task.delay(0.12, function()
				if frame then frame:Destroy() end
			end)
		end
		if Internal.TooltipToken then
			Internal.TooltipToken.cancelled = true
			Internal.TooltipToken = nil
		end
	end

	function Internal.ShowTooltip(text, anchor)
		if not text or text == "" then return end
		Internal.HideTooltip()
		local token = { cancelled = false }
		Internal.TooltipToken = token
		local gui = Internal.GetGlobalGui()
		local frame = U.New("Frame", {
			Size = UDim2.fromOffset(0, 0),
			AutomaticSize = Enum.AutomaticSize.XY,
			BackgroundColor3 = Theme:GetColor("SurfaceHigh"),
			BackgroundTransparency = 1,
			ZIndex = 5000,
			Parent = gui,
		})
		U.Corner(frame, 6)
		U.Stroke(frame, "Outline", 1, 0)
		U.Padding(frame, 8, 9, 6)
		local label = U.New("TextLabel", {
			Size = UDim2.fromOffset(180, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1,
			Text = tostring(text),
			TextSize = 12,
			TextWrapped = true,
			TextXAlignment = Enum.TextXAlignment.Left,
			Font = Theme.Font,
			Parent = frame,
		})
		Theme:Bind(label, "TextColor3", "Text")
		Internal.TooltipFrame = frame

		local mouse = Services.UserInputService:GetMouseLocation()
		local size = frame.AbsoluteSize
		local x = mouse.X + 14
		local y = mouse.Y + 18
		local viewport = workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize or Vector2.new(1280, 720)
		if x + size.X + 8 > viewport.X then x = mouse.X - size.X - 10 end
		if y + size.Y + 8 > viewport.Y then y = mouse.Y - size.Y - 10 end
		frame.Position = UDim2.fromOffset(x, y)
		U.Tween(frame, { BackgroundTransparency = 0 }, 0.12)
		U.Tween(label, { TextTransparency = 0 }, 0.12)
		label.TextTransparency = 0
	end

	function Internal.AttachTooltip(instance, text)
		if type(text) ~= "string" or text == "" then return end
		local hoverToken = nil
		U.Connect(instance.MouseEnter, function()
			hoverToken = {}
			local token = hoverToken
			task.delay(0.35, function()
				if hoverToken == token then
					Internal.ShowTooltip(text, instance)
				end
			end)
		end)
		U.Connect(instance.MouseLeave, function()
			hoverToken = nil
			Internal.HideTooltip()
		end)
		U.Connect(instance.InputBegan, function()
			hoverToken = nil
			Internal.HideTooltip()
		end)
	end

	------------------------------------------------------------------
	-- Notifications
	------------------------------------------------------------------

	local typeColors = {
		info = "Accent",
		success = "Success",
		warning = "Warning",
		error = "Danger",
	}

	function Internal.EnsureNotificationHolder()
		local gui = Internal.GetGlobalGui()
		if Internal.NotificationHolder and Internal.NotificationHolder.Parent then
			return Internal.NotificationHolder
		end
		local holder = U.New("Frame", {
			Name = "Notifications",
			Size = UDim2.new(0, 300, 1, -24),
			Position = UDim2.new(1, -14, 0, 12),
			AnchorPoint = Vector2.new(1, 0),
			BackgroundTransparency = 1,
			ZIndex = 4000,
			Parent = gui,
		})
		U.List(holder, 8, false, Enum.HorizontalAlignment.Right)
		U.New("UIPadding", {
			PaddingTop = UDim.new(0, 0),
			PaddingRight = UDim.new(0, 4),
			Parent = holder,
		})
		Internal.NotificationHolder = holder
		return holder
	end

	function Internal.Notify(opts)
		if type(opts) == "string" then opts = { Title = opts } end
		opts = opts or {}
		local kind = opts.Type or "info"
		local colorKey = typeColors[kind] or "Accent"
		local holder = Internal.EnsureNotificationHolder()

		local record = {
			Title = opts.Title or "Notification",
			Text = opts.Text or "",
			Type = kind,
			Time = os.time(),
			Clock = os.date("%H:%M:%S"),
		}
		table.insert(State.NotificationHistory, 1, record)
		if #State.NotificationHistory > 50 then
			table.remove(State.NotificationHistory)
		end

		local canvas = U.New("CanvasGroup", {
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1,
			GroupTransparency = 1,
			Parent = holder,
		})
		local scale = U.New("UIScale", { Scale = 0.94, Parent = canvas })
		local card = U.New("Frame", {
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundColor3 = Theme:GetColor("Surface"),
			BorderSizePixel = 0,
			Parent = canvas,
		})
		Theme:Bind(card, "BackgroundColor3", "Surface")
		card.BorderSizePixel = 2
		Theme:Bind(card, "BorderColor3", "Border")
		U.Stroke(card, "Outline", 1)

		local accent = U.New("Frame", {
			Size = UDim2.new(1, 0, 0, 2),
			Position = UDim2.new(0, 0, 0, 0),
			BackgroundColor3 = Theme:GetColor(colorKey),
			BorderSizePixel = 0,
			ZIndex = 2,
			Parent = canvas,
		})
		U.New("UIGradient", {
			Rotation = 90,
			Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 255, 255)),
				ColorSequenceKeypoint.new(1, Color3.fromRGB(65, 65, 65)),
			}),
			Parent = accent,
		})
		U.New("UIPadding", {
			PaddingTop = UDim.new(0, 9),
			PaddingBottom = UDim.new(0, 8),
			PaddingLeft = UDim.new(0, 8),
			PaddingRight = UDim.new(0, 8),
			Parent = card,
		})
		U.List(card, 3)

		local titleRow = U.New("Frame", {
			Size = UDim2.new(1, 0, 0, 18),
			BackgroundTransparency = 1,
			Parent = card,
		})
		local dot = U.New("Frame", {
			Size = UDim2.fromOffset(7, 7),
			Position = UDim2.new(0, 0, 0.5, -3),
			BackgroundColor3 = Theme:GetColor(colorKey),
			BorderSizePixel = 0,
			Parent = titleRow,
		})
		U.Corner(dot, 99)
		dot.Visible = false
		local title = U.New("TextLabel", {
			Size = UDim2.new(1, -14, 1, 0),
			Position = UDim2.fromOffset(2, 0),
			BackgroundTransparency = 1,
			Text = tostring(record.Title),
			TextSize = 12,
			Font = Theme.Font,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextTruncate = Enum.TextTruncate.AtEnd,
			Parent = titleRow,
		})
		Theme:Bind(title, "TextColor3", "Text")
		if record.Text ~= "" then
			local body = U.New("TextLabel", {
				Size = UDim2.new(1, -8, 0, 0),
				AutomaticSize = Enum.AutomaticSize.Y,
				BackgroundTransparency = 1,
				Text = tostring(record.Text),
				TextSize = 12,
				Font = Theme.Font,
				TextWrapped = true,
				TextXAlignment = Enum.TextXAlignment.Left,
				TextYAlignment = Enum.TextYAlignment.Top,
				Parent = card,
			})
			Theme:Bind(body, "TextColor3", "TextMuted")
			U.New("UIPadding", {
				PaddingBottom = UDim.new(0, 4),
				Parent = body,
			})
		end
		local progress = U.New("Frame", {
			Size = UDim2.new(1, 0, 0, 2),
			BackgroundColor3 = Theme:GetColor(colorKey),
			BackgroundTransparency = 0.5,
			BorderSizePixel = 0,
			Parent = card,
		})
		U.Corner(progress, 2)

		local duration = tonumber(opts.Duration) or 4
		local closing = false
		local function close()
			if closing then return end
			closing = true
			U.Tween(canvas, { GroupTransparency = 1 }, 0.18)
			U.Tween(scale, { Scale = 0.94 }, 0.18)
			task.delay(0.22, function()
				if card then canvas:Destroy() end
			end)
		end
		record.Close = close

		U.Tween(canvas, { GroupTransparency = 0 }, 0.22)
		U.Tween(scale, { Scale = 1 }, 0.28, Enum.EasingStyle.Back)
		U.Tween(progress, { Size = UDim2.new(0, 0, 0, 2) }, duration)

		local click = U.New("TextButton", {
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			Text = "",
			Parent = card,
		})
		U.Connect(click.MouseButton1Click, close)
		if duration > 0 then
			task.delay(duration, close)
		end

		for _, child in ipairs(holder:GetChildren()) do
			if child:IsA("CanvasGroup") and #holder:GetChildren() > 6 then
				child:Destroy()
				break
			end
		end
		return record
	end

	function Internal.Toast(text, duration)
		local gui = Internal.GetGlobalGui()
		local canvas = U.New("CanvasGroup", {
			Size = UDim2.fromOffset(0, 0),
			AutomaticSize = Enum.AutomaticSize.XY,
			Position = UDim2.new(0.5, 0, 1, -60),
			AnchorPoint = Vector2.new(0.5, 1),
			BackgroundTransparency = 1,
			GroupTransparency = 1,
			ZIndex = 4200,
			Parent = gui,
		})
		local frame = U.New("Frame", {
			Size = UDim2.fromOffset(0, 30),
			AutomaticSize = Enum.AutomaticSize.X,
			BackgroundColor3 = Theme:GetColor("SurfaceHigh"),
			BorderSizePixel = 0,
			Parent = canvas,
		})
		Theme:Bind(frame, "BackgroundColor3", "SurfaceHigh")
		U.Corner(frame, 15)
		U.Stroke(frame, "Outline", 1)
		U.Padding(frame, 14, 14, 0)
		local label = U.New("TextLabel", {
			Size = UDim2.new(0, 0, 1, 0),
			AutomaticSize = Enum.AutomaticSize.X,
			BackgroundTransparency = 1,
			Text = tostring(text),
			TextSize = 12,
			Font = Theme.Font,
			Parent = frame,
		})
		Theme:Bind(label, "TextColor3", "Text")
		U.Tween(canvas, { GroupTransparency = 0, Position = UDim2.new(0.5, 0, 1, -70) }, 0.25)
		task.delay(duration or 2, function()
			U.Tween(canvas, { GroupTransparency = 1, Position = UDim2.new(0.5, 0, 1, -55) }, 0.2)
			task.delay(0.25, function()
				if canvas then canvas:Destroy() end
			end)
		end)
	end

	------------------------------------------------------------------
	-- Modal / confirm dialogs
	------------------------------------------------------------------

	function Internal.Modal(opts)
		opts = opts or {}
		local gui = Internal.GetGlobalGui()
		local dim = U.New("TextButton", {
			Size = UDim2.fromScale(1, 1),
			BackgroundColor3 = Color3.new(0, 0, 0),
			BackgroundTransparency = 1,
			Text = "",
			AutoButtonColor = false,
			ZIndex = 6000,
			Parent = gui,
		})
		local dialog = U.New("Frame", {
			Size = UDim2.fromOffset(opts.Width or 330, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			Position = UDim2.fromScale(0.5, 0.5),
			AnchorPoint = Vector2.new(0.5, 0.5),
			BackgroundColor3 = Theme:GetColor("Surface"),
			BorderSizePixel = 0,
			ZIndex = 6001,
			Parent = dim,
		})
		Theme:Bind(dialog, "BackgroundColor3", "Surface")
		U.Corner(dialog, 12)
		U.Stroke(dialog, "Outline", 1)
		U.Padding(dialog, 18, 18, 16)
		U.List(dialog, 10)

		local title = U.New("TextLabel", {
			Size = UDim2.new(1, 0, 0, 20),
			BackgroundTransparency = 1,
			Text = tostring(opts.Title or "Confirm"),
			TextSize = 15,
			Font = Theme.FontBold,
			TextXAlignment = Enum.TextXAlignment.Left,
			Parent = dialog,
		})
		Theme:Bind(title, "TextColor3", "Text")

		if opts.Text and opts.Text ~= "" then
			local body = U.New("TextLabel", {
				Size = UDim2.new(1, 0, 0, 0),
				AutomaticSize = Enum.AutomaticSize.Y,
				BackgroundTransparency = 1,
				Text = tostring(opts.Text),
				TextSize = 12,
				TextWrapped = true,
				TextXAlignment = Enum.TextXAlignment.Left,
				TextYAlignment = Enum.TextYAlignment.Top,
				Font = Theme.Font,
				Parent = dialog,
			})
			Theme:Bind(body, "TextColor3", "TextMuted")
		end

		local buttons = opts.Buttons
		if not buttons then
			buttons = {
				{ Text = opts.CancelText or "Cancel", Variant = "ghost" },
				{ Text = opts.ConfirmText or "Confirm", Variant = "primary", Callback = opts.OnConfirm },
			}
		end

		local row = U.New("Frame", {
			Size = UDim2.new(1, 0, 0, 32),
			BackgroundTransparency = 1,
			Parent = dialog,
		})
		local layout = U.New("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			Padding = UDim.new(0, 8),
			SortOrder = Enum.SortOrder.LayoutOrder,
			HorizontalAlignment = Enum.HorizontalAlignment.Right,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			Parent = row,
		})
		layout.Padding = UDim.new(0, 8)

		local function close()
			U.Tween(dim, { BackgroundTransparency = 1 }, 0.15)
			U.Tween(dialog, { BackgroundTransparency = 1 }, 0.15)
			task.delay(0.18, function()
				if dim then dim:Destroy() end
			end)
		end

		for index, button in ipairs(buttons) do
			local variant = button.Variant or (index == #buttons and "primary" or "ghost")
			local textColor = variant == "primary" and "AccentText" or (variant == "danger" and "Danger" or "Text")
			local bgKey = variant == "primary" and "Accent" or (variant == "danger" and "Danger" or "SurfaceAlt")
			local action = U.New("TextButton", {
				Size = UDim2.fromOffset(#buttons > 2 and 0 or 96, 30),
				AutomaticSize = #buttons > 2 and Enum.AutomaticSize.X or Enum.AutomaticSize.None,
				BackgroundColor3 = Theme:GetColor(bgKey),
				BackgroundTransparency = variant == "ghost" and 0.4 or 0,
				BorderSizePixel = 0,
				Text = "",
				LayoutOrder = index,
				Parent = row,
			})
			U.Corner(action, 7)
			local label = U.New("TextLabel", {
				Size = UDim2.fromScale(1, 1),
				BackgroundTransparency = 1,
				Text = tostring(button.Text or "OK"),
				TextSize = 12,
				Font = Theme.FontBold,
				Parent = action,
			})
			Theme:Bind(label, "TextColor3", textColor)
			U.Padding(label, 12, 12, 0)
			U.Tween(action, { BackgroundTransparency = variant == "ghost" and 0.4 or 0.05 }, 0.1)
			U.Connect(action.MouseButton1Click, function()
				close()
				if button.Callback then U.SafeCall(button.Callback) end
			end)
		end

		if opts.Dismissable ~= false then
			U.Connect(dim.MouseButton1Click, close)
			U.New("UIScale", { Scale = 0.94, Parent = dialog })
		end
		U.Tween(dim, { BackgroundTransparency = 0.45 }, 0.15)
		return { Close = close, Frame = dialog }
	end

	function Internal.Confirm(opts)
		return Internal.Modal(opts)
	end

	------------------------------------------------------------------
	-- Context menu
	------------------------------------------------------------------

	function Internal.CloseContextMenu()
		if Internal.ContextFrame then
			local frame = Internal.ContextFrame
			Internal.ContextFrame = nil
			frame:Destroy()
		end
	end

	function Internal.ContextMenu(items, position)
		Internal.CloseContextMenu()
		if type(items) ~= "table" or #items == 0 then return end
		local gui = Internal.GetGlobalGui()
		local catcher = U.New("TextButton", {
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			Text = "",
			AutoButtonColor = false,
			ZIndex = 6100,
			Parent = gui,
		})
		local frame = U.New("Frame", {
			Size = UDim2.fromOffset(180, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			Position = UDim2.fromOffset(position.X, position.Y),
			BackgroundColor3 = Theme:GetColor("SurfaceHigh"),
			BorderSizePixel = 0,
			ZIndex = 6101,
			Parent = catcher,
		})
		Theme:Bind(frame, "BackgroundColor3", "SurfaceHigh")
		U.Corner(frame, 8)
		U.Stroke(frame, "Outline", 1)
		U.Padding(frame, 5)
		U.List(frame, 2)
		U.New("UIScale", { Scale = 0.96, Parent = frame })
		Internal.ContextFrame = catcher

		U.Connect(catcher.MouseButton1Click, function()
			Internal.CloseContextMenu()
		end)
		U.Connect(catcher.MouseButton2Click, function()
			Internal.CloseContextMenu()
		end)

		for _, item in ipairs(items) do
			if item.Separator then
				U.New("Frame", {
					Size = UDim2.new(1, 0, 0, 1),
					BackgroundColor3 = Theme:GetColor("Outline"),
					BackgroundTransparency = 0.4,
					BorderSizePixel = 0,
					Parent = frame,
				})
			else
				local button = U.New("TextButton", {
					Size = UDim2.new(1, 0, 0, 26),
					BackgroundColor3 = Theme:GetColor("SurfaceHigh"),
					BackgroundTransparency = 1,
					BorderSizePixel = 0,
					Text = "",
					AutoButtonColor = false,
					Parent = frame,
				})
				U.Corner(button, 5)
				local label = U.New("TextLabel", {
					Size = UDim2.new(1, -12, 1, 0),
					Position = UDim2.fromOffset(8, 0),
					BackgroundTransparency = 1,
					Text = tostring(item.Text or ""),
					TextSize = 12,
					Font = Theme.Font,
					TextXAlignment = Enum.TextXAlignment.Left,
					Parent = button,
				})
				Theme:Bind(label, "TextColor3", item.Danger and "Danger" or "Text")
				U.Hover(button, "SurfaceHigh", "SurfaceAlt")
				U.Connect(button.MouseButton1Click, function()
					Internal.CloseContextMenu()
					if item.Callback then U.SafeCall(item.Callback) end
				end)
			end
		end

		local viewport = workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize or Vector2.new(1280, 720)
		local size = frame.AbsoluteSize
		local x = position.X
		local y = position.Y
		if x + size.X + 8 > viewport.X then x = viewport.X - size.X - 8 end
		if y + size.Y + 8 > viewport.Y then y = viewport.Y - size.Y - 8 end
		frame.Position = UDim2.fromOffset(math.max(4, x), math.max(4, y))
	end

	function Internal.AttachContextMenu(instance, getItems)
		U.Connect(instance.InputBegan, function(input)
			if input.UserInputType ~= Enum.UserInputType.MouseButton2 then return end
			local items = type(getItems) == "function" and getItems() or getItems
			if type(items) == "table" then
				Internal.ContextMenu(items, Services.UserInputService:GetMouseLocation())
			end
		end)
	end

	------------------------------------------------------------------
	-- Custom cursor
	------------------------------------------------------------------

	function Internal.SetCustomCursor(enabled)
		Internal.CursorEnabled = enabled
		if not enabled then
			if Internal.CursorFrame then
				Internal.CursorFrame:Destroy()
				Internal.CursorFrame = nil
			end
			return
		end
		if Internal.CursorFrame and Internal.CursorFrame.Parent then return end
		local gui = Internal.GetGlobalGui()
		local frame = U.New("Frame", {
			Size = UDim2.fromOffset(14, 14),
			AnchorPoint = Vector2.new(0.5, 0.5),
			BackgroundTransparency = 1,
			ZIndex = 9000,
			Parent = gui,
		})
		local ring = U.New("Frame", {
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			Parent = frame,
		})
		U.Corner(ring, 99)
		U.Stroke(ring, "Accent", 1.5, 0.2)
		local dot = U.New("Frame", {
			Size = UDim2.fromOffset(3, 3),
			Position = UDim2.fromScale(0.5, 0.5),
			AnchorPoint = Vector2.new(0.5, 0.5),
			BackgroundColor3 = Theme:GetColor("Accent"),
			BorderSizePixel = 0,
			Parent = frame,
		})
		U.Corner(dot, 99)
		Theme:Bind(dot, "BackgroundColor3", "Accent")
		Internal.CursorFrame = frame
	end

	Services.RunService.RenderStepped:Connect(function()
		if Internal.CursorEnabled and Internal.CursorFrame and Internal.CursorFrame.Parent then
			local mouse = Services.UserInputService:GetMouseLocation()
			Internal.CursorFrame.Position = UDim2.fromOffset(mouse.X, mouse.Y)
		end
	end)

	------------------------------------------------------------------
	-- Status HUD (watermark, FPS, ping, clock)
	------------------------------------------------------------------

	Internal.HUD = {
		Watermark = true,
		FPS = true,
		Ping = true,
		Clock = true,
	}

	local function buildHud()
		local gui = Internal.GetGlobalGui()
		if Internal.HudFrame then
			Internal.HudFrame:Destroy()
			Internal.HudFrame = nil
		end
		local frame = U.New("Frame", {
			Size = UDim2.fromOffset(190, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			Position = UDim2.fromOffset(12, 10),
			BackgroundTransparency = 1,
			ZIndex = 3000,
			Parent = gui,
		})
		U.List(frame, 4)
		Internal.HudFrame = frame
		Internal.HudLabels = {}
		local title = U.New("TextLabel", {
			Size = UDim2.fromOffset(180, 16),
			BackgroundTransparency = 1,
			Text = "BuffyUI  v" .. Internal.Version,
			TextSize = 12,
			Font = Theme.FontBold,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextTransparency = Internal.HUD.Watermark and 0 or 1,
			Visible = Internal.HUD.Watermark,
			Parent = frame,
		})
		Theme:Bind(title, "TextColor3", "Accent")
		local stats = U.New("Frame", {
			Size = UDim2.fromOffset(180, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1,
			Parent = frame,
		})
		U.List(stats, 2)
		Internal.HudStats = stats

		local function row(name, visible)
			local label = U.New("TextLabel", {
				Size = UDim2.fromOffset(180, 14),
				BackgroundTransparency = 1,
				Text = name,
				TextSize = 11,
				Font = Theme.Font,
				TextXAlignment = Enum.TextXAlignment.Left,
				TextTransparency = 0.15,
				Visible = visible,
				Parent = stats,
			})
			Theme:Bind(label, "TextColor3", "TextMuted")
			return label
		end
		Internal.HudLabels.FPS = row("FPS  --", Internal.HUD.FPS)
		Internal.HudLabels.Ping = row("PING  --", Internal.HUD.Ping)
		Internal.HudLabels.Clock = row("--:--:--", Internal.HUD.Clock)
	end

	function Internal.RefreshHUD()
		buildHud()
	end

	Internal.HUDEnabled = false
	function Internal.SetHUDEnabled(enabled)
		Internal.HUDEnabled = enabled
		if not enabled and Internal.HudFrame then
			Internal.HudFrame:Destroy()
			Internal.HudFrame = nil
			return
		end
		buildHud()
	end

	do
		local frames = 0
		local elapsed = 0
		local fps = 0
		Services.RunService.RenderStepped:Connect(function(dt)
			frames = frames + 1
			elapsed = elapsed + dt
			if elapsed >= 0.5 then
				fps = math.floor(frames / elapsed + 0.5)
				frames = 0
				elapsed = 0
			end
			if Internal.HUDEnabled and Internal.HudLabels then
				if Internal.HUD.FPS and Internal.HudLabels.FPS then
					Internal.HudLabels.FPS.Text = "FPS  " .. tostring(fps)
				end
				if Internal.HUD.Clock and Internal.HudLabels.Clock then
					Internal.HudLabels.Clock.Text = os.date("%H:%M:%S")
				end
			end
		end)
		task.spawn(function()
			while true do
				task.wait(2)
				if Internal.HUDEnabled and Internal.HUD.Ping and Internal.HudLabels and Internal.HudLabels.Ping then
					local ok, value = pcall(function()
						return Services.Stats.Network.ServerStatsItem["Data Ping"]:GetValue()
					end)
					Internal.HudLabels.Ping.Text = "PING  " .. (ok and string.format("%.0f ms", value) or "--")
				end
			end
		end)
	end

	------------------------------------------------------------------
	-- Loading screen
	------------------------------------------------------------------

	function Internal.Loading(opts)
		opts = opts or {}
		local gui = Internal.GetGlobalGui()
		local frame = U.New("Frame", {
			Size = UDim2.fromScale(1, 1),
			BackgroundColor3 = Theme:GetColor("Background"),
			BorderSizePixel = 0,
			ZIndex = 9500,
			Parent = gui,
		})
		Theme:Bind(frame, "BackgroundColor3", "Background")
		local spinner = U.New("Frame", {
			Size = UDim2.fromOffset(26, 26),
			Position = UDim2.new(0.5, 0, 0.5, -26),
			AnchorPoint = Vector2.new(0.5, 0.5),
			BackgroundTransparency = 1,
			Parent = frame,
		})
		U.Corner(spinner, 99)
		local stroke = U.Stroke(spinner, "Accent", 2.5, 0.15)
		stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		local label = U.New("TextLabel", {
			Size = UDim2.new(0.6, 0, 0, 18),
			Position = UDim2.new(0.5, 0, 0.5, 10),
			AnchorPoint = Vector2.new(0.5, 0),
			BackgroundTransparency = 1,
			Text = tostring(opts.Title or "Loading..."),
			TextSize = 13,
			Font = Theme.Font,
			Parent = frame,
		})
		Theme:Bind(label, "TextColor3", "TextMuted")
		local spinning = true
		task.spawn(function()
			while spinning and frame.Parent do
				spinner.Rotation = spinner.Rotation + 7
				task.wait(0.016)
			end
		end)
		local api = {}
		function api:SetText(text)
			label.Text = tostring(text)
		end
		function api:Close()
			spinning = false
			U.Tween(frame, { BackgroundTransparency = 1 }, 0.25)
			U.Tween(label, { TextTransparency = 1 }, 0.2)
			task.delay(0.3, function()
				if frame then frame:Destroy() end
			end)
		end
		return api
	end
end
--[[ BuffyUI / window: Thugsense-styled shell.
     Flat black panels, 2px borders, pink accent bars, top page tabs,
     per-page columns, sections, groupboxes, tab boxes, dragging/resizing. ]]
do
	local U = Internal.Util
	local Theme = Internal.Theme
	local Services = Internal.Services
	local State = Internal.State

	------------------------------------------------------------------
	-- Container helpers
	------------------------------------------------------------------

	Internal.ContainerMethods = {}

	local elementMethods = {
		"AddButton", "AddToggle", "AddCheckbox", "AddSlider", "AddDropdown",
		"AddMultiDropdown", "AddColorPicker", "AddKeybind", "AddTextbox",
		"AddNumberInput", "AddLabel", "AddParagraph", "AddDivider", "AddImage",
		"AddViewport", "AddProgressBar", "AddSearchBox", "AddESPPreview",
		"AddGroupbox", "AddTabbox", "AddColumns", "AddSpace",
	}

	for _, name in ipairs(elementMethods) do
		Internal.ContainerMethods[name] = function(container, ...)
			local kind = name:sub(4):lower()
			return Internal.CreateElement(container, kind, ...)
		end
	end

	-- Thin aliases so the Thugsense API also works on sections
	Internal.ContainerMethods.Toggle = function(self, data)
		return self:AddToggle(data)
	end
	Internal.ContainerMethods.Checkbox = function(self, data)
		return self:AddCheckbox(data)
	end
	Internal.ContainerMethods.Button = function(self, data)
		return self:AddButton(data)
	end
	Internal.ContainerMethods.Slider = function(self, data)
		return self:AddSlider(data)
	end
	Internal.ContainerMethods.Textbox = function(self, data)
		return self:AddTextbox(data)
	end
	Internal.ContainerMethods.Dropdown = function(self, data)
		data = data or {}
		if data.Multi or data.multi then
			return self:AddMultiDropdown(data)
		end
		return self:AddDropdown(data)
	end
	Internal.ContainerMethods.Listbox = function(self, data)
		data = data or {}
		data.Multi = true
		data.Searchable = false
		return self:AddMultiDropdown(data)
	end
	Internal.ContainerMethods.Divider = function(self)
		return self:AddDivider()
	end
	Internal.ContainerMethods.Label = function(self, data)
		data = data or {}
		return self:AddLabel({
			Text = data.Name or data.name or data.Text or "",
			Alignment = data.Alignment or data.alignment,
		})
	end
	Internal.ContainerMethods.Paragraph = function(self, data)
		return self:AddParagraph(data)
	end

	function Internal.ContainerMethods:AddSpace(height)
		return U.New("Frame", {
			Size = UDim2.new(1, 0, 0, height or 6),
			BackgroundTransparency = 1,
			Parent = self.Frame,
		})
	end

	function Internal.ContainerMethods:AddGroupbox(name, options)
		return Internal.CreateGroupbox(self, name, options)
	end

	function Internal.ContainerMethods:AddTabbox(options)
		return Internal.CreateTabbox(self, options)
	end

	function Internal.ContainerMethods:AddColumns(count, gap)
		return Internal.CreateColumns(self, count, gap)
	end

	function Internal.MakeContainer(frame, win, path, parent)
		return setmetatable({
			Frame = frame,
			Window = win,
			Path = path or "",
			Tab = parent and parent.Tab or nil,
			Page = parent and parent.Page or nil,
			ParentContainer = parent,
		}, { __index = Internal.ContainerMethods })
	end

	------------------------------------------------------------------
	-- Groupbox
	------------------------------------------------------------------

	function Internal.CreateGroupbox(container, name, options)
		options = options or {}
		local holder = U.New("Frame", {
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1,
			Parent = container.Frame,
		})
		U.List(holder, 4)

		local header = U.New("TextButton", {
			Size = UDim2.new(1, 0, 0, 18),
			BackgroundTransparency = 1,
			Text = "",
			AutoButtonColor = false,
			Parent = holder,
		})
		local title = U.New("TextLabel", {
			Size = UDim2.new(1, -14, 1, 0),
			BackgroundTransparency = 1,
			Text = tostring(name or "Group"),
			TextSize = 12,
			Font = Theme.Font,
			TextXAlignment = Enum.TextXAlignment.Left,
			Parent = header,
		})
		Theme:Bind(title, "TextColor3", "Text")
		U.TextStroke(title)

		local body
		if options.Scroll then
			body = U.New("ScrollingFrame", {
				Size = UDim2.new(1, 0, 0, options.Height or 140),
				BackgroundColor3 = Theme:GetColor("Element"),
				BorderSizePixel = 2,
				ScrollBarThickness = 1,
				ScrollBarImageColor3 = Theme:GetColor("Accent"),
				CanvasSize = UDim2.new(0, 0, 0, 0),
				AutomaticCanvasSize = Enum.AutomaticSize.Y,
				ScrollingDirection = Enum.ScrollingDirection.Y,
				Parent = holder,
			})
			Theme:Bind(body, "BackgroundColor3", "Element")
		else
			body = U.New("Frame", {
				Size = UDim2.new(1, 0, 0, 0),
				AutomaticSize = Enum.AutomaticSize.Y,
				BackgroundColor3 = Theme:GetColor("Element"),
				BorderSizePixel = 2,
				Parent = holder,
			})
			Theme:Bind(body, "BackgroundColor3", "Element")
		end
		U.Outline(body)
		U.Padding(body, 6)
		U.List(body, 5)

		local path = (container.Path and (container.Path .. " / ") or "") .. tostring(name or "Group")
		local group = Internal.MakeContainer(body, container.Window, path, container)
		group.Holder = holder
		group.Header = header
		group.TitleLabel = title
		group.Collapsed = false

		local chevron = U.Chevron(header, 8)
		chevron.Position = UDim2.new(1, -10, 0.5, -4)
		chevron.Visible = false
		chevron:SetOpen(true)

		function group:SetCollapsed(collapsed)
			self.Collapsed = collapsed
			body.Visible = not collapsed
			chevron.Visible = true
			chevron:SetOpen(not collapsed)
		end

		if options.Collapsible ~= false then
			chevron.Visible = true
			U.Connect(header.MouseButton1Click, function()
				group:SetCollapsed(not group.Collapsed)
			end)
		end
		return group
	end

	------------------------------------------------------------------
	-- Tab box
	------------------------------------------------------------------

	function Internal.CreateTabbox(container, options)
		options = options or {}
		local names = options.Tabs or { "Tab 1", "Tab 2" }
		local holder = U.New("Frame", {
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1,
			Parent = container.Frame,
		})
		U.List(holder, 5)

		local pillRow = U.New("Frame", {
			Size = UDim2.new(1, 0, 0, 18),
			BackgroundTransparency = 1,
			Parent = holder,
		})
		U.New("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalFlex = Enum.UIFlexAlignment.Fill,
			SortOrder = Enum.SortOrder.LayoutOrder,
			Parent = pillRow,
		})

		local body = U.New("Frame", {
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundColor3 = Theme:GetColor("Element"),
			BorderSizePixel = 2,
			Parent = holder,
		})
		Theme:Bind(body, "BackgroundColor3", "Element")
		U.Outline(body)
		U.Padding(body, 6)
		U.List(body, 5)

		local tabbox = { Pages = {}, Pills = {}, Active = nil }
		local pages = {}

		local function selectPage(name)
			for pageName, page in pairs(pages) do
				page.Frame.Visible = pageName == name
			end
			for pillName, pill in pairs(tabbox.Pills) do
				local active = pillName == name
				pill.BackgroundColor3 = active and Theme:GetColor("PageBackground") or Theme:GetColor("Element")
				pill.BackgroundTransparency = 0
				local label = pill:FindFirstChildOfClass("TextLabel")
				if label then
					label.TextColor3 = active and Theme:GetColor("Accent") or Theme:GetColor("Text")
					label.TextTransparency = active and 0 or 0.5
				end
			end
			tabbox.Active = pages[name]
			tabbox.ActiveName = name
		end

		for index, name in ipairs(names) do
			local pill = U.New("TextButton", {
				Size = UDim2.new(1, 0, 1, 0),
				BackgroundColor3 = Theme:GetColor("Element"),
				BorderSizePixel = 2,
				Text = "",
				AutoButtonColor = false,
				LayoutOrder = index,
				Parent = pillRow,
			})
			Theme:Bind(pill, "BorderColor3", "Border")
			local label = U.New("TextLabel", {
				Size = UDim2.fromScale(1, 1),
				BackgroundTransparency = 1,
				Text = tostring(name),
				TextSize = 12,
				Font = Theme.Font,
				Parent = pill,
			})
			Theme:Bind(label, "TextColor3", "Text")
			U.TextStroke(label)

			local pageFrame = U.New("Frame", {
				Size = UDim2.new(1, 0, 0, 0),
				AutomaticSize = Enum.AutomaticSize.Y,
				BackgroundTransparency = 1,
				Visible = false,
				Parent = body,
			})
			U.List(pageFrame, 6)
			local page = Internal.MakeContainer(
				pageFrame,
				container.Window,
				(container.Path and (container.Path .. " / ") or "") .. tostring(name),
				container
			)
			pages[name] = page
			tabbox.Pages[name] = page
			tabbox.Pills[name] = pill
			U.Connect(pill.MouseButton1Click, function()
				selectPage(name)
			end)
		end

		selectPage(names[1])

		for _, name in ipairs(elementMethods) do
			tabbox[name] = function(self, ...)
				return self.Active[name](self.Active, ...)
			end
		end
		function tabbox:GetPage(name)
			return self.Pages[name]
		end
		function tabbox:Select(name)
			selectPage(name)
		end
		return tabbox
	end

	------------------------------------------------------------------
	-- Columns inside a container
	------------------------------------------------------------------

	function Internal.CreateColumns(container, count, gap)
		count = count or 2
		gap = gap or 6
		local row = U.New("Frame", {
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1,
			Parent = container.Frame,
		})
		U.List(row, gap, true)
		local columns = {}
		for index = 1, count do
			local frame = U.New("Frame", {
				Size = UDim2.new(1 / count, -gap * (count - 1) / count, 0, 0),
				AutomaticSize = Enum.AutomaticSize.Y,
				BackgroundTransparency = 1,
				LayoutOrder = index,
				Parent = row,
			})
			U.List(frame, 5)
			local column = Internal.MakeContainer(
				frame,
				container.Window,
				(container.Path and (container.Path .. " / ") or "") .. "Column " .. index,
				container
			)
			table.insert(columns, column)
		end
		return columns
	end

	------------------------------------------------------------------
	-- Section
	------------------------------------------------------------------

	local function accentLine(parent)
		local line = U.New("Frame", {
			Size = UDim2.new(1, 0, 0, 2),
			BackgroundColor3 = Theme:GetColor("Accent"),
			BorderSizePixel = 0,
			Parent = parent,
		})
		Theme:Bind(line, "BackgroundColor3", "Accent")
		U.New("UIGradient", {
			Rotation = 90,
			Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 255, 255)),
				ColorSequenceKeypoint.new(1, Color3.fromRGB(65, 65, 65)),
			}),
			Parent = line,
		})
		return line
	end

	function Internal.CreateSection(tab, name, options)
		options = options or {}
		local page = tab:GetCurrentPage()
		local explicit = options.Column or options.Side
		local columnIndex
		if explicit then
			columnIndex = math.floor(tonumber(explicit) or 1)
		else
			columnIndex = (#page.Sections % math.max(1, #page.Columns)) + 1
		end
		columnIndex = U.Clamp(columnIndex, 1, math.max(1, #page.Columns))
		local parent = page.Columns[columnIndex] or page.Columns[1]

		local holder = U.New("Frame", {
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1,
			Parent = parent,
		})

		local sectionFrame = U.New("Frame", {
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundColor3 = Theme:GetColor("Inline"),
			BorderSizePixel = 2,
			Parent = holder,
		})
		Theme:Bind(sectionFrame, "BackgroundColor3", "Inline")
		U.Outline(sectionFrame)

		accentLine(sectionFrame)

		local title = U.New("TextLabel", {
			Size = UDim2.new(1, -12, 0, 15),
			Position = UDim2.fromOffset(4, 3),
			BackgroundTransparency = 1,
			Text = tostring(name or "Section"),
			TextSize = 12,
			Font = Theme.Font,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextTruncate = Enum.TextTruncate.AtEnd,
			Parent = sectionFrame,
		})
		Theme:Bind(title, "TextColor3", "Text")
		U.TextStroke(title)

		local body
		if options.Height then
			body = U.New("ScrollingFrame", {
				Size = UDim2.new(1, -14, 0, tonumber(options.Height) or 150),
				Position = UDim2.fromOffset(7, 21),
				BackgroundTransparency = 1,
				BorderSizePixel = 0,
				ScrollBarThickness = 1,
				ScrollBarImageColor3 = Theme:GetColor("Accent"),
				CanvasSize = UDim2.new(0, 0, 0, 0),
				AutomaticCanvasSize = Enum.AutomaticSize.Y,
				ScrollingDirection = Enum.ScrollingDirection.Y,
				Parent = sectionFrame,
			})
		else
			body = U.New("Frame", {
				Size = UDim2.new(1, -14, 0, 0),
				Position = UDim2.fromOffset(7, 21),
				AutomaticSize = Enum.AutomaticSize.Y,
				BackgroundTransparency = 1,
				BorderSizePixel = 0,
				Parent = sectionFrame,
			})
		end
		U.List(body, 5)
		U.New("UIPadding", {
			PaddingBottom = UDim.new(0, 7),
			PaddingTop = UDim.new(0, 1),
			Parent = body,
		})

		local path = (tab.Name or "Page") .. (tab.ActiveSubtabName and (" / " .. tab.ActiveSubtabName) or "") .. " / " .. tostring(name or "Section")
		local section = Internal.MakeContainer(body, tab.Window, path)
		section.Holder = holder
		section.Frame = body
		section.SectionFrame = sectionFrame
		section.HeaderRow = title
		section.TitleLabel = title
		section.Body = body
		section.Tab = tab
		section.Page = page
		section.Column = columnIndex
		section.Columns = page.Columns
		section.Collapsed = false

		function section:SetTitle(text)
			title.Text = tostring(text)
		end

		table.insert(page.Sections, section)
		table.insert(tab.Sections, section)
		return section
	end

	------------------------------------------------------------------
	-- Tabs and pages
	------------------------------------------------------------------

	Internal.TabMethods = {}

	function Internal.TabMethods:GetCurrentPage()
		return self.SelectedPage or self.Page
	end

	function Internal.TabMethods:AddSection(name, options)
		return Internal.CreateSection(self, name, options)
	end

	function Internal.TabMethods:Select()
		self.Window:SelectTab(self)
	end

	local barHeight = 34

	function Internal.TabMethods:CreatePage(name)
		local page = { Tab = self, Name = name, Columns = {}, Sections = {} }
		page.Frame = U.New("CanvasGroup", {
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			GroupTransparency = 1,
			Visible = false,
			Parent = self.Content,
		})

		local offset = self.HasSubtabs and barHeight or 0
		page.ColumnsHolder = U.New("Frame", {
			Size = UDim2.new(1, 0, 1, -offset),
			Position = UDim2.fromOffset(0, offset),
			BackgroundTransparency = 1,
			Parent = page.Frame,
		})
		U.New("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalFlex = Enum.UIFlexAlignment.Fill,
			SortOrder = Enum.SortOrder.LayoutOrder,
			VerticalFlex = Enum.UIFlexAlignment.Fill,
			Padding = UDim.new(0, 6),
			Parent = page.ColumnsHolder,
		})
		U.New("UIPadding", {
			PaddingLeft = UDim.new(0, 6),
			PaddingRight = UDim.new(0, 6),
			PaddingTop = UDim.new(0, 5),
			PaddingBottom = UDim.new(0, 5),
			Parent = page.ColumnsHolder,
		})

		local count = math.max(1, tonumber(self.Options.Columns) or 2)
		for index = 1, count do
			local scroll = U.New("ScrollingFrame", {
				Size = UDim2.new(1, 0, 1, 0),
				BackgroundTransparency = 1,
				BorderSizePixel = 0,
				ScrollBarThickness = 1,
				ScrollBarImageColor3 = Theme:GetColor("Accent"),
				CanvasSize = UDim2.new(0, 0, 0, 0),
				AutomaticCanvasSize = Enum.AutomaticSize.Y,
				ScrollingDirection = Enum.ScrollingDirection.Y,
				LayoutOrder = index,
				Parent = page.ColumnsHolder,
			})
			U.List(scroll, 8)
			U.New("UIPadding", {
				PaddingRight = UDim.new(0, 2),
				Parent = scroll,
			})
			page.Columns[index] = scroll
		end
		page.Scroll = page.Columns[1]

		table.insert(self.Pages, page)
		return page
	end

	function Internal.TabMethods:CreateSubtabBar()
		local bar = U.New("Frame", {
			Size = UDim2.new(1, 0, 0, barHeight),
			BackgroundTransparency = 1,
			Visible = false,
			ZIndex = 6,
			Parent = self.Content,
		})
		U.New("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalFlex = Enum.UIFlexAlignment.Fill,
			SortOrder = Enum.SortOrder.LayoutOrder,
			Padding = UDim.new(0, 6),
			Parent = bar,
		})
		U.New("UIPadding", {
			PaddingLeft = UDim.new(0, 6),
			PaddingRight = UDim.new(0, 6),
			PaddingTop = UDim.new(0, 7),
			Parent = bar,
		})
		self.SubtabBar = bar
		return bar
	end

	function Internal.TabMethods:CreateSubtabPill(name, page)
		local pill = U.New("TextButton", {
			Size = UDim2.new(1, 0, 0, 20),
			BackgroundColor3 = Theme:GetColor("PageBackground"),
			BorderSizePixel = 2,
			Text = "",
			AutoButtonColor = false,
			Parent = self.SubtabBar,
		})
		Theme:Bind(pill, "BackgroundColor3", "PageBackground")
		Theme:Bind(pill, "BorderColor3", "Border")
		local label = U.New("TextLabel", {
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			Text = tostring(name),
			TextSize = 11,
			Font = Theme.Font,
			TextTransparency = 0.5,
			Parent = pill,
		})
		Theme:Bind(label, "TextColor3", "Text")
		U.TextStroke(label)
		pill:SetAttribute("PageName", tostring(name))
		U.Connect(pill.MouseButton1Click, function()
			self:SelectPage(page, name)
		end)
		return pill
	end

	function Internal.TabMethods:AddSubTab(name)
		if not self.HasSubtabs then
			self.HasSubtabs = true
			self:CreateSubtabBar()
			self.SubtabBar.Visible = true
			local first = { Name = "General", Page = self.Page }
			table.insert(self.Subtabs, first)
			first.Pill = self:CreateSubtabPill("General", self.Page)
		end
		local page = self:CreatePage(name)
		page.Frame.Position = UDim2.fromOffset(0, barHeight)
		page.Frame.Size = UDim2.new(1, 0, 1, -barHeight)
		local entry = { Name = name, Page = page }
		table.insert(self.Subtabs, entry)
		entry.Pill = self:CreateSubtabPill(name, page)
		self:SelectPage(page, name)
		return setmetatable({ Window = self.Window, Name = name, Page = page, Tab = self }, { __index = Internal.SubtabMethods })
	end

	Internal.SubtabMethods = {}

	function Internal.SubtabMethods:AddSection(name, options)
		return Internal.CreateSection(self.Tab, name, options)
	end

	function Internal.SubtabMethods:Select()
		self.Tab:SelectPage(self.Page, self.Name)
	end

	function Internal.SubtabMethods:Section(data)
		data = data or {}
		return self:AddSection(data.Name or data.name, { Column = data.Side or data.side })
	end

	function Internal.SubtabMethods:ScrollableSection(data)
		data = data or {}
		return self:AddSection(data.Name or data.name, {
			Column = data.Side or data.side,
			Height = data.Size or data.size or 150,
		})
	end

	function Internal.SubtabMethods:MultiSection(data)
		data = data or {}
		local names = data.Sections or data.sections or { "Section 1", "Section 2" }
		local sections = {}
		for _, name in ipairs(names) do
			table.insert(sections, self:AddSection(name, { Column = data.Side or data.side }))
		end
		return unpack(sections)
	end

	function Internal.TabMethods:SelectPage(page, name)
		self.SelectedPage = page
		self.ActiveSubtabName = name
		for _, candidate in ipairs(self.Pages) do
			candidate.Frame.Visible = candidate == page
		end
		for _, entry in ipairs(self.Subtabs) do
			if entry.Pill then
				local active = entry.Page == page
				U.Tween(entry.Pill, { BackgroundColor3 = active and Theme:GetColor("Accent") or Theme:GetColor("PageBackground") }, 0.12)
				local label = entry.Pill:FindFirstChildOfClass("TextLabel")
				if label then
					U.Tween(label, {
						TextColor3 = active and Theme:GetColor("AccentText") or Theme:GetColor("Text"),
						TextTransparency = active and 0 or 0.5,
					}, 0.12)
				end
			end
		end
		U.Tween(page.Frame, { GroupTransparency = 0 }, 0.15)
	end

	------------------------------------------------------------------
	-- Window methods
	------------------------------------------------------------------

	Internal.WindowMethods = {}

	function Internal.WindowMethods:AddTab(name, options)
		options = options or {}
		local tab = {
			Window = self,
			Name = name or "Page",
			Options = options,
			Sections = {},
			Subtabs = {},
			Pages = {},
			HasSubtabs = false,
		}
		setmetatable(tab, { __index = Internal.TabMethods })

		local button = U.New("TextButton", {
			Size = UDim2.new(1, 0, 1, 0),
			BackgroundColor3 = Theme:GetColor("PageBackground"),
			BorderSizePixel = 2,
			Text = "",
			AutoButtonColor = false,
			LayoutOrder = #self.Tabs + 1,
			Parent = self.PageBar,
		})
		Theme:Bind(button, "BackgroundColor3", "PageBackground")
		Theme:Bind(button, "BorderColor3", "Border")
		U.New("UIGradient", {
			Rotation = 90,
			Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 255, 255)),
				ColorSequenceKeypoint.new(1, Color3.fromRGB(108, 108, 108)),
			}),
			Parent = button,
		})
		local label = U.New("TextLabel", {
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			Text = tostring(name),
			TextSize = 12,
			Font = Theme.Font,
			TextTransparency = 0.5,
			TextTruncate = Enum.TextTruncate.AtEnd,
			Parent = button,
		})
		Theme:Bind(label, "TextColor3", "Text")
		U.TextStroke(label)
		local hide = U.New("Frame", {
			Size = UDim2.new(1, 0, 0, 2),
			Position = UDim2.new(0, 0, 1, -2),
			BackgroundColor3 = Theme:GetColor("Accent"),
			BorderSizePixel = 0,
			Visible = false,
			Parent = button,
		})
		Theme:Bind(hide, "BackgroundColor3", "Accent")

		tab.Button = button
		tab.Stripe = hide
		tab.Label = label
		tab.Content = self.Content
		tab.Page = tab:CreatePage("Main")

		table.insert(self.Tabs, tab)
		table.insert(self.TabButtons, button)

		U.Connect(button.MouseButton1Click, function()
			self:SelectTab(tab)
		end)

		if not self.SelectedTab or (self.SettingsTab and self.SelectedTab == self.SettingsTab and tab ~= self.SettingsTab) then
			self:SelectTab(tab)
		end
		return tab
	end

	Internal.TabMethods.Section = function(self, data)
		data = data or {}
		return self:AddSection(data.Name or data.name, { Column = data.Side or data.side })
	end

	Internal.TabMethods.MultiSection = function(self, data)
		data = data or {}
		local names = data.Sections or data.sections or { "Section 1", "Section 2" }
		local sections = {}
		for _, name in ipairs(names) do
			table.insert(sections, self:AddSection(name, { Column = data.Side or data.side }))
		end
		return unpack(sections)
	end

	Internal.TabMethods.ScrollableSection = function(self, data)
		data = data or {}
		return self:AddSection(data.Name or data.name, {
			Column = data.Side or data.side,
			Height = data.Size or data.size or 150,
		})
	end

	Internal.TabMethods.SubPage = function(self, data)
		data = data or {}
		return self:AddSubTab(data.Name or data.name)
	end

	function Internal.WindowMethods:Page(data)
		data = data or {}
		return self:AddTab(data.Name or data.name, {
			Columns = data.Columns or data.columns,
			SubTabs = data.SubTabs or data.subtabs,
		})
	end

	function Internal.WindowMethods:SelectTab(tab)
		if type(tab) == "string" then
			for _, candidate in ipairs(self.Tabs) do
				if candidate.Name == tab then
					tab = candidate
					break
				end
			end
		end
		if not tab or not tab.Page then return end
		self.SelectedTab = tab
		for _, candidate in ipairs(self.Tabs) do
			local active = candidate == tab
			candidate.Page.Frame.Visible = active
			candidate.Stripe.Visible = active
			U.Tween(candidate.Label, {
				TextColor3 = active and Theme:GetColor("Accent") or Theme:GetColor("Text"),
				TextTransparency = active and 0 or 0.5,
			}, 0.12)
			U.Tween(candidate.Button, {
				BackgroundColor3 = active and Theme:GetColor("Inline") or Theme:GetColor("PageBackground"),
			}, 0.12)
		end
		local page = tab:GetCurrentPage()
		for _, candidate in ipairs(tab.Pages) do
			candidate.Frame.Visible = candidate == page
		end
		if page then
			page.Frame.GroupTransparency = 0.5
			U.Tween(page.Frame, { GroupTransparency = 0 }, 0.18)
		end
		self:ClosePopup()
		if Internal.RefreshKeybindList then Internal.RefreshKeybindList() end
	end

	function Internal.WindowMethods:GetTab(name)
		for _, tab in ipairs(self.Tabs) do
			if tab.Name == name then return tab end
		end
	end

	function Internal.WindowMethods:SetTitle(text)
		self.Title = tostring(text)
		self.TitleLabel.Text = self.Title
	end

	function Internal.WindowMethods:SetSubtitle(text)
		self.Subtitle = tostring(text)
		if self.SubtitleLabel then
			self.SubtitleLabel.Text = self.Subtitle
		end
	end

	function Internal.WindowMethods:Notify(options)
		return Internal.Notify(options)
	end

	function Internal.WindowMethods:Toggle(state)
		if state == nil then state = not self.Visible end
		self.Visible = state
		self.ScreenGui.Enabled = state
	end

	function Internal.WindowMethods:SetOpen(state)
		self:Toggle(state)
	end

	function Internal.WindowMethods:Show()
		self:Toggle(true)
	end

	function Internal.WindowMethods:Hide()
		self:Toggle(false)
	end

	function Internal.WindowMethods:Minimize(state)
		if state == nil then state = not self.Minimized end
		if self.Minimized == state then return end
		self.Minimized = state
		local size = self.Root.Size
		if state then
			self.SavedHeight = size.Y.Offset
			self.Inline.Visible = false
			U.Tween(self.Root, { Size = UDim2.fromOffset(size.X.Offset, 20) }, 0.18)
		else
			self.Inline.Visible = true
			U.Tween(self.Root, { Size = UDim2.fromOffset(size.X.Offset, self.SavedHeight or 600) }, 0.18)
		end
	end

	function Internal.WindowMethods:Collapse(state)
		if state == nil then state = not self.Collapsed end
		self.Collapsed = state
		self.Inline.Visible = not state
	end

	function Internal.WindowMethods:Fullscreen(state)
		if state == nil then state = not self.IsFullscreen end
		self.IsFullscreen = state
		if state then
			self.SavedSize = self.Root.Size
			self.SavedPosition = self.Root.Position
			local viewport = workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize or Vector2.new(1280, 720)
			U.Tween(self.Root, {
				Size = UDim2.fromOffset(viewport.X - 24, viewport.Y - 24),
				Position = UDim2.fromScale(0.5, 0.5),
			}, 0.18)
		else
			U.Tween(self.Root, {
				Size = self.SavedSize or UDim2.fromOffset(560, 600),
				Position = self.SavedPosition or UDim2.fromScale(0.5, 0.5),
			}, 0.18)
		end
	end

	function Internal.WindowMethods:SetSize(size)
		self.Root.Size = size
	end

	function Internal.WindowMethods:SetScale(scale)
		self.Scale.Scale = U.Clamp(scale, 0.4, 2)
	end

	function Internal.WindowMethods:SetResizable(enabled)
		self.Options.Resizable = enabled
		if self.ResizeHandle then
			self.ResizeHandle.Visible = enabled ~= false
		end
	end

	function Internal.WindowMethods:SetToggleKey(key)
		self.ToggleKey = U.KeyFromName(key) or key or Enum.KeyCode.Z
		if self.ToggleHint then
			self.ToggleHint.Text = "[" .. U.KeyName(self.ToggleKey) .. "]"
		end
	end

	function Internal.WindowMethods:SetMobile(enabled)
		self.Mobile = enabled
		local viewport = workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize or Vector2.new(1280, 720)
		if enabled then
			self:SetScale(U.Clamp(math.min(viewport.X / 620, viewport.Y / 660), 0.55, 0.95))
		else
			self:SetScale(1)
		end
	end

	function Internal.WindowMethods:Destroy()
		if self.ScreenGui then self.ScreenGui:Destroy() end
		if self.Blur then self.Blur:Destroy() end
		State.Windows[self] = nil
	end

	function Internal.WindowMethods:ClosePopup()
		if self.PopupFrame then
			self.PopupFrame:Destroy()
			self.PopupFrame = nil
		end
		if self.PopupCatcher then
			self.PopupCatcher:Destroy()
			self.PopupCatcher = nil
		end
		if Internal.PopupOwner == self then
			Internal.PopupOwner = nil
		end
	end

	function Internal.WindowMethods:FlashElement(element)
		if not element or not element.Frame then return end
		local tab = element.Tab or (element.Container and element.Container.Tab)
		if tab then
			self:SelectTab(tab)
			if element.Container and element.Container.Page and element.Container.Page ~= tab:GetCurrentPage() then
				for _, entry in ipairs(tab.Subtabs) do
					if entry.Page == element.Container.Page then
						tab:SelectPage(entry.Page, entry.Name)
						break
					end
				end
			end
		end
		task.defer(function()
			local frame = element.Frame
			if not frame or not frame.Parent then return end
			local scroll = frame.Parent
			while scroll do
				local ok, isScroll = pcall(function()
					return scroll:IsA("ScrollingFrame")
				end)
				if not ok then
					scroll = nil
					break
				end
				if isScroll then break end
				scroll = scroll.Parent
			end
			if scroll then
				local y = frame.AbsolutePosition.Y - scroll.AbsolutePosition.Y + scroll.CanvasPosition.Y - 60
				U.Tween(scroll, { CanvasPosition = Vector2.new(0, math.max(0, y)) }, 0.2)
			end
			local stroke = Instance.new("UIStroke")
			stroke.Thickness = 1
			stroke.Color = Theme:GetColor("Accent")
			stroke.Parent = frame
			task.delay(0.7, function()
				if stroke then stroke:Destroy() end
			end)
		end)
	end

	------------------------------------------------------------------
	-- Window creation (Thugsense layout)
	------------------------------------------------------------------

	function Internal.CreateWindow(options)
		options = options or {}
		local UIS = Services.UserInputService
		local win = {
			Options = options,
			Title = options.Title or options.Name or "BuffyUI",
			Subtitle = options.Subtitle or ("v" .. Internal.Version),
			ToggleKey = U.KeyFromName(options.ToggleKey) or Enum.KeyCode.Z,
			Tabs = {},
			TabButtons = {},
			Elements = {},
			Visible = true,
			Minimized = false,
			Collapsed = false,
			IsFullscreen = false,
			Mobile = false,
		}
		setmetatable(win, { __index = Internal.WindowMethods })

		win.ScreenGui = Internal.NewScreenGui(options.Name or "Window", 9999)
		win.Root = U.New("Frame", {
			Size = options.Size or UDim2.fromOffset(560, 600),
			Position = UDim2.fromScale(0.5, 0.5),
			AnchorPoint = Vector2.new(0.5, 0.5),
			BackgroundTransparency = 1,
			Parent = win.ScreenGui,
		})
		win.Scale = U.New("UIScale", { Scale = options.Scale or 1, Parent = win.Root })

		win.Main = U.New("Frame", {
			Size = UDim2.fromScale(1, 1),
			BackgroundColor3 = Theme:GetColor("Background"),
			BorderSizePixel = 2,
			ClipsDescendants = true,
			Parent = win.Root,
		})
		Theme:Bind(win.Main, "BackgroundColor3", "Background")
		U.Outline(win.Main)
		local accentStroke = U.New("UIStroke", {
			Thickness = 1,
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
			Color = Theme:GetColor("Accent"),
			Parent = win.Main,
		})
		Theme:Bind(accentStroke, "Color", "Accent")

		-- Title row ------------------------------------------------
		win.Topbar = U.New("Frame", {
			Size = UDim2.new(1, 0, 0, 19),
			BackgroundTransparency = 1,
			Active = true,
			Parent = win.Main,
		})
		win.TitleLabel = U.New("TextLabel", {
			Size = UDim2.new(1, -200, 1, 0),
			Position = UDim2.fromOffset(6, 0),
			BackgroundTransparency = 1,
			Text = tostring(win.Title),
			TextSize = 12,
			Font = Theme.Font,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextTruncate = Enum.TextTruncate.AtEnd,
			Parent = win.Topbar,
		})
		Theme:Bind(win.TitleLabel, "TextColor3", "Text")
		U.TextStroke(win.TitleLabel)

		win.SubtitleLabel = U.New("TextLabel", {
			Size = UDim2.new(0, 150, 1, 0),
			Position = UDim2.new(1, -198, 0, 0),
			BackgroundTransparency = 1,
			Text = tostring(win.Subtitle),
			TextSize = 10,
			Font = Theme.Font,
			TextXAlignment = Enum.TextXAlignment.Right,
			TextTransparency = 0.45,
			TextTruncate = Enum.TextTruncate.AtEnd,
			Parent = win.Topbar,
		})
		Theme:Bind(win.SubtitleLabel, "TextColor3", "TextMuted")

		local controls = U.New("Frame", {
			Size = UDim2.fromOffset(52, 14),
			Position = UDim2.new(1, -56, 0, 3),
			BackgroundTransparency = 1,
			Parent = win.Topbar,
		})
		U.New("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Right,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			Padding = UDim.new(0, 2),
			SortOrder = Enum.SortOrder.LayoutOrder,
			Parent = controls,
		})

		local function controlButton(text, order, callback, tooltip)
			local button = U.New("TextButton", {
				Size = UDim2.fromOffset(15, 13),
				BackgroundColor3 = Theme:GetColor("Element"),
				BorderSizePixel = 2,
				Text = text,
				TextSize = 10,
				Font = Theme.Font,
				AutoButtonColor = false,
				LayoutOrder = order,
				Parent = controls,
			})
			Theme:Bind(button, "BackgroundColor3", "Element")
			Theme:Bind(button, "BorderColor3", "Border")
			Theme:Bind(button, "TextColor3", "Text")
			U.Connect(button.MouseEnter, function()
				U.Tween(button, { BackgroundColor3 = Theme:GetColor("HoveredElement") }, 0.1)
			end)
			U.Connect(button.MouseLeave, function()
				U.Tween(button, { BackgroundColor3 = Theme:GetColor("Element") }, 0.1)
			end)
			U.Connect(button.MouseButton1Click, function()
				U.SafeCall(callback)
			end)
			Internal.AttachTooltip(button, tooltip)
			return button
		end

		controlButton("-", 1, function()
			win:Minimize()
		end, "Minimize")
		controlButton("O", 2, function()
			win:Fullscreen()
		end, "Fullscreen")
		controlButton("x", 3, function()
			win:Toggle(false)
		end, "Close")

		win.ToggleHint = U.New("TextLabel", {
			Size = UDim2.fromOffset(56, 12),
			Position = UDim2.new(1, -114, 0, 3),
			BackgroundTransparency = 1,
			Text = "[" .. U.KeyName(win.ToggleKey) .. "]",
			TextSize = 10,
			Font = Theme.Font,
			TextTransparency = 0.4,
			TextXAlignment = Enum.TextXAlignment.Right,
			Parent = win.Topbar,
		})
		Theme:Bind(win.ToggleHint, "TextColor3", "TextMuted")

		-- Inline panel ---------------------------------------------
		win.Inline = U.New("Frame", {
			Size = UDim2.new(1, -14, 1, -27),
			Position = UDim2.fromOffset(7, 20),
			BackgroundColor3 = Theme:GetColor("Inline"),
			BorderSizePixel = 2,
			Parent = win.Main,
		})
		Theme:Bind(win.Inline, "BackgroundColor3", "Inline")
		Theme:Bind(win.Inline, "BorderColor3", "Outline")
		U.New("UIStroke", {
			Thickness = 1,
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
			Color = Theme:GetColor("Border"),
			Parent = win.Inline,
		})

		win.PageBar = U.New("Frame", {
			Size = UDim2.new(1, -14, 0, 19),
			Position = UDim2.fromOffset(7, 7),
			BackgroundTransparency = 1,
			Parent = win.Inline,
		})
		U.New("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalFlex = Enum.UIFlexAlignment.Fill,
			SortOrder = Enum.SortOrder.LayoutOrder,
			Padding = UDim.new(0, 6),
			Parent = win.PageBar,
		})

		win.Content = U.New("Frame", {
			Size = UDim2.new(1, -14, 1, -33),
			Position = UDim2.fromOffset(7, 26),
			BackgroundColor3 = Theme:GetColor("Background"),
			BorderSizePixel = 2,
			Parent = win.Inline,
		})
		Theme:Bind(win.Content, "BackgroundColor3", "Background")
		Theme:Bind(win.Content, "BorderColor3", "Border")
		U.New("UIStroke", {
			Thickness = 1,
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
			Color = Theme:GetColor("Outline"),
			Parent = win.Content,
		})

		-- Search shortcut in the title bar --------------------------
		local searchButton = U.New("TextButton", {
			Size = UDim2.fromOffset(72, 12),
			Position = UDim2.new(1, -188, 0, 3),
			BackgroundTransparency = 1,
			Text = "search  ctrl+k",
			TextSize = 9,
			Font = Theme.Font,
			TextTransparency = 0.45,
			TextXAlignment = Enum.TextXAlignment.Right,
			AutoButtonColor = false,
			Parent = win.Topbar,
		})
		Theme:Bind(searchButton, "TextColor3", "TextMuted")
		U.Connect(searchButton.MouseButton1Click, function()
			if Internal.OpenPalette then Internal.OpenPalette(win) end
		end)

		-- Resize handle --------------------------------------------
		win.ResizeHandle = U.New("TextButton", {
			Size = UDim2.fromOffset(10, 10),
			Position = UDim2.new(1, -2, 1, -2),
			AnchorPoint = Vector2.new(1, 1),
			BackgroundTransparency = 1,
			Text = "",
			AutoButtonColor = false,
			Visible = options.Resizable ~= false,
			ZIndex = 10,
			Parent = win.Main,
		})
		for index = 1, 3 do
			local bar = U.New("Frame", {
				Size = UDim2.fromOffset(1, 7),
				Position = UDim2.fromOffset(8 - index * 3, 8 - index * 3),
				Rotation = -45,
				BackgroundColor3 = Theme:GetColor("Text"),
				BackgroundTransparency = 0.6,
				BorderSizePixel = 0,
				Parent = win.ResizeHandle,
			})
			Theme:Bind(bar, "BackgroundColor3", "Text")
		end

		if options.Blur then
			win.Blur = U.New("BlurEffect", { Size = 16, Enabled = true, Parent = Services.Lighting })
		end

		-- Drag / resize --------------------------------------------
		local dragging = false
		local dragStart = Vector2.new()
		local startPosition = UDim2.new()
		local startSize = UDim2.new()
		local resizing = false
		local resizeStart = Vector2.new()

		U.Connect(win.Topbar.InputBegan, function(input)
			if input.UserInputType == Enum.UserInputType.MouseButton1
				or input.UserInputType == Enum.UserInputType.Touch then
				dragging = true
				dragStart = UIS:GetMouseLocation()
				startPosition = win.Root.Position
			end
		end)
		U.Connect(win.ResizeHandle.InputBegan, function(input)
			if input.UserInputType == Enum.UserInputType.MouseButton1
				or input.UserInputType == Enum.UserInputType.Touch then
				resizing = true
				resizeStart = UIS:GetMouseLocation()
				startSize = win.Root.Size
			end
		end)
		U.Connect(UIS.InputEnded, function(input)
			if input.UserInputType == Enum.UserInputType.MouseButton1
				or input.UserInputType == Enum.UserInputType.Touch then
				dragging = false
				resizing = false
			end
		end)
		U.Connect(UIS.InputChanged, function(input)
			if input.UserInputType ~= Enum.UserInputType.MouseMovement
				and input.UserInputType ~= Enum.UserInputType.Touch then
				return
			end
			if dragging then
				local delta = UIS:GetMouseLocation() - dragStart
				local viewport = workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize or Vector2.new(1280, 720)
				local width = win.Root.AbsoluteSize.X
				win.Root.Position = UDim2.fromOffset(
					U.Clamp(startPosition.X.Offset + delta.X, -width + 60, viewport.X - 60),
					U.Clamp(startPosition.Y.Offset + delta.Y, 0, viewport.Y - 40)
				)
			elseif resizing then
				local delta = UIS:GetMouseLocation() - resizeStart
				win.Root.Size = UDim2.fromOffset(
					math.max(420, startSize.X.Offset + delta.X / win.Scale.Scale),
					math.max(260, startSize.Y.Offset + delta.Y / win.Scale.Scale)
				)
			end
		end)

		-- Keys -----------------------------------------------------
		U.Connect(UIS.InputBegan, function(input, gameProcessed)
			if input.UserInputType ~= Enum.UserInputType.Keyboard then return end
			if gameProcessed or UIS:GetFocusedTextBox() then return end
			if input.KeyCode == win.ToggleKey and not Internal.IsBlacklisted(input.KeyCode) then
				win:Toggle()
			elseif input.KeyCode == Enum.KeyCode.K
				and (UIS:IsKeyDown(Enum.KeyCode.LeftControl) or UIS:IsKeyDown(Enum.KeyCode.RightControl))
				and win.Visible then
				if Internal.OpenPalette then Internal.OpenPalette(win) end
			end
		end)

		-- Responsive -----------------------------------------------
		local camera = workspace.CurrentCamera
		if camera then
			U.Connect(camera:GetPropertyChangedSignal("ViewportSize"), function()
				local viewport = camera.ViewportSize
				local size = win.Root.Size
				if size.X.Offset > viewport.X * 0.95 then
					win.Root.Size = UDim2.fromOffset(viewport.X * 0.95, size.Y.Offset)
				end
			end)
		end

		if options.Mobile == nil then
			options.Mobile = UIS.TouchEnabled and not UIS.KeyboardEnabled
		end
		if options.Mobile then
			win:SetMobile(true)
		end

		table.insert(State.Windows, win)
		State.Windows[win] = true

		if Internal.AttachWindowSettings then
			Internal.AttachWindowSettings(win)
		end
		return win
	end
end
--[[ BuffyUI / elements: element base + dependency system and every control ]]
do
	local U = Internal.Util
	local Theme = Internal.Theme
	local Services = Internal.Services
	local State = Internal.State
	local Elements = {}
	Internal.Elements = Elements

	------------------------------------------------------------------
	-- Keybind blacklist
	------------------------------------------------------------------

	Internal.KeybindBlacklist = {}

	function Internal.IsBlacklisted(key)
		if key == nil then return false end
		local name = typeof(key) == "EnumItem" and key.Name or tostring(key)
		return Internal.KeybindBlacklist[name] == true
	end

	function Internal.SetKeybindBlacklist(list)
		Internal.KeybindBlacklist = {}
		for _, key in ipairs(list or {}) do
			local name = typeof(key) == "EnumItem" and key.Name or tostring(key)
			Internal.KeybindBlacklist[name] = true
		end
	end

	------------------------------------------------------------------
	-- Shared helpers
	------------------------------------------------------------------

	function Internal.DragArea(object, callback)
		object.Active = true
		local dragging = false
		local function report(position)
			callback(position.X - object.AbsolutePosition.X, position.Y - object.AbsolutePosition.Y)
		end
		U.Connect(object.InputBegan, function(input)
			if input.UserInputType == Enum.UserInputType.MouseButton1
				or input.UserInputType == Enum.UserInputType.Touch then
				dragging = true
				report(input.Position)
			end
		end)
		U.Connect(Services.UserInputService.InputChanged, function(input)
			if not dragging then return end
			if input.UserInputType == Enum.UserInputType.MouseMovement
				or input.UserInputType == Enum.UserInputType.Touch then
				report(input.Position)
			end
		end)
		U.Connect(Services.UserInputService.InputEnded, function(input)
			if input.UserInputType == Enum.UserInputType.MouseButton1
				or input.UserInputType == Enum.UserInputType.Touch then
				dragging = false
			end
		end)
	end

	function Internal.CreateRow(el, height)
		local row = U.New("TextButton", {
			Size = UDim2.new(1, 0, 0, height or 34),
			BackgroundColor3 = Theme:GetColor("SurfaceHigh"),
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			Text = "",
			AutoButtonColor = false,
			Parent = el.Container.Frame,
		})
		U.Corner(row, 6)
		local underlay = U.New("Frame", {
			Size = UDim2.fromScale(1, 1),
			BackgroundColor3 = Theme:GetColor("SurfaceHigh"),
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			Parent = row,
		})
		U.Corner(underlay, 6)
		local content = U.New("Frame", {
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			Parent = row,
		})
		U.Padding(content, 8)
		U.Connect(row.MouseEnter, function()
			U.Tween(underlay, { BackgroundTransparency = 0.55 }, 0.12)
		end)
		U.Connect(row.MouseLeave, function()
			U.Tween(underlay, { BackgroundTransparency = 1 }, 0.12)
		end)
		el.Frame = row
		el.Row = row
		el.Underlay = underlay
		el.Content = content
		return row, content
	end

	function Internal.RowLabel(content, text, rightOffset)
		local label = U.New("TextLabel", {
			Size = UDim2.new(1, -(rightOffset or 80), 1, 0),
			BackgroundTransparency = 1,
			Text = tostring(text),
			TextSize = 12,
			Font = Theme.Font,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextTruncate = Enum.TextTruncate.AtEnd,
			Parent = content,
		})
		Theme:Bind(label, "TextColor3", "Text")
		return label
	end

	function Internal.SmallButton(parent, text, width, callback, accent)
		local button = U.New("TextButton", {
			Size = UDim2.fromOffset(width or 70, 24),
			BackgroundColor3 = Theme:GetColor(accent and "Accent" or "SurfaceAlt"),
			BorderSizePixel = 0,
			Text = "",
			AutoButtonColor = false,
			Parent = parent,
		})
		Theme:Bind(button, "BackgroundColor3", accent and "Accent" or "SurfaceAlt")
		U.Corner(button, 6)
		local label = U.New("TextLabel", {
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			Text = tostring(text),
			TextSize = 11,
			Font = Theme.FontBold,
			Parent = button,
		})
		Theme:Bind(label, "TextColor3", accent and "AccentText" or "Text")
		U.Connect(button.MouseButton1Click, function()
			U.Ripple(button)
			U.SafeCall(callback)
		end)
		U.Connect(button.MouseEnter, function()
			U.Tween(button, { BackgroundTransparency = 0.15 }, 0.1)
		end)
		U.Connect(button.MouseLeave, function()
			U.Tween(button, { BackgroundTransparency = 0 }, 0.1)
		end)
		return button
	end

	function Internal.CreatePopup(win, anchor, width, height)
		win:ClosePopup()
		Internal.PopupOwner = win
		local catcher = U.New("TextButton", {
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			Text = "",
			AutoButtonColor = false,
			ZIndex = 1000,
			Parent = win.ScreenGui,
		})
		local swallow = U.New("TextButton", {
			Size = UDim2.fromOffset(width, height),
			BackgroundColor3 = Theme:GetColor("SurfaceHigh"),
			BorderSizePixel = 0,
			Text = "",
			AutoButtonColor = false,
			ZIndex = 1001,
			Parent = catcher,
		})
		Theme:Bind(swallow, "BackgroundColor3", "SurfaceHigh")
		U.Corner(swallow, 8)
		U.Stroke(swallow, "Outline", 1)
		local panel = U.New("Frame", {
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			Parent = swallow,
		})
		U.Padding(panel, 5)
		U.List(panel, 3)
		local scale = U.New("UIScale", { Scale = 0.95, Parent = swallow })

		local viewport = workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize or Vector2.new(1280, 720)
		local anchorPos = anchor.AbsolutePosition
		local anchorSize = anchor.AbsoluteSize
		local x = anchorPos.X
		local y = anchorPos.Y + anchorSize.Y + 4
		if y + height + 8 > viewport.Y then
			y = math.max(6, anchorPos.Y - height - 4)
		end
		if x + width + 8 > viewport.X then
			x = math.max(6, viewport.X - width - 8)
		end
		swallow.Position = UDim2.fromOffset(x, y)

		win.PopupCatcher = catcher
		win.PopupFrame = swallow
		U.Tween(scale, { Scale = 1 }, 0.14, Enum.EasingStyle.Back)
		local function close()
			win:ClosePopup()
		end
		U.Connect(catcher.MouseButton1Click, close)
		return panel, close
	end

	------------------------------------------------------------------
	-- Element base
	------------------------------------------------------------------

	Internal.ElementMethods = {}

	function Internal.ElementMethods:Get()
		return self.Value
	end

	function Internal.ElementMethods:Fire(...)
		local options = self.Options
		if options.Condition then
			local ok, allowed = U.SafeCall(options.Condition, ...)
			if not ok or allowed == false then return end
		end
		if options.Callback then
			U.SafeCall(options.Callback, ...)
		end
		for _, callback in ipairs(self.Callbacks) do
			U.SafeCall(callback, ...)
		end
	end

	function Internal.ElementMethods:Set(value, silent)
		self.Value = value
		if self.Flag then
			State.Flags[self.Flag] = value
		end
		if self.Refresh then
			U.SafeCall(self.Refresh, self)
		end
		if not silent then
			self:Fire(value)
		end
		Internal.RefreshDependencies()
		return self
	end

	function Internal.ElementMethods:OnChanged(callback)
		table.insert(self.Callbacks, callback)
		return self
	end

	function Internal.ElementMethods:Reset()
		if self.Default ~= nil then
			self:Set(U.DeepCopy(self.Default))
		end
		return self
	end

	function Internal.ElementMethods:SetVisible(visible)
		self.Hidden = not visible
		self:UpdateState()
		return self
	end

	function Internal.ElementMethods:SetDisabled(disabled)
		self.Disabled = disabled
		self:UpdateState()
		return self
	end

	function Internal.ElementMethods:UpdateState()
		if not self.Frame then return end
		local options = self.Options
		local visible = not self.Hidden
		if visible and options.DependsOn then
			local value = State.Flags[options.DependsOn]
			local expected = options.DependsOnValue
			if expected == nil then expected = true end
			if type(expected) == "function" then
				local ok, result = U.SafeCall(expected, value, self)
				visible = ok and result ~= false
			else
				visible = value == expected
			end
		end
		if visible and type(options.VisibleIf) == "function" then
			local ok, result = U.SafeCall(options.VisibleIf, self)
			if ok and result == false then
				visible = false
			end
		end
		self.Frame.Visible = visible

		local disabled = self.Disabled
		if not disabled and options.DisableOn then
			local value = State.Flags[options.DisableOn]
			local expected = options.DisableOnValue
			if expected == nil then expected = true end
			disabled = value == expected
		end
		if not disabled and type(options.DisableIf) == "function" then
			local ok, result = U.SafeCall(options.DisableIf, self)
			disabled = ok and result ~= false
		end
		self.EffectiveDisabled = disabled
		if disabled then
			if not self.Blocker then
				self.Blocker = U.New("TextButton", {
					Size = UDim2.fromScale(1, 1),
					BackgroundColor3 = Color3.new(0, 0, 0),
					BackgroundTransparency = 0.65,
					BorderSizePixel = 0,
					Text = "",
					AutoButtonColor = false,
					ZIndex = 50,
					Parent = self.Frame,
				})
				U.Corner(self.Blocker, 6)
			end
		elseif self.Blocker then
			self.Blocker:Destroy()
			self.Blocker = nil
		end
	end

	function Internal.ElementMethods:Destroy()
		if self.DestroyExtra then
			U.SafeCall(self.DestroyExtra, self)
		end
		if self.Frame then self.Frame:Destroy() end
		if self.Preview and self.Preview.Destroy then
			self.Preview:Destroy()
		end
		for index, element in ipairs(State.Elements) do
			if element == self then
				table.remove(State.Elements, index)
				break
			end
		end
		if self.Flag and State.ElementsByFlag[self.Flag] == self then
			State.ElementsByFlag[self.Flag] = nil
		end
	end

	function Internal.ElementMethods:AttachMenu()
		if not self.Frame then return end
		Internal.AttachContextMenu(self.Frame, function()
			local items = {}
			if self.Default ~= nil then
				table.insert(items, {
					Text = "Reset to default",
					Callback = function()
						self:Reset()
					end,
				})
			end
			table.insert(items, {
				Text = "Copy setting",
				Callback = function()
					U.CopyText(tostring(self.Flag or self.Name) .. " = " .. tostring(self.Value))
					Internal.Toast("Copied " .. tostring(self.Flag or self.Name))
				end,
			})
			if self.Flag then
				table.insert(items, {
					Text = "Copy flag",
					Callback = function()
						U.CopyText(tostring(self.Flag))
						Internal.Toast("Copied flag")
					end,
				})
			end
			if self.Options.Menu then
				table.insert(items, { Separator = true })
				for _, item in ipairs(self.Options.Menu) do
					table.insert(items, item)
				end
			end
			return items
		end)
	end

	function Internal.RefreshDependencies()
		for _, element in ipairs(State.Elements) do
			U.SafeCall(element.UpdateState, element)
		end
	end

	function Internal.SearchElements(query)
		query = tostring(query or ""):lower()
		local results = {}
		for _, element in ipairs(State.Elements) do
			if element.Kind ~= "label" and element.Kind ~= "paragraph" and element.Kind ~= "divider" then
				local haystack = (tostring(element.Name) .. " " .. tostring(element.Flag or "") .. " " .. tostring(element.Path or "")):lower()
				if query == "" or haystack:find(query, 1, true) then
					table.insert(results, element)
				end
			end
		end
		return results
	end

	function Internal.CreateElement(container, kind, opts)
		opts = opts or {}
		local el = setmetatable({
			Kind = kind,
			Container = container,
			Window = container.Window,
			Options = opts,
			Name = opts.Name or opts.Title or kind,
			Flag = opts.Flag or opts.Name or opts.Title,
			Path = container.Path or "",
			Extras = {},
			Callbacks = {},
			Hidden = false,
			Disabled = opts.Disabled == true,
			Default = opts.Default,
			Value = opts.Default,
		}, { __index = Internal.ElementMethods })

		if kind == "esppreview" then el.Flag = opts.Flag end
		local builder = Elements[kind]
		if not builder then
			warn("[BuffyUI] unknown element kind: " .. tostring(kind))
			return el
		end
		builder(el)
		if el.Flag and el.Value ~= nil then
			State.Flags[el.Flag] = el.Value
		end
		table.insert(State.Elements, el)
		if el.Flag then
			if State.ElementsByFlag[el.Flag] and State.ElementsByFlag[el.Flag] ~= el then
				warn("[BuffyUI] duplicate flag: " .. tostring(el.Flag))
			end
			State.ElementsByFlag[el.Flag] = el
		end
		if el.Frame then
			el.Tab = el.Container.Tab
			el.Page = el.Container.Page
			Internal.AttachTooltip(el.Frame, opts.Tooltip)
			el:AttachMenu()
			el:UpdateState()
		end
		Internal.RefreshDependencies()
		return el
	end

	------------------------------------------------------------------
	-- Button
	------------------------------------------------------------------

	Elements.button = function(el)
		local opts = el.Options
		local row, content = Internal.CreateRow(el, 30)
		local label = Internal.RowLabel(content, opts.Name or "Button", 24)
		local arrow = U.Chevron(content, 9)
		arrow.Position = UDim2.new(1, -10, 0.5, -5)
		arrow.Rotation = -90
		U.Ripple(row)

		U.Connect(row.MouseButton1Click, function()
			if el.EffectiveDisabled then return end
			U.Tween(el.Underlay, { BackgroundColor3 = Theme:GetColor("Accent"), BackgroundTransparency = 0.5 }, 0.08)
			task.delay(0.14, function()
				if el.Underlay then
					U.Tween(el.Underlay, { BackgroundColor3 = Theme:GetColor("SurfaceHigh"), BackgroundTransparency = 0.55 }, 0.2)
				end
			end)
			el:Fire()
		end)

		function el:SetText(text)
			label.Text = tostring(text)
		end
	end

	------------------------------------------------------------------
	-- Toggle
	------------------------------------------------------------------

	Elements.toggle = function(el)
		local opts = el.Options
		el.Value = opts.Default == true
		el.Default = el.Value
		local row = Internal.CreateRow(el, 22)

		local switch = U.New("Frame", {
			Size = UDim2.fromOffset(10, 10),
			Position = UDim2.new(0, 0, 0.5, -5),
			BackgroundColor3 = Theme:GetColor("Element"),
			BorderSizePixel = 2,
			Parent = el.Content,
		})
		U.Outline(switch)

		local label = U.New("TextLabel", {
			Size = UDim2.new(1, -17, 1, 0),
			Position = UDim2.fromOffset(17, 0),
			BackgroundTransparency = 1,
			Text = opts.Name or "Toggle",
			TextSize = 12,
			Font = Theme.Font,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextTransparency = 0.45,
			TextTruncate = Enum.TextTruncate.AtEnd,
			Parent = el.Content,
		})
		Theme:Bind(label, "TextColor3", "Text")
		U.TextStroke(label)

		local function refresh()
			local on = el.Value == true
			U.Tween(switch, {
				BackgroundColor3 = on and Theme:GetColor("Accent") or Theme:GetColor("Element"),
			}, 0.12)
			U.Tween(label, { TextTransparency = on and 0 or 0.45 }, 0.12)
		end
		el.Refresh = refresh
		refresh()

		U.Connect(row.MouseEnter, function()
			if el.Value then return end
			U.Tween(switch, { BackgroundColor3 = Theme:GetColor("HoveredElement") }, 0.1)
		end)
		U.Connect(row.MouseLeave, function()
			refresh()
		end)

		U.Connect(row.MouseButton1Click, function()
			if el.EffectiveDisabled then return end
			el:Set(not el.Value)
		end)
	end

	------------------------------------------------------------------
	-- Checkbox
	------------------------------------------------------------------

	Elements.checkbox = function(el)
		local opts = el.Options
		el.Value = opts.Default == true
		el.Default = el.Value
		local row, content = Internal.CreateRow(el, 32)
		Internal.RowLabel(content, opts.Name or "Checkbox", 32)

		local box = U.New("Frame", {
			Size = UDim2.fromOffset(16, 16),
			Position = UDim2.new(1, -16, 0.5, -8),
			BackgroundColor3 = Theme:GetColor("SurfaceHigh"),
			BackgroundTransparency = 0,
			BorderSizePixel = 0,
			Parent = content,
		})
		U.Corner(box, 4)
		U.Stroke(box, "Outline", 1)
		local marks = U.New("Frame", {
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			Visible = false,
			Parent = box,
		})
		for _, rotation in ipairs({ 45, -45 }) do
			local bar = U.New("Frame", {
				Size = UDim2.fromOffset(rotation > 0 and 4 or 7, 1.5),
				Position = UDim2.fromOffset(rotation > 0 and 3 or 6, rotation > 0 and 8 or 7),
				Rotation = rotation,
				BackgroundColor3 = Color3.fromRGB(255, 255, 255),
				BorderSizePixel = 0,
				Parent = marks,
			})
			Theme:Bind(bar, "BackgroundColor3", "AccentText")
		end

		local function refresh()
			local on = el.Value == true
			marks.Visible = on
			U.Tween(box, {
				BackgroundColor3 = on and Theme:GetColor("Accent") or Theme:GetColor("SurfaceHigh"),
				BackgroundTransparency = 0,
			}, 0.14)
		end
		el.Refresh = refresh
		refresh()

		U.Connect(row.MouseButton1Click, function()
			if el.EffectiveDisabled then return end
			el:Set(not el.Value)
		end)
	end

	------------------------------------------------------------------
	-- Slider
	------------------------------------------------------------------

	Elements.slider = function(el)
		local opts = el.Options
		local min = tonumber(opts.Min or opts.MinValue) or 0
		local max = tonumber(opts.Max or opts.MaxValue) or 100
		local step = tonumber(opts.Step) or 1
		local suffix = opts.Suffix or ""
		if max <= min then max = min + 1 end
		el.Min = min
		el.Max = max
		el.Step = step
		local decimals = opts.Decimals
		if decimals == nil then
			if step < 1 then
				decimals = 2
			else
				decimals = 0
			end
		end
		el.Decimals = decimals

		local row, content = Internal.CreateRow(el, 33)
		local label = Internal.RowLabel(content, opts.Name or "Slider", 0)
		label.Size = UDim2.new(1, 0, 0, 13)
		label.Position = UDim2.fromOffset(0, 0)

		local track = U.New("TextButton", {
			Size = UDim2.new(1, 0, 0, 13),
			Position = UDim2.new(0, 0, 1, -1),
			AnchorPoint = Vector2.new(0, 1),
			BackgroundColor3 = Theme:GetColor("Element"),
			BorderSizePixel = 2,
			Text = "",
			AutoButtonColor = false,
			Parent = content,
		})
		U.Outline(track)
		local fill = U.New("Frame", {
			Size = UDim2.new(0, 0, 1, 0),
			BackgroundColor3 = Theme:GetColor("Accent"),
			BorderSizePixel = 0,
			Parent = track,
		})
		Theme:Bind(fill, "BackgroundColor3", "Accent")
		U.New("UIGradient", {
			Rotation = 90,
			Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 255, 255)),
				ColorSequenceKeypoint.new(1, Color3.fromRGB(100, 100, 100)),
			}),
			Parent = fill,
		})
		local valueLabel = U.New("TextLabel", {
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			Text = "0",
			TextSize = 11,
			Font = Theme.Font,
			Parent = track,
		})
		Theme:Bind(valueLabel, "TextColor3", "Text")
		U.TextStroke(valueLabel)

		local knob = nil

		local function snap(value)
			value = U.Clamp(value, min, max)
			if step > 0 then
				value = min + math.floor((value - min) / step + 0.5) * step
			end
			return U.Clamp(U.Round(value, decimals), min, max)
		end

		local function refresh()
			local value = tonumber(el.Value) or min
			local fraction = (value - min) / (max - min)
			fraction = U.Clamp(fraction, 0, 1)
			U.Tween(fill, { Size = UDim2.new(fraction, 0, 1, 0) }, 0.08)
			valueLabel.Text = U.FormatNumber(value, decimals) .. suffix
		end
		el.Refresh = refresh

		function el:Set(value, silent)
			local normalized = snap(tonumber(value) or self.Min)
			return Internal.ElementMethods.Set(self, normalized, silent)
		end

		el.Value = snap(tonumber(opts.Default) or min)
		el.Default = el.Value
		refresh()

		Internal.DragArea(track, function(x)
			if el.EffectiveDisabled then return end
			local width = track.AbsoluteSize.X
			if width <= 0 then return end
			local value = min + U.Clamp(x / width, 0, 1) * (max - min)
			el:Set(value)
		end)

		function el:SetMin(value)
			self.Min = tonumber(value) or self.Min
			self:Set(self.Value)
		end

		function el:SetMax(value)
			self.Max = tonumber(value) or self.Max
			self:Set(self.Value)
		end
	end

	------------------------------------------------------------------
	-- Dropdown / multi dropdown
	------------------------------------------------------------------

	local function updateDropdownText(el)
		local display = "None"
		if el.Options.Multi then
			local names = {}
			for _, option in ipairs(el.OptionsData) do
				for _, selected in ipairs(el.Value or {}) do
					if selected == option.Value then
						table.insert(names, option.Name)
					end
				end
			end
			if #names == 0 then
				display = "None"
			elseif #names <= 2 then
				display = table.concat(names, ", ")
			else
				display = names[1] .. ", " .. names[2] .. " (+" .. tostring(#names - 2) .. ")"
			end
		else
			local option = U.FindOption(el.OptionsData, el.Value)
			display = option and option.Name or tostring(el.Value or "None")
		end
		if el.ValueLabel then
			el.ValueLabel.Text = U.Truncate(display, 24)
		end
	end

	local function buildDropdownRow(parent, el, option, onSelect, isSelected)
		local row = U.New("TextButton", {
			Size = UDim2.new(1, 0, 0, 26),
			BackgroundColor3 = Theme:GetColor("SurfaceAlt"),
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			Text = "",
			AutoButtonColor = false,
			Parent = parent,
		})
		U.Corner(row, 5)
		U.Padding(row, 6, 7, 0)
		if el.Options.Multi then
			local box = U.New("Frame", {
				Size = UDim2.fromOffset(13, 13),
				Position = UDim2.new(0, 0, 0.5, -6.5),
				BackgroundColor3 = isSelected and Theme:GetColor("Accent") or Theme:GetColor("SurfaceHigh"),
				BorderSizePixel = 0,
				Parent = row,
			})
			U.Corner(box, 3)
			U.Stroke(box, "Outline", 1)
			if isSelected then
				local inner = U.New("Frame", {
					Size = UDim2.fromOffset(5, 5),
					Position = UDim2.fromScale(0.5, 0.5),
					AnchorPoint = Vector2.new(0.5, 0.5),
					BackgroundColor3 = Theme:GetColor("AccentText"),
					BorderSizePixel = 0,
					Parent = box,
				})
				U.Corner(inner, 2)
			end
		end
		local label = U.New("TextLabel", {
			Size = UDim2.new(1, -20, 1, 0),
			Position = UDim2.fromOffset(el.Options.Multi and 20 or 2, 0),
			BackgroundTransparency = 1,
			Text = tostring(option.Name),
			TextSize = 11,
			Font = Theme.Font,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextTruncate = Enum.TextTruncate.AtEnd,
			Parent = row,
		})
		Theme:Bind(label, "TextColor3", isSelected and "Accent" or "Text")
		U.Hover(row, "SurfaceAlt", "SurfaceHigh")
		U.Connect(row.MouseButton1Click, function()
			U.SafeCall(onSelect, option)
		end)
		return row
	end

	local function openDropdown(el)
		local win = el.Window
		if not win then return end
		local rowWidth = math.max(180, el.Row.AbsoluteSize.X - 8)
		local hasSearch = el.Options.Searchable ~= false and #el.OptionsData > 5
		local footer = el.Options.Multi and 28 or 0
		local visibleRows = math.min(#el.OptionsData, 7)
		local height = 10 + (hasSearch and 30 or 0) + math.max(26, visibleRows * 26) + footer
		local panel, close = Internal.CreatePopup(win, el.Frame, rowWidth, height)

		local function select(option)
			if el.Options.Multi then
				local values = el.Value or {}
				local found = false
				for index, value in ipairs(values) do
					if value == option.Value then
						table.remove(values, index)
						found = true
						break
					end
				end
				if not found then
					table.insert(values, option.Value)
				end
				el:Set(values)
				updateDropdownText(el)
				if el.ShowOptions then el:ShowOptions() end
			else
				el:Set(option.Value)
				updateDropdownText(el)
				close()
			end
		end

		local rows = {}
		local function render()
			rows = {}
			for _, child in ipairs(panel:GetChildren()) do
				if child:IsA("ScrollingFrame") or child:IsA("TextBox") or child:IsA("Frame") then
					child:Destroy()
				end
			end
			if hasSearch then
				local search = U.New("TextBox", {
					Size = UDim2.new(1, 0, 0, 26),
					BackgroundColor3 = Theme:GetColor("SurfaceAlt"),
					BorderSizePixel = 0,
					PlaceholderText = "Search...",
					PlaceholderColor3 = Theme:GetColor("TextMuted"),
					Text = el.SearchText or "",
					TextSize = 11,
					Font = Theme.Font,
					TextXAlignment = Enum.TextXAlignment.Left,
					ClearTextOnFocus = false,
					Parent = panel,
				})
				Theme:Bind(search, "TextColor3", "Text")
				U.Corner(search, 5)
				U.Padding(search, 8, 6, 0)
				search.Focused:Connect(function()
					el.SearchText = search.Text
				end)
				search:GetPropertyChangedSignal("Text"):Connect(function()
					el.SearchText = search.Text
					local query = search.Text:lower()
					for _, entry in ipairs(rows) do
						entry.Row.Visible = query == "" or entry.Name:lower():find(query, 1, true) ~= nil
					end
				end)
			end

			local list = U.New("ScrollingFrame", {
				Size = UDim2.new(1, 0, 1, -(hasSearch and 29 or 0) - footer - 4),
				Position = UDim2.fromOffset(0, hasSearch and 29 or 0),
				BackgroundTransparency = 1,
				BorderSizePixel = 0,
				ScrollBarThickness = 2,
				CanvasSize = UDim2.new(0, 0, 0, 0),
				AutomaticCanvasSize = Enum.AutomaticSize.Y,
				ScrollingDirection = Enum.ScrollingDirection.Y,
				Parent = panel,
			})
			U.List(list, 2)

			local query = (el.SearchText or ""):lower()
			for _, option in ipairs(el.OptionsData) do
				if query == "" or tostring(option.Name):lower():find(query, 1, true) then
					local selected
					if el.Options.Multi then
						selected = false
						for _, value in ipairs(el.Value or {}) do
							if value == option.Value then selected = true break end
						end
					else
						selected = el.Value == option.Value
					end
					local optionRow = buildDropdownRow(list, el, option, select, selected)
					table.insert(rows, { Row = optionRow, Name = tostring(option.Name) })
				end
			end

			if footer > 0 then
				local actions = U.New("Frame", {
					Size = UDim2.new(1, 0, 0, 24),
					Position = UDim2.new(0, 0, 1, -24),
					BackgroundTransparency = 1,
					Parent = panel,
				})
				U.List(actions, 4, true)
				Internal.SmallButton(actions, "All", 48, function()
					local all = {}
					for _, option in ipairs(el.OptionsData) do
						table.insert(all, option.Value)
					end
					el:Set(all)
					render()
					updateDropdownText(el)
				end)
				Internal.SmallButton(actions, "Clear", 52, function()
					el:Set({})
					render()
					updateDropdownText(el)
				end)
				local done = Internal.SmallButton(actions, "Done", 50, function()
					close()
					if el.ShowOptions then el:ShowOptions() end
				end, true)
				done.Position = UDim2.new(1, -50, 0, 0)
			end
		end

		render()
		el.ClosePopup = close
		el.ShowOptions = render
	end

	Elements.dropdown = function(el)
		local opts = el.Options
		el.OptionsData = U.NormalizeOptions(opts.Options or opts.Items or {})
		el.Value = opts.Default
		if el.Value == nil and el.OptionsData[1] then
			el.Value = el.OptionsData[1].Value
		end
		el.Default = el.Value
		local row, content = Internal.CreateRow(el, 34)
		Internal.RowLabel(content, opts.Name or "Dropdown", 130)
		el.ValueLabel = U.New("TextLabel", {
			Size = UDim2.new(0, 104, 1, 0),
			Position = UDim2.new(1, -118, 0, 0),
			BackgroundTransparency = 1,
			Text = "None",
			TextSize = 11,
			Font = Theme.Font,
			TextXAlignment = Enum.TextXAlignment.Right,
			TextTruncate = Enum.TextTruncate.AtEnd,
			Parent = content,
		})
		Theme:Bind(el.ValueLabel, "TextColor3", "TextMuted")
		local chevron = U.Chevron(content, 9)
		chevron.Position = UDim2.new(1, -10, 0.5, -5)
		chevron:SetOpen(false)

		el.Refresh = function(self)
			updateDropdownText(self)
		end
		updateDropdownText(el)

		U.Connect(row.MouseButton1Click, function()
			if el.EffectiveDisabled then return end
			el.SearchText = ""
			openDropdown(el)
		end)

		function el:SetOptions(options)
			self.OptionsData = U.NormalizeOptions(options)
			if self.Options.Multi then
				self.Value = self.Value or {}
			elseif U.FindOption(self.OptionsData, self.Value) == nil then
				self.Value = self.OptionsData[1] and self.OptionsData[1].Value
			end
			updateDropdownText(self)
		end

		function el:Set(value, silent)
			if self.Options.Multi then
				if type(value) ~= "table" then value = {} end
			end
			return Internal.ElementMethods.Set(self, value, silent)
		end
	end

	Elements.multidropdown = function(el)
		el.Options.Multi = true
		el.Options.Searchable = el.Options.Searchable ~= false
		el.Value = type(el.Options.Default) == "table" and U.DeepCopy(el.Options.Default) or {}
		Elements.dropdown(el)
		el.Default = U.DeepCopy(el.Value)
	end

	------------------------------------------------------------------
	-- Colour picker
	------------------------------------------------------------------

	Elements.colorpicker = function(el)
		local opts = el.Options
		el.Value = typeof(opts.Default) == "Color3" and opts.Default or Color3.fromRGB(124, 92, 255)
		el.Default = el.Value
		el.Extras.Alpha = tonumber(opts.DefaultAlpha) or 1

		local row, content = Internal.CreateRow(el, 34)
		Internal.RowLabel(content, opts.Name or "Color", 96)
		local swatch = U.New("Frame", {
			Size = UDim2.fromOffset(18, 18),
			Position = UDim2.new(1, -96, 0.5, -9),
			BackgroundColor3 = el.Value,
			BorderSizePixel = 0,
			Parent = content,
		})
		U.Corner(swatch, 5)
		U.Stroke(swatch, "Outline", 1)
		local hexLabel = U.New("TextLabel", {
			Size = UDim2.new(0, 62, 1, 0),
			Position = UDim2.new(1, -70, 0, 0),
			BackgroundTransparency = 1,
			Text = U.FormatHex(el.Value),
			TextSize = 10,
			Font = Theme.Font,
			TextXAlignment = Enum.TextXAlignment.Right,
			Parent = content,
		})
		Theme:Bind(hexLabel, "TextColor3", "TextMuted")

		el.Refresh = function(self)
			swatch.BackgroundColor3 = self.Value
			hexLabel.Text = U.FormatHex(self.Value)
		end

		local function open()
			local panel, close = Internal.CreatePopup(el.Window, el.Frame, 218, 262)
			local state = {
				h = 0,
				s = 0,
				v = 0,
				alpha = el.Extras.Alpha or 1,
			}
			state.h, state.s, state.v = Color3.toHSV(el.Value)

			local square = U.New("Frame", {
				Size = UDim2.new(1, 0, 0, 112),
				BackgroundColor3 = Color3.fromHSV(state.h, 1, 1),
				BorderSizePixel = 0,
				Parent = panel,
			})
			U.Corner(square, 5)
			local white = U.New("Frame", {
				Size = UDim2.fromScale(1, 1),
				BackgroundColor3 = Color3.new(1, 1, 1),
				BorderSizePixel = 0,
				Parent = square,
			})
			U.Corner(white, 5)
			local whiteGradient = U.New("UIGradient", {
				Transparency = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 0),
					NumberSequenceKeypoint.new(1, 1),
				}),
				Parent = white,
			})
			local black = U.New("Frame", {
				Size = UDim2.fromScale(1, 1),
				BackgroundColor3 = Color3.new(0, 0, 0),
				BorderSizePixel = 0,
				Parent = square,
			})
			U.Corner(black, 5)
			U.New("UIGradient", {
				Rotation = 90,
				Transparency = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 1),
					NumberSequenceKeypoint.new(1, 0),
				}),
				Parent = black,
			})
			local marker = U.New("Frame", {
				Size = UDim2.fromOffset(10, 10),
				AnchorPoint = Vector2.new(0.5, 0.5),
				BackgroundTransparency = 1,
				ZIndex = 3,
				Parent = square,
			})
			U.Corner(marker, 9)
			U.Stroke(marker, "Text", 1.5)

			local hueBar = U.New("Frame", {
				Size = UDim2.new(1, 0, 0, 10),
				Position = UDim2.fromOffset(0, 120),
				BackgroundColor3 = Color3.new(1, 0, 0),
				BorderSizePixel = 0,
				Parent = panel,
			})
			U.Corner(hueBar, 5)
			U.New("UIGradient", {
				Color = ColorSequence.new({
					ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 0, 0)),
					ColorSequenceKeypoint.new(0.17, Color3.fromRGB(255, 255, 0)),
					ColorSequenceKeypoint.new(0.33, Color3.fromRGB(0, 255, 0)),
					ColorSequenceKeypoint.new(0.5, Color3.fromRGB(0, 255, 255)),
					ColorSequenceKeypoint.new(0.67, Color3.fromRGB(0, 0, 255)),
					ColorSequenceKeypoint.new(0.83, Color3.fromRGB(255, 0, 255)),
					ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 0, 0)),
				}),
				Parent = hueBar,
			})
			local hueKnob = U.New("Frame", {
				Size = UDim2.fromOffset(8, 14),
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.new(state.h, 0, 0.5, 0),
				BackgroundColor3 = Color3.new(1, 1, 1),
				BorderSizePixel = 0,
				ZIndex = 3,
				Parent = hueBar,
			})
			U.Corner(hueKnob, 4)
			U.Stroke(hueKnob, "Outline", 1)

			local alphaBar = U.New("Frame", {
				Size = UDim2.new(1, 0, 0, 10),
				Position = UDim2.fromOffset(0, 138),
				BackgroundColor3 = el.Value,
				BorderSizePixel = 0,
				Parent = panel,
			})
			U.Corner(alphaBar, 5)
			U.New("UIGradient", {
				Transparency = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 0),
					NumberSequenceKeypoint.new(1, 1),
				}),
				Parent = alphaBar,
			})
			local alphaKnob = U.New("Frame", {
				Size = UDim2.fromOffset(8, 14),
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.new(state.alpha, 0, 0.5, 0),
				BackgroundColor3 = Color3.new(1, 1, 1),
				BorderSizePixel = 0,
				ZIndex = 3,
				Parent = alphaBar,
			})
			U.Corner(alphaKnob, 4)
			U.Stroke(alphaKnob, "Outline", 1)

			local hexBox = U.New("TextBox", {
				Size = UDim2.new(0.5, -4, 0, 26),
				Position = UDim2.fromOffset(0, 156),
				BackgroundColor3 = Theme:GetColor("SurfaceAlt"),
				BorderSizePixel = 0,
				Text = U.FormatHex(el.Value),
				PlaceholderText = "#RRGGBB",
				TextSize = 11,
				Font = Theme.Font,
				ClearTextOnFocus = false,
				Parent = panel,
			})
			Theme:Bind(hexBox, "TextColor3", "Text")
			U.Corner(hexBox, 5)

			local copy = Internal.SmallButton(panel, "Copy hex", 88, function()
				U.CopyText(U.FormatHex(el.Value))
				Internal.Toast("Copied " .. U.FormatHex(el.Value))
			end)
			copy.Size = UDim2.new(0.5, -4, 0, 26)
			copy.Position = UDim2.new(0.5, 4, 0, 156)

			local rgbLabel = U.New("TextLabel", {
				Size = UDim2.new(1, 0, 0, 14),
				Position = UDim2.fromOffset(0, 188),
				BackgroundTransparency = 1,
				Text = "",
				TextSize = 10,
				Font = Theme.Font,
				TextXAlignment = Enum.TextXAlignment.Left,
				Parent = panel,
			})
			Theme:Bind(rgbLabel, "TextColor3", "TextMuted")

			local function render(fromTextBox)
				local color = Color3.fromHSV(state.h, state.s, state.v)
				el.Value = color
				el.Extras.Alpha = state.alpha
				square.BackgroundColor3 = Color3.fromHSV(state.h, 1, 1)
				marker.Position = UDim2.new(state.s, 0, 1 - state.v, 0)
				hueKnob.Position = UDim2.new(state.h, 0, 0.5, 0)
				alphaKnob.Position = UDim2.new(state.alpha, 0, 0.5, 0)
				alphaBar.BackgroundColor3 = color
				swatch.BackgroundColor3 = color
				hexLabel.Text = U.FormatHex(color)
				rgbLabel.Text = string.format(
					"R %d   G %d   B %d   A %d%%",
					math.floor(color.R * 255 + 0.5),
					math.floor(color.G * 255 + 0.5),
					math.floor(color.B * 255 + 0.5),
					math.floor(state.alpha * 100 + 0.5)
				)
				if not fromTextBox then
					hexBox.Text = U.FormatHex(color)
				end
				if el.Flag then State.Flags[el.Flag] = color end
				Internal.RefreshDependencies()
				el:Fire(color, state.alpha)
			end

			Internal.DragArea(square, function(x, y)
				state.s = U.Clamp(x / square.AbsoluteSize.X, 0, 1)
				state.v = 1 - U.Clamp(y / square.AbsoluteSize.Y, 0, 1)
				render()
			end)
			Internal.DragArea(hueBar, function(x)
				state.h = U.Clamp(x / hueBar.AbsoluteSize.X, 0, 1)
				render()
			end)
			Internal.DragArea(alphaBar, function(x)
				state.alpha = U.Clamp(x / alphaBar.AbsoluteSize.X, 0, 1)
				render()
			end)
			U.Connect(hexBox.FocusLost, function()
				local text = hexBox.Text
				if text:sub(1, 1) ~= "#" then text = "#" .. text end
				if #text == 7 and text:match("^#%x%x%x%x%x%x$") then
					local color = U.FromHex(text)
					state.h, state.s, state.v = Color3.toHSV(color)
					render()
				else
					hexBox.Text = U.FormatHex(el.Value)
				end
			end)
			render()
		end

		U.Connect(row.MouseButton1Click, function()
			if el.EffectiveDisabled then return end
			open()
		end)

		function el:SetAlpha(alpha)
			self.Extras.Alpha = U.Clamp(tonumber(alpha) or 1, 0, 1)
			self:Refresh()
			return self
		end
	end

	------------------------------------------------------------------
	-- Keybind
	------------------------------------------------------------------

	Elements.keybind = function(el)
		local opts = el.Options
		el.Mode = opts.Mode or "Toggle"
		el.Key = U.KeyFromName(opts.Default or opts.Key)
		el.Value = false
		el.Default = el.Key

		local row, content = Internal.CreateRow(el, 34)
		Internal.RowLabel(content, opts.Name or "Keybind", 96)
		local keyButton = U.New("TextButton", {
			Size = UDim2.fromOffset(78, 22),
			Position = UDim2.new(1, -78, 0.5, -11),
			BackgroundColor3 = Theme:GetColor("SurfaceHigh"),
			BorderSizePixel = 0,
			Text = "",
			AutoButtonColor = false,
			Parent = content,
		})
		U.Corner(keyButton, 6)
		local keyLabel = U.New("TextLabel", {
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			Text = "None",
			TextSize = 10,
			Font = Theme.FontBold,
			TextTruncate = Enum.TextTruncate.AtEnd,
			Parent = keyButton,
		})
		Theme:Bind(keyLabel, "TextColor3", "TextMuted")

		local function refresh()
			keyLabel.Text = el.Key and U.KeyName(el.Key) or "None"
			keyLabel.TextColor3 = el.Key and Theme:GetColor("Text") or Theme:GetColor("TextMuted")
		end
		el.Refresh = refresh
		refresh()

		U.Connect(keyButton.MouseButton1Click, function()
			if el.EffectiveDisabled then return end
			Internal.ListeningKeybind = el
			keyLabel.Text = "..."
			keyLabel.TextColor3 = Theme:GetColor("Accent")
			local connection
			connection = Services.UserInputService.InputBegan:Connect(function(input)
				if input.UserInputType ~= Enum.UserInputType.Keyboard
					and not U.InputIsMouse(input) then
					return
				end
				if input.UserInputType == Enum.UserInputType.MouseButton2 then
					return
				end
				local name = U.GetInputName(input)
				local key
				if input.UserInputType == Enum.UserInputType.Keyboard then
					key = input.KeyCode
				else
					key = input.UserInputType
				end
				if key == Enum.KeyCode.Escape or key == Enum.KeyCode.Backspace then
					el.Key = nil
					if el.Flag then State.Flags[el.Flag] = nil end
				elseif not Internal.IsBlacklisted(key) then
					el.Key = key
					if el.Flag then State.Flags[el.Flag] = U.KeyName(key) end
				end
				Internal.ListeningKeybind = nil
				refresh()
				if connection then connection:Disconnect() end
				if el.Options.ChangedCallback then
					U.SafeCall(el.Options.ChangedCallback, el.Key)
				end
				if Internal.RefreshKeybindList then
					Internal.RefreshKeybindList()
				end
			end)
		end)

		function el:Set(value, silent)
			-- booleans change the held/toggled state, anything else rebinds the key
			if type(value) == "boolean" then
				self.Value = value
				refresh()
				if not silent then self:Fire(value, self.Key) end
				Internal.RefreshDependencies()
				return self
			end
			self.Key = U.KeyFromName(value)
			if self.Flag then
				State.Flags[self.Flag] = self.Key and U.KeyName(self.Key) or nil
			end
			refresh()
			if not silent then self:Fire(self.Value, self.Key) end
			Internal.RefreshDependencies()
			if Internal.RefreshKeybindList then Internal.RefreshKeybindList() end
			return self
		end

		function el:SetMode(mode)
			self.Mode = mode
		end

		function el:Clear()
			self.Key = nil
			self.Value = false
			if self.Flag then State.Flags[self.Flag] = nil end
			refresh()
			if Internal.RefreshKeybindList then Internal.RefreshKeybindList() end
		end

		U.Connect(Services.UserInputService.InputBegan, function(input)
			if Internal.ListeningKeybind then return end
			if el.EffectiveDisabled or not el.Key then return end
			if Services.UserInputService:GetFocusedTextBox() then return end
			local matches = (input.UserInputType == Enum.UserInputType.Keyboard and input.KeyCode == el.Key)
				or (U.InputIsMouse(input) and input.UserInputType == el.Key)
			if not matches then return end
			if el.Mode == "Press" then
				el:Fire(el.Key, input)
			elseif el.Mode == "Hold" then
				el:Set(true)
			elseif el.Mode == "Toggle" then
				el:Set(not el.Value)
			end
		end)

		U.Connect(Services.UserInputService.InputEnded, function(input)
			if el.EffectiveDisabled or el.Mode ~= "Hold" or not el.Key then return end
			local matches = (input.UserInputType == Enum.UserInputType.Keyboard and input.KeyCode == el.Key)
				or (U.InputIsMouse(input) and input.UserInputType == el.Key)
			if matches then
				el:Set(false)
			end
		end)
	end

	------------------------------------------------------------------
	-- Textbox / number input
	------------------------------------------------------------------

	Elements.textbox = function(el)
		local opts = el.Options
		el.Value = opts.Default ~= nil and tostring(opts.Default) or ""
		el.Default = el.Value
		local row, content = Internal.CreateRow(el, 34)
		Internal.RowLabel(content, opts.Name or "Text", 160)
		local box = U.New("TextBox", {
			Size = UDim2.fromOffset(146, 24),
			Position = UDim2.new(1, -146, 0.5, -12),
			BackgroundColor3 = Theme:GetColor("SurfaceAlt"),
			BorderSizePixel = 0,
			Text = el.Value,
			PlaceholderText = opts.Placeholder or "Enter text...",
			PlaceholderColor3 = Theme:GetColor("TextMuted"),
			TextSize = 11,
			Font = Theme.Font,
			TextXAlignment = Enum.TextXAlignment.Left,
			ClearTextOnFocus = false,
			Parent = content,
		})
		Theme:Bind(box, "TextColor3", "Text")
		U.Corner(box, 6)
		U.Padding(box, 8, 7, 0)

		el.Refresh = function(self)
			if box.Text ~= tostring(self.Value) then
				box.Text = tostring(self.Value)
			end
		end

		local function commit()
			el:Set(box.Text)
		end
		U.Connect(box.FocusLost, commit)
		U.Connect(box:GetPropertyChangedSignal("Text"), function()
			if box.Text == "" then return end
		end)
	end

	Elements.numberinput = function(el)
		local opts = el.Options
		local min = tonumber(opts.Min) or 0
		local max = tonumber(opts.Max) or 100
		local step = tonumber(opts.Step) or 1
		el.Value = tonumber(opts.Default) or min
		el.Default = el.Value
		local row, content = Internal.CreateRow(el, 34)
		Internal.RowLabel(content, opts.Name or "Number", 130)

		local function snap(value)
			value = U.Clamp(tonumber(value) or min, min, max)
			if step > 0 then
				value = min + math.floor((value - min) / step + 0.5) * step
			end
			return U.Round(value, opts.Decimals or 0)
		end

		local minus = U.New("TextButton", {
			Size = UDim2.fromOffset(22, 22),
			Position = UDim2.new(1, -118, 0.5, -11),
			BackgroundColor3 = Theme:GetColor("SurfaceAlt"),
			BorderSizePixel = 0,
			Text = "-",
			TextSize = 14,
			Font = Theme.FontBold,
			Parent = content,
		})
		Theme:Bind(minus, "TextColor3", "Text")
		U.Corner(minus, 5)
		local box = U.New("TextBox", {
			Size = UDim2.fromOffset(56, 22),
			Position = UDim2.new(1, -94, 0.5, -11),
			BackgroundColor3 = Theme:GetColor("SurfaceAlt"),
			BorderSizePixel = 0,
			Text = tostring(el.Value),
			TextSize = 11,
			Font = Theme.Font,
			ClearTextOnFocus = false,
			Parent = content,
		})
		Theme:Bind(box, "TextColor3", "Text")
		U.Corner(box, 5)
		local plus = U.New("TextButton", {
			Size = UDim2.fromOffset(22, 22),
			Position = UDim2.new(1, -34, 0.5, -11),
			BackgroundColor3 = Theme:GetColor("SurfaceAlt"),
			BorderSizePixel = 0,
			Text = "+",
			TextSize = 14,
			Font = Theme.FontBold,
			Parent = content,
		})
		Theme:Bind(plus, "TextColor3", "Text")
		U.Corner(plus, 5)

		el.Refresh = function(self)
			box.Text = tostring(self.Value)
		end

		function el:Set(value, silent)
			return Internal.ElementMethods.Set(self, snap(value), silent)
		end

		U.Connect(minus.MouseButton1Click, function()
			if el.EffectiveDisabled then return end
			el:Set(el.Value - step)
		end)
		U.Connect(plus.MouseButton1Click, function()
			if el.EffectiveDisabled then return end
			el:Set(el.Value + step)
		end)
		U.Connect(box.FocusLost, function()
			el:Set(box.Text)
		end)
	end

	------------------------------------------------------------------
	-- Label / paragraph / divider
	------------------------------------------------------------------

	Elements.label = function(el)
		local opts = el.Options
		el.Value = opts.Text or opts.Name or ""
		el.Default = el.Value
		local label = U.New("TextLabel", {
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1,
			Text = tostring(el.Value),
			TextSize = opts.TextSize or 12,
			Font = opts.Bold and Theme.FontBold or Theme.Font,
			TextWrapped = true,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextYAlignment = Enum.TextYAlignment.Top,
			Parent = el.Container.Frame,
		})
		Theme:Bind(label, "TextColor3", opts.ColorKey or "TextMuted")
		U.Padding(label, 0, 6, 2)
		el.Frame = label
		function el:SetText(text)
			label.Text = tostring(text)
			self.Value = label.Text
		end
		function el:Set(value, silent)
			label.Text = tostring(value)
			self.Value = label.Text
			if not silent then self:Fire(self.Value) end
		end
		function el:UpdateState() end
	end

	Elements.paragraph = function(el)
		local opts = el.Options
		el.Value = opts.Text or ""
		el.Default = el.Value
		local holder = U.New("Frame", {
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1,
			Parent = el.Container.Frame,
		})
		U.List(holder, 2)
		U.Padding(holder, 0, 6, 2)
		if opts.Title then
			local title = U.New("TextLabel", {
				Size = UDim2.new(1, 0, 0, 16),
				BackgroundTransparency = 1,
				Text = tostring(opts.Title),
				TextSize = 12,
				Font = Theme.FontBold,
				TextXAlignment = Enum.TextXAlignment.Left,
				Parent = holder,
			})
			Theme:Bind(title, "TextColor3", "Text")
		end
		local body = U.New("TextLabel", {
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1,
			Text = tostring(opts.Text or ""),
			TextSize = 11,
			Font = Theme.Font,
			TextWrapped = true,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextYAlignment = Enum.TextYAlignment.Top,
			Parent = holder,
		})
		Theme:Bind(body, "TextColor3", "TextMuted")
		el.Frame = holder
		function el:SetText(text)
			body.Text = tostring(text)
			self.Value = body.Text
		end
		function el:Set(value, silent)
			body.Text = tostring(value)
			self.Value = body.Text
			if not silent then self:Fire(self.Value) end
		end
		function el:UpdateState() end
	end

	Elements.divider = function(el)
		local holder = U.New("Frame", {
			Size = UDim2.new(1, 0, 0, 9),
			BackgroundTransparency = 1,
			Parent = el.Container.Frame,
		})
		U.New("Frame", {
			Size = UDim2.new(1, -12, 0, 1),
			Position = UDim2.fromOffset(6, 4),
			BackgroundColor3 = Theme:GetColor("Outline"),
			BackgroundTransparency = 0.3,
			BorderSizePixel = 0,
			Parent = holder,
		})
		el.Frame = holder
		function el:UpdateState() end
	end

	------------------------------------------------------------------
	-- Image
	------------------------------------------------------------------

	Elements.image = function(el)
		local opts = el.Options
		el.Value = opts.Image or ""
		el.Default = el.Value
		local holder = U.New("Frame", {
			Size = UDim2.new(1, 0, 0, opts.Height or 120),
			BackgroundColor3 = Theme:GetColor("SurfaceAlt"),
			BorderSizePixel = 0,
			Parent = el.Container.Frame,
		})
		Theme:Bind(holder, "BackgroundColor3", "SurfaceAlt")
		U.Corner(holder, 8)
		local image = U.New("ImageLabel", {
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			Image = el.Value,
			ScaleType = opts.ScaleType or Enum.ScaleType.Crop,
			Parent = holder,
		})
		U.Corner(image, 8)
		el.Frame = holder
		function el:SetImage(id)
			self.Value = tostring(id)
			image.Image = self.Value
		end
		function el:Set(value, silent)
			self:SetImage(value)
			if not silent then self:Fire(self.Value) end
		end
	end

	------------------------------------------------------------------
	-- Viewport
	------------------------------------------------------------------

	Elements.viewport = function(el)
		local opts = el.Options
		local height = opts.Height or 150
		local holder = U.New("Frame", {
			Size = UDim2.new(1, 0, 0, height),
			BackgroundColor3 = Theme:GetColor("SurfaceAlt"),
			BorderSizePixel = 0,
			Parent = el.Container.Frame,
		})
		Theme:Bind(holder, "BackgroundColor3", "SurfaceAlt")
		U.Corner(holder, 8)
		local viewport = U.New("ViewportFrame", {
			Size = UDim2.fromScale(1, 1),
			BackgroundColor3 = Theme:GetColor("Surface"),
			BackgroundTransparency = 1,
			Ambient = Color3.fromRGB(180, 180, 190),
			LightColor = Color3.fromRGB(255, 255, 255),
			Parent = holder,
		})
		U.Corner(viewport, 8)
		local camera = Instance.new("Camera")
		camera.FieldOfView = 40
		viewport.CurrentCamera = camera
		camera.Parent = viewport

		local model
		local function setModel(source)
			if model then model:Destroy() end
			if source then
				model = source:Clone()
			else
				model = Instance.new("Model")
				local part = Instance.new("Part")
				part.Shape = Enum.PartType.Block
				part.Size = Vector3.new(2, 2, 2)
				part.Color = Theme:GetColor("Accent")
				part.Material = Enum.Material.SmoothPlastic
				part.Anchored = true
				part.Parent = model
			end
			model.Parent = viewport
			if model:IsA("Model") then
				local _, size = model:GetBoundingBox()
				el.ViewportDistance = math.max(size.X, size.Y, size.Z) * 2.4 + 2
			end
		end
		setModel(opts.Model)
		el.Viewport = viewport
		el.Frame = holder
		function el:SetModel(source)
			setModel(source)
		end
		el.Angle = 0
		local connection = Services.RunService.RenderStepped:Connect(function(dt)
			if not holder.Parent then return end
			el.Angle = el.Angle + dt * 0.6
			local distance = el.ViewportDistance or 8
			local position = Vector3.new(math.sin(el.Angle) * distance, distance * 0.45, math.cos(el.Angle) * distance)
			camera.CFrame = CFrame.lookAt(position, Vector3.new(0, 0, 0))
		end)
		table.insert(State.Connections, connection)
		function el:DestroyExtra()
			connection:Disconnect()
		end
	end

	------------------------------------------------------------------
	-- Progress bar
	------------------------------------------------------------------

	Elements.progressbar = function(el)
		local opts = el.Options
		el.Value = tonumber(opts.Default) or 0
		el.Default = el.Value
		local row, content = Internal.CreateRow(el, 42)
		local label = U.New("TextLabel", {
			Size = UDim2.new(1, -50, 0, 16),
			Position = UDim2.fromOffset(0, 4),
			BackgroundTransparency = 1,
			Text = tostring(opts.Name or "Progress"),
			TextSize = 12,
			Font = Theme.Font,
			TextXAlignment = Enum.TextXAlignment.Left,
			Parent = content,
		})
		Theme:Bind(label, "TextColor3", "Text")
		local valueLabel = U.New("TextLabel", {
			Size = UDim2.fromOffset(48, 16),
			Position = UDim2.new(1, -48, 0, 4),
			BackgroundTransparency = 1,
			Text = "0%",
			TextSize = 11,
			Font = Theme.FontBold,
			TextXAlignment = Enum.TextXAlignment.Right,
			Parent = content,
		})
		Theme:Bind(valueLabel, "TextColor3", "TextMuted")
		local track = U.New("Frame", {
			Size = UDim2.new(1, 0, 0, 6),
			Position = UDim2.new(0, 0, 1, -16),
			BackgroundColor3 = Theme:GetColor("SurfaceHigh"),
			BorderSizePixel = 0,
			Parent = content,
		})
		U.Corner(track, 3)
		local fill = U.New("Frame", {
			Size = UDim2.new(0, 0, 1, 0),
			BackgroundColor3 = Theme:GetColor("Accent"),
			BorderSizePixel = 0,
			Parent = track,
		})
		U.Corner(fill, 3)
		Theme:Bind(fill, "BackgroundColor3", "Accent")

		el.Refresh = function(self)
			local fraction = U.Clamp(tonumber(self.Value) or 0, 0, 1)
			U.Tween(fill, { Size = UDim2.new(fraction, 0, 1, 0) }, 0.15)
			valueLabel.Text = string.format("%d%%", math.floor(fraction * 100 + 0.5))
		end
		el.Refresh(el)

		function el:SetProgress(fraction, silent)
			fraction = U.Clamp(tonumber(fraction) or 0, 0, 1)
			if not silent then self:Set(fraction) else
				self.Value = fraction
				if self.Flag then State.Flags[self.Flag] = fraction end
				el.Refresh(self)
			end
		end
	end

	------------------------------------------------------------------
	-- Search box
	------------------------------------------------------------------

	Elements.searchbox = function(el)
		local opts = el.Options
		el.Value = ""
		el.Default = ""
		local row, content = Internal.CreateRow(el, 34)
		local box = U.New("TextBox", {
			Size = UDim2.new(1, 0, 0, 26),
			Position = UDim2.new(0, 0, 0.5, -13),
			BackgroundColor3 = Theme:GetColor("SurfaceAlt"),
			BorderSizePixel = 0,
			Text = "",
			PlaceholderText = opts.Placeholder or "Search...",
			PlaceholderColor3 = Theme:GetColor("TextMuted"),
			TextSize = 11,
			Font = Theme.Font,
			TextXAlignment = Enum.TextXAlignment.Left,
			ClearTextOnFocus = false,
			Parent = content,
		})
		Theme:Bind(box, "TextColor3", "Text")
		U.Corner(box, 6)
		U.Padding(box, 26, 9, 0)
		local icon = U.New("Frame", {
			Size = UDim2.fromOffset(9, 9),
			Position = UDim2.fromOffset(8, 8),
			BackgroundTransparency = 1,
			Parent = content,
		})
		U.Corner(icon, 9)
		U.Stroke(icon, "TextMuted", 1.2)
		local handle = U.New("Frame", {
			Size = UDim2.fromOffset(5, 1.2),
			Position = UDim2.fromOffset(7, 8),
			Rotation = 45,
			BackgroundColor3 = Theme:GetColor("TextMuted"),
			BorderSizePixel = 0,
			Parent = content,
		})
		Theme:Bind(handle, "BackgroundColor3", "TextMuted")
		el.Frame = row
		el.Box = box
		U.Connect(box:GetPropertyChangedSignal("Text"), function()
			el.Value = box.Text
			el:Fire(box.Text)
		end)
		function el:Set(value, silent)
			box.Text = tostring(value)
			self.Value = box.Text
			if not silent then self:Fire(self.Value) end
		end
		local rowHover = content
		rowHover.BackgroundTransparency = 1
	end

	------------------------------------------------------------------
	-- ESP preview element
	------------------------------------------------------------------

	Elements.esppreview = function(el)
		local opts = el.Options
		local holder = U.New("Frame", {
			Size = UDim2.new(1, 0, 0, opts.Height or 190),
			BackgroundColor3 = Theme:GetColor("SurfaceAlt"),
			BorderSizePixel = 0,
			ClipsDescendants = true,
			Parent = el.Container.Frame,
		})
		Theme:Bind(holder, "BackgroundColor3", "SurfaceAlt")
		U.Corner(holder, 8)
		el.Frame = holder
		local settings = opts.Settings or {}
		settings.Color = settings.Color or Theme:GetColor("Accent")
		el.Settings = settings
		el.Preview = Internal.CreateESPPreview(holder, settings)
		function el:Update(next)
			for key, value in pairs(next) do
				self.Settings[key] = value
			end
			self.Preview:Update(self.Settings)
		end
		function el:DestroyExtra()
			if self.Preview then self.Preview:Destroy() end
		end
		function el:UpdateState() end
	end
end
--[[ BuffyUI / settings: config manager, built-in settings tab, keybind manager,
     command palette, element search, notification history ]]
do
	local U = Internal.Util
	local Theme = Internal.Theme
	local Services = Internal.Services
	local State = Internal.State

	Internal.ConfigFolder = "BuffyUI/configs"
	Internal.AutoLoadFile = "BuffyUI/autoload.txt"
	Internal.ConfigMemory = {}
	Internal.Configs = {
		AutoSave = false,
		AutoSaveInterval = 60,
	}

	------------------------------------------------------------------
	-- Config helpers
	------------------------------------------------------------------

	local function sanitize(name)
		name = tostring(name or ""):gsub("[^%w%_%- ]", "")
		name = name:gsub("^%s+", ""):gsub("%s+$", "")
		if name == "" then name = "default" end
		return name
	end

	local function configPath(name)
		return Internal.ConfigFolder .. "/" .. sanitize(name) .. ".json"
	end

	local function fontName(font)
		for name, value in pairs(U.Fonts) do
			if value == font then return name end
		end
		return "Gotham"
	end

	function Internal.CollectConfig()
		local flags = {}
		for flag, value in pairs(State.Flags) do
			if type(flag) == "string" then
				local encoded = U.EncodeValue(value)
				if encoded ~= nil then
					flags[flag] = encoded
				end
			end
		end
		local extras = {}
		for _, element in ipairs(State.Elements) do
			if element.Flag and element.Extras and next(element.Extras) ~= nil then
				extras[element.Flag] = U.EncodeValue(element.Extras)
			end
		end
		local colors = {}
		for _, key in ipairs({ "Background", "Surface", "SurfaceAlt", "SurfaceHigh", "Outline", "Text", "TextMuted", "Accent", "Danger" }) do
			colors[key] = U.EncodeValue(Theme.Colors[key])
		end
		local win = State.Windows[1]
		return {
			version = Internal.Version,
			flags = flags,
			extras = extras,
			theme = {
				preset = Theme.Preset,
				font = fontName(Theme.Font),
				radius = Theme.CornerRadius.Offset,
				transparency = Theme.Transparency,
				colors = colors,
			},
			window = {
				scale = win and win.Scale.Scale or 1,
				toggleKey = win and U.KeyName(win.ToggleKey) or "RightShift",
			},
		}
	end

	function Internal.ApplyConfig(config, options)
		if type(config) ~= "table" then return false, "invalid config" end
		options = options or {}
		local flags = config.flags or {}
		for flag, value in pairs(flags) do
			local decoded = U.DecodeValue(value)
			local element = State.ElementsByFlag[flag]
			if element then
				  element:Set(decoded)
			else
				State.Flags[flag] = decoded
			end
		end
		if config.extras then
			for flag, values in pairs(config.extras) do
				local element = State.ElementsByFlag[flag]
				if element then
					element.Extras = U.DecodeValue(values)
					if element.Refresh then U.SafeCall(element.Refresh, element) end
				end
			end
		end
		local theme = config.theme
		if theme then
			if theme.preset then Theme:SetPreset(theme.preset) end
			if theme.font then Theme:SetFont(theme.font) end
			if theme.radius ~= nil then Theme:SetCornerRadius(theme.radius) end
			if theme.transparency ~= nil then Theme:SetTransparency(theme.transparency) end
			if theme.colors then
				for key, value in pairs(theme.colors) do
					local decoded = U.DecodeValue(value)
					if typeof(decoded) == "Color3" then
						Theme.Colors[key] = decoded
					end
				end
				local accent = Theme:GetColor("Accent")
				Theme.AccentText = U.Luminance(accent) < 0.55 and Color3.new(1, 1, 1) or Color3.new(0.05, 0.05, 0.08)
				Theme:Apply()
			end
			if State.ElementsByFlag["__Theme"] then State.ElementsByFlag["__Theme"]:Set(theme.preset, true) end
			if State.ElementsByFlag["__Accent"] then State.ElementsByFlag["__Accent"]:Set(Theme:GetColor("Accent"), true) end
			if State.ElementsByFlag["__Font"] then State.ElementsByFlag["__Font"]:Set(fontName(Theme.Font), true) end
		end
		local window = config.window
		local win = State.Windows[1]
		if win and window then
			if window.scale then win:SetScale(window.scale) end
			if window.toggleKey then win:SetToggleKey(window.toggleKey) end
		end
		Internal.RefreshDependencies()
		if Internal.RefreshKeybindList then Internal.RefreshKeybindList() end
		return true
	end

	function Internal.SaveConfig(name)
		name = sanitize(name)
		local config = Internal.CollectConfig()
		local ok, json = U.JSONEncode(config)
		if not ok then return false, json end
		if U.HasFileSystem() then
			local written, err = U.WriteFile(configPath(name), json)
			if not written then return false, err end
		else
			Internal.ConfigMemory[name] = json
		end
		Internal.Notify({
			Title = "Config saved",
			Text = name,
			Type = "success",
			Duration = 2.5,
		})
		return true, name
	end

	local function readConfigData(name)
		name = sanitize(name)
		if U.HasFileSystem() then
			local ok, data = U.ReadFile(configPath(name))
			if ok then return true, data end
		end
		if Internal.ConfigMemory[name] then
			return true, Internal.ConfigMemory[name]
		end
		return false, "config not found"
	end

	function Internal.LoadConfig(name)
		name = sanitize(name)
		local ok, data = readConfigData(name)
		if not ok then
			Internal.Notify({ Title = "Config load failed", Text = tostring(data), Type = "error" })
			return false
		end
		local decoded, config = U.JSONDecode(data)
		if not decoded then
			Internal.Notify({ Title = "Config corrupt", Text = name, Type = "error" })
			return false
		end
		local applied, err = Internal.ApplyConfig(config)
		if applied then
			Internal.Notify({ Title = "Config loaded", Text = name, Type = "success", Duration = 2.5 })
		else
			Internal.Notify({ Title = "Config error", Text = tostring(err), Type = "error" })
		end
		return applied
	end

	function Internal.DeleteConfig(name)
		name = sanitize(name)
		local deleted = false
		if U.HasFileSystem() and type(isfile) == "function" then
			local exists = false
			pcall(function()
				exists = isfile(configPath(name))
			end)
			if exists then
				U.DeleteFile(configPath(name))
				deleted = true
			end
		end
		if Internal.ConfigMemory[name] then
			Internal.ConfigMemory[name] = nil
			deleted = true
		end
		Internal.Notify({
			Title = deleted and "Config deleted" or "Config not found",
			Text = name,
			Type = deleted and "info" or "warning",
		})
		return deleted
	end

	function Internal.ListConfigs()
		local names = {}
		local seen = {}
		for _, path in ipairs(U.ListFiles(Internal.ConfigFolder)) do
			local name = tostring(path):match("([^/\\]+)%.json$")
			if name and not seen[name] then
				seen[name] = true
				table.insert(names, name)
			end
		end
		for name in pairs(Internal.ConfigMemory) do
			if not seen[name] then
				seen[name] = true
				table.insert(names, name)
			end
		end
		table.sort(names)
		return names
	end

	function Internal.ExportConfig(name)
		local config
		if name and name ~= "" and readConfigData(name) then
			local _, data = readConfigData(name)
			local ok, decoded = U.JSONDecode(data)
			if ok then config = decoded else config = Internal.CollectConfig() end
		else
			config = Internal.CollectConfig()
		end
		local ok, json = U.JSONEncode(config)
		if not ok then return nil end
		return json
	end

	function Internal.ImportConfig(json, name)
		local ok, config = U.JSONDecode(json)
		if not ok then
			Internal.Notify({ Title = "Import failed", Text = "Invalid JSON", Type = "error" })
			return false
		end
		local applied = Internal.ApplyConfig(config)
		if applied and name then
			Internal.SaveConfig(name)
		end
		return applied
	end

	function Internal.ResetConfig()
		for _, element in ipairs(State.Elements) do
			if element.Default ~= nil then
				element:Set(U.DeepCopy(element.Default), true)
			end
		end
		Internal.RefreshDependencies()
		Internal.Notify({ Title = "Config reset", Text = "All elements restored to defaults", Type = "info" })
	end

	function Internal.SetAutoload(name)
		Internal.AutoLoadName = name
		if U.HasFileSystem() then
			if name and name ~= "" then
				U.WriteFile(Internal.AutoLoadFile, name)
			else
				U.DeleteFile(Internal.AutoLoadFile)
			end
		end
	end

	function Internal.GetAutoload()
		if Internal.AutoLoadName then return Internal.AutoLoadName end
		if U.HasFileSystem() then
			local ok, data = U.ReadFile(Internal.AutoLoadFile)
			if ok and data then
				Internal.AutoLoadName = tostring(data):gsub("%s+$", "")
				return Internal.AutoLoadName
			end
		end
		return ""
	end

	function Internal.AutoLoad()
		local name = Internal.GetAutoload()
		if name and name ~= "" then
			return Internal.LoadConfig(name)
		end
		return false
	end

	-- Autosave loop -------------------------------------------------
	task.spawn(function()
		while true do
			task.wait(Internal.Configs.AutoSaveInterval or 60)
			if Internal.Configs.AutoSave then
				Internal.SaveConfig("_autosave")
			end
		end
	end)

	------------------------------------------------------------------
	-- Keybind list
	------------------------------------------------------------------

	Internal.KeybindSections = {}
	Internal.KeybindListRefresh = {}

	Internal.RefreshKeybindList = function()
		for _, section in ipairs(Internal.KeybindSections) do
			if section.Frame and section.Frame.Parent then
				for _, child in ipairs(section.List:GetChildren()) do
					if child:IsA("Frame") then child:Destroy() end
				end
				local win = section.Window
				if win then
					Internal.KeybindRow(section.List, "Toggle UI (" .. tostring(win.Title or "UI") .. ")", U.KeyName(win.ToggleKey), function()
						win:Toggle()
					end)
				end
				for _, element in ipairs(State.Elements) do
					if element.Kind == "keybind" then
						Internal.KeybindRow(
							section.List,
							tostring(element.Name) .. " - " .. tostring(element.Path),
							element.Key and U.KeyName(element.Key) or "None",
							function()
								element:Fire(element.Value, element.Key)
							end,
							element
						)
					end
				end
			end
		end
	end

	function Internal.KeybindRow(parent, name, key, callback, element)
		local row = U.New("Frame", {
			Size = UDim2.new(1, 0, 0, 26),
			BackgroundColor3 = Theme:GetColor("SurfaceAlt"),
			BackgroundTransparency = 0.5,
			BorderSizePixel = 0,
			Parent = parent,
		})
		U.Corner(row, 5)
		local label = U.New("TextLabel", {
			Size = UDim2.new(1, -140, 1, 0),
			Position = UDim2.fromOffset(8, 0),
			BackgroundTransparency = 1,
			Text = U.Truncate(name, 34),
			TextSize = 11,
			Font = Theme.Font,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextTruncate = Enum.TextTruncate.AtEnd,
			Parent = row,
		})
		Theme:Bind(label, "TextColor3", "TextMuted")
		local keyLabel = U.New("TextLabel", {
			Size = UDim2.new(0, 62, 1, 0),
			Position = UDim2.new(1, -120, 0, 0),
			BackgroundTransparency = 1,
			Text = tostring(key),
			TextSize = 10,
			Font = Theme.FontBold,
			TextXAlignment = Enum.TextXAlignment.Right,
			Parent = row,
		})
		Theme:Bind(keyLabel, "TextColor3", "Text")
		local run = Internal.SmallButton(row, "Run", 44, callback)
		run.Position = UDim2.new(1, -46, 0.5, -12)
		run.AnchorPoint = Vector2.new(0, 0)
		if element then
			local clear = Internal.SmallButton(row, "x", 20, function()
				element:Clear()
			end)
			clear.Position = UDim2.new(1, -70, 0.5, -12)
		end
		return row
	end

	------------------------------------------------------------------
	-- Command palette / element search
	------------------------------------------------------------------

	function Internal.RegisterCommand(name, callback, description)
		table.insert(State.Commands, {
			Name = tostring(name),
			Callback = callback,
			Description = description or "",
		})
	end

	function Internal.OpenPalette(win, initialQuery)
		win = win or State.Windows[1]
		if not win then return end
		local gui = Internal.GetGlobalGui()
		local dim = U.New("TextButton", {
			Size = UDim2.fromScale(1, 1),
			BackgroundColor3 = Color3.new(0, 0, 0),
			BackgroundTransparency = 0.55,
			Text = "",
			AutoButtonColor = false,
			ZIndex = 7000,
			Parent = gui,
		})
		local panel = U.New("Frame", {
			Size = UDim2.fromOffset(430, 320),
			Position = UDim2.fromScale(0.5, 0.35),
			AnchorPoint = Vector2.new(0.5, 0.5),
			BackgroundColor3 = Theme:GetColor("Surface"),
			BorderSizePixel = 0,
			ZIndex = 7001,
			Parent = dim,
		})
		Theme:Bind(panel, "BackgroundColor3", "Surface")
		U.Corner(panel, 10)
		U.Stroke(panel, "Outline", 1)
		U.Padding(panel, 10)

		local input = U.New("TextBox", {
			Size = UDim2.new(1, 0, 0, 34),
			BackgroundColor3 = Theme:GetColor("SurfaceAlt"),
			BorderSizePixel = 0,
			Text = initialQuery or "",
			PlaceholderText = "Search elements, tabs, commands...",
			PlaceholderColor3 = Theme:GetColor("TextMuted"),
			TextSize = 13,
			Font = Theme.Font,
			TextXAlignment = Enum.TextXAlignment.Left,
			ClearTextOnFocus = false,
			ZIndex = 7002,
			Parent = panel,
		})
		Theme:Bind(input, "TextColor3", "Text")
		U.Corner(input, 7)
		U.Padding(input, 12, 11, 0)

		local list = U.New("ScrollingFrame", {
			Size = UDim2.new(1, 0, 1, -42),
			Position = UDim2.fromOffset(0, 42),
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			ScrollBarThickness = 3,
			ScrollBarImageColor3 = Theme:GetColor("SurfaceHigh"),
			CanvasSize = UDim2.new(0, 0, 0, 0),
			AutomaticCanvasSize = Enum.AutomaticSize.Y,
			ScrollingDirection = Enum.ScrollingDirection.Y,
			ZIndex = 7002,
			Parent = panel,
		})
		U.List(list, 3)

		local closed = false
		local function close()
			if closed then return end
			closed = true
			dim:Destroy()
		end

		local function addRow(title, subtitle, callback)
			local row = U.New("TextButton", {
				Size = UDim2.new(1, 0, 0, 42),
				BackgroundColor3 = Theme:GetColor("SurfaceAlt"),
				BackgroundTransparency = 0,
				BorderSizePixel = 0,
				Text = "",
				AutoButtonColor = false,
				ZIndex = 7002,
				Parent = list,
			})
			U.Corner(row, 6)
			local label = U.New("TextLabel", {
				Size = UDim2.new(1, -12, 0, 16),
				Position = UDim2.fromOffset(10, 6),
				BackgroundTransparency = 1,
				Text = U.Truncate(title, 52),
				TextSize = 12,
				Font = Theme.FontBold,
				TextXAlignment = Enum.TextXAlignment.Left,
				Parent = row,
			})
			Theme:Bind(label, "TextColor3", "Text")
			local sub = U.New("TextLabel", {
				Size = UDim2.new(1, -12, 0, 13),
				Position = UDim2.fromOffset(10, 21),
				BackgroundTransparency = 1,
				Text = U.Truncate(subtitle or "", 62),
				TextSize = 10,
				Font = Theme.Font,
				TextXAlignment = Enum.TextXAlignment.Left,
				Parent = row,
			})
			Theme:Bind(sub, "TextColor3", "TextMuted")
			U.Hover(row, "SurfaceAlt", "SurfaceHigh")
			U.Connect(row.MouseButton1Click, function()
				close()
				U.SafeCall(callback)
			end)
			return row
		end

		local function render()
			for _, child in ipairs(list:GetChildren()) do
				if child:IsA("TextButton") then child:Destroy() end
			end
			local query = input.Text:lower()
			local shown = 0
			for _, command in ipairs(State.Commands) do
				if shown >= 6 then break end
				if query == "" or command.Name:lower():find(query, 1, true) then
					addRow(command.Name, "Command  " .. command.Description, command.Callback)
					shown = shown + 1
				end
			end
			if query == "" then
				addRow("Toggle theme", "Action  cycle dark / light", function()
					Theme:ToggleMode()
				end)
				addRow("Notification history", "Action  open history", function()
					Internal.ShowNotificationHistory()
				end)
				addRow("Reset config", "Action  restore all defaults", function()
					Internal.ResetConfig()
				end)
				addRow("Save config", "Action  save as '" .. tostring(Internal.ConfigName or "default") .. "'", function()
					Internal.SaveConfig(Internal.ConfigName or "default")
				end)
			end
			local count = 0
			for _, element in ipairs(Internal.SearchElements(query)) do
				if count >= 8 then break end
				local key = element.Key and ("  [" .. U.KeyName(element.Key) .. "]") or ""
				addRow(tostring(element.Name) .. key, tostring(element.Kind) .. "  " .. tostring(element.Path), function()
					win:FlashElement(element)
				end)
				count = count + 1
			end
			for _, tab in ipairs(win.Tabs) do
				if query ~= "" and tab.Name:lower():find(query, 1, true) then
					addRow(tab.Name, "Tab", function()
						win:SelectTab(tab)
					end)
				end
			end
		end

		U.Connect(input:GetPropertyChangedSignal("Text"), render)
		U.Connect(dim.MouseButton1Click, close)
		local escapeConnection
		escapeConnection = Services.UserInputService.InputBegan:Connect(function(key, processed)
			if processed then return end
			if key.KeyCode == Enum.KeyCode.Escape then
				close()
				escapeConnection:Disconnect()
			end
		end)
		input:CaptureFocus()
		render()
		return { Close = close }
	end

	function Internal.ShowNotificationHistory()
		local gui = Internal.GetGlobalGui()
		local dim = U.New("TextButton", {
			Size = UDim2.fromScale(1, 1),
			BackgroundColor3 = Color3.new(0, 0, 0),
			BackgroundTransparency = 0.55,
			Text = "",
			AutoButtonColor = false,
			ZIndex = 7200,
			Parent = gui,
		})
		local panel = U.New("Frame", {
			Size = UDim2.fromOffset(380, 330),
			Position = UDim2.fromScale(0.5, 0.5),
			AnchorPoint = Vector2.new(0.5, 0.5),
			BackgroundColor3 = Theme:GetColor("Surface"),
			BorderSizePixel = 0,
			ZIndex = 7201,
			Parent = dim,
		})
		Theme:Bind(panel, "BackgroundColor3", "Surface")
		U.Corner(panel, 10)
		U.Stroke(panel, "Outline", 1)
		U.Padding(panel, 12)
		local title = U.New("TextLabel", {
			Size = UDim2.new(1, 0, 0, 18),
			BackgroundTransparency = 1,
			Text = "Notification history",
			TextSize = 13,
			Font = Theme.FontBold,
			TextXAlignment = Enum.TextXAlignment.Left,
			ZIndex = 7202,
			Parent = panel,
		})
		Theme:Bind(title, "TextColor3", "Text")
		local list = U.New("ScrollingFrame", {
			Size = UDim2.new(1, 0, 1, -26),
			Position = UDim2.fromOffset(0, 24),
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			ScrollBarThickness = 3,
			CanvasSize = UDim2.new(0, 0, 0, 0),
			AutomaticCanvasSize = Enum.AutomaticSize.Y,
			ScrollingDirection = Enum.ScrollingDirection.Y,
			ZIndex = 7202,
			Parent = panel,
		})
		U.List(list, 4)
		if #State.NotificationHistory == 0 then
			local empty = U.New("TextLabel", {
				Size = UDim2.new(1, 0, 0, 30),
				BackgroundTransparency = 1,
				Text = "Nothing here yet.",
				TextSize = 11,
				Font = Theme.Font,
				Parent = list,
			})
			Theme:Bind(empty, "TextColor3", "TextMuted")
		end
		for _, record in ipairs(State.NotificationHistory) do
			local row = U.New("Frame", {
				Size = UDim2.new(1, 0, 0, 36),
				BackgroundColor3 = Theme:GetColor("SurfaceAlt"),
				BackgroundTransparency = 0.4,
				BorderSizePixel = 0,
				Parent = list,
			})
			U.Corner(row, 6)
			local recordTitle = U.New("TextLabel", {
				Size = UDim2.new(1, -60, 0, 16),
				Position = UDim2.fromOffset(8, 4),
				BackgroundTransparency = 1,
				Text = tostring(record.Title),
				TextSize = 11,
				Font = Theme.FontBold,
				TextXAlignment = Enum.TextXAlignment.Left,
				TextTruncate = Enum.TextTruncate.AtEnd,
				Parent = row,
			})
			Theme:Bind(recordTitle, "TextColor3", "Text")
			local recordText = U.New("TextLabel", {
				Size = UDim2.new(1, -60, 0, 13),
				Position = UDim2.fromOffset(8, 19),
				BackgroundTransparency = 1,
				Text = U.Truncate(record.Text, 60),
				TextSize = 10,
				Font = Theme.Font,
				TextXAlignment = Enum.TextXAlignment.Left,
				Parent = row,
			})
			Theme:Bind(recordText, "TextColor3", "TextMuted")
			local timeLabel = U.New("TextLabel", {
				Size = UDim2.fromOffset(54, 1),
				Position = UDim2.new(1, -58, 0, 0),
				BackgroundTransparency = 1,
				Text = tostring(record.Clock or ""),
				TextSize = 9,
				Font = Theme.Font,
				TextXAlignment = Enum.TextXAlignment.Right,
				Parent = row,
			})
			timeLabel.Size = UDim2.new(0, 52, 1, 0)
			Theme:Bind(timeLabel, "TextColor3", "TextMuted")
		end
		U.Connect(dim.MouseButton1Click, function()
			dim:Destroy()
		end)
	end

	function Internal.ShowConfigPreview()
		local ok, json = U.JSONEncode(Internal.CollectConfig())
		if not ok then json = "{}" end
		local gui = Internal.GetGlobalGui()
		local dim = U.New("TextButton", {
			Size = UDim2.fromScale(1, 1),
			BackgroundColor3 = Color3.new(0, 0, 0),
			BackgroundTransparency = 0.55,
			Text = "",
			AutoButtonColor = false,
			ZIndex = 7400,
			Parent = gui,
		})
		local panel = U.New("Frame", {
			Size = UDim2.fromOffset(430, 340),
			Position = UDim2.fromScale(0.5, 0.5),
			AnchorPoint = Vector2.new(0.5, 0.5),
			BackgroundColor3 = Theme:GetColor("Surface"),
			BorderSizePixel = 0,
			ZIndex = 7401,
			Parent = dim,
		})
		Theme:Bind(panel, "BackgroundColor3", "Surface")
		U.Corner(panel, 10)
		U.Stroke(panel, "Outline", 1)
		U.Padding(panel, 12)
		local title = U.New("TextLabel", {
			Size = UDim2.new(1, 0, 0, 18),
			BackgroundTransparency = 1,
			Text = "Config preview",
			TextSize = 13,
			Font = Theme.FontBold,
			TextXAlignment = Enum.TextXAlignment.Left,
			ZIndex = 7402,
			Parent = panel,
		})
		Theme:Bind(title, "TextColor3", "Text")
		local scroll = U.New("ScrollingFrame", {
			Size = UDim2.new(1, 0, 1, -56),
			Position = UDim2.fromOffset(0, 24),
			BackgroundColor3 = Theme:GetColor("Background"),
			BorderSizePixel = 0,
			ScrollBarThickness = 3,
			CanvasSize = UDim2.new(0, 0, 0, 0),
			AutomaticCanvasSize = Enum.AutomaticSize.Y,
			ScrollingDirection = Enum.ScrollingDirection.Y,
			ZIndex = 7402,
			Parent = panel,
		})
		Theme:Bind(scroll, "BackgroundColor3", "Background")
		U.Corner(scroll, 6)
		U.Padding(scroll, 8)
		local label = U.New("TextLabel", {
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1,
			Text = json,
			TextSize = 10,
			Font = Enum.Font.Code,
			TextWrapped = true,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextYAlignment = Enum.TextYAlignment.Top,
			Parent = scroll,
		})
		Theme:Bind(label, "TextColor3", "TextMuted")
		local copy = Internal.SmallButton(panel, "Copy JSON", 80, function()
			U.CopyText(json)
			Internal.Toast("Config copied")
		end)
		copy.Position = UDim2.new(1, -80, 1, -26)
		copy.Parent = panel
		U.Connect(dim.MouseButton1Click, function()
			dim:Destroy()
		end)
	end

	------------------------------------------------------------------
	-- Settings tab
	------------------------------------------------------------------

	Internal.SettingsWindows = {}

	function Internal.BuildSettingsTab(win)
		local tab = win:AddTab("Settings", { Columns = 1 })
		tab.Button.LayoutOrder = 9999
		table.insert(State.Windows, win)
		Internal.SettingsWindows[win] = true

		local function refreshConfigList()
			local names = Internal.ListConfigs()
			local options = { { Value = "", Name = "None" } }
			for _, name in ipairs(names) do
				table.insert(options, { Value = name, Name = name })
			end
			return options
		end

		-- Interface --------------------------------------------------
		local interface = tab:AddSection("Interface")
		interface:AddDropdown({
			Name = "Theme",
			Options = { "Thugsense", "Dark", "Midnight", "Light", "Rose", "Emerald" },
			Default = Theme.Preset,
			Flag = "__Theme",
			Callback = function(value)
				Theme:SetPreset(value)
			end,
		})
		interface:AddColorPicker({
			Name = "Accent color",
			Default = Theme:GetColor("Accent"),
			Flag = "__Accent",
			Callback = function(color)
				Theme:SetAccent(color)
			end,
		})
		interface:AddDropdown({
			Name = "Font",
			Options = { "Gotham", "GothamMedium", "SourceSans", "Code" },
			Default = "Gotham",
			Flag = "__Font",
			Callback = function(value)
				Theme:SetFont(value)
			end,
		})
		interface:AddSlider({
			Name = "Corner radius",
			Min = 0,
			Max = 16,
			Step = 1,
			Default = 8,
			Flag = "__Radius",
			Callback = function(value)
				Theme:SetCornerRadius(value)
			end,
		})
		interface:AddSlider({
			Name = "UI scale",
			Min = 0.6,
			Max = 1.6,
			Step = 0.05,
			Decimals = 2,
			Default = win.Scale.Scale,
			Flag = "__Scale",
			Callback = function(value)
				win:SetScale(value)
			end,
		})
		interface:AddSlider({
			Name = "Transparency",
			Min = 0,
			Max = 0.5,
			Step = 0.01,
			Decimals = 2,
			Default = 0,
			Flag = "__Transparency",
			Callback = function(value)
				Theme:SetTransparency(value)
			end,
		})
		interface:AddColorPicker({
			Name = "Background color",
			Default = Theme:GetColor("Background"),
			Flag = "__ColorBackground",
			Callback = function(color)
				Theme:SetColor("Background", color)
			end,
		})
		interface:AddColorPicker({
			Name = "Element color",
			Default = Theme:GetColor("Surface"),
			Flag = "__ColorSurface",
			Callback = function(color)
				Theme:SetColor("Surface", color)
			end,
		})
		interface:AddColorPicker({
			Name = "Text color",
			Default = Theme:GetColor("Text"),
			Flag = "__ColorText",
			Callback = function(color)
				Theme:SetColor("Text", color)
			end,
		})
		interface:AddColorPicker({
			Name = "Border color",
			Default = Theme:GetColor("Outline"),
			Flag = "__ColorOutline",
			Callback = function(color)
				Theme:SetColor("Outline", color)
			end,
		})
		interface:AddToggle({
			Name = "Light mode",
			Default = Theme.Preset == "Light",
			Flag = "__LightMode",
			Callback = function(value)
				if value and Theme.Preset ~= "Light" then
					Theme:SetPreset("Light")
				elseif not value and Theme.Preset == "Light" then
					Theme:SetPreset("Dark")
				end
			end,
		})
		interface:AddToggle({
			Name = "Animations",
			Default = true,
			Flag = "__Animations",
			Callback = function(value)
				Internal.AnimationsEnabled = value
			end,
		})
		interface:AddToggle({
			Name = "Custom cursor",
			Default = false,
			Flag = "__Cursor",
			Callback = function(value)
				Internal.SetCustomCursor(value)
			end,
		})
		interface:AddToggle({
			Name = "Watermark + status",
			Default = false,
			Flag = "__HUD",
			Callback = function(value)
				Internal.SetHUDEnabled(value)
			end,
		})
		interface:AddToggle({
			Name = "FPS counter",
			Default = true,
			Flag = "__HUD_FPS",
			Callback = function(value)
				Internal.HUD.FPS = value
				Internal.RefreshHUD()
			end,
		})
		interface:AddToggle({
			Name = "Ping counter",
			Default = true,
			Flag = "__HUD_Ping",
			Callback = function(value)
				Internal.HUD.Ping = value
				Internal.RefreshHUD()
			end,
		})
		interface:AddToggle({
			Name = "Clock",
			Default = true,
			Flag = "__HUD_Clock",
			Callback = function(value)
				Internal.HUD.Clock = value
				Internal.RefreshHUD()
			end,
		})
		interface:AddToggle({
			Name = "Mobile mode",
			Default = win.Mobile == true,
			Flag = "__Mobile",
			Callback = function(value)
				win:SetMobile(value)
			end,
		})
		interface:AddKeybind({
			Name = "Toggle UI",
			Default = win.ToggleKey,
			Mode = "Press",
			Flag = "__ToggleKey",
			ChangedCallback = function(key)
				win:SetToggleKey(key)
				if win.ToggleHint then win.ToggleHint.Text = key and U.KeyName(key) or "None" end
			end,
		})

		-- Configuration ----------------------------------------------
		local configSection = tab:AddSection("Configuration")
		local nameBox = configSection:AddTextbox({
			Name = "Config name",
			Default = "default",
			Placeholder = "my config",
			Flag = "__ConfigName",
			Callback = function(value)
				Internal.ConfigName = value
			end,
		})
		Internal.ConfigName = "default"
		configSection:AddDropdown({
			Name = "Saved configs",
			Options = { { Value = "", Name = "None" } },
			Default = "",
			Flag = "__ConfigSelected",
			Searchable = true,
			Callback = function(value)
				if value and value ~= "" then
					nameBox:Set(value, true)
					Internal.ConfigName = value
				end
			end,
		})
		configSection:AddButton({
			Name = "Save config",
			Callback = function()
				Internal.SaveConfig(Internal.ConfigName)
			end,
		})
		configSection:AddButton({
			Name = "Load config",
			Callback = function()
				Internal.LoadConfig(Internal.ConfigName)
			end,
		})
		configSection:AddButton({
			Name = "Create config (defaults)",
			Callback = function()
				Internal.ResetConfig()
				Internal.SaveConfig(Internal.ConfigName)
			end,
		})
		configSection:AddButton({
			Name = "Delete config",
			Callback = function()
				Internal.Confirm({
					Title = "Delete config",
					Text = "Delete '" .. tostring(Internal.ConfigName) .. "'? This cannot be undone.",
					ConfirmText = "Delete",
					OnConfirm = function()
						Internal.DeleteConfig(Internal.ConfigName)
					end,
				})
			end,
		})
		configSection:AddButton({
			Name = "Reset all settings",
			Callback = function()
				Internal.Confirm({
					Title = "Reset settings",
					Text = "Restore every element to its default value?",
					ConfirmText = "Reset",
					OnConfirm = function()
						Internal.ResetConfig()
					end,
				})
			end,
		})
		configSection:AddButton({
			Name = "Export config to clipboard",
			Callback = function()
				local json = Internal.ExportConfig(Internal.ConfigName)
				if json then
					if U.CopyText(json) then
						Internal.Notify({ Title = "Config exported", Text = "Copied JSON to clipboard", Type = "success" })
					else
						Internal.ShowConfigPreview()
					end
				end
			end,
		})
		configSection:AddButton({
			Name = "Import config from clipboard",
			Callback = function()
				local ok, data = pcall(function()
					return typeof(getclipboard) == "function" and getclipboard() or nil
				end)
				if ok and data then
					Internal.ImportConfig(data, Internal.ConfigName)
				else
					Internal.Notify({ Title = "Import failed", Text = "Clipboard is unavailable", Type = "error" })
				end
			end,
		})
		configSection:AddButton({
			Name = "Preview config JSON",
			Callback = function()
				Internal.ShowConfigPreview()
			end,
		})
		configSection:AddToggle({
			Name = "Auto-save",
			Default = Internal.Configs.AutoSave,
			Flag = "__AutoSave",
			Callback = function(value)
				Internal.Configs.AutoSave = value
				if value then
					Internal.Toast("Auto-save enabled")
				end
			end,
		})
		configSection:AddDropdown({
			Name = "Autoload on start",
			Options = { { Value = "", Name = "None" } },
			Default = "",
			Flag = "__Autoload",
			Searchable = true,
			Callback = function(value)
				Internal.SetAutoload(value)
			end,
		})
		configSection:AddButton({
			Name = "Auto-load config now",
			Callback = function()
				Internal.AutoLoad()
			end,
		})
		configSection:AddParagraph({
			Title = "Storage",
			Text = U.HasFileSystem()
				and ("Configs are stored in " .. Internal.ConfigFolder .. " as JSON.")
				or "No file system in this environment - configs are kept in memory for this session.",
		})

		-- Keybinds ---------------------------------------------------
		local keybindSection = tab:AddSection("Keybinds")
		local keybindList = U.New("Frame", {
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1,
			Parent = keybindSection.Frame,
		})
		U.List(keybindList, 4)
		local keybindHolder = { List = keybindList, Window = win, Frame = keybindList }
		table.insert(Internal.KeybindSections, keybindHolder)
		keybindSection:AddKeybind({
			Name = "Add keybind (example)",
			Default = nil,
			Mode = "Toggle",
			Flag = "__ExtraKeybind",
			Callback = function(value)
				Internal.Toast("Extra keybind: " .. tostring(value))
			end,
		})

		-- Notifications / tools --------------------------------------
		local tools = tab:AddSection("Notifications & tools")
		tools:AddButton({
			Name = "Test notification",
			Callback = function()
				Internal.Notify({
					Title = "Hello from BuffyUI",
					Text = "Notifications support titles, bodies and types.",
					Type = "success",
				})
			end,
		})
		tools:AddButton({
			Name = "Toast notification",
			Callback = function()
				Internal.Toast("This is a toast")
			end,
		})
		tools:AddButton({
			Name = "Error notification",
			Callback = function()
				Internal.Notify({ Title = "Something went wrong", Text = "This is an error style.", Type = "error" })
			end,
		})
		tools:AddButton({
			Name = "Notification history",
			Callback = function()
				Internal.ShowNotificationHistory()
			end,
		})
		tools:AddButton({
			Name = "Show loading screen (2s)",
			Callback = function()
				local loading = Internal.Loading({ Title = "Loading preview..." })
				task.delay(2, function()
					loading:Close()
				end)
			end,
		})
		tools:AddButton({
			Name = "Open command palette",
			Callback = function()
				Internal.OpenPalette(win)
			end,
		})
		tools:AddButton({
			Name = "Confirm dialog example",
			Callback = function()
				Internal.Confirm({
					Title = "Example dialog",
					Text = "Modal dialogs can confirm actions before they run.",
					ConfirmText = "Got it",
					OnConfirm = function()
						Internal.Toast("Confirmed")
					end,
				})
			end,
		})
		tools:AddSearchBox({
			Name = "Search elements",
			Placeholder = "Type to search every element...",
			Callback = function(text)
				if text and text ~= "" then
					win.SearchQuery = text
				end
			end,
		})
		tools:AddButton({
			Name = "Open search results",
			Callback = function()
				Internal.OpenPalette(win, win.SearchQuery or "")
			end,
		})

		if Internal.BuildUnsafeSection then
			Internal.BuildUnsafeSection(tab, win)
		end

		local about = tab:AddSection("About")
		about:AddParagraph({
			Title = "BuffyUI v" .. Internal.Version,
			Text = "A Roblox UI library built for config-driven scripts. Right-click any element for reset / copy actions. Press Ctrl+K for the command palette.",
		})
		about:AddButton({
			Name = "Copy debug info",
			Callback = function()
				local info = string.format(
					"BuffyUI %s | elements: %d | tabs: %d | theme: %s | executor: %s",
					Internal.Version,
					#State.Elements,
					#win.Tabs,
					Theme.Preset,
					tostring(typeof(identifyexecutor) == "function" and identifyexecutor() or "studio")
				)
				U.CopyText(info)
				Internal.Toast("Copied debug info")
			end,
		})

		-- Keep dropdowns populated ---------------------------------
		local refreshTimer
		local function refreshDropdowns()
			for _, element in ipairs(State.Elements) do
				if element.Flag == "__ConfigSelected" then
					element:SetOptions(refreshConfigList())
				elseif element.Flag == "__Autoload" then
					local options = { { Value = "", Name = "None" } }
					for _, name in ipairs(Internal.ListConfigs()) do
						table.insert(options, { Value = name, Name = name })
					end
					element:SetOptions(options)
				end
			end
		end
		refreshDropdowns()
		U.Connect(win.ScreenGui:GetPropertyChangedSignal("Enabled"), refreshDropdowns)
		refreshTimer = task.delay(1, refreshDropdowns)

		Internal.RefreshKeybindList()
		return tab
	end

	function Internal.AttachWindowSettings(win)
		if win.Options.SettingsTab == false then return end
		if win.SettingsTab then return end
		win.SettingsTab = Internal.BuildSettingsTab(win)
	end
end
--[[ BuffyUI / drawing: thin wrapper around the executor Drawing API ]]
do
	local U = Internal.Util
	local State = Internal.State

	local DrawingLib = {
		Available = false,
		Objects = {},
	}
	Internal.Drawing = DrawingLib

	local function getApi()
		if type(Drawing) == "table" and type(Drawing.new) == "function" then
			return Drawing
		end
		return nil
	end

	DrawingLib.Available = getApi() ~= nil

	local Shape = {}
	Shape.__index = Shape

	function Shape:Set(props)
		for key, value in pairs(props or {}) do
			pcall(function()
				self.Object[key] = value
			end)
		end
		return self
	end

	function Shape:Get(prop)
		local ok, value = pcall(function()
			return self.Object[prop]
		end)
		return ok and value or nil
	end

	function Shape:Remove()
		if self.Removed then return end
		self.Removed = true
		pcall(function()
			self.Object:Remove()
		end)
		for index, object in ipairs(DrawingLib.Objects) do
			if object == self then
				table.remove(DrawingLib.Objects, index)
				break
			end
		end
	end

	DrawingLib.Destroy = Shape.Remove
	Shape.__tostring = function()
		return "BuffyShape(" .. tostring(self.Kind) .. ")"
	end

	function DrawingLib:New(kind, props)
		local api = getApi()
		if not api then
			return nil, "Drawing API is not available in this executor"
		end
		local ok, object = pcall(function()
			return api.new(kind)
		end)
		if not ok or not object then
			return nil, "failed to create Drawing." .. tostring(kind)
		end
		local shape = setmetatable({ Object = object, Kind = kind }, Shape)
		shape:Set(props or {})
		table.insert(self.Objects, shape)
		return shape
	end

	function DrawingLib:IsAvailable()
		return getApi() ~= nil
	end

	function DrawingLib:Clear()
		for _, shape in ipairs(self.Objects) do
			pcall(function()
				shape.Object:Remove()
			end)
		end
		self.Objects = {}
	end

	function DrawingLib:Line(props)
		return self:New("Line", props)
	end

	function DrawingLib:Square(props)
		return self:New("Square", props)
	end

	function DrawingLib:Circle(props)
		return self:New("Circle", props)
	end

	function DrawingLib:Triangle(props)
		return self:New("Triangle", props)
	end

	function DrawingLib:Quad(props)
		return self:New("Quad", props)
	end

	function DrawingLib:Text(props)
		return self:New("Text", props)
	end

	------------------------------------------------------------------
	-- Composite boxes
	------------------------------------------------------------------

	local BoxMeta = {}
	BoxMeta.__index = BoxMeta

	function BoxMeta:SetBounds(position, size)
		self.Position = position
		self.Size = size
		local x, y = position.X, position.Y
		local w, h = size.X, size.Y
		local lines = self.Lines
		lines[1]:Set({ From = Vector2.new(x, y), To = Vector2.new(x + w, y) })
		lines[2]:Set({ From = Vector2.new(x + w, y), To = Vector2.new(x + w, y + h) })
		lines[3]:Set({ From = Vector2.new(x + w, y + h), To = Vector2.new(x, y + h) })
		lines[4]:Set({ From = Vector2.new(x, y + h), To = Vector2.new(x, y) })
		return self
	end

	function BoxMeta:SetColor(color)
		self.Color = color
		for _, line in ipairs(self.Lines) do
			line:Set({ Color = color })
		end
	end

	function BoxMeta:SetVisible(visible)
		self.Visible = visible
		for _, line in ipairs(self.Lines) do
			line:Set({ Visible = visible })
		end
	end

	function BoxMeta:Remove()
		for _, line in ipairs(self.Lines) do
			line:Remove()
		end
	end

	DrawingLib.DestroyBox = BoxMeta.Remove

	function DrawingLib:Box(position, size, color, thickness)
		local box = setmetatable({
			Lines = {},
			Color = color or Color3.fromRGB(255, 255, 255),
			Thickness = thickness or 1,
		}, BoxMeta)
		for _ = 1, 4 do
			local line = self:Line({
				Color = box.Color,
				Thickness = box.Thickness,
				Transparency = 0,
				Visible = true,
			})
			if line then
				table.insert(box.Lines, line)
			end
		end
		if #box.Lines == 0 then return nil, "Drawing unavailable" end
		box:SetBounds(position, size)
		return box
	end
end
--[[ BuffyUI / ESP preview: an animated, fully frame-drawn preview canvas ]]
do
	local U = Internal.Util
	local Theme = Internal.Theme
	local Services = Internal.Services

	local defaults = {
		Box = true,
		Corners = true,
		Health = true,
		Name = true,
		Distance = true,
		HeadDot = true,
		Skeleton = true,
		Fill = false,
		Tracer = false,
		Chams = false,
		TeamCheck = true,
		Team = false,
		Color = Color3.fromRGB(255, 92, 92),
		Label = "Player",
		DistanceText = "42m",
		HealthValue = 0.78,
	}

	local function merge(target, source)
		for key, value in pairs(source or {}) do
			target[key] = value
		end
		return target
	end

	function Internal.CreateESPPreview(parent, settings)
		local state = {}
		for key, value in pairs(defaults) do
			if settings and settings[key] ~= nil then
				state[key] = settings[key]
			else
				state[key] = value
			end
		end

		local canvas = U.New("Frame", {
			Size = UDim2.fromScale(1, 1),
			BackgroundColor3 = Theme:GetColor("SurfaceAlt"),
			BorderSizePixel = 0,
			ClipsDescendants = true,
			Parent = parent,
		})
		Theme:Bind(canvas, "BackgroundColor3", "SurfaceAlt")

		-- background grid --------------------------------------------
		for index = 1, 5 do
			U.New("Frame", {
				Size = UDim2.new(1, 0, 0, 1),
				Position = UDim2.fromScale(0, index / 6),
				BackgroundColor3 = Theme:GetColor("Outline"),
				BackgroundTransparency = 0.65,
				BorderSizePixel = 0,
				Parent = canvas,
			})
		end
		for index = 1, 7 do
			U.New("Frame", {
				Size = UDim2.new(0, 1, 1, 0),
				Position = UDim2.fromScale(index / 8, 0),
				BackgroundColor3 = Theme:GetColor("Outline"),
				BackgroundTransparency = 0.75,
				BorderSizePixel = 0,
				Parent = canvas,
			})
		end
		U.New("Frame", {
			Size = UDim2.new(1, 0, 1, 0),
			BackgroundColor3 = Theme:GetColor("Background"),
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			Parent = canvas,
		})

		-- character silhouette ---------------------------------------
		local figure = U.New("Frame", {
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			Parent = canvas,
		})

		local function makePart(zindex)
			local part = U.New("Frame", {
				BackgroundColor3 = Theme:GetColor("SurfaceHigh"),
				BorderSizePixel = 0,
				ZIndex = zindex or 2,
				Parent = figure,
			})
			U.Corner(part, 3)
			return part
		end

		local parts = {
			head = makePart(4),
			torso = makePart(3),
			armLeft = makePart(2),
			armRight = makePart(2),
			legLeft = makePart(2),
			legRight = makePart(2),
		}
		U.Corner(parts.head, 99)

		local chams = {}
		for name, part in pairs(parts) do
			local tint = U.New("Frame", {
				Size = UDim2.fromScale(1, 1),
				BackgroundColor3 = state.Color,
				BackgroundTransparency = 0.6,
				BorderSizePixel = 0,
				ZIndex = part.ZIndex + 1,
				Visible = false,
				Parent = part,
			})
			U.Corner(tint, name == "head" and 99 or 3)
			chams[name] = tint
		end

		-- ESP overlay ------------------------------------------------
		local overlay = U.New("Frame", {
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			ZIndex = 10,
			Parent = canvas,
		})

		local fill = U.New("Frame", {
			BackgroundColor3 = state.Color,
			BackgroundTransparency = 0.85,
			BorderSizePixel = 0,
			Visible = false,
			ZIndex = 10,
			Parent = overlay,
		})

		local edges = {}
		for index = 1, 4 do
			edges[index] = U.New("Frame", {
				BackgroundColor3 = state.Color,
				BorderSizePixel = 0,
				ZIndex = 12,
				Parent = overlay,
			})
		end
		local cornerBars = {}
		for index = 1, 8 do
			cornerBars[index] = U.New("Frame", {
				BackgroundColor3 = state.Color,
				BorderSizePixel = 0,
				ZIndex = 12,
				Parent = overlay,
			})
		end

		local nameLabel = U.New("TextLabel", {
			Size = UDim2.new(0, 120, 0, 14),
			BackgroundTransparency = 1,
			Text = state.Label,
			TextSize = 11,
			Font = Theme.FontBold,
			TextStrokeTransparency = 0.5,
			TextColor3 = state.Color,
			ZIndex = 13,
			Parent = overlay,
		})
		local distanceLabel = U.New("TextLabel", {
			Size = UDim2.new(0, 120, 0, 12),
			BackgroundTransparency = 1,
			Text = state.DistanceText,
			TextSize = 10,
			Font = Theme.Font,
			TextStrokeTransparency = 0.6,
			TextColor3 = state.Color,
			ZIndex = 13,
			Parent = overlay,
		})
		local teamBadge = U.New("TextLabel", {
			Size = UDim2.fromOffset(32, 12),
			BackgroundTransparency = 1,
			Text = "TEAM",
			TextSize = 8,
			Font = Theme.FontBold,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextColor3 = Theme:GetColor("Success"),
			ZIndex = 13,
			Parent = overlay,
		})

		local healthBack = U.New("Frame", {
			Size = UDim2.new(0, 3, 0, 0),
			BackgroundColor3 = Color3.new(0, 0, 0),
			BackgroundTransparency = 0.35,
			BorderSizePixel = 0,
			ZIndex = 12,
			Parent = overlay,
		})
		local healthFill = U.New("Frame", {
			Size = UDim2.new(1, 0, 1, 0),
			AnchorPoint = Vector2.new(0, 1),
			Position = UDim2.fromScale(0, 1),
			BackgroundColor3 = Color3.fromRGB(90, 220, 140),
			BorderSizePixel = 0,
			ZIndex = 12,
			Parent = healthBack,
		})

		local headDot = U.New("Frame", {
			Size = UDim2.fromOffset(6, 6),
			AnchorPoint = Vector2.new(0.5, 0.5),
			BackgroundColor3 = state.Color,
			BorderSizePixel = 0,
			ZIndex = 12,
			Parent = overlay,
		})
		U.Corner(headDot, 99)

		local tracer = U.New("Frame", {
			Size = UDim2.new(0, 1, 0, 1),
			AnchorPoint = Vector2.new(0.5, 0.5),
			BackgroundColor3 = state.Color,
			BackgroundTransparency = 0.35,
			BorderSizePixel = 0,
			ZIndex = 11,
			Parent = overlay,
		})

		local skeletonLines = {}
		for index = 1, 8 do
			skeletonLines[index] = U.New("Frame", {
				Size = UDim2.new(0, 1, 0, 1.4),
				AnchorPoint = Vector2.new(0.5, 0.5),
				BackgroundColor3 = state.Color,
				BackgroundTransparency = 0.25,
				BorderSizePixel = 0,
				ZIndex = 11,
				Parent = overlay,
			})
		end

		local function effectiveColor()
			if state.TeamCheck and state.Team then
				return Theme:GetColor("Success")
			end
			return state.Color
		end

		local function placeLine(line, x1, y1, x2, y2)
			local dx = x2 - x1
			local dy = y2 - y1
			local length = math.sqrt(dx * dx + dy * dy)
			line.Size = UDim2.fromOffset(length, 1.4)
			line.Position = UDim2.fromOffset((x1 + x2) / 2, (y1 + y2) / 2)
			line.Rotation = math.deg(math.atan2(dy, dx))
		end

		local function apply(time)
			if not canvas.Parent then return end
			local width = canvas.AbsoluteSize.X
			local height = canvas.AbsoluteSize.Y
			if width < 40 or height < 40 then return end

			local color = effectiveColor()
			local bob = math.sin(time * 1.8) * height * 0.008
			local boxHeight = math.min(height * 0.62, width * 0.72)
			local boxWidth = boxHeight * 0.44
			local boxX = (width - boxWidth) / 2
			local boxY = (height - boxHeight) / 2 + height * 0.04

			-- character parts
			local headSize = boxWidth * 0.26
			parts.head.Size = UDim2.fromOffset(headSize, headSize)
			parts.head.Position = UDim2.fromOffset(width / 2 - headSize / 2, boxY + boxHeight * 0.02 + bob)
			parts.torso.Size = UDim2.fromOffset(boxWidth * 0.42, boxHeight * 0.30)
			parts.torso.Position = UDim2.fromOffset(width / 2 - boxWidth * 0.21, boxY + boxHeight * 0.20 + bob)
			local armSize = UDim2.fromOffset(boxWidth * 0.12, boxHeight * 0.30)
			parts.armLeft.Size = armSize
			parts.armRight.Size = armSize
			parts.armLeft.Position = UDim2.fromOffset(boxX + boxWidth * 0.24, boxY + boxHeight * 0.21 + bob)
			parts.armRight.Position = UDim2.fromOffset(boxX + boxWidth * 0.64, boxY + boxHeight * 0.21 + bob)
			local legSize = UDim2.fromOffset(boxWidth * 0.15, boxHeight * 0.34)
			parts.legLeft.Size = legSize
			parts.legRight.Size = legSize
			parts.legLeft.Position = UDim2.fromOffset(boxX + boxWidth * 0.31, boxY + boxHeight * 0.51 + bob)
			parts.legRight.Position = UDim2.fromOffset(boxX + boxWidth * 0.54, boxY + boxHeight * 0.51 + bob)

			-- bounding box
			local boxOffset = math.max(4, boxWidth * 0.16)
			local left = boxX - boxOffset
			local top = boxY - boxOffset * 0.8
			local bwidth = boxWidth + boxOffset * 2
			local bheight = boxHeight + boxOffset * 1.6
			local thickness = 1
			edges[1].Size = UDim2.fromOffset(bwidth, thickness)
			edges[1].Position = UDim2.fromOffset(left, top)
			edges[2].Size = UDim2.fromOffset(thickness, bheight)
			edges[2].Position = UDim2.fromOffset(left + bwidth - thickness, top)
			edges[3].Size = UDim2.fromOffset(bwidth, thickness)
			edges[3].Position = UDim2.fromOffset(left, top + bheight - thickness)
			edges[4].Size = UDim2.fromOffset(thickness, bheight)
			edges[4].Position = UDim2.fromOffset(left, top)

			fill.Position = UDim2.fromOffset(left, top)
			fill.Size = UDim2.fromOffset(bwidth, bheight)

			-- corner brackets
			local arm = math.min(10, bwidth * 0.22)
			local cornerData = {
				{ left, top, 1, 1 },
				{ left + bwidth, top, -1, 1 },
				{ left, top + bheight, 1, -1 },
				{ left + bwidth, top + bheight, -1, -1 },
			}
			for index, data in ipairs(cornerData) do
				local x, y, dx, dy = data[1], data[2], data[3], data[4]
				local horizontal = cornerBars[(index - 1) * 2 + 1]
				local vertical = cornerBars[(index - 1) * 2 + 2]
				horizontal.Size = UDim2.fromOffset(arm, 1.5)
				horizontal.Position = UDim2.fromOffset(dx > 0 and x or x - arm, y)
				vertical.Size = UDim2.fromOffset(1.5, arm)
				vertical.Position = UDim2.fromOffset(x, dy > 0 and y or y - arm)
			end

			-- labels
			nameLabel.Position = UDim2.fromOffset(left + bwidth / 2 - 60, top - 15)
			distanceLabel.Position = UDim2.fromOffset(left + bwidth / 2 - 60, top + bheight + 3)
			teamBadge.Position = UDim2.fromOffset(left, top - 13)

			-- health
			healthBack.Size = UDim2.fromOffset(3, bheight - 4)
			healthBack.Position = UDim2.fromOffset(left - 7, top + 2)
			healthFill.Size = UDim2.new(1, 0, U.Clamp(state.HealthValue or 1, 0, 1), 0)

			-- head dot
			local headCenterX = width / 2
			local headCenterY = boxY + boxHeight * 0.02 + bob + headSize / 2
			headDot.Position = UDim2.fromOffset(headCenterX, headCenterY)
			headDot.Size = UDim2.fromOffset(math.max(4, headSize * 0.16), math.max(4, headSize * 0.16))
			headDot.BackgroundColor3 = color

			-- tracer
			placeLine(tracer, width / 2, height, left + bwidth / 2, top + bheight)

			-- skeleton
			local joints = {
				head = { width / 2, headCenterY },
				neck = { width / 2, boxY + boxHeight * 0.20 + bob },
				pelvis = { width / 2, boxY + boxHeight * 0.53 + bob },
				leftShoulder = { boxX + boxWidth * 0.29, boxY + boxHeight * 0.23 + bob },
				rightShoulder = { boxX + boxWidth * 0.71, boxY + boxHeight * 0.23 + bob },
				leftHand = { boxX + boxWidth * 0.30, boxY + boxHeight * 0.50 + bob },
				rightHand = { boxX + boxWidth * 0.70, boxY + boxHeight * 0.50 + bob },
				leftKnee = { boxX + boxWidth * 0.38, boxY + boxHeight * 0.68 + bob },
				rightKnee = { boxX + boxWidth * 0.62, boxY + boxHeight * 0.68 + bob },
				leftFoot = { boxX + boxWidth * 0.38, boxY + boxHeight * 0.86 + bob },
				rightFoot = { boxX + boxWidth * 0.62, boxY + boxHeight * 0.86 + bob },
			}
			local connections = {
				{ "head", "neck" },
				{ "neck", "pelvis" },
				{ "leftShoulder", "leftHand" },
				{ "rightShoulder", "rightHand" },
				{ "pelvis", "leftKnee" },
				{ "pelvis", "rightKnee" },
				{ "leftKnee", "leftFoot" },
				{ "rightKnee", "rightFoot" },
			}
			for index, pair in ipairs(connections) do
				local a = joints[pair[1]]
				local b = joints[pair[2]]
				placeLine(skeletonLines[index], a[1], a[2], b[1], b[2])
				skeletonLines[index].BackgroundColor3 = color
			end

			-- colors and visibility
			for _, edge in ipairs(edges) do
				edge.BackgroundColor3 = color
				edge.Visible = state.Box
			end
			fill.BackgroundColor3 = color
			fill.Visible = state.Fill
			for _, bar in ipairs(cornerBars) do
				bar.BackgroundColor3 = color
				bar.Visible = state.Corners
			end
			nameLabel.Text = state.Label
			nameLabel.TextColor3 = color
			nameLabel.Visible = state.Name
			distanceLabel.Text = state.DistanceText
			distanceLabel.TextColor3 = color
			distanceLabel.Visible = state.Distance
			healthBack.Visible = state.Health
			headDot.Visible = state.HeadDot
			tracer.BackgroundColor3 = color
			tracer.Visible = state.Tracer
			teamBadge.Visible = state.TeamCheck and state.Team
			for _, line in ipairs(skeletonLines) do
				line.Visible = state.Skeleton
			end
			for _, tint in pairs(chams) do
				tint.BackgroundColor3 = color
				tint.Visible = state.Chams
			end
			parts.torso.BackgroundColor3 = Theme:GetColor("SurfaceHigh")
			parts.head.BackgroundColor3 = Theme:GetColor("SurfaceHigh")
		end

		local time = 0
		local connection = Services.RunService.RenderStepped:Connect(function(dt)
			time = time + dt
			apply(time)
		end)

		local api = { Frame = canvas }
		function api:Update(next)
			merge(state, next)
			apply(time)
		end
		function api:Get()
			return state
		end
		function api:SetColor(color)
			state.Color = color
			apply(time)
		end
		function api:Destroy()
			connection:Disconnect()
			if canvas then canvas:Destroy() end
		end

		apply(0)
		return api
	end
end
--[[ BuffyUI / unsafe: opt-in executor helpers. Nothing here runs until
     Library:EnableUnsafe(true) is called (or the settings toggle is enabled). ]]
do
	local U = Internal.Util
	local State = Internal.State

	local Unsafe = {
		Enabled = false,
		RequireConfirm = true,
	}
	Internal.Unsafe = Unsafe

	local function globalFn(name)
		local env
		pcall(function()
			env = getfenv(0)
		end)
		env = env or _G
		local value = rawget(env, name)
		if value == nil then
			value = rawget(_G, name)
		end
		return type(value) == "function" and value or nil
	end

	local capabilityNames = {
		{ Key = "FFlag", Global = "setfflag" },
		{ Key = "FPS", Global = "setfpscap" },
		{ Key = "Loadstring", Global = "loadstring" },
		{ Key = "QueueOnTeleport", Global = "queue_on_teleport" },
		{ Key = "SaveInstance", Global = "saveinstance" },
		{ Key = "Hook", Global = "hookfunction" },
		{ Key = "HookMetamethod", Global = "hookmetamethod" },
		{ Key = "ReadOnly", Global = "setreadonly" },
		{ Key = "Clipboard", Global = "setclipboard" },
		{ Key = "IdentifyExecutor", Global = "identifyexecutor" },
	}

	function Unsafe:Features()
		local list = {}
		for _, capability in ipairs(capabilityNames) do
			table.insert(list, {
				Name = capability.Key,
				Available = globalFn(capability.Global) ~= nil,
			})
		end
		return list
	end

	function Unsafe:IsAvailable(name)
		for _, capability in ipairs(self:Features()) do
			if capability.Name == name then return capability.Available end
		end
		return false
	end

	local function guard()
		if not Unsafe.Enabled then
			return false, "unsafe features are disabled (Library:EnableUnsafe(true))"
		end
		return true
	end

	function Internal.SetUnsafe(enabled)
		Unsafe.Enabled = enabled == true
		if Unsafe.Enabled then
			Internal.Notify({
				Title = "Unsafe features enabled",
				Text = "Executor-level helpers are now callable.",
				Type = "warning",
			})
		end
		if State.ElementsByFlag["__UnsafeEnabled"] and State.ElementsByFlag["__UnsafeEnabled"].Value ~= Unsafe.Enabled then
			State.ElementsByFlag["__UnsafeEnabled"]:Set(Unsafe.Enabled, true)
		end
		Internal.RefreshDependencies()
	end

	function Unsafe:SetFFlag(name, value)
		local allowed, err = guard()
		if not allowed then return false, err end
		local fn = globalFn("setfflag")
		if not fn then return false, "setfflag is not available" end
		local ok, result = pcall(fn, tostring(name), tostring(value))
		return ok, result
	end

	function Unsafe:SetFPS(cap)
		local allowed, err = guard()
		if not allowed then return false, err end
		local fn = globalFn("setfpscap")
		if not fn then return false, "setfpscap is not available" end
		local ok, result = pcall(fn, tonumber(cap) or 60)
		return ok, result
	end

	function Unsafe:Exec(code)
		local allowed, err = guard()
		if not allowed then return false, err end
		local load = globalFn("loadstring") or globalFn("load")
		if not load then return false, "loadstring is not available" end
		local chunk, chunkError = load(tostring(code))
		if not chunk then return false, chunkError end
		local results = { pcall(chunk) }
		return results[1], results[2]
	end

	function Unsafe:QueueOnTeleport(code)
		local allowed, err = guard()
		if not allowed then return false, err end
		local fn = globalFn("queue_on_teleport")
		if not fn then return false, "queue_on_teleport is not available" end
		local ok, result = pcall(fn, tostring(code))
		return ok, result
	end

	function Unsafe:SaveInstance(options)
		local allowed, err = guard()
		if not allowed then return false, err end
		local fn = globalFn("saveinstance")
		if not fn then return false, "saveinstance is not available" end
		local ok, result = pcall(fn, type(options) == "table" and options or {})
		return ok, result
	end

	function Unsafe:Hook(target, index, hook)
		local allowed, err = guard()
		if not allowed then return false, err end
		local fn = globalFn("hookfunction") or globalFn("replaceclosure")
		if not fn then return false, "hookfunction is not available" end
		local original = target[index]
		if original == nil then return false, "target field is nil" end
		local ok, result = pcall(fn, original, hook)
		if not ok then return false, result end
		return true, result
	end

	function Unsafe:HookMetamethod(object, name, hook)
		local allowed, err = guard()
		if not allowed then return false, err end
		local fn = globalFn("hookmetamethod")
		if not fn then return false, "hookmetamethod is not available" end
		local ok, result = pcall(fn, object, tostring(name), hook)
		return ok, result
	end

	function Unsafe:SetReadOnly(object, state)
		local allowed, err = guard()
		if not allowed then return false, err end
		local getMeta = globalFn("getrawmetatable")
		local setRO = globalFn("setreadonly")
		if not getMeta or not setRO then return false, "metatable helpers are not available" end
		local ok, meta = pcall(getMeta, object)
		if not ok or not meta then return false, "no metatable" end
		local applied, result = pcall(setRO, meta, state == true)
		return applied, result
	end

	function Unsafe:ClipboardSet(text)
		local allowed, err = guard()
		if not allowed then return false, err end
		local fn = globalFn("setclipboard")
		if not fn then return false, "setclipboard is not available" end
		local ok, result = pcall(fn, tostring(text))
		return ok, result
	end

	function Unsafe:ClipboardGet()
		local allowed, err = guard()
		if not allowed then return false, err end
		local fn = globalFn("getclipboard")
		if not fn then return false, "getclipboard is not available" end
		local ok, result = pcall(fn)
		return ok, result
	end

	function Unsafe:IdentifyExecutor()
		local fn = globalFn("identifyexecutor")
		if not fn then return "studio" end
		local ok, name = pcall(fn)
		return ok and name or "unknown"
	end

	------------------------------------------------------------------
	-- Settings tab section
	------------------------------------------------------------------

	function Internal.BuildUnsafeSection(tab, win)
		local section = tab:AddSection("Danger zone")
		section:AddParagraph({
			Title = "Unsafe features",
			Text = "These helpers touch executor APIs (FFlags, hooks, loadstring, clipboard, saveinstance). They stay disabled until you enable them, and they are no-ops in Studio where the APIs do not exist.",
		})
		section:AddToggle({
			Name = "Enable unsafe features",
			Default = Unsafe.Enabled,
			Flag = "__UnsafeEnabled",
			Callback = function(value)
				if value then
					if Unsafe.Enabled then return end
					Internal.Confirm({
						Title = "Enable unsafe features?",
						Text = "Scripts will be able to call executor-level helpers through this UI. Only enable this when you trust the script you are running.",
						ConfirmText = "Enable",
						OnConfirm = function()
							Internal.SetUnsafe(true)
						end,
						Buttons = {
							{
								Text = "Cancel",
								Callback = function()
									local element = State.ElementsByFlag["__UnsafeEnabled"]
									if element then element:Set(false, true) end
								end,
							},
							{
								Text = "Enable",
								Variant = "danger",
								Callback = function()
									Internal.SetUnsafe(true)
								end,
							},
						},
					})
				else
					Internal.SetUnsafe(false)
				end
			end,
		})
		section:AddDivider()
		section:AddButton({
			Name = "Set FPS cap to 60",
			Callback = function()
				local ok, err = Unsafe:SetFPS(60)
				Internal.Notify({ Title = "Set FPS", Text = ok and "cap = 60" or tostring(err), Type = ok and "success" or "error" })
			end,
		})
		section:AddButton({
			Name = "Unlock FPS (cap 360)",
			Callback = function()
				local ok, err = Unsafe:SetFPS(360)
				Internal.Notify({ Title = "Unlock FPS", Text = ok and "cap = 360" or tostring(err), Type = ok and "success" or "error" })
			end,
		})
		section:AddButton({
			Name = "Run print() through loadstring",
			Callback = function()
				local ok, result = Unsafe:Exec('print("[BuffyUI] hello from loadstring")')
				Internal.Notify({
					Title = "loadstring",
					Text = ok and "executed" or tostring(result),
					Type = ok and "success" or "error",
				})
			end,
		})
		section:AddButton({
			Name = "Copy executor name",
			Callback = function()
				local name = Unsafe:IdentifyExecutor()
				Internal.Notify({ Title = "Executor", Text = tostring(name), Type = "info" })
				if U.CopyText(name) then
					Internal.Toast("Copied executor name")
				end
			end,
		})
		section:AddButton({
			Name = "Queue print() on teleport",
			Callback = function()
				local ok, err = Unsafe:QueueOnTeleport('print("[BuffyUI] after teleport")')
				Internal.Notify({ Title = "Queue on teleport", Text = ok and "queued" or tostring(err), Type = ok and "success" or "error" })
			end,
		})
		section:AddButton({
			Name = "Save instance (executor folder)",
			Callback = function()
				local ok, err = Unsafe:SaveInstance({ noscript = true })
				Internal.Notify({ Title = "Save instance", Text = ok and "requested" or tostring(err), Type = ok and "success" or "error" })
			end,
		})
		section:AddDivider()
		local capabilities = section:AddParagraph({
			Title = "Detected capabilities",
			Text = "",
		})
		local function describe()
			local lines = {}
			for _, capability in ipairs(Unsafe:Features()) do
				table.insert(lines, capability.Name .. (capability.Available and "  yes" or "  no"))
			end
			capabilities:SetText(table.concat(lines, "   |   "))
		end
		describe()
		section:AddButton({
			Name = "Refresh capabilities",
			Callback = describe,
		})
	end
end
--[[ BuffyUI / Thugsense-compatible API shim.
     Lets scripts written for the Thugsense library run on top of BuffyUI
     while keeping every extra feature (dependencies, configs, palette...). ]]
do
	local U = Internal.Util
	local Theme = Internal.Theme
	local State = Internal.State

	-- Theme keys as color fields (Library.Theme.Background, etc.)
	if getmetatable(Theme) == nil then
		setmetatable(Theme, {
			__index = function(_, key)
				return Theme.Colors[key]
			end,
		})
	end

	------------------------------------------------------------------
	-- Window / page shims
	------------------------------------------------------------------

	function Library:Window(data)
		data = data or {}
		return Internal.CreateWindow({
			Title = data.Name or data.name,
			Size = data.Size or data.size,
			SettingsTab = data.SettingsTab ~= false,
			Resizable = data.Resizable ~= false,
			ToggleKey = data.ToggleKey,
		})
	end

	function Library:CreateUI(data)
		return self:Window(data)
	end

	------------------------------------------------------------------
	-- Element shims
	------------------------------------------------------------------

	function Internal.ElementMethods:Keybind(data)
		data = data or {}
		data.Name = data.Name or data.name
		return Internal.CreateElement(self.Container, "keybind", data)
	end

	function Internal.ElementMethods:Colorpicker(data)
		data = data or {}
		data.Name = data.Name or data.name or "Color"
		return Internal.CreateElement(self.Container, "colorpicker", data)
	end

	-- Thugsense spells it SetVisiblity
	Internal.ElementMethods.SetVisibility = Internal.ElementMethods.SetVisible
	Internal.ElementMethods.SetVisiblity = Internal.ElementMethods.SetVisible

	-- keybind "mode" access used by old scripts
	function Internal.ElementMethods:GetKeybind()
		return self.Key, self.Mode
	end

	------------------------------------------------------------------
	-- Notifications (both signatures)
	------------------------------------------------------------------

	function Library:Notification(a, b, c, d)
		if type(a) == "table" then
			return Internal.Notify(a)
		end
		local kind = "info"
		if typeof(c) == "Color3" then
			local r, g, bl = c.R, c.G, c.B
			if g > r and g > bl then
				kind = "success"
			elseif r > g and r > bl then
				kind = "error"
			elseif r > 0.5 and g > 0.4 then
				kind = "warning"
			end
		end
		return Internal.Notify({
			Title = tostring(a or "Notification"),
			Duration = tonumber(b) or 4,
			Type = kind,
		})
	end

	------------------------------------------------------------------
	-- Watermark
	------------------------------------------------------------------

	function Library:Watermark(name)
		if self._watermark then
			self._watermark.Text = tostring(name or "Watermark")
			return self._watermark
		end
		local gui = Internal.NewScreenGui("Watermark", 9997)
		local frame = U.New("Frame", {
			Size = UDim2.fromOffset(0, 18),
			AutomaticSize = Enum.AutomaticSize.X,
			Position = UDim2.fromOffset(15, 15),
			BackgroundColor3 = Theme:GetColor("Background"),
			BorderSizePixel = 2,
			Parent = gui,
		})
		U.Outline(frame)
		local stroke = U.New("UIStroke", {
			Thickness = 1,
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
			Color = Theme:GetColor("Outline"),
			Parent = frame,
		})
		Theme:Bind(stroke, "Color", "Outline")
		U.New("UIPadding", {
			PaddingLeft = UDim.new(0, 6),
			PaddingRight = UDim.new(0, 6),
			Parent = frame,
		})
		local accent = U.New("Frame", {
			Size = UDim2.new(1, 12, 0, 2),
			Position = UDim2.fromOffset(-6, -2),
			BackgroundColor3 = Theme:GetColor("Accent"),
			BorderSizePixel = 0,
			Parent = frame,
		})
		Theme:Bind(accent, "BackgroundColor3", "Accent")
		local label = U.New("TextLabel", {
			Size = UDim2.new(0, 0, 1, 0),
			AutomaticSize = Enum.AutomaticSize.X,
			BackgroundTransparency = 1,
			Text = tostring(name or "Watermark"),
			TextSize = 12,
			Font = Theme.Font,
			TextXAlignment = Enum.TextXAlignment.Left,
			Parent = frame,
		})
		Theme:Bind(label, "TextColor3", "Text")
		U.TextStroke(label)

		local dragging, start, origin = false, Vector2.new(), UDim2.new()
		U.Connect(frame.InputBegan, function(input)
			if input.UserInputType == Enum.UserInputType.MouseButton1
				or input.UserInputType == Enum.UserInputType.Touch then
				dragging = true
				start = Internal.Services.UserInputService:GetMouseLocation()
				origin = frame.Position
			end
		end)
		U.Connect(Internal.Services.UserInputService.InputEnded, function(input)
			if input.UserInputType == Enum.UserInputType.MouseButton1
				or input.UserInputType == Enum.UserInputType.Touch then
				dragging = false
			end
		end)
		U.Connect(Internal.Services.UserInputService.InputChanged, function(input)
			if dragging and input.UserInputType == Enum.UserInputType.MouseMovement then
				local delta = Internal.Services.UserInputService:GetMouseLocation() - start
				frame.Position = UDim2.fromOffset(origin.X.Offset + delta.X, origin.Y.Offset + delta.Y)
			end
		end)

		self._watermark = label
		self._watermarkGui = gui
		return label
	end

	------------------------------------------------------------------
	-- Floating keybind list
	------------------------------------------------------------------

	function Library:KeybindList()
		if self._keybindListGui then
			self._keybindListGui.Enabled = not self._keybindListGui.Enabled
			return self._keybindList
		end
		local gui = Internal.NewScreenGui("KeybindList", 9996)
		self._keybindListGui = gui

		local frame = U.New("Frame", {
			Size = UDim2.fromOffset(190, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			Position = UDim2.fromOffset(15, 120),
			BackgroundColor3 = Theme:GetColor("Background"),
			BorderSizePixel = 2,
			Parent = gui,
		})
		U.Outline(frame)
		local stroke = U.New("UIStroke", {
			Thickness = 1,
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
			Color = Theme:GetColor("Outline"),
			Parent = frame,
		})
		Theme:Bind(stroke, "Color", "Outline")
		U.Padding(frame, 6)
		U.New("UIPadding", {
			PaddingTop = UDim.new(0, 2),
			Parent = frame,
		})

		local title = U.New("TextLabel", {
			Size = UDim2.new(1, 0, 0, 15),
			BackgroundTransparency = 1,
			Text = "Keybinds",
			TextSize = 12,
			Font = Theme.Font,
			TextXAlignment = Enum.TextXAlignment.Left,
			LayoutOrder = 1,
			Parent = frame,
		})
		Theme:Bind(title, "TextColor3", "Text")
		U.TextStroke(title)

		local accent = U.New("Frame", {
			Size = UDim2.new(1, 12, 0, 2),
			Position = UDim2.fromOffset(-6, -6),
			BackgroundColor3 = Theme:GetColor("Accent"),
			BorderSizePixel = 0,
			Parent = frame,
		})
		Theme:Bind(accent, "BackgroundColor3", "Accent")

		local list = U.New("Frame", {
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1,
			LayoutOrder = 2,
			Parent = frame,
		})
		U.List(list, 3)
		U.New("UIPadding", {
			PaddingTop = UDim.new(0, 18),
			Parent = list,
		})

		local refresh
		refresh = function()
			for _, child in ipairs(list:GetChildren()) do
				if child:IsA("TextLabel") then child:Destroy() end
			end
			local function row(text, active)
				local label = U.New("TextLabel", {
					Size = UDim2.new(1, 0, 0, 14),
					BackgroundTransparency = 1,
					Text = U.Truncate(text, 34),
					TextSize = 11,
					Font = Theme.Font,
					TextXAlignment = Enum.TextXAlignment.Left,
					TextTransparency = active and 0 or 0.45,
					Parent = list,
				})
				Theme:Bind(label, "TextColor3", active and "Accent" or "Text")
				U.TextStroke(label)
				return label
			end
			local win = State.Windows[1]
			if win then
				row("(Toggle) Toggle UI - " .. U.KeyName(win.ToggleKey), win.Visible)
			end
			for _, element in ipairs(State.Elements) do
				if element.Kind == "keybind" then
					local key = element.Key and U.KeyName(element.Key) or "None"
					row("(" .. tostring(element.Mode or "Toggle") .. ") " .. tostring(element.Name) .. " - " .. key, element.Value == true)
				end
			end
		end
		refresh()

		local previous = Internal.RefreshKeybindList
		Internal.RefreshKeybindList = function()
			if previous then previous() end
			refresh()
		end

		local dragging, start, origin = false, Vector2.new(), UDim2.new()
		U.Connect(frame.InputBegan, function(input)
			if input.UserInputType == Enum.UserInputType.MouseButton1 then
				dragging = true
				start = Internal.Services.UserInputService:GetMouseLocation()
				origin = frame.Position
			end
		end)
		U.Connect(Internal.Services.UserInputService.InputEnded, function(input)
			if input.UserInputType == Enum.UserInputType.MouseButton1 then
				dragging = false
			end
		end)
		U.Connect(Internal.Services.UserInputService.InputChanged, function(input)
			if dragging and input.UserInputType == Enum.UserInputType.MouseMovement then
				local delta = Internal.Services.UserInputService:GetMouseLocation() - start
				frame.Position = UDim2.fromOffset(origin.X.Offset + delta.X, origin.Y.Offset + delta.Y)
			end
		end)

		self._keybindList = { Frame = frame, Refresh = refresh, SetVisibility = function(_, value)
			gui.Enabled = value ~= false
		end }
		return self._keybindList
	end

	------------------------------------------------------------------
	-- Misc
	------------------------------------------------------------------

	function Library:Unload()
		if type(self.Destroy) == "function" then
			self:Destroy()
		end
	end
end
--[[ BuffyUI / public API ]]
do
	local U = Internal.Util
	local Theme = Internal.Theme
	local State = Internal.State

	Library.Version = Internal.Version
	Library.Theme = Theme
	Library.Drawing = Internal.Drawing
	Library.Unsafe = Internal.Unsafe
	Library.Util = U
	Library.Flags = State.Flags
	Library.Windows = State.Windows
	Library.Options = {
		Theme = Theme.Preset,
	}

	------------------------------------------------------------------
	-- Windows
	------------------------------------------------------------------

	function Library:CreateWindow(options)
		return Internal.CreateWindow(options)
	end

	function Library:GetWindow()
		return State.Windows[1]
	end

	function Library:Destroy()
		for _, win in ipairs(State.Windows) do
			if type(win) == "table" and win.ScreenGui then
				pcall(function()
					win:Destroy()
				end)
			end
		end
		Internal.Drawing:Clear()
		U.DisconnectAll()
		if Internal.GlobalGui then
			Internal.GlobalGui:Destroy()
			Internal.GlobalGui = nil
		end
		State.Elements = {}
		State.ElementsByFlag = {}
	end

	------------------------------------------------------------------
	-- Notifications / dialogs
	------------------------------------------------------------------

	function Library:Notify(options)
		return Internal.Notify(options)
	end

	function Library:Toast(text, duration)
		return Internal.Toast(text, duration)
	end

	function Library:Confirm(options)
		return Internal.Confirm(options)
	end

	function Library:Modal(options)
		return Internal.Modal(options)
	end

	function Library:Loading(options)
		return Internal.Loading(options)
	end

	function Library:ContextMenu(items, position)
		position = position or Internal.Services.UserInputService:GetMouseLocation()
		return Internal.ContextMenu(items, position)
	end

	function Library:GetNotificationHistory()
		return State.NotificationHistory
	end

	function Library:ShowNotificationHistory()
		return Internal.ShowNotificationHistory()
	end

	------------------------------------------------------------------
	-- Flags / elements
	------------------------------------------------------------------

	function Library:GetFlag(flag)
		return State.Flags[flag]
	end

	function Library:SetFlag(flag, value)
		local element = State.ElementsByFlag[flag]
		if element then
			element:Set(value)
		else
			State.Flags[flag] = value
			Internal.RefreshDependencies()
		end
	end

	function Library:GetFlags()
		return State.Flags
	end

	function Library:GetElement(flag)
		return State.ElementsByFlag[flag]
	end

	function Library:GetElements()
		return State.Elements
	end

	function Library:SearchElements(query)
		return Internal.SearchElements(query)
	end

	function Library:OpenPalette(query)
		return Internal.OpenPalette(nil, query)
	end

	function Library:RegisterCommand(name, callback, description)
		Internal.RegisterCommand(name, callback, description)
	end

	Library.AddCommand = Library.RegisterCommand

	function Library:RefreshDependencies()
		Internal.RefreshDependencies()
	end

	function Library:SetKeybindBlacklist(list)
		Internal.SetKeybindBlacklist(list)
	end

	function Library:SetAnimations(enabled)
		Internal.AnimationsEnabled = enabled ~= false
	end

	------------------------------------------------------------------
	-- Theme
	------------------------------------------------------------------

	function Library:SetTheme(preset)
		return Theme:SetPreset(preset)
	end

	function Library:SetAccent(color)
		Theme:SetAccent(color)
	end

	function Library:SetFont(font)
		return Theme:SetFont(font)
	end

	function Library:SetCornerRadius(radius)
		Theme:SetCornerRadius(radius)
	end

	function Library:SetTransparency(value)
		Theme:SetTransparency(value)
	end

	function Library:ToggleTheme()
		Theme:ToggleMode()
	end

	function Library:GetThemeColors()
		return Theme.Colors
	end

	------------------------------------------------------------------
	-- Configs
	------------------------------------------------------------------

	function Library:SaveConfig(name)
		return Internal.SaveConfig(name)
	end

	function Library:LoadConfig(name)
		return Internal.LoadConfig(name)
	end

	function Library:DeleteConfig(name)
		return Internal.DeleteConfig(name)
	end

	function Library:CreateConfig(name)
		Internal.ResetConfig()
		return Internal.SaveConfig(name)
	end

	function Library:ListConfigs()
		return Internal.ListConfigs()
	end

	function Library:ExportConfig(name)
		return Internal.ExportConfig(name)
	end

	function Library:ImportConfig(json, name)
		return Internal.ImportConfig(json, name)
	end

	function Library:ResetConfig()
		return Internal.ResetConfig()
	end

	function Library:SetAutoload(name)
		Internal.SetAutoload(name)
	end

	function Library:GetAutoload()
		return Internal.GetAutoload()
	end

	function Library:AutoLoad()
		return Internal.AutoLoad()
	end

	function Library:SetAutoSave(enabled, interval)
		Internal.Configs.AutoSave = enabled == true
		if interval then
			Internal.Configs.AutoSaveInterval = math.max(10, tonumber(interval) or 60)
		end
	end

	------------------------------------------------------------------
	-- Unsafe
	------------------------------------------------------------------

	function Library:EnableUnsafe(enabled)
		Internal.SetUnsafe(enabled)
	end

	------------------------------------------------------------------
	-- Convenience commands
	------------------------------------------------------------------

	Internal.AnimationsEnabled = true

	Internal.RegisterCommand("Toggle window", function()
		local win = State.Windows[1]
		if win then win:Toggle() end
	end, "show or hide the UI")

	Internal.RegisterCommand("Toggle theme", function()
		Theme:ToggleMode()
	end, "cycle dark / light")

	Internal.RegisterCommand("Reset config", function()
		Internal.ResetConfig()
	end, "restore all element defaults")

	Internal.RegisterCommand("Show notification history", function()
		Internal.ShowNotificationHistory()
	end, "recent notifications")

	Internal.RegisterCommand("Save config", function()
		Internal.SaveConfig(Internal.ConfigName or "default")
	end, "save current flags")

	Internal.RegisterCommand("Load config", function()
		Internal.LoadConfig(Internal.ConfigName or "default")
	end, "load current config")

	Internal.RegisterCommand("Rejoin (queue on teleport)", function()
		local ok, err = Internal.Unsafe:QueueOnTeleport('game:GetService("TeleportService"):Teleport(game.PlaceId)')
		Internal.Notify({
			Title = "Rejoin",
			Text = ok and "queued, teleporting..." or tostring(err),
			Type = ok and "success" or "error",
		})
	end, "unsafe: queue a rejoin")

	return Library
end
