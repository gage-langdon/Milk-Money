-- The Stats page of the menu: counts of what was done, gold and the totals of what was earned and spent over time,
-- and where the gold and the loot's worth came from.

local _, ns = ...

local ui = ns.ui
local C = ui.C
local W = ui.CONTENT_W
local DAY = 86400

local TILE_COLS, TILE_H = 4, 46
local CHART_Y, CHART_H = -4 * TILE_H - 34, 210
local BARS_Y = CHART_Y - CHART_H - 12
local BAR_ROWS, BAR_H = 12, 20
local HEIGHT = -BARS_Y + 40 + BAR_ROWS * BAR_H

local function money(key)
    return function(t) return ui.short(t[key]) end
end

local function number(key)
    return function(t) return tostring(t[key]) end
end

local function sumOf(prefix)
    return function(t)
        local total = 0
        for _, kind in ipairs(ns.LOOT_KINDS) do
            if kind.key ~= "quest" then
                total = total + t[prefix .. kind.key]
            end
        end
        return ui.short(total)
    end
end

ns.STAT_TILES = {
    { label = "ITEMS LOOTED", get = number("items") },
    { label = "WORTH OF ITEMS LOOTED", get = sumOf("value:") },
    { label = "COIN LOOTED", get = sumOf("coin:") },
    { label = "BODIES LOOTED", get = number("bodies") },
    { label = "QUESTS COMPLETED", get = number("quests") },
    { label = "GOLD FROM QUESTS", get = money("questGold") },
    { label = "CHESTS AND CRATES", get = number("chests") },
    { label = "POCKETS PICKED", get = number("pockets") },
    { label = "CORPSES SKINNED", get = number("skins") },
    { label = "ITEMS SKINNED", get = number("leather") },
    { label = "ORE VEINS MINED", get = number("veins") },
    { label = "HERB PLANTS PICKED", get = number("herbs") },
    { label = "FISHING CATCHES", get = number("catches") },
    { label = "LOCKBOXES OPENED", get = number("lockboxes") },
    { label = "FROM LOCKBOXES", get = function(t) return ui.short(t["value:lockbox"] + t["coin:lockbox"]) end },
    { label = "ITEMS DISENCHANTED", get = number("disenchants") },
}

local CHARTS = {
    { key = "gold", label = "Gold", width = 60, note = "the gold you held" },
    { key = "earned", label = "Total earned", width = 96, note = "all gold received, adding up" },
    { key = "spent", label = "Total spent", width = 90, note = "all gold spent, adding up" },
}

-- Data ---------------------------------------------------------------------------------------------

