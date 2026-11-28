-- Auction prices from whichever pricing addon is installed. Each call into another addon is protected, so a
-- change or error there leaves the price unknown instead of breaking this addon.

local ADDON, ns = ...

local function number(ok, price)
    if ok and type(price) == "number" and price > 0 and price < math.huge then
        return price
    end
end

-- Is this one of an item's random endings ("... of the Tiger"): its name more than the plain item's?
local function suffixed(link, itemID)
    local name = type(link) == "string" and link:match("|h%[(.-)%]|h")
    local get = C_Item and C_Item.GetItemNameByID
    local plain = name and itemID and get and get(itemID)
    return plain ~= nil and plain ~= false and plain ~= name
end

-- When Auctionator saved the price it answers with. It keeps only the day itself, so the moment is noted here
-- as it saves one (see ns.WatchPrices). nil for a price saved before that.
local function auctionatorSeen(link)
    local keysOf = Auctionator.Utilities and Auctionator.Utilities.DBKeyFromLink
    local database = Auctionator.Database
    local times = ns.history and ns.history.priceTimes
    if not (keysOf and database and database.GetPrice and times) then
        return nil
    end
    local ok, at = pcall(function()
        local keys
        keysOf(link, function(found) keys = found end)
        for _, key in ipairs(keys or {}) do
            if database:GetPrice(key) then
                return times[key]
            end
        end
    end)
    return ok and at or nil
end

-- get(link, itemID) returns a price per unit in copper, the age in days when the source tracks it, and the
-- moment it was seen when that is known.
-- tracksAge: an unknown age means "too old" rather than "no idea".
ns.sources = {
    {
        key = "auctionator", label = "Auctionator", tracksAge = true,
        available = function() return Auctionator and Auctionator.API and Auctionator.API.v1 ~= nil end,
        get = function(link)
            local api = Auctionator.API.v1
            local price = number(pcall(api.GetAuctionPriceByItemLink, ADDON, link))
            if not price then
                return nil
            end
            local age
            if api.GetAuctionAgeByItemLink then
                local ok, days = pcall(api.GetAuctionAgeByItemLink, ADDON, link)
                age = ok and type(days) == "number" and days or nil
            end
            local at = age and auctionatorSeen(link)
            -- a noted moment of another day than Auctionator's own is of an earlier sighting
            if at and date("%Y-%m-%d", at) ~= date("%Y-%m-%d", time() - age * 86400) then
                at = nil
            end
            return price, age, at
        end,
    },
    {
        key = "tsm", label = "TradeSkillMaster",
        available = function() return TSM_API and TSM_API.ToItemString and TSM_API.GetCustomPriceValue ~= nil end,
        get = function(link)
            local ok, item = pcall(TSM_API.ToItemString, link)
            if not ok or type(item) ~= "string" then
                return nil
            end
            return number(pcall(TSM_API.GetCustomPriceValue, ns.db.tsmPrice, item))
        end,
    },
    {
        key = "auctioneer", label = "Auctioneer",
        available = function() return AucAdvanced and AucAdvanced.API and AucAdvanced.API.GetMarketValue ~= nil end,
        get = function(link)
            return number(pcall(AucAdvanced.API.GetMarketValue, link))
        end,
    },
    {
        -- Daylight UI's Auction House module publishes what it has seen (API 1.15): a price per item and the
        -- server time it was last seen. Absent while that module is off. Asked by item id it answers for the plain
        -- item, which for one with random endings is the cheapest of them all. So an ending is asked for by its
        -- link; Daylight UI falls back to that same plain price when it can't tell which ending a link is, and
        -- that answer is not taken.
        key = "daylight", label = "Daylight UI", tracksAge = true,
        available = function()
            local prices = type(DaylightUI) == "table" and DaylightUI.AuctionPrices
            return type(prices) == "table" and type(prices.Item) == "function"
        end,
        get = function(link, itemID)
            itemID = itemID or (type(link) == "string" and tonumber(link:match("item:(%d+)")))
            if not itemID then
                return nil
            end
            local own = suffixed(link, itemID)
            local ok, price, seenAt = pcall(DaylightUI.AuctionPrices.Item, own and link or itemID)
            price = number(ok, price)
            if not price then
                return nil
            end
            if own then
                local plainOk, plain, plainAt = pcall(DaylightUI.AuctionPrices.Item, itemID)
                if plainOk and plain == price and plainAt == seenAt then
                    return nil
                end
            end
            local age, at
            if type(seenAt) == "number" then
                local now = GetServerTime and GetServerTime() or time()
                age = math.max(0, math.floor((now - seenAt) / 86400))
                at = time() - math.max(0, now - seenAt)  -- by this computer's clock, as Auctionator's are noted
            end
            return price, age, at
        end,
    },
}

