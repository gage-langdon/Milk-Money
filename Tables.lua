-- What the menu's tables share: a search box, sorting by a click on a column's heading (a second click turns it
-- round, and an arrow shows which column and which way), and a filter on a column's heading. The search and the
-- filters last until the game is reloaded; the sorting is saved.
--
-- A table: ns.ui.table(key, { columns = {...}, setting = <key in db.chart for the sorted column>, default = <that
-- column when nothing else is saved>, search = function(row) return text, ... end, changed = function() end }).
-- A column: { key, label, help, left, textual = sorts A to Z, nosort, filter = "values", "count", "money" or "time",
-- get = function(row) return the value end }. A value of nil or "" is unknown: it sorts last, whichever the way.

local _, ns = ...

local ui = ns.ui
local C = ui.C

local MENU_ROWS, MENU_ROW, MENU_W, SEARCH_H = 14, 18, 170, 22

-- A filter on numbers is a least value.
local STEPS = {
    count = { { 2, "2 or more" }, { 5, "5 or more" }, { 10, "10 or more" }, { 50, "50 or more" }, { 100, "100 or more" } },
    money = { { 1, "More than 0" }, { 100, "1s or more" }, { 1000, "10s or more" }, { 10000, "1g or more" },
        { 100000, "10g or more" }, { 1000000, "100g or more" } },
    time = { { 600, "10 minutes or more" }, { 3600, "1 hour or more" }, { 18000, "5 hours or more" } },
}

local function valueOf(column, row)
    local v
    if column.get then
        v = column.get(row)
    else
        v = row[column.key]
    end
    if v == "" then
        return nil
    end
    return v
end

-- The menu of one filter ----------------------------------------------------------------------------

local menu

function ui.closeMenu()
    if menu then
        menu:Hide()
        menu.catcher:Hide()
        menu.owner = nil
    end
end

