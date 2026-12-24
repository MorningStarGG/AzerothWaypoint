-- Run installed WoW-Pro methods against AWP's real provider on both clients.
local fixture = dofile("tests/guide_parity/fixture.lua")
local adapters = dofile("tests/guide_parity/native_adapters.lua")
local native = dofile("tests/guide_parity/native_function.lua")
local path = dofile("tests/native_path.lua")
local noop = fixture.noop

local function loadProgress(client, env)
    local parser = path(client, "WoWPro/WoWPro_Parser.lua")
    local input = assert(io.open(parser, "rb"))
    local source = input:read("*a")
    input:close()
    local start = assert(source:find("local function SkippedPrerequisitesBlock", 1, true))
    local finish = assert(source:find("-- Unskip a step", start, true))
    setfenv(assert(loadstring(source:sub(start, finish - 1), "@" .. parser)), env)()
    setfenv(assert(loadfile(path(client, "WoWPro/WoWPro_QID.lua"))), env)()
end

for _, client in ipairs({ "retail", "forever" }) do
    local scenario = {
        current = 1,
        stop = {
            kind = "accept",
            quests = {
                { id = 201, name = "Shared title", state = "available" },
                { id = 202, name = "Shared title", state = "available" },
            }
        }
    }
    local f = fixture.setup(client, scenario)
    adapters.wowpro(f, scenario, client)
    local w, ns = f.native.runtime, f.NS
    local api, adapter = ns.Internal.WoWProProvider, ns.GetGuideTargetProvider("wowpro")
    local db, char = rawget(_G, "WoWProDB"), rawget(_G, "WoWProCharDB")
    local progress = { completion = {}, skipped = {} }
    char.Guide.fixture, char.skippedQIDs = progress, {}
    char.AutoTurnin = true
    local messages, onTaxi, zone, questID, turnins = {}, false, "Start", 202, 0
    local env = {
        WoWPro = w,
        WoWProDB = db,
        WoWProCharDB = char,
        abs = math.abs,
        _G = {
            IsShiftKeyDown = function() return false end,
            UnitOnTaxi = function() return onTaxi end,
            GetZoneText = function() return zone end,
            GetSubZoneText = function() return "" end,
            GetTitleText = function() return "Shared title" end,
            GetQuestID = function() return questID end,
            IsQuestCompletable = function() return true end,
            CompleteQuest = function() turnins = turnins + 1 end,
        }
    }
    w.dbp, w.print, w.UpdateGuide = noop, noop, noop
    w.GetActiveStickyCount = function() return 1 end
    w.GetPlayerZonePosition = function() return nil, nil, f.map end
    w.IsQuestFlaggedCompleted = function() return false end
    w.RegisterMessage = function(_, name, fn) messages[name] = fn end
    w.SendMessage = function(_, name) if messages[name] then messages[name]() end end
    w.CompleteStep = function(index) progress.completion[index] = true end
    w.rows, w.GuideUpdated = { { index = 2 }, { index = 1 } }, true
    w.GuideList = { scrollBox = { guides = { { GID = "fixture" }, { GID = "missing" } } }, Hide = noop }
    env.GuideListMixin = w.GuideList.scrollBox
    for _, method in ipairs({ "ActiveStepIndex", "PLAYER_CONTROL_LOST_PUNTED", "TryCompletePendingTaxi",
        "QUEST_PROGRESS_PUNTED" }) do
        native(client, "WoWPro/WoWPro_Events.lua", "WoWPro." .. method, env)
    end
    native(client, "WoWPro/WoWPro_AutoComplete.lua", "WoWPro.AutoCompleteZone", env)
    native(client, "WoWPro/WoWPro_Broker.lua", "WoWPro:GuideFormalName", env)
    native(client, "WoWPro/WoWPro_Broker.lua", "WoWPro:LoadGuide", env)
    native(client, "WoWPro/WoWPro_GuideList.lua", "GuideListMixin:SelectListItem", env)
    native(client, "WoWPro/WoWPro_GuideList.lua", "WoWPro:GuideTabFrame_RowOnClick", env)
    loadProgress(client, env)
    string.split = function(delimiters, text)
        local parts = {}
        for part in tostring(text):gmatch("[^" .. delimiters .. "]+") do parts[#parts + 1] = part end
        return unpack(parts)
    end
    string.trim = function(text) return text:match("^%s*(.-)%s*$") end
    adapter.installHooks()
    local function refresh()
        api.Schedule("release")
        f.flush()
        assert(not api.lastError, api.lastError)
        return api.GetSnapshot()
    end
    local function compile(line)
        w.restrictionSource = { line }
        w.GuideLoaded, w.GuideUpdated = true, false
        w:SendMessage("WoWPro_PostLoadGuide")
    end
    local function update()
        w:SendMessage("WoWPro_PostUpdateGuide")
        w.GuideUpdated = true
        f.flush()
    end
    local list = w.GuideList.scrollBox
    list:SelectListItem(2)
    list:SelectListItem(3)
    w.GuideTabFrame_RowOnClick({ GID = "missing" })
    f.flush()
    assert(not ns.GetActiveGuideProvider(), "Rejected selection took navigation")
    list:SelectListItem(1)
    assert(ns.GetActiveGuideProvider() == "wowpro", "Valid re-selection failed")
    ns.State.routing.activeGuideProvider = nil
    w.Guides.other, list.guides[3] = { zone = "Other" }, { GID = "other" }
    list:SelectListItem(3)
    compile(13)
    f.flush()
    assert(api.GetSnapshot().state == "loading" and not ns.GetActiveGuideProvider())
    ns.Internal.ServiceSearch.Cancel()
    update()
    assert(not ns.GetActiveGuideProvider(), "Late choice displaced a newer destination")
    w.GuideTabFrame_RowOnClick({ GID = "fixture", module = { UpdateGuideList = noop } })
    compile(7)
    update()
    assert(ns.GetActiveGuideProvider() == "wowpro")
    w.action[1], w.QID[1], w.step[1] = "T", "201", "Shared title"
    w.QUEST_PROGRESS_PUNTED("QUEST_PROGRESS")
    assert(turnins == 0, "Duplicate title triggered the wrong turn-in")
    questID = 201
    w.QUEST_PROGRESS_PUNTED("QUEST_PROGRESS")
    assert(turnins == 1)

    w.action[1], w.QID[1], w.step[1] = "F", nil, "Landing"
    w.targetzone = { "Landing" }
    local s = refresh()
    local target = assert(s.target)
    assert(adapter.getFlightInstruction(target))
    ns.SetGuideRouteTarget(f.authority, target, "wowpro")
    assert(f.authority.target.authoredFlight and adapter.isFlightCurrent(f.authority.target))
    w.rows[2].index = 2
    assert(not adapter.extractTarget() and not adapter.getFlightInstruction(target))
    w.rows[2].index = 1
    onTaxi = true
    w.PLAYER_CONTROL_LOST_PUNTED("PLAYER_CONTROL_LOST")
    zone = "Landing"
    assert(not w.TryCompletePendingTaxi("ZONE_CHANGED") and not progress.completion[1])
    onTaxi, zone = false, "Start"
    assert(not w.TryCompletePendingTaxi("PLAYER_CONTROL_GAINED"))
    zone = "Landing"
    assert(w.TryCompletePendingTaxi("ZONE_CHANGED") and not w.TaxiPendingStep)
    assert(not adapter.extractTarget() and not adapter.getFlightInstruction(target))
    assert(not refresh().target)
    progress.completion[1] = nil
    refresh()
    progress.skipped[1] = true
    assert(not adapter.isFlightCurrent(target))
    progress.skipped[1] = nil
    onTaxi = true
    w.PLAYER_CONTROL_LOST_PUNTED("PLAYER_CONTROL_LOST")
    local uid = { target.mapID, target.x, target.y }
    api.ObserveTomTom("added", uid)
    compile(9)
    assert(not api.RunAction("next", s.id, s.current, nil, s.epoch))
    assert(not adapter.getFlightInstruction(target))
    update()
    api.ObserveTomTom("removed", uid)
    s = refresh()
    assert(s.target and s.target.guideStepIdentity ~= target.guideStepIdentity)
    assert(not adapter.getFlightInstruction(target) and adapter.getFlightInstruction(s.target))
    assert(not api.RunAction("next", s.id, s.current, nil, s.epoch - 1))
    assert(w.TaxiPendingStep == 1 and not progress.completion[1], "AWP modified native taxi progress")
    local previousFlight = s.target
    w:LoadGuide("other")
    assert(not adapter.isFlightCurrent(previousFlight))
    compile(9)
    update()
    assert(not adapter.getFlightInstruction(previousFlight) and adapter.getFlightInstruction(api.GetSnapshot().target))
    w:LoadGuide("fixture")
    compile(9)
    update()
    assert(not adapter.getFlightInstruction(previousFlight), "Returning to the old guide revived its flight ticket")

    w.action[1], w.QID[1], w.step[1] = "A", "201&202", "Shared title"
    w.action[2], w.QID[2], w.step[2] = "A", "203", "Dependent"
    w.action[3], w.QID[3], w.step[3] = "C", "204", "Chained"
    w.stepcount, w.prereq = 3, { [2] = "201&202", [3] = "203^205" }
    s = refresh()
    local ok, reason, preview = api.RunAction("skip", s.id, s.current, nil, s.epoch)
    assert(not ok and reason == "confirm_skip" and preview == "- Dependent\n")
    char.skippedQIDs[205] = true
    ok, reason, preview = api.ConfirmSkip(api.pendingSkip)
    assert(not ok and reason == "confirm_skip" and preview == "- Dependent\n- Chained\n")
    assert(not next(progress.skipped))
    assert(api.ConfirmSkip(api.pendingSkip) and progress.skipped[3])
    w.action[1] = "D"
    assert(not api.RunAction("skip", s.id, s.current, nil, s.epoch))
    local reads = api.counters.read
    for _ = 1, 100 do w:SendMessage("WoWPro_PostUpdateGuide") end
    f.flush()
    assert(api.counters.read == reads + 1, "Native updates were not coalesced")
    w:SendMessage("WoWPro_PostUpdateGuide")
    f.flush()
    assert(api.counters.read == reads + 1, "Unchanged guide rebuilt its snapshot")
    print(client ..
    " WoW-Pro selection, duplicate titles, flight lifecycle, recompilation and prerequisite checks passed")
end
