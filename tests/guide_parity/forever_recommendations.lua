-- Feed each installed guide the current game facts and its own step format.
-- These fixtures start at recommendation publication. Neither fixture runs a
-- leveling-route optimizer or borrows text from the expected AWP projection.
local path = dofile("tests/native_path.lua")
local function loadNative(addon, file, ns)
    assert(loadfile(path("forever", addon .. "/" .. file .. ".lua")))(addon, ns)
end
local function noop() end

local function eligible(stop, q)
    local action = q.kind or stop.kind
    return action == "accept" and q.state == "available" or action == "turnin" and q.state == "ready"
        or action == "objective" and q.state == "active"
end

local function ordered(stop, current)
    local result = {}
    for i, q in ipairs(stop.quests) do
        if eligible(stop, q) then result[#result + 1] = i end
    end
    -- A distinct stop or a native mixed-action row has its own selected pin.
    local selected = stop.quests[current]
    if selected and (stop.kind == "mixed" or not stop.npc and not stop.instruction)
        and eligible(stop, selected) then
        for i, index in ipairs(result) do
            if index == current then
                table.remove(result, i); table.insert(result, 1, index); break
            end
        end
    end
    return result
end

local function bind(fn, values)
    for i = 1, 60 do
        local name = debug.getupvalue(fn, i)
        if not name then break end
        if values[name] then debug.setupvalue(fn, i, values[name]) end
    end
end

local function aurora(f, scenario)
    local stop = scenario.stop
    local names, quests, hints = {}, {}, {}
    local r = {
        L = function(text) return text end,
        Player = { log = {}, done = {}, level = 21 },
        DB = {
            Available = function() return true end,
            quests = quests,
            QuestName = function(id) return quests[id].name end,
            NpcName = function(id) return names[id] end,
            Q = function() return {} end
        },
        Nav = { Player = function() return nil end, Between = function() return 0 end },
        Learn = { TopFeature = noop, Features = function() return {} end },
        UI = { PreviewRows = function() return 2 end },
        db = {},
        char = {},
        SPECIALQ = {},
        Specials = { Hint = function(id) return hints[id] end, StepText = noop },
    }
    C_Timer.NewTicker = noop
    loadNative("AuroraGuide", "Planner", r)
    loadNative("AuroraGuide", "API", r)
    local p = r.Planner
    -- Normally these three upvalues are set by Build before it launches the
    -- database indexing job. Keep the installed describer and pin selector.
    bind(p.Describe, { Nav = r.Nav, DB = r.DB, P = r.Player })
    bind(p.DescribeRaw, { Nav = r.Nav, DB = r.DB, P = r.Player })
    bind(p.PinCandidate, { Nav = r.Nav, DB = r.DB, P = r.Player })
    p.built = true
    local acts = {}
    for _, i in ipairs(ordered(stop, scenario.current)) do
        local q = stop.quests[i]
        local kind = q.kind or stop.kind
        local npc = q.npc or stop.npc
        local src = npc and { { "npc", i } } or stop.objectName and { { "object", i } } or {}
        names[i] = npc
        quests[q.id] = { name = q.name, starters = src, finishers = src }
        local point = { map = f.map, x = f.x + (q.offset or 0), y = f.y }
        local a = {
            kind = kind == "objective" and "do" or kind,
            qid = q.id,
            q = quests[q.id],
            points = { point },
            pt = point,
            who = npc or stop.objectName
        }
        local obj = stop.objective
        if obj then
            a.texts = { obj.text }
            r.Player.log[q.id] = { objectives = { { text = obj.text, have = 0, need = 1 } } }
        end
        local hint = obj and obj.instruction or not stop.objectName and stop.instruction
        if hint then r.SPECIALQ[q.id], hints[q.id] = {}, hint end
        acts[#acts + 1] = a
    end
    -- PinCandidate retains the published goal's identity even when multiple
    -- other acceptable handoffs are nearby.
    for _, a in ipairs(acts) do p.steps[#p.steps + 1] = assert(p:PinCandidate(a.qid, nil, acts)) end
    _G.AuroraGuide = r
    f.load("integrations/guides/auroraguide/source")
    f.load("integrations/guides/auroraguide/provider")
    local api = f.NS.Internal.AuroraGuideProvider
    api.RefreshNow(true)
    assert(not api.lastError, api.lastError)
    return f.NS.GetGuideTargetProvider("auroraguide").extractTarget()
end

local function beeline(f, scenario)
    local stop = scenario.stop
    local r = {
        Style = {
            C = {},
            Hex = function() return "" end,
            QuestColor = noop,
            Kind = function(s) return { verb = s.k == "accept" and "Accept" or "Turn in" } end
        }
    }
    _G.SlashCmdList = {}
    _G.LibStub = function() return {} end
    loadNative("Beeline", "Core", r)
    loadNative("Beeline", "Util", r)
    r.Jobs = { Inside = function() return false end }
    r.State = { Quest = function() return {} end }
    loadNative("Beeline", "Engine", r)
    loadNative("Beeline", "UI/Card/Text", r)
    r.ENGLISH = true
    r.db, r.char = { showNext = 0 }, {}
    local route = { id = "parity", title = "Test guide", steps = {} }
    for i, q in ipairs(stop.quests) do
        local a = q.kind or stop.kind
        route.steps[i] = {
            k = a == "objective" and "obj" or a,
            q = q.id,
            name = q.name,
            npc = q.npc or stop.npc,
            text = stop.objective and stop.objective.text,
            note = stop.objective and stop.objective.instruction or stop.instruction,
            m = f.map,
            x = f.x + (q.offset or 0),
            y = f.y
        }
    end
    r.Engine.current = ordered(stop, scenario.current)[1]
    r.MapSpot = function(i) return nil, i end
    _G.BeelineData = route
    f.load("integrations/guides/beeline/navigation")
    -- The ownership lifecycle is exercised with the real marker, flight and
    -- delegation modules in beeline_integration_test. Here a guide owns routing.
    f.NS.Internal.BeelineNavigation.IsOwned = function() return true end
    f.load("integrations/guides/beeline/provider")
    local api = f.NS.Internal.BeelineProvider
    api.RefreshNow(true)
    assert(not api.lastError, api.lastError)
    return f.NS.GetGuideTargetProvider("beeline").extractTarget()
end
return { auroraguide = aurora, beeline = beeline }
