-- WoW Companion: where the quest data comes from. Plan.lua and LiveAdapt.lua read another addon's quest database
-- (GPL: its loaded data is only called, nothing is copied here) through one accessor, so the way in lives in one place.
-- The source is found in this order, and the first that answers is used:
--   api     GetLibQuestieDB(6, "WoWCompanion"): the supported entry point of QuestieDB's contract 6
--   global  the LibQuestieDB global, when RequireContract(5) passes: a QuestieDB from before contract 6
--   loader  QuestieLoader:ImportModule("QuestieDB") and ("ZoneDB"): Questie's own modules, for an older Questie
--   none    nothing answers: callers get nil and behave as they did without the data
-- Whichever answers, WC.QuestData() gives the same small surface (below). The addon never prints QuestieDB's
-- refusal or warning lines: QuestieDB tells the player itself.
--
-- The library's answer is kept for the session (it is asked once). The loader path is looked up on each call, as it
-- always was: it costs two table reads, and Questie may finish loading after this addon.

local WC = WoWCompanion

local ADDON = "WoWCompanion"
local CONTRACT = 6          -- the contract GetLibQuestieDB is asked for
local OLD_CONTRACT = 5      -- the contract the LibQuestieDB global is checked against

-- Every name this file calls on the library, as the path below LibQuestieDB that its deprecations list uses. The test
-- run prints the ones upstream deprecates (report-only).
WC.QUEST_DATA_CALLS = {
    "GetLibQuestieDB", "RequireContract",
    "Quest.finishedBy", "Quest.objectives",
    "Npc.name", "Npc.spawns", "Object.name", "Object.spawns",
    "Support.Get",
}

-- What /wowc status says for each path.
local LABELS = {
    api = "QuestieDB library, contract 6",
    global = "QuestieDB library, contract 5 (older QuestieDB)",
    loader = "Questie's own modules (older Questie)",
    none = "none found",
}

local cached, cachedPath    -- the library's adapter, once it answered
local askedApi, askedGlobal -- each library door is tried once; a refusal is not asked again
local lastPath = "none"

-- ---------------------------------------------------------------- the library's area -> map table

-- The area-to-map data ships as Lua source text ("return { [12] = 1429, ... }"). It is read as data with patterns,
-- never run. A table (should the library ever hand one over) is used as is.
local function read_map(into, src)
    if type(src) == "table" then
        for k, v in pairs(src) do
            if tonumber(k) and tonumber(v) then into[tonumber(k)] = tonumber(v) end
        end
    elseif type(src) == "string" then
        for area, map in src:gsub("%-%-[^\n]*", ""):gmatch("%[(%d+)%]%s*=%s*(%d+)") do into[tonumber(area)] = tonumber(map) end
    end
end

-- ---------------------------------------------------------------- the library's adapter

