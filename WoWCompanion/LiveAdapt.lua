-- WoW Companion: live plan adaptation. A quest in the log that the plan does not know joins the route at once:
-- its objective spot comes from the client's own quest map data (read only), and it goes into the nearest area on
-- that map, or forms a new area. Only the in-memory plan is changed (a /reload loads the app's own plan again);
-- nothing is written to the game and nothing is saved. Tasks added here carry liveAdded = true.

local WC = WoWCompanion
local L = WC.L

WC.ADAPT_THROTTLE = 1   -- seconds between recomputes
WC.ADAPT_JOIN = 2       -- a spot joins an area within this many of the area's radii
WC.ADAPT_JOIN_MIN = 75  -- yards: ... but never less than this (a turn-in town's own radius can be a few yards)
local NEW_AREA_YARDS = 150

local function now()
    return GetTime and GetTime() or os.time()
end

-- Every distinct area list of the plan: the run's areas and each trip zone's own.
local function area_lists(p)
    local out, seen = {}, {}
    local function add(list)
        if type(list) == "table" and not seen[list] then seen[list] = true out[#out + 1] = list end
    end
    add(p.areas)
    for _, z in pairs(p.zones or {}) do add(z.areas) end
    return out
end

-- Drops what an earlier pass added: its tasks and its areas.
local function strip(p)
    for _, list in ipairs(area_lists(p)) do
        for i = #list, 1, -1 do
            local a = list[i]
            if a.liveAdded then
                table.remove(list, i)
            else
                for k = #a.tasks, 1, -1 do
                    if a.tasks[k].liveAdded then table.remove(a.tasks, k) end
                end
            end
        end
    end
    if p.liveBuilt then -- the area list was made here: it goes with its areas
        if p.areas and #p.areas == 0 then p.areas = nil end
        p.liveBuilt = nil
    end
    p.liveRoute = nil
    p.leftOut, p.tripLive = nil, nil
end

-- The quest ids the plan knows, in any section, after the live additions were dropped.
local function known_ids(p)
    local known = {}
    local function add(id) id = tonumber(id) if id then known[id] = true end end
    local function add_all(list) for _, id in ipairs(type(list) == "table" and list or {}) do add(id) end end
    for _, s in ipairs(p.steps or {}) do add(s.questID) add_all(s.questIDs) end
    for _, t in ipairs(p.trips or {}) do add_all(t.questIDs) end
    for _, k in ipairs(p.parked or {}) do add(k.questID) end
    for _, k in ipairs(p.later or {}) do add(k.questID) end
    for _, k in ipairs(p.find or {}) do add(k.questID) end
    for id in pairs(p.guidance or {}) do add(id) end
    for id in pairs(p.finishers or {}) do add(id) end
    for _, b in ipairs(p.here or {}) do for _, hq in ipairs(b.quests or {}) do add(hq.questID) end end
    for _, list in ipairs(area_lists(p)) do
        for _, a in ipairs(list) do for _, t in ipairs(a.tasks) do add_all(t.questIDs) end end
    end
    return known
end

-- The quests in the log (not headers), ascending by id so a pass is deterministic.
local function log_ids()
    local q = C_QuestLog
    local out = {}
    if not (q and type(q.GetNumQuestLogEntries) == "function" and type(q.GetInfo) == "function") then return out end
    local ok, n = pcall(q.GetNumQuestLogEntries)
    for i = 1, ok and tonumber(n) or 0 do
        local ok2, info = pcall(q.GetInfo, i)
        local id = ok2 and type(info) == "table" and not info.isHeader and tonumber(info.questID)
        if id and id > 0 then out[#out + 1] = id end
    end
    table.sort(out)
    return out
end

-- A point as percent on the map, or nil when it is not a usable place.
local function point(x, y)
    x, y = tonumber(x), tonumber(y)
    if not (x and y) or x < 0 or y < 0 or (x == 0 and y == 0) then return nil end
    if x <= 1 and y <= 1 then x, y = x * 100, y * 100 end
    return x, y
end

-- The game's quest map data for one quest on the player's map: the quests-on-map list, then the quest's next
-- waypoint on that map. Every call is guarded; a missing API gives nothing. Returns x, y (percent) or nil.
local function client_spot(id, map)
    local q = C_QuestLog
    if q and type(q.GetQuestsOnMap) == "function" then
        local ok, list = pcall(q.GetQuestsOnMap, map)
        if ok and type(list) == "table" then
            for _, e in ipairs(list) do
                if type(e) == "table" and tonumber(e.questID) == id then
                    local x, y = point(e.x, e.y)
                    if x then return x, y end
                end
            end
        end
    end
    if q and type(q.GetNextWaypointForMap) == "function" then
        local ok, a, b = pcall(q.GetNextWaypointForMap, id, map)
        if ok then
            local x, y
            if type(a) == "table" then x, y = point(a.x, a.y) else x, y = point(a, b) end
            if x then return x, y end
        end
    end
end

-- The runtime quest data the addon already reads for turn-ins: the first objective spawn on this map. Every access
-- is guarded; anything unexpected gives nothing.
local function runtime_spot(id, map)
    local ok, x, y = pcall(function()
        local loader = _G.QuestieLoader
        if type(loader) ~= "table" or type(loader.ImportModule) ~= "function" then return end
        local db, zones = loader:ImportModule("QuestieDB"), loader:ImportModule("ZoneDB")
        if type(db) ~= "table" or type(zones) ~= "table" then return end
        local quest = db.GetQuest(id)
        for _, obj in ipairs(type(quest) == "table" and type(quest.ObjectiveData) == "table" and quest.ObjectiveData or {}) do
            for _, npc in pairs(type(obj) == "table" and type(obj.spawnList) == "table" and obj.spawnList or {}) do
                for area, list in pairs(type(npc) == "table" and type(npc.Spawns) == "table" and npc.Spawns or {}) do
                    if type(list) == "table" and zones:GetUiMapIdByAreaId(area) == map then
                        for _, pt in ipairs(list) do
                            local px, py = point(type(pt) == "table" and pt[1], type(pt) == "table" and pt[2])
                            if px then return px, py end
                        end
                    end
                end
            end
        end
    end)
    if ok then return x, y end
end

local function yards(map, x1, y1, x2, y2)
    return (WC.PlanDistance(x1, y1, x2, y2, WC.MapYards(map)))
end

-- The nearest area on the map within ADAPT_JOIN radii of the spot, among the given list.
local function nearest_area(list, map, x, y)
    local best, bestD
    for _, a in ipairs(list) do
        if a.map == map then
            local d = yards(map, x, y, a.x, a.y)
            if d <= math.max(WC.ADAPT_JOIN * a.radius, WC.ADAPT_JOIN_MIN) and (not bestD or d < bestD) then best, bestD = a, d end
        end
    end
    return best
end

local function next_letter(p)
    local top = 0
    for _, list in ipairs(area_lists(p)) do
        for _, a in ipairs(list) do
            local b = #a.id == 1 and a.id:byte()
            if b and b >= 65 and b <= 90 then top = math.max(top, b - 64) end
        end
    end
    top = top + 1
    return top <= 26 and string.char(64 + top) or ("Z" .. (top - 25))
end

local function zone_name(map)
    local ok, info = pcall(function() return C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(map) end)
    local name = ok and type(info) == "table" and not WC.IsSecret(info) and info.name
    return type(name) == "string" and name ~= "" and WC.Clean(name) or L.AREA_LIVE_ZONE
end

-- Inserts the area where the route gains the least walking: the extra yards of going through it between two
-- neighbours, the first leg starting at the player (`start`, when known). A leg between two maps counts nothing (the
-- plan's own order stands there). A tie goes later. The list is only ever added to: the plan's own areas keep their
-- order, and none is removed.
local function insert_area(list, a, start)
    local function d(u, v)
        if u and v and u.map == v.map then return yards(u.map, u.x, u.y, v.x, v.y) end
        return 0
    end
    local best, at
    for i = 0, #list do
        local prev, nxt = list[i] or start, list[i + 1]
        local cost = d(prev, a) + d(a, nxt) - d(prev, nxt)
        if not best or cost <= best + 1e-9 then best, at = cost, i + 1 end
    end
    table.insert(list, at, a)
end

-- The area a spot joins, or a new one made for it (lettered after the plan's last, named for the zone and the
-- direction of the spot on it). Returns the area, or nil when the plan has no area list for the map.
local function area_for(p, map, x, y, start)
    local list = WC.AreasFor(map)
    if not list then return nil end
    local a = nearest_area(list, map, x, y)
    if a then return a end
    local _, dir = WC.PlanDistance(50, 50, x, y, WC.MapYards(map))
    a = { id = next_letter(p), name = string.format(L.AREA_LIVE_NAME, zone_name(map), dir), map = map, x = x, y = y,
        radius = NEW_AREA_YARDS, tasks = {}, liveAdded = true }
    insert_area(list, a, start)
    return a
end

local function objective_label(id)
    local parts = {}
    for _, o in ipairs(WC.QuestObjectives(id) or {}) do parts[#parts + 1] = o.text end
    if #parts > 0 then return table.concat(parts, "; ") end
    return WC.QuestTitle(id) or L.QUEST_UNKNOWN:format(id)
end

-- The finisher spot nearest to (x, y) when given, else the first one on the player's map, else the first: { map, x, y }
-- or nil.
local function finisher(p, id, map, x, y)
    if not WC.FinisherSpots then return nil end
    local ok, spots = pcall(WC.FinisherSpots, p, id, map)
    local best, bestD
    for _, sp in ipairs(ok and type(spots) == "table" and spots or {}) do
        local sm = tonumber(sp.map)
        local px, py = point(sp.x, sp.y)
        if sm and px then
            local d = (x and sm == map) and yards(map, x, y, px, py) or (sm == map and 0 or 1e12)
            if not bestD or d < bestD then best, bestD = { map = sm, x = px, y = py }, d end
        end
    end
    return best
end

-- True when the area view should be built from the quest log alone: the plan has no area for this map and either
-- holds no steps or is a save behind.
local function needs_route(p, map)
    if WC.Setting("planView") == "steps" then return false end
    for _, a in ipairs(WC.AreasFor(map) or {}) do
        if a.map == map then return false end
    end
    return #(p.steps or {}) == 0 or p.behind == true
end

-- The ids of the quests the plan's own areas (not the live ones) already hold; with `turnins`, only those held by a
-- turn-in task.
local function area_ids(p, turnins)
    local known = {}
    for _, list in ipairs(area_lists(p)) do
        for _, a in ipairs(list) do
            for _, t in ipairs(a.tasks) do
                if not turnins or t.kind == "turnin" then
                    for _, id in ipairs(t.questIDs or {}) do known[tonumber(id) or 0] = true end
                end
            end
        end
    end
    return known
end

local function letter_of(i)
    return i <= 26 and string.char(64 + i) or ("Z" .. (i - 25))
end

-- A route made wholly here: the area nearest the player goes first, and the letters follow the order.
local function order_route(list, map)
    if WC.PlayerPos then
        local pm, px, py = WC.PlayerPos()
        if pm == map and px and py and #list > 1 then
            local best, bestD
            for i, a in ipairs(list) do
                if a.map == map then
                    local d = yards(map, px, py, a.x, a.y)
                    if not bestD or d < bestD then best, bestD = i, d end
                end
            end
            if best and best > 1 then table.insert(list, 1, table.remove(list, best)) end
        end
    end
    for i, a in ipairs(list) do a.id = letter_of(i) end
end

-- The ids the plan places itself outside its areas: a trip, a parked, LATER or FIND line. A ready quest there is the
-- plan's to show; every other ready quest needs a stop of its own.
local function elsewhere_ids(p)
    local out = {}
    local function add(id) id = tonumber(id) if id then out[id] = true end end
    for _, t in ipairs(p.trips or {}) do for _, id in ipairs(t.questIDs or {}) do add(id) end end
    for _, k in ipairs(p.parked or {}) do add(k.questID) end
    for _, k in ipairs(p.later or {}) do add(k.questID) end
    for _, k in ipairs(p.find or {}) do add(k.questID) end
    return out
end

-- True when the plan has an area on the map (a quest whose spot lies there joins or makes one).
local function has_area_on(map)
    for _, a in ipairs(WC.AreasFor(map) or {}) do
        if a.map == map then return true end
    end
    return false
end

-- The quest's level for a "level 30: too high" line, from the plan's own entry or the log.
local function quest_level(id)
    local level = WC.PlanQuestLevel and WC.PlanQuestLevel(id)
    return tonumber(level) and math.floor(tonumber(level)) or nil
end

-- Why a quest the live pass cannot place is left out of the route: the short reason shown under LATER.
local function reach_reason(id)
    if not WC.Setting("planElite") and WC.QuestElite(id) then return L.LATER_ELITE end
    local level = quest_level(id)
    return level and string.format(L.LATER_TOO_HIGH, level) or L.LATER_NO_SPOT
end

-- The plan's trip to another zone that the quest's objectives are on (the client's quest map data for that map), or nil.
local function trip_map_for(p, id, map)
    local seen = {}
    for _, t in ipairs(p.trips or {}) do
        local m = tonumber(t.map)
        if m and m ~= map and not seen[m] then
            seen[m] = true
            if client_spot(id, m) then return m end
        end
    end
end

-- One pass: drops the last pass's additions, then places every quest in the log the plan does not know. A ready quest
-- the plan lists but no area holds gets its turn-in stop too. Quests it cannot place are written to p.leftOut with a
-- reason (the panel lists them under LATER); quests whose work or hand-in is in another zone are written to p.tripLive
-- (they join that zone's trip). Returns the number of quests placed. Never raises.
function WC.AdaptPlan()
    local p = WC.plan
    if not p then return 0 end
    local ok, n = pcall(function()
        strip(p)
        p.adapted, p.leftOut, p.tripLive = {}, {}, {}
        local map = C_Map and C_Map.GetBestMapForUnit and WC.CleanNum(C_Map.GetBestMapForUnit("player"))
        if not map then return 0 end
        local route = needs_route(p, map)
        if not (route or WC.AreaViewOn()) then return 0 end
        if route and not p.areas then p.areas, p.liveBuilt = {}, true end
        local known = route and area_ids(p) or known_ids(p)
        local held, elsewhere = area_ids(p, true), elsewhere_ids(p)
        local placed = 0
        local pm, px, py
        if WC.PlayerPos then pm, px, py = WC.PlayerPos() end
        local start = (pm == map and px and py) and { map = map, x = px, y = py } or nil
        local ids = log_ids()
        if route then -- nearest to the player first, so the route's areas are made in that order
            local far, key = 1e12, {}
            for _, id in ipairs(ids) do
                local x, y = client_spot(id, map)
                if not x then x, y = runtime_spot(id, map) end
                key[id] = (x and start) and yards(map, px, py, x, y) or far
            end
            table.sort(ids, function(a, b) if key[a] ~= key[b] then return key[a] < key[b] end return a < b end)
        end
        local function trip_join(id, tmap, ready)
            local list = p.tripLive[tmap]
            if not list then list = {} p.tripLive[tmap] = list end
            list[#list + 1] = { id = id, ready = ready }
        end
        for _, id in ipairs(ids) do
            local st = WC.PlanQuestState(id)
            local listed = known[id]
            -- a ready quest the plan lists but no area holds still needs its stop; every other known quest is the plan's
            local turnin_only = listed and st == "ready" and not route and not held[id] and not elsewhere[id]
            if (not listed or turnin_only) and (st == "active" or st == "ready") and not WC.QuestHidden(id) then
                p.adapted[id] = true -- lets the level, elite and hidden rules read this quest while it is judged
                local ready = st == "ready"
                local ox, oy, why, tmap
                if not ready then
                    if WC.QuestOutOfReach(id) then -- an elite or too-high quest stays under LATER
                        why = reach_reason(id)
                    else
                        ox, oy = client_spot(id, map)
                        if not ox then ox, oy = runtime_spot(id, map) end
                        if not ox then
                            tmap = trip_map_for(p, id, map)
                            if not tmap then why = L.LATER_NO_SPOT end
                        end
                    end
                end
                local fin
                if not why and not tmap then
                    fin = finisher(p, id, map, ox, oy)
                    if ready and not fin then why = L.LATER_NO_FINISHER end
                end
                if why then
                    p.adapted[id] = nil
                    p.leftOut[id] = why
                elseif tmap then -- its work is in another zone: that zone's trip
                    trip_join(id, tmap, false)
                    placed = placed + 1
                else
                    local ok_turnin = fin and (fin.map == map or has_area_on(fin.map))
                    if ox then
                        local a = area_for(p, map, ox, oy, start)
                        if a then
                            a.tasks[#a.tasks + 1] = { kind = "hunt", label = objective_label(id), questIDs = { id }, x = ox, y = oy,
                                liveAdded = true }
                        else
                            p.adapted[id] = nil
                            p.leftOut[id] = L.LATER_NO_SPOT
                        end
                    end
                    if p.adapted[id] and ok_turnin then
                        local a = area_for(p, fin.map, fin.x, fin.y, start)
                        if a then
                            a.tasks[#a.tasks + 1] = { kind = "turnin", label = string.format(L.HERE_TURNIN, WC.QuestTitle(id) or L.QUEST_UNKNOWN:format(id)),
                                questIDs = { id }, x = fin.x, y = fin.y, liveAdded = true }
                        elseif ready then
                            p.adapted[id] = nil
                            p.leftOut[id] = L.LATER_NO_FINISHER
                        end
                    elseif p.adapted[id] and ready then -- the finisher is in another zone: that zone's trip
                        trip_join(id, fin.map, true)
                    end
                    if p.adapted[id] then placed = placed + 1 end
                end
            end
        end
        if next(p.leftOut) == nil then p.leftOut = nil end
        if next(p.tripLive) == nil then p.tripLive = nil end
        if p.liveBuilt and p.areas and #p.areas == 0 then p.areas, p.liveBuilt = nil, nil end -- nothing placed: no empty view
        if route and p.liveBuilt and p.areas then order_route(p.areas, map) end
        p.liveRoute = route and placed > 0 or nil
        return placed
    end)
    if not ok then
        if WC.SeenError then pcall(WC.SeenError, "live", "adapt: " .. tostring(n)) end
        return 0
    end
    return n
end

-- True when the plan holds a quest placed live.
function WC.PlanAdapted()
    local a = WC.plan and WC.plan.adapted
    return a ~= nil and next(a) ~= nil
end

local lastAt, waiting = nil, false

local function redraw()
    if WC.Refresh and WC.panel and WC.panel:IsShown() then WC.Refresh() end
    if WC.RefreshMapPanelSoon then WC.RefreshMapPanelSoon() end
end

-- Recomputes on a quest log change, at most once a second: a change inside the second is picked up when it ends.
-- Returns true when it ran now.
function WC.AdaptSoon()
    if not WC.plan then return false end
    local t = now()
    if lastAt and t - lastAt < WC.ADAPT_THROTTLE then
        if not waiting and C_Timer and C_Timer.After then
            waiting = true
            C_Timer.After(WC.ADAPT_THROTTLE - (t - lastAt) + 0.05, function()
                waiting = false
                if WC.plan then lastAt = now() WC.AdaptPlan() redraw() end
            end)
        end
        return false
    end
    lastAt = t
    WC.AdaptPlan()
    return true
end
