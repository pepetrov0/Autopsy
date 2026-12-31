-- Offline check, not loaded by the game: lua5.1 test.lua (from this folder)
local cpu, memory, script, frameMs, eventMs = 100, 1000, 500, 10, 5
local made, count = {}, 0

local function stub()
	return setmetatable({}, { __index = function() return function() end end })
end

GameTooltip = stub()
GameTooltip.GetFrameLevel = function() return 1 end

function CreateFrame(_, name)
	local f = stub()
	f.GetFrameLevel = GameTooltip.GetFrameLevel
	f.scripts, f.strings = {}, {}
	f.SetScript = function(self, k, v) self.scripts[k] = v end
	f.CreateFontString = function()
		local s = stub()
		s.SetText = function(self, t) self.text = t end
		s.SetWidth = function(self, w) self.width = w end
		s.GetHeight = function() return 100 end
		s.GetFont = function() return "font", 14 end
		f.strings[#f.strings + 1] = s
		return s
	end
	f.Show = function(self) self.shown = true; self.scripts.OnShow() end
	f.IsShown = function(self) return self.shown end
	count = count + 1
	made[name or count] = f
	return f
end

local parent = { GetName = function() return "Bar" end }
local hotFrame = { GetName = function() end, GetParent = function() return parent end }
function EnumerateFrames(prev) if not prev then return hotFrame end end
function GetFrameCPUUsage() return frameMs, frameMs end
function GetEventCPUUsage() return eventMs, eventMs end
function GetScriptCPUUsage() return script end
function GetCVar() return "1" end
function GetNumAddOns() return 1 end
function IsAddOnLoaded() return true end
function GetAddOnInfo() return "Foo" end
function UpdateAddOnCPUUsage() end
function UpdateAddOnMemoryUsage() end
function GetAddOnCPUUsage() return cpu end
function GetAddOnMemoryUsage() return memory end
function strtrim(s) return (s:match("^%s*(.-)%s*$")) end
SlashCmdList = {}
DEFAULT_CHAT_FRAME = { AddMessage = function() end }

dofile("Autopsy.lua")
SlashCmdList.AUTOPSY("addons")
SlashCmdList.AUTOPSY("scripts")
SlashCmdList.AUTOPSY("frames")
SlashCmdList.AUTOPSY("2") -- 2s interval, baselines: cpu 100, mem 1000, script 500, frame 10
made.AutopsyEventListener.scripts.OnEvent(nil, "UNIT_AURA") -- event baseline 5

local function update(name) made[name].scripts.OnUpdate(nil, 1) end
local function column(name, i) return (made[name].strings[i + 1].text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
local all = { "AutopsyFrame", "AutopsyScriptsFrame", "AutopsyFramesFrame" }

memory = 1500
for _, name in ipairs(all) do update(name) end
cpu, memory, script, frameMs, eventMs = 140, 1200, 600, 30, 11 -- memory drop is a GC, ignored
for _, name in ipairs(all) do update(name) end

assert(column("AutopsyFrame", 1) == "Addon\nFoo")
assert(column("AutopsyFrame", 2) == "ms/frame\n20.000")
assert(column("AutopsyFrame", 3) == "%frame\n2.0")
assert(column("AutopsyFrame", 4) == "KB/2s\n500.0")
assert(made.AutopsyFrame.strings[1].text:find("1000.0 ms/frame", 1, true))
assert(math.abs(made.AutopsyFrame.strings[2].width - 170 * 14 / 12) < 0.01) -- columns grow with the font

assert(column("AutopsyScriptsFrame", 2) == "ms/frame\n50.000\n20.000\n30.000")

assert(column("AutopsyFramesFrame", 1) == "Frame\nBar (child)\n\nEvent\nUNIT_AURA")
assert(column("AutopsyFramesFrame", 2) == "ms/frame\n10.000\n\nms/frame\n3.000")
assert(column("AutopsyFramesFrame", 4) == "calls/s\n10\n\ncalls/s\n3")

for _, f in pairs(made) do
	f.Hide = function(self) self.shown = false end
end
SlashCmdList.AUTOPSY("all") -- everything is open, so this closes it
for _, name in ipairs(all) do assert(not made[name].shown) end
made.AutopsyScriptsFrame:Show()
SlashCmdList.AUTOPSY("all") -- one open: opens the rest
for _, name in ipairs(all) do assert(made[name].shown) end

-- ElvUI appearing after our file has loaded must still get all three windows skinned
local skinned, callback = 0
local S = { AddCallback = function(_, _, fn) callback = fn end, HandleCloseButton = function() skinned = skinned + 1 end }
ElvUI = { { GetModule = function() return S end, media = { hexvaluecolor = "|cff123456" } } }
for _, f in pairs(made) do
	f.SetTemplate = function() end
	for _, s in ipairs(f.strings) do s.FontTemplate = function() end end
end
for name, f in pairs(made) do
	if type(name) == "number" and f.scripts.OnEvent then f.scripts.OnEvent() end -- the login frame
end
callback()
assert(skinned == 3)

-- without profiling: CPU-only windows say so and stay empty, Addons still shows memory
function GetCVar() return "0" end
memory = 1000
SlashCmdList.AUTOPSY("2") -- restarts the open windows
for _, name in ipairs(all) do update(name) end
memory = 1500
for _, name in ipairs(all) do update(name) end
for _, name in ipairs(all) do assert(made[name].strings[1].text:find("needs profiling", 1, true), name) end
assert(column("AutopsyFrame", 2) == "ms/frame\n-" and column("AutopsyFrame", 4) == "KB/2s\n500.0")
assert(column("AutopsyScriptsFrame", 1) == "" and column("AutopsyFramesFrame", 1) == "")
for _, name in ipairs(all) do made[name].scripts.OnHide() end
print("ok")
