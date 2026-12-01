-- The first page of the menu: how the gold is doing. A strip of headline numbers, each day's gold in and out,
-- today in detail, the best zones and mobs, where gold goes, and the records of the chosen time.

local _, ns = ...

local ui = ns.ui
local C = ui.C
local HOUR, DAY, MONTH, YEAR = 3600, 86400, 30 * 86400, 365 * 86400
local W = ui.CONTENT_W
local STRIP_H, CHART_W, CHART_H, LIST_H, REC_H = 64, 530, 214, 198, 138
local LIST_ROWS = 6

-- Data ---------------------------------------------------------------------------------------------

-- The days shown: 7 for a day or a week, 30 for longer. Each: label, key, earned, spent, net, played, perHour,
-- worth and liquid (at this time of that day, nil before anything was recorded). liquid is what could be in the
-- purse soon without a buyer: gold, gold in the mail, and everything at its vendor price.
local function dayRows(o, now, ledgers, lists)
    local count = (o.seconds and o.seconds <= 7 * DAY) and 7 or 30
    local rows = {}
    for i = count - 1, 0, -1 do
        local t = now - i * DAY
        local key = date("%Y-%m-%d", t)
        local row = { key = key, t = t, label = i == 0 and "Today" or date("%a %d", t), earned = 0, spent = 0, played = 0 }
        for _, ledger in ipairs(ledgers) do
            local entry = ledger[key]
            if entry then
                for _, copper in pairs(entry.earned) do row.earned = row.earned + copper end
                for _, copper in pairs(entry.spent) do row.spent = row.spent + copper end
                row.played = row.played + entry.played
            end
        end
        row.net = row.earned - row.spent
        row.perHour = row.played >= 180 and row.net / (row.played / 3600) or nil
        local worth, liquid
        for _, samples in ipairs(lists) do
            if #samples > 0 and samples[1][1] <= t then
                worth = (worth or 0) + ns.ValueAt(samples, t, 3)
                liquid = (liquid or 0) + ns.ValueAt(samples, t, 2)
            end
        end
        row.worth, row.liquid = worth, liquid
        rows[#rows + 1] = row
    end
    return rows
end

-- Everything the page shows, for o = { allChars, group, seconds } at a time.
function ns.OverviewData(o, now)
    local d = {}
    local ledgers = ns.Ledgers(o.allChars, o.group)
    local lists = ns.SampleLists(o.allChars, o.group)
    d.today = ns.LedgerTotals(ledgers, DAY, now)
    d.todayChange = ns.NetChange("today", o.allChars, o.group)  -- as the panel shows it
    d.range = ns.LedgerTotals(ledgers, o.seconds, now)

    -- worth now, and how it moved over the time
    local amounts = ns.OwnAmounts()
    if o.allChars and o.group then
        amounts = ns.CombinedAmounts(o.group)
    end
    d.worth, d.gold = ns.Sum(amounts), amounts.gold
    -- net worth through the time chosen: a point an hour for a day or a week, a day for 30 days or everything, and a
    -- month for everything once there is more than a year of it
    local first
    for _, samples in ipairs(lists) do
        if #samples > 0 then
            first = math.min(first or samples[1][1], samples[1][1])
        end
    end
    d.step = (o.seconds and o.seconds <= 7 * DAY) and HOUR or DAY
    if not o.seconds and first and now - first > YEAR then
        d.step = MONTH
    end
    local from = first and (o.seconds and math.max(first, now - o.seconds) or first)
    local points = from and ns.Series(lists, o.seconds, now, math.max(2, math.floor((now - from) / d.step) + 1)) or {}
    d.line = points
    -- what was kept or counted again in that time, by the point of the line where it first shows
    d.marks = {}
    if #points > 1 then
        local i = 2
        for _, change in ipairs(ns.ValueChanges(lists, points[1][1], points[#points][1])) do
            while i < #points and points[i][1] < change.t do
                i = i + 1
            end
            d.marks[i] = d.marks[i] or {}
            table.insert(d.marks[i], change)
        end
    end
    if #points > 1 then
        d.worthChange = points[#points][3] - points[1][3] - ns.RestatedLists(lists, points[1][1])
        d.spark = {}
        for _, p in ipairs(points) do
            d.spark[#d.spark + 1] = p[3]
        end
    end

    d.days = dayRows(o, now, ledgers, lists)

    local sales = ns.BestSellers({ allChars = o.allChars, group = o.group, seconds = o.seconds, source = "all", types = "all", sort = "earned" }, now)
    d.sold, d.soldExtra, d.soldCount = 0, 0, 0
    for _, row in ipairs(sales) do
        d.sold, d.soldExtra, d.soldCount = d.sold + row.earned, d.soldExtra + (row.extra or 0), d.soldCount + row.qty
    end
    d.bestSeller = sales[1]

    local scope = { allChars = o.allChars, group = o.group, seconds = o.seconds }
    scope.sort = "perHour"
    d.zones = ns.FarmZones(scope, now)
    scope.sort = "each"
    d.mobs = ns.FarmMobs(scope, now)
    scope.seconds = DAY
    scope.sort = "total"
    d.kills = 0
    for _, zone in ipairs(ns.FarmZones(scope, now)) do
        d.kills = d.kills + zone.kills
    end

    -- where gold goes: the spending of the time, biggest first
    d.spent = {}
    for _, cat in ipairs(ns.spendCategories) do
        local copper = d.range.spent[cat.key]
        if copper and copper > 0 then
            d.spent[#d.spent + 1] = { name = cat.label, value = copper }
        end
    end
    table.sort(d.spent, function(a, b) return a.value > b.value end)

    -- records
    local rec = {}
    local since = o.seconds and date("%Y-%m-%d", now - o.seconds + DAY) or ""
    local days, costs = {}, {}
    for _, ledger in ipairs(ledgers) do
        for day, entry in pairs(ledger) do
            if day >= since then
                local net = days[day] or 0
                for _, copper in pairs(entry.earned) do net = net + copper end
                for cat, copper in pairs(entry.spent) do
                    net = net - copper
                    local k = day .. "|" .. cat
                    costs[k] = (costs[k] or 0) + copper
                end
                days[day] = net
            end
        end
    end
    for day, net in pairs(days) do
        if net > 0 and (not rec.bestDay or net > rec.bestDay.net or (net == rec.bestDay.net and day > rec.bestDay.day)) then
            rec.bestDay = { day = day, net = net }
        end
    end
    for k, copper in pairs(costs) do
        if not rec.cost or copper > rec.cost.copper then
            local day, cat = k:match("^(.-)|(.*)$")
            rec.cost = { day = day, cat = cat, copper = copper }
        end
    end
    for _, zone in ipairs(d.zones) do
        if zone.perHour and (not rec.hour or zone.perHour > rec.hour.perHour) then
            rec.hour = zone
        end
    end
    for _, mob in ipairs(d.mobs) do
        if mob.n >= 3 and (not rec.mob or mob.each > rec.mob.each) then
            rec.mob = mob
        end
    end
    rec.seller = d.bestSeller
    rec.pickup = ns.FarmPickup({ allChars = o.allChars, group = o.group, seconds = o.seconds }, now)
    d.records = rec
    return d
end

-- Drawing helpers ------------------------------------------------------------------------------------

local function text(parent, size, c, justify)
    local t = ui.fontString(parent, size, c[1], c[2], c[3])
    t:SetJustifyH(justify or "LEFT")
    t:SetWordWrap(false)
    return t
end

local function hline(parent, x1, x2, y)
    local t = parent:CreateTexture(nil, "BORDER")
    t:SetPoint("TOPLEFT", x1, y)
    t:SetPoint("TOPRIGHT", x2, y)
    t:SetHeight(1)
    ui.fill(t, C.rule)
    return t
end

local function money(copper)
    return ui.short(copper)
end

local function signedMoney(copper)
    return ui.signed(copper)
end

local function colored(t, c)
    t:SetTextColor(c[1], c[2], c[3])
end

-- "2026-11-22" -> "Sat 22 Nov", by stepping back from today (the game has no os.time).
local function dayName(key)
    local now = time()
    for i = 0, 400 do
        if date("%Y-%m-%d", now - i * DAY) == key then
            return date("%a %d %b", now - i * DAY)
        end
    end
    return key
end

-- The page -------------------------------------------------------------------------------------------

local page, data
local strip = {}
local chart = { bars = {}, labels = {}, grid = {}, ylabels = {} }
local todayBox = {}
local lists = {}
local records = {}
local spark = {}

local function stat(parent, x, w, big)
    local s = {}
    s.k = text(parent, 9, C.sub)
    s.k:SetPoint("TOPLEFT", x + 12, -10)
    s.v = text(parent, big and 20 or 14, big and C.gold or C.value)
    s.v:SetPoint("TOPLEFT", x + 12, big and -24 or -26)
    s.s = text(parent, 9.5, C.sub)
    s.s:SetPoint("TOPLEFT", x + 12, -48)
    s.s:SetWidth(w - 20)
    if x > 0 then
        local line = parent:CreateTexture(nil, "BORDER")
        line:SetPoint("TOPLEFT", x, -1)
        line:SetPoint("BOTTOMLEFT", x, 1)
        line:SetWidth(1)
        ui.fill(line, C.rule)
    end
    return s
end

local function buildStrip()
    local p = CreateFrame("Frame", nil, page)
    p:SetPoint("TOPLEFT", 0, 0)
    p:SetSize(W, STRIP_H)
    local bg = p:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    ui.fill(bg, C.panel)
    ui.outline(p)
    local bigW = 260
    local w = (W - bigW) / 3
    strip.worth = stat(p, 0, bigW, true)
    strip.today = stat(p, bigW, w)
    strip.hour = stat(p, bigW + w, w)
    strip.sold = stat(p, bigW + 2 * w, w)
    strip.worth.k:SetText("NET WORTH")
    strip.today.k:SetText("TODAY")
    strip.hour.k:SetText("PER HOUR")
    strip.sold.k:SetText("SOLD")
    spark.frame = CreateFrame("Frame", nil, p)
    spark.frame:SetPoint("TOPLEFT", 166, -14)
    spark.frame:SetSize(82, 30)
    spark.lines = {}
    spark.dot = spark.frame:CreateTexture(nil, "OVERLAY")
    spark.dot:SetSize(4, 4)
    ui.fill(spark.dot, C.gold)
end

local function drawSpark(values)
    local used = 0
    if values and #values > 1 then
        local low, high = values[1], values[1]
        for _, v in ipairs(values) do
            low, high = math.min(low, v), math.max(high, v)
        end
        if high == low then high = low + 1 end
        local w, h = 82, 30
        local function at(i)
            return (i - 1) / (#values - 1) * w, (values[i] - low) / (high - low) * h
        end
        for i = 2, #values do
            used = used + 1
            local line = spark.lines[used]
            if not line then
                line = spark.frame:CreateLine(nil, "ARTWORK")
                line:SetThickness(1.5)
                line:SetColorTexture(C.gold[1], C.gold[2], C.gold[3], 1)
                spark.lines[used] = line
            end
            local x1, y1 = at(i - 1)
            local x2, y2 = at(i)
            line:SetStartPoint("BOTTOMLEFT", spark.frame, x1, y1)
            line:SetEndPoint("BOTTOMLEFT", spark.frame, x2, y2)
            line:Show()
        end
        local x, y = at(#values)
        spark.dot:ClearAllPoints()
        spark.dot:SetPoint("CENTER", spark.frame, "BOTTOMLEFT", x, y)
    end
    spark.dot:SetShown(used > 0)
    for i = used + 1, #spark.lines do
        spark.lines[i]:Hide()
    end
end

local RANGE_WORDS = { day = "today", week = "this week", month = "this month", all = "all time" }

local function drawStrip()
    local d = data
    -- the total, as the panel shows it, and how it moved in the time chosen: "+9g today", "+20g this week"
    strip.worth.v:SetText(money(d.worth))
    local moved = ui.chart().range == "day" and d.todayChange or d.worthChange or 0  -- "today" is since midnight
    strip.worth.s:SetText(signedMoney(moved) .. " " .. (RANGE_WORDS[ui.chart().range] or "in this time"))
    strip.today.v:SetText(signedMoney(d.todayChange))
    colored(strip.today.v, d.todayChange > 0 and C.good or d.todayChange < 0 and C.bad or C.value)
    strip.today.s:SetText(money(d.today.earnedTotal) .. " coin in, " .. money(d.today.spentTotal) .. " out")
    strip.hour.v:SetText(d.range.perHour and money(d.range.perHour) or "-")
    strip.hour.s:SetText(ns.FormatPlayed(d.range.played) .. " played")
    strip.sold.v:SetText(money(d.sold))
    strip.sold.s:SetText(d.soldExtra > 0 and (signedMoney(d.soldExtra) .. " over a vendor") or (d.soldCount .. " sold"))
    drawSpark(d.spark)
end

-- Each day ----------------------------------------------------------------------------------------------

local MODES = {
    { key = "worth", label = "Net worth", width = 60 },
    { key = "flow", label = "In and out", width = 66 },
    { key = "net", label = "Net", width = 36 },
    { key = "hour", label = "Per hour", width = 58 },
}
local PLOT_X, PLOT_Y = 52, -44
local hoverLine   -- set below, with the net worth line

local function mode()
    local m = ui.chart().overview
    for _, option in ipairs(MODES) do
        if option.key == m then return m end
    end
    return "flow"
end

local function buildChart()
    local p = ui.panel(page, 0, -(STRIP_H + 12), CHART_W, CHART_H, "Each day")
    chart.panel = p
    chart.keyA = p:CreateTexture(nil, "ARTWORK")
    chart.keyA:SetSize(7, 7)
    chart.keyA:SetPoint("LEFT", p.heading, "RIGHT", 16, 0)
    chart.legend = text(p, 9.5, C.text)
    chart.legend:SetPoint("LEFT", chart.keyA, "RIGHT", 5, 0)
    chart.keyB = p:CreateTexture(nil, "ARTWORK")
    chart.keyB:SetSize(7, 7)
    chart.keyB:SetPoint("LEFT", chart.legend, "RIGHT", 12, 0)
    ui.fill(chart.keyB, C.orange)
    chart.legendB = text(p, 9.5, C.text)
    chart.legendB:SetPoint("LEFT", chart.keyB, "RIGHT", 5, 0)

    local x = CHART_W - 10
    for i = #MODES, 1, -1 do
        x = x - MODES[i].width
    end
    x = x - 3 * (#MODES - 1)
    for _, option in ipairs(MODES) do
        local b = ui.chip(p, option.label, option.width, 17)
        b:SetPoint("TOPLEFT", x, -4)
        b.label:SetFont(STANDARD_TEXT_FONT, 9.5, "")
        b:SetScript("OnClick", function()
            ui.chart().overview = option.key
            ui.refresh()
        end)
        chart[option.key] = b
        x = x + option.width + 3
    end
    chart.plot = CreateFrame("Frame", nil, p)
    chart.plot:SetPoint("TOPLEFT", PLOT_X, PLOT_Y)
    chart.plot:SetSize(CHART_W - PLOT_X - 12, CHART_H + PLOT_Y - 26)
    chart.lines, chart.dates = {}, {}
    chart.hair = chart.plot:CreateTexture(nil, "OVERLAY")
    chart.hair:SetWidth(1)
    chart.hair:SetColorTexture(0.5, 0.5, 0.48, 1)
    chart.hair:Hide()
    chart.dot = chart.plot:CreateTexture(nil, "OVERLAY")
    chart.dot:SetSize(6, 6)
    ui.fill(chart.dot, C.gold)
    chart.dot:Hide()
    chart.plot:EnableMouse(true)
    chart.plot:SetScript("OnEnter", function(self)
        if mode() == "worth" then
            self:SetScript("OnUpdate", hoverLine)
        end
    end)
    chart.plot:SetScript("OnLeave", function(self)
        self:SetScript("OnUpdate", nil)
        chart.hair:Hide()
        chart.dot:Hide()
        GameTooltip:Hide()
    end)
    chart.empty = text(p, 11, C.sub, "CENTER")
    chart.empty:SetPoint("CENTER", 0, -10)
    chart.empty:SetText("Nothing recorded in this time yet.")
end

local function bar(i)
    local b = chart.bars[i]
    if not b then
        b = CreateFrame("Frame", nil, chart.plot)
        b.tex = b:CreateTexture(nil, "ARTWORK")
        b.tex:SetAllPoints()
        b:EnableMouse(true)
        b:SetScript("OnEnter", function(self)
            local row = self.row
            if not row then return end
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:AddLine(row.label == "Today" and "Today" or dayName(row.key), 1, 1, 1)
            GameTooltip:AddDoubleLine("Earned", money(row.earned), 0.8, 0.8, 0.8, 1, 1, 1)
            GameTooltip:AddDoubleLine("Spent", money(row.spent), 0.8, 0.8, 0.8, 1, 1, 1)
            GameTooltip:AddDoubleLine("Net", signedMoney(row.net), 0.8, 0.8, 0.8, 1, 1, 1)
            GameTooltip:AddDoubleLine("Played", ns.FormatPlayed(row.played), 0.8, 0.8, 0.8, 1, 1, 1)
            if row.worth then
                GameTooltip:AddDoubleLine("To hand", money(row.liquid), 0.8, 0.8, 0.8, 1, 1, 1)
                GameTooltip:AddDoubleLine("Worth, if it all sold", money(row.worth), 0.8, 0.8, 0.8, 1, 1, 1)
            end
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        chart.bars[i] = b
    end
    return b
end

local function gridLine(i)
    if not chart.grid[i] then
        local g = chart.plot:CreateTexture(nil, "BACKGROUND")
        g:SetHeight(1)
        ui.fill(g, C.rule)
        chart.grid[i] = g
        local l = text(chart.panel, 9, C.sub, "RIGHT")
        l:SetWidth(PLOT_X - 8)
        chart.ylabels[i] = l
    end
    return chart.grid[i], chart.ylabels[i]
end

-- Net worth: one line through the time chosen, and on hover what it was made of at that moment.
local PART_LABELS = { { "gold", "Gold" }, { "vendor", "To vendor" }, { "auction", "To auction" },
    { "pending", "Auction pending" }, { "mail", "In mail" } }

local function hideLine()
    for _, line in ipairs(chart.lines) do line:Hide() end
    for _, label in ipairs(chart.dates) do label:Hide() end
    for _, mark in ipairs(chart.marks or {}) do mark:Hide() end
    chart.hair:Hide()
    chart.dot:Hide()
    chart.points = nil
end

-- Which point is nearest to a position across the plot.
local function nearest(x, width, count)
    if count <= 1 then
        return 1
    end
    local i = math.floor(x / width * (count - 1) + 0.5) + 1
    return math.max(1, math.min(count, i))
end

local function plotWidth()
    return CHART_W - PLOT_X - 12
end

local function pointX(i, count)
    return count > 1 and (i - 1) / (count - 1) * plotWidth() or plotWidth()
end

function hoverLine(self)
    local points = chart.points
    if not points then
        return
    end
    local x = GetCursorPosition() / self:GetEffectiveScale() - (self:GetLeft() or 0)
    local i = nearest(x, plotWidth(), #points)
    local p = points[i]
    local px, py = pointX(i, #points), chart.yOf(p[3])
    chart.hair:ClearAllPoints()
    chart.hair:SetPoint("TOPLEFT", chart.plot, "BOTTOMLEFT", px, chart.plotH)
    chart.hair:SetPoint("BOTTOMLEFT", chart.plot, "BOTTOMLEFT", px, 0)
    chart.hair:Show()
    chart.dot:ClearAllPoints()
    chart.dot:SetPoint("CENTER", chart.plot, "BOTTOMLEFT", px, py)
    chart.dot:Show()
    GameTooltip:SetOwner(self, "ANCHOR_CURSOR")
    GameTooltip:AddLine(date(data.step == HOUR and "%a %d %b, %H:00" or data.step == DAY and "%a %d %b" or "%B %Y", p[1]), 1, 1, 1)
    GameTooltip:AddDoubleLine("Net worth", money(p[3]), C.gold[1], C.gold[2], C.gold[3], C.gold[1], C.gold[2], C.gold[3])
    -- what it was made of, where the samples know it
    for _, part in ipairs(p.parts and PART_LABELS or {}) do
        GameTooltip:AddDoubleLine("    " .. part[2], money(p.parts[part[1]]), 0.75, 0.75, 0.72, 0.9, 0.9, 0.88)
    end
    local changes = data.marks[i] or {}
    for n = 1, math.min(#changes, 4) do
        local change = changes[n]
        GameTooltip:AddLine(("%s x%d %s: %s %s, not a %s"):format(tostring(change.name or "An item"), change.n,
            change.sign < 0 and "left out" or "counted again", money(change.copper),
            change.sign < 0 and "removed" or "added", change.sign < 0 and "loss" or "gain"), 0.55, 0.75, 1, true)
    end
    if #changes > 4 then
        GameTooltip:AddLine(("and %d more, all on the Logs page"):format(#changes - 4), 0.55, 0.75, 1)
    end
    GameTooltip:Show()
end

local function drawWorthLine()
    local points = data.line
    for _, b in ipairs(chart.bars) do b:Hide() end
    for _, l in ipairs(chart.labels) do l:Hide() end
    local any = #points > 1
    chart.empty:SetShown(not any)
    chart.plot:SetShown(any)
    if not any then
        hideLine()
        for _, l in ipairs(chart.ylabels) do l:Hide() end
        return
    end
    local low, high = points[1][3], points[1][3]
    for _, p in ipairs(points) do
        low, high = math.min(low, p[3]), math.max(high, p[3])
    end
    local step
    low, high, step = ns.Axis(low, high, 4)
    local h = CHART_H + PLOT_Y - 26
    chart.plotH = h
    chart.yOf = function(v) return (v - low) / (high - low) * h end
    local n = math.floor((high - low) / step + 0.5)
    for i = 0, math.max(n, #chart.grid) do
        if i <= n then
            local g, l = gridLine(i + 1)
            local v = low + step * i
            g:ClearAllPoints()
            g:SetPoint("BOTTOMLEFT", 0, chart.yOf(v))
            g:SetPoint("BOTTOMRIGHT", 0, chart.yOf(v))
            l:ClearAllPoints()
            l:SetPoint("RIGHT", chart.plot, "BOTTOMLEFT", -6, chart.yOf(v))
            l:SetText(money(v))
            g:Show()
            l:Show()
        elseif chart.grid[i + 1] then
            chart.grid[i + 1]:Hide()
            chart.ylabels[i + 1]:Hide()
        end
    end
    for i = 2, #points do
        local line = chart.lines[i - 1]
        if not line then
            line = chart.plot:CreateLine(nil, "ARTWORK")
            line:SetThickness(2)
            line:SetColorTexture(C.gold[1], C.gold[2], C.gold[3], 1)
            chart.lines[i - 1] = line
        end
        line:SetStartPoint("BOTTOMLEFT", chart.plot, pointX(i - 1, #points), chart.yOf(points[i - 1][3]))
        line:SetEndPoint("BOTTOMLEFT", chart.plot, pointX(i, #points), chart.yOf(points[i][3]))
        line:Show()
    end
    for i = #points, #chart.lines do
        chart.lines[i]:Hide()
    end
    -- a blue square where something was kept or counted again
    chart.marks = chart.marks or {}
    local used = 0
    for i = 2, #points do
        if data.marks[i] then
            used = used + 1
            local mark = chart.marks[used]
            if not mark then
                mark = chart.plot:CreateTexture(nil, "OVERLAY")
                mark:SetSize(7, 7)
                ui.fill(mark, C.blue)
                chart.marks[used] = mark
            end
            mark:ClearAllPoints()
            mark:SetPoint("CENTER", chart.plot, "BOTTOMLEFT", pointX(i, #points), chart.yOf(points[i][3]))
            mark:Show()
        end
    end
    for i = used + 1, #chart.marks do
        chart.marks[i]:Hide()
    end
    -- four dates along the bottom
    local span = points[#points][1] - points[1][1]
    for i = 1, 4 do
        local label = chart.dates[i]
        if not label then
            label = text(chart.plot, 9, C.sub, "CENTER")
            chart.dates[i] = label
        end
        local index = nearest((i - 1) / 3 * plotWidth(), plotWidth(), #points)
        label:ClearAllPoints()
        label:SetPoint(i == 1 and "TOPLEFT" or i == 4 and "TOPRIGHT" or "TOP", chart.plot, "BOTTOMLEFT", (i - 1) / 3 * plotWidth(), -5)
        local format = data.step == HOUR and (span <= 2 * DAY and "%a %H:00" or "%a %d") or data.step == DAY and "%d %b" or "%b %Y"
        label:SetText(date(format, points[index][1]))
        label:Show()
    end
    chart.points = points
end

local function drawChart()
    local rows, m = data.days, mode()
    for _, option in ipairs(MODES) do
        ui.choose(chart[option.key], option.key == m)
    end
    -- two bars a day for gold in and out; one for the rest; net worth is a line
    local pair = m == "flow"
    chart.legend:SetText(m == "flow" and "Earned" or m == "net" and "Gained or lost"
        or m == "worth" and "Net worth" or "Net for each hour played")
    ui.fill(chart.keyA, m == "flow" and C.blue or m == "net" and C.good or C.gold)
    chart.keyB:SetShown(pair)
    chart.legendB:SetShown(pair)
    chart.legendB:SetText("Spent")
    if m == "worth" then
        drawWorthLine()
        return
    end
    hideLine()
    -- what each bar shows: one value, or two for gold in and out
    local values = {}
    for i, row in ipairs(rows) do
        if m == "flow" then
            values[i] = { row.earned, row.spent }
        elseif m == "net" then
            values[i] = { row.net }
        else
            values[i] = { row.perHour }
        end
    end
    local low, high, any = 0, 0, false
    for _, v in ipairs(values) do
        for _, x in ipairs(v) do
            if x then
                low, high = math.min(low, x), math.max(high, x)
                if x ~= 0 then any = true end
            end
        end
    end
    chart.empty:SetShown(not any)
    chart.plot:SetShown(any)
    if not any then
        for _, l in ipairs(chart.ylabels) do l:Hide() end
        return
    end
    local step
    low, high, step = ns.Axis(low, high, 4)
    local w, h = CHART_W - PLOT_X - 12, CHART_H + PLOT_Y - 26
    local function y(v) return (v - low) / (high - low) * h end
    local n = math.floor((high - low) / step + 0.5)
    for i = 0, math.max(n, #chart.grid) do
        if i <= n then
            local g, l = gridLine(i + 1)
            local v = low + step * i
            g:ClearAllPoints()
            g:SetPoint("BOTTOMLEFT", 0, y(v))
            g:SetPoint("BOTTOMRIGHT", 0, y(v))
            l:ClearAllPoints()
            l:SetPoint("RIGHT", chart.plot, "BOTTOMLEFT", -6, y(v))
            l:SetText(money(v))
            g:Show()
            l:Show()
        elseif chart.grid[i + 1] then
            chart.grid[i + 1]:Hide()
            chart.ylabels[i + 1]:Hide()
        end
    end
    local slot = w / #rows
    local bw = math.max(2, math.min(pair and 16 or 26, slot * (pair and 0.36 or 0.6)))
    local used, zero = 0, y(0)
    for i, row in ipairs(rows) do
        local cx = slot * (i - 0.5)
        for j, v in ipairs(values[i]) do
            used = used + 1
            local b = bar(used)
            b.row = row
            local top, bottom = math.max(y(v or 0), zero), math.min(y(v or 0), zero)
            b:ClearAllPoints()
            local x = pair and (j == 1 and cx - bw - 1 or cx + 1) or cx - bw / 2
            b:SetPoint("BOTTOMLEFT", chart.plot, "BOTTOMLEFT", x, bottom)
            b:SetSize(bw, math.max(1, top - bottom))
            local color = pair and (j == 1 and C.blue or C.orange)
                or m == "net" and ((v or 0) >= 0 and C.good or C.bad) or C.gold
            b.tex:SetColorTexture(color[1], color[2], color[3], row.label == "Today" and 1 or 0.85)
            b:SetShown(v ~= nil)
        end
        local label = chart.labels[i]
        if not label then
            label = text(chart.plot, 9, C.sub, "CENTER")
            chart.labels[i] = label
        end
        -- with a month of bars, every fifth day is named, counting back from today
        local every = #rows > 10 and 5 or 1
        label:SetShown((#rows - i) % every == 0)
        label:ClearAllPoints()
        label:SetPoint("TOP", chart.plot, "BOTTOMLEFT", cx, -5)
        label:SetText(row.label)
        colored(label, row.label == "Today" and C.value or C.sub)
    end
    for i = used + 1, #chart.bars do
        chart.bars[i]:Hide()
    end
    for i = #rows + 1, #chart.labels do
        chart.labels[i]:Hide()
    end
end

-- Today ---------------------------------------------------------------------------------------------

local FACTS = { { "earned", "Earned" }, { "played", "Played" }, { "spent", "Spent" }, { "hour", "Per hour" }, { "net", "Net worth" }, { "kills", "Kills" } }

local function splitBar(parent, y)
    local s = {}
    s.left = text(parent, 9.5, C.sub)
    s.left:SetPoint("TOPLEFT", 10, y)
    s.right = text(parent, 9.5, C.sub, "RIGHT")
    s.right:SetPoint("TOPRIGHT", -10, y)
    s.a = parent:CreateTexture(nil, "ARTWORK")
    s.a:SetHeight(4)
    s.b = parent:CreateTexture(nil, "ARTWORK")
    s.b:SetHeight(4)
    s.y = y - 14
    return s
end

local function drawSplit(s, a, b, labelA, labelB, ca, cb)
    local width = 270 - 20
    local total = a + b
    s.a:SetShown(total > 0)
    s.b:SetShown(total > 0)
    if total <= 0 then
        s.left:SetText(labelA .. " -")
        s.right:SetText("")
        return
    end
    local share = a / total
    s.left:SetText(("%s %d%%"):format(labelA, math.floor(share * 100 + 0.5)))
    s.right:SetText(("%s %d%%"):format(labelB, 100 - math.floor(share * 100 + 0.5)))
    local wa = math.floor(width * share)
    s.a:ClearAllPoints()
    s.a:SetPoint("TOPLEFT", 10, s.y)
    s.a:SetWidth(math.max(1, wa - 1))
    s.b:ClearAllPoints()
    s.b:SetPoint("TOPLEFT", 10 + wa + 1, s.y)
    s.b:SetWidth(math.max(1, width - wa - 1))
    s.a:SetShown(wa > 1)
    s.b:SetShown(width - wa > 1)
    ui.fill(s.a, ca)
    ui.fill(s.b, cb)
end

local function buildToday()
    local p = ui.panel(page, CHART_W + 10, -(STRIP_H + 12), W - CHART_W - 10, CHART_H, "Today")
    todayBox.panel = p
    todayBox.facts = {}
    for i, fact in ipairs(FACTS) do
        local col, rowN = (i - 1) % 2, math.floor((i - 1) / 2)
        local x, y = 10 + col * 132, -36 - rowN * 18
        local k = text(p, 10.5, C.sub)
        k:SetPoint("TOPLEFT", x, y)
        k:SetText(fact[2])
        local v = text(p, 10.5, C.value, "RIGHT")
        v:SetPoint("TOPRIGHT", p, "TOPLEFT", x + 118, y)
        todayBox.facts[fact[1]] = v
    end
    todayBox.loot = splitBar(p, -98)
    todayBox.sales = splitBar(p, -126)
    local links = { { "Spending", "spending" }, { "Zones", "farm" } }
    for i, link in ipairs(links) do
        local b = ui.chip(p, link[1], 120, 22)
        b:SetPoint("BOTTOMLEFT", 10 + (i - 1) * 130, 12)
        colored(b.label, C.gold)
        b:SetScript("OnClick", function() ns.OpenWindow(link[2]) end)
    end
end

local function drawToday()
    local t, f = data.today, todayBox.facts
    todayBox.panel.note:SetText(date("%A %d %b", time()) .. ", so far")
    f.earned:SetText(money(t.earnedTotal))
    f.spent:SetText(money(t.spentTotal))
    f.net:SetText(signedMoney(data.todayChange))
    colored(f.net, data.todayChange > 0 and C.good or data.todayChange < 0 and C.bad or C.value)
    f.played:SetText(ns.FormatPlayed(t.played))
    f.hour:SetText(t.perHour and money(t.perHour) or "-")
    f.kills:SetText(tostring(data.kills))
    local loot = (t.earned.loot or 0)
    local sales = (t.earned.vendor or 0) + (t.earned.auction or 0)
    drawSplit(todayBox.loot, loot, sales, "From loot", "from sales", C.gold, C.blue)
    drawSplit(todayBox.sales, t.earned.auction or 0, t.earned.vendor or 0, "Sold at auction", "to a vendor", C.blue, C.orange)
end

-- The three lists -------------------------------------------------------------------------------------

local function buildList(i, heading, note, color)
    local lw = (W - 20) / 3
    local p = ui.panel(page, (i - 1) * (lw + 10), -(STRIP_H + CHART_H + 24), lw, LIST_H, heading)
    p.note:SetText(note)
    local l = { panel = p, rows = {}, color = color, width = lw }
    for r = 1, LIST_ROWS do
        local y = -34 - (r - 1) * 25
        local row = {}
        row.rank = text(p, 9.5, C.sub)
        row.rank:SetPoint("TOPLEFT", 10, y)
        row.rank:SetText(tostring(r))
        row.name = text(p, 11, C.value)
        row.name:SetPoint("TOPLEFT", 24, y)
        row.name:SetWidth(lw - 130)
        row.value = text(p, 10.5, C.text, "RIGHT")
        row.value:SetPoint("TOPRIGHT", -10, y)
        row.track = p:CreateTexture(nil, "ARTWORK")
        row.track:SetPoint("TOPLEFT", 24, y - 14)
        row.track:SetPoint("TOPRIGHT", -10, y - 14)
        row.track:SetHeight(2)
        row.track:SetColorTexture(0.122, 0.118, 0.110, 1)
        row.fill = p:CreateTexture(nil, "OVERLAY")
        row.fill:SetPoint("TOPLEFT", 24, y - 14)
        row.fill:SetHeight(2)
        ui.fill(row.fill, color)
        l.rows[r] = row
    end
    l.more = text(p, 9.5, C.sub)
    l.more:SetPoint("BOTTOMLEFT", 10, 10)
    l.more:SetWidth(lw - 20)
    lists[i] = l
end

-- items: { name, value (for the bar), text, note }
local function drawList(l, items, more, empty)
    local top = 0
    for _, item in ipairs(items) do
        top = math.max(top, item.value or 0)
    end
    for r, row in ipairs(l.rows) do
        local item = items[r]
        for _, part in ipairs({ row.rank, row.name, row.value, row.track, row.fill }) do
            part:SetShown(item ~= nil)
        end
        if item then
            row.name:SetText(item.name)
            row.value:SetText(item.text .. (item.note and ("  |cff8a8a84" .. item.note .. "|r") or ""))
            local share = top > 0 and math.max(0, item.value or 0) / top or 0
            row.fill:SetWidth(math.max(1, (l.width - 34) * share))
            row.fill:SetShown(share > 0)
        end
    end
    l.more:SetText(#items == 0 and empty or more or "")
end

local function drawLists()
    local zones = {}
    for _, z in ipairs(data.zones) do
        if z.perHour and #zones < LIST_ROWS then
            zones[#zones + 1] = { name = z.name, value = z.perHour, text = money(z.perHour), note = ns.FormatPlayed(z.time) }
        end
    end
    local extraZones = #data.zones - #zones
    drawList(lists[1], zones, extraZones > 0 and ("and " .. extraZones .. " more zones") or nil,
        "A zone's gold an hour shows after 30 minutes there.")
    local mobs = {}
    for _, mob in ipairs(data.mobs) do
        if #mobs < LIST_ROWS then
            mobs[#mobs + 1] = { name = mob.name, value = mob.each, text = ui.unitMoney(mob.each), note = "x" .. mob.n }
        end
    end
    local extraMobs = #data.mobs - #mobs
    drawList(lists[2], mobs, extraMobs > 0 and ("and " .. extraMobs .. " more mobs and nodes") or nil,
        "Loot is counted by mob, herb and vein as you play.")
    local spent, total = {}, 0
    for _, s in ipairs(data.spent) do
        total = total + s.value
        if #spent < LIST_ROWS then
            spent[#spent + 1] = { name = s.name, value = s.value, text = money(s.value) }
        end
    end
    lists[3].panel.note:SetText(total > 0 and (money(total) .. " spent") or "spent")
    drawList(lists[3], spent, "Gold sent to your own characters is not counted.", "Nothing spent in this time.")
end

-- Records -------------------------------------------------------------------------------------------

local RECORDS = {
    { key = "bestDay", label = "BEST DAY", icon = "Interface\\Icons\\INV_Misc_Coin_02" },
    { key = "hour", label = "MOST AN HOUR", icon = "Interface\\Icons\\INV_Misc_PocketWatch_01" },
    { key = "mob", label = "BEST MOB", icon = "Interface\\Icons\\Ability_Rogue_Ambush" },
    { key = "seller", label = "BEST SELLER", icon = "Interface\\Icons\\INV_Misc_Bag_10" },
    { key = "pickup", label = "BIGGEST PICKUP", icon = "Interface\\Icons\\INV_Misc_Coin_06" },
    { key = "cost", label = "BIGGEST COST", icon = "Interface\\Icons\\INV_Misc_Coin_17" },
}

local function buildRecords()
    local p = ui.panel(page, 0, -(STRIP_H + CHART_H + LIST_H + 36), W, REC_H, "Records")
    records.panel = p
    local colW = (W - 30) / 2
    for i, r in ipairs(RECORDS) do
        local col, rowN = (i - 1) % 2, math.floor((i - 1) / 2)
        local x, y = 10 + col * (colW + 10), -32 - rowN * 34
        local item = {}
        item.icon = p:CreateTexture(nil, "ARTWORK")
        item.icon:SetSize(24, 24)
        item.icon:SetPoint("TOPLEFT", x, y)
        item.icon:SetTexture(r.icon)
        item.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        item.k = text(p, 8.5, C.sub)
        item.k:SetPoint("TOPLEFT", x + 32, y - 1)
        item.k:SetText(r.label)
        item.v = text(p, 11.5, C.value)
        item.v:SetPoint("TOPLEFT", x + 32, y - 12)
        item.w = text(p, 9.5, C.sub, "RIGHT")
        item.w:SetPoint("TOPRIGHT", p, "TOPLEFT", x + colW, y - 8)
        if rowN < 2 then
            hline(p, x, -(W - x - colW), y - 30)
        end
        records[r.key] = item
    end
end

local function catLabel(key)
    for _, cat in ipairs(ns.spendCategories) do
        if cat.key == key then return cat.label end
    end
    return key
end

local function drawRecords()
    local rec = data.records
    local function set(key, v, w)
        local item = records[key]
        item.v:SetText(v or "Nothing yet")
        colored(item.v, v and C.value or C.sub)
        item.w:SetText(w or "")
        item.icon:SetDesaturated(v == nil)
    end
    set("bestDay", rec.bestDay and signedMoney(rec.bestDay.net), rec.bestDay and dayName(rec.bestDay.day))
    set("hour", rec.hour and (money(rec.hour.perHour) .. " an hour"), rec.hour and (rec.hour.name .. ", " .. ns.FormatPlayed(rec.hour.time)))
    set("mob", rec.mob and rec.mob.name, rec.mob and (ui.unitMoney(rec.mob.each) .. " each, " .. rec.mob.n .. " looted"))
    set("seller", rec.seller and rec.seller.name, rec.seller and (rec.seller.qty .. " sold for " .. money(rec.seller.earned)))
    set("pickup", rec.pickup and money(rec.pickup.copper), rec.pickup and ((rec.pickup.zone or "") .. ", " .. dayName(rec.pickup.day)))
    set("cost", rec.cost and catLabel(rec.cost.cat), rec.cost and ("-" .. money(rec.cost.copper) .. ", " .. dayName(rec.cost.day)))
end

-- Building and drawing ---------------------------------------------------------------------------------

local function build(parent)
    page = CreateFrame("Frame", nil, parent)
    page:SetAllPoints()
    buildStrip()
    buildChart()
    buildToday()
    buildList(1, "Best zones", "gold an hour", C.gold)
    buildList(2, "Best mobs", "worth each", C.blue)
    buildList(3, "Where gold goes", "spent", C.orange)
    buildRecords()
    return page
end

local function draw()
    local c = ui.chart()
    data = ns.OverviewData({ allChars = c.all, group = ns.ViewedGroup(), seconds = ui.seconds() }, time())
    drawStrip()
    drawChart()
    drawToday()
    drawLists()
    drawRecords()
end

ns.AddPage({ key = "overview", label = "Overview", order = 1, icon = "Interface\\Icons\\INV_Misc_Coin_02",
    sub = "How your gold is doing, for the time and characters chosen.", build = build, draw = draw,
    height = STRIP_H + CHART_H + LIST_H + REC_H + 36 })
