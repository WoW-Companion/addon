-- WoW Companion: the tooltip for a plan badge (minimap, world map and corner tags), in the familiar quest-tracker
-- layout: [level] title (XP), who, live objective rows, a dim footer. Read-only; every client API is checked.

local WC = WoWCompanion
local L = WC.L

local WHITE, GREY, GREEN, DIM = { 1, 1, 1 }, { 0.7, 0.7, 0.7 }, { 0.25, 0.9, 0.25 }, { 0.55, 0.55, 0.55 }
local INDENT = "   "

-- True when badge tooltips may show now: switched on, and not in combat when the player asked for that.
function WC.BadgeTipsAllowed()
    if WC.Setting("badgeTips") == false then return false end
    if WC.Setting("badgeTipsHideCombat") then
        if WC.inCombat or (InCombatLockdown and InCombatLockdown()) then return false end
    end
    return true
end

-- The quest reward XP from the client for a quest in the log, or nil (never guessed).
function WC.QuestRewardXP(questID)
    if not questID or questID <= 0 or type(GetQuestLogRewardXP) ~= "function" then return nil end
    if WC.PlanQuestState(questID) == "none" or WC.PlanQuestState(questID) == "turnedin" then return nil end
    local ok, xp = pcall(GetQuestLogRewardXP, questID)
    xp = ok and tonumber(xp) or nil
    return xp and xp > 0 and xp or nil
end

-- The "who" for a step: the giver, "Turn in to <npc>", or the objective's target; levels only when the plan carries them.
function WC.PlanTipWho(s)
    local d = WC.PlanDetail(s)
    local who
    if s.kind == "pickup" then
        local npc = d:match("^[Ff]rom (.+)$") or d:match("^Pick up .- from (.+)$")
        who = npc and string.format(L.PANEL_PICKUP_FROM, npc) or nil
    elseif s.kind == "turnin" then
        local npc = d:match("^to (.+)$")
        who = npc and string.format(L.PLAN_TIP_TURNIN_TO, npc) or nil
    else
        who = d:gsub("^%d+/%d+%s*", "")
        if who == "" then who = nil end
    end
    if who and s.kind ~= "turnin" and s.npcLevel and tostring(s.npcLevel) ~= "" then who = who .. " (" .. tostring(s.npcLevel) .. ")" end
    if s.approx then who = (who and who .. " " or "") .. L.PLAN_TIP_APPROX end
    return who
end

-- A line compared without its "3/8" count, a trailing "(approx.)" or level tag, case or spacing.
local function plain_text(t)
    t = tostring(t or ""):gsub("^%d+/%d+%s*", ""):gsub("%s*%b()%s*$", ""):gsub("%s+", " ")
    return t:lower()
end

