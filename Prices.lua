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

-- Auctioneer's market value is a figure worked out over many scans. What counts here is the latest: the lowest
-- buyout each among the auctions its last scan of the item saw. Auctioneer goes through all it has saved for each
-- item asked about, so an answer is kept until it saves something new.
local lows, lowsAsOf = {}, nil

-- The lowest buyout each and when it was seen; nil when no listing with a buyout is saved, or none can be asked
-- for: an item with a random ending that the listings can't be told apart by.
local function auctioneerLow(link, itemID)
    local api, const = AucAdvanced.API, AucAdvanced.Const
    itemID = itemID or (type(link) == "string" and tonumber(link:match("item:(%d+)")))
    if not (itemID and api.QueryImage and const) then
        return nil
    end
    local suffix
    if suffixed(link, itemID) then
        local ok, _, _, ending = pcall(AucAdvanced.DecodeLink, link)
        if not ok or type(ending) ~= "number" or ending == 0 then
            return nil
        end
        suffix = ending
    end
    local stats = AucAdvanced.Scan and AucAdvanced.Scan.GetScanStats
    local ok, found = pcall(stats or error)
    local asOf = ok and type(found) == "table" and (found.ImageUpdated or found.LastScan) or nil
    if asOf ~= lowsAsOf then
        lows, lowsAsOf = {}, asOf
    end
    local key = itemID .. ":" .. (suffix or 0)
    local low = asOf and lows[key]
    if low == nil or not asOf then
        local fine, best = pcall(function()
            local best
            for _, auction in ipairs(api.QueryImage({ itemId = itemID, suffix = suffix }) or {}) do
                local buyout, count = auction[const.BUYOUT], auction[const.COUNT]
                if type(buyout) == "number" and buyout > 0 and type(count) == "number" and count > 0 then
                    local each, seenAt = math.ceil(buyout / count), tonumber(auction[const.TIME])
                    if not best or each < best.each then
                        best = { each = each, at = seenAt }
                    elseif each == best.each and seenAt and seenAt > (best.at or 0) then
                        best.at = seenAt
                    end
                end
            end
            return best or false
        end)
        if not fine then
            return nil
        end
        low = best
        lows[key] = low
    end
    if low then
        return low.each, low.at
    end
end

