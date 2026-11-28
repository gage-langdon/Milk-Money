-- The Loot page of the menu: every pickup that is kept, or the same added up by item. Search, filters and sorting
-- work on all of them first; only then are the first hundred drawn, and "Load more" draws the next hundred.

local _, ns = ...

local ui = ns.ui
local C = ui.C
local W = ui.CONTENT_W

ns.LOOT_PAGE = 100
local ROW_H, HEAD_Y, ROWS_Y = 20, -30, -52

local VIEWS = {
    every = {
        label = "Every pickup", width = 100, setting = "lootSort", default = "when", noun = "pickups",
        columns = {
            { key = "when", label = "When", x = 6, width = 92, left = true },
            { key = "name", label = "Item", x = 104, width = 224, left = true, textual = true },
            { key = "count", label = "Count", x = 340, width = 46, filter = "count" },
            { key = "value", label = "Worth", x = 402, width = 86, filter = "money", help = "What it would have sold for then." },
            { key = "kind", label = "From", x = 506, width = 110, left = true, textual = true, filter = "values" },
            { key = "zone", label = "Zone", x = 628, width = 176, left = true, textual = true, filter = "values" },
        },
    },
    items = {
        label = "By item", width = 72, setting = "lootItemSort", default = "value", noun = "items",
        columns = {
            { key = "name", label = "Item", x = 6, width = 252, left = true, textual = true },
            { key = "count", label = "Looted", x = 270, width = 64, filter = "count" },
            { key = "times", label = "Times", x = 348, width = 56, filter = "count" },
            { key = "value", label = "Worth", x = 422, width = 96, filter = "money" },
            { key = "zone", label = "Mostly from", x = 538, width = 164, left = true, textual = true, filter = "values" },
            { key = "when", label = "Last", x = 708, width = 96 },
        },
    },
}

local page, empty, summary, foot, more
local views = {}            -- key -> { spec, table, headers, box, clear, chip }
local rows = {}             -- the row frames, made as they are first needed
local pages, signature = 1, nil
local height = 400

local function viewKey()
    return VIEWS[ui.chart().lootView] and ui.chart().lootView or "every"
end

local function whenText(t)
    if not t or t == 0 then
        return "-"
    end
    if date("%Y-%m-%d", t) == date("%Y-%m-%d", time()) then
        return "Today " .. date("%H:%M", t)
    end
    return date("%d %b %H:%M", t)
end

local function cell(row, key)
    if key == "when" then
        return whenText(row.when)
    elseif key == "name" then
        return row.link or row.name
    elseif key == "value" then
        return ui.short(row.value)
    end
    local v = row[key]
    return v == nil and "-" or tostring(v)
end

local function makeRow(i)
    local r = CreateFrame("Frame", nil, page)
    r:SetSize(W, ROW_H)
    r:SetPoint("TOPLEFT", 0, ROWS_Y - (i - 1) * ROW_H)
    r:EnableMouse(true)
    local line = r:CreateTexture(nil, "BORDER")
    line:SetPoint("BOTTOMLEFT", 4, 0)
    line:SetPoint("BOTTOMRIGHT", -4, 0)
    line:SetHeight(1)
    line:SetColorTexture(0.102, 0.098, 0.094, 1)
    r.cells = {}
    for c = 1, 6 do
        local t = ui.fontString(r, 11, C.text[1], C.text[2], C.text[3])
        t:SetWordWrap(false)
        r.cells[c] = t
    end
    r:SetScript("OnEnter", function(self)
        local row = self.loot
        if not (row and row.link) then
            return
        end
        GameTooltip:SetOwner(self, "ANCHOR_CURSOR")
        GameTooltip:SetHyperlink(row.link)
        if row.from and row.from ~= "" then
            GameTooltip:AddLine(" ")
            GameTooltip:AddDoubleLine("Looted from", row.from, 0.75, 0.75, 0.72, 0.94, 0.94, 0.93)
        end
        if row.who and row.who ~= "" then
            GameTooltip:AddDoubleLine("By", row.who, 0.75, 0.75, 0.72, 0.94, 0.94, 0.93)
        end
        GameTooltip:Show()
    end)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
    rows[i] = r
    return r
end

local function drawRow(r, spec, row)
    r.loot, r.view = row, spec
    for c, t in ipairs(r.cells) do
        local column = spec.columns[c]
        t:SetShown(column ~= nil)
        if column then
            t:ClearAllPoints()
            t:SetPoint("LEFT", column.x, 0)
            t:SetWidth(column.width)
            t:SetJustifyH(column.left and "LEFT" or "RIGHT")
            t:SetText(cell(row, column.key))
        end
    end
end

