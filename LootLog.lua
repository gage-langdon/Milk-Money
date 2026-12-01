-- Everything looted, and counts of what was done to get it. Farm.lua says when an item or coin was really taken.
--
--   history.loot = { entries, oldest first }, the last ns.LOOT_KEPT of the whole account:
--       { t = when, c = character key, id, link, n = count, v = what it would sell for then, k = kind, from, z = zone }
--   history.chars[key].stats[day] = { counter = number }   (see COUNTERS; also "coin:<kind>" and "value:<kind>")
--   history.chars[key].itemTotals[itemID] = { name, link, n, v, times, last, zones = { zone = count } }: every
--       pickup ever recorded, also those the list no longer keeps
--
-- Nothing from before this was added can be known.

local _, ns = ...

ns.LOOT_KEPT = 2000

ns.LOOT_KINDS = {
    { key = "kill", label = "Kill" },
    { key = "skin", label = "Skinning" },
    { key = "mine", label = "Mining" },
    { key = "herb", label = "Herbalism" },
    { key = "fish", label = "Fishing" },
    { key = "chest", label = "Chest or crate" },
    { key = "lockbox", label = "Lockbox" },
    { key = "pickpocket", label = "Pickpocket" },
    { key = "disenchant", label = "Disenchant" },
    { key = "container", label = "Opened item" },
    { key = "object", label = "Object" },
    { key = "quest", label = "Quest" },
    { key = "other", label = "Other" },
}

local KIND_LABEL = {}
for _, kind in ipairs(ns.LOOT_KINDS) do
    KIND_LABEL[kind.key] = kind.label
end

function ns.KindLabel(key)
    return KIND_LABEL[key] or KIND_LABEL.other
end

-- Locked boxes and junkboxes, by item.
local LOCKBOXES = {}
for _, id in ipairs({ 4632, 4633, 4634, 4636, 4637, 4638, 5758, 5759, 5760, 6354, 6355, 7870, 13875, 13918, 16882,
    16883, 16884, 16885, 19425, 29569, 31952 }) do
    LOCKBOXES[id] = true
end

-- What was being done ------------------------------------------------------------------------------

-- The first rank of each: its name, in the player's language, is every rank's.
local SPELLS = { [8613] = "skin", [2575] = "mine", [2366] = "herb", [3365] = "chest", [1804] = "chest",
    [921] = "pickpocket", [13262] = "disenchant" }
local CAST_FOR = 12         -- seconds a cast explains the loot window that follows it

local doing, doingAt        -- what the last cast was for, until a loot window takes it
local opened                -- the lockbox last locked in the bags: the one being opened

local function spellName(id)
    local get = C_Spell and C_Spell.GetSpellName
    local name = get and id and get(id)
    if name == nil or (issecretvalue and issecretvalue(name)) then
        return nil
    end
    return name
end

function ns.NoteCast(spellID)
    local name = spellName(spellID)
    doing, doingAt = nil, nil
    if not name then
        return
    end
    for id, kind in pairs(SPELLS) do
        if name == spellName(id) then
            doing, doingAt = kind, time()
            return
        end
    end
end

local function itemIDOf(guid)
    local get = C_Item and C_Item.GetItemIDByGUID
    local ok, id = pcall(get or function() end, guid)
    return ok and type(id) == "number" and id or nil
end

-- The kind of the loot window that just opened. guids: what it holds came from.
function ns.LootKind(guids)
    local cast = doing and time() - doingAt <= CAST_FOR and doing or nil
    doing, doingAt = nil, nil
    local from, item
    for _, guid in ipairs(guids) do
        local kind = guid:match("^(%a+)%-")
        if kind == "Vehicle" then
            kind = "Creature"
        end
        from = from or kind
        if kind == "Item" then
            item = item or guid
        end
    end
    if IsFishingLoot and IsFishingLoot() then
        return "fish"
    elseif from == "Item" then
        if cast == "disenchant" then
            return "disenchant"
        end
        local id = itemIDOf(item) or opened
        return id and LOCKBOXES[id] and "lockbox" or "container"
    elseif from == "Creature" then
        -- only what is done to a creature: a chest opened just before says nothing about a corpse
        return (cast == "skin" or cast == "pickpocket") and cast or "kill"
    elseif from == "GameObject" then
        return (cast == "mine" or cast == "herb" or cast == "chest") and cast or "object"
    end
    return cast == "disenchant" and cast or "other"
end

