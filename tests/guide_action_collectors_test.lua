local f = assert(loadfile("tests/daylight_fixture.lua"))()
assert(loadfile("core/core.lua"))()
assert(loadfile("core/scheduling.lua"))()
assert(loadfile("integrations/guides/presentation.lua"))()
assert(loadfile("integrations/guides/source_runtime.lua"))()
local NS = AzerothWaypointNS
local Common = NS.Internal.GuideTrackerViewer
Common.CreateNativeFrameCloak = function() return { Refresh = function() end } end
local actionSettings = { types = {} }
NS.GetGuideActionSettings = function() return actionSettings end
NS.GetGuideTrackerViewerProviderSettings = function() return {} end
assert(loadfile("integrations/guides/guide_actions.lua"))()
local A = Common.GuideActions
local function Button(attributes)
    local button = { attributes = attributes, scripts = {}, shown = true }
    function button:GetAttribute(key) return self.attributes[key] end

    function button:SetAttribute(key, value) self.attributes[key] = value end

    function button:GetScript(key) return self.scripts[key] end

    function button:IsShown() return self.shown end

    function button:GetNormalTexture() return nil end

    return button
end
local function API(native, snapshot)
    return { GetRuntime = function() return native end, GetSnapshot = function() return snapshot end, Subscribe = function() end }
end
local function Art(file, coords)
    return {
        GetTexture = function() return file end,
        GetTexCoord = function() return unpack(coords or {}) end,
    }
end
_G.C_Item = { GetItemNameByID = function() return "Item" end, GetItemIconByID = function() return 123 end }
local spellLookups = 0
_G.C_Spell = {
    GetSpellInfo = function()
        spellLookups = spellLookups + 1; return { name = "Spell", iconID = 234 }
    end
}
local zButton = Button({ itemid = 42, macrotext1 = "#showtooltip Item\n/use item:42", type = "macro" })
_G.ZGV = { CurrentGuide = { title = "z" }, CurrentStepNum = 5, ActionBar = { Buttons = { zButton } } }
assert(loadfile("integrations/guides/zygor/actions.lua"))()
local model = A.providers.zygor.collect(); A.models.zygor = model
assert(model.actions[1].kind == "item" and model.actions[1].payload == 42 and model.actions[1].category == "items")
zButton.attributes["shift-macrotext1"] = "/native alternate"
model = A.providers.zygor.collect()
assert(model.actions[1].kind == "native", "Zygor alternate procedure was discarded")
assert(model.actions[1].tooltipKind == "item" and model.actions[1].tooltipID == 42,
    "A native macro lost its explicit tooltip identity")
local zTalk = Button({ type = "macro", macrotext1 = "/cleartarget\n/target Mull Thunderhorn\n/tm 1" })
local zOverlay = {
    button = zTalk,
    icon = Art("zygor-sheet", { .1, .2, .1, .4, .3, .2, .3, .4 }),
    tooltip = "Talk to Mull Thunderhorn"
}
local zActive = { [zOverlay] = true }
local talkGoal = { action = "talk", num = 2, npcid = 2981, npc = "Mull Thunderhorn" }
ZGV.CurrentStep = { goals = { { action = "accept", num = 1, npc = "Mull Thunderhorn" }, talkGoal } }
ZGV.L = { ["stepgoal_talk to"] = "Talk to %s" }
ZGV.Localizers = { GetTranslatedNPC = function(_, _, name) return name end }
ZGV.IconSets = { ActionBarIcons = { file = "zygor-sheet" } }
ZGV.ActionBar.Buttons = { zTalk }
ZGV.ActionBar.ButtonOverlayPool = { EnumerateActive = function() return next, zActive end }
model = A.providers.zygor.collect(); A.models.zygor = model
local zAction = model.actions[1]
assert(zAction.kind == "native" and zAction.label == "Talk to Mull Thunderhorn")
assert(zAction.framedIcon and zAction.owner == A.providers.zygor.goalOwner(talkGoal, 5)
    and zAction.category == "friendly", "Existing Zygor NPC action did not retain its frame or specific goal")
