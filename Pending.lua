-- Gold still on its way: this character's listed auctions, and auction gold waiting in the mail.
--
-- The game only tells this while the auction house or mailbox is open, so the last look is remembered.
-- A sale moves through three places: the auction list, a "sold" entry there, and a letter. It must be
-- counted in exactly one of them:
--   the mailbox is trusted for every letter in it, and
--   each letter not seen before takes the units it sold out of the remembered auctions.
-- A listing counts as what it is expected to sell for until something says otherwise: a sale letter, a look at
-- the auction list, or a letter bringing the item back unsold, from when it counts as the item it is again.

local _, ns = ...

local MAIL_DAYS = 30        -- how long auction letters are kept
local HOUSE_CUT = 5         -- percent, for sales whose letter has not been seen
local ASK_AFTER = 3         -- seconds to let other addons ask for the list first
local ATTACHMENTS = 16      -- the most items one letter holds

function ns.LoadPending(saved)
    local char = type(saved) == "table" and saved or {}
    for _, key in ipairs({ "auctions", "letters", "returns" }) do
        if type(char[key]) ~= "table" then
            char[key] = {}
        end
    end
    char.panelAll = char.panelAll == true
    char.panelOwn = nil  -- before 0.9 the panel added up by default
    if type(char.mail) ~= "number" then
        char.mail = 0
    end
    return char
end

local function itemName(auction)
    return auction.name or auction.itemID and C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(auction.itemID)
end

-- Auctions -----------------------------------------------------------------------------------------

-- Replaces the remembered list with what the game shows now. A sold auction counts only if it was
-- known before it sold: an older one may have been paid out already.
function ns.ReadOwned()
    local api = C_AuctionHouse
    local sold = Enum and Enum.AuctionStatus and Enum.AuctionStatus.Sold or 1
    local old, new = ns.char.auctions, {}
    for i = 1, api.GetNumOwnedAuctions() or 0 do
        local info = api.GetOwnedAuctionInfo(i)
        local price = info and (info.buyoutAmount or info.bidAmount)
        if info and info.auctionID and type(price) == "number" and price > 0 then
            local isSold = info.status == sold
            local qty = info.quantity or 1
            local known = old[info.auctionID]
            if info.itemLink and info.itemKey then
                ns.NoteLink(info.itemLink, info.itemKey.itemID)
            end
            if not isSold then
                -- An active auction's price is for one unit.
                new[info.auctionID] = {
                    itemID = info.itemKey and info.itemKey.itemID,
                    name = info.itemLink and info.itemLink:match("|h%[(.-)%]|h") or known and known.name,
                    qty = qty, total = price * qty,
                }
            elseif known then
                known.sold = true
                if not known.touched then
                    known.total, known.qty = price, qty  -- a sold auction's price is the whole sale
                end
                new[info.auctionID] = known
            end
        end
    end
    ns.char.auctions = new
    ns.char.readAt = time()
    ns.QueueRefresh()
end

-- Mail ---------------------------------------------------------------------------------------------

