-- Where gold goes and where it comes from, play time and experience, per character and day.
--
-- Each change of gold is put in a category: first by a reason given just before it (a quest reward, a flight,
-- a letter sent), then by what is open (a vendor, a trainer, the mailbox). Gold moved between the player's own
-- characters is neither earned nor spent.
--   history.chars[key].ledger[day] = { spent = { cat = copper }, earned = { cat = copper }, played = s, xp = n }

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
}
ns.earnCategories = {
    { key = "loot", label = "Loot" },
    { key = "quests", label = "Quests" },
    { key = "vendor", label = "Vendor sales" },
    { key = "auction", label = "Auction sales" },
    { key = "mail", label = "Mail from others" },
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

-- kind: "spent" or "earned".
function ns.Book(kind, category, copper)
    if copper > 0 then
        ns.session[kind] = ns.session[kind] + copper
    end
    if copper > 0 and ns.db.record then
        local entry = ns.LedgerDay(today())[kind]
        entry[category] = (entry[category] or 0) + copper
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

local function mailIncome(delta)
    for i, l in ipairs(letters) do
        if l.money == delta then
            table.remove(letters, i)
            if l.own then
                return "transfer"
            end
            return (l.invoice == "seller" or l.invoice == "seller_temp_invoice") and "auction" or "mail"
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
                ns.Book("spent", category, copper)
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
    letters = list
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

function ns.Ledgers(allChars, group)
    if not allChars then
        return { ns.CharData().ledger }
    end
    local list = {}
    for key, char in pairs(ns.history.chars) do
        if ns.IsIncluded(key, group) then
            list[#list + 1] = char.ledger
        end
    end
    return list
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
    hook(_G, "TakeTaxiNode", function() open.taxiAt = time() ns.Reason({ kind = "spent", category = "travel" }) end)
    hook(_G, "RepairAllItems", function() ns.Reason({ kind = "spent", category = "repairs" }) end)
    hook(_G, "BuyTrainerService", function() ns.Reason({ kind = "spent", category = "training" }) end)
    hook(C_AuctionHouse, "PostItem", function() open.postedAt = time() end)
    hook(C_AuctionHouse, "PostCommodity", function() open.postedAt = time() end)
    hook(C_AuctionHouse, "CancelAuction", function() ns.Reason({ kind = "spent", category = "fees" }) end)
    hook(_G, "SendMail", function(recipient)
        local postage = GetSendMailPrice and GetSendMailPrice() or 0
        local gold = GetSendMailMoney and GetSendMailMoney() or 0
        local own = ns.OwnCharacter(recipient) ~= nil
        ns.Reason({ amount = -(postage + gold), split = { fees = postage, [own and "transfer" or "mail"] = gold } })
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
frame:SetScript("OnEvent", function(_, event, ...)
    if ns.charKey then
        events[event](...)
    end
end)
for event in pairs(events) do
    pcall(frame.RegisterEvent, frame, event)
end
