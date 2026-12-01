-- The menu window: a nav down the left, a header with the page's name and the time range, and the page
-- below it, which scrolls when it is taller than the window. Each page registers itself with ns.AddPage.

local _, ns = ...

local DAY = 86400
local WIDTH, HEIGHT = 1000, 620
local TITLE_H, NAV_W, HEAD_H = 28, 150, 52
local VIEW_H = HEIGHT - TITLE_H - HEAD_H - 2
-- Older pages are laid out for a 740 x 460 frame whose first 64 pixels used to sit under the tabs.
local PAGE_W, PAGE_H, OLD_TOP = 740, 460, 64
local FOOT = 40                                      -- the foot of the menu, for the Support button
local PAGE_LEFT = 16
local CONTENT_W = WIDTH - NAV_W - PAGE_LEFT - 24     -- what a page of the new kind may use

-- The menu's colours: dark panels, hairlines, gold for what is chosen. Text never wears the chart colours.
local C = {
    bg = { 0.051, 0.051, 0.055 }, side = { 0.071, 0.067, 0.063 }, edge = { 0.169, 0.157, 0.133 },
    panel = { 0.078, 0.078, 0.086 }, head = { 0.094, 0.090, 0.102 }, rule = { 0.137, 0.133, 0.125 },
    gold = { 0.949, 0.757, 0.306 }, label = { 0.788, 0.635, 0.290 }, value = { 0.937, 0.937, 0.918 },
    text = { 0.812, 0.812, 0.784 }, sub = { 0.541, 0.541, 0.518 }, chosen = { 0.165, 0.141, 0.086 },
    blue = { 0.224, 0.529, 0.898 }, orange = { 0.851, 0.349, 0.149 }, good = { 0.373, 0.749, 0.290 },
    bad = { 0.878, 0.341, 0.290 },
}

local function fill(region, c, alpha)
    region:SetColorTexture(c[1], c[2], c[3], alpha or 1)
end

-- A 1px line around a frame.
local function outline(f, c)
    local sides = {
        { "TOPLEFT", "TOPRIGHT", false }, { "BOTTOMLEFT", "BOTTOMRIGHT", false },
        { "TOPLEFT", "BOTTOMLEFT", true }, { "TOPRIGHT", "BOTTOMRIGHT", true },
    }
    for _, side in ipairs(sides) do
        local t = f:CreateTexture(nil, "BORDER")
        fill(t, c or C.edge)
        t:SetPoint(side[1])
        t:SetPoint(side[2])
        if side[3] then t:SetWidth(1) else t:SetHeight(1) end
    end
end

local ROWS, ROW_HEIGHT = 14, 20

local RANGES = {
    { key = "day", label = "Day", seconds = DAY },
    { key = "week", label = "Week", seconds = 7 * DAY },
    { key = "month", label = "30 days", seconds = 30 * DAY },
    { key = "all", label = "All" },
}

local COLUMNS = {
    { key = "name", label = "Item", x = 14, width = 160, left = true },
    { key = "where", label = "Sold at", x = 180, width = 56, left = true,
      help = "Where it was sold: Auction, Vendor, or Both." },
    { key = "qty", label = "Sold", x = 240, width = 56, help = "Units sold." },
    { key = "earned", label = "Earned", x = 300, width = 92, help = "Gold received, after the auction house cut." },
    { key = "each", label = "Each", x = 396, width = 76, help = "Earned for one." },
    { key = "vendor", label = "Vendor", x = 476, width = 66, help = "What a vendor pays for one." },
    { key = "spread", label = "Spread", x = 546, width = 66,
      help = "How much more one earned at auction than a vendor pays." },
    { key = "extra", label = "Extra", x = 616, width = 72,
      help = "The spread times the units sold at auction: what using the auction house gained you." },
}

local window
local refreshers = {}

-- page: key, label, width of the tab, build(parent) returning a frame, draw() called when it must update.
ns.pages = {}
-- page.order: where it sits in the nav (else after the others), page.gap: a line above it.
function ns.AddPage(page)
    page.index = #ns.pages + 1
    table.insert(ns.pages, page)
    table.sort(ns.pages, function(a, b)
        local x, y = a.order or 100, b.order or 100
        if x ~= y then
            return x < y
        end
        return a.index < b.index
    end)
end

local function chart()
    return ns.db.chart
end

-- Where the time range of the page on show is kept: most share one; a page with a rangeKey has its own.
local function rangeKey()
    for _, page in ipairs(ns.pages) do
        if page.key == chart().tab then
            return page.rangeKey or "range"
        end
    end
    return "range"
end

local function seconds()
    for _, range in ipairs(RANGES) do
        if range.key == chart()[rangeKey()] then
            return range.seconds
        end
    end
end

local function short(copper)
    local sign = copper < 0 and "-" or ""
    return sign .. ns.FormatMoney(math.abs(copper), ns.MoneyStyle(), false)