local function sameItem(auction, name)
    local own = itemName(auction)
    return own ~= nil and (own == name or name:sub(1, #own + 1) == own .. " ")  -- "... of the Owl"
end

-- A letter says this many units of an item sold: they are no longer on auction. Sold entries go first.
-- A letter older than the last look at the auctions is already missing from the active ones.
function ns.TakeSold(name, count, beforeLook)
    local ids = {}
    for id, auction in pairs(ns.char.auctions) do
        if not auction.taken and sameItem(auction, name) and (auction.sold or not beforeLook) then
            ids[#ids + 1] = id
        end
    end
    table.sort(ids, function(a, b)
        local x, y = ns.char.auctions[a], ns.char.auctions[b]
        if (x.sold or false) ~= (y.sold or false) then
            return x.sold == true
        end
        return a < b
    end)
    for _, id in ipairs(ids) do
        if count <= 0 then
            return
        end
        local auction = ns.char.auctions[id]
        local units = math.min(count, auction.qty)
        auction.total = auction.total * (auction.qty - units) / auction.qty
        auction.qty = auction.qty - units
        auction.touched = true
        auction.taken = auction.qty == 0 or nil
        count = count - units
    end
end

-- Unsold -------------------------------------------------------------------------------------------

-- The game's own subjects for the letters that bring an auction back, in the player's language, as patterns.
local function returnPatterns()
    local out = {}
    for _, subject in ipairs({ AUCTION_EXPIRED_MAIL_SUBJECT, AUCTION_REMOVED_MAIL_SUBJECT }) do
        if type(subject) == "string" and subject:find("%s", 1, true) then
            local safe = subject:gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0")
            out[#out + 1] = "^" .. safe:gsub("%%%%s", ".+") .. "$"
        end
    end
    return out
end

-- This many units of an item came back: they are no longer on auction. Sold entries are never among them. One
-- of the same name goes first, so that of two items alike but for their ending the right one goes.
function ns.TakeReturned(itemID, name, count)
    local ids = {}
    for id, auction in pairs(ns.char.auctions) do
        if not auction.taken and not auction.sold and auction.itemID == itemID then
            ids[#ids + 1] = id
        end
    end
    table.sort(ids, function(a, b)
        local x, y = ns.char.auctions[a], ns.char.auctions[b]
        if (x.name == name) ~= (y.name == name) then
            return x.name == name
        end
        if (x.qty == count) ~= (y.qty == count) then
            return x.qty == count
        end
        return a < b
    end)
    for _, id in ipairs(ids) do
        if count <= 0 then
            return
        end
        local auction = ns.char.auctions[id]
        local units = math.min(count, auction.qty)
        auction.total = auction.total * (auction.qty - units) / auction.qty
        auction.qty = auction.qty - units
        auction.touched = true
        auction.taken = auction.qty == 0 or nil
        count = count - units
    end
end

-- Each return letter not seen before, once. A letter older than the last look at the auctions is already
-- missing from them.
local function readReturns()
    local patterns, found, seen = returnPatterns(), {}, {}
    for i = 1, #patterns > 0 and GetInboxNumItems() or 0 do
        local _, _, _, subject = GetInboxHeaderInfo(i)
        local daysLeft = select(7, GetInboxHeaderInfo(i))
        local back = false
        for _, pattern in ipairs(patterns) do
            back = back or (type(subject) == "string" and not (issecretvalue and issecretvalue(subject))
                and subject:find(pattern) ~= nil)
        end
        if back and not GetInboxInvoiceInfo(i) then
            for slot = 1, ATTACHMENTS do
                local name, itemID, _, count = GetInboxItem(i, slot)
                if itemID then
                    count = count and count > 0 and count or 1
                    local key = subject .. "|" .. itemID .. "|" .. count
                    found[key] = (found[key] or 0) + 1
                    seen[key] = seen[key] or {}
                    table.insert(seen[key], { name = name, itemID = itemID, count = count, daysLeft = daysLeft or MAIL_DAYS })
                end
            end
        end
    end
    for key, n in pairs(found) do
        table.sort(seen[key], function(a, b) return a.daysLeft > b.daysLeft end)  -- newest first
        for i = 1, n - (ns.char.returns[key] or 0) do
            local back = seen[key][i]
            local sentAt = math.min(time(), time() - (MAIL_DAYS - back.daysLeft) * 86400)
            if not (ns.char.readAt and sentAt < ns.char.readAt) then
                ns.TakeReturned(back.itemID, back.name, back.count)
            end
        end
    end
    ns.char.returns = found
end

function ns.ReadMail()
    local gold, letters, seen = 0, {}, {}
    for i = 1, GetInboxNumItems() or 0 do
        local kind, name, _, bid, _, deposit, cut, _, _, _, count = GetInboxInvoiceInfo(i)
        if (kind == "seller" or kind == "seller_temp_invoice") and type(name) == "string" then
            bid, deposit, cut, count = bid or 0, deposit or 0, cut or 0, count and count > 0 and count or 1
            local money = select(5, GetInboxHeaderInfo(i)) or 0
            local daysLeft = select(7, GetInboxHeaderInfo(i))
            if kind == "seller" then
                gold = gold + money
            else
                gold = gold + math.max(0, bid + deposit - cut)  -- sold, gold arrives later
            end
            if kind ~= "seller" or money > 0 then
                local key = name .. "|" .. bid .. "|" .. count
                letters[key] = (letters[key] or 0) + 1
                seen[key] = seen[key] or {}
                table.insert(seen[key], { name = name, count = count, net = bid - cut, daysLeft = daysLeft or MAIL_DAYS })
            end
        end
    end
    for key, n in pairs(letters) do
        local fresh = n - (ns.char.letters[key] or 0)
        table.sort(seen[key], function(a, b) return a.daysLeft > b.daysLeft end)  -- newest first
        for i = 1, fresh do
            local letter = seen[key][i]
            local sentAt = math.min(time(), time() - (MAIL_DAYS - letter.daysLeft) * 86400)
            ns.RecordSale("a", letter.name, letter.count, letter.net, sentAt)
            ns.TakeSold(letter.name, letter.count, ns.char.readAt ~= nil and sentAt < ns.char.readAt)
        end
    end
    readReturns()
    ns.char.letters, ns.char.mail, ns.char.mailAt = letters, gold, time()
    ns.boxUnknown = ns.ReadBox()
    ns.QueueRefresh()
end

-- The amount --------------------------------------------------------------------------------------

-- Copper still to come: listed (after the reduction), sold but unseen in the mail, and mail.
function ns.Pending(s)
    local listed, sold, count = 0, 0, 0
    for _, auction in pairs(ns.char.auctions) do
        if auction.sold then
            sold = sold + auction.total * (100 - HOUSE_CUT) / 100
        elseif not auction.taken then
            listed = listed + auction.total * (100 - s.reduction) / 100
            count = count + 1
        end
    end
    local out = { listed = math.floor(listed), sold = math.floor(sold), mail = ns.char.mail, count = count }
    out.total = out.listed + out.sold + out.mail
    return out
end

-- Asking the game ----------------------------------------------------------------------------------

local houseOpen, mailOpen, asking = false, false, false

local function ask()
    if asking or not ns.db.askAuctions then
        return
    end
    asking = true
    C_Timer.After(ASK_AFTER, function()
        asking = false
        local api = C_AuctionHouse
        local ready = not api.IsThrottledMessageSystemReady or api.IsThrottledMessageSystemReady()
        if houseOpen and ready and api.QueryOwnedAuctions then
            api.QueryOwnedAuctions({})
        end
    end)
end

-- Reading the mail looks prices up, and a price addon may ask for an item's data while doing so. The game can
-- answer "item loaded" before that call returns, so a read must never start from inside a read, and news of
-- loaded items is acted on a moment later, once for however many came. (Reading straight from that news ran into
-- itself until the game gave up with "C stack overflow".)
local RELOOK = 0.5
local reading, relook = false, false

local function readMail()
    if reading then
        return
    end
    reading = true
    local ok, err = pcall(ns.ReadMail)
    reading = false  -- also after an error, or the mail would never be read again
    if not ok then
        error(err, 0)
    end
end

local events = {
    AUCTION_HOUSE_SHOW = function()
        houseOpen = true
        ask()
    end,
    AUCTION_HOUSE_CLOSED = function() houseOpen = false end,
    OWNED_AUCTIONS_UPDATED = function()
        if houseOpen then
            ns.ReadOwned()
        end
    end,
    AUCTION_HOUSE_AUCTION_CREATED = function() ask() end,
    AUCTION_CANCELED = function() ask() end,
    MAIL_SHOW = function() mailOpen = true end,
    MAIL_CLOSED = function() mailOpen = false end,
    MAIL_INBOX_UPDATE = function()
        if mailOpen then
            readMail()
        end
    end,
    ITEM_DATA_LOAD_RESULT = function()
        if mailOpen and ns.boxUnknown and not reading and not relook then
            relook = true
            C_Timer.After(RELOOK, function()
                relook = false
                if mailOpen and ns.boxUnknown then
                    readMail()
                end
            end)
        end
    end,
}

local frame = CreateFrame("Frame")
ns.pendingFrame = frame
frame:SetScript("OnEvent", ns.Guard(function(_, event)
    if ns.char then
        events[event]()
    end
end))
if C_AuctionHouse and C_AuctionHouse.GetOwnedAuctionInfo then
    for event in pairs(events) do
        pcall(frame.RegisterEvent, frame, event)
    end
end
