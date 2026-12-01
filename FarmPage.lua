-- Two menu pages that say where the gold is made. Zones: a strip of totals, the best zones, and the chosen zone in
-- detail with its best mobs. Mobs: the best mobs, herbs and veins, each with the zone it was looted in.

local _, ns = ...

local ui = ns.ui
local C = ui.C
local W = ui.CONTENT_W
local STRIP_H, ROW_H, HEAD_ROWS, DETAIL_H = 64, 20, 54, 206

-- "3 h 20 m", "12 m".
function ns.FormatPlayed(seconds)
    local minutes = math.floor(seconds / 60)
    if minutes >= 60 then
        return ("%d h %d m"):format(math.floor(minutes / 60), minutes % 60)
    end
    return ("%d m"):format(minutes)
end

local VIEWS = {
    zones = {
        heading = "Best zones", bar = "perHour",
        columns = {
            { key = "name", label = "Zone", x = 10, width = 190, left = true },
            { key = "time", label = "Time", x = 210, width = 80, help = "Time played in the zone." },
            { key = "coin", label = "Coin", x = 300, width = 90, help = "Gold looted from mobs, chests and the like." },
            { key = "items", label = "Items", x = 400, width = 90,
              help = "What the items looted would sell for, by your price settings: auction or vendor, whichever pays more." },
            { key = "quests", label = "Quests", x = 430, width = 70, optional = true,
              help = "Gold from quests handed in there." },
            { key = "total", label = "Total", x = 500, width = 84, help = "What was looted there, with quest gold when included." },
            { key = "perHour", label = "Gold an hour", x = 604, width = 190, left = true,
              help = "The total for each hour played there, after 30 minutes in the zone." },
        },
    },
    mobs = {
        heading = "Best mobs and nodes", bar = "each",
        columns = {
            { key = "name", label = "Mob or node", x = 10, width = 176, left = true },
            { key = "zone", label = "Zone", x = 190, width = 124, left = true,
              help = "Where it was looted: the zone, dungeon or other place with most of its loot." },
            { key = "n", label = "Looted", x = 316, width = 60,
              help = "How many were looted: kills, and nodes gathered. Bosses and rares are marked." },
            { key = "coin", label = "Coin", x = 380, width = 66, help = "Gold looted from them." },
            { key = "items", label = "Items", x = 450, width = 70,
              help = "What their items would sell for, by your price settings. Skinning a corpse adds to it." },
            { key = "total", label = "Total", x = 524, width = 70, help = "Coin and items." },
            { key = "each", label = "Each", x = 604, width = 190, left = true, help = "The total for one kill or node." },
        },
    },
}


local function text(parent, size, c, justify)
    local t = ui.fontString(parent, size, c[1], c[2], c[3])
    t:SetJustifyH(justify or "LEFT")
    t:SetWordWrap(false)
    return t
end

local function colored(t, c)
    t:SetTextColor(c[1], c[2], c[3])
end

-- Data ---------------------------------------------------------------------------------------------

-- Everything a page shows for o = { allChars, group, seconds, sort, view ("zones" or "mobs"), zone, quests }.
function ns.FarmPageData(o, now)
    local d = {}
    local scope = { allChars = o.allChars, group = o.group, seconds = o.seconds, sort = "total", quests = o.quests }
    local all = ns.FarmZones(scope, now)
    d.coin, d.items, d.quests, d.time, d.kills, d.looted = 0, 0, 0, 0, 0, 0
    for _, z in ipairs(all) do
        d.coin, d.items, d.quests = d.coin + z.coin, d.items + z.items, d.quests + z.quests
        d.time, d.kills, d.looted = d.time + z.time, d.kills + z.kills, d.looted + z.looted
    end
    d.total = d.coin + d.items + (o.quests and d.quests or 0)
    d.perHour = d.time >= ns.RATE_AFTER and d.total / (d.time / 3600) or nil
    -- which ones are listed goes by what they made; the table puts them in the order asked for
    scope.sort = o.view == "mobs" and "each" or "total"
    d.list = o.view == "mobs" and ns.FarmMobs(scope, now) or ns.FarmZones(scope, now)
    if o.view == "mobs" then
        -- the mobs page's own totals: of every mob and node listed
        d.mobCoin, d.mobItems, d.nodes, d.creatures, d.best = 0, 0, 0, 0, nil
        scope.sort = "each"
        for _, m in ipairs(ns.FarmMobs(scope, now)) do
            d.mobCoin, d.mobItems = d.mobCoin + m.coin, d.mobItems + m.items
            if m.key:sub(1, 2) == "o:" then d.nodes = d.nodes + m.n else d.creatures = d.creatures + m.n end
            d.best = d.best or m
        end
        d.mobCount = #ns.FarmMobs(scope, now)
        return d
    end
    for _, z in ipairs(all) do
        if z.perHour and (not d.bestZone or z.perHour > d.bestZone.perHour) then
            d.bestZone = z
        end
    end
    -- the zone in detail: the chosen one if it is still listed, else the best
    local zone
    for _, z in ipairs(all) do
        if z.name == o.zone then zone = z end
    end
    if not zone then
        scope.sort = "perHour"
        zone = ns.FarmZones(scope, now)[1]
    end
    d.zone = zone
    if zone then
        d.rank = 0
        scope.sort = "perHour"
        for i, z in ipairs(ns.FarmZones(scope, now)) do
            if z.name == zone.name then d.rank = i end
        end
        d.zoneCount = #all
        d.days = ns.FarmZoneDays(scope, now, zone.name)
        d.here = ns.FarmMobs({ allChars = o.allChars, group = o.group, seconds = o.seconds, sort = "each", zone = zone.name }, now)
    end
    return d