local function lib_adapter(lib)
    local function read(entity, field, id)
        local e = lib[entity]
        local f = type(e) == "table" and e[field]
        if type(f) == "function" then return f(id) end
    end
    local areaMap
    local function area_map()
        if areaMap then return areaMap end
        areaMap = {}
        local support = lib.Support
        local zone = type(support) == "table" and type(support.Get) == "function" and support.Get("ZoneDB")
        local private = type(zone) == "table" and zone.private
        if type(private) == "table" then
            read_map(areaMap, private.areaIdToUiMapId)
            read_map(areaMap, private.areaIdToUiMapIdOverride) -- the override wins, as it does in Questie's own ZoneDB
        end
        return areaMap
    end
    local a = {}
    -- The first creature that finishes the quest, else the first object: "monster" or "object", and its id.
    function a.finisher(id)
        local by = read("Quest", "finishedBy", id)
        if type(by) ~= "table" then return nil end
        local npc = type(by[1]) == "table" and tonumber(by[1][1])
        if npc and npc > 0 then return "monster", npc end
        local obj = type(by[2]) == "table" and tonumber(by[2][1])
        if obj and obj > 0 then return "object", obj end
    end
    -- { name, spawns = { [areaID] = { { x, y } } } } for a creature ("monster") or an object, or nil.
    function a.entity(kind, id)
        local entity = kind == "object" and "Object" or "Npc"
        local name, spawns = read(entity, "name", id), read(entity, "spawns", id)
        if name == nil and spawns == nil then return nil end
        return { name = name, spawns = spawns }
    end
    -- The spawns (each { [areaID] = { { x, y } } }) of what the quest's objectives name: creatures, objects, and the
    -- creatures that give kill credit.
    function a.objectiveSpawns(id)
        local out = {}
        local objectives = read("Quest", "objectives", id)
        if type(objectives) ~= "table" then return out end
        local function add(entity, entityID)
            local spawns = tonumber(entityID) and read(entity, "spawns", entityID)
            if type(spawns) == "table" then out[#out + 1] = spawns end
        end
        for _, row in ipairs(type(objectives[1]) == "table" and objectives[1] or {}) do add("Npc", type(row) == "table" and row[1]) end
        for _, row in ipairs(type(objectives[2]) == "table" and objectives[2] or {}) do add("Object", type(row) == "table" and row[1]) end
        for _, row in ipairs(type(objectives[5]) == "table" and objectives[5] or {}) do
            if type(row) == "table" then
                for _, npcID in ipairs(type(row[1]) == "table" and row[1] or {}) do add("Npc", npcID) end
                add("Npc", row[2])
            end
        end
        return out
    end
    function a.uiMap(area) return area_map()[tonumber(area)] end
    return a
end

-- ---------------------------------------------------------------- Questie's own modules' adapter

local function loader_adapter(db, zones)
    local a = {}
    function a.finisher(id)
        local quest = db.GetQuest(id)
        local fin = type(quest) == "table" and quest.Finisher
        if type(fin) ~= "table" then return nil end
        if tonumber(fin.Id) then return fin.Type == "object" and "object" or "monster", tonumber(fin.Id) end
        -- a newer Questie keeps the finishers as lists
        local npc = type(fin.NPC) == "table" and tonumber(fin.NPC[1])
        if npc and npc > 0 then return "monster", npc end
        local obj = type(fin.GameObject) == "table" and tonumber(fin.GameObject[1])
        if obj and obj > 0 then return "object", obj end
    end
    function a.entity(kind, id)
        local npc = kind == "object" and db:GetObject(id) or db:GetNPC(id)
        if type(npc) ~= "table" then return nil end
        return { name = npc.name, spawns = npc.spawns }
    end
    function a.objectiveSpawns(id)
        local out = {}
        local quest = db.GetQuest(id)
        for _, obj in ipairs(type(quest) == "table" and type(quest.ObjectiveData) == "table" and quest.ObjectiveData or {}) do
            for _, npc in pairs(type(obj) == "table" and type(obj.spawnList) == "table" and obj.spawnList or {}) do
                if type(npc) == "table" and type(npc.Spawns) == "table" then out[#out + 1] = npc.Spawns end
            end
        end
        return out
    end
    function a.uiMap(area) return zones:GetUiMapIdByAreaId(area) end
    return a
end

-- ---------------------------------------------------------------- the accessor

-- The data source, as { finisher(id), entity(kind, id), objectiveSpawns(id), uiMap(area) }, or nil when none answers.
-- Each call a caller makes on it can raise (another addon's data): callers keep their own pcall.
function WC.QuestData()
    if cached then return cached end
    if not askedApi and type(_G.GetLibQuestieDB) == "function" then
        askedApi = true
        local ok, lib = pcall(_G.GetLibQuestieDB, CONTRACT, ADDON)
        if ok and type(lib) == "table" then
            cached, cachedPath, lastPath = lib_adapter(lib), "api", "api"
            return cached
        end
    end
    if not askedGlobal and type(_G.LibQuestieDB) == "table" then
        askedGlobal = true
        local lib = _G.LibQuestieDB
        local ok, passed = false, nil
        if type(lib.RequireContract) == "function" then ok, passed = pcall(lib.RequireContract, OLD_CONTRACT, ADDON) end
        if ok and passed then
            cached, cachedPath, lastPath = lib_adapter(lib), "global", "global"
            return cached
        end
    end
    local ok, adapter = pcall(function()
        local loader = _G.QuestieLoader
        if type(loader) ~= "table" or type(loader.ImportModule) ~= "function" then return nil end
        local db, zones = loader:ImportModule("QuestieDB"), loader:ImportModule("ZoneDB")
        if type(db) ~= "table" or type(zones) ~= "table" then return nil end
        return loader_adapter(db, zones)
    end)
    if ok and adapter then
        lastPath = "loader"
        return adapter
    end
    lastPath = "none"
    return nil
end

-- "api", "global", "loader" or "none": the path the lookup takes (a lookup is made first when none was yet).
function WC.QuestDataPath()
    if not cached then WC.QuestData() end
    return cachedPath or lastPath
end

function WC.QuestDataLabel()
    return LABELS[WC.QuestDataPath()] or LABELS.none
end
