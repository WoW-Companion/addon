-- WoW Companion: the plan in the world map's right-hand panel, behind our round map button.
-- Approach: the client has no public way to add a content frame to its quest panel, so by default a child frame of
-- the panel (our own, never a client frame) is shown over the quest list's own rect while the plan is selected, and
-- hidden the moment another tab or the map's own controls change the view. If a client ever offers
-- QuestMapFrame:AddContentFrame + SetDisplayMode, that public pair is used instead ("native").
-- Display only: nothing here changes a client frame; every client call is guarded and unprotected.

local WC = WoWCompanion
local L = WC.L

local PAD, TOP_INSET, HEADER_H = 10, 12, 100 -- HEADER_H: the title, step, advice and zone rows that open the scrolling content
local ROW_MIN, ROW_PAD_T, ROW_PAD_B, ROW_GAP = 34, 6, 6, 2
local LINE_TITLE, LINE_SUB = 13, 11 -- a line's height when the client cannot measure the text
local SEL = { 0.45, 0.7, 1 } -- the selected step's accent (the current step stays gold)
local GOLD, DIM = { 1, 0.82, 0 }, { 0.55, 0.55, 0.55 }
WC.TAB_MODE = "WoWCompanionPlan"
-- The step circle in a plan row: a slim ring of PANEL_RING px round a PANEL_BADGE px disc; the text starts after it.
WC.PANEL_BADGE, WC.PANEL_RING, WC.PANEL_ICON = 19, 1.25, 12
WC.PANEL_LEFT, WC.PANEL_MARK_GAP = 6, 6 -- space left of the ring, and between the ring and the "!" / "?" mark
local TEXT_X = WC.PANEL_LEFT + WC.PANEL_BADGE + WC.PANEL_MARK_GAP + WC.PANEL_ICON + 3 -- inset, badge, gap, kind icon, gap
WC.PANEL_TEXT_X = TEXT_X
-- Pure: does a step number of n's digits fit inside the ring? (a digit of the small font is about 7 px wide)
function WC.BadgeNumberFits(n)
    local inner = WC.PANEL_BADGE - 2 * WC.PANEL_RING
    return #tostring(n) * 7 <= inner - 2
end
-- The scroll frame template the client's own quest list uses, so our plan's scroll bar is the client's; the older
-- panel scroll template when this build has no such template.
WC.SCROLL_TEMPLATE, WC.SCROLL_TEMPLATE_OLD = "ScrollFrameTemplate", "UIPanelScrollFrameTemplate"

-- Session state: whether our tab is selected, the last tab the player used (nil until one is), the zone filter the
-- player flipped (nil = follow the setting) and whether the Completed group is open.
WC.panelState = { selected = false, lastTab = nil, allZones = nil, zoneSeen = nil, doneOpen = false, selectedStep = nil }

-- ---------------------------------------------------------------- pure model

-- The sub-line under a row's title: the pick-up or turn-in giver, or the live objective.
function WC.StepSubLine(step)
    local detail = WC.PlanDetail(step)
    -- a row with no objective progress to show carries its entry's short why instead
    local why = WC.Setting("showWhy") and WC.QuestWhy(step.questID) or nil
    if step.kind == "pickup" or step.kind == "turnin" then
        if why then return why end
        local who = detail:gsub("^[Ff]rom%s+", ""):gsub("^[Tt]o%s+", "")
        if who == "" then return step.kind == "pickup" and L.PANEL_PICKUP or L.PANEL_TURNIN end
        return string.format(step.kind == "pickup" and L.PANEL_PICKUP_FROM or L.PANEL_TURNIN_TO, who)
    end
    local live = WC.PlanLiveText(step, detail ~= "" and detail or step.label or "")
    if why and not live:find("%d+/%d+") then return why end
    return live
end

-- A row's title: "[level] Quest title" (the client's title when it has one, else the plan's).
function WC.StepTitle(step)
    local title = (step.questID or 0) > 0 and WC.QuestTitle(step.questID) or nil
    title = title or (step.quest ~= "" and step.quest) or step.label or ""
    if step.level then return string.format("[%d] %s", math.floor(step.level), title) end
    return title
end

local KIND_ICON = { pickup = "pickup", turnin = "turnin", objective = "progress" }

