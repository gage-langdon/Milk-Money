-- The menu page with where gold went, as a ring, and under it the spending one by one.

local _, ns = ...

local ui = ns.ui
local CX, CY, OUTER, INNER = 160, -124, 104, 64   -- the ring, in page coordinates
local C, W = ui.C, ui.CONTENT_W
-- the table: its title and search, its headings, its rows
local TITLE_Y, HEAD_Y, ROWS_Y, ROW_H = -264, -294, -316, 20

ns.SPEND_PAGE = 100
local COLUMNS = {
    { key = "when", label = "When", x = 6, width = 92, left = true },
    { key = "category", label = "Spent on", x = 104, width = 136, left = true, textual = true, filter = "values" },
    { key = "what", label = "What", x = 248, width = 322, left = true, textual = true },
    { key = "amount", label = "Amount", x = 580, width = 80, filter = "money" },
    { key = "zone", label = "Zone", x = 682, width = 122, left = true, textual = true, filter = "values" },
}
local history = {}          -- the table's frames
local rows = {}             -- the row frames, made as they are first needed
local pages, signature = 1, nil
local height = nil
local LEGEND_X = 310
-- The categorical colours, in a fixed order, stepped for this dark surface; grey is for "Other". Text never wears them.
local COLORS = {
    { 0.224, 0.529, 0.898 }, { 0.851, 0.349, 0.149 }, { 0.098, 0.620, 0.439 }, { 0.788, 0.522, 0.0 },
    { 0.835, 0.318, 0.506 }, { 0.047, 0.639, 0.047 }, { 0.565, 0.522, 0.914 }, { 0.540, 0.540, 0.520 },
    { 0.902, 0.404, 0.404 },
}

local page, ring, middle, middleLabel, empty
local spokes, legend, slices = {}, {}, {}

