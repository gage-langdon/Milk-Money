-- Where the gold is made: loot (coin, and what the items would sell for) and quest gold per zone, and loot per
-- mob or gathered node, with the time spent in each zone.
--   history.chars[key].farm[day] = {
--       zones = { [zone name] = { coin, items, quests, time } },
--       mobs = { ["c:<npc id>" or "o:<object id>"] = { name, n = times looted, coin, items, tag = "boss", "rare" or nil,
--                zones = { [zone] = copper looted there, plus one for each time } } },
--   }
-- Each day keeps its 20 best zones and 50 best mobs; the rest is dropped when the game loads.

local _, ns = ...

ns.TOP_ZONES, ns.TOP_MOBS = 20, 50
-- Time in a zone before its gold an hour means anything: a few minutes would be multiplied up many times over.
ns.RATE_AFTER = 30 * 60
local COIN_FOR = 10         -- seconds after a loot window closes that its gold may still arrive
local NAME_FOR = 10         -- seconds a cast's target (a herb, a vein, a chest) names what is looted
local RETRY = 2             -- seconds before valuing an item whose data had not arrived

-- A value the game keeps secret from addons (in a fight) is no value.
local function plain(v)
    if v == nil or (issecretvalue and issecretvalue(v)) then
        return nil
    end
    return v
end

function ns.Zone()
    local zone = plain(GetRealZoneText and GetRealZoneText())
    if type(zone) ~= "string" or zone == "" then
        return "Unknown zone"
    end
    return zone
end

-- "Creature-0-1-2-3-299-0000ABCD" -> "c:299", a game object (a herb, a vein, a chest) -> "o:<id>". Anything else
-- (an item opened from the bags, a player) has no mob.
function ns.SourceKey(guid)
    if type(guid) ~= "string" then
        return nil
    end
    local kind, id = guid:match("^(%a+)%-[^-]*%-[^-]*%-[^-]*%-[^-]*%-(%d+)")
    if kind == "Creature" or kind == "Vehicle" then
        return "c:" .. id
    elseif kind == "GameObject" then
        return "o:" .. id
    end
end

-- Saved data ---------------------------------------------------------------------------------------

-- What a zone made: what was looted there. Quest gold only when asked for: it counts where the quest is handed in,
-- often a city, which says nothing of where to farm.
local function zoneTotal(row, quests)
    return row.coin + row.items + (quests and row.quests or 0)
end

-- A day keeps its best zones with quest gold counted, so that nothing the page can be asked to show is dropped.
local function zoneKeep(row)
    return zoneTotal(row, true)
end

local function mobTotal(row)
    return row.coin + row.items
end

local function number(v)
    return type(v) == "number" and v or 0
end