-- The list the panel shows: { rows = {...}, done = {...} }. A row is { step, n, kind, icon, title, sub, isNext, done }.
-- opts: steps, done (set of step numbers), nextStep, mapID, allZones, showDone.
function WC.PanelModel(opts)
    local out = { rows = {}, done = {} }
    for _, s in ipairs(opts.steps or {}) do
        -- a locked follow-up is not an entry of its own: its unlocking turn-in carries a "then:" line instead
        if not WC.StepLocked(s) and (opts.allZones or not opts.mapID or s.map == opts.mapID) then
            local isDone = opts.done and opts.done[s.n] == true
            local row = { step = s, n = s.n, kind = s.kind, icon = KIND_ICON[s.kind] and WC.ICONS[KIND_ICON[s.kind]] or nil,
                title = WC.StepTitle(s), sub = WC.StepSubLine(s), isNext = opts.nextStep == s or (opts.nextStep ~= nil and opts.nextStep.live == true and opts.nextStep.n == s.n),
                done = isDone }
            local lines = s.shared and WC.SharedLines(s)
            if lines then
                row.title = lines.title
                local text = {}
                for _, sub in ipairs(lines.subs) do text[#text + 1] = sub.dim and ("|cff909090" .. sub.text .. "|r") or sub.text end
                row.sub, row.subs, row.parked = table.concat(text, "\n"), lines.subs, #lines.subs > 0 and lines.subs[#lines.subs].dim or nil
            end
            if not WC.HasPlace(s) and not (s.place and s.place ~= "") then
                row.sub = ((row.sub and row.sub ~= "") and (row.sub .. " ") or "") .. L.PLAN_LOCATION_UNKNOWN
            end
            if s.kind == "turnin" and not isDone and WC.StepUnready(s) then
                row.unready = true
                row.sub = WC.StepAfterText(s) or row.sub
            end
            if s.kind == "turnin" and not isDone then
                row.thenText = WC.ThenLine(s.questID)
                local info = row.thenText and WC.ThenInfo(s.questID)
                row.thenTip = info and string.format(L.UNLOCKS_TIP, (WC.StepTitle(s):gsub("^%[%d+%] ", ""))) or nil
            end
            row.isNew = not isDone and WC.StepIsNew(s) or false
            if isDone then
                if opts.showDone ~= false then out.done[#out.done + 1] = row end
            else
                out.rows[#out.rows + 1] = row
            end
        end
    end
    return out
end

-- The map side panel in the area view: the panel's area model (WC.AreaPanelModel, the one the map's badges and the main
-- panel's NOW / NEXT / THEN come from) as groups { area, letter, count, rows }, in route order. A row is the step view's row
-- with `n` the task's number in its area, as the map shows it. mapID limits the groups to areas on that map (nil: all).
function WC.AreaSideModel(mapID, pm, px, py)
    local A = WC.AreaPanelModel(pm, px, py, mapID)
    if not A then return nil end
    local list = {}
    if A.now then list[1] = { area = A.now.area, tasks = A.now.tasks, current = true, letter = A.now.letter } end
    for _, u in ipairs(A.upcoming) do list[#list + 1] = { area = u.area, tasks = u.tasks, letter = u.letter } end
    local out = { total = A.total, now = A.now, groups = {} }
    for _, g in ipairs(list) do
        local a = g.area
        if not mapID or a.map == mapID then
            local grp = { area = a, letter = g.letter, current = g.current, rows = {}, count = 0 }
            for _, t in ipairs(g.tasks) do
                if t.state ~= "skip" then
                    local task = t.task
                    local x, y = WC.AreaTaskLive(a, task)
                    local label = WC.AreaTaskText(task)
                    if label == "" then label = task.questIDs[1] and WC.QuestTitle(task.questIDs[1]) or "" end
                    local done = t.state == "done"
                    if not done then grp.count = grp.count + 1 end
                    local first = not done and not grp.hasNext
                    if first then grp.hasNext = true end
                    grp.rows[#grp.rows + 1] = { n = tostring(t.n), kind = task.kind, title = label, done = done, unready = t.state == "waiting",
                        isNext = grp.current == true and first,
                        step = { n = a.id .. ":" .. t.n, kind = task.kind, questID = task.questIDs[1] or 0, quest = label, label = label,
                            map = a.map, x = x or a.x, y = y or a.y, area = a.id } }
                end
            end
            out.groups[#out.groups + 1] = grp
        end
    end
    return out
end

-- The summed straight legs of the steps in yards, or nil when any leg's map has no real size from the client (the
-- header's "125 yd W" uses the same WC.PlanDistance and WC.MapYards).
function WC.PlanYards(steps)
    local total, prev = 0, nil
    for _, s in ipairs(steps or {}) do
        if prev and prev.map == s.map then
            local w, h
            if C_Map and C_Map.GetMapWorldSize then w, h = C_Map.GetMapWorldSize(s.map) end
            if not (type(w) == "number" and type(h) == "number" and w > 0 and h > 0) then return nil end
            local mw, mh = WC.MapYards(s.map)
            total = total + (WC.PlanDistance(prev.x, prev.y, s.x, s.y, mw, mh))
        end
        prev = s
    end
    return total
end

-- "23 stops", plus " · about 148 yd" only when the distance is known in yards.
function WC.PanelFooter(steps)
    local n = #(steps or {})
    local yd = WC.PlanYards(steps)
    if yd and yd > 0 then return string.format(L.PANEL_FOOTER_YD, n, math.floor(yd + 0.5)) end
    return string.format(L.PANEL_FOOTER, n)
end

-- A row's height from its measured lines (title, sub-line, "then:" line); a 0 line takes no room.
function WC.RowHeight(titleH, subH, thenH)
    local h = ROW_PAD_T + math.max(titleH or 0, 0) + ROW_PAD_B
    if (subH or 0) > 0 then h = h + ROW_GAP + subH end
    if (thenH or 0) > 0 then h = h + ROW_GAP + thenH end
    return math.max(ROW_MIN, h)
end

-- The header's strings: step counter, distance and direction to the next step, and the advice time.
function WC.PanelHeader()
    local p = WC.plan
    if not p then return { title = L.ADDON_NAME, step = "", dist = "", advice = "" } end
    local done, total = WC.PlanCounts()
    local step = WC.PlanNext()
    local h = { title = L.ADDON_NAME, advice = string.format(L.PANEL_ADVICE_TIME, WC.FormatClock(p.generated or 0)) }
    if WC.AreaViewOn() then -- "Area A of 5 · 949 yd NW": the area view counts areas, not steps
        local pm, px, py = WC.PlayerPos()
        local A = WC.AreaPanelModel(pm, px, py)
        if A and A.now then
            h.step = string.format(L.AREA_HEAD, A.now.letter, A.total)
            h.dist = A.now.distance and string.format(L.PANEL_DISTANCE, math.floor(A.now.distance + 0.5), A.now.dir) or L.PANEL_ELSEWHERE
            return h
        end
        h.step, h.dist = WC.PlanDoneText(total), ""
        return h
    end
    if not step then h.step, h.dist = WC.PlanDoneText(total), "" return h end
    h.step = string.format(step.hereFirst and L.HERE_FIRST or L.PANEL_STEP, WC.StepNumber(step), total)
    local mapID, px, py = WC.PlayerPos()
    if mapID == step.map and px then
        local d, dir = WC.PlanDistance(px, py, step.x, step.y, WC.MapYards(mapID))
        h.dist = string.format(L.PANEL_DISTANCE, math.floor(d + 0.5), dir)
    else
        h.dist = L.PANEL_ELSEWHERE
    end
    return h
end

-- The map the client currently shows, or nil.
local function shown_map()
    if WorldMapFrame and WorldMapFrame.GetMapID then
        local ok, id = pcall(WorldMapFrame.GetMapID, WorldMapFrame)
        if ok and tonumber(id) then return id end
    end
end

-- True when the list covers every zone: the player's choice this session, else the setting.
function WC.PanelAllZones()
    local st = WC.panelState
    local setting = WC.Setting("panelZone")
    if st.zoneSeen ~= setting then st.zoneSeen, st.allZones = setting, nil end
    if st.allZones ~= nil then return st.allZones end
    return setting == "all"
end

-- ---------------------------------------------------------------- row clicks

-- Where the map's view is, as fractions of the whole canvas: the visible fraction f (1 = the whole zone shows), and the
-- view's centre cx, cy. Nil when the client's scroll container cannot tell (then the map is never moved).
function WC.MapView(sc)
    if not sc then return nil end
    local fn = { "GetCanvasScale", "GetScaleForMinZoom", "GetNormalizedHorizontalScroll", "GetNormalizedVerticalScroll" }
    local v = {}
    for i, name in ipairs(fn) do
        if type(sc[name]) ~= "function" then return nil end
        local ok, r = pcall(sc[name], sc)
        if not (ok and tonumber(r)) then return nil end
        v[i] = tonumber(r)
    end
    if v[1] <= 0 or v[2] <= 0 then return nil end
    local f = math.min(1, v[2] / v[1])
    return { f = f, cx = f / 2 + v[3] * (1 - f), cy = f / 2 + v[4] * (1 - f) }
end

-- Where to pan so a step at (x, y) (0..1) is in view and the view stays inside the canvas; nil when it already is in
-- view (or the view is unknown, or the whole zone shows).
function WC.PanTargetFor(view, x, y)
    if not view or view.f >= 1 then return nil end
    local half = view.f / 2
    if math.abs(x - view.cx) <= half * 0.9 and math.abs(y - view.cy) <= half * 0.9 then return nil end
    local function clamp(v) return math.max(half, math.min(1 - half, v)) end
    return clamp(x), clamp(y)
end

-- Brings a step into view on the world map and pings its badge. The shown map is switched with SetMapID when the step
-- is on another one; on the same map the map moves only when the step is off-screen, and never past its own edges. Only
-- the map's public SetMapID and the scroll container's reads and SetPanTarget are used, each guarded.
function WC.CenterOnStep(step)
    local map = WorldMapFrame
    if map then
        if shown_map() ~= step.map then
            if map.SetMapID then pcall(map.SetMapID, map, step.map) end
        else
            local sc = map.ScrollContainer
            local tx, ty = WC.PanTargetFor(WC.MapView(sc), step.x / 100, step.y / 100)
            if tx and type(sc.SetPanTarget) == "function" then pcall(sc.SetPanTarget, sc, tx, ty) end
        end
    end
    if (step.questID or 0) > 0 then WC.PulseQuests({ [step.questID] = true }, 3) end
end

-- The way back: the map's default view (whole zone, centred).
function WC.ResetMapView()
    local map = WorldMapFrame
    local sc = map and map.ScrollContainer
    if not sc then return false end
    if type(sc.GetScaleForMinZoom) == "function" and type(sc.SetZoomTarget) == "function" then
        local ok, minz = pcall(sc.GetScaleForMinZoom, sc)
        if ok and tonumber(minz) then pcall(sc.SetZoomTarget, sc, minz) end
    end
    if type(sc.SetPanTarget) == "function" then pcall(sc.SetPanTarget, sc, 0.5, 0.5) end
    return true
end

-- True when every step of the plan that the list shows is on the shown map, so the zone switch would change nothing.
function WC.PanelSingleMap(steps, mapID)
    if not mapID then return false end
    local n = 0
    for _, s in ipairs(steps or {}) do
        if not WC.StepLocked(s) then
            n = n + 1
            if s.map ~= mapID then return false end
        end
    end
    return n > 0
end

local function zone_name(id)
    local ok, info = pcall(function() return C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(id) end)
    if ok and type(info) == "table" and type(info.name) == "string" and info.name ~= "" then return info.name end
    return "#" .. tostring(id)
end

-- The selected step (its row and map badge stay highlighted until another is clicked, the same one again, or the map
-- closes). Only the one step is selected, never the badge group it shares a spot with.
function WC.SelectStep(step)
    local st = WC.panelState
    local n = step and step.n or nil
    if n == nil or st.selectedStep == n then st.selectedStep = nil else st.selectedStep = n end
    WC.ApplySelection()
    return st.selectedStep
end

function WC.ClearSelectedStep()
    if WC.panelState.selectedStep ~= nil then
        WC.panelState.selectedStep = nil
        WC.ApplySelection()
    end
end

-- Paints the selected look on the panel's rows and map badges, without a redraw.
function WC.ApplySelection()
    local f = WC.mapPanel
    if f then
        for _, r in ipairs(f.rows) do
            if r.selBg then WC.ApplyRowSelection(r) end
        end
    end
    if WC.ApplyMapSelection then WC.ApplyMapSelection() end
end

function WC.ApplyRowSelection(r)
    local on = r.step ~= nil and r:IsShown() and r.step.n == WC.panelState.selectedStep
    r.selBg:SetShown(on)
    r.selBar:SetShown(on)
    r.badge.selRing:SetShown(on)
end

-- A click on a row: left selects the step and centres the map on it, right opens the detail card of its quest.
function WC.PanelRowClick(step, button)
    if button == "RightButton" then
        if (step.questID or 0) <= 0 then return "none" end
        WC.OpenCard(WC.MakeEntry("quest", "mp" .. step.questID, {}, { quest = step.questID, title = step.quest, level = step.level }))
        return "card"
    end
    WC.SelectStep(step)
    WC.CenterOnStep(step)
    return "center"
end

-- ---------------------------------------------------------------- frame

local function mp() return WC.mapPanel end

-- One row frame, built once and reused.
local function make_row(f, i)
    local r = CreateFrame("Button", nil, f.child)
    r:SetSize(f.rowWidth, ROW_MIN)
    r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    r.hl = r:CreateTexture(nil, "BACKGROUND")
    r.hl:SetAllPoints()
    r.hl:Hide()
    r.nextBg = r:CreateTexture(nil, "BACKGROUND")
    r.nextBg:SetAllPoints()
    r.nextBg:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 0.12)
    r.selBg = r:CreateTexture(nil, "BACKGROUND")
    r.selBg:SetAllPoints()
    r.selBg:SetColorTexture(SEL[1], SEL[2], SEL[3], 0.2)
    r.selBg:Hide()
    r.selBar = r:CreateTexture(nil, "ARTWORK")
    r.selBar:SetPoint("TOPLEFT", r, "TOPLEFT", 0, 0)
    r.selBar:SetPoint("BOTTOMLEFT", r, "BOTTOMLEFT", 0, 0)
    r.selBar:SetWidth(3)
    r.selBar:SetColorTexture(SEL[1], SEL[2], SEL[3], 1)
    r.selBar:Hide()
    r.badge = CreateFrame("Frame", nil, r)
    r.badge:SetSize(WC.PANEL_BADGE, WC.PANEL_BADGE)
    r.badge:SetPoint("LEFT", r, "LEFT", WC.PANEL_LEFT, 0)
    WC.BadgeParts(r.badge, WC.PANEL_RING, 8, "GameFontNormalSmall", 2)
    r.badge.glow:SetSize(WC.PANEL_BADGE + 6, WC.PANEL_BADGE + 6)
    r.badge.selRing = r.badge:CreateTexture(nil, "BACKGROUND")
    r.badge.selRing:SetTexture(WC.DISC or "Interface\\COMMON\\Indicator-Gray")
    r.badge.selRing:SetPoint("TOPLEFT", r.badge, "TOPLEFT", -2, 2)
    r.badge.selRing:SetPoint("BOTTOMRIGHT", r.badge, "BOTTOMRIGHT", 2, -2)
    r.badge.selRing:SetVertexColor(SEL[1], SEL[2], SEL[3], 1)
    r.badge.selRing:Hide()
    r.badge.notchBg:Hide()
    r.badge.mark:Hide()
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(WC.PANEL_ICON, WC.PANEL_ICON)
    r.icon:SetPoint("LEFT", r.badge, "RIGHT", WC.PANEL_MARK_GAP, 0)
    r.label = r:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    r.label:SetPoint("TOPLEFT", r, "TOPLEFT", TEXT_X, -ROW_PAD_T)
    r.label:SetJustifyH("LEFT")
    r.sub = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    r.sub:SetPoint("TOPLEFT", r.label, "BOTTOMLEFT", 0, -ROW_GAP)
    r.sub:SetJustifyH("LEFT")
    r.thenLine = r:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    r.thenLine:SetPoint("TOPLEFT", r.sub, "BOTTOMLEFT", 0, -ROW_GAP)
    r.thenLine:SetJustifyH("LEFT")
    for _, fs in ipairs({ r.label, r.sub, r.thenLine }) do
        if fs.SetWordWrap then fs:SetWordWrap(true) end
    end
    r.newTag = r:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    r.newTag:SetPoint("TOPRIGHT", r, "TOPRIGHT", -8, -ROW_PAD_T)
    r.newTag:SetTextColor(0.25, 0.9, 0.25)
    r.newTag:SetText(L.NEW_TAG)
    r.check = r:CreateTexture(nil, "OVERLAY")
    r.check:SetSize(14, 14)
    r.check:SetPoint("RIGHT", r, "RIGHT", -8, 0)
    r.check:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
    r.owner = f
    r:SetScript("OnEnter", function(self)
        if self.group then WC.HoverEnterRow(self) end
        if self.newTag:IsShown() and self.quest and WC.ClearNew(self.quest) then self.newTag:Hide() end -- hovering dismisses "New"
        if self.thenTip and GameTooltip then
            WC.TipOpen(GameTooltip, self, "ANCHOR_RIGHT")
            WC.TipLine(GameTooltip, self.thenTip, 1, 1, 1)
            GameTooltip:Show()
        end
    end)
    r:SetScript("OnLeave", function(self)
        WC.HoverLeaveRow()
        if self.thenTip and GameTooltip then GameTooltip:Hide() end
    end)
    r:SetScript("OnClick", function(self, button) if self.step then WC.PanelRowClick(self.step, button) end end)
    f.rows[i] = r
    return r
end

-- Fills one row frame from a model row and puts it at y.
local function fill_row(f, i, m, y)
    local r = f.rows[i] or make_row(f, i)
    r.step, r.top = m.step, y
    r.thenTip = m.thenTip
    r.thenLine:SetText(WC.SafeText(m.thenText or ""))
    r.thenLine:SetShown(m.thenText ~= nil)
    r.newTag:SetShown(m.isNew == true)
    r.quest = (m.step.questID or 0) > 0 and m.step.questID or nil
    r.group = r.quest and ("mp" .. r.quest) or nil
    r:ClearAllPoints()
    r:SetPoint("TOPLEFT", f.child, "TOPLEFT", 0, -y)
    r.badge.num:SetText(tostring(m.n))
    r.badge.num:SetTextColor(GOLD[1], GOLD[2], GOLD[3])
    if m.icon then r.icon:SetTexture(m.icon) r.icon:Show() else r.icon:Hide() end
    local tw = math.max(60, f.rowWidth - TEXT_X - 26) -- text clears the badge on the left and the check / New tag on the right
    for _, fs in ipairs({ r.label, r.sub, r.thenLine }) do fs:SetWidth(tw) end
    r.label:SetText(WC.SafeText(m.title))
    r.sub:SetText(WC.SafeText(m.sub or ""))
    local function line_h(fs, shown, fallback)
        if not shown then return 0 end
        local mh = fs.GetStringHeight and fs:GetStringHeight()
        return (type(mh) == "number" and mh > 0) and mh or fallback
    end
    local h = WC.RowHeight(line_h(r.label, true, LINE_TITLE), line_h(r.sub, (m.sub or "") ~= "", LINE_SUB),
        line_h(r.thenLine, m.thenText ~= nil, LINE_SUB))
    r.hh = h
    r:SetSize(f.rowWidth, h)
    r.thenLine:ClearAllPoints()
    r.thenLine:SetPoint("TOPLEFT", (m.sub or "") ~= "" and r.sub or r.label, "BOTTOMLEFT", 0, -ROW_GAP)
    r.nextBg:SetShown(m.isNext)
    r.check:SetShown(m.done)
    r.baseColor = (m.done or m.unready) and DIM or (m.isNext and { 1, 0.95, 0.6 } or GOLD)
    r.label:SetTextColor(r.baseColor[1], r.baseColor[2], r.baseColor[3])
    local dim = m.done or m.unready
    r.sub:SetTextColor(dim and DIM[1] or 0.85, dim and DIM[2] or 0.85, dim and DIM[3] or 0.85)
    r:Show()
    WC.ApplyRowHover(r)
    WC.ApplyRowSelection(r)
    return r
end

-- The steps the list is built from: for one map, the very steps the map's badges and the main panel's HERE use (route
-- steps, live steps, `later` stops, joined hunts), then the plan's other steps on it; for all zones, the plan's steps and
-- the live ones. Done steps ride along (the model files them under Completed).
function WC.PanelSteps(mapID, all)
    local p = WC.plan
    local steps, covered = {}, {}
    local function add(s) if not covered[s] then covered[s] = true steps[#steps + 1] = s end end
    if not all and mapID then
        for _, g in ipairs(WC.MapBadgeGroups(mapID)) do
            for _, s in ipairs(g.steps) do
                add(s)
                for _, j in ipairs(s.joined or {}) do covered[j] = true end
            end
        end
    end
    for _, s in ipairs(p.steps) do add(s) end
    if all then
        local have = {}
        for _, s in ipairs(p.steps) do have[(s.questID or 0) .. s.kind] = true end
        local extra = { unpack(p.live or {}) }
        for _, s in ipairs(WC.LiveTurnInSteps and WC.LiveTurnInSteps() or {}) do extra[#extra + 1] = s end
        for _, s in ipairs(extra) do
            if not (have[(s.questID or 0) .. s.kind] or WC.StepDismissed(s)) then add(s) end
        end
    end
    return steps
end

-- Redraws the list and header from the live plan. A no-op unless our tab is selected.
function WC.RefreshMapPanel()
    local f, st = mp(), WC.panelState
    if not (f and st.selected and f:IsShown()) then return end
    WC.UpdateMapPanelHeader()
    local p = WC.plan
    local single = WC.ZoneButtonDisabled()
    local all = WC.PanelAllZones() and not single
    f.zoneBtn:SetText(all and L.PANEL_ALL_ZONES or L.PANEL_THIS_MAP)
    if f.zoneBtn.SetEnabled then f.zoneBtn:SetEnabled(not single) end
    local fs = f.zoneBtn.GetFontString and f.zoneBtn:GetFontString()
    local tw = fs and fs.GetStringWidth and fs:GetStringWidth()
    f.zoneBtn:SetSize((type(tw) == "number" and tw > 0) and (tw + 24) or 90, 22) -- sized to its text, like the client's small buttons
    local sw = f.scroll.GetWidth and f.scroll:GetWidth() or 0
    if sw and sw > 0 then f.rowWidth = math.floor(sw) end
    f.child:SetWidth(f.rowWidth)
    local used = 0
    local y = HEADER_H
    local heads, lastMap = 0, nil
    f.zoneHeads = f.zoneHeads or {}
    local function put(m, grouped)
        if grouped and m.step.map ~= lastMap then
            lastMap = m.step.map
            heads = heads + 1
            local h = f.zoneHeads[heads]
            if not h then
                h = f.child:CreateFontString(nil, "OVERLAY", "GameFontNormal")
                f.zoneHeads[heads] = h
            end
            h:ClearAllPoints()
            h:SetPoint("TOPLEFT", f.child, "TOPLEFT", PAD + 4, -(y + 4))
            h:SetText(WC.SafeText(zone_name(lastMap)))
            h:SetTextColor(SEL[1], SEL[2], SEL[3])
            h:Show()
            y = y + 22
        end
        used = used + 1
        y = y + fill_row(f, used, m, y).hh
    end
    local side
    if p and WC.AreaViewOn() then
        local pm, px, py = WC.PlayerPos()
        side = WC.AreaSideModel(not all and shown_map() or nil, pm, px, py)
    end
    if side then
        local total = 0
        for _, g in ipairs(side.groups) do
            heads = heads + 1
            local h = f.zoneHeads[heads]
            if not h then
                h = f.child:CreateFontString(nil, "OVERLAY", "GameFontNormal")
                f.zoneHeads[heads] = h
            end
            h:ClearAllPoints()
            h:SetPoint("TOPLEFT", f.child, "TOPLEFT", PAD + 4, -(y + 4))
            h:SetText(WC.SafeText(string.format(L.AREA_GROUP, g.letter, g.area.name, g.count == 1 and L.AREA_TASKS_ONE or string.format(L.AREA_TASKS, g.count))))
            h:SetTextColor(SEL[1], SEL[2], SEL[3])
            h:Show()
            y = y + 22
            for _, m in ipairs(g.rows) do
                used = used + 1
                y = y + fill_row(f, used, m, y).hh
            end
            total = total + g.count
        end
        local empty = #side.groups == 0
        f.empty:SetShown(empty)
        f.empty:SetText(string.format(L.PANEL_EMPTY, L.PANEL_THIS_MAP))
        f.doneHead:Hide()
        f.footer:SetText(empty and "" or (total == 1 and L.AREA_TASKS_ONE or string.format(L.AREA_TASKS, total)))
    elseif p then
        local mapID = shown_map()
        local steps = WC.PanelSteps(mapID, all)
        local model = WC.PanelModel({ steps = steps, done = p.done, nextStep = WC.PlanNext(), mapID = mapID,
            allZones = all, showDone = WC.Setting("panelShowDone") })
        for _, m in ipairs(model.rows) do put(m, all) end
        local empty = #model.rows == 0 and #model.done == 0
        f.empty:SetShown(empty)
        f.empty:SetText(string.format(L.PANEL_EMPTY, L.PANEL_THIS_MAP))
        f.doneHead:SetShown(#model.done > 0)
        if #model.done > 0 then
            f.doneHead:SetText(string.format(L.PANEL_COMPLETED, #model.done))
            f.doneHead:ClearAllPoints()
            f.doneHead:SetPoint("TOPLEFT", f.child, "TOPLEFT", 4, -y - 4)
            y = y + 26
            if st.doneOpen then for _, m in ipairs(model.done) do put(m, false) end end
        end
        local listed = {}
        for _, m in ipairs(model.rows) do listed[#listed + 1] = m.step end
        f.footer:SetText(empty and "" or WC.PanelFooter(listed)) -- never under the empty message
    else
        f.empty:SetText(L.PANEL_NO_PLAN)
        f.empty:Show()
        f.doneHead:Hide()
        f.footer:SetText("")
    end
    for i = used + 1, #f.rows do f.rows[i]:Hide() end
    for i = heads + 1, #f.zoneHeads do f.zoneHeads[i]:Hide() end
    f.footer:ClearAllPoints()
    f.footer:SetPoint("TOPLEFT", f.child, "TOPLEFT", PAD + 4, -(y + 6))
    y = y + 24
    f.child:SetHeight(math.max(y + 8, 1))
    f.scrollRange = math.max(0, y + 8 - (f.scroll:GetHeight() or 0))
    if WC.HoverCheck then WC.HoverCheck() end
end

-- The header strings (distance changes as the player walks): called from the plan's tick.
function WC.UpdateMapPanelHeader()
    local f = mp()
    if not (f and WC.panelState.selected) then return end
    local h = WC.PanelHeader()
    f.title:SetText(WC.SafeText(h.title))
    f.stepText:SetText(WC.SafeText(h.step .. (h.dist ~= "" and (" · " .. h.dist) or "")))
    f.advice:SetText(WC.SafeText(h.advice))
    f.eye:SetAlpha(WC.PlanShownOnMap() and 1 or 0.4)
end

-- Coalesces redraws from bursts of map and quest events into one a moment later.
local pending = false
function WC.RefreshMapPanelSoon()
    if not (WC.mapPanel and WC.panelState.selected) then return end
    if not (C_Timer and C_Timer.After) then return WC.RefreshMapPanel() end
    if pending then return end
    pending = true
    C_Timer.After(0.1, function() pending = false; WC.RefreshMapPanel() end)
end

-- The client's content-area inset: the frame the client's own quest list is anchored to, inside the panel's border.
-- QuestMapFrame.ContentsAnchor when the client has it, else whatever the quest list's first anchor points at (when
-- that is not the panel itself), else the panel. Only client frames; nil without a panel.
function WC.MapInset()
    local col = QuestMapFrame
    if not col then return nil end
    local a = col.ContentsAnchor
    if type(a) == "table" and a.GetObjectType then return a end
    local q = QuestScrollFrame
    if type(q) == "table" and q.GetPoint then
        local _, rel = q:GetPoint(1)
        if type(rel) == "table" and rel ~= col and rel ~= q and rel ~= UIParent and rel.GetObjectType then return rel end
    end
    return col
end

-- The client's own quest list frame, whichever of QuestMapFrame.QuestsFrame or its scroll frame exists and is shown.
function WC.QuestListFrame()
    local col = QuestMapFrame
    if type(col) ~= "table" then return nil end
    local q = col.QuestsFrame
    if type(q) ~= "table" then return nil end
    local cands = { q, q.ScrollFrame }
    for _, c in ipairs(cands) do
        if type(c) == "table" and c.IsShown and c:IsShown() and c.GetObjectType then return c end
    end
    return nil
end


WC.PANEL_TOP_FALLBACK = 32 -- pixels below the quest-map frame's top when the client's quest list cannot be found

-- The client's own quest list scroll frame, wherever it is (shown or not): its rect is where the quest list goes
-- inside the side panel's border, and its anchors stay set while another tab is up. QuestMapFrame.QuestsFrame's
-- ScrollFrame, else the QuestScrollFrame global, else the QuestsFrame itself.
function WC.QuestScrollRect()
    local col = QuestMapFrame
    if type(col) ~= "table" then return nil end
    local q = col.QuestsFrame
    for _, c in ipairs({ type(q) == "table" and q.ScrollFrame or false, type(QuestScrollFrame) == "table" and QuestScrollFrame or false, type(q) == "table" and q or false }) do
        if type(c) == "table" and c.GetObjectType and c.GetNumPoints and c:GetNumPoints() > 0 then return c end
    end
    return nil
end

-- Fits the plan exactly over the client's quest list rect (QuestScrollFrame), where the quest list goes inside the side
-- panel's border; the title rows are inside that rect, scrolling with the plan. Only anchors of our own frame are
-- set. Without the quest list, a fixed margin inside the quest-map frame.
function WC.PlaceMapPanel()
    local f = WC.mapPanel
    if not f then return end
    local col = QuestMapFrame
    if not col then return end
    local rect = WC.QuestScrollRect()
    f:ClearAllPoints()
    if rect then
        f:SetPoint("TOPLEFT", rect, "TOPLEFT", 0, 0)
        f:SetPoint("BOTTOMRIGHT", rect, "BOTTOMRIGHT", 0, 0)
        f.top, f.inset = rect, rect
        return
    end
    f:SetPoint("TOPLEFT", col, "TOPLEFT", 9, -WC.PANEL_TOP_FALLBACK)
    f:SetPoint("BOTTOMRIGHT", col, "BOTTOMRIGHT", -9, 9)
    f.top, f.inset = col, WC.MapInset()
end

local function create_frame()
    local col = QuestMapFrame
    if WC.mapPanel or not col then return WC.mapPanel end
    local ok, f = pcall(CreateFrame, "Frame", "WoWCompanionMapPanel", col)
    if not ok or type(f) ~= "table" then return end
    f.rowWidth = 270
    f.rows = {}
    WC.mapPanel = f
    WC.PlaceMapPanel()
    if f.SetFrameLevel and col.GetFrameLevel then f:SetFrameLevel((col:GetFrameLevel() or 1) + 20) end
    f:EnableMouse(true) -- swallows clicks so they never reach the quest list underneath
    f.bg = f:CreateTexture(nil, "BACKGROUND") -- opaque, only inside the quest list's rect, so the list never shows through
    f.bg:SetAllPoints()
    f.bg:SetColorTexture(0.06, 0.05, 0.04, 1)
    -- the client's own scroll frame template: its scroll bar stands where the quest list's bar does
    local sok, sc = pcall(CreateFrame, "ScrollFrame", "WoWCompanionMapPanelScroll", f, WC.SCROLL_TEMPLATE)
    if sok and type(sc) == "table" then
        f.scrollTemplate = WC.SCROLL_TEMPLATE
    else
        sc = CreateFrame("ScrollFrame", "WoWCompanionMapPanelScroll", f, WC.SCROLL_TEMPLATE_OLD)
        f.scrollTemplate = WC.SCROLL_TEMPLATE_OLD
    end
    f.scroll = sc
    f.scroll:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
    f.scroll:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 0, 0)
    f.child = CreateFrame("Frame", nil, f.scroll)
    f.child:SetSize(f.rowWidth, 1)
    f.scroll:SetScrollChild(f.child)
    -- the header rows are the first rows of the scrolling content, in the client's header font
    f.title = f.child:CreateFontString(nil, "OVERLAY", _G.QuestFont_Huge and "QuestFont_Huge" or "GameFontNormalLarge")
    f.title:SetPoint("TOPLEFT", f.child, "TOPLEFT", PAD + 4, -TOP_INSET)
    f.stepText = f.child:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    f.stepText:SetPoint("TOPLEFT", f.title, "BOTTOMLEFT", 0, -5)
    f.advice = f.child:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    f.advice:SetPoint("TOPLEFT", f.stepText, "BOTTOMLEFT", 0, -4)
    f.eye = CreateFrame("Button", "WoWCompanionMapPanelEye", f.child)
    f.eye:SetSize(22, 22)
    f.eye:SetPoint("TOPRIGHT", f.child, "TOPRIGHT", -PAD, -TOP_INSET + 2)
    f.eye.tex = f.eye:CreateTexture(nil, "ARTWORK")
    f.eye.tex:SetAllPoints()
    f.eye.tex:SetTexture("Interface\\Icons\\INV_Misc_Eye_01")
    f.eye:SetScript("OnClick", function() WC.TogglePlan("map"); WC.UpdateMapPanelHeader() end)
    f.eye:SetScript("OnEnter", function(self)
        WC.TipOpen(GameTooltip, self, "ANCHOR_LEFT")
        WC.TipLine(GameTooltip, L.TIP_PANEL_EYE, 1, 1, 1)
        GameTooltip:Show()
    end)
    f.eye:SetScript("OnLeave", function() GameTooltip:Hide() end)
    f.zoneBtn = CreateFrame("Button", "WoWCompanionMapPanelZone", f.child, "UIPanelButtonTemplate")
    f.zoneBtn:SetSize(90, 22)
    f.zoneBtn:SetPoint("TOPLEFT", f.advice, "BOTTOMLEFT", 0, -6)
    f.zoneBtn:SetScript("OnClick", function() WC.ToggleMapPanelZones() end)
    f.zoneBtn:SetScript("OnEnter", function(self)
        WC.TipOpen(GameTooltip, self, "ANCHOR_RIGHT")
        WC.TipLine(GameTooltip, WC.ZoneButtonTip(), 1, 1, 1)
        GameTooltip:Show()
    end)
    f.zoneBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)
    f.wholeBtn = CreateFrame("Button", "WoWCompanionMapPanelWhole", f.child, "UIPanelButtonTemplate")
    f.wholeBtn:SetSize(90, 22)
    f.wholeBtn:SetText(L.PANEL_WHOLE_ZONE)
    f.wholeBtn:SetPoint("LEFT", f.zoneBtn, "RIGHT", 6, 0)
    f.wholeBtn:SetScript("OnClick", function() WC.ResetMapView() end)
    f.wholeBtn:SetScript("OnEnter", function(self)
        WC.TipOpen(GameTooltip, self, "ANCHOR_RIGHT")
        WC.TipLine(GameTooltip, L.TIP_PANEL_WHOLE_ZONE, 1, 1, 1)
        GameTooltip:Show()
    end)
    f.wholeBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)
    f.empty = f.child:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    f.empty:SetPoint("TOPLEFT", f.child, "TOPLEFT", 4, -HEADER_H - 8)
    f.empty:SetWidth(f.rowWidth - 8)
    f.empty:SetJustifyH("LEFT")
    f.doneHead = CreateFrame("Button", "WoWCompanionMapPanelDone", f.child)
    f.doneHead:SetSize(f.rowWidth - 8, 20)
    f.doneHead:SetNormalFontObject("GameFontNormal")
    f.doneHead:SetScript("OnClick", function() WC.panelState.doneOpen = not WC.panelState.doneOpen; WC.RefreshMapPanel() end)
    f.footer = f.child:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    f:Hide()
    WC.mapPanel = f
    return f
end

-- Every frame and texture of ours inside the pane. Hiding the plan hides all of them (nothing of ours is left
-- showing over the client's quest list); showing it brings the fixed ones back (rows and the list's own pieces are
-- shown by the redraw).
local function panel_parts(f)
    local t = { f.bg, f.scroll, f.child, f.title, f.stepText, f.advice, f.eye, f.zoneBtn, f.wholeBtn, f.empty, f.doneHead, f.footer }
    for _, r in ipairs(f.rows or {}) do t[#t + 1] = r end
    return t
end

function WC.HideMapPanelParts(f)
    f = f or WC.mapPanel
    if not f then return end
    for _, p in ipairs(panel_parts(f)) do if p.Hide then p:Hide() end end
    f:Hide()
end

function WC.ShowMapPanelParts(f)
    f = f or WC.mapPanel
    if not f then return end
    for _, p in ipairs({ f.bg, f.scroll, f.child, f.title, f.stepText, f.advice, f.eye, f.zoneBtn, f.wholeBtn, f.footer }) do
        if p.Show then p:Show() end
    end
end

-- True when the zone switch has nothing to switch: every step of the plan is on the shown map.
function WC.ZoneButtonDisabled()
    return WC.plan ~= nil and WC.PanelSingleMap(WC.plan.steps, shown_map())
end

-- What the zone button's tooltip says for its current state.
function WC.ZoneButtonTip()
    if WC.ZoneButtonDisabled() then return L.TIP_PANEL_ZONE_SINGLE end
    return WC.PanelAllZones() and L.TIP_PANEL_ZONE_ALL or L.TIP_PANEL_ZONE_THIS
end

-- Flips the zone filter for the session (the setting itself is the starting point).
function WC.ToggleMapPanelZones()
    local st = WC.panelState
    if WC.ZoneButtonDisabled() then return end
    st.allZones = not WC.PanelAllZones()
    WC.RefreshMapPanel()
end

-- ---------------------------------------------------------------- tab select and deselect

-- "native" when the client offers the public content-frame pair, else "overlay".
function WC.PanelBackend()
    local col = QuestMapFrame
    if col and type(col.AddContentFrame) == "function" and type(col.SetDisplayMode) == "function" then return "native" end
    return "overlay"
end

-- ---------------------------------------------------------------- the side panel (the quest log's own)

local function in_combat()
    return (InCombatLockdown and InCombatLockdown()) or WC.inCombat == true
end

-- "small" or "full": the client's own maximized state of the world map ("full" when it cannot say).
function WC.MapSizeMode()
    local map = WorldMapFrame
    if type(map) ~= "table" then return "full" end
    local v = map.isMaximized
    if type(map.IsMaximized) == "function" then
        local ok, r = pcall(map.IsMaximized, map)
        if ok then v = r end
    end
    if v == false then return "small" end
    return "full"
end

-- True while the quest-log side panel is open.
function WC.SidePanelOpen()
    local col = QuestMapFrame
    return type(col) == "table" and col.IsShown and col:IsShown() and true or false
end

-- Calls the client's own public open or close of the quest log's side panel. Each way is tried in turn until the pane
-- is in the wanted state; none of them hides a client frame. Returns the name of the call that worked, else nil.
-- Closing prefers the very call the client's quest-pane toggle makes (the map's toggle method, else a click on the
-- toggle's close button), since that is the one that also puts the map back to its narrow layout.
local function map_method(name)
    if type(WorldMapFrame) == "table" and type(WorldMapFrame[name]) == "function" then
        return function() return WorldMapFrame[name](WorldMapFrame) end
    end
end
local function toggle_click()
    local ct = WC.ClientToggle and WC.ClientToggle()
    local b = ct and ct.close
    if type(b) == "table" and type(b.Click) == "function" and (not b.IsShown or b:IsShown()) then
        return function() return b:Click() end
    end
end
local function global_fn(name)
    if type(_G[name]) == "function" then return function() return _G[name]() end end
end
local function client_side_call(which)
    local ways
    if which == "open" then
        ways = { { "HandleUserActionOpenQuestLog", map_method("HandleUserActionOpenQuestLog") },
            { "QuestMapFrame_Open", global_fn("QuestMapFrame_Open") } }
    else
        ways = { { "HandleUserActionToggleSidePanel", map_method("HandleUserActionToggleSidePanel") },
            { "SidePanelToggle.CloseButton:Click", toggle_click() },
            { "HandleUserActionCloseQuestLog", map_method("HandleUserActionCloseQuestLog") },
            { "QuestMapFrame_Close", global_fn("QuestMapFrame_Close") } }
    end
    for _, w in ipairs(ways) do
        if w[2] and pcall(w[2]) and (WC.SidePanelOpen() == (which == "open")) then return w[1] end
    end
    return nil
end

local function map_width()
    local m = WorldMapFrame
    if type(m) == "table" and type(m.GetWidth) == "function" then
        local ok, w = pcall(m.GetWidth, m)
        if ok and type(w) == "number" then return w end
    end
end

-- Opens the side panel for our plan on the small map; remembers that we did. In combat it waits until combat ends.
function WC.OpenSidePanel()
    local st = WC.panelState
    st.wantClose = nil
    if WC.SidePanelOpen() then return "open" end
    if in_combat() then st.wantOpen = true return "deferred" end
    st.wantOpen = nil
    st.opening = true
    local ok = client_side_call("open")
    if not ok and not WC.SidePanelOpen() and QuestMapFrame and QuestMapFrame.Show then pcall(QuestMapFrame.Show, QuestMapFrame) end -- a build with no open call
    st.opening = false
    if WC.SidePanelOpen() then st.weOpened = true end
    return "opened"
end

-- Closes the side panel only if we opened it.
function WC.CloseSidePanel()
    local st = WC.panelState
    st.wantOpen = nil
    if not st.weOpened then
        st.lastHide = { weOpened = false, call = "none", widthBefore = map_width(), widthAfter = map_width(), closed = not WC.SidePanelOpen() }
        return "kept"
    end
    if not WC.SidePanelOpen() then st.weOpened = false return "kept" end
    if in_combat() then st.wantClose = true return "deferred" end
    st.wantClose = nil
    st.opening = true
    local before = map_width()
    local used = client_side_call("close") -- never a Hide of a client frame, never a size set here
    st.opening = false
    st.weOpened = false
    st.lastHide = { weOpened = true, call = used or "none", widthBefore = before, widthAfter = map_width(), closed = not WC.SidePanelOpen() }
    return "closed"
end

-- Combat ended: the open or close that was waiting runs now.
function WC.SidePanelCombatEnded()
    local st = WC.panelState
    if st.wantOpen and st.selected then
        WC.OpenSidePanel()
        if st.selected then WC.SelectMapPanel(true) end
    elseif st.wantClose and not st.selected then
        WC.CloseSidePanel()
    end
    st.wantOpen, st.wantClose = nil, nil
    if WC.PlaceMapTab then WC.PlaceMapTab() end
end

-- Selects or deselects our tab's panel. by == "client" means another tab did it, so nothing is asked of the client.
function WC.SelectMapPanel(on, by)
    local st = WC.panelState
    local f = create_frame()
    if not f then return false end
    on = on and true or false
    if on == st.selected and f:IsShown() == on and not (on and st.wantOpen) then return on end
    local native = WC.PanelBackend() == "native"
    if native and not f.registered then
        f.registered = pcall(QuestMapFrame.AddContentFrame, QuestMapFrame, f, WC.TAB_MODE) and true or false
        native = f.registered
    end
    if on then
        WC.OpenSidePanel() -- the client's own way (the same on either map size); remembers that we opened it
    end
    st.selected = on
    st.lastTab = on and "plan" or "other"
    if native and by ~= "client" then
        if on then
            st.prevMode = QuestMapFrame.displayMode
            st.opening = true
            pcall(QuestMapFrame.SetDisplayMode, QuestMapFrame, WC.TAB_MODE)
            st.opening = false
        elseif st.prevMode ~= nil then
            pcall(QuestMapFrame.SetDisplayMode, QuestMapFrame, st.prevMode)
        end
    end
    if on then
        if not native then f:Show() end
        WC.ShowMapPanelParts(f)
        WC.RefreshMapPanel()
    else
        WC.HideMapPanelParts(f) -- always: even where the client's display-mode call left our frame up
        if by ~= "client" then WC.CloseSidePanel() else st.weOpened = false end
        -- the pane stays open (the player had it): the client's quest list shows again
        local qf = not st.weOpened and WC.SidePanelOpen() and QuestMapFrame.QuestsFrame or nil
        if qf and qf.Show and not (qf.IsShown and qf:IsShown()) then pcall(qf.Show, qf) end
    end
    if WC.PlaceMapPanel then WC.PlaceMapPanel() end
    WC.RefreshMapTab()
    if WC.PlaceMapTab then WC.PlaceMapTab() end
    if WC.RecordMapGeometry then WC.RecordMapGeometry() end
    return on
end

function WC.ToggleMapPanel()
    return WC.SelectMapPanel(not WC.panelState.selected)
end

-- On map open: the session's last tab wins; with none yet, the open-on-our-tab setting decides.
function WC.ApplyMapTabState()
    if not WC.mapRound then return end
    local st = WC.panelState
    local want = st.lastTab == "plan" or (st.lastTab == nil and WC.Setting("panelOpenOnTab") == true)
    if want or st.selected then WC.SelectMapPanel(want) end
end

-- Another tab or the map's own controls changed the view: ours deselects.
local function client_changed()
    if WC.panelState.opening then return end -- our own call to the client's open or close
    if WC.panelState.selected then WC.SelectMapPanel(false, "client") end
end

local hooked = {}
-- Hooks the client's display-mode method (after it runs) and each sibling tab's click, once each; every hook only
-- hides our own frame.
function WC.HookClientTabs()
    local col = QuestMapFrame
    if not col then return end
    if not hooked.mode and hooksecurefunc and type(col.SetDisplayMode) == "function" then
        hooked.mode = pcall(hooksecurefunc, col, "SetDisplayMode", function(_, mode)
            WC.PlaceMapTab()
            if mode ~= WC.TAB_MODE then client_changed() end
        end)
    end
    -- the player's own use of the client's pane toggle: we no longer own the pane's state
    local function player_toggled()
        if not WC.panelState.opening then WC.panelState.weOpened = false end
    end
    if not hooked.toggle and hooksecurefunc and type(WorldMapFrame) == "table"
        and type(WorldMapFrame.HandleUserActionToggleSidePanel) == "function" then
        hooked.toggle = pcall(hooksecurefunc, WorldMapFrame, "HandleUserActionToggleSidePanel", player_toggled)
    end
    local ct = WC.ClientToggle and WC.ClientToggle()
    if ct then
        for _, b in ipairs({ ct.open or false, ct.close or false }) do
            if b and not hooked[b] and b.HookScript then hooked[b] = pcall(b.HookScript, b, "OnClick", player_toggled) end
        end
    end
    if not col.GetChildren then return end
    for _, c in ipairs({ col:GetChildren() }) do
        if c ~= WC.mapRound and c ~= WC.mapPanel and not hooked[c] and c.HookScript and c.IsShown and c:IsShown()
            and (c:GetWidth() or 0) > 0 and (c:GetWidth() or 0) <= 80 and (c:GetHeight() or 0) <= 80 then
            hooked[c] = pcall(c.HookScript, c, "OnClick", client_changed)
        end
    end
end

-- ---------------------------------------------------------------- the plan tab (lower right, above the client's toggle)

WC.PLAN_TAB_GAP = 3 -- pixels between our tab and the client's toggle
WC.PLAN_PANE_GAP = 4 -- pixels between our tab and the pane's left edge (full-size map)
WC.PLAN_TAB_SIZE = { 32, 32 } -- used when the client's toggle cannot be measured

-- The client's quest-pane toggle: { frame, open, close } where open and close are its two buttons; nil when this build
-- has none. Read only.
function WC.ClientToggle()
    local map = WorldMapFrame
    local t = type(map) == "table" and map.SidePanelToggle or nil
    if type(t) ~= "table" then return nil end
    return { frame = t, open = t.OpenButton, close = t.CloseButton }
end

-- Copies the art of one of the client's buttons (atlas, else texture) onto ours for the given state. Guarded.
local function copy_art(src, dst, getter, setterAtlas, setterTex)
    if type(src) ~= "table" or type(src[getter]) ~= "function" then return end
    local ok, tex = pcall(src[getter], src)
    if not ok or type(tex) ~= "table" then return end
    local atlas = type(tex.GetAtlas) == "function" and tex:GetAtlas() or nil
    if atlas and type(dst[setterAtlas]) == "function" then
        pcall(dst[setterAtlas], dst, atlas)
    elseif type(tex.GetTexture) == "function" and type(dst[setterTex]) == "function" then
        local path = tex:GetTexture()
        if path then pcall(dst[setterTex], dst, path) end
    end
end

-- Gives our tab the art of the client's button for `state` ("open" while the pane is open, "closed" otherwise).
function WC.ApplyPlanTabArt(b, state)
    local ct = WC.ClientToggle()
    if not ct then return end
    local src = state == "open" and ct.close or ct.open
    if type(src) ~= "table" then return end
    copy_art(src, b, "GetNormalTexture", "SetNormalAtlas", "SetNormalTexture")
    copy_art(src, b, "GetPushedTexture", "SetPushedAtlas", "SetPushedTexture")
    copy_art(src, b, "GetHighlightTexture", "SetHighlightAtlas", "SetHighlightTexture")
    if src.GetSize then
        local w, h = src:GetSize()
        if tonumber(w) and tonumber(h) and w > 0 and h > 0 then b:SetSize(w, h) end
    end
end

-- True while our plan is the thing showing in an open side pane.
function WC.PlanTabOn()
    return WC.panelState.selected == true and WC.SidePanelOpen()
end

function WC.RefreshPlanTab()
    local b = WC.planTab
    if not b then return end
    local state = WC.PlanTabOn() and "open" or "closed"
    if WC.openMapMenuState ~= state then
        WC.openMapMenuState = state
        WC.RefreshOpenMapMenu()
    end
    if b.artState ~= state then
        b.artState = state
        WC.ApplyPlanTabArt(b, state)
    end
end

local function plan_tab_tooltip(owner)
    WC.TipOpen(GameTooltip, owner, "ANCHOR_LEFT")
    WC.TipLine(GameTooltip, WC.L.TIP_PLAN_TAB, 1, 1, 1)
    if WC.panelState.wantOpen or WC.panelState.wantClose then WC.TipLine(GameTooltip, WC.L.TIP_MAP_DEFERRED, 1, 1, 1) end
    GameTooltip:Show()
end

-- A click on our tab: shows or hides our plan in the side pane (opening the pane the client's way first).
function WC.PlanTabClick()
    if WC.panelState.selected and not WC.SidePanelOpen() and not (WC.panelState.wantOpen) then
        WC.SelectMapPanel(false) -- stale selection with the pane closed: start again
    end
    WC.ToggleMapPanel()
    WC.RefreshPlanTab()
end

local function create_plan_tab()
    if WC.planTab then return WC.planTab end
    if type(WorldMapFrame) ~= "table" or type(CreateFrame) ~= "function" then return nil end
    local ok, b = pcall(CreateFrame, "Button", "WoWCompanionPlanTab", WorldMapFrame)
    if not ok or type(b) ~= "table" then return nil end
    b:SetSize(WC.PLAN_TAB_SIZE[1], WC.PLAN_TAB_SIZE[2])
    b:RegisterForClicks("LeftButtonUp") -- our own hit rect only; a click never reaches a frame under the tab
    if b.EnableMouse then b:EnableMouse(true) end
    b.icon = b:CreateTexture(nil, "OVERLAY") -- ours, where the client's toggle has its "?"
    b.icon:SetSize(16, 16)
    b.icon:SetPoint("CENTER", b, "CENTER", 0, 0)
    b.icon:SetTexture(WC.ICON)
    b:SetScript("OnClick", function() WC.PlanTabClick() end)
    b:SetScript("OnEnter", plan_tab_tooltip)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    WC.planTab = b
    return b
end

-- Pure: do two rects { left, right, top, bottom } (screen y up) overlap? A missing rect never overlaps.
function WC.RectsOverlap(a, b)
    if type(a) ~= "table" or type(b) ~= "table" then return false end
    return a.left < b.right and b.left < a.right and a.bottom < b.top and b.bottom < a.top
end

local function rect_of_frame(f)
    if type(f) ~= "table" or not f.GetLeft or not f.GetRight or not f.GetTop or not f.GetBottom then return nil end
    local l, r, t, b = f:GetLeft(), f:GetRight(), f:GetTop(), f:GetBottom()
    if not (tonumber(l) and tonumber(r) and tonumber(t) and tonumber(b)) then return nil end
    return { left = l, right = r, top = t, bottom = b }
end

local function frame_visible(f)
    if type(f) ~= "table" then return false end
    if f.IsVisible then return f:IsVisible() and true or false end
    return f.IsShown and f:IsShown() and true or false
end

-- The client's toggle button that is showing now (its close button while the pane is open, else its open button), or nil.
local function shown_toggle_button(ct)
    if not ct then return nil end
    for _, b in ipairs({ ct.close or false, ct.open or false }) do
        if type(b) == "table" and frame_visible(b) then return b end
    end
    return nil
end

-- A frame level above the side pane and everything in it, so nothing of the client's covers our tab.
local function plan_tab_level(b)
    local top = (b.GetFrameLevel and b:GetFrameLevel()) or 1
    for _, f in ipairs({ QuestMapFrame, WC.mapPanel }) do
        if type(f) == "table" and f.GetFrameLevel then
            local l = f:GetFrameLevel()
            if tonumber(l) and l + 10 > top then top = l + 10 end
        end
    end
    return top
end

WC.CORNER_ZONE = 140 -- px from the container's lower right: another addon's button this close is a neighbour
WC.CORNER_GAP = 4 -- px left between our tab and a neighbour
WC.CORNER_BUTTON_MAX = 80 -- a frame larger than this is not a button
-- OpenMap's own button, found by its frame when it is loaded (its names; anything else is found by its rect).
WC.OPENMAP_FRAMES = { "OpenMapButton", "OpenMapToggleButton", "OpenMapMapButton", "OpenMap_Button", "OpenMapFrame" }

-- Pure: how far (px, 0 or more) our tab must move left from the corner so it meets none of `others` (rects { left,
-- right, top, bottom }, screen y up). `corner` = { right, bottom } of the container, `size` = { w, h } of the tab. It
-- steps left past each rect it would cover, in turn, so a row of neighbours is cleared too.
function WC.CornerShift(corner, size, others, gap)
    if type(corner) ~= "table" or type(size) ~= "table" or not (tonumber(corner.right) and tonumber(corner.bottom)) then return 0 end
    gap = gap or WC.CORNER_GAP
    local dx = 0
    for _ = 1, #(others or {}) + 1 do
        local mine = { left = corner.right - dx - size[1], right = corner.right - dx, bottom = corner.bottom, top = corner.bottom + size[2] }
        local hit
        for _, o in ipairs(others or {}) do
            if WC.RectsOverlap(mine, o) and (not hit or o.left < hit.left) then hit = o end
        end
        if not hit then return dx end
        dx = corner.right - hit.left + gap
    end
    return dx
end

-- The shown, button-sized frames of other addons near the container's lower right, as rects: the children of the map and
-- of its container, and OpenMap's own button by its frame name.
function WC.CornerNeighbours(parent, mine)
    local out, seen = {}, {}
    local cr, cb = WC.GeoNum(parent, "GetRight"), WC.GeoNum(parent, "GetBottom")
    if not (cr and cb) then return out, nil end
    local function consider(f, named)
        if type(f) ~= "table" or seen[f] or f == mine or f == WC.mapRound or f == WC.mapPanel or f == WC.planTab then return end
        seen[f] = true
        if not (f.IsShown and f:IsShown()) then return end
        local r = rect_of_frame(f)
        if not r then return end
        local w, h = r.right - r.left, r.top - r.bottom
        if w <= 0 or h <= 0 or w > WC.CORNER_BUTTON_MAX or h > WC.CORNER_BUTTON_MAX then return end
        if r.right >= cr - WC.CORNER_ZONE and r.bottom <= cb + WC.CORNER_ZONE then
            out[#out + 1] = r
            if named then WC.openMapSeen = true end
        end
    end
    WC.openMapSeen = false
    for _, name in ipairs(WC.OPENMAP_FRAMES) do consider(_G[name], true) end
    for _, owner in ipairs({ parent, WorldMapFrame }) do
        if type(owner) == "table" and owner.GetChildren then
            for _, c in ipairs({ owner:GetChildren() }) do consider(c, false) end
        end
    end
    return out, { right = cr, bottom = cb }
end

-- OpenMap (OpenMapAPI, major 1, version 5 or later) draws its own button and starred favourites as tabs on the map's
-- inside edge: its rail. Its frames have no names, so the rail is found by geometry.
WC.RAIL_EDGE_TOL = 10 -- px: a tab this close to an edge of the map sits on that edge
WC.RAIL_TAB_MIN, WC.RAIL_TAB_MAX = 14, 64 -- px: the size of a tab on the rail (the OpenMap tab is 40 by 42, a favourite 32 by 34)
WC.RAIL_GAP = 3 -- px between our tab and the end of the rail, the rail's own gap
WC.RAIL_SCAN_MAX = 400 -- frames looked at in one scan
WC.RAIL_KIDS_MAX = 40 -- a frame with more children than this holds pins, not tabs

function WC.OpenMapOn()
    local api = rawget(_G, "OpenMapAPI")
    return type(api) == "table" and api.major == 1 and (tonumber(api.version) or 0) >= 5
end

-- Pure: which edge of rect `box` the rect `r` sits on ("right", "left", "top", "bottom"), or nil when none or when it is
-- not inside the box.
function WC.RailEdgeOf(box, r)
    local tol = WC.RAIL_EDGE_TOL
    if not (box and r) or r.left < box.left - tol or r.right > box.right + tol or r.bottom < box.bottom - tol or r.top > box.top + tol then return nil end
    local best, bd
    for edge, d in pairs({ right = box.right - r.right, left = r.left - box.left, top = box.top - r.top, bottom = r.bottom - box.bottom }) do
        if math.abs(d) <= tol and (not bd or math.abs(d) < bd) then best, bd = edge, math.abs(d) end
    end
    return best
end

-- The rail's tabs on the map's edges as rects { left, right, top, bottom, edge }: shown, mouse-enabled, tab-sized frames
-- of the map and of its container (and the frames they hold, a few levels down) that are not ours.
function WC.OpenMapRail(parent)
    local out = {}
    local box = rect_of_frame(parent)
    if not box then return out end
    local seen, looked = {}, 0
    local function walk(f, depth)
        if type(f) ~= "table" or seen[f] or looked >= WC.RAIL_SCAN_MAX then return end
        seen[f] = true
        looked = looked + 1
        if f == WC.planTab or f == WC.mapRound or f == WC.mapPanel or f == parent or not (f.IsShown and f:IsShown()) then return end
        local r = rect_of_frame(f)
        if r and f.IsMouseEnabled and f:IsMouseEnabled() then
            local w, h = r.right - r.left, r.top - r.bottom
            if w >= WC.RAIL_TAB_MIN and h >= WC.RAIL_TAB_MIN and w <= WC.RAIL_TAB_MAX and h <= WC.RAIL_TAB_MAX then
                r.edge = WC.RailEdgeOf(box, r)
                if r.edge then out[#out + 1] = r end
            end
        end
        if depth < 3 and f.GetChildren and select("#", f:GetChildren()) <= WC.RAIL_KIDS_MAX then
            for _, c in ipairs({ f:GetChildren() }) do walk(c, depth + 1) end
        end
    end
    for _, owner in ipairs({ parent, WorldMapFrame }) do
        if type(owner) == "table" and owner.GetChildren then
            for _, c in ipairs({ owner:GetChildren() }) do walk(c, 1) end
        end
    end
    return out
end

-- A string that changes when a rail tab moves, appears or goes (the column watch compares it).
function WC.RailSig(rail)
    local parts = {}
    for _, r in ipairs(rail or {}) do parts[#parts + 1] = string.format("%s%d,%d,%d,%d", r.edge or "", r.left + 0.5, r.bottom + 0.5, r.right + 0.5, r.top + 0.5) end
    table.sort(parts)
    return table.concat(parts, ";")
end

-- Pure: where our tab goes on the right edge past the end of the rail there. `box` = the map's rect, `tabs` = the rail's
-- tabs on the right edge, `size` = { w, h }. It goes flush past the end of the rail that has more room, or past the other
-- end when it does not fit there. Returns the offset { x, y } of our lower right from the map's lower right, or nil.
function WC.RailSpot(box, tabs, size, gap)
    if type(box) ~= "table" or type(size) ~= "table" or not tabs or #tabs == 0 then return nil end
    gap = gap or WC.RAIL_GAP
    local lo, hi, right
    for _, t in ipairs(tabs) do
        lo = (not lo or t.bottom < lo) and t.bottom or lo
        hi = (not hi or t.top > hi) and t.top or hi
        right = (not right or t.right > right) and t.right or right
    end
    local aboveY, belowY = hi + gap, lo - gap - size[2]
    local fitsAbove, fitsBelow = aboveY + size[2] <= box.top, belowY >= box.bottom
    local y
    if fitsAbove and (not fitsBelow or box.top - hi >= lo - box.bottom) then y = aboveY
    elseif fitsBelow then y = belowY end
    if not y then return nil end
    return { x = right - box.right, y = y - box.bottom }
end

-- The OpenMap rail as shown now, and what comes of it: the rects on every edge, and the spot on the right edge's rail.
local function rail_state(parent, size)
    if not WC.OpenMapOn() then return {}, nil end
    local ok, rail = pcall(WC.OpenMapRail, parent)
    if not ok or type(rail) ~= "table" then return {}, nil end
    local right = {}
    for _, r in ipairs(rail) do if r.edge == "right" then right[#right + 1] = r end end
    return rail, WC.RailSpot(rect_of_frame(parent), right, size)
end

-- Joins OpenMap's menu once (so a player can star our plan button onto its rail) and listens for its map changes.
-- Every call is guarded; an older OpenMap without the API changes nothing.
function WC.InitOpenMap()
    if WC.openMapJoined or not WC.OpenMapOn() then return end
    WC.openMapJoined = true
    local api = rawget(_G, "OpenMapAPI")
    if type(api.RegisterMenuToggle) == "function" then
        pcall(api.RegisterMenuToggle, "WoWCompanion", { id = "plan", label = WC.L.TIP_PLAN_TAB, icon = WC.ICON, get = WC.PlanTabOn,
            set = function(on) if (on and true or false) ~= WC.PlanTabOn() then WC.PlanTabClick() end end, section = "WoW Companion" })
    end
    if type(api.RegisterCallback) == "function" then
        pcall(api.RegisterCallback, WC, "OpenMap_Showing", function() if WC.PlacePlanTab then WC.PlacePlanTab() end end)
    end
end

-- Tells OpenMap's menu that our pane opened or closed by other means.
function WC.RefreshOpenMapMenu()
    local api = rawget(_G, "OpenMapAPI")
    if WC.openMapJoined and type(api) == "table" and type(api.RefreshMenuToggles) == "function" then pcall(api.RefreshMenuToggles) end
end

-- Puts our tab directly above the client's toggle wherever that is showing (the small map); with the toggle hidden (the
-- full-size map) at the pane's left edge, bottom, outside it while the pane is open, else at the canvas container's
-- lower right. Never over a showing client toggle.
function WC.PlacePlanTab()
    local b = create_plan_tab()
    if not b then return end
    WC.InitOpenMap()
    if b.GetParent and b:GetParent() ~= WorldMapFrame then b:SetParent(WorldMapFrame) end
    WC.RaiseRoundButton(b)
    if b.SetFrameLevel then b:SetFrameLevel(plan_tab_level(b)) end
    local ct = WC.ClientToggle()
    local seen = ct and ct.frame or false
    if b.artFor ~= seen then b.artFor, b.artState = seen, nil end -- the client's toggle appeared or changed: copy its art
    WC.RefreshPlanTab()
    local anchor = shown_toggle_button(ct)
    local parent = WC.RoundParent() or WorldMapFrame
    local size = { WC.GeoNum(b, "GetWidth") or WC.PLAN_TAB_SIZE[1], WC.GeoNum(b, "GetHeight") or WC.PLAN_TAB_SIZE[2] }
    local rail, spot = rail_state(parent, size)
    WC.railSig = WC.OpenMapOn() and WC.RailSig(rail) or nil -- the column watch re-places when this changes
    b:ClearAllPoints()
    if anchor then
        b:SetPoint("BOTTOM", anchor, "TOP", 0, WC.PLAN_TAB_GAP)
        WC.planTabAnchor = "toggle"
    elseif WC.SidePanelOpen() then
        b:SetPoint("BOTTOMRIGHT", QuestMapFrame, "BOTTOMLEFT", -WC.PLAN_PANE_GAP, 0)
        WC.planTabAnchor = "pane"
    else
        local others, corner = WC.CornerNeighbours(parent, b)
        local mine = spot and corner and { left = corner.right + spot.x - size[1], right = corner.right + spot.x, bottom = corner.bottom + spot.y, top = corner.bottom + spot.y + size[2] }
        for _, o in ipairs(mine and others or {}) do
            if WC.RectsOverlap(mine, o) then mine = nil break end
        end
        if mine then -- OpenMap's rail is on this edge: flush past its end, over none of it
            b:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", spot.x, spot.y)
            WC.planTabAnchor, WC.planTabShift = "rail", 0
        else
            for _, r in ipairs(rail) do others[#others + 1] = r end -- a rail elsewhere: shifted only if a tab meets ours
            local dx = WC.CornerShift(corner, size, others)
            b:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -dx, 0) -- left of any other addon's button there, never over it
            WC.planTabAnchor, WC.planTabShift = "corner", dx
        end
    end
    -- never cover a client toggle that shows: if the rects meet, move up onto it
    WC.planTabOverlap = false
    local tb = shown_toggle_button(ct)
    if tb and WC.planTabAnchor ~= "toggle" and WC.RectsOverlap(rect_of_frame(b), rect_of_frame(tb)) then
        b:ClearAllPoints()
        b:SetPoint("BOTTOM", tb, "TOP", 0, WC.PLAN_TAB_GAP)
        WC.planTabAnchor = "toggle"
    end
    WC.planTabOverlap = tb ~= nil and WC.RectsOverlap(rect_of_frame(b), rect_of_frame(tb)) or false
    b:SetShown(WC.Setting("mapButton") ~= false)
    if ct and not WC.toggleHooked then
        WC.toggleHooked = true
        for _, f in ipairs({ ct.frame, ct.open, ct.close }) do
            if type(f) == "table" and f.HookScript then
                pcall(f.HookScript, f, "OnShow", function() WC.PlacePlanTab() end)
                pcall(f.HookScript, f, "OnHide", function() WC.PlacePlanTab() end)
            end
        end
    end
end

-- The client's own toggle (or anything else) closed the side pane: our plan hides with it.
function WC.PaneClosedByClient()
    local st = WC.panelState
    if st.opening or not st.selected or WC.SidePanelOpen() then return end
    if st.wantOpen then return end
    WC.SelectMapPanel(false, "client")
end

-- Sets the tab up once the button exists: hooks, and the map-open behaviour (the map's OnShow hook is in Button.lua).
function WC.InitMapPanel()
    if not WC.mapRound or WC.panelInited then return end
    WC.panelInited = true
    WC.HookClientTabs()
    WC.ApplyMapTabState()
end
