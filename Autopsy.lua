local ROWS, TOP = 20, 10
local NAME_CHARS = 30 -- a longer name would wrap and push the other columns out of line

local TAG = "|cff33ff99Autopsy|r"
local function Log(msg) DEFAULT_CHAT_FRAME:AddMessage(TAG .. " " .. msg) end

local interval = 5
local windows = {}
local E -- set when ElvUI skins the windows

local function profiling()
	return GetCVar("scriptProfile") == "1"
end

local NEEDS_PROFILING = "\nCPU needs profiling: /au profile (reloads UI)"

local function render(w)
	local _, size = w.cols[1]:GetFont()
	local scale = math.max(1, size / 12) -- every time: the ElvUI font can change while we run
	local width = 0
	for i, column in ipairs(w.cols) do
		column:SetWidth(w.widths[i] * scale)
		width = width + w.widths[i] * scale
	end
	local pad = E and 8 or 10
	w.header:SetPoint("TOPLEFT", w.frame, "TOPLEFT", pad, -pad)
	w.header:SetWidth(width - 30)
	w.frame:SetWidth(2 * pad + width)

	local accent = E and E.media.hexvaluecolor or "|cffffd200" -- Blizzard's title yellow
	for i, column in ipairs(w.cols) do
		local out = {}
		for j, line in ipairs(w.lines) do
			local cell = line[i] or ""
			if i == 1 and #cell > NAME_CHARS then cell = cell:sub(1, NAME_CHARS - 3) .. "..." end
			out[j] = line.title and cell ~= "" and accent .. cell .. "|r" or cell
		end
		column:SetText(table.concat(out, "\n"))
	end
	w.frame:SetHeight((E and 22 or 26) + w.header:GetHeight() + w.cols[1]:GetHeight())
end

-- The client re-anchors a dragged frame to whichever point is nearest; put it back on
-- its top-left, so that a change of height only moves the bottom edge.
local function pin(f)
	local left, top = f:GetLeft(), f:GetTop()
	if left and top then
		f:ClearAllPoints()
		f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
	end
end

local function restart(w)
	w.frames, w.total, w.sinceTick, w.lines = 0, 0, 0, {}
	w.reset()
	w.header:SetText(w.title .. ": measuring for " .. interval .. "s...")
	render(w)
end

