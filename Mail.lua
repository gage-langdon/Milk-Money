-- Gold and items in the mail.
--
-- box: what lay in a character's mailbox when it was last opened, apart from auction gold (see Pending.lua).
-- transit: letters sent to another of the player's own characters that its mailbox has not shown yet.
-- A letter is in one or the other: when the mailbox is opened, the letters it shows leave transit.
-- What is taken out leaves the box as soon as it is seen to arrive, in the bags or the purse: the mailbox can be
-- closed before it says that it changed, and what was taken must not be counted twice.

local _, ns = ...

local DAY = 86400
local MAIL_DAYS = 30
local ARRIVES_WITHIN = 2 * 3600   -- a letter still not there by then was collected without being noticed
local SLOTS = 16

local function plain(name)
    return type(name) == "string" and (name:gsub("%-.*$", ""):gsub("^%s+", ""):gsub("%s+$", ""):lower()) or nil
end

-- Worth of an attachment, by the same rules as the bags: best value, vendor value, and whether it is unknown yet.
function ns.LinkWorth(link, itemID, count)
    local item, pending = ns.ItemFromLink(link, itemID, count)
    if not item then
        return 0, 0, pending
    end
    if not ns.Counts(item) then
        return 0, 0
    end
    if ns.db.mode ~= "vendor" and not item.noAuction then
        item.auction = ns.AuctionPrice(link, itemID)
    end
    return (ns.StackValue(item, ns.db)), item.vendor * item.count
end

-- Sending ------------------------------------------------------------------------------------------

local draft, sending