local function keepTop(map, count, total)
    local keys = {}
    for key in pairs(map) do
        keys[#keys + 1] = key
    end
    if #keys <= count then
        return
    end
    table.sort(keys, function(a, b)
        local x, y = total(map[a]), total(map[b])
        if x ~= y then
            return x > y
        end
        return a < b
    end)
    for i = count + 1, #keys do
        map[keys[i]] = nil
    end
end

-- Damaged entries are dropped, and each day is cut to its best zones and mobs.
function ns.LoadFarm(saved)
    local out = {}
    for day, entry in pairs(type(saved) == "table" and saved or {}) do
        if type(day) == "string" and type(entry) == "table" then
            local zones, mobs = {}, {}
            for name, row in pairs(type(entry.zones) == "table" and entry.zones or {}) do
                if type(name) == "string" and type(row) == "table" then
                    zones[name] = { coin = number(row.coin), items = number(row.items), quests = number(row.quests), time = number(row.time),
                        kills = number(row.kills), looted = number(row.looted) }
                end
            end
            for key, row in pairs(type(entry.mobs) == "table" and entry.mobs or {}) do
                if type(key) == "string" and type(row) == "table" then
                    local where = {}
                    for zone, v in pairs(type(row.zones) == "table" and row.zones or {}) do
                        if type(zone) == "string" and type(v) == "number" then
                            where[zone] = v
                        end
                    end
                    if not next(where) and type(row.zone) == "string" then
                        where[row.zone] = 1  -- saved before the zones were tallied
                    end
                    mobs[key] = { name = type(row.name) == "string" and row.name or nil, n = number(row.n),
                        coin = number(row.coin), items = number(row.items), zones = where,
                        tag = (row.tag == "boss" or row.tag == "rare") and row.tag or nil }
                end
            end
            keepTop(zones, ns.TOP_ZONES, zoneKeep)
            keepTop(mobs, ns.TOP_MOBS, mobTotal)
            local pickup = type(entry.pickup) == "table" and type(entry.pickup.copper) == "number" and
                { copper = entry.pickup.copper, zone = type(entry.pickup.zone) == "string" and entry.pickup.zone or nil } or nil
            out[day] = { zones = zones, mobs = mobs, pickup = pickup }
        end
    end
    return out
end

local function today()
    local farm = ns.CharData().farm
    local key = date("%Y-%m-%d", time())
    local entry = farm[key]
    if not entry then
        entry = { zones = {}, mobs = {} }
        farm[key] = entry
    end
    return entry
end

local function zoneRow(zone)
    local zones = today().zones
    local row = zones[zone]
    if not row then
        row = { coin = 0, items = 0, quests = 0, time = 0, kills = 0, looted = 0 }
        zones[zone] = row
    end
    return row
end

-- Names ------------------------------------------------------------------------------------------

local names, nameCount = {}, 0    -- guid -> name, from the units the player targets, hovers or sees
local castName, castAt            -- what the last cast was aimed at: "Copper Vein", "Peacebloom"
local skinning                    -- the last cast was Skinning, and its loot hasn't opened yet
local SKINNING = 8613             -- the first rank's spell: its name, in the player's language, fits every rank

-- A name the game hasn't loaded yet comes as "Unknown": that is no name.
function ns.RealName(name)
    if type(name) ~= "string" or name == "" or name == "Unknown" or name == UNKNOWNOBJECT or name == UKNOWNBEING then
        return nil
    end
    return name
end

-- Bosses and rares: what they drop can't be farmed as other mobs' can, so they are marked. Told by what the game
-- calls a unit the player targets, hovers or sees. In a dungeon it keeps units from addons: there a boss is the
-- first corpse with a rare or better item, soon after the game says a boss fight was won.
local RANKS = { worldboss = "boss", rare = "rare", rareelite = "rare" }
local BOSS_FOR, BOSS_QUALITY = 5 * 60, 3
local ranks, rankCount = {}, 0    -- guid -> "boss" or "rare"
local bossWonAt                   -- a boss fight won whose corpse hasn't been looted yet

local function rank(guid, tag)
    if not ranks[guid] then
        if rankCount >= 500 then
            ranks, rankCount = {}, 0
        end
        rankCount = rankCount + 1
        ranks[guid] = tag
    end
end

local function learn(unit)
    local kind = UnitClassification and plain(UnitClassification(unit))
    local seen = kind and RANKS[kind] and plain(UnitGUID(unit))
    if type(seen) == "string" then
        rank(seen, RANKS[kind])
    end
    local guid, name = plain(UnitGUID(unit)), ns.RealName(plain(UnitName(unit)))
    if type(guid) == "string" and name and not names[guid] then
        if nameCount >= 500 then
            names, nameCount = {}, 0
        end
        names[guid] = name
        nameCount = nameCount + 1
    end
end

-- In a dungeon the game keeps units' names from addons, so no mob there can be named as it is met. A creature's
-- name is then asked for by its number: what the game answers is used, and nothing when it won't say or doesn't
-- have it yet (it is asked again the next time).
local byNumber = {}

function ns.CreatureName(key)
    local id = type(key) == "string" and key:match("^c:(%d+)$")
    if not id then
        return nil
    end
    if not byNumber[id] and C_TooltipInfo and C_TooltipInfo.GetHyperlink then
        local ok, name = pcall(function()
            local data = C_TooltipInfo.GetHyperlink(("unit:Creature-0-0-0-0-%s-0000000000"):format(id))
            return data and data.lines and data.lines[1] and data.lines[1].leftText
        end)
        name = ok and plain(name) or nil
        if name ~= RETRIEVING_DATA and name ~= RETRIEVING_ITEM_INFO then
            byNumber[id] = ns.RealName(name)
        end
    end
    return byNumber[id]
end

local function nameOf(guid, key)
    if names[guid] then
        return names[guid]
    end
    if key:sub(1, 2) == "c:" then
        return ns.CreatureName(key)
    end
    if key:sub(1, 2) == "o:" and castAt and time() - castAt <= NAME_FOR then
        return castName
    end
end

-- Booking ----------------------------------------------------------------------------------------

local counted, countedCount = {}, 0   -- corpses and nodes already counted: skinning one again adds no kill

-- Shares an amount among the mobs it came from: { guid, share } each, shares adding up to 1. A corpse counted for
-- the first time is a kill in the zone.
local function creditMobs(sources, field, copper, zone)
    local mobs = today().mobs
    for _, source in ipairs(sources) do
        local key = ns.SourceKey(source.guid)
        if key then
            local name = ns.RealName(nameOf(source.guid, key))
            local row = mobs[key]
            if not row then
                row = { name = name, n = 0, coin = 0, items = 0 }
                mobs[key] = row
            elseif name then
                row.name = name
            end
            if ranks[source.guid] and row.tag ~= "boss" then
                row.tag = ranks[source.guid]
            end
            row.zones = row.zones or {}
            row.zones[zone] = (row.zones[zone] or 0) + math.floor(copper * source.share + 0.5) + (counted[source.guid] and 0 or 1)
            row[field] = row[field] + math.floor(copper * source.share + 0.5)
            if not counted[source.guid] then
                if countedCount >= 1000 then
                    counted, countedCount = {}, 0
                end
                counted[source.guid] = true
                countedCount = countedCount + 1
                row.n = row.n + 1
                if key:sub(1, 2) == "c:" then
                    local z = zoneRow(zone)
                    z.kills = z.kills + 1
                end
            end
        end
    end
end

local function recording()
    return ns.db and ns.db.record and ns.charKey ~= nil
end

-- Loot values items at what they would sell for, by the player's price settings, kept items and all: leather
-- kept for leatherworking was still made here.
local LOOT_SETTINGS = setmetatable({ minValue = 0, bound = "vendor" }, { __index = function(_, key) return ns.db[key] end })

function ns.LootValue(link, count)
    local itemID = type(link) == "string" and tonumber(link:match("item:(%d+)"))
    if not itemID then
        return 0
    end
    local item = ns.ItemFromLink(link, itemID, count)
    if not item then
        return nil  -- still loading
    end
    if ns.db.mode ~= "vendor" and not item.noAuction then
        item.auction = ns.AuctionPrice(link, itemID)
    end
    return (ns.StackValue(item, LOOT_SETTINGS))
end

-- The last loot ------------------------------------------------------------------------------------
--
-- What one loot was worth: everything taken from a loot window (a kill, several corpses, a chest, a node, a
-- catch), a quest's gold and rewards, or coin that came by itself (a group's share). Kept for the panel and its
-- tooltip as ns.char.lastLoot = { source, time, total, coin, items = { { link, count, value } } }. It is kept
-- with history off too.

