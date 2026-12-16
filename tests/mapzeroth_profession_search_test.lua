local NativePath = dofile("tests/native_path.lua")
local root = NativePath("forever", "Mapzeroth/")
local f = dofile("tests/service_search_fixture.lua")()
local NS, Search = f.NS, f.search
local faction, level, learned = "Alliance", 35, { [3274] = true }
---@type number?
local skill = 125
local forever = true
NS.IsWoWForever = function() return forever end
local useNativeSkill, worldReads, costReads = false, 0, 0
local professionLabels = { [3273] = "First Aid", [2259] = "Alchimie", [7620] = "Fishing", [7411] = "Enchanting" }
local prices = {}

UnitFactionGroup = function() return faction end
C_SkillInfo = {
    GetNumSkillLines = function() return 2 end,
    GetSkillLineInfo = function(i)
        if i == 1 then return { isHeader = true } end
        return { name = learned[2259] and "Alchimie" or "First Aid", rank = skill }
    end,
}
C_Spell = { GetSpellInfo = function(id) return { name = professionLabels[id] } end }
C_Map = {
    GetMapInfo = function() return { name = "Test zone" } end,
    GetAreaInfo = function(id) if id == 1337 then return "Uldaman" end end,
}

local addon = {
    RULESET = "forever",
    L = {},
    CLASS_TOKENS = {},
    PROFESSION_TRAINER_REACH = 2,
    PROFESSION_TIER_SKILL = { { 0, 75 }, { 50, 150 }, { 125, 225 }, { 200, 300 } },
    IsSpellKnown = function(id) return learned[id] == true end,
    GetPlayerStart = function() return { id = "test_start" } end,
    TravelGraph = { Build = function() return {} end, AddStart = function() return true end },
    Pathfinder = {
        FindCosts = function(_, _, _, _, _, ids)
            costReads = costReads + 1
            assert(type(ids) == "table" and next(ids), "The search priced the whole map")
            local result = {}
            for id in pairs(ids) do result[id] = prices[id] end
            return result, {}
        end
    },
}
function addon:RegisterLocale(_, strings) for key, value in pairs(strings) do self.L[key] = value end end

function addon:HasString(key) return self.L[key] ~= nil end

function addon:GetPlayerContext()
    return {
        faction = faction,
        level = level,
        knowsSpell = self.IsSpellKnown,
        professionSkill = function() if useNativeSkill then return skill end end,
    }
end

for _, file in ipairs({ "Data/Forever/Professions.lua", "Data/Forever/Pois.lua", "Data/Forever/TownNames_enUS.lua",
    "World.lua", "NodeNames.lua", "Trainers.lua", "Journey.lua" }) do
    assert(loadfile(root .. file))("Mapzeroth", addon)
end
local scan = addon.World.ForEachNode
function addon.World:ForEachNode(callback)
    worldReads = worldReads + 1
    return scan(self, callback)
end

dofile("bridge/routing/backends/mapzeroth_ground.lua")
assert(loadfile("integrations/mapzeroth_data.lua"))()
MapzerothAddon = addon
local function ranks()
    for _, entry in ipairs(Search.GetCatalog()) do
        if entry.label == "Next Profession Rank" then return entry.children end
    end
end
assert(ranks() == nil and worldReads == 0, "The search used the world before Mapzeroth built it")
addon.World:Build()
assert(ranks()[1].label == "First Aid" and ranks()[1].label == "First Aid")
assert(worldReads == 1 and costReads == 0, "Browsing the menu rebuilt the world index or priced a route")

