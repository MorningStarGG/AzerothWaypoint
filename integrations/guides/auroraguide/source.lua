-- ============================================================
-- AuroraGuide recommendations
-- ============================================================
--
-- The planner publishes a short ordered list even with its compass closed.
-- Use its first recommendation for actions and its underlying destination for
-- navigation. The remaining recommendations belong to the Viewer only.

local NS = _G.AzerothWaypointNS
if not NS.IsWoWForever() then return end

local R, P = NS.Internal.GuideSourceRuntime, NS.Internal.GuidePresentation
local Source = {}
NS.Internal.AuroraGuideSource = Source
local KEY = "auroraguide"
local descriptions, reasons, hoverTips = {}, {}, {}
function Source.InvalidateDescriptions()
    wipe(descriptions)
    wipe(reasons)
    wipe(hoverTips)
end

function Source.InFlight()
    return UnitOnTaxi and UnitOnTaxi("player") and true or false
end

-- Describe can inspect nearby candidates. Read it once per displayed step
-- in each native planning pass. Count and bag events reuse that description.
local function Description(r, a)
    local d = descriptions[a]
    if not d then
        d = r.Planner:Describe(a); descriptions[a] = d
    end
    return d
end

local function Reasons(r, a)
    local lines = reasons[a]
    if not lines then
        lines = R.Call(r.Planner, "Why", a)
        if type(lines) ~= "table" then lines = {} end
        reasons[a] = lines
    end
    return lines
end

function Source.Runtime() return rawget(_G, "AuroraGuide") end

function Source.Status(r)
    if not r then return "absent" end
    if not (r.Planner and r.Planner.KeyOf and r.Planner.Describe and r.API and r.API.Ready
            and r.API._Computed and r.DB and r.DB.Available and r.UI and r.UI.PreviewRows) then
        return "unavailable", "AuroraGuide's recommendation API is unavailable."
    end
    if not r.DB:Available() then return "unavailable", "Enable QuestieDB to load AuroraGuide's quest data." end
    if not r.API.Ready() then return "loading", "AuroraGuide is preparing its leveling plan." end
    if not (r.Planner.steps and r.Planner.steps[1]) then return "empty", "AuroraGuide has no current recommendation." end
    return "ready"
end

function Source.ValidPoint(p)
    return type(p) == "table" and type(p.map) == "number" and p.map > 0 and p.map < math.huge and p.map % 1 == 0
        and type(p.x) == "number" and p.x >= 0 and p.x <= 1
        and type(p.y) == "number" and p.y >= 0 and p.y <= 1
end

local function Point(a)
    local p = a.pt or a._rep or a._pt or (a.points and a.points[1])
    if Source.ValidPoint(p) then return p end
end

local function RecommendationID(r, a)
    local id = r.Planner.KeyOf(a)
    local goal = a.kind == "goal" and a.goal
    if goal then
        id = table.concat(
            { id, goal.kind or "", goal.item or "", goal.npc or "", goal.qid or "", goal.dungeon or "" }, ":")
        if goal.kind == "library" then
            id = id .. ":" .. (goal.bookQid or "") .. ":" .. (a.book and a.book.qid or "")
        end
    end
    if a.npc then id = id .. ":" .. a.npc end
    return id
end

function Source.ID(r, a)
    local key = RecommendationID(r, a)
    -- The same departure can lead to different quests on successive plans.
    if a.forStep then key = key .. ">" .. RecommendationID(r, a.forStep) end
    return key
end

function Source.PreviewCount(r)
    return r.db and not r.db.compact and math.min(8, r.UI.PreviewRows()) or 0
end

