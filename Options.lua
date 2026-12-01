-- Settings pages under Options > AddOns > Milk Money.

local _, ns = ...

local mainCategory
local refreshers = {}   -- page -> list of functions that show the current settings

local function changed()
    ns.ApplySettings()
end

-- Simple vertical layout: each widget is placed below the last one.
local function newPage(name)
    local page = CreateFrame("Frame")
    page.name = name
    refreshers[page] = {}
    local scroll = CreateFrame("ScrollFrame", nil, page, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 8, -8)
    scroll:SetPoint("BOTTOMRIGHT", -30, 8)
    local body = CreateFrame("Frame", nil, scroll)
    body:SetSize(560, 10)
    scroll:SetScrollChild(body)
    page.body, page.y = body, -8
    page:SetScript("OnShow", function()
        for _, refresh in ipairs(refreshers[page]) do
            refresh()
        end
    end)
    return page
end

local function advance(page, height)
    local y = page.y
    page.y = y - height
    page.body:SetHeight(-page.y + 20)
    return y
end

local function onRefresh(page, func)
    table.insert(refreshers[page], func)
    func()
end

local function tip(widget, label, text)
    if not text then
        return
    end
    widget:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(label, 1, 1, 1)
        GameTooltip:AddLine(text, nil, nil, nil, true)
        GameTooltip:Show()
    end)
    widget:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)
end

local function text(page, value, font, x, y)
    local label = page.body:CreateFontString(nil, "ARTWORK", font or "GameFontHighlight")
    label:SetPoint("TOPLEFT", x or 8, y)
    label:SetJustifyH("LEFT")
    label:SetText(value)
    return label
end

local function heading(page, value)
    text(page, value, "GameFontNormalLarge", 8, advance(page, 30) - 6)
end

local function note(page, value)
    local label = text(page, value, "GameFontDisableSmall", 8, advance(page, 34))
    label:SetWidth(540)
end

local function checkAt(page, label, help, x, y, get, set)
    local box = CreateFrame("CheckButton", nil, page.body, "UICheckButtonTemplate")
    box:SetSize(24, 24)
    box:SetPoint("TOPLEFT", x, y)
    local caption = page.body:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    caption:SetPoint("LEFT", box, "RIGHT", 4, 0)
    caption:SetText(label)
    box:SetScript("OnClick", function(self)
        set(self:GetChecked() and true or false)
        changed()
    end)
    tip(box, label, help)
    onRefresh(page, function() box:SetChecked(get()) end)
    return box
end

local function check(page, label, key, help)
    return checkAt(page, label, help, 8, advance(page, 26),
        function() return ns.db[key] end, function(v) ns.db[key] = v end)
end