prices = { BOOK_FIRSTAID_2805 = 120, BOOK_FIRSTAID_13476 = 1 }
f.command("next rank first aid")
assert(#f.calls == 1 and f.calls[1].title == "Deneb Walker" and f.calls[1].map == 1417)
assert(f.calls[1].meta.queueSourceType == "transient_source" and f.calls[1].meta.backendOverride == nil)
assert(Search.Request(ranks()[1].query) and f.calls[2].x == f.calls[1].x, "Menu and slash resolved different locations")

skill = 124
f.command("next rank first aid")
assert(#f.calls == 2 and costReads == 2, "A book was offered before the required skill")
skill = nil
f.command("next rank first aid")
assert(costReads == 2, "An unknown skill satisfied an authored requirement")
learned, skill, level = { [7924] = true }, 225, 34
Search.InvalidateCapabilities()
prices = { RANKQUEST_FIRSTAID_12939 = 140, RANKQUEST_FIRSTAID_12920 = 2 }
f.command("next rank first aid")
assert(costReads == 2, "The Artisan quest ignored the level requirement")
level, useNativeSkill = 35, true
f.command("next rank first aid")
assert(f.calls[3].title == "Doctor Gustaf VanHowzen", "The Artisan quest used the wrong faction or rank")

faction, learned, skill = "Horde", { [2259] = true }, 50
Search.InvalidateCapabilities()
prices = { TRAINER_ALCHEMY_2391 = 50, TRAINER_ALCHEMY_3184 = 1, TRAINER_ALCHEMY_3347 = 80 }
local alchemy = ranks()[1]
assert(alchemy.label == "Alchimie" and alchemy.query.profession == "alchemy")
assert(Search.ResolveQuery("next rank alchimie") == alchemy.query and
    Search.ResolveQuery("trainer alchemy").service == "trainer")
f.command("next rank alchemy")
local expected = addon.World:GetNode("TRAINER_ALCHEMY_2391")
assert(f.calls[4].map == expected.mapID and f.calls[4].x == expected.x, "The cheapest eligible trainer was not selected")
prices = {}
f.command("next rank alchemy")
assert(#f.calls == 4 and f.messages[#f.messages]:find("could be reached", 1, true))

faction, learned, skill = "Alliance", { [7411] = true }, 75
Search.InvalidateCapabilities()
local feathermoon = assert(addon.World:GetNode("TRAINER_ENCHANTING_7949"))
local tower = assert(addon.World:GetNode("TRAINER_ENCHANTING_11072"))
local before = costReads
local enchanting = ranks()[1]
assert(enchanting.query.profession == "enchanting" and costReads == before and worldReads == 1)
prices = { [feathermoon.id] = 1, TRAINER_ENCHANTING_1317 = 100 }
assert(Search.Request(enchanting.query) and f.calls[5].x == feathermoon.x and f.calls[5].map == feathermoon.mapID)

learned, skill = { [7412] = true }, 150
local trainer = assert(feathermoon.npcs[1])
prices[tower.id], trainer.teaches = 200, { 7413 }
f.command("next rank enchanting")
assert(f.calls[6].x == tower.x and f.calls[6].map == tower.mapID, "A spell list overrode a titled trainer's rank limit")
trainer.teaches = nil
tower.npcs[1].tier, tower.npcs[1].teaches = nil, nil
f.command("next rank enchanting")
assert(#f.calls == 6, "A trainer was selected with no evidence that it teaches the next rank")

local annora = assert(addon.World:GetNode("TRAINER_ENCHANTING_11073"))
local uldaman = assert(addon.World:GetNode(annora.inside))
learned, skill = { [7413] = true }, 225
Search.InvalidateCapabilities()
prices = { [annora.id] = 1 }
f.command("next rank enchanting")
local result = f.calls[7]
assert(result and result.map == uldaman.mapID and result.x == uldaman.x and result.y == uldaman.y)
assert(result.title == "Enchanting trainer (inside Uldaman)")

local alliance = assert(addon.World:GetNode("BANK_C1433_95_718"))
local horde = assert(addon.World:GetNode("BANK_C1413_500_292"))
local powderfuse = assert(addon.World:GetNode("BANK_C2548_767_543"))
local scanned, priced = worldReads, costReads
local hasBank
for _, entry in ipairs(Search.GetCatalog()) do
    if entry.query and entry.query.service == "banker" then hasBank = true end
end
assert(hasBank and Search.GetCatalog() == Search.GetCatalog() and worldReads == scanned and costReads == priced)
prices = { [alliance.id] = 100, [horde.id] = 1, [powderfuse.id] = 120 }
f.command("bank")
assert(f.calls[8].map == alliance.mapID and f.calls[8].x == alliance.x)
assert(f.calls[8].meta.searchKind == "npc_banker" and f.calls[8].meta.backendOverride == nil)
faction = "Horde"
prices[alliance.id], prices[horde.id] = 1, 100
f.command("bank")
assert(f.calls[9].map == horde.mapID and f.calls[9].x == horde.x)
prices[powderfuse.id] = 2
f.command("bank")
assert(f.calls[10].map == powderfuse.mapID and f.calls[10].x == powderfuse.x)

local phase, container = addon.World.GetPhase, addon.World:GetNodeContainer(powderfuse.id)
addon.World.GetPhase = function(self, value)
    if value == container then return "test-bank-phase", 1 end
    return phase(self, value)
end
f.command("bank")
assert(f.calls[11].map == horde.mapID, "A bank in another or unknown phase was offered")
addon.World.GetPhase = phase

Search.Register("zygor", {
    label = "Zygor",
    Find = function(query)
        if query.service == "banker" then return { mapID = 1, x = .2, y = .3, title = "Guide bank" } end
    end
})
priced = costReads
f.command("bank")
assert(f.calls[12].title == "Guide bank" and costReads == priced, "Mapzeroth displaced a guide search")
assert(not Search.Request(Search.Query("banker"), "dugi") and #f.calls == 12,
    "An explicit guide search spilled into the global fallback")

forever = false
assert(ranks() == nil, "Retail exposed the Forever search")
forever = true
MapzerothAddon = nil
assert(ranks() == nil, "The catalog kept data from a missing runtime")
print("Mapzeroth next-rank search verified against native trainer, book and quest data")