-- Stop reading the potentially large candidate queue once the compass would
-- have filled its last visible row. Never annotate AuroraGuide's candidates.
function Source.Visible(r)
    local out, seen = {}, {}
    local cap = Source.PreviewCount(r) + 1
    local function Append(list)
        for _, a in ipairs(list or {}) do
            if #out >= cap then break end
            local key = r.Planner.KeyOf(a)
            if not seen[key] then out[#out + 1], seen[key] = a, true end
        end
    end
    Append(r.Planner.steps)
    if #out < cap then Append(r.Planner.queue) end
    return out
end

local actions = {
    accept = "accept",
    turnin = "turnin",
    ["do"] = "complete",
    hidden = "collect",
    hiddenobj = "click",
    trainer = "train",
    grind = "kill",
    fp = "getfp",
    hearth = "bind",
    usehearth = "hearth",
    travel = "travel",
    fly = "travel",
    taxi = "travel",
    dungeon = "travel",
    corpse = "travel",
    rest = "rest",
    cleanup = "note",
    goal = "goal",
}

local function Contact(r, a)
    if a.npc then return R.PlainText(r.DB.NpcName(a.npc)), "npc" end
    local q = a.q or {}
    local entities = a.kind == "accept" and q.starters or a.kind == "turnin" and q.finishers
    if entities and #entities == 1 then
        local kind, id = unpack(entities[1])
        if kind == "npc" then return R.PlainText(r.DB.NpcName(id)), kind end
        if kind == "object" then return R.PlainText(a.who or r.DB.SourceName(entities[1])), kind end
    end
    local id = r.Planner.StepNpc and r.Planner.StepNpc(a)
    if id and (not entities or #entities <= 1) then return R.PlainText(r.DB.NpcName(id)), "npc" end
end

local function QuestID(a)
    if type(a.qid) == "number" and a.qid > 0 then return a.qid end
end

-- Resolve the hovered row against the live recommendation. The extra detail
-- is read only on hover and reused until AuroraGuide publishes a new plan.
function Source.GetRowHoverTips(row)
    local r = Source.Runtime()
    if Source.Status(r) ~= "ready" or row.ownerStepIndex == 1 and Source.InFlight() then return end
    local a = Source.Visible(r)[row.ownerStepIndex]
    if not a or Source.ID(r, a) ~= row.hoverStepKey then return end
    local cached = hoverTips[a]
    if cached then return cached end

    local tips = {}
    local function Add(text, purpose, right)
        text = R.PlainText(text)
        if text then tips[#tips + 1] = { text = text, kind = "tip", status = "passive", purpose = purpose, right = right } end
    end
    Add(a.soloText, a.solo and a.solo ~= "solo" and "warning" or "detail")
    local why = Reasons(r, a)
    if #why > 0 then
        for _, reason in ipairs(why) do Add(reason, "reason") end
    end
    if a.q then
        local level, xp = R.Scalar(a.q.lvl), R.Scalar(a.q.xp)
        local reward = type(xp) == "number" and xp > 0 and xp .. " XP" or nil
        if type(level) == "number" and level > 0 then
            Add("Quest level " .. level, "detail", reward)
        elseif reward then
            Add(reward, "detail")
        end
        if a.q.classQuest then Add("Class quest", "detail") end
        if a.q.hidden then Add("Hidden quest", "detail") end
    end
    if Source.ValidPoint(a.pt) then
        local pt = a.pt
        local zone = r.Nav and r.Nav.ZoneName and R.PlainText(r.Nav.ZoneName(pt.map))
        local coords = string.format("%.1f, %.1f", pt.x * 100, pt.y * 100)
        Add(zone or coords, "detail", zone and coords)
    end
    hoverTips[a] = tips
    return tips
end

local function Label(a, desc)
    local title = R.PlainText(desc.title) or R.PlainText(desc.verb) or "AuroraGuide"
    if a.kind == "accept" then return "Accept '" .. title .. "'" end
    if a.kind == "turnin" then return "Turn in '" .. title .. "'" end
    return title
end

local function ObjectiveDetail(a, d)
    local detail = d.detail or ""
    if a.texts and a.texts[1] then
        local prefix = table.concat(a.texts, " · ", 1, math.min(2, #a.texts))
        if detail:sub(1, #prefix) == prefix then detail = detail:sub(#prefix + 1) end
    end
    return detail
end

local function Destination(r, a, d)
    local pt = Point(a)
    if not pt or a.noPlace or a.kind == "taxi" or a.kind == "cleanup" then return end
    local qid, action = QuestID(a), actions[a.kind]
    local semantic = a.kind == "corpse" and "corpse" or qid and "quest" or "guide"
    local name, kind = Contact(r, a)
    local title, subtext = Label(a, d)
    if (a.kind == "accept" or a.kind == "turnin") and name then
        subtext = kind == "npc" and ("Talk to " .. name) or ("Click " .. name)
    elseif a.kind == "do" then
        title = R.PlainText(a.texts and a.texts[1]) or title
        -- Progress is live in the Viewer. A new kill count alone must not
        -- republish the same route to the travel planner.
        if a.texts and a.texts[1] then
            title = title:gsub("%s*%(%d+%s*/%s*%d+%)%s*$", ""):gsub("%s*:?%s*%d+%s*/%s*%d+%s*$", "")
            title = R.PlainText(title) or Label(a, d)
        end
        subtext = R.PlainText(ObjectiveDetail(a, d)) or ("for '" .. Label(a, d) .. "'")
    else
        subtext = R.PlainText(d.detail)
    end
    local target = {
        mapID = pt.map,
        x = pt.x,
        y = pt.y,
        title = title,
        rawTitle = title,
        subtext = subtext,
        guideProvider = KEY,
        guideStepIdentity = Source.ID(r, a),
        kind = "guide_goal",
        source = "auroraguide.step",
        semanticKind = semantic,
        iconHintKind = semantic,
        semanticQuestID = qid,
        iconHintQuestID = qid,
    }
    P.SetDestinationContext(target, name, kind, action, qid, title, d.title)
    if a.kind == "trainer" then target.destinationServiceIcon = P.ClassTrainerIcon() end
    return target
end

local function Rows(r, a, d, index, owner, contact)
    local qid = QuestID(a)
    local entry = qid and r.Player.log[qid]
    local rows, seen = {}, {}
    local function Add(text, kind, action, done)
        text = R.PlainText(text)
        if not text or seen[text] then return end
        seen[text] = true
        local row = {
            text = text,
            kind = kind,
            action = action,
            questID = qid,
            fullHeight = true,
            status = done and "complete" or kind == "goal" and "incomplete" or "passive",
            ownerStepIndex = index,
            hideActions = true
        }
        rows[#rows + 1] = row
        return row
    end
    local main
    local objectives = a.kind == "do" and entry and entry.objectives
    for _, o in ipairs(objectives or {}) do
        local row = Add(P.WithProgress(o.text, o.have, o.need), "goal", actions[a.kind], o.done)
        main = main or row
        if row and #objectives == 1 then row.objectiveKey, row.hideActions = owner .. ":objective:1", index ~= 1 end
    end
    if not main then
        main = Add(Label(a, d), "goal", actions[a.kind])
        if main then main.objectiveKey, main.hideActions = owner .. ":contact", index ~= 1 end
    end
    if main then
        local tips = {}
        local detail = objectives and #objectives > 0 and ObjectiveDetail(a, d) or d.detail or ""
        -- The contact is already the heading. Preserve any XP and further
        -- instructions that Aurora appends to its localized contact line.
        if contact and a.who == contact and r.L then
            local prefix = r.L("bei ") .. contact
            if detail:sub(1, #prefix) == prefix then
                local tail = detail:sub(#prefix + 1)
                if tail == "" or tail:match("^[\r\n]") or tail:match("^%s*·") then
                    detail = tail:gsub("^%s*·%s*", "")
                end
            end
        end
        for line in detail:gmatch("[^\r\n]+") do Add(line, "detail", "note") end
        local function Tip(note, purpose)
            local text = R.PlainText(note)
            if text and not seen[text] then
                tips[#tips + 1] = { text = text, kind = "tip", status = "passive", purpose = purpose, fullHeight = true }
                seen[text] = true
            end
        end
        if d.side then
            Tip(d.side)
        elseif index == 1 and r.db.showWhy ~= false and not r.db.compact
            and a.kind ~= "travel" and a.kind ~= "taxi" and r.Planner.Why then
            for _, reason in ipairs(Reasons(r, a)) do Tip(reason, "reason") end
        end
        if a.solo ~= "solo" then Tip(a.soloText, "warning") end
        main.tips = tips
        main.reasonLabel = "Why now?"
        if a.kind ~= "taxi" then main.hoverStepKey = owner end
    end
    local result = P.GroupTipRows(rows)
    for _, row in ipairs(result) do
        row.ownerStepIndex, row.questID = index, qid
        if not row.objectiveKey then row.hideActions = true end
    end
    return result
end

-- Aurora stores the log index as 'index'. Recheck the quest before using it
-- because Blizzard can reorder the log between the native refresh and click.
local function QuestItem(r, a, entry)
    if a.kind ~= "do" or not entry or entry.complete then return end
    local index = entry.index
    local special = rawget(_G, "GetQuestLogSpecialItemInfo") or C_QuestLog and C_QuestLog.GetQuestLogSpecialItemInfo
    if index and special then
        local legacyTitle = rawget(_G, "GetQuestLogTitle")
        local id
        if C_QuestLog and C_QuestLog.GetInfo then
            local info = C_QuestLog.GetInfo(index)
            id = info and info.questID
        elseif legacyTitle then
            id = select(8, legacyTitle(index))
        end
        if id == a.qid then
            local link = special(index)
            local item = type(link) == "string" and tonumber(link:match("item:(%d+)"))
            local count = C_Item and C_Item.GetItemCount or rawget(_G, "GetItemCount")
            if item and count and count(item) > 0 then return item end
        end
    end
    if r.QuestItem and r.QuestItem.ItemFor then return r.QuestItem.ItemFor(a) end
end

function Source.Read()
    local r = Source.Runtime()
    local state, message = Source.Status(r)
    if state ~= "ready" then return { state = state, message = message } end
    local first = r.Planner.steps[1]
    local owner = Source.ID(r, first)
    local segment = r.Planner.routeSeg
    local title = segment and r.Route.SegName(segment) or "AuroraGuide"
    if segment and segment.from and segment.to then title = title .. " · " .. r.Route.RangeText(segment) end
    local progress = r.Planner.progress
    local total = progress and progress.total or 0
    local done = progress and progress.done or 0
    local pinned = r.Planner.pin
    local s = {
        state = state,
        id = KEY,
        current = 1,
        title = title,
        total = total,
        displayTotal = total,
        displayCurrent = done,
        fraction = total > 0 and done / total or nil,
        taskKey = owner,
        steps = {},
        actions = {},
        pinned = pinned,
        decorationSig = tostring(pinned or "")
    }
    local dest = first.forStep or first
    s.inFlight = Source.InFlight()
    for index, recommendation in ipairs(Source.Visible(r)) do
        local a = recommendation
        local d
        if s.inFlight and index == 1 then
            -- The native compass describes the current ride separately from
            -- the recommendation that resumes when the player lands.
            a = { kind = "taxi", qid = r.UI.taxiDest or "?", nextStep = first }
            d = r.Planner:Describe(a)
        else
            d = Description(r, a)
        end
        local key = Source.ID(r, a)
        local heading = R.PlainText(d.title) or R.PlainText(d.verb) or title
        local name, kind
        if a.kind == "accept" or a.kind == "turnin" then name, kind = Contact(r, a) end
        local rows = Rows(r, a, d, index, key, name)
        if name then
            heading = (kind == "npc" and "Talk to " or "Click ") .. name
        elseif rows[1] and rows[1].text == heading then
            heading = R.PlainText(d.verb) or title
        end
        s.steps[index] = {
            taskKey = key,
            title = heading,
            ownerStepIndex = index,
            questID = QuestID(a),
            preview = index > 1,
            rows = rows
        }
        if a == dest then s.target = Destination(r, a, d) end
    end
    if not s.target and (first.forStep or s.inFlight) then s.target = Destination(r, dest, Description(r, dest)) end
    if s.inFlight then
        s.controlsSig = owner .. ":taxi"
        return s
    end
    local qid = QuestID(first)
    local entry = qid and r.Player.log[qid]
    local item = QuestItem(r, first, entry)
    local name, kind = Contact(r, first)
    if kind ~= "npc" then name = nil end
    if not name and first.targetNpc and r.DB.NpcName then name = R.PlainText(r.DB.NpcName(first.targetNpc)) end
    if name == "?" then name = nil end
    local objectiveOwner
    if first.kind == "do" and entry and entry.objectives and #entry.objectives == 1 then
        objectiveOwner = owner .. ":objective:1"
    end
    if item then
        s.actions[#s.actions + 1] = { kind = "item", category = "items", payload = item, owner = objectiveOwner }
    end
    if name then
        local hostile = first.kind == "do" or first.kind == "goal" and first.goal and first.goal.kind == "farm"
        s.actions[#s.actions + 1] = {
            kind = "target",
            category = hostile and "hostile" or "friendly",
            payload = name,
            owner = first.kind ~= "do" and owner .. ":contact" or objectiveOwner
        }
    end
    s.controlsSig = table.concat({ owner, item or "", name or "", objectiveOwner or "" }, "\031")
    return s
end