-- reset() takes the baseline, publish() fills the header and w.lines, tick() (optional) runs every second
local function makeWindow(name, title, x, widths)
	local w = { title = title, widths = widths, cols = {}, lines = {} }
	local f = CreateFrame("Frame", name, UIParent)
	w.frame = f
	f:Hide()
	f:SetWidth(396)
	f:SetHeight(60)
	f:SetPoint("TOPLEFT", UIParent, "CENTER", x, 150)
	f:SetBackdrop({ -- same as GameTooltip
		bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
		edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
		tile = true, tileSize = 16, edgeSize = 16,
		insets = { left = 5, right = 5, top = 5, bottom = 5 },
	})
	f:SetBackdropColor(0.09, 0.09, 0.19)
	f:SetClampedToScreen(true)
	f:SetMovable(true)
	f:EnableMouse(true)
	f:RegisterForDrag("LeftButton")
	f:SetScript("OnDragStart", f.StartMoving)
	f:SetScript("OnDragStop", function()
		f:StopMovingOrSizing() -- position is kept by the client's layout cache
		pin(f)
	end)

	-- each column hangs off its neighbour, so a bigger font only needs new widths
	local function text(justify, anchor, anchorPoint, gap)
		local s = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		s:SetPoint("TOPLEFT", anchor, anchorPoint, 0, gap)
		s:SetJustifyH(justify)
		s:SetJustifyV("TOP")
		return s
	end
	w.header = text("LEFT", f, "TOPLEFT", 0)
	w.cols[1] = text("LEFT", w.header, "BOTTOMLEFT", -6)
	for i = 2, #widths do
		w.cols[i] = text("RIGHT", w.cols[i - 1], "TOPRIGHT", 0)
	end

	w.close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
	w.close:SetPoint("TOPRIGHT", -1, -1)

	f:SetScript("OnShow", function()
		pin(f) -- a position saved by the layout cache may use another point
		restart(w)
	end)
	f:SetScript("OnUpdate", function(_, elapsed)
		w.frames = w.frames + 1
		w.total = w.total + elapsed
		w.sinceTick = w.sinceTick + elapsed
		local done = w.total >= interval
		if w.tick and (done or w.sinceTick >= 1) then
			w.tick()
			w.sinceTick = 0
		end
		if done then
			w.publish()
			render(w)
			w.frames, w.total = 0, 0
		end
	end)
	windows[#windows + 1] = w
	return w
end

------------------------------------------------------------------ addons
local main = makeWindow("AutopsyFrame", "Autopsy", -230, { 170, 70, 60, 80 })
local sortBy = "cpu"
local lastCPU, lastMem, churn, rows = {}, {}, {}, {}

local function addonLines()
	local key = profiling() and sortBy or "mem"
	table.sort(rows, function(a, b)
		if a[key] ~= b[key] then return a[key] > b[key] end
		return a.name < b.name
	end)
	main.lines = { { "Addon", "ms/frame", "%frame", "KB/" .. interval .. "s", title = true } }
	for i = 1, math.min(ROWS, #rows) do
		local r = rows[i]
		main.lines[i + 1] = {
			r.name,
			profiling() and string.format("%.3f", r.cpu) or "-",
			profiling() and string.format("%.1f", r.pct) or "-",
			string.format("%.1f", r.mem),
		}
	end
end

-- Only growth counts: a drop means the GC ran, not that the addon allocated less.
-- shortcut: allocations freed between two 1s samples are missed, so churn is a lower bound.
function main.tick()
	UpdateAddOnMemoryUsage()
	for i = 1, GetNumAddOns() do
		if IsAddOnLoaded(i) then
			local now = GetAddOnMemoryUsage(i)
			churn[i] = (churn[i] or 0) + math.max(0, now - (lastMem[i] or now))
			lastMem[i] = now
		end
	end
end

function main.reset()
	lastCPU, lastMem, churn, rows = {}, {}, {}, {}
	main.tick()
	if profiling() then UpdateAddOnCPUUsage() end
	for i = 1, GetNumAddOns() do
		if IsAddOnLoaded(i) then lastCPU[i] = GetAddOnCPUUsage(i) end
	end
end

-- shortcut: shared libraries (Ace3 etc.) are billed by the client to whichever addon loaded them.
function main.publish()
	if profiling() then UpdateAddOnCPUUsage() end
	rows = {}
	local sum = 0
	for i = 1, GetNumAddOns() do
		if IsAddOnLoaded(i) then
			local now = GetAddOnCPUUsage(i) -- cumulative ms
			local used = math.max(0, now - (lastCPU[i] or now))
			lastCPU[i] = now
			sum = sum + used
			rows[#rows + 1] = {
				name = GetAddOnInfo(i),
				cpu = used / main.frames,
				pct = used / (main.total * 10),
				mem = churn[i] or 0,
			}
		end
	end
	churn = {}
	local line = string.format("Autopsy: %.1f ms/frame", main.total * 1000 / main.frames)
	if profiling() then
		line = line .. string.format(", addons %.2f ms (%.1f%%)\nRight-click: sort by CPU/memory", sum / main.frames, sum / (main.total * 10))
	else
		line = line .. NEEDS_PROFILING
	end
	main.header:SetText(line)
	addonLines()
end

main.frame:SetScript("OnMouseUp", function(_, button)
	if button == "RightButton" and rows[1] then
		sortBy = sortBy == "cpu" and "mem" or "cpu"
		addonLines()
		render(main)
	end
end)

------------------------------------------------------------------ all UI script time
local scripts = makeWindow("AutopsyScriptsFrame", "UI scripts", -670, { 200, 80, 60 })
local lastScript, lastAddon = 0, {}

local function addonTotal()
	UpdateAddOnCPUUsage()
	local sum = 0
	for i = 1, GetNumAddOns() do
		if IsAddOnLoaded(i) then
			local now = GetAddOnCPUUsage(i)
			sum = sum + math.max(0, now - (lastAddon[i] or now))
			lastAddon[i] = now
		end
	end
	return sum
end

function scripts.reset()
	lastAddon = {}
	addonTotal()
	lastScript = GetScriptCPUUsage()
end

function scripts.publish()
	local addons = addonTotal()
	local now = GetScriptCPUUsage()
	local all = math.max(0, now - lastScript)
	lastScript = now
	local line = string.format("UI scripts: %.1f ms/frame", scripts.total * 1000 / scripts.frames)
	if not profiling() then
		scripts.header:SetText(line .. NEEDS_PROFILING)
		scripts.lines = {}
		return
	end
	local function row(label, used)
		return { label, string.format("%.3f", used / scripts.frames), string.format("%.1f", used / (scripts.total * 10)) }
	end
	scripts.header:SetText(line)
	scripts.lines = {
		{ "Script time", "ms/frame", "%frame", title = true },
		row("All UI scripts", all),
		row("  Addons", addons),
		row("  Blizzard UI and other", math.max(0, all - addons)),
	}
end

------------------------------------------------------------------ frames and events
local hot = makeWindow("AutopsyFramesFrame", "Frames and events", 250, { 230, 70, 60, 60 })
local frameTime, frameCalls = {}, {}
-- the client cannot list event names, so collect them as they fire
local eventTime, eventCalls = {}, {}
-- "or 0": not verified that this client returns the call count
local function eventUsage(event)
	local time, calls = GetEventCPUUsage(event)
	return time, calls or 0
end

local listener = CreateFrame("Frame", "AutopsyEventListener")
listener:SetScript("OnEvent", function(_, event)
	if not eventTime[event] then
		eventTime[event], eventCalls[event] = eventUsage(event)
	end
end)

local function label(frame)
	local name = frame:GetName()
	if name then return name end
	local parent = frame:GetParent()
	while parent and not parent:GetName() do
		parent = parent:GetParent()
	end
	return parent and parent:GetName() .. " (child)" or "(unnamed)"
end

-- fn(frame, ms, calls) with what each frame's own scripts used since the last scan
local function scanFrames(fn)
	local frame = EnumerateFrames()
	while frame do
		local time, calls = GetFrameCPUUsage(frame, false)
		calls = calls or 0
		-- a frame without a baseline was created after it, so all its time is new
		fn(frame, time - (frameTime[frame] or 0), calls - (frameCalls[frame] or 0))
		frameTime[frame], frameCalls[frame] = time, calls
		frame = EnumerateFrames(frame)
	end
end

function hot.reset()
	frameTime, frameCalls = {}, {}
	if not profiling() then return end
	scanFrames(function() end)
	for event in pairs(eventTime) do
		eventTime[event], eventCalls[event] = eventUsage(event)
	end
	listener:RegisterAllEvents()
end

local function section(title, byName)
	local list = {}
	for name, v in pairs(byName) do
		list[#list + 1] = { name = name, time = v[1], calls = v[2] }
	end
	table.sort(list, function(a, b)
		if a.time ~= b.time then return a.time > b.time end
		return a.name < b.name
	end)
	hot.lines[#hot.lines + 1] = { title, "ms/frame", "%frame", "calls/s", title = true }
	for i = 1, math.min(TOP, #list) do
		local r = list[i]
		hot.lines[#hot.lines + 1] = {
			r.name,
			string.format("%.3f", r.time / hot.frames),
			string.format("%.1f", r.time / (hot.total * 10)),
			string.format("%.0f", r.calls / hot.total),
		}
	end
end

local function add(byName, name, time, calls)
	if time > 0 or calls > 0 then
		local v = byName[name] or { 0, 0 }
		v[1], v[2] = v[1] + time, v[2] + calls
		byName[name] = v
	end
end

function hot.publish()
	local line = string.format("Frames and events: %.1f ms/frame", hot.total * 1000 / hot.frames)
	hot.lines = {}
	if not profiling() then
		hot.header:SetText(line .. NEEDS_PROFILING)
		return
	end
	hot.header:SetText(line)

	local byFrame, byEvent = {}, {}
	scanFrames(function(frame, time, calls)
		if time > 0 or calls > 0 then add(byFrame, label(frame), time, calls) end
	end)
	for event in pairs(eventTime) do
		local time, calls = eventUsage(event)
		add(byEvent, event, time - eventTime[event], calls - eventCalls[event])
		eventTime[event], eventCalls[event] = time, calls
	end
	section("Frame", byFrame)
	hot.lines[#hot.lines + 1] = {}
	section("Event", byEvent)
end

hot.frame:SetScript("OnHide", function() listener:UnregisterAllEvents() end)

------------------------------------------------------------------ commands, skin
local commands = { addons = main, scripts = scripts, frames = hot }

local function PrintHelp()
	Log("interval " .. interval .. "s, CPU profiling " .. (profiling() and "on." or "off."))
	Log("commands:")
	for _, line in ipairs({
		"/au addons  - CPU and memory churn per addon",
		"/au scripts  - all UI script time",
		"/au frames  - hottest frames and events",
		"/au all  - open all three windows, again to close them",
		"/au <seconds>  - measuring interval (1-60)",
		"/au profile  - turn CPU profiling on or off (reloads the UI)",
	}) do
		DEFAULT_CHAT_FRAME:AddMessage("  " .. line)
	end
end

local function toggleAll()
	local hidden
	for _, w in ipairs(windows) do
		if not w.frame:IsShown() then hidden = true end
	end
	for _, w in ipairs(windows) do
		if not hidden then
			w.frame:Hide()
		elseif not w.frame:IsShown() then
			w.frame:Show()
		end
	end
end

SLASH_AUTOPSY1 = "/autopsy"
SLASH_AUTOPSY2 = "/au"
SlashCmdList["AUTOPSY"] = function(msg)
	msg = strtrim(msg or ""):lower()
	local n = tonumber(msg)
	local w = commands[msg]
	if msg == "profile" then
		SetCVar("scriptProfile", profiling() and "0" or "1")
		ReloadUI()
	elseif msg == "all" then
		toggleAll()
	elseif n then
		interval = math.max(1, math.min(60, math.floor(n)))
		Log("interval " .. interval .. "s.")
		local any
		for _, open in ipairs(windows) do
			if open.frame:IsShown() then
				restart(open)
				any = true
			end
		end
		if not any then main.frame:Show() end
	elseif w then
		if w.frame:IsShown() then w.frame:Hide() else w.frame:Show() end
	else
		PrintHelp()
	end
end

local function skin()
	E = unpack(ElvUI)
	local S = E:GetModule("Skins")
	for _, w in ipairs(windows) do
		w.frame:SetTemplate("Transparent")
		w.close:ClearAllPoints()
		w.close:SetPoint("TOPRIGHT", 2, 2)
		S:HandleCloseButton(w.close)
		w.header:FontTemplate() -- ElvUI's own font, size and outline
		for _, column in ipairs(w.cols) do
			column:FontTemplate()
		end
		render(w)
	end
end

-- Profiling slows every addon and survives relogs, so say when it is on.
local login = CreateFrame("Frame")
login:RegisterEvent("PLAYER_LOGIN")
login:SetScript("OnEvent", function()
	-- done at login, not at file load: ElvUI loads after us unless the client has re-read our .toc
	if ElvUI then
		local S = unpack(ElvUI):GetModule("Skins")
		if S.Initialized then skin() else S:AddCallback("Autopsy", skin) end
	end
	if profiling() then
		Log("CPU profiling is on. /au profile turns it off.")
	end
end)
