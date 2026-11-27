-- The Items page of the menu: every stack in this character's bags, what to sell where and what is kept, with a
-- button on each to keep it or sell it. Also the helpers for kept items and the auction threshold's steps.

local _, ns = ...

local ui = ns.ui

-- Gains to choose from: none, then 1 silver up to 10 gold.
ns.GAIN_STEPS = { 0, 100, 200, 500, 1000, 2000, 3000, 5000, 10000, 20000, 30000, 50000, 100000 }

-- The step nearest to an amount.
function ns.GainStep(copper)
    local best, gap = 1, math.huge
    for i, v in ipairs(ns.GAIN_STEPS) do
        if math.abs(v - copper) < gap then
            best, gap = i, math.abs(v - copper)
        end
    end
    return best
end

function ns.GainText(copper)
    return copper > 0 and ns.FormatMoney(copper, ns.MoneyStyle(), false) or "any amount"
end

-- Kept items, by name.
function ns.KeptList()
    local out = {}
    for id, name in pairs(ns.db.ignored) do
        out[#out + 1] = { id = id, name = tostring(name) }
    end
    table.sort(out, function(a, b) return a.name < b.name end)
    return out
end

-- Takes the item on the cursor, if any. Returns true when it was kept.
function ns.KeepCursorItem()
    local kind, itemID, link = GetCursorInfo()
    if kind == "item" and itemID then
        ClearCursor()
        ns.Ignore(itemID, link)
        return true
    end
end

-- Items: every stack, with a button to keep it or sell it -------------------------------------------------------

local SELL_ROWS, SELL_ROW = 14, 20
local SELL_COLUMNS = {
    { key = "keep", label = "", x = 14, width = 52, nosort = true },
    { key = "name", label = "Item", x = 74, width = 300, left = true, textual = true },
    { key = "count", label = "Count", x = 380, width = 50, filter = "count" },
    { key = "category", label = "Type", x = 446, width = 120, left = true, textual = true, filter = "values" },
    { key = "where", label = "Sell at", x = 572, width = 64, left = true, textual = true },  -- the buttons above filter it
    { key = "value", label = "Value", x = 636, width = 90, filter = "money" },
}
local WHERE_LABEL = { vendor = "Vendor", auction = "Auction", kept = "Kept" }
local sellFilter, sellOffset, sellRows, sellList, sellSummary = "all", 0, {}, {}, nil
local sellTable, sellClear
local sellHeaders = {}

local function typeLabel(key)
    for _, cat in ipairs(ns.categories) do
        if cat.key == key then
            return cat.label
        end
    end
    return key or ""
end

-- The stacks of this character's bags, most valuable first: "all", "vendor", "auction", or "kept" for the ones the
-- player keeps.
function ns.SellList(filter)
    local out = {}
    local result = ns.result or {}
    for _, list in ipairs({ result.items or {}, result.kept or {} }) do
        for _, row in ipairs(list) do
            if filter == "all" or row.where == filter or filter == "kept" and row.where == "guide" then
                out[#out + 1] = row
            end
        end
    end
    -- kept items that are not in the bags now, so they can be sold (counted) again too
    if filter == "kept" then
        local here = {}
        for _, row in ipairs(result.kept or {}) do
            here[row.itemID] = true
        end
        for _, entry in ipairs(ns.KeptList()) do
            if not here[entry.id] then
                out[#out + 1] = { itemID = entry.id, name = entry.name, count = 0, value = 0, where = "kept", away = true }
            end
        end
    end
    table.sort(out, function(a, b)
        if a.value ~= b.value then
            return a.value > b.value
        end
        return (a.name or "") < (b.name or "")
    end)
    return out
end

local function whereText(row)
    return row.where == "guide" and ("Step " .. row.step) or WHERE_LABEL[row.where] or row.where
end

-- what the columns with text show, to sort and filter by
for _, column in ipairs(SELL_COLUMNS) do
    if column.key == "category" then
        column.get = function(row) return typeLabel(row.category) end
    elseif column.key == "where" then
        column.get = whereText
    end
end

local function drawSell()
    sellList = sellTable:apply(ns.SellList(sellFilter))
    for i, column in ipairs(SELL_COLUMNS) do
        if sellHeaders[i] then
            sellTable:header(sellHeaders[i], column)
        end
    end
    sellClear:SetShown(sellTable:active())
    sellOffset = math.max(0, math.min(sellOffset, #sellList - SELL_ROWS))
    local vendor, auction, kept = 0, 0, 0
    for _, row in ipairs(sellList) do
        if row.where == "vendor" then
            vendor = vendor + row.value
        elseif row.where == "auction" then
            auction = auction + row.value
        else
            kept = kept + 1
        end
    end
    for i, f in ipairs(sellRows) do
        local row = sellList[i + sellOffset]
        f.row = row
        f:SetShown(row ~= nil)
        if row then
            local isKept = row.where == "kept" or row.where == "guide"
            f.cells.keep:SetText(isKept and "Sell" or "Keep")
            f.cells.value:SetTextColor(isKept and 0.54 or 0.94, isKept and 0.54 or 0.94, isKept and 0.52 or 0.93)
            f.cells.name:SetText(row.link or row.name or "?")
            f.cells.count:SetText(row.away and "-" or tostring(row.count))
            f.cells.category:SetText(typeLabel(row.category))
            f.cells.where:SetText(whereText(row))
            f.cells.value:SetText(row.away and "not in bags" or ui.short(row.value))
        end
    end
    local count = sellTable:active() and (#sellList .. " of " .. #sellTable.rows) or tostring(#sellList)
    if #sellList == 0 then
        sellSummary:SetText(#sellTable.rows > 0 and ns.NOTHING_MATCHES or sellFilter == "kept" and "You keep nothing. Keep an item to leave it out of every total." or "Nothing in your bags counts here.")
    else
        sellSummary:SetText(("%s stacks: %s to vendor, %s to auction%s.%s Keep leaves an item out of every total; Sell counts it again. \"Step\": held for your RestedXP guide.")
            :format(count, ui.short(vendor), ui.short(auction), kept > 0 and (", " .. kept .. " kept") or "",
                #sellList > SELL_ROWS and " Scroll for more." or ""))
    end
end

local function buildSell(parent)
    local page = CreateFrame("Frame", nil, parent)
    page:SetAllPoints()
    ui.buttonRow(page, 14, -64,
        { { key = "all", label = "All", width = 50 }, { key = "vendor", label = "To vendor", width = 84 }, { key = "auction", label = "To auction", width = 90 },
          { key = "kept", label = "Kept", width = 56 } },
        function() return sellFilter end, function(v) sellFilter = v sellOffset = 0 end)
    -- drop an item here to keep it
    local drop = ui.chip(page, "Drop an item here to keep it", 200, 22)
    drop:SetPoint("TOPLEFT", 320, -64)
    local function take()
        if ns.KeepCursorItem() then
            ui.refresh()
        end
    end
    drop:SetScript("OnReceiveDrag", take)
    drop:SetScript("OnClick", take)
    ui.tip(drop, "Keep an item", "Pick an item up from your bags and drop it here. You can also type /milk keep and shift-click it.")
    sellTable = ui.table("sell", { columns = SELL_COLUMNS, setting = "itemSort", default = "value",
        search = function(row) return row.name or "", typeLabel(row.category) end,
        changed = function() sellOffset = 0 ui.refresh() end })
    local box = sellTable:searchBox(page, 132)
    box:SetPoint("TOPLEFT", 532, -64)
    sellClear = sellTable:clearButton(page, 56)
    sellClear:SetPoint("TOPLEFT", 670, -64)
    for i, column in ipairs(SELL_COLUMNS) do
        if not column.nosort then
            local b = CreateFrame("Button", nil, page)
            b:SetSize(column.width, 18)
            b:SetPoint("TOPLEFT", column.x, -93)
            b.label = ui.fontString(b, 11, 0.76, 0.76, 0.72)
            b.label:SetPoint(column.left and "LEFT" or "RIGHT")
            b.label:SetText(column.label)
            b.column = column
            sellHeaders[i] = b
        end
    end
    for i = 1, SELL_ROWS do
        local f = CreateFrame("Frame", nil, page)
        f:SetSize(ui.PAGE_W - 20, SELL_ROW)
        f:SetPoint("TOPLEFT", 0, -112 - (i - 1) * SELL_ROW)
        f:EnableMouse(true)
        f.cells = {}
        for _, column in ipairs(SELL_COLUMNS) do
            if column.key == "keep" then
                local b = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
                b:SetSize(column.width, 18)
                b:SetPoint("LEFT", column.x, 0)
                b:SetText("Keep")
                b:SetScript("OnClick", function()
                    if f.row and f.row.where == "guide" then
                        ns.GuideSell(f.row.itemID, true)  -- sell it all the same
                        ns.ApplySettings()
                        ui.refresh()
                    elseif f.row and f.row.where == "kept" then
                        ns.db.ignored[f.row.itemID] = nil  -- sell it: count it again
                        ns.ApplySettings()
                        ui.refresh()
                    elseif f.row then
                        ns.GuideSell(f.row.itemID, false)  -- keeping it also takes back an earlier "sell anyway"
                        ns.Ignore(f.row.itemID, f.row.link)
                        ui.refresh()
                    end
                end)
                ui.tip(b, "Keep or sell", "Keep leaves this item out of every total and out of the To vendor and To auction groups. Sell counts a kept item again.")
                f.cells.keep = b
            else
                local text = ui.fontString(f, 12)
                text:SetWidth(column.width)
                text:SetJustifyH(column.left and "LEFT" or "RIGHT")
                text:SetWordWrap(false)
                text:SetPoint("LEFT", column.x, 0)
                f.cells[column.key] = text
            end
        end
        f:SetScript("OnEnter", function(self)
            if self.row and self.row.link then
                GameTooltip:SetOwner(self, "ANCHOR_CURSOR")
                GameTooltip:SetHyperlink(self.row.link)
                GameTooltip:Show()
            end
        end)
        f:SetScript("OnLeave", function() GameTooltip:Hide() end)
        sellRows[i] = f
    end
    page:EnableMouseWheel(true)
    page:SetScript("OnMouseWheel", function(_, delta)
        sellOffset = sellOffset - delta * 3
        drawSell()
    end)
    sellSummary = ui.fontString(page, 11, 0.76, 0.76, 0.72)
    sellSummary:SetPoint("BOTTOMLEFT", 14, 10)
    sellSummary:SetWidth(ui.PAGE_W - 28)
    sellSummary:SetJustifyH("LEFT")
    return page
end

ns.AddPage({ key = "sell", label = "Items", order = 6, gap = true, icon = "Interface\\Icons\\INV_Misc_Bag_08",
    sub = "Every stack in this character's bags: what to sell where, and what you keep.", build = buildSell, draw = drawSell,
    count = function() return #(ns.result and ns.result.items or {}) end, noRange = true })