end

local TAGS = { boss = "|cffe0574aboss|r", rare = "|cff5fa8e8rare|r" }
local function tagged(tag)
    return TAGS[tag] and (TAGS[tag] .. " ") or ""
end

local tables = {}  -- "zones", "mobs" -> that page's table

-- A page of one kind: "zones" or "mobs". Each keeps its own state, and its own sort order.
local function makePage(kind)
    local page, data, height = nil, nil, 600
    local strip, tbl, detail, here = {}, {}, {}, {}
    local SORT = kind == "zones" and "farmSort" or "mobSort"

    local function view()
        return kind
    end

    local function withQuests()
        return kind == "zones" and ui.chart().zoneQuests == true
    end

    -- the columns on show: Quests only while quest gold is counted, the others closing up to make room
    local PLACES = { time = { 200, 66 }, coin = { 270, 76 }, items = { 350, 76 }, total = { 504, 80 } }
    local function shownColumns()
        local out = {}
        for _, column in ipairs(VIEWS[kind].columns) do
            if not column.optional or withQuests() then
                column.plain = column.plain or { column.x, column.width }
                local place = withQuests() and PLACES[column.key] or column.plain
                column.x, column.width = place[1], place[2]
                out[#out + 1] = column
            end
        end
        return out
    end

    local FILTERS = { time = "time", n = "count", zone = "values", coin = "money", items = "money", quests = "money",
        total = "money", perHour = "money", each = "money" }
    for _, column in ipairs(VIEWS[kind].columns) do
        column.textual = column.key == "name" or column.key == "zone" or nil
        column.filter = FILTERS[column.key]
    end
    if kind == "mobs" then
        -- filtered by zone, a mob is listed under every zone it was looted in, as in a zone's best mobs
        for _, column in ipairs(VIEWS[kind].columns) do
            if column.key == "zone" then
                column.any = function(row) return row.seen end
            end
        end
    end
    local sorting = ui.table(kind, { columns = VIEWS[kind].columns, setting = SORT, default = VIEWS[kind].bar,
        search = function(row) return row.name, row.zone or "" end,
        changed = function() ui.refresh() end })
    tables[kind] = sorting

    -- The strip ----------------------------------------------------------------------------------------

    local function stat(parent, x, w, big)
        local s = {}
        s.k = text(parent, 9, C.sub)
        s.k:SetPoint("TOPLEFT", x + 12, -10)
        s.v = text(parent, big and 20 or 14, big and C.gold or C.value)
        s.v:SetPoint("TOPLEFT", x + 12, big and -24 or -26)
        s.s = text(parent, 9.5, C.sub)
        s.s:SetPoint("TOPLEFT", x + 12, -48)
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
        local bigW = 236
        local w = (W - bigW) / 4
        strip.made = stat(p, 0, bigW, true)
        strip.hour = stat(p, bigW, w)
        strip.coin = stat(p, bigW + w, w)
        strip.items = stat(p, bigW + 2 * w, w)
        strip.quests = stat(p, bigW + 3 * w, w)
        local labels = kind == "zones" and { "MADE FROM LOOT", "PER HOUR", "COIN LOOTED", "ITEMS LOOTED", "BEST AN HOUR" }
            or { "LOOTED FROM MOBS AND NODES", "KILLS", "NODES GATHERED", "BEST EACH", "KINDS" }
        for i, key in ipairs({ "made", "hour", "coin", "items", "quests" }) do
            strip[key].k:SetText(labels[i])
        end
        strip.made.s:Hide()
        -- coin, items and quests as one split bar under the big number
        strip.parts = {}
        for i, c in ipairs({ C.gold, C.blue, C.orange }) do
            local t = p:CreateTexture(nil, "ARTWORK")
            t:SetHeight(4)
            ui.fill(t, c)
            strip.parts[i] = t
        end
        strip.legend = text(p, 9, C.sub)
        strip.legend:SetPoint("TOPLEFT", 104, -49)
        strip.legend:SetText("|cfff2c14ecoin|r  |cff3987e5items|r")
    end

    local function drawStrip()
        local d = data
        local parts, total = { d.coin, d.items, withQuests() and d.quests or nil }, d.total
        if kind == "zones" then
            strip.made.k:SetText(withQuests() and "MADE FROM LOOT AND QUESTS" or "MADE FROM LOOT")
            strip.legend:SetText("|cfff2c14ecoin|r  |cff3987e5items|r" .. (withQuests() and "  |cffd95926quests|r" or ""))
        end
        if kind == "mobs" then
            parts, total = { d.mobCoin, d.mobItems }, d.mobCoin + d.mobItems
            strip.made.v:SetText(ui.short(total))
            strip.hour.v:SetText(tostring(d.kills))
            strip.hour.s:SetText("mobs looted")
            strip.coin.v:SetText(tostring(d.nodes))
            strip.coin.s:SetText("herbs, veins and the like")
            strip.items.v:SetText(d.best and ui.unitMoney(d.best.each) or "-")
            strip.items.s:SetText(d.best and d.best.name or "")
            strip.quests.v:SetText(tostring(d.mobCount))
            strip.quests.s:SetText("mobs and nodes")
        end
        local x, width = 12, 86
        for i, t in ipairs(strip.parts) do
            local w = total > 0 and parts[i] and math.floor(width * parts[i] / total) or 0
            t:ClearAllPoints()
            t:SetPoint("TOPLEFT", x, -52)
            t:SetWidth(math.max(1, w - 1))
            t:SetShown(w > 1)
            x = x + w
        end
        if kind == "mobs" then
            return
        end
        strip.made.v:SetText(ui.short(d.total))
        strip.hour.v:SetText(d.perHour and ui.short(d.perHour) or "-")
        strip.hour.s:SetText(ns.FormatPlayed(d.time) .. " played")
        strip.coin.v:SetText(ui.short(d.coin))
        strip.coin.s:SetText(d.kills == 1 and "1 kill" or (d.kills .. " kills"))
        strip.items.v:SetText(ui.short(d.items))
        strip.items.s:SetText(d.looted .. " items, at sale value")
        strip.quests.v:SetText(d.bestZone and ui.short(d.bestZone.perHour) or "-")
        strip.quests.s:SetText(d.bestZone and d.bestZone.name or "after 30 minutes in a zone")
    end

    -- The table ------------------------------------------------------------------------------------------

    local function cell(row, key)
        local value = row[key]
        if key == "name" or key == "zone" then
            return value or "-"
        elseif value == nil then
            return "-"
        elseif key == "time" then
            return ns.FormatPlayed(value)
        elseif key == "n" then
            return tagged(row.tag) .. value
        elseif key == "each" then
            return ui.unitMoney(value)  -- small: keep the copper
        end
        return ui.short(value)
    end

    local function tableRow(i)
        local r = tbl.rows[i]
        if r then
            return r
        end
        r = CreateFrame("Button", nil, tbl.panel)
        r:SetSize(W - 2, ROW_H)
        r:SetPoint("TOPLEFT", 1, -HEAD_ROWS - (i - 1) * ROW_H)
        r.bg = r:CreateTexture(nil, "BACKGROUND", nil, 2)
        r.bg:SetAllPoints()
        ui.fill(r.bg, C.chosen)
        r.edge = r:CreateTexture(nil, "ARTWORK")
        r.edge:SetPoint("TOPLEFT")
        r.edge:SetPoint("BOTTOMLEFT")
        r.edge:SetWidth(2)
        ui.fill(r.edge, C.gold)
        local line = r:CreateTexture(nil, "BORDER")
        line:SetPoint("BOTTOMLEFT", 8, 0)
        line:SetPoint("BOTTOMRIGHT", -8, 0)
        line:SetHeight(1)
        line:SetColorTexture(0.102, 0.098, 0.094, 1)
        local hover = r:CreateTexture(nil, "HIGHLIGHT")
        hover:SetAllPoints()
        hover:SetColorTexture(1, 1, 1, 0.04)
        r.rank = text(r, 9.5, C.sub)
        r.rank:SetPoint("LEFT", 10, 0)
        r.cells = {}
        for c = 1, 7 do
            r.cells[c] = text(r, 11, C.text)
        end
        r.bar = r:CreateTexture(nil, "ARTWORK")
        r.bar:SetHeight(4)
        ui.fill(r.bar, C.gold)
        r:SetScript("OnClick", function(self)
            if view() == "zones" and self.row then
                ui.chart().farmZone = self.row.name  -- the one in detail on coming back
                ns.ShowZoneMobs(self.row.name)
            end
        end)
        tbl.rows[i] = r
        return r
    end

    local function buildTable()
        local p = ui.panel(page, 0, -(STRIP_H + 12), W, 200, "Best zones")
        tbl.panel = p
        tbl.rows = {}
        tbl.hint = text(p, 9.5, C.sub)
        tbl.hint:SetPoint("LEFT", p.heading, "RIGHT", 14, 0)
        local box = sorting:searchBox(p, 180, 18)
        box:SetPoint("TOPRIGHT", -8, -4)
        tbl.clear = sorting:clearButton(p, 52, 18)
        tbl.clear:SetPoint("TOPRIGHT", -194, -4)
        if kind == "zones" then
            tbl.quests = ui.chip(p, "Include quests", 104, 18)
            tbl.quests:SetPoint("TOPRIGHT", -252, -4)
            tbl.quests:SetScript("OnClick", function()
                local on = not ui.chart().zoneQuests
                ui.chart().zoneQuests = on
                if not on then
                    sorting.filters.quests = nil          -- a hidden column neither filters nor sorts
                    if ui.chart()[SORT] == "quests" then
                        ui.chart()[SORT] = VIEWS[kind].bar
                    end
                end
                ui.closeMenu()
                ui.refresh()
            end)
            ui.tip(tbl.quests, "Include quests", "Counts quest gold in the zone where each quest was handed in.")
        end
        if kind == "mobs" then
            tbl.zone = ui.chip(p, "All zones", 176, 18)
            tbl.zone:SetPoint("TOPRIGHT", -252, -4)
            tbl.zone.label:SetWidth(166)
            tbl.zone.label:SetWordWrap(false)
            tbl.zone.zoneFilter = true
            tbl.zone:SetScript("OnClick", function(self) sorting:openMenu(self, sorting.byKey.zone) end)
            ui.tip(tbl.zone, "Zone", "The mobs and nodes looted in one zone. Their figures cover every zone they were looted in.")
        end
        tbl.headers = {}  -- column key -> its heading
        for _, column in ipairs(VIEWS[kind].columns) do
            local b = CreateFrame("Button", nil, p)
            b.label = text(b, 9, C.sub)
            b.column = column
            tbl.headers[column.key] = b
        end
        tbl.headLine = p:CreateTexture(nil, "BORDER")
        tbl.headLine:SetPoint("TOPLEFT", 8, -HEAD_ROWS + 2)
        tbl.headLine:SetPoint("TOPRIGHT", -8, -HEAD_ROWS + 2)
        tbl.headLine:SetHeight(1)
        ui.fill(tbl.headLine, C.rule)
        tbl.foot = text(p, 9.5, C.sub)
        tbl.foot:SetPoint("BOTTOMLEFT", 10, 9)
        tbl.empty = text(p, 11, C.sub, "CENTER")
        tbl.empty:SetPoint("TOP", 0, -HEAD_ROWS - 14)
    end

    local function drawTable()
        local v = VIEWS[view()]
        local columns = shownColumns()
        if tbl.quests then
            ui.choose(tbl.quests, withQuests())
        end
        local list = sorting:apply(data.list)
        if tbl.zone then
            local zone = sorting.filters.zone
            tbl.zone:SetText((zone or "All zones") .. "  |cff8a8a84v|r")
            ui.choose(tbl.zone, zone ~= nil)
        end
        tbl.clear:SetShown(sorting:active())
        tbl.panel.heading:SetText(v.heading:upper())
        tbl.hint:SetText(view() == "zones" and "Click a zone for its mobs, a heading to sort" or "Click a heading to sort")
        local listed = {}
        for _, column in ipairs(columns) do
            listed[column.key] = true
        end
        for key, header in pairs(tbl.headers) do
            header:SetShown(listed[key] == true)
            if listed[key] then
                local column = header.column
                header:ClearAllPoints()
                header:SetPoint("TOPLEFT", column.x, -32)
                header:SetSize(column.width, 16)
                header.label:ClearAllPoints()
                header.label:SetPoint(column.left and "LEFT" or "RIGHT")
                header.label:SetText(column.label:upper())  -- the sorted and filtered ones are gold
                sorting:header(header, column)
            end
        end
        local top = 0
        for _, row in ipairs(list) do
            top = math.max(top, row[v.bar] or 0)
        end
        for i = 1, math.max(#list, #tbl.rows) do
            local row = list[i]
            if row then
                local r = tableRow(i)
                r.row = row
                r:Show()
                local picked = view() == "zones" and data.zone and row.name == data.zone.name
                r.bg:SetShown(picked)
                r.edge:SetShown(picked)
                r.rank:SetText(tostring(i))
                for c, t in ipairs(r.cells) do
                    local column = columns[c]
                    t:SetShown(column ~= nil)
                    if column then
                        t:ClearAllPoints()
                        local x = column.key == "name" and column.x + 18 or column.x
                        if column.key == v.bar then
                            -- the bar, then the amount after it
                            local share = top > 0 and (row[v.bar] or 0) / top or 0
                            r.bar:ClearAllPoints()
                            r.bar:SetPoint("LEFT", column.x, 0)
                            r.bar:SetWidth(math.max(1, 110 * share))
                            r.bar:SetShown(row[v.bar] ~= nil)
                            t:SetPoint("LEFT", column.x + 110 * share + 6, 0)
                            t:SetWidth(90)
                            t:SetJustifyH("LEFT")
                            t:SetText(row[v.bar] and cell(row, column.key) or (view() == "zones" and "under 30 minutes" or "-"))
                            colored(t, row[v.bar] and C.text or C.sub)
                        else
                            t:SetPoint("LEFT", x, 0)
                            t:SetWidth(column.width - (column.key == "name" and 18 or 0))
                            t:SetJustifyH(column.left and "LEFT" or "RIGHT")
                            t:SetText(cell(row, column.key))
                            colored(t, column.key == "name" and C.value or C.text)
                        end
                    end
                end
            elseif tbl.rows[i] then
                tbl.rows[i]:Hide()
            end
        end
        tbl.empty:SetShown(#list == 0)
        tbl.empty:SetText(#data.list > 0 and ns.NOTHING_MATCHES
            or "Nothing looted in this time yet. Loot is counted from now on, by zone and by mob.")
        local count = view() == "zones" and ns.TOP_ZONES or ns.TOP_MOBS
        local listed = sorting:active() and (#list .. " of " .. #data.list) or tostring(#list)
        tbl.foot:SetText(("%s %s. Each day keeps your best %d."):format(listed, view() == "zones" and "zones" or "mobs and nodes", count))
        local h = HEAD_ROWS + math.max(#list, 2) * ROW_H + 30
        tbl.panel:SetHeight(h)
        return h
    end

    -- The zone in detail -------------------------------------------------------------------------------------

    local FACTS = { { "time", "Time" }, { "perHour", "Per hour" }, { "coin", "Coin" }, { "kills", "Kills" },
        { "items", "Items" }, { "looted", "Items looted" }, { "total", "Total" }, { "average", "Your average" } }

    local function buildDetail()
        local half = (W - 10) / 2
        detail.panel = ui.panel(page, 0, 0, half, DETAIL_H, "")
        detail.facts, detail.labels = {}, {}
        for i, fact in ipairs(FACTS) do
            local col, rowN = (i - 1) % 2, math.floor((i - 1) / 2)
            local x, y = 10 + col * (half / 2), -36 - rowN * 18
            local k = text(detail.panel, 10.5, C.sub)
            k:SetPoint("TOPLEFT", x, y)
            k:SetText(fact[2])
            detail.labels[fact[1]] = k
            local v = text(detail.panel, 10.5, C.value, "RIGHT")
            v:SetPoint("TOPRIGHT", detail.panel, "TOPLEFT", x + half / 2 - 22, y)
            detail.facts[fact[1]] = v
        end
        detail.daysLabel = text(detail.panel, 9, C.sub)
        detail.daysLabel:SetPoint("TOPLEFT", 10, -114)
        detail.daysLabel:SetText("EACH DAY HERE, GOLD AN HOUR")
        detail.plot = CreateFrame("Frame", nil, detail.panel)
        detail.plot:SetPoint("BOTTOMLEFT", 10, 22)
        detail.plot:SetSize(half - 20, 52)
        detail.avg = detail.plot:CreateTexture(nil, "ARTWORK")
        detail.avg:SetHeight(1)
        ui.fill(detail.avg, C.sub)
        detail.avgLabel = text(detail.plot, 8.5, C.sub, "RIGHT")
        detail.avgLabel:SetText("your average")
        detail.bars, detail.barLabels, detail.dayLabels = {}, {}, {}

        here.panel = ui.panel(page, half + 10, 0, half, DETAIL_H, "Best mobs here")
        here.panel.note:SetText("worth each")
        here.rows = {}
        for r = 1, 6 do
            local y = -34 - (r - 1) * 25
            local row = {}
            row.rank = text(here.panel, 9.5, C.sub)
            row.rank:SetPoint("TOPLEFT", 10, y)
            row.rank:SetText(tostring(r))
            row.name = text(here.panel, 11, C.value)
            row.name:SetPoint("TOPLEFT", 24, y)
            row.name:SetWidth(half - 140)
            row.value = text(here.panel, 10.5, C.text, "RIGHT")
            row.value:SetPoint("TOPRIGHT", -10, y)
            row.fill = here.panel:CreateTexture(nil, "OVERLAY")
            row.fill:SetPoint("TOPLEFT", 24, y - 14)
            row.fill:SetHeight(2)
            ui.fill(row.fill, C.blue)
            here.rows[r] = row
        end
        here.empty = text(here.panel, 10, C.sub)
        here.empty:SetPoint("TOPLEFT", 10, -36)
        here.empty:SetText("No mobs looted here in this time.")
    end

    local function drawDetail(y)
        local d, z = data, data.zone
        detail.panel:SetPoint("TOPLEFT", 0, y)
        here.panel:SetPoint("TOPLEFT", (W - 10) / 2 + 10, y)
        detail.panel:SetShown(z ~= nil)
        here.panel:SetShown(z ~= nil)
        if not z then
            return 0
        end
        detail.panel.heading:SetText(z.name:upper())
        detail.panel.note:SetText(z.perHour and d.rank > 0 and ("#%d of %d zones"):format(d.rank, d.zoneCount) or "")
        local f = detail.facts
        f.time:SetText(ns.FormatPlayed(z.time))
        f.perHour:SetText(z.perHour and ui.short(z.perHour) or "-")
        colored(f.perHour, C.gold)
        f.coin:SetText(ui.short(z.coin))
        f.kills:SetText(tostring(z.kills))
        f.items:SetText(ui.short(z.items))
        f.looted:SetText(tostring(z.looted))
        detail.labels.total:SetText(withQuests() and "Quests" or "Total")
        f.total:SetText(ui.short(withQuests() and z.quests or z.total))
        f.average:SetText(d.perHour and (ui.short(d.perHour) .. " an hour") or "-")
        -- the last seven days played here
        local days = {}
        for i = math.max(1, #d.days - 6), #d.days do
            days[#days + 1] = d.days[i]
        end
        local high = d.perHour or 0
        for _, day in ipairs(days) do
            high = math.max(high, day.perHour or 0)
        end
        local w, h = (W - 10) / 2 - 20, 40
        local slot = 52
        for i = 1, math.max(#days, #detail.bars) do
            local day = days[i]
            if day and day.perHour and high > 0 then
                local b = detail.bars[i]
                if not b then
                    b = detail.plot:CreateTexture(nil, "ARTWORK")
                    ui.fill(b, C.gold)
                    detail.bars[i] = b
                    detail.barLabels[i] = text(detail.plot, 9, C.value, "CENTER")
                    detail.dayLabels[i] = text(detail.plot, 8.5, C.sub, "CENTER")
                end
                local bh = math.max(1, day.perHour / high * h)
                b:ClearAllPoints()
                b:SetPoint("BOTTOMLEFT", (i - 1) * slot + 6, 0)
                b:SetSize(32, bh)
                b:Show()
                detail.barLabels[i]:ClearAllPoints()
                detail.barLabels[i]:SetPoint("BOTTOM", detail.plot, "BOTTOMLEFT", (i - 1) * slot + 22, bh + 2)
                detail.barLabels[i]:SetText(ui.short(day.perHour))
                detail.barLabels[i]:Show()
                detail.dayLabels[i]:ClearAllPoints()
                detail.dayLabels[i]:SetPoint("TOP", detail.plot, "BOTTOMLEFT", (i - 1) * slot + 22, -4)
                detail.dayLabels[i]:SetText(day.day == date("%Y-%m-%d", time()) and "Today" or day.day:sub(6))
                detail.dayLabels[i]:Show()
            elseif detail.bars[i] then
                detail.bars[i]:Hide()
                detail.barLabels[i]:Hide()
                detail.dayLabels[i]:Hide()
            end
        end
        detail.avg:SetShown(d.perHour ~= nil and high > 0)
        detail.avgLabel:SetShown(d.perHour ~= nil and high > 0)
        if d.perHour and high > 0 then
            local ay = d.perHour / high * h
            detail.avg:ClearAllPoints()
            detail.avg:SetPoint("BOTTOMLEFT", 0, ay)
            detail.avg:SetPoint("BOTTOMRIGHT", 0, ay)
            detail.avgLabel:ClearAllPoints()
            detail.avgLabel:SetPoint("BOTTOMRIGHT", detail.plot, "BOTTOMRIGHT", 0, ay + 2)
        end
        -- the best mobs of the zone
        local top = 0
        for _, mob in ipairs(d.here) do
            top = math.max(top, mob.each or 0)
        end
        for r, row in ipairs(here.rows) do
            local mob = d.here[r]
            for _, part in ipairs({ row.rank, row.name, row.value, row.fill }) do
                part:SetShown(mob ~= nil)
            end
            if mob then
                row.name:SetText(mob.name)
                row.value:SetText(ui.unitMoney(mob.each) .. "  " .. tagged(mob.tag) .. "|cff8a8a84x" .. mob.n .. "|r")
                row.fill:SetWidth(math.max(1, ((W - 10) / 2 - 34) * (top > 0 and mob.each / top or 0)))
            end
        end
        here.empty:SetShown(#d.here == 0)
        return DETAIL_H
    end

    -- Building and drawing ---------------------------------------------------------------------------------

    local function build(parent)
        page = CreateFrame("Frame", nil, parent)
        page:SetAllPoints()
        buildStrip()
        buildTable()
        if kind == "zones" then
            buildDetail()
        end
        return page
    end

    local function draw()
        local c = ui.chart()
        data = ns.FarmPageData({ allChars = c.all, group = ns.ViewedGroup(), seconds = ui.seconds(),
            view = view(), zone = c.farmZone, quests = withQuests() }, time())
        drawStrip()
        local tableH = drawTable()
        local y = -(STRIP_H + 12 + tableH + 12)
        height = -y + (kind == "zones" and drawDetail(y) or 0)
    end


    return build, draw, function() return height end
end

-- The Mobs page showing one zone's, with whatever else narrowed it taken off.
function ns.ShowZoneMobs(zone)
    local sorting = tables.mobs
    sorting:clear()
    sorting.filters.zone = zone
    ns.OpenWindow("mobs")
end

local zonesBuild, zonesDraw, zonesHeight = makePage("zones")
ns.AddPage({ key = "farm", label = "Zones", order = 3, icon = "Interface\\Icons\\INV_Misc_Map_01",
    sub = "Where you make your gold: what you loot in each zone, and gold for each hour played there.",
    build = zonesBuild, draw = zonesDraw, height = zonesHeight })

local mobsBuild, mobsDraw, mobsHeight = makePage("mobs")
ns.AddPage({ key = "mobs", label = "Mobs", order = 3.5, icon = "Interface\\Icons\\Ability_Rogue_Ambush",
    sub = "What each mob, herb or vein is worth, and where you looted it.",
    build = mobsBuild, draw = mobsDraw, height = mobsHeight })
