-- Reads the bags and adds them up.

local _, ns = ...

local MAX_TRIES = 3                 -- give up on items the server never describes
local BIND_PICKUP, BIND_QUEST = 1, 4
local BIND_ACCOUNT = 7              -- 7 and up are the account and warband kinds

ns.waiting = {}                     -- itemID -> true while its data is loading
local tries = {}

local function getItemInfo(link)
    local get = C_Item and C_Item.GetItemInfo or GetItemInfo
    return get(link)
end

-- Remembers an item seen only as a link, if the client knows it.
function ns.NoteLink(link, itemID)
    local name, _, quality, _, _, _, _, _, _, _, sellPrice, classID, subclassID = getItemInfo(link)
    if name then
        ns.NoteItem(name, itemID, sellPrice or 0, ns.CategoryOf(classID, subclassID, quality))
    end
end

local function requestItem(itemID)
    tries[itemID] = (tries[itemID] or 0) + 1
    if tries[itemID] > MAX_TRIES then
        return false
    end
    ns.waiting[itemID] = true
    if C_Item and C_Item.RequestLoadItemDataByID then
        C_Item.RequestLoadItemDataByID(itemID)
    end
    return true
end

local function damaged(bag, slot)
    local get = C_Container.GetContainerItemDurability
    if not get then
        return false
    end
    local current, maximum = get(bag, slot)
    return current ~= nil and maximum ~= nil and current < maximum
end

function ns.LastBag()
    return NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4
end

ns.parts = {
    { key = "gold", label = "Gold" },
    { key = "vendor", label = "To vendor" },
    { key = "auction", label = "To auction" },
    { key = "pending", label = "Auction pending" },
    { key = "mail", label = "In mail" },
}

-- An item as plain data from its link. Returns nil and true when its data has not arrived yet.
function ns.ItemFromLink(link, itemID, count)
    if not link:find("item:", 1, true) then
        return nil  -- caged battle pets and the like
    end
    local name, _, quality, _, _, _, _, _, _, _, sellPrice, classID, subclassID, bindType = getItemInfo(link)
    if not name then
        return nil, requestItem(itemID)
    end
    tries[itemID] = nil
    quality = quality or 1
    local category = ns.CategoryOf(classID, subclassID, quality)
    ns.NoteItem(name, itemID, sellPrice or 0, category)
    return {
        itemID = itemID, link = link, name = name, quality = quality, count = count, vendor = sellPrice or 0, category = category,
        forced = ns.db.sorted[itemID],
        noAuction = bindType == BIND_PICKUP or bindType == BIND_QUEST or (bindType or 0) >= BIND_ACCOUNT,
    }
end

-- Kept items ---------------------------------------------------------------------------------------

-- Items that only give mana: potions, water, runes and mana oils. A class without mana has no use for them.
local MANA_ONLY = {}
for _, id in ipairs({
    2455, 3385, 3827, 6149, 13443, 13444, 17351, 17352, 18841,                        -- potions and draughts
    159, 1179, 1205, 1645, 1708, 4791, 8766, 9451, 10841, 17404, 18300, 19299, 19300, -- water and drinks
    2136, 2288, 3772, 5350, 8077, 8078, 8079,                                         -- conjured water
    12662, 20520,                                                                     -- demonic and dark runes
    20745, 20747, 20748,                                                              -- mana oils
}) do
    MANA_ONLY[id] = true
end
local NO_MANA = { WARRIOR = true, ROGUE = true }

-- Has this character no use for an item? Only mana items on a class without mana.
function ns.NoUseFor(itemID)
    if not MANA_ONLY[itemID] then
        return false
    end
    local _, class = nil, nil
    if UnitClass then
        _, class = UnitClass("player")
    end
    return NO_MANA[class] == true
end

-- Keeping is for the whole account, except that what a character has no use for is not kept on it: another
-- character keeping its water does not hold it back here. Keeping it here is then this character's own choice.
local function keptHere(itemID)
    if ns.NoUseFor(itemID) then
        ns.char.keptAnyway = ns.char.keptAnyway or {}
        return ns.char.keptAnyway
    end
    return ns.db.ignored
