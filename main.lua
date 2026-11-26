--[[
	UILibrary.lua

	A dark/orange Roblox UI library styled after classic "cheat menu" layouts:
	left sidebar with expandable categories and sub-tabs, fieldset-style
	bordered sections with a legend label cut into the top edge, and a full
	control set (toggle w/ optional color swatch, bar slider, box slider,
	keybind, single/multi dropdown, color picker, button, label).

	This is a generic GUI framework only: it renders a window and calls back
	into functions you provide. It contains no game-specific logic, no
	exploitation code, and no anti-cheat bypass of any kind.

	QUICK USAGE:
		local UILib = loadstring(readfile("UILibrary.lua"))() -- or require(...)
		local Window   = UILib:CreateWindow({ Title = "bronyhaxx.club" })
		local Combat   = Window:CreateTab("combat")
		local Rage     = Combat:CreateSubTab("rage")
		local Section1 = Rage:CreateSection("section 1")
		Section1:AddToggle({ Name = "toggle", Default = false, Callback = function(v) end })
]]

local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Players = game:GetService("Players")

local LocalPlayer = Players.LocalPlayer
local PlayerGui = LocalPlayer:WaitForChild("PlayerGui")

local Library = {}
Library.__index = Library

-- ============================= THEME =============================
local Theme = {
	Background   = Color3.fromRGB(18, 18, 18),
	Sidebar      = Color3.fromRGB(14, 14, 14),
	Section      = Color3.fromRGB(18, 18, 18),
	Border       = Color3.fromRGB(225, 90, 30),   -- orange accent border
	Accent       = Color3.fromRGB(225, 90, 30),
	Field        = Color3.fromRGB(32, 32, 32),
	FieldBorder  = Color3.fromRGB(55, 55, 55),
	ToggleOff    = Color3.fromRGB(55, 55, 55),
	ToggleOn     = Color3.fromRGB(225, 90, 30),
	Text         = Color3.fromRGB(215, 215, 215),
	SubText      = Color3.fromRGB(130, 130, 130),
	DimText      = Color3.fromRGB(100, 100, 100),
	Font         = Enum.Font.Code,       -- monospace reads closest to the reference image
	FontBold     = Enum.Font.Code,
}

-- ============================= HELPERS =============================
local function new(class, props, children)
	local inst = Instance.new(class)
	for prop, value in pairs(props or {}) do
		inst[prop] = value
	end
	for _, child in ipairs(children or {}) do
		child.Parent = inst
	end
	return inst
end

local function tween(obj, props, time)
	TweenService:Create(obj, TweenInfo.new(time or 0.12, Enum.EasingStyle.Quad), props):Play()
end

local function makeDraggable(frame, dragHandle)
	local dragging, dragStart, startPos
	dragHandle.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			dragging = true
			dragStart = input.Position
			startPos = frame.Position
			input.Changed:Connect(function()
				if input.UserInputState == Enum.UserInputState.End then
					dragging = false
				end
			end)
		end
	end)
	dragHandle.InputChanged:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseMovement and dragging then
			local delta = input.Position - dragStart
			frame.Position = UDim2.new(
				startPos.X.Scale, startPos.X.Offset + delta.X,
				startPos.Y.Scale, startPos.Y.Offset + delta.Y
			)
		end
	end)
end

-- Small square checkbox used by toggles
local function makeCheckbox(parent, checked)
	return new("Frame", {
		Size = UDim2.new(0, 12, 0, 12),
		Position = UDim2.new(0, 0, 0.5, -6),
		BackgroundColor3 = checked and Theme.Accent or Theme.Field,
		BorderSizePixel = 0,
		Parent = parent,
	}, {
		new("UIStroke", { Color = Theme.FieldBorder, Thickness = 1 }),
	})
end

