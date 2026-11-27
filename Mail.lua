-- Gold and items in the mail.
--
-- box: what lay in a character's mailbox when it was last opened, apart from auction gold (see Pending.lua).
-- transit: letters sent to another of the player's own characters that its mailbox has not shown yet.
-- A letter is in one or the other: when the mailbox is opened, the letters it shows leave transit.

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

-- Reads the open mailbox. Returns true when some attachment is not known yet.
function ns.ReadBox()
    local box, unknown, letters, golden = { gold = 0, value = 0, vendor = 0, t = time() }, false, {}, {}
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
                    unknown = unknown or pending or false
                end
            end
        end
        if (money or 0) > 0 then
            golden[#golden + 1] = { money = money, invoice = invoice, own = ns.OwnCharacter(sender) ~= nil }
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
}
frame:SetScript("OnEvent", function(_, event)
    if ns.charKey then
        events[event]()
    end
end)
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