-- get(link, itemID) returns a price per unit in copper, the age in days when the source tracks it, and the
-- moment it was seen when that is known.
-- tracksAge: the addon records when it saw each price. A price counts however old it is.
ns.sources = {
    {
        key = "auctionator", label = "Auctionator", tracksAge = true,
        -- When it last saved a price, as noted here; before any was noted, when it says its last scan began.
        lastScan = function()
            local at = ns.history and tonumber(ns.history.auctionatorAt)
            if not at and ns.history and next(ns.history.priceTimes or {}) then  -- noted before this was kept apart
                for _, seen in pairs(ns.history.priceTimes) do
                    at = math.max(at or 0, seen)
                end
                ns.history.auctionatorAt = at
            end
            if at then
                return at
            end
            local state = Auctionator.SavedState
            for _, field in ipairs({ "TimeOfLastBrowseScan", "TimeOfLastReplicateScan", "TimeOfLastGetAllScan" }) do
                local began = state and tonumber(state[field])
                if began then
                    at = math.max(at or 0, began)
                end
            end
            return at
        end,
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
        -- when its last scan of the auction house ended, as it keeps count itself
        lastScan = function()
            local stats = AucAdvanced.Scan and AucAdvanced.Scan.GetScanStats
            if not stats then
                return nil
            end
            local ok, found = pcall(stats)
            local at = ok and type(found) == "table" and found.LastScan
            return type(at) == "number" and at or nil
        end,
        available = function() return AucAdvanced and AucAdvanced.API and AucAdvanced.API.GetMarketValue ~= nil end,
        get = function(link, itemID)
            local each, at = auctioneerLow(link, itemID)
            if each then
                local age = at and math.max(0, math.floor((time() - at) / 86400)) or nil
                return each, age, at
            end
            return number(pcall(AucAdvanced.API.GetMarketValue, link))  -- nothing listed: its market value
        end,
    },
    {
        -- Daylight UI's Auction House module publishes what it has seen (API 1.15): a price per item and the
        -- server time it was last seen. Absent while that module is off. Asked by item id it answers for the plain
        -- item, which for one with random endings is the cheapest of them all. So an ending is asked for by its
        -- link; Daylight UI falls back to that same plain price when it can't tell which ending a link is, and
        -- that answer is not taken.
        key = "daylight", label = "Daylight UI", tracksAge = true,
        lastScan = function()
            local scanned = DaylightUI.AuctionPrices.ScannedAt
            if type(scanned) ~= "function" then
                return nil
            end
            local ok, at = pcall(scanned)
            if ok and type(at) == "number" then
                local now = GetServerTime and GetServerTime() or time()
                return time() - math.max(0, now - at)  -- by this computer's clock
            end
        end,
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
            -- Its Item gives a usual price once a sighting is some hours old; Shown gives the last one seen,
            -- however old, which is what counts here. Item is asked where Shown has nothing or isn't there.
            local prices = DaylightUI.AuctionPrices
            local function look(what)
                if type(prices.Shown) == "function" then
                    local ok, price, seenAt = pcall(prices.Shown, what)
                    if ok and type(price) == "number" then
                        return ok, price, seenAt
                    end
                end
                return pcall(prices.Item, what)
            end
            local ok, price, seenAt = look(own and link or itemID)
            price = number(ok, price)
            if not price then
                return nil
            end
            if own then
                local plainOk, plain, plainAt = look(itemID)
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

-- Prices come from one addon: the one chosen in the settings. By default, and when the chosen one isn't there,
-- the one that saved auction prices most recently. Where none can say when, or two say the same moment, the order
-- below decides: Daylight UI (there only with its Auction House module on), then Auctioneer, then the others.
local DEFAULTS = { "daylight", "auctioneer", "auctionator", "tsm" }

local function sourceNamed(key)
    for _, source in ipairs(ns.sources) do
        if source.key == key then
            return source
        end
    end
end

function ns.DefaultSource()
    local best, bestAt
    for _, key in ipairs(DEFAULTS) do
        local source = sourceNamed(key)
        if source.available() then
            local at = source.lastScan and source.lastScan() or nil
            if not best or at and (not bestAt or at > bestAt) then
                best, bestAt = source, at
            end
        end
    end
    return best
end

function ns.SourceInUse()
    local chosen = sourceNamed(ns.db.source)
    if chosen and chosen.available() then
        return chosen
    end
    return ns.DefaultSource()
end

-- The addon in use keeps ages: the scan reminder has something to go by.
function ns.AgeSource()
    local source = ns.SourceInUse()
    return source and source.tracksAge and source or nil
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
                ns.history.auctionatorAt = time()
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

-- The price of an item by the addon in use, nil when it has none: { price, source, age, at }. The last price it
-- has counts, however old: the age is only told. at: the moment it was seen, where known.
function ns.PriceQuote(link, itemID)
    local source = ns.SourceInUse()
    if not source then
        return nil
    end
    local price, age, at = source.get(link, itemID)
    if not price then
        return nil
    end
    return { price = price, source = source, age = age, at = age and at or nil }
end

-- Price per unit, the source it came from, and its age in days where known.
function ns.AuctionPrice(link, itemID)
    local quote = ns.PriceQuote(link, itemID)
    if quote then
        return quote.price, quote.source, quote.age
    end
end

function ns.Ago(seconds)
    local function some(n, unit)
        return ("%d %s%s ago"):format(n, unit, n == 1 and "" or "s")
    end
    if seconds < 60 then
        return "just now"
    elseif seconds < 3600 then
        return math.floor(seconds / 60) .. " min ago"
    elseif seconds < 86400 then
        return some(math.floor(seconds / 3600), "hour")
    end
    return some(math.floor(seconds / 86400), "day")
end

local function seen(quote)
    if quote.at then
        return ns.Ago(math.max(0, time() - quote.at))
    elseif quote.age then
        local days = math.floor(quote.age)
        return days == 0 and "today" or days == 1 and "1 day ago" or days .. " days ago"
    end
    return "age unknown"
end

-- When the addon in use last scanned (nil when it doesn't tell), and that addon (nil when there is none).
function ns.LastPriceScan()
    local source = ns.SourceInUse()
    return source and source.lastScan and source.lastScan() or nil, source
end

local function times(n)
    return ("%g"):format(n)
end

-- Why a stack is in its section, as lines for its tooltip: each { text, "price" | "used" | "why" }. row: as from
-- ns.Sections.
function ns.PriceLines(row)
    local s, out = ns.db, {}
    local function add(words, kind)
        out[#out + 1] = { words, kind or "why" }
    end
    local function money(copper)
        return ns.FormatMoney(copper, ns.MoneyStyle(), false)
    end
    local vendor = row.vendorValue or 0
    local auctionable = s.mode ~= "vendor" and not row.noAuction
    local quote = auctionable and ns.PriceQuote(row.link, row.itemID) or nil
    if quote then
        add(("%s: %s each, %s"):format(quote.source.label, money(quote.price), seen(quote)), "used")
    end
    local net = quote and math.floor(quote.price * row.count * (100 - s.reduction) / 100)
    if net then
        add(("This stack at auction, less %s%%: %s"):format(times(s.reduction), money(net)), "price")
    end
    add("This stack at a vendor: " .. money(vendor), "price")
    local each = vendor / math.max(1, row.count)
    if ns.IsKept(row.itemID) then
        add("Kept: not counted anywhere.")
    elseif row.step then
        add("Held for your RestedXP guide, step " .. row.step .. ".")
    elseif s.sorted[row.itemID] then
        add("Here because you put it here.")
    elseif s.mode == "vendor" then
        add("Vendor: only vendor prices are in use.")
    elseif row.noAuction then
        add("Vendor: it can't be auctioned." .. (row.soulbound and " |cffe0574aSoulbound|r" or ""))
    elseif row.quality == 0 then
        add("Vendor: grey junk always is.")
    elseif not quote then
        add("Vendor: no auction price was found.")
    elseif s.maxMultiple > 0 and each > 0 and quote.price > each * s.maxMultiple then
        add(("Vendor: the auction price is over %s times the vendor's."):format(times(s.maxMultiple)))
    elseif s.mode == "auction" then
        add("Auction: auction prices are set to come first.")
    elseif net <= vendor then
        add("Vendor: it pays at least as much as the auction would.")
    elseif s.minGain > 0 and vendor > 0 and net - vendor < s.minGain then
        add(("Vendor: the auction earns %s more, under your minimum of %s."):format(money(net - vendor),
            money(s.minGain)))
    else
        add(("Auction: it earns %s more than a vendor."):format(money(net - vendor)))
    end
    return out
end

-- How many days ago the item's price was seen, nil when the addon in use has no date for it.
function ns.ItemAge(link, itemID)
    local quote = ns.PriceQuote(link, itemID)
    return quote and quote.age or nil
end
