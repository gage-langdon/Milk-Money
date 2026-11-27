-- Every character's latest amounts, and their sum. A character's own are taken when it was last played.

local _, ns = ...

-- Amounts with what waits in the mail, which can change while a character is not played.
local function withMail(key, amounts)
    local mail = ns.InMail(key)
    local out = ns.Copy(amounts)
    out.mail, out.liquid = mail.total, amounts.liquid + mail.liquid
    return out
end

function ns.Sum(amounts)
    return amounts.gold + amounts.vendor + amounts.pending + amounts.mail + amounts.auction
end

-- This character's amounts right now, without the mail.
local function ownAmounts()
    local result, pending = ns.result, ns.Pending(ns.db)
    local gold = GetMoney() or 0
    return {
        gold = gold, vendor = result.vendor, pending = pending.total, auction = result.auction,
        liquid = gold + pending.mail + result.floor,
        t = time(),
    }
end

function ns.OwnAmounts()
    return withMail(ns.CharKey(), ownAmounts())
end

local FIELDS = { "gold", "vendor", "pending", "auction", "liquid", "t" }

-- A remembered set of amounts, or nil if it is missing or damaged.
function ns.ValidAmounts(amounts)
    if type(amounts) ~= "table" then
        return nil
    end
    for _, field in ipairs(FIELDS) do
        if type(amounts[field]) ~= "number" then
            return nil
        end
    end
    return amounts
end

-- A character's net worth as last saved, with what is in the mail now. nil if none is saved.
function ns.SavedTotal(key)
    local char = ns.history.chars[key]
    local amounts = char and ns.ValidAmounts(char.now)
    return amounts and ns.Sum(withMail(key, amounts)) or nil
end

-- Does a character count towards a group's totals?
function ns.IsIncluded(key, group)
    local char = ns.history.chars[key]
    return char ~= nil and char.include ~= false and group ~= nil and char.group == group
end

function ns.SetIncluded(key, included)
    if ns.history.chars[key] then
        ns.history.chars[key].include = included and true or false
    end
end

-- A group's characters: { key, name, included, own, amounts, total }, the richest first.
function ns.CharacterList(group)
    local list, own = {}, ns.CharKey()
    for key, char in pairs(ns.history.chars) do
        local amounts = key == own and ownAmounts() or ns.ValidAmounts(char.now)
        if amounts and group ~= nil and char.group == group then
            amounts = withMail(key, amounts)
            list[#list + 1] = {
                key = key, name = type(char.name) == "string" and char.name or key, own = key == own,
                included = ns.IsIncluded(key, group), amounts = amounts,
                total = ns.Sum(amounts),
            }
        end
    end
    table.sort(list, function(a, b)
        if a.total ~= b.total then
            return a.total > b.total
        end
        return a.key < b.key
    end)
    return list
end

-- The sum of the characters that are ticked, and how many those are.
function ns.CombinedAmounts(group)
    local sum, count = { gold = 0, vendor = 0, pending = 0, mail = 0, auction = 0, liquid = 0 }, 0
    for _, char in ipairs(ns.CharacterList(group)) do
        if char.included then
            count = count + 1
            for field in pairs(sum) do
                sum[field] = sum[field] + char.amounts[field]
            end
        end
    end
    return sum, count
end

-- What the panel shows: this character, so that it says what to do here (vendor, mail the bank alt), or the
-- ticked characters it can share with when this character's panel is set to that. The second result is the
-- number of characters, or nil for just this one.
function ns.PanelAmounts()
    local group = ns.CharData().group
    if ns.char.panelAll and group then
        return ns.CombinedAmounts(group)
    end
    return ns.OwnAmounts()
end

function ns.RememberAmounts()
    ns.CharData().now = ownAmounts()
end