-- A loot not yet worth anything: it replaces the last one when it first is.
local function newLoot(source)
    return { source = source, time = time(), total = 0, coin = 0, items = {}, guids = {} }
end

-- What it came from, by the units behind it: "Kobold Miner", "Kobold Miner x3", "3 corpses".
local function nameSources(loot, sources)
    for _, source in ipairs(sources) do
        local key = ns.SourceKey(source.guid)
        if key and not loot.guids[source.guid] then
            loot.guids[source.guid] = true
            loot.count = (loot.count or 0) + 1
            local name = ns.RealName(nameOf(source.guid, key))
            if not name then
                loot.unnamed = true
            elseif loot.name and loot.name ~= name then
                loot.mixed = true
            end
            loot.name = loot.name or name
            loot.corpses = loot.corpses or key:sub(1, 2) == "c:"
        end
    end
    local n = loot.count or 0
    if n > 1 and (loot.mixed or loot.unnamed) then
        loot.source = n .. (loot.corpses and " corpses" or " finds")
    elseif loot.name then
        loot.source = loot.name .. (n > 1 and (" x" .. n) or "")
    elseif n == 1 then
        loot.source = loot.corpses and "A kill" or "A find"
    end
    if loot.skinned and n > 0 then
        loot.source = "Skinned: " .. loot.source
    end
