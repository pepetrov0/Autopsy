local ROWS = 20

local window, sortBy = 5, "cpu"
local frames, total, sinceMem = 0, 0, 0
local lastCPU, lastMem, churn = {}, {}, {}
local rows = {}
local E -- set when ElvUI skins the window

local f = CreateFrame("Frame", "AutopsyFrame", UIParent)
f:Hide()
f:SetWidth(396)
f:SetHeight(60)
f:SetPoint("CENTER")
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
f:SetScript("OnDragStop", f.StopMovingOrSizing) -- position is kept by the client's layout cache

-- each column hangs off its neighbour, so a bigger font only needs new widths
local function text(justify, point, anchor, anchorPoint, x, y)
	local s = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	s:SetPoint(point, anchor, anchorPoint, x, y)
	s:SetJustifyH(justify)
	s:SetJustifyV("TOP")
	return s
end

local header = text("LEFT", "TOPLEFT", f, "TOPLEFT", 8, -8)
local names = text("LEFT", "TOPLEFT", header, "BOTTOMLEFT", 0, -6)
local ms = text("RIGHT", "TOPLEFT", names, "TOPRIGHT", 0, 0)
local pct = text("RIGHT", "TOPLEFT", ms, "TOPRIGHT", 0, 0)
local mem = text("RIGHT", "TOPLEFT", pct, "TOPRIGHT", 0, 0)

local function layout()
	local _, size = names:GetFont()
	local scale = math.max(1, size / 12)
	names:SetWidth(170 * scale)
	ms:SetWidth(70 * scale)
	pct:SetWidth(60 * scale)
	mem:SetWidth(80 * scale)
	header:SetWidth(350 * scale)
	local pad = E and 8 or 10
	header:SetPoint("TOPLEFT", f, "TOPLEFT", pad, -pad)
	f:SetWidth(2 * pad + 380 * scale)
end

local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
close:SetPoint("TOPRIGHT", -1, -1)

local function profiling()
	return GetCVar("scriptProfile") == "1"
end

local function render()
	layout() -- before the text is set, and every time: the ElvUI font can change while we run
	local key = profiling() and sortBy or "mem"
	table.sort(rows, function(a, b)
		if a[key] ~= b[key] then return a[key] > b[key] end
		return a.name < b.name
	end)
	local n, m, p, k = { "Addon" }, { "ms/frame" }, { "%frame" }, { "KB/" .. window .. "s" }
	local accent = E and E.media.hexvaluecolor or "|cffffd200" -- Blizzard's title yellow
	for _, column in ipairs({ n, m, p, k }) do
		column[1] = accent .. column[1] .. "|r"
	end
	for i = 1, math.min(ROWS, #rows) do
		local r = rows[i]
		n[i + 1] = r.name
		m[i + 1] = profiling() and string.format("%.3f", r.cpu) or "-"
		p[i + 1] = profiling() and string.format("%.1f", r.pct) or "-"
		k[i + 1] = string.format("%.1f", r.mem)
	end
	names:SetText(table.concat(n, "\n"))
	ms:SetText(table.concat(m, "\n"))
	pct:SetText(table.concat(p, "\n"))
	mem:SetText(table.concat(k, "\n"))
	f:SetHeight((E and 22 or 26) + header:GetHeight() + names:GetHeight())
end

-- Only growth counts: a drop means the GC ran, not that the addon allocated less.
-- shortcut: allocations freed between two 1s samples are missed, so churn is a lower bound.
local function sampleMemory()
	UpdateAddOnMemoryUsage()
	for i = 1, GetNumAddOns() do
		if IsAddOnLoaded(i) then
			local now = GetAddOnMemoryUsage(i)
			churn[i] = (churn[i] or 0) + math.max(0, now - (lastMem[i] or now))
			lastMem[i] = now
		end
	end
end

-- shortcut: shared libraries (Ace3 etc.) are billed by the client to whichever addon loaded them.
local function publish()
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
				cpu = used / frames,
				pct = used / (total * 10),
				mem = churn[i] or 0,
			}
		end
	end
	local line = string.format("Autopsy: %.1f ms/frame", total * 1000 / frames)
	if profiling() then
		line = line .. string.format(", addons %.2f ms (%.1f%%)\nRight-click: sort by CPU/memory", sum / frames, sum / (total * 10))
	else
		line = line .. "\nCPU needs profiling: /autopsy profile (reloads UI)"
	end
	header:SetText(line)
	render()
end

local function restart()
	frames, total, sinceMem = 0, 0, 0
	lastCPU, lastMem, churn, rows = {}, {}, {}, {}
	sampleMemory()
	if profiling() then UpdateAddOnCPUUsage() end
	for i = 1, GetNumAddOns() do
		if IsAddOnLoaded(i) then lastCPU[i] = GetAddOnCPUUsage(i) end
	end
	header:SetText("Autopsy: measuring for " .. window .. "s...")
	render()
end

f:SetScript("OnShow", restart)
f:SetScript("OnUpdate", function(_, elapsed)
	frames = frames + 1
	total = total + elapsed
	sinceMem = sinceMem + elapsed
	local done = total >= window
	if done or sinceMem >= 1 then
		sampleMemory()
		sinceMem = 0
	end
	if done then
		publish()
		frames, total, churn = 0, 0, {}
	end
end)

f:SetScript("OnMouseUp", function(_, button)
	if button == "RightButton" then
		sortBy = sortBy == "cpu" and "mem" or "cpu"
		render()
	end
end)

SLASH_AUTOPSY1 = "/autopsy"
SlashCmdList["AUTOPSY"] = function(msg)
	msg = strtrim(msg):lower()
	local n = tonumber(msg)
	if msg == "profile" then
		SetCVar("scriptProfile", profiling() and "0" or "1")
		ReloadUI()
	elseif n then
		window = math.max(1, math.min(60, math.floor(n)))
		if f:IsShown() then restart() else f:Show() end
	elseif msg == "" then
		if f:IsShown() then f:Hide() else f:Show() end
	else
		print("/autopsy - show/hide, /autopsy <seconds> - window (1-60), /autopsy profile - toggle CPU profiling")
	end
end

local function skin()
	E = unpack(ElvUI)
	f:SetTemplate("Transparent")
	close:ClearAllPoints()
	close:SetPoint("TOPRIGHT", 2, 2)
	E:GetModule("Skins"):HandleCloseButton(close)
	for _, s in ipairs({ header, names, ms, pct, mem }) do
		s:FontTemplate() -- ElvUI's own font, size and outline
	end
	render()
end

-- Profiling slows every addon and survives relogs, so say when it is on.
f:RegisterEvent("PLAYER_LOGIN")
f:SetScript("OnEvent", function()
	-- done at login, not at file load: ElvUI loads after us unless the client has re-read our .toc
	if ElvUI then
		local S = unpack(ElvUI):GetModule("Skins")
		if S.Initialized then skin() else S:AddCallback("Autopsy", skin) end
	end
	if profiling() then
		print("Autopsy: CPU profiling is ON. /autopsy profile turns it off.")
	end
end)
