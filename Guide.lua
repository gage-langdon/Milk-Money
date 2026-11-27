-- Items a RestedXP guide still needs are held back: not counted, not sorted to vendor or auction, not sold.
--
-- Read from the running RestedXP addon: its loaded guide (only the steps for this character), the current step,
-- and the steps that name items (collect, use, equip, deposit in the bank). This is not an interface RestedXP
-- promises, so everything is checked, and a change there only means nothing is held. Nothing of its is copied
-- or saved. Only the loaded guide is seen: what the next one needs is held once it loads.

local _, ns = ...

local WATCH = 5             -- seconds between looks at whether the guide moved on

local function addon()
    local lib = LibStub and LibStub("AceAddon-3.0", true)
    local found = lib and lib.GetAddon and lib:GetAddon("RXPGuides", true)
    return type(found) == "table" and found or nil
end

-- The loaded guide and the current step's number, or nil.
local function guideNow()
    local rxp = addon()
    local guide = rxp and rxp.currentGuide
    if type(guide) ~= "table" or type(guide.steps) ~= "table" then
        return nil
    end
    return guide, type(RXPCData) == "table" and tonumber(RXPCData.currentStep) or 1
end

local function quest(api, id)
    local f = C_QuestLog and C_QuestLog[api]
    return f and f(id) and true or false
end

-- The items one element names: { { id, qty } }.
local function named(element)
    local tag, out = element.tag, {}
    if tag == "collect" then
        out[1] = { tonumber(element.id), tonumber(element.qty) or 1 }
    elseif tag == "equip" then
        out[1] = { tonumber(element.id), 1 }
    elseif tag == "use" and type(element.activeItems) == "table" then
        for id in pairs(element.activeItems) do
            out[#out + 1] = { tonumber(id), 1 }
        end
    elseif tag == "bankdeposit" and type(element.items) == "table" then
        for _, id in pairs(element.items) do
            out[#out + 1] = { tonumber(id), math.huge }  -- all of it goes to the bank
        end
    end
    return out
end

local function needs()
    local guide, current = guideNow()
    if not guide then
        return {}
    end
    -- quests still to be handed in from here on
    local ahead = {}
    for i, step in ipairs(guide.steps) do
        if i >= current or step.active then
            for _, e in ipairs(step.elements or {}) do
                if e.tag == "turnin" and tonumber(e.questId) then
                    ahead[tonumber(e.questId)] = true
                end
            end
        end
    end
    local byItem = {}
    for i, step in ipairs(guide.steps) do
        local coming = i >= current or step.active
        for _, e in ipairs(step.elements or {}) do
            local questID = tonumber(e.questId)
            questID = questID and questID > 0 and questID or nil
            local wanted
            if questID and quest("IsQuestFlaggedCompleted", questID) and not e.ignoreTurnIn then
                wanted = false
            elseif coming then
                wanted = true
            else
                -- a step gone by: what it had you gather is needed until its quest is handed in
                wanted = e.tag == "collect" and questID ~= nil and (ahead[questID] or quest("IsOnQuest", questID))
            end
            for _, item in ipairs(wanted and named(e) or {}) do
                local id, qty = item[1], item[2]
                if id then
                    local need = byItem[id] or { quests = {}, other = 0 }
                    byItem[id] = need
                    -- one quest's steps name the same pile again and again; different quests each need their own
                    if e.tag == "collect" and questID then
                        need.quests[questID] = math.max(need.quests[questID] or 0, qty)
                    else
                        need.other = math.max(need.other, qty)
                    end
                    local at = math.max(i, current)
                    need.step = math.min(need.step or at, at)
                end
            end
        end
    end
    for _, need in pairs(byItem) do
        local sum = 0
        for _, qty in pairs(need.quests) do
            sum = sum + qty
        end
        need.qty = math.max(sum, need.other)
    end
    return byItem
end

-- What the guide still needs: itemID -> { qty, step }. Empty without RestedXP, or with this switched off.
function ns.GuideNeeds()
    if not ns.db.guideHold then
        return {}
    end
    local ok, result = pcall(needs)
    if not ok then
        return {}
    end
    for id in pairs(ns.char and ns.char.guideSell or {}) do
        result[id] = nil  -- the player chose to sell it all the same
    end
    return result
end

-- The bag slots held for the guide: bag * 100 + slot -> the step that needs it. Whole stacks, as few as cover
-- the amount: one big enough on its own (the smallest such), else the biggest first.
function ns.GuideSlots()
    local wanted = ns.GuideNeeds()
    local held = {}
    if not next(wanted) then
        return held
    end
    local stacks = {}
    for bag = 0, ns.LastBag() do
        for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            if info and wanted[info.itemID] then
                stacks[info.itemID] = stacks[info.itemID] or {}
                table.insert(stacks[info.itemID], { key = bag * 100 + slot, count = info.stackCount or 1 })
            end
        end
    end
    for id, list in pairs(stacks) do
        local left = wanted[id].qty
        table.sort(list, function(a, b)
            if a.count ~= b.count then
                return a.count > b.count
            end
            return a.key < b.key
        end)
        while left > 0 and #list > 0 do
            local pick = 1
            for i, stack in ipairs(list) do
                if stack.count >= left then
                    pick = i  -- sorted from big to small: the last that covers it is the smallest
                end
            end
            local stack = table.remove(list, pick)
            held[stack.key] = wanted[id].step
            left = left - stack.count
        end
    end
    return held
end

-- Sell an item the guide wants after all, or (sell = false) hold it again.
function ns.GuideSell(itemID, sell)
    ns.char.guideSell = ns.char.guideSell or {}
    ns.char.guideSell[itemID] = sell or nil
end

-- The guide moving on changes what is held without any bag changing: look now and then.
function ns.StartGuide()
    local seenGuide, seenStep
    if C_Timer.NewTicker then
        C_Timer.NewTicker(WATCH, function()
            local ok, guide, step = pcall(guideNow)
            if ok and (guide ~= seenGuide or step ~= seenStep) then
                seenGuide, seenStep = guide, step
                ns.QueueRefresh(0.5)
            end
        end)
    end
end
