-- What each character was worth over time.
--
-- liquid: what could be in the purse soon without a buyer. Gold, gold in the mail, and everything in the bags
--   and the mail at its vendor price.
-- predicted: the panel's full sum, as if every listed and listable item sells at its estimated price.

local _, ns = ...

local HOUR, DAY = 3600, 86400
local BUCKET = 300          -- one sample per 5 minutes ...
local FINE, COARSE = DAY, 30 * DAY  -- ... kept for a day, then one per hour for 30 days, then one per day
local SETTLE = 15           -- seconds after login before prices and bags can be trusted
local RETRY = 3             -- seconds between looks while items are still loading after that

function ns.LoadHistory(saved)
    local data = type(saved) == "table" and saved or {}
    if type(data.chars) ~= "table" then
        data.chars = {}
    end
    if type(data.items) ~= "table" then
        data.items = {}
    end
    data.transit = ns.LoadTransit(data.transit)
    data.loot = ns.LoadLootLog(data.loot)
    data.spends = ns.LoadSpends(data.spends)
    data.priceTimes = ns.LoadPriceTimes(data.priceTimes)
    data.ownGold = ns.LoadOwnGold(data.ownGold)
    for key, char in pairs(data.chars) do
        if type(char) ~= "table" then
            data.chars[key] = nil
        else
            local samples = {}
            for _, s in ipairs(type(char.samples) == "table" and char.samples or {}) do
                if type(s) == "table" and type(s[1]) == "number" and type(s[2]) == "number" and type(s[3]) == "number" then
                    samples[#samples + 1] = s
                end
            end
            char.samples = samples
            if type(char.sales) ~= "table" then
                char.sales = {}
            end
            char.ledger = ns.LoadLedger(char.ledger)
            char.farm = ns.LoadFarm(char.farm)
            char.stats = ns.LoadStats(char.stats)
            char.itemTotals = ns.LoadItemTotals(char.itemTotals)
        end
    end
    return data
end

function ns.CharData()
    local key = ns.CharKey()
    local char = ns.history.chars[key]
    if not char then
        char = { samples = {}, sales = {}, ledger = {}, farm = {} }
        ns.history.chars[key] = char
    end
    return char
end

-- A sample is { time, liquid, predicted, gold }. A newer one in the same 5 minutes replaces the last.
function ns.AddSample(samples, sample)
    local last = samples[#samples]
    if last and math.floor(last[1] / BUCKET) == math.floor(sample[1] / BUCKET) then
        samples[#samples] = sample
    elseif not last or sample[1] > last[1] then
        samples[#samples + 1] = sample
    end
end

-- Keeps the last sample of each hour or day once they are old enough.
function ns.ThinSamples(samples, now)
    local out = {}
    local lastKey
    for _, sample in ipairs(samples) do
        local age = now - sample[1]
        local size = age > COARSE and DAY or age > FINE and HOUR or BUCKET
        local key = size .. ":" .. math.floor(sample[1] / size)
        if key == lastKey then
            out[#out] = sample
        else
            out[#out + 1] = sample
        end
        lastKey = key
    end
    return out
end

-- A sample is { time, liquid, predicted, gold, vendor, auction, pending, mail }. Samples from before 0.10 stop at gold.
function ns.CurrentSample(now)
    local a = ns.OwnAmounts()
    return { now, a.liquid, ns.Sum(a), a.gold, a.vendor, a.auction, a.pending, a.mail }
end

local loginAt

-- The first settled look. Items still loading put it off, and no bag, money or item event may come to bring on
-- another look, so look again until it has happened. An item that never loads is given up on after a few.
local function settle()
    ns.Refresh()
    if not ns.session.base then
        C_Timer.After(RETRY, settle)
    end
end

function ns.StartHistory()
    loginAt = time()
    local char = ns.CharData()
    char.samples = ns.ThinSamples(char.samples, loginAt)
    C_Timer.After(SETTLE + 1, settle)
    if C_Timer.NewTicker then
        -- Today starts over at midnight with nothing in the bags changing
        C_Timer.NewTicker(60, function()
            if ns.UpdateDisplay and ns.result then
                ns.UpdateDisplay(ns.result)
            end
        end)
    end
end

-- Today and this session: how net worth has moved ------------------------------------------------------

local function dayName(t)
    return date("%Y-%m-%d", t)
end

-- Where a character's net worth stood when today began: what was noted then, else its last sample before today
-- (or, played first today, that first sample). nil: nothing to compare with.
local function dayStart(char, today)
    if char.dayBase and char.dayBase.day == today then
        return char.dayBase.total
    end
    local first
    for i = ns.db.record and #(char.samples or {}) or 0, 1, -1 do
        local sample = char.samples[i]
        if dayName(sample[1]) < today then
            return sample[3]
        end
        first = sample[3]
    end
    return first
end

-- Net worth now, by character: the ticked ones of the group, and always this one. Only this one without allChars.
local function worthNow(allChars, group)
    local own, out, found = ns.CharKey(), {}, false
    for _, char in ipairs(allChars and group and ns.CharacterList(group) or {}) do
        if char.included or char.own then
            out[char.key] = char.total
            found = found or char.own
        end
    end
    if not found then
        out[own] = ns.Sum(ns.OwnAmounts())
    end
    return out
end

-- Today's change as of what was last saved of each character: it stands until this login has settled.
local function savedToday(allChars, group)
    local own, today, change = ns.CharKey(), dayName(time()), 0
    for key, char in pairs(ns.history.chars) do
        if key == own or allChars and ns.IsIncluded(key, group) then
            local total = ns.SavedTotal(key)
            if total then
                change = change + total - (dayStart(char, today) or total)
            end
        end
    end
    return change
end

-- A session lasts from logging in to logging out: a /reload carries it on. The game says which of the two this
-- is when the world is first entered, before anything has settled. Kept per character, as the same tables the
-- session works in, so that what is saved at a reload is up to date.
function ns.EnterSession(isLogin, isReload)
    if isLogin then
        ns.char.session = nil
    elseif isReload and not ns.session.base then
        local kept = ns.char.session
        if type(kept) == "table" and type(kept.base) == "table" and type(kept.last) == "table" then
            ns.session.resume = kept
        end
    end
end

-- How much net worth (gold and everything unsold) has changed. kind: "today" or "session". Because it adds up
-- characters, what moves between them is neither gained nor lost.
function ns.NetChange(kind, allChars, group)
    local base = ns.session.base
    local cache = kind .. (allChars and tostring(group) or ns.CharKey())
    -- what to show while it can't be counted: just logged in, or items still loading would look like a loss
    local function standing()
        local last = ns.session.last and ns.session.last[cache]
        if last then
            return last
        end
        if kind == "today" then
            return savedToday(allChars, group)
        end
        return ns.session.resume and ns.session.resume.last[cache] or 0  -- after a reload
    end
    if not base or not ns.result or ns.result.pending > 0 then
        return standing()
    end
    local change, today = 0, dayName(time())
    for key, total in pairs(worthNow(allChars, group)) do
        local from
        if kind == "session" then
            base[key] = base[key] or total
            from = base[key]
        else
            from = ns.history.chars[key] and dayStart(ns.history.chars[key], today)
        end
        change = change + total - (from or total)
    end
    ns.session.last[cache] = change
    return change
end

-- At the first settled look: where everyone stands as the session starts, and, once a day, where this character
-- stood as the day began.
local function noteStarts()
    if not ns.session.base then
        local resume = ns.session.resume
        ns.session.resume = nil
        if resume then
            ns.session.base, ns.session.last = resume.base, resume.last
        else
            ns.session.base, ns.session.last = worthNow(true, ns.CharData().group), {}
        end
        ns.char.session = { base = ns.session.base, last = ns.session.last }
    end
    local char, today = ns.CharData(), dayName(time())
    if not char.dayBase or char.dayBase.day ~= today then
        char.dayBase = { day = today, total = dayStart(char, today) or ns.Sum(ns.OwnAmounts()) }
    end
end

-- Called after every bag scan. Scans with items still loading would record false dips.
function ns.Sample()
    if loginAt and ns.result.pending == 0 and time() - loginAt >= SETTLE then
        ns.RememberAmounts()
        noteStarts()
        if ns.db.record then
            ns.AddSample(ns.CharData().samples, ns.CurrentSample(time()))
        end
    end
end

function ns.ClearHistory()
    for key in pairs(ns.history.chars) do
        ns.history.chars[key] = nil
    end
    ns.history.transit = {}
    ns.history.loot, ns.history.statsSince, ns.history.ownGold = {}, nil, {}
    ns.history.spends = {}
    ns.Identify()
    ns.RefreshWindow()
end

-- Chart data ---------------------------------------------------------------------------------------

-- The samples of this character, or of the group's ticked ones, as a list of lists.
function ns.SampleLists(allChars, group)
    if not allChars then
        return { ns.CharData().samples }
    end
    local lists = {}
    for key, char in pairs(ns.history.chars) do
        if ns.IsIncluded(key, group) then
            lists[#lists + 1] = char.samples
        end
    end
    return lists
end

-- Value of one list at a time: the last sample before it. Before the first, the first is used, so a
-- character who joins later does not look like earned gold.
local function valueAt(samples, t, field)
    local low, high = 1, #samples
    while low < high do
        local mid = math.ceil((low + high) / 2)
        if samples[mid][1] <= t then
            low = mid
        else
            high = mid - 1
        end
    end
    return samples[low][field]
end
ns.ValueAt = valueAt

-- points: list of { time, liquid, predicted } at up to n even steps, with point.parts = { gold, vendor, auction,
-- pending, mail } when every sample there knows them. seconds: range, or nil for everything.
local PART_FIELDS = { [4] = "gold", [5] = "vendor", [6] = "auction", [7] = "pending", [8] = "mail" }

function ns.Series(lists, seconds, now, n)
    local used, first = {}, nil
    for _, samples in ipairs(lists) do
        if #samples > 0 then
            used[#used + 1] = samples
            first = math.min(first or samples[1][1], samples[1][1])
        end
    end
    if not first then
        return {}
    end
    local from = seconds and math.max(first, now - seconds) or first
    local points = {}
    if now <= from then
        n = 1
    end
    for i = 1, n do
        local t = n > 1 and from + (now - from) * (i - 1) / (n - 1) or now
        local point = { t, 0, 0 }
        local parts = { gold = 0, vendor = 0, auction = 0, pending = 0, mail = 0 }
        for _, samples in ipairs(used) do
            point[2] = point[2] + valueAt(samples, t, 2)
            point[3] = point[3] + valueAt(samples, t, 3)
            for field, key in pairs(PART_FIELDS) do
                local v = parts and valueAt(samples, t, field)
                if type(v) == "number" then
                    parts[key] = parts[key] + v
                else
                    parts = nil
                end
            end
        end
        point.parts = parts
        points[i] = point
    end
    return points
end

-- Round axis steps. Returns the lowest and highest grid value and the step.
function ns.Axis(low, high, lines)
    if high <= low then
        high = low + 100
    end
    local rough = (high - low) / (lines or 4)
    local power = 10 ^ math.floor(math.log(rough) / math.log(10))
    local step = power
    for _, m in ipairs({ 1, 2, 5, 10 }) do
        if power * m >= rough - 1e-9 then
            step = power * m
            break
        end
    end
    step = math.max(1, step)
    return math.floor(low / step) * step, math.ceil(high / step) * step, step
end
