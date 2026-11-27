-- Auction prices from whichever pricing addon is installed. Each call into another addon is protected, so a
-- change or error there leaves the price unknown instead of breaking this addon.

local ADDON, ns = ...

local function number(ok, price)
    if ok and type(price) == "number" and price > 0 and price < math.huge then
        return price
    end
end

-- get(link, itemID) returns a price per unit in copper, and the age in days when the source tracks it.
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
            return price, age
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
        -- Daylight UI's Auction House module publishes what it has seen (API 1.15): a price per item id and the
        -- server time it was last seen. Absent while that module is off.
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
            local ok, price, seenAt = pcall(DaylightUI.AuctionPrices.Item, itemID)
            price = number(ok, price)
            if not price then
                return nil
            end
            local age
            if type(seenAt) == "number" then
                local now = GetServerTime and GetServerTime() or time()
                age = math.max(0, math.floor((now - seenAt) / 86400))
            end
            return price, age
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

-- Price addons that say when their prices move: count again then, not only when the auction house closes.
function ns.WatchPrices()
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

-- Every chosen, installed source that has a price for the item: { price, source, age, order }.
local function quotes(link, itemID)
    local out = {}
    for i, source in ipairs(ns.sources) do
        if (ns.db.source == "auto" or ns.db.source == source.key) and source.available() then
            local price, age = source.get(link, itemID)
            if price then
                out[#out + 1] = { price = price, source = source, age = source.tracksAge and age or nil, order = i }
            end
        end
    end
    return out
end

-- The most recently updated first: a price with a known age before one without, the younger first. Ages are whole
-- days, so prices seen the same day keep the list's order.
local function newer(a, b)
    if (a.age ~= nil) ~= (b.age ~= nil) then
        return a.age ~= nil
    end
    if a.age and a.age ~= b.age then
        return a.age < b.age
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