end

local function addToLoot(loot, value, item)
    if value <= 0 and not (item and ns.char.lastLoot == loot) then
        return  -- nothing of worth (a quest item): the last loot stands
    end
    if item then
        loot.items[#loot.items + 1] = { link = item.link, count = item.count, value = value }
    else
        loot.coin = loot.coin + value
    end
    loot.total = loot.total + value
    loot.time = time()
    ns.char.lastLoot = loot
    if ns.UpdateDisplay and ns.result then
        ns.UpdateDisplay(ns.result)
    end
end

-- The saved last loot, or nil if there is none or it is damaged.
function ns.LastLoot()
    local loot = ns.char and ns.char.lastLoot
    if type(loot) == "table" and type(loot.total) == "number" and type(loot.items) == "table" then
        return loot
    end
end

local function bookItem(slot, zone, loot, tries)
    local value = ns.LootValue(slot.link, slot.count)
    if value == nil then
        if tries < 2 then
            C_Timer.After(RETRY, function() bookItem(slot, zone, loot, tries + 1) end)
        else
            nameSources(loot, slot.sources)
            ns.LogLoot(slot, 0, zone, loot)  -- it was looted, even if the game never said what it is worth
        end
        return
    end
    nameSources(loot, slot.sources)
    addToLoot(loot, value, slot)
    ns.LogLoot(slot, value, zone, loot)
    if recording() then
        local row = zoneRow(zone)
        row.items = row.items + value
        row.looted = row.looted + slot.count
        creditMobs(slot.sources, "items", value, zone)
    end
end

-- The open loot window: items by slot, and its coin, each with the mobs it came from.
local window
local lastCoin, lastCoinAt, lastClosed   -- a closed window's coin and loot, for gold that arrives after (auto loot)

local function pack(...)
    return { n = select("#", ...), ... }
end

-- The mobs one slot came from, each with its share of it, and the slot's total (copper, for coin).
local function sourcesOf(slot)
    local out, total = {}, 0
    if GetLootSourceInfo then
        local info = pack(pcall(GetLootSourceInfo, slot))
        if info[1] then
            for i = 2, info.n, 2 do
                local guid, qty = plain(info[i]), plain(info[i + 1])
                if type(guid) == "string" then
                    qty = type(qty) == "number" and qty > 0 and qty or 1
                    out[#out + 1] = { guid = guid, qty = qty }
                    total = total + qty
                end
            end
        end
    end
    for _, source in ipairs(out) do
        source.share = source.qty / total
    end
    return out, total
end

local function readWindow()
    local w = { slots = {}, coin = {}, zone = ns.Zone(), loot = newLoot("Looted") }
    local count = GetNumLootItems and GetNumLootItems() or 0
    for slot = 1, count do
        local kind = GetLootSlotType and GetLootSlotType(slot)
        local sources, total = sourcesOf(slot)
        if kind == 2 then
            w.coin[#w.coin + 1] = { sources = sources, total = total }
        elseif kind == 1 then
            local link = GetLootSlotLink and GetLootSlotLink(slot)
            local _, _, qty, _, quality, locked = GetLootSlotInfo(slot)
            if type(link) == "string" then
                w.slots[slot] = { link = link, count = type(qty) == "number" and qty > 0 and qty or 1, sources = sources, locked = locked,
                    quality = plain(quality) }
            end
        end
    end
    return w
end

-- Gold that the ledger has counted as loot.
function ns.FarmCoin(copper)
    local late = not window and lastCoinAt and time() - lastCoinAt <= COIN_FOR and lastCoin
    local list = window and window.coin or late or {}
    local zone = window and window.zone or ns.Zone()
    -- the loot this coin belongs to: the open window's, the one just closed if its coin was still due, else its own
    local loot = window and window.loot or (late and #late > 0 and lastClosed) or newLoot("Coin")
    if list[1] then
        nameSources(loot, list[1].sources)
    end
    addToLoot(loot, copper)
    -- the coin slot that paid exactly this, else the first: a group shares coin, so less arrives
    local paid = list[1]
    for _, coin in ipairs(list) do
        if coin.total == copper then
            paid = coin
            break
        end
    end
    ns.LogCoin(copper, loot, paid and paid.sources)
    if not recording() then
        table.remove(list, 1)
        return
    end
    local row = zoneRow(zone)
    row.coin = row.coin + copper
    local day = today()
    if not day.pickup or copper > day.pickup.copper then
        day.pickup = { copper = copper, zone = zone }  -- the day's biggest single pickup of gold
    end
    -- the coin slot that paid exactly this, else the first: a group shares coin, so less arrives
    local pick = 1
    for i, coin in ipairs(list) do
        if coin.total == copper then
            pick = i
            break
        end
    end
    local coin = table.remove(list, pick)
    if coin then
        creditMobs(coin.sources, "coin", copper, zone)
    end
end

-- Quest gold, for the zone it was handed in.
function ns.FarmQuest(copper)
    if recording() then
        local row = zoneRow(ns.Zone())
        row.quests = row.quests + copper
    end
end

-- Seconds played, for the zone the player is in.
function ns.FarmTime(seconds)
    if recording() then
        local row = zoneRow(ns.Zone())
        row.time = row.time + seconds
    end
end

-- Lists for the menu -------------------------------------------------------------------------------

local function chars(o)
    if not o.allChars then
        return { ns.CharData() }
    end
    local list = {}
    for key, char in pairs(ns.history.chars) do
        if ns.IsIncluded(key, o.group) then
            list[#list + 1] = char
        end
    end
    return list
end

local function sorted(rows, key, count)
    table.sort(rows, function(a, b)
        local x, y = a[key], b[key]
        if x ~= y then
            if x == nil or y == nil then
                return y == nil  -- unknown goes last
            end
            if key == "name" then
                return x < y
            end
            return x > y
        end
        return a.name < b.name
    end)
    for i = #rows, count + 1, -1 do
        rows[i] = nil
    end
    return rows
end

local function each(o, now, func)
    local since = o.seconds and date("%Y-%m-%d", now - o.seconds + 86400) or ""
    for _, char in ipairs(chars(o)) do
        for day, entry in pairs(char.farm or {}) do
            if day >= since then
                func(entry, day)
            end
        end
    end
end

-- o: allChars, group, seconds (nil = everything), sort, quests (count quest gold). Rows: name, coin, items,
-- quests, time, kills, looted, total, perHour.
function ns.FarmZones(o, now)
    local byName, rows = {}, {}
    each(o, now, function(entry)
        for name, z in pairs(entry.zones) do
            local row = byName[name]
            if not row then
                row = { name = name, coin = 0, items = 0, quests = 0, time = 0, kills = 0, looted = 0 }
                byName[name] = row
                rows[#rows + 1] = row
            end
            row.coin, row.items = row.coin + z.coin, row.items + z.items
            row.quests, row.time = row.quests + z.quests, row.time + z.time
            row.kills, row.looted = row.kills + (z.kills or 0), row.looted + (z.looted or 0)
        end
    end)
    local kept = {}
    for _, row in ipairs(rows) do
        row.total = zoneTotal(row, o.quests)
        row.perHour = row.time >= ns.RATE_AFTER and row.total / (row.time / 3600) or nil
        if row.total > 0 or row.time >= 60 then
            kept[#kept + 1] = row
        end
    end
    return sorted(kept, o.sort, ns.TOP_ZONES)
end

-- Rows: key, name, zone (where most of it was looted), seen (all its zones), tag, n (times looted), coin, items,
-- total, each. o.zone: only
-- mobs looted there. A creature whose name was never learned is listed by its number (in a dungeon that can be
-- all of them); a node or chest without a name is left out.
function ns.FarmMobs(o, now)
    local byKey, rows = {}, {}
    each(o, now, function(entry)
        for key, m in pairs(entry.mobs) do
            if not o.zone or (m.zones and m.zones[o.zone]) then
                local row = byKey[key]
                if not row then
                    row = { key = key, n = 0, coin = 0, items = 0 }
                    byKey[key] = row
                    rows[#rows + 1] = row
                end
                if not ns.RealName(m.name) then
                    m.name = ns.CreatureName(key)  -- learned since: kept with the record
                end
                row.name = row.name or ns.RealName(m.name)
                if m.tag and row.tag ~= "boss" then
                    row.tag = m.tag
                end
                row.n, row.coin, row.items = row.n + m.n, row.coin + m.coin, row.items + m.items
                for zone, v in pairs(m.zones or {}) do
                    row.zones = row.zones or {}
                    row.zones[zone] = (row.zones[zone] or 0) + v
                end
            end
        end
    end)
    local kept = {}
    for _, row in ipairs(rows) do
        local best = 0
        for zone, total in pairs(row.zones or {}) do
            if total > best or (total == best and zone < row.zone) then
                row.zone, best = zone, total
            end
        end
        row.seen, row.zones = row.zones, nil  -- every zone it was looted in, for the zone filter
        row.total = mobTotal(row)
        row.each = row.n > 0 and row.total / row.n or nil
        local number = row.key:match("^c:(%d+)$")
        row.name = row.name or number and ("Unnamed mob #" .. number) or nil
        if row.total > 0 and row.name then
            kept[#kept + 1] = row
        end
    end
    return sorted(kept, o.sort, ns.TOP_MOBS)
end

-- One zone, day by day, oldest first: { day, time, total, perHour }.
function ns.FarmZoneDays(o, now, zone)
    local byDay, list = {}, {}
    each(o, now, function(entry, day)
        local z = entry.zones[zone]
        if z then
            local row = byDay[day]
            if not row then
                row = { day = day, time = 0, total = 0 }
                byDay[day] = row
                list[#list + 1] = row
            end
            row.time = row.time + z.time
            row.total = row.total + zoneTotal(z, o.quests)
        end
    end)
    table.sort(list, function(a, b) return a.day < b.day end)
    for _, row in ipairs(list) do
        row.perHour = row.time >= ns.RATE_AFTER and row.total / (row.time / 3600) or nil
    end
    return list
end

-- The biggest single pickup of gold: { copper, zone, day }, or nil.
function ns.FarmPickup(o, now)
    local best
    each(o, now, function(entry, day)
        if entry.pickup and (not best or entry.pickup.copper > best.copper) then
            best = { copper = entry.pickup.copper, zone = entry.pickup.zone, day = day }
        end
    end)
    return best
end

-- Quest rewards ------------------------------------------------------------------------------------

local rewards    -- what the quest being handed in gives, read as its reward is taken: { { link, count } }

-- choice: the reward the player picked, 0 or nil when there is nothing to pick.
local function readRewards(choice)
    rewards = {}
    local function add(kind, i)
        local link = GetQuestItemLink and plain(GetQuestItemLink(kind, i))
        if type(link) == "string" then
            local _, _, count = GetQuestItemInfo(kind, i)
            rewards[#rewards + 1] = { link = link, count = type(count) == "number" and count > 0 and count or 1 }
        end
    end
    for i = 1, GetNumQuestRewards and GetNumQuestRewards() or 0 do
        add("reward", i)
    end
    if type(choice) == "number" and choice > 0 then
        add("choice", choice)
    end
end

local function rewardItem(loot, item, tries)
    local value = ns.LootValue(item.link, item.count)
    if value == nil then
        if tries < 2 then
            C_Timer.After(RETRY, function() rewardItem(loot, item, tries + 1) end)
        end
        return
    end
    addToLoot(loot, value, item)
    ns.LogLoot(item, value, loot.zone, loot)
end

local function questLoot(questID, money)
    local title = C_QuestLog and C_QuestLog.GetTitleForQuestID and questID and plain(C_QuestLog.GetTitleForQuestID(questID))
    local loot = newLoot(type(title) == "string" and title ~= "" and title or "Quest")
    loot.kind, loot.zone = "quest", ns.Zone()
    ns.LogQuest(type(money) == "number" and money or 0)
    if type(money) == "number" and money > 0 then
        addToLoot(loot, money)
    end
    for _, item in ipairs(rewards or {}) do
        rewardItem(loot, item, 0)
    end
    rewards = nil
end

-- The game's reward call is where the choice is known.
function ns.StartLoot()
    if type(GetQuestReward) == "function" then
        hooksecurefunc("GetQuestReward", readRewards)
    end
end

-- The corpse of the boss just beaten: the first not looted before that holds a rare or better item.
local function findBoss(w)
    if not bossWonAt or time() - bossWonAt > BOSS_FOR then
        return
    end
    for _, slot in pairs(w.slots) do
        if type(slot.quality) == "number" and slot.quality >= BOSS_QUALITY then
            for _, source in ipairs(slot.sources) do
                local key = ns.SourceKey(source.guid)
                if key and key:sub(1, 2) == "c:" and not counted[source.guid] then
                    rank(source.guid, "boss")
                    bossWonAt = nil
                    return
                end
            end
        end
    end
end

-- Events ------------------------------------------------------------------------------------------

local events = {
    LOOT_OPENED = function()
        window = readWindow()
        window.loot.skinned, skinning = skinning, nil  -- the first window after the cast is the skin's
        local guids, seen = {}, {}
        for _, group in ipairs({ window.slots, window.coin }) do
            for _, slot in pairs(group) do
                for _, source in ipairs(slot.sources) do
                    if not seen[source.guid] then
                        seen[source.guid] = true
                        guids[#guids + 1] = source.guid
                    end
                end
            end
        end
        window.loot.kind = ns.LootKind(guids)
        findBoss(window)
        -- the corpse in front of the player: its name is known even if it was never targeted
        learn("target")
        learn("mouseover")
    end,
    LOOT_SLOT_CLEARED = function(slot)
        local item = window and window.slots[slot]
        if item and not item.locked then
            window.slots[slot] = nil
            bookItem(item, window.zone, window.loot, 0)
        end
    end,
    LOOT_CLOSED = function()
        if window then
            lastCoin, lastCoinAt, lastClosed = window.coin, time(), window.loot
        end
        window = nil
    end,
    QUEST_TURNED_IN = function(questID, _, money) questLoot(questID, money) end,
    ENCOUNTER_END = function(_, _, _, _, success)
        if plain(success) == 1 then
            bossWonAt = time()
        end
    end,
    ITEM_LOCK_CHANGED = function(bag, slot) ns.NoteBagLock(bag, slot) end,
    PLAYER_TARGET_CHANGED = function() learn("target") end,
    UPDATE_MOUSEOVER_UNIT = function() learn("mouseover") end,
    NAME_PLATE_UNIT_ADDED = function(unit) if type(unit) == "string" then learn(unit) end end,
    UNIT_SPELLCAST_SENT = function(unit, target, _, spellID)
        if unit ~= "player" then
            return
        end
        target = plain(target)
        ns.NoteCast(spellID)
        local spell = C_Spell and C_Spell.GetSpellName
        local name = spell and spellID and plain(C_Spell.GetSpellName(spellID))
        skinning = name ~= nil and name == plain(spell and C_Spell.GetSpellName(SKINNING)) or nil
        if type(target) ~= "string" or target == "" then
            -- fishing has no target: the spell names it
            target = C_Spell and C_Spell.GetSpellName and spellID and plain(C_Spell.GetSpellName(spellID)) or nil
        end
        castName, castAt = target, time()
    end,
}

local frame = CreateFrame("Frame")
ns.farmFrame = frame
frame:SetScript("OnEvent", ns.Guard(function(_, event, ...)
    if ns.db then
        events[event](...)
    end
end))
for event in pairs(events) do
    pcall(frame.RegisterEvent, frame, event)
end