end

local function signed(copper)
    return (copper < 0 and "" or "+") .. short(copper)
end

-- Small values keep their copper.
local function unitMoney(copper)
    local sign = copper < 0 and "-" or ""
    return sign .. ns.FormatMoney(math.abs(copper), ns.MoneyStyle(), false)
end

local function refresh()
    if window and window:IsShown() then
        for _, func in ipairs(refreshers) do
            func()
        end
    end
end

local function fontString(parent, size, r, g, b)
    local text = parent:CreateFontString(nil, "OVERLAY")
    text:SetFont(STANDARD_TEXT_FONT, size, "")
    text:SetTextColor(r or 0.94, g or 0.94, b or 0.93)
    return text
end

local function tip(widget, label, help)
    widget:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine(label, 1, 1, 1)
        if help then
            GameTooltip:AddLine(help, nil, nil, nil, true)
        end
        GameTooltip:Show()
    end)
    widget:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)
end

-- A flat button with a hairline edge; chosen ones turn gold underneath.
local function chip(parent, label, width, height)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(width, height or 22)
    b.bg = b:CreateTexture(nil, "BACKGROUND")
    b.bg:SetAllPoints()
    fill(b.bg, C.head)
    outline(b)
    b.mark = b:CreateTexture(nil, "ARTWORK")
    b.mark:SetHeight(2)
    b.mark:SetPoint("BOTTOMLEFT", 1, 1)
    b.mark:SetPoint("BOTTOMRIGHT", -1, 1)
    fill(b.mark, C.gold)
    b.mark:Hide()
    b.label = fontString(b, 11, C.sub[1], C.sub[2], C.sub[3])
    b.label:SetPoint("CENTER")
    b:SetFontString(b.label)
    b:SetText(label)
    local hover = b:CreateTexture(nil, "HIGHLIGHT")
    hover:SetAllPoints()
    hover:SetColorTexture(1, 1, 1, 0.05)
    return b
end

local function choose(b, on)
    fill(b.bg, on and C.chosen or C.head)
    b.mark:SetShown(on)
    local c = on and C.value or C.sub
    b.label:SetTextColor(c[1], c[2], c[3])
end

-- A row of buttons of which one is chosen. Returns the x after the last one.
local function buttonRow(parent, x, y, options, get, set)
    for _, option in ipairs(options) do
        local b = chip(parent, option.label, option.width or 64, 22)
        b:SetPoint("TOPLEFT", x, y)
        b:SetScript("OnClick", function()
            set(option.key)
            refresh()
        end)
        table.insert(refreshers, function() choose(b, get() == option.key) end)
        x = x + (option.width or 64) + 4
    end
    return x + 16
end

-- A panel of a page: a dark box with a heading band; the heading in small capitals, a note on its right.
-- Returns the panel; panel.note is the note, panel.body the frame below the band.
local function panel(parent, x, y, w, h, heading)
    local p = CreateFrame("Frame", nil, parent)
    p:SetPoint("TOPLEFT", x, y)
    p:SetSize(w, h)
    local bg = p:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    fill(bg, C.panel)
    outline(p)
    local band = p:CreateTexture(nil, "BACKGROUND", nil, 1)
    band:SetPoint("TOPLEFT", 1, -1)
    band:SetPoint("TOPRIGHT", -1, -1)
    band:SetHeight(24)
    fill(band, C.head)
    local rule = p:CreateTexture(nil, "BORDER")
    rule:SetPoint("TOPLEFT", 1, -25)
    rule:SetPoint("TOPRIGHT", -1, -25)
    rule:SetHeight(1)
    fill(rule, C.rule)
    p.heading = fontString(p, 10, C.label[1], C.label[2], C.label[3])
    p.heading:SetPoint("TOPLEFT", 10, -8)
    p.heading:SetText(heading and heading:upper() or "")
    p.note = fontString(p, 10, C.sub[1], C.sub[2], C.sub[3])
    p.note:SetPoint("TOPRIGHT", -10, -8)
    p.note:SetJustifyH("RIGHT")
    return p
end

-- For pages in other files.
ns.ui = {
    PAGE_W = PAGE_W, PAGE_H = PAGE_H, CONTENT_W = CONTENT_W, C = C,
    chart = chart, seconds = seconds, short = short, signed = signed, unitMoney = unitMoney, refresh = refresh,
    fontString = fontString, tip = tip, buttonRow = buttonRow, chip = chip, choose = choose, panel = panel,
    fill = fill, outline = outline,
}

-- Best sellers -------------------------------------------------------------------------------------

local rowFrames, offset, sellers = {}, 0, {}
local summary, sellersTable, sellersClear
local sellerHeaders = {}

local function sellerColumns()
    local textual = { name = true, where = true }
    local filters = { qty = "count", earned = "money", each = "money", vendor = "money", spread = "money", extra = "money" }
    for _, column in ipairs(COLUMNS) do
        column.textual, column.filter = textual[column.key], filters[column.key]
    end
    return COLUMNS