-- Anything that changes which rows are listed, or their order, starts again at the first hundred.
local function sameAsBefore(key, sorting)
    local c = ui.chart()
    local parts = { key, tostring(c.range), tostring(c.all), tostring(ns.ViewedGroup()), sorting.query, sorting:sortKey(),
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

local function draw()
    local c, key = ui.chart(), viewKey()
    local view = views[key]
    for other, v in pairs(views) do
        local on = other == key
        ui.choose(v.chip, on)
        v.box:SetShown(on)
        v.clear:SetShown(on and v.table:active())
        for _, header in ipairs(v.headers) do
            header:SetShown(on)
        end
    end
    local o = { allChars = c.all, group = ns.ViewedGroup(), seconds = ui.seconds() }
    local all = key == "items" and ns.LootByItem(o, time()) or ns.LootRows(o, time())
    local list = view.table:apply(all)
    for i, column in ipairs(view.spec.columns) do
        view.table:header(view.headers[i], column)
    end
    if not sameAsBefore(key, view.table) then
        pages = 1
    end
    local shown = math.min(#list, pages * ns.LOOT_PAGE)
    for i = 1, math.max(shown, #rows) do
        if i <= shown then
            local r = rows[i] or makeRow(i)
            drawRow(r, view.spec, list[i])
            r:Show()
        elseif rows[i] then
            rows[i].loot = nil
            rows[i]:Hide()
        end
    end
    local count, value = 0, 0
    for _, row in ipairs(list) do
        count, value = count + row.count, value + row.value
    end
    local listed = view.table:active() and (#list .. " of " .. #all) or tostring(#list)
    summary:SetText(("%s %s  |cffc3c2b7·|r  %d looted  |cffc3c2b7·|r  worth %s"):format(listed, view.spec.noun, count,
        ui.short(value)))
    empty:SetShown(#list == 0)
    empty:SetText(#all > 0 and ns.NOTHING_MATCHES
        or "Nothing here for this time yet. Loot is listed from when this version was installed, while history is recorded.")
    local bottom = ROWS_Y - math.max(shown, 2) * ROW_H - 10
    local left = #list - shown
    more:SetShown(left > 0)
    more:SetText(("Load %d more  (showing %d of %d)"):format(math.min(left, ns.LOOT_PAGE), shown, #list))
    more:ClearAllPoints()
    more:SetPoint("TOP", page, "TOPLEFT", W / 2, bottom)
    foot:ClearAllPoints()
    foot:SetPoint("TOPLEFT", 6, bottom - (left > 0 and 32 or 0))
    foot:SetText(key == "items" and not ui.seconds() and "All time counts every pickup recorded."
        or ("The last %d pickups of your account are kept."):format(ns.LOOT_KEPT))
    height = -bottom + (left > 0 and 32 or 0) + 24
end

local function build(parent)
    page = CreateFrame("Frame", nil, parent)
    page:SetAllPoints()
    local x = 0
    for _, key in ipairs({ "every", "items" }) do
        local spec = VIEWS[key]
        local chip = ui.chip(page, spec.label, spec.width, 22)
        chip:SetPoint("TOPLEFT", x, 0)
        chip:SetScript("OnClick", function()
            ui.closeMenu()
            ui.chart().lootView = key
            ui.refresh()
        end)
        x = x + spec.width + 4
        views[key] = { spec = spec, chip = chip, headers = {} }
    end
    for key, view in pairs(views) do
        local spec = view.spec
        view.table = ui.table("loot-" .. key, { columns = spec.columns, setting = spec.setting, default = spec.default,
            search = function(row) return row.name, row.zone or "", row.from or "" end,
            changed = function() ui.refresh() end })
        view.box = view.table:searchBox(page, 200)
        view.box:SetPoint("TOPLEFT", x + 12, 0)
        view.clear = view.table:clearButton(page, 56)
        view.clear:SetPoint("TOPLEFT", x + 218, 0)
        for i, column in ipairs(spec.columns) do
            local b = CreateFrame("Button", nil, page)
            b:SetSize(column.width, 18)
            b:SetPoint("TOPLEFT", column.x, HEAD_Y)
            b.label = ui.fontString(b, 9, C.sub[1], C.sub[2], C.sub[3])
            b.label:SetPoint(column.left and "LEFT" or "RIGHT")
            b.label:SetText(column.label:upper())
            b.column = column
            view.headers[i] = b
        end
    end
    summary = ui.fontString(page, 11, 0.76, 0.76, 0.72)
    summary:SetPoint("TOPRIGHT", page, "TOPLEFT", W - 4, -5)
    summary:SetJustifyH("RIGHT")
    empty = ui.fontString(page, 11, C.sub[1], C.sub[2], C.sub[3])
    empty:SetPoint("TOP", page, "TOPLEFT", W / 2, ROWS_Y - 14)
    more = ui.chip(page, "Load more", 280, 24)
    more:SetScript("OnClick", function()
        pages = pages + 1
        ui.refresh()
    end)
    foot = ui.fontString(page, 10, C.sub[1], C.sub[2], C.sub[3])
    return page
end

ns.AddPage({ key = "loot", label = "Loot", order = 3.7, icon = "Interface\\Icons\\INV_Box_02",
    sub = "What you looted, when and where, and what it was worth.", build = build, draw = draw,
    height = function() return height end })