-- Lines for one step; each is { text =, color =, right =, rightColor =, small = true }.
local function step_lines(lines, group, orig, prevQuest, opts)
    local s = WC.PlanTipStep and WC.PlanTipStep(orig) or orig
    local state = (s.questID or 0) > 0 and WC.PlanQuestState(s.questID) or "none"
    local q = s.quest or ""
    if q ~= "" and q ~= prevQuest then
        local level = tonumber(s.level) or (WC.QuestLevel and WC.QuestLevel(s.questID))
        local title = (level and ("[" .. level .. "] ") or "") .. q
        if s.class then title = title .. string.format(L.PLAN_TIP_CLASS, tostring(s.class)) end
        local line = { text = title, color = WC.DifficultyColor(level) }
        local xp = WC.Setting("badgeTipsXP") ~= false and WC.QuestRewardXP(s.questID)
        if xp then line.right, line.rightColor = string.format(L.PLAN_TIP_XP, xp), GREY end
        lines[#lines + 1] = line
    end
    local who = WC.PlanTipWho(s)
    if who then lines[#lines + 1] = { text = who, color = WHITE } end
    if state == "ready" and (s.kind == "objective" or s.kind == "turnin") then
        lines[#lines + 1] = { text = INDENT .. L.PLAN_TIP_READY, color = GREEN }
    elseif s.kind == "objective" and state == "active" then
        -- each objective once, and never the heading line again
        local seen = {}
        if who then seen[plain_text(who)] = true end
        for _, o in ipairs(WC.QuestObjectives(s.questID) or {}) do
            local text = o.text
            if o.have and o.need and not text:find("%d+/%d+") then text = o.have .. "/" .. o.need .. " " .. text end
            local key = plain_text(text)
            if not seen[key] then
                seen[key] = true
                lines[#lines + 1] = { text = INDENT .. text, color = o.finished and DIM or WHITE }
            end
        end
    end
    for _, id in ipairs(s.questIDs or {}) do -- a merged stop: every other quest it serves, with its own state
        if id ~= s.questID then
            local level = WC.QuestLevel and WC.QuestLevel(id)
            local name = WC.QuestTitle(id) or L.QUEST_UNKNOWN:format(id)
            lines[#lines + 1] = { text = (level and ("[" .. level .. "] ") or "") .. name, color = WC.DifficultyColor(level) }
            local st = WC.PlanQuestState(id)
            if st == "ready" then lines[#lines + 1] = { text = INDENT .. L.PLAN_TIP_READY, color = GREEN }
            elseif st == "active" then lines[#lines + 1] = { text = INDENT .. L.PLAN_TIP_NOT_READY, color = DIM } end
        end
    end
    local total = group.total or (WC.plan and WC.plan.steps and #WC.plan.steps)
    local foot
    if WC.IsSyntheticStep(s) then
        foot = L.PLAN_TIP_LIVE
    elseif group.steps and group.steps.liveNums and group.steps.liveNums[s] then
        foot = string.format(L.PLAN_TIP_STEP, tostring(group.steps.liveNums[s])) -- the live number the badge and panel show
    else
        foot = total and string.format(L.PLAN_TIP_STEP_OF, tostring(s.n), tostring(total)) or string.format(L.PLAN_TIP_STEP, tostring(s.n))
    end
    if group.next == orig then foot = foot .. L.PLAN_TIP_NEXT end
    if s.place then foot = foot .. " \194\183 " .. WC.PlaceName(s.place, s.map) end
    if opts and opts.dist then foot = foot .. " \194\183 " .. string.format(L.PLAN_TIP_DIST, math.floor(opts.dist + 0.5), opts.dir or "") end
    lines[#lines + 1] = { text = foot, color = DIM, small = true }
end

-- The tooltip for a badge group. opts.dist / opts.dir (minimap only) add the distance and compass point to the footer.
function WC.PlanTipLines(group, opts)
    local lines, prevQuest = {}, nil
    if group.arrival then
        lines[1] = { text = group.arrivalLabel, color = WHITE }
        if group.arrival.text then lines[2] = { text = group.arrival.text, color = GREY } end
        return lines
    end
    for i, s in ipairs(group.steps) do
        if i > 1 then lines[#lines + 1] = { text = " ", color = GREY, small = true } end
        step_lines(lines, group, s, prevQuest, opts)
        local q = s.quest or ""
        prevQuest = q ~= "" and q or nil
    end
    local chores = WC.ChoresFor and WC.ChoresFor(group.steps) or {}
    if #chores > 0 then
        lines[#lines + 1] = { text = #chores == 1 and L.CHORE_TIP_ONE or string.format(L.CHORE_TIP_MANY, #chores), color = DIM, small = true }
    end
    if group.ghost then
        local s = group.steps[1]
        local from = (group.from and group.from.quest ~= "" and group.from.quest) or nil
        if not from and s.unlockedBy and s.unlockedBy[1] then from = WC.QuestTitle(s.unlockedBy[1]) end
        lines[#lines + 1] = { text = string.format(L.UNLOCKS_TIP, from or "?"), color = GREY, small = true }
    end
    return lines
end

-- Fills GameTooltip (already owned by the badge) from lines and shows it.
function WC.ShowPlanTip(owner, anchor, group, opts)
    if not WC.BadgeTipsAllowed() then return false end
    WC.TipOpen(GameTooltip, owner, anchor)
    for _, line in ipairs(WC.PlanTipLines(group, opts)) do
        local c = line.color
        if line.right then
            local r = line.rightColor
            GameTooltip:AddDoubleLine(WC.TipText(line.text), WC.TipText(line.right), c[1], c[2], c[3], r[1], r[2], r[3])
        else
            WC.TipLine(GameTooltip, line.text, c)
        end
    end
    GameTooltip:Show()
    return true
end

-- The area badge's tooltip: "B . name . N tasks . ~E min", one line per quest of each open task (level tag, name, its
-- objective with the live count; "ready" when it can be turned in), the travel line, and a Shift hint. Shift lists every
-- task and every objective; otherwise at most AREA_TIP_MAX task lines, then "+N more".
local AREA_TIP_MAX = 10
WC.AREA_TIP_MAX = AREA_TIP_MAX

function WC.AreaTipLines(area, shift, letter)
    local open = WC.AreaOpenTasks(area, true)
    local head = (letter or area.id) .. " \194\183 " .. area.name .. " \194\183 " .. (#open == 1 and L.AREA_TASKS_ONE or string.format(L.AREA_TASKS, #open))
    if area.eta then head = head .. " \194\183 " .. string.format(L.AREA_TIP_ETA, math.floor(area.eta + 0.5)) end
    local lines = { { text = head, color = WC.COLORS.gold } }
    if area.travel then lines[#lines + 1] = { text = area.travel, color = GREY } end
    local rows = {}
    for _, o in ipairs(open) do
        local t = o.task
        local ids = {}
        for _, id in ipairs(t.questIDs) do
            if WC.PlanQuestState(id) ~= "turnedin" and not WC.QuestHidden(id) then ids[#ids + 1] = id end
        end
        if #ids == 0 then
            rows[#rows + 1] = { { text = t.label ~= "" and t.label or t.kind, color = WHITE } } -- an errand names itself
        end
        for _, id in ipairs(ids) do
            local level = WC.PlanQuestLevel and WC.PlanQuestLevel(id)
            local name = WC.QuestTitle(id) or (t.label ~= "" and t.label) or string.format(L.QUEST_UNKNOWN, id)
            local state = WC.PlanQuestState(id)
            local what = t.label
            if t.kind == "hunt" or t.kind == "objective" or t.kind == "collect" then
                local mine = {}
                for _, p in ipairs(WC.AreaTaskParts(t)) do
                    if p.quest == id and not p.done then mine[#mine + 1] = p.text end
                end
                what = #mine > 0 and table.concat(mine, "; ") or WC.AreaTaskText(t)
            end
            local text = WC.LevelTag(id) .. name
            local isReady = state == "ready"
            if isReady then text = text .. ": " .. L.AREA_TIP_READY
            elseif what ~= "" and what ~= name then text = text .. ": " .. what end
            local row = { { text = text, color = isReady and GREEN or WC.DifficultyColor(level) } }
            if shift and state == "active" then
                for _, ob in ipairs(WC.QuestObjectives(id) or {}) do
                    row[#row + 1] = { text = INDENT .. ob.text, color = ob.finished and DIM or WHITE }
                end
            end
            rows[#rows + 1] = row
        end
    end
    local shown = shift and #rows or math.min(#rows, AREA_TIP_MAX)
    for i = 1, shown do
        for _, l in ipairs(rows[i]) do lines[#lines + 1] = l end
    end
    if #rows > shown then lines[#lines + 1] = { text = string.format(L.AREA_TIP_MORE, #rows - shown), color = DIM } end
    if not shift then lines[#lines + 1] = { text = L.AREA_TIP_SHIFT, color = DIM, small = true } end
    return lines
end

function WC.ShowAreaTip(owner, anchor, area, letter)
    if not WC.BadgeTipsAllowed() then return false end
    WC.TipOpen(GameTooltip, owner, anchor)
    for _, line in ipairs(WC.AreaTipLines(area, IsShiftKeyDown and IsShiftKeyDown() or false, letter)) do WC.TipLine(GameTooltip, line.text, line.color) end
    GameTooltip:Show()
    return true
end
