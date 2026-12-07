-- Where gold goes and where it comes from, play time and experience, per character and day.
--
-- Each change of gold is put in a category: first by a reason given just before it (a quest reward, a flight,
-- a letter sent), then by what is open (a vendor, a trainer, the mailbox). Gold moved between the player's own
-- characters is neither earned nor spent.
--   history.chars[key].ledger[day] = { spent = { cat = copper }, earned = { cat = copper }, played = s, xp = n }
-- The ledger holds the sums. What each bit of spending was for is listed beside it, for the whole account:
--   history.spends = { entries, oldest first }, the last ns.SPENDS_KEPT:
--       { t = when, c = character key, k = category, v = copper, w = what (if known), z = zone, at = who sold it }

local _, ns = ...

local WINDOW = 5            -- seconds a reason waits for its gold
local TICK = 60             -- play time is counted once a minute ...
local MAX_STEP = 90         -- ... and a longer gap (a freeze, a sleep) counts as this much

ns.spendCategories = {
    { key = "repairs", label = "Repairs" },
    { key = "vendor", label = "Vendor purchases" },
    { key = "auction", label = "Auction purchases" },
    { key = "fees", label = "Deposits and postage" },
    { key = "training", label = "Training" },
    { key = "travel", label = "Flights" },
    { key = "mail", label = "Mail and COD" },
    { key = "other", label = "Other" },
    -- last, so that the others keep their colours
    { key = "mounttraining", label = "Mount training" },
}
ns.earnCategories = {
    { key = "loot", label = "Loot" },
    { key = "quests", label = "Quests" },
    { key = "vendor", label = "Vendor sales" },
    { key = "auction", label = "Auction sales" },
    { key = "other", label = "Other" },
}

local function today()
    return date("%Y-%m-%d", time())
end

function ns.LedgerDay(day)
    local ledger = ns.CharData().ledger
    local entry = ledger[day]
    if not entry then
        entry = { spent = {}, earned = {}, played = 0, xp = 0 }
        ledger[day] = entry
    end
    return entry
end

-- What this character earned and spent since logging in, for the panel's net. Kept in memory only.
ns.session = { earned = 0, spent = 0 }

-- What the gold about to be spent is for, said as the player does the thing and used when the gold goes.
local notes = {}
ns.SPENDS_KEPT = 2000

