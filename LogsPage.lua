-- The Logs page of the menu: what was noted, newest first, and a report of it to copy.

local _, ns = ...

local ui = ns.ui
local C = ui.C
local W = ui.CONTENT_W

local ROWS, ROW_H, TOP = 21, 20, -34
local HEIGHT = 490

local rows, offset, copying = {}, 0, false
local copyButton, empty, foot, report, box, shownText

local function select()
    box:SetText(shownText)
    box:SetFocus()
    box:HighlightText()
end

local function draw()
    local log = ns.history.log
    offset = math.max(0, math.min(offset, #log - ROWS))
    report:SetShown(copying)
    copyButton:SetText(copying and "Back to the list" or "Copy report")
    for i, row in ipairs(rows) do
        local e = log[#log - offset - i + 1]
        row.entry = e
        row:SetShown(e ~= nil and not copying)
        if e then
            local char = e.who and ns.history.chars[e.who]
            row.when:SetText(date("%d %b %H:%M", e.t))
            row.kind:SetText(ns.LOG_KINDS[e.kind] or e.kind)
            local bad = e.kind == "blocked" or e.kind == "error"
            local c = bad and C.bad or C.sub
            row.kind:SetTextColor(c[1], c[2], c[3])
            row.who:SetText(char and type(char.name) == "string" and char.name or "")
            row.full = e.text .. (e.copper and (": " .. ui.unitMoney(e.copper)) or "")
                .. (e.count and ("  (" .. e.count .. " times)") or "")
            row.what:SetText((row.full:gsub("[\r\n]+", " ")))
        end
    end
    empty:SetShown(#log == 0 and not copying)
    foot:SetText(copying and "Ctrl+C to copy, then paste into the Discord. Character names are left out."
        or #log == 0 and "" or ("%d to %d of %d"):format(offset + 1, math.min(offset + ROWS, #log), #log))
end

local function column(row, x, width, c)
    local text = ui.fontString(row, 11, c[1], c[2], c[3])
    text:SetPoint("LEFT", x, 0)
    text:SetWidth(width)
    text:SetJustifyH("LEFT")
    text:SetWordWrap(false)
    return text
end

local function build(parent)
    local page = CreateFrame("Frame", nil, parent)
    page:SetAllPoints()
    copyButton = ui.chip(page, "Copy report", 110, 22)
    copyButton:SetPoint("TOPLEFT", 0, -4)
    copyButton:SetScript("OnClick", function()
        copying = not copying
        if copying then
            shownText = ns.LogReport()
        end
        draw()
        if copying then
            select()
        end
    end)
    for i = 1, ROWS do
        local row = CreateFrame("Frame", nil, page)
        row:SetSize(W, ROW_H)
        row:SetPoint("TOPLEFT", 0, TOP - (i - 1) * ROW_H)
        row:EnableMouse(true)
        row.when = column(row, 4, 86, C.sub)
        row.kind = column(row, 96, 92, C.sub)
        row.who = column(row, 194, 100, C.sub)
        row.what = column(row, 300, W - 304, C.text)
        row:SetScript("OnEnter", function(self)
            if self.entry then
                GameTooltip:SetOwner(self, "ANCHOR_CURSOR")
                GameTooltip:AddLine(ns.LOG_KINDS[self.entry.kind] or self.entry.kind, 1, 1, 1)
                GameTooltip:AddLine(self.full, 0.8, 0.8, 0.78, true)
                GameTooltip:Show()
            end
        end)
        row:SetScript("OnLeave", function() GameTooltip:Hide() end)
        rows[i] = row
    end
    empty = ui.fontString(page, 11, C.sub[1], C.sub[2], C.sub[3])
    empty:SetPoint("TOPLEFT", 4, TOP - 6)
    empty:SetText("Nothing logged yet.")
    foot = ui.fontString(page, 10.5, C.sub[1], C.sub[2], C.sub[3])
    foot:SetPoint("TOPLEFT", 4, TOP - ROWS * ROW_H - 10)

    report = CreateFrame("ScrollFrame", nil, page)
    report:SetPoint("TOPLEFT", 0, TOP)
    report:SetSize(W, ROWS * ROW_H)
    local bg = report:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    ui.fill(bg, C.panel)
    box = CreateFrame("EditBox", nil, report)
    box:SetMultiLine(true)
    box:SetAutoFocus(false)
    box:SetFont(STANDARD_TEXT_FONT, 10.5, "")
    box:SetWidth(W - 16)
    box:SetTextInsets(8, 8, 8, 8)
    report:SetScrollChild(box)
    report:EnableMouseWheel(true)
    report:SetScript("OnMouseWheel", function(self, delta)
        local most = self.GetVerticalScrollRange and self:GetVerticalScrollRange() or 0
        self:SetVerticalScroll(math.max(0, math.min(most, (self:GetVerticalScroll() or 0) - delta * 40)))
    end)
    box:SetScript("OnTextChanged", function(_, typed) if typed then select() end end)  -- the report stays whole
    box:SetScript("OnMouseUp", select)
    box:SetScript("OnEscapePressed", function()
        copying = false
        draw()
    end)
    box:SetScript("OnHide", function(self)  -- out of sight: it must not take the keys, and the list is back next time
        self:ClearFocus()
        copying = false
    end)
    report.box = box
    report:Hide()

    page:EnableMouseWheel(true)
    page:SetScript("OnMouseWheel", function(_, delta)
        offset = offset - delta * 3
        draw()
    end)
    return page
end

ns.AddPage({ key = "logs", label = "Logs", order = 9, noShortcut = true, noRange = true, height = HEIGHT,
    icon = "Interface\\Icons\\INV_Misc_Note_01", sub = "Value changes and problems Milk Money noticed.",
    build = build, draw = draw })