-- A source that keeps ages is chosen and installed: the scan reminder has something to go by.
function ns.AgeSource()
    for _, source in ipairs(ns.sources) do
        if (ns.db.source == "auto" or ns.db.source == source.key) and source.tracksAge and source.available() then
            return source
        end
    end
end

local KEPT_FOR = 2 * 86400  -- noted moments are only needed to part sightings of the same day

-- Saved moments, without the old and the damaged ones.
function ns.LoadPriceTimes(saved)
    local out, oldest = {}, time() - KEPT_FOR
    for key, at in pairs(type(saved) == "table" and saved or {}) do
        if type(key) == "string" and type(at) == "number" and at >= oldest then
            out[key] = at
        end
    end
    return out
end

-- Price addons that say when their prices move: count again then, not only when the auction house closes.
-- And Auctionator is watched as it saves a price, to know the moment.
function ns.WatchPrices()
    local database = type(Auctionator) == "table" and Auctionator.Database
    if type(database) == "table" and type(database.SetPrice) == "function" and hooksecurefunc then
        hooksecurefunc(database, "SetPrice", function(_, key)
            if type(key) == "string" and ns.history and ns.history.priceTimes then
                ns.history.priceTimes[key] = time()
            end
        end)
    end
    if type(DaylightUI) == "table" and type(DaylightUI.On) == "function" then
        pcall(DaylightUI.On, "AuctionPricesChanged", function() ns.QueueRefresh(2) end)
    end
end

function ns.AvailableSources()
    local out = {}
    for _, source in ipairs(ns.sources) do
        if source.available() then
            out[#out + 1] = source
        end
    end
    return out
end

-- Every chosen, installed source that has a price for the item: { price, source, age, at, day, order }.
local function quotes(link, itemID)
    local out = {}
    for i, source in ipairs(ns.sources) do
        if (ns.db.source == "auto" or ns.db.source == source.key) and source.available() then
            local price, age, at = source.get(link, itemID)
            if price then
                age = source.tracksAge and age or nil
                at = age and at or nil
                -- the date it was seen on: from the moment where known, else from its age in days
                local day = age and date("%Y-%m-%d", at or time() - age * 86400)
                out[#out + 1] = { price = price, source = source, age = age, at = at, day = day, order = i }
            end
        end
    end
    return out
end

-- The most recently seen first: a price with a date before one without, the later date first. On the same date
-- the later moment wins, when both are known; otherwise the list's order stands.
local function newer(a, b)
    if (a.day ~= nil) ~= (b.day ~= nil) then
        return a.day ~= nil
    end
    if a.day ~= b.day then
        return a.day > b.day
    end
    if a.at and b.at and a.at ~= b.at then
        return a.at > b.at
    end
    return a.order < b.order
end

-- Price per unit, the source it came from, and whether it is older than the player allows. Automatic takes the
-- price that was updated last, of all the installed addons.
function ns.AuctionPrice(link, itemID)
    local list = quotes(link, itemID)
    table.sort(list, newer)
    local limit = ns.db.maxAge
    for _, quote in ipairs(list) do
        local stale = limit > 0 and quote.source.tracksAge and (quote.age == nil or quote.age > limit)
        if not stale then
            return quote.price, quote.source, false, quote.age
        end
    end
end

-- How many days ago the newest dated price of an item was seen, nil when no source has a date for it.
function ns.ItemAge(link, itemID)
    local best
    for _, quote in ipairs(quotes(link, itemID)) do
        if quote.age and (not best or quote.age < best) then
            best = quote.age
        end
    end
    return best
end
