-- Use the installed action factory on both clients. Neither the macro nor
-- its protected click is executed by this fixture.
local f = dofile("tests/daylight_fixture.lua")
dofile("core/core.lua")
dofile("core/scheduling.lua")
dofile("integrations/guides/presentation.lua")
dofile("integrations/guides/source_runtime.lua")
local NS = AzerothWaypointNS
local Common = NS.Internal.GuideTrackerViewer
Common.CreateNativeFrameCloak = function() return { Refresh = function() end } end
NS.GetGuideActionSettings = function() return { types = {} } end
NS.GetGuideTrackerViewerProviderSettings = function() return {} end
dofile("integrations/guides/guide_actions.lua")
local A = Common.GuideActions
dofile("integrations/guides/zygor/actions.lua")
local Native = dofile("tests/guide_parity/native_function.lua")

local function Button()
    local b = { attributes = {} }
    function b:GetAttribute(key) return self.attributes[key] end

    function b:SetAttribute(key, value) self.attributes[key] = value end

    function b:GetScript() end

    function b:IsShown() return true end

    return b
end
local function Texture(file)
    local t = { file = file }
    function t:SetTexture(value) self.file, self.atlas = value, nil end

    function t:GetTexture() return self.file end

    function t:SetTexCoord(...) self.coords = { ... } end

    function t:GetTexCoord() return unpack(self.coords or {}) end

    function t:SetAtlas(value) self.atlas = value end

    function t:GetAtlas() return self.atlas end

    function t:SetDesaturated() end

    return t
end
local exitTexture = "Interface\\Vehicles\\UI-Vehicles-Button-Exit-Up"
GetFileIDFromPath = nil
local function collect()
    local model = A.providers.zygor.collect()
    A.models.zygor = model
    return assert(model.actions[1]), model
end
for _, client in ipairs({ "retail", "forever" }) do
    local addon = client == "retail" and "ZygorGuidesViewer" or "ZygorGuidesViewerForever"
    local sheet = "Interface\\AddOns\\" .. addon .. "\\Skins\\actionbar"
    local button, overlay = Button(), { icon = Texture() }
    overlay.SetAllPoints, overlay.Show, overlay.SetAlpha, overlay.UpdateCooldown = function() end, function() end,
        function() end, function() end
    local pool = { Acquire = function() return overlay end, EnumerateActive = function() return next,
            { [overlay] = true } end }
    local bar = { KeyboundButtons = { button }, ButtonOverlayPool = pool, Buttons = {} }
    ZGV = {
        db = { profile = { enable_actionbar = true } },
        IsRetail = client == "retail",
        ActionBar = bar,
        CurrentGuide = { title = client },
        CurrentStepNum = 1,
        CurrentStep = { goals = { { num = 1, action = "outvehicle", script = "VehicleExit()" } } },
        IconSets = {
            ActionBarIcons = {
                file = sheet,
                SCRIPT = {
                    AssignToTexture = function(_, texture)
                        texture:SetTexture(sheet); texture:SetTexCoord(.375, .5, 0, 1)
                    end
                }
            }
        }
    }
    local env = { ZGV = ZGV, ActionBar = bar, ZygorActionButtonOverlay_Mixin = overlay }
    Native(client, addon .. "/ActionBar.lua", "ActionBar:SetButton", env)
    Native(client, addon .. "/ActionBar.lua", "ZygorActionButtonOverlay_Mixin:Setup", env)
    bar:SetButton("script", "VehicleExit()", nil, 1)
    assert(overlay.tooltip == "VehicleExit()" and overlay.icon.file == sheet)
    local action, model = collect()
    local output = Texture()
    A.PaintIcon(output, action)
    assert(output.file == exitTexture and output.coords[1] == .140625 and output.coords[8] == .859375)
    assert(action.kind == "native" and action.category == "helpers" and action.semanticIcon == "vehicle_exit")
    assert(A.IsSecureNative(action) and A.IsCurrent("zygor", action) and not action.framedIcon)
    assert(button:GetAttribute("macrotext1") == "/run VehicleExit()")
    overlay.icon:SetTexture(nil)
    action, model = collect()
    A.PaintIcon(output, action)
    assert(output.file == exitTexture)
    overlay.icon:SetTexture(134400)
    local _, reused = collect()
    assert(reused == model, "Stable semantic art rebuilt the model")
    button:SetAttribute("macrotext1", "/run VehicleExit(); print('another action')")
    action = collect(); A.PaintIcon(output, action)
    assert(not action.semanticIcon and output.file == "Interface\\Icons\\INV_Misc_Book_11")
    button:SetAttribute("macrotext1", "/run AnotherAction()")
    button:SetAttribute("shift-macrotext1", "/run VehicleExit()")
    assert(not collect().semanticIcon, "An alternate binding mislabeled the primary action")
end
print("Installed Retail and Forever vehicle exit actions retain their native binding and correct artwork")