local function drawMenu()
    local options = menu.options
    menu.offset = math.max(0, math.min(menu.offset, #options - MENU_ROWS))
    for i = 1, MENU_ROWS do
        local b, option = menu.rows[i], options[i + menu.offset]
        b.option = option
        b:SetShown(option ~= nil)
        if option then
            b.label:SetText(option.label)
            local c = option.value == menu.chosen and C.gold or C.value
            b.label:SetTextColor(c[1], c[2], c[3])
        end
    end
    local top = menu.searchable and SEARCH_H or 0
    for i, b in ipairs(menu.rows) do
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", 4, -4 - top - (i - 1) * MENU_ROW)
    end
    local shown = math.min(#options, MENU_ROWS)
    local note = #options == 0 and "No matches" or #options > MENU_ROWS and "Scroll for more" or nil
    menu.more:SetShown(note ~= nil)
    menu.more:SetText(note or "")
    menu:SetHeight(top + shown * MENU_ROW + 8 + (note and 14 or 0))
end

-- The choices whose names hold what is typed; all of them, "All" too, while nothing is.
local function narrow(text)
    local query = (text or ""):lower()
    if query == "" then
        menu.options = menu.all
    else
        menu.options = {}
        for _, option in ipairs(menu.all) do
            if option.value ~= nil and tostring(option.label):lower():find(query, 1, true) then
                menu.options[#menu.options + 1] = option
            end
        end
    end
    menu.offset = 0
    drawMenu()
end

local function buildSearch()
    local box = CreateFrame("EditBox", nil, menu)
    box:SetSize(MENU_W - 8, SEARCH_H - 4)
    box:SetPoint("TOPLEFT", 4, -4)
    box:SetAutoFocus(false)
    box:SetFont(STANDARD_TEXT_FONT, 11, "")
    box:SetTextInsets(6, 6, 0, 0)
    box:SetMaxLetters(40)
    local bg = box:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    ui.fill(bg, C.bg)
    ui.outline(box)
    box.hint = ui.fontString(box, 11, C.sub[1], C.sub[2], C.sub[3])
    box.hint:SetPoint("LEFT", 6, 0)
    box.hint:SetText("Type to search")
    box:SetScript("OnTextChanged", function(self)
        local text = self:GetText() or ""
        self.hint:SetShown(text == "")
        narrow(text)
    end)
    box:SetScript("OnEnterPressed", function(self)
        local option, choose = menu.options[1], menu.pick
        if (self:GetText() or "") ~= "" and option then  -- Enter takes the first match
            ui.closeMenu()
            choose(option.value)
        end
    end)
    box:SetScript("OnEscapePressed", function() ui.closeMenu() end)
    box:SetScript("OnHide", function(self) self:ClearFocus() end)
    box.menuSearch = true
    menu.search = box
end

local function buildMenu()
    local root = ui.root
    -- a click anywhere else closes the menu
    local catcher = CreateFrame("Button", nil, root)
    catcher:SetAllPoints()
    catcher:SetFrameStrata("DIALOG")
    catcher:SetScript("OnClick", ui.closeMenu)
    menu = CreateFrame("Frame", nil, root)
    menu.catcher = catcher
    menu:SetFrameStrata("FULLSCREEN_DIALOG")
    menu:SetWidth(MENU_W)
    menu:SetClampedToScreen(true)
    menu:EnableMouse(true)
    local bg = menu:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    ui.fill(bg, C.head)
    ui.outline(menu, C.label)
    menu.rows = {}
    for i = 1, MENU_ROWS do
        local b = CreateFrame("Button", nil, menu)
        b:SetSize(MENU_W - 8, MENU_ROW)
        b:SetPoint("TOPLEFT", 4, -4 - (i - 1) * MENU_ROW)
        local hover = b:CreateTexture(nil, "HIGHLIGHT")
        hover:SetAllPoints()
        hover:SetColorTexture(1, 1, 1, 0.07)
        b.label = ui.fontString(b, 11)
        b.label:SetPoint("LEFT", 6, 0)
        b.label:SetWidth(MENU_W - 20)
        b.label:SetJustifyH("LEFT")
        b.label:SetWordWrap(false)
        b:SetScript("OnClick", function(self)
            local choose, option = menu.pick, self.option
            ui.closeMenu()
            if option then
                choose(option.value)
            end
        end)
        menu.rows[i] = b
    end
    menu.more = ui.fontString(menu, 9, C.sub[1], C.sub[2], C.sub[3])
    menu.more:SetPoint("BOTTOMLEFT", 10, 5)
    buildSearch()
    menu:EnableMouseWheel(true)
    menu:SetScript("OnMouseWheel", function(_, delta)
        menu.offset = menu.offset - delta * 3
        drawMenu()
    end)
end

-- The tables ----------------------------------------------------------------------------------------

local Table = {}
Table.__index = Table

function ui.table(key, spec)
    local t = setmetatable({ key = key, spec = spec, query = "", filters = {}, rows = {}, boxes = {} }, Table)
    t.byKey = {}
    for _, column in ipairs(spec.columns) do
        t.byKey[column.key] = column
    end
    return t
end

function Table:sortKey()
    local saved = ns.db.chart[self.spec.setting]
    local column = self.byKey[saved]
    if column and not column.nosort then
        return saved
    end
    return self.spec.default
end

-- Largest first for numbers and A to Z for text, until turned round.
function Table:descending()
    local saved = ns.db.chart.sortDir[self.key]
    if saved ~= nil then
        return saved == "desc"
    end
    return not self.byKey[self:sortKey()].textual
end

function Table:clickSort(key)
    if self:sortKey() == key then
        ns.db.chart.sortDir[self.key] = self:descending() and "asc" or "desc"
    else
        ns.db.chart.sortDir[self.key] = nil
    end
    ns.db.chart[self.spec.setting] = key
    self.spec.changed()
end

-- Is anything hidden by a search or a filter?
function Table:active()
    return self.query ~= "" or next(self.filters) ~= nil
end

function Table:matches(row)
    if self.query ~= "" then
        local found = false
        for _, text in ipairs({ self.spec.search(row) }) do
            if tostring(text):lower():find(self.query, 1, true) then
                found = true
            end
        end
        if not found then
            return false
        end
    end
    for key, wanted in pairs(self.filters) do
        local column = self.byKey[key]
        local v = valueOf(column, row)
        if column.filter == "values" then
            if column.any then
                local set = column.any(row)
                if not (set and set[wanted]) then
                    return false
                end
            elseif v ~= wanted then
                return false
            end
        elseif v == nil or v < wanted then
            return false
        end
    end
    return true
end

-- The rows to show: those that match, in the chosen order. The list given is left as it is.
function Table:apply(rows)
    self.rows = rows
    local out, at = {}, {}
    for i, row in ipairs(rows) do
        at[row] = i
        if self:matches(row) then
            out[#out + 1] = row
        end
    end
    local column, down = self.byKey[self:sortKey()], self:descending()
    local function plain(v)
        if type(v) == "string" then
            return v:lower()
        end
        return v
    end
    table.sort(out, function(a, b)
        local x, y = plain(valueOf(column, a)), plain(valueOf(column, b))
        if x ~= y then
            if x == nil or y == nil then
                return y == nil  -- unknown goes last
            end
            if down then
                return x > y
            end
            return x < y
        end
        return at[a] < at[b]  -- equals stay in the order they came in
    end)
    return out
end

function Table:setFilter(key, value)
    self.filters[key] = value
    self.spec.changed()
end

function Table:setQuery(text)
    self.query = (text or ""):lower()
    self.spec.changed()
end

function Table:clear()
    self.query, self.filters = "", {}
    for _, box in ipairs(self.boxes) do
        box:SetText("")
        box.hint:Show()
    end
    self.spec.changed()
end

-- What a column's filter offers: everything, and then the values there are, or the steps.
function Table:options(column)
    local out = { { label = "All" } }
    if column.filter == "values" then
        local seen, list = {}, {}
        local function add(v)
            if v ~= nil and not seen[v] then
                seen[v] = true
                list[#list + 1] = v
            end
        end
        for _, row in ipairs(self.rows) do
            add(valueOf(column, row))
            for v in pairs(column.any and column.any(row) or {}) do
                add(v)
            end
        end
        add(self.filters[column.key])  -- the chosen one stays listed even when nothing has it now
        table.sort(list)
        for _, v in ipairs(list) do
            out[#out + 1] = { value = v, label = v }
        end
    else
        for _, step in ipairs(STEPS[column.filter]) do
            out[#out + 1] = { value = step[1], label = step[2] }
        end
    end
    return out
end

function Table:openMenu(anchor, column)
    if not menu then
        buildMenu()
    end
    if menu.owner == anchor then
        ui.closeMenu()
        return
    end
    menu.owner, menu.offset, menu.chosen = anchor, 0, self.filters[column.key]
    menu.all = self:options(column)
    menu.options = menu.all
    menu.searchable = column.filter == "values"
    menu.search:SetShown(menu.searchable)
    menu.search:SetText("")
    menu.search.hint:Show()
    menu.pick = function(value) self:setFilter(column.key, value) end
    menu:ClearAllPoints()
    menu:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", -4, -2)
    drawMenu()
    menu.catcher:Show()
    menu:Show()
    if menu.searchable then
        menu.search:SetFocus()
    end
end

-- The headings --------------------------------------------------------------------------------------

-- Bars of color, so that no picture or special letter is needed.
local function bars(frame, shapes)
    local out = {}
    for i, shape in ipairs(shapes) do
        local t = frame:CreateTexture(nil, "ARTWORK")
        t:SetSize(shape[1], shape[2])
        out[i] = t
    end
    return out
end

local function makeArrow(parent)
    local arrow = CreateFrame("Frame", nil, parent)
    arrow:SetSize(9, 6)
    arrow.parts = bars(arrow, { { 1, 2 }, { 5, 2 }, { 9, 2 } })
    for _, part in ipairs(arrow.parts) do
        ui.fill(part, C.gold)
    end
    return arrow
end

-- Up: narrow at the top, for smallest first and A to Z. Down: for largest first and Z to A.
local function pointArrow(arrow, down)
    arrow.down = down
    for i, part in ipairs(arrow.parts) do
        part:ClearAllPoints()
        part:SetPoint("TOP", arrow, "TOP", 0, -2 * ((down and 4 - i or i) - 1))
    end
end

local function makeFunnel(parent)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(13, 14)
    b.parts = bars(b, { { 9, 1 }, { 5, 1 }, { 1, 1 } })
    for i, part in ipairs(b.parts) do
        part:SetPoint("TOP", 0, -4 - (i - 1) * 3)
    end
    local hover = b:CreateTexture(nil, "HIGHLIGHT")
    hover:SetAllPoints()
    hover:SetColorTexture(1, 1, 1, 0.12)
    return b
end

-- Sets up a heading (a button with a .label, placed by its page) and shows how its column stands. Call it at
-- every draw.
function Table:header(b, column)
    if not b.arrow then
        b.arrow = makeArrow(b)
        b:SetScript("OnClick", function()
            ui.closeMenu()
            if not column.nosort then
                self:clickSort(column.key)
            end
        end)
        b:SetScript("OnEnter", function(frame)
            GameTooltip:SetOwner(frame, "ANCHOR_TOP")
            GameTooltip:AddLine(column.label, 1, 1, 1)
            GameTooltip:AddLine((column.help and column.help .. " " or "") .. "Click to sort, click again to turn it round.",
                nil, nil, nil, true)
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        if column.filter then
            b.funnel = makeFunnel(b)
            b.funnel.column = column
            b.funnel:SetScript("OnClick", function(funnel) self:openMenu(funnel, column) end)
            b.funnel:SetScript("OnEnter", function(funnel)
                GameTooltip:SetOwner(funnel, "ANCHOR_TOP")
                GameTooltip:AddLine("Filter " .. column.label, 1, 1, 1)
                local wanted = self.filters[column.key]
                if wanted ~= nil then
                    for _, option in ipairs(self:options(column)) do
                        if option.value == wanted then
                            GameTooltip:AddLine("Showing: " .. option.label, 0.95, 0.76, 0.31)
                        end
                    end
                end
                GameTooltip:Show()
            end)
            b.funnel:SetScript("OnLeave", function() GameTooltip:Hide() end)
        end
    end
    local sorted = not column.nosort and self:sortKey() == column.key
    b.arrow:SetShown(sorted)
    if sorted then
        pointArrow(b.arrow, self:descending())
    end
    -- a heading on the left reads name, arrow, filter; one on the right the other way round
    local gap = sorted and 13 or 2
    b.arrow:ClearAllPoints()
    if column.left then
        b.arrow:SetPoint("LEFT", b.label, "RIGHT", 3, 0)
    else
        b.arrow:SetPoint("RIGHT", b.label, "LEFT", -3, 0)
    end
    if b.funnel then
        b.funnel:ClearAllPoints()
        if column.left then
            b.funnel:SetPoint("LEFT", b.label, "RIGHT", gap, 0)
        else
            b.funnel:SetPoint("RIGHT", b.label, "LEFT", -gap, 0)
        end
        local on = self.filters[column.key] ~= nil
        b.funnel.on = on
        for _, part in ipairs(b.funnel.parts) do
            ui.fill(part, on and C.gold or C.sub)
        end
    end
    local c = (sorted or self.filters[column.key] ~= nil) and C.gold or C.sub
    b.label:SetTextColor(c[1], c[2], c[3])
end

-- The search box ------------------------------------------------------------------------------------

function Table:searchBox(parent, width, height)
    local box = CreateFrame("EditBox", nil, parent)
    box:SetSize(width, height or 22)
    box:SetAutoFocus(false)
    box:SetFont(STANDARD_TEXT_FONT, 11, "")
    box:SetTextInsets(7, 7, 0, 0)
    box:SetMaxLetters(40)
    local bg = box:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    ui.fill(bg, C.bg)
    ui.outline(box)
    box.hint = ui.fontString(box, 11, C.sub[1], C.sub[2], C.sub[3])
    box.hint:SetPoint("LEFT", 7, 0)
    box.hint:SetText("Search")
    box:SetScript("OnTextChanged", function(frame)
        local text = frame:GetText() or ""
        frame.hint:SetShown(text == "")
        if text:lower() ~= self.query then
            self:setQuery(text)
        end
    end)
    box:SetScript("OnEnterPressed", function(frame) frame:ClearFocus() end)
    box:SetScript("OnEscapePressed", function(frame)
        frame:SetText("")
        frame.hint:Show()
        frame:ClearFocus()
        self:setQuery("")
    end)
    box:SetScript("OnHide", function(frame) frame:ClearFocus() end)  -- a box out of sight must not take the keys
    box.search = self.key
    self.boxes[#self.boxes + 1] = box
    return box
end

-- Takes the search and every filter off. Only there while one is on: call :SetShown(table:active()) at each draw.
function Table:clearButton(parent, width, height)
    local b = ui.chip(parent, "Clear", width, height)
    b:SetScript("OnClick", function()
        ui.closeMenu()
        self:clear()
    end)
    b.clears = self.key
    return b
end

ns.NOTHING_MATCHES = "Nothing matches your search or filters."
