-- The sorting window: this character's bag stacks in three sections, Keep, To vendor and To auction. It opens at
-- a vendor, the auction house, a mailbox, a trade and with the bags, each if the player wants. It stands beside the
-- bags and does not replace them. Dragging a stack to another
-- section is remembered for that item, and the totals follow.
--
-- The same three sections make the menu's Items page (ns.NewSortView), where nothing can be selected or sold.
--
-- Selling is always confirmed. The player clicks the stacks to sell, which can't be done in Keep, or has Sell
-- all choose those listed under To vendor, where they show as chosen; then a second click sells. Each stack is
-- looked at again just before it is sold.
--
-- A right-click in the window does what it does in the bags, for one stack, and only where that is plain: sells it
-- to a vendor (never one that is kept), puts it in the bank, on a letter or in a trade. Anywhere else it does
-- nothing, since using a bag item would drink, equip or open it.

local _, ns = ...

local ui = ns.ui
local C = ui.C

local COL_W, ROW_H, ROWS, GAP = 226, 22, 13, 8
local WIDTH = 3 * COL_W + 2 * GAP + 24
local OUTDATED = 3 * 3600  -- a last auction scan older than this is said to be outdated
local TOOLS_Y = -34         -- the row with the search and the order, under the title
local HEAD_Y, HEAD_H = -60, 40
local COL_H = HEAD_H + ROWS * ROW_H + 6
local HEIGHT = -HEAD_Y + COL_H + 78
local SELL_GAP = 0.2        -- between one sale and the next, so the server keeps up
local CLICKS = 2            -- clicks on Sell before anything is sold, however fast
local CLICK_GAP = 0.5       -- between two right-click moves
local CLICK_FOR = 8         -- seconds after which the count starts again
local MOST = 12             -- stacks in one sale: the vendor buys back only this many of the last ones
local RARE = 3
local HEARTHSTONE = 6948    -- never anything to sort
local SORT_HELP = "Drag to sort: Milk Money remembers it for every stack of that item."

local SECTIONS = {
    { key = "keep", title = "KEEP", sub = "never counted or sold" },
    { key = "vendor", title = "TO VENDOR", sub = "worth most at a merchant", here = "SELL HERE" },
    { key = "auction", title = "TO AUCTION", sub = "worth most at auction", here = "LIST THESE" },
}
local NAMES = { keep = "Keep", vendor = "To vendor", auction = "To auction" }

local window, ghost
local atMerchant, atAuction, atMail, atTrade = false, false, false, false
local atBank = false
local movedAt               -- when a right-click last moved a stack
local MAIL_SLOTS, TRADE_SLOTS = 12, 6
local bagsOpen = false
local openedByItself = false
local BAG_LOOK = 0.2        -- seconds between looks at whether a bag is open
local selected = {}         -- bag * 100 + slot -> { itemID, link, count }
local presses, pressedAt = 0, nil
local byAll = false         -- the clicks counted began with Sell all
local selling
-- A view is one showing of the three sections, in the window or on the menu's page: { lists, query (what its
-- search box holds, in small letters), columns, rows (how many a column shows), colW, sell (selling is offered),
-- away (kept items not in the bags are listed too), hint, redraw }. This one is the window's.
local main = { lists = { keep = {}, vendor = {}, auction = {} }, query = "", columns = {}, rows = ROWS,
    colW = COL_W, sell = true }

local function matches(view, row)
    return view.query == "" or (row.name or ""):lower():find(view.query, 1, true) ~= nil
end
local dragging

local function now()
    return GetTime and GetTime() or time()
end

local function money(copper)
    return ns.FormatMoney(copper, ns.MoneyStyle(), false)
end

-- What is where ------------------------------------------------------------------------------------

-- Last added ---------------------------------------------------------------------------------------

local function nextNumber()
    ns.db.keptCount = ns.db.keptCount + 1
    return ns.db.keptCount
end

-- Notes the order items come into the bags, per character: when there are more of an item than at the last look.
-- Splitting or moving stacks adds nothing. At the very first look there is no telling, so nothing counts as new.
function ns.TrackAdded()
    if not ns.char then
        return
    end
    local counts, order, any = {}, {}, false
    for bag = 0, ns.LastBag() do
        for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            if info and info.itemID then
                if not counts[info.itemID] then
                    order[#order + 1] = info.itemID
                end
                counts[info.itemID] = (counts[info.itemID] or 0) + (info.stackCount or 1)
                any = true
            end
        end
    end
    if not any then
        return  -- while logging in the bags can read as empty: forgetting them would make everything new again
    end
    local old, new = ns.char.bagAdded, {}
    for _, id in ipairs(order) do
        local had = old and old[id]
        local at = had and had.at or 0
        if old and counts[id] > (had and had.n or 0) then
            at = nextNumber()
        end
        new[id] = { n = counts[id], at = at }
    end
    ns.char.bagAdded = new
end

-- When a row's item last came to where it is: into the bags, or into its section by hand.
local function addedAt(row)
    local came = ns.char.bagAdded and ns.char.bagAdded[row.itemID]
    return math.max(ns.db.keptAt[row.itemID] or 0, came and came.at or 0)
end

local ORDERS = { { key = "recent", label = "Last added" }, { key = "name", label = "A to Z" },
    { key = "value", label = "Value" } }

local function orderNow()
    for i, order in ipairs(ORDERS) do
        if order.key == ns.db.sortBy then
            return order, i
        end
    end
    return ORDERS[1], 1
end

local function sortSection(_, list)
    local by = orderNow().key
    table.sort(list, function(a, b)
        if by == "recent" then
            local x, y = addedAt(a), addedAt(b)
            if x ~= y then
                return x > y
            end
        elseif by == "name" then
            local x, y = a.name:lower(), b.name:lower()
            if x ~= y then
                return x < y
            end
        end
        if a.value ~= b.value then
            return a.value > b.value
        end
        if a.name ~= b.name then
            return a.name < b.name
        end
        return a.key < b.key
    end)
end

-- This character's stacks by section. A row: { key, bag, slot, itemID, link, name, quality, count, value (in its
-- section), vendorValue (what selling it to a vendor brings), noAuction, chosen (placed by hand), step (held for a
-- RestedXP guide) }. Quest items and kinds that are switched off are in none.
function ns.Sections()
    ns.TrackAdded()
    local out = { keep = {}, vendor = {}, auction = {} }
    local s, guide, prices = ns.db, ns.GuideSlots(), {}
    for bag = 0, ns.LastBag() do
        for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
            local item = ns.ReadSlot(bag, slot)
            local key = bag * 100 + slot
            if item and item.itemID ~= HEARTHSTONE and item.category ~= "quest"
                and (ns.IsKept(item.itemID) or ns.Counts(item)) then
                if s.mode ~= "vendor" and not item.noAuction then
                    if prices[item.link] == nil then
                        prices[item.link] = ns.AuctionPrice(item.link, item.itemID) or false
                    end
                    item.auction = prices[item.link] or nil
                end
                local value, where = ns.StackValue(item, s)
                local step
                if ns.IsKept(item.itemID) then
                    where = "keep"
                elseif guide[key] then
                    where, step = "keep", guide[key]
                end
                if where then
                    table.insert(out[where], {
                        key = key, bag = bag, slot = slot, itemID = item.itemID, link = item.link, name = item.name,
                        quality = item.quality, count = item.count, value = value, vendorValue = item.vendor * item.count,
                        noAuction = item.noAuction, soulbound = item.soulbound, step = step,
                        chosen = ns.IsKept(item.itemID) or s.sorted[item.itemID] ~= nil,
                    })
                end
            end
        end
    end
    for section, list in pairs(out) do
        sortSection(section, list)
    end
    return out