end

function ns.IsKept(itemID)
    return keptHere(itemID)[itemID] ~= nil
end

function ns.SetKept(itemID, name)
    keptHere(itemID)[itemID] = name
    if name then
        ns.db.keptCount = ns.db.keptCount + 1
        ns.db.keptAt[itemID] = ns.db.keptCount
    end
end

-- Is this kind of item switched on?
function ns.Counts(item)
    local s = ns.db
    return item.category ~= "quest" and s.qualities[math.min(item.quality, 5)] and not ns.IsKept(item.itemID)
end

-- Per item: how many are counted and what they add, and how many are left out (kept, or held for a guide) and what
-- they would add. History needs both, so that leaving an item out is not taken for a loss.
local function note(worth, item, side, value, where)
    local entry = worth[item.itemID]
    if not entry then
        entry = { name = item.name, counted = { n = 0, vendor = 0, auction = 0, floor = 0 },
            left = { n = 0, vendor = 0, auction = 0, floor = 0 } }
        worth[item.itemID] = entry
    end
    local part = entry[side]
    part.n = part.n + item.count
    part.floor = part.floor + item.vendor * item.count
    if where then
        part[where] = part[where] + value
    end
end

-- One bag slot as plain data. Returns nil when there is nothing to value, and true as a second result
-- when that is only because the item's data has not arrived yet.
function ns.ReadSlot(bag, slot)
    local info = C_Container.GetContainerItemInfo(bag, slot)
    if not info or not info.itemID or not info.hyperlink then
        return nil
    end
    local item, pending = ns.ItemFromLink(info.hyperlink, info.itemID, info.stackCount or 1)
    if not item then
        return nil, pending, info.itemID
    end
    item.quality = info.quality or item.quality
    if info.hasNoValue then
        item.vendor = 0
    end
    item.soulbound = info.isBound or nil  -- said apart: one that binds when equipped gives no other sign of it
    item.noAuction = item.noAuction or info.isBound or damaged(bag, slot)
    return item
end