-- ============================= WINDOW =============================
function Library:CreateWindow(config)
	config = config or {}
	local title = config.Title or "UI Library"

	local existing = PlayerGui:FindFirstChild("UILibraryScreenGui")
	if existing then existing:Destroy() end

	local ScreenGui = new("ScreenGui", {
		Name = "UILibraryScreenGui",
		ResetOnSpawn = false,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		Parent = PlayerGui,
	})

	local Main = new("Frame", {
		Name = "Main",
		Size = UDim2.new(0, 650, 0, 420),
		Position = UDim2.new(0.5, -325, 0.5, -210),
		BackgroundColor3 = Theme.Background,
		BorderSizePixel = 0,
		Parent = ScreenGui,
	}, {
		new("UIStroke", { Color = Theme.Border, Thickness = 1 }),
	})

	local TitleBar = new("Frame", {
		Name = "TitleBar",
		Size = UDim2.new(1, 0, 0, 20),
		BackgroundColor3 = Theme.Background,
		BorderSizePixel = 0,
		Parent = Main,
	}, {
		new("UIStroke", { Color = Theme.Border, Thickness = 1 }),
	})

	new("TextLabel", {
		Text = title,
		Font = Theme.Font,
		TextSize = 13,
		TextColor3 = Theme.SubText,
		BackgroundTransparency = 1,
		Position = UDim2.new(0, 8, 0, 0),
		Size = UDim2.new(1, -16, 1, 0),
		TextXAlignment = Enum.TextXAlignment.Left,
		Parent = TitleBar,
	})

	makeDraggable(Main, TitleBar)

	-- ---------------- Sidebar ----------------
	local Sidebar = new("Frame", {
		Name = "Sidebar",
		Position = UDim2.new(0, 0, 0, 20),
		Size = UDim2.new(0, 95, 1, -20),
		BackgroundColor3 = Theme.Sidebar,
		BorderSizePixel = 0,
		Parent = Main,
	}, {
		new("UIStroke", { Color = Theme.Border, Thickness = 1 }),
	})

	new("UIListLayout", {
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = Sidebar,
	})
	new("UIPadding", { PaddingTop = UDim.new(0, 4), Parent = Sidebar })

	-- ---------------- Content ----------------
	local Content = new("Frame", {
		Name = "Content",
		Position = UDim2.new(0, 95, 0, 20),
		Size = UDim2.new(1, -95, 1, -20),
		BackgroundColor3 = Theme.Background,
		BorderSizePixel = 0,
		Parent = Main,
	})

	local Window = setmetatable({
		ScreenGui = ScreenGui,
		Main = Main,
		Sidebar = Sidebar,
		Content = Content,
		Tabs = {},
		_activeSubTab = nil,
	}, { __index = {} })

	UserInputService.InputBegan:Connect(function(input, gpe)
		if gpe then return end
		if input.KeyCode == Enum.KeyCode.RightShift then
			Main.Visible = not Main.Visible
		end
	end)

	-- Switch visible page to a given sub-tab, update highlighting across everything
	function Window:SelectSubTab(subTab)
		self._activeSubTab = subTab
		for _, tab in ipairs(self.Tabs) do
			for _, st in ipairs(tab.SubTabs) do
				local isActive = (st == subTab)
				st.Page.Visible = isActive
				st.Button.TextColor3 = isActive and Theme.Accent or Theme.SubText
			end
			-- category header highlights orange if one of its subtabs is active
			local ownsActive = false
			for _, st in ipairs(tab.SubTabs) do
				if st == subTab then ownsActive = true end
			end
			tab.Button.TextColor3 = ownsActive and Theme.Accent or Theme.Text
		end
	end

	function Window:CreateTab(name)
		local Button = new("TextButton", {
			Text = name,
			Font = Theme.Font,
			TextSize = 13,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextColor3 = Theme.Text,
			BackgroundTransparency = 1,
			AutoButtonColor = false,
			Size = UDim2.new(1, -8, 0, 20),
			Position = UDim2.new(0, 8, 0, 0),
			Parent = Sidebar,
			LayoutOrder = #Window.Tabs * 100,
		})

		local SubHolder = new("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			Parent = Sidebar,
			LayoutOrder = #Window.Tabs * 100 + 1,
		})
		new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Parent = SubHolder })

		local TabObj = setmetatable({
			Button = Button,
			SubHolder = SubHolder,
			SubTabs = {},
			Expanded = true,
			_defaultSubTab = nil,
		}, { __index = {} })

		function TabObj:CreateSubTab(subName)
			local SubButton = new("TextButton", {
				Text = "  " .. subName,
				Font = Theme.Font,
				TextSize = 12,
				TextXAlignment = Enum.TextXAlignment.Left,
				TextColor3 = Theme.SubText,
				BackgroundTransparency = 1,
				AutoButtonColor = false,
				Size = UDim2.new(1, -8, 0, 18),
				Position = UDim2.new(0, 8, 0, 0),
				Parent = SubHolder,
				LayoutOrder = #self.SubTabs,
			})

			local Page = new("ScrollingFrame", {
				Name = subName .. "Page",
				Size = UDim2.new(1, 0, 1, 0),
				BackgroundTransparency = 1,
				BorderSizePixel = 0,
				ScrollBarThickness = 3,
				CanvasSize = UDim2.new(0, 0, 0, 0),
				AutomaticCanvasSize = Enum.AutomaticSize.Y,
				Visible = false,
				Parent = Content,
			})
			new("UIPadding", {
				PaddingTop = UDim.new(0, 10),
				PaddingLeft = UDim.new(0, 10),
				PaddingRight = UDim.new(0, 10),
				Parent = Page,
			})
			new("UIListLayout", {
				Padding = UDim.new(0, 10),
				FillDirection = Enum.FillDirection.Horizontal,
				SortOrder = Enum.SortOrder.LayoutOrder,
				Wraps = true,
				Parent = Page,
			})

			local SubTab = { Button = SubButton, Page = Page }

			SubButton.MouseButton1Click:Connect(function()
				Window:SelectSubTab(SubTab)
			end)

			table.insert(self.SubTabs, SubTab)
			if not self._defaultSubTab then
				self._defaultSubTab = SubTab
				if #Window.Tabs == 0 then
					Window:SelectSubTab(SubTab)
				end
			end

			-- Give the subtab section-creation API directly
			setmetatable(SubTab, { __index = Library._sectionMixin(Page) })

			return SubTab
		end

		-- Convenience: calling CreateSection directly on a Tab (no visible
		-- sub-tabs, like "visuals"/"misc"/"esp"/"custom" in the reference)
		-- transparently creates one hidden default sub-tab.
		function TabObj:CreateSection(sectionName, columnWidth)
			if not self._implicitSubTab then
				self._implicitSubTab = self:CreateSubTab(name) -- reuse page, no extra sidebar row text needed
				self._implicitSubTab.Button.Visible = false
				self._implicitSubTab.Button.Size = UDim2.new(1, 0, 0, 0)
			end
			return self._implicitSubTab:CreateSection(sectionName, columnWidth)
		end

		Button.MouseButton1Click:Connect(function()
			self.Expanded = not self.Expanded
			SubHolder.Visible = self.Expanded
			if self._defaultSubTab and (not Window._activeSubTab or Window._activeSubTab.Page.Parent ~= Content) then
				Window:SelectSubTab(self._defaultSubTab)
			elseif self._defaultSubTab then
				-- if collapsing a tab that owns the active page, jump to it anyway
				local owns = false
				for _, st in ipairs(self.SubTabs) do if st == Window._activeSubTab then owns = true end end
				if not owns then
					Window:SelectSubTab(self._defaultSubTab)
				end
			end
		end)

		table.insert(Window.Tabs, TabObj)
		return TabObj
	end

	return Window
