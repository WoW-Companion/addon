-- Secret-value guard: during a boss encounter the client hands the addon "secret" values that error on
-- comparison, arithmetic, concatenation, length, calls and indexing. This harness makes EVERY client getter the
-- addon may call return such values (and tables whose fields are secret), loads the addon, then fires every
-- event any frame registered, runs every timer, and fails if a Lua error escapes a handler.
-- Usage: luajit tests/secret.lua [WoWCompanion]
local root = (arg and arg[1]) or "WoWCompanion"
local say = print
local Stub = dofile("tests/wow_stub.lua")
local allowed = dofile("tests/globals.lua").allowed

-- The secret: a userdata that errors on everything but identity, and answers type() like the client does.
local realtype = type
local secrets = setmetatable({}, { __mode = "k" })
local function secret_error() error("attempt to use a secret value (while execution tainted by 'WoWCompanion')", 2) end
local meta = {}
for _, m in ipairs({ "__add", "__sub", "__mul", "__div", "__mod", "__pow", "__unm", "__concat", "__len", "__lt", "__le", "__call", "__index", "__newindex" }) do
    meta[m] = secret_error
end
local function new_secret(kind)
    local u = newproxy(true)
    local mt = getmetatable(u)
    for k, v in pairs(meta) do mt[k] = v end
    mt.__tostring = secret_error
    secrets[u] = kind
    return u
end
local S_NUM, S_STR = new_secret("number"), new_secret("string")
type = function(v) return secrets[v] or realtype(v) end
local function is_secret(v) return secrets[v] ~= nil end

-- A table the getter returns: every named field is secret, numeric indexes are empty (so loops end).
local function getter() return S_NUM, S_STR, S_NUM, S_STR, S_NUM, S_STR, S_NUM, S_NUM end
local record = setmetatable({}, { __index = function(_, k)
    if realtype(k) == "number" then return nil end
    if realtype(k) == "string" and k:find("^Get%u") then return getter end -- a method such as GetXY: returns secrets
    return S_NUM
end })
local function table_getter() return setmetatable({}, getmetatable(record)), S_NUM, S_STR, S_NUM end