local function attachments()
    local list = {}
    for slot = 1, SLOTS do
        local link = GetSendMailItemLink and GetSendMailItemLink(slot)
        local _, itemID, _, count = GetSendMailItem(slot)
        if link and itemID then
            list[#list + 1] = { link = link, id = itemID, count = count or 1 }
        end
    end
    return list
end

-- The player's own character of this group with that name, other than this one.
function ns.OwnCharacter(name)
    local wanted, group = plain(name), ns.CharData().group
    if not wanted or not group then
        return nil
    end
    for key, char in pairs(ns.history.chars) do
        local name = plain(char.name)
        -- Before 0.7 only the first name was known.
        if key ~= ns.CharKey() and char.group == group and name and (name == wanted or wanted:match("^(%S+) ") == name) then
            return key
        end
    end
end

function ns.OnSendMail(recipient, subject)
    sending = nil
    local to = ns.OwnCharacter(recipient)
    if not to or (GetSendMailCOD and GetSendMailCOD() or 0) > 0 then
        return
    end
    local list = attachments()
    if #list == 0 and draft then
        list = draft
    end
    local letter = { to = to, from = ns.CharData().name, subject = subject or "", gold = GetSendMailMoney() or 0, value = 0, vendor = 0 }
    for _, a in ipairs(list) do
        local value, vendor = ns.LinkWorth(a.link, a.id, a.count)
        letter.value, letter.vendor = letter.value + value, letter.vendor + vendor
    end
    if letter.gold > 0 or letter.value > 0 then
        sending = letter
    end
end

function ns.OnMailSent()
    draft = nil
    if not sending then
        return
    end
    local letter, now = sending, time()
    sending = nil
    letter.sentAt = now
    table.insert(ns.history.transit, letter)
    if letter.gold > 0 then
        -- kept apart from what is still on its way: the receiving mailbox clears that before the gold is taken
        ns.history.ownGold = ns.history.ownGold or {}
        table.insert(ns.history.ownGold, { to = letter.to, gold = letter.gold, subject = letter.subject, t = now })
    end
    -- The other character gains what this one loses, so that the chart of both together stays level.
    local samples = ns.history.chars[letter.to].samples
    local last = samples[#samples]
    if last and ns.db.record then
        local sample = { now, last[2] + letter.gold + letter.vendor, last[3] + letter.gold + letter.value, last[4] }
        if last[8] then
            sample[5], sample[6], sample[7], sample[8] = last[5], last[6], last[7], last[8] + letter.gold + letter.value
        end
        ns.AddSample(samples, sample)
    end
    ns.QueueRefresh()
end

-- Receiving ----------------------------------------------------------------------------------------

-- Is a letter's gold from the player's own character? By the sender's name, or by a letter this account sent here
-- with that subject and that much gold. take: this is the gold being taken, so the record has answered.
function ns.OwnLetter(sender, subject, money, take)
    local found
    local me = ns.CharKey()
    for i, sent in ipairs(ns.history.ownGold or {}) do
        if sent.to == me and sent.gold == money and sent.subject == (subject or "") then
            found = i
            break
        end
    end
    if take and found then
        table.remove(ns.history.ownGold, found)
    end
    return found ~= nil or ns.OwnCharacter(sender) ~= nil
end

function ns.LoadOwnGold(saved)
    local out, since = {}, time() - 31 * DAY
    for _, sent in ipairs(type(saved) == "table" and saved or {}) do
        if type(sent) == "table" and type(sent.to) == "string" and type(sent.gold) == "number"
            and type(sent.subject) == "string" and type(sent.t) == "number" and sent.t >= since then
            out[#out + 1] = sent
        end
    end
    return out
end

-- Taking -------------------------------------------------------------------------------------------

local TAKE_FOR = 30         -- seconds a take may need to arrive; after that the game refused it
local takes = {}            -- asked for and not yet seen to arrive, oldest first

local function inBags(itemID)
    local get = C_Item and C_Item.GetItemCount or GetItemCount
    return get and get(itemID)
end

-- What is counted as in the mail now: a number of one item, other gold, or auction gold (see Pending.lua).
local function counted(kind, itemID)
    if kind == "auction" then
        return ns.char and ns.char.mail
    end
    local box = ns.CharData().box
    if not box then
        return nil
    elseif kind == "gold" then
        return box.gold
    end
    return box.items and box.items[itemID] and box.items[itemID].n
end

-- amount of a thing is being taken. It is watched for until it arrives.
local function watch(kind, itemID, amount)
    local have = counted(kind, itemID)
    local now
    if kind == "item" then
        now = inBags(itemID)
    else
        now = GetMoney()
    end
    if not (have and now and amount > 0) then
        return
    end
    -- what was asked for earlier and is still on its way arrives first
    local same, ahead = 0, 0
    for _, take in ipairs(takes) do
        local alike = take.kind == kind and take.itemID == itemID
        same = same + (alike and take.amount or 0)
        if kind == "item" then
            ahead = ahead + (alike and take.amount or 0)
        elseif take.kind ~= "item" then
            ahead = ahead + take.amount
        end
    end
    if have - same >= amount then  -- else it is being asked for already
        takes[#takes + 1] = { kind = kind, itemID = itemID, amount = amount, had = have - same,
            need = now + ahead + amount, t = time() }
    end
end

-- It has arrived. Taken off the count only if the count still includes it: a look at the mailbox since may have
-- left it out already.
local function takeOff(take)
    local have = counted(take.kind, take.itemID)
    if not have or have < take.had then
        return false
    end
    if take.kind == "auction" then
        ns.char.mail = have - take.amount
        return true
    end
    local box = ns.CharData().box
    if take.kind == "gold" then
        box.gold = have - take.amount
        return true
    end
    local item = box.items[take.itemID]
    local value = math.floor(item.value * take.amount / item.n + 0.5)
    local vendor = math.floor(item.vendor * take.amount / item.n + 0.5)
    item.n, item.value, item.vendor = item.n - take.amount, item.value - value, item.vendor - vendor
    box.value, box.vendor = math.max(0, box.value - value), math.max(0, box.vendor - vendor)
    if item.n <= 0 then
        box.items[take.itemID] = nil
    end
    return true
end

function ns.CheckTakes()
    local now, keep, changed = time(), {}, false
    for _, take in ipairs(takes) do
        local have
        if take.kind == "item" then
            have = inBags(take.itemID)
        else
            have = GetMoney()
        end
        if now - take.t <= TAKE_FOR then  -- else the game refused it: what arrives now is something else
            if have and have >= take.need then
                changed = takeOff(take) or changed
            else
                keep[#keep + 1] = take
            end
        end
    end
    takes = keep
    if changed then
        ns.QueueRefresh()
    end
end

local function paidFor(index)
    local _, _, _, _, _, cod = GetInboxHeaderInfo(index)
    return (cod or 0) > 0  -- never counted
end

-- One attachment, or all of a letter's, is being taken.
function ns.TakingItems(index, slot)
    if not (ns.charKey and GetInboxHeaderInfo and GetInboxItem) or paidFor(index) then
        return
    end
    for s = slot or 1, slot or SLOTS do
        local _, itemID, _, count = GetInboxItem(index, s)
        if itemID then
            watch("item", itemID, count and count > 0 and count or 1)
        end
    end
end

-- A letter's gold is being taken.
function ns.TakingGold(index)
    if not (ns.charKey and GetInboxHeaderInfo) or paidFor(index) then
        return
    end
    local money = select(5, GetInboxHeaderInfo(index))
    local invoice = GetInboxInvoiceInfo and GetInboxInvoiceInfo(index)
    if type(money) == "number" then
        watch((invoice == "seller" or invoice == "seller_temp_invoice") and "auction" or "gold", nil, money)
    end
end

-- Reading -------------------------------------------------------------------------------------------

-- Reads the open mailbox. Returns true when some attachment is not known yet.
function ns.ReadBox()
    local box, unknown, letters, golden = { gold = 0, value = 0, vendor = 0, items = {}, t = time() }, false, {}, {}
    for i = 1, GetInboxNumItems() or 0 do
        local _, _, sender, subject, money, cod, days = GetInboxHeaderInfo(i)
        local invoice = GetInboxInvoiceInfo(i)
        if (cod or 0) == 0 then
            if invoice ~= "seller" and invoice ~= "seller_temp_invoice" then
                box.gold = box.gold + (money or 0)
            end
            for slot = 1, SLOTS do
                local link = GetInboxItemLink(i, slot)
                local _, itemID, _, count = GetInboxItem(i, slot)
                if link and itemID then
                    local value, vendor, pending = ns.LinkWorth(link, itemID, count or 1)
                    box.value, box.vendor = box.value + value, box.vendor + vendor
                    local item = box.items[itemID] or { n = 0, value = 0, vendor = 0 }
                    box.items[itemID] = item
                    count = count and count > 0 and count or 1
                    item.n, item.value, item.vendor = item.n + count, item.value + value, item.vendor + vendor
                    unknown = unknown or pending or false
                end
            end
        end
        if (money or 0) > 0 then
            golden[#golden + 1] = { money = money, invoice = invoice, own = ns.OwnLetter(sender, subject, money) }
        end
        letters[i] = { from = plain(sender), subject = subject, sentAt = time() - (MAIL_DAYS - (days or MAIL_DAYS)) * DAY }
    end
    ns.CharData().box = box
    ns.NoteLetters(golden)
    ns.Arrived(letters)
    return unknown
end

-- Takes the letters a mailbox shows, and those too old to still be on their way, out of transit.
function ns.Arrived(letters)
    local own, now, left = ns.CharKey(), time(), {}
    for _, t in ipairs(ns.history.transit) do
        local gone = now - t.sentAt > 31 * DAY
        if t.to == own and not gone then
            for _, l in ipairs(letters) do
                if not l.used and l.from == plain(t.from) and l.subject == t.subject and l.sentAt >= t.sentAt - 600 then
                    l.used, gone = true, true
                    break
                end
            end
            gone = gone or now - t.sentAt > ARRIVES_WITHIN
        end
        if not gone then
            left[#left + 1] = t
        end
    end
    ns.history.transit = left
end

-- The amounts --------------------------------------------------------------------------------------

-- What waits in the mail for a character: total, vendor-price total, and the part still on its way with its
-- number of letters.
function ns.InMail(key)
    local char = ns.history.chars[key]
    local box = char and char.box
    local out = { total = 0, liquid = 0, transit = 0, letters = 0 }
    if type(box) == "table" and type(box.gold) == "number" and type(box.value) == "number" and type(box.vendor) == "number" then
        out.total, out.liquid = box.gold + box.value, box.gold + box.vendor
    end
    for _, t in ipairs(ns.history.transit) do
        if t.to == key then
            out.total, out.liquid = out.total + t.gold + t.value, out.liquid + t.gold + t.vendor
            out.transit, out.letters = out.transit + t.gold + t.value, out.letters + 1
        end
    end
    return out
end

-- Damaged entries are dropped on load.
function ns.LoadTransit(saved)
    local out = {}
    for _, t in ipairs(type(saved) == "table" and saved or {}) do
        if type(t) == "table" and type(t.to) == "string" and type(t.sentAt) == "number" and type(t.gold) == "number"
            and type(t.value) == "number" and type(t.vendor) == "number" then
            out[#out + 1] = t
        end
    end
    return out
end

local frame = CreateFrame("Frame")
ns.mailFrame = frame
local events = {
    MAIL_SEND_INFO_UPDATE = function()
        local list = attachments()
        if #list > 0 then
            draft = list
        end
    end,
    MAIL_SEND_SUCCESS = function() ns.OnMailSent() end,
    MAIL_FAILED = function() sending = nil end,
    MAIL_CLOSED = function() sending, draft = nil, nil end,
    BAG_UPDATE_DELAYED = function() ns.CheckTakes() end,
    PLAYER_MONEY = function() ns.CheckTakes() end,
}
frame:SetScript("OnEvent", ns.Guard(function(_, event)
    if ns.charKey then
        events[event]()
    end
end))
for event in pairs(events) do
    pcall(frame.RegisterEvent, frame, event)
end
if hooksecurefunc and SendMail then
    hooksecurefunc("SendMail", function(recipient, subject)
        if ns.charKey then
            ns.OnSendMail(recipient, subject)
        end
    end)
end