end

local function cell(row, key)
    local value = row[key]
    if key == "name" or key == "where" then
        return value
    elseif value == nil then
        return "?"
    elseif key == "qty" then
        return tostring(value)
    elseif key == "spread" then
        return (value > 0 and "+" or "") .. unitMoney(value)
    elseif key == "earned" or key == "extra" then
        return short(value)
    end
    return unitMoney(value)
end

local function drawRows()
    offset = math.max(0, math.min(offset, #sellers - ROWS))
    for i = 1, ROWS do
        local f, row = rowFrames[i], sellers[i + offset]
        f.row = row
        f:SetShown(row ~= nil)
        if row then
            for c, column in ipairs(COLUMNS) do
                f.cells[c]:SetText(cell(row, column.key))
            end
        end
    end
    local earned, extra = 0, 0
    for _, row in ipairs(sellers) do
        earned = earned + row.earned
        extra = extra + (row.extra or 0)
    end
    if #sellers == 0 then
        summary:SetText(#sellersTable.rows > 0 and ns.NOTHING_MATCHES
            or "Nothing sold yet. Auction sales are read when you open your mailbox, vendor sales as you make them.")
    else
        local count = sellersTable:active() and (#sellers .. " of " .. #sellersTable.rows) or tostring(#sellers)
        summary:SetText(("%s items, %s earned, %s more than a vendor would have paid.%s"):format(count, short(earned), short(extra),
            #sellers > ROWS and " Scroll for more." or ""))
    end
end

local function drawSellers()
    local c = chart()
    sellers = sellersTable:apply(ns.BestSellers({ allChars = c.all, group = ns.ViewedGroup(), seconds = seconds(),
        source = c.source, types = c.types, sort = "earned" }, time()))
    for i, column in ipairs(COLUMNS) do
        sellersTable:header(sellerHeaders[i], column)
    end
    sellersClear:SetShown(sellersTable:active())
    drawRows()
end

local function buildSellersPage(parent)
    local page = CreateFrame("Frame", nil, parent)
    page:SetAllPoints()
    local x = buttonRow(page, 14, -64,
        { { key = "all", label = "All sales", width = 76 }, { key = "a", label = "Auction", width = 70 }, { key = "v", label = "Vendor", width = 66 } },
        function() return chart().source end, function(v) chart().source = v offset = 0 end)
    buttonRow(page, x, -64,
        { { key = "all", label = "All items", width = 76 }, { key = "materials", label = "Materials", width = 80 }, { key = "other", label = "Other", width = 60 } },
        function() return chart().types end, function(v) chart().types = v offset = 0 end)
    sellersTable = ns.ui.table("sellers", { columns = sellerColumns(), setting = "sort", default = "extra",
        search = function(row) return row.name end,
        changed = function() offset = 0 refresh() end })
    local box = sellersTable:searchBox(page, 160)
    box:SetPoint("TOPLEFT", 504, -64)
    sellersClear = sellersTable:clearButton(page, 56)
    sellersClear:SetPoint("TOPLEFT", 670, -64)
    for i, column in ipairs(COLUMNS) do
        local b = CreateFrame("Button", nil, page)
        b:SetSize(column.width, 18)
        b:SetPoint("TOPLEFT", column.x, -94)
        b.label = fontString(b, 11, 0.76, 0.76, 0.72)
        b.label:SetPoint(column.left and "LEFT" or "RIGHT")
        b.label:SetText(column.label)
        b.column = column
        sellerHeaders[i] = b
    end
    for i = 1, ROWS do
        local f = CreateFrame("Frame", nil, page)
        f:SetSize(PAGE_W - 20, ROW_HEIGHT)
        f:SetPoint("TOPLEFT", 10, -112 - (i - 1) * ROW_HEIGHT)
        f:EnableMouse(true)
        f.cells = {}
        for c, column in ipairs(COLUMNS) do
            local text = fontString(f, 12)
            text:SetWidth(column.width)
            text:SetJustifyH(column.left and "LEFT" or "RIGHT")
            text:SetWordWrap(false)
            text:SetPoint("LEFT", column.x - 10, 0)
            f.cells[c] = text
        end
        f:SetScript("OnEnter", function(self)
            if self.row and self.row.id then
                GameTooltip:SetOwner(self, "ANCHOR_CURSOR")
                GameTooltip:SetHyperlink("item:" .. self.row.id)
                GameTooltip:Show()
            end
        end)
        f:SetScript("OnLeave", function() GameTooltip:Hide() end)
        rowFrames[i] = f
    end
    page:EnableMouseWheel(true)
    page:SetScript("OnMouseWheel", function(_, delta)
        offset = offset - delta * 3
        drawRows()
    end)
    summary = fontString(page, 11, 0.76, 0.76, 0.72)
    summary:SetPoint("BOTTOMLEFT", 14, 10)
    return page
end

ns.AddPage({ key = "sellers", label = "Best sellers", order = 5, icon = "Interface\\Icons\\INV_Misc_Bag_10",
    sub = "What you sold, what it earned, and how much more the auction house paid than a vendor.", build = buildSellersPage, draw = drawSellers })

-- Characters ---------------------------------------------------------------------------------------

local CHARACTER_COLUMNS = {
    { field = "name", label = "Character", x = 44, width = 132, left = true },
    { field = "gold", label = "Gold", x = 178, width = 82 },
    { field = "vendor", label = "To vendor", x = 262, width = 82 },
    { field = "pending", label = "Pending", x = 346, width = 82 },
    { field = "mail", label = "In mail", x = 430, width = 82 },
    { field = "auction", label = "To auction", x = 514, width = 82 },
    { field = "total", label = "Total", x = 598, width = 90 },
}
local CHARACTER_ROWS = 12

local characterRows, characterOffset, characters = {}, 0, {}
local characterTotal, panelBox
local characterTable, characterClear, characterNote
local characterHeaders = {}
local CHARACTER_NOTE = "Characters appear here after you play them once."
local GROUP_NOTE = "Only characters of this server and faction are added up."
local groupName, groupSwitch

local function characterColumns()
    for _, column in ipairs(CHARACTER_COLUMNS) do
        local field = column.field
        column.key = field
        if field == "name" then
            column.textual = true
        else
            column.filter = "money"
            column.get = function(char)
                if field == "total" then return char.total end
                return char.amounts[field]
            end
        end
    end
    return CHARACTER_COLUMNS
end

local function drawCharacters()
    characters = characterTable:apply(ns.CharacterList(ns.ViewedGroup()))
    for i, column in ipairs(CHARACTER_COLUMNS) do
        characterTable:header(characterHeaders[i], column)
    end
    characterClear:SetShown(characterTable:active())
    characterNote:SetText(#characters == 0 and #characterTable.rows > 0 and ns.NOTHING_MATCHES or CHARACTER_NOTE)
    characterOffset = math.max(0, math.min(characterOffset, #characters - CHARACTER_ROWS))
    for i = 1, CHARACTER_ROWS do
        local f, char = characterRows[i], characters[i + characterOffset]
        f.char = char
        f:SetShown(char ~= nil)
        if char then
            f.box:SetChecked(char.included)
            f:SetAlpha(char.included and 1 or 0.45)
            for c, column in ipairs(CHARACTER_COLUMNS) do
                local value = column.field == "total" and char.total or char.amounts[column.field]
                f.cells[c]:SetText(column.field == "name" and char.name or short(value))
            end
        end
    end
    local sum, count = ns.CombinedAmounts(ns.ViewedGroup())
    for c, column in ipairs(CHARACTER_COLUMNS) do
        local value = column.field == "total" and ns.Sum(sum) or sum[column.field]
        characterTotal[c]:SetText(column.field == "name" and ("Total of %d ticked"):format(count) or short(value))
    end
    panelBox:SetChecked(ns.char.panelAll)
    groupName:SetText(ns.ViewedGroup() or "Unknown server")
    groupSwitch:SetShown(#ns.Groups() > 1)
end

local function buildCharactersPage(parent)
    local page = CreateFrame("Frame", nil, parent)
    page:SetAllPoints()
    groupName = fontString(page, 14, C.gold[1], C.gold[2], C.gold[3])
    groupName:SetPoint("TOPLEFT", 14, -64)
    local groupNote = fontString(page, 11, C.sub[1], C.sub[2], C.sub[3])
    groupNote:SetPoint("TOPLEFT", 14, -82)
    groupNote:SetText(GROUP_NOTE)
    groupSwitch = chip(page, "Switch server", 94, 20)
    groupSwitch:SetPoint("LEFT", groupName, "RIGHT", 12, 0)
    tip(groupSwitch, "Switch server", "The next server and faction you have characters on.")
    groupSwitch:SetScript("OnClick", function()
        ns.PickNextGroup()
        chart().all = true
        offset, characterOffset = 0, 0
        refresh()
    end)
    panelBox = CreateFrame("CheckButton", nil, page, "UICheckButtonTemplate")
    panelBox:SetSize(22, 22)
    panelBox:SetPoint("TOPLEFT", 14, -102)
    local caption = fontString(page, 12)
    caption:SetPoint("LEFT", panelBox, "RIGHT", 4, 0)
    caption:SetText("Show every ticked character's items to vendor and auction on this character's panel")
    panelBox:SetScript("OnClick", function(self)
        ns.char.panelAll = self:GetChecked() and true or false
        ns.ApplySettings()
    end)
    characterTable = ns.ui.table("characters", { columns = characterColumns(), setting = "charSort", default = "total",
        search = function(char) return char.name end,
        changed = function() characterOffset = 0 refresh() end })
    local box = characterTable:searchBox(page, 100)
    box:SetPoint("TOPLEFT", 564, -102)
    characterClear = characterTable:clearButton(page, 56)
    characterClear:SetPoint("TOPLEFT", 670, -102)
    for i, column in ipairs(CHARACTER_COLUMNS) do
        local b = CreateFrame("Button", nil, page)
        b:SetSize(column.width, 18)
        b:SetPoint("TOPLEFT", column.x, -132)
        b.label = fontString(b, 11, 0.76, 0.76, 0.72)
        b.label:SetPoint(column.left and "LEFT" or "RIGHT")
        b.label:SetText(column.label)
        b.column = column
        characterHeaders[i] = b
    end
    for i = 1, CHARACTER_ROWS do
        local f = CreateFrame("Frame", nil, page)
        f:SetSize(PAGE_W - 20, 22)
        f:SetPoint("TOPLEFT", 10, -150 - (i - 1) * 22)
        f:EnableMouse(true)
        f.box = CreateFrame("CheckButton", nil, f, "UICheckButtonTemplate")
        f.box:SetSize(22, 22)
        f.box:SetPoint("LEFT", 4, 0)
        f.box:SetScript("OnClick", function(self)
            ns.SetIncluded(f.char.key, self:GetChecked())
            ns.ApplySettings()
        end)
        f.cells = {}
        for c, column in ipairs(CHARACTER_COLUMNS) do
            local text = fontString(f, 12)
            text:SetWidth(column.width)
            text:SetJustifyH(column.left and "LEFT" or "RIGHT")
            text:SetWordWrap(false)
            text:SetPoint("LEFT", column.x - 10, 0)
            f.cells[c] = text
        end
        f:SetScript("OnEnter", function(self)
            if not self.char then
                return
            end
            GameTooltip:SetOwner(self, "ANCHOR_CURSOR")
            GameTooltip:AddLine(self.char.key, 1, 1, 1)
            GameTooltip:AddLine(self.char.own and "Now" or "As of " .. date("%a %b %d, %H:%M", self.char.amounts.t), 0.7, 0.7, 0.7)
            GameTooltip:AddDoubleLine("Liquid", short(self.char.amounts.liquid), 1, 1, 1, 1, 1, 1)
            GameTooltip:Show()
        end)
        f:SetScript("OnLeave", function() GameTooltip:Hide() end)
        characterRows[i] = f
    end
    characterTotal = {}
    for c, column in ipairs(CHARACTER_COLUMNS) do
        local text = fontString(page, 12, 1, 0.82, 0)
        text:SetWidth(column.width)
        text:SetJustifyH(column.left and "LEFT" or "RIGHT")
        text:SetPoint("TOPLEFT", column.x, -150 - CHARACTER_ROWS * 22 - 4)
        characterTotal[c] = text
    end
    local note = fontString(page, 11, 0.76, 0.76, 0.72)
    note:SetPoint("BOTTOMLEFT", 14, 10)
    note:SetText(CHARACTER_NOTE)
    characterNote = note
    page:EnableMouseWheel(true)
    page:SetScript("OnMouseWheel", function(_, delta)
        characterOffset = characterOffset - delta
        drawCharacters()
    end)
    return page
end

ns.AddPage({ key = "characters", label = "Characters", order = 8, icon = "Interface\\Icons\\Achievement_Character_Human_Male",
    sub = "Which characters count, and what each one holds.", build = buildCharactersPage, draw = drawCharacters, noRange = true })

-- The window ---------------------------------------------------------------------------------------

-- page.icon, page.title (the header, else the label), page.sub (one line under it), page.height (a number or a
-- function: how tall the page is, for scrolling). A page without a height is an older one, 740 x 460.
local function currentPage()
    for _, page in ipairs(ns.pages) do
        if page.key == chart().tab then
            return page
        end
    end
    return ns.pages[1]
end

local scroll, child, track, thumb
local scrolled, pageHeight = 0, VIEW_H

local function placeThumb()
    local room = pageHeight - VIEW_H
    track:SetShown(room > 0)
    thumb:SetShown(room > 0)
    if room > 0 then
        local h = math.max(30, (VIEW_H - 12) * VIEW_H / pageHeight)
        thumb:SetHeight(h)
        thumb:ClearAllPoints()
        thumb:SetPoint("TOP", track, "TOP", 0, -(VIEW_H - 12 - h) * scrolled / room)
    end
end

function ns.ScrollWindow(to)
    scrolled = math.max(0, math.min(to, pageHeight - VIEW_H))
    scroll:SetVerticalScroll(scrolled)
    placeThumb()
end

local function navButton(parent, page, y)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(NAV_W - 1, 28)
    b:SetPoint("TOPLEFT", 0, y)
    local bg = b:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    fill(bg, C.chosen)
    local bar = b:CreateTexture(nil, "ARTWORK")
    bar:SetPoint("TOPLEFT")
    bar:SetPoint("BOTTOMLEFT")
    bar:SetWidth(2)
    fill(bar, C.gold)
    local icon = b:CreateTexture(nil, "ARTWORK")
    icon:SetSize(16, 16)
    icon:SetPoint("LEFT", 14, 0)
    icon:SetTexture(page.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    local label = fontString(b, 12, C.text[1], C.text[2], C.text[3])
    label:SetPoint("LEFT", icon, "RIGHT", 9, 0)
    b:SetFontString(label)
    b:SetText(page.label)
    local count = fontString(b, 10, C.sub[1], C.sub[2], C.sub[3])
    count:SetPoint("RIGHT", -12, 0)
    local hover = b:CreateTexture(nil, "HIGHLIGHT")
    hover:SetAllPoints()
    hover:SetColorTexture(1, 1, 1, 0.04)
    b:SetScript("OnClick", function()
        ns.ui.closeMenu()
        chart().tab = page.key
        ns.ScrollWindow(0)
        refresh()
    end)
    table.insert(refreshers, function()
        local on = currentPage() == page
        bg:SetShown(on)
        bar:SetShown(on)
        local c = on and C.value or C.text
        label:SetTextColor(c[1], c[2], c[3])
        local n = page.count and page.count()
        count:SetText(n and n > 0 and tostring(n) or "")
    end)
    return b
end

local DISCORD = "https://discord.gg/nvr6Dak3wg"
local BLURPLE = { 0.345, 0.396, 0.949 }  -- Discord's own purple, #5865F2

local COPY = "Ctrl+C to copy, then paste into your browser"

-- The game lets no addon open a web page, so the address is put in a box, selected, ready to be copied.
local function linkBox(parent, width)
    local box = CreateFrame("EditBox", nil, parent)
    box:SetSize(width, 20)
    box:SetAutoFocus(false)
    box:SetFont(STANDARD_TEXT_FONT, 11, "")
    box:SetTextInsets(7, 7, 0, 0)
    local boxBg = box:CreateTexture(nil, "BACKGROUND")
    boxBg:SetAllPoints()
    fill(boxBg, C.head)
    outline(box)
    local function select()
        box:SetText(DISCORD)
        box:SetFocus()
        box:HighlightText()
    end
    box:SetText(DISCORD)
    box:SetScript("OnTextChanged", function(_, typed) if typed then select() end end)  -- the address stays whole
    box:SetScript("OnMouseUp", select)
    box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    box:SetScript("OnHide", function(self) self:ClearFocus() end)  -- a box out of sight must not take the keys
    box.select = select
    return box
end

-- Support: reached from the foot of the menu, not from its list of pages ------------------------------------------

local supportLink

ns.AddPage({ key = "support", label = "Support", order = 99, foot = true, noRange = true,
    sub = "Bugs, requests and ideas.", height = 120, draw = function() end,
    build = function(parent)
        local page = CreateFrame("Frame", nil, parent)
        page:SetAllPoints()
        local function line(size, c, y, words)
            local text = fontString(page, size, c[1], c[2], c[3])
            text:SetPoint("TOPLEFT", 0, y)
            text:SetText(words)
        end
        line(15, C.gold, -8, "Join the Milk Money Discord")
        line(12, C.text, -36, "Found a bug? Want something changed, or have an idea? Come and tell us there.")
        supportLink = linkBox(page, 300)
        supportLink:SetPoint("TOPLEFT", 0, -62)
        line(10.5, C.sub, -90, COPY)
        return page
    end })

local function discordBox(parent)
    local card = CreateFrame("Frame", "MilkMoneyDiscord", parent)
    card:SetSize(260, 56)
    card:SetFrameStrata("DIALOG")
    card:EnableMouse(true)  -- a click on the card must not reach the page behind it
    local bg = card:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    fill(bg, C.bg)
    outline(card, BLURPLE)
    local label = fontString(card, 10.5, C.sub[1], C.sub[2], C.sub[3])
    label:SetPoint("TOPLEFT", 10, -8)
    label:SetText(COPY)
    local close = CreateFrame("Button", nil, card, "UIPanelCloseButton")
    close:SetSize(18, 18)
    close:SetPoint("TOPRIGHT", 0, 0)
    local box = linkBox(card, 240)
    box:SetPoint("BOTTOMLEFT", 10, 8)
    box:SetScript("OnEscapePressed", function() card:Hide() end)
    card.box = box
    card.select = box.select
    card:Hide()
    return card
end

local function build()
    window = CreateFrame("Frame", "MilkMoneyWindow", UIParent)
    window:SetSize(WIDTH, HEIGHT)
    window:SetPoint("CENTER")
    window:SetFrameStrata("HIGH")
    window:SetClampedToScreen(true)
    window:SetMovable(true)
    window:EnableMouse(true)
    window:RegisterForDrag("LeftButton")
    window:SetScript("OnDragStart", window.StartMoving)
    window:SetScript("OnDragStop", window.StopMovingOrSizing)
    local bg = window:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    fill(bg, C.bg)
    outline(window, { 0.29, 0.259, 0.192 })
    window:Hide()
    table.insert(UISpecialFrames, "MilkMoneyWindow")  -- Escape closes it
    ns.ui.root = window
    window:SetScript("OnHide", function()
        ns.ui.closeMenu()
        if MilkMoneyDiscord then MilkMoneyDiscord:Hide() end  -- not still there at the next opening
    end)

    -- Title bar: the coin, the name, settings and close.
    local bar = window:CreateTexture(nil, "BACKGROUND", nil, 1)
    bar:SetPoint("TOPLEFT", 1, -1)
    bar:SetPoint("TOPRIGHT", -1, -1)
    bar:SetHeight(TITLE_H - 1)
    bar:SetColorTexture(0.039, 0.039, 0.039, 1)
    local barLine = window:CreateTexture(nil, "BORDER")
    barLine:SetPoint("TOPLEFT", 1, -TITLE_H)
    barLine:SetPoint("TOPRIGHT", -1, -TITLE_H)
    barLine:SetHeight(1)
    fill(barLine, C.edge)
    local coin = window:CreateTexture(nil, "ARTWORK")
    coin:SetSize(16, 16)
    coin:SetPoint("TOPLEFT", 12, -6)
    coin:SetTexture("Interface\\Icons\\INV_Misc_Coin_01")
    coin:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    local title = fontString(window, 13, C.gold[1], C.gold[2], C.gold[3])
    title:SetPoint("LEFT", coin, "RIGHT", 8, 0)
    title:SetText("Milk Money")
    local close = CreateFrame("Button", nil, window, "UIPanelCloseButton")
    close:SetSize(24, 24)
    close:SetPoint("TOPRIGHT", -2, -2)
    local settings = chip(window, "Settings", 70, 18)
    settings:SetPoint("TOPRIGHT", -30, -5)
    settings:SetScript("OnClick", function() ns.OpenOptions() end)
    local news = chip(window, "What's new", 78, 18)
    news:SetPoint("TOPRIGHT", -104, -5)
    news:SetScript("OnClick", function() ns.ShowNews("news") end)
    local discord = chip(window, "Discord", 62, 18)
    discord:SetPoint("TOPRIGHT", -186, -5)
    fill(discord.bg, BLURPLE)
    discord.label:SetTextColor(1, 1, 1)
    local card = discordBox(window)
    card:SetPoint("TOPRIGHT", discord, "BOTTOMRIGHT", 0, -6)
    discord:SetScript("OnClick", function()
        ns.ui.closeMenu()
        card:SetShown(not card:IsShown())
        if card:IsShown() then card.select() end
    end)

    -- The nav: who is shown, the pages, and Support at the bottom.
    local side = CreateFrame("Frame", nil, window)
    side:SetPoint("TOPLEFT", 1, -TITLE_H - 1)
    side:SetPoint("BOTTOMLEFT", 1, 1)
    side:SetWidth(NAV_W - 1)
    local sideBg = side:CreateTexture(nil, "BACKGROUND")
    sideBg:SetAllPoints()
    fill(sideBg, C.side)
    local sideLine = window:CreateTexture(nil, "BORDER")
    sideLine:SetPoint("TOPLEFT", NAV_W, -TITLE_H - 1)
    sideLine:SetPoint("BOTTOMLEFT", NAV_W, 1)
    sideLine:SetWidth(1)
    fill(sideLine, C.edge)
    -- whose figures are shown, then the pages
    buttonRow(side, 12, -10,
        { { key = false, label = "This character", width = 84 }, { key = true, label = "All", width = 38 } },
        function() return chart().all end, function(v) chart().all = v offset = 0 end)
    local topLine = side:CreateTexture(nil, "BORDER")
    topLine:SetPoint("TOPLEFT", 0, -41)
    topLine:SetPoint("TOPRIGHT", 0, -41)
    topLine:SetHeight(1)
    fill(topLine, C.edge)
    local y = -48
    for i, page in ipairs(ns.pages) do
        if not page.foot then
            if page.gap and i > 1 then
                local sep = side:CreateTexture(nil, "BORDER")
                sep:SetPoint("TOPLEFT", 14, y - 6)
                sep:SetPoint("TOPRIGHT", -14, y - 6)
                sep:SetHeight(1)
                fill(sep, C.edge)
                y = y - 13
            end
            navButton(side, page, y)
            y = y - 28
        end
    end
    local supportLine = side:CreateTexture(nil, "BORDER")
    supportLine:SetPoint("BOTTOMLEFT", 0, FOOT)
    supportLine:SetPoint("BOTTOMRIGHT", 0, FOOT)
    supportLine:SetHeight(1)
    fill(supportLine, C.edge)
    local support = chip(side, "Support", NAV_W - 24, 22)
    support:SetPoint("BOTTOMLEFT", 12, 9)
    tip(support, "Support", "Bugs, requests and ideas.")
    support:SetScript("OnClick", function()
        ns.ui.closeMenu()
        chart().tab = "support"
        ns.ScrollWindow(0)
        refresh()
        supportLink.select()
    end)
    table.insert(refreshers, function() choose(support, chart().tab == "support") end)

    -- The header: the page's name and what it shows, the time range on the right.
    local head = CreateFrame("Frame", nil, window)
    head:SetPoint("TOPLEFT", NAV_W + 1, -TITLE_H - 1)
    head:SetPoint("TOPRIGHT", -1, -TITLE_H - 1)
    head:SetHeight(HEAD_H)
    local headLine = head:CreateTexture(nil, "BORDER")
    headLine:SetPoint("BOTTOMLEFT")
    headLine:SetPoint("BOTTOMRIGHT")
    headLine:SetHeight(1)
    fill(headLine, C.edge)
    local heading = fontString(head, 16, C.value[1], C.value[2], C.value[3])
    heading:SetPoint("TOPLEFT", PAGE_LEFT, -10)
    local sub = fontString(head, 10.5, C.sub[1], C.sub[2], C.sub[3])
    sub:SetPoint("TOPLEFT", heading, "BOTTOMLEFT", 0, -4)
    local width = -4
    for _, range in ipairs(RANGES) do
        width = width + (range.width or 64) + 4
    end
    -- pages that show what is there now, not over time, have no time range
    local ranges = CreateFrame("Frame", nil, head)
    ranges:SetAllPoints()
    buttonRow(ranges, WIDTH - NAV_W - 16 - width, -14, RANGES, function() return chart()[rangeKey()] end,
        function(v) chart()[rangeKey()] = v offset = 0 end)
    table.insert(refreshers, function()
        local page = currentPage()
        heading:SetText(page.title or page.label)
        sub:SetText(page.sub or "")
        ranges:SetShown(not page.noRange)
    end)

    -- The page, in a frame that scrolls.
    scroll = CreateFrame("ScrollFrame", nil, window)
    scroll:SetPoint("TOPLEFT", NAV_W + 1, -TITLE_H - HEAD_H - 1)
    scroll:SetSize(WIDTH - NAV_W - 2, VIEW_H)
    child = CreateFrame("Frame", nil, scroll)
    child:SetSize(WIDTH - NAV_W - 2, VIEW_H)
    scroll:SetScrollChild(child)
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", function(_, delta)
        ns.ui.closeMenu()
        ns.ScrollWindow(scrolled - delta * 48)
    end)
    track = window:CreateTexture(nil, "ARTWORK")
    track:SetPoint("TOPRIGHT", -6, -TITLE_H - HEAD_H - 7)
    track:SetSize(4, VIEW_H - 12)
    track:SetColorTexture(0.102, 0.098, 0.094, 1)
    thumb = window:CreateTexture(nil, "OVERLAY")
    thumb:SetWidth(4)
    thumb:SetColorTexture(0.29, 0.259, 0.192, 1)
    for _, page in ipairs(ns.pages) do
        local holder = CreateFrame("Frame", nil, child)
        if page.height then
            holder:SetPoint("TOPLEFT", PAGE_LEFT, -14)
            holder:SetSize(CONTENT_W, VIEW_H)
        else
            holder:SetPoint("TOPLEFT", PAGE_LEFT, OLD_TOP - 14)
            holder:SetSize(PAGE_W, PAGE_H)
        end
        page.frame = page.build(holder)
        page.holder = holder
    end
    table.insert(refreshers, function()
        local current = currentPage()
        for _, page in ipairs(ns.pages) do
            page.holder:SetShown(page == current)
            page.frame:SetShown(page == current)
        end
        current.draw()
        local h = current.height
        if type(h) == "function" then
            h = h()
        end
        pageHeight = h and h + 28 or VIEW_H
        child:SetHeight(math.max(pageHeight, VIEW_H))
        if current.height then
            current.holder:SetHeight(math.max(h or 0, VIEW_H))
        end
        ns.ScrollWindow(scrolled)
    end)
    window:SetScript("OnShow", refresh)
end

function ns.OpenWindow(tab)
    if not window then
        build()
    end
    if tab and tab ~= chart().tab then
        chart().tab = tab
        scrolled = 0
    end
    window:Show()
    ns.ui.closeMenu()
    refresh()
end

function ns.ToggleWindow()
    if window and window:IsShown() then
        window:Hide()
    else
        ns.OpenWindow()
    end
end

-- A click on the panel itself: always the Overview. On it already, the menu closes.
function ns.ClickPanel()
    if window and window:IsShown() and chart().tab == "overview" then
        window:Hide()
    else
        ns.OpenWindow("overview")
    end
end

ns.RefreshWindow = refresh
