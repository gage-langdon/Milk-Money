-- What was sold, where, and for how much.
--
-- Auction sales come from the letters the auction house sends. Vendor sales are noticed when items leave the
-- bags at a vendor and exactly their price arrives. Sales are kept per day and item:
--   { aq, ac = auction units and copper after the cut, vq, vc = vendor units and copper }

local _, ns = ...

local DAY = 86400
local MATERIALS = {
    leather = true, herb = true, ore = true, cloth = true, meat = true, enchanting = true, elemental = true,
    gem = true, parts = true, trade = true, reagent = true,
}

-- Remembers what an item sells for, so that letters, which only have a name, can be compared with vendors.
function ns.NoteItem(name, itemID, vendor, category)
    local known = ns.history.items[name]
    if not known then
        known = {}
        ns.history.items[name] = known
    end
    known.id, known.vendor, known.cat = itemID, vendor, category
end

-- The item behind a name. "Bandit Boots of the Owl" falls back to "Bandit Boots".
function ns.KnownItem(name)
    local items = ns.history.items
    if items[name] then
        return items[name]
    end
    local best
    for base in pairs(items) do
        if name:sub(1, #base + 1) == base .. " " and (not best or #base > #best) then
            best = base
        end
    end
    return best and items[best]
end

-- kind: "a" auction or "v" vendor.
function ns.RecordSale(kind, name, count, copper, when)
    if not ns.db.record then
        return
    end
    local sales, day = ns.CharData().sales, date("%Y-%m-%d", when)
    sales[day] = sales[day] or {}
    local row = sales[day][name]
    if not row then
        row = { aq = 0, ac = 0, vq = 0, vc = 0 }
        sales[day][name] = row
    end
    row[kind .. "q"] = row[kind .. "q"] + count
    row[kind .. "c"] = row[kind .. "c"] + copper
end

-- Best sellers -------------------------------------------------------------------------------------

-- o: allChars (the ticked ones of a group), group, seconds (nil = everything), source ("all", "a", "v"), types ("all", "materials", "other"),
--    rows get where: "Auction", "Vendor" or "Both";
--    sort ("qty", "earned", "each", "vendor", "spread", "extra", "name")
-- spread: what one more at auction earned over a vendor. extra: the spread times the units sold at auction.
function ns.BestSellers(o, now)
    local since = o.seconds and date("%Y-%m-%d", now - o.seconds + DAY) or ""
    local byName, rows = {}, {}
    local chars = {}
    if o.allChars then
        for key, char in pairs(ns.history.chars) do
            if ns.IsIncluded(key, o.group) then
                chars[#chars + 1] = char
            end
        end
    else
        chars[1] = ns.CharData()
    end
    for _, char in ipairs(chars) do
        for day, items in pairs(char.sales) do
            if day >= since then
                for name, sale in pairs(items) do
                    local row = byName[name] or { name = name, aq = 0, ac = 0, vq = 0, vc = 0 }
                    byName[name] = row
                    for _, f in ipairs({ "aq", "ac", "vq", "vc" }) do
                        row[f] = row[f] + (sale[f] or 0)
                    end
                end
            end
        end
    end
    for name, row in pairs(byName) do
        local known = ns.KnownItem(name)
        local isMaterial = known and MATERIALS[known.cat] or false
        row.qty = (o.source ~= "v" and row.aq or 0) + (o.source ~= "a" and row.vq or 0)
        row.earned = (o.source ~= "v" and row.ac or 0) + (o.source ~= "a" and row.vc or 0)
        local wanted = o.types == "all" or (o.types == "materials") == isMaterial
        if row.qty > 0 and wanted then
            -- where it was sold, of the sales shown
            local auction, vendor = o.source ~= "v" and row.aq > 0, o.source ~= "a" and row.vq > 0
            row.where = auction and vendor and "Both" or auction and "Auction" or "Vendor"
            row.id = known and known.id
            row.each = row.earned / row.qty
            row.vendor = known and known.vendor
            if row.aq > 0 and row.vendor and o.source ~= "v" then
                row.spread = row.ac / row.aq - row.vendor
                row.extra = row.spread * row.aq
            end
            rows[#rows + 1] = row
        end
    end
    local key = o.sort
    table.sort(rows, function(a, b)
        local x, y = a[key], b[key]
        if x ~= y then
            if x == nil or y == nil then
                return y == nil  -- unknown goes last
            end
            if key == "name" then
                return x < y
            end
            return x > y
        end
        return a.name < b.name
    end)
    return rows
end

-- Vendor sales -------------------------------------------------------------------------------------

local MATCH_FOR = 10        -- seconds in which items and gold must add up
local open = false
local last, cash, repair, removed, added, gained, since

local function snapshot()
    local out = {}
    for bag = 0, ns.LastBag() do
        for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
            local item = ns.ReadSlot(bag, slot)
            if item and item.vendor > 0 then
                local row = out[item.itemID] or { name = item.name, vendor = item.vendor, n = 0 }
                out[item.itemID] = row
                row.n = row.n + item.count
            end
        end
    end
    return out
end

local function forget()
    removed, added, gained, since = {}, {}, 0, nil
end

local function worth(list)
    local total = 0
    for _, row in pairs(list) do
        total = total + row.n * row.vendor
    end
    return total
end

local function move(list, other, id, row, n)
    -- An item that comes back cancels one that left.
    local undo = other[id] and math.min(n, other[id].n) or 0
    if undo > 0 then
        other[id].n = other[id].n - undo
        n = n - undo
    end
    if n > 0 then
        list[id] = list[id] or { name = row.name, vendor = row.vendor, n = 0 }
        list[id].n = list[id].n + n
    end
end

local function book(list, sign)
    for _, row in pairs(list) do
        if row.n > 0 then
            ns.RecordSale("v", row.name, sign * row.n, sign * row.n * row.vendor, time())
        end
    end
    forget()
end

function ns.CheckVendor()
    if not open then
        return
    end
    if since and time() - since > MATCH_FOR then
        forget()
    end
    local now, money = snapshot(), GetMoney() or 0
    for id, row in pairs(last) do
        local left = now[id] and now[id].n or 0
        if left < row.n then
            move(removed, added, id, row, row.n - left)
        end
    end
    for id, row in pairs(now) do
        local had = last[id] and last[id].n or 0
        if row.n > had then
            move(added, removed, id, row, row.n - had)
        end
    end
    gained = gained + money - cash
    last, cash = now, money
    local out, back = worth(removed), worth(added)
    if out > 0 or back > 0 or gained ~= 0 then
        since = since or time()
    end
    if out > 0 and (gained == out or repair > 0 and gained == out - repair) then
        book(removed, 1)
    elseif out == 0 and back > 0 and gained == -back then
        book(added, -1)  -- bought back
    end
end

local queued = false
local function queue()
    if open and not queued then
        queued = true
        C_Timer.After(0.3, function()
            queued = false
            ns.CheckVendor()
        end)
    end
end

local events = {
    MERCHANT_SHOW = function()
        forget()
        last, cash = snapshot(), GetMoney() or 0
        repair = GetRepairAllCost and GetRepairAllCost() or 0
        open = true
    end,
    MERCHANT_CLOSED = function()
        ns.CheckVendor()
        open = false
    end,
    BAG_UPDATE_DELAYED = queue,
    PLAYER_MONEY = queue,
}

local frame = CreateFrame("Frame")
ns.salesFrame = frame
frame:SetScript("OnEvent", function(_, event)
    if ns.db then
        events[event]()
    end
end)
for event in pairs(events) do
    pcall(frame.RegisterEvent, frame, event)
end

-- Selling at a vendor ------------------------------------------------------------------------------
--
-- While a vendor is open, a button sells every stack the panel counts as To vendor: kept items, items worth more
-- at auction and quest items stay. One stack at a time, a moment apart, so the server keeps up. Each slot is
-- checked again just before it is sold.

local SELL_GAP = 0.2
local BUYBACK = 12          -- the vendor buys back only this many of the last sales
local sellButton, selling
local atMerchant = false

-- The bag slots holding stacks best sold to a vendor right now: { bag, slot, itemID, link, count, value }.
function ns.VendorSlots()
    local s, out, prices = ns.db, {}, {}
    local guide = ns.GuideSlots()
    for bag = 0, ns.LastBag() do
        for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
            local item = ns.ReadSlot(bag, slot)
            local info = item and C_Container.GetContainerItemInfo(bag, slot)
            if item and ns.Counts(item) and item.vendor > 0 and not (info and info.isLocked) and not guide[bag * 100 + slot] then
                if s.mode ~= "vendor" and not item.noAuction then
                    if prices[item.link] == nil then
                        prices[item.link] = ns.AuctionPrice(item.link, item.itemID) or false
                    end
                    item.auction = prices[item.link] or nil
                end
                local value, where = ns.StackValue(item, s)
                if where == "vendor" then
                    out[#out + 1] = { bag = bag, slot = slot, itemID = item.itemID, link = item.link, count = item.count, value = value }
                end
            end
        end
    end
    table.sort(out, function(a, b) return a.value > b.value end)
    return out
end

local function sellMoney(copper)
    return ns.FormatMoney(copper, ns.MoneyStyle(), false)
end

local function sellText(list)
    local total = 0
    for _, job in ipairs(list) do
        total = total + job.value
    end
    return total
end

local function updateSellButton()
    if not sellButton then
        return
    end
    local show = atMerchant and ns.db.sellButton
    sellButton:SetShown(show)
    if not show then
        return
    end
    if selling then
        sellButton.label:SetText(("Selling %d of %d"):format(selling.done, selling.total))
        sellButton.label:SetTextColor(0.94, 0.94, 0.92)
        return
    end
    local list = ns.VendorSlots()
    sellButton.list = list
    if #list == 0 then
        sellButton.label:SetText("Nothing to vendor")
        sellButton.label:SetTextColor(0.54, 0.54, 0.52)
    else
        sellButton.label:SetText(("Sell %d stack%s  %s"):format(#list, #list == 1 and "" or "s",
            sellMoney(sellText(list))))
        sellButton.label:SetTextColor(0.949, 0.757, 0.306)
    end
    sellButton:SetWidth(math.max(160, sellButton.label:GetStringWidth() + 46))
end
ns.UpdateSellButton = updateSellButton

local function finishSelling()
    if selling and selling.done > 0 then
        ns.Print(("Sold %d stack%s for %s."):format(selling.done, selling.done == 1 and "" or "s",
            sellMoney(selling.copper)))
    end
    selling = nil
    C_Timer.After(0.5, updateSellButton)  -- the bags have changed: count again
end

local function sellNext()
    if not selling then
        return
    end
    if not atMerchant or InCombatLockdown() then
        finishSelling()
        return
    end
    local job = table.remove(selling.queue, 1)
    if not job then
        finishSelling()
        return
    end
    local info = C_Container.GetContainerItemInfo(job.bag, job.slot)
    if info and info.itemID == job.itemID and not info.isLocked and not ns.db.ignored[job.itemID] then
        C_Container.UseContainerItem(job.bag, job.slot)
        selling.done = selling.done + 1
        selling.copper = selling.copper + job.value
    end
    updateSellButton()
    C_Timer.After(SELL_GAP, sellNext)
end

function ns.SellToVendor()
    if selling or not atMerchant or InCombatLockdown() then
        return
    end
    local list = ns.VendorSlots()
    if #list == 0 then
        return
    end
    selling = { queue = list, total = #list, done = 0, copper = 0 }
    sellNext()
end

-- Is the game's vendor window really on the screen? An addon with its own vendor window (Daylight UI) keeps the
-- game's shown but out of sight.
local function merchantOnScreen()
    local m = MerchantFrame
    if not (m and m:IsShown()) then
        return false
    end
    local alpha = m.GetEffectiveAlpha and m:GetEffectiveAlpha()
    if alpha and alpha < 0.1 then
        return false
    end
    local left, top = m:GetLeft(), m:GetTop()
    local width, height = UIParent:GetWidth(), UIParent:GetHeight()
    if left and top and width and height then
        return left >= -10 and left < width and top > 0 and top <= height + 10
    end
    return true
end

-- Above the game's vendor window when it is on screen and the player hasn't moved the button; else where it was put.
local function placeSellButton()
    sellButton:ClearAllPoints()
    if ns.db.sellAttached and merchantOnScreen() then
        sellButton:SetPoint("BOTTOMRIGHT", MerchantFrame, "TOPRIGHT", 0, 4)
    else
        local p = ns.db.sellPoint
        sellButton:SetPoint(p[1], UIParent, p[2], p[3], p[4])
    end
end

local function createSellButton()
    local b = CreateFrame("Button", "MilkMoneySellButton", UIParent, "BackdropTemplate")
    b:SetSize(180, 30)
    b:SetFrameStrata("HIGH")
    b:SetClampedToScreen(true)
    b:SetMovable(true)
    b:RegisterForDrag("LeftButton")
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
    b:SetBackdropColor(0.051, 0.051, 0.055, 0.92)
    b:SetBackdropBorderColor(0.369, 0.298, 0.149, 1)
    local icon = b:CreateTexture(nil, "ARTWORK")
    icon:SetSize(18, 18)
    icon:SetPoint("LEFT", 7, 0)
    icon:SetTexture("Interface\\Icons\\INV_Misc_Coin_01")
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    b.label = b:CreateFontString(nil, "OVERLAY")
    b.label:SetFont(STANDARD_TEXT_FONT, 12, "")
    b.label:SetPoint("LEFT", icon, "RIGHT", 8, 0)
    local hover = b:CreateTexture(nil, "HIGHLIGHT")
    hover:SetAllPoints()
    hover:SetColorTexture(1, 1, 1, 0.06)
    b:SetScript("OnClick", function(_, button)
        if button == "RightButton" then
            if IsShiftKeyDown() then
                ns.db.sellAttached = true  -- back on the vendor window
                placeSellButton()
            end
            return
        end
        ns.SellToVendor()
    end)
    b:SetScript("OnDragStart", function(self)
        if IsShiftKeyDown() then
            self:StartMoving()
        end
    end)
    b:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, relative, x, y = self:GetPoint(1)
        if point then
            ns.db.sellPoint = { point, relative, math.floor(x + 0.5), math.floor(y + 0.5) }
            ns.db.sellAttached = false  -- where the player put it, from now on
        end
    end)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:AddLine("Sell to the vendor", 1, 1, 1)
        local list = self.list or {}
        if #list == 0 then
            GameTooltip:AddLine("Nothing in your bags is best sold here. Kept items and items worth more at auction stay.", 0.75, 0.75, 0.72, true)
        else
            for i = 1, math.min(10, #list) do
                local job = list[i]
                GameTooltip:AddDoubleLine(job.link .. (job.count > 1 and (" x" .. job.count) or ""),
                    sellMoney(job.value), 1, 1, 1, 1, 1, 1)
            end
            if #list > 10 then
                GameTooltip:AddLine(("and %d more"):format(#list - 10), 0.6, 0.6, 0.58)
            end
            GameTooltip:AddLine("Kept items and items worth more at auction stay.", 0.75, 0.75, 0.72, true)
            if #list > BUYBACK then
                GameTooltip:AddLine(("The vendor can buy back only the last %d."):format(BUYBACK), 1, 0.5, 0.25, true)
            end
        end
        GameTooltip:AddLine("Shift-drag to move. Shift-right-click to put it back on the vendor window.", 0.5, 0.8, 0.5, true)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    b:Hide()
    sellButton = b
end

local sellEvents = {
    MERCHANT_SHOW = function()
        atMerchant = true
        if not sellButton then
            createSellButton()
        end
        placeSellButton()
        updateSellButton()
        C_Timer.After(0, function()           -- another addon may move the vendor window aside as it opens
            if atMerchant then
                placeSellButton()
            end
        end)
    end,
    MERCHANT_CLOSED = function()
        atMerchant = false
        selling = nil
        updateSellButton()
    end,
    BAG_UPDATE_DELAYED = function()
        if atMerchant and not selling then
            updateSellButton()
        end
    end,
}

local sellFrame = CreateFrame("Frame")
ns.sellFrame = sellFrame
sellFrame:SetScript("OnEvent", function(_, event)
    if ns.db then
        sellEvents[event]()
    end
end)
for event in pairs(sellEvents) do
    pcall(sellFrame.RegisterEvent, sellFrame, event)
end
