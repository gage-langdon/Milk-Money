-- The on-screen panel, its tooltip, and a data source for info bars.
--
-- The panel: a heading band (the coin, the name, how many characters it adds up, and a button to collapse it to
-- the total), the amounts with their signs, the total on a gold-edged band, today and this session, and along the
-- foot a shortcut to each page of the menu.

local _, ns = ...

local PAD = 6
local frame, rows, title, broker
local band, coin, count, fold, totalBand, totalEdge, dockLine
local dividers, dock = {}, {}
local inCombat = false

-- The menu's colours, so the panel matches it.
local EDGE = { 0.169, 0.157, 0.133 }
local HEAD = { 0.094, 0.090, 0.102 }
local GOLD = { 0.949, 0.757, 0.306 }
local LABEL = { 0.788, 0.635, 0.290 }
local SUB = { 0.541, 0.541, 0.518 }
local SIGN = { 0.4, 0.4, 0.37 }

-- The panel's size: normal, or compact (smaller, and no copper above a silver).
local LOOKS = { normal = { font = 12, hideCopper = false }, compact = { font = 10, hideCopper = true } }
function ns.Look()
    return LOOKS[ns.db and ns.db.size] or LOOKS.normal
end

local function money(value)
    return ns.FormatMoney(value, ns.MoneyStyle(), ns.Look().hideCopper)
end

-- Status colours, always beside a word or a sign so that colour is never the only cue.
local STATUS = { good = { 0.373, 0.749, 0.290 }, critical = { 0.878, 0.341, 0.290 },
    even = { 0.94, 0.94, 0.93 } }

-- What a line's value says: "+1g 20s" or plain money.
function ns.LineValue(line)
    if line.text then
        return line.text
    end
    local text
    if line.signed then
        text = (line.value < 0 and "-" or "+") .. money(math.abs(line.value))
    else
        text = money(line.value)
    end
    return text
end

local function ago(t)
    if not t then
        return "never"
    end
    local minutes = math.floor(math.max(0, time() - t) / 60)
    if minutes < 1 then
        return "just now"
    elseif minutes < 60 then
        return minutes .. " min ago"
    elseif minutes < 48 * 60 then
        return math.floor(minutes / 60) .. " h ago"
    end
    return math.floor(minutes / 1440) .. " days ago"
end

-- Added to the total while some items are still loading.
local function pendingMark(result)
    return result.pending > 0 and " ..." or ""
end

local function savePosition()
    local point, _, relative, x, y = frame:GetPoint(1)
    if point then
        ns.db.point = { point, relative, math.floor(x + 0.5), math.floor(y + 0.5) }
    end
end

-- The tooltip ----------------------------------------------------------------------------------------

local PART_NAMES = { gold = "Gold", vendor = "To vendor", auction = "To auction", pending = "Auction pending", mail = "In mail" }
local PART_ORDER = { "gold", "vendor", "auction", "pending", "mail" }

-- A heading with its total, then one row per amount it has, indented and quieter.
local function block(tooltip, heading, total, amounts, r, g, b)
    tooltip:AddDoubleLine(heading, money(total), r, g, b, r, g, b)
    for _, key in ipairs(PART_ORDER) do
        if key == "gold" or amounts[key] > 0 then
            tooltip:AddDoubleLine("    " .. PART_NAMES[key], money(amounts[key]), 0.6, 0.6, 0.58, 0.85, 0.85, 0.82)
        end
    end
end