-- Points { time, copper } for a chart: "gold" from the net worth samples; "earned" and "spent" add up day by day.
function ns.StatSeries(kind, o, now)
    local points = {}
    if kind == "gold" then
        local used, first = {}, nil
        for _, samples in ipairs(ns.SampleLists(o.allChars, o.group)) do
            if #samples > 0 then
                used[#used + 1] = samples
                first = math.min(first or samples[1][1], samples[1][1])
            end
        end
        if not first then
            return points
        end
        local from = o.seconds and math.max(first, now - o.seconds) or first
        local n = now > from and 60 or 1
        for i = 1, n do
            local t = n > 1 and from + (now - from) * (i - 1) / (n - 1) or now
            local gold = 0
            for _, samples in ipairs(used) do
                gold = gold + (ns.ValueAt(samples, t, 4) or 0)
            end
            points[i] = { t, gold }
        end
        return points
    end
    local ledgers = ns.Ledgers(o.allChars, o.group)
    local earliest
    for _, ledger in ipairs(ledgers) do
        for day in pairs(ledger) do
            earliest = (not earliest or day < earliest) and day or earliest
        end
    end
    if not earliest then
        return points
    end
    local since = o.seconds and date("%Y-%m-%d", now - o.seconds + DAY) or earliest
    if since < earliest then
        since = earliest
    end
    local days = {}
    for i = 0, 1100 do
        local t = now - i * DAY
        local key = date("%Y-%m-%d", t)
        if key < since then
            break
        end
        table.insert(days, 1, { key, t })
    end
    if #days == 0 then
        return points
    end
    local total = 0
    points[1] = { days[1][2] - DAY, 0 }  -- from nothing, at the start of the time
    for _, day in ipairs(days) do
        for _, ledger in ipairs(ledgers) do
            for _, copper in pairs(ledger[day[1]] and ledger[day[1]][kind] or {}) do
                total = total + copper
            end
        end
        points[#points + 1] = { day[2], total }
    end
    return points
end

-- Bars { label, copper, share }, largest first.
local function bars(list)
    local sum, out = 0, {}
    for _, entry in ipairs(list) do
        if entry.copper > 0 then
            out[#out + 1] = entry
            sum = sum + entry.copper
        end
    end
    table.sort(out, function(a, b)
        if a.copper ~= b.copper then
            return a.copper > b.copper
        end
        return a.label < b.label
    end)
    for _, entry in ipairs(out) do
        entry.share = entry.copper / sum
    end
    return out, sum
end

-- Gold made, by how.
function ns.GoldSources(o, now)
    local totals = ns.LedgerTotals(ns.Ledgers(o.allChars, o.group), o.seconds, now)
    local list = {}
    for _, category in ipairs(ns.earnCategories) do
        list[#list + 1] = { label = category.label, copper = totals.earned[category.key] or 0 }
    end
    return bars(list)
end

-- What loot was worth, coin and items, by what was done to get it. An estimate: selling it later is gold received.
function ns.LootSources(stats)
    local list = {}
    for _, kind in ipairs(ns.LOOT_KINDS) do
        list[#list + 1] = { label = kind.label, copper = stats["value:" .. kind.key] + stats["coin:" .. kind.key] }
    end
    return bars(list)
end

-- The page ----------------------------------------------------------------------------------------

local page
local tiles, since = {}, nil
local chart = { lines = {}, grid = {}, labels = {}, dates = {}, chips = {} }
local sides = {}
local PLOT_X, PLOT_W, PLOT_H = 64, W - 80, CHART_H - 70

local function text(parent, size, c, justify)
    local t = ui.fontString(parent, size, c[1], c[2], c[3])
    t:SetJustifyH(justify or "LEFT")
    t:SetWordWrap(false)
    return t
end

local function buildTiles()
    local w = W / TILE_COLS
    for i, tile in ipairs(ns.STAT_TILES) do
        local col, row = (i - 1) % TILE_COLS, math.floor((i - 1) / TILE_COLS)
        local f = CreateFrame("Frame", nil, page)
        f:SetSize(w - 6, TILE_H - 6)
        f:SetPoint("TOPLEFT", col * w, -row * TILE_H)
        local bg = f:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints()
        ui.fill(bg, C.panel)
        ui.outline(f)
        local k = text(f, 9, C.sub)
        k:SetPoint("TOPLEFT", 10, -7)
        k:SetText(tile.label)
        local v = text(f, 14, C.value)
        v:SetPoint("TOPLEFT", 10, -21)
        tiles[i] = v
    end
    since = text(page, 10, C.sub)
    since:SetPoint("TOPLEFT", 4, -4 * TILE_H - 6)
end

local function buildChart()
    local p = ui.panel(page, 0, CHART_Y, W, CHART_H, "Over time")
    chart.panel = p
    local x = 100
    for _, option in ipairs(CHARTS) do
        local b = ui.chip(p, option.label, option.width, 17)
        b:SetPoint("TOPLEFT", x, -4)
        b:SetScript("OnClick", function()
            ui.chart().statsChart = option.key
            ui.refresh()
        end)
        chart.chips[option.key] = b
        x = x + option.width + 3
    end
    chart.plot = CreateFrame("Frame", nil, p)
    chart.plot:SetPoint("TOPLEFT", PLOT_X, -40)
    chart.plot:SetSize(PLOT_W, PLOT_H)
    chart.empty = text(p, 11, C.sub, "CENTER")
    chart.empty:SetPoint("CENTER", 0, -10)
    chart.empty:SetText("Nothing recorded in this time yet.")
    for i = 1, 5 do
        local g = chart.plot:CreateTexture(nil, "BACKGROUND")
        g:SetHeight(1)
        ui.fill(g, C.rule)
        chart.grid[i] = g
        local l = text(p, 9, C.sub, "RIGHT")
        l:SetWidth(PLOT_X - 8)
        chart.labels[i] = l
    end
    for i = 1, 4 do
        chart.dates[i] = text(chart.plot, 9, C.sub, "CENTER")
    end
end

local function drawChart(o, now)
    local kind = chart.chips[ui.chart().statsChart] and ui.chart().statsChart or "gold"
    for key, b in pairs(chart.chips) do
        ui.choose(b, key == kind)
    end
    for _, option in ipairs(CHARTS) do
        if option.key == kind then
            chart.panel.note:SetText(option.note)
        end
    end
    local points = ns.StatSeries(kind, o, now)
    local any = #points > 1
    chart.empty:SetShown(not any)
    chart.plot:SetShown(any)
    local low, high = 0, 0
    if any then
        low, high = points[1][2], points[1][2]
        for _, p in ipairs(points) do
            low, high = math.min(low, p[2]), math.max(high, p[2])
        end
    end
    local step
    low, high, step = ns.Axis(low, high, 4)
    local function y(v) return (v - low) / (high - low) * PLOT_H end
    local n = math.floor((high - low) / step + 0.5)
    for i = 1, 5 do
        local shown = any and i - 1 <= n
        chart.grid[i]:SetShown(shown)
        chart.labels[i]:SetShown(shown)
        if shown then
            local v = low + step * (i - 1)
            chart.grid[i]:ClearAllPoints()
            chart.grid[i]:SetPoint("BOTTOMLEFT", 0, y(v))
            chart.grid[i]:SetPoint("BOTTOMRIGHT", 0, y(v))
            chart.labels[i]:ClearAllPoints()
            chart.labels[i]:SetPoint("RIGHT", chart.plot, "BOTTOMLEFT", -6, y(v))
            chart.labels[i]:SetText(ui.short(v))
        end
    end
    local first, last = any and points[1][1], any and points[#points][1]
    local function x(t) return last > first and (t - first) / (last - first) * PLOT_W or PLOT_W end
    local used = 0
    for i = 2, any and #points or 0 do
        used = used + 1
        local line = chart.lines[used]
        if not line then
            line = chart.plot:CreateLine(nil, "ARTWORK")
            line:SetThickness(2)
            line:SetColorTexture(C.gold[1], C.gold[2], C.gold[3], 1)
            chart.lines[used] = line
        end
        line:SetStartPoint("BOTTOMLEFT", chart.plot, x(points[i - 1][1]), y(points[i - 1][2]))
        line:SetEndPoint("BOTTOMLEFT", chart.plot, x(points[i][1]), y(points[i][2]))
        line:Show()
    end
    for i = used + 1, #chart.lines do
        chart.lines[i]:Hide()
    end
    for i, label in ipairs(chart.dates) do
        label:SetShown(any)
        if any then
            local share = (i - 1) / 3
            label:ClearAllPoints()
            label:SetPoint(i == 1 and "TOPLEFT" or i == 4 and "TOPRIGHT" or "TOP", chart.plot, "BOTTOMLEFT", share * PLOT_W, -5)
            label:SetText(date(last - first <= 2 * DAY and "%a %H:00" or "%d %b", first + share * (last - first)))
        end
    end
end

local function buildSide(i, heading, color)
    local w = (W - 10) / 2
    local p = ui.panel(page, (i - 1) * (w + 10), BARS_Y, w, 40 + BAR_ROWS * BAR_H, heading)
    local side = { panel = p, rows = {}, width = w }
    for r = 1, BAR_ROWS do
        local y = -32 - (r - 1) * BAR_H
        local row = {}
        row.name = text(p, 11, C.value)
        row.name:SetPoint("TOPLEFT", 10, y)
        row.amount = text(p, 10.5, C.text, "RIGHT")
        row.amount:SetPoint("TOPRIGHT", -10, y)
        row.bar = p:CreateTexture(nil, "ARTWORK")
        row.bar:SetPoint("TOPLEFT", 10, y - 14)
        row.bar:SetHeight(2)
        ui.fill(row.bar, color)
        side.rows[r] = row
    end
    side.empty = text(p, 10, C.sub)
    side.empty:SetPoint("TOPLEFT", 10, -34)
    sides[i] = side
end

local function drawSide(side, list, sum, nothing)
    side.panel.note:SetText(sum > 0 and ui.short(sum) or "")
    for r, row in ipairs(side.rows) do
        local entry = list[r]
        row.name:SetShown(entry ~= nil)
        row.amount:SetShown(entry ~= nil)
        row.bar:SetShown(entry ~= nil)
        if entry then
            row.name:SetText(entry.label)
            row.amount:SetText(("%s  |cff8a8a84%d%%|r"):format(ui.short(entry.copper), math.floor(entry.share * 100 + 0.5)))
            row.bar:SetWidth(math.max(1, (side.width - 20) * entry.share))
        end
    end
    side.empty:SetShown(#list == 0)
    side.empty:SetText(nothing)
end

local function build(parent)
    page = CreateFrame("Frame", nil, parent)
    page:SetAllPoints()
    buildTiles()
    buildChart()
    buildSide(1, "Where your gold came from", C.gold)
    buildSide(2, "What your loot was worth", C.blue)
    return page
end

local function draw()
    local c = ui.chart()
    local o = { allChars = c.all, group = ns.ViewedGroup(), seconds = ui.seconds() }
    local now = time()
    local totals = ns.StatTotals(o, now)
    for i, tile in ipairs(ns.STAT_TILES) do
        tiles[i]:SetText(tile.get(totals))
    end
    since:SetText(ns.history.statsSince
        and ("Loot and activity are counted from %s, while history is recorded."):format(date("%d %b %Y", ns.history.statsSince))
        or "Loot and activity are counted from now on, while history is recorded.")
    drawChart(o, now)
    local gold, goldSum = ns.GoldSources(o, now)
    drawSide(sides[1], gold, goldSum, "No gold received in this time.")
    local loot, lootSum = ns.LootSources(totals)
    drawSide(sides[2], loot, lootSum, "Nothing looted in this time.")
end

ns.AddPage({ key = "stats", label = "Stats", rangeKey = "statsRange", order = 1.5, icon = "Interface\\Icons\\INV_Misc_Book_09",
    sub = "What you have done, and where your gold has come from.", build = build, draw = draw, height = HEIGHT })