function ns.ScanBags()
    local s = ns.db
    -- asked and priced: how many different items were looked up at the price addon, and how many it knew
    -- kept: the stacks the player keeps, with what they would be worth, for the To sell page
    local result = { total = 0, auction = 0, vendor = 0, floor = 0, items = {}, kept = {}, pending = 0, pendingIDs = {},
        asked = 0, priced = 0, worth = {} }
    local keptRows = {}
    local guide = ns.GuideSlots()  -- the stacks a RestedXP guide still needs
    local prices, merged = {}, {}
    for bag = 0, ns.LastBag() do
        for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
            local item, pending, pendingID = ns.ReadSlot(bag, slot)
            if pending then
                result.pending = result.pending + 1
                result.pendingIDs[pendingID] = true
            elseif item and ns.Counts(item) and not guide[bag * 100 + slot] then
                if s.mode ~= "vendor" and not item.noAuction then
                    if prices[item.link] == nil then
                        local price = ns.AuctionPrice(item.link, item.itemID)
                        prices[item.link] = price or false
                        result.asked = result.asked + 1
                        result.priced = result.priced + (price and 1 or 0)
                    end
                    item.auction = prices[item.link] or nil
                end
                local value, where = ns.StackValue(item, s)
                result.floor = result.floor + item.vendor * item.count
                note(result.worth, item, "counted", value, where)
                if where then
                    result.total = result.total + value
                    result[where] = result[where] + value
                    local key = item.link .. where
                    local row = merged[key]
                    if not row then
                        row = { link = item.link, itemID = item.itemID, name = item.name, count = 0, value = 0, where = where, category = item.category }
                        merged[key] = row
                        result.items[#result.items + 1] = row
                    end
                    row.count = row.count + item.count
                    row.value = row.value + value
                end
            elseif item and (ns.IsKept(item.itemID) or guide[bag * 100 + slot] and ns.Counts(item)) and item.category ~= "quest" then
                -- kept by the player, or held for the guide: listed, not counted
                local step = not ns.IsKept(item.itemID) and guide[bag * 100 + slot] or nil
                if s.mode ~= "vendor" and not item.noAuction then
                    if prices[item.link] == nil then
                        prices[item.link] = ns.AuctionPrice(item.link, item.itemID) or false
                    end
                    item.auction = prices[item.link] or nil
                end
                local value, where = ns.StackValue(item, s)
                note(result.worth, item, "left", value, where)
                local key = item.link .. (step and "guide" or "kept")
                local row = keptRows[key]
                if not row then
                    row = { link = item.link, itemID = item.itemID, name = item.name, count = 0, value = 0,
                        where = step and "guide" or "kept", step = step, category = item.category }
                    keptRows[key] = row
                    result.kept[#result.kept + 1] = row
                end
                row.count = row.count + item.count
                row.value = row.value + value
            end
        end
    end
    table.sort(result.items, function(a, b)
        if a.value ~= b.value then
            return a.value > b.value
        end
        return a.name < b.name
    end)
    return result
end


-- What this character should do (vendor, auction) and what the ticked characters hold together (gold,
-- auctions, mail), then the total of all of them. Set to add up, the to-dos are everyone's too.
local OWN = { vendor = true, auction = true }

local function sumLines(s, own, combined, count)
    local lines, shown = {}, 0
    for _, part in ipairs(ns.parts) do
        if s.parts[part.key] then
            local here = OWN[part.key] and not ns.char.panelAll
            local amounts = (here or not combined) and own or combined
            lines[#lines + 1] = { label = part.label, value = amounts[part.key], sign = #lines > 0 and "+" or " " }
            shown = shown + amounts[part.key]
        end
    end
    -- a line above the first account-wide amount after the to-dos
    if combined then
        local afterTodo
        for _, line in ipairs(lines) do
            if line.label == "To vendor" or line.label == "To auction" then
                afterTodo = true
            elseif afterTodo and line.label ~= "Gold" then
                line.rule = true
                break
            end
        end
    end
    local total = ns.Sum(own)
    if combined then
        -- everything the ticked characters have, also what is in the other characters' bags
        total = 0
        for _, part in ipairs(ns.parts) do
            if s.parts[part.key] then
                total = total + combined[part.key]
            end
        end
    else
        total = shown
    end
    -- count: how many characters it adds up; the panel says so in its heading
    lines[#lines + 1] = { label = "Total", value = total, total = true, sign = "=", count = combined and count or nil }
    return lines
end

-- The gain or loss of today, of this session and of this dungeon. status: good, critical, or even (white).
local function budgetLines(s)
    local lines = {}
    local group = ns.CharData().group
    -- both are changes in net worth, so loot counts when it lands in the bags, not only once it is sold
    if s.panelToday then
        local net = ns.NetChange("today", true, group)
        lines[#lines + 1] = { label = "Today", value = net, signed = true, budget = true, rule = true,
            status = net > 0 and "good" or net < 0 and "critical" or "even" }
    end
    if s.panelSession then
        local net = ns.NetChange("session", true, group)
        lines[#lines + 1] = { label = "This session", value = net, signed = true, budget = true, rule = #lines == 0,
            status = net > 0 and "good" or net < 0 and "critical" or "even" }
    end
    local run = s.panelDungeon and ns.Dungeon()
    if run then
        local net = ns.NetChange("dungeon", true, group)
        lines[#lines + 1] = { label = run.left and "Last dungeon" or "This dungeon", value = net, signed = true, budget = true, rule = #lines == 0,
            status = net > 0 and "good" or net < 0 and "critical" or "even" }
    end
    local loot = s.panelLastLoot and ns.LastLoot()
    if loot then
        lines[#lines + 1] = { label = "Last loot", value = loot.total, signed = true, budget = true, rule = #lines == 0,
            status = loot.total > 0 and "good" or "even" }
    end
    return lines
end

-- The lines to show: the sum, then today and this session.
function ns.Lines(s, result)
    local group = ns.CharData().group
    local combined, count
    if group then
        combined, count = ns.CombinedAmounts(group)
    end
    local lines = sumLines(s, ns.OwnAmounts(), combined, count)
    for _, line in ipairs(budgetLines(s)) do
        lines[#lines + 1] = line
    end
    return lines
end