assert(zAction.icon == "zygor-sheet" and zAction.iconCoords[3] == .1 and zAction.iconCoords[8] == .4)
assert(A.providers.zygor.collect() == model, "Unchanged Zygor artwork rebuilt its action")
zOverlay.icon = Art("zygor-sheet", { .3, .2, .3, .4, .5, .2, .5, .4 })
local zChanged = A.providers.zygor.collect()
assert(zChanged ~= model and zChanged.actions[1].iconCoords[1] == .3 and zAction.iconCoords[1] == .1,
    "Pooled Zygor artwork changed the prepared action or missed a crop-only update")
ZGV.CurrentStep.goals[3] = { action = "talk", num = 3, npcid = 2981, npc = "Mull Thunderhorn" }
assert(A.providers.zygor.collect().actions[1].owner == 5, "An ambiguous Zygor target was assigned to an arbitrary goal")
zActive[zOverlay] = nil
local released = A.providers.zygor.collect().actions[1]
assert(not released.icon and not released.framedIcon, "Released Zygor artwork was carried into a new observation")
do
    assert(loadfile("integrations/guides/zygor/professions.lua"))()
    local crafted
    local goal = { action = "create", num = 1, spellid = 2330, spell = "Minor Healing Potion" }
    ZGV.CurrentStep = { num = 5, goals = { goal } }
    ZGV.Professions = { KnowsRecipe = function() return true end }
    ZGV.GOALTYPES = { create = { onclick = function(g) crafted = g end } }
    local button = Button({
        type = "macro",
        macrotext1 =
        "#showtooltip Minor Healing Potion\n/run ZGV.ActionBar:CreateGoaltype(1)"
    })
    ZGV.ActionBar.Buttons = { button }
    local action = assert(A.providers.zygor.collect().actions[1])
    assert(action.owner == "goal:5:1" and action.tooltipID == 2330 and not A.IsSecureNative(action))
    assert(A.InvokeNative("zygor", action, "LeftButton", true) and not crafted)
    assert(A.InvokeNative("zygor", action, "LeftButton", false) and crafted == goal)
    local other = { action = "create", num = 1, spellid = 2337 }
    ZGV.CurrentStickies = { { num = 3, goals = { other } } }
    assert(#A.providers.zygor.collect().actions == 0, "Ambiguous preexisting native slot acquired a recipe")
    ZGV.CurrentStep.goals[1], crafted = other, nil
    assert(not A.InvokeNative("zygor", action, "LeftButton", false) and not crafted)
    ZGV.ActionBar.SetButton = function(_, kind, object, _, slot)
        assert(kind == "create" and object == goal and slot == 1)
    end
    ZGV.db = { profile = { enable_actionbar = true } }
    A.providers.zygor.install()
    ZGV.ActionBar:SetButton("create", goal, nil, 1)
    assert(#A.providers.zygor.collect().actions == 0, "A captured sticky recipe acquired the current step's slot")
    ZGV.CurrentStep.goals[1] = goal
    ZGV.ActionBar:SetButton("create", goal, nil, 1)
    action = assert(A.providers.zygor.collect().actions[1])
    assert(A.InvokeNative("zygor", action, "RightButton", false) and not crafted)
    assert(A.InvokeNative("zygor", action, "LeftButton", false) and crafted == goal)
end
local dItem = Button({ ["type*"] = "item", ["item*"] = "item:42", ["shift-type*"] = "dugisHandler" })
local dTarget = Button({ type = "macro", macrotext = "/native target procedure" })
_G.DugisGuideViewer = { Modules = { Target = { Frame = dTarget, lastSetQuestIndex = 5 } } }
_G.DugisItemButton = dItem; _G.DugisGuideUser = { CurrentQuestIndex = 5 }; _G.CurrentTitle = "d"
NS.IsDugiLoaded = function() return true end
NS.Internal.DugiPresentation = { ResolveStep = function() return { action = "kill" } end }
assert(loadfile("integrations/guides/dugi/actions.lua"))()
model = A.providers.dugi.collect()
assert(model.actions[1].category == "items" and model.actions[1].kind == "native",
    "Dugi wildcard/modifier binding was misclassified")
assert(model.actions[1].tooltipKind == "item" and model.actions[1].tooltipID == 42)
assert(model.actions[2].category == "hostile" and model.actions[2].owner == 5)
local rSpell = Button({ type1 = "spell", spell = "Spell" }); rSpell.itemId, rSpell.spell, rSpell.name = 17, true, "Spell"
local rTarget = Button({ type = "macro", macrotext = "/cleartarget\n/targetexact Person" }); rTarget.targetData = {
    name =
    "Person"
}
local rEnemy = Button({ type = "macro", macrotext = "/cleartarget\n/targetexact Enemy\n/tm ~8" }); rEnemy.targetData = {
    name =
    "Enemy"
}
rTarget.icon = Art(345)
local rxp = {
    currentGuide = { group = "g", name = "r" },
    GetGuideProgress = function() return 5 end,
    enabledFrames = {},
    settings = { profile = {} },
    targeting = {}
}
NS.Internal.RXPProvider = API(rxp, { id = "g||r", current = 5, state = "ready" })
NS.Internal.RXPPresentation = { Call = function(object, method) return object[method]() end }
assert(loadfile("integrations/guides/rxp/actions.lua"))()
assert(#A.providers.rxp.collect().actions == 0 and #A.providers.rxp.frames() == 0,
    "Late native windows were advertised before being created")
if os.getenv("AWP_TEST_SUITE") ~= "standalone" then
    local loadNative = dofile("tests/guide_parity/native_function.lua")
    local function noop() end
    local env = { addon = rxp, _G = {}, L = function(label) return label end }
    env.AceGUI = {
        Create = function(_, widget)
            assert(widget == "RXPV2MiniFrame")
            return {
                frame = { RegisterEvent = noop, SetScript = noop },
                SetAutoAdjustHeight = noop,
                SetPoint = noop,
                UpdateTheme = noop,
                SetTitle = noop,
                SetScale = noop,
                SetHeight = noop,
                Hide = noop
            }
        end
    }
    loadNative("forever", "RXPGuides/ActiveItemFrame.lua", "addon:CreateActiveItemFrame", env)
    loadNative("forever", "RXPGuides/Targeting.lua", "addon.targeting:CreateTargetFrame", env)
    rxp:CreateActiveItemFrame()
    rxp.targeting:CreateTargetFrame()
else
    rxp.activeItemWindow = { frame = {}, buttonList = {} }
    rxp.targeting.activeTargetWindow = { frame = {}, friendlyTargetButtons = {}, enemyTargetButtons = {} }
end
local items, targets = rxp.activeItemWindow, rxp.targeting.activeTargetWindow
items.buttonList[1], targets.friendlyTargetButtons[1], targets.enemyTargetButtons[1] = rSpell, rTarget, rEnemy
function items.frame:GetChildren() return rSpell end

function targets.frame:GetChildren() return rTarget, rEnemy end

local cloaked = A.providers.rxp.frames()
assert(cloaked[1] == items.frame and cloaked[2] == rSpell and cloaked[3] == targets.frame
    and cloaked[4] == rTarget and cloaked[5] == rEnemy and #cloaked == 5,
    "The action cloak did not find the native widget frames and their controls")
model = A.providers.rxp.collect()
local before = spellLookups
A.models.rxp = model
local reused = A.providers.rxp.collect()
assert(reused == model and spellLookups == before, "Unchanged native observations repeated spell metadata lookups")
assert(model.actions[1].kind == "spell" and model.actions[1].payload == 17)
assert(model.actions[1].tooltipKind == "spell" and model.actions[1].tooltipID == 17)
assert(model.actions[2].kind == "target" and model.actions[2].payload == "Person")
assert(model.actions[2].icon == 345)
assert(
    model.actions[3].kind == "native" and model.actions[3].category == "hostile" and
    model.actions[3].label == "Target Enemy",
    "RXP marking was replaced by a plain target or lost its target name")
rTarget.IsVisible = function() return false end
assert(#A.providers.rxp.collect().actions == 2, "RXP exposed an individually shown button inside a hidden native frame")
rTarget.IsVisible = nil
rTarget.attributes.macrotext = "/cleartarget\n/target [@party1]\n/follow party1"
local follow = A.providers.rxp.collect().actions[2]
assert(
    follow.native == rTarget and follow.kind == "native" and A.IsSecureNative(follow) and follow.label == "Follow Person",
    "Follow Leader lost its native binding or was treated as a plain target")
assert(not A.IsCurrent("rxp", model.actions[2]), "A reused button could still invoke its old action")
if os.getenv("AWP_TEST_SUITE") ~= "standalone" then
    local loadNative = dofile("tests/guide_parity/native_function.lua")
    local grouped, leader, pings = false, false, true
    local env = {
        addon = rxp,
        SendMacroPing = function() error("Collecting a button sent a ping") end,
        IsInGroup = function() return grouped end,
        UnitIsGroupLeader = function() return leader end,
        _G = {
            GetCVarBool = function(key)
                assert(key == "enablePings"); return pings
            end
        },
    }
    loadNative("forever", "RXPGuides/Targeting.lua", "addon.targeting:ConfigureTargetButton", env)
    rxp.game = "FOREVER"
    rxp.targeting.GetMarkerIndex = function() return 8 end
    rxp.settings.profile.pingActiveFriendlyTarget = true
    rxp.settings.profile.pingActiveEnemyTarget = true
    local targeting = rxp.targeting
    local function checkPing(btn, index, name, kind, ping)
        targeting:ConfigureTargetButton(btn, name, kind, 1, true)
        local action = A.providers.rxp.collect().actions[index]
        assert(action.native == btn and action.kind == "native" and A.IsSecureNative(action))
        assert(action.label == "Target " .. name .. " (" .. ping .. " ping)")
        assert(btn:GetAttribute("macrotext"):find("/tm ", 1, true), "Lost the native raid mark")
    end
    checkPing(rTarget, 2, "Person", "friendly", "Assist")
    checkPing(rEnemy, 3, "Enemy", "mob", "Attack")
    checkPing(rEnemy, 3, "Enemy", "unitscan", "Warning")
    grouped = true
    targeting:ConfigureTargetButton(rTarget, "Person", "friendly", 1, false)
    assert(A.providers.rxp.collect().actions[2].kind == "target", "Party member advertised a leader-only ping")
    leader = true
    targeting:ConfigureTargetButton(rTarget, "Person", "friendly", 1, false,
        "/cleartarget\n/target [@party1]\n/follow party1")
    local pingFollow = A.providers.rxp.collect().actions[2]
    assert(pingFollow.label == "Follow Person (Assist ping)" and pingFollow.native == rTarget)
    pings = false
    targeting:ConfigureTargetButton(rTarget, "Person", "friendly", 1, true)
    assert(A.providers.rxp.collect().actions[2].label == "Target Person" and not A.IsCurrent("rxp", pingFollow))
end
local replacedFrame = {}
rxp.targeting.activeTargetWindow = { frame = replacedFrame, friendlyTargetButtons = {}, enemyTargetButtons = {} }
assert(#A.providers.rxp.collect().actions == 1 and A.providers.rxp.frames()[3] == replacedFrame,
    "The collector or cloak kept using a replaced native widget")
local aItem = Button({ type1 = "item", item = "item:42" }); aItem.attribute = "item"
local aTarget = Button({ type1 = "macro", macrotext = "/native APR targeting" })
local questHost = { key = "123-1" }; aTarget.questHost = questHost
local apr = {
    ActiveRoute = "a",
    PlayerID = "player",
    currentStep = { questsList = { ["123-1"] = { IconButton = aItem } } },
    RaidIconButtons = { buttons = { aTarget } }
}
_G.APRData = { player = { a = 5 } }
NS.Internal.APRProvider = API(apr, { state = "ready", current = 5 })
assert(loadfile("integrations/guides/apr/actions.lua"))()
model = A.providers.apr.collect()
assert(#model.actions == 2 and model.actions[1].kind == "item" and model.actions[1].owner == "123-1")
assert(model.actions[2].native == aTarget and model.actions[2].owner == "123-1", "APR's current target rail was missed")
local wItem = Button({ type1 = "item", item1 = "item:42" })
local wTrash = Button({ type1 = "click1" }); wTrash.scripts.OnClick = function() end
local wOverlay = Button({ type1 = "click1" })
local wPet = Button({ type = "SwitchPet" }); wPet.SwitchPet = function() end
local wTargetArt = Button({})
local wTarget = Button({ type = "macro", macrotext = "/native targeting" })
local wJumpArt = Button({ type = "jump" }); wJumpArt.scripts.OnClick = function() end
local wJump = Button({ type = "click" })
local wow = {
    ActiveStep = 5,
    rows = { { index = 5, itembuttonSecured = wItem },
        { index = 6, itembutton = wTrash,      itembuttonSecured = wOverlay }, { index = 7, itembuttonSecured = wPet },
        {
            index = 8,
            targetbutton = wTargetArt,
            targetbuttonSecured = wTarget,
            targeticon = Art(456),
            jumpbutton = wJumpArt,
            jumpbuttonSecured = wJump,
            jumpicon = Art(457)
        } },
    use = { [6] = "*13" }
}
_G.WoWProDB = { char = { currentguide = "w" } }
NS.Internal.WoWProProvider = API(wow, { state = "ready", id = "w", current = 5 })
local wowRevision = 1
NS.Internal.WoWProProvider.GetStepIdentity = function(index) return wowRevision .. ":" .. index end
assert(loadfile("integrations/guides/wowpro/actions.lua"))()
model = A.providers.wowpro.collect()
assert(model.actions[1].kind == "item" and model.actions[1].payload == 42)
assert(model.actions[2].native == wTrash and model.actions[2].category == "cleanup",
    "Cleanup bypassed native confirmation callback")
assert(model.actions[3].category == "pets" and model.actions[3].kind == "native")
assert(model.actions[4].native == wTarget and model.actions[4].icon == 456,
    "WoWPro lost the visible artwork of the target overlay")
assert(model.actions[5].native == wJumpArt and model.actions[5].icon == 457,
    "WoWPro guide jump skipped the visible callback")
assert(A.IsCurrent("wowpro", model.actions[4]))
wow.rows[4].index = 9
assert(not A.IsCurrent("wowpro", model.actions[4]), "Recycled sticky target survived a row change")
wow.rows[4].index = 8
wowRevision = 2
assert(not A.IsCurrent("wowpro", model.actions[1]), "Recompiled step retained its old item action")
local pItem = Button({ type = "item", item = "item:42" })
local pTarget = Button({ type = "macro", macrotext = "/native mixed targets" })
local pRow = Button({ type = "macro", macrotext = "/native row targeting" }); pRow.applied, pRow.kind = "Mob", "mob"
pRow.npc, pRow.face, pRow.Mark = 901, "model", Art("polestar-crosshair")
pRow.Model = { drawn = 901, GetDisplayInfo = function() return 902 end }
local polestarStep = 5
local polestar = {
    Engine = { GetGuide = function() return { id = "p" } end, GetStepIndex = function() return polestarStep end },
    QoL = { Buttons = { item = pItem, target = pTarget, rows = { pRow } } }
}
local psSnapshot = { state = "ready", id = "p", current = 4, rawCurrent = 5 }
NS.Internal.PolestarProvider = API(polestar, psSnapshot)
assert(loadfile("integrations/guides/polestar/polestar_presentation.lua"))()
assert(loadfile("integrations/guides/polestar/actions.lua"))()
model = A.providers.polestar.collect()
assert(model.step == 5 and model.actions[2].category == "hostile" and model.actions[3].native == pRow)
assert(model.actions[3].portrait == 902 and model.actions[3].icon == "polestar-crosshair")
pRow.Model.drawn = 903
assert(not A.providers.polestar.collect().actions[3].portrait,
    "Polestar displayed a portrait belonging to a previous target")
do
    local listeners, events, stepChanged = {}, {}
    polestar.On = function(event, callback) listeners[event] = callback end
    polestar.RegisterEvent = function(event, callback) events[event] = callback end
    polestar.QoL.OnStep = function(callback) stepChanged = callback end
    local questVersion = 0
    polestar.QoL.Coalesce = function(callback)
        local seen
        return callback, function()
            if questVersion ~= seen then
                seen = questVersion; callback()
            end
        end
    end
    local savedRefresh = NS.RefreshGuideTrackerViewerProvider
    actionSettings.inline = true
    NS.RefreshGuideTrackerViewerProvider = function() end
    pTarget.attributes.type2 = "macro"
    local pingMacro = "/native mixed targets\n/ping [@target]"
    pTarget.attributes.macrotext2 = pingMacro
    A.providers.polestar.install()
    local placed = assert(listeners.QUEST_BUTTONS_PLACED)
    placed()
    f.Flush()
    local original = A.models.polestar.actions[2]
    assert(A.IsCurrent("polestar", original))

    pTarget.attributes.macrotext2 = "/updated right-click target\n/ping [@target]"
    placed()
    f.Flush()
    local updated = A.models.polestar.actions[2]
    assert(updated ~= original and A.IsCurrent("polestar", updated),
        "A right-click macro change left the current Polestar action stale")

    pTarget.attributes.type2 = nil
    placed()
    f.Flush()
    local current = A.models.polestar.actions[2]
    assert(current ~= updated and A.IsCurrent("polestar", current),
        "Removing the right-click action type left the Polestar action stale")

    pTarget.attributes.macrotext = pingMacro
    placed()
    f.Flush()
    assert(A.IsCurrent("polestar", A.models.polestar.actions[2]), "Left-click ping toggle did not refresh")
    local received = A.counters.received
    placed()
    assert(A.counters.received == received, "Unchanged Polestar bindings queued a refresh")

    local item, reads, shouldShow, hidden, paused, onTaxi, itemOption = 17117, 0, false, false, false, false, true
    polestar.Get = function(key)
        assert(key == "ui.shown"); return shouldShow
    end
    polestar.Hidden = function() return hidden end
    polestar.PauseHides = function(part)
        assert(part == "window"); return paused
    end
    polestar.QoL.On = function(key)
        assert(key == "itemButton"); return itemOption
    end
    polestar.Compat = { IsOnTaxi = function() return onTaxi end }
    polestar.QoL.Buttons.ChooseQuestItem = function()
        reads = reads + 1; return item
    end
    pItem.shown, pTarget.shown, pRow.shown = false, false, false
    local view = {
        index = 5,
        goals = {
            { index = 1, t = "accept", status = "done",   quest = 6661, text = "Accept Deeprun Rat Roundup" },
            { index = 2, t = "use",    status = "active", item = 17117, quest = 6661,                       text = "Use Rat Catcher's Flute" },
        }
    }
    local buildStep = NS.Internal.PolestarPresentation.BuildStep
    local function SetStep() psSnapshot.steps = { buildStep(polestar, view) } end
    local function PublishedItem()
        f.Flush()
        local actions = A.models.polestar.actions
        assert(#actions <= 1, "Native and fallback actions both appeared")
        return actions[1]
    end
    SetStep()
    listeners.SETTING_CHANGED("ui.shown")
    local action = assert(PublishedItem())
    local itemRow = psSnapshot.steps[1].rows[2]
    assert(action.kind == "item" and action.payload == 17117 and not action.native and A.IsCurrent("polestar", action))
    assert(action.owner == "goal:5:2" and action.owner == itemRow.objectiveKey and itemRow.actionStepOwner == 5,
        "The flute was not tied to its own row")
    assert(reads == 1)
    A.Request("polestar"); f.Flush()
    assert(reads == 1 and PublishedItem() == action, "An unrelated refresh repeated Polestar's item selection")

    item = nil
    events.BAG_UPDATE_DELAYED()
    assert(not A.IsCurrent("polestar", action) and not PublishedItem(), "A removed bag item remained usable")
    item, questVersion = 99, 1
    events.QUEST_LOG_UPDATE()
    local questItem = assert(PublishedItem())
    assert(questItem.payload == 99 and questItem.owner == 5, "An item without a proven row was not grouped with the step")
    local readsAfterQuest = reads
    events.QUEST_LOG_UPDATE(); A.Request("polestar"); f.Flush()
    assert(reads == readsAfterQuest and PublishedItem() == questItem, "An unchanged quest log repeated item selection")

    item = 17117
    view.goals[3] = { index = 3, t = "use", status = "pending", item = 17117, text = "Use the same item again" }
    SetStep(); stepChanged()
    assert(PublishedItem().owner == 5, "An item shared by two goals was attached to an arbitrary row")
    view.goals[3] = nil
    SetStep(); stepChanged()
    assert(PublishedItem().owner == itemRow.objectiveKey)
    local oldStepItem = PublishedItem()
    polestarStep, item = 6, 100
    assert(not A.IsCurrent("polestar", oldStepItem), "The flute survived a guide step change before publication")
    stepChanged()
    local nextStepItem = assert(PublishedItem())
    assert(nextStepItem.step == 6 and nextStepItem.payload == 100 and nextStepItem.owner == 6)
    polestarStep, item = 5, 17117
    stepChanged(); f.Flush()

    onTaxi = true; events.PLAYER_CONTROL_LOST()
    assert(not PublishedItem(), "A quest item was offered on a flight")
    onTaxi = false; events.PLAYER_CONTROL_GAINED()
    assert(PublishedItem())
    hidden = true; listeners.POLESTAR_HIDDEN()
    assert(not PublishedItem(), "Hiding all of Polestar still offered its quest item")
    hidden, paused = false, true; listeners.POLESTAR_PAUSED()
    assert(not PublishedItem(), "Paused Polestar still offered a quest item")
    paused, itemOption = false, false; listeners.SETTING_CHANGED("qol.itemButton")
    assert(not PublishedItem(), "Polestar's disabled item button was ignored")
    itemOption = true; listeners.SETTING_CHANGED("qol.itemButton")
    actionSettings.types.items = false
    assert(not PublishedItem(), "Disabling AWP item actions still selected a hidden quest item")
    actionSettings.types.items = nil; A.Request("polestar", true)
    local fallback = assert(PublishedItem())
    local readsWhileHidden = reads
    shouldShow, pItem.shown, pItem.itemID = true, true, 17117
    pItem.attributes.item = "item:17117"
    listeners.SETTING_CHANGED("ui.shown"); placed()
    assert(not A.IsCurrent("polestar", fallback) and PublishedItem().native == pItem and reads == readsWhileHidden,
        "Reopening Polestar did not restore the native action cleanly")
    actionSettings.inline = nil
    NS.RefreshGuideTrackerViewerProvider = savedRefresh
end
local qTarget = Button({ type1 = "macro", macrotext1 = "/native QR target" })
qTarget.targetName, qTarget.entry, qTarget.icon = "Person", { kind = "friendly" }, Art(567)
local function QRItem(id)
    local button = Button({ type1 = "item", item1 = "item:" .. id })
    button.itemId = id
    return button
end
local qSourceItem, qRequiredItem, qNextItem, qUnassociatedItem = QRItem(42), QRItem(43), QRItem(44), QRItem(45)
local qItems, qTargets = f.Frame(), f.Frame()
qItems.buttons, qTargets.buttons = { qSourceItem, qRequiredItem, qNextItem, qUnassociatedItem }, { qTarget }
local qTask = { kind = "objective", questIds = { 10, 20 } }
local qNextTask = { kind = "objective", questIds = { 30 } }
local qPlan = { guide = { key = "q" }, steps = { qTask, qNextTask } }
local queryFailed = false
local questFields = {
    [10] = { sourceItemId = 42 },
    [20] = { requiredSourceItems = { 43 } },
    [30] = { requiredSourceItems = 44 },
}
local qr = {
    ActiveFrames = { items = qItems, targets = qTargets },
    Planner = { plan = qPlan },
    Bridge = {
        QuestieDB = {
            QueryQuestSingle = function(questID, field)
                if queryFailed then error("QuestieDB is not ready") end
                return questFields[questID][field]
            end
        }
    }
}
assert(loadfile("integrations/guides/questierouter/questierouter_presentation.lua"))()
local taskKey = NS.Internal.QuestieRouterPresentation.TaskKey
local qSnapshot = { state = "ready", id = "q", current = 5, taskKey = taskKey(qTask), taskQuestIDs = qTask.questIds }
NS.Internal.QuestieRouterProvider = API(qr, qSnapshot)
NS.Internal.QuestieRouterProvider.TaskKey = taskKey
assert(loadfile("integrations/guides/questierouter/actions.lua"))()
local collectQR = A.providers.questierouter.collect
model = collectQR()
assert(model.step == 5 and model.actions[5].owner == qSnapshot.taskKey and model.actions[5].icon == 567,
    "QuestieRouter's target owner did not match its Viewer task row")
assert(
    model.actions[1].kind == "item" and model.actions[1].payload == 42 and model.actions[1].owner == qSnapshot.taskKey,
    "QuestieRouter's source item did not retain its item binding and task owner")
assert(model.actions[2].owner == qSnapshot.taskKey, "A required item for another quest in the task was omitted")
assert(not model.actions[3].owner and not model.actions[4].owner,
    "Unrelated or unassociated items were assigned to the task")
A.models.questierouter = model
assert(collectQR() == model, "Unchanged QuestieRouter items rebuilt the action model")

qr.ActiveFrames.queued = true
assert(collectQR().actions[1].owner == qSnapshot.taskKey, "A queued redraw for the same task hid its item")
qPlan.steps[1] = qNextTask
model = collectQR()
assert(not model.actions[1].owner and not model.actions[3].owner and not model.actions[5].owner,
    "Old snapshot claimed the native action buttons after the plan changed")
qSnapshot.current, qSnapshot.taskKey, qSnapshot.taskQuestIDs = 6, taskKey(qNextTask), qNextTask.questIds
qr.ActiveFrames.queued, qr.ActiveFrames.pending = nil, true
model = collectQR()
assert(not model.actions[3].owner and not model.actions[5].owner, "A task switch reused buttons before the native redraw")
qr.ActiveFrames.pending = nil
model = collectQR()
assert(not model.actions[1].owner and model.actions[3].owner == qSnapshot.taskKey,
    "The new task lost its scalar required item or inherited the previous quest item")

queryFailed = true
model = collectQR()
assert(#model.actions == 5 and not model.actions[3].owner,
    "Unavailable quest data lost panel actions or retained an old match")
queryFailed = false
assert(collectQR().actions[3].owner == qSnapshot.taskKey, "Recovered quest data did not restore the item owner")

local beeStep = {}
local beeRoute = { steps = { beeStep, _gen = 1 } }
local beeSnapshot = {
    id = "b",
    state = "ready",
    active = 1,
    actionStep = beeStep,
    sourceRoute = beeRoute,
    sourceList = beeRoute.steps,
    sourceGeneration = 1,
    controlsSig = "beeline step 1",
    actions = {
        { kind = "target", category = "friendly", payload = "Regthar Deathgate", owner = "target" },
        { kind = "item",   category = "items",    payload = 42,                  owner = "item" },
    },
}
BeelineData = beeRoute
NS.Internal.BeelineProvider = API({ Engine = { CardAt = function() return 1 end } }, beeSnapshot)
Common.SourceViewer = { Register = function() return {} end }
assert(loadfile("integrations/guides/beeline/viewer.lua"))()
local beeActions = A.providers.beeline.collect().actions
assert(beeActions[1].label == "Target Regthar Deathgate" and beeActions[1].kind == "target")
assert(beeActions[2].icon == 123 and beeActions[2].label == "Item" and beeActions[2].tooltipID == 42)
assert(beeActions[2].owner == "item" and A.providers.beeline.isActionCurrent(beeActions[2]))
beeSnapshot.controlsSig = "beeline step 2"
assert(not A.providers.beeline.isActionCurrent(beeActions[2]))

f.flavor = "retail"; A.providers.polestar = nil
assert(loadfile("integrations/guides/polestar/actions.lua"))()
assert(not A.providers.polestar, "Forever-only actions registered on Retail")
print("guide_action_collectors_test: passed")