-- amount: what it will cost, when the game says; nil when it doesn't.
function ns.NoteSpend(category, what, amount)
    if what then
        notes[#notes + 1] = { k = category, w = what, amount = amount, t = time() }
    end
end

-- The note for a payment: the one of that price; or several that add up to it; or one whose price wasn't known.
-- A price that doesn't fit is never guessed at.
local function takeNote(category, copper)
    local now, keep, mine, sum, priced = time(), {}, {}, 0, true
    for _, n in ipairs(notes) do
        if now - n.t <= WINDOW then
            keep[#keep + 1] = n
            if n.k == category then
                mine[#mine + 1] = n
                priced = priced and n.amount ~= nil
                sum = sum + (n.amount or 0)
            end
        end
    end
    notes = keep
    local function use(n)
        for i, other in ipairs(notes) do
            if other == n then
                table.remove(notes, i)
                break
            end
        end
        return n.w
    end
    for _, n in ipairs(mine) do
        if n.amount == copper then
            return use(n)
        end
    end
    if #mine > 1 and priced and sum == copper then
        local parts = {}
        for _, n in ipairs(mine) do
            parts[#parts + 1] = use(n)
        end
        return table.concat(parts, ", ")
    end
    for _, n in ipairs(mine) do
        if n.amount == nil then
            return use(n)
        end
    end
end

local function plain(v)
    if v == nil or v == "" or (issecretvalue and issecretvalue(v)) then
        return nil
    end
    return v
end

local AT_NPC = { vendor = true, repairs = true, training = true, mounttraining = true, travel = true }

local function listSpend(category, copper, what)
    local list = ns.history.spends
    list[#list + 1] = { t = time(), c = ns.charKey, k = category, v = copper, w = what or takeNote(category, copper),
        z = ns.Zone(), at = AT_NPC[category] and plain(UnitName and UnitName("npc")) or nil }
    while #list > ns.SPENDS_KEPT do
        table.remove(list, 1)
    end
end

-- The riding skill, by the name the trainer lists it under (English names: "Apprentice Riding", "Horse Riding" ...).
local function isRiding(name)
    return type(name) == "string"
        and (name:find("Riding$") or name:find("Piloting$") or name:find("Horsemanship$")) ~= nil
end

-- Riding bought before it had its own category was noted as training. What the list names is moved over, in the
-- list and in its day's sums.
function ns.SplitMountTraining(data)
    for _, e in ipairs(data.spends) do
        if e.k == "training" and isRiding(e.w) then
            e.k = "mounttraining"
            local char = data.chars[e.c]
            local entry = char and char.ledger and char.ledger[date("%Y-%m-%d", e.t)]
            local copper = entry and math.min(e.v, entry.spent.training or 0) or 0
            if copper > 0 then
                local rest = entry.spent.training - copper
                entry.spent.training = rest > 0 and rest or nil
                entry.spent.mounttraining = (entry.spent.mounttraining or 0) + copper
            end
        end
    end
end

-- Damaged entries are dropped on load.
function ns.LoadSpends(saved)
    local out = {}
    for _, e in ipairs(type(saved) == "table" and saved or {}) do
        if type(e) == "table" and type(e.t) == "number" and type(e.c) == "string" and type(e.k) == "string"
            and type(e.v) == "number" then
            out[#out + 1] = e
        end
    end
    return out
end

-- Where the gold went, as rows for a table. The ledger's sums rule: what the list doesn't account for (spent
-- before purchases were noted, or since dropped from the list) is one row for that day and category, so that the
-- rows always add up to the ring above them.
-- o: allChars, group, seconds (nil = everything). Rows: when, day (set on a day's row), what, category, amount,
-- zone, at, who.
function ns.SpendRows(o, now)
    local since = o.seconds and date("%Y-%m-%d", now - o.seconds + 86400) or ""
    local label = {}
    for _, category in ipairs(ns.spendCategories) do
        label[category.key] = category.label
    end
    local keys = {}
    if o.allChars then
        for key in pairs(ns.history.chars) do
            if ns.IsIncluded(key, o.group) then
                keys[#keys + 1] = key
            end
        end
        table.sort(keys)
    else
        ns.CharData()
        keys[1] = ns.charKey
    end
    local rows, wanted, listed = {}, {}, {}
    for _, key in ipairs(keys) do
        wanted[key] = ns.history.chars[key]
    end
    for i = #ns.history.spends, 1, -1 do
        local e = ns.history.spends[i]
        local char, day = wanted[e.c], date("%Y-%m-%d", e.t)
        if char and day >= since then
            local sum = e.c .. "|" .. day .. "|" .. e.k
            listed[sum] = (listed[sum] or 0) + e.v
            rows[#rows + 1] = { when = e.t, amount = e.v, key = e.k, category = label[e.k] or label.other,
                what = e.w, zone = e.z, at = e.at, who = char.name or "" }
        end
    end
    for _, key in ipairs(keys) do
        local char = wanted[key]
        for day, entry in pairs(char.ledger or {}) do
            if day >= since then
                for category, copper in pairs(entry.spent) do
                    local rest = copper - (listed[key .. "|" .. day .. "|" .. category] or 0)
                    local y, m, d = day:match("^(%d+)%-(%d+)%-(%d+)$")
                    if rest > 0 and y then
                        rows[#rows + 1] = { day = day, amount = rest, key = category,
                            when = time({ year = tonumber(y), month = tonumber(m), day = tonumber(d), hour = 0 }),
                            category = label[category] or label.other, who = char.name or "" }
                    end
                end
            end
        end
    end
    table.sort(rows, function(a, b)
        if a.when ~= b.when then
            return a.when > b.when
        end
        if a.category ~= b.category then
            return a.category < b.category
        end
        return a.who < b.who
    end)
    return rows
end

-- kind: "spent" or "earned". what: what spent gold was for, when the caller knows.
function ns.Book(kind, category, copper, what)
    if copper > 0 then
        ns.session[kind] = ns.session[kind] + copper
    end
    if copper > 0 and ns.db.record then
        local entry = ns.LedgerDay(today())[kind]
        entry[category] = (entry[category] or 0) + copper
        if kind == "spent" then
            listSpend(category, copper, what)
        end
    end
end

-- Damaged days are dropped on load.
function ns.LoadLedger(saved)
    local out = {}
    for day, entry in pairs(type(saved) == "table" and saved or {}) do
        if type(day) == "string" and type(entry) == "table" and type(entry.spent) == "table" and type(entry.earned) == "table" then
            entry.played = type(entry.played) == "number" and entry.played or 0
            entry.xp = type(entry.xp) == "number" and entry.xp or 0
            out[day] = entry
        end
    end
    return out
end

-- Classifying -------------------------------------------------------------------------------------

local reasons, open, lastMoney, lastRepair = {}, {}, nil, nil
local letters = {}          -- the open mailbox's letters with gold: { money, invoice, own }
local gone = {}             -- and those that left it a moment ago: their gold may not have arrived yet
local GONE_FOR = 10

-- r: amount (expected change, nil for any), kind, category, or split = { [category] = copper spent } for one change
-- that pays for several things. The category "transfer" is gold to another of the player's characters.
function ns.Reason(r)
    r.t = time()
    reasons[#reasons + 1] = r
end

local function takeReason(delta)
    local now, keep = time(), {}
    for _, r in ipairs(reasons) do
        if now - r.t <= WINDOW then
            keep[#keep + 1] = r
        end
    end
    reasons = keep
    local kind = delta < 0 and "spent" or "earned"
    for pass = 1, 2 do
        for i, r in ipairs(reasons) do
            if (pass == 1 and r.amount == delta) or (pass == 2 and r.amount == nil and r.kind == kind) then
                return table.remove(reasons, i)
            end
        end
    end
end

local function repairs()
    return GetRepairAllCost and GetRepairAllCost() or 0
end

local function letterKind(own, invoice)
    if own then
        return "transfer"
    end
    return (invoice == "seller" or invoice == "seller_temp_invoice") and "auction" or "mail"
end

local function mailIncome(delta)
    -- a mail addon can empty a letter, and the mailbox update without it, before the gold is reported
    for _, list in ipairs({ gone, letters }) do
        for i, l in ipairs(list) do
            if l.money == delta and (not l.goneAt or time() - l.goneAt <= GONE_FOR) then
                table.remove(list, i)
                return letterKind(l.own, l.invoice)
            end
        end
    end
    return "mail"
end

local function context(delta)
    local now = time()
    if delta < 0 then
        if open.merchant then
            local cost = repairs()
            local repaired = lastRepair and lastRepair - cost == -delta
            lastRepair = cost
            return repaired and "repairs" or "vendor"
        elseif open.trainer then
            return "training"
        elseif open.auction then
            return open.postedAt and now - open.postedAt <= WINDOW and "fees" or "auction"
        elseif open.mail then
            return "mail"
        elseif open.taxiAt and now - open.taxiAt <= 10 then
            return "travel"
        end
        return "other"
    end
    if open.loot then
        return "loot"
    elseif open.merchant then
        return "vendor"
    elseif open.mail then
        return mailIncome(delta)
    end
    return "other"
end

function ns.Classify(delta)
    if delta == 0 then
        return
    end
    local r = takeReason(delta)
    if r and r.split then
        for category, copper in pairs(r.split) do
            if category ~= "transfer" then
                ns.Book("spent", category, copper, r.what and r.what[category])
            end
        end
        return
    end
    local category = r and r.category or context(delta)
    if category ~= "transfer" then
        ns.Book(delta < 0 and "spent" or "earned", category, math.abs(delta))
    end
    if category == "loot" and delta > 0 then
        ns.CheckLootedGold(delta)
        ns.FarmCoin(delta)
    elseif category == "quests" and delta > 0 then
        ns.FarmQuest(delta)
    end
end

function ns.OnMoney()
    local money = GetMoney() or 0
    if lastMoney then
        ns.Classify(money - lastMoney)
    end
    lastMoney = money
end

-- Is a window open where items come and go without being found: a vendor, the auction house, the mailbox,
-- the bank, a trade or a profession?
function ns.Busy()
    return open.merchant or open.auction or open.mail or open.bank or open.trade or open.craft or false
end

-- The open mailbox's letters with gold, so that taking one can be told apart.
function ns.NoteLetters(list)
    local still = {}
    for _, l in ipairs(list) do
        local key = tostring(l.money) .. "|" .. tostring(l.invoice) .. "|" .. tostring(l.own)
        still[key] = (still[key] or 0) + 1
    end
    local now, keep = time(), {}
    for _, l in ipairs(gone) do
        if now - l.goneAt <= GONE_FOR then
            keep[#keep + 1] = l
        end
    end
    for _, l in ipairs(letters) do
        local key = tostring(l.money) .. "|" .. tostring(l.invoice) .. "|" .. tostring(l.own)
        if (still[key] or 0) > 0 then
            still[key] = still[key] - 1
        else
            l.goneAt = now
            keep[#keep + 1] = l
        end
    end
    gone, letters = keep, list
end

-- Gold being taken from a letter: said while the letter is still there to be read, whoever is doing the taking.
function ns.TakingMail(index)
    if not GetInboxHeaderInfo then
        return
    end
    local _, _, sender, subject, money, cod = GetInboxHeaderInfo(index)
    if type(money) ~= "number" or money <= 0 or (cod or 0) > 0 then
        return
    end
    local invoice = GetInboxInvoiceInfo and GetInboxInvoiceInfo(index)
    local own = ns.OwnLetter(sender, subject, money, true)
    ns.Reason({ amount = money, category = letterKind(own, invoice) })
    for i, l in ipairs(letters) do
        if l.money == money and l.invoice == invoice then
            table.remove(letters, i)  -- spoken for
            break
        end
    end
end

-- Play time and experience -------------------------------------------------------------------------

local lastTick, lastXP, lastLevel, lastMax

function ns.TickPlayed()
    local now = time()
    if lastTick and now > lastTick then
        local entry = ns.LedgerDay(today())
        local step = math.min(now - lastTick, MAX_STEP)
        entry.played = entry.played + step
        ns.FarmTime(step)
    end
    lastTick = now
end

function ns.OnXP()
    local xp, level, max = UnitXP("player") or 0, UnitLevel("player") or 1, UnitXPMax("player") or 0
    if lastXP then
        local gained = level > lastLevel and (lastMax - lastXP) + xp or xp - lastXP
        if gained > 0 then
            local entry = ns.LedgerDay(today())
            entry.xp = entry.xp + gained
        end
    end
    lastXP, lastLevel, lastMax = xp, level, max
    local char = ns.CharData()
    char.level = level
end

-- Sums -------------------------------------------------------------------------------------------

-- Totals over the last seconds (nil for everything) for some characters' ledgers.
function ns.LedgerTotals(ledgers, seconds, now)
    local since = seconds and date("%Y-%m-%d", now - seconds + 86400) or ""
    local out = { spent = {}, earned = {}, spentTotal = 0, earnedTotal = 0, played = 0, xp = 0 }
    for _, ledger in ipairs(ledgers) do
        for day, entry in pairs(ledger) do
            if day >= since then
                for _, kind in ipairs({ "spent", "earned" }) do
                    for category, copper in pairs(entry[kind]) do
                        out[kind][category] = (out[kind][category] or 0) + copper
                        out[kind .. "Total"] = out[kind .. "Total"] + copper
                    end
                end
                out.played, out.xp = out.played + entry.played, out.xp + entry.xp
            end
        end
    end
    local hours = out.played / 3600
    out.net = out.earnedTotal - out.spentTotal
    out.perHour = hours >= 0.05 and out.net / hours or nil
    out.xpPerHour = hours >= 0.05 and out.xp / hours or nil
    return out
end

-- A character's ledger as the menu counts it. What is stored stays as it was noted; what is shown differs in two ways.
-- Gold that came by mail is not earned: a letter doesn't say how its gold was made, and most is the player's own.
-- Auction takings come from the sale letters, by who sold and the day of the sale, which are certain however the gold
-- was collected or passed on.
function ns.CountedLedger(char)
    local out = {}
    for day, entry in pairs(char.ledger or {}) do
        local earned = {}
        for category, copper in pairs(entry.earned) do
            if category ~= "mail" and category ~= "auction" then
                earned[category] = copper
            end
        end
        out[day] = { spent = entry.spent, earned = earned, played = entry.played, xp = entry.xp }
    end
    for day, items in pairs(char.sales or {}) do
        local takings = 0
        for _, sale in pairs(items) do
            takings = takings + (sale.ac or 0)
        end
        if takings > 0 then
            out[day] = out[day] or { spent = {}, earned = {}, played = 0, xp = 0 }
            out[day].earned.auction = takings
        end
    end
    return out
end

-- The counted ledgers of this character, or of the group's ticked ones.
function ns.Ledgers(allChars, group)
    if not allChars then
        return { ns.CountedLedger(ns.CharData()) }
    end
    local list = {}
    for key, char in pairs(ns.history.chars) do
        if ns.IsIncluded(key, group) then
            list[#list + 1] = ns.CountedLedger(char)
        end
    end
    return list
end

-- What was bought -----------------------------------------------------------------------------------

local function several(name, n)
    if not name then
        return nil
    end
    return (n or 1) > 1 and (name .. " x" .. n) or name
end

local function itemName(id)
    local get = C_Item and C_Item.GetItemNameByID
    return plain(get and id and get(id))
end

local function boughtFromVendor(index, quantity)
    local info = C_MerchantFrame and C_MerchantFrame.GetItemInfo and C_MerchantFrame.GetItemInfo(index)
    local name, price, stack
    if info then
        name, price, stack = info.name, info.price, info.stackCount
    elseif GetMerchantItemInfo then
        local _
        name, _, price, stack = GetMerchantItemInfo(index)
    end
    local n = quantity or stack or 1
    local cost = price and math.floor(price * n / math.max(stack or 1, 1)) or nil
    local link = GetMerchantItemLink and GetMerchantItemLink(index)
    ns.NoteSpend("vendor", several(plain(link) or plain(name), n), cost)
end

local function boughtBack(index)
    if not GetBuybackItemInfo then
        return
    end
    local name, _, price, n = GetBuybackItemInfo(index)
    local link = GetBuybackItemLink and GetBuybackItemLink(index)
    name = several(plain(link) or plain(name), n)
    ns.NoteSpend("vendor", name and ("Bought back " .. name), price)
end

local function trained(index)
    local name = plain(GetTrainerServiceInfo and GetTrainerServiceInfo(index))
    local category = isRiding(name) and "mounttraining" or "training"
    ns.Reason({ kind = "spent", category = category })
    ns.NoteSpend(category, name, GetTrainerServiceCost and (GetTrainerServiceCost(index)) or nil)
end

local function flew(index)
    local name = plain(TaxiNodeName and TaxiNodeName(index))
    ns.NoteSpend("travel", name and ("Flight to " .. name), TaxiNodeCost and TaxiNodeCost(index) or nil)
end

local function bid(auctionID, amount)
    local get = C_AuctionHouse and C_AuctionHouse.GetAuctionInfoByID
    local info = get and get(auctionID)
    ns.NoteSpend("auction", info and info.itemKey and itemName(info.itemKey.itemID), amount)
end

local function boughtCommodity(itemID, quantity)
    ns.NoteSpend("auction", several(itemName(itemID), quantity))
end

local function posted(location, _, quantity)
    local name
    if C_Item and C_Item.GetItemName and location then
        local ok, found = pcall(C_Item.GetItemName, location)
        name = ok and plain(found) or nil
    end
    name = several(name, quantity)
    ns.NoteSpend("fees", name and ("Deposit to list " .. name))
end

-- Cash on delivery is paid when the item is taken.
local function paidOnDelivery(index)
    if not GetInboxHeaderInfo then
        return
    end
    local _, _, sender, _, _, cod = GetInboxHeaderInfo(index)
    if type(cod) == "number" and cod > 0 then
        sender = plain(sender)
        ns.NoteSpend("mail", "Cash on delivery" .. (sender and (" to " .. sender) or ""), cod)
    end
end

-- Events ------------------------------------------------------------------------------------------

local function hook(owner, name, func)
    if owner and type(owner[name]) == "function" then
        if owner == _G then
            hooksecurefunc(name, func)
        else
            hooksecurefunc(owner, name, func)
        end
    end
end

function ns.StartLedger()
    lastMoney, lastRepair = GetMoney() or 0, repairs()
    ns.OnXP()
    ns.TickPlayed()
    if C_Timer.NewTicker then
        C_Timer.NewTicker(TICK, ns.TickPlayed)
    end
    hook(_G, "TakeTaxiNode", function(index)
        open.taxiAt = time()
        ns.Reason({ kind = "spent", category = "travel" })
        flew(index)
    end)
    hook(_G, "BuyMerchantItem", boughtFromVendor)
    hook(_G, "BuybackItem", boughtBack)
    hook(_G, "BuyTrainerService", trained)
    hook(_G, "TakeInboxItem", paidOnDelivery)
    hook(_G, "TakeInboxItem", ns.TakingItems)
    hook(_G, "AutoLootMailItem", function(index)
        ns.TakingItems(index)
        ns.TakingGold(index)
    end)
    hook(_G, "TakeInboxMoney", ns.TakingGold)
    hook(_G, "AutoLootMailItem", paidOnDelivery)
    hook(C_AuctionHouse, "PlaceBid", bid)
    hook(C_AuctionHouse, "ConfirmCommoditiesPurchase", boughtCommodity)
    hook(_G, "RepairAllItems", function() ns.Reason({ kind = "spent", category = "repairs" }) end)
    hook(C_AuctionHouse, "PostItem", function(...) open.postedAt = time() posted(...) end)
    hook(C_AuctionHouse, "PostCommodity", function(...) open.postedAt = time() posted(...) end)
    hook(C_AuctionHouse, "CancelAuction", function()
        ns.Reason({ kind = "spent", category = "fees" })
        ns.NoteSpend("fees", "Cancelled an auction")
    end)
    hook(_G, "TakeInboxMoney", ns.TakingMail)
    hook(_G, "AutoLootMailItem", ns.TakingMail)
    hook(_G, "SendMail", function(recipient)
        local postage = GetSendMailPrice and GetSendMailPrice() or 0
        local gold = GetSendMailMoney and GetSendMailMoney() or 0
        local own = ns.OwnCharacter(recipient) ~= nil
        local to = plain(recipient)
        ns.Reason({ amount = -(postage + gold), split = { fees = postage, [own and "transfer" or "mail"] = gold },
            what = to and { fees = "Postage, letter to " .. to, mail = "Gold sent to " .. to } or nil })
    end)
end

local events = {
    PLAYER_MONEY = function() ns.OnMoney() end,
    QUEST_TURNED_IN = function(_, _, money)
        if type(money) == "number" and money > 0 then
            ns.Reason({ amount = money, category = "quests" })
        end
    end,
    CHAT_MSG_MONEY = function() ns.Reason({ kind = "earned", category = "loot" }) end,
    PLAYER_XP_UPDATE = function() ns.OnXP() end,
    PLAYER_LEVEL_UP = function() ns.OnXP() end,
    MERCHANT_SHOW = function() open.merchant = true lastRepair = repairs() end,
    MERCHANT_CLOSED = function() open.merchant = nil end,
    UPDATE_INVENTORY_DURABILITY = function() if not open.merchant then lastRepair = repairs() end end,
    TRAINER_SHOW = function() open.trainer = true end,
    TRAINER_CLOSED = function() open.trainer = nil end,
    AUCTION_HOUSE_SHOW = function() open.auction = true end,
    AUCTION_HOUSE_CLOSED = function() open.auction = nil end,
    AUCTION_HOUSE_AUCTION_CREATED = function() open.postedAt = time() end,
    MAIL_SHOW = function() open.mail = true end,
    MAIL_CLOSED = function() open.mail = nil end,
    BANKFRAME_OPENED = function() open.bank = true end,
    BANKFRAME_CLOSED = function() open.bank = nil end,
    TRADE_SHOW = function() open.trade = true end,
    TRADE_CLOSED = function() open.trade = nil end,
    TRADE_SKILL_SHOW = function() open.craft = true end,
    TRADE_SKILL_CLOSE = function() open.craft = nil end,
    LOOT_OPENED = function() open.loot = true end,
    LOOT_CLOSED = function() open.loot = nil end,
    TAXIMAP_CLOSED = function() open.taxiAt = time() end,
}

local frame = CreateFrame("Frame")
ns.ledgerFrame = frame
frame:SetScript("OnEvent", ns.Guard(function(_, event, ...)
    if ns.charKey then
        events[event](...)
    end
end))
for event in pairs(events) do
    pcall(frame.RegisterEvent, frame, event)
end