-- Slices, largest first: { key, label, copper, share, from, to (degrees clockwise from the top), color }. A category
-- keeps its color whatever its place.
function ns.Slices(totals, list)
    local sum, out = 0, {}
    for _, cat in ipairs(list) do
        sum = sum + (totals[cat.key] or 0)
    end
    for i, cat in ipairs(list) do
        local copper = totals[cat.key] or 0
        if copper > 0 then
            out[#out + 1] = { key = cat.key, label = cat.label, copper = copper, share = copper / sum, color = COLORS[i], order = i }
        end
    end
    table.sort(out, function(a, b)
        if a.copper ~= b.copper then
            return a.copper > b.copper
        end
        return a.order < b.order
    end)
    local at = 0
    for _, slice in ipairs(out) do
        slice.from, slice.to = at, at + slice.share * 360
        at = slice.to
    end
    return out, sum
end

-- Which slice lies at an offset from the ring's middle, if any.
function ns.SliceAt(list, dx, dy)
    local distance = math.sqrt(dx * dx + dy * dy)
    if distance < INNER or distance > OUTER then
        return nil
    end
    local degrees = (90 - math.deg(math.atan2(dy, dx))) % 360
    for _, slice in ipairs(list) do
        if degrees >= slice.from and degrees < slice.to then
            return slice
        end
    end
end

-- When a row's gold went. A day's row has no time of day.
local function whenText(row)
    local isToday = date("%Y-%m-%d", row.when) == date("%Y-%m-%d", time())
    if row.day then
        return isToday and "Today" or date("%d %b", row.when)
    end
    return (isToday and "Today " .. date("%H:%M", row.when)) or date("%d %b %H:%M", row.when)
end

local function cell(row, key)
    if key == "when" then
        return whenText(row)
    elseif key == "amount" then
        return ui.short(row.amount)
    elseif key == "what" then
        return row.what or (row.day and "|cff8a8a84Day total, not noted one by one|r") or "|cff8a8a84Not noted|r"
    end
    return row[key] or "-"
end

local function makeRow(i)
    local r = CreateFrame("Frame", nil, history.holder)
    r:SetSize(W, ROW_H)
    r:SetPoint("TOPLEFT", 0, ROWS_Y - (i - 1) * ROW_H)
    r:EnableMouse(true)
    local line = r:CreateTexture(nil, "BORDER")
    line:SetPoint("BOTTOMLEFT", 4, 0)
    line:SetPoint("BOTTOMRIGHT", -4, 0)
    line:SetHeight(1)
    line:SetColorTexture(0.102, 0.098, 0.094, 1)
    r.cells = {}
    for n, column in ipairs(COLUMNS) do
        local t = ui.fontString(r, 11, C.text[1], C.text[2], C.text[3])
        t:SetWordWrap(false)
        t:SetPoint("LEFT", column.x, 0)
        t:SetWidth(column.width)
        t:SetJustifyH(column.left and "LEFT" or "RIGHT")
        r.cells[n] = t
    end
    -- the whole of what a narrow cell may cut short
    r:SetScript("OnEnter", function(self)
        local row = self.spend
        if not row then
            return
        end
        GameTooltip:SetOwner(self, "ANCHOR_CURSOR")
        GameTooltip:AddDoubleLine(row.category, ui.short(row.amount), 1, 1, 1, 1, 1, 1)
        if row.what then
            GameTooltip:AddLine(row.what, 0.94, 0.94, 0.93, true)
        end
        for _, pair in ipairs({ { "At", row.at }, { "In", row.zone }, { "By", row.who } }) do
            if pair[2] and pair[2] ~= "" then
                GameTooltip:AddDoubleLine(pair[1], pair[2], 0.75, 0.75, 0.72, 0.94, 0.94, 0.93)
            end
        end
        GameTooltip:Show()
    end)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
    rows[i] = r
    return r
end

-- Anything that changes which rows are listed, or their order, starts again at the first hundred.
local function sameAsBefore(sorting)
    local c = ui.chart()
    local parts = { tostring(c.range), tostring(c.all), tostring(ns.ViewedGroup()), sorting.query, sorting:sortKey(),
        tostring(sorting:descending()) }
    local filters = {}
    for column, wanted in pairs(sorting.filters) do
        filters[#filters + 1] = column .. "=" .. tostring(wanted)
    end
    table.sort(filters)
    local now = table.concat(parts, "|") .. "|" .. table.concat(filters, ",")
    local same = now == signature
    signature = now
    return same
end

local function drawHistory()
    local c = ui.chart()
    local all = ns.SpendRows({ allChars = c.all, group = ns.ViewedGroup(), seconds = ui.seconds() }, time())
    local list = history.table:apply(all)
    for i, column in ipairs(COLUMNS) do
        history.table:header(history.headers[i], column)
    end
    if not sameAsBefore(history.table) then
        pages = 1
    end
    local shown = math.min(#list, pages * ns.SPEND_PAGE)
    for i = 1, math.max(shown, #rows) do
        if i <= shown then
            local r = rows[i] or makeRow(i)
            r.spend = list[i]
            for n, column in ipairs(COLUMNS) do
                r.cells[n]:SetText(cell(list[i], column.key))
            end
            r:Show()
        elseif rows[i] then
            rows[i].spend = nil
            rows[i]:Hide()
        end
    end
    history.clear:SetShown(history.table:active())
    local sum = 0
    for _, row in ipairs(list) do
        sum = sum + row.amount
    end
    local listed = history.table:active() and (#list .. " of " .. #all) or tostring(#list)
    history.summary:SetText(("%s %s  |cffc3c2b7·|r  %s spent"):format(listed, #list == 1 and "row" or "rows",
        ui.short(sum)))
    history.empty:SetShown(#list == 0)
    history.empty:SetText(#all > 0 and ns.NOTHING_MATCHES or "Nothing spent in this time.")
    local bottom = ROWS_Y - math.max(shown, 2) * ROW_H - 10
    local left = #list - shown
    history.more:SetShown(left > 0)
    history.more:SetText(("Load %d more  (showing %d of %d)"):format(math.min(left, ns.SPEND_PAGE), shown, #list))
    history.more:ClearAllPoints()
    history.more:SetPoint("TOP", history.holder, "TOPLEFT", W / 2, bottom)
    height = -bottom + (left > 0 and 32 or 0)
end

local function buildHistory()
    local holder = CreateFrame("Frame", nil, page)
    holder:SetAllPoints()
    history.holder = holder
    local rule = holder:CreateTexture(nil, "BORDER")
    rule:SetPoint("TOPLEFT", 0, TITLE_Y + 8)
    rule:SetSize(W, 1)
    ui.fill(rule, C.rule)
    local title = ui.fontString(holder, 12, C.gold[1], C.gold[2], C.gold[3])
    title:SetPoint("TOPLEFT", 6, TITLE_Y - 5)
    title:SetText("WHERE YOUR MONEY WENT")
    history.table = ui.table("spends", { columns = COLUMNS, setting = "spendSort", default = "when",
        search = function(row) return row.what or "", row.category, row.zone or "", row.who or "" end,
        changed = function() ui.refresh() end })
    local box = history.table:searchBox(holder, 180)
    box:SetPoint("TOPLEFT", 186, TITLE_Y)
    history.clear = history.table:clearButton(holder, 56)
    history.clear:SetPoint("TOPLEFT", 372, TITLE_Y)
    history.summary = ui.fontString(holder, 11, 0.76, 0.76, 0.72)
    history.summary:SetPoint("TOPRIGHT", holder, "TOPLEFT", W - 4, TITLE_Y - 5)
    history.summary:SetJustifyH("RIGHT")
    history.headers = {}
    for i, column in ipairs(COLUMNS) do
        local b = CreateFrame("Button", nil, holder)
        b:SetSize(column.width, 18)
        b:SetPoint("TOPLEFT", column.x, HEAD_Y)
        b.label = ui.fontString(b, 9, C.sub[1], C.sub[2], C.sub[3])
        b.label:SetPoint(column.left and "LEFT" or "RIGHT")
        b.label:SetText(column.label:upper())
        b.column = column
        history.headers[i] = b
    end
    history.empty = ui.fontString(holder, 11, C.sub[1], C.sub[2], C.sub[3])
    history.empty:SetPoint("TOP", holder, "TOPLEFT", W / 2, ROWS_Y - 14)
    history.more = ui.chip(holder, "Load more", 280, 24)
    history.more:SetScript("OnClick", function()
        pages = pages + 1
        ui.refresh()
    end)
end

local function draw()
    local c = ui.chart()
    local totals = ns.LedgerTotals(ns.Ledgers(c.all, ns.ViewedGroup()), ui.seconds(), time())
    local list, sum = ns.Slices(totals.spent, ns.spendCategories)
    slices = list
    empty:SetShown(#list == 0)
    for degree = 1, 360 do
        local spoke = spokes[degree]
        local slice
        for _, s in ipairs(list) do
            -- a one degree gap between slices keeps them apart
            if degree - 0.5 >= s.from and degree - 0.5 < s.to and (#list == 1 or degree - 0.5 >= s.from + 1) then
                slice = s
            end
        end
        spoke:SetShown(slice ~= nil)
        if slice then
            spoke:SetColorTexture(slice.color[1], slice.color[2], slice.color[3], 1)
        end
    end
    middle:SetText(#list > 0 and ui.short(sum) or "")
    middleLabel:SetText(#list > 0 and "spent" or "")
    for i, row in ipairs(legend) do
        local slice = list[i]
        row:SetShown(slice ~= nil)
        if slice then
            row.key:SetColorTexture(slice.color[1], slice.color[2], slice.color[3], 1)
            row.name:SetText(slice.label)
            row.amount:SetText(ui.short(slice.copper))
            row.share:SetText(("%d%%"):format(math.floor(slice.share * 100 + 0.5)))
        end
    end
    drawHistory()
end

local function hover(self)
    local scale = self:GetEffectiveScale()
    local x, y = GetCursorPosition()
    local left, bottom = self:GetLeft() or 0, self:GetBottom() or 0
    local dx, dy = x / scale - left - OUTER, y / scale - bottom - OUTER
    local slice = ns.SliceAt(slices, dx, dy)
    if slice then
        GameTooltip:SetOwner(self, "ANCHOR_CURSOR")
        GameTooltip:AddDoubleLine(slice.label, ui.short(slice.copper), 1, 1, 1, 1, 1, 1)
        GameTooltip:AddLine(("%d%% of the total"):format(math.floor(slice.share * 100 + 0.5)), 0.7, 0.7, 0.7)
        GameTooltip:Show()
    else
        GameTooltip:Hide()
    end
end

local function build(parent)
    page = CreateFrame("Frame", nil, parent)
    page:SetAllPoints()
    ring = CreateFrame("Frame", nil, page)
    ring:SetSize(OUTER * 2, OUTER * 2)
    ring:SetPoint("CENTER", page, "TOPLEFT", CX, CY)
    ring:EnableMouse(true)
    for degree = 1, 360 do
        local line = ring:CreateLine(nil, "ARTWORK")
        local a = math.rad(90 - (degree - 0.5))
        line:SetThickness(3)
        line:SetStartPoint("CENTER", ring, INNER * math.cos(a), INNER * math.sin(a))
        line:SetEndPoint("CENTER", ring, OUTER * math.cos(a), OUTER * math.sin(a))
        spokes[degree] = line
    end
    middle = ui.fontString(ring, 16)
    middle:SetPoint("CENTER", 0, 8)
    middleLabel = ui.fontString(ring, 11, 0.76, 0.76, 0.72)
    middleLabel:SetPoint("CENTER", 0, -12)
    ring:SetScript("OnEnter", function(self) self:SetScript("OnUpdate", hover) end)
    ring:SetScript("OnLeave", function(self)
        self:SetScript("OnUpdate", nil)
        GameTooltip:Hide()
    end)

    for i = 1, #ns.spendCategories do
        local row = CreateFrame("Frame", nil, page)
        row:SetSize(370, 22)
        row:SetPoint("TOPLEFT", LEGEND_X, -26 - (i - 1) * 25)
        row.key = row:CreateTexture(nil, "ARTWORK")
        row.key:SetSize(10, 10)
        row.key:SetPoint("LEFT", 0, 0)
        row.name = ui.fontString(row, 12)
        row.name:SetPoint("LEFT", 18, 0)
        row.amount = ui.fontString(row, 12)
        row.amount:SetWidth(110)
        row.amount:SetJustifyH("RIGHT")
        row.amount:SetPoint("LEFT", 190, 0)
        row.share = ui.fontString(row, 12, 0.76, 0.76, 0.72)
        row.share:SetWidth(50)
        row.share:SetJustifyH("RIGHT")
        row.share:SetPoint("LEFT", 306, 0)
        legend[i] = row
    end
    empty = ui.fontString(page, 13, 0.76, 0.76, 0.72)
    empty:SetPoint("TOP", page, "TOPLEFT", W / 2, CY)
    empty:SetText("Nothing recorded for this time yet.")
    buildHistory()
    return page
end

ns.AddPage({ key = "spending", label = "Spending", order = 4, icon = "Interface\\Icons\\INV_Misc_Coin_17",
    sub = "Where your gold goes.", build = build, draw = draw,
    height = function() return height end })
