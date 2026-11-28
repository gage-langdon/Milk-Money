-- The Items page of the menu (the sorting window's view, without selling), and the helpers for kept items and the
-- auction threshold's steps.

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
    for _, kept in ipairs({ ns.db.ignored, ns.char and ns.char.keptAnyway or {} }) do
        for id, name in pairs(kept) do
            if ns.IsKept(id) and (kept == ns.db.ignored) ~= ns.NoUseFor(id) then
                out[#out + 1] = { id = id, name = tostring(name) }
            end
        end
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

-- Items: the sorting window's three sections, on a page of the menu ----------------------------------------------

local ROWS = 19             -- as many as fit without the page scrolling
local view, height

local function build(parent)
    local page = CreateFrame("Frame", nil, parent)
    page:SetAllPoints()
    view = ns.NewSortView(page, { width = ui.CONTENT_W, rows = ROWS })
    height = view.height
    return page
end

ns.AddPage({ key = "sell", label = "Items", order = 6, gap = true, icon = "Interface\\Icons\\INV_Misc_Bag_08",
    sub = "What is in your bags: what you keep, and what to vendor or auction.",
    build = build, draw = function() view.draw() end, height = function() return height end,
    count = function() return #(ns.result and ns.result.items or {}) end, noRange = true })