-- A box being opened from the bags is locked while its loot is open. Learned from the game's own news of that,
-- never by hooking its function for using a bag item: with an addon on that function the game can refuse to use
-- the item and blame the addon, as when a recipe is learned from the bags.
function ns.NoteBagLock(bag, slot)
    local info = slot and C_Container.GetContainerItemInfo(bag, slot)  -- no slot: something worn
    if info and info.isLocked and info.itemID and LOCKBOXES[info.itemID] then
        opened = info.itemID
    end
end

-- Recording ---------------------------------------------------------------------------------------

local function recording()
    return ns.db and ns.db.record and ns.charKey ~= nil
end

local function dayStats()
    local char, day = ns.CharData(), date("%Y-%m-%d", time())
    char.stats = char.stats or {}
    char.stats[day] = char.stats[day] or {}
    ns.history.statsSince = ns.history.statsSince or time()
    return char.stats[day]
end

local function add(name, n)
    local stats = dayStats()
    stats[name] = (stats[name] or 0) + (n or 1)
end

local COUNT_OF = { kill = "bodies", skin = "skins", mine = "veins", herb = "herbs", fish = "catches", chest = "chests",
    lockbox = "lockboxes", pickpocket = "pockets", disenchant = "disenchants" }

local counted, countedCount = {}, 0

-- A body, vein, chest and so on counts once, however much came out of it and however often it was opened.
local function countSources(kind, guids, loot)
    local name = COUNT_OF[kind]
    if not name then
        return
    end
    if kind == "fish" then
        guids = {}  -- a bobber's pool is no thing to count: each catch is
    end
    local any = false
    for _, guid in ipairs(guids) do
        any = true
        local key = kind .. guid
        if not counted[key] then
            if countedCount >= 2000 then
                counted, countedCount = {}, 0
            end
            counted[key], countedCount = true, countedCount + 1
            add(name)
        end
    end
    if not any and not loot.counted then
        add(name)
    end
    loot.counted = true
end

