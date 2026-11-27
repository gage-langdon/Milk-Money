-- The menu page with where gold went or came from, as a ring, and gold and experience per hour played.

local _, ns = ...

local ui = ns.ui
local CX, CY, OUTER, INNER = 160, -248, 104, 64   -- the ring, in page coordinates
local LEGEND_X = 310
-- The eight categorical colours, in a fixed order, stepped for this dark surface. Text never wears them.
local COLORS = {
    { 0.224, 0.529, 0.898 }, { 0.851, 0.349, 0.149 }, { 0.098, 0.620, 0.439 }, { 0.788, 0.522, 0.0 },
    { 0.835, 0.318, 0.506 }, { 0.047, 0.639, 0.047 }, { 0.565, 0.522, 0.914 }, { 0.902, 0.404, 0.404 },
}

local page, ring, middle, middleLabel, rates, empty
local spokes, legend, slices = {}, {}, {}

local function categories()
    return ui.chart().money == "earned" and ns.earnCategories or ns.spendCategories
end

-- Slices in category order: { key, label, copper, share, from, to (degrees clockwise from the top), color }
function ns.Slices(totals, list)
    local sum, out = 0, {}
    for _, cat in ipairs(list) do
        sum = sum + (totals[cat.key] or 0)
    end
    local at = 0
    for i, cat in ipairs(list) do
        local copper = totals[cat.key] or 0
        if copper > 0 then
            local share = copper / sum
            out[#out + 1] = { key = cat.key, label = cat.label, copper = copper, share = share, from = at, to = at + share * 360, color = COLORS[i] }
            at = at + share * 360
        end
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

local function perHourText(copper)
    if not copper then
        return "not enough play yet"
    end
    return ui.signed(copper) .. " an hour"
end

local function draw()
    local c = ui.chart()
    local totals = ns.LedgerTotals(ns.Ledgers(c.all, ns.ViewedGroup()), ui.seconds(), time())
    local kind = c.money == "earned" and "earned" or "spent"
    local list, sum = ns.Slices(totals[kind], categories())
    slices = list
    rates:SetText(("Earned %s, spent %s, net %s  |cffc3c2b7·|r  %s played  |cffc3c2b7·|r  gold %s, experience %s"):format(
        ui.short(totals.earnedTotal), ui.short(totals.spentTotal), ui.signed(totals.net),
        ("%.1f h"):format(totals.played / 3600), perHourText(totals.perHour),
        totals.xpPerHour and ("%.1fk an hour"):format(totals.xpPerHour / 1000) or "not enough play yet"))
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
    middleLabel:SetText(#list > 0 and (kind == "earned" and "earned" or "spent") or "")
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
    ui.buttonRow(page, 14, -64, { { key = "spent", label = "Spent", width = 66 }, { key = "earned", label = "Earned", width = 66 } },
        function() return ui.chart().money == "earned" and "earned" or "spent" end, function(v) ui.chart().money = v end)
    rates = ui.fontString(page, 11)
    rates:SetPoint("TOPLEFT", 162, -68)
    rates:SetWidth(ui.PAGE_W - 180)
    rates:SetJustifyH("LEFT")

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

    for i = 1, 8 do
        local row = CreateFrame("Frame", nil, page)
        row:SetSize(370, 22)
        row:SetPoint("TOPLEFT", LEGEND_X, -128 - (i - 1) * 26)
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
    empty:SetPoint("CENTER", 0, -20)
    empty:SetText("Nothing recorded for this time yet.")
    local note = ui.fontString(page, 11, 0.76, 0.76, 0.72)
    note:SetPoint("BOTTOMLEFT", 14, 10)
    note:SetText("Gold moved between your own characters is not counted. Per hour means per hour played.")
    return page
end

ns.AddPage({ key = "spending", label = "Spending", order = 4, icon = "Interface\\Icons\\INV_Misc_Coin_17",
    sub = "Where your gold goes, and where it comes from.", build = build, draw = draw })
