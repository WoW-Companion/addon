-- WoW Companion: remembers what a quest rewards, in WoWCompanionDB.questRewards (format: docs/capture-format.md,
-- "Quest rewards"). Read when a quest giver's detail, progress or complete frame is shown, and for a quest as it
-- is accepted (the log getters that take a quest id: no log entry is ever selected, so the UI selection is kept).
-- Strictly read-only: only the client's read APIs are called, each guarded, and nothing is sent or clicked.

local WC = WoWCompanion

WC.QUEST_REWARDS_CAP = 3000 -- quests kept; the oldest seenAt is dropped first
local ITEM_CAP, REP_CAP = 12, 12 -- rows kept per list

local function on()
    return WC.db ~= nil and WC.Setting("keepObserved") == true
end

-- Calls a client function if it exists; returns its cleaned results, or nothing when it is missing or fails.
local function call(fn, ...)
    if type(fn) ~= "function" then return end
    local r = { pcall(fn, ...) }
    if not r[1] then return end
    local n = select("#", unpack(r))
    for i = 2, n do if type(r[i]) ~= "table" then r[i] = WC.Clean(r[i]) end end -- tables: cleaned by their readers
    return unpack(r, 2, n)
end

local function num(v)
    if type(v) == "number" and v == v then return v end
end

local function item_id(link)
    if type(link) ~= "string" then return nil end
    return tonumber(link:match("item:(%d+)"))
end

-- { { item = <id>, count = <n> }, ... } from a count and a reader (i) -> id, count; nil when the count is unknown.
local function rows(n, read)
    n = num(n)
    if not n then return nil end
    local out = {}
    for i = 1, math.min(n, ITEM_CAP) do
        local id, count = read(i)
        if id then out[#out + 1] = { item = id, count = count or 1 } end
    end
    return out
end

local function rep_rows(list)
    if type(list) ~= "table" then return nil end
    local out = {}
    for _, r in ipairs(list) do
        if type(r) == "table" and #out < REP_CAP then
            local f, a = num(WC.Clean(r.factionID)), num(WC.Clean(r.rewardAmount or r.amount))
            if f and a then out[#out + 1] = { faction = f, amount = a } end
        end
    end
    return out
end

-- The rep a quest gives, by quest id (works for any quest, selected or not).
local function reputation(id)
    local fn = C_QuestLog and C_QuestLog.GetQuestLogMajorFactionReputationRewards
    local list = call(fn, id)
    return rep_rows(list)
end

-- What the open quest frame shows: the choices, the fixed items, money and xp.
local function read_frame(id)
    local rec = {}
    local function link_row(kind)
        return function(i)
            local _, _, count = call(GetQuestItemInfo, kind, i)
            return item_id(call(GetQuestItemLink, kind, i)), num(count)
        end
    end
    rec.choices = rows(call(GetNumQuestChoices), link_row("choice"))
    rec.fixed = rows(call(GetNumQuestRewards), link_row("reward"))
    rec.money, rec.xp = num(call(GetRewardMoney)), num(call(GetRewardXP))
    rec.rep = reputation(id)
    return rec
end

-- A quest in the log, by id: the getters that take a quest id read it without selecting it.
local function read_log(id)
    local rec = {}
    local function log_row(info, link)
        return function(i)
            local _, _, count, _, _, itemID = call(info, i, id)
            if not num(itemID) then itemID = item_id(call(link, i, id)) end
            return num(itemID), num(count)
        end
    end
    rec.choices = rows(call(GetNumQuestLogChoices, id), log_row(GetQuestLogChoiceInfo, GetQuestLogItemLink and function(i) return GetQuestLogItemLink("choice", i, id) end))
    rec.fixed = rows(call(GetNumQuestLogRewards, id), log_row(GetQuestLogRewardInfo, GetQuestLogItemLink and function(i) return GetQuestLogItemLink("reward", i, id) end))
    rec.money, rec.xp = num(call(GetQuestLogRewardMoney, id)), num(call(GetQuestLogRewardXP, id))
    rec.rep = reputation(id)
    return rec
end

-- Keeps the newest record per quest; past the cap the oldest seenAt goes.
local function store(id, rec)
    local all = WC.db.questRewards
    if type(all) ~= "table" then all = {}; WC.db.questRewards = all end
    rec.seenAt = time()
    WC.CleanTree(rec)
    all[id] = rec
    local count = 0
    for _ in pairs(all) do count = count + 1 end
    while count > WC.QUEST_REWARDS_CAP do
        local oldest, at
        for k, v in pairs(all) do
            local t = type(v) == "table" and tonumber(v.seenAt) or 0
            if k ~= id and (not at or t < at) then oldest, at = k, t end
        end
        if oldest == nil then break end
        all[oldest] = nil
        count = count - 1
    end
end

-- The quest whose frame is shown (QUEST_DETAIL, QUEST_PROGRESS, QUEST_COMPLETE).
function WC.SeenQuestRewards()
    if not on() then return end
    local id = num(call(GetQuestID))
    if not id or id <= 0 then return end
    store(id, read_frame(id))
end

-- A quest in the log by id, without selecting it.
function WC.SeenQuestRewardsLog(id)
    if not on() then return end
    id = num(WC.Clean(id))
    if not id or id <= 0 then return end
    store(id, read_log(id))
end

local frame = CreateFrame("Frame")
for _, ev in ipairs({ "QUEST_DETAIL", "QUEST_PROGRESS", "QUEST_COMPLETE", "QUEST_ACCEPTED" }) do
    pcall(frame.RegisterEvent, frame, ev) -- a client without an event just skips it
end
frame:SetScript("OnEvent", function(_, event, a, b)
    if event == "QUEST_ACCEPTED" then pcall(WC.SeenQuestRewardsLog, b or a)
    else pcall(WC.SeenQuestRewards) end
end)
