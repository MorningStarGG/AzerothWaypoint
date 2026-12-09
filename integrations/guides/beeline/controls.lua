-- ============================================================
-- Beeline step, side-trip and explanation controls
-- ============================================================
--
-- The active destination, the displayed card, and the row being browsed
-- can all be different. Capture the route and clicked record before opening
-- a menu. Look previews a record. Only DoThis asks Beeline to follow it.

local NS = _G.AzerothWaypointNS
local API = NS.Internal.BeelineProvider
local R = NS.Internal.GuideSourceRuntime

local function AddTip(tips, text, purpose)
    text = R.PlainText(text)
    if not text then return end
    for _, tip in ipairs(tips) do if tip.text == text then return end end
    tips[#tips + 1] = { text = text, kind = "tip", status = "passive", purpose = purpose }
end

local function StepTips(r, i)
    local tips = {}
    if r.Pins and r.Pins.NotYetText then AddTip(tips, r.Pins.NotYetText(i), "availability") end
    if r.Explain and r.Explain.CardLine then AddTip(tips, r.Explain.CardLine(i), "reason") end
    return tips
end

function API.GetRowHoverTips(row)
    local r, s = API.GetRuntime(), API.GetSnapshot()
    local i = row.ownerStepIndex
    if not row.hoverStepKey or not r or not row.sourceStep or row.sourceRoute ~= s.sourceRoute or not API.IsCurrentCard(r, s)
        or s.sourceList[i] ~= row.sourceStep then
        return
    end
    -- Eligibility can change without changing the text or replacing the row.
    return StepTips(r, i)
end

local function Details(title, lines)
    local text = {}
    for _, line in ipairs(lines or {}) do
        local value = R.PlainText(line[1] or line.text)
        if value then text[#text + 1] = value end
    end
    if #text == 0 then return false, "Beeline has no further details for this step." end
    local name = "AWP_BEELINE_DETAILS"
    StaticPopupDialogs[name] = StaticPopupDialogs[name] or {
        text = "%s", button1 = CLOSE, timeout = 0, whileDead = true, hideOnEscape = true,
    }
    return NS.Internal.Dialogs.Show(name, title .. "\n\n" .. table.concat(text, "\n")) ~= nil
end

local function StepDetails(r, s, i, step)
    local explain = r.Explain
    -- Explain.Lines reads the zone-switch notice on the card before looking
    -- at its argument. That notice belongs to a separate guide-level action.
    if i == s.active and i == s.current and not (r.Card.ReadyShown and r.Card.ReadyShown())
        and explain and explain.Lines then
        return Details("Why this step?", explain.Lines(i))
    end
    local tips = StepTips(r, i)
    if explain and explain.GroundLong then
        local why, fact = explain.GroundLong(i)
        AddTip(tips, why)
        AddTip(tips, fact)
    end
    local title, detail = r.Card.Describe(step)
    AddTip(tips, API.GetStepNote(r, step))
    AddTip(tips, detail)
    return Details(R.PlainText(title) or "Step details", tips)
end

local function ReadyNearby(r)
    if r.Engine.view or not r.Engine.ReadyNearby or not LibStub then return end
    local hbd = LibStub("HereBeDragons-2.0", true)
    if hbd then return r.Engine.ReadyNearby(hbd:GetPlayerWorldPosition()) end
end

local function ShowMap(r, s, i)
    local map, pin = r.MapSpot(i)
    local point = pin and s.sourceList[pin]
    return NS.Internal.GuideMapPreview.Show(map, point and point.x, point and point.y)
end

function API.AddStepMenu(root, s, row, anchor, scope)
    local r = API.GetRuntime()
    if not r or not s.sourceRoute then return end
    local i = row and row.ownerStepIndex or s.current
    local step = row and row.sourceStep or s.sourceList and s.sourceList[i]
    if row and row.sourceStep and (row.sourceRoute ~= s.sourceRoute or not API.IsCurrentCard(r, s)
            or s.sourceList[i] ~= step) then
        return
    end
    local route = s.sourceRoute
    local function Add(label, run, detail)
        local entry = NS.Internal.GuideTrackerViewer.Actions.CreateBoundMenuButton(root, label, anchor, function()
            if InCombatLockdown() or r.Engine.Busy and r.Engine.Busy() then return end
            if API.GetRuntime() ~= r or rawget(_G, "BeelineData") ~= route
                or not API.IsCurrent(s.id, s.current, s.epoch)
                or s.sourceList and (not API.IsCurrentCard(r, s) or s.sourceList[i] ~= step) then
                if NS.Msg then NS.Msg("Beeline's step changed. Open its menu again.") end
                return
            end
            local ok, reason = run()
            if ok == false and NS.Msg then NS.Msg(reason or "This Beeline action is no longer available.") end
        end)
        entry:SetEnabled(not InCombatLockdown())
        if detail and entry.SetTooltip then entry:SetTooltip(function(tip) tip:AddLine(detail) end) end
    end

    if row and row.offer then
        local function Offer(dismiss)
            local live, map = API.ReadOffer(r, route, true)
            if not live or live.route ~= row.offer.route or live.near ~= row.offer.near or map ~= row.offerMap then
                return false, "Beeline's side-trip offer changed."
            end
            if dismiss then
                r.Card.HideSpecial(live)
            else
                r.EnterDungeonRoute(live.route.id)
                if rawget(_G, "BeelineData") ~= live.route then return false end
                API.Activate("BeelineSideTrip")
            end
        end
        if scope == "primary" then
            if r.EnterDungeonRoute then Add("Do It Now", function() return Offer(false) end) end
        elseif r.Card.HideSpecial then
            Add("Dismiss This Offer", function() return Offer(true) end)
        end
        return
    end
    if step and (scope == "primary" or not row) then
        if r.Engine.Look and i ~= s.current and i ~= s.active then
            Add("Preview This Step", function() r.Engine.Look(i, "LeftButton", true) end)
        end
        if s.current ~= s.active and s.active and r.Engine.Look then
            Add("Return to Active Step", function() r.Engine.Look(s.active, "LeftButton", true) end)
        end
        if i ~= s.active and r.Engine.DoThis then
            Add("Do This Step", function()
                if not r.Engine.DoThis(i) then return false end
                API.Activate("BeelineDoThisStep")
            end)
        end
    end
    if step and (scope ~= "primary" or i == s.active) and r.MapSpot and r.MapSpot(i) then
        Add("Show on Map", function() return ShowMap(r, s, i) end)
    elseif step and scope == "primary" and i == s.current and i == s.active and r.Explain then
        Add("Why This Step?", function() return StepDetails(r, s, i, step) end)
    end
    if scope == "primary" then return end
    if step then
        if r.Explain then Add("Why This Step?", function() return StepDetails(r, s, i, step) end) end
        if r.Engine.MarkDone then Add("Mark This Step Complete", function() r.Engine.MarkDone(i) end) end
        if r.Engine.Skip then
            Add("Skip This Step", function() r.Engine.Skip(i) end,
                "Skipping a quest you haven't picked up can also skip its later objectives and hand-in. Undo Beeline Action restores the skip.")
        end
    end
    if not row then
        local nearby = ReadyNearby(r)
        if nearby and r.Engine.FocusOn then
            local record = route.steps[nearby.i]
            Add("Hand In Nearby: " .. (nearby.name or "Quest"), function()
                local now = ReadyNearby(r)
                if not now or now.q ~= nearby.q or route.steps[now.i] ~= record then return false end
                r.Engine.FocusOn(now.i, "you chose it: ready to hand in nearby")
                API.Activate("BeelineReadyHandIn")
            end)
        end
        local ready = r.Ready and not r.Engine.view and r.Ready.Switched and r.Ready.Switched()
        if ready and r.Ready.Why then
            Add("Why Travel to " .. ready.zone .. "?", function()
                local now = r.Ready.Switched()
                if not now or now.zone ~= ready.zone then return false end
                local why, fact = r.Ready.Why(now)
                return Details(ready.zone, { { why }, { fact } })
            end)
        end
        local card = rawget(_G, "BeelineCard")
        local cur = card and card.cur
        local dungeon = cur and cur.dungeon
        if dungeon and r.Card.DungeonLines and r.Dungeon and r.Dungeon.Inside then
            Add("Dungeon Details", function()
                local _, id = r.Dungeon.Inside()
                if id ~= dungeon.id or card.cur ~= cur or cur.dungeon ~= dungeon then return false end
                return Details(dungeon.name, r.Card.DungeonLines())
            end)
        elseif cur and cur.six == "pick" and cur.pick and r.Endgame then
            local pick = cur.pick
            Add("Why " .. pick.headline .. "?", function()
                if card.cur ~= cur or cur.six ~= "pick" or cur.pick ~= pick then return false end
                return Details(pick.headline, r.Endgame.Explain(pick))
            end)
        end
        if (route.dungeon or route.special) and r.LeaveDungeonRoute then
            Add("Back to Plan", function() r.LeaveDungeonRoute() end)
        end
        if step then Add("Recheck Progress", function() return API.RunAction("reload", s.id, s.current, nil, s.epoch) end) end
    end
    if step then
        Add("Undo Beeline Action", function() return API.RunAction("undo", s.id, s.current, nil, s.epoch) end)
    end
end
