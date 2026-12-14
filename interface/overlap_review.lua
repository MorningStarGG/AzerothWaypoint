-- ============================================================
-- Addon overlap review
-- ============================================================
--
-- A review captures the settings owner, saved switch, overlap eligibility and
-- (for reload-only switches) the running state. Only the
-- character's explicit acknowledgments survive a reload.

local NS = _G.AzerothWaypointNS
local I = NS.Internal
local Review = { label = "Navigation Compatibility" }
I.OverlapReview = Review
local sources, order, dirty, offered, byAddon = {}, {}, {}, {}, {}
local started, scheduled, waiting, applying
local watchedWindows = setmetatable({}, { __mode = "k" })

function Review.Register(source)
    assert(not sources[source.id], "Duplicate overlap: " .. source.id)
    sources[source.id] = source
    order[#order + 1] = source
    for addon in pairs(source.addons) do
        local list = byAddon[addon] or {}
        byAddon[addon] = list
        list[#list + 1] = source
    end
end

local function Read(source)
    local ok, owner, enabled, eligible, scope, running, pause = pcall(source.read)
    if ok and owner and type(enabled) == "boolean" then
        return owner, enabled, eligible == true, scope, running, pause
    end
end

local function Profile()
    return I.Profiles and I.Profiles.GetSelection() or nil
end

local function AckKey(source, profile, scope)
    return source.id .. "/" .. tostring(profile or "") .. "/" .. tostring(scope or "")
end

local function PreviouslyReviewed(source, key)
    local db = AzerothWaypointCharDB
    return db and db.overlapAcknowledgments and db.overlapAcknowledgments[key]
        or source.legacy and source.legacy() or false
end

-- Only the addon that owns the preference can explain its absence. Some
-- sources also watch other addons (for example TomTom), or ship under two names.
local function UnavailableState(source)
    if source.forever and not NS.IsWoWForever() then return end
    local state
    for addon in pairs(source.addons) do
        if (not source.settingsAddon or source.settingsAddon == addon) and NS.IsAddonInstalled(addon) then
            if NS.IsAddonLoaded(addon) then return "unreadable" end
            if NS.IsAddonEnabledForCurrentCharacter(addon) then
                state = "unloaded"
            elseif not state then
                state = "disabled"
            end
        end
    end
    return state
end

local function Snapshot(source, profile)
    local owner, enabled, eligible, scope, running, pause = Read(source)
    local unavailable
    if not owner then
        unavailable = UnavailableState(source)
        if not unavailable then return end
    end
    local key = AckKey(source, profile, scope)
    local row = {
        source = source,
        owner = owner,
        enabled = enabled,
        eligible = eligible,
        scope = scope,
        running = running,
        pause = pause,
        profile = profile,
        key = key,
        active = enabled and eligible or false,
        unavailable = unavailable,
        reviewed = PreviouslyReviewed(source, key)
    }
    if source.overlay then row.overlay = NS.IsWorldOverlayEnabled() end
    return row
end

function Review.SameState(a, b)
    return a and b and a.key == b.key and a.owner == b.owner and a.enabled == b.enabled
        and a.eligible == b.eligible and a.running == b.running and a.overlay == b.overlay and a.reviewed == b.reviewed
        and a.unavailable == b.unavailable and a.pause == b.pause
end

-- Every option states what it changes. Overlay intent is shared across
-- marker rows and must agree even when the requested value is already set.
local function Choices(row)
    local source, list = row.source, {}
    if not row.owner then return list end
    local function Add(key, label, native, overlay, acknowledge)
        list[#list + 1] = { key = key, label = label, native = native, overlay = overlay, acknowledge = acknowledge }
    end
    if row.enabled then
        Add("native", source.action, false)
    elseif source.overlay and row.overlay then
        Add("native", source.restore .. " and keep AWP overlay", true, true, true)
        Add("switch", source.restore .. " and turn off AWP overlay", true, false)
    else
        Add("native", source.restore, true, nil, not source.overlay or row.eligible)
    end
    if source.overlay then
        Add("overlay", row.overlay and "Turn off AWP world overlay" or "Turn on AWP world overlay",
            nil, not row.overlay, not row.overlay and row.enabled)
    end
    if row.active then Add("keep", source.keep or "Keep current settings", nil, row.overlay, true) end
    return list
end

-- A native event identifies the settings it can change. Reuse the other
-- snapshots and build choices only for settings whose ownership or state moved.
function Review.Rows(previous, changed)
    local rows, profile, index = {}, Profile(), 1
    for _, source in ipairs(order) do
        local old = previous and previous[index]
        if old and old.source == source then index = index + 1 else old = nil end
        local row = old
        if not changed or changed[source.id] or old and old.profile ~= profile then
            row = Snapshot(source, profile)
            if Review.SameState(old, row) then
                row = old
            elseif row then
                row.choices = Choices(row)
            end
        end
        if row then rows[#rows + 1] = row end
    end
    return rows
end

function Review.Open(origin, changed)
    if InCombatLockdown() then
        NS.Msg("Open " .. Review.label .. " after combat."); return
    end
    local rows = Review.Rows(Review.OpenRows(), changed)
    for _, row in ipairs(rows) do if row.active then offered[row.key] = true end end
    Review.ShowWindow(rows, origin)
end

-- ============================================================
-- Applying selections
-- ============================================================

local function Prepare(rows)
    local decisions, overlay, overlayTitle = {}, nil, nil
    local profile = Profile()
    for _, row in ipairs(rows) do
        if row.choice then
            if not Review.SameState(row, Snapshot(row.source, profile)) then
                return nil, row.source.title .. " changed. Review the current settings."
            end
            local option
            for _, candidate in ipairs(row.choices) do
                if candidate.key == row.choice then
                    option = candidate; break
                end
            end
            if not option then return nil, "This option is no longer available." end
            if option.overlay ~= nil then
                if overlay ~= nil and overlay ~= option.overlay then
                    return nil,
                        overlayTitle ..
                        " and " ..
                        row.source.title .. " select different AWP overlay settings. Choose the same setting for both."
                end
                overlay, overlayTitle = option.overlay, row.source.title
            end
            decisions[#decisions + 1] = { row = row, option = option }
        end
    end
    return decisions
end

local function SetNative(row, enabled)
    local source = row.source
    local ok, result = pcall(source.set, row.owner, enabled)
    local owner, value, _, scope, running = Read(source)
    return ok and result ~= false and owner == row.owner and scope == row.scope and value == enabled, running
end

local function SetOverlay(enabled)
    NS.SetWorldOverlaySetting("worldOverlayEnabled", enabled)
    I.Interface.options.RefreshWorldOverlay()
    return NS.IsWorldOverlayEnabled() == enabled
end

local function Commit(decisions)
    local changed, failures, reload, overlay = 0, {}, {}, nil
    for _, decision in ipairs(decisions) do
        local row, option = decision.row, decision.option
        local ok = Review.SameState(row, Snapshot(row.source, Profile()))
        if ok and option.native ~= nil then
            local running
            ok, running = SetNative(row, option.native)
            if ok then
                if option.native == false and row.source.afterDisable then row.source.afterDisable() end
                if row.source.reload and running ~= option.native then reload[#reload + 1] = row.source.title end
            end
        end
        decision.applied = ok
        if ok then
            if option.overlay ~= nil then overlay = option.overlay end
        else
            failures[#failures + 1] = row.source.title
        end
    end
    -- A profile owns its world overlay. An observer of a native change may
    -- switch profiles, so verify ownership again before the one shared write.
    local overlayOK = true
    if overlay ~= nil then
        overlayOK = decisions[1].row.profile == Profile()
        if overlayOK and NS.IsWorldOverlayEnabled() ~= overlay then
            local ok, result = pcall(SetOverlay, overlay)
            overlayOK = ok and result
        end
        if not overlayOK then failures[#failures + 1] = "AWP world overlay" end
    end
    for _, decision in ipairs(decisions) do
        local row, option = decision.row, decision.option
        if decision.applied and (option.native ~= nil or option.overlay == nil or overlayOK) then
            changed = changed + 1
        end
        if decision.applied and (option.overlay == nil or overlayOK) then
            if option.acknowledge then
                local db = I.GetCharacterDB()
                db.overlapAcknowledgments = db.overlapAcknowledgments or {}
                db.overlapAcknowledgments[row.key] = true
            end
            row.choice = nil
        end
    end
    local problem = #failures > 0 and ("Could not apply every selection. Review " .. table.concat(failures, ", ") .. ".") or
        nil
    return changed > 0, problem, #reload > 0 and table.concat(reload, ", ") or nil
end

function Review.Apply(rows)
    if applying or InCombatLockdown() then return false, "Changes can be applied outside combat." end
    local decisions, problem = Prepare(rows)
    if not decisions then return false, problem end
    applying = true
    local ok, applied, message, reload = pcall(Commit, decisions)
    applying = false
    if not ok then return false, "Could not finish applying changes. Review the current settings." end
    return applied, message, reload
end

-- ============================================================
-- Startup and eligibility changes
-- ============================================================

local function Offer()
    scheduled = false
    if not next(dirty) then return end
    if InCombatLockdown() then
        waiting = true; return
    end
    if Review.IsOpen() then
        local changed = dirty
        dirty, waiting = {}, false
        Review.Open("refresh", changed)
        return
    end
    local blocked, blocker = I.StartupNotices.ShouldDefer("overlaps")
    if blocked then
        waiting = true
        if type(blocker) == "table" and blocker.HookScript and not watchedWindows[blocker] then
            watchedWindows[blocker] = true
            blocker:HookScript("OnHide", Review.Wake)
        end
        return
    end
    waiting = false
    local profile, show = Profile(), false
    for id in pairs(dirty) do
        dirty[id] = nil
        local source = sources[id]
        local owner, enabled, eligible, scope = Read(source)
        if owner and enabled and eligible then
            local key = AckKey(source, profile, scope)
            if not offered[key] and not PreviouslyReviewed(source, key) then show = true end
        end
    end
    if show then Review.Open("startup") end
end

local function Schedule()
    if started and not scheduled and not applying then
        scheduled = true; C_Timer.After(0, Offer)
    end
end

function Review.Invalidate(id)
    if not started then return end
    if id then
        if not sources[id] then return end
        dirty[id] = true
    else
        for _, source in ipairs(order) do dirty[source.id] = true end
    end
    Schedule()
end

function Review.Wake()
    if waiting or next(dirty) then Schedule() end
end

function Review.AddonLoaded(name)
    local list = byAddon[name]
    if not list then return end
    for _, source in ipairs(list) do
        if source.watch then source.watch() end
        Review.Invalidate(source.id)
    end
end

function Review.Start()
    if started then return end
    started = true
    for _, source in ipairs(order) do
        if source.watch then source.watch() end
    end
    Review.Invalidate()
end