local function guidsOf(sources)
    local out = {}
    for _, source in ipairs(sources or {}) do
        out[#out + 1] = source.guid
    end
    return out
end

-- An item taken. slot: { link, count, sources }; loot: the loot it is part of ({ kind, source }).
function ns.LogLoot(slot, value, zone, loot)
    if not recording() then
        return
    end
    local id = tonumber(slot.link:match("item:(%d+)"))
    if not id then
        return
    end
    local kind = loot.kind or "other"
    local list = ns.history.loot
    local now = time()
    list[#list + 1] = { t = now, c = ns.CharKey(), id = id, link = slot.link, n = slot.count, v = value, k = kind,
        from = loot.source, z = zone }
    while #list > ns.LOOT_KEPT do
        table.remove(list, 1)
    end
    local char = ns.CharData()
    char.itemTotals = char.itemTotals or {}
    local total = char.itemTotals[id]
    if not total then
        total = { n = 0, v = 0, times = 0, zones = {} }
        char.itemTotals[id] = total
    end
    total.name, total.link = slot.link:match("|h%[(.-)%]|h") or total.name, slot.link
    total.n, total.v, total.times, total.last = total.n + slot.count, total.v + value, total.times + 1, now
    total.zones[zone] = (total.zones[zone] or 0) + slot.count
    if kind ~= "quest" then
        add("items", slot.count)
        countSources(kind, guidsOf(slot.sources), loot)
    end
    add("value:" .. kind, value)
    if kind == "skin" then
        add("leather", slot.count)
    elseif kind == "mine" then
        add("ore", slot.count)
    end
end

-- Coin taken from a loot window (or a group's share, which has none).
function ns.LogCoin(copper, loot, sources)
    if not recording() then
        return
    end
    local kind = loot.kind or "other"
    add("coin:" .. kind, copper)
    if kind ~= "quest" then
        countSources(kind, guidsOf(sources), loot)
    end
end

-- A quest handed in, with the gold it paid.
function ns.LogQuest(copper)
    if recording() then
        add("quests")
        if copper and copper > 0 then
            add("questGold", copper)
            add("coin:quest", copper)
        end
    end
end

-- Saved data ---------------------------------------------------------------------------------------

function ns.LoadLootLog(saved)
    local out = {}
    for _, e in ipairs(type(saved) == "table" and saved or {}) do
        if type(e) == "table" and type(e.t) == "number" and type(e.id) == "number" and type(e.link) == "string"
            and type(e.n) == "number" and type(e.v) == "number" and type(e.c) == "string" then
            e.z = type(e.z) == "string" and e.z or "Unknown zone"
            e.from = type(e.from) == "string" and e.from or ""
            out[#out + 1] = e
        end
    end
    while #out > ns.LOOT_KEPT do
        table.remove(out, 1)
    end
    return out
end

function ns.LoadStats(saved)
    local out = {}
    for day, entry in pairs(type(saved) == "table" and saved or {}) do
        if type(day) == "string" and type(entry) == "table" then
            local clean = {}
            for name, v in pairs(entry) do
                if type(name) == "string" and type(v) == "number" then
                    clean[name] = v
                end
            end
            out[day] = clean
        end
    end
    return out
end

function ns.LoadItemTotals(saved)
    local out = {}
    for id, row in pairs(type(saved) == "table" and saved or {}) do
        if type(id) == "number" and type(row) == "table" and type(row.n) == "number" and type(row.v) == "number" then
            row.times = type(row.times) == "number" and row.times or 0
            row.zones = type(row.zones) == "table" and row.zones or {}
            out[id] = row
        end
    end
    return out
end

-- For the menu ------------------------------------------------------------------------------------

local function wanted(o)
    local keys = {}
    if not o.allChars then
        keys[ns.CharKey()] = true
    else
        for key in pairs(ns.history.chars) do
            if ns.IsIncluded(key, o.group) then
                keys[key] = true
            end
        end
    end
    return keys
end

-- Pickups, newest first: { when, id, link, name, count, value, kind (its label), zone, from, who }.
-- o: allChars, group, seconds (nil = all that is kept).
function ns.LootRows(o, now)
    local keys, rows = wanted(o), {}
    local since = o.seconds and now - o.seconds or 0
    local list = ns.history.loot
    for i = #list, 1, -1 do
        local e = list[i]
        if keys[e.c] and e.t >= since then
            local char = ns.history.chars[e.c]
            rows[#rows + 1] = { when = e.t, id = e.id, link = e.link, name = e.link:match("|h%[(.-)%]|h") or ("item " .. e.id),
                count = e.n, value = e.v, kind = ns.KindLabel(e.k), zone = e.z, from = e.from,
                who = char and char.name or "" }
        end
    end
    return rows
end

local function bestZone(zones)
    local best, most = nil, 0
    for zone, n in pairs(zones) do
        if n > most or (n == most and best and zone < best) then
            best, most = zone, n
        end
    end
    return best
end

-- By item: { id, link, name, count, times, value, zone (where most came from), when (last) }. For all time this
-- counts every pickup ever recorded; for a shorter time, those among the pickups kept.
function ns.LootByItem(o, now)
    local byID, rows = {}, {}
    local function row(id, link, name)
        local r = byID[id]
        if not r then
            r = { id = id, link = link, name = name or ("item " .. id), count = 0, times = 0, value = 0, when = 0, zones = {} }
            byID[id] = r
            rows[#rows + 1] = r
        end
        return r
    end
    if not o.seconds then
        for key in pairs(wanted(o)) do
            local char = ns.history.chars[key]
            for id, total in pairs(char and char.itemTotals or {}) do
                local r = row(id, total.link, total.name)
                r.count, r.times, r.value = r.count + total.n, r.times + total.times, r.value + total.v
                r.when = math.max(r.when, total.last or 0)
                for zone, n in pairs(total.zones) do
                    r.zones[zone] = (r.zones[zone] or 0) + n
                end
            end
        end
    else
        for _, e in ipairs(ns.LootRows(o, now)) do
            local r = row(e.id, e.link, e.name)
            r.count, r.times, r.value = r.count + e.count, r.times + 1, r.value + e.value
            r.when = math.max(r.when, e.when)
            r.zones[e.zone] = (r.zones[e.zone] or 0) + e.count
        end
    end
    for _, r in ipairs(rows) do
        r.zone = bestZone(r.zones)
    end
    return rows
end

-- The counts of a time, added up over the days and characters.
function ns.StatTotals(o, now)
    local since = o.seconds and date("%Y-%m-%d", now - o.seconds + 86400) or ""
    local out = setmetatable({}, { __index = function() return 0 end })
    for key in pairs(wanted(o)) do
        local char = ns.history.chars[key]
        for day, entry in pairs(char and char.stats or {}) do
            if day >= since then
                for name, v in pairs(entry) do
                    out[name] = out[name] + v
                end
            end
        end
    end
    return out
end