end

-- Sorting by hand ------------------------------------------------------------------------------------

-- Puts an item in a section, for all its stacks, from now on. "auto" lets the prices decide again. Returns true
-- when done, else false and why not. row: one of its stacks, where known.
function ns.Place(itemID, link, section, row)
    local s = ns.db
    if not row then
        for _, list in pairs(ns.Sections()) do
            for _, r in ipairs(list) do
                if r.itemID == itemID then
                    row = row or r
                end
            end
        end
    end
    local name = link and link:match("|h%[(.-)%]|h") or row and row.name or ("item " .. itemID)
    if section == "vendor" or section == "auction" then
        local item = row or ns.ItemFromLink(link, itemID, 1)
        if not item then
            return false, "That item is still loading. Try again."
        end
        if section == "vendor" and (item.vendorValue or item.vendor or 0) <= 0 then
            return false, "No vendor buys " .. name .. "."
        end
        if section == "auction" and item.noAuction then
            return false, name .. " can't be auctioned."
        end
        if row and row.step then
            ns.Print(("Your RestedXP guide still needs %s. It is no longer held back."):format(name))
        end
        ns.SetKept(itemID, nil)
        s.sorted[itemID] = section
        s.keptAt[itemID] = nextNumber()
        if ns.GuideNeeds()[itemID] then
            ns.GuideSell(itemID, true)
        end
    elseif section == "keep" then
        s.sorted[itemID] = nil
        ns.GuideSell(itemID, false)
        ns.Ignore(itemID, link)
        return true
    else
        s.sorted[itemID] = nil
        ns.SetKept(itemID, nil)
        ns.GuideSell(itemID, false)
        s.keptAt[itemID] = nextNumber()
    end
    ns.ApplySettings()
    return true
end

-- Choosing what to sell -------------------------------------------------------------------------------

local function resetClicks()
    presses, pressedAt, byAll = 0, nil, false
end

