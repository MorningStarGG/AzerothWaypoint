local path = dofile("tests/native_path.lua")
local native = dofile("tests/guide_parity/native_function.lua")
local function ReadSource(client, file)
    local input = assert(io.open(path(client, file)))
    local source = input:read("*a")
    input:close()
    return source
end
local function SetOrder(namespace, key)
    namespace.GetGuideTrackerViewerOrder = function() return { key } end
end
local function Has(catalog, service, subject)
    local search = AzerothWaypointNS.Internal.ServiceSearch
    local key = search.Key(assert(search.Query(service, subject)))
    for _, entry in ipairs(catalog) do
        if entry.children then
            for _, child in ipairs(entry.children) do if search.Key(child.query) == key then return true end end
        elseif search.Key(entry.query) == key then
            return true
        end
    end
    return false
end
for _, client in ipairs({ "retail", "forever" }) do
    local f = dofile("tests/service_search_fixture.lua")()
    local search = f.search
    f.NS.IsWoWForever = function() return client == "forever" end
    UnitClass = function() return "Rogue", "ROGUE" end
    local z, ww = f.z, f.ww
    z.IsRetail, z.IsForever = client == "retail", client == "forever"
    z.IconSets = { WorldQuest = {} }
    local function Copy(value)
        if type(value) ~= "table" then return value end
        local copy = {}; for k, v in pairs(value) do copy[k] = Copy(v) end; return copy
    end
    z.F = { DeepCopy = Copy }
    local coords = setmetatable({}, { __index = function() return { 0, 1, 0, 1 } end })
    local addon = client == "forever" and "ZygorGuidesViewerForever" or "ZygorGuidesViewer"
    native(client, addon .. "/WhoWhere.lua", "WW:SetupMenuArray", { WW = ww, ZGV = z, CLASS_ICON_TCOORDS = coords })
    ww:SetupMenuArray()
    local data = assert(loadfile(path(client,
        addon .. (client == "forever" and "/Data-Forever/NPCData.lua" or "/Data-Retail/NPCData.lua"))))
    data(addon, z)
    z.NPCData.raw = z._NPCData
    local catalog = search.GetCatalog()
    assert(Has(catalog, "trainer", "alchemy") and Has(catalog, "repair"))
    local function CheckMenus(entries)
        for _, entry in ipairs(entries) do
            if entry.menuList then
                CheckMenus(entry.menuList)
            elseif not entry.nofunc then
                local name = entry.type or entry.text
                if name == "Poisons" then assert(Has(catalog, "poisons")) end
                if name == "Reagents" then assert(Has(catalog, "reagents")) end
                if name == "Mage" then assert(Has(catalog, "class", "MAGE")) end
            end
        end
    end
    CheckMenus(ww.Types)
    assert(not Has(catalog, "class", "MAGE") or client == "forever")
    if client == "retail" then
        assert(search.ZygorServiceMatches(z, "workshop", "alchemy", nil, 2112, .3618, .7110))
        assert(not search.ZygorServiceMatches(z, "workshop", "alchemy", 243357, 2112, .3618, .7110))
        assert(not search.ZygorServiceMatches(z, "workshop", "alchemy", 185545, 2112, .3639, .7170),
            "A trainer near the workshop established the workshop destination")
    else
        local id = tonumber(assert(z.NPCData.raw.ClassShaman):match("(%d+)="))
        assert(search.ZygorServiceMatches(z, "class", "SHAMAN", id))
        assert(not search.ZygorServiceMatches(z, "class", "MAGE", id))
    end
    local provider
    f.NS.IsZygorLoaded = function() return true end
    f.NS.GetZygorAssetPath = function(p) return p end
    f.NS.IsValidGuideRouteTarget = function(t) return t ~= nil end
    f.NS.GetGuideResolverCacheToken = function() return 1, 1 end
    f.NS.RegisterGuideTargetProvider = function(_, value) provider = value end
    f.NS.ResolveGuideContentSnapshot = function() return { semanticKind = "guide" } end
    local classNPC = client == "forever" and tonumber(z.NPCData.raw.ClassShaman:match("(%d+)="))
    local goal = client == "retail" and { action = "create", skill = "Alchemy" } or
        { action = "trainer", npcid = classNPC }
    z.CurrentStep = { goals = { goal } }
    local getClass = UnitClass
    UnitClass = function() return "Shaman", "SHAMAN" end
    f.NS.ExtractGuideRouteTargetFromZygor = function()
        return { title = "Guide destination", source = "step.goal#1", mapID = 2112, x = .3618, y = .7110 }
    end
    assert(loadfile("integrations/guides/presentation.lua"))()
    local previousTradeSkill = C_TradeSkillUI
    local skillReads = 0
    C_TradeSkillUI = {
        GetProfessionInfoBySkillLineID = function(id)
            assert(id == 2154); skillReads = skillReads + 1
            return { professionID = 2154, parentProfessionID = 171 }
        end
    }
    for _ = 1, 10 do assert(f.NS.Internal.GuidePresentation.Profession(2154) == "alchemy") end
    assert(skillReads == 1)
    C_TradeSkillUI = previousTradeSkill
    assert(loadfile("integrations/guides/zygor/zygor_provider.lua"))()
    local expectedIcon = client == "retail" and "npc_workshop_alchemy" or "gossip_shaman"
    assert(provider.extractTarget().destinationServiceIcon == expectedIcon)
    goal.action = "buy"
    assert(not provider.extractTarget().destinationServiceIcon,
        "Zygor reused service evidence after the native action changed")
    if client == "retail" then
        local professionData = ReadSource(client, addon .. "/Code-Retail/Profession.lua")
        local tradeskills = assert(professionData:match("ZGVP%.tradeskills = (%b{})"))
        z.Professions = { tradeskills = assert(loadstring("return " .. tradeskills))() }
        local guide = ReadSource(client, addon .. "/Guides-Retail/Professions/ZygorProfessionsHordeLEGION.lua")
        goal.action = "skillmax"
        goal.skill = assert(guide:match("Train Legion Alchemy |skillmax ([^,]+),%d+|goto"))
        assert(provider.extractTarget().destinationServiceIcon == "npc_trainer_alchemy")
    end
    UnitClass = getClass
    assert(search.GetCatalog() == catalog and #f.callbacks == 0 and #f.calls == 0)
end

dofile("tests/dugi_provider_test.lua")
local NS, dugi = AzerothWaypointNS, assert(rawget(_G, "DugisGuideViewer"))
local search = NS.Internal.ServiceSearch
SetOrder(NS, "dugi")
UnitClass = function() return "Rogue", "ROGUE" end
UnitFactionGroup = function() return "Horde" end
local npcSearches = 0
dugi.IterateAllFindNearestPoints = function()
    npcSearches = npcSearches + 1; error("Catalog iterated native NPC searches")
end
dugi.Modules.WorldMapTracking.GetDistance = function() error("Catalog calculated distance") end
for _, client in ipairs({ "retail", "forever" }) do
    local env = {}
    local toc = assert(io.open(path(client, "DugisGuideViewerZ/DugisGuideViewerZ.toc"), "r"))
    local entry
    for line in toc:lines() do
        if line:match("WorldMapTrackingPoints%.lua%s*$") then
            entry = line:match("^%s*(.-)%s*$"); break
        end
    end
    toc:close()
    assert(entry, "Missing Dugi tracking catalog in " .. client .. " manifest")
    local file = entry:gsub("%[Game%]", client == "forever" and "Camelot" or "Mainline"):gsub("\\", "/")
    local data = assert(loadfile(path(client, "DugisGuideViewerZ/" .. file)))
    setfenv(data, setmetatable(env, { __index = _G }))()
    _G.DugisWorldMapTrackingPoints = assert(env.DugisWorldMapTrackingPoints)
    _G.CollectedWorldMapTrackingPoints_v2 = { Horde = { [1412] = {} } }
    local catalog = search.GetCatalog()
    assert(Has(catalog, "trainer", "alchemy") and Has(catalog, "food") and Has(catalog, "reagents"))
    assert(Has(catalog, "class", "ROGUE") and not Has(catalog, "class", "MAGE"))
    assert(search.GetCatalog() == catalog)
    local list = CollectedWorldMapTrackingPoints_v2.Horde[1412]
    list[#list + 1] = "10:coords:1:Dragonriding"
    assert(Has(search.GetCatalog(), "training", "name:Dragonriding"))
    assert(not search.Request(search.Query("class", "MAGE"), "dugi"), "Dugi substituted the player's class")
    assert(npcSearches == 0, "An incompatible class request reached Dugi's native search")
end

local fixture = dofile("tests/polestar_integration_test.lua")
local r = fixture.runtime
NS, search = AzerothWaypointNS, AzerothWaypointNS.Internal.ServiceSearch
SetOrder(NS, "polestar")
local source = ReadSource("forever", "Polestar/Nav/Nearby.lua")
local literal = assert(source:match("local KINDS = (%b{})"))
local chunk = assert(loadstring("return " .. literal))
setfenv(chunk, { L = setmetatable({}, { __index = function(_, key) return key end }) })
local loaded, installed, enabled, finds, loads = false, true, true, 0, 0
C_AddOns = { DoesAddOnExist = function() return installed end }
NS.IsAddonEnabledForCurrentCharacter = function() return enabled end
r.Codex = {
    IsLoaded = function() return loaded end,
    Load = function()
        loads = loads + 1; error("Catalog loaded the Codex")
    end
}
local playerInfo = { class = "ROGUE", faction = "Horde", level = 20 }
r.Compat.GetPlayerInfo = function() return playerInfo end
r.Compat.SKILL_LINES = { alchemy = 171, ["first aid"] = 129 }
r.Nav.nearby = {
    KINDS = chunk(),
    Find = function() finds = finds + 1 end,
    Fits = function(kind) return kind.key ~= "bullets" end,
    Weapons = function() return { { line = 173, label = "Daggers" } } end
}
local catalog = search.GetCatalog()
assert(Has(catalog, "class", "ROGUE") and Has(catalog, "trainer", "alchemy") and Has(catalog, "weapon", 173))
assert(not Has(catalog, "class", "MAGE") and not Has(catalog, "bullets") and not Has(catalog, "poisons"))
for _ = 1, 100 do assert(search.GetCatalog() == catalog) end
assert(loads == 0 and finds == 0 and not loaded, "Menu warmed the native search/database")
enabled = false
assert(not Has(search.GetCatalog(), "trainer", "alchemy"))
installed, enabled, loaded = false, true, true
assert(Has(search.GetCatalog(), "trainer", "alchemy"), "Loaded Codex was discarded")
assert(not search.Request(search.Query("class", "MAGE"), "polestar") and finds == 0)
assert(not search.Request(search.Query("weapon", 43), "polestar") and finds == 0,
    "Ineligible weapon request reached native search")

local alliance = ReadSource("forever", "Polestar_Guides_Alliance/Guides.lua")
local training, trainer
for record in alliance:gmatch('{ t = "train", class = true, zone = 1455,[^\r\n]+') do
    local candidate = record:match('(%b{})%s*,?[^\r\n]*')
    local npc = record:match('({ npc = %d+, npcName = "Eldrun Stormbreaker".-%b{}%s*})')
    if candidate and npc then
        training = assert(loadstring("return " .. candidate))()
        trainer = assert(loadstring("return " .. npc))()
        break
    end
end
assert(training and trainer, "The installed Polestar guide has no Eldrun training record")
local wp = r.Engine.GetWaypoint()
local step = wp.stepIndex
r.Engine.GetGuide().steps = { [step] = { goals = { training } } }
wp.goalIndex, wp.map, wp.x, wp.y = 1, trainer.map, trainer.x, trainer.y
local row = r.Engine.GetStepView(step).goals[1]
row.t, row.npc, row.npcName, row.quest = training.t, trainer.npc, trainer.npcName, nil
playerInfo = { class = trainer.classes[1] }
fixture.fire("STEP_CHANGED"); fixture.drain()
local target = fixture.provider.extractTarget()
assert(target.destinationServiceIcon == "gossip_shaman" and target.mapID == trainer.map)
print(
    "Installed service metadata, class identity, Dugi collection caching and Polestar demand-loaded capabilities passed")
