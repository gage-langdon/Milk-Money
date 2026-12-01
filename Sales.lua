-- What was sold, where, and for how much.
--
-- Auction sales come from the letters the auction house sends. Vendor sales are noticed when items leave the
-- bags at a vendor and exactly their price arrives. Sales are kept per day and item:
--   { aq, ac = auction units and copper after the cut, vq, vc = vendor units and copper }

local _, ns = ...

local DAY = 86400
local MATERIALS = {
    leather = true, herb = true, ore = true, cloth = true, meat = true, enchanting = true, elemental = true,
    gem = true, parts = true, trade = true, reagent = true,
}

-- Remembers what an item sells for, so that letters, which only have a name, can be compared with vendors.
function ns.NoteItem(name, itemID, vendor, category)
    local known = ns.history.items[name]
    if not known then
        known = {}
        ns.history.items[name] = known
    end
    known.id, known.vendor, known.cat = itemID, vendor, category
end

-- The item behind a name. "Bandit Boots of the Owl" falls back to "Bandit Boots".
function ns.KnownItem(name)
    local items = ns.history.items
    if items[name] then
        return items[name]
    end
    local best
    for base in pairs(items) do
        if name:sub(1, #base + 1) == base .. " " and (not best or #base > #best) then
            best = base
        end
    end
    return best and items[best]
end

-- kind: "a" auction or "v" vendor.
function ns.RecordSale(kind, name, count, copper, when)
    if not ns.db.record then
        return
    end
    local sales, day = ns.CharData().sales, date("%Y-%m-%d", when)
    sales[day] = sales[day] or {}
    local row = sales[day][name]
    if not row then
        row = { aq = 0, ac = 0, vq = 0, vc = 0 }
        sales[day][name] = row
    end
    row[kind .. "q"] = row[kind .. "q"] + count
    row[kind .. "c"] = row[kind .. "c"] + copper
end

-- Best sellers -------------------------------------------------------------------------------------

-- o: allChars (the ticked ones of a group), group, seconds (nil = everything), source ("all", "a", "v"), types ("all", "materials", "other"),
--    rows get where: "Auction", "Vendor" or "Both";
--    sort ("qty", "earned", "each", "vendor", "spread", "extra", "name")
-- spread: what one more at auction earned over a vendor. extra: the spread times the units sold at auction.
function ns.BestSellers(o, now)
    local since = o.seconds and date("%Y-%m-%d", now - o.seconds + DAY) or ""
    local byName, rows = {}, {}
    local chars = {}
    if o.allChars then
        for key, char in pairs(ns.history.chars) do
            if ns.IsIncluded(key, o.group) then
                chars[#chars + 1] = char
            end
        end
    else
        chars[1] = ns.CharData()
    end
    for _, char in ipairs(chars) do
        for day, items in pairs(char.sales) do
            if day >= since then
                for name, sale in pairs(items) do
                    local row = byName[name] or { name = name, aq = 0, ac = 0, vq = 0, vc = 0 }
                    byName[name] = row
                    for _, f in ipairs({ "aq", "ac", "vq", "vc" }) do
                        row[f] = row[f] + (sale[f] or 0)
                    end
                end
            end
        end
    end
    for name, row in pairs(byName) do
        local known = ns.KnownItem(name)
        local isMaterial = known and MATERIALS[known.cat] or false
        row.qty = (o.source ~= "v" and row.aq or 0) + (o.source ~= "a" and row.vq or 0)
        row.earned = (o.source ~= "v" and row.ac or 0) + (o.source ~= "a" and row.vc or 0)
        local wanted = o.types == "all" or (o.types == "materials") == isMaterial
        if row.qty > 0 and wanted then
            -- where it was sold, of the sales shown
            local auction, vendor = o.source ~= "v" and row.aq > 0, o.source ~= "a" and row.vq > 0
            row.where = auction and vendor and "Both" or auction and "Auction" or "Vendor"
            row.id = known and known.id
            row.each = row.earned / row.qty
            row.vendor = known and known.vendor
            if row.aq > 0 and row.vendor and o.source ~= "v" then
                row.spread = row.ac / row.aq - row.vendor
                row.extra = row.spread * row.aq
            end
            rows[#rows + 1] = row
        end
    end
    local key = o.sort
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
    return rows
end

-- Vendor sales -------------------------------------------------------------------------------------

local MATCH_FOR = 10        -- seconds in which items and gold must add up
local open = false
local last, cash, repair, removed, added, gained, since

local function snapshot()
    local out = {}
    for bag = 0, ns.LastBag() do
        for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
            local item = ns.ReadSlot(bag, slot)
            if item and item.vendor > 0 then
                local row = out[item.itemID] or { name = item.name, vendor = item.vendor, n = 0 }
                out[item.itemID] = row
                row.n = row.n + item.count
            end
        end
    end
    return out
end

local function forget()
    removed, added, gained, since = {}, {}, 0, nil
end

local function worth(list)
    local total = 0
    for _, row in pairs(list) do
        total = total + row.n * row.vendor
    end
    return total
end

local function move(list, other, id, row, n)
    -- An item that comes back cancels one that left.
    local undo = other[id] and math.min(n, other[id].n) or 0
    if undo > 0 then
        other[id].n = other[id].n - undo
        n = n - undo
    end
    if n > 0 then
        list[id] = list[id] or { name = row.name, vendor = row.vendor, n = 0 }
        list[id].n = list[id].n + n
    end
end

local function book(list, sign)
    for _, row in pairs(list) do
        if row.n > 0 then
            ns.RecordSale("v", row.name, sign * row.n, sign * row.n * row.vendor, time())
        end
    end
    forget()
end

function ns.CheckVendor()
    if not open then
        return
    end
    if since and time() - since > MATCH_FOR then
        forget()
    end
    local now, money = snapshot(), GetMoney() or 0
    for id, row in pairs(last) do
        local left = now[id] and now[id].n or 0
        if left < row.n then
            move(removed, added, id, row, row.n - left)
        end
    end
    for id, row in pairs(now) do
        local had = last[id] and last[id].n or 0
        if row.n > had then
            move(added, removed, id, row, row.n - had)
        end
    end
    gained = gained + money - cash
    last, cash = now, money
    local out, back = worth(removed), worth(added)
    if out > 0 or back > 0 or gained ~= 0 then
        since = since or time()
    end
    if out > 0 and (gained == out or repair > 0 and gained == out - repair) then
        book(removed, 1)
    elseif out == 0 and back > 0 and gained == -back then
        book(added, -1)  -- bought back
    end
end

local queued = false
local function queue()
    if open and not queued then
        queued = true
        C_Timer.After(0.3, function()
            queued = false
            ns.CheckVendor()
        end)
    end
end

local events = {
    MERCHANT_SHOW = function()
        forget()
        last, cash = snapshot(), GetMoney() or 0
        repair = GetRepairAllCost and GetRepairAllCost() or 0
        open = true
    end,
    MERCHANT_CLOSED = function()
        ns.CheckVendor()
        open = false
    end,
    BAG_UPDATE_DELAYED = queue,
    PLAYER_MONEY = queue,
}

local frame = CreateFrame("Frame")
ns.salesFrame = frame
frame:SetScript("OnEvent", ns.Guard(function(_, event)
    if ns.db then
        events[event]()
    end
end))
for event in pairs(events) do
    pcall(frame.RegisterEvent, frame, event)
end