-- The chosen stacks that are still just as chosen and still allowed to be sold, in their order in the window.
-- Anything that has changed is dropped from the choice, and the count of clicks starts again.
local function prune()
    local rows, still = {}, {}
    for _, section in ipairs({ "vendor", "auction" }) do
        for _, row in ipairs(main.lists[section]) do
            local pick = selected[row.key]
            -- a stack the search hides is dropped too: only what can be seen gets sold
            if pick and pick.itemID == row.itemID and pick.link == row.link and pick.count == row.count
                and row.vendorValue > 0 and matches(main, row) then
                still[row.key] = pick
                rows[#rows + 1] = row
            end
        end
    end
    for key in pairs(selected) do
        if not still[key] then
            resetClicks()
        end
    end
    selected = still
    return rows
end

function ns.SelectedForSale()
    return prune()
end

local update

local function toggle(view, row, section)
    if selling or not view.sell then
        return
    end
    if selected[row.key] then
        selected[row.key] = nil
    elseif section == "keep" then
        main.hint = "Items in Keep can't be sold. Drag it to another section first."
    elseif not atMerchant then
        main.hint = "Visit a vendor to select items to sell."
    elseif row.vendorValue <= 0 then
        main.hint = "No vendor buys " .. row.name .. "."
    elseif #prune() >= MOST then
        return  -- full: the note says why
    else
        selected[row.key] = { itemID = row.itemID, link = row.link, count = row.count }
    end
    resetClicks()
    update()
end

-- Selling ---------------------------------------------------------------------------------------------

-- Why this stack must not be sold right now, or nil when it may. Everything is looked at again: the vendor, the
-- slot, and the player's keeps.
local function whyNot(job)
    if not atMerchant then
        return "no vendor is open"
    elseif InCombatLockdown() then
        return "you're in a fight"
    end
    -- anywhere else, using a bag item could list, mail or trade it
    if atTrade then
        return "a trade is open"
    elseif atMail then
        return "a mailbox is open"
    elseif atAuction then
        return "the auction house is open"
    elseif atBank then
        return "the bank is open"
    end
    if InRepairMode and InRepairMode() then
        return "the repair cursor is on"  -- using an item now would repair it
    end
    local info = C_Container.GetContainerItemInfo(job.bag, job.slot)
    if not info or info.itemID ~= job.itemID or info.hyperlink ~= job.link or (info.stackCount or 1) ~= job.count then
        return "it changed in your bags"
    elseif info.isLocked then
        return "the game has it locked"
    elseif info.hasNoValue then
        return "no vendor buys it"
    elseif ns.IsKept(job.itemID) then
        return "it is kept"
    elseif ns.GuideSlots()[job.bag * 100 + job.slot] then
        return "your RestedXP guide needs it"
    end
end

local function finishSelling()
    local done = selling
    selling = nil
    if done and done.done > 0 then
        ns.Print(("Sold %d stack%s for %s."):format(done.done, done.done == 1 and "" or "s", money(done.copper)))
    end
    if done and done.skipped > done.told then
        local n = done.skipped - done.told  -- left over when the selling stopped early
        ns.Log("selling", ("%d selected stack%s not sold: the vendor closed or a fight began"):format(n,
            n == 1 and " was" or "s were"))
        ns.Print(("%d selected stack%s not sold: the vendor closed or a fight began."):format(n,
            n == 1 and " was" or "s were"))
    end
    C_Timer.After(0.5, function() update() end)  -- the bags have changed: count again
end

local function sellNext()
    if not selling then
        return
    end
    local job = table.remove(selling.queue, 1)
    if not job then
        finishSelling()
        return
    end
    if not atMerchant or InCombatLockdown() then
        selling.skipped = selling.skipped + #selling.queue + 1
        finishSelling()
        return
    end
    local why = whyNot(job)
    if not why then
        C_Container.UseContainerItem(job.bag, job.slot)
        selling.done = selling.done + 1
        selling.copper = selling.copper + job.vendorValue
    else
        selling.skipped, selling.told = selling.skipped + 1, selling.told + 1
        ns.Print(("%s was not sold: %s."):format(job.name, why))
        ns.Log("selling", ("%s was not sold: %s"):format(job.name, why))
    end
    update()
    C_Timer.After(SELL_GAP, sellNext)
end

-- A right-click: the bags' own, for one stack -------------------------------------------------------------

-- Is the bank really open? Where the game can say, its word counts: using a bag item with no bank would use it.
local function bankOpen()
    local manager, kinds = C_PlayerInteractionManager, Enum and Enum.PlayerInteractionType
    if manager and manager.IsInteractingWithNpcOfType and kinds and kinds.Banker then
        return manager.IsInteractingWithNpcOfType(kinds.Banker) and true or false
    end
    return true
end

-- Picks the stack up and sets it down in the first free slot of a letter or a trade. This can only move it, never
-- use it. Whatever the game won't take goes back where it was.
local function setDown(row, slots, taken, put)
    if not (put and C_Container.PickupContainerItem) then
        return "This game doesn't let addons do that."
    end
    for slot = 1, slots do
        if not taken(slot) then
            C_Container.PickupContainerItem(row.bag, row.slot)
            put(slot)
            if GetCursorInfo() then
                ClearCursor()
                return row.name .. " can't go there."
            end
            return nil
        end
    end
    return "There is no free slot."
end

local function onLetter(slot)
    return GetSendMailItem and GetSendMailItem(slot) ~= nil
end

local function inTrade(slot)
    local name = GetTradePlayerItemInfo and GetTradePlayerItemInfo(slot)
    return name ~= nil and name ~= ""
end

local function bagMove(view, row)
    if not view.sell or selling or row.away or InCombatLockdown() or GetCursorInfo() then
        return  -- the menu's page moves nothing; neither does a full hand
    end
    local places = (atMerchant and 1 or 0) + (atBank and 1 or 0) + (atMail and 1 or 0) + (atTrade and 1 or 0)
    if places ~= 1 or atAuction then
        return  -- nowhere to go, or no telling which of two is meant
    end
    -- the list closes up after a move: a second quick click would land on the next item
    local t = now()
    if movedAt and t - movedAt < CLICK_GAP then
        return
    end
    local info = C_Container.GetContainerItemInfo(row.bag, row.slot)
    if not info or info.itemID ~= row.itemID or info.hyperlink ~= row.link or (info.stackCount or 1) ~= row.count
        or info.isLocked then
        update()
        return
    end
    local problem
    if atMerchant then
        local why = row.vendorValue <= 0 and "no vendor buys it" or whyNot(row)
        if why then
            problem = ("%s was not sold: %s."):format(row.name, why)
        else
            C_Container.UseContainerItem(row.bag, row.slot)
        end
    elseif atBank then
        if bankOpen() then
            C_Container.UseContainerItem(row.bag, row.slot)
        end
    elseif atMail then
        problem = setDown(row, MAIL_SLOTS, onLetter, ClickSendMailItemButton)
    else
        problem = setDown(row, TRADE_SLOTS, inTrade, ClickTradeButton)
    end
    movedAt = t
    main.hint = problem
    if problem then
        ns.Log(atMerchant and "selling" or atMail and "mail" or "trade", problem)
    end
    resetClicks()
    update()
    ns.QueueRefresh(0.3)
end

-- Is a letter the one place a stack could go?
local function onlyMail()
    return atMail and not (atMerchant or atAuction or atBank or atTrade)
end

-- Every stack listed under To auction, onto the letter, as far as it has room. Like a right-click it can only move
-- them. What the search hides stays where it is, and so does whatever is on a letter already (the game locks it).
local function attachAll()
    if selling or not onlyMail() or InCombatLockdown() or GetCursorInfo() then
        return
    end
    main.lists = ns.Sections()
    local put, refused, over = 0, 0, 0
    for _, row in ipairs(main.lists.auction) do
        local info = matches(main, row) and C_Container.GetContainerItemInfo(row.bag, row.slot)
        if info and info.itemID == row.itemID and info.hyperlink == row.link and (info.stackCount or 1) == row.count
            and not info.isLocked then
            local free = false
            for slot = 1, MAIL_SLOTS do
                free = free or not onLetter(slot)
            end
            if not free then
                over = over + 1
            elseif setDown(row, MAIL_SLOTS, onLetter, ClickSendMailItemButton) then
                refused = refused + 1
                ns.Log("mail", row.name .. " can't be mailed")
            else
                put = put + 1
            end
        end
    end
    local function stacks(n)
        return ("%d stack%s"):format(n, n == 1 and "" or "s")
    end
    local said = { "Attached " .. stacks(put) .. "." }
    if over > 0 then
        said[#said + 1] = ("The letter is full: %s left."):format(stacks(over))
    end
    if refused > 0 then
        said[#said + 1] = stacks(refused) .. " can't be mailed."
    end
    movedAt = now()
    main.hint = table.concat(said, " ")
    update()
    ns.QueueRefresh(0.3)
end

-- A click on Sell. Nothing is sold before the third click that counts.
local function pressSell()
    if selling or not atMerchant or InCombatLockdown() then
        return
    end
    main.lists = ns.Sections()
    local rows = prune()
    if #rows == 0 then
        update()
        return
    end
    local t = now()
    if pressedAt and t - pressedAt > CLICK_FOR then
        resetClicks()
    end
    main.hint = nil
    presses, pressedAt = presses + 1, t
    if presses < CLICKS then
        local at = pressedAt
        C_Timer.After(CLICK_FOR + 0.1, function()
            if pressedAt == at then
                resetClicks()
                update()
            end
        end)
        update()
        return
    end
    local queue = {}
    for i = 1, math.min(#rows, MOST) do
        queue[i] = rows[i]  -- a copy of what was confirmed: nothing chosen later joins it
    end
    selected = {}
    resetClicks()
    selling = { queue = queue, total = #queue, done = 0, skipped = 0, told = 0, copper = 0 }
    sellNext()
end

-- Sell all: chooses the stacks listed under To vendor, as many as one sale takes, and counts as the first click.
-- Clicked again, it is the second. What the search hides is not chosen, and anything chosen before is dropped, so
-- that what sells is what is seen under To vendor.
local function sellAll()
    if selling or not atMerchant or InCombatLockdown() then
        return
    end
    if byAll and presses > 0 then
        pressSell()
        return
    end
    main.lists = ns.Sections()
    selected = {}
    resetClicks()
    local n = 0
    for _, row in ipairs(main.lists.vendor) do
        if n < MOST and row.vendorValue > 0 and matches(main, row) then
            selected[row.key] = { itemID = row.itemID, link = row.link, count = row.count }
            n = n + 1
        end
    end
    if n == 0 then
        update()
        return
    end
    pressSell()
    byAll = presses > 0
    update()
end

-- The window ------------------------------------------------------------------------------------------

local function text(parent, size, c, justify)
    local t = ui.fontString(parent, size, c[1], c[2], c[3])
    t:SetJustifyH(justify or "LEFT")
    t:SetWordWrap(false)
    return t
end

local function colored(t, c)
    t:SetTextColor(c[1], c[2], c[3])
end

local function endDrag()
    dragging = nil
    if ghost then
        ghost:Hide()
        ghost:SetScript("OnUpdate", nil)
    end
end

local function placeAndSay(view, itemID, link, section, row)
    local ok, why = ns.Place(itemID, link, section, row)
    view.hint = not ok and why or nil
    view.redraw()
end

-- An item picked up from the bags (the game's cursor) and dropped on a section.
local function takeCursor(view, section)
    local kind, itemID, link = GetCursorInfo()
    if kind == "item" and itemID then
        ClearCursor()
        placeAndSay(view, itemID, link, section)
    end
end

local function startDrag(view, row, section)
    if selling then
        return
    end
    dragging = { view = view, row = row, from = section }
    if not ghost then
        ghost = CreateFrame("Frame", nil, UIParent)
        ghost:SetSize(180, 20)
        ghost:SetFrameStrata("TOOLTIP")
        local bg = ghost:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints()
        ui.fill(bg, C.chosen)
        ui.outline(ghost, C.gold)
        ghost.label = text(ghost, 11, C.value)
        ghost.label:SetPoint("LEFT", 6, 0)
        ghost.label:SetWidth(168)
    end
    ghost.label:SetText(row.link or row.name)
    ghost:SetScript("OnUpdate", function(self)
        local x, y = GetCursorPosition()
        local scale = UIParent:GetEffectiveScale()
        self:ClearAllPoints()
        self:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", x / scale + 12, y / scale + 4)
    end)
    ghost:Show()
end

local function stopDrag()
    local drag = dragging
    endDrag()
    if not drag then
        return
    end
    for _, column in ipairs(drag.view.columns) do
        if column:IsMouseOver() and column.section ~= drag.from then
            -- of an item that isn't in the bags nothing is known: leaving Keep hands it back to the prices
            local to = drag.row.away and "auto" or column.section
            placeAndSay(drag.view, drag.row.itemID, drag.row.link, to, not drag.row.away and drag.row or nil)
            return
        end
    end
end

local function rowTip(self)
    local row = self.row
    if not row then
        return
    end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetHyperlink(row.link or ("item:" .. row.itemID))
    -- the item's own tooltip says what it is; added to it only what is particular here: the prices and why
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine("Milk Money", C.gold[1], C.gold[2], C.gold[3])
    for _, line in ipairs(ns.PriceLines(row)) do
        local c = line[2] == "used" and C.value or line[2] == "price" and C.sub or C.gold
        GameTooltip:AddLine(line[1], c[1], c[2], c[3], true)
    end
    GameTooltip:Show()
end

local function makeRow(view, column, i)
    local r = CreateFrame("Button", nil, column)
    r:SetSize(view.colW - 6, ROW_H - 1)
    r:SetPoint("TOPLEFT", 3, -HEAD_H - 2 - (i - 1) * ROW_H)
    r.section = column.section
    r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    r:RegisterForDrag("LeftButton")
    r.bg = r:CreateTexture(nil, "BACKGROUND", nil, 2)
    r.bg:SetAllPoints()
    r.bg:SetColorTexture(0.36, 0.28, 0.08, 1)
    r.bar = r:CreateTexture(nil, "ARTWORK")
    r.bar:SetPoint("TOPLEFT")
    r.bar:SetPoint("BOTTOMLEFT")
    r.bar:SetWidth(3)
    ui.fill(r.bar, C.gold)
    local hover = r:CreateTexture(nil, "HIGHLIGHT")
    hover:SetAllPoints()
    hover:SetColorTexture(1, 1, 1, 0.07)
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(17, 17)
    r.icon:SetPoint("LEFT", 6, 0)
    r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    r.check = r:CreateTexture(nil, "OVERLAY")
    r.check:SetSize(22, 22)
    r.check:SetPoint("CENTER", r.icon, "CENTER")
    r.check:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
    r.name = text(r, 11, C.value)
    r.name:SetPoint("LEFT", 28, 0)
    r.name:SetWidth(view.colW - 108)
    r.value = text(r, 10, C.text, "RIGHT")
    r.value:SetPoint("RIGHT", -3, 0)
    r:SetScript("OnClick", function(self, button)
        if not self.row then
            return
        end
        if button == "RightButton" then
            bagMove(view, self.row)
        else
            toggle(view, self.row, self.section)
        end
    end)
    r:SetScript("OnDragStart", function(self)
        if self.row then
            startDrag(view, self.row, self.section)
        end
    end)
    r:SetScript("OnDragStop", stopDrag)
    r:SetScript("OnReceiveDrag", function(self) takeCursor(view, self.section) end)
    r:SetScript("OnEnter", rowTip)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return r
end

local function makeColumn(view, parent, info, x, y)
    local column = CreateFrame("Frame", nil, parent)
    column:SetSize(view.colW, HEAD_H + view.rows * ROW_H + 6)
    column:SetPoint("TOPLEFT", x, y)
    column:EnableMouse(true)
    column.section, column.info, column.offset, column.view = info.key, info, 0, view
    local bg = column:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    ui.fill(bg, C.panel)
    ui.outline(column)
    column.band = column:CreateTexture(nil, "BACKGROUND", nil, 1)
    column.band:SetPoint("TOPLEFT", 1, -1)
    column.band:SetPoint("TOPRIGHT", -1, -1)
    column.band:SetHeight(HEAD_H - 2)
    column.title = text(column, 12, C.label)
    column.title:SetPoint("TOPLEFT", 9, -7)
    column.sub = text(column, 9, C.sub)
    column.sub:SetPoint("TOPLEFT", 9, -23)
    column.sub:SetWidth(view.colW - 18)
    -- a thick gold frame around the section to act on here
    column.glow = {}
    for j, side in ipairs({ { "TOPLEFT", "TOPRIGHT" }, { "BOTTOMLEFT", "BOTTOMRIGHT" }, { "TOPLEFT", "BOTTOMLEFT" },
        { "TOPRIGHT", "BOTTOMRIGHT" } }) do
        local line = column:CreateTexture(nil, "OVERLAY")
        line:SetPoint(side[1])
        line:SetPoint(side[2])
        if j > 2 then line:SetWidth(3) else line:SetHeight(3) end
        ui.fill(line, C.gold)
        column.glow[j] = line
    end
    if view.sell and info.key == "auction" then
        column.attach = ui.chip(column, "Attach all", 70, 18)
        column.attach:SetPoint("TOPRIGHT", -6, -18)
        column.attach:SetScript("OnClick", attachAll)
        column.attach:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:AddLine("Attach all", 1, 1, 1)
            GameTooltip:AddLine("The stacks listed here, on your letter. A letter holds 12.", nil, nil, nil, true)
            GameTooltip:Show()
        end)
        column.attach:SetScript("OnLeave", function() GameTooltip:Hide() end)
        column.attach:Hide()
    end
    if view.sell and info.key == "vendor" then
        column.sellAll = ui.chip(column, "Sell all", 70, 18)
        column.sellAll:SetPoint("TOPRIGHT", -6, -18)
        column.sellAll:RegisterForClicks("LeftButtonUp")
        column.sellAll:SetScript("OnClick", sellAll)
        column.sellAll:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:AddLine("Sell all", 1, 1, 1)
            GameTooltip:AddLine("The stacks listed here, to this vendor, up to 12 at a time, once confirmed.",
                nil, nil, nil, true)
            GameTooltip:Show()
        end)
        column.sellAll:SetScript("OnLeave", function() GameTooltip:Hide() end)
        column.sellAll:Hide()
    end
    column.empty = text(column, 10, C.sub, "CENTER")
    column.empty:SetPoint("TOP", 0, -HEAD_H - 14)
    column.empty:SetText("Drag items here")
    column.more = text(column, 9, C.sub, "RIGHT")
    column.more:SetPoint("TOPRIGHT", -9, -9)
    column.rows = {}
    for r = 1, view.rows do
        column.rows[r] = makeRow(view, column, r)
    end
    column:SetScript("OnReceiveDrag", function() takeCursor(view, info.key) end)
    column:SetScript("OnMouseUp", function() takeCursor(view, info.key) end)
    column:EnableMouseWheel(true)
    column:SetScript("OnMouseWheel", function(_, delta)
        column.offset = column.offset - delta * 3
        view.redraw()
    end)
    return column
end

local function search(view, value)
    value = (value or ""):lower()
    if value == view.query then
        return
    end
    view.query = value
    for _, column in ipairs(view.columns) do
        column.offset = 0
    end
    view.redraw()
end

local function searchBox(view, parent)
    local box = CreateFrame("EditBox", nil, parent)
    box:SetSize(220, 20)
    box:SetAutoFocus(false)
    box:SetFont(STANDARD_TEXT_FONT, 11, "")
    box:SetTextInsets(7, 7, 0, 0)
    box:SetMaxLetters(40)
    local bg = box:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    ui.fill(bg, C.panel)
    ui.outline(box)
    box.hint = text(box, 11, C.sub)
    box.hint:SetPoint("LEFT", 7, 0)
    box.hint:SetText("Search item names")
    box:SetScript("OnTextChanged", function(self)
        local value = self:GetText() or ""
        self.hint:SetShown(value == "")
        search(view, value)
    end)
    box:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    box:SetScript("OnEscapePressed", function(self)
        self:SetText("")
        self.hint:Show()
        self:ClearFocus()
        search(view, "")
    end)
    box:SetScript("OnHide", function(self) self:ClearFocus() end)  -- a box out of sight must not take the keys
    local clear = ui.chip(parent, "Clear search", 84, 20)
    ui.fill(clear.bg, C.gold)                       -- the menu's primary colour: a search is on
    clear.label:SetTextColor(C.bg[1], C.bg[2], C.bg[3])
    clear:SetPoint("LEFT", box, "RIGHT", 6, 0)
    clear:SetScript("OnClick", function()
        box:SetText("")
        box.hint:Show()
        box:ClearFocus()
        search(view, "")
    end)
    clear:Hide()
    view.clearButton = clear
    return box
end

-- The button that chooses the order, for every section: each click takes the next one.
local function sortButton(view, parent)
    local b = ui.chip(parent, "", 130, 20)
    local function label()
        b:SetText("Sort: " .. orderNow().label)
    end
    b:SetScript("OnClick", function()
        local _, i = orderNow()
        ns.db.sortBy = ORDERS[i % #ORDERS + 1].key
        for _, column in ipairs(view.columns) do
            column.offset = 0
        end
        label()
        view.redraw()
    end)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:AddLine("Sort by", 1, 1, 1)
        GameTooltip:AddLine("Click to change: last added first, A to Z, or most valuable first.", nil, nil, nil, true)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    b.label2 = label
    label()
    return b
end

-- Kept items that aren't in the bags, listed under Keep so that they can be let go of.
local function addAway(lists)
    local here = {}
    for _, list in pairs(lists) do
        for _, row in ipairs(list) do
            here[row.itemID] = true
        end
    end
    for _, entry in ipairs(ns.KeptList()) do
        if not here[entry.id] and entry.id ~= HEARTHSTONE then
            table.insert(lists.keep, { key = -entry.id, itemID = entry.id, name = entry.name, count = 1, value = 0,
                vendorValue = 0, chosen = true, away = true })
        end
    end
    sortSection("keep", lists.keep)
end

local function clearSearch()
    main.query = ""
    if window and window.search then
        window.search:SetText("")
        window.search.hint:Show()
        main.clearButton:Hide()
    end
end

local function build()
    window = CreateFrame("Frame", "MilkMoneySorter", UIParent)
    window:SetSize(WIDTH, HEIGHT)
    local p = ns.db.sortPoint
    window:SetPoint(p[1], UIParent, p[2], p[3], p[4])
    window:SetFrameStrata("HIGH")
    window:SetToplevel(true)
    window:SetClampedToScreen(true)
    window:SetMovable(true)
    window:EnableMouse(true)
    window:RegisterForDrag("LeftButton")
    window:SetScript("OnDragStart", window.StartMoving)
    window:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, relative, x, y = self:GetPoint(1)
        if point then
            ns.db.sortPoint = { point, relative, math.floor(x + 0.5), math.floor(y + 0.5) }
        end
    end)
    window:SetScript("OnHide", function()
        clearSearch()
        selected = {}
        resetClicks()
        endDrag()
    end)
    local bg = window:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    ui.fill(bg, C.bg, 0.97)
    ui.outline(window, { 0.29, 0.259, 0.192 })
    window:Hide()
    table.insert(UISpecialFrames, "MilkMoneySorter")
    local title = text(window, 13, C.gold)
    title:SetPoint("TOPLEFT", 12, -10)
    title:SetText("Milk Money: sort your items")
    local close = CreateFrame("Button", nil, window, "UIPanelCloseButton")
    close:SetSize(24, 24)
    close:SetPoint("TOPRIGHT", -2, -2)
    local settings = ui.chip(window, "Settings", 70, 18)
    settings:SetPoint("TOPRIGHT", -30, -6)
    settings:SetScript("OnClick", function() ns.OpenOptions("sorting") end)
    window.settings = settings
    window.search = searchBox(main, window)
    window.search:SetPoint("TOPLEFT", 12, TOOLS_Y)
    window.sortBy = sortButton(main, window)
    window.sortBy:SetPoint("TOPRIGHT", -12, TOOLS_Y)
    main.sortButton = window.sortBy
    for i, info in ipairs(SECTIONS) do
        main.columns[i] = makeColumn(main, window, info, 12 + (i - 1) * (COL_W + GAP), HEAD_Y)
    end
    window.note = text(window, 10, C.sub)
    window.note:SetPoint("BOTTOMLEFT", 12, 48)
    window.note:SetWidth(WIDTH - 24)
    -- bottom left: the price addon in use, and how long since it last scanned the auction house
    local scanned = CreateFrame("Frame", nil, window)
    scanned:SetSize(240, 28)
    scanned:SetPoint("BOTTOMLEFT", 12, 12)
    scanned.text = text(scanned, 10, C.sub)
    scanned.text:SetPoint("LEFT")
    scanned.old = text(scanned, 10, C.bad)  -- red, after the time
    scanned.old:SetPoint("LEFT", scanned.text, "RIGHT", 6, 0)
    scanned.old:SetText("outdated")
    scanned.old:Hide()
    scanned.draw = function()
        local at, source = ns.LastPriceScan()
        scanned.text:SetText(not source and "No price addon found"
            or at and (source.label .. " last scanned " .. ns.Ago(math.max(0, time() - at)))
            or (source.label .. ": last scan time unknown"))
        scanned.old:SetShown(at ~= nil and time() - at > OUTDATED)
    end
    local since = 0
    scanned:SetScript("OnUpdate", function(_, elapsed)  -- the minutes pass while the window is up
        since = since + (elapsed or 0)
        if since >= 10 then
            since = 0
            scanned.draw()
        end
    end)
    window.scanned = scanned
    window.sell = ui.chip(window, "", 330, 28)
    window.sell:SetPoint("BOTTOMRIGHT", -12, 12)
    window.sell:RegisterForClicks("LeftButtonUp")
    window.sell:SetScript("OnClick", pressSell)
    window.clear = ui.chip(window, "Clear selection", 110, 28)
    window.clear:SetPoint("BOTTOMRIGHT", -350, 12)
    window.clear:SetScript("OnClick", function()
        selected = {}
        resetClicks()
        update()
    end)
end

local function drawColumn(view, column)
    local info, all = column.info, view.lists[column.section]
    local list = {}
    for _, row in ipairs(all) do
        if matches(view, row) then
            list[#list + 1] = row
        end
    end
    -- only the window points at a section: it is what stands beside the vendor or the auction house
    local here = view.sell and (column.section == "vendor" and atMerchant
        or column.section == "auction" and atAuction and not atMerchant) or false
    column.here = here
    view.clearButton:SetShown(view.query ~= "")
    column.offset = math.max(0, math.min(column.offset, #list - view.rows))
    local total = 0
    for _, row in ipairs(all) do
        total = total + row.value
    end
    column.title:SetText(here and (info.title .. "  -  " .. info.here) or info.title)
    colored(column.title, here and C.bg or C.label)
    colored(column.sub, here and C.bg or C.sub)
    ui.fill(column.band, here and C.gold or C.head)
    for _, t in ipairs(column.glow) do
        t:SetShown(here)
    end
    column.sub:SetText(column.section == "keep" and info.sub or (money(total) .. ", " .. info.sub))
    local button, offered = column.attach or column.sellAll, false
    if column.attach then
        offered = onlyMail() and #list > 0
    elseif column.sellAll then
        offered = atMerchant and not (atAuction or atMail or atBank or atTrade or selling) and #list > 0
        local armed = byAll and presses > 0
        column.sellAll:SetText(armed and "Confirm" or "Sell all")
        ui.choose(column.sellAll, armed)
    end
    if button then
        button:SetShown(offered and true or false)
        column.sub:SetWidth(view.colW - (offered and 92 or 18))
        if offered then
            column.sub:SetText(money(total))  -- the button takes the rest of the line
        end
    end
    local count = view.query ~= "" and (#list .. " of " .. #all) or (#list > view.rows and tostring(#list) or "")
    column.more:SetText(#list > view.rows and (count .. " - scroll") or count)
    colored(column.more, here and C.bg or C.sub)
    column.empty:SetShown(#list == 0)
    column.empty:SetText(#all > 0 and "No match" or "Drag items here")
    for i, r in ipairs(column.rows) do
        local row = list[i + column.offset]
        r.row = row
        r:SetShown(row ~= nil)
        if row then
            local held = not row.away and C_Container.GetContainerItemInfo(row.bag, row.slot)
            r.icon:SetTexture(held and held.iconFileID or GetItemIcon and GetItemIcon(row.itemID))
            r.name:SetText((row.link or row.name) .. (row.count > 1 and (" x" .. row.count) or ""))
            r.value:SetText(row.away and "not in bags" or row.step and ("Step " .. row.step) or money(row.value))
            local on = view.sell and selected[row.key] ~= nil or false
            r.bg:SetShown(on)
            r.bar:SetShown(on)
            r.check:SetShown(on)
        end
    end
end

local function drawSell(rows)
    local total, rare = 0, 0
    for _, row in ipairs(rows) do
        total = total + row.vendorValue
        if (row.quality or 0) >= RARE then
            rare = rare + 1
        end
    end
    local label, ready = nil, false
    local count = ("%d stack%s"):format(#rows, #rows == 1 and "" or "s")
    if selling then
        label = ("Selling %d of %d"):format(selling.done + selling.skipped, selling.total)
    elseif not atMerchant then
        label = "Visit a vendor to sell"
    elseif #rows == 0 then
        label = "Select items to sell"
    else
        ready = true
        if presses == 0 then
            label = ("Sell %s for %s"):format(count, money(total))
        else
            label = ("Last click: sell %s for %s"):format(count, money(total))
        end
    end
    window.sell:SetText(label)
    ui.choose(window.sell, ready)
    if ready and presses > 0 then
        window.sell.label:SetTextColor(1, 0.55, 0.3)
    end
    window.sell:SetShown(atMerchant)
    window.clear:SetShown(atMerchant and #rows > 0 and not selling)
    local warnings = {}
    if rare > 0 then
        warnings[#warnings + 1] = ("Selection includes %d rare or better."):format(rare)
    end
    if #rows >= MOST then
        warnings[#warnings + 1] = ("%d stacks is the most in one sale: the vendor can buy that many back."):format(MOST)
    end
    if #warnings > 0 then
        window.note:SetText(table.concat(warnings, " "))
        window.note:SetTextColor(1, 0.5, 0.25)
    else
        window.note:SetText(main.hint or SORT_HELP)
        colored(window.note, main.hint and C.gold or C.sub)
    end
end

update = function()
    if not window or not window:IsShown() then
        return
    end
    main.lists = ns.Sections()
    local rows = prune()
    main.sortButton.label2()  -- the other view may have changed the order
    for _, column in ipairs(main.columns) do
        drawColumn(main, column)
    end
    drawSell(rows)
    window.scanned.draw()
end
main.redraw = function() update() end
ns.UpdateSorter = main.redraw

-- The three sections on a page of the menu, with their own search: nothing can be selected or sold there.
-- o: width, rows (a column shows). Returns the view; view.draw() fills it, view.height is what it takes.
function ns.NewSortView(parent, o)
    local top = 28
    local view = { lists = { keep = {}, vendor = {}, auction = {} }, query = "", columns = {}, rows = o.rows,
        colW = math.floor((o.width - 2 * GAP) / 3), sell = false, away = true }
    view.search = searchBox(view, parent)
    view.search:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, 0)
    view.sortButton = sortButton(view, parent)
    view.sortButton:SetPoint("TOPRIGHT", parent, "TOPLEFT", 3 * view.colW + 2 * GAP, 0)
    for i, info in ipairs(SECTIONS) do
        view.columns[i] = makeColumn(view, parent, info, (i - 1) * (view.colW + GAP), -top)
    end
    local columnH = HEAD_H + o.rows * ROW_H + 6
    view.note = text(parent, 10, C.sub)
    view.note:SetPoint("TOPLEFT", 0, -top - columnH - 8)
    view.height = top + columnH + 26
    function view.draw()
        view.lists = ns.Sections()
        addAway(view.lists)
        view.sortButton.label2()
        for _, column in ipairs(view.columns) do
            drawColumn(view, column)
        end
        view.note:SetText(view.hint or SORT_HELP)
        colored(view.note, view.hint and C.gold or C.sub)
    end
    view.redraw = function()
        ui.refresh()
        update()  -- the window, if it is up too
    end
    return view
end

function ns.OpenSorter()
    if not window then
        build()
    end
    main.hint = nil
    window:Show()
    update()
end

function ns.ToggleSorter()
    if window and window:IsShown() then
        window:Hide()
    else
        openedByItself = false
        ns.OpenSorter()
    end
end

-- Opening and closing by itself -----------------------------------------------------------------------

local function visits()
    return { vendor = atMerchant, auction = atAuction, trade = atTrade, mail = atMail }
end

-- Is there still a reason the player wants for the window to be up? Open bags are not one at a place whose own
-- switch is off: the game opens the bags there by itself, and that switch is to be obeyed.
local function wanted()
    local auto, refused = ns.db.autoSort, false
    for place, there in pairs(visits()) do
        if there then
            if auto[place] then
                return true
            end
            refused = true
        end
    end
    return bagsOpen and auto.bags and not refused or false
end

local function openByItself()
    if window and window:IsShown() then
        update()
    else
        openedByItself = true
        ns.OpenSorter()
    end
end

local function closeIfUnwanted()
    if window and window:IsShown() then
        if openedByItself and not wanted() then
            window:Hide()
        else
            update()
        end
    end
end

local function arrive(place)
    selected = {}  -- a new visit starts with nothing chosen
    resetClicks()
    clearSearch()
    if ns.db.autoSort[place] then
        openByItself()
    else
        closeIfUnwanted()  -- up only for the bags, and here the player doesn't want it
    end
end

-- Closing the vendor, the auction house, the mailbox or a trade closes the window with it, however it was opened
-- and even with the bags still open: it would otherwise take a second Escape.
local function leave()
    selected = {}
    resetClicks()
    for _, there in pairs(visits()) do
        if there then
            closeIfUnwanted()  -- another place is still open
            return
        end
    end
    if window then
        window:Hide()
    end
end

local function anyBagOpen()
    if type(IsAnyBagOpen) == "function" then
        local ok, open = pcall(IsAnyBagOpen)
        if ok then
            return open and true or false
        end
    end
    if ContainerFrameCombinedBags and ContainerFrameCombinedBags:IsShown() then
        return true
    end
    for i = 1, NUM_CONTAINER_FRAMES or 13 do
        local f = _G["ContainerFrame" .. i]
        if f and f:IsShown() then
            return true
        end
    end
    return false
end

-- Looks at the game's own bags, which other bag addons follow too. Looking, rather than hooking the game's bag
-- functions, notices every way they open and close and changes nothing of the game's.
function ns.CheckBags()
    local open = anyBagOpen()
    if open == bagsOpen or not ns.db then
        return
    end
    bagsOpen = open
    if not open then
        closeIfUnwanted()
    elseif ns.db.autoSort.bags and not InCombatLockdown() and wanted()
        and not (window and window:IsShown()) then
        openByItself()
    end
end

function ns.StartSorter()
    bagsOpen = anyBagOpen()  -- bags already open at login are not just being opened
    if C_Timer.NewTicker then
        C_Timer.NewTicker(BAG_LOOK, ns.CheckBags)
    end
end

local function stopSelling()
    if selling then
        selling.skipped = selling.skipped + #selling.queue
        selling.queue = {}
        finishSelling()
    end
end

local events = {
    MERCHANT_SHOW = function()
        -- a vendor opening has closed any mailbox or auction house, whether or not the game said so
        atMail, atAuction, atBank = false, false, false
        atMerchant = true
        arrive("vendor")
    end,
    MERCHANT_CLOSED = function()
        stopSelling()
        if atMerchant then
            atMerchant = false
            leave()
        end
    end,
    -- the bank has no switch of its own: the window is there with the bags, and goes when the bank closes
    BANKFRAME_OPENED = function()
        atMail, atAuction = false, false
        atBank = true
        update()
    end,
    BANKFRAME_CLOSED = function()
        if atBank then
            atBank = false
            leave()
        end
    end,
    AUCTION_HOUSE_SHOW = function()
        atMail, atBank = false, false
        atAuction = true
        arrive("auction")
    end,
    AUCTION_HOUSE_CLOSED = function()
        if atAuction then
            atAuction = false
            leave()
        end
    end,
    MAIL_SHOW = function()
        atAuction, atBank = false, false
        atMail = true
        arrive("mail")
    end,
    MAIL_CLOSED = function()
        if atMail then
            atMail = false
            leave()
        end
    end,
    TRADE_SHOW = function()
        atTrade = true
        arrive("trade")
    end,
    TRADE_CLOSED = function()
        if atTrade then
            atTrade = false
            leave()
        end
    end,
}

-- The game's own word that one of its windows closed. Some of the events above don't always come on every client.
local CLOSED_BY = { Merchant = "MERCHANT_CLOSED", Auctioneer = "AUCTION_HOUSE_CLOSED", MailInfo = "MAIL_CLOSED",
    TradePartner = "TRADE_CLOSED", Banker = "BANKFRAME_CLOSED" }
function events.PLAYER_INTERACTION_MANAGER_FRAME_HIDE(kind)
    local kinds = Enum and Enum.PlayerInteractionType
    for name, event in pairs(CLOSED_BY) do
        if kinds and kinds[name] ~= nil and kinds[name] == kind then
            events[event]()
        end
    end
end

local frame = CreateFrame("Frame")
ns.sorterFrame = frame
frame:SetScript("OnEvent", ns.Guard(function(_, event, ...)
    if ns.db then
        events[event](...)
    end
end))
for event in pairs(events) do
    pcall(frame.RegisterEvent, frame, event)
end
