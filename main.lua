--[[
	UILibrary.lua
	A lightweight, dark-themed Roblox UI library (toggles, sliders, dropdowns,
	keybinds, color pickers, sections, tabs) similar in spirit to libraries
	like Rayfield / Fluent / Orion.

	This is a generic GUI framework only. It contains no game-specific logic,
	no exploitation code, and no anti-cheat bypass of any kind — it just
	renders a window and calls back into functions you provide.

	USAGE:
		local UILib = loadstring(readfile("UILibrary.lua"))() -- or require(...)
		local Window = UILib:CreateWindow({ Title = "My Window" })
		local Tab = Window:CreateTab("Tab 1")
		local Section = Tab:CreateSection("Section 1")
		Section:AddToggle({ Name = "My Toggle", Default = false, Callback = function(v) end })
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
	Background      = Color3.fromRGB(20, 20, 20),
	Sidebar         = Color3.fromRGB(16, 16, 16),
	Section         = Color3.fromRGB(26, 26, 26),
	Border          = Color3.fromRGB(240, 90, 30),   -- orange accent border
	Accent          = Color3.fromRGB(240, 90, 30),
	ToggleOff       = Color3.fromRGB(60, 60, 60),
	ToggleOn        = Color3.fromRGB(240, 90, 30),
	Text            = Color3.fromRGB(220, 220, 220),
	SubText         = Color3.fromRGB(150, 150, 150),
	Font            = Enum.Font.Gotham,
	FontBold        = Enum.Font.GothamBold,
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
	TweenService:Create(obj, TweenInfo.new(time or 0.15, Enum.EasingStyle.Quad), props):Play()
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

-- ============================= WINDOW =============================
function Library:CreateWindow(config)
	config = config or {}
	local title = config.Title or "UI Library"

	-- Remove any existing instance so re-running the script doesn't stack guis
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
		Size = UDim2.new(0, 640, 0, 460),
		Position = UDim2.new(0.5, -320, 0.5, -230),
		BackgroundColor3 = Theme.Background,
		BorderSizePixel = 0,
		Parent = ScreenGui,
	}, {
		new("UICorner", { CornerRadius = UDim.new(0, 4) }),
		new("UIStroke", { Color = Theme.Border, Thickness = 1 }),
	})

	local TitleBar = new("Frame", {
		Name = "TitleBar",
		Size = UDim2.new(1, 0, 0, 28),
		BackgroundColor3 = Theme.Sidebar,
		BorderSizePixel = 0,
		Parent = Main,
	}, {
		new("UICorner", { CornerRadius = UDim.new(0, 4) }),
	})

	new("TextLabel", {
		Text = title,
		Font = Theme.FontBold,
		TextSize = 14,
		TextColor3 = Theme.Text,
		BackgroundTransparency = 1,
		Position = UDim2.new(0, 10, 0, 0),
		Size = UDim2.new(1, -20, 1, 0),
		TextXAlignment = Enum.TextXAlignment.Left,
		Parent = TitleBar,
	})

	makeDraggable(Main, TitleBar)

	-- Sidebar (tab list)
	local Sidebar = new("Frame", {
		Name = "Sidebar",
		Position = UDim2.new(0, 0, 0, 28),
		Size = UDim2.new(0, 120, 1, -28),
		BackgroundColor3 = Theme.Sidebar,
		BorderSizePixel = 0,
		Parent = Main,
	})

	local TabList = new("UIListLayout", {
		Padding = UDim.new(0, 2),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = Sidebar,
	})

	-- Content container (holds one page per tab)
	local Content = new("Frame", {
		Name = "Content",
		Position = UDim2.new(0, 120, 0, 28),
		Size = UDim2.new(1, -120, 1, -28),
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
		_tabButtons = {},
	}, { __index = {} })

	-- Toggle whole UI visibility with Right Shift (common convention)
	UserInputService.InputBegan:Connect(function(input, gpe)
		if gpe then return end
		if input.KeyCode == Enum.KeyCode.RightShift then
			Main.Visible = not Main.Visible
		end
	end)

	function Window:SelectTab(tabObj)
		for _, t in pairs(self.Tabs) do
			t.Page.Visible = (t == tabObj)
			t.Button.BackgroundTransparency = (t == tabObj) and 0.85 or 1
			t.Button.TextColor3 = (t == tabObj) and Theme.Accent or Theme.SubText
		end
	end

	function Window:CreateTab(name)
		local Button = new("TextButton", {
			Text = "  " .. name,
			Font = Theme.Font,
			TextSize = 13,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextColor3 = Theme.SubText,
			BackgroundColor3 = Theme.Accent,
			BackgroundTransparency = 1,
			AutoButtonColor = false,
			Size = UDim2.new(1, 0, 0, 30),
			Parent = Sidebar,
		})

		local Page = new("ScrollingFrame", {
			Name = name .. "Page",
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
			PaddingTop = UDim.new(0, 8),
			PaddingLeft = UDim.new(0, 8),
			PaddingRight = UDim.new(0, 8),
			Parent = Page,
		})

		local Layout = new("UIListLayout", {
			Padding = UDim.new(0, 8),
			FillDirection = Enum.FillDirection.Horizontal,
			SortOrder = Enum.SortOrder.LayoutOrder,
			Wraps = true,
			Parent = Page,
		})

		local TabObj = setmetatable({ Button = Button, Page = Page, Sections = {} }, { __index = {} })

		Button.MouseButton1Click:Connect(function()
			Window:SelectTab(TabObj)
		end)

		function TabObj:CreateSection(sectionName, columnWidth)
			local SectionFrame = new("Frame", {
				Name = sectionName .. "Section",
				BackgroundColor3 = Theme.Section,
				BorderSizePixel = 0,
				Size = UDim2.new(0, columnWidth or 280, 0, 0),
				AutomaticSize = Enum.AutomaticSize.Y,
				Parent = Page,
			}, {
				new("UICorner", { CornerRadius = UDim.new(0, 4) }),
				new("UIStroke", { Color = Theme.Border, Transparency = 0.5, Thickness = 1 }),
			})

			new("UIPadding", {
				PaddingTop = UDim.new(0, 6),
				PaddingBottom = UDim.new(0, 8),
				PaddingLeft = UDim.new(0, 8),
				PaddingRight = UDim.new(0, 8),
				Parent = SectionFrame,
			})

			new("TextLabel", {
				Text = sectionName,
				Font = Theme.FontBold,
				TextSize = 12,
				TextColor3 = Theme.SubText,
				BackgroundTransparency = 1,
				Size = UDim2.new(1, 0, 0, 16),
				TextXAlignment = Enum.TextXAlignment.Left,
				Parent = SectionFrame,
			})

			local VList = new("UIListLayout", {
				Padding = UDim.new(0, 6),
				SortOrder = Enum.SortOrder.LayoutOrder,
				Parent = SectionFrame,
			})

			local Section = { Frame = SectionFrame }

			-- ---------- TOGGLE ----------
			function Section:AddToggle(opts)
				opts = opts or {}
				local state = opts.Default or false

				local Row = new("Frame", {
					Size = UDim2.new(1, 0, 0, 18),
					BackgroundTransparency = 1,
					Parent = SectionFrame,
				})

				local Box = new("Frame", {
					Size = UDim2.new(0, 14, 0, 14),
					Position = UDim2.new(0, 0, 0.5, -7),
					BackgroundColor3 = state and Theme.ToggleOn or Theme.ToggleOff,
					BorderSizePixel = 0,
					Parent = Row,
				}, { new("UICorner", { CornerRadius = UDim.new(0, 3) }) })

				new("TextLabel", {
					Text = opts.Name or "Toggle",
					Font = Theme.Font,
					TextSize = 13,
					TextColor3 = Theme.Text,
					BackgroundTransparency = 1,
					Position = UDim2.new(0, 22, 0, 0),
					Size = UDim2.new(1, -22, 1, 0),
					TextXAlignment = Enum.TextXAlignment.Left,
					Parent = Row,
				})

				local Click = new("TextButton", {
					Text = "",
					BackgroundTransparency = 1,
					Size = UDim2.new(1, 0, 1, 0),
					Parent = Row,
				})

				Click.MouseButton1Click:Connect(function()
					state = not state
					tween(Box, { BackgroundColor3 = state and Theme.ToggleOn or Theme.ToggleOff }, 0.12)
					if opts.Callback then opts.Callback(state) end
				end)

				if opts.Callback and opts.CallOnDefault then opts.Callback(state) end

				return { Set = function(_, v) state = v; Box.BackgroundColor3 = v and Theme.ToggleOn or Theme.ToggleOff end }
			end

			-- ---------- SLIDER (integer or float) ----------
			function Section:AddSlider(opts)
				opts = opts or {}
				local min, max = opts.Min or 0, opts.Max or 100
				local value = opts.Default or min
				local decimals = opts.Decimals or 0
				local suffix = opts.Suffix or ""

				local Row = new("Frame", {
					Size = UDim2.new(1, 0, 0, 34),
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

				local ValueLabel = new("TextLabel", {
					Text = tostring(value) .. suffix,
					Font = Theme.Font,
					TextSize = 12,
					TextColor3 = Theme.SubText,
					BackgroundTransparency = 1,
					Position = UDim2.new(1, -40, 0, 0),
					Size = UDim2.new(0, 40, 0, 16),
					TextXAlignment = Enum.TextXAlignment.Right,
					Parent = Row,
				})

				local Bar = new("Frame", {
					Position = UDim2.new(0, 0, 0, 20),
					Size = UDim2.new(1, 0, 0, 12),
					BackgroundColor3 = Theme.ToggleOff,
					BorderSizePixel = 0,
					Parent = Row,
				}, { new("UICorner", { CornerRadius = UDim.new(0, 2) }) })

				local Fill = new("Frame", {
					Size = UDim2.new((value - min) / (max - min), 0, 1, 0),
					BackgroundColor3 = Theme.Accent,
					BorderSizePixel = 0,
					Parent = Bar,
				}, { new("UICorner", { CornerRadius = UDim.new(0, 2) }) })

				local dragging = false

				local function round(n)
					local mult = 10 ^ decimals
					return math.floor(n * mult + 0.5) / mult
				end

				local function update(input)
					local rel = math.clamp((input.Position.X - Bar.AbsolutePosition.X) / Bar.AbsoluteSize.X, 0, 1)
					value = round(min + (max - min) * rel)
					Fill.Size = UDim2.new(rel, 0, 1, 0)
					ValueLabel.Text = tostring(value) .. suffix
					if opts.Callback then opts.Callback(value) end
				end

				Bar.InputBegan:Connect(function(input)
					if input.UserInputType == Enum.UserInputType.MouseButton1 then
						dragging = true
						update(input)
					end
				end)
				UserInputService.InputChanged:Connect(function(input)
					if dragging and input.UserInputType == Enum.UserInputType.MouseMovement then
						update(input)
					end
				end)
				UserInputService.InputEnded:Connect(function(input)
					if input.UserInputType == Enum.UserInputType.MouseButton1 then
						dragging = false
					end
				end)

				return {
					Set = function(_, v)
						value = round(math.clamp(v, min, max))
						Fill.Size = UDim2.new((value - min) / (max - min), 0, 1, 0)
						ValueLabel.Text = tostring(value) .. suffix
					end,
				}
			end

			-- ---------- KEYBIND ----------
			function Section:AddKeybind(opts)
				opts = opts or {}
				local bind = opts.Default or Enum.KeyCode.Unknown
				local listening = false

				local Row = new("Frame", {
					Size = UDim2.new(1, 0, 0, 18),
					BackgroundTransparency = 1,
					Parent = SectionFrame,
				})

				new("TextLabel", {
					Text = opts.Name or "Keybind",
					Font = Theme.Font,
					TextSize = 13,
					TextColor3 = Theme.Text,
					BackgroundTransparency = 1,
					Size = UDim2.new(1, -60, 1, 0),
					TextXAlignment = Enum.TextXAlignment.Left,
					Parent = Row,
				})

				local BindButton = new("TextButton", {
					Text = "[" .. (bind.Name or "None") .. "]",
					Font = Theme.Font,
					TextSize = 12,
					TextColor3 = Theme.SubText,
					BackgroundTransparency = 1,
					Position = UDim2.new(1, -60, 0, 0),
					Size = UDim2.new(0, 60, 1, 0),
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
						BindButton.Text = "[" .. bind.Name .. "]"
						listening = false
						if opts.Changed then opts.Changed(bind) end
					elseif not gpe and input.KeyCode == bind and opts.Callback then
						opts.Callback()
					end
				end)

				return { Set = function(_, kc) bind = kc; BindButton.Text = "[" .. kc.Name .. "]" end }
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
					Size = UDim2.new(1, 0, 0, 34),
					BackgroundTransparency = 1,
					Parent = SectionFrame,
					ClipsDescendants = false,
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
					return #list > 0 and table.concat(list, ", ") or "None"
				end

				local Box = new("TextButton", {
					Text = summary() .. "  v",
					Font = Theme.Font,
					TextSize = 12,
					TextColor3 = Theme.Text,
					TextXAlignment = Enum.TextXAlignment.Left,
					BackgroundColor3 = Theme.ToggleOff,
					Position = UDim2.new(0, 0, 0, 18),
					Size = UDim2.new(1, 0, 0, 20),
					ClipsDescendants = true,
					Parent = Row,
				}, { new("UICorner", { CornerRadius = UDim.new(0, 2) }),
					 new("UIPadding", { PaddingLeft = UDim.new(0, 6) }) })

				local ListFrame = new("Frame", {
					BackgroundColor3 = Theme.Section,
					BorderSizePixel = 0,
					Position = UDim2.new(0, 0, 0, 40),
					Size = UDim2.new(1, 0, 0, #options * 20),
					Visible = false,
					ZIndex = 5,
					Parent = Row,
				}, { new("UICorner", { CornerRadius = UDim.new(0, 2) }),
					 new("UIStroke", { Color = Theme.Border, Thickness = 1 }) })

				local LListLayout = new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Parent = ListFrame })

				for _, optName in ipairs(options) do
					local OptBtn = new("TextButton", {
						Text = "  " .. optName,
						Font = Theme.Font,
						TextSize = 12,
						TextColor3 = selected[optName] and Theme.Accent or Theme.Text,
						TextXAlignment = Enum.TextXAlignment.Left,
						BackgroundTransparency = 1,
						Size = UDim2.new(1, 0, 0, 20),
						ZIndex = 6,
						Parent = ListFrame,
					})
					OptBtn.MouseButton1Click:Connect(function()
						if multi then
							selected[optName] = not selected[optName] or nil
						else
							selected = { [optName] = true }
							ListFrame.Visible = false
						end
						Box.Text = summary() .. "  v"
						for _, child in ipairs(ListFrame:GetChildren()) do
							if child:IsA("TextButton") then
								child.TextColor3 = selected[child.Text:gsub("^%s+", "")] and Theme.Accent or Theme.Text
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

			-- ---------- COLOR PICKER (simple RGB sliders in a popup) ----------
			function Section:AddColorPicker(opts)
				opts = opts or {}
				local color = opts.Default or Color3.fromRGB(255, 255, 255)

				local Row = new("Frame", {
					Size = UDim2.new(1, 0, 0, 18),
					BackgroundTransparency = 1,
					Parent = SectionFrame,
				})

				new("TextLabel", {
					Text = opts.Name or "Color",
					Font = Theme.Font,
					TextSize = 13,
					TextColor3 = Theme.Text,
					BackgroundTransparency = 1,
					Size = UDim2.new(1, -30, 1, 0),
					TextXAlignment = Enum.TextXAlignment.Left,
					Parent = Row,
				})

				local Swatch = new("TextButton", {
					Text = "",
					BackgroundColor3 = color,
					Position = UDim2.new(1, -20, 0, 1),
					Size = UDim2.new(0, 20, 0, 14),
					Parent = Row,
				}, { new("UICorner", { CornerRadius = UDim.new(0, 3) }) })

				-- Minimal popup with R/G/B sliders
				local Popup = new("Frame", {
					BackgroundColor3 = Theme.Section,
					Size = UDim2.new(0, 160, 0, 90),
					Position = UDim2.new(1, -160, 0, 20),
					Visible = false,
					ZIndex = 10,
					Parent = Row,
				}, { new("UICorner", { CornerRadius = UDim.new(0, 4) }),
					 new("UIStroke", { Color = Theme.Border, Thickness = 1 }),
					 new("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder }),
					 new("UIPadding", { PaddingTop = UDim.new(0, 6), PaddingLeft = UDim.new(0, 6), PaddingRight = UDim.new(0, 6) }) })

				local function channelSlider(label, initial, onChange)
					local CRow = new("Frame", { Size = UDim2.new(1, 0, 0, 20), BackgroundTransparency = 1, Parent = Popup })
					new("TextLabel", { Text = label, Font = Theme.Font, TextSize = 11, TextColor3 = Theme.SubText,
						BackgroundTransparency = 1, Size = UDim2.new(0, 14, 1, 0), Parent = CRow })
					local Bar = new("Frame", { Position = UDim2.new(0, 16, 0.5, -4), Size = UDim2.new(1, -16, 0, 8),
						BackgroundColor3 = Theme.ToggleOff, BorderSizePixel = 0, Parent = CRow },
						{ new("UICorner", { CornerRadius = UDim.new(0, 2) }) })
					local Fill = new("Frame", { Size = UDim2.new(initial / 255, 0, 1, 0), BackgroundColor3 = Theme.Accent,
						BorderSizePixel = 0, Parent = Bar }, { new("UICorner", { CornerRadius = UDim.new(0, 2) }) })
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
					BackgroundColor3 = Theme.ToggleOff,
					Size = UDim2.new(1, 0, 0, 22),
					Parent = SectionFrame,
				}, { new("UICorner", { CornerRadius = UDim.new(0, 3) }) })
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

			table.insert(self.Sections, Section)
			return Section
		end

		Window.Tabs[#Window.Tabs + 1] = TabObj
		if #Window.Tabs == 1 then
			Window:SelectTab(TabObj)
		end

		return TabObj
	end

	return Window
end

function Library:Notify(title, text, duration)
	-- Simple toast notification, optional convenience feature
	local gui = PlayerGui:FindFirstChild("UILibraryScreenGui")
	if not gui then return end

	local Toast = new("Frame", {
		BackgroundColor3 = Theme.Section,
		Size = UDim2.new(0, 220, 0, 50),
		Position = UDim2.new(1, -230, 1, -60),
		Parent = gui,
	}, {
		new("UICorner", { CornerRadius = UDim.new(0, 4) }),
		new("UIStroke", { Color = Theme.Border, Thickness = 1 }),
	})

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