end

-- =================== shared Section/control mixin ===================
-- Returns a table of methods (CreateSection, etc.) bound to a given Page.
function Library._sectionMixin(Page)
	local mixin = {}

	function mixin:CreateSection(sectionName, columnWidth)
		local SectionFrame = new("Frame", {
			Name = sectionName .. "Section",
			BackgroundColor3 = Theme.Section,
			BorderSizePixel = 0,
			Size = UDim2.new(0, columnWidth or 270, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			Parent = Page,
		}, {
			new("UIStroke", { Color = Theme.Border, Thickness = 1 }),
		})

		new("UIPadding", {
			PaddingTop = UDim.new(0, 12),
			PaddingBottom = UDim.new(0, 8),
			PaddingLeft = UDim.new(0, 8),
			PaddingRight = UDim.new(0, 8),
			Parent = SectionFrame,
		})

		new("UIListLayout", {
			Padding = UDim.new(0, 7),
			SortOrder = Enum.SortOrder.LayoutOrder,
			Parent = SectionFrame,
		})

		-- Legend label that sits ON the top border line, "cutting" it like
		-- an HTML fieldset legend.
		new("TextLabel", {
			Text = sectionName,
			Font = Theme.Font,
			TextSize = 11,
			TextColor3 = Theme.SubText,
			BackgroundColor3 = Theme.Background,
			BorderSizePixel = 0,
			Position = UDim2.new(0, 8, 0, -7),
			Size = UDim2.new(0, 0, 0, 14),
			AutomaticSize = Enum.AutomaticSize.X,
			ZIndex = 5,
			Parent = SectionFrame,
		}, {
			new("UIPadding", { PaddingLeft = UDim.new(0, 3), PaddingRight = UDim.new(0, 3) }),
		})

		local Section = { Frame = SectionFrame }

		-- ---------- TOGGLE (optional color swatch, like "enabled toggle") ----------
		function Section:AddToggle(opts)
			opts = opts or {}
			local state = opts.Default or false
			local color = opts.Color

			local Row = new("Frame", {
				Size = UDim2.new(1, 0, 0, 16),
				BackgroundTransparency = 1,
				Parent = SectionFrame,
			})

			local Box = makeCheckbox(Row, state)

			new("TextLabel", {
				Text = opts.Name or "Toggle",
				Font = Theme.Font,
				TextSize = 13,
				TextColor3 = Theme.Text,
				BackgroundTransparency = 1,
				Position = UDim2.new(0, 20, 0, 0),
				Size = UDim2.new(1, color and -40 or -20, 1, 0),
				TextXAlignment = Enum.TextXAlignment.Left,
				Parent = Row,
			})

			local Swatch
			if color then
				Swatch = new("TextButton", {
					Text = "",
					BackgroundColor3 = color,
					Position = UDim2.new(1, -18, 0, 1),
					Size = UDim2.new(0, 18, 0, 13),
					Parent = Row,
				}, { new("UIStroke", { Color = Theme.FieldBorder, Thickness = 1 }) })
			end

			local Click = new("TextButton", {
				Text = "",
				BackgroundTransparency = 1,
				Size = Swatch and UDim2.new(1, -22, 1, 0) or UDim2.new(1, 0, 1, 0),
				Parent = Row,
			})

			Click.MouseButton1Click:Connect(function()
				state = not state
				tween(Box, { BackgroundColor3 = state and Theme.Accent or Theme.Field }, 0.1)
				if opts.Callback then opts.Callback(state) end
			end)

			if Swatch then
				Swatch.MouseButton1Click:Connect(function()
					if opts.ColorCallback then opts.ColorCallback(color) end
				end)
			end

			return {
				Set = function(_, v)
					state = v
					Box.BackgroundColor3 = v and Theme.Accent or Theme.Field
				end,
			}
		end

		-- ---------- SLIDER: draggable bar with value overlaid, or editable box ----------
		function Section:AddSlider(opts)
			opts = opts or {}
			local min, max = opts.Min or 0, opts.Max or 100
			local value = opts.Default or min
			local decimals = opts.Decimals or 0
			local suffix = opts.Suffix or ""
			local step = opts.Step or (decimals > 0 and (1 / (10 ^ decimals)) or 1)
			local style = opts.Style or "Bar" -- "Bar" or "Box"

			local function round(n)
				local mult = 10 ^ decimals
				return math.floor(n * mult + 0.5) / mult
			end

			local Row = new("Frame", {
				Size = UDim2.new(1, 0, 0, 36),
				BackgroundTransparency = 1,
				Parent = SectionFrame,
			})

			new("TextLabel", {
				Text = opts.Name or "Slider",
				Font = Theme.Font,
				TextSize = 13,
				TextColor3 = Theme.Text,
				BackgroundTransparency = 1,
				Size = UDim2.new(1, -40, 0, 16),
				TextXAlignment = Enum.TextXAlignment.Left,
				Parent = Row,
			})

			-- "- +" stepper buttons, top-right of the label row
			local MinusBtn = new("TextButton", {
				Text = "-",
				Font = Theme.FontBold,
				TextSize = 13,
				TextColor3 = Theme.SubText,
				BackgroundTransparency = 1,
				Position = UDim2.new(1, -34, 0, 0),
				Size = UDim2.new(0, 14, 0, 16),
				Parent = Row,
			})
			new("Frame", {
				BackgroundColor3 = Theme.FieldBorder,
				Position = UDim2.new(1, -20, 0, 2),
				Size = UDim2.new(0, 1, 0, 12),
				BorderSizePixel = 0,
				Parent = Row,
			})
			local PlusBtn = new("TextButton", {
				Text = "+",
				Font = Theme.FontBold,
				TextSize = 13,
				TextColor3 = Theme.SubText,
				BackgroundTransparency = 1,
				Position = UDim2.new(1, -18, 0, 0),
				Size = UDim2.new(0, 14, 0, 16),
				Parent = Row,
			})

			local function setValue(v, fire)
				value = round(math.clamp(v, min, max))
				if fire ~= false and opts.Callback then opts.Callback(value) end
				return value
			end

			if style == "Box" then
				local Box = new("TextBox", {
					Text = tostring(value) .. suffix,
					Font = Theme.Font,
					TextSize = 12,
					TextColor3 = Theme.Text,
					BackgroundColor3 = Theme.Field,
					ClearTextOnFocus = false,
					Position = UDim2.new(0, 0, 0, 20),
					Size = UDim2.new(1, 0, 0, 16),
					Parent = Row,
				}, {
					new("UIStroke", { Color = Theme.FieldBorder, Thickness = 1 }),
					new("UIPadding", { PaddingLeft = UDim.new(0, 5) }),
				})
				Box.FocusLost:Connect(function()
					local num = tonumber((Box.Text:gsub("[^%d%.%-]", "")))
					if num then
						setValue(num)
					end
					Box.Text = tostring(value) .. suffix
				end)
				MinusBtn.MouseButton1Click:Connect(function()
					setValue(value - step)
					Box.Text = tostring(value) .. suffix
				end)
				PlusBtn.MouseButton1Click:Connect(function()
					setValue(value + step)
					Box.Text = tostring(value) .. suffix
				end)

				return {
					Set = function(_, v)
						setValue(v, false)
						Box.Text = tostring(value) .. suffix
					end,
				}
			else
				local Bar = new("Frame", {
					Position = UDim2.new(0, 0, 0, 20),
					Size = UDim2.new(1, 0, 0, 14),
					BackgroundColor3 = Theme.Field,
					BorderSizePixel = 0,
					ClipsDescendants = true,
					Parent = Row,
				}, { new("UIStroke", { Color = Theme.FieldBorder, Thickness = 1 }) })

				local Fill = new("Frame", {
					Size = UDim2.new((value - min) / (max - min), 0, 1, 0),
					BackgroundColor3 = Theme.Accent,
					BorderSizePixel = 0,
					Parent = Bar,
				})

				local ValueLabel = new("TextLabel", {
					Text = tostring(value) .. suffix,
					Font = Theme.Font,
					TextSize = 11,
					TextColor3 = Theme.Text,
					BackgroundTransparency = 1,
					Size = UDim2.new(1, 0, 1, 0),
					TextXAlignment = Enum.TextXAlignment.Center,
					ZIndex = 2,
					Parent = Bar,
				})

				local function refresh()
					Fill.Size = UDim2.new((value - min) / (max - min), 0, 1, 0)
					ValueLabel.Text = tostring(value) .. suffix
				end

				local dragging = false
				local function updateFromInput(input)
					local rel = math.clamp((input.Position.X - Bar.AbsolutePosition.X) / Bar.AbsoluteSize.X, 0, 1)
					setValue(min + (max - min) * rel)
					refresh()
				end

				Bar.InputBegan:Connect(function(input)
					if input.UserInputType == Enum.UserInputType.MouseButton1 then
						dragging = true
						updateFromInput(input)
					end
				end)
				UserInputService.InputChanged:Connect(function(input)
					if dragging and input.UserInputType == Enum.UserInputType.MouseMovement then
						updateFromInput(input)
					end
				end)
				UserInputService.InputEnded:Connect(function(input)
					if input.UserInputType == Enum.UserInputType.MouseButton1 then dragging = false end
				end)

				MinusBtn.MouseButton1Click:Connect(function() setValue(value - step); refresh() end)
				PlusBtn.MouseButton1Click:Connect(function() setValue(value + step); refresh() end)

				return {
					Set = function(_, v)
						setValue(v, false)
						refresh()
					end,
				}
			end
		end

		-- ---------- KEYBIND ----------
		function Section:AddKeybind(opts)
			opts = opts or {}
			local bind = opts.Default or Enum.KeyCode.Unknown
			local listening = false

			local Row = new("Frame", {
				Size = UDim2.new(1, 0, 0, 16),
				BackgroundTransparency = 1,
				Parent = SectionFrame,
			})

			new("TextLabel", {
				Text = opts.Name or "Keybind",
				Font = Theme.Font,
				TextSize = 13,
				TextColor3 = Theme.DimText,
				BackgroundTransparency = 1,
				Size = UDim2.new(1, -40, 1, 0),
				TextXAlignment = Enum.TextXAlignment.Left,
				Parent = Row,
			})

			local BindButton = new("TextButton", {
				Text = "[" .. (bind.Name ~= "Unknown" and bind.Name:lower() or "none") .. "]",
				Font = Theme.Font,
				TextSize = 12,
				TextColor3 = Theme.SubText,
				BackgroundTransparency = 1,
				Position = UDim2.new(1, -40, 0, 0),
				Size = UDim2.new(0, 40, 1, 0),
				TextXAlignment = Enum.TextXAlignment.Right,
				Parent = Row,
			})

			BindButton.MouseButton1Click:Connect(function()
				listening = true
				BindButton.Text = "[...]"
			end)

			UserInputService.InputBegan:Connect(function(input, gpe)
				if listening and input.UserInputType == Enum.UserInputType.Keyboard then
					bind = input.KeyCode
					BindButton.Text = "[" .. bind.Name:lower() .. "]"
					listening = false
					if opts.Changed then opts.Changed(bind) end
				elseif not gpe and input.KeyCode == bind and opts.Callback then
					opts.Callback()
				end
			end)

			return { Set = function(_, kc) bind = kc; BindButton.Text = "[" .. kc.Name:lower() .. "]" end }
		end

		-- ---------- DROPDOWN (single or multi) ----------
		function Section:AddDropdown(opts)
			opts = opts or {}
			local options = opts.Options or {}
			local multi = opts.Multi or false
			local selected = {}

			if opts.Default then
				if typeof(opts.Default) == "table" then
					for _, v in ipairs(opts.Default) do selected[v] = true end
				else
					selected[opts.Default] = true
				end
			end

			local Row = new("Frame", {
				Size = UDim2.new(1, 0, 0, 36),
				BackgroundTransparency = 1,
				Parent = SectionFrame,
				ClipsDescendants = false,
				ZIndex = 2,
			})

			new("TextLabel", {
				Text = opts.Name or "Dropdown",
				Font = Theme.Font,
				TextSize = 13,
				TextColor3 = Theme.Text,
				BackgroundTransparency = 1,
				Size = UDim2.new(1, 0, 0, 16),
				TextXAlignment = Enum.TextXAlignment.Left,
				Parent = Row,
			})

			local function summary()
				local list = {}
				for _, opt in ipairs(options) do
					if selected[opt] then table.insert(list, opt) end
				end
				if #list == 0 then return "none" end
				local text = table.concat(list, ", ")
				if #text > 22 then text = text:sub(1, 20) .. "..." end
				return text
			end

			local Box = new("TextButton", {
				Text = "",
				BackgroundColor3 = Theme.Field,
				Position = UDim2.new(0, 0, 0, 20),
				Size = UDim2.new(1, 0, 0, 16),
				AutoButtonColor = false,
				Parent = Row,
			}, { new("UIStroke", { Color = Theme.FieldBorder, Thickness = 1 }) })

			local BoxLabel = new("TextLabel", {
				Text = summary(),
				Font = Theme.Font,
				TextSize = 11,
				TextColor3 = Theme.Text,
				BackgroundTransparency = 1,
				Position = UDim2.new(0, 5, 0, 0),
				Size = UDim2.new(1, -18, 1, 0),
				TextXAlignment = Enum.TextXAlignment.Left,
				Parent = Box,
			})

			new("TextLabel", {
				Text = "v",
				Font = Theme.FontBold,
				TextSize = 10,
				TextColor3 = Theme.SubText,
				BackgroundTransparency = 1,
				Position = UDim2.new(1, -14, 0, 0),
				Size = UDim2.new(0, 12, 1, 0),
				Parent = Box,
			})

			local ListFrame = new("Frame", {
				BackgroundColor3 = Theme.Section,
				BorderSizePixel = 0,
				Position = UDim2.new(0, 0, 0, 37),
				Size = UDim2.new(1, 0, 0, #options * 18),
				Visible = false,
				ZIndex = 10,
				Parent = Row,
			}, { new("UIStroke", { Color = Theme.Border, Thickness = 1 }) })

			new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Parent = ListFrame })

			for _, optName in ipairs(options) do
				local OptBtn = new("TextButton", {
					Text = "  " .. optName,
					Font = Theme.Font,
					TextSize = 11,
					TextColor3 = selected[optName] and Theme.Accent or Theme.Text,
					TextXAlignment = Enum.TextXAlignment.Left,
					BackgroundTransparency = 1,
					Size = UDim2.new(1, 0, 0, 18),
					ZIndex = 11,
					Parent = ListFrame,
				})
				OptBtn.MouseButton1Click:Connect(function()
					if multi then
						selected[optName] = not selected[optName] or nil
					else
						selected = { [optName] = true }
						ListFrame.Visible = false
					end
					BoxLabel.Text = summary()
					for _, child in ipairs(ListFrame:GetChildren()) do
						if child:IsA("TextButton") then
							local n = child.Text:gsub("^%s+", "")
							child.TextColor3 = selected[n] and Theme.Accent or Theme.Text
						end
					end
					if opts.Callback then
						if multi then
							local out = {}
							for _, o in ipairs(options) do if selected[o] then table.insert(out, o) end end
							opts.Callback(out)
						else
							opts.Callback(optName)
						end
					end
				end)
			end

			Box.MouseButton1Click:Connect(function()
				ListFrame.Visible = not ListFrame.Visible
			end)

			return { Set = function() end }
		end

		-- ---------- COLOR PICKER ----------
		function Section:AddColorPicker(opts)
			opts = opts or {}
			local color = opts.Default or Color3.fromRGB(255, 255, 255)

			local Row = new("Frame", {
				Size = UDim2.new(1, 0, 0, 16),
				BackgroundTransparency = 1,
				Parent = SectionFrame,
			})

			new("TextLabel", {
				Text = opts.Name or "Color",
				Font = Theme.Font,
				TextSize = 13,
				TextColor3 = Theme.Text,
				BackgroundTransparency = 1,
				Size = UDim2.new(1, -24, 1, 0),
				TextXAlignment = Enum.TextXAlignment.Left,
				Parent = Row,
			})

			local Swatch = new("TextButton", {
				Text = "",
				BackgroundColor3 = color,
				Position = UDim2.new(1, -18, 0, 1),
				Size = UDim2.new(0, 18, 0, 13),
				Parent = Row,
			}, { new("UIStroke", { Color = Theme.FieldBorder, Thickness = 1 }) })

			local Popup = new("Frame", {
				BackgroundColor3 = Theme.Section,
				Size = UDim2.new(0, 150, 0, 80),
				Position = UDim2.new(1, -150, 0, 18),
				Visible = false,
				ZIndex = 10,
				Parent = Row,
			}, {
				new("UIStroke", { Color = Theme.Border, Thickness = 1 }),
				new("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder }),
				new("UIPadding", { PaddingTop = UDim.new(0, 6), PaddingLeft = UDim.new(0, 6), PaddingRight = UDim.new(0, 6) }),
			})

			local function channelSlider(label, initial, onChange)
				local CRow = new("Frame", { Size = UDim2.new(1, 0, 0, 18), BackgroundTransparency = 1, Parent = Popup })
				new("TextLabel", {
					Text = label, Font = Theme.Font, TextSize = 11, TextColor3 = Theme.SubText,
					BackgroundTransparency = 1, Size = UDim2.new(0, 12, 1, 0), Parent = CRow,
				})
				local Bar = new("Frame", {
					Position = UDim2.new(0, 14, 0.5, -3), Size = UDim2.new(1, -14, 0, 6),
					BackgroundColor3 = Theme.Field, BorderSizePixel = 0, Parent = CRow,
				}, { new("UIStroke", { Color = Theme.FieldBorder, Thickness = 1 }) })
				local Fill = new("Frame", {
					Size = UDim2.new(initial / 255, 0, 1, 0), BackgroundColor3 = Theme.Accent,
					BorderSizePixel = 0, Parent = Bar,
				})
				local dragging = false
				local function set(input)
					local rel = math.clamp((input.Position.X - Bar.AbsolutePosition.X) / Bar.AbsoluteSize.X, 0, 1)
					Fill.Size = UDim2.new(rel, 0, 1, 0)
					onChange(math.floor(rel * 255))
				end
				Bar.InputBegan:Connect(function(i) if i.UserInputType == Enum.UserInputType.MouseButton1 then dragging = true; set(i) end end)
				UserInputService.InputChanged:Connect(function(i) if dragging and i.UserInputType == Enum.UserInputType.MouseMovement then set(i) end end)
				UserInputService.InputEnded:Connect(function(i) if i.UserInputType == Enum.UserInputType.MouseButton1 then dragging = false end end)
			end

			local r, g, b = math.floor(color.R * 255), math.floor(color.G * 255), math.floor(color.B * 255)
			local function push()
				color = Color3.fromRGB(r, g, b)
				Swatch.BackgroundColor3 = color
				if opts.Callback then opts.Callback(color) end
			end
			channelSlider("R", r, function(v) r = v; push() end)
			channelSlider("G", g, function(v) g = v; push() end)
			channelSlider("B", b, function(v) b = v; push() end)

			Swatch.MouseButton1Click:Connect(function()
				Popup.Visible = not Popup.Visible
			end)

			return { Set = function(_, c) color = c; Swatch.BackgroundColor3 = c end }
		end

		-- ---------- BUTTON ----------
		function Section:AddButton(opts)
			opts = opts or {}
			local Btn = new("TextButton", {
				Text = opts.Name or "Button",
				Font = Theme.Font,
				TextSize = 13,
				TextColor3 = Theme.Text,
				BackgroundColor3 = Theme.Field,
				Size = UDim2.new(1, 0, 0, 20),
				Parent = SectionFrame,
			}, { new("UIStroke", { Color = Theme.FieldBorder, Thickness = 1 }) })
			Btn.MouseButton1Click:Connect(function()
				if opts.Callback then opts.Callback() end
			end)
			return Btn
		end

		-- ---------- LABEL ----------
		function Section:AddLabel(text)
			return new("TextLabel", {
				Text = text,
				Font = Theme.Font,
				TextSize = 12,
				TextColor3 = Theme.SubText,
				BackgroundTransparency = 1,
				TextWrapped = true,
				Size = UDim2.new(1, 0, 0, 16),
				TextXAlignment = Enum.TextXAlignment.Left,
				Parent = SectionFrame,
			})
		end

		return Section
	end

	return mixin
end

function Library:Notify(title, text, duration)
	local gui = PlayerGui:FindFirstChild("UILibraryScreenGui")
	if not gui then return end

	local Toast = new("Frame", {
		BackgroundColor3 = Theme.Section,
		Size = UDim2.new(0, 220, 0, 50),
		Position = UDim2.new(1, -230, 1, -60),
		Parent = gui,
	}, { new("UIStroke", { Color = Theme.Border, Thickness = 1 }) })

	new("TextLabel", {
		Text = title,
		Font = Theme.FontBold,
		TextSize = 13,
		TextColor3 = Theme.Text,
		BackgroundTransparency = 1,
		Position = UDim2.new(0, 8, 0, 4),
		Size = UDim2.new(1, -16, 0, 16),
		TextXAlignment = Enum.TextXAlignment.Left,
		Parent = Toast,
	})
	new("TextLabel", {
		Text = text,
		Font = Theme.Font,
		TextSize = 12,
		TextColor3 = Theme.SubText,
		BackgroundTransparency = 1,
		TextWrapped = true,
		Position = UDim2.new(0, 8, 0, 20),
		Size = UDim2.new(1, -16, 0, 26),
		TextXAlignment = Enum.TextXAlignment.Left,
		Parent = Toast,
	})

	task.delay(duration or 3, function()
		tween(Toast, { BackgroundTransparency = 1 }, 0.3)
		task.wait(0.3)
		Toast:Destroy()
	end)
end

return Library