-- Each ticked character of this one's group, with what it holds where, and their sum: what to sell, list or
-- mail on which character. Details are in the menu.
function ns.FillTooltip(tooltip)
    local result, s = ns.result, ns.db
    if not result then
        return
    end
    local group = ns.CharData().group
    tooltip:AddDoubleLine("MILK MONEY", group or "", LABEL[1], LABEL[2], LABEL[3], SUB[1], SUB[2], SUB[3])
    local list = {}
    for _, char in ipairs(group and ns.CharacterList(group) or {}) do
        if char.included then
            list[#list + 1] = char
        end
    end
    if not group then
        local amounts = ns.OwnAmounts()
        list = { { name = ns.CharData().name or "This character", own = true, amounts = amounts, total = ns.Sum(amounts) } }
    end
    local sum = { gold = 0, vendor = 0, auction = 0, pending = 0, mail = 0 }
    local total = 0
    for _, char in ipairs(list) do
        tooltip:AddLine(" ")
        local note = char.own and "  |cff8a8a84here|r" or ("  |cff8a8a84" .. ago(char.amounts.t) .. "|r")
        block(tooltip, char.name .. note, char.total, char.amounts, 0.94, 0.94, 0.92)
        for key in pairs(sum) do
            sum[key] = sum[key] + char.amounts[key]
        end
        total = total + char.total
    end
    if #list > 1 then
        tooltip:AddLine(" ")
        block(tooltip, ("Account total  |cff8a8a84%d characters|r"):format(#list), total, sum, GOLD[1], GOLD[2], GOLD[3])
    end
    local loot = s.panelLastLoot and ns.LastLoot()
    if loot then
        tooltip:AddLine(" ")
        tooltip:AddDoubleLine("Last loot  |cff8a8a84" .. tostring(loot.source) .. ", " .. ago(loot.time) .. "|r", money(loot.total),
            0.94, 0.94, 0.92, 0.94, 0.94, 0.92)
        local list = {}
        for _, item in ipairs(loot.items) do
            list[#list + 1] = item
        end
        table.sort(list, function(a, b) return a.value > b.value end)
        if loot.coin > 0 then
            tooltip:AddDoubleLine("    Coin", money(loot.coin), 0.6, 0.6, 0.58, 0.85, 0.85, 0.82)
        end
        for i = 1, math.min(6, #list) do
            local item = list[i]
            tooltip:AddDoubleLine("    " .. item.link .. (item.count > 1 and (" x" .. item.count) or ""), money(item.value),
                0.85, 0.85, 0.82, 0.85, 0.85, 0.82)
        end
        if #list > 6 then
            tooltip:AddLine(("    and %d more"):format(#list - 6), 0.6, 0.6, 0.58)
        end
    end
    if s.mode ~= "vendor" and #ns.AvailableSources() == 0 then
        tooltip:AddLine("No pricing addon found. Showing vendor prices only.", 1, 0.5, 0.25, true)
    end
    if result.pending > 0 then
        tooltip:AddLine(("%d items are still loading."):format(result.pending), 0.6, 0.6, 0.6)
    end
    tooltip:AddLine(" ")
    tooltip:AddLine("|cffc9a24aClick|r for the menu, |cffc9a24aright-click|r for settings" ..
        (s.locked and "." or ", |cffc9a24adrag|r to move."), SUB[1], SUB[2], SUB[3])
end

function ns.UpdateVisibility(combat)
    if combat ~= nil then
        inCombat = combat
    end
    if frame and ns.db then
        frame:SetShown(ns.db.shown and not (ns.db.hideInCombat and inCombat))
    end
end

-- The panel's rows -------------------------------------------------------------------------------------

local function row(i)
    if not rows[i] then
        local sign = frame:CreateFontString(nil, "OVERLAY")
        local dot = frame:CreateTexture(nil, "OVERLAY")
        dot:SetSize(6, 6)
        local label = frame:CreateFontString(nil, "OVERLAY")
        local value = frame:CreateFontString(nil, "OVERLAY")
        label:SetJustifyH("LEFT")
        value:SetJustifyH("RIGHT")
        rows[i] = { sign = sign, label = label, value = value, dot = dot }
    end
    local r = rows[i]
    local size = ns.Look().font
    r.sign:SetFont(STANDARD_TEXT_FONT, size, "OUTLINE")
    r.label:SetFont(STANDARD_TEXT_FONT, size, "OUTLINE")
    r.value:SetFont(STANDARD_TEXT_FONT, size, "OUTLINE")
    return r
end

local function place(text, anchor, x, y)
    text:ClearAllPoints()
    text:SetPoint(anchor, frame, anchor, x, y)
    text:Show()
end

local function hideDividers()
    for _, d in ipairs(dividers) do
        d:Hide()
    end
end

local function divider(n, y)
    local d = dividers[n]
    if not d then
        d = frame:CreateTexture(nil, "ARTWORK")
        d:SetHeight(1)
        d:SetColorTexture(EDGE[1], EDGE[2], EDGE[3], 1)
        dividers[n] = d
    end
    d:ClearAllPoints()
    d:SetPoint("TOPLEFT", frame, "TOPLEFT", PAD, y)
    d:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -PAD, y)
    d:Show()
    return d
end

-- Shortcuts -------------------------------------------------------------------------------------------

local DOCK_SIZE, DOCK_GAP = 16, 4

-- A count to show on a page's shortcut, such as the stacks to sell.
local function badge(b, n)
    b.badge:SetShown(n and n > 0)
    b.badgeText:SetShown(n and n > 0)
    if n and n > 0 then
        b.badgeText:SetText(n > 99 and "99+" or tostring(n))
        b.badge:SetWidth(math.max(12, b.badgeText:GetStringWidth() + 6))
    end
end

local function dockButton(page)
    local b = CreateFrame("Button", nil, frame)
    b:SetSize(DOCK_SIZE, DOCK_SIZE)
    b:RegisterForClicks("LeftButtonUp")
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetAllPoints()
    b.icon:SetTexture(page.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
    b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    b.badge = b:CreateTexture(nil, "OVERLAY")
    b.badge:SetHeight(10)
    b.badge:SetPoint("CENTER", b, "TOPRIGHT", -1, -1)
    b.badge:SetColorTexture(0.353, 0.078, 0.063, 1)
    b.badgeText = b:CreateFontString(nil, "OVERLAY")
    b.badgeText:SetFont(STANDARD_TEXT_FONT, 7.5, "")
    b.badgeText:SetPoint("CENTER", b.badge, "CENTER", 0, 0)
    b.badgeText:SetTextColor(0.953, 0.851, 0.8)
    badge(b, 0)
    b.page = page
    local keeps = page.key == "sell"  -- the Items page
    local function open()
        if keeps and ns.KeepCursorItem() then
            return  -- an item dropped on Items is kept
        end
        ns.OpenWindow(page.key)
    end
    b:SetScript("OnClick", open)
    if keeps then
        b:SetScript("OnReceiveDrag", open)
    end
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:AddLine(page.label, 1, 1, 1)
        if page.sub then
            GameTooltip:AddLine(page.sub, SUB[1] + 0.2, SUB[2] + 0.2, SUB[3] + 0.2, true)
        end
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return b
end

-- A shortcut to each page, in the menu's order but for Items, which is last: at the right, where its count shows.
local function shortcuts()
    if #dock == 0 then
        local items
        for _, page in ipairs(ns.pages or {}) do
            if page.key == "sell" then
                items = page
            elseif not page.foot and not page.noShortcut then
                dock[#dock + 1] = dockButton(page)
            end
        end
        if items then
            dock[#dock + 1] = dockButton(items)
        end
    end
    return dock
end

local function dockWidth()
    local n = #shortcuts()
    return n * DOCK_SIZE + math.max(0, n - 1) * DOCK_GAP + PAD * 2
end

-- Lines the dock up along the foot of the panel; returns the height it takes.
local function layoutDock(y, width, hidden)
    local list = shortcuts()
    local shown = ns.db.panelButton and #list > 0 and not hidden
    dockLine:SetShown(shown)
    for _, b in ipairs(list) do
        b:SetShown(shown)
    end
    if not shown then
        return 0
    end
    dockLine:ClearAllPoints()
    dockLine:SetPoint("TOPLEFT", frame, "TOPLEFT", 1, y - 2)
    dockLine:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -1, y - 2)
    local gap = #list > 1 and (width - PAD * 2 - #list * DOCK_SIZE) / (#list - 1) or 0
    for i, b in ipairs(list) do
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", frame, "TOPLEFT", PAD + (i - 1) * (DOCK_SIZE + gap), y - 7)
        badge(b, b.page.count and b.page.count() or 0)
    end
    return DOCK_SIZE + 12
end

-- Layout -------------------------------------------------------------------------------------------

local GAP = 10              -- the least room between a label and its value

local function hideRows(from)
    for i = from, #rows do
        rows[i].sign:Hide()
        rows[i].dot:Hide()
        rows[i].label:Hide()
        rows[i].value:Hide()
    end
end

-- The heading band: the coin, the name, then on the right how many characters it adds up (or, collapsed, the
-- total) and the button that collapses or expands the panel. Returns the height and the width it needs.
local function layoutHeading(total, characters, mark, collapsed)
    local size = ns.Look().font
    local h = size + 10
    band:SetHeight(h)
    coin:SetSize(size, size)
    coin:ClearAllPoints()
    coin:SetPoint("TOPLEFT", frame, "TOPLEFT", PAD, -5)
    title:SetFont(STANDARD_TEXT_FONT, size - 1, "")
    title:SetText("MILK MONEY")
    title:SetTextColor(LABEL[1], LABEL[2], LABEL[3])
    place(title, "TOPLEFT", PAD + size + 6, -6)
    fold:SetSize(size, size)
    fold:ClearAllPoints()
    fold:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -PAD + 2, -5)
    fold:SetNormalTexture(collapsed and "Interface\\Buttons\\UI-PlusButton-Up" or "Interface\\Buttons\\UI-MinusButton-Up")
    fold:SetPushedTexture(collapsed and "Interface\\Buttons\\UI-PlusButton-Down" or "Interface\\Buttons\\UI-MinusButton-Down")
    if collapsed then
        count:SetFont(STANDARD_TEXT_FONT, size, "OUTLINE")
        count:SetText(ns.LineValue(total) .. mark)
        count:SetTextColor(GOLD[1], GOLD[2], GOLD[3])
    else
        count:SetFont(STANDARD_TEXT_FONT, size - 2, "")
        count:SetText(characters and (characters .. " chars") or "")  -- short: it sets the panel's width
        count:SetTextColor(SUB[1], SUB[2], SUB[3])
    end
    count:ClearAllPoints()
    count:SetPoint("RIGHT", fold, "LEFT", -6, 0)
    count:Show()
    local width = PAD + size + 6 + title:GetStringWidth() + GAP + count:GetStringWidth() + 6 + size + PAD
    return h, width
end

local function layout(lines, mark)
    local s = ns.db
    local size = ns.Look().font
    local step = size + 4
    local ruled = 0
    hideDividers()
    totalBand:Hide()
    totalEdge:Hide()
    local total, characters
    for _, line in ipairs(lines) do
        if line.total then
            total = line
            characters = line.count and line.count > 1 and line.count or nil
        end
    end
    local collapsed = s.collapsed
    local h, width = layoutHeading(total, characters, mark, collapsed)
    if collapsed then
        hideRows(1)
        layoutDock(0, 0, true)
        frame:SetSize(width, h + 2)
        return
    end
    local y = -h - 6
    local indent = lines[1].sign and size or 0
    for i, line in ipairs(lines) do
        local r = row(i)
        r.label:SetText(line.label)
        r.value:SetText(ns.LineValue(line) .. (line.total and mark or ""))
        if line.total then
            r.label:SetTextColor(GOLD[1], GOLD[2], GOLD[3])
            r.value:SetTextColor(GOLD[1], GOLD[2], GOLD[3])
        else
            r.label:SetTextColor(0.85, 0.85, 0.82)
            local c = line.status and line.status ~= "even" and STATUS[line.status]
            r.value:SetTextColor(c and c[1] or 0.94, c and c[2] or 0.94, c and c[3] or 0.92)
        end
        if line.rule and i > 1 then
            -- a line between this character's to-dos, what all hold, and how it is going
            ruled = ruled + 1
            y = y - 4
            divider(ruled, y)
            y = y - 6
        end
        if line.total then
            -- the total sits on a band, edged in gold
            totalBand:ClearAllPoints()
            totalBand:SetPoint("TOPLEFT", frame, "TOPLEFT", 1, y + 3)
            totalBand:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -1, y + 3)
            totalBand:SetHeight(step + 2)
            totalBand:Show()
            totalEdge:ClearAllPoints()
            totalEdge:SetPoint("TOPLEFT", frame, "TOPLEFT", 1, y + 3)
            totalEdge:SetHeight(step + 2)
            totalEdge:Show()
        end
        if line.sign then
            r.sign:SetText(line.sign)
            r.sign:SetTextColor(SIGN[1], SIGN[2], SIGN[3])
            place(r.sign, "TOPLEFT", PAD, y)
        else
            r.sign:Hide()
        end
        r.dot:SetShown(line.status ~= nil)
        if line.status then
            local c = STATUS[line.status]
            r.dot:SetColorTexture(c[1], c[2], c[3], 1)
            r.dot:ClearAllPoints()
            r.dot:SetPoint("TOPLEFT", frame, "TOPLEFT", PAD + 1, y - math.floor(size / 2) + 2)
        end
        place(r.label, "TOPLEFT", PAD + indent, y)
        place(r.value, "TOPRIGHT", -PAD, y)
        -- as wide as the widest row, not the widest label plus the widest value
        width = math.max(width, PAD + indent + r.label:GetStringWidth() + GAP + r.value:GetStringWidth() + PAD)
        y = y - step
    end
    hideRows(#lines + 1)
    if s.panelButton then
        width = math.max(width, dockWidth())
    end
    width = math.ceil(math.max(60, width))
    y = y - layoutDock(y, width)
    frame:SetSize(width, -y + PAD - 4)
end

-- One line: the name, then each amount with its sign, side by side. Every piece is its own text, measured, so the
-- background always reaches past the last one.
local pieces = {}

local function piece(i)
    local p = pieces[i]
    if not p then
        p = frame:CreateFontString(nil, "OVERLAY")
        pieces[i] = p
    end
    return p
end

local function hidePieces(from)
    for i = from, #pieces do
        pieces[i]:Hide()
    end
end

local function layoutLine(lines, mark)
    local size = ns.Look().font
    hideRows(1)
    hideDividers()
    for _, region in ipairs({ band, coin, count, fold, totalBand, totalEdge, title }) do
        region:Hide()
    end
    layoutDock(0, 0, true)
    local used, x = 0, PAD
    local function add(text, c, outline, gap)
        used = used + 1
        local p = piece(used)
        p:SetFont(STANDARD_TEXT_FONT, size, outline and "OUTLINE" or "")
        p:SetText(text)
        p:SetTextColor(c[1], c[2], c[3])
        x = x + (gap or 0)
        p:ClearAllPoints()
        p:SetPoint("LEFT", frame, "LEFT", x, 0)
        p:Show()
        x = x + p:GetStringWidth()
    end
    add("MILK MONEY", LABEL, false)
    for i, line in ipairs(lines) do
        local c = line.total and GOLD or { 0.85, 0.85, 0.82 }
        if line.sign and line.sign ~= " " and i > 1 then
            add(line.sign, SIGN, true, 12)
            add(line.label, c, true, 6)
        else
            add(line.label, c, true, 14)
        end
        local v = c
        if not line.total then
            local status = line.status and line.status ~= "even" and STATUS[line.status]
            v = status or { 0.94, 0.94, 0.92 }
        end
        add(ns.LineValue(line) .. (line.total and mark or ""), v, true, 5)
    end
    hidePieces(used + 1)
    frame:SetSize(math.ceil(x + PAD + 2), size + PAD * 2 + 2)
end

-- The game can measure text a moment late (a font still loading): measure the line again once it is drawn.
local remeasure = false
local function layoutLineSoon(lines, mark)
    layoutLine(lines, mark)
    if not remeasure and C_Timer and C_Timer.After then
        remeasure = true
        C_Timer.After(0, function()
            remeasure = false
            if ns.db.layout == "horizontal" then
                layoutLine(lines, mark)
            end
        end)
    end
end

function ns.UpdateDisplay(result)
    if not frame then
        return
    end
    local lines = ns.Lines(ns.db, result)
    if ns.db.layout == "horizontal" then
        layoutLineSoon(lines, pendingMark(result))
    else
        hidePieces(1)
        title:Hide()
        layout(lines, pendingMark(result))
    end
    if broker then
        local total
        for _, line in ipairs(lines) do
            if line.total then
                total = line
            end
        end
        broker.text = money(total.value) .. pendingMark(result)
    end
    if GameTooltip:IsOwned(frame) then
        GameTooltip:ClearLines()
        ns.FillTooltip(GameTooltip)
        GameTooltip:Show()
    end
end

function ns.UpdateDisplaySettings()
    if not frame then
        return
    end
    local s = ns.db
    frame:SetScale(1)
    frame:ClearAllPoints()
    frame:SetPoint(s.point[1], UIParent, s.point[2], s.point[3], s.point[4])
    frame:SetBackdropColor(0.051, 0.051, 0.055, 0.85)
    frame:SetBackdropBorderColor(0.227, 0.204, 0.157, 1)
    band:SetColorTexture(HEAD[1], HEAD[2], HEAD[3], 0.95)
    ns.UpdateVisibility()
end

function ns.CreateDisplay()
    frame = CreateFrame("Frame", "MilkMoneyFrame", UIParent, "BackdropTemplate")
    ns.frame, rows = frame, {}
    frame:SetFrameStrata("LOW")
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Buttons\\WHITE8X8",
        edgeSize = 1,
    })
    band = frame:CreateTexture(nil, "BACKGROUND", nil, 1)
    band:SetPoint("TOPLEFT", 1, -1)
    band:SetPoint("TOPRIGHT", -1, -1)
    band:SetColorTexture(HEAD[1], HEAD[2], HEAD[3], 0.9)
    coin = frame:CreateTexture(nil, "ARTWORK")
    coin:SetTexture("Interface\\Icons\\INV_Misc_Coin_01")
    coin:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    title = frame:CreateFontString(nil, "OVERLAY")
    title:SetFont(STANDARD_TEXT_FONT, 11, "")
    title:SetText("MILK MONEY")
    count = frame:CreateFontString(nil, "OVERLAY")
    count:SetFont(STANDARD_TEXT_FONT, 10, "")
    count:SetTextColor(SUB[1], SUB[2], SUB[3])
    -- collapses the panel to its heading and the total, or opens it again
    fold = CreateFrame("Button", nil, frame)
    fold:SetHighlightTexture("Interface\\Buttons\\UI-PlusButton-Hilight", "ADD")
    fold:SetScript("OnClick", function()
        ns.db.collapsed = not ns.db.collapsed
        ns.UpdateDisplay(ns.result)
    end)
    fold:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine(ns.db.collapsed and "Show everything" or "Show only the total", 1, 1, 1)
        GameTooltip:Show()
    end)
    fold:SetScript("OnLeave", function() GameTooltip:Hide() end)
    totalBand = frame:CreateTexture(nil, "BACKGROUND", nil, 2)
    totalBand:SetColorTexture(0.165, 0.141, 0.086, 0.9)
    totalEdge = frame:CreateTexture(nil, "ARTWORK")
    totalEdge:SetWidth(2)
    totalEdge:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 1)
    dockLine = frame:CreateTexture(nil, "ARTWORK")
    dockLine:SetHeight(1)
    dockLine:SetColorTexture(EDGE[1], EDGE[2], EDGE[3], 1)

    frame:SetScript("OnMouseDown", function(self) self.moved = nil end)
    frame:SetScript("OnDragStart", function(self)
        if not ns.db.locked then
            self.moved = true  -- letting go must not count as a click
            self:StartMoving()
        end
    end)
    frame:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        savePosition()
    end)
    frame:SetScript("OnMouseUp", function(self, button)
        if button == "RightButton" then
            ns.OpenOptions()
        elseif button == "LeftButton" and not self.moved then
            ns.ClickPanel()
        end
        self.moved = nil
    end)
    frame:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOMLEFT")
        ns.FillTooltip(GameTooltip)
        GameTooltip:Show()
    end)
    frame:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)
end

-- A LibDataBroker source, when some other addon has brought the library along.
function ns.CreateBroker()
    local lib = LibStub and LibStub("LibDataBroker-1.1", true)
    if not lib then
        return
    end
    broker = lib:NewDataObject("Milk Money", {
        type = "data source",
        label = "Milk Money",
        text = "...",
        icon = "Interface\\Icons\\INV_Misc_Bag_10",
        OnTooltipShow = ns.FillTooltip,
        OnClick = function(_, button)
            if button == "RightButton" then
                ns.OpenOptions()
            else
                ns.ToggleWindow()
            end
        end,
    })
end