-- A button that steps through its choices. choices: function returning a list of { value, label }.
local function choice(page, label, key, help, choices)
    local y = advance(page, 32)
    text(page, label, "GameFontHighlight", 8, y - 6)
    local button = CreateFrame("Button", nil, page.body, "UIPanelButtonTemplate")
    button:SetSize(240, 24)
    button:SetPoint("TOPLEFT", 220, y)
    local function index(list)
        for i, c in ipairs(list) do
            if c[1] == ns.db[key] then
                return i
            end
        end
        return 1
    end
    local function show()
        local list = choices()
        button:SetText(list[index(list)][2])
    end
    button:SetScript("OnClick", function()
        local list = choices()
        ns.db[key] = list[index(list) % #list + 1][1]
        show()
        changed()
    end)
    tip(button, label, help)
    onRefresh(page, show)
end

-- With steps, the slider picks one of those values; show() gets the value, not its place.
local function slider(page, label, key, help, low, high, step, show, scale, steps)
    scale = scale or 1
    if steps then
        low, high, step, scale = 1, #steps, 1, 1
    end
    local function toSaved(v)
        return steps and steps[v] or v * scale
    end
    local function fromSaved(v)
        if not steps then
            return v / scale
        end
        local best, gap = 1, math.huge
        for i, x in ipairs(steps) do
            if math.abs(x - v) < gap then best, gap = i, math.abs(x - v) end
        end
        return best
    end
    local y = advance(page, 46)
    local caption = text(page, label, "GameFontHighlight", 8, y)
    local s = CreateFrame("Slider", nil, page.body)
    s:SetOrientation("HORIZONTAL")
    s:SetSize(300, 16)
    s:SetPoint("TOPLEFT", 12, y - 18)
    s:SetThumbTexture("Interface\\Buttons\\UI-SliderBar-Button-Horizontal")
    local track = s:CreateTexture(nil, "BACKGROUND")
    track:SetPoint("LEFT")
    track:SetPoint("RIGHT")
    track:SetHeight(4)
    track:SetColorTexture(0.3, 0.3, 0.3, 0.9)
    s:SetMinMaxValues(low, high)
    s:SetValueStep(step)
    s:SetObeyStepOnDrag(true)
    s:EnableMouse(true)
    local loading = false
    local function paint(value)
        caption:SetText(label .. ": |cffffd100" .. show(steps and steps[value] or value) .. "|r")
    end
    s:SetScript("OnValueChanged", function(_, value)
        value = math.floor(value / step + 0.5) * step
        paint(value)
        if not loading and ns.db[key] ~= toSaved(value) then
            ns.db[key] = toSaved(value)
            changed()
        end
    end)
    tip(s, label, help)
    onRefresh(page, function()
        loading = true
        s:SetValue(fromSaved(ns.db[key]))
        paint(fromSaved(ns.db[key]))
        loading = false
    end)
end

local function button(page, label, help, func)
    local b = CreateFrame("Button", nil, page.body, "UIPanelButtonTemplate")
    b:SetSize(200, 24)
    b:SetPoint("TOPLEFT", 8, advance(page, 32))
    b:SetText(label)
    b:SetScript("OnClick", func)
    tip(b, label, help)
    return b
end

local function refreshPages()
    for _, list in pairs(refreshers) do
        for _, refresh in ipairs(list) do
            refresh()
        end
    end
end

local function offOr(format)
    return function(v)
        return v == 0 and "off" or format:format(v)
    end
end

local PICKUP_STEPS = { 1000, 2000, 5000, 10000, 20000, 50000, 100000, 200000, 500000 }

local function pricingPage()
    local page = newPage("Milk Money")
    heading(page, "Prices")
    choice(page, "Value items at", "mode", "How each item is valued.", function()
        return { { "best", "Auction or vendor, whichever is higher" }, { "auction", "Auction price, else vendor" }, { "vendor", "Vendor price only" } }
    end)
    choice(page, "Auction prices from", "source", "The one price addon in use. The default is the one that saved auction prices most "
        .. "recently.", function()
        local usual = ns.DefaultSource()
        local list = { { "auto", usual and ("Default (" .. usual.label .. ")") or "Default" } }
        for _, source in ipairs(ns.sources) do
            list[#list + 1] = { source.key, source.label .. (source.available() and "" or " (not found)") }
        end
        return list
    end)
    slider(page, "Reduce auction prices by", "reduction",
        "Taken off every auction price. 5% covers the usual auction house cut. Use more for a cautious estimate.",
        0, 75, 1, function(v) return v .. "%" end)
    slider(page, "Only auction when a stack earns more than a vendor by", "minGain",
        "For the whole stack, after the cut. Anything less counts as To vendor.", nil, nil, nil, ns.GainText, nil, ns.GAIN_STEPS)
    slider(page, "Ignore auction prices older than", "maxAge",
        "Only for addons that record when they last saw an item (Auctionator, Daylight UI).", 0, 21, 1, offOr("%d days"))
    slider(page, "Ignore auction prices above", "maxMultiple",
        "Leaves out joke listings. Items that vendors do not buy are not affected.", 0, 200, 5, offOr("%d times the vendor price"))
    choice(page, "TSM price", "tsmPrice", "Which TradeSkillMaster price to use.", function()
        return { { "DBMarket", "Market value" }, { "DBMinBuyout", "Lowest buyout" }, { "DBRecent", "Recent value" }, { "DBHistorical", "Historical value" } }
    end)
    heading(page, "What counts")
    choice(page, "Items you can't auction", "bound",
        "Soulbound, quest and damaged items.", function()
            return { { "vendor", "Count at vendor price" }, { "ignore", "Leave out" } }
        end)
    slider(page, "Leave out stacks worth less than", "minValue", nil, 0, 100, 1, offOr("%d silver"), 100)
    text(page, "Item quality", "GameFontHighlight", 8, advance(page, 20))
    local y = advance(page, 60)
    for q = 0, 5 do
        local label = _G["ITEM_QUALITY" .. q .. "_DESC"] or tostring(q)
        local c = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
        checkAt(page, (c and c.hex or "") .. label .. (c and "|r" or ""), nil, 8 + (q % 3) * 170, y - math.floor(q / 3) * 26,
            function() return ns.db.qualities[q] end, function(v) ns.db.qualities[q] = v end)
    end
    heading(page, "Alerts")
    check(page, "Celebrate valuable pickups", "toastPickup", "A short pop-up when you loot an item or gold worth at least the amount below.")
    slider(page, "A pickup is valuable from", "pickupMin", nil, nil, nil, nil, ns.GainText, nil, PICKUP_STEPS)
    check(page, "Play a sound with it", "toastSound")
    check(page, "Tell me when no price addon is installed", "addonHint",
        "Once each login. Without Auctionator, TradeSkillMaster, Auctioneer or Daylight UI, items count at vendor prices.")
    check(page, "Remind me to scan when auction prices are missing or old", "scanReminder",
        "Missing prices are noticed with any price addon. How old they are goes by when the price addon in use last scanned; "
            .. "TradeSkillMaster doesn't say. Shift-drag a pop-up to move them.")
    slider(page, "Prices are old after", "scanAge", nil, 1, 7, 1, function(v) return v .. (v == 1 and " day" or " days") end)
    slider(page, "Remind me again after", "remindEvery", nil, 1, 12, 1, function(v) return v .. (v == 1 and " hour" or " hours") end)
    button(page, "Show a test pop-up", nil, function()
        ns.Toast({ kind = "celebrate", title = "Nice find! " .. ns.FormatMoney(ns.db.pickupMin, ns.MoneyStyle(), true), text = "This is how a pickup looks." })
    end)
    heading(page, "History")
    check(page, "Record value and sales over time", "record", "Used for the chart and the best sellers.")
    button(page, "Open the overview", nil, function() ns.OpenWindow("overview") end)
    local clear
    clear = button(page, "Clear all history", "Click twice. Deletes the recorded value and sales of every character.", function()
        if not clear.sure then
            clear.sure = true
            clear:SetText("Really clear? Click again")
            return
        end
        clear.sure = nil
        clear:SetText("Clear all history")
        ns.ClearHistory()
    end)
    button(page, "Reset all settings", nil, function()
        ns.ResetSettings()
        refreshPages()
    end)
    return page
end

local PART_HELP = {
    gold = "The gold this character carries.",
    vendor = "Items in your bags that are best sold to a vendor.",
    pending = "This character's auctions, after the reduction, and auction gold waiting in the mail. "
        .. "Updates at the auction house and the mailbox.",
    mail = "Gold and items in the mailbox when it was last opened, and letters on their way from your other characters. "
        .. "Auction gold is under Auction pending.",
    auction = "Items in your bags that are best sold at auction.",
}

local function displayPage()
    local page = newPage("Display")
    heading(page, "Display")
    for _, part in ipairs(ns.parts) do
        checkAt(page, "Include: " .. part.label, PART_HELP[part.key], 8, advance(page, 26),
            function() return ns.db.parts[part.key] end, function(v) ns.db.parts[part.key] = v end)
    end
    checkAt(page, "Show every character's items to vendor and auction",
        "Gold, auctions, mail and the total are always for the ticked characters of the same server and faction. To "
            .. "vendor and To auction are this character's, so they say what to do here. Tick this to add up everyone's. "
            .. "Each character can have its own choice. Pick who counts on the Characters page of the menu.",
        8, advance(page, 26), function() return ns.char.panelAll end, function(v) ns.char.panelAll = v end)
    check(page, "Check my auctions when the auction house opens", "askAuctions",
        "Asks the game for your auction list. Without it, the list updates when you look at your auctions.")
    check(page, "Show today's gain or loss on the panel", "panelToday")
    check(page, "Show your gain or loss this session", "panelSession",
        "How your net worth has changed since logging in: gold and everything unsold. A /reload carries on. What moves between your characters does not count.")
    check(page, "Show your gain or loss in a dungeon", "panelDungeon",
        "How your net worth has changed since going in. It shows in a dungeon and for 5 minutes after leaving.")
    check(page, "Hold back items your RestedXP guide needs", "guideHold",
        "Items the loaded guide's steps still name are not counted, sorted or sold. Without RestedXP this does nothing.")
    check(page, "Show the value of your last loot on the panel", "panelLastLoot",
        "A kill, chest, node, catch or quest: its coin and what its items would sell for. Hover the panel to see what it was.")
    check(page, "Show the panel", "shown")
    check(page, "Show shortcuts to the menu's pages on the panel", "panelButton")
    check(page, "Show the minimap button", "minimapButton")
    check(page, "Show what's new after an update", "whatsNew", "A short card, once for each version with new features.")
    check(page, "Lock the panel", "locked", "Stops it from being dragged.")
    check(page, "Hide in combat", "hideInCombat")
    choice(page, "Layout", "layout", "One line sits well along the top or bottom of the screen.", function()
        return { { "vertical", "List" }, { "horizontal", "One line" } }
    end)
    choice(page, "Money", "moneyStyle", nil, function()
        return { { "icons", "Coin icons" }, { "letters", "Letters (1g 20s)" } }
    end)
    choice(page, "Size", "size", "Compact is smaller and leaves out copper above one silver.", function()
        return { { "normal", "Normal" }, { "compact", "Compact" } }
    end)
    button(page, "Move back to the middle", nil, function()
        ns.db.point = ns.Copy(ns.defaults.point)
        changed()
    end)
    return page
end

local OPENS = {
    { "vendor", "At a vendor" }, { "auction", "At the auction house" }, { "trade", "When trading with a player" },
    { "mail", "At a mailbox" }, { "bags", "When any bag is opened",
        "Not in combat. At a place switched off above, open bags don't bring the window up either." },
}

local function sortingPage()
    local page = newPage("Sorting window")
    heading(page, "Sorting window")
    note(page, "Your bag items in three sections: Keep, To vendor and To auction. Drag them to sort. /milk sort opens it any time.")
    text(page, "Open it by itself:", "GameFontHighlight", 8, advance(page, 22))
    for _, place in ipairs(OPENS) do
        checkAt(page, place[2], place[3], 8, advance(page, 26),
            function() return ns.db.autoSort[place[1]] end, function(v) ns.db.autoSort[place[1]] = v end)
    end
    button(page, "Open the sorting window", nil, function() ns.OpenSorter() end)
    return page
end

local categories = {}  -- "sorting" -> its settings category

function ns.CreateOptions()
    if not (Settings and Settings.RegisterCanvasLayoutCategory) then
        return
    end
    mainCategory = Settings.RegisterCanvasLayoutCategory(pricingPage(), "Milk Money")
    Settings.RegisterAddOnCategory(mainCategory)
    for _, entry in ipairs({ { "display", displayPage }, { "sorting", sortingPage } }) do
        local page = entry[2]()
        categories[entry[1]] = Settings.RegisterCanvasLayoutSubcategory(mainCategory, page, page.name)
    end
end

-- which: "sorting" for that page, else the first.
function ns.OpenOptions(which)
    if not mainCategory then
        ns.Print("The settings window is not available on this client. Type /milkmoney for commands.")
    elseif InCombatLockdown() then
        ns.Print("Settings can't be opened in combat.")
    else
        local sub = which and categories[which]
        Settings.OpenToCategory((sub and sub.GetID and sub or mainCategory):GetID())
    end
end

function MilkMoney_OnCompartmentClick(_, button)
    if button == "RightButton" then
        ns.OpenOptions()
    else
        ns.ToggleWindow()
    end
end

ns.RefreshOptions = refreshPages
