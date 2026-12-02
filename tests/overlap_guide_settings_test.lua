-- Each decision writes its guide's switch. An idle guide can still expose
-- the saved preference, and a missing settings owner is read-only.
local runtime = {
    questierouter = { db = { arrow = { shown = true } } },
    apr = { settings = { profile = { showArrow = true } } },
    rxp = { settings = { profile = { disableArrow = false } } },
    polestar = {}
}
local ready, routed, character = true, "apr", {}
---@type table<string, any>
local I = { GetCharacterDB = function() return character end }
local NS = {
    Internal = I,
    IsWoWForever = function() return true end,
    IsAddonInstalled = function() return false end,
    IsRoutingEnabled = function() return true end,
    GetActiveGuideProvider = function() return routed end,
    GetGuideTrackerViewerProviderSettings = function() return { enabled = true } end
}
_G.AzerothWaypointNS, _G.AzerothWaypointCharDB = NS, character
_G.InCombatLockdown = function() return false end
local z = { db = { profile = { arrowshow = true } } }
NS.ZGV = function() return z end
function z:SetOption(group, cmd)
    assert(group == "Navi" and (cmd == "arrowshow off" or cmd == "arrowshow on"))
    self.db.profile.arrowshow = cmd == "arrowshow on"
end

local d = { chardb = { [7] = true, [10] = false, [11] = false } }
_G.DugisGuideViewer = d
function d:UserSetting(k) return self.chardb[k] end

function d:SetDB(v, k)
    assert(k == 7); self.chardb[k] = v
end

local p = { ["nav.arrow"] = true, ["nav.useTomTomArrow"] = false, ["nav.arrowToFollower"] = false }
_G.PolestarDB = { settings = p }
runtime.polestar.Get = function(k) return p[k] end
runtime.polestar.Set = function(k, v)
    assert(k == "nav.arrowToFollower"); p[k] = v
end
local draws, hides, fires, refreshes = 0, 0, 0, 0
runtime.rxp.arrowFrame = { Hide = function() hides = hides + 1 end }
runtime.rxp.DrawArrow = function(frame)
    assert(frame == runtime.rxp.arrowFrame); draws = draws + 1
end
runtime.apr.Arrow = { RefreshVisibility = function() refreshes = refreshes + 1 end }
function runtime.questierouter:Fire(event)
    assert(event == "SETTINGS_CHANGED"); fires = fires + 1
end

for key, field in pairs({ apr = "APRProvider", rxp = "RXPProvider", polestar = "PolestarProvider", questierouter = "QuestieRouterProvider" }) do
    local r = runtime[key]
    I[field] = {
        GetRuntime = function() return r end,
        GetSnapshot = function() return { state = ready and "ready" or "idle", id = "guide", target = true } end
    }
end
dofile("interface/overlap_review.lua")
dofile("interface/overlap_sources.lua")
local review = I.OverlapReview
local function find(id)
    for _, row in ipairs(review.Rows()) do if row.source.id == id then return row end end
end
for _, id in ipairs({ "zygor", "dugi", "apr", "rxp", "questierouter", "polestar" }) do
    local on = assert(find(id))
    assert(on.enabled and on.active, id)
    if id == "polestar" then
        assert(on.choices[1].label == "Hide Polestar's arrow while followed")
        assert(on.source.onLabel == "May show while followed")
    elseif id == "questierouter" then
        assert(on.source.detail:find("/qr settings", 1, true) and on.source.detail:find("/qr arrow", 1, true))
    end
    on.choice = "native"
    local ok, problem = review.Apply({ on })
    assert(ok and not problem, id)
    local off = assert(find(id))
    assert(off.enabled == false and not off.active, id)
    if id == "polestar" then
        assert(p["nav.arrowToFollower"] and p["nav.arrow"] and not p["nav.useTomTomArrow"])
        assert(off.choices[1].label == "Allow Polestar's arrow while followed")
        assert(off.source.offLabel == "Hides while followed")
    end
    off.choice = "native"
    ok, problem = review.Apply({ off })
    local restored = assert(find(id))
    assert(ok and not problem and restored.enabled and restored.reviewed, id)
end
assert(p["nav.arrow"] and not p["nav.useTomTomArrow"] and not p["nav.arrowToFollower"])
assert(not d.chardb[10] and not d.chardb[11])
assert(draws == 1 and hides == 1 and fires == 2 and refreshes == 2)
ready = false
local idle = assert(find("apr"))
assert(idle.enabled and not idle.active and #idle.choices == 1)
runtime.apr.settings = nil
NS.IsAddonInstalled = function(name) return name == "APR" end
NS.IsAddonLoaded = function() return false end
NS.IsAddonEnabledForCurrentCharacter = function() return true end
local unloaded = assert(find("apr"))
assert(not unloaded.owner and unloaded.enabled == nil and #unloaded.choices == 0 and unloaded.unavailable == "unloaded")
print("Guide overlap settings round trip through each native switch; idle and unavailable states stay distinct")
