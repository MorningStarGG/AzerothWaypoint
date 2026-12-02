-- ============================================================
-- Minimap menu ownership
-- ============================================================
--
-- A menu closes when its owner becomes hidden. DaylightUI can keep its drawer
-- open for the menu, while GW2 UI closes its drawer as part of the click.

local NS = _G.AzerothWaypointNS
local Menus = {}
NS.Internal.MinimapMenus = Menus
local drawerMenuOwner

local function IsGW2DrawerButton(button)
    local toggle = rawget(_G, "GwAddonToggle")
    return rawget(_G, "GW2_ADDON") ~= nil and toggle and toggle.container
        and type(button.GetParent) == "function" and button:GetParent() == toggle.container
end

local function IsFiniteNumber(value)
    return not (issecretvalue and issecretvalue(value)) and type(value) == "number"
        and value > -math.huge and value < math.huge
end

local function ReadDrawerBounds(button)
    local left, bottom, width, height = button:GetRect()
    local parentLeft, parentBottom = UIParent:GetRect()
    local buttonScale, parentScale = button:GetEffectiveScale(), UIParent:GetEffectiveScale()
    if not (IsFiniteNumber(left) and IsFiniteNumber(bottom)
            and IsFiniteNumber(width) and width > 0 and IsFiniteNumber(height) and height > 0
            and IsFiniteNumber(parentLeft) and IsFiniteNumber(parentBottom)
            and IsFiniteNumber(buttonScale) and buttonScale > 0 and IsFiniteNumber(parentScale) and parentScale > 0) then
        return
    end
    local scale = buttonScale / parentScale
    return left * scale - parentLeft, bottom * scale - parentBottom, width * scale, height * scale
end

local function GetDrawerMenuOwner(button)
    local ok, left, bottom, width, height = pcall(ReadDrawerBounds, button)
    if not ok or left == nil then return end
    if not drawerMenuOwner then
        drawerMenuOwner = CreateFrame("Frame", nil, UIParent)
        drawerMenuOwner:EnableMouse(false)
    end
    -- A guide action can open its own menu after the root closes. The anchor
    -- stays visible and has no scripts or mouse interaction.
    drawerMenuOwner:ClearAllPoints()
    drawerMenuOwner:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", left, bottom)
    drawerMenuOwner:SetSize(width, height)
    return drawerMenuOwner
end

local function InDrawer(owner, drawer)
    if not drawer.on or not drawer.open or not drawer.strip then return false end
    for _ = 1, 32 do
        if not owner or owner.IsForbidden and owner:IsForbidden() then return false end
        if owner == drawer.strip then return true end
        if type(owner.GetParent) ~= "function" then return false end
        owner = owner:GetParent()
    end
    return false
end

-- Daylight's native watcher already owns the timeout. Extend its keep-alive
-- inputs only for this AWP root menu, using the plugin API's reversible hook.
-- Root callbacks are shared with submenus: release only the acquired root.
function Menus.HoldDrawer(description, owner)
    local dui = rawget(_G, "DaylightUI")
    if not dui or type(dui.GetModule) ~= "function" or not dui.API or type(dui.API.For) ~= "function"
        or type(description.AddMenuAcquiredCallback) ~= "function" or type(description.AddMenuReleasedCallback) ~= "function" then
        return
    end
    local module = dui:GetModule("InfoPanel")
    local drawer = module and module.enabled and module.ns and module.ns.Drawer
    if not drawer or type(drawer.Watch) ~= "function" or not InDrawer(owner, drawer) then return end
    local api = dui.API.For("AzerothWaypoint")
    if not api or type(api.Wrap) ~= "function" or type(api.Unhook) ~= "function" then return end
    local root, handle
    description:AddMenuAcquiredCallback(function(menu)
        if type(menu.GetOwnerRegion) ~= "function" or menu:GetOwnerRegion() ~= owner or handle then return end
        root = menu
        handle = api.Wrap(drawer, "Watch", function(original, ...)
            if InDrawer(owner, drawer) then drawer.lastOver = GetTime() end
            return original(...)
        end)
    end)
    description:AddMenuReleasedCallback(function(menu)
        if menu ~= root then return end
        -- Resume the ordinary linger interval after selection, Escape or an
        -- outside click. Manual drawer closure and module disable still work.
        if handle then
            if InDrawer(owner, drawer) then drawer.lastOver = GetTime() end
            api.Unhook(handle)
            handle = nil
        end
        root = nil
    end)
end

function Menus.Open(button, generate)
    local owner = button or UIParent
    if IsGW2DrawerButton(owner) then owner = GetDrawerMenuOwner(owner) end
    local menus = NS.Internal.Menus
    local position = owner and not menus.UsesController() and type(CreateAnchor) == "function"
        and CreateAnchor("TOPLEFT", owner, "TOPRIGHT") or nil
    return menus.CreateContextMenu(owner or UIParent, function(menuOwner, description)
        Menus.HoldDrawer(description, menuOwner)
        generate(menuOwner, description)
    end, position)
end
