-- Offline check, not loaded by the game: lua5.1 test.lua (from this folder)
local cpu, memory, scripts, strings, shown = 100, 1000, {}, {}, false

local function stub()
	return setmetatable({}, { __index = function() return function() end end })
end

function CreateFrame()
	local f = stub()
	AutopsyStub = AutopsyStub or f
	f.SetScript = function(_, k, v) scripts[k] = scripts[k] or v end
	f.CreateFontString = function()
		local s = stub()
		s.SetText = function(self, t) self.text = t end
		s.GetHeight = function() return 294 end
		s.GetFont = function() return "font", 14 end
		s.SetWidth = function(self, w) self.width = w end
		strings[#strings + 1] = s
		return s
	end
	f.Show = function() shown = true; scripts.OnShow() end
	f.IsShown = function() return shown end
	return f
end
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

dofile("Autopsy.lua")
SlashCmdList.AUTOPSY("2") -- 2s window, baseline cpu=100 mem=1000

memory = 1500; scripts.OnUpdate(nil, 1) -- +500 KB
cpu, memory = 140, 1200; scripts.OnUpdate(nil, 1) -- GC drop ignored, 40 ms over 2 frames

local header, names, ms, pct, mem = unpack(strings)
assert(names.text == "|cffffd200Addon|r\nFoo", names.text)
assert(ms.text == "|cffffd200ms/frame|r\n20.000", ms.text)
assert(pct.text == "|cffffd200%frame|r\n2.0", pct.text)
assert(mem.text == "|cffffd200KB/2s|r\n500.0", mem.text)
assert(math.abs(names.width - 170 * 14 / 12) < 0.01) -- columns grow with the font
assert(header.text:find("1000.0 ms/frame", 1, true), header.text)

-- ElvUI appearing after our file has loaded must still get the window skinned
local skinned, callback = false
local S = { AddCallback = function(_, _, fn) callback = fn end, HandleCloseButton = function() skinned = true end }
local E = { GetModule = function() return S end, media = { hexvaluecolor = "|cff123456" } }
ElvUI = { E }
for _, s in ipairs(strings) do s.FontTemplate = function() end end
AutopsyStub.SetTemplate = function() end
scripts.OnEvent()
callback()
assert(skinned)
print("ok")