local keep = { -- not client getters of game state: UI geometry, key state, version strings the addon needs to load
    GetBuildInfo = true, GetAddOnMetadata = true, GetAddOnInfo = true, IsShiftKeyDown = true, IsControlKeyDown = true, IsMetaKeyDown = true,
    GetCursorPosition = true, GetScreenHeight = true, GetCVar = true, GetTime = true, GetFileIDFromPath = true, GetMinimapShape = true,
    GetBindingKey = true, GetRealmName = true, InCombatLockdown = true, UnitName = true, GetZoneText = true,
}
local notget = { -- Get-named names that are not client getters of game state
    GetNumTrainerServices = false,
}
local Cs = {}
for name in pairs(allowed) do if name:find("^C_") then Cs[#Cs + 1] = name end end
local frames, timers = {}, {}

local function install()
    for k in pairs(WoWCompanion or {}) do WoWCompanion[k] = nil end
    WoWCompanion, WoWCompanionDB = nil, { settings = {} }
    Stub.install(_G)
    for name in pairs(allowed) do
        local getter_like = name:find("^Unit") or name:find("^Get") or name:find("^Num") or name:find("^Taxi") or name:find("^Is")
            or name == "QuestPOIGetIconInfo"
        if getter_like and not keep[name] and not notget[name] then _G[name] = getter end
    end
    for _, name in ipairs(Cs) do
        _G[name] = setmetatable({}, { __index = function(_, fn)
            if name == "C_Timer" and fn == "After" then return function(_, f) timers[#timers + 1] = f end end
            if name == "C_AddOns" then return Stub_C_AddOns[fn] end
            return table_getter
        end })
    end
    issecretvalue = is_secret
    IsEncounterInProgress = function() return true end
    CreateVector2D = function() return setmetatable({}, getmetatable(record)) end
    frames = {}
    local create = CreateFrame
    CreateFrame = function(...) local f = create(...); frames[#frames + 1] = f; return f end
end

local errors = {}
local function try(label, fn, ...)
    local ok, err = xpcall(fn, function(e) return tostring(e) .. "\n" .. debug.traceback("", 2) end, ...)
    if not ok then errors[#errors + 1] = label .. ": " .. err end
end

local function run_timers()
    for _ = 1, 5 do
        local t = timers
        timers = {}
        if #t == 0 then return end
        for _, f in ipairs(t) do try("timer", f) end
    end
end

local function fire_all(args)
    local seen = {}
    for _, f in ipairs(frames) do for e in pairs(f.events) do seen[e] = true end end
    local names = {}
    for e in pairs(seen) do names[#names + 1] = e end
    table.sort(names)
    for _, e in ipairs(names) do
        for _, f in ipairs(frames) do
            if f.events[e] and f.scripts.OnEvent then try(e, f.scripts.OnEvent, f, e, unpack(args)) end
        end
        run_timers()
    end
    return #names
end

-- Opens every frame and runs its OnShow/OnUpdate so the panels read the client too.
local function poke_frames()
    for _, f in ipairs(frames) do
        if f.scripts.OnShow then try("OnShow", f.scripts.OnShow, f) end
        if f.scripts.OnUpdate then try("OnUpdate", f.scripts.OnUpdate, f, 0.5) end
    end
end

local function scenario(fixtures)
    Stub_C_AddOns = nil
    install()
    Stub_C_AddOns = { DoesAddOnExist = function() return true end, GetAddOnMetadata = function() return "0" end, LoadAddOn = function() return false end }
    C_AddOns = Stub_C_AddOns
    WoWCompanionPlan, WoWCompanionDigest = nil, nil
    local toc = assert(io.open(root .. "/WoWCompanion.toc"))
    for line in toc:lines() do
        local file = line:match("^([%w_\\]+%.lua)%s*$")
        if file then
            local chunk, err = loadfile(root .. "/" .. file:gsub("\\", "/"))
            assert(chunk, err)
            try("load " .. file, chunk)
        end
    end
    toc:close()
    for _, f in ipairs(fixtures) do assert(loadfile("tests/fixtures/" .. f .. ".lua"))() end -- sets WoWCompanionPlan / WoWCompanionDigest
    for _, f in ipairs(frames) do
        if f.events.ADDON_LOADED and f.scripts.OnEvent then try("ADDON_LOADED", f.scripts.OnEvent, f, "ADDON_LOADED", "WoWCompanion") end
    end
    local n = 0
    for _, args in ipairs({ {}, { "player", 1, 2 } }) do
        n = fire_all(args)
        try("SLASH", function() if SlashCmdList.WOWC then SlashCmdList.WOWC("") end end)
        poke_frames()
        run_timers()
    end
    return n
end

local nevents, nscen = 0, 0
for _, fixtures in ipairs({
    {}, { "digest_full" }, { "plan_full", "digest_full" }, { "plan_areas", "digest_full" }, { "plan_areas_live" }, { "plan_here" }, { "plan_poi" },
    { "plan_errand" }, { "plan_trainerrands" }, { "plan_tripareas" }, { "plan_chores" }, { "plan_guided" }, { "plan_chain" }, { "plan_zones" },
}) do
    nevents, nscen = scenario(fixtures), nscen + 1
end

if #errors > 0 then
    local seen = {}
    for _, e in ipairs(errors) do
        local key = (e:match("^[^\n]*") or e):gsub("^[^:]*: ", "")
        if not seen[key] then seen[key] = true; say("SECRET ERROR " .. (e:match("^[^:]*") or "") .. " <- " .. (e:gsub("\n%s*%[C%].-\n","\n"):gsub("\n%s*tests/secret.-$",""))) end
    end
    say(#errors .. " error(s) escaped")
    os.exit(1)
end
say("secret guard: " .. nevents .. " event(s) fired in " .. nscen .. " scenario(s), no error escaped")
