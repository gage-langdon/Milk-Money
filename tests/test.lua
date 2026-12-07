-- Loads the addon against a small imitation of the game and checks it. Run from the addon folder.

local FILES = { "Log", "Core", "Categories", "Prices", "Value", "Scan", "Pending", "Guide", "Identity", "History", "Characters", "Mail", "Sales", "Ledger", "Farm", "LootLog", "Toast", "Alerts", "Display", "Window", "Tables", "Sorter", "OverviewPage", "SpendingPage", "FarmPage", "ItemsPage", "LootPage", "StatsPage", "LogsPage", "News", "Buttons", "Options", "Slash", "Public" }

-- The imitation ---------------------------------------------------------------------------------

local link
local frames, printed, timers, bags, items, requested, durability, owned, inbox, queries, clock, purse, outbox, played, xp, level, xpMax, postage, tickers, cursorX, repairCost, realm, guid, faction, rules

time = function(t) if t then return os.time(t) end return clock or 1000000 end
date = os.date

-- A frame that remembers what matters and accepts any other call. Unknown methods must start with a
-- capital letter, like the game's, so that a misspelled field is not silently accepted.
local frameMethods = {}
function frameMethods:SetScript(name, func) self.scripts[name] = func end
function frameMethods:SetText(text) self.text = text end
function frameMethods:GetText() return self.text end
function frameMethods:HasFocus() return false end
function frameMethods:GetBottom() return 0 end
function frameMethods:GetParent() return self.parent end
function frameMethods:IsMouseOver() return self.mouseOver end
function frameMethods:SetAlpha(a) self.alpha = a end
function frameMethods:GetStringWidth() return #(self.text or "") * 6 end
function frameMethods:SetShown(shown) self.shown = shown end
function frameMethods:Show() self.shown = true end
function frameMethods:Hide() self.shown = false end
function frameMethods:SetChecked(v) self.checked = v end
function frameMethods:GetChecked() return self.checked end
function frameMethods:SetSize(w, h) self.width, self.height = w, h end
function frameMethods:SetHeight(h) self.height = h end
function frameMethods:SetPoint(...) self.point = { ... } end
function frameMethods:GetPoint() return unpack(self.point) end
function frameMethods:SetValue(v)
    self.value = v
    if self.scripts.OnValueChanged then self.scripts.OnValueChanged(self, v) end
end
function frameMethods:CreateFontString() return CreateFrame("FontString", nil, self) end
function frameMethods:CreateLine() return CreateFrame("Line", nil, self) end
function frameMethods:SetStartPoint(_, _, x, y) self.x1, self.y1 = x, y end
function frameMethods:SetEndPoint(_, _, x, y) self.x2, self.y2 = x, y end
function frameMethods:SetColorTexture(r, g, b) self.color = r end
function frameMethods:SetThickness(n) self.thickness = n end
function frameMethods:IsShown() return self.shown end
function frameMethods:GetEffectiveScale() return 1 end
function frameMethods:GetWidth() return self.width or 140 end
function frameMethods:GetCenter() return 100, 100 end
function frameMethods:GetLeft() return 0 end
function frameMethods:CreateTexture() return CreateFrame("Texture", nil, self) end
function frameMethods:AddLine(text) self.lines[#self.lines + 1] = text end
function frameMethods:AddDoubleLine(a, b) self.lines[#self.lines + 1] = a .. " = " .. b end
function frameMethods:ClearLines() self.lines = {} end
function frameMethods:IsOwned(f) return self.owner == f end
function frameMethods:SetOwner(f) self.owner, self.lines = f, {} end
function frameMethods:RegisterEvent(event)
    if event == "GET_ITEM_INFO_RECEIVED" then error("unknown event") end
    self.events[event] = true
end
function frameMethods:UnregisterEvent(event) self.events[event] = nil end

local function strip(s)
    s = s:gsub("|TInterface\\MoneyFrame\\UI%-GoldIcon:0|t", "g"):gsub("|TInterface\\MoneyFrame\\UI%-SilverIcon:0|t", "s")
        :gsub("|TInterface\\MoneyFrame\\UI%-CopperIcon:0|t", "c")
    return (s:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
end

local function world()
    frames, printed, timers, bags, items, requested, durability = {}, {}, {}, {}, {}, {}, {}
    for _, g in ipairs({ "Auctionator", "TSM_API", "AucAdvanced", "DaylightUI", "LibStub", "MilkMoney", "MilkMoneyDB", "MilkMoneyCharDB", "MilkMoneyHistory", "MilkMoneyWindow", "MilkMoneyMinimapButton", "MilkMoneyToast", "C_AuctionHouse", "MilkMoneyFrame", "MilkMoneySellButton", "MilkMoneySorter", "GetTime", "InRepairMode", "UnitClass", "IsFishingLoot", "C_Spell", "C_PlayerInteractionManager", "ClickSendMailItemButton", "ClickTradeButton", "GetTradePlayerItemInfo", "IsAnyBagOpen", "ContainerFrameCombinedBags", "ContainerFrame1", "MerchantFrame", "MilkMoneyNews", "RXPCData", "GetQuestReward", "GetNumQuestRewards", "GetQuestItemLink", "GetQuestItemInfo", "C_QuestLog" }) do
        _G[g] = nil
    end
    function CreateFrame(kind, name, parent, template)
        local f = setmetatable({ kind = kind, template = template, parent = parent, scripts = {}, events = {}, lines = {} }, {
            __index = function(_, key)
                if frameMethods[key] then return frameMethods[key] end
                if type(key) == "string" and key:match("^[A-Z]") then return function() end end
            end,
        })
        frames[#frames + 1] = f
        if name then _G[name] = f end
        return f
    end
    UIParent = CreateFrame("Frame")
    GameTooltip = CreateFrame("GameTooltip")
    Minimap = CreateFrame("Frame")
    DEFAULT_CHAT_FRAME = { AddMessage = function(_, text) printed[#printed + 1] = text end }
    STANDARD_TEXT_FONT, SlashCmdList, NUM_BAG_SLOTS, NUM_TOTAL_EQUIPPED_BAG_SLOTS = "font", {}, 4, nil
    C_Timer = { After = function(_, f) timers[#timers + 1] = f end, NewTicker = function(_, f) tickers[#tickers + 1] = f end }
    C_Container = {
        GetContainerNumSlots = function(bag) return bags[bag] and 8 or 0 end,
        GetContainerItemInfo = function(bag, slot) return bags[bag] and bags[bag][slot] end,
        GetContainerItemDurability = function(bag, slot)
            local d = durability[bag * 100 + slot]
            if d then return d[1], d[2] end
        end,
    }
    C_Item = {
        GetItemInfo = function(link)
            local i = items[tonumber(link:match("item:(%d+)"))]
            if i then
                return i.name, link, i.quality, 1, 1, "", "", 20, "", 0, i.sell, i.class, i.sub, i.bind or 0
            end
        end,
        RequestLoadItemDataByID = function(id) requested[#requested + 1] = id end,
        GetItemNameByID = function(id) return items[id] and items[id].name end,
    }
    local opened = {}
    Settings = {
        pages = {},
        RegisterCanvasLayoutCategory = function(page, name)
            Settings.pages[name] = page
            return { GetID = function() return 7 end }
        end,
        RegisterCanvasLayoutSubcategory = function(_, page, name)
            Settings.pages[name] = page
            return { GetID = function() return name == "Sorting window" and 8 or 9 end }
        end,
        RegisterAddOnCategory = function() end,
        OpenToCategory = function(id) opened[#opened + 1] = id end,
        opened = opened,
    }
    InCombatLockdown = function() return false end
    purse = 12345
    GetMoney = function() return purse end
    UnitName = function() return "Tester" end
    GetRealmName = function() return realm end
    UnitGUID = function() return guid end
    UnitFactionGroup = function() return faction end
    GetCurrentRegion = function() return 1 end
    RegionalUniqueNamesEnabled = function() return true end
    Enum = { GameRule = { PvPRuleset = 1, RPRuleset = 2, HardcoreRuleset = 3 } }
    rules = {}
    C_GameRules = { IsGameRuleActive = function(rule) return rules[rule] == true end }
    realm, guid, faction, issecretvalue = "Realm", "Player-1-ME", "Horde", nil
    GetCursorPosition = function() return cursorX, 0 end
    GetRepairAllCost = function() return repairCost end
    cursorX, repairCost, clock, UISpecialFrames = 0, 0, nil, {}
    GetCursorInfo = function() end
    owned, inbox, queries = {}, {}, 0
    C_AuctionHouse = {
        GetNumOwnedAuctions = function() return #owned end,
        GetOwnedAuctionInfo = function(i) return owned[i] end,
        IsThrottledMessageSystemReady = function() return true end,
        QueryOwnedAuctions = function() queries = queries + 1 end,
        PostItem = function() end, PostCommodity = function() end, CancelAuction = function() end,
    }
    GetInboxNumItems = function() return #inbox end
    GetInboxInvoiceInfo = function(i)
        local m = inbox[i]
        return m.kind, m.name, "Buyer", m.bid, m.bid, m.deposit, m.cut, 0, 0, 0, m.count
    end
    GetInboxHeaderInfo = function(i)
        local m = inbox[i]
        return "icon", "paper", m.from or "House", m.subject or "Sold", m.money, m.cod or 0, m.days
    end
    GetInboxItemLink = function(i, slot) local a = inbox[i].items and inbox[i].items[slot] return a and link(a[1]) end
    GetInboxItem = function(i, slot) local a = inbox[i].items and inbox[i].items[slot] if a then return "n", a[1], 1, a[2] end end
    outbox = { money = 0, cod = 0, items = {} }
    GetSendMailItemLink = function(slot) local a = outbox.items[slot] return a and link(a[1]) end
    GetSendMailItem = function(slot) local a = outbox.items[slot] if a then return "n", a[1], 1, a[2] end end
    GetSendMailMoney = function() return outbox.money end
    GetSendMailCOD = function() return outbox.cod end
    SendMail = function() end
    TakeInboxMoney, AutoLootMailItem = function() end, function() end
    hooksecurefunc = function(owner, name, hook)
        if type(owner) == "string" then
            owner, name, hook = _G, owner, name
        end
        local old = owner[name]
        rawset(owner, name, function(...) old(...) hook(...) end)
    end
    xp, level, xpMax, postage, tickers = 0, 20, 23200, 30, {}
    UnitXP = function() return xp end
    UnitLevel = function() return level end
    UnitXPMax = function() return xpMax end
    GetSendMailPrice = function() return postage end
    TakeTaxiNode = function() end
    RepairAllItems = function() end
    BuyTrainerService = function() end
    UnitFullName = function() return UnitName(), "Last" end
    played = {}
    PlaySound = function(id) played[#played + 1] = id end
    GetItemIcon = function(id) return "icon" .. id end
    IsShiftKeyDown = function() return false end
    ClearCursor = function() end
end

function link(id)
    return "|cffffffff|Hitem:" .. id .. "::::|h[" .. (items[id] and items[id].name or "?") .. "]|h|r"
end

local function define(id, name, class, sub, sell, quality, bind)
    items[id] = { name = name, class = class, sub = sub, sell = sell, quality = quality or 1, bind = bind }
end

local function put(bag, slot, id, count, extra)
    bags[bag] = bags[bag] or {}
    local info = { itemID = id, hyperlink = link(id), stackCount = count or 1, quality = items[id] and items[id].quality }
    for k, v in pairs(extra or {}) do info[k] = v end
    bags[bag][slot] = info
end

local function auctionator(prices, ages)
    Auctionator = { API = { v1 = {
        GetAuctionPriceByItemLink = function(caller, l)
            assert(type(caller) == "string")
            local p = prices[tonumber(l:match("item:(%d+)"))]
            if p == "error" then error("broken") end
            return p
        end,
        GetAuctionAgeByItemLink = function(_, l) return ages and ages[tonumber(l:match("item:(%d+)"))] end,
    } } }
end

local function load(saved, char, history)
    local ns = {}
    for _, name in ipairs(FILES) do
        -- A name assigned by accident would leak into every other addon.
        local chunk = assert(loadfile(name .. ".lua"))
        setfenv(chunk, setmetatable({}, { __index = _G, __newindex = function(_, k, v)
            if not (k == "MilkMoneyDB" or k == "MilkMoney" or k == "MilkMoneyCharDB" or k == "MilkMoneyHistory" or k == "SLASH_MILKMONEY1" or k == "SLASH_MILKMONEY2" or k == "MilkMoney_OnCompartmentClick") then
                error("global " .. tostring(k), 2)
            end
            _G[k] = v
        end }))
        chunk("MilkMoney", ns)
    end
    MilkMoneyDB, MilkMoneyCharDB, MilkMoneyHistory = saved, char, history
    local fire = ns.eventFrame.scripts.OnEvent
    function ns.fire(event, ...)
        if ns.eventFrame.events[event] then fire(ns.eventFrame, event, ...) end
        for _, f in ipairs({ ns.pendingFrame, ns.salesFrame, ns.mailFrame, ns.ledgerFrame, ns.farmFrame, ns.sorterFrame, ns.logFrame }) do
            if f.events[event] then f.scripts.OnEvent(f, event, ...) end
        end
    end
    ns.fire("ADDON_LOADED", "SomethingElse")
    assert(ns.db == nil)
    ns.fire("ADDON_LOADED", "MilkMoney")
    ns.fire("PLAYER_LOGIN")
    timers = {}
    return ns
end

local function runTimers()
    local list = timers
    timers = {}
    for _, f in ipairs(list) do f() end
end

-- What the panel shows, as "Label=1s 2c" lines.
local function shown(ns)
    local out = {}
    for _, l in ipairs(ns.Lines(ns.db, ns.result)) do
        if l.budget then break end                          -- budget lines have tests of their own
        -- the panel says how many characters a total adds up in its heading: shown here as "Total (2)"
        local label = l.label .. (l.count and l.count > 1 and (" (" .. l.count .. ")") or "")
        out[#out + 1] = (l.sign and l.sign ~= " " and l.sign .. " " or "") .. label .. "=" .. ns.FormatMoney(l.value, "plain")
    end
    return table.concat(out, ", ")
end

-- What the counted stacks in the bags are worth by item type, in the order of the types, then their total.
local function types(ns)
    local out, sums = {}, {}
    for _, row in ipairs(ns.result.items) do
        sums[row.category] = (sums[row.category] or 0) + row.value
    end
    for _, cat in ipairs(ns.categories) do
        local value = sums[cat.key]
        if value and value > 0 then
            out[#out + 1] = cat.label .. "=" .. ns.FormatMoney(value, "plain")
        end
    end
    out[#out + 1] = "Total=" .. ns.FormatMoney(ns.result.total, "plain")
    return table.concat(out, ", ")
end

-- The tests --------------------------------------------------------------------------------------

local tests, names = {}, {}
local function test(name, func) tests[name] = func names[#names + 1] = name end
local function eq(got, want)
    if got ~= want then error(("got %s, wanted %s"):format(tostring(got), tostring(want)), 2) end
end

test("money", function()
    world()
    local ns = load()
    eq(ns.FormatMoney(0, "plain"), "0c")
    eq(ns.FormatMoney(10203, "plain"), "1g 2s 3c")
    eq(ns.FormatMoney(10000, "plain"), "1g")
    eq(ns.FormatMoney(10203, "plain", true), "1g 2s")
    eq(ns.FormatMoney(99, "plain", true), "99c")
    eq(strip(ns.FormatMoney(250, "letters")), "2s 50c")
    eq(ns.FormatMoney(-5, "plain"), "0c")
end)

test("higher of auction after the reduction and vendor", function()
    world()
    local ns = load()
    local s = ns.db
    local function v(item) local a, b = ns.StackValue(item, s) return a, b end
    local value, where = v({ count = 10, vendor = 50, auction = 100 })
    eq(value, 950) eq(where, "auction")
    value, where = v({ count = 1, vendor = 400, auction = 405 })   -- 384 after 5%: the vendor pays more
    eq(value, 400) eq(where, "vendor")
    value, where = v({ count = 2, vendor = 95, auction = 100 })    -- a tie goes to the vendor
    eq(value, 190) eq(where, "vendor")
    s.reduction = 0
    eq((v({ count = 1, vendor = 400, auction = 405 })), 405)
    s.reduction = 5
    s.mode = "auction"
    eq((v({ count = 1, vendor = 400, auction = 405 })), 384)
    eq((v({ count = 3, vendor = 7 })), 21)
    s.mode = "vendor"
    eq((v({ count = 1, vendor = 400, auction = 9999 })), 400)
end)

test("no copper is lost to rounding", function()
    world()
    local ns = load()
    for _, case in ipairs({ { 100, 5, 95 }, { 110, 10, 99 }, { 1000, 29, 710 }, { 700, 57, 301 } }) do
        ns.db.reduction = case[2]
        eq((ns.StackValue({ count = 1, vendor = 0, auction = case[1] }, ns.db)), case[3])
    end
end)

test("bound items, joke prices and small stacks", function()
    world()
    local ns = load()
    local s = ns.db
    local item = { count = 1, vendor = 100, auction = 900, noAuction = true }
    eq((ns.StackValue(item, s)), 100)
    s.bound = "ignore"
    eq((ns.StackValue(item, s)), 0)
    item.noAuction = false
    eq((ns.StackValue(item, s)), 855)
    s.maxMultiple = 5
    eq((ns.StackValue(item, s)), 100)
    eq((ns.StackValue({ count = 1, vendor = 0, auction = 900 }, s)), 855)
    s.minValue = 900
    eq((ns.StackValue({ count = 1, vendor = 0, auction = 900 }, s)), 0)
    local value, where = ns.StackValue({ count = 1, vendor = 0 }, s)
    eq(value, 0) eq(where, nil)
end)

test("categories", function()
    world()
    local ns = load()
    eq(ns.CategoryOf(7, 6, 1), "leather")
    eq(ns.CategoryOf(7, 9, 1), "herb")
    eq(ns.CategoryOf(7, 8, 1), "meat")
    eq(ns.CategoryOf(7, 99, 1), "trade")
    eq(ns.CategoryOf(0, 7, 1), "bandage")
    eq(ns.CategoryOf(4, 2, 0), "junk")
    eq(ns.CategoryOf(12, 0, 0), "quest")
    eq(ns.CategoryOf(77, 0, 1), "misc")
    eq(ns.CategoryOf(nil, nil, 1), "misc")
    for class = 0, 20 do
        for sub = 0, 20 do assert(ns.categoryByKey[ns.CategoryOf(class, sub, 1)]) end
    end
end)

local function haul()
    define(2318, "Light Leather", 7, 6, 15)
    define(2447, "Peacebloom", 7, 9, 10)
    define(6450, "Silk Bandage", 0, 7, 200)
    define(50, "Cracked Bill", 15, 0, 28, 0)
    define(60, "Quest Thing", 12, 0, 0)
    put(0, 1, 2318, 20) put(0, 2, 2318, 10) put(0, 3, 2447, 5)
    put(1, 1, 6450, 4) put(1, 2, 50, 2) put(1, 3, 60, 1)
    auctionator({ [2318] = 40, [2447] = 60, [6450] = 205, [60] = 5000 })
end

test("adds up the bags", function()
    world() haul()
    local ns = load()
    -- leather 30 x 40 less 5% = 760 + 380; herbs 285; bandages 800 at a vendor; junk 56
    eq(types(ns), "Leather=11s 40c, Herbs=2s 85c, Bandages=8s, Junk (grey items)=56c, Total=22s 81c")
    eq(ns.result.auction, 1425)
    eq(ns.result.vendor, 856)
    eq(ns.result.items[1].name, "Light Leather")
    eq(ns.result.items[1].count, 30)
end)

test("qualities and items can be left out, and quest items never count", function()
    world() haul()
    local ns = load()
    ns.db.qualities[0] = false
    ns.Refresh()
    eq(types(ns), "Leather=11s 40c, Herbs=2s 85c, Bandages=8s, Total=22s 25c")
    SlashCmdList.MILKMONEY("ignore " .. link(2447))
    eq(types(ns), "Leather=11s 40c, Bandages=8s, Total=19s 40c")
    eq(ns.db.ignored[2447], "Peacebloom")
    -- a kept stack is still listed, with what it would be worth
    eq(#ns.result.kept, 1) eq(ns.result.kept[1].name, "Peacebloom") eq(ns.result.kept[1].value, 285)
    eq(ns.result.kept[1].where, "kept")
    SlashCmdList.MILKMONEY("unignore " .. link(2447))
    eq(ns.db.ignored[2447], nil)
end)

test("what can't be auctioned is worth its vendor price", function()
    world() haul()
    bags = {}
    put(0, 1, 2318, 1, { isBound = true })
    define(70, "Bound Sword", 2, 7, 500, 2, 1) put(0, 2, 70, 1)
    define(71, "Torn Shirt", 4, 1, 30) put(0, 3, 71, 1)
    durability[3] = { 5, 20 }
    define(72, "No Value", 15, 0, 900) put(0, 4, 72, 1, { hasNoValue = true })
    auctionator({ [2318] = 4000, [70] = 90000, [71] = 7000 })
    local ns = load()
    eq(ns.result.total, 15 + 500 + 30)
    durability[3] = { 20, 20 }
    ns.Refresh()
    eq(ns.result.total, 15 + 500 + 6650)
end)

test("nothing in the bags", function()
    world()
    local ns = load()
    eq(types(ns), "Total=0c")
    eq(shown(ns), "Gold=1g 23s 45c, + To vendor=0c, + To auction=0c, + Auction pending=0c, + In mail=0c, = Total=1g 23s 45c")
end)

test("items that are still loading", function()
    world()
    put(0, 1, 9001, 3)
    auctionator({ [9001] = 100 })
    local ns = load()
    eq(ns.result.pending, 1)
    eq(requested[1], 9001)
    items[9001] = { name = "Late Herb", class = 7, sub = 9, sell = 1, quality = 1 }
    ns.fire("ITEM_DATA_LOAD_RESULT", 555, true)    -- not ours
    eq(#timers, 0)
    ns.fire("ITEM_DATA_LOAD_RESULT", 9001, true)
    runTimers()
    eq(ns.result.pending, 0)
    eq(ns.result.total, 285)
end)

test("an item that never loads stops being asked for", function()
    world()
    put(0, 1, 9001, 1)
    local ns = load()
    for _ = 1, 10 do ns.Refresh() end
    eq(#requested, 3)
    eq(ns.result.pending, 0)
end)

test("an item still loading when login settles doesn't hold Today back until the next loot", function()
    world() haul()
    put(0, 6, 9001, 1)                                      -- never described
    clock = 1000000
    local ns = load()
    ns.StartHistory()                                       -- the login's own timer, which load() throws away
    clock = clock + 16
    -- no bag, money or item events at all: only the timers the addon set itself
    runTimers()
    eq(ns.session.base, nil)                                -- still loading at the first look
    for _ = 1, 4 do
        if ns.session.base then break end
        clock = clock + 3
        runTimers()
    end
    assert(ns.session.base, "never settled")
    assert(ns.CharData().dayBase)
    eq(#ns.CharData().samples, 1)
    for _ = 1, 3 do runTimers() end
    eq(#timers, 0)                                          -- and it stops looking
    clock = nil
end)

test("mail: a price lookup that answers 'item loaded' at once doesn't read the mailbox inside itself", function()
    world() haul()
    local ns = load()
    -- as seen in game: Auctionator asks for the item's data, and the game reports it loaded before the call returns
    local depth, deepest, lookups = 0, 0, 0
    auctionator({ [2318] = 40 })
    local price = Auctionator.API.v1.GetAuctionPriceByItemLink
    Auctionator.API.v1.GetAuctionPriceByItemLink = function(caller, l)
        lookups, depth = lookups + 1, depth + 1
        deepest = math.max(deepest, depth)
        if depth < 40 then ns.fire("ITEM_DATA_LOAD_RESULT", 2318, true) end   -- (the game has no such limit)
        depth = depth - 1
        return price(caller, l)
    end
    -- a letter with an item that is known, and one still loading
    inbox = { { from = "Friend", subject = "Goods", money = 0, days = 30, items = { { 2318, 5 }, { 9001, 1 } } } }
    ns.fire("MAIL_SHOW")
    timers = {}
    ns.fire("MAIL_INBOX_UPDATE")
    eq(deepest, 1)
    eq(ns.boxUnknown, true)
    -- the mailbox updates again while that item is still loading: this is where it ran away in game
    ns.fire("MAIL_INBOX_UPDATE")
    eq(deepest, 1)
    -- the missing item arrives later: the mailbox is read again, once, a moment afterwards
    items[9001] = { name = "Late Herb", class = 7, sub = 9, sell = 1, quality = 1 }
    ns.fire("ITEM_DATA_LOAD_RESULT", 9001, true)
    ns.fire("ITEM_DATA_LOAD_RESULT", 9001, true)
    eq(ns.boxUnknown, true)                                 -- not from inside the event
    local before = lookups
    for _ = 1, 6 do runTimers() end
    eq(deepest, 1)
    eq(ns.boxUnknown, false)
    assert(lookups > before and lookups < before + 40, lookups - before)
    for _ = 1, 3 do runTimers() end
    eq(#timers, 0)                                          -- and it settles: no reading over and over
    -- closed again before the moment is up: nothing is read
    ns.boxUnknown = true
    ns.fire("ITEM_DATA_LOAD_RESULT", 9001, true)
    ns.fire("MAIL_CLOSED")
    before = lookups
    runTimers()
    eq(lookups, before)
end)

test("caged pets are skipped", function()
    world()
    bags[0] = { { itemID = 82800, hyperlink = "|cff0070dd|Hbattlepet:1:25:3|h[Pet]|h|r", stackCount = 1, quality = 3 } }
    local ns = load()
    eq(ns.result.pending, 0) eq(ns.result.total, 0)
end)

test("bag events are combined", function()
    world() haul()
    local ns = load()
    for _ = 1, 20 do ns.fire("BAG_UPDATE_DELAYED") end
    eq(#timers, 1)
    runTimers()
    ns.fire("BAG_UPDATE_DELAYED")
    eq(#timers, 1)
end)

test("price sources: one addon at a time", function()
    world() haul()
    auctionator({ [2318] = "error" })
    TSM_API = { ToItemString = function() return "i:1" end, GetCustomPriceValue = function(source, item)
        eq(item, "i:1")
        return source == "DBMarket" and 70 or 10
    end }
    AucAdvanced = { API = { GetMarketValue = function() return 90 end } }
    local ns = load()
    eq(ns.SourceInUse().key, "auctioneer")                  -- the default without Daylight UI, none telling of a scan
    ns.db.source = "auctionator"
    eq(ns.AuctionPrice(link(2318), 2318), nil)              -- it fails: no other addon is asked instead
    ns.db.source = "tsm"
    eq(ns.AuctionPrice(link(2318), 2318), 70)
    ns.db.tsmPrice = "DBMinBuyout"
    eq(ns.AuctionPrice(link(2318), 2318), 10)
    ns.db.source = "auctioneer"
    eq(ns.AuctionPrice(link(2318), 2318), 90)
    AucAdvanced.API.GetMarketValue = function() return 0 / 0 end
    eq(ns.AuctionPrice(link(2318), 2318), nil)
    eq(#ns.AvailableSources(), 3)
    -- the chosen one is gone: the default again
    TSM_API = nil
    ns.db.source = "tsm"
    eq(ns.SourceInUse().key, "auctioneer")
    AucAdvanced = nil
    eq(ns.SourceInUse().key, "auctionator")
    Auctionator = nil
    eq(ns.SourceInUse(), nil)
    eq(ns.AuctionPrice(link(2318), 2318), nil)
end)

-- Daylight UI's published prices: per item id, with the server time each was seen
local function daylight(prices, seen)
    local listeners = {}
    Auctionator = nil                                       -- haul() puts it in
    DaylightUI = {
        On = function(name, fn) listeners[#listeners + 1] = { name, fn } end,
        AuctionPrices = { Item = function(id)
            if prices[id] == "error" then error("broken") end
            return prices[id], seen and seen[id]
        end },
    }
    return listeners
end

test("prices from Daylight UI", function()
    world() haul()
    clock = 1000000
    daylight({ [2318] = 55, [2447] = "error", [6450] = 0 / 0 }, { [2318] = clock - 3 * 86400 - 5 })
    local ns = load()
    local price, source, age = ns.AuctionPrice(link(2318), 2318)
    eq(price, 55) eq(source.key, "daylight") eq(age, 3)
    eq(ns.AuctionPrice(link(2318)), 55)                     -- the id read from the link
    eq(ns.AuctionPrice(link(2447), 2447), nil)              -- an error there: unknown
    eq(ns.AuctionPrice(link(6450), 6450), nil)              -- not a number
    eq(ns.AuctionPrice(link(9999), 9999), nil)              -- never seen
    -- the last price seen, where Daylight UI can say it, rather than its usual one
    DaylightUI.AuctionPrices.Shown = function(id)
        if id == 2318 then return 80, clock - 20 * 86400, true end
        if id == 2447 then error("broken") end
        return nil, nil, true
    end
    price, source, age = ns.AuctionPrice(link(2318), 2318)
    eq(price, 80) eq(age, 20)                               -- three weeks old, and it counts
    eq(ns.AuctionPrice(link(2447), 2447), nil)              -- both fail: unknown
    DaylightUI.AuctionPrices.Item = function() return 33, clock end
    eq(ns.AuctionPrice(link(6450), 6450), 33)               -- it has no sighting to show: the other answer
    eq(ns.AuctionPrice(link(2318), 2318), 80)
    eq(#ns.AvailableSources(), 1)
    DaylightUI.AuctionPrices = nil                          -- its Auction House module is off
    eq(#ns.AvailableSources(), 0)
    eq(ns.AuctionPrice(link(2318), 2318), nil)
    clock = nil
end)

test("an item with a random ending is priced as that ending, never as the cheapest of them all", function()
    world() haul()
    clock = 1000000
    define(15260, "Stone Hammer", 2, 5, 11556, 2)
    local tiger = "|cff1eff00|Hitem:15260::::::::33:::::1:12727:|h[Stone Hammer of the Tiger]|h|r"
    local asked, paired = {}, true
    daylight({})
    DaylightUI.AuctionPrices.Item = function(what)
        asked[#asked + 1] = what
        if what == tiger and paired then
            return 39900, clock - 3600
        end
        return 11540, clock - 3600      -- by id, or an ending it can't place: the cheapest of every ending
    end
    local ns = load()
    asked = {}
    local price, source = ns.AuctionPrice(tiger, 15260)
    eq(price, 39900) eq(source.key, "daylight")
    eq(asked[1], tiger)
    paired = false                                          -- it can't tell which ending: no price of ours
    eq(ns.AuctionPrice(tiger, 15260), nil)
    -- another addon's price for that ending counts only once that addon is the one in use
    auctionator({ [15260] = 21547 }, { [15260] = 2 })
    eq(ns.AuctionPrice(tiger, 15260), nil)
    ns.db.source = "auctionator"
    price, source = ns.AuctionPrice(tiger, 15260)
    eq(price, 21547) eq(source.key, "auctionator")
    ns.db.source = "auto"
    -- the plain hammer is asked for by id, as before
    Auctionator = nil
    asked = {}
    eq(ns.AuctionPrice("|cff1eff00|Hitem:15260::::::::33:::::::|h[Stone Hammer]|h|r", 15260), 11540)
    eq(#asked, 1) eq(asked[1], 15260)
    clock = nil
end)

test("Daylight UI is the default when it is on, however old its price; the setting says otherwise", function()
    world() haul()
    clock = 1000000
    daylight({ [2318] = 55 }, { [2318] = clock - 5 * 86400 })
    auctionator({ [2318] = 40, [2447] = 60 }, { [2318] = 0, [2447] = 0 })
    local ns = load()
    eq(ns.db.source, "auto")
    local price, source = ns.AuctionPrice(link(2318), 2318)
    eq(price, 55) eq(source.key, "daylight")                -- Auctionator's is newer: it is not the one in use
    eq(ns.AuctionPrice(link(2447), 2447), nil)              -- nor does it fill in what Daylight UI hasn't seen
    ns.db.source = "auctionator"
    eq(ns.AuctionPrice(link(2318), 2318), 40)
    eq(ns.AgeSource().key, "auctionator")
    ns.db.source = "auto"
    eq(ns.AgeSource().key, "daylight")
    DaylightUI.AuctionPrices = nil                          -- its Auction House module is off
    eq(ns.SourceInUse().key, "auctionator")
    eq(ns.AuctionPrice(link(2318), 2318), 40)
    ns.db.source = "auctioneer"                             -- chosen, not installed: the default
    eq(ns.SourceInUse().key, "auctionator")
    AucAdvanced = { API = { GetMarketValue = function() return 90 end } }
    eq(ns.AuctionPrice(link(2318), 2318), 90)
    eq(ns.AgeSource(), nil)                                 -- Auctioneer keeps no ages
    clock = nil
end)

test("by default the addon that saved prices most recently is the one in use", function()
    world() haul()
    clock = 1000000
    daylight({ [2318] = 55 }, { [2318] = clock - 3600 })
    auctionator({ [2318] = 40 }, { [2318] = 0 })
    local ns = load()
    local scanned                                           -- when Daylight UI says it last scanned
    DaylightUI.AuctionPrices.ScannedAt = function() return scanned end
    GetServerTime = function() return clock + 500 end       -- the server's clock is not the computer's
    local function using()
        local price, source = ns.AuctionPrice(link(2318), 2318)
        eq(source, ns.SourceInUse())
        return source.key .. " " .. price
    end
    ns.history.auctionatorAt, ns.history.priceTimes, Auctionator.SavedState = nil, {}, nil
    eq(using(), "daylight 55")                              -- neither can say: the order decides
    ns.history.auctionatorAt = clock - 600
    eq(using(), "auctionator 40")                           -- only one can say
    scanned = clock + 500 - 700
    eq(using(), "auctionator 40")                           -- the later of the two
    scanned = clock + 500 - 500
    eq(using(), "daylight 55")
    scanned = clock + 500 - 600
    eq(using(), "daylight 55")                              -- the same moment: the order decides
    ns.history.auctionatorAt = clock - 10
    eq(using(), "auctionator 40")
    ns.db.source = "daylight"                               -- a choice is kept, whoever scans
    eq(using(), "daylight 55")
    ns.db.source = "auto"
    -- Auctionator's own record of when a scan began counts only until a saved price has been noted
    Auctionator.SavedState = { TimeOfLastBrowseScan = clock - 4 * 86400 }
    scanned = clock + 500 - 86400
    eq(using(), "auctionator 40")
    ns.history.auctionatorAt = nil
    eq(using(), "daylight 55")
    -- moments noted before the latest was kept apart are gone through once
    ns.history.priceTimes = { a = clock - 50, b = clock - 20 }
    eq(using(), "auctionator 40")
    eq(ns.history.auctionatorAt, clock - 20)
    GetServerTime, clock = nil, nil
end)

test("the moment Auctionator saves a price is noted", function()
    world() haul()
    clock = 100 * 86400 + 20 * 3600
    local lows = {}
    auctionator({ [2318] = 40 }, { [2318] = 0 })
    Auctionator.Database = { SetPrice = function(_, key, price) lows[key] = price end,
        GetPrice = function(_, key) return lows[key] end }
    Auctionator.Utilities = { DBKeyFromLink = function(l, back) back({ l:match("item:(%d+)") }) end }
    local ns = load()
    Auctionator.Database:SetPrice("2318", 40)
    eq(lows["2318"], 40)
    clock = clock + 600
    eq(ns.PriceQuote(link(2318), 2318).at, clock - 600)
    local at, source = ns.LastPriceScan()
    eq(at, clock - 600) eq(source.key, "auctionator")
    -- the moments are kept over a reload, for two days
    local saved = ns.LoadPriceTimes({ ["2318"] = clock - 100, old = clock - 3 * 86400, bad = "x" })
    eq(saved["2318"], clock - 100) eq(saved.old, nil) eq(saved.bad, nil)
    clock = nil
end)

test("Daylight UI's price changes count again, and its ages drive the reminder", function()
    world() haul()
    clock = 1000000
    local listeners = daylight({ [2318] = 40, [2447] = 60, [6450] = 205 },
        { [2318] = clock - 4 * 86400, [2447] = clock - 5 * 86400, [6450] = clock - 86400 })
    local ns = load()
    eq(#listeners, 1) eq(listeners[1][1], "AuctionPricesChanged")
    eq(ns.PriceAge(), 4)
    local before = #timers
    listeners[1][2]()
    eq(#timers, before + 1)                                 -- a recount is on its way
    DaylightUI.AuctionPrices.Item = function(id) return 10, clock end
    runTimers()
    eq(ns.PriceAge(), 0)
    clock = nil
end)

test("old prices count, however old, and a limit saved earlier is dropped", function()
    world() haul()
    auctionator({ [2318] = 40, [2447] = 60 }, { [2318] = 90 })
    local ns = load({ maxAge = 1, version = 4 })
    eq(ns.db.maxAge, nil)
    eq(ns.AuctionPrice(link(2318), 2318), 40)               -- 90 days old
    eq(ns.AuctionPrice(link(2447), 2447), 60)               -- of unknown age
end)

test("Auctioneer: the lowest buyout each from the latest listings, and its market value without one", function()
    world() haul()
    clock = 1000000
    Auctionator = nil
    local day = 86400
    -- an auction as Auctioneer saves it: { [time seen], [count], [buyout] }
    local listed = { [2318] = { { clock - 3 * day, 20, 2000 }, { clock - 5 * day, 5, 300 }, { clock - 2 * day, 1, 60 },
        { clock - day, 4, 0 } }, [2447] = { { clock, 5, 0 } } }
    local asked, updated, ending = 0, clock - 100, nil
    AucAdvanced = {
        Const = { TIME = 1, COUNT = 2, BUYOUT = 3 },
        API = { GetMarketValue = function() return 90 end,
            QueryImage = function(query)
                asked, ending = asked + 1, query.suffix
                if query.itemId == 6450 then error("broken") end
                return listed[query.itemId] or {}
            end },
        Scan = { GetScanStats = function() return { LastScan = updated, ImageUpdated = updated } end },
        DecodeLink = function(l) return "item", 15260, tonumber(l:match("item:%d+:%d*:%d*:%d*:%d*:%d*:(%-?%d+)")) or 0 end,
    }
    local ns = load()
    asked = 0
    ns.db.source = "auctioneer"
    local price, source, age = ns.AuctionPrice(link(2318), 2318)
    eq(price, 60) eq(source.key, "auctioneer") eq(age, 2)    -- 100 and 60 and 60 each: the cheapest, seen last
    eq(ns.PriceQuote(link(2318), 2318).at, clock - 2 * day)
    local before = asked
    ns.AuctionPrice(link(2318), 2318)
    eq(asked, before)                                        -- kept until Auctioneer saves something new
    listed[2318] = { { clock, 1, 45 } }
    eq(ns.AuctionPrice(link(2318), 2318), 60)
    updated = clock
    eq(ns.AuctionPrice(link(2318), 2318), 45)
    -- nothing with a buyout listed, or the listings can't be read: the market value, of no known age
    price, source, age = ns.AuctionPrice(link(2447), 2447)
    eq(price, 90) eq(age, nil)
    eq(ns.AuctionPrice(link(9999), 9999), 90)
    eq(ns.AuctionPrice(link(6450), 6450), 90)
    -- an item with a random ending asks for that ending only, or for its market value when it can't be told
    C_Item = { GetItemNameByID = function() return "Stone Hammer" end }
    listed[15260] = { { clock, 1, 500 } }
    local tiger = "|cff1eff00|Hitem:15260::::::1180:|h[Stone Hammer of the Tiger]|h|r"
    eq(ns.AuctionPrice(tiger, 15260), 500) eq(ending, 1180)
    before = asked
    eq(ns.AuctionPrice("|cff1eff00|Hitem:15260::::::::|h[Stone Hammer of the Bear]|h|r", 15260), 90)
    eq(asked, before)
    -- an Auctioneer that can't list: as before
    AucAdvanced = { API = { GetMarketValue = function() return 90 end } }
    eq(ns.AuctionPrice(link(2318), 2318), 90)
    AucAdvanced, C_Item, clock = nil, nil, nil
end)

test("works with no pricing addon", function()
    world() haul()
    Auctionator = nil
    local ns = load()
    eq(ns.result.total, 30 * 15 + 50 + 800 + 56)
    ns.frame.scripts.OnEnter(ns.frame)
    assert(table.concat(GameTooltip.lines, "\n"):find("No pricing addon"))
end)

test("damaged and older settings are repaired, good ones kept", function()
    world()
    local ns = load({ reduction = "lots", qualities = 3, categories = { leather = { count = false }, herb = 5 },
                      ignored = { [5] = "Thing" }, point = { "TOP", "TOP", 1, 2 }, scale = 1.5, mode = "vendor",
                      layout = "horizontal", view = "types", chart = { tab = "value", liquid = true } })
    eq(ns.db.reduction, 5)
    eq(ns.db.qualities[3], true)
    eq(ns.db.categories, nil)                              -- item types are no setting any more
    eq(ns.db.ignored[5], "Thing")
    eq(ns.db.point[1], "TOP")
    eq(ns.db.scale, nil) eq(ns.db.view, nil) eq(ns.db.layout, "horizontal")   -- old look settings are cleared; one line is back
    eq(ns.db.chart.tab, "overview") eq(ns.db.chart.liquid, nil)      -- the value page is gone
    eq(ns.db.size, "normal")
    eq(ns.db.chart.range, "month")                        -- once, for settings from before: 30 days
    eq(ns.db.mode, "vendor")
    eq(ns.db, MilkMoneyDB)
    ns.ResetSettings()
    eq(ns.db.mode, "best")
    eq(next(ns.db.ignored), nil)
    eq(ns.db, MilkMoneyDB)
    ns.db.chart.range = "week"
    eq(load(ns.db).db.chart.range, "week")                -- then the last choice stays
    eq(load({ version = 1, chart = { range = "week" } }).db.chart.range, "month")   -- saved before: 30 days once
end)

test("panel visibility, dragging and layouts", function()
    world() haul()
    local ns = load()
    eq(ns.frame.shown, true)
    ns.fire("PLAYER_REGEN_DISABLED")
    eq(ns.frame.shown, true)
    ns.db.hideInCombat = true
    ns.ApplySettings()
    eq(ns.frame.shown, false)
    ns.fire("PLAYER_REGEN_ENABLED")
    eq(ns.frame.shown, true)
    SlashCmdList.MILKMONEY("hide")
    eq(ns.frame.shown, false)
    SlashCmdList.MILKMONEY("toggle")
    eq(ns.frame.shown, true)
    ns.frame:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 10.4, -20.6)
    ns.frame.scripts.OnDragStop(ns.frame)
    eq(table.concat(ns.db.point, ","), "TOPLEFT,TOPLEFT,10,-21")
    ns.frame.scripts.OnEnter(ns.frame)
    local tip = strip(table.concat(GameTooltip.lines, "\n"))
    assert(tip:find("^MILK MONEY = US PvE Horde\n \nTester Last  here = 1g 46s\n    Gold = 1g 23s\n    To vendor = 8s 56c\n    To auction = 14s\n \n"), tip)
    assert(not tip:find("Light Leather"), tip)              -- no single items in the tooltip
    ns.Refresh()                                   -- refreshes the open tooltip too
    assert(strip(table.concat(GameTooltip.lines, "\n")) == tip)
    ns.frame.scripts.OnMouseUp(ns.frame, "RightButton")
    eq(Settings.opened[1], 7)
end)

test("info bar source", function()
    world() haul()
    local object
    LibStub = function(name, silent)
        eq(silent, true)
        return { NewDataObject = function(_, _, o) object = o return o end }
    end
    local ns = load()
    eq(strip(object.text), "1g 46s")                        -- no copper above 10 silver
    object.OnClick(nil, "RightButton")
    eq(Settings.opened[1], 7)
end)

test("every settings control works", function()
    world() haul()
    local ns = load()
    local pages = 0
    for _, page in pairs(Settings.pages) do
        pages = pages + 1
        page.scripts.OnShow(page)
    end
    eq(pages, 3)
    local sliders, checks, clicks = 0, 0, 0
    for i = 1, #frames do
        local f = frames[i]
        if f.kind == "Slider" then
            sliders = sliders + 1
            for _, v in ipairs({ 0.5, 1, 12, 0 }) do f:SetValue(v) end
        elseif f.kind == "CheckButton" then
            checks = checks + 1
            for _ = 1, 2 do
                f:SetChecked(not f:GetChecked())
                f.scripts.OnClick(f)
            end
        elseif f.kind == "Button" and f.scripts.OnClick then
            clicks = clicks + 1
            for _ = 1, 4 do f.scripts.OnClick(f) end
        end
        if f.scripts.OnEnter then f.scripts.OnEnter(f) end
        if f.scripts.OnLeave then f.scripts.OnLeave(f) end
    end
    assert(sliders >= 6 and checks >= 20 and clicks >= 10, sliders .. " " .. checks .. " " .. clicks)
    SlashCmdList.MILKMONEY("total")
    SlashCmdList.MILKMONEY("nonsense")
    SlashCmdList.MILKMONEY("ignore")
    SlashCmdList.MILKMONEY("unignore 5")
    SlashCmdList.MILKMONEY("")
    SlashCmdList.MILKMONEY(nil)
end)

test("a checkbox changes what is counted", function()
    world() haul()
    local ns = load()
    for _, f in ipairs(frames) do
        if f.kind == "CheckButton" then f:SetChecked(false) f.scripts.OnClick(f) end
    end
    eq(ns.result.total, 0)
    eq(ns.frame.shown, false)
end)

local function auction(id, itemID, qty, price, sold)
    return { auctionID = id, itemKey = { itemID = itemID }, itemLink = link(itemID), quantity = qty, buyoutAmount = price, status = sold and 1 or 0 }
end

local function letter(name, bid, count, days, extra)
    local m = { kind = "seller", name = name, bid = bid, deposit = 0, cut = math.floor(bid * 0.05), count = count, days = days }
    m.money = bid - m.cut
    for k, v in pairs(extra or {}) do m[k] = v end
    return m
end

local function seeAuctions(ns, list)
    owned = list
    ns.fire("AUCTION_HOUSE_SHOW")
    ns.fire("OWNED_AUCTIONS_UPDATED")
    ns.fire("AUCTION_HOUSE_CLOSED")
    runTimers()
end

local function seeMail(ns, list)
    inbox = list
    ns.fire("MAIL_SHOW")
    ns.fire("MAIL_INBOX_UPDATE")
    ns.fire("MAIL_CLOSED")
    runTimers()
end

local function pending(ns)
    local p = ns.Pending(ns.db)
    return ("%d+%d+%d"):format(p.listed, p.sold, p.mail)
end

test("gold + vendor + pending + to auction = total", function()
    world() haul()
    local ns = load()
    seeAuctions(ns, { auction(1, 2318, 10, 100) })
    eq(shown(ns), "Gold=1g 23s 45c, + To vendor=8s 56c, + To auction=14s 25c, + Auction pending=9s 50c, + In mail=0c, = Total=1g 55s 76c")
    ns.db.parts.gold, ns.db.parts.vendor = false, false
    ns.Refresh()
    eq(shown(ns), "To auction=14s 25c, + Auction pending=9s 50c, + In mail=0c, = Total=23s 75c")
end)

test("the panel lists the sum from top to bottom", function()
    world() haul()
    local ns = load()
    local rows = {}
    for _, f in ipairs(frames) do
        if f.kind == "FontString" and f.shown and f.point and f.point[2] == ns.frame and (f.text or "") ~= "" then
            local y = -f.point[5]
            rows[y] = rows[y] or {}
            table.insert(rows[y], strip(f.text))
        end
    end
    local ys = {}
    for y in pairs(rows) do ys[#ys + 1] = y end
    table.sort(ys)
    local out = {}
    for _, y in ipairs(ys) do out[#out + 1] = table.concat(rows[y], " ") end
    eq(table.concat(out, "; "), "MILK MONEY;   Gold 1g 23s; + To vendor 8s 56c; + To auction 14s; + Auction pending 0c; + In mail 0c; = Total 1g 46s; Today +0c; This session +0c")
end)

test("an active price is per unit, a sold one the whole sale", function()
    world() haul()
    local ns = load()
    seeAuctions(ns, { auction(1, 2318, 10, 100), auction(2, 2447, 1, 500) })
    eq(pending(ns), "1425+0+0")
    seeAuctions(ns, { auction(1, 2318, 10, 1000, true), auction(2, 2447, 1, 500) })
    eq(pending(ns), "475+950+0")
end)

test("sold auctions from before we looked are not counted", function()
    world() haul()
    local ns = load()
    seeAuctions(ns, { auction(1, 2318, 10, 1000, true) })
    eq(pending(ns), "0+0+0")
end)

test("a sale is counted once as it moves from auction to mail to purse", function()
    world() haul()
    local ns = load()
    clock = 1000000
    seeAuctions(ns, { auction(1, 2318, 10, 100), auction(2, 2318, 10, 100) })
    eq(pending(ns), "1900+0+0")
    clock = clock + 600                                     -- one sells; the mailbox is seen first
    seeMail(ns, { letter("Light Leather", 1000, 10, 30, { kind = "seller_temp_invoice", money = 0 }) })
    eq(pending(ns), "950+0+950")
    clock = clock + 3600                                    -- the gold arrives
    seeMail(ns, { letter("Light Leather", 1000, 10, 30) })
    eq(pending(ns), "950+0+950")
    clock = clock + 60                                      -- the game still lists it as sold
    seeAuctions(ns, { auction(1, 2318, 10, 1000, true), auction(2, 2318, 10, 100) })
    eq(pending(ns), "950+0+950")
    clock = clock + 60                                      -- collected: it is in the purse now
    seeMail(ns, { letter("Light Leather", 1000, 10, 30, { money = 0 }) })
    eq(pending(ns), "950+0+0")
    seeMail(ns, {})
    eq(pending(ns), "950+0+0")
    clock = clock + 600                                     -- the other one sells too
    seeMail(ns, { letter("Light Leather", 1000, 10, 30) })
    eq(pending(ns), "0+0+950")
    clock = nil
end)

test("the auction house seen before the mail", function()
    world() haul()
    local ns = load()
    clock = 1000000
    seeAuctions(ns, { auction(1, 2318, 10, 100), auction(2, 2318, 10, 100) })
    clock = clock + 600
    seeAuctions(ns, { auction(1, 2318, 10, 1000, true), auction(2, 2318, 10, 100) })
    eq(pending(ns), "950+950+0")
    clock = clock + 600                                     -- its letter was sent before that look
    seeMail(ns, { letter("Light Leather", 1000, 10, 30 - 700 / 86400) })
    eq(pending(ns), "950+0+950")
    clock = nil
end)

test("a letter that comes later takes the sold auction, not the active one", function()
    world() haul()
    local ns = load()
    clock = 1000000
    seeAuctions(ns, { auction(1, 2318, 10, 100), auction(2, 2318, 10, 100) })
    clock = clock + 60
    seeAuctions(ns, { auction(1, 2318, 10, 100), auction(2, 2318, 10, 1000, true) })
    clock = clock + 3600
    seeMail(ns, { letter("Light Leather", 1000, 10, 30) })
    eq(pending(ns), "950+0+950")
    clock = nil
end)

test("an old letter does not remove a newer auction of the same item", function()
    world() haul()
    local ns = load()
    clock = 1000000
    seeAuctions(ns, { auction(1, 2318, 10, 100) })
    clock = clock + 600
    seeMail(ns, { letter("Light Leather", 900, 10, 25) })
    eq(pending(ns), "950+0+855")
    clock = nil
end)

test("part of a stack sells, and suffixed gear is recognised", function()
    world() haul()
    define(80, "Bandit Boots", 4, 2, 300, 2)
    local ns = load()
    clock = 1000000
    seeAuctions(ns, { auction(1, 2318, 10, 100), auction(2, 80, 1, 2000) })
    clock = clock + 100
    seeMail(ns, { letter("Light Leather", 400, 4, 30), letter("Bandit Boots of the Owl", 2000, 1, 30) })
    eq(pending(ns), "570+0+2280")
    clock = nil
end)

test("an auction that comes back by mail stops counting as pending, once", function()
    world() haul()
    AUCTION_EXPIRED_MAIL_SUBJECT = "Auction expired: %s"
    AUCTION_REMOVED_MAIL_SUBJECT = "Auction cancelled (really): %s"
    local ns = load()
    clock = 1000000
    seeAuctions(ns, { auction(1, 2318, 10, 100), auction(2, 2318, 5, 100), auction(3, 2447, 1, 500),
        auction(4, 2318, 10, 100) })
    eq(pending(ns), "2850+0+0")
    clock = clock + 3600
    local function back(subject, itemID, count, days)
        return { subject = subject, money = 0, days = days or 30, items = { { itemID, count } } }
    end
    local expired = back("Auction expired: Light Leather", 2318, 5)
    -- other letters with the same item change nothing
    seeMail(ns, { back("Leather for you", 2318, 10) })
    eq(pending(ns), "2850+0+0")
    seeMail(ns, { expired })                                -- the stack of five, not one of ten
    eq(pending(ns), "2375+0+0")
    seeMail(ns, { expired })                                -- the same letter, looked at again
    eq(pending(ns), "2375+0+0")
    seeMail(ns, { expired, back("Auction cancelled (really): Light Leather", 2318, 10) })
    eq(pending(ns), "1425+0+0")
    seeMail(ns, {})                                         -- collected
    eq(pending(ns), "1425+0+0")
    -- the auction house, looked at since, already leaves a returned one out: its letter takes no other
    seeAuctions(ns, { auction(4, 2318, 10, 100), auction(3, 2447, 1, 500) })
    clock = clock + 60
    seeMail(ns, { back("Auction expired: Light Leather", 2318, 10, 30 - 600 / 86400) })
    eq(pending(ns), "1425+0+0")
    clock = nil
    AUCTION_EXPIRED_MAIL_SUBJECT, AUCTION_REMOVED_MAIL_SUBJECT = nil, nil
end)

test("other letters are ignored, and nothing is read while closed", function()
    world() haul()
    local ns = load()
    inbox = { letter("Light Leather", 1000, 10, 30) }
    ns.fire("MAIL_INBOX_UPDATE")
    eq(pending(ns), "0+0+0")
    owned = { auction(1, 2318, 10, 100) }
    ns.fire("OWNED_AUCTIONS_UPDATED")
    eq(pending(ns), "0+0+0")
    seeMail(ns, { { kind = nil, money = 5000, days = 3 }, letter("Light Leather", 100, 1, 3, { kind = "buyer" }) })
    eq(pending(ns), "0+0+0")
end)

test("pending is remembered, and damaged data repaired", function()
    world() haul()
    local ns = load(nil, { auctions = { [1] = { itemID = 2318, name = "Light Leather", qty = 2, total = 200 } }, mail = 50 })
    eq(pending(ns), "190+0+50")
    world() haul()
    eq(pending(load(nil, { auctions = 7, mail = "x" })), "0+0+0")
    world() haul()
    eq(pending(load(nil, 12)), "0+0+0")
end)

test("the auction list is asked for once, if wanted", function()
    world() haul()
    local ns = load()
    ns.fire("AUCTION_HOUSE_SHOW")
    ns.fire("AUCTION_HOUSE_AUCTION_CREATED")
    ns.fire("AUCTION_CANCELED")
    runTimers()
    eq(queries, 1)
    ns.fire("AUCTION_HOUSE_CLOSED")
    ns.fire("AUCTION_HOUSE_SHOW")
    ns.fire("AUCTION_HOUSE_CLOSED")
    runTimers()
    eq(queries, 1)                                          -- closed again before asking
    ns.db.askAuctions = false
    ns.fire("AUCTION_HOUSE_SHOW")
    runTimers()
    eq(queries, 1)
end)

test("works without the auction house calls", function()
    world() haul()
    C_AuctionHouse = nil
    local ns = load()
    ns.fire("AUCTION_HOUSE_SHOW")
    eq(pending(ns), "0+0+0")
end)

-- History -----------------------------------------------------------------------------------------

test("samples: one per five minutes, thinned with age", function()
    world()
    local ns = load()
    local s = {}
    ns.AddSample(s, { 3000, 1, 1, 1 })
    ns.AddSample(s, { 3100, 2, 2, 2 })
    ns.AddSample(s, { 3300, 3, 3, 3 })
    ns.AddSample(s, { 2000, 9, 9, 9 })                      -- the clock went back: ignored
    eq(#s, 2) eq(s[1][2], 2) eq(s[2][2], 3)
    local all, now = {}, 100 * 86400
    for t = now - 60 * 86400, now, 300 do ns.AddSample(all, { t, t, t, t }) end
    local thin = ns.ThinSamples(all, now)
    assert(#thin > 29 + 29 * 24 + 287 and #thin < 33 + 30 * 24 + 290, #thin)
    eq(thin[#thin][1], now)
    for i = 2, #thin do assert(thin[i][1] > thin[i - 1][1]) end
    eq(#ns.ThinSamples(thin, now), #thin)                   -- thinning again changes nothing
end)

test("liquid and predicted value", function()
    world() haul()
    local ns = load()
    seeAuctions(ns, { auction(1, 2318, 10, 100) })
    seeMail(ns, { letter("Peacebloom", 1000, 5, 30) })
    local s = ns.CurrentSample(1)
    -- vendor price of everything: 30x15 + 5x10 + 4x200 + 2x28 = 1356; quest items don't count
    eq(s[2], 12345 + 950 + 1356)
    eq(s[3], 12345 + 856 + 1425 + 950 + 950)
    eq(s[4], 12345)
end)

test("recording waits for login to settle and for items to load", function()
    world() haul()
    clock = 5000
    local ns = load()
    ns.Refresh()
    eq(#ns.CharData().samples, 0)
    clock = clock + 20
    ns.Refresh()
    eq(#ns.CharData().samples, 1)
    put(0, 5, 9001, 1)                                      -- unknown item
    clock = clock + 600
    ns.Refresh()
    eq(#ns.CharData().samples, 1)
    bags[0][5] = nil
    ns.db.record = false
    ns.Refresh()
    eq(#ns.CharData().samples, 1)
    ns.db.record = true
    purse = 0                                               -- at logout the game reports no gold
    ns.fire("PLAYER_LOGOUT")
    eq(#ns.CharData().samples, 1)
    eq(ns.CharData().now.gold, 12345)
end)

test("series: steps, range, and characters that join later", function()
    world()
    local ns = load()
    local a = { { 0, 100, 200, 0 }, { 100, 300, 500, 0 } }
    local b = { { 50, 1000, 1000, 0 } }
    local p = ns.Series({ a, b, {} }, nil, 100, 5)
    eq(#p, 5)
    eq(p[1][1], 0) eq(p[1][2], 1100) eq(p[1][3], 1200)      -- b is there from the start, so no false gain
    eq(p[4][2], 1100) eq(p[5][2], 1300) eq(p[5][3], 1500)
    p = ns.Series({ a }, 50, 200, 3)
    eq(p[1][1], 150) eq(p[1][2], 300) eq(p[3][1], 200)
    eq(#ns.Series({ {} }, nil, 100, 5), 0)
    eq(#ns.Series({ { { 100, 1, 1, 1 } } }, nil, 100, 5), 1)
end)

test("axis", function()
    world()
    local ns = load()
    local function axis(...) return table.concat({ ns.Axis(...) }, ",") end
    eq(axis(0, 400, 4), "0,400,100")
    eq(axis(12345, 25678, 4), "10000,30000,5000")
    eq(axis(-250, 90, 4), "-300,100,100")
    eq(axis(500, 500, 4), "500,600,50")
    eq(axis(0, 2, 4), "0,2,1")
    for _, r in ipairs({ { 0, 1 }, { 7, 8 }, { 99999, 100001 }, { -5, 5 }, { 0, 9 ^ 9 } }) do
        local low, high, step = ns.Axis(r[1], r[2], 4)
        assert(low <= r[1] and high >= r[2] and step > 0 and (high - low) / step <= 8, low .. " " .. high .. " " .. step)
    end
end)


local function dayOf(t) return os.date("%Y-%m-%d", t) end

test("auction sales are recorded once, on the day they happened", function()
    world() haul()
    clock = 100 * 86400
    local ns = load()
    local old = letter("Light Leather", 1000, 10, 27)
    seeMail(ns, { letter("Peacebloom", 400, 5, 30, { kind = "seller_temp_invoice", money = 0 }), old })
    seeMail(ns, { letter("Peacebloom", 400, 5, 30), old })
    seeMail(ns, { letter("Peacebloom", 400, 5, 30, { money = 0 }) })
    local sales = ns.CharData().sales
    local today, then_ = sales[dayOf(clock)], sales[dayOf(clock - 3 * 86400)]
    eq(today["Peacebloom"].aq, 5) eq(today["Peacebloom"].ac, 380)
    eq(then_["Light Leather"].aq, 10) eq(then_["Light Leather"].ac, 950)
    seeMail(ns, { letter("Peacebloom", 400, 5, 30), letter("Peacebloom", 400, 5, 30) })
    eq(today["Peacebloom"].aq, 15)
end)

test("best sellers", function()
    world() haul()
    clock = 100 * 86400
    local ns = load()
    ns.RecordSale("a", "Light Leather", 100, 3000, clock)            -- 30 each, vendor 15
    ns.RecordSale("a", "Peacebloom", 10, 900, clock - 3 * 86400)     -- 90 each, vendor 10
    ns.RecordSale("v", "Silk Bandage", 4, 800, clock)
    ns.RecordSale("a", "Silk Bandage", 1, 150, clock)                -- less than a vendor
    ns.RecordSale("a", "Mystery", 2, 5000, clock)
    local o = { source = "all", types = "all", sort = "qty", seconds = 7 * 86400 }
    local function order(key)
        o.sort = key
        local out = {}
        for _, r in ipairs(ns.BestSellers(o, clock)) do out[#out + 1] = r.name:sub(1, 3) end
        return table.concat(out, " ")
    end
    eq(order("qty"), "Lig Pea Sil Mys")
    eq(order("earned"), "Mys Lig Sil Pea")
    eq(order("spread"), "Pea Lig Sil Mys")
    eq(order("extra"), "Lig Pea Sil Mys")
    eq(order("name"), "Lig Mys Pea Sil")
    o.sort = "spread"
    local rows = ns.BestSellers(o, clock)
    eq(rows[1].spread, 80) eq(rows[1].extra, 800) eq(rows[2].spread, 15) eq(rows[2].extra, 1500)
    eq(rows[3].spread, -50) eq(rows[3].qty, 5) eq(rows[3].earned, 950) eq(rows[4].spread, nil)
    eq(rows[1].where, "Auction") eq(rows[3].where, "Both")   -- where each was sold
    o.types = "materials"
    eq(order("qty"), "Lig Pea")
    o.types = "other"
    eq(order("qty"), "Sil Mys")
    o.types, o.source = "all", "v"
    eq(order("qty"), "Sil")
    eq(ns.BestSellers(o, clock)[1].earned, 800)
    eq(ns.BestSellers(o, clock)[1].where, "Vendor")           -- of the sales shown
    o.source, o.seconds = "a", 86400
    eq(order("qty"), "Lig Mys Sil")
    o.seconds = nil
    eq(order("qty"), "Lig Pea Mys Sil")
end)

test("sales of all characters, and suffixed names", function()
    world() haul()
    define(80, "Bandit Boots", 4, 2, 300, 2) put(2, 1, 80, 1)
    local ns = load(nil, nil, { chars = { ["Player-1-OTHER"] = { group = "US PvE Horde", samples = {}, sales = { ["2000-01-01"] = {
        ["Bandit Boots of the Owl"] = { aq = 1, ac = 2000, vq = 0, vc = 0 } } } } } })
    local o = { source = "all", types = "all", sort = "qty" }
    eq(#ns.BestSellers(o, time()), 0)
    o.allChars, o.group = true, "US PvE Horde"
    local rows = ns.BestSellers(o, time())
    eq(rows[1].vendor, 300) eq(rows[1].spread, 1700) eq(rows[1].id, 80)
end)

local function vendorSales(ns)
    local out = {}
    for _, items in pairs(ns.CharData().sales) do
        for name, s in pairs(items) do out[#out + 1] = name .. " " .. s.vq .. " " .. s.vc end
    end
    table.sort(out)
    return table.concat(out, ", ")
end

test("vendor sales", function()
    world() haul()
    local ns = load()
    ns.fire("MERCHANT_SHOW")
    bags[0][2] = nil                                        -- 10 leather
    ns.fire("BAG_UPDATE_DELAYED") runTimers()
    eq(vendorSales(ns), "")                                 -- the gold has not come yet
    purse = purse + 150
    ns.fire("PLAYER_MONEY") runTimers()
    eq(vendorSales(ns), "Light Leather 10 150")
    put(0, 2, 2318, 10) purse = purse - 150                 -- bought back
    ns.fire("BAG_UPDATE_DELAYED") runTimers()
    eq(vendorSales(ns), "Light Leather 0 0")
    bags[1][1] = nil purse = purse + 800                    -- sold and closed at once
    ns.fire("MERCHANT_CLOSED")
    eq(vendorSales(ns), "Light Leather 0 0, Silk Bandage 4 800")
    bags[0][1] = nil purse = purse + 300                    -- not at a vendor
    ns.fire("BAG_UPDATE_DELAYED") runTimers()
    eq(vendorSales(ns), "Light Leather 0 0, Silk Bandage 4 800")
end)

test("vendor: moving, using, buying and repairing are not sales", function()
    world() haul()
    clock = 5000
    local ns = load()
    repairCost = 70
    ns.fire("MERCHANT_SHOW")
    bags[0][8] = bags[0][1] bags[0][1] = nil                -- moved
    ns.fire("BAG_UPDATE_DELAYED") runTimers()
    bags[0][3] = nil                                        -- destroyed or used: no gold
    ns.fire("BAG_UPDATE_DELAYED") runTimers()
    eq(vendorSales(ns), "")
    clock = clock + 60
    define(90, "Salt", 7, 11, 5) put(2, 1, 90, 2) purse = purse - 40   -- bought for more than it sells
    ns.fire("BAG_UPDATE_DELAYED") runTimers()
    eq(vendorSales(ns), "")
    clock = clock + 60
    ns.fire("PLAYER_MONEY") runTimers()
    bags[1][1] = nil purse = purse + 800 - 70               -- sold and repaired together
    ns.fire("BAG_UPDATE_DELAYED") runTimers()
    eq(vendorSales(ns), "Silk Bandage 4 800")
end)

test("vendor: an item that comes back, and changes after leaving", function()
    world() haul()
    clock = 5000
    local ns = load()
    ns.fire("MERCHANT_SHOW")
    local stack = bags[0][1]
    bags[0][1] = nil                                        -- picked up ...
    ns.fire("BAG_UPDATE_DELAYED") runTimers()
    bags[0][8] = stack                                      -- ... and put down elsewhere
    ns.fire("BAG_UPDATE_DELAYED") runTimers()
    bags[0][2] = nil purse = purse + 150
    ns.fire("BAG_UPDATE_DELAYED") runTimers()
    eq(vendorSales(ns), "Light Leather 10 150")
    ns.fire("PLAYER_MONEY")                                 -- a check is still waiting when the vendor closes
    ns.fire("MERCHANT_CLOSED")
    bags[1][1] = nil purse = purse + 800
    runTimers()
    eq(vendorSales(ns), "Light Leather 10 150")
end)

test("a week is today and the six days before", function()
    world() haul()
    clock = 100 * 86400 + 43200
    local ns = load()
    for i = 0, 8 do ns.RecordSale("a", "Day " .. i, 1, 100, clock - i * 86400) end
    local o = { source = "all", types = "all", sort = "name", seconds = 7 * 86400 }
    eq(#ns.BestSellers(o, clock), 7)
    o.seconds = 86400
    eq(#ns.BestSellers(o, clock), 1)
end)

test("the overview's net worth: a line over time, and what it was made of", function()
    world() haul()
    clock = 100 * 86400
    local samples = {}
    for i = 0, 10 do
        -- older samples know only their totals; the newer ones their parts too
        local s = { clock - (10 - i) * 3600, 10000 + i * 100, 20000 + i * 300, 9000 }
        if i >= 5 then s[5], s[6], s[7], s[8] = 1000, 8000 + i * 300, 1000, 1000 end
        samples[#samples + 1] = s
    end
    local ns = load(nil, nil, { chars = { ["Player-1-ME"] = { samples = samples, sales = {} } } })
    eq(#ns.CurrentSample(clock), 8)                         -- samples keep the parts now
    eq(ns.db.chart.overview, "worth")
    SlashCmdList.MILKMONEY("chart")
    eq(MilkMoneyWindow.shown, true) eq(ns.db.chart.tab, "overview")
    local d = ns.OverviewData({ allChars = false, seconds = 7 * 86400 }, clock)
    eq(#d.line, 11)                                         -- a point an hour over the 10 hours recorded
    eq(d.step, 3600)
    eq(d.line[11][3], 23000)
    eq(d.line[11].parts.auction, 11000) eq(d.line[11].parts.gold, 9000)
    eq(ns.db.chart.overview, "worth")                       -- the chart opens on net worth
    eq(d.line[1].parts, nil)                                -- before the parts were recorded
    ns.db.chart.overview, ns.db.chart.range = "worth", "week"
    ns.RefreshWindow()
    local lines, plot = 0, nil
    for _, f in ipairs(frames) do
        -- the chart's own lines, not the small one beside net worth: their frame answers the mouse
        if f.kind == "Line" and f.shown and f.parent.scripts.OnEnter then lines = lines + 1 plot = f.parent end
    end
    eq(lines, 10)
    -- hover at the right end: the latest point, with its parts
    plot.scripts.OnEnter(plot)
    cursorX = 10000
    plot.scripts.OnUpdate(plot)
    local tip = strip(table.concat(GameTooltip.lines, "|"))
    assert(tip:find("Net worth = 2g 30s|    Gold = 90s|    To vendor = 10s|    To auction = 1g 10s", 1, true), tip)
    assert(tip:find(date("%a %d %b, %H:00", clock), 1, true), tip)   -- hourly: the hour
    cursorX = 0
    plot.scripts.OnUpdate(plot)
    tip = strip(table.concat(GameTooltip.lines, "|"))
    assert(tip:find("Net worth = ", 1, true) and not tip:find("Gold = ", 1, true) and not tip:find("version", 1, true), tip)
    plot.scripts.OnLeave(plot)
    ns.db.chart.overview = "flow"                           -- back to bars: the line goes
    ns.RefreshWindow()
    lines = 0
    for _, f in ipairs(frames) do if f.kind == "Line" and f.shown and f.parent == plot then lines = lines + 1 end end
    eq(lines, 0)
    ns.ToggleWindow()
    eq(MilkMoneyWindow.shown, false)
    clock = nil
end)

test("the window with nothing recorded, one sample, and a flat line", function()
    world()
    clock = 100 * 86400
    local ns = load()
    ns.OpenWindow("overview")
    ns.OpenWindow("sellers")
    ns.AddSample(ns.CharData().samples, { clock, 500, 500, 0 })
    ns.OpenWindow("overview")
    ns.AddSample(ns.CharData().samples, { clock + 400, 500, 500, 0 })
    clock = clock + 400
    ns.OpenWindow("overview")
    for _, f in ipairs(frames) do
        if f.y1 then assert(f.y1 == f.y1 and f.y1 < 1 / 0, "number") end
    end
end)

test("the window: best sellers and its buttons", function()
    world() haul()
    clock = 100 * 86400
    local ns = load()
    for i = 1, 30 do ns.RecordSale("a", ("Thing %02d"):format(i), i, i * 100, clock) end
    ns.RecordSale("a", "Light Leather", 100, 3000, clock)
    ns.OpenWindow("sellers")
    local function rowsShown()
        local n, first = 0
        for _, f in ipairs(frames) do
            if f.row and f.shown and not f.cells.keep then n = n + 1 first = first or f.row.name end
        end
        return n, first
    end
    local n, first = rowsShown()
    eq(n, 14) eq(first, "Light Leather")
    local wheel
    for _, f in ipairs(frames) do if f.scripts.OnMouseWheel then wheel = f end end
    for _ = 1, 50 do wheel.scripts.OnMouseWheel(wheel, -1) end
    eq((rowsShown()), 14)
    for _ = 1, 50 do wheel.scripts.OnMouseWheel(wheel, 1) end
    n, first = rowsShown()
    eq(first, "Light Leather")
    for i = 1, #frames do
        local f = frames[i]
        if f.kind == "Button" and f.scripts.OnClick and f.text ~= "Clear all history" then f.scripts.OnClick(f) end
        if f.scripts.OnEnter then f.scripts.OnEnter(f) end
        if f.scripts.OnLeave then f.scripts.OnLeave(f) end
    end
end)

test("menu buttons", function()
    world() haul()
    local ns = load()
    local b = MilkMoneyMinimapButton
    eq(b.shown, true)
    b.scripts.OnClick(b, "LeftButton")
    eq(MilkMoneyWindow.shown, true)
    b.scripts.OnClick(b, "LeftButton")
    eq(MilkMoneyWindow.shown, false)
    b.scripts.OnClick(b, "RightButton")
    eq(Settings.opened[#Settings.opened], 7)
    b.scripts.OnEnter(b) b.scripts.OnLeave(b)
    eq(#Settings.opened, 1)
    MilkMoney_OnCompartmentClick("MilkMoney", "LeftButton")
    eq(MilkMoneyWindow.shown, true)
    SlashCmdList.MILKMONEY("menu")
    eq(MilkMoneyWindow.shown, false)
    ns.db.minimapButton = false
    ns.ApplySettings()
    eq(MilkMoneyMinimapButton.shown, false)
end)

test("the minimap button follows the cursor", function()
    world()
    local ns = load()
    eq(ns.MinimapAngle(200, 100, 100, 100), 0)
    eq(ns.MinimapAngle(100, 200, 100, 100), 90)
    eq(ns.MinimapAngle(0, 100, 100, 100), 180)
    eq(ns.MinimapAngle(100, 0, 100, 100), 270)
    local x, y = ns.MinimapPoint(90, 140)
    assert(math.abs(x) < 0.001 and math.abs(y - 75) < 0.001)
    local b = MilkMoneyMinimapButton
    b.scripts.OnDragStart(b)
    cursorX = 300                                           -- right of and below the middle
    b.scripts.OnUpdate(b)
    eq(ns.db.minimapAngle, 333)
    b.scripts.OnDragStop(b)
    eq(b.scripts.OnUpdate, nil)
end)

test("works without a minimap", function()
    world()
    Minimap = nil
    load()
end)

test("another page gets a tab of its own", function()
    world() haul()
    local ns = load()
    local drawn = 0
    ns.AddPage({ key = "extra", label = "Extra page", width = 80,
        build = function(parent) return CreateFrame("Frame", nil, parent) end, draw = function() drawn = drawn + 1 end })
    ns.OpenWindow("overview")
    eq(drawn, 0)
    for _, f in ipairs(frames) do
        if f.kind == "Button" and f.text == "Extra page" then f.scripts.OnClick(f) end
    end
    eq(drawn, 1)
    eq(ns.pages[#ns.pages].frame.shown, true) eq(ns.pages[1].frame.shown, false)
    ns.db.chart.tab = "gone"                                -- a page that no longer exists
    ns.RefreshWindow()
    eq(ns.pages[1].frame.shown, true)
end)

local function others()
    local function char(name, gold, vendor, pending_, auction_, include, group)
        return { samples = { { 900000, gold, gold * 2, gold } }, include = include, name = name, group = group or "US PvE Horde",
            sales = { [dayOf(1000000)] = { ["Thing" .. gold] = { aq = 1, ac = gold, vq = 0, vc = 0 } } },
            now = { gold = gold, vendor = vendor, pending = pending_, auction = auction_, liquid = gold, t = 900000 } }
    end
    return { chars = {
        ["Player-1-ALT"] = char("Alt", 100000, 200, 300, 400),
        ["Player-1-BANK"] = char("Bank", 50000, 0, 0, 0, false),
        ["Player-1-ALLY"] = char("Ally", 7000000, 0, 0, 0, nil, "US PvE Alliance"),
        ["Player-1-PVP"] = char("Pvp", 8000000, 0, 0, 0, nil, "US PvP Horde"),
        ["Player-1-NOGROUP"] = { now = char("x", 9000000, 0, 0, 0).now },
        ["Player-1-BROKEN"] = { now = { gold = "x" }, group = "US PvE Horde" },
        ["Player-1-UNSEEN"] = { group = "US PvE Horde" },
    } }
end
local HORDE = "US PvE Horde"

test("the panel adds up the characters that can share", function()
    world() haul()
    local ns = load(nil, nil, others())
    ns.char.panelAll = true
    eq(shown(ns), "Gold=11g 23s 45c, + To vendor=10s 56c, + To auction=18s 25c, + Auction pending=3s, + In mail=0c, = Total (2)=11g 55s 26c")
    local function total() return shown(ns):match("= Total.*") end
    ns.SetIncluded("Player-1-BANK", true)
    eq(total(), "= Total (3)=16g 55s 26c")
    ns.SetIncluded("Player-1-ME", false)
    eq(total(), "= Total (2)=15g 9s")
    ns.SetIncluded("Player-1-BANK", false)
    ns.SetIncluded("Player-1-ALT", false)
    eq(total(), "= Total=0c")
    ns.SetIncluded("Player-1-ALT", true)
    eq(total(), "= Total=10g 9s")
    ns.frame.scripts.OnEnter(ns.frame)
    local tip = strip(table.concat(GameTooltip.lines, "\n"))
    -- only the ticked ones: this character was unticked above
    assert(tip:find("US PvE Horde\n \nAlt  27 h ago = 10g 9s\n    Gold = 10g\n    To vendor = 2s\n    To auction = 4s\n    Auction pending = 3s\n \n"), tip)
    assert(not tip:find("Account total"), tip)             -- one character: no sum
    assert(not tip:find("Bank") and not tip:find("Ally") and not tip:find("Pvp"), tip)
    ns.char.panelAll = false                                -- the to-dos are this character's, the rest the ticked ones'
    eq(shown(ns), "Gold=10g, + To vendor=8s 56c, + To auction=14s 25c, + Auction pending=3s, + In mail=0c, = Total=10g 9s")
    ns.char.panelAll = true
    assert(MilkMoneyCharDB.panelAll)                        -- kept per character, not per account
    eq(MilkMoneyDB.panelAll, nil)
    world() haul()
    eq(load(nil, { panelAll = true }, others()).char.panelAll, true)
    world() haul()
    eq(load(nil, { panelAll = 3 }).char.panelAll, false)
    world() haul()
    local old = load(nil, { panelOwn = false }, others())    -- the old setting: the panel is this character's now
    eq(old.char.panelAll, false) eq(old.char.panelOwn, nil)
    eq(shown(old):match("To vendor=[^,]*"), "To vendor=8s 56c")      -- this character's to-dos
end)

test("groups: rulesets, realms and factions", function()
    world()
    local ns = load()
    eq(ns.GroupName(), "US PvE Horde")
    rules[1] = true
    eq(ns.GroupName(), "US PvP Horde")
    rules[2] = true
    eq(ns.GroupName(), "US RP PvP Horde")
    rules[1] = nil
    faction = "Alliance"
    eq(ns.GroupName(), "US RP Alliance")
    rules = { [3] = true }
    eq(ns.GroupName(), "US Hardcore Alliance")
    RegionalUniqueNamesEnabled = nil
    realm = "Area 52"
    eq(ns.GroupName(), "US Area 52 Alliance")
    realm = ""
    eq(ns.GroupName(), nil)
    realm, faction = "Area 52", nil
    eq(ns.GroupName(), nil)
    GetCurrentRegion = nil
    faction = "Horde"
    eq(ns.GroupName(), "Area 52 Horde")
end)

test("the panel: this character's to-dos, the ticked characters' gold, auctions, mail and total", function()
    world() haul()
    local ns = load(nil, nil, others())
    eq(shown(ns), "Gold=11g 23s 45c, + To vendor=8s 56c, + To auction=14s 25c, + Auction pending=3s, + In mail=0c, = Total (2)=11g 55s 26c")
    local lines = ns.Lines(ns.db, ns.result)
    eq(lines[4].label, "Auction pending") eq(lines[4].rule, true)   -- a line sets the to-dos apart
    eq(lines[3].rule, nil)
    ns.SetIncluded("Player-1-ALT", false)
    eq(shown(ns), "Gold=1g 23s 45c, + To vendor=8s 56c, + To auction=14s 25c, + Auction pending=0c, + In mail=0c, = Total=1g 46s 26c")
    ns.SetIncluded("Player-1-ALT", true)
    ns.frame.scripts.OnEnter(ns.frame)
    local tip = strip(table.concat(GameTooltip.lines, "\n"))
    assert(tip:find("\n \nAccount total  2 characters = 11g 55s\n    Gold = 11g 23s\n    To vendor = 10s\n"), tip)
end)

test("today counts every ticked character, and a line sets it apart", function()
    world() haul()
    local ns = load(nil, nil, others())
    ns.db.panelToday = true
    ns.Refresh()
    local lines = ns.Lines(ns.db, ns.result)
    eq(lines[#lines - 1].label, "Today") eq(lines[#lines].label, "This session")
    local function rules()
        local n = 0
        for _, f in ipairs(frames) do
            if f.kind == "Texture" and f.parent == ns.frame and f.height == 1 and f.shown then n = n + 1 end
        end
        return n
    end
    ns.db.panelButton = false                               -- the shortcuts' line along the foot aside
    ns.Refresh()
    eq(rules(), 2)                                          -- before the account-wide lines, and before today
    ns.db.panelToday, ns.db.panelSession = false, false
    ns.Refresh()
    eq(rules(), 1)
    ns.db.parts.pending, ns.db.parts.mail = false, false
    ns.Refresh()
    eq(rules(), 0)
end)

test("a group that is known late, or not at all", function()
    world() haul()
    faction = nil
    local ns = load(nil, nil, others())
    ns.char.panelAll = true
    eq(ns.CharData().group, nil)
    ns.frame.scripts.OnEnter(ns.frame)
    local tip = strip(table.concat(GameTooltip.lines, "\n"))
    assert(tip:find("^MILK MONEY = \n \nTester Last  here = 1g 46s\n    Gold = 1g 23s"), tip)
    eq(shown(ns):match("= Total.*"), "= Total=1g 46s 26c")   -- just this character until it is known
    ns.OpenWindow("characters")
    faction = "Horde"
    ns.fire("PLAYER_ENTERING_WORLD")
    eq(ns.CharData().group, HORDE)
    eq(shown(ns):match("= Total.*"), "= Total (2)=11g 55s 26c")
    faction = nil
    ns.fire("GAME_RULES_CHANGED")                            -- a later nothing does not undo it
    eq(ns.CharData().group, HORDE)
end)

test("characters are known by their id, not their name or realm", function()
    world() haul()
    realm = ""
    local ns = load()
    eq(ns.CharKey(), "Player-1-ME")
    realm, guid = "Realm", nil                              -- hidden later on
    ns.fire("PLAYER_ENTERING_WORLD")
    local n = 0
    for _ in pairs(ns.history.chars) do n = n + 1 end
    eq(n, 1)
    world() haul()
    guid = nil
    eq(load().CharKey(), "Tester-Realm")
    world() haul()
    issecretvalue = function(v) return v == "Player-1-ME" end
    eq(load().CharKey(), "Tester-Realm")
end)

test("data from before 0.6 moves over, without the empty logout samples", function()
    world() haul()
    realm = ""
    local ns = load(nil, nil, { chars = { ["Tester-"] = {
        samples = { { 5, 100, 200, 100 }, { 9, 0, 0, 0 } }, sales = { ["2026-01-01"] = {} }, include = false,
        now = { gold = 0, vendor = 0, pending = 0, auction = 0, liquid = 0, t = 9 } } } })
    eq(ns.history.chars["Tester-"], nil)
    local char = ns.CharData()
    eq(#char.samples, 1) eq(char.samples[1][2], 100) eq(char.include, false)
    assert(char.sales["2026-01-01"])
    eq(char.name, "Tester Last")
end)

test("a character is remembered for the others", function()
    world() haul()
    clock = 5000
    local ns = load()
    ns.db.record = false
    eq(ns.CharData().now, nil)
    clock = clock + 20
    ns.Refresh()
    local now = ns.CharData().now
    eq(now.gold, 12345) eq(now.vendor, 856) eq(now.auction, 1425) eq(now.liquid, 12345 + 1356)
    seeMail(ns, { { from = "Friend", subject = "Hi", money = 70, days = 30 } })
    ns.Refresh()
    eq(ns.CharData().now.liquid, 12345 + 1356)              -- the mail is kept apart ...
    eq(ns.OwnAmounts().liquid, 12345 + 1356 + 70)           -- ... and added once
    eq(#ns.CharData().samples, 0)
    local history = MilkMoneyHistory
    world() haul()
    UnitName = function() return "Second" end
    guid, purse = "Player-1-TWO", 100
    ns = load(nil, nil, history)
    local sum, count = ns.CombinedAmounts(HORDE)
    eq(count, 2) eq(sum.gold, 12445) eq(sum.auction, 2850) eq(sum.mail, 70) eq(sum.liquid, 12445 + 2 * 1356 + 70)
    eq(ns.CharacterList(HORDE)[1].name, "Tester Last")
end)

test("chart and best sellers follow the ticks and the group", function()
    world() haul()
    local ns = load(nil, nil, others())
    eq(#ns.SampleLists(false), 1)
    local function last(group) local p = ns.Series(ns.SampleLists(true, group), nil, 1000000, 2) return p[2] and p[2][2] end
    eq(last(HORDE), 100000)
    eq(last("US PvE Alliance"), 7000000)
    eq(last("Nowhere"), nil)
    ns.SetIncluded("Player-1-BANK", true)
    eq(last(HORDE), 150000)
    local o = { source = "all", types = "all", sort = "qty", allChars = true, group = HORDE }
    eq(#ns.BestSellers(o, time()), 2)
    ns.SetIncluded("Player-1-ALT", false)
    eq(#ns.BestSellers(o, time()), 1)
    o.group = "US PvP Horde"
    eq(ns.BestSellers(o, time())[1].name, "Thing8000000")
    o.allChars = false
    eq(#ns.BestSellers(o, time()), 0)
end)

test("the characters page", function()
    world() haul()
    local ns = load(nil, nil, others())
    ns.OpenWindow("characters")
    local function rows_()
        local rows = {}
        for _, f in ipairs(frames) do if f.char and f.shown then rows[#rows + 1] = f end end
        return rows
    end
    local rows = rows_()
    eq(#rows, 3)                                            -- other groups, broken and unseen ones are left out
    eq(rows[1].char.name, "Alt") eq(rows[2].char.name, "Bank") eq(rows[3].char.name, "Tester Last")
    eq(rows[1].box.checked, true) eq(rows[2].box.checked, false)
    local function has(text)
        for _, f in ipairs(frames) do if f.kind == "FontString" and strip(f.text or "") == text then return true end end
    end
    assert(has("Total of 2 ticked")) assert(has("11g 55s"))
    rows[2].box.checked = true
    rows[2].box.scripts.OnClick(rows[2].box)
    assert(has("Total of 3 ticked")) assert(has("16g 55s"))
    eq(ns.IsIncluded("Player-1-BANK", HORDE), true)
    for _, row in ipairs(rows) do row.scripts.OnEnter(row) row.scripts.OnLeave(row) end
    local switch
    for _, f in ipairs(frames) do if f.kind == "Button" and f.text == "Switch server" then switch = f end end
    eq(switch.shown, true)
    local function named(group)
        for _, f in ipairs(frames) do if f.kind == "FontString" and f.text == group then return true end end
        return false
    end
    assert(named(HORDE))                                    -- the page says whose characters these are
    assert(has("Only characters of this server and faction are added up."))
    assert(not has("MENU")) assert(not has("SHOWING"))
    for _, f in ipairs(frames) do                           -- and the menu no longer does
        assert(not (f.kind == "Button" and f.text == HORDE))
        if f.kind == "Button" and f.text == "This character" and f.point[1] == "TOPLEFT" then
            eq(f.point[3], -10)
        end
    end
    switch.scripts.OnClick(switch)                          -- on to the next group
    assert(named("US PvP Horde")) assert(not named(HORDE))
    eq(#rows_(), 1) eq(rows_()[1].char.name, "Pvp")
    eq(ns.db.chart.all, true)
    ns.char.panelAll = true
    eq(shown(ns):match("= Total %((%d)"), "3")               -- the panel keeps to its own group
    switch.scripts.OnClick(switch)
    assert(named("US PvE Alliance"))
    switch.scripts.OnClick(switch)
    assert(named(HORDE))
    for i = 1, 30 do
        ns.history.chars["Many" .. i] = { samples = {}, sales = {}, group = HORDE, name = "M" .. i,
            now = { gold = i, vendor = 0, pending = 0, auction = 0, liquid = 0, t = 1 } }
    end
    ns.RefreshWindow()
    for _, f in ipairs(frames) do
        if f.scripts.OnMouseWheel and f.shown ~= false then for _ = 1, 60 do f.scripts.OnMouseWheel(f, -1) end end
    end
    eq(#rows_(), 12)
end)

-- Mail ---------------------------------------------------------------------------------------------

local function post(ns, to, subject, gold, list)
    outbox = { money = gold or 0, cod = 0, items = list or {} }
    ns.fire("MAIL_SEND_INFO_UPDATE")
    SendMail(to, subject, "")
    outbox = { money = 0, cod = 0, items = {} }
    ns.fire("MAIL_SEND_SUCCESS")
end

local function mailed(ns, key)
    local m = ns.InMail(key)
    return m.total .. "/" .. m.liquid .. "/" .. m.transit
end

test("a letter to another character counts for it at once", function()
    world() haul()
    clock = 1000000
    local ns = load(nil, nil, others())
    ns.history.chars["Player-1-ALT"].name = "Alt Last"
    local before = ns.Sum((ns.CombinedAmounts(HORDE)))
    -- 20 leather (760 at auction, 300 at a vendor) and 1s
    purse = purse - 100
    post(ns, "alt last", "Leather", 100, { { 2318, 20 } })
    bags[0][1] = nil
    ns.Refresh()
    eq(mailed(ns, "Player-1-ALT"), "860/400/860")
    eq(ns.Sum((ns.CombinedAmounts(HORDE))), before)          -- nothing was lost on the way
    local list = ns.CharacterList(HORDE)
    eq(list[1].name, "Alt Last") eq(list[1].amounts.mail, 860) eq(list[1].amounts.liquid, 100400)
    local s = ns.history.chars["Player-1-ALT"].samples      -- and the chart stays level
    eq(s[#s][1], clock) eq(s[#s][2], 100400) eq(s[#s][3], 200860)
end)

test("letters to strangers, other groups, failed and COD letters don't count", function()
    world() haul()
    local ns = load(nil, nil, others())
    ns.history.chars["Player-1-PVP"].name = "Pvp Last"
    post(ns, "Stranger", "Hi", 500)
    post(ns, "Pvp Last", "Hi", 500)
    post(ns, "Tester Last", "Hi", 500)
    eq(#ns.history.transit, 0)
    outbox = { money = 500, cod = 0, items = {} }
    SendMail("Alt", "Hi", "")
    ns.fire("MAIL_FAILED")
    ns.fire("MAIL_SEND_SUCCESS")
    eq(#ns.history.transit, 0)
    outbox = { money = 0, cod = 900, items = { { 2318, 20 } } }
    SendMail("Alt", "Hi", "")
    ns.fire("MAIL_SEND_SUCCESS")
    eq(#ns.history.transit, 0)
    post(ns, "Alt", "Empty")
    eq(#ns.history.transit, 0)
    post(ns, "Alt-Realm", "Hi", 500)
    eq(#ns.history.transit, 1)
    post(ns, "Alt Last", "Hi", 500)                         -- known by first name only so far
    eq(#ns.history.transit, 2)
    ns.history.chars["Player-1-ALT"].name = "Alt Other"
    post(ns, "Alt Last", "Hi", 500)
    eq(#ns.history.transit, 2)
end)

test("attachments the game has already cleared are remembered", function()
    world() haul()
    local ns = load(nil, nil, others())
    outbox = { money = 0, cod = 0, items = { { 2318, 20 } } }
    ns.fire("MAIL_SEND_INFO_UPDATE")
    outbox = { money = 0, cod = 0, items = {} }
    SendMail("Alt", "Leather", "")
    ns.fire("MAIL_SEND_SUCCESS")
    eq(mailed(ns, "Player-1-ALT"), "760/300/760")
    SendMail("Alt", "Nothing", "")                          -- an old draft is not used twice
    ns.fire("MAIL_SEND_SUCCESS")
    eq(#ns.history.transit, 1)
end)

local function asAlt(history)
    world() haul()
    bags = {}
    UnitName = function() return "Alt" end
    guid, purse = "Player-1-ALT", 1000
    local ns = load(nil, nil, history)
    return ns
end

local function letterFrom(from, subject, gold, list, days)
    return { from = from, subject = subject, money = gold or 0, items = list, days = days or 30 }
end

test("a letter moves from transit to the mailbox to the bags", function()
    world() haul()
    clock = 1000000
    local ns = load(nil, nil, others())
    post(ns, "Alt", "Leather", 100, { { 2318, 20 } })
    local history = MilkMoneyHistory
    ns = asAlt(history)
    clock = 1000000 + 600
    eq(mailed(ns, "Player-1-ALT"), "860/400/860")
    seeMail(ns, {})                                         -- not there yet
    eq(mailed(ns, "Player-1-ALT"), "860/400/860")
    clock = 1000000 + 3700
    seeMail(ns, { letterFrom("Tester Last", "Leather", 100, { { 2318, 20 } }) })
    eq(mailed(ns, "Player-1-ALT"), "860/400/0")              -- counted once, now in the box
    eq(shown(ns):match("In mail=[^,]*"), "In mail=8s 60c")
    seeMail(ns, { letterFrom("Tester Last", "Leather", 0, { { 2318, 20 } }) })
    eq(mailed(ns, "Player-1-ALT"), "760/300/0")
    seeMail(ns, {})
    eq(mailed(ns, "Player-1-ALT"), "0/0/0")
end)

test("an older letter with the same subject is not taken for a new one", function()
    world() haul()
    clock = 1000000
    local ns = load(nil, nil, others())
    post(ns, "Alt", "Leather", 100)
    ns = asAlt(MilkMoneyHistory)
    clock = 1000000 + 600
    local old = letterFrom("Tester Last", "Leather", 50, nil, 20)
    seeMail(ns, { old })
    eq(mailed(ns, "Player-1-ALT"), "150/150/100")
    seeMail(ns, { old, letterFrom("Tester Last", "Leather", 100) })
    eq(mailed(ns, "Player-1-ALT"), "150/150/0")
end)

test("two letters alike are told apart by number", function()
    world() haul()
    clock = 1000000
    local ns = load(nil, nil, others())
    post(ns, "Alt", "Gold", 100)
    post(ns, "Alt", "Gold", 100)
    ns = asAlt(MilkMoneyHistory)
    clock = 1000000 + 600
    seeMail(ns, { letterFrom("Tester Last", "Gold", 100) })
    eq(mailed(ns, "Player-1-ALT"), "200/200/100")
end)

test("letters that never show up are given up on", function()
    world() haul()
    clock = 1000000
    local ns = load(nil, nil, others())
    post(ns, "Alt", "Gold", 100)
    post(ns, "Bank", "Gold", 70)
    ns = asAlt(MilkMoneyHistory)
    clock = 1000000 + 3 * 3600
    eq(mailed(ns, "Player-1-ALT"), "100/100/100")
    seeMail(ns, {})
    eq(mailed(ns, "Player-1-ALT"), "0/0/0")
    eq(mailed(ns, "Player-1-BANK"), "70/70/70")              -- its own mailbox has not been opened
    clock = 1000000 + 32 * 86400
    seeMail(ns, {})
    eq(mailed(ns, "Player-1-BANK"), "0/0/0")
end)

test("what lies in the mailbox", function()
    world() haul()
    clock = 1000000
    local ns = load()
    local auction_ = letter("Peacebloom", 1000, 5, 30)
    seeMail(ns, {
        auction_,                                           -- auction gold stays under Auction pending
        letterFrom("Friend", "Hi", 300, { { 2318, 10 }, { 60, 1 } }),   -- quest items don't count
        { from = "Seller", subject = "COD", money = 0, cod = 500, items = { { 2318, 20 } }, days = 3 },
        letterFrom("House", "Auction expired", 0, { { 6450, 4 } }),
    })
    eq(mailed(ns, ns.CharKey()), (300 + 380 + 800) .. "/" .. (300 + 150 + 800) .. "/0")
    eq(ns.Pending(ns.db).mail, 950)
    ns.db.ignored[2318] = "Light Leather"                    -- a kept item in the mail doesn't count either
    ns.fire("MAIL_SHOW") ns.fire("MAIL_INBOX_UPDATE") ns.fire("MAIL_CLOSED")
    eq(mailed(ns, ns.CharKey()), "1100/1100/0")
end)

test("attachments that are still loading are read again", function()
    world() haul()
    local ns = load()
    items[2318] = nil
    inbox = { letterFrom("Friend", "Hi", 0, { { 2318, 10 } }) }
    ns.fire("MAIL_SHOW") ns.fire("MAIL_INBOX_UPDATE")
    eq(mailed(ns, ns.CharKey()), "0/0/0")
    define(2318, "Light Leather", 7, 6, 15)
    timers = {}
    ns.fire("ITEM_DATA_LOAD_RESULT", 2318, true)
    runTimers()                                             -- a moment later, never from inside the news itself
    eq(mailed(ns, ns.CharKey()), "380/150/0")
end)

test("damaged mail data", function()
    world() haul()
    local ns = load(nil, nil, { transit = { 5, { to = "x" }, { to = "a", sentAt = 1, gold = 2, value = 3, vendor = 4 } },
        chars = { ["Player-1-ME"] = { box = { gold = "x" }, group = HORDE } } })
    eq(#ns.history.transit, 1)
    eq(mailed(ns, "Player-1-ME"), "0/0/0")
    eq(mailed(ns, "nobody"), "0/0/0")
    world() haul()
    eq(#load(nil, nil, { transit = 7 }).history.transit, 0)
end)

-- Spending and budget ------------------------------------------------------------------------------

local function ledgerText(ns)
    local entry = ns.LedgerDay(os.date("%Y-%m-%d", time()))
    local out = {}
    for _, kind in ipairs({ "spent", "earned" }) do
        local list = {}
        for cat, copper in pairs(entry[kind]) do list[#list + 1] = cat .. "=" .. copper end
        table.sort(list)
        out[#out + 1] = kind .. ":" .. table.concat(list, ",")
    end
    return table.concat(out, " ")
end

local function pay(ns, delta)
    purse = purse + delta
    ns.fire("PLAYER_MONEY")
end

test("spending is sorted by what was open", function()
    world() haul()
    local ns = load(nil, nil, others())
    repairCost = 300
    ns.fire("MERCHANT_SHOW")
    repairCost = 0
    pay(ns, -300)                                           -- repaired
    pay(ns, -120)                                           -- bought something
    pay(ns, 50)                                             -- sold something
    ns.fire("MERCHANT_CLOSED")
    ns.fire("TRAINER_SHOW") pay(ns, -1000) ns.fire("TRAINER_CLOSED")
    ns.fire("AUCTION_HOUSE_SHOW")
    C_AuctionHouse.PostItem()
    pay(ns, -60)                                            -- deposit
    clock = (clock or 1000000) + 20
    pay(ns, -2500)                                          -- a purchase
    ns.fire("AUCTION_HOUSE_CLOSED")
    ns.fire("TAXIMAP_CLOSED") pay(ns, -90)
    clock = clock + 60
    pay(ns, -7)                                             -- nothing open
    ns.fire("LOOT_OPENED") pay(ns, 33) ns.fire("LOOT_CLOSED")
    eq(ledgerText(ns), "spent:auction=2500,fees=60,other=7,repairs=300,training=1000,travel=90,vendor=120 earned:loot=33,vendor=50")
    clock = nil
end)

test("reasons given before the gold changes", function()
    world() haul()
    local ns = load(nil, nil, others())
    ns.fire("QUEST_TURNED_IN", 1, 500, 1500) pay(ns, 1500)
    TakeTaxiNode(3) pay(ns, -45)
    ns.fire("MERCHANT_SHOW") RepairAllItems() pay(ns, -80) ns.fire("MERCHANT_CLOSED")
    ns.fire("CHAT_MSG_MONEY") pay(ns, 12)
    eq(ledgerText(ns), "spent:repairs=80,travel=45 earned:loot=12,quests=1500")
    clock = 1000000 + 60
    ns.fire("QUEST_TURNED_IN", 1, 500, 99)                  -- a reason that comes to nothing expires
    clock = clock + 10
    pay(ns, 99)
    eq(ledgerText(ns):match("earned:.*"), "earned:loot=12,other=99,quests=1500")
    clock = nil
end)

test("gold from your own characters' mail is no income, even when the letter is gone before the gold arrives", function()
    for _, take in ipairs({ "silent", "TakeInboxMoney", "AutoLootMailItem" }) do
        world() haul()
        local ns = load(nil, nil, others())
        ns.fire("MAIL_SHOW")
        local mine = { from = "Alt Last", subject = "Takings", money = 400, days = 30 }
        local sale = letter("Peacebloom", 1000, 5, 30)
        local gift = { from = "Friend", subject = "Hi", money = 70, days = 30 }
        inbox = { mine, sale, gift }
        ns.fire("MAIL_INBOX_UPDATE")
        -- as a mail addon collects: the call, the mailbox updates without the letter, and only then the gold
        local function collect(entry, money)
            if take ~= "silent" then
                for i, l in ipairs(inbox) do
                    if l == entry then _G[take](i) end
                end
            end
            for i, l in ipairs(inbox) do
                if l == entry then table.remove(inbox, i) break end
            end
            ns.fire("MAIL_INBOX_UPDATE")
            pay(ns, money)
        end
        collect(mine, 400)
        collect(sale, 950)
        collect(gift, 70)
        eq(ledgerText(ns), "spent: earned:auction=950,mail=70", take)
    end
end)

test("a letter this account sent is known by what was sent, whatever name the mailbox shows", function()
    world() haul()
    local ns = load(nil, nil, others())
    -- the alt sent this character 5s: recorded as it was sent
    ns.history.ownGold = { { to = ns.CharKey(), gold = 500, subject = "Takings", t = time() } }
    ns.fire("MAIL_SHOW")
    inbox = { { from = "Alt", subject = "Takings", money = 500, days = 30 },
              { from = "Stranger", subject = "Takings", money = 900, days = 30 } }
    ns.fire("MAIL_INBOX_UPDATE")
    TakeInboxMoney(1) table.remove(inbox, 1) ns.fire("MAIL_INBOX_UPDATE") pay(ns, 500)
    eq(ledgerText(ns), "spent: earned:")
    -- one record answers for one letter: the same again from nowhere is not ours
    inbox = { { from = "Nobody", subject = "Takings", money = 500, days = 30 } }
    ns.fire("MAIL_INBOX_UPDATE")
    TakeInboxMoney(1) inbox = {} ns.fire("MAIL_INBOX_UPDATE") pay(ns, 500)
    eq(ledgerText(ns), "spent: earned:mail=500")
    -- sending gold to your own character records it
    ns.history.ownGold = nil
    outbox = { money = 1000, cod = 0, items = {} }
    SendMail("Alt", "Gold", "")
    ns.fire("MAIL_SEND_SUCCESS")
    eq(#ns.history.ownGold, 1) eq(ns.history.ownGold[1].gold, 1000) eq(ns.history.ownGold[1].to, "Player-1-ALT")
    outbox = { money = 300, cod = 0, items = {} }
    SendMail("Stranger", "Gift", "")
    ns.fire("MAIL_SEND_SUCCESS")
    eq(#ns.history.ownGold, 1)
    -- old records are forgotten, damaged ones dropped
    local again = load(nil, nil, { ownGold = { { to = "x", gold = 1, subject = "a", t = time() - 40 * 86400 }, 5,
        { to = "y", gold = 2, subject = "b", t = time() } } })
    eq(#again.history.ownGold, 1)
end)

test("Stats shows auction takings from the sale letters, past ones too, and never twice", function()
    world() haul()
    clock = 100 * 86400
    local ns = load()
    local function day(ago) return os.date("%Y-%m-%d", clock - ago * 86400) end
    local char = ns.CharData()
    -- two days ago the gold was filed as mail; yesterday it was filed rightly: the sale letters know both
    char.ledger[day(2)] = { earned = { mail = 950, vendor = 100 }, spent = {}, played = 0, xp = 0 }
    char.ledger[day(1)] = { earned = { auction = 400 }, spent = {}, played = 0, xp = 0 }
    ns.RecordSale("a", "Peacebloom", 5, 950, clock - 2 * 86400)
    ns.RecordSale("a", "Light Leather", 2, 400, clock - 86400)
    ns.RecordSale("v", "Junk", 1, 100, clock - 2 * 86400)   -- vendor sales stay with the gold entries
    ns.RecordSale("a", "Silk", 1, 7000, clock - 60 * 86400) -- before any gold entry
    local function auctionOf(o)
        for _, entry in ipairs(ns.GoldSources(o, clock)) do
            if entry.label == "Auction sales" then return entry.copper end
        end
        return 0
    end
    eq(auctionOf({ allChars = false, seconds = 7 * 86400 }), 1350)
    eq(auctionOf({ allChars = false }), 8350)
    local _, sum = ns.GoldSources({ allChars = false }, clock)
    eq(sum, 8450)
    local earned = ns.StatSeries("earned", { allChars = false }, clock)
    eq(earned[#earned][2], 8450)                            -- the chart agrees with the list
    assert(#earned > 60, #earned)                           -- and starts at the first sale
    earned = ns.StatSeries("earned", { allChars = false, seconds = 7 * 86400 }, clock)
    eq(earned[#earned][2], 1450)
    local spent = ns.StatSeries("spent", { allChars = false }, clock)
    eq(spent[#spent][2], 0)
    -- another character's sales count with All only, and only if ticked
    ns.history.chars["Player-1-ALT"] = { samples = {}, ledger = {}, farm = {}, group = ns.CharData().group, include = true,
        sales = { [day(1)] = { Wool = { aq = 1, ac = 60, vq = 0, vc = 0 } } } }
    eq(auctionOf({ allChars = false }), 8350)
    eq(auctionOf({ allChars = true, group = ns.CharData().group }), 8410)
    ns.SetIncluded("Player-1-ALT", false)
    eq(auctionOf({ allChars = true, group = ns.CharData().group }), 8350)
    clock = nil
end)

test("Stats leaves mail out of what was earned, and opens on all time", function()
    world() haul()
    clock = 100 * 86400
    local ns = load()
    ns.CharData().ledger[os.date("%Y-%m-%d", clock - 40 * 86400)] =
        { earned = { auction = 3000, mail = 90000, quests = 100 }, spent = { mail = 50 }, played = 0, xp = 0 }
    local o = { allChars = false }
    ns.RecordSale("a", "Thing", 1, 3000, clock - 40 * 86400)  -- the sale letter behind the auction gold
    local sources, sum = ns.GoldSources(o, clock)
    eq(sum, 3100)
    for _, entry in ipairs(sources) do assert(not entry.label:find("Mail", 1, true), entry.label) end
    local earned = ns.StatSeries("earned", o, clock)
    eq(earned[#earned][2], 3100)
    local spent = ns.StatSeries("spent", o, clock)
    eq(spent[#spent][2], 50)                                -- gold mailed away or paid on delivery is spent
    -- Stats has its own time range, all to begin with; the other pages keep theirs
    ns.OpenWindow("stats")
    eq(ns.db.chart.statsRange, "all") eq(ns.db.chart.range, "month")
    eq(ns.ui.seconds(), nil)
    local listed = false
    for _, f in ipairs(frames) do
        if f.kind == "FontString" and f.text == "Quests" and f.shown ~= false then listed = true end
        assert(f.kind ~= "FontString" or f.text ~= "Mail from others" or f.shown == false)
    end
    assert(listed)
    local function range(label)
        for _, f in ipairs(frames) do
            if f.kind == "Button" and f.text == label and f.scripts.OnClick and f.width == 64 then
                f.scripts.OnClick(f) return
            end
        end
        error("no range " .. label)
    end
    range("Week")
    eq(ns.db.chart.statsRange, "week") eq(ns.db.chart.range, "month")
    ns.OpenWindow("spending")
    eq(ns.ui.seconds(), 30 * 86400)
    range("Day")
    eq(ns.db.chart.range, "day") eq(ns.db.chart.statsRange, "week")
    ns.OpenWindow("stats")
    eq(ns.ui.seconds(), 7 * 86400)                          -- remembered
    clock = nil
end)

test("Overview and Stats count the same earnings: auctions from the sale letters, never mail", function()
    world() haul()
    clock = 100 * 86400
    local ns = load()
    local today = os.date("%Y-%m-%d", clock)
    -- as saved: auction takings and an alt's gold both noted as mail
    ns.CharData().ledger[today] = { earned = { mail = 10555, vendor = 5060, quests = 100 }, spent = { repairs = 200, mail = 30 }, played = 3600, xp = 0 }
    ns.RecordSale("a", "Medium Leather", 60, 8000, clock)
    local stored = ns.CharData().ledger[today]
    local o = { allChars = false, seconds = 86400 }
    local totals = ns.LedgerTotals(ns.Ledgers(false), 86400, clock)
    eq(totals.earned.auction, 8000) eq(totals.earned.mail, nil) eq(totals.earnedTotal, 13160)
    eq(totals.spentTotal, 230) eq(totals.net, 12930)        -- gold mailed away is still spent
    local d = ns.OverviewData(o, clock)
    eq(d.today.earnedTotal, 13160) eq(d.range.earnedTotal, 13160)
    eq(d.days[#d.days].earned, 13160)
    eq(d.records.bestDay.net, 12930)
    local _, sum = ns.GoldSources(o, clock)
    eq(sum, 13160)
    local list = ns.Slices(totals.earned, ns.earnCategories)
    eq(list[1].label .. "," .. list[2].label .. "," .. list[3].label, "Auction sales,Vendor sales,Quests")
    for _, category in ipairs(ns.earnCategories) do assert(category.key ~= "mail") end
    -- what is stored is as it was
    eq(ns.CharData().ledger[today], stored) eq(stored.earned.mail, 10555) eq(stored.earned.auction, nil)
    clock = nil
end)

test("what is taken from the mail stops counting once it arrives, though the mailbox never says it changed", function()
    world() haul()
    TakeInboxItem = function() end
    local carried = {}
    C_Item.GetItemCount = function(id) return carried[id] or 0 end
    clock = 1000000
    local ns = load()
    local function box() local b = ns.CharData().box return b.value, b.gold end
    local function letters()
        return {
            { subject = "Stacks", money = 0, days = 30, items = { { 2318, 10 }, { 2318, 10 } } },
            { subject = "Herb", money = 700, days = 30, items = { { 2447, 1 } } },
            letter("Light Leather", 1000, 10, 30),
        }
    end
    inbox = letters()
    ns.fire("MAIL_SHOW") ns.fire("MAIL_INBOX_UPDATE") runTimers()
    local full, gold = box()
    assert(full > 0) eq(gold, 700) eq(ns.char.mail, 950)
    local stack = ns.CharData().box.items[2318].value / 2
    -- asked for, not yet arrived: still in the mail
    TakeInboxItem(1, 1) TakeInboxItem(1, 2)
    ns.fire("BAG_UPDATE_DELAYED")
    eq(box(), full)
    ns.fire("MAIL_CLOSED")                                  -- shut before the game says anything
    carried[2318] = 10                                      -- one arrives
    ns.fire("BAG_UPDATE_DELAYED")
    eq(box(), full - stack)
    carried[2318] = 20                                      -- and the other
    ns.fire("BAG_UPDATE_DELAYED")
    eq(box(), full - 2 * stack)
    ns.fire("BAG_UPDATE_DELAYED")                           -- nothing comes off twice
    eq(box(), full - 2 * stack)
    -- a whole letter, gold and all
    AutoLootMailItem(2)
    carried[2447] = 1
    ns.fire("BAG_UPDATE_DELAYED")
    pay(ns, 700)
    local value, left = box()
    eq(value, 0) eq(left, 0) eq(ns.char.mail, 950)
    -- auction gold
    TakeInboxMoney(3) pay(ns, 950)
    eq(ns.char.mail, 0)
    -- a look at the mailbox that already leaves it out: nothing more comes off
    carried = {}
    inbox = letters()
    ns.fire("MAIL_SHOW") ns.fire("MAIL_INBOX_UPDATE") runTimers()
    TakeInboxItem(1, 2)
    inbox = { { subject = "Stacks", money = 0, days = 30, items = { { 2318, 10 } } } }
    ns.fire("MAIL_INBOX_UPDATE") runTimers()
    local after = box()
    carried[2318] = 10
    ns.fire("BAG_UPDATE_DELAYED")
    eq(box(), after)
    -- and one the game refuses never comes off, whatever arrives much later
    TakeInboxItem(1, 1)
    clock = clock + 60
    carried[2318] = 99
    ns.fire("BAG_UPDATE_DELAYED")
    eq(box(), after)
    clock = nil
end)

test("mail: gold between your own characters is neither earned nor spent", function()
    world() haul()
    local ns = load(nil, nil, others())
    ns.fire("MAIL_SHOW")
    outbox = { money = 1000, cod = 0, items = {} }
    SendMail("Alt", "Gold", "")
    pay(ns, -1030)
    outbox = { money = 200, cod = 0, items = {} }
    SendMail("Stranger", "Gift", "")
    pay(ns, -230)
    inbox = { { from = "Alt Last", subject = "Back", money = 400, days = 30 }, letter("Peacebloom", 1000, 5, 30),
              { from = "Friend", subject = "Hi", money = 70, days = 30 } }
    ns.fire("MAIL_INBOX_UPDATE")
    pay(ns, 400) pay(ns, 950) pay(ns, 70) pay(ns, -500)
    ns.fire("MAIL_CLOSED")
    eq(ledgerText(ns), "spent:fees=60,mail=700 earned:auction=950,mail=70")
end)

test("today and this session follow net worth: unsold things count, not just coin", function()
    world() haul()
    clock = 1000000
    local ns = load()
    local function line(label)
        for _, l in ipairs(ns.Lines(ns.db, ns.result)) do
            if l.label == label then return strip(ns.LineValue(l)) .. " " .. l.status end
        end
    end
    eq(line("This session"), "+0c even")                    -- just logged in: nothing settled yet
    clock = clock + 30
    ns.Refresh()
    eq(line("This session"), "+0c even") eq(line("Today"), "+0c even")
    -- loot lands in the bags: worth more at once, with no coin changing hands
    put(0, 4, 6450, 4)                                      -- 8s at a vendor
    ns.Refresh()
    eq(line("This session"), "+8s good") eq(line("Today"), "+8s good")
    -- selling it at a vendor for that moves nothing
    bags[0][4] = nil
    purse = purse + 800
    ns.Refresh()
    eq(line("This session"), "+8s good")
    -- spending is a loss
    purse = purse - 1000
    ns.Refresh()
    eq(line("This session"), "-2s critical") eq(line("Today"), "-2s critical")
    -- while items load, the last figure stands instead of a false loss
    local kept = bags[1][1]
    bags[1][1] = nil
    ns.result.pending = 1
    eq(line("This session"), "-2s critical")
    bags[1][1] = kept
    ns.db.record = false                                    -- counted with history off too
    purse = purse + 600
    ns.Refresh()
    eq(line("This session"), "+4s good") eq(line("Today"), "+4s good")
    ns.db.panelSession = false
    eq(line("This session"), nil)
    clock = nil
end)

test("keeping an item is no loss: it comes out of the starting figures too", function()
    world() haul()
    clock = 1000000
    local ns = load()
    local function look(seconds)
        clock = clock + (seconds or 600)
        ns.Refresh()
    end
    local function nets()
        return ns.NetChange("today", false), ns.NetChange("session", false)
    end
    local function recorded()
        local out = {}
        for _, s in ipairs(ns.CharData().samples) do out[#out + 1] = s[3] end
        return table.concat(out, ",")
    end
    local function week()
        return ns.OverviewData({ allChars = false, group = ns.CharData().group, seconds = 7 * 86400 }, clock)
    end
    look(30)
    local start = ns.Sum(ns.OwnAmounts())
    look()
    local before = recorded()
    clock = clock + 600                                     -- past that five-minute point of the chart
    ns.Place(2318, link(2318), "keep")                      -- there since the start of the day and the session
    look()
    local kept = ns.Sum(ns.OwnAmounts())
    assert(kept < start)
    local today, session = nets()
    eq(today, 0) eq(session, 0)
    eq(recorded():sub(1, #before), before)                  -- it was worth that then: what was recorded stays
    local d = week()
    eq(d.worthChange, 0)                                    -- and the longer change leaves it aside too
    local marks = {}
    for _, list in pairs(d.marks) do for _, m in ipairs(list) do marks[#marks + 1] = m end end
    eq(#marks, 1) eq(marks[1].sign, -1) eq(marks[1].copper, start - kept) eq(marks[1].n, 30)
    local entry = ns.history.log[#ns.history.log]
    eq(entry.kind, "value") eq(entry.text, "Left out of the total: Light Leather x30") eq(entry.copper, start - kept)
    ns.Place(2318, link(2318), "auto")                      -- counted again: no gain
    look()
    eq(ns.Sum(ns.OwnAmounts()), start)
    today, session = nets()
    eq(today, 0) eq(session, 0)
    eq(week().worthChange, 0)
    eq(ns.history.log[#ns.history.log].text, "Counted again: Light Leather x30")
    -- looted after the start: keeping it takes back the gain, and only that
    put(0, 4, 6450, 4)                                      -- 8s at a vendor
    look()
    today, session = nets()
    eq(today, 800) eq(session, 800)
    bags[0][4] = nil
    put(0, 4, 2447, 5)                                      -- looted: more of what was there from the start
    purse = purse
    look()
    local gained = ns.NetChange("today", false)
    assert(gained > 0)
    ns.Place(2447, link(2447), "keep")                      -- both the old stack and the new one
    look()
    today, session = nets()
    eq(today, 0) eq(session, 0)
    -- spending still shows as spending, and loot of a kept item changes nothing
    purse = purse - 100
    put(0, 5, 2447, 5)
    look()
    today, session = nets()
    eq(today, -100) eq(session, -100)
    clock = nil
end)

test("what another character chose to keep is no loss at the next login", function()
    world() haul()
    clock = 1000000
    local ns = load()
    clock = clock + 30
    ns.Refresh()
    local saved, char = ns.history, MilkMoneyCharDB
    ns.db.ignored[2318] = "Light Leather"                   -- chosen elsewhere, while this one was away
    local db = ns.db
    clock = clock + 86400
    local again = load(db, nil, saved)
    clock = clock + 30
    again.Refresh()
    eq(again.NetChange("today", false), 0)
    eq(again.NetChange("session", false), 0)
    clock = nil
end)

test("keeping before a reload has settled is no loss", function()
    world() haul()
    clock = 1000000
    local ns = load()
    local char = MilkMoneyCharDB
    ns.fire("PLAYER_ENTERING_WORLD", true, false)
    clock = clock + 30
    ns.Refresh()
    ns.db.ignored[2318] = "Light Leather"
    local again = load(ns.db, char, ns.history)
    again.fire("PLAYER_ENTERING_WORLD", false, true)
    clock = clock + 30
    again.Refresh()
    eq(again.NetChange("session", false), 0)
    eq(again.NetChange("today", false), 0)
    clock = nil
end)

test("today starts where yesterday ended, is kept through a relog, and alts' mail is no loss", function()
    world() haul()
    clock = 1000000
    local ns = load(nil, nil, others())
    local worth = ns.Sum(ns.OwnAmounts())
    ns.CharData().samples = { { clock - 2 * 86400, 0, worth - 9000, 0 }, { clock - 86400, 0, worth - 500, 0 } }
    clock = clock + 30
    ns.Refresh()
    eq(ns.NetChange("today", false), 500)                   -- against the last of yesterday
    eq(ns.NetChange("session", false), 0)
    eq(ns.CharData().dayBase.total, worth - 500)
    local saved = ns.history
    eq(saved.today, nil)                                    -- worked out from what is saved anyway, a first load too
    local again = load(nil, nil, saved)
    eq(again.NetChange("today", false), 500)                -- at once, before this login has settled: not 0
    eq(again.NetChange("session", false), 0)
    clock = clock + 30
    again.Refresh()
    eq(again.NetChange("today", false), 500)                -- still against the same start
    -- while items load on a later login, the kept figure stands too
    local third = load(nil, nil, saved)
    third.Refresh()
    third.result.pending = 1
    eq(third.NetChange("today", false), 500)
    -- but yesterday's figure is not today's
    local midnight = clock
    clock = clock + 86400
    eq(load(nil, nil, saved).NetChange("today", false), 0)
    clock = midnight
    again = load(nil, nil, saved)
    clock = clock + 30
    again.Refresh()
    -- gold leaves for an alt of the group: the alt has it, so together nothing changed
    local group = again.CharData().group
    local before = again.NetChange("session", true, group)
    purse = purse - 1000
    again.history.chars["Player-1-ALT"].now.gold = again.history.chars["Player-1-ALT"].now.gold + 1000
    again.Refresh()
    eq(again.NetChange("session", true, group), before)
    eq(again.NetChange("session", false), -1000)
    -- a new day starts from where the old one ended
    clock = clock + 86400
    again.Refresh()
    eq(again.NetChange("today", false), 0)
    clock = nil
end)

test("a /reload carries the session on; logging in starts a new one", function()
    world() haul()
    clock = 1000000
    local ns = load()
    local char = MilkMoneyCharDB
    ns.fire("PLAYER_ENTERING_WORLD", true, false)
    clock = clock + 30
    ns.Refresh()
    clock = clock + 600
    purse = purse + 500
    ns.Refresh()
    eq(ns.NetChange("session", false), 500)
    ns.fire("PLAYER_ENTERING_WORLD", false, false)          -- a loading screen changes nothing
    eq(ns.NetChange("session", false), 500)
    -- reload: the figures stand at once, and go on from the same start once settled
    local again = load(nil, char, ns.history)
    again.fire("PLAYER_ENTERING_WORLD", false, true)
    eq(again.NetChange("session", false), 500)
    clock = clock + 600
    purse = purse + 100
    again.Refresh()
    eq(again.NetChange("session", false), 600)
    -- reload twice in a row, the second before the first has settled
    local twice = load(nil, char, again.history)
    twice.fire("PLAYER_ENTERING_WORLD", false, true)
    twice = load(nil, char, again.history)
    twice.fire("PLAYER_ENTERING_WORLD", false, true)
    eq(twice.NetChange("session", false), 600)
    -- logging in starts afresh, also when reloaded again before that has settled
    local fresh = load(nil, char, again.history)
    fresh.fire("PLAYER_ENTERING_WORLD", true, false)
    eq(fresh.NetChange("session", false), 0)
    local early = load(nil, char, again.history)
    early.fire("PLAYER_ENTERING_WORLD", false, true)
    clock = clock + 30
    early.Refresh()
    eq(early.NetChange("session", false), 0)
    -- damaged data is ignored
    char.session = { base = 5 }
    local broken = load(nil, char, again.history)
    broken.fire("PLAYER_ENTERING_WORLD", false, true)
    eq(broken.NetChange("session", false), 0)
    clock = nil
end)

test("this dungeon: counted inside and for 5 minutes after, under this session", function()
    world() haul()
    clock = 1000000
    local inside, name = false, "The Deadmines"
    IsInInstance = function() return inside, inside and "party" or "none" end
    GetInstanceInfo = function() return name, "party" end
    local ns = load()
    local char = MilkMoneyCharDB
    local function enter(n, isIn, isLogin, isReload)
        inside = isIn
        n.fire("PLAYER_ENTERING_WORLD", isLogin or false, isReload or false)
    end
    local function labels(n)
        local out = {}
        for _, line in ipairs(n.Lines(n.db, n.result)) do
            if line.budget then out[#out + 1] = line.label end
        end
        return table.concat(out, ", ")
    end
    local function gain(n, copper)
        clock = clock + 60
        purse = purse + copper
        n.Refresh()
    end
    enter(ns, false, true)
    clock = clock + 30
    ns.Refresh()
    gain(ns, 1000)                                          -- before the dungeon
    eq(labels(ns), "Today, This session")
    enter(ns, true)
    eq(labels(ns), "Today, This session, This dungeon")
    eq(ns.NetChange("dungeon", false), 0)
    gain(ns, 500)
    eq(ns.NetChange("dungeon", false), 500)
    eq(ns.NetChange("session", false), 1500)
    -- just after leaving it still counts
    enter(ns, false)
    clock = clock + 200
    gain(ns, 100)                                           -- 260 seconds after
    eq(labels(ns), "Today, This session, Last dungeon")
    eq(ns.NetChange("dungeon", false), 600)
    -- back into the same one in time: it carries on, and the 5 minutes start again at the next way out
    enter(ns, true)
    eq(labels(ns), "Today, This session, This dungeon")
    clock = clock + 900
    gain(ns, 50)
    eq(ns.NetChange("dungeon", false), 650)
    enter(ns, false)
    clock = clock + 301
    eq(labels(ns), "Today, This session")
    eq(ns.Dungeon(), nil) eq(char.dungeon, nil)
    -- going in again starts over
    enter(ns, true)
    eq(ns.NetChange("dungeon", false), 0)
    gain(ns, 70)
    -- a /reload carries it on
    local again = load(nil, char, ns.history)
    enter(again, true, false, true)
    clock = clock + 30
    again.Refresh()
    eq(again.NetChange("dungeon", false), 70)
    -- another dungeon starts over, even straight from the last
    name = "Ragefire Chasm"
    enter(again, true)
    eq(again.NetChange("dungeon", false), 0)
    -- turned off in the settings
    again.db.panelDungeon = false
    eq(labels(again), "Today, This session")
    again.db.panelDungeon = true
    -- logging in starts afresh; logging in inside one counts from the first settled look
    local fresh = load(nil, char, again.history)
    enter(fresh, true, true)
    eq(fresh.NetChange("dungeon", false), 0)
    clock = clock + 30
    fresh.Refresh()
    gain(fresh, 40)
    eq(fresh.NetChange("dungeon", false), 40)
    -- a raid is no dungeon
    enter(fresh, false)
    clock = clock + 400
    IsInInstance = function() return true, "raid" end
    fresh.fire("PLAYER_ENTERING_WORLD", false, false)
    eq(fresh.Dungeon(), nil)
    IsInInstance, GetInstanceInfo, clock = nil, nil, nil
end)

test("nothing is booked when recording is off, and the first gold seen is not income", function()
    world() haul()
    local ns = load()
    ns.db.record = false
    pay(ns, -500)
    ns.db.record = true
    eq(ledgerText(ns), "spent: earned:")
end)

test("play time and experience", function()
    world() haul()
    clock = 1000000
    local ns = load()
    clock = clock + 60 ns.TickPlayed()
    clock = clock + 3600 ns.TickPlayed()                       -- a long gap counts as 90 seconds
    local day = ns.LedgerDay(os.date("%Y-%m-%d", clock))
    eq(day.played, 150)
    xp = 1000 ns.fire("PLAYER_XP_UPDATE")
    level, xp, xpMax = 21, 200, 25200 ns.fire("PLAYER_LEVEL_UP")   -- 23200 - 1000 + 200
    eq(day.xp, 1000 + 22400)
    eq(ns.CharData().level, 21)
    clock = nil
end)

test("totals and per hour", function()
    world()
    local ns = load()
    local a = { ["2026-01-10"] = { spent = { repairs = 100 }, earned = { loot = 4000 }, played = 3600, xp = 9000 },
                ["2026-01-04"] = { spent = { fees = 1 }, earned = {}, played = 0, xp = 0 },     -- six days before: in the week
                ["2026-01-03"] = { spent = { fees = 1000 }, earned = {}, played = 0, xp = 0 },  -- seven days before: not
                ["2026-01-01"] = { spent = { vendor = 50 }, earned = {}, played = 1800, xp = 0 } }
    local b = { ["2026-01-10"] = { spent = { repairs = 1 }, earned = {}, played = 0, xp = 0 } }
    local now = os.time({ year = 2026, month = 1, day = 10, hour = 12 })
    local week = ns.LedgerTotals({ a, b }, 7 * 86400, now)
    eq(week.spentTotal, 102) eq(week.earnedTotal, 4000) eq(week.net, 3898) eq(week.perHour, 3898) eq(week.xpPerHour, 9000)
    local all = ns.LedgerTotals({ a }, nil, now)
    eq(all.spent.vendor, 50) eq(all.played, 5400)
    eq(ns.LedgerTotals({ { ["2026-01-10"] = { spent = {}, earned = {}, played = 10, xp = 5 } } }, nil, now).perHour, nil)
end)

local GOLDC = 10000

local function budgetWorld()
    world() haul()
    clock = 1000000
    local ns = load(nil, nil, others())
    -- this character: 1g 23s 45c; Alt: 10g. 21 levels to go at 20000 experience and 1 gold an hour
    ns.CharData().ledger[os.date("%Y-%m-%d", clock)] = { spent = {}, earned = { loot = GOLDC }, played = 3600, xp = 20000 }
    return ns
end

test("slices of the ring", function()
    world()
    local ns = load()
    local list, sum = ns.Slices({ repairs = 300, vendor = 0, fees = 100, other = 600 }, ns.spendCategories)
    eq(sum, 1000) eq(#list, 3)
    -- largest first, clockwise from the top: other 0-216 degrees, repairs to 324, fees to 360
    eq(list[1].key .. "," .. list[2].key .. "," .. list[3].key, "other,repairs,fees")
    eq(list[1].from, 0) eq(math.floor(list[1].to + 0.5), 216) eq(math.floor(list[3].to + 0.5), 360)
    eq(ns.SliceAt(list, 0, 80).key, "other")                -- straight up
    eq(ns.SliceAt(list, 69, -40).key, "other")              -- 120 degrees
    eq(ns.SliceAt(list, -80, 0).key, "repairs")             -- to the left: 270 degrees
    eq(ns.SliceAt(list, -20, 77).key, "fees")               -- 345 degrees
    -- a category keeps its color wherever it stands
    local alone = ns.Slices({ repairs = 1 }, ns.spendCategories)
    eq(list[2].color, alone[1].color)
    eq(ns.SliceAt(list, 0, 10), nil)                        -- the hole in the middle
    eq(ns.SliceAt(list, 0, 200), nil)
    eq(#ns.Slices({}, ns.spendCategories), 0)
end)

test("the spending page", function()
    world() haul()
    clock = 1000000
    local ns = load(nil, nil, others())
    ns.CharData().ledger[os.date("%Y-%m-%d", clock)] = { spent = { repairs = 300, travel = 100 }, earned = { loot = 900 }, played = 7200, xp = 4000 }
    ns.OpenWindow("spending")
    local function texts()
        local out = {}
        for _, f in ipairs(frames) do if f.kind == "FontString" and f.shown ~= false and f.text then out[#out + 1] = strip(f.text) end end
        return table.concat(out, "|")
    end
    local all = texts()
    assert(not all:find("Earned 9s, spent", 1, true) and not all:find("an hour, experience", 1, true), all)  -- no line of totals
    assert(not all:find("Per hour means per hour played", 1, true), all)       -- nor a note along the foot
    assert(all:find("Repairs|3s|75%%"), all)
    local lines = 0
    for _, f in ipairs(frames) do if f.kind == "Line" and f.shown and f.thickness ~= 2 and f.color then lines = lines + 1 end end
    assert(lines > 340 and lines < 360, lines)              -- a ring with gaps between slices
    for _, f in ipairs(frames) do  -- spending only: no Spent and Earned tabs, and nothing earned in the ring
        assert(not (f.kind == "Button" and f.shown ~= false and (f.text == "Earned" or f.text == "Spent")))
    end
    assert(not texts():find("Loot|9s", 1, true), texts())
    for _, f in ipairs(frames) do
        if f.width == 208 and f.scripts.OnEnter then
            f.scripts.OnEnter(f)
            cursorX = 104
            f.scripts.OnUpdate(f)
            f.scripts.OnLeave(f)
        end
    end
    ns.CharData().ledger = {}
    ns.RefreshWindow()
    assert(texts():find("Nothing recorded for this time yet"))
    clock = nil
end)

test("the panel shows today in colour", function()
    local ns = budgetWorld()
    for _, c in ipairs(ns.CharacterList(ns.CharData().group)) do
        if not c.own then ns.history.chars[c.key].samples = { { 900000, 0, c.total, 0 } } end   -- as the game saves them
    end
    clock = clock + 30
    ns.Refresh()
    purse = purse + GOLDC                                   -- 1 gold more than the day began with
    ns.Refresh()
    local lines = {}
    for _, l in ipairs(ns.Lines(ns.db, ns.result)) do
        if l.budget then lines[#lines + 1] = l.label .. " " .. strip(ns.LineValue(l)) .. " " .. tostring(l.status) end
    end
    eq(table.concat(lines, "; "), "Today +1g good; This session +1g good")
    ns.UpdateDisplay(ns.result)
    local dots = 0
    for _, f in ipairs(frames) do if f.kind == "Texture" and f.shown and f.width == 6 and f.color then dots = dots + 1 end end
    eq(dots, 2)
    purse = purse - GOLDC - 500
    ns.Refresh()
    for _, l in ipairs(ns.Lines(ns.db, ns.result)) do if l.label == "Today" then eq(strip(ns.LineValue(l)), "-5s") eq(l.status, "critical") end end
    ns.db.panelToday, ns.db.panelSession = false, false
    for _, l in ipairs(ns.Lines(ns.db, ns.result)) do assert(not l.budget, l.label) end
    clock = nil
end)
test("damaged ledgers are repaired, and old budget data is left alone", function()
    world() haul()
    local old = { buckets = { { id = 1, name = "Mount", target = 10, saved = 2 } } }
    local ns = load(nil, nil, { budgets = { [HORDE] = old },
        chars = { ["Player-1-ME"] = { ledger = { day = 5, ["2026-01-01"] = { spent = {}, earned = {}, played = "x" } } } } })
    eq(ns.CharData().ledger.day, nil) eq(ns.CharData().ledger["2026-01-01"].played, 0)
    eq(ns.history.budgets[HORDE], old)                      -- kept as it was, in case it comes back
end)
test("the public interface for other addons", function()
    world() haul()
    define(70, "Bound Sword", 2, 7, 500, 2, 1)
    local ns = load()
    eq(table.concat({ MilkMoney.Where(link(2318), 2318, 20) }, " "), "auction 760 leather")
    eq(table.concat({ MilkMoney.Where(link(6450), 6450, 4) }, " "), "vendor 800 bandage")
    eq(MilkMoney.Where(link(2318), 2318, 20, true), "vendor")   -- bound: a vendor only
    eq(MilkMoney.Where(link(70), 70, 1), "vendor")
    eq(MilkMoney.Where(link(60), 60, 1), nil)                -- quest items are switched off
    eq(MilkMoney.Where(link(9999), 9999, 1), nil)            -- still loading
    eq(MilkMoney.Where(nil), nil)
    ns.db.ignored[2318] = "Light Leather"
    eq(MilkMoney.Where(link(2318), 2318, 20), nil)
    local calls = 0
    MilkMoney.OnChange(function() calls = calls + 1 end)
    MilkMoney.OnChange(function() error("a broken listener") end)
    MilkMoney.OnChange("not a function")
    local caught
    geterrorhandler = function() return function(e) caught = e end end
    ns.Refresh()
    eq(calls, 1)
    assert(tostring(caught):find("a broken listener"))
end)

test("an auction must earn a set amount more than a vendor", function()
    world()
    local ns = load()
    local s = ns.db
    s.minGain = 2000
    -- 20 leather: 760 at auction against 300 at a vendor is only 4s 60c more
    eq(select(2, ns.StackValue({ count = 20, vendor = 15, auction = 40 }, s)), "vendor")
    eq((ns.StackValue({ count = 20, vendor = 15, auction = 40 }, s)), 300)
    -- the whole stack counts: 100 of them earn 23s more
    eq(select(2, ns.StackValue({ count = 100, vendor = 15, auction = 40 }, s)), "auction")
    s.minGain = 2300
    eq(select(2, ns.StackValue({ count = 100, vendor = 15, auction = 40 }, s)), "auction")   -- exactly enough
    s.minGain = 2301
    eq(select(2, ns.StackValue({ count = 100, vendor = 15, auction = 40 }, s)), "vendor")
    -- what no vendor buys still goes to the auction house
    eq(select(2, ns.StackValue({ count = 1, vendor = 0, auction = 500 }, s)), "auction")
    s.mode = "auction"                                      -- auction first also respects it
    eq(select(2, ns.StackValue({ count = 1, vendor = 400, auction = 405 }, s)), "vendor")
    s.minGain = 0
    eq(select(2, ns.StackValue({ count = 1, vendor = 400, auction = 405 }, s)), "auction")
end)

test("the gain setting and the bags plugin agree", function()
    world() haul()
    local ns = load()
    eq(MilkMoney.Where(link(2318), 2318, 20), "auction")
    ns.db.minGain = 2000
    ns.Refresh()
    eq(MilkMoney.Where(link(2318), 2318, 20), "vendor")
    -- each stack is weighed whole: neither leather stack nor the herbs earn 20s more at auction
    eq(shown(ns):match("To vendor=[^,]*"), "To vendor=13s 56c")
    eq(shown(ns):match("To auction=[^,]*"), "To auction=0c")
    eq(ns.GainStep(1999), 6) eq(ns.GAIN_STEPS[ns.GainStep(1999)], 2000)
    eq(ns.GainText(0), "any amount") eq(strip(ns.GainText(2000)), "20s")
end)

test("the threshold's steps, and a kept item is left alone by the bags plugin", function()
    world() haul()
    local ns = load()
    -- the threshold lives in the settings now; its steps still read well
    eq(ns.GainText(0), "any amount") eq(strip(ns.GainText(2000)), "20s")
    eq(ns.GAIN_STEPS[ns.GainStep(1900)], 2000)
    -- a kept item is not counted, and the bags plugin leaves it alone
    ns.Ignore(2318, link(2318))
    eq(shown(ns):match("To auction=[^,]*"), "To auction=2s 85c")
    eq(MilkMoney.Where(link(2318), 2318, 20), nil)
end)

test("the panel's shortcuts to the menu's pages", function()
    world() haul()
    local ns = load()
    local dock = {}
    for _, f in ipairs(frames) do if f.kind == "Button" and f.page and f.parent == ns.frame then dock[#dock + 1] = f end end
    local keys = {}
    for _, b in ipairs(dock) do keys[#keys + 1] = b.page.key end
    -- every page once, Characters among them, with Items last: at the right, and no second shortcut to its view
    eq(table.concat(keys, ","), "overview,stats,farm,mobs,loot,spending,sellers,characters,sell")
    assert(dock[#dock].point[4] > dock[#dock - 1].point[4])
    for _, b in ipairs(dock) do
        eq(b.shown, true)
        b.scripts.OnClick(b)
        eq(MilkMoneyWindow.shown, true) eq(ns.db.chart.tab, b.page.key)
        b.scripts.OnEnter(b) b.scripts.OnLeave(b)
    end
    -- the To sell shortcut counts the stacks to sell
    local sell, keep
    for _, b in ipairs(dock) do
        if b.page.key == "sell" then sell = b end
        if b.page.key == "sell" then keep = b end           -- the Items page takes dropped items
    end
    eq(sell.badgeText.shown, true) eq(sell.badgeText.text, tostring(#ns.result.items))
    -- an item dropped on Items is kept, and drops back into the bags
    local cleared = 0
    ClearCursor = function() cleared = cleared + 1 end
    GetCursorInfo = function() return "item", 6450, link(6450) end
    MilkMoneyWindow:Hide()
    keep.scripts.OnReceiveDrag(keep)
    eq(ns.db.ignored[6450], "Silk Bandage")
    eq(cleared, 1)
    eq(MilkMoneyWindow.shown, false)                        -- dropping keeps; it doesn't open the menu
    eq(shown(ns):match("To vendor=[^,]*"), "To vendor=56c")
    GetCursorInfo = function() end
    keep.scripts.OnClick(keep)                              -- empty-handed, it opens the Items page
    eq(MilkMoneyWindow.shown, true) eq(ns.db.chart.tab, "sell")
    -- the panel is wide enough for them all
    assert(ns.frame.width >= #dock * 16, ns.frame.width)
    ns.db.panelButton = false
    ns.ApplySettings()
    eq(keep.shown, false)
    SlashCmdList.MILKMONEY("count " .. link(6450))
    eq(ns.db.ignored[6450], nil)
end)

test("the gain slider in the settings", function()
    world() haul()
    local ns = load()
    local slider
    for _, f in ipairs(frames) do
        if f.kind == "Slider" then
            f:SetValue(6)
            if ns.db.minGain == 2000 then slider = f break end
            f:SetValue(1)
        end
    end
    assert(slider, "a slider sets the gain")
    slider:SetValue(13)
    eq(ns.db.minGain, 100000)
    slider:SetValue(1)
    eq(ns.db.minGain, 0)
end)

-- Pop-ups ------------------------------------------------------------------------------------------

local function toastText()
    local f = MilkMoneyToast
    if f and f.shown then return strip(f.title.text) .. " | " .. strip(f.text.text) end
end

local function afterLogin()
    world() haul()
    clock = 1000000
    local ns = load()
    clock = clock + 30
    ns.Refresh()                                            -- the first look after settling
    return ns
end

test("a valuable pickup is celebrated", function()
    local ns = afterLogin()
    eq(toastText(), nil)
    define(80, "Black Lotus", 7, 9, 0, 1)
    put(2, 1, 80, 1)
    auctionator({ [2318] = 40, [2447] = 60, [80] = 30000 })
    ns.Refresh()
    eq(toastText(), "Nice find! 2g 85s | |Hitem:80::::|h[Black Lotus]|h")
    eq(#played, 1)
    put(0, 3, 2447, 10)                                     -- 5 more peacebloom: 2s 85c, too little
    ns.Refresh()
    eq(#ns.ToastQueue(), 0)
    clock = nil
end)

test("pickups only count when they were found", function()
    local ns = afterLogin()
    define(80, "Black Lotus", 7, 9, 0, 1)
    auctionator({ [80] = 30000 })
    ns.fire("MERCHANT_SHOW")                                -- bought, not found
    put(2, 1, 80, 1) ns.Refresh()
    ns.fire("MERCHANT_CLOSED")
    eq(toastText(), nil)
    ns.fire("MAIL_SHOW") put(2, 2, 80, 1) ns.Refresh() ns.fire("MAIL_CLOSED")
    ns.fire("BANKFRAME_OPENED") put(2, 3, 80, 1) ns.Refresh() ns.fire("BANKFRAME_CLOSED")
    ns.fire("TRADE_SKILL_SHOW") put(2, 4, 80, 1) ns.Refresh() ns.fire("TRADE_SKILL_CLOSE")
    eq(toastText(), nil)
    bags[0][1], bags[0][8] = nil, bags[0][1]                -- moved within the bags
    ns.Refresh()
    eq(toastText(), nil)
    ns.db.toastPickup = false
    put(2, 5, 80, 1) ns.Refresh()
    eq(toastText(), nil)
    clock = nil
end)

test("nothing is celebrated just after login, or when an item only finishes loading", function()
    world() haul()
    clock = 1000000
    define(80, "Black Lotus", 7, 9, 0, 1)
    auctionator({ [80] = 30000 })
    local ns = load()
    put(2, 1, 80, 1) ns.Refresh()                           -- still settling
    eq(toastText(), nil)
    clock = clock + 30
    items[81] = nil
    put(2, 2, 81, 1) ns.Refresh()                           -- arrives while its data loads
    define(81, "Arcanite", 7, 7, 0, 1)
    auctionator({ [80] = 30000, [81] = 30000 })
    ns.Refresh()                                            -- loaded: not a pickup
    eq(toastText(), nil)
    clock = nil
end)

test("looted gold is celebrated, other gold is not", function()
    local ns = afterLogin()
    ns.fire("LOOT_OPENED") pay(ns, 9000) ns.fire("LOOT_CLOSED")
    eq(toastText(), nil)
    ns.fire("LOOT_OPENED") pay(ns, 12000) ns.fire("LOOT_CLOSED")
    eq(toastText(), "Nice find! 1g 20s | Gold looted")
    ns.NextToast()
    ns.fire("QUEST_TURNED_IN", 1, 0, 50000) pay(ns, 50000)
    eq(toastText(), nil)
    clock = nil
end)

test("pop-ups wait their turn, hold under the pointer, then fade", function()
    world()
    local ns = load()
    ns.Toast({ title = "One" }) ns.Toast({ title = "Two" })
    eq(toastText(), "One | ")
    local f = MilkMoneyToast
    f.mouseOver = true
    f.scripts.OnUpdate(f, 10)
    eq(toastText(), "One | ")                               -- held
    f.mouseOver = false
    f.scripts.OnUpdate(f, 5.5)
    eq(f.alpha, 0.5)
    f.scripts.OnUpdate(f, 1)
    eq(toastText(), "Two | ")
    f.scripts.OnClick(f)
    eq(toastText(), nil)
    ns.db.toastSound = false
    ns.Toast({ title = "Quiet", sound = 5 })
    eq(#played, 0)
    f:SetPoint("TOP", UIParent, "TOP", 10.4, -99.6)
    f.scripts.OnDragStop(f)
    eq(table.concat(ns.db.toastPoint, ","), "TOP,TOP,10,-100")
end)

test("a pop-up when there is no price addon, once a day", function()
    local ns = afterLogin()
    Auctionator, TSM_API, AucAdvanced = nil, nil, nil
    ns.Refresh()
    local function login(isLogin)
        ns.fire("PLAYER_ENTERING_WORLD", isLogin, not isLogin)
        ns.CheckPriceAddon()
    end
    ns.char.addonHinted = nil
    ns.CheckPriceAddon()
    eq(toastText(), "Milk Money needs a price addon | Install Auctionator, TradeSkillMaster, Auctioneer or Daylight UI for auction values. Using vendor prices for now.")
    ns.NextToast()
    ns.CheckPriceAddon()                                    -- once each login
    eq(toastText(), nil)
    login(false)                                            -- a /reload is not another
    eq(toastText(), nil)
    login(true)                                             -- logging in again, however soon
    assert(toastText())
    ns.NextToast()
    ns.db.mode = "vendor"                                   -- vendor prices on purpose
    login(true)
    eq(toastText(), nil)
    ns.db.mode = "best"
    ns.db.addonHint = false
    login(true)
    eq(toastText(), nil)
    ns.db.addonHint = true
    auctionator({})
    login(true)                                             -- has one
    eq(toastText(), nil)
    clock = nil
end)

test("a pop-up when the price addon has not scanned yet", function()
    local ns = afterLogin()
    auctionator({})                                         -- installed, knows nothing
    ns.Refresh()
    assert(ns.result.asked >= 3, ns.result.asked) eq(ns.result.priced, 0)
    assert(ns.NoScanYet())
    ns.CheckPriceAge(clock)
    eq(toastText(), "No auction prices yet | Open the auction house and run a full scan with your price addon.")
    ns.NextToast()
    ns.CheckPriceAge(clock + 3600)                          -- the reminder's own pace
    eq(toastText(), nil)
    auctionator({ [2318] = 40, [2447] = 60, [6450] = 205 }, { [2318] = 0, [2447] = 0, [6450] = 0 })
    ns.Refresh()
    assert(not ns.NoScanYet())
    ns.CheckPriceAge(clock + 3 * 3600)                      -- scanned and fresh: quiet
    eq(toastText(), nil)
    clock = nil
end)

test("a reminder when auction prices are old", function()
    local ns = afterLogin()
    auctionator({ [2318] = 40, [2447] = 60, [6450] = 205 }, { [2318] = 3, [2447] = 4, [6450] = 1 })
    ns.Refresh()
    ns.CheckPriceAge(clock)
    eq(toastText(), "Your auction prices are 3 days old | Run a full scan at the auction house, so your totals stay right.")
    ns.NextToast()
    ns.CheckPriceAge(clock + 3600)                          -- not again so soon
    eq(toastText(), nil)
    ns.CheckPriceAge(clock + 2 * 3600 + 1)
    assert(toastText())
    ns.NextToast()
    clock = clock + 5 * 3600                                -- well after the last reminder
    ns.fire("AUCTION_HOUSE_SHOW")
    ns.CheckPriceAge(clock)
    eq(toastText(), nil)                                    -- nothing is said while at the auction house
    ns.fire("AUCTION_HOUSE_CLOSED")
    ns.CheckPriceAge(clock)                                 -- left without a scan: the prices are still old
    assert(toastText())
    ns.NextToast()
    auctionator({ [2318] = 40, [2447] = 60, [6450] = 205 }, { [2318] = 0, [2447] = 0, [6450] = 9 })
    ns.Refresh()
    ns.CheckPriceAge(clock + 30 * 3600)                     -- the middle price is from today: fine
    eq(toastText(), nil)
    eq(ns.db.scanAge, 1)                                    -- old after a day, unless chosen otherwise
    auctionator({ [2318] = 40, [2447] = 60, [6450] = 205 }, {})   -- never seen counts as very old
    ns.Refresh()
    ns.CheckPriceAge(clock + 40 * 3600)
    eq(toastText():match("^Your auction prices are 21 days old"), "Your auction prices are 21 days old")
    ns.NextToast()
    ns.db.scanReminder = false
    ns.CheckPriceAge(clock + 50 * 3600)
    eq(toastText(), nil)
    Auctionator = nil
    eq(ns.PriceAge(), nil)
    clock = nil
end)

test("the alert settings", function()
    world() haul()
    local ns = load()
    for _, f in ipairs(frames) do
        if f.kind == "Button" and f.text == "Show a test pop-up" then f.scripts.OnClick(f) end
    end
    eq(toastText(), "Nice find! 1g | This is how a pickup looks.")
end)

test("clearing history takes two clicks", function()
    world() haul()
    local ns = load(nil, nil, { chars = { ["A-B"] = { samples = { { 1, 2, 3, 4 } }, sales = {} } } })
    local clear
    for _, f in ipairs(frames) do if f.text == "Clear all history" then clear = f end end
    clear.scripts.OnClick(clear)
    assert(ns.history.chars["A-B"])
    clear.scripts.OnClick(clear)
    eq(ns.history.chars["A-B"], nil)
    eq(ns.CharData().group, "US PvE Horde")                 -- this character starts over at once
    ns.Refresh()
end)

test("damaged history is repaired", function()
    world() haul()
    local ns = load(nil, nil, { chars = { a = 5, b = { samples = { 3, { 1, "x", 2 }, { 1, 2, 3, 4 } }, sales = "no" } }, items = 4 })
    eq(ns.history.chars.a, nil)
    eq(#ns.history.chars.b.samples, 1)
    eq(type(ns.history.chars.b.sales), "table")
    ns.OpenWindow("overview")
end)

-- Where it pays ------------------------------------------------------------------------------------

-- A loot window: each slot { coin = copper } or { item = id, count = n, locked = bool }, with sources
-- { guid, qty, ... } as GetLootSourceInfo gives them.
local function lootWindow(slots)
    GetNumLootItems = function() return #slots end
    GetLootSlotType = function(i) return slots[i].coin and 2 or 1 end
    GetLootSlotLink = function(i) return slots[i].item and link(slots[i].item) end
    GetLootSlotInfo = function(i) local s = slots[i] return "icon", "name", s.count or 0, nil, s.quality or 1, s.locked end
    GetLootSourceInfo = function(i) return unpack(slots[i].from) end
end

local function farmWorld(targetGuid, targetName)
    world() haul()
    clock = 1000000
    GetRealZoneText = function() return "Elwynn Forest" end
    UnitGUID = function(unit) if unit == "target" then return targetGuid end return guid end
    UnitName = function(unit) if unit == "target" then return targetName end return "Tester" end
end

local KOBOLD, KOBOLD2, VEIN = "Creature-0-1-2-3-475-00001", "Creature-0-1-2-3-475-00002", "GameObject-0-1-2-3-1731-00003"

local function farmDay(ns)
    return ns.CharData().farm[dayOf(clock)]
end

test("how old the prices are goes by the last scan, whatever the items' own ages say", function()
    local ns = afterLogin()
    local day = 86400
    local scannedAt
    AucAdvanced = { API = { GetMarketValue = function() return 90 end },
        Scan = { GetScanStats = function() return { LastScan = scannedAt } end } }
    Auctionator = nil
    ns.Refresh()
    local function check(after)
        ns.char.remindedAt = nil
        ns.CheckPriceAge(clock + (after or 0))
        local said = toastText()
        if said then ns.NextToast() end
        return said and said:match("^[^|]-days? old")
    end
    scannedAt = clock - day + 60                             -- under a day ago
    eq(ns.PriceAge(clock), 0) eq(check(), nil)
    eq(check(60), "Your auction prices are 1 day old")
    scannedAt = clock - 3 * day - 3600
    eq(check(), "Your auction prices are 3 days old")        -- Auctioneer keeps no item ages: not needed
    ns.db.scanAge = 4
    eq(check(), nil)
    ns.db.scanAge = 1
    ns.db.mode = "vendor"
    eq(check(), nil)
    ns.db.mode = "best"
    scannedAt = nil                                          -- it can't say, and has no ages: quiet
    eq(ns.PriceAge(clock), nil) eq(check(), nil)
    -- just scanned: items it has never seen don't call the prices old
    AucAdvanced = nil
    auctionator({ [2318] = 40, [2447] = 60, [6450] = 205 }, {})
    ns.history.auctionatorAt = clock - 60
    ns.Refresh()
    eq(ns.PriceAge(clock), 0) eq(check(), nil)
    AucAdvanced, clock = nil, nil
end)

test("only a reminder shown starts the wait for the next; opening the auction house does not", function()
    world() haul()
    clock = 1000000
    auctionator({}, {})                                     -- nothing scanned yet
    local ns = load()
    ns.Refresh()
    ns.char.remindedAt = nil
    ns.fire("AUCTION_HOUSE_SHOW")
    ns.fire("AUCTION_HOUSE_CLOSED")
    eq(ns.char.remindedAt, nil)
    ns.CheckPriceAge(clock)                                 -- opened and shut without a scan: still told
    eq(ns.char.remindedAt, clock)
    ns.CheckPriceAge(clock + 3600)
    eq(ns.char.remindedAt, clock)                           -- not again within the 2 hours
    ns.CheckPriceAge(clock + 2 * 3600)
    eq(ns.char.remindedAt, clock + 2 * 3600)
    clock = nil
end)

test("a bound item in the bags is marked soulbound for the sorting window", function()
    world() haul()
    put(1, 1, 6450, 4, { isBound = true })
    local ns = load()
    local bound, free = 0, 0
    for _, list in pairs(ns.Sections()) do
        for _, row in ipairs(list) do
            if row.bag == 1 and row.slot == 1 then
                eq(row.soulbound, true) eq(row.noAuction, true)
                bound = bound + 1
            else
                eq(row.soulbound, nil)
                free = free + 1
            end
        end
    end
    eq(bound, 1) assert(free > 0)
end)

test("looting a corpse counts for the zone and the mob", function()
    farmWorld(KOBOLD, "Kobold Miner")
    local ns = load()
    eq(ns.SourceKey(KOBOLD), "c:475") eq(ns.SourceKey(VEIN), "o:1731") eq(ns.SourceKey("Item-1-2-3"), nil)
    eq(ns.LootValue(link(2318), 3), 114)                  -- at auction, less the cut: more than a vendor's 45c
    lootWindow({ { coin = 250, from = { KOBOLD, 250 } }, { item = 2318, count = 3, from = { KOBOLD, 3 } } })
    ns.fire("LOOT_OPENED")
    ns.fire("LOOT_SLOT_CLEARED", 2)
    pay(ns, 250)
    ns.fire("LOOT_SLOT_CLEARED", 1)
    ns.fire("LOOT_CLOSED")
    local zone = farmDay(ns).zones["Elwynn Forest"]
    eq(zone.coin, 250) eq(zone.items, 114)
    local mob = farmDay(ns).mobs["c:475"]
    eq(mob.name, "Kobold Miner") eq(mob.n, 1) eq(mob.coin, 250) eq(mob.items, 114)
    -- skinning it: more items, the same kill
    lootWindow({ { item = 2318, count = 1, from = { KOBOLD, 1 } } })
    ns.fire("LOOT_OPENED") ns.fire("LOOT_SLOT_CLEARED", 1) ns.fire("LOOT_CLOSED")
    eq(mob.n, 1) eq(mob.items, 114 + 38)
    -- a roll the player may lose is not counted
    lootWindow({ { item = 2447, count = 1, locked = true, from = { KOBOLD, 1 } } })
    ns.fire("LOOT_OPENED") ns.fire("LOOT_SLOT_CLEARED", 1) ns.fire("LOOT_CLOSED")
    eq(mob.items, 152)
    clock = nil
end)

test("loot from several corpses is shared out, and auto loot's late gold still counts", function()
    farmWorld(nil, nil)
    local ns = load()
    lootWindow({ { coin = 400, from = { KOBOLD, 100, KOBOLD2, 300 } }, { item = 2447, count = 2, from = { KOBOLD, 1, KOBOLD2, 1 } } })
    ns.fire("LOOT_OPENED")
    ns.fire("LOOT_SLOT_CLEARED", 2)
    ns.fire("LOOT_CLOSED")
    ns.fire("CHAT_MSG_MONEY")                               -- the gold arrives after the window closed
    pay(ns, 400)
    local mob = farmDay(ns).mobs["c:475"]
    eq(mob.n, 2)                                            -- two corpses of the same kind
    eq(mob.coin, 400)
    eq(mob.items, ns.LootValue(link(2447), 2))
    eq(mob.name, nil)
    local listed = ns.FarmMobs({ sort = "total" }, clock)
    eq(#listed, 1) eq(listed[1].name, "Unnamed mob #475")   -- never named: listed by its number
    eq(mob.name, nil)                                       -- which is not saved as its name
    eq(farmDay(ns).zones["Elwynn Forest"].coin, 400)
    clock = clock + 60
    pay(ns, 77)                                             -- other gold later: not loot
    eq(farmDay(ns).zones["Elwynn Forest"].coin, 400)
    clock = nil
end)

test("in a dungeon, where names are kept from addons, mobs are still listed and named by number when known", function()
    farmWorld(nil, nil)
    local secret = {}                                       -- what the game hands out for a name it keeps back
    issecretvalue = function(v) return v == secret end
    UnitGUID = function(unit) if unit == "player" then return guid end return secret end
    UnitName = function(unit) if unit == "player" then return "Tester" end return secret end
    GetRealZoneText = function() return "The Drowned City" end
    local answer                                            -- what the game says when asked by number
    C_TooltipInfo = { GetHyperlink = function(l)
        eq(l, "unit:Creature-0-0-0-0-475-0000000000")
        return answer and { lines = { { leftText = answer } } }
    end }
    RETRIEVING_DATA = "Retrieving data"
    local ns = load()
    lootWindow({ { coin = 250, from = { KOBOLD, 250 } } })
    ns.fire("LOOT_OPENED") pay(ns, 250) ns.fire("LOOT_SLOT_CLEARED", 1) ns.fire("LOOT_CLOSED")
    local function first(o) return ns.FarmMobs(o or { sort = "total" }, clock)[1] end
    eq(first().name, "Unnamed mob #475")
    eq(first({ sort = "each", zone = "The Drowned City" }).name, "Unnamed mob #475")  -- the Zones page's best
    for _, nothing in ipairs({ "Retrieving data", "Unknown", secret }) do
        answer = nothing
        eq(first().name, "Unnamed mob #475")
    end
    answer = "Drowned Guardian"                             -- the game has it now
    eq(first().name, "Drowned Guardian")
    eq(farmDay(ns).mobs["c:475"].name, "Drowned Guardian")  -- and it is kept
    answer = nil
    eq(first().name, "Drowned Guardian")
    issecretvalue, C_TooltipInfo, RETRIEVING_DATA, clock = nil, nil, nil, nil
end)

test("a gathered node is named by the cast aimed at it", function()
    farmWorld(nil, nil)
    local ns = load()
    ns.fire("UNIT_SPELLCAST_SENT", "party1", "Elsewhere")   -- someone else's cast
    ns.fire("UNIT_SPELLCAST_SENT", "player", "Copper Vein", "cast", 2575)
    lootWindow({ { item = 2447, count = 1, from = { VEIN, 1 } } })
    ns.fire("LOOT_OPENED") ns.fire("LOOT_SLOT_CLEARED", 1) ns.fire("LOOT_CLOSED")
    local node = farmDay(ns).mobs["o:1731"]
    eq(node.name, "Copper Vein") eq(node.n, 1)
    clock = clock + 60                                      -- an old cast names nothing
    lootWindow({ { item = 2447, count = 1, from = { "GameObject-0-1-2-3-99-00009", 1 } } })
    ns.fire("LOOT_OPENED") ns.fire("LOOT_SLOT_CLEARED", 1) ns.fire("LOOT_CLOSED")
    eq(farmDay(ns).mobs["o:99"].name, nil)
    eq(ns.FarmMobs({ sort = "name" }, clock)[1].name, "Copper Vein")
    C_Spell = { GetSpellName = function(id) return id == 7620 and "Fishing" or nil end }
    ns.fire("UNIT_SPELLCAST_SENT", "player", "", "cast", 7620)
    lootWindow({ { item = 2447, count = 1, from = { "GameObject-0-1-2-3-35591-00010", 1 } } })
    ns.fire("LOOT_OPENED") ns.fire("LOOT_SLOT_CLEARED", 1) ns.fire("LOOT_CLOSED")
    eq(farmDay(ns).mobs["o:35591"].name, "Fishing")
    C_Spell = nil
    clock = nil
end)

test("quest gold and time played count for the zone", function()
    farmWorld(nil, nil)
    local ns = load()
    ns.fire("QUEST_TURNED_IN", 1, 500, 1500) pay(ns, 1500)
    for _ = 1, 30 do                                        -- half an hour
        clock = clock + 60
        ns.TickPlayed()
    end
    GetRealZoneText = function() return "Westfall" end
    clock = clock + 60
    ns.TickPlayed()
    local zones = farmDay(ns).zones
    eq(zones["Elwynn Forest"].quests, 1500) eq(zones["Elwynn Forest"].time, 1800)
    eq(zones["Westfall"].time, 60)
    local list = ns.FarmZones({ sort = "total" }, clock)
    eq(#list, 2)
    eq(list[1].name, "Elwynn Forest") eq(list[1].total, 0) eq(list[1].quests, 1500)   -- quest gold is not loot
    eq(list[1].perHour, 0)
    eq(list[2].perHour, nil)                                -- a minute says nothing of an hour
    list = ns.FarmZones({ sort = "total", quests = true }, clock)        -- unless asked for
    eq(list[1].total, 1500) eq(list[1].perHour, 3000)
    clock = nil
end)

test("nothing is counted with history off, nor from values the game keeps secret", function()
    farmWorld(KOBOLD, "Kobold Miner")
    local ns = load()
    ns.db.record = false
    lootWindow({ { coin = 250, from = { KOBOLD, 250 } } })
    ns.fire("LOOT_OPENED") pay(ns, 250) ns.fire("LOOT_CLOSED")
    eq(next(ns.CharData().farm), nil)
    ns.db.record = true
    issecretvalue = function(v) return v == KOBOLD end
    ns.fire("LOOT_OPENED") pay(ns, 250) ns.fire("LOOT_CLOSED")
    eq(farmDay(ns).zones["Elwynn Forest"].coin, 250)       -- the zone still knows
    eq(next(farmDay(ns).mobs), nil)
    issecretvalue = nil
    clock = nil
end)

test("each day keeps its best 20 zones and 50 mobs; lists add up days and characters", function()
    farmWorld(nil, nil)
    local zones, mobs = {}, {}
    for i = 1, 30 do zones["Zone" .. i] = { coin = i, items = 0, quests = 0, time = 0 } end
    for i = 1, 70 do mobs["c:" .. i] = { name = "Mob" .. i, n = 1, coin = i, items = 0 } end
    local history = { chars = {
        ["Player-1-ME"] = { samples = {}, sales = {}, ledger = {}, group = "US PvE Horde", farm = {
            [dayOf(1000000)] = { zones = zones, mobs = mobs },
            [dayOf(1000000 - 86400)] = { zones = { Zone30 = { coin = 5, items = 1, quests = 0, time = 3600 } }, mobs = "broken" },
            [dayOf(1000000 - 10 * 86400)] = { zones = { Old = { coin = 1000000, items = 0, quests = 0, time = 0 } }, mobs = {} },
        } },
        ["Player-1-ALT"] = { samples = {}, sales = {}, ledger = {}, group = "US PvE Horde", farm = {
            [dayOf(1000000)] = { zones = { Zone30 = { coin = 100, items = 0, quests = 0, time = 0 } }, mobs = {} },
        } },
    } }
    local ns = load(nil, nil, history)
    local today = ns.CharData().farm[dayOf(1000000)]
    local n = 0 for _ in pairs(today.zones) do n = n + 1 end
    eq(n, 20) eq(today.zones.Zone10, nil) assert(today.zones.Zone11)
    n = 0 for _ in pairs(today.mobs) do n = n + 1 end
    eq(n, 50) eq(today.mobs["c:20"], nil) assert(today.mobs["c:21"])
    local week = ns.FarmZones({ seconds = 7 * 86400, sort = "total" }, 1000000)
    eq(week[1].name, "Zone30") eq(week[1].total, 36) eq(week[1].time, 3600)
    eq(#week, 20)
    eq(ns.FarmZones({ sort = "total" }, 1000000)[1].name, "Old")
    local both = ns.FarmZones({ allChars = true, group = "US PvE Horde", seconds = 86400, sort = "total" }, 1000000)
    eq(both[1].name, "Zone30") eq(both[1].total, 130)
    eq(#ns.FarmMobs({ sort = "total" }, 1000000), 50)
    eq(ns.FarmMobs({ sort = "name" }, 1000000)[1].name, "Mob21")
    clock = nil
end)

local function texts()
    local out = {}
    for _, f in ipairs(frames) do
        if f.kind == "FontString" and f.text and f.shown ~= false then out[#out + 1] = strip(f.text) end
    end
    return table.concat(out, "|")
end

test("Zones: quest gold only when included, and no hourly rate before 30 minutes", function()
    world()
    clock = 100 * 86400
    local day = os.date("%Y-%m-%d", clock)
    -- as in game: a city with one quest handed in during seven minutes, and a zone farmed for hours
    local ns = load(nil, nil, { chars = { ["Player-1-ME"] = { samples = {}, sales = {}, ledger = {}, group = "US PvE Horde",
        farm = { [day] = { mobs = {}, zones = {
            Undercity = { coin = 0, items = 0, quests = 6500, time = 420 },
            ["Thousand Needles"] = { coin = 272, items = 73600, quests = 18500, time = 11340 },
            Mulgore = { coin = 40, items = 745, quests = 3900, time = 2160 } } } } } } })
    local function zones(quests)
        local out = {}
        for _, z in ipairs(ns.FarmZones({ sort = "perHour", quests = quests }, clock)) do
            out[#out + 1] = z.name .. ":" .. (z.perHour and math.floor(z.perHour) or "-")
        end
        return table.concat(out, ", ")
    end
    eq(zones(false), "Thousand Needles:23451, Mulgore:1308, Undercity:-")
    eq(zones(true), "Thousand Needles:29324, Mulgore:7808, Undercity:-")  -- still too short to project
    eq(ns.FarmZoneDays({ quests = false }, clock, "Mulgore")[1].total, 785)
    eq(ns.FarmZoneDays({ quests = true }, clock, "Mulgore")[1].total, 4685)
    -- the switch on the page, off to begin with
    eq(ns.db.chart.zoneQuests, false)
    ns.OpenWindow("farm")
    local switch
    for _, f in ipairs(frames) do if f.kind == "Button" and f.text == "Include quests" then switch = f end end
    local function headings()
        local out = {}
        for _, f in ipairs(frames) do
            if f.kind == "Button" and f.column and f.shown and f.column.label == "Quests" and f.arrow then out[#out + 1] = f end
        end
        return #out
    end
    local t = texts()
    assert(t:find("MADE FROM LOOT|", 1, true), t)
    assert(not t:find("QUESTS|", 1, true) or t:find("AND QUESTS", 1, true) == nil, t)
    eq(headings(), 0)
    switch.scripts.OnClick(switch)
    eq(ns.db.chart.zoneQuests, true) eq(headings(), 1)
    t = texts()
    assert(t:find("MADE FROM LOOT AND QUESTS", 1, true), t)
    assert(t:find("Thousand Needles|3 h 9 m|2s 72c|7g 36s|1g 85s|9g 23s", 1, true), t)
    -- sorted by the Quests column, then switched off: back to gold an hour
    for _, f in ipairs(frames) do
        if f.kind == "Button" and f.column and f.column.key == "quests" and f.arrow then f.scripts.OnClick(f) end
    end
    eq(ns.db.chart.farmSort, "quests")
    switch.scripts.OnClick(switch)
    eq(ns.db.chart.zoneQuests, false) eq(ns.db.chart.farmSort, "perHour") eq(headings(), 0)
    switch.scripts.OnEnter(switch) switch.scripts.OnLeave(switch)
    clock = nil
end)

test("the Zones page", function()
    farmWorld(KOBOLD, "Kobold Miner")
    local ns = load()
    lootWindow({ { coin = 250, from = { KOBOLD, 250 } }, { item = 2318, count = 2, from = { KOBOLD, 2 } } })
    ns.fire("LOOT_OPENED") ns.fire("LOOT_SLOT_CLEARED", 2) pay(ns, 250) ns.fire("LOOT_CLOSED")
    for _ = 1, 10 do clock = clock + 60 ns.TickPlayed() end
    ns.OpenWindow("farm")
    local t = texts()
    assert(t:find("1|Elwynn Forest|10 m|2s 50c|76c|3s 26c|under 30 minutes", 1, true), t)  -- too short to say
    assert(not t:find("#1 of 1 zones", 1, true), t)
    for _ = 1, 20 do clock = clock + 60 ns.TickPlayed() end
    ns.RefreshWindow()
    t = texts()
    assert(t:find("1|Elwynn Forest|30 m|2s 50c|76c|3s 26c|6s 52c", 1, true), t)          -- 326c in half an hour
    assert(t:find("ELWYNN FOREST|#1 of 1 zones", 1, true), t)
    assert(t:find("Kills|1", 1, true), t)
    assert(t:find("Items looted|2", 1, true), t)
    assert(t:find("Kobold Miner|3s 26c  x1", 1, true), t)             -- the best mobs of the zone
    assert(t:find("1 kill", 1, true) and t:find("2 items, at sale value", 1, true), t)
    for _, f in ipairs(frames) do
        if f.kind == "Button" and f.column and f.column.key == "time" then f.scripts.OnClick(f) f.scripts.OnEnter(f) f.scripts.OnLeave(f) end
    end
    eq(ns.db.chart.farmSort, "time")
    -- a second zone, picked by a click on its row
    GetRealZoneText = function() return "Westfall" end
    ns.fire("QUEST_TURNED_IN", 1, 0, 5000) pay(ns, 5000)
    for _ = 1, 5 do clock = clock + 60 ns.TickPlayed() end
    ns.RefreshWindow()
    for _, f in ipairs(frames) do
        if f.kind == "Button" and f.row and f.row.name == "Westfall" and f.shown then f.scripts.OnClick(f) end
    end
    eq(ns.db.chart.farmZone, "Westfall")
    eq(ns.db.chart.tab, "mobs")                             -- a click on a zone goes to its mobs
    ns.OpenWindow("farm")                                   -- and it is the one in detail on coming back
    t = texts()
    assert(t:find("WESTFALL|", 1, true) and not t:find("WESTFALL|#", 1, true), t)       -- five minutes: no rank
    assert(t:find("No mobs looted here in this time.", 1, true), t)
    ns.db.chart.range = "day"
    clock = clock + 3 * 86400
    ns.RefreshWindow()
    assert(texts():find("Nothing looted in this time yet", 1, true))
    eq(ns.FormatPlayed(3 * 3600 + 20 * 60), "3 h 20 m")
    clock = nil
end)

test("the Mobs page: each with its zone; one without a name goes by its number", function()
    farmWorld(KOBOLD, "Kobold Miner")
    local ns = load()
    lootWindow({ { coin = 250, from = { KOBOLD, 250 } }, { item = 2318, count = 2, from = { KOBOLD, 2 } } })
    ns.fire("LOOT_OPENED") ns.fire("LOOT_SLOT_CLEARED", 2) pay(ns, 250) ns.fire("LOOT_CLOSED")
    -- a name the game hasn't loaded comes as "Unknown": not a name
    UnitGUID = function(unit) if unit == "target" then return "Creature-0-1-2-3-99-00007" end return guid end
    UnitName = function(unit) if unit == "target" then return "Unknown" end return "Tester" end
    lootWindow({ { coin = 900, from = { "Creature-0-1-2-3-99-00007", 900 } } })
    ns.fire("LOOT_OPENED") pay(ns, 900) ns.fire("LOOT_CLOSED")
    eq(ns.RealName("Unknown"), nil) eq(ns.RealName("Kobold Miner"), "Kobold Miner")
    -- the same mob in a dungeon, for less
    GetRealZoneText = function() return "The Deadmines" end
    UnitGUID = function(unit) if unit == "target" then return KOBOLD2 end return guid end
    UnitName = function(unit) if unit == "target" then return "Kobold Miner" end return "Tester" end
    lootWindow({ { coin = 10, from = { KOBOLD2, 10 } } })
    ns.fire("LOOT_OPENED") pay(ns, 10) ns.fire("LOOT_CLOSED")
    ns.OpenWindow("mobs")
    local t = texts()
    assert(t:find("2|Kobold Miner|Elwynn Forest|2|2s 60c|76c|3s 36c|1s 68c", 1, true), t)   -- mostly looted in Elwynn
    assert(not t:find("Unknown", 1, true), t)
    assert(t:find("LOOTED FROM MOBS AND NODES|12s", 1, true), t)
    assert(t:find("BEST EACH|9s|Unnamed mob #99", 1, true), t)
    eq(#ns.FarmMobs({ sort = "each" }, clock), 2)
    -- its own sort order, apart from the zones page's
    for _, f in ipairs(frames) do
        if f.kind == "Button" and f.column and f.column.key == "zone" and f.scripts.OnClick then f.scripts.OnClick(f) end
    end
    eq(ns.db.chart.mobSort, "zone") eq(ns.db.chart.farmSort, "perHour")
    -- clicking a mob picks no zone
    for _, f in ipairs(frames) do
        if f.kind == "Button" and f.row and f.shown then f.scripts.OnClick(f) end
    end
    eq(ns.db.chart.farmZone, nil)
    -- mobs saved before zones were tallied keep the zone they had
    local old = load(nil, nil, { chars = { ["Player-1-ME"] = { samples = {}, sales = {}, farm = {
        [dayOf(clock)] = { zones = {}, mobs = { ["c:1"] = { name = "Old Wolf", n = 2, coin = 50, items = 0, zone = "Durotar" } } } } } } })
    eq(old.FarmMobs({ sort = "each" }, clock)[1].zone, "Durotar")
    eq(#old.FarmMobs({ sort = "each", zone = "Durotar" }, clock), 1)
    clock = nil
end)

test("the Mobs page by zone: from a click on a zone, or its dropdown with a search, and cleared", function()
    farmWorld(KOBOLD, "Kobold Miner")
    local ns = load()
    local function kill(zone, name, mob, copper)
        GetRealZoneText = function() return zone end
        UnitGUID = function(unit) if unit == "target" then return mob end return guid end
        UnitName = function(unit) if unit == "target" then return name end return "Tester" end
        lootWindow({ { coin = copper, from = { mob, copper } } })
        ns.fire("LOOT_OPENED") pay(ns, copper) ns.fire("LOOT_CLOSED")
    end
    kill("Elwynn Forest", "Kobold Miner", KOBOLD, 500)
    kill("Westfall", "Defias Thug", "Creature-0-1-2-3-99-00007", 300)
    kill("Westfall", "Kobold Miner", KOBOLD2, 10)           -- mostly an Elwynn mob, seen in Westfall too
    ns.OpenWindow("farm")
    local function button(test)
        for _, f in ipairs(frames) do if f.kind == "Button" and f.shown and test(f) then return f end end
    end
    local function listed()
        local out = {}
        for _, f in ipairs(frames) do
            if f.kind == "Button" and f.shown and f.row and f.cells and f.row.each then out[#out + 1] = f.row.name end
        end
        table.sort(out)
        return table.concat(out, ",")
    end
    local zoneRow = button(function(f) return f.row and f.row.name == "Westfall" end)
    zoneRow.scripts.OnClick(zoneRow)
    eq(ns.db.chart.tab, "mobs")
    eq(listed(), "Defias Thug,Kobold Miner")
    local drop
    for _, f in ipairs(frames) do if f.zoneFilter then drop = f end end
    assert(drop.text:find("Westfall", 1, true), drop.text)
    local clear
    for _, f in ipairs(frames) do if f.clears == "mobs" then clear = f end end
    eq(clear.shown, true)
    clear.scripts.OnClick(clear)
    eq(clear.shown, false)
    assert(drop.text:find("All zones", 1, true), drop.text)
    -- the dropdown, narrowed by what is typed
    drop.scripts.OnClick(drop)
    local box
    for _, f in ipairs(frames) do if f.menuSearch then box = f end end
    eq(box.shown, true)
    local function type(text)
        box.text = text
        box.scripts.OnTextChanged(box)
    end
    local function offered()
        local out = {}
        for _, f in ipairs(frames) do if f.option and f.shown then out[#out + 1] = f.option.label end end
        return table.concat(out, ",")
    end
    eq(offered(), "All,Elwynn Forest,Westfall")
    type("WEST")
    eq(offered(), "Westfall")
    type("nowhere")
    eq(offered(), "")
    type("elw")
    box.scripts.OnEnterPressed(box)                          -- Enter takes the first match
    eq(listed(), "Kobold Miner")
    assert(drop.text:find("Elwynn Forest", 1, true), drop.text)
    -- a click on a zone takes off what else narrowed the list
    for _, f in ipairs(frames) do
        if f.kind == "EditBox" and f.search == "mobs" then
            f.text = "zzz"
            f.scripts.OnTextChanged(f)
        end
    end
    eq(listed(), "")
    ns.ShowZoneMobs("Westfall")
    eq(listed(), "Defias Thug,Kobold Miner")
    clock = nil
end)

test("bosses and rares are marked: as the game calls them, or after a boss fight won in a dungeon", function()
    farmWorld(KOBOLD, "Kobold Miner")
    local kind = "normal"
    UnitClassification = function(unit) if unit == "target" then return kind end return "normal" end
    local ns = load()
    local function loot(mob, slots)
        lootWindow(slots or { { coin = 100, from = { mob, 100 } } })
        if not slots then
            ns.fire("LOOT_OPENED") pay(ns, 100) ns.fire("LOOT_CLOSED")
        else
            ns.fire("LOOT_OPENED")
            for i = 1, #slots do ns.fire("LOOT_SLOT_CLEARED", i) end
            ns.fire("LOOT_CLOSED")
        end
    end
    local function tag(id)
        local row = farmDay(ns).mobs["c:" .. id]
        return row and row.tag
    end
    loot(KOBOLD)
    eq(tag(475), nil)
    local function target(mob) UnitGUID = function(unit) if unit == "target" then return mob end return guid end end
    kind = "rareelite"
    target("Creature-0-1-2-3-500-00001")
    loot("Creature-0-1-2-3-500-00001")
    eq(tag(500), "rare")
    kind = "worldboss"
    target("Creature-0-1-2-3-501-00001")
    loot("Creature-0-1-2-3-501-00001")
    eq(tag(501), "boss")
    kind = "elite"
    target("Creature-0-1-2-3-502-00001")
    loot("Creature-0-1-2-3-502-00001")
    eq(tag(502), nil)
    -- in a dungeon the game keeps units from addons: the fight won says a boss's corpse is coming
    UnitClassification, UnitGUID = nil, function(unit) if unit == "player" then return guid end return nil end
    local function drop(id, quality, n)
        local mob = ("Creature-0-1-2-3-%d-0000%d"):format(id, n or 1)
        loot(mob, { { item = 2447, count = 1, quality = quality, from = { mob, 1 } } })
    end
    drop(600, 3)
    eq(tag(600), nil)                                        -- no fight won
    ns.fire("ENCOUNTER_END", 1, "Wiped", 1, 5, 0)
    drop(601, 3)
    eq(tag(601), nil)                                        -- lost
    ns.fire("ENCOUNTER_END", 1, "Won", 1, 5, 1)
    drop(602, 2)
    eq(tag(602), nil)                                        -- trash on the way: nothing rare in it
    drop(603, 3)
    eq(tag(603), "boss")
    drop(604, 3)
    eq(tag(604), nil)                                        -- one corpse for each fight
    ns.fire("ENCOUNTER_END", 2, "Won again", 1, 5, 1)
    clock = clock + 301
    drop(605, 3)
    eq(tag(605), nil)                                        -- too long after
    -- shown to the left of the number looted
    ns.OpenWindow("mobs")
    local t = texts()
    assert(t:find("|boss 1|", 1, true), t)
    assert(t:find("|rare 1|", 1, true), t)
    -- kept over a reload; damaged values are dropped
    farmDay(ns).mobs["c:475"].tag = 7
    local again = load(nil, nil, ns.history)
    eq(again.CharData().farm[dayOf(clock)].mobs["c:603"].tag, "boss")
    eq(again.CharData().farm[dayOf(clock)].mobs["c:475"].tag, nil)
    clock = nil
end)

test("zones count kills and items looted, mobs remember their zone, and the best pickup of each day", function()
    farmWorld(KOBOLD, "Kobold Miner")
    local ns = load()
    lootWindow({ { coin = 250, from = { KOBOLD, 250 } }, { item = 2318, count = 3, from = { KOBOLD, 3 } } })
    ns.fire("LOOT_OPENED") ns.fire("LOOT_SLOT_CLEARED", 2) pay(ns, 250) ns.fire("LOOT_CLOSED")
    lootWindow({ { coin = 90, from = { KOBOLD2, 90 } }, { item = 60, count = 1, from = { KOBOLD2, 1 } } })
    ns.fire("LOOT_OPENED") ns.fire("LOOT_SLOT_CLEARED", 2) pay(ns, 90) ns.fire("LOOT_CLOSED")
    GetRealZoneText = function() return "Westfall" end
    ns.fire("UNIT_SPELLCAST_SENT", "player", "Copper Vein", "cast", 2575)
    lootWindow({ { item = 2447, count = 1, from = { VEIN, 1 } } })   -- a node is no kill
    ns.fire("LOOT_OPENED") ns.fire("LOOT_SLOT_CLEARED", 1) ns.fire("LOOT_CLOSED")
    local day = farmDay(ns)
    eq(day.zones["Elwynn Forest"].kills, 2) eq(day.zones["Elwynn Forest"].looted, 4)
    eq(day.zones["Westfall"].kills, 0) eq(day.zones["Westfall"].looted, 1)
    assert(day.mobs["c:475"].zones["Elwynn Forest"]) assert(day.mobs["o:1731"].zones["Westfall"])
    eq(day.pickup.copper, 250) eq(day.pickup.zone, "Elwynn Forest")
    local here = ns.FarmMobs({ sort = "each", zone = "Westfall" }, clock)
    eq(#here, 1) eq(here[1].key, "o:1731")
    local best = ns.FarmPickup({}, clock)
    eq(best.copper, 250) eq(best.day, dayOf(clock))
    eq(#ns.FarmZoneDays({ sort = "total" }, clock, "Elwynn Forest"), 1)
    -- saved and loaded again
    local saved = ns.history
    local again = load(nil, nil, saved)
    eq(again.CharData().farm[dayOf(clock)].pickup.copper, 250)
    eq(again.CharData().farm[dayOf(clock)].zones["Elwynn Forest"].kills, 2)
    clock = nil
end)

test("the overview: headline numbers, each day, today, the lists and the records", function()
    farmWorld(KOBOLD, "Kobold Miner")
    local ns = load()
    clock = 1000000
    -- a day before: a quest and a repair, played an hour
    local ledger = ns.CharData().ledger
    ledger[dayOf(clock - 86400)] = { earned = { quests = 30000 }, spent = { repairs = 5000 }, played = 3600, xp = 0 }
    -- today: loot and a vendor sale
    ns.fire("LOOT_OPENED") pay(ns, 0) ns.fire("LOOT_CLOSED")
    lootWindow({ { coin = 1200, from = { KOBOLD, 1200 } } })
    ns.fire("LOOT_OPENED") pay(ns, 1200) ns.fire("LOOT_CLOSED")
    ns.fire("MERCHANT_SHOW") pay(ns, 800) ns.fire("MERCHANT_CLOSED")
    for _ = 1, 30 do clock = clock + 60 ns.TickPlayed() end
    ns.AddSample(ns.CharData().samples, { clock - 86400, 1000, 90000, 1000 })
    ns.AddSample(ns.CharData().samples, { clock, 2000, 100000, 2000 })
    local d = ns.OverviewData({ allChars = false, seconds = 7 * 86400 }, clock)
    eq(d.today.earnedTotal, 2000) eq(d.today.net, 2000)
    eq(#d.days, 7) eq(d.days[7].label, "Today") eq(d.days[7].earned, 2000) eq(d.days[6].spent, 5000)
    eq(d.days[6].worth, 90000) eq(d.days[7].worth, 100000) eq(d.days[1].worth, nil)
    eq(d.worthChange, 10000)
    eq(d.records.bestDay.net, 25000) eq(d.records.bestDay.day, dayOf(clock - 86400))
    eq(d.records.cost.cat, "repairs") eq(d.records.cost.copper, 5000)
    eq(d.records.pickup.copper, 1200)
    eq(d.kills, 1)
    eq(d.spent[1].name, "Repairs")
    eq(#ns.OverviewData({ allChars = false, seconds = 30 * 86400 }, clock).days, 30)
    ns.OpenWindow("overview")
    local t = texts()
    assert(t:find("WORTH", 1, true) and t:find("PER HOUR", 1, true), t)
    assert(t:find("+1g this month", 1, true), t)                      -- worth: its change in the time chosen (30 days at first)
    assert(not t:find("|GOLD|", 1, true), t)                          -- no second gold figure
    assert(t:find("Earned|20s|Played|30 m", 1, true), t)                 -- today in detail
    assert(t:find("From loot 60%|from sales 40%", 1, true), t)
    assert(t:find("BEST DAY|+2g 50s|Sat", 1, true) or t:find("BEST DAY|+2g 50s|", 1, true), t)
    assert(t:find("BEST SELLER|Nothing yet", 1, true), t)
    assert(t:find("Repairs|50s", 1, true), t)
    for _, key in ipairs({ "net", "worth", "hour", "flow" }) do
        ns.db.chart.overview = key
        ns.RefreshWindow()
    end
    for _, f in ipairs(frames) do
        if f.row and f.scripts.OnEnter and f.kind == "Frame" then f.scripts.OnEnter(f) f.scripts.OnLeave(f) end
    end
    ns.db.chart.range = "month"
    ns.RefreshWindow()
    -- nothing at all: the page still draws
    world() haul()
    local empty = load()
    empty.OpenWindow("overview")
    assert(texts():find("Nothing recorded in this time yet.", 1, true))
    clock = nil
end)

test("the menu: a nav of pages, who is shown, and a page that scrolls", function()
    world() haul()
    local ns = load(nil, nil, others())
    ns.OpenWindow()
    eq(ns.db.chart.tab, "overview")                         -- the first page
    local labels = {}
    for _, f in ipairs(frames) do
        if f.kind == "Button" and f.parent and f.parent.parent == MilkMoneyWindow and f.text and f.point and f.point[1] == "TOPLEFT" and f.point[2] == 0 then
            labels[#labels + 1] = f.text
        end
    end
    eq(table.concat(labels, ","), "Overview,Stats,Zones,Mobs,Loot,Spending,Best sellers,Items,Characters,Logs")
    assert(texts():find("Overview|How your gold is doing", 1, true))
    local all
    for _, f in ipairs(frames) do
        -- the one on top of the nav, not the time range's or the To sell page's
        if f.kind == "Button" and f.text == "All" and f.point and f.point[3] == -10 and f.parent.parent == MilkMoneyWindow then all = f end
    end
    all.scripts.OnClick(all)
    eq(ns.db.chart.all, true)
    -- the overview is taller than the window: it scrolls, and no further than its end
    ns.ScrollWindow(10000)
    local scroll
    for _, f in ipairs(frames) do if f.kind == "ScrollFrame" then scroll = f end end
    scroll.scripts.OnMouseWheel(scroll, 1)
    ns.ScrollWindow(-50)
    ns.OpenWindow("characters")                             -- an older page fits
    ns.ScrollWindow(500)
end)

test("the panel's heading and its to-dos say whose they are", function()
    world() haul()
    local ns = load(nil, nil, others())
    local t = texts()
    assert(t:find("MILK MONEY|2 chars", 1, true), t)
    assert(not t:find("here", 1, true), t)                  -- no notes beside the lines
    ns.char.panelAll = true
    ns.Refresh()

    -- collapsed: the heading and the total only
    local fold
    for _, f in ipairs(frames) do if f.kind == "Button" and f.parent == ns.frame and not f.page then fold = f end end
    fold.scripts.OnClick(fold)
    eq(ns.db.collapsed, true)
    local t = texts()
    assert(t:find("MILK MONEY|11g 55s", 1, true), t)
    for _, f in ipairs(frames) do
        assert(not (f.parent == ns.frame and f.shown and f.text == "Auction pending"), "rows are hidden")
    end
    fold.scripts.OnEnter(fold) fold.scripts.OnLeave(fold)
    local short = ns.frame.height
    fold.scripts.OnClick(fold)
    eq(ns.db.collapsed, false)
    assert(ns.frame.height > short)
    -- compact: smaller, and no copper above a silver
    ns.db.size = "compact"
    ns.ApplySettings()
    assert(texts():find("11g 55s", 1, true))
    assert(not texts():find("11g 55s 26c", 1, true))
end)

test("the one-line panel is as wide as its line", function()
    world() haul()
    local saved = others()
    for _, c in pairs(saved.chars) do
        -- a last sample that agrees with what was saved, as the addon writes them: so nothing moved today
        if c.samples then c.samples[1][3] = c.now.gold + c.now.vendor + c.now.pending + c.now.auction end
    end
    local ns = load(nil, nil, saved)
    ns.db.layout = "horizontal"
    ns.ApplySettings()
    local pieces, right = {}, 0
    for _, f in ipairs(frames) do
        if f.kind == "FontString" and f.parent == ns.frame and f.shown and f.point and f.point[1] == "LEFT" then
            pieces[#pieces + 1] = strip(f.text)
            right = math.max(right, f.point[4] + f:GetStringWidth())
        end
    end
    eq(table.concat(pieces, " "), "MILK MONEY Gold 11g 23s + To vendor 8s 56c + To auction 14s + Auction pending 3s"
        .. " + In mail 0c = Total 11g 55s Today +0c This session +0c")
    assert(ns.frame.width > right, ns.frame.width .. " " .. right)   -- the background reaches past the last piece
    runTimers()                                             -- measured again once drawn
    assert(ns.frame.width > right)
    -- no heading band, shortcuts or list rows on one line
    for _, f in ipairs(frames) do
        if f.parent == ns.frame and f.kind == "Button" then eq(f.shown, false) end
    end
    ns.db.layout = "vertical"
    ns.ApplySettings()
    for _, f in ipairs(frames) do
        if f.kind == "FontString" and f.parent == ns.frame and f.point and f.point[1] == "LEFT" and f.text == "Gold" then eq(f.shown, false) end
    end
end)

test("pages that show what is there now have no time range", function()
    world() haul()
    local ns = load()
    local function rangeShown()
        for _, f in ipairs(frames) do
            if f.kind == "Button" and f.text == "30 days" then return f.parent.shown ~= false end
        end
    end
    ns.OpenWindow("overview")
    eq(rangeShown(), true)
    for _, key in ipairs({ "sell", "characters" }) do
        ns.OpenWindow(key)
        eq(rangeShown(), false)
    end
    ns.OpenWindow("spending")
    eq(rangeShown(), true)
end)

test("net worth: hourly for a day or a week, daily for 30 days or all, monthly after a year", function()
    world() haul()
    clock = 1000 * 86400
    local samples = {}
    for d = 400, 0, -1 do samples[#samples + 1] = { clock - d * 86400, 100, 1000 + (400 - d), 0 } end
    local ns = load(nil, nil, { chars = { ["Player-1-ME"] = { samples = samples, sales = {} } } })
    local function line(seconds) return ns.OverviewData({ allChars = false, seconds = seconds }, clock) end
    local d = line(86400)
    eq(d.step, 3600) eq(#d.line, 25)
    d = line(7 * 86400)
    eq(d.step, 3600) eq(#d.line, 169)
    d = line(30 * 86400)
    eq(d.step, 86400) eq(#d.line, 31)
    d = line(nil)
    eq(d.step, 30 * 86400) eq(#d.line, 14)                  -- 400 days: monthly
    eq(d.line[#d.line][3], 1400) eq(d.worthChange, 400)
    -- under a year of everything: daily
    for _ = 1, 100 do table.remove(ns.CharData().samples, 1) end
    d = line(nil)
    eq(d.step, 86400) eq(#d.line, 301)
    -- a saved choice from before: once, net worth
    eq(load({ version = 2, chart = { overview = "flow" } }).db.chart.overview, "worth")
    eq(load({ version = 3, chart = { overview = "flow" } }).db.chart.overview, "flow")
    clock = nil
end)

-- The sorting window -------------------------------------------------------------------------------
local stamp, used
-- a game where using a bag item at a vendor sells it
local function vendorWorld()
    world() haul()
    stamp, used = 100, {}
    GetTime = function() return stamp end
    C_Container.UseContainerItem = function(bag, slot)
        local info = bags[bag][slot]
        used[#used + 1] = bag .. ":" .. slot
        purse = purse + items[info.itemID].sell * info.stackCount
        bags[bag][slot] = nil
    end
end
local function sortColumn(section)
    for _, f in ipairs(frames) do
        if f.section == section and f.info and f.parent == MilkMoneySorter then return f end
    end
    error("no column " .. section)
end
local function sortRows(section)
    local out = {}
    for _, r in ipairs(sortColumn(section).rows) do
        if r.shown then out[#out + 1] = r end
    end
    return out
end
local function sortNames(section)
    local out = {}
    for _, r in ipairs(sortRows(section)) do out[#out + 1] = r.row.name end
    return table.concat(out, ",")
end
local function sortRow(section, name)
    for _, r in ipairs(sortRows(section)) do
        if r.row.name == name then return r end
    end
    error("no " .. name .. " in " .. section .. ": " .. sortNames(section))
end
local function tap(section, name) local r = sortRow(section, name) r.scripts.OnClick(r, "LeftButton") end
local function sellLabel() return strip(MilkMoneySorter.sell.text) end
local function pressSell(wait)
    stamp = stamp + (wait or 1)
    MilkMoneySorter.sell.scripts.OnClick(MilkMoneySorter.sell, "LeftButton")
end
local function drag(section, name, to)
    local r = sortRow(section, name)
    r.scripts.OnDragStart(r)
    for _, key in ipairs({ "keep", "vendor", "auction" }) do sortColumn(key).mouseOver = key == to end
    r.scripts.OnDragStop(r)
    for _, key in ipairs({ "keep", "vendor", "auction" }) do sortColumn(key).mouseOver = false end
end
local function drain() for _ = 1, 20 do runTimers() end end

test("no Sell button any more; the sorting window opens at a vendor and nothing is picked", function()
    vendorWorld()
    local ns = load({ version = 4, sellButton = true, sellAttached = false, sellPoint = { "TOP", "TOP", 1, 1 } })
    eq(ns.db.sellButton, nil) eq(ns.db.sellPoint, nil) eq(ns.SellToVendor, nil) eq(ns.VendorSlots, nil)
    eq(MilkMoneySorter, nil)
    ns.fire("MERCHANT_SHOW")
    drain()
    eq(MilkMoneySellButton, nil)
    eq(MilkMoneySorter.shown, true)
    eq(sortNames("keep"), "")
    eq(sortNames("vendor"), "Silk Bandage,Cracked Bill")
    eq(sortNames("auction"), "Light Leather,Light Leather,Peacebloom")   -- a row for each stack
    eq(#ns.SelectedForSale(), 0)
    eq(sellLabel(), "Select items to sell")
    for _ = 1, 10 do pressSell() end                        -- nothing chosen: nothing sold, however often
    drain()
    eq(#used, 0)
    -- the vendor section is the one marked
    assert(sortColumn("vendor").title.text:find("SELL HERE", 1, true))
    assert(not sortColumn("auction").title.text:find("LIST THESE", 1, true))
    eq(sortColumn("vendor").glow[1].shown, true) eq(sortColumn("auction").glow[1].shown, false)
    ns.fire("MERCHANT_CLOSED")
    eq(MilkMoneySorter.shown, false)                        -- it opened by itself, so it leaves by itself
    -- at the auction house the other one, with nothing to sell by
    ns.fire("AUCTION_HOUSE_SHOW")
    eq(MilkMoneySorter.shown, true)
    assert(sortColumn("auction").title.text:find("LIST THESE", 1, true))
    eq(sortColumn("auction").glow[1].shown, true) eq(sortColumn("vendor").glow[1].shown, false)
    eq(MilkMoneySorter.sell.shown, false)
    tap("vendor", "Silk Bandage")
    eq(#ns.SelectedForSale(), 0)
    pressSell() pressSell()
    eq(#used, 0)
    ns.fire("AUCTION_HOUSE_CLOSED")
    eq(MilkMoneySorter.shown, false)
    -- opened by hand it stays until closed, or until a vendor it was up at closes
    SlashCmdList.MILKMONEY("sort")
    eq(MilkMoneySorter.shown, true)
    SlashCmdList.MILKMONEY("sort")
    eq(MilkMoneySorter.shown, false)
    SlashCmdList.MILKMONEY("sort")
    ns.fire("MERCHANT_SHOW") ns.fire("MERCHANT_CLOSED")
    eq(MilkMoneySorter.shown, false)
    -- and a setting stops it opening by itself
    ns.db.autoSort.vendor = false
    ns.fire("MERCHANT_SHOW")
    eq(MilkMoneySorter.shown, false)
end)

test("selling: only what was selected, and only on the second click", function()
    vendorWorld()
    local ns = load()
    ns.fire("MERCHANT_SHOW")
    tap("vendor", "Cracked Bill")
    eq(sellLabel(), "Sell 1 stack for 56c")
    eq(sortRow("vendor", "Cracked Bill").check.shown, true)
    eq(sortRow("vendor", "Silk Bandage").check.shown, false)
    pressSell()
    eq(sellLabel(), "Last click: sell 1 stack for 56c")
    eq(#used, 0)
    drain()                                                 -- (this also runs the count's own time limit)
    eq(#used, 0)
    eq(sellLabel(), "Sell 1 stack for 56c")
    -- the count starts again after a pause
    pressSell() pressSell(9)
    eq(#used, 0) eq(sellLabel(), "Last click: sell 1 stack for 56c")
    -- and when the selection changes
    tap("vendor", "Silk Bandage")
    eq(sellLabel(), "Sell 2 stacks for 8s 56c")
    tap("vendor", "Silk Bandage")                           -- a second click takes it back
    pressSell()
    eq(#used, 0)
    timers = {}
    printed = {}
    pressSell()
    drain()
    eq(table.concat(used, ","), "1:2")                      -- the junk, nothing else
    eq(strip(printed[1]), "Milk Money: Sold 1 stack for 56c.")
    eq(bags[1][1].itemID, 6450)
    eq(#ns.SelectedForSale(), 0)
    pressSell() pressSell()                     -- nothing is left chosen
    drain()
    eq(#used, 1)
    -- an item that goes to auction can be chosen too, and brings the vendor's price
    tap("auction", "Light Leather")
    assert(sellLabel():find("^Sell 1 stack for"), sellLabel())
    -- leaving the vendor forgets the choice
    pressSell()
    ns.fire("MERCHANT_CLOSED")
    ns.fire("MERCHANT_SHOW")
    eq(#ns.SelectedForSale(), 0)
    pressSell()
    drain()
    eq(#used, 1)
end)

test("selling: Keep is safe, and each stack is looked at again", function()
    vendorWorld()
    local ns = load()
    ns.db.sortBy = "value"                                  -- so that the order of sale is plain
    ns.fire("MERCHANT_SHOW")
    ns.Ignore(6450, link(6450))
    ns.Refresh()
    eq(sortNames("keep"), "Silk Bandage")
    tap("keep", "Silk Bandage")
    eq(#ns.SelectedForSale(), 0)
    eq(sortRow("keep", "Silk Bandage").check.shown, false)
    assert(MilkMoneySorter.note.text:find("Items in Keep can't be sold", 1, true), MilkMoneySorter.note.text)
    -- selected, then kept: dropped from the choice at once
    tap("vendor", "Cracked Bill")
    pressSell()
    drag("vendor", "Cracked Bill", "keep")
    eq(#ns.SelectedForSale(), 0)
    pressSell()
    drain()
    eq(#used, 0)
    ns.db.ignored = {}
    ns.Refresh()
    -- a slot that changes between clicks is dropped, and the count starts again
    tap("vendor", "Silk Bandage") tap("vendor", "Cracked Bill")
    pressSell()
    put(1, 2, 2318, 1)                                      -- the junk's slot now holds leather
    ns.Refresh()
    eq(#ns.SelectedForSale(), 1)
    pressSell()
    eq(#used, 0)
    -- the same slot changing during the sale is left alone
    put(1, 2, 50, 3) ns.Refresh()
    tap("vendor", "Cracked Bill")
    timers = {}
    pressSell() pressSell()                     -- the bandages go first, being worth more
    put(1, 2, 2318, 1)
    printed = {}
    drain()
    eq(table.concat(used, ","), "1:1")
    assert(strip(table.concat(printed, "|")):find("Cracked Bill was not sold: it changed in your bags.", 1, true), table.concat(printed, "|"))
    -- a stack that changes size between the clicks is no longer the one chosen
    ns.fire("MERCHANT_CLOSED") ns.fire("MERCHANT_SHOW")
    put(1, 2, 50, 3) ns.Refresh()
    tap("vendor", "Cracked Bill")
    pressSell()
    put(1, 2, 50, 9)
    ns.Refresh()
    eq(#ns.SelectedForSale(), 0)
    used = {}
    pressSell()
    drain()
    eq(#used, 0)
    -- a stack that grew is not the stack that was chosen
    put(1, 1, 6450, 2) put(1, 2, 50, 3) ns.Refresh()
    used = {}
    tap("vendor", "Silk Bandage") tap("vendor", "Cracked Bill")
    timers = {}
    pressSell() pressSell()
    put(1, 2, 50, 20)
    drain()
    eq(table.concat(used, ","), "1:1")
    -- closing the vendor stops the rest
    put(1, 1, 6450, 2) put(1, 2, 50, 3) ns.Refresh()
    used = {}
    tap("vendor", "Silk Bandage") tap("vendor", "Cracked Bill")
    timers = {}
    pressSell() pressSell()
    ns.fire("MERCHANT_CLOSED")
    drain()
    eq(#used, 1)
    -- nothing while repairing or in a fight
    put(1, 1, 6450, 2) put(1, 2, 50, 3)
    ns.fire("MERCHANT_SHOW") ns.Refresh()
    used = {}
    InRepairMode = function() return true end
    tap("vendor", "Cracked Bill")
    timers = {}
    pressSell() pressSell()
    drain()
    eq(#used, 0)
    InRepairMode = nil
    InCombatLockdown = function() return true end
    tap("vendor", "Cracked Bill")
    pressSell() pressSell()
    drain()
    eq(#used, 0)
    -- many or rare items are pointed out
    InCombatLockdown = function() return false end
    ns.fire("MERCHANT_CLOSED")
    define(70, "Blue Thing", 4, 0, 500, 3)
    put(2, 1, 70, 1)
    ns.fire("MERCHANT_SHOW") ns.Refresh()
    tap("vendor", "Blue Thing")
    assert(MilkMoneySorter.note.text:find("1 rare or better", 1, true), MilkMoneySorter.note.text)
    for slot = 1, 8 do put(2, slot, 50, slot) put(3, slot, 50, slot) end
    ns.Refresh()
    for _, r in ipairs(sortRows("vendor")) do r.scripts.OnClick(r, "LeftButton") end
    -- a sale stops at 12 stacks, as many as the vendor buys back
    eq(#ns.SelectedForSale(), 12)
    assert(MilkMoneySorter.note.text:find("12 stacks is the most in one sale", 1, true), MilkMoneySorter.note.text)
    assert(sellLabel():find("^Sell 12 stacks"), sellLabel())
    local chosen, other
    for _, r in ipairs(sortRows("vendor")) do
        if r.check.shown then chosen = chosen or r else other = other or r end
    end
    other.scripts.OnClick(other, "LeftButton")              -- a thirteenth is not taken
    eq(#ns.SelectedForSale(), 12) eq(other.check.shown, false)
    chosen.scripts.OnClick(chosen, "LeftButton")            -- letting one go makes room
    eq(#ns.SelectedForSale(), 11)
    other.scripts.OnClick(other, "LeftButton")
    eq(#ns.SelectedForSale(), 12)
    used, timers = {}, {}
    pressSell() pressSell()
    for _ = 1, 40 do runTimers() end
    eq(#used, 12)
end)

test("sorting by hand: dragged, remembered, counted, and undone", function()
    vendorWorld()
    local ns = load()
    ns.fire("MERCHANT_SHOW")
    local vendor, auction = ns.result.vendor, ns.result.auction
    drag("auction", "Light Leather", "vendor")
    eq(ns.db.sorted[2318], "vendor")
    assert(sortNames("vendor"):find("Light Leather", 1, true))
    assert(ns.result.vendor > vendor and ns.result.auction < auction)     -- the panel follows
    eq(MilkMoney.Where(link(2318), 2318, 30), "vendor")                   -- and so do other addons
    drag("vendor", "Cracked Bill", "auction")
    eq(ns.db.sorted[50], "auction")
    assert(sortNames("auction"):find("Cracked Bill", 1, true))
    drag("vendor", "Light Leather", "keep")
    eq(ns.db.sorted[2318], nil) eq(ns.db.ignored[2318], "Light Leather")
    eq(sortNames("keep"), "Light Leather,Light Leather")      -- all of its stacks move
    drag("keep", "Light Leather", "auction")
    eq(ns.db.ignored[2318], nil) eq(ns.db.sorted[2318], "auction")
    -- (what a right-click does is its own test: it never sorts)
    local r = sortRow("auction", "Cracked Bill")
    r.scripts.OnEnter(r)
    assert(not table.concat(GameTooltip.lines, "|"):find("Right-click", 1, true))
    r.scripts.OnLeave(r)
    drag("auction", "Cracked Bill", "vendor")
    assert(sortNames("vendor"):find("Cracked Bill", 1, true))
    -- dropped nowhere, or back where it came from: nothing happens
    drag("vendor", "Cracked Bill", nil)
    drag("vendor", "Cracked Bill", "vendor")
    eq(ns.db.sorted[50], "vendor")
    -- a bound item can't go to auction, and says so
    put(1, 3, 2447, 1, { isBound = true }) ns.Refresh()
    drag("vendor", "Peacebloom", "auction")
    eq(ns.db.sorted[2447], nil)
    assert(MilkMoneySorter.note.text:find("can't be auctioned", 1, true), MilkMoneySorter.note.text)
    -- an item picked up from the bags can be dropped on a section
    GetCursorInfo = function() return "item", 6450, link(6450) end
    sortColumn("keep").scripts.OnReceiveDrag(sortColumn("keep"))
    eq(ns.db.ignored[6450], "Silk Bandage")
    GetCursorInfo = function() end
    -- the choice is saved
    ns.db.sorted[50] = "auction"
    local again = load(ns.db)
    eq(again.db.sorted[50], "auction") eq(again.db.sorted[2318], "auction")
end)

test("the sorting window: Keep newest first, and no Hearthstone", function()
    vendorWorld()
    define(6948, "Hearthstone", 15, 0, 0, 1)
    put(2, 1, 6948, 1)
    local ns = load()
    ns.fire("MERCHANT_SHOW")
    ns.Ignore(6948, link(6948))                             -- kept, and held by nothing else: still not shown
    ns.Refresh()
    eq(sortNames("keep"), "")
    ns.Ignore(50, link(50))                                 -- the junk first: worth least
    ns.Ignore(6450, link(6450))
    ns.Ignore(2447, link(2447))
    ns.Refresh()
    eq(sortNames("keep"), "Peacebloom,Silk Bandage,Cracked Bill")
    drag("keep", "Cracked Bill", "vendor")
    drag("vendor", "Cracked Bill", "keep")                  -- kept again: back on top
    eq(sortNames("keep"), "Cracked Bill,Peacebloom,Silk Bandage")
    eq(load(ns.db).db.keptAt[50], ns.db.keptAt[50])         -- the order is saved
end)

test("mana items are sold by characters without mana, whatever others keep", function()
    local function character(class)
        vendorWorld()
        define(3827, "Mana Potion", 0, 1, 120, 1)
        define(1179, "Ice Cold Milk", 0, 5, 6, 1)
        put(2, 1, 3827, 5) put(2, 2, 1179, 10)
        UnitClass = function() return "Class", class end
        -- another character of the account keeps both, and the bandages
        local ns = load({ version = 4, ignored = { [3827] = "Mana Potion", [1179] = "Ice Cold Milk", [6450] = "Silk Bandage" } })
        ns.fire("MERCHANT_SHOW")
        return ns
    end
    local mage = character("MAGE")
    for _, name in ipairs({ "Mana Potion", "Ice Cold Milk", "Silk Bandage" }) do
        assert(sortNames("keep"):find(name, 1, true), sortNames("keep"))
    end
    for _, class in ipairs({ "ROGUE", "WARRIOR" }) do
        local ns = character(class)
        eq(sortNames("keep"), "Silk Bandage")               -- everything else stays kept
        assert(sortNames("vendor"):find("Mana Potion", 1, true), sortNames("vendor"))
        assert(sortNames("vendor"):find("Ice Cold Milk", 1, true), sortNames("vendor"))
        eq(#ns.SelectedForSale(), 0)                        -- sorted to sell, but nothing chosen or sold
        eq(#used, 0)
        eq(MilkMoney.Where(link(3827), 3827, 5), "vendor")
        -- keeping one here is this character's own choice, and letting go leaves the others' keep alone
        drag("vendor", "Mana Potion", "keep")
        assert(ns.char.keptAnyway[3827] and sortNames("keep"):find("Mana Potion", 1, true), sortNames("keep"))
        eq(#ns.KeptList(), 2 + 0)
        tap("keep", "Mana Potion")
        eq(#ns.SelectedForSale(), 0)
        drag("keep", "Mana Potion", "vendor")
        eq(ns.char.keptAnyway[3827], nil)
        eq(ns.db.ignored[3827], "Mana Potion")
        eq(ns.db.ignored[1179], "Ice Cold Milk")
    end
end)

test("the sorting window opens where each switch says, all on to begin with", function()
    vendorWorld()
    local ns = load({ version = 4, sortWindow = true })
    for _, place in ipairs({ "vendor", "auction", "trade", "mail", "bags" }) do eq(ns.db.autoSort[place], true, place) end
    eq(ns.db.sortWindow, nil)
    local visit = { vendor = "MERCHANT", auction = "AUCTION_HOUSE", trade = "TRADE", mail = "MAIL" }
    local function shownNow() return MilkMoneySorter ~= nil and MilkMoneySorter.shown == true end
    for place, event in pairs(visit) do
        ns.fire(event .. "_SHOW")
        eq(shownNow(), true, place)
        ns.fire(event .. "_CLOSED")
        eq(shownNow(), false, place)
        ns.db.autoSort[place] = false                       -- its own switch, and only its own
        ns.fire(event .. "_SHOW")
        eq(shownNow(), false, place .. " off")
        ns.fire(event .. "_CLOSED")
        for other, otherEvent in pairs(visit) do
            if other ~= place then
                ns.fire(otherEvent .. "_SHOW") eq(shownNow(), true, other .. " with " .. place .. " off")
                ns.fire(otherEvent .. "_CLOSED")
            end
        end
        ns.db.autoSort[place] = true
    end
    -- only a vendor offers selling
    for _, event in ipairs({ "MAIL", "TRADE", "AUCTION_HOUSE" }) do
        ns.fire(event .. "_SHOW")
        eq(MilkMoneySorter.sell.shown, false, event)
        tap("vendor", "Cracked Bill")
        pressSell() pressSell() drain()
        eq(#used, 0, event) eq(#ns.SelectedForSale(), 0)
        ns.fire(event .. "_CLOSED")
    end
    -- and should another place be open along with a vendor, nothing is used: it could be mailed or traded
    for _, event in ipairs({ "MAIL", "TRADE", "AUCTION_HOUSE" }) do
        ns.fire("MERCHANT_SHOW")
        ns.fire(event .. "_SHOW")
        timers = {}
        tap("vendor", "Cracked Bill")
        pressSell() pressSell() drain()
        eq(#used, 0, "vendor and " .. event)
        ns.fire(event .. "_CLOSED") ns.fire("MERCHANT_CLOSED")
    end
end)

test("the sorting window with the bags", function()
    vendorWorld()
    local bagOpen, combat = false, false
    IsAnyBagOpen = function() return bagOpen end
    InCombatLockdown = function() return combat end
    tickers = {}
    local ns = load()
    local function look(open)
        bagOpen = open
        for _, tick in ipairs(tickers) do tick() end
        return MilkMoneySorter ~= nil and MilkMoneySorter.shown == true
    end
    eq(look(false), false)
    eq(look(true), true)
    eq(look(false), false)                                  -- and goes with them
    ns.db.autoSort.bags = false
    eq(look(true), false)
    look(false)
    ns.db.autoSort.bags = true
    combat = true                                           -- not in the middle of a fight
    eq(look(true), false)
    combat = false
    eq(look(true), false)                                   -- (they were already open)
    look(false)
    -- closed by hand while the bags stay open: it stays closed
    eq(look(true), true)
    MilkMoneySorter:Hide()
    eq(look(true), false)
    look(false)
    -- opened by hand: closing the bags leaves it
    SlashCmdList.MILKMONEY("sort")
    look(true)
    eq(look(false), true)
    SlashCmdList.MILKMONEY("sort")
    -- at a vendor that is switched off, the bags the game opens there don't bring it up
    ns.db.autoSort.vendor = false
    ns.fire("MERCHANT_SHOW")
    eq(look(true), false)
    ns.fire("MERCHANT_CLOSED")
    eq(look(false), false)
    -- up for the bags, then that vendor: it steps aside
    eq(look(true), true)
    ns.fire("MERCHANT_SHOW")
    eq(MilkMoneySorter.shown, false)
    ns.fire("MERCHANT_CLOSED")
    look(false)
    -- a vendor that is on keeps it up when the bags are closed there
    ns.db.autoSort.vendor = true
    ns.fire("MERCHANT_SHOW")
    look(true)
    eq(look(false), true)
    ns.fire("MERCHANT_CLOSED")
    eq(MilkMoneySorter.shown, false)
    -- without IsAnyBagOpen the bag windows are looked at
    IsAnyBagOpen = nil
    CreateFrame("Frame", "ContainerFrame1"):Show()
    ns.CheckBags()
    eq(MilkMoneySorter.shown, true)
    ContainerFrame1:Hide()
    ns.CheckBags()
    eq(MilkMoneySorter.shown, false)
end)

test("the sorting window's search looks through all three sections, and hides nothing it would sell", function()
    vendorWorld()
    local ns = load()
    ns.fire("MERCHANT_SHOW")
    ns.Ignore(2447, link(2447))
    ns.Refresh()
    local function typed(value)
        local box = MilkMoneySorter.search
        box:SetText(value) box.scripts.OnTextChanged(box)
    end
    tap("vendor", "Cracked Bill") tap("vendor", "Silk Bandage")
    pressSell()
    typed("BI")                                             -- the junk matches, the bandages don't
    eq(sortNames("vendor"), "Cracked Bill")
    eq(sortNames("keep"), "") eq(sortNames("auction"), "")
    eq(#ns.SelectedForSale(), 1)                            -- what is hidden is no longer chosen
    eq(sellLabel(), "Sell 1 stack for 56c")                 -- and the clicks start over
    eq(sortColumn("vendor").more.text, "1 of 2")
    eq(sortColumn("keep").empty.text, "No match")
    typed("e")
    assert(sortNames("keep") == "Peacebloom", sortNames("keep"))
    assert(sortNames("auction"):find("Light Leather", 1, true))
    typed("%")                                              -- plain text, not a pattern
    eq(sortNames("vendor") .. sortNames("keep") .. sortNames("auction"), "")
    eq(#ns.SelectedForSale(), 0)
    pressSell() pressSell() drain()
    eq(#used, 0)
    typed("")
    eq(sortNames("vendor"), "Silk Bandage,Cracked Bill")
    eq(#ns.SelectedForSale(), 0)                            -- nothing comes back chosen
    -- Escape clears it, and so does a new visit
    typed("bill")
    MilkMoneySorter.search.scripts.OnEscapePressed(MilkMoneySorter.search)
    eq(sortNames("vendor"), "Silk Bandage,Cracked Bill")
    typed("bill")
    ns.fire("MERCHANT_CLOSED") ns.fire("MERCHANT_SHOW")
    eq(sortNames("vendor"), "Silk Bandage,Cracked Bill")
    eq(MilkMoneySorter.search.text, "")
    -- search and order share a row under the title: search at the far left, the order at the far right
    local box, by = MilkMoneySorter.search, MilkMoneySorter.sortBy
    eq(box.point[1], "TOPLEFT") eq(box.point[2], 12)
    eq(by.point[1], "TOPRIGHT") eq(by.point[2], -12)
    eq(box.point[3], by.point[3])
    assert(box.point[3] < -24, box.point[3])
    -- Clear search is there only while a search is on, and takes it off
    local clear
    for _, f in ipairs(frames) do
        if f.kind == "Button" and f.text == "Clear search" and f.parent == MilkMoneySorter then clear = f end
    end
    eq(clear.shown, false)
    typed("bill")
    eq(clear.shown, true) eq(sortNames("vendor"), "Cracked Bill")
    clear.scripts.OnClick(clear)
    eq(clear.shown, false) eq(MilkMoneySorter.search.text, "")
    eq(sortNames("vendor"), "Silk Bandage,Cracked Bill")
    typed("bill")
    ns.fire("MERCHANT_CLOSED") ns.fire("MERCHANT_SHOW")     -- a new visit: no search, so no button
    eq(clear.shown, false)
    -- the Settings button at the top right opens the window's own page; no line of text under the title
    eq(MilkMoneySorter.status, nil)
    MilkMoneySorter.settings.scripts.OnClick(MilkMoneySorter.settings)
    eq(Settings.opened[#Settings.opened], 8)
    ns.OpenOptions()
    eq(Settings.opened[#Settings.opened], 7)
end)

test("the sorting window's old place over the bags is moved, a chosen one kept", function()
    world()
    eq(table.concat(load({ version = 4, sortPoint = { "RIGHT", "RIGHT", -60, 0 } }).db.sortPoint, ","), "CENTER,CENTER,40,40")
    world()
    eq(table.concat(load({ version = 4, sortPoint = { "TOP", "TOP", 5, -5 } }).db.sortPoint, ","), "TOP,TOP,5,-5")
end)

local function pageColumn(section)
    for _, f in ipairs(frames) do
        if f.info and f.view and not f.view.sell and f.section == section then return f end
    end
    error("no column on the page: " .. section)
end
local function pageNames(section)
    local out = {}
    for _, r in ipairs(pageColumn(section).rows) do
        if r.shown then out[#out + 1] = r.row.name end
    end
    return table.concat(out, ",")
end
local function pageRow(section, name)
    for _, r in ipairs(pageColumn(section).rows) do
        if r.shown and r.row.name == name then return r end
    end
    error("no " .. name .. " in " .. section .. " on the page: " .. pageNames(section))
end
local function pageDrag(section, name, to)
    local r = pageRow(section, name)
    r.scripts.OnDragStart(r)
    for _, key in ipairs({ "keep", "vendor", "auction" }) do pageColumn(key).mouseOver = key == to end
    r.scripts.OnDragStop(r)
    for _, key in ipairs({ "keep", "vendor", "auction" }) do pageColumn(key).mouseOver = false end
end

test("the Items page is the sorting window's view, with nothing to sell by", function()
    vendorWorld()
    local ns = load()
    ns.fire("MERCHANT_SHOW")                                -- even at a vendor
    MilkMoneySorter:Hide()
    ns.OpenWindow("sell")
    eq(pageNames("vendor"), "Silk Bandage,Cracked Bill")
    eq(pageNames("auction"), "Light Leather,Light Leather,Peacebloom")
    for _, key in ipairs({ "keep", "vendor", "auction" }) do
        eq(pageColumn(key).glow[1].shown, false)
        assert(not pageColumn(key).title.text:find("HERE", 1, true))
        eq(pageColumn(key).view.sellButton, nil)
    end
    -- clicking selects nothing, and nothing can be sold from here
    local r = pageRow("vendor", "Cracked Bill")
    for _ = 1, 5 do r.scripts.OnClick(r, "LeftButton") end
    eq(#ns.SelectedForSale(), 0) eq(r.check.shown, false) eq(#used, 0)
    r.scripts.OnEnter(r) r.scripts.OnLeave(r)
    assert(not table.concat(GameTooltip.lines, "|"):find("select it for selling", 1, true))
    -- sorting by drag, as in the window
    pageDrag("auction", "Peacebloom", "keep")
    eq(ns.db.ignored[2447], "Peacebloom") eq(pageNames("keep"), "Peacebloom")
    pageDrag("keep", "Peacebloom", "vendor")
    eq(ns.db.ignored[2447], nil) eq(ns.db.sorted[2447], "vendor")
    -- an item picked up from the bags is dropped on a section
    GetCursorInfo = function() return "item", 2318, link(2318) end
    pageColumn("keep").scripts.OnReceiveDrag(pageColumn("keep"))
    eq(ns.db.ignored[2318], "Light Leather")
    GetCursorInfo = function() end
    -- a refusal is said on the page
    put(1, 1, 6450, 4, { isBound = true }) ns.Refresh() ns.RefreshWindow()
    pageDrag("vendor", "Silk Bandage", "auction")
    assert(pageColumn("keep").view.note.text:find("can't be auctioned", 1, true), pageColumn("keep").view.note.text)
    -- its search
    local box, view = pageColumn("keep").view.search, pageColumn("keep").view
    eq(box.point[1], "TOPLEFT") eq(view.sortButton.point[1], "TOPRIGHT")     -- the same row on the page
    eq(view.clearButton.shown, false)
    box:SetText("leather") box.scripts.OnTextChanged(box)
    eq(pageNames("keep"), "Light Leather,Light Leather") eq(pageNames("vendor"), "")
    eq(view.clearButton.shown, true)
    view.clearButton.scripts.OnClick(view.clearButton)
    eq(view.clearButton.shown, false) eq(box.text, "")
    assert(pageNames("vendor") ~= "")
    -- the mouse wheel and the page's height
    pageColumn("vendor").scripts.OnMouseWheel(pageColumn("vendor"), -1)
    assert(pageColumn("keep").view.height <= 538, pageColumn("keep").view.height)
end)

test("kept items that aren't in the bags are on the Items page, and can be let go", function()
    vendorWorld()
    local ns = load()
    ns.Ignore(6450, link(6450))
    ns.db.ignored[999], ns.db.ignored[998] = "Old Thing", "Older Thing"
    ns.OpenWindow("sell")
    assert(pageNames("keep"):find("Old Thing", 1, true), pageNames("keep"))
    local r = pageRow("keep", "Old Thing")
    eq(r.value.text, "not in bags") eq(r.name.text, "Old Thing")
    r.scripts.OnEnter(r) r.scripts.OnLeave(r)
    r.scripts.OnClick(r, "RightButton")                     -- nothing
    eq(ns.db.ignored[999], "Old Thing")
    pageDrag("keep", "Old Thing", "auction")                -- dragging it out of Keep lets it go
    eq(ns.db.ignored[999], nil)
    pageDrag("keep", "Older Thing", "vendor")               -- nothing is known of it: it is only let go
    eq(ns.db.ignored[998], nil) eq(ns.db.sorted[998], nil)
    -- the window shows only what is in the bags
    ns.db.ignored[999] = "Old Thing"
    ns.OpenSorter()
    assert(not sortNames("keep"):find("Old Thing", 1, true), sortNames("keep"))
end)

test("sort by: last added to begin with, then A to Z, then value, for window and page", function()
    vendorWorld()
    define(8801, "Apple", 0, 5, 1, 1)
    local ns = load()
    ns.fire("MERCHANT_SHOW")
    local b = MilkMoneySorter.sortBy
    eq(ns.db.sortBy, "recent") eq(b.text, "Sort: Last added")
    eq(sortNames("vendor"), "Silk Bandage,Cracked Bill")      -- nothing known to be newer: by value
    put(2, 1, 8801, 1)                                        -- looted: on top, though worth least
    ns.Refresh()
    eq(sortNames("vendor"), "Apple,Silk Bandage,Cracked Bill")
    put(1, 2, 50, 5)                                        -- more of the junk: now it is the newest
    ns.Refresh()
    eq(sortNames("vendor"), "Cracked Bill,Apple,Silk Bandage")
    -- moving and splitting stacks adds nothing
    bags[2][2] = bags[1][1] bags[1][1] = nil
    ns.Refresh()
    eq(sortNames("vendor"), "Cracked Bill,Apple,Silk Bandage")
    -- moved by hand counts as added
    drag("vendor", "Silk Bandage", "keep")
    drag("keep", "Silk Bandage", "vendor")
    eq(sortNames("vendor"), "Silk Bandage,Cracked Bill,Apple")
    -- bags that read as empty for a moment forget nothing
    local saved = bags
    bags = {}
    ns.Refresh()
    bags = saved
    ns.Refresh()
    eq(sortNames("vendor"), "Silk Bandage,Cracked Bill,Apple")
    -- the order is kept through a reload
    local again = load(ns.db, MilkMoneyCharDB, ns.history)
    eq(again.char.bagAdded[8801].at, ns.char.bagAdded[8801].at)
    b.scripts.OnClick(b)
    eq(ns.db.sortBy, "name") eq(b.text, "Sort: A to Z")
    eq(sortNames("vendor"), "Apple,Cracked Bill,Silk Bandage")
    b.scripts.OnClick(b)
    eq(ns.db.sortBy, "value") eq(b.text, "Sort: Value")
    eq(sortNames("vendor"), "Silk Bandage,Cracked Bill,Apple")
    b.scripts.OnEnter(b) b.scripts.OnLeave(b)
    -- the page has the same button and the same choice
    ns.OpenWindow("sell")
    local pb = pageColumn("keep").view.sortButton
    eq(pb.text, "Sort: Value")
    pb.scripts.OnClick(pb)
    eq(ns.db.sortBy, "recent") eq(pb.text, "Sort: Last added")
    eq(b.text, "Sort: Last added")                          -- the window, still up, follows
    ns.db.sortBy = "nonsense"
    ns.Refresh()
    eq(b.text, "Sort: Last added")
end)

test("closing a vendor, auction house, mailbox or trade closes the window, bags open or not", function()
    vendorWorld()
    local bagOpen = false
    IsAnyBagOpen = function() return bagOpen end
    tickers = {}
    local ns = load()
    local function look() for _, tick in ipairs(tickers) do tick() end end
    for _, event in ipairs({ "MERCHANT", "AUCTION_HOUSE", "MAIL", "TRADE" }) do
        ns.fire(event .. "_SHOW")
        bagOpen = true                                      -- the game opens the bags there
        look()
        eq(MilkMoneySorter.shown, true, event)
        ns.fire(event .. "_CLOSED")                         -- and they are still open
        eq(MilkMoneySorter.shown, false, event)
        look() look()
        eq(MilkMoneySorter.shown, false, event .. " came back")
        bagOpen = false
        look()
    end
    -- bags first, then a vendor: closing it still closes the window
    bagOpen = true look()
    eq(MilkMoneySorter.shown, true)
    ns.fire("MERCHANT_SHOW") ns.fire("MERCHANT_CLOSED")
    eq(MilkMoneySorter.shown, false)
    -- with two places open, it stays for the one still there
    ns.fire("MERCHANT_SHOW") ns.fire("MAIL_SHOW") ns.fire("MAIL_CLOSED")
    eq(MilkMoneySorter.shown, true)
    ns.fire("MERCHANT_CLOSED")
    eq(MilkMoneySorter.shown, false)
    -- opened again afterwards by opening the bags afresh
    bagOpen = false look()
    bagOpen = true look()
    eq(MilkMoneySorter.shown, true)
end)

test("a mailbox or auction house whose closing is never announced doesn't block selling or hold the window", function()
    for _, place in ipairs({ "MAIL", "AUCTION_HOUSE" }) do
        vendorWorld()
        define(159, "Refreshing Spring Water", 0, 5, 1, 1)
        put(2, 1, 159, 20)
        UnitClass = function() return "Rogue", "ROGUE" end
        local ns = load()
        ns.fire(place .. "_SHOW")                           -- and no CLOSED ever comes
        ns.fire("MERCHANT_SHOW")
        tap("vendor", "Refreshing Spring Water")
        printed = {}
        pressSell() pressSell()
        drain()
        eq(table.concat(used, ","), "2:1", place .. ": " .. strip(table.concat(printed, "|")))
        ns.fire("MERCHANT_CLOSED")
        eq(MilkMoneySorter.shown, false, place)
    end
end)

test("the game's own word that a window closed counts too", function()
    vendorWorld()
    Enum.PlayerInteractionType = { Merchant = 5, TradePartner = 1, MailInfo = 17, Auctioneer = 21 }
    local ns = load()
    for event, kind in pairs({ MAIL = 17, AUCTION_HOUSE = 21, TRADE = 1, MERCHANT = 5 }) do
        ns.fire(event .. "_SHOW")
        eq(MilkMoneySorter.shown, true, event)
        ns.fire("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", 999)   -- some other window
        eq(MilkMoneySorter.shown, true, event)
        ns.fire("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", kind)
        eq(MilkMoneySorter.shown, false, event)
    end
end)

test("a stack that isn't sold says why, and two quick clicks sell", function()
    vendorWorld()
    local ns = load()
    ns.db.sortBy = "value"
    ns.fire("MERCHANT_SHOW")
    tap("vendor", "Cracked Bill")
    pressSell()
    timers = {}
    pressSell(0)                                            -- the same instant: it counts
    drain()
    eq(table.concat(used, ","), "1:2")
    used = {}
    put(1, 2, 50, 3) ns.Refresh()
    local function said(setup)
        ns.fire("MERCHANT_CLOSED") ns.fire("MERCHANT_SHOW")
        tap("vendor", "Cracked Bill")
        timers, printed = {}, {}
        pressSell()
        setup()
        pressSell()
        drain()
        return strip(table.concat(printed, "|"))
    end
    local out = said(function() InRepairMode = function() return true end end)
    assert(out:find("Cracked Bill was not sold: the repair cursor is on.", 1, true), out)
    InRepairMode = nil
    out = said(function() bags[1][2].isLocked = true end)
    assert(out:find("Cracked Bill was not sold: the game has it locked.", 1, true), out)
    bags[1][2].isLocked = nil
    eq(#used, 0)
end)

test("selling from the bags themselves updates the window at once", function()
    vendorWorld()
    local ns = load()
    ns.fire("MERCHANT_SHOW")
    tap("vendor", "Cracked Bill") tap("vendor", "Silk Bandage")
    pressSell()
    C_Container.UseContainerItem(1, 2)                      -- the player sells the junk from the bags
    timers = {}
    ns.fire("BAG_UPDATE_DELAYED")
    runTimers()
    eq(sortNames("vendor"), "Silk Bandage")
    eq(#ns.SelectedForSale(), 1)                            -- what is gone is no longer chosen
    eq(sellLabel():match("^Sell 1 stack"), "Sell 1 stack")  -- and the clicks start over
    -- and the menu's Items page likewise
    ns.OpenWindow("sell")
    C_Container.UseContainerItem(1, 1)
    ns.fire("BAG_UPDATE_DELAYED") runTimers()
    eq(pageNames("vendor"), "") eq(sortNames("vendor"), "")
end)

-- a game that also has a bank, letters and trades; the hand (cursor) holds what was picked up
local hand, letterSlots, tradeSlots, picked
local function movingWorld()
    vendorWorld()
    hand, letterSlots, tradeSlots, picked = nil, {}, {}, {}
    GetCursorInfo = function() if hand then return "item", hand.id end end
    ClearCursor = function() hand = nil end
    C_Container.PickupContainerItem = function(bag, slot)
        picked[#picked + 1] = bag .. ":" .. slot
        hand = { id = bags[bag][slot].itemID, bag = bag, slot = slot }
    end
    GetSendMailItem = function(i) return letterSlots[i] and "n", letterSlots[i] end
    ClickSendMailItemButton = function(i) if hand and hand.id ~= 2447 then letterSlots[i] = hand.id hand = nil end end
    GetTradePlayerItemInfo = function(i) return tradeSlots[i] and "n" or "" end
    ClickTradeButton = function(i) if hand then tradeSlots[i] = hand.id hand = nil end end
end
local function right(section, name, wait)
    stamp = stamp + (wait or 1)
    local r = sortRow(section, name)
    r.scripts.OnClick(r, "RightButton")
end

test("right-click at a vendor sells that one stack, never a kept one", function()
    movingWorld()
    local ns = load()
    ns.fire("MERCHANT_SHOW")
    ns.Ignore(2447, link(2447))
    ns.Refresh()
    right("keep", "Peacebloom")
    eq(#used, 0)
    assert(MilkMoneySorter.note.text:find("Peacebloom was not sold: it is kept.", 1, true), MilkMoneySorter.note.text)
    right("vendor", "Cracked Bill")
    eq(table.concat(used, ","), "1:2")
    eq(#picked, 0)
    -- the list closes up: a second quick click must not sell what moved into place
    right("vendor", "Silk Bandage", 0.1)
    eq(#used, 1)
    right("vendor", "Silk Bandage")
    eq(table.concat(used, ","), "1:2,1:1")
    -- a stack that changed, a locked one, the repair cursor, a fight, a full hand: nothing
    put(1, 1, 6450, 4) put(1, 2, 50, 3) ns.Refresh()
    used = {}
    bags[1][2].stackCount = 9
    right("vendor", "Cracked Bill")
    bags[1][2].isLocked = true ns.Refresh()
    right("vendor", "Cracked Bill")
    bags[1][2].isLocked = nil
    InRepairMode = function() return true end right("vendor", "Cracked Bill") InRepairMode = nil
    InCombatLockdown = function() return true end right("vendor", "Cracked Bill")
    InCombatLockdown = function() return false end
    hand = { id = 1 } right("vendor", "Cracked Bill") hand = nil
    eq(#used, 0)
end)

test("right-click does nothing without a place for the item, on the Items page, or at the auction house", function()
    movingWorld()
    local ns = load()
    ns.OpenSorter()
    right("vendor", "Cracked Bill")                         -- using it here would use the item
    ns.fire("AUCTION_HOUSE_SHOW")
    right("auction", "Peacebloom")
    ns.fire("AUCTION_HOUSE_CLOSED")
    ns.fire("MERCHANT_SHOW")
    ns.fire("TRADE_SHOW")                                   -- two places: no telling which is meant
    right("vendor", "Cracked Bill")
    eq(#used, 0) eq(#picked, 0)
    ns.fire("TRADE_CLOSED") ns.fire("MERCHANT_CLOSED")
    ns.fire("MERCHANT_SHOW")
    ns.OpenWindow("sell")
    local r = pageRow("vendor", "Cracked Bill")
    stamp = stamp + 5
    r.scripts.OnClick(r, "RightButton")
    eq(#used, 0) eq(#picked, 0)
end)

test("right-click puts a stack in the bank, only while the bank is open", function()
    movingWorld()
    local banking = true
    Enum.PlayerInteractionType = { Banker = 8 }
    C_PlayerInteractionManager = { IsInteractingWithNpcOfType = function(kind) return kind == 8 and banking end }
    local ns = load()
    ns.OpenSorter()
    ns.fire("BANKFRAME_OPENED")
    ns.Ignore(2447, link(2447))
    ns.Refresh()
    right("keep", "Peacebloom")                             -- keeping is no reason not to bank it
    eq(#used, 1) eq(#picked, 0)
    banking = false                                         -- walked off, and nothing said so
    right("vendor", "Cracked Bill")
    eq(#used, 1)
    ns.fire("BANKFRAME_CLOSED")
    eq(MilkMoneySorter.shown, false)                        -- and the window goes with the bank
    ns.OpenSorter()
    right("vendor", "Cracked Bill")
    eq(#used, 1)
    -- the game's other word for it, and a vendor afterwards sells as ever
    ns.fire("BANKFRAME_OPENED")
    ns.fire("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", 8)
    eq(MilkMoneySorter.shown, false)
    ns.fire("BANKFRAME_OPENED")
    ns.fire("MERCHANT_SHOW")
    right("vendor", "Cracked Bill")
    eq(#used, 2)
end)

test("right-click adds a stack to a letter or a trade, and never uses it", function()
    movingWorld()
    local ns = load()
    ns.fire("MAIL_SHOW")
    letterSlots[1] = 99
    -- changed since the window last looked: not moved, whatever is in the slot now
    bags[1][2].stackCount = 9
    right("vendor", "Cracked Bill")
    eq(#picked, 0) eq(#used, 0) eq(letterSlots[2], nil)
    bags[1][2].stackCount = 2
    ns.Refresh()
    right("vendor", "Cracked Bill")
    eq(letterSlots[2], 50) eq(table.concat(picked, ","), "1:2") eq(hand, nil) eq(#used, 0)
    right("auction", "Peacebloom")                          -- the game won't take this one: back it goes
    eq(hand, nil) eq(#used, 0)
    assert(MilkMoneySorter.note.text:find("Peacebloom can't go there.", 1, true), MilkMoneySorter.note.text)
    for i = 1, 12 do letterSlots[i] = 1 end
    picked = {}
    right("vendor", "Silk Bandage")
    eq(#picked, 0)
    assert(MilkMoneySorter.note.text:find("no free slot", 1, true), MilkMoneySorter.note.text)
    ns.fire("MAIL_CLOSED")
    ns.fire("TRADE_SHOW")
    right("vendor", "Silk Bandage")
    eq(tradeSlots[1], 6450) eq(table.concat(picked, ","), "1:1") eq(#used, 0)
    for i = 1, 6 do tradeSlots[i] = 1 end
    picked = {}
    right("vendor", "Cracked Bill")
    eq(#picked, 0) eq(#used, 0)
    ns.fire("TRADE_CLOSED")
end)

local function attachButton()
    for _, f in ipairs(frames) do
        if f.kind == "Button" and f.text == "Attach all" and f.scripts.OnClick then
            return f
        end
    end
end

test("Attach all puts the To auction stacks on the letter, only at the mailbox, and never uses one", function()
    movingWorld()
    local ns = load()
    ns.OpenSorter()
    local b = attachButton()
    eq(b.shown, false)                                      -- no mailbox
    ns.fire("MAIL_SHOW")
    eq(b.shown, true)
    local listed = #ns.Sections().auction
    assert(listed > 0)
    local sorted = { #ns.Sections().vendor, listed }
    b.scripts.OnEnter(b) b.scripts.OnLeave(b)
    letterSlots[1] = 99
    b.scripts.OnClick(b)
    local on = 0
    for i = 2, 12 do if letterSlots[i] then on = on + 1 end end
    eq(#used, 0) eq(hand, nil) eq(letterSlots[1], 99)
    for _, row in ipairs(ns.Sections().auction) do
        if row.itemID == 2447 then eq(on, listed - 1)       -- the game refuses this one in the test
        end
    end
    assert(on >= 1 and #picked >= on)
    assert(MilkMoneySorter.note.text:find("Attached " .. on .. " stack", 1, true), MilkMoneySorter.note.text)
    for _, slot in ipairs(picked) do                        -- only what is listed under To auction
        local found = false
        for _, row in ipairs(ns.Sections().auction) do found = found or (row.bag .. ":" .. row.slot) == slot end
        assert(found, slot)
    end
    eq(#ns.Sections().vendor, sorted[1]) eq(#ns.Sections().auction, sorted[2])  -- nothing is re-sorted
    -- a full letter takes nothing more, and says so
    for i = 1, 12 do letterSlots[i] = 1 end
    picked = {}
    b.scripts.OnClick(b)
    eq(#picked, 0)
    assert(MilkMoneySorter.note.text:find("The letter is full", 1, true), MilkMoneySorter.note.text)
    -- not with a second place open, in a fight, with a full hand, or after the mailbox has closed
    letterSlots = {}
    ns.fire("TRADE_SHOW")
    eq(b.shown, false)
    b.scripts.OnClick(b)
    ns.fire("TRADE_CLOSED")
    InCombatLockdown = function() return true end b.scripts.OnClick(b)
    InCombatLockdown = function() return false end
    hand = { id = 1 } b.scripts.OnClick(b) hand = nil
    ns.fire("MAIL_CLOSED")
    b.scripts.OnClick(b)
    eq(#picked, 0) eq(#used, 0)
    -- the menu's Items page has no such button
    local count = 0
    ns.OpenWindow("sell")
    for _, f in ipairs(frames) do if f.kind == "Button" and f.text == "Attach all" then count = count + 1 end end
    eq(count, 1)
end)

local function sellAllButton()
    return sortColumn("vendor").sellAll
end

test("Sell all chooses what To vendor lists, and sells it only on a second click", function()
    vendorWorld()
    local ns = load()
    ns.OpenSorter()
    local b = sellAllButton()
    eq(b.shown, false)                                      -- no vendor
    ns.fire("MERCHANT_SHOW")
    eq(b.shown, true) eq(b.text, "Sell all")
    ns.Ignore(6450, link(6450))
    put(1, 3, 2447, 1)
    ns.Refresh()
    local listed = #ns.Sections().vendor
    assert(listed >= 1)
    tap("auction", "Light Leather")                          -- chosen by hand from another section: not part of it
    b.scripts.OnEnter(b) b.scripts.OnLeave(b)
    local function click() b.scripts.OnClick(b, "LeftButton") end
    click()
    eq(#used, 0) eq(b.text, "Confirm") eq(#ns.SelectedForSale(), listed)
    for _, row in ipairs(ns.SelectedForSale()) do
        assert(row.itemID ~= 6450, "a kept stack")
        eq(sortRow("vendor", row.name).check.shown, true)    -- what will sell is shown as chosen
    end
    drain()                                                 -- left too long: it must be asked again
    eq(#used, 0) eq(b.text, "Sell all")
    click()
    eq(#used, 0)
    timers = {}
    click()
    drain()
    eq(#used, listed)
    for _, slot in ipairs(used) do assert(slot ~= "1:1", "the kept bandages were sold") end
    -- a choice that changes between the clicks is asked about again
    used = {}
    put(1, 2, 50, 3) ns.Refresh()
    click()
    put(1, 2, 50, 9) ns.Refresh()
    eq(b.text, "Sell all")
    click()
    eq(#used, 0) eq(b.text, "Confirm")
    -- the Sell button along the bottom confirms it too
    timers = {}
    pressSell()
    drain()
    assert(#used >= 1)
    -- not in a fight, with another place open, or once the vendor is gone
    used = {}
    put(1, 2, 50, 3) ns.Refresh()
    InCombatLockdown = function() return true end click() click()
    InCombatLockdown = function() return false end
    ns.fire("TRADE_SHOW")
    eq(b.shown, false)
    click() click()
    drain()
    eq(#used, 0)
    ns.fire("TRADE_CLOSED") ns.fire("MERCHANT_CLOSED")
    click() click()
    drain()
    eq(#used, 0)
end)

test("Sell all takes twelve stacks at most, and only what a search shows", function()
    vendorWorld()
    for slot = 1, 8 do put(2, slot, 50, slot) put(3, slot, 50, slot) end
    local ns = load()
    ns.fire("MERCHANT_SHOW")
    local b = sellAllButton()
    local function click() b.scripts.OnClick(b, "LeftButton") end
    click()
    eq(#ns.SelectedForSale(), 12)
    timers = {}
    click()
    drain()
    eq(#used, 12)
    used = {}
    ns.Refresh()
    MilkMoneySorter.search:SetText("bandage") MilkMoneySorter.search.scripts.OnTextChanged(MilkMoneySorter.search)
    click()
    for _, row in ipairs(ns.SelectedForSale()) do eq(row.name, "Silk Bandage") end
    timers = {}
    click()
    drain()
    for _, slot in ipairs(used) do eq(slot, "1:1") end
    MilkMoneySorter.search:SetText("") MilkMoneySorter.search.scripts.OnTextChanged(MilkMoneySorter.search)
    -- a match far down the list, past where a sale would be full, is still found
    define(71, "Tiny Pebble", 15, 0, 1, 1)
    put(1, 3, 71, 1)
    for slot = 1, 8 do put(2, slot, 50, slot) put(3, slot, 50, slot) end  -- more than a sale takes, again
    ns.db.sortBy = "value"
    ns.Refresh()
    MilkMoneySorter.search:SetText("pebble") MilkMoneySorter.search.scripts.OnTextChanged(MilkMoneySorter.search)
    click()
    eq(#ns.SelectedForSale(), 1) eq(ns.SelectedForSale()[1].name, "Tiny Pebble")
end)

-- The loot history and stats ------------------------------------------------------------------------
local SPELL_NAMES = { [8613] = "Skinning", [2575] = "Mining", [2366] = "Herb Gathering", [3365] = "Opening",
    [1804] = "Pick Lock", [921] = "Pick Pocket", [13262] = "Disenchant", [99001] = "Mining", [133] = "Fireball" }
local NODE = "GameObject-0-1-2-3-1731-00000001"
local function lootWorld()
    farmWorld(KOBOLD, "Kobold Miner")
    C_Spell = { GetSpellName = function(id) return SPELL_NAMES[id] end }
    local ns = load()
    return ns
end
local function cast(ns, id) ns.fire("UNIT_SPELLCAST_SENT", "player", "Thing", "guid", id) end
local function take(ns, slots, coin)
    lootWindow(slots)
    ns.fire("LOOT_OPENED")
    for i, slot in ipairs(slots) do
        if slot.item then ns.fire("LOOT_SLOT_CLEARED", i) end
    end
    if coin then pay(ns, coin) end
    ns.fire("LOOT_CLOSED")
end
local function logged(ns)
    local out = {}
    for _, e in ipairs(ns.history.loot) do out[#out + 1] = e.id .. "x" .. e.n .. ":" .. e.k end
    return table.concat(out, ",")
end
local function stats(ns) return ns.StatTotals({ allChars = false }, time()) end

test("loot is listed as it is taken, with what it came from", function()
    local ns = lootWorld()
    take(ns, { { coin = 250, from = { KOBOLD, 250 } }, { item = 2318, count = 2, from = { KOBOLD, 2 } } }, 250)
    eq(logged(ns), "2318x2:kill")
    local e = ns.history.loot[1]
    eq(e.z, "Elwynn Forest") eq(e.from, "Kobold Miner") assert(e.v > 0) eq(e.t, time())
    eq(stats(ns).bodies, 1) eq(stats(ns).items, 2) eq(stats(ns)["coin:kill"], 250)
    -- the same corpse looted again is not another body
    take(ns, { { item = 2318, count = 1, from = { KOBOLD, 1 } } })
    eq(stats(ns).bodies, 1)
    -- two corpses in one window are two; a corpse with only coin counts too
    take(ns, { { item = 2318, count = 1, from = { KOBOLD2, 1 } }, { item = 2447, count = 1, from = { "Creature-0-1-2-3-299-00009", 1 } } })
    take(ns, { { coin = 7, from = { "Creature-0-1-2-3-299-00010", 7 } } }, 7)
    eq(stats(ns).bodies, 4)
    -- what is left in the window was not looted
    local before = #ns.history.loot
    lootWindow({ { item = 6450, count = 1, from = { KOBOLD, 1 } } })
    ns.fire("LOOT_OPENED") ns.fire("LOOT_CLOSED")
    eq(#ns.history.loot, before)
    -- nothing with history off
    ns.db.record = false
    take(ns, { { item = 2318, count = 1, from = { "Creature-0-1-2-3-299-00011", 1 } } })
    eq(#ns.history.loot, before) eq(stats(ns).bodies, 4)
end)

test("the game's functions for using bag items and casting are left alone", function()
    vendorWorld()
    UseContainerItem, UseItemByName, UseInventoryItem, CastSpellByName = function() end, function() end,
        function() end, function() end
    local functions = { UseContainerItem = UseContainerItem, UseItemByName = UseItemByName,
        UseInventoryItem = UseInventoryItem, CastSpellByName = CastSpellByName }
    local bagUse, bagPickup = C_Container.UseContainerItem, C_Container.PickupContainerItem
    local ns = load()
    ns.OpenSorter() ns.OpenWindow("overview")
    -- an addon on any of these can have the game refuse to use an item: learning a recipe, for one
    eq(C_Container.UseContainerItem, bagUse) eq(C_Container.PickupContainerItem, bagPickup)
    for name, original in pairs(functions) do eq(_G[name], original) end
    UseContainerItem, UseItemByName, UseInventoryItem, CastSpellByName = nil, nil, nil, nil
end)

test("skinning, mining, herbs, chests, lockboxes, fishing and pockets are told apart", function()
    local ns = lootWorld()
    local function one(spell, guid, id, count)
        if spell then cast(ns, spell) end
        take(ns, { { item = id or 2318, count = count or 1, from = { guid, count or 1 } } })
        return ns.history.loot[#ns.history.loot].k
    end
    eq(one(8613, KOBOLD, 2318, 3), "skin")
    eq(one(2575, NODE), "mine")
    eq(one(99001, NODE), "mine")                            -- a higher rank, the same name: the same vein
    eq(one(2366, "GameObject-0-1-2-3-1618-00000002", 2447), "herb")
    eq(one(3365, "GameObject-0-1-2-3-2850-00000003"), "chest")
    eq(one(nil, "GameObject-0-1-2-3-9999-00000004"), "object")  -- no telling what it was: not called a chest
    eq(one(921, KOBOLD2), "pickpocket")
    eq(one(3365, KOBOLD2), "kill")                          -- a chest's cast says nothing about a corpse
    eq(one(133, KOBOLD), "kill")                            -- nor does a fireball
    cast(ns, 8613) clock = clock + 60
    eq(one(nil, KOBOLD), "kill")                            -- long ago
    eq(one(nil, KOBOLD), "kill")                            -- and a cast explains one window only
    IsFishingLoot = function() return true end
    eq(one(nil, "GameObject-0-1-2-3-35591-00000005"), "fish")
    eq(one(nil, "GameObject-0-1-2-3-35591-00000005"), "fish")
    IsFishingLoot = nil
    C_Item.GetItemIDByGUID = function(guid) return guid == "Item-1-0-1" and 4634 or 5524 end
    eq(one(nil, "Item-1-0-1", 6450, 2), "lockbox")
    eq(one(nil, "Item-1-0-2", 6450), "container")           -- a clam is no lockbox
    cast(ns, 13262)
    eq(one(13262, "Item-1-0-3"), "disenchant")
    -- where the game can't say what the loot came from, the box locked in the bags is the one being opened
    C_Item.GetItemIDByGUID = function() return nil end
    eq(one(nil, "Item-1-0-4", 6450), "container")           -- nothing seen locked
    put(2, 1, 4634)
    ns.fire("ITEM_LOCK_CHANGED", 2, 1)                      -- not locked: only put there
    ns.fire("ITEM_LOCK_CHANGED", 16)                        -- something worn
    eq(one(nil, "Item-1-0-5", 6450), "container")
    bags[2][1].isLocked = true
    ns.fire("ITEM_LOCK_CHANGED", 2, 1)
    eq(one(nil, "Item-1-0-6", 6450), "lockbox")
    local s = stats(ns)
    eq(s.skins, 1) eq(s.leather, 3) eq(s.veins, 1) eq(s.ore, 2) eq(s.herbs, 1) eq(s.chests, 1)
    eq(s.catches, 2) eq(s.lockboxes, 2) eq(s.pockets, 1) eq(s.disenchants, 1)
    assert(s["value:lockbox"] > 0)
    clock = nil
end)

test("quests: how many, their gold, and their rewards in the list", function()
    local ns = lootWorld()
    GetQuestReward = function() end
    GetNumQuestRewards = function() return 1 end
    GetQuestItemLink = function() return link(6450) end
    GetQuestItemInfo = function() return "n", "t", 2 end
    ns.StartLoot()
    GetQuestReward(0)
    ns.fire("QUEST_TURNED_IN", 5, 0, 1200)
    ns.fire("QUEST_TURNED_IN", 6, 0, 0)                     -- no gold: still a quest done
    local s = stats(ns)
    eq(s.quests, 2) eq(s.questGold, 1200) eq(s.items, 0)    -- a reward is no item looted
    eq(logged(ns), "6450x2:quest")
end)

local function fill(ns, n)
    -- n pickups, the oldest first; every 10th is leather, the rest bandages, with rising worth
    local list = ns.history.loot
    for i = 1, n do
        local id = i % 10 == 0 and 2318 or 6450
        list[#list + 1] = { t = time() - (n - i), c = ns.CharKey(), id = id, link = link(id), n = 1, v = i, k = "kill",
            from = "Mob " .. i, z = i <= 5 and "Old Zone" or "Elwynn Forest" }
    end
end

test("the list keeps the last 2000 pickups; counts by item keep every one", function()
    local ns = lootWorld()
    fill(ns, 2000)
    take(ns, { { item = 2318, count = 4, from = { KOBOLD, 4 } } })
    eq(#ns.history.loot, 2000)
    eq(ns.history.loot[2000].n, 4) eq(ns.history.loot[1].from, "Mob 2")
    local char = ns.CharData()
    char.itemTotals = { [2318] = { name = "Light Leather", link = link(2318), n = 5000, v = 900000, times = 3000, zones = { ["Elwynn Forest"] = 5000 }, last = 5 } }
    take(ns, { { item = 2318, count = 4, from = { KOBOLD2, 4 } } })
    local rows = ns.LootByItem({ allChars = false }, time())
    eq(#rows, 1) eq(rows[1].count, 5004) eq(rows[1].times, 3001) eq(rows[1].zone, "Elwynn Forest")
    -- for a shorter time they are added up from the pickups kept
    rows = ns.LootByItem({ allChars = false, seconds = 86400 }, time())
    local count = 0
    for _, row in ipairs(rows) do count = count + row.count end
    eq(count, 1998 + 8)
    -- saved data is cut to size and damaged entries dropped on load
    local saved = ns.history
    for _ = 1, 30 do saved.loot[#saved.loot + 1] = { t = 1 } end
    local again = load(nil, nil, saved)
    eq(#again.history.loot, 2000)
    for _, e in ipairs(again.history.loot) do assert(e.link and e.v) end
end)

local function lootShown()
    local out = {}
    for _, f in ipairs(frames) do
        if f.loot and f.shown then out[#out + 1] = f.loot end
    end
    return out
end
local function chipWith(start)
    for _, f in ipairs(frames) do
        if f.kind == "Button" and type(f.text) == "string" and f.text:find(start, 1, true) == 1 then return f end
    end
    error("no button " .. start)
end
local function typeInLoot(value)
    for _, f in ipairs(frames) do
        if f.kind == "EditBox" and f.search == "loot-every" then
            f:SetText(value) f.scripts.OnTextChanged(f)
            return
        end
    end
    error("no loot search")
end

test("the Loot page shows a hundred at a time, and search and sort work on all of them", function()
    local ns = lootWorld()
    clock = 100 * 86400
    fill(ns, 2000)
    ns.db.chart.range = "all"
    ns.OpenWindow("loot")
    local rows = lootShown()
    eq(#rows, 100) eq(rows[1].from, "Mob 2000") eq(rows[100].from, "Mob 1901")    -- newest first
    local more = chipWith("Load 100 more")
    assert(more.text:find("showing 100 of 2000", 1, true), more.text)
    assert(texts():find("2000 pickups", 1, true), texts())
    more.scripts.OnClick(more)
    eq(#lootShown(), 200) eq(lootShown()[200].from, "Mob 1801")
    ns.RefreshWindow()                                      -- a bag change doesn't fold the list up again
    eq(#lootShown(), 200)
    -- a search finds what is far past the rows drawn, and starts from the first hundred
    typeInLoot("old zone")
    eq(#lootShown(), 5) eq(lootShown()[1].from, "Mob 5")
    assert(texts():find("5 of 2000 pickups", 1, true), texts())
    eq(more.shown, false)
    typeInLoot("")
    eq(#lootShown(), 100)
    chipWith("Load 100 more").scripts.OnClick(more)
    eq(#lootShown(), 200)
    -- sorting by worth puts the best of all 2000 first, not the best of those drawn
    local function worth()
        for _, f in ipairs(frames) do
            if f.arrow and f.column and f.column.key == "value" and f.column.x == 402 then return f end
        end
        error("no worth heading")
    end
    local sorter = worth()
    sorter.scripts.OnClick(sorter)
    eq(#lootShown(), 100) eq(lootShown()[1].value, 2000)
    sorter.scripts.OnClick(sorter)                          -- the other way: the least of all
    eq(lootShown()[1].value, 1) eq(lootShown()[100].value, 100)
    -- the last page says how many are left
    typeInLoot("leather")                                   -- 200 of them
    eq(#lootShown(), 100)
    assert(chipWith("Load 100 more").text:find("showing 100 of 200", 1, true))
    more.scripts.OnClick(more)
    eq(#lootShown(), 200) eq(more.shown, false)
    typeInLoot("")
    -- every row can be reached
    for _ = 1, 25 do if more.shown then more.scripts.OnClick(more) end end
    eq(#lootShown(), 2000)
    -- by item: added up
    local byItem = chipWith("By item")
    byItem.scripts.OnClick(byItem)
    local items = lootShown()
    eq(ns.db.chart.lootView, "items")
    eq(#items, 0 + #ns.LootByItem({ allChars = false }, time()))
    ns.db.chart.range = "month"
    ns.RefreshWindow()
    eq(#lootShown(), 2)
    local r
    for _, f in ipairs(frames) do if f.loot and f.shown then r = f break end end
    r.scripts.OnEnter(r) r.scripts.OnLeave(r)
    chipWith("Every pickup").scripts.OnClick(chipWith("Every pickup"))
    ns.db.chart.range = "day"
    clock = clock + 3 * 86400
    ns.RefreshWindow()
    eq(#lootShown(), 0)
    assert(texts():find("Nothing here for this time yet", 1, true))
    clock = nil
end)

test("the Stats page: counts, gold and totals over time, and where it came from", function()
    local ns = lootWorld()
    clock = 100 * 86400
    ns.OpenWindow("stats")                                  -- with nothing yet
    take(ns, { { coin = 250, from = { KOBOLD, 250 } }, { item = 2318, count = 2, from = { KOBOLD, 2 } } }, 250)
    local ledger = ns.CharData().ledger
    ledger[os.date("%Y-%m-%d", clock - 2 * 86400)] = { earned = { quests = 5000, vendor = 100 }, spent = { repairs = 300 }, played = 0, xp = 0 }
    ledger[os.date("%Y-%m-%d", clock - 86400)] = { earned = { vendor = 900 }, spent = { travel = 200 }, played = 0, xp = 0 }
    ns.CharData().samples = { { clock - 2 * 86400, 0, 0, 1000 }, { clock - 86400, 0, 0, 7000 }, { clock - 100, 0, 0, 6500 } }
    local o = { allChars = false, seconds = 7 * 86400 }
    local earned = ns.StatSeries("earned", o, clock)
    eq(earned[1][2], 0) eq(earned[#earned][2], 5000 + 100 + 900 + 250)
    local spent = ns.StatSeries("spent", o, clock)
    eq(spent[#spent][2], 500)
    for i = 2, #spent do assert(spent[i][2] >= spent[i - 1][2] and spent[i][1] > spent[i - 1][1]) end
    local gold = ns.StatSeries("gold", o, clock)
    eq(gold[1][2], 1000) eq(gold[#gold][2], 6500)
    local sources = ns.GoldSources(o, clock)
    eq(sources[1].label, "Quests") eq(sources[1].copper, 5000) eq(sources[2].label, "Vendor sales")
    local worth = ns.LootSources(ns.StatTotals(o, clock))
    eq(worth[1].label, "Kill") assert(worth[1].copper > 250)
    ns.db.chart.range = "week"
    ns.RefreshWindow()
    local t = texts()
    assert(t:find("BODIES LOOTED|1", 1, true), t)
    assert(t:find("ITEMS LOOTED|2", 1, true), t)
    assert(t:find("Loot and activity are counted from", 1, true))
    for _, label in ipairs({ "Total earned", "Total spent", "Gold" }) do
        local b = chipWith(label)
        b.scripts.OnClick(b)
        local drawn = 0
        for _, f in ipairs(frames) do if f.kind == "Line" and f.shown then drawn = drawn + 1 end end
        assert(drawn > 0, label)
    end
    eq(ns.db.chart.statsChart, "gold")
    ns.db.chart.range = "day"
    ns.RefreshWindow()
    -- clearing history clears these too
    ns.ClearHistory()
    eq(#ns.history.loot, 0) eq(ns.history.statsSince, nil) eq(ns.StatTotals(o, clock).bodies, 0)
    eq(#ns.LootByItem({ allChars = false }, clock), 0)
    ns.RefreshWindow()
    clock = nil
end)

local function spendWorld()
    world() haul()
    clock = 100 * 86400 + 43200
    GetMerchantItemInfo = function(i)
        local goods = { { "Spring Water", 125, 5 }, { "Tough Jerky", 25, 5 }, { "Bronze Axe", 900, 1 } }
        return goods[i][1], "icon", goods[i][2], goods[i][3]
    end
    GetMerchantItemLink = function() return nil end
    BuyMerchantItem, BuybackItem, TakeInboxItem = function() end, function() end, function() end
    GetBuybackItemInfo = function() return "Old Boot", "icon", 40, 1 end
    TaxiNodeName = function() return "Orgrimmar" end
    TaxiNodeCost = function() return 110 end
    GetTrainerServiceInfo = function() return "Heroic Strike" end
    GetTrainerServiceCost = function() return 1000 end
    return load()
end

local function spends(ns, o)
    local out = {}
    for _, r in ipairs(ns.SpendRows(o or { allChars = false }, clock)) do
        out[#out + 1] = r.category .. "/" .. (r.what or (r.day and "(day)" or "-")) .. "/" .. r.amount
    end
    return table.concat(out, "; ")
end

test("each purchase is listed with what it was for; a name is never guessed", function()
    local ns = spendWorld()
    ns.fire("MERCHANT_SHOW")
    BuyMerchantItem(1, 5) pay(ns, -125)
    eq(spends(ns), "Vendor purchases/Spring Water x5/125")
    ns.history.spends = {} ns.CharData().ledger = {}
    -- two bought before either was paid for, then paid in one go
    BuyMerchantItem(1, 5) BuyMerchantItem(2, 10) pay(ns, -175)
    eq(spends(ns), "Vendor purchases/Spring Water x5, Tough Jerky x10/175")
    ns.history.spends = {} ns.CharData().ledger = {}
    -- a purchase that failed leaves no name on a payment of another price
    BuyMerchantItem(3, 1) pay(ns, -77)
    eq(spends(ns), "Vendor purchases/-/77")
    ns.history.spends = {} ns.CharData().ledger = {}
    clock = clock + 60
    BuybackItem(1) pay(ns, -40)
    eq(spends(ns), "Vendor purchases/Bought back Old Boot/40")
    ns.fire("MERCHANT_CLOSED")
    ns.history.spends = {} ns.CharData().ledger = {}
    clock = clock + 60
    ns.fire("TRAINER_SHOW") BuyTrainerService(1) pay(ns, -1000) ns.fire("TRAINER_CLOSED")
    eq(spends(ns), "Training/Heroic Strike/1000")
    ns.history.spends = {} ns.CharData().ledger = {}
    TakeTaxiNode(1) pay(ns, -110)
    eq(spends(ns), "Flights/Flight to Orgrimmar/110")
    ns.history.spends = {} ns.CharData().ledger = {}
    outbox.money = 500
    SendMail("Stranger") pay(ns, -530)
    local text = spends(ns)
    assert(text:find("Mail and COD/Gold sent to Stranger/500", 1, true), text)
    assert(text:find("Deposits and postage/Postage, letter to Stranger/30", 1, true), text)
    ns.history.spends = {} ns.CharData().ledger = {}
    clock = clock + 60
    inbox = { { from = "Seller", money = 0, cod = 250, days = 3 } }
    ns.fire("MAIL_SHOW") TakeInboxItem(1, 1) pay(ns, -250) ns.fire("MAIL_CLOSED")
    eq(spends(ns), "Mail and COD/Cash on delivery to Seller/250")
    local row = ns.SpendRows({ allChars = false }, clock)[1]
    eq(row.when, clock) assert(row.zone ~= nil and row.who ~= nil)
    -- with history off, nothing is listed
    ns.history.spends = {}
    ns.db.record = false
    pay(ns, -5)
    eq(#ns.history.spends, 0)
    clock = nil
end)

test("mount training is listed apart from training, also what was noted before", function()
    local ns = spendWorld()
    GetTrainerServiceInfo = function() return "Apprentice Riding" end
    ns.fire("TRAINER_SHOW") BuyTrainerService(1) pay(ns, -1000) ns.fire("TRAINER_CLOSED")
    eq(spends(ns), "Mount training/Apprentice Riding/1000")
    eq(ledgerText(ns), "spent:mounttraining=1000 earned:")
    local list = ns.Slices({ training = 1, mounttraining = 2, other = 3 }, ns.spendCategories)
    eq(list[2].label, "Mount training") assert(list[2].color)
    -- noted as training by an earlier version: moved over, in the list and in the day's sums, once
    local today = os.date("%Y-%m-%d", clock)
    ns.CharData().ledger = { [today] = { spent = { training = 1700 }, earned = {}, played = 0, xp = 0 } }
    local key = ns.history.spends[1].c
    ns.history.spends = { { t = clock, c = key, k = "training", v = 1000, w = "Horse Riding" },
        { t = clock, c = key, k = "training", v = 700, w = "Heroic Strike" } }
    ns.SplitMountTraining(ns.history)
    ns.SplitMountTraining(ns.history)
    eq(ledgerText(ns), "spent:mounttraining=1000,training=700 earned:")
    eq(ns.history.spends[1].k, "mounttraining") eq(ns.history.spends[2].k, "training")
    clock = nil
end)

test("spending from before purchases were listed is one row a day; rows always add up to the ring", function()
    local ns = spendWorld()
    local function day(ago) return os.date("%Y-%m-%d", clock - ago * 86400) end
    local ledger = ns.CharData().ledger
    ledger[day(0)] = { spent = { vendor = 1223 }, earned = {}, played = 0, xp = 0 }
    ledger[day(3)] = { spent = { repairs = 300, travel = 100 }, earned = {}, played = 0, xp = 0 }
    ledger[day(40)] = { spent = { training = 900 }, earned = {}, played = 0, xp = 0 }
    ns.fire("MERCHANT_SHOW") BuyMerchantItem(1, 5) pay(ns, -125) ns.fire("MERCHANT_CLOSED")
    eq(spends(ns), "Vendor purchases/Spring Water x5/125; Vendor purchases/(day)/1223; Flights/(day)/100; "
        .. "Repairs/(day)/300; Training/(day)/900")
    for _, seconds in ipairs({ 86400, 7 * 86400, 365 * 86400 }) do
        local sum = 0
        for _, r in ipairs(ns.SpendRows({ allChars = false, seconds = seconds }, clock)) do sum = sum + r.amount end
        eq(sum, ns.LedgerTotals(ns.Ledgers(false), seconds, clock).spentTotal)
    end
    -- entries the list has dropped go back into their day's row
    ns.history.spends = {}
    assert(spends(ns):find("Vendor purchases/(day)/1348", 1, true), spends(ns))
    clock = nil
end)

test("the spending table: newest first, sorted, filtered, searched, a hundred at a time", function()
    local ns = spendWorld()
    for i = 1, 230 do
        clock = clock + 1
        ns.Book("spent", i % 2 == 0 and "repairs" or "travel", i, "Thing " .. i)
    end
    ns.db.chart.range = "all"
    ns.OpenWindow("spending")
    local function shown()
        local out = {}
        for _, f in ipairs(frames) do if f.spend and f.shown then out[#out + 1] = f end end
        return out
    end
    local function texts()
        local out = {}
        for _, f in ipairs(frames) do if f.kind == "FontString" and f.shown ~= false and f.text then out[#out + 1] = strip(f.text) end end
        return table.concat(out, "|")
    end
    eq(#shown(), 100) eq(shown()[1].spend.what, "Thing 230") eq(shown()[100].spend.what, "Thing 131")
    assert(texts():find("230 rows", 1, true))
    local more = chipWith("Load 100 more  (showing 100 of 230)")
    more.scripts.OnClick(more)
    eq(#shown(), 200)
    shown()[1].scripts.OnEnter(shown()[1]) shown()[1].scripts.OnLeave(shown()[1])
    local function header(key)
        for _, f in ipairs(frames) do
            if f.column and f.column.key == key and f.arrow and f.parent.shown ~= false and f.column.label == (key == "when" and "When" or "Amount") then return f end
        end
    end
    header("amount").scripts.OnClick(header("amount"))
    eq(#shown(), 100) eq(shown()[1].spend.amount, 230)          -- a new order starts at the first hundred
    header("when").scripts.OnClick(header("when"))
    eq(shown()[1].spend.what, "Thing 230")
    header("when").scripts.OnClick(header("when"))
    eq(shown()[1].spend.what, "Thing 1")                        -- turned round: oldest first
    local box
    for _, f in ipairs(frames) do if f.search == "spends" then box = f end end
    box:SetText("thing 22") box.scripts.OnTextChanged(box)
    eq(#shown(), 11)
    assert(texts():find("11 of 230 rows", 1, true), texts())
    box:SetText("nothing like it") box.scripts.OnTextChanged(box)
    eq(#shown(), 0) assert(texts():find(ns.NOTHING_MATCHES, 1, true))
    box:SetText("") box.scripts.OnTextChanged(box)
    ns.ClearHistory()
    ns.RefreshWindow()
    eq(#ns.history.spends, 0) eq(#shown(), 0)
    assert(texts():find("Nothing spent in this time.", 1, true))
    clock = nil
end)

test("a click on the panel always opens the Overview", function()
    world() haul()
    local ns = load()
    local function press() ns.frame.scripts.OnMouseUp(ns.frame, "LeftButton") end
    ns.db.chart.tab = "sellers"                             -- the page last looked at
    press()
    eq(MilkMoneyWindow.shown, true) eq(ns.db.chart.tab, "overview")
    press()                                                 -- on the Overview already: it closes
    eq(MilkMoneyWindow.shown, false)
    ns.OpenWindow("sell")
    press()                                                 -- open on another page: over to the Overview
    eq(MilkMoneyWindow.shown, true) eq(ns.db.chart.tab, "overview")
    MilkMoneyWindow:Hide()
    ns.db.chart.tab = "spending"
    ns.frame.moved = true                                   -- let go after dragging: no click
    press()
    eq(MilkMoneyWindow.shown, false) eq(ns.db.chart.tab, "spending")
end)

test("grey junk goes to vendor even with an auction price; only the player lists it", function()
    vendorWorld()
    auctionator({ [50] = 100000, [2318] = 40 })             -- a price once seen for the junk
    local ns = load()
    ns.fire("MERCHANT_SHOW")
    assert(sortNames("vendor"):find("Cracked Bill", 1, true), sortNames("vendor"))
    assert(not sortNames("auction"):find("Cracked Bill", 1, true), sortNames("auction"))
    eq(MilkMoney.Where(link(50), 50, 2), "vendor")
    eq(select(2, ns.StackValue({ count = 2, vendor = 28, auction = 100000, quality = 0 }, ns.db)), "vendor")
    eq(select(2, ns.StackValue({ count = 2, vendor = 28, auction = 100000, quality = 1 }, ns.db)), "auction")
    eq(ns.StackValue({ count = 1, vendor = 0, auction = 100000, quality = 0 }, ns.db), 0)  -- nobody buys it
    ns.db.mode = "auction"                                  -- also when auction comes first
    ns.Refresh()
    assert(sortNames("vendor"):find("Cracked Bill", 1, true), sortNames("vendor"))
    ns.db.mode = "best"
    ns.Refresh()
    drag("vendor", "Cracked Bill", "auction")               -- the player's own choice stands
    assert(sortNames("auction"):find("Cracked Bill", 1, true), sortNames("auction"))
    eq(MilkMoney.Where(link(50), 50, 2), "auction")
end)

test("Clear search is in the menu's gold, to show that a search is on", function()
    vendorWorld()
    local ns = load()
    ns.fire("MERCHANT_SHOW")
    local b = MilkMoneySorter.search and nil
    for _, f in ipairs(frames) do
        if f.kind == "Button" and f.text == "Clear search" and f.parent == MilkMoneySorter then b = f end
    end
    eq(b.bg.color, ns.ui.C.gold[1])
end)

test("copper only on sums under 10 silver; the net worth chart first", function()
    world() haul()
    local ns = load()
    eq(strip(ns.FormatMoney(999, "letters")), "9s 99c")
    eq(strip(ns.FormatMoney(1099, "letters")), "10s")
    eq(strip(ns.FormatMoney(123456, "letters")), "12g 34s")
    eq(ns.FormatMoney(123456, "plain"), "12g 34s 56c")     -- exact, for checks
    eq(strip(ns.FormatMoney(250, "letters", true)), "2s")   -- compact: from a silver
    -- coin icons by default, letters when chosen
    eq(ns.MoneyStyle(), "icons")
    assert(ns.LineValue({ value = 123456 }):find("UI%-GoldIcon"))
    ns.db.moneyStyle = "letters"
    assert(not ns.LineValue({ value = 123456 }):find("UI%-GoldIcon"))
    eq(strip(ns.LineValue({ value = 123456 })), "12g 34s")
    -- settings saved before: old after one day instead of the old default two; a choice of five stays
    eq(load({ version = 3, scanAge = 2, moneyStyle = "letters" }).db.scanAge, 1)
    eq(load({ version = 3, scanAge = 5 }).db.scanAge, 5)
    eq(load({ version = 3 }).db.moneyStyle, "icons")
    ns = load()
    ns.OpenWindow("overview")
    local chips = {}
    for _, f in ipairs(frames) do
        if f.kind == "Button" and (f.text == "Net worth" or f.text == "In and out" or f.text == "Net" or f.text == "Per hour") then
            chips[#chips + 1] = { f.text, f.point[2] }
        end
    end
    table.sort(chips, function(a, b) return a[2] < b[2] end)
    eq(chips[1][1], "Net worth")
    assert(texts():find("|Net worth|", 1, true))            -- the legend: just the name
end)

test("what's new: once after an update, a welcome on a first install", function()
    world() haul()
    local ns = load()                                       -- nothing saved: a first install
    eq(ns.db.seenNews, "new")
    ns.CheckNews()
    eq(MilkMoneyNews.shown, true)
    assert(texts():find("Welcome to Milk Money", 1, true))
    eq(ns.db.seenNews, ns.NEWS_VERSION)
    MilkMoneyNews:Hide()
    ns.CheckNews()                                          -- only once
    eq(MilkMoneyNews.shown, false)
    ns.ResetSettings()
    eq(ns.db.seenNews, ns.NEWS_VERSION)
    world() haul()
    ns = load({ version = 4 })                              -- saved before the card: what's new
    InCombatLockdown = function() return true end
    timers = {}
    ns.CheckNews()
    eq(MilkMoneyNews, nil) eq(#timers, 1)                   -- waits out the fight
    InCombatLockdown = function() return false end
    runTimers()
    assert(texts():find("What's new in Milk Money 0.12", 1, true))
    -- a line for each new page, each with a button to show it
    local function newsRows()
        local out = {}
        for _, f in ipairs(frames) do
            if f.parent == MilkMoneyNews and f.title and f.shown then out[#out + 1] = f end
        end
        return out
    end
    eq(#newsRows(), #ns.NEWS.news)
    eq(#newsRows(), 3)
    eq(newsRows()[1].title.text, "Loot") eq(newsRows()[2].title.text, "Stats")
    eq(newsRows()[3].title.text, "The sell and sort window")
    eq(newsRows()[1].show.shown, true)
    ns.ShowNews("welcome")
    eq(#newsRows(), #ns.NEWS.welcome)
    ns.ShowNews("news")
    local function showMe(pageKey)
        for _, f in ipairs(frames) do
            if f.kind == "Button" and f.text == "Show me" and f.parent.page == pageKey then f.scripts.OnClick(f) return end
        end
        error("no Show me for " .. pageKey)
    end
    -- the card stays open, so that the next line's page can be shown too; it moves out of the middle
    showMe("loot")
    eq(MilkMoneyNews.shown, true) eq(MilkMoneyWindow.shown, true) eq(ns.db.chart.tab, "loot")
    eq(MilkMoneyNews.point[1], "BOTTOMRIGHT")
    MilkMoneyNews:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 5, -5)      -- dragged somewhere by the player
    showMe("stats")
    eq(MilkMoneyNews.shown, true) eq(ns.db.chart.tab, "stats")
    eq(MilkMoneyNews.point[1], "TOPLEFT")                    -- and left where they put it
    MilkMoneyNews:Hide()                                    -- until the player closes it
    SlashCmdList.MILKMONEY("news")
    eq(MilkMoneyNews.point[1], "CENTER")
    SlashCmdList.MILKMONEY("news")
    eq(MilkMoneyNews.shown, true)
    world() haul()
    ns = load({ version = 4, whatsNew = false })
    ns.CheckNews()
    eq(MilkMoneyNews, nil)
end)

test("the Discord button gives the address, selected, to be copied", function()
    world() haul()
    MilkMoneyDiscord = nil
    local ns = load()
    ns.OpenWindow("overview")
    local function chipNamed(name)
        for _, f in ipairs(frames) do
            if f.kind == "Button" and f.text == name and f.parent == MilkMoneyWindow then return f end
        end
        error("no " .. name)
    end
    local discord, news = chipNamed("Discord"), chipNamed("What's new")
    assert(discord.point[2] < news.point[2] - 78)           -- to its left, not over it
    eq(MilkMoneyDiscord.shown, false)
    discord.scripts.OnClick(discord)
    eq(MilkMoneyDiscord.shown, true)
    local box = MilkMoneyDiscord.box
    eq(box.text, "https://discord.gg/nvr6Dak3wg")
    box.text = "https://discord.gg/nv"                      -- typed over by accident
    box.scripts.OnTextChanged(box, true)
    eq(box.text, "https://discord.gg/nvr6Dak3wg")
    box.scripts.OnEscapePressed(box)
    eq(MilkMoneyDiscord.shown, false)
    discord.scripts.OnClick(discord)
    discord.scripts.OnClick(discord)
    eq(MilkMoneyDiscord.shown, false)                       -- a second press puts it away
    discord.scripts.OnClick(discord)
    MilkMoneyWindow:Hide()
    MilkMoneyWindow.scripts.OnHide(MilkMoneyWindow)
    eq(MilkMoneyDiscord.shown, false)
end)

test("Support, at the foot of the menu, invites to the Discord", function()
    world() haul()
    local ns = load()
    ns.OpenWindow("overview")
    local buttons = {}
    for _, f in ipairs(frames) do
        if f.kind == "Button" and f.text == "Support" then buttons[#buttons + 1] = f end
    end
    eq(#buttons, 1)                                         -- not also in the list of pages
    eq(buttons[1].point[1], "BOTTOMLEFT")
    buttons[1].scripts.OnClick(buttons[1])
    eq(ns.db.chart.tab, "support")
    assert(texts():find("Join the Milk Money Discord", 1, true))
    local box
    for _, f in ipairs(frames) do
        if f.kind == "EditBox" and f.parent ~= MilkMoneyDiscord and f.text == "https://discord.gg/nvr6Dak3wg" then
            box = f
        end
    end
    assert(box, "no address on the page")
    box.text = ""
    box.scripts.OnTextChanged(box, true)
    eq(box.text, "https://discord.gg/nvr6Dak3wg")
    for _, page in ipairs(ns.pages) do
        eq(page.foot or false, page.key == "support")
    end
end)

test("the Logs page: blocked actions, errors, and a report without names", function()
    world() haul()
    clock = 1000000
    local ns = load(nil, nil, others())
    local char = ns.CharData()
    ns.history.log = {}
    ns.fire("ADDON_ACTION_BLOCKED", "SomeOtherAddon", "UseContainerItem()")
    eq(#ns.history.log, 0)
    ns.fire("ADDON_ACTION_BLOCKED", "MilkMoney", "UseContainerItem()")
    ns.fire("ADDON_ACTION_FORBIDDEN", "MilkMoney", "UseContainerItem()")
    eq(#ns.history.log, 1) eq(ns.history.log[1].count, 2)   -- the same again is counted on its line
    -- an error of its own is noted, and still reaches the game's error handler
    local handled
    geterrorhandler = function() return function(message) handled = message end end
    ns.Guard(function() error("broke for " .. char.name) end)()
    geterrorhandler = nil
    assert(handled and handled:find("broke for", 1, true))
    eq(ns.history.log[2].kind, "error")
    ns.Log("selling", "Light Leather was not sold: it is kept")
    local report = ns.LogReport()
    assert(report:find("Milk Money", 1, true) and report:find("UseContainerItem()", 1, true), report)
    assert(report:find("it is kept", 1, true) and report:find("broke for (character)", 1, true), report)
    assert(not report:find(char.name, 1, true), report)
    ns.OpenWindow("logs")
    assert(texts():find("Value changes and problems Milk Money noticed.", 1, true))
    local copy
    for _, f in ipairs(frames) do if f.kind == "Button" and f.text == "Copy report" then copy = f end end
    copy.scripts.OnClick(copy)
    eq(copy.text, "Back to the list")
    local box
    for _, f in ipairs(frames) do if f.kind == "EditBox" and f.text == ns.LogReport() then box = f end end
    assert(box, "no report to copy")
    box.text = ""
    box.scripts.OnTextChanged(box, true)
    eq(box.text, ns.LogReport())
    box.scripts.OnEscapePressed(box)
    eq(copy.text, "Copy report")
    for i = 1, 400 do ns.Log("mail", "line " .. i) end
    eq(#ns.history.log, 300)
    ns.RefreshWindow()
    for _, f in ipairs(frames) do
        if f.scripts.OnMouseWheel and f.shown ~= false then f.scripts.OnMouseWheel(f, -200) end
    end
    clock = nil
end)

test("a row's tooltip says its price and why it is where it is; the window says who last scanned", function()
    world() haul()
    clock = 1000000
    local ns = load()
    local day = 86400
    local now = clock
    Auctionator.API.v1.GetAuctionPriceByItemLink = function() return 10058 end
    Auctionator.API.v1.GetAuctionAgeByItemLink = function() return 0 end
    DaylightUI = { AuctionPrices = {
        Item = function() return 8185, now - day - 3600 end,
        ScannedAt = function() return now - 2 * 3600 end,
    } }
    GetServerTime = function() return now end
    local row = { link = link(2318), itemID = 2318, count = 1, vendorValue = 8165, quality = 2 }
    local function said()
        local out = {}
        for _, l in ipairs(ns.PriceLines(row)) do out[#out + 1] = strip(l[1]) end
        return table.concat(out, "\n")
    end
    local words = said()
    assert(words:find("Daylight UI: 81s each, 1 day ago", 1, true), words)
    assert(not words:find("Auctionator", 1, true), words)   -- only the addon in use
    assert(words:find("This stack at auction, less 5%: 77s", 1, true), words)
    assert(words:find("This stack at a vendor: 81s", 1, true), words)
    assert(words:find("Vendor: it pays at least as much as the auction would.", 1, true), words)
    ns.db.source = "auctionator"
    words = said()
    assert(words:find("Auctionator: 1g each, today", 1, true), words)
    assert(words:find("Auction: it earns 13s more than a vendor.", 1, true), words)
    ns.db.minGain = 2000
    assert(said():find("under your minimum of 20s", 1, true), said())
    ns.db.minGain = 0
    Auctionator.API.v1.GetAuctionAgeByItemLink = function() return 4 end
    words = said()
    assert(words:find("Auctionator: 1g each, 4 days ago", 1, true), words)
    assert(words:find("Auction: it earns 13s more than a vendor.", 1, true), words)  -- old, and still used
    assert(not words:find("too old", 1, true), words)
    Auctionator.API.v1.GetAuctionPriceByItemLink = function() return nil end
    assert(said():find("no auction price was found", 1, true), said())
    row.noAuction = true
    assert(said():find("it can't be auctioned", 1, true), said())
    assert(not said():find("Soulbound", 1, true), said())   -- some other reason
    row.soulbound = true
    assert(said():find("it can't be auctioned. Soulbound", 1, true), said())
    local red
    for _, l in ipairs(ns.PriceLines(row)) do red = red or l[1]:find("|cffe0574aSoulbound|r", 1, true) end
    assert(red, "not in red")
    row.noAuction, row.soulbound = nil, nil
    ns.db.sorted[2318] = "vendor"
    assert(said():find("Here because you put it here.", 1, true), said())
    ns.db.sorted[2318] = nil

    -- the bottom left: the addon in use and its own last scan
    ns.db.source = "auto"
    ns.history.priceTimes, ns.history.auctionatorAt = {}, now - 3 * day  -- Daylight UI has scanned since
    local at, source = ns.LastPriceScan()
    eq(at, now - 2 * 3600) eq(source.key, "daylight")
    ns.OpenSorter()
    local line
    for _, f in ipairs(frames) do if f.scripts.OnUpdate and f.draw then line = f end end
    local function reads(want)
        line.draw()
        eq(line.text.text, want)
    end
    reads("Daylight UI last scanned 2 hours ago")
    eq(line.old.text, "outdated") eq(line.old.shown, false)
    DaylightUI.AuctionPrices.ScannedAt = function() return clock - 3 * 3600 end
    line.draw()
    eq(line.old.shown, false)                               -- three hours is not yet over three hours
    DaylightUI.AuctionPrices.ScannedAt = function() return clock - 3 * 3600 - 1 end
    line.draw()
    eq(line.old.shown, true)
    DaylightUI.AuctionPrices.ScannedAt = function() return clock - 30 end
    reads("Daylight UI last scanned just now")
    clock = clock + 5 * 60
    now = clock
    DaylightUI.AuctionPrices.ScannedAt = function() return clock - 5 * 60 end
    reads("Daylight UI last scanned 5 min ago")
    DaylightUI.AuctionPrices.ScannedAt = function() return clock - 3600 end
    reads("Daylight UI last scanned 1 hour ago")
    DaylightUI.AuctionPrices.ScannedAt = function() return clock - day end
    reads("Daylight UI last scanned 1 day ago")
    DaylightUI.AuctionPrices.ScannedAt = function() return clock - 3 * day end
    reads("Daylight UI last scanned 3 days ago")
    DaylightUI.AuctionPrices.ScannedAt = function() return nil end
    ns.history.auctionatorAt, Auctionator.SavedState = nil, nil        -- and Auctionator can't say either
    reads("Daylight UI: last scan time unknown")
    eq(line.old.shown, false)
    line.scripts.OnUpdate(line, 11)                         -- it keeps itself up to date
    DaylightUI = nil
    ns.history.auctionatorAt = nil
    Auctionator.SavedState = { TimeOfLastBrowseScan = clock - 3 * day }
    reads("Auctionator last scanned 3 days ago")            -- before it noted any: when its last scan began
    Auctionator = nil
    reads("No price addon found")
    GetServerTime, clock = nil, nil
end)

test("Auctioneer says when it last scanned: it counts for the default and shows in the window", function()
    world() haul()
    clock = 1000000
    auctionator({ [2318] = 40 }, { [2318] = 0 })
    local stats = { LastScan = clock - 90, LastFullScan = clock - 5000 }
    AucAdvanced = { API = { GetMarketValue = function() return 90 end },
        Scan = { GetScanStats = function() return stats end } }
    local ns = load()
    ns.history.auctionatorAt, ns.history.priceTimes, Auctionator.SavedState = clock - 600, {}, nil
    local at, source = ns.LastPriceScan()
    eq(source.key, "auctioneer") eq(at, clock - 90)
    eq(ns.AuctionPrice(link(2318), 2318), 90)
    ns.history.auctionatorAt = clock - 10                   -- Auctionator since then
    eq(ns.SourceInUse().key, "auctionator")
    ns.db.source = "auctioneer"
    ns.OpenSorter()
    assert(texts():find("Auctioneer last scanned 1 min ago", 1, true))
    ns.db.source = "auto"
    -- it can't say: behind one that can, and ahead of Auctionator when neither does
    stats = nil
    eq(ns.SourceInUse().key, "auctionator")
    ns.history.auctionatorAt = nil
    eq(ns.SourceInUse().key, "auctioneer")
    AucAdvanced.Scan.GetScanStats = function() error("not loaded") end
    eq(ns.LastPriceScan(), nil)
    AucAdvanced.Scan = nil
    eq(ns.SourceInUse().key, "auctioneer")
    AucAdvanced, clock = nil, nil
end)

test("the last loot: a kill, several corpses, a node, a quest, coin on its own", function()
    farmWorld(KOBOLD, "Kobold Miner")
    -- the quest frame: one item given, and a choice of two
    GetQuestReward = function() end
    GetNumQuestRewards = function() return 1 end
    GetQuestItemLink = function(kind, i) return link(kind == "reward" and 6450 or ({ 2318, 2447 })[i]) end
    GetQuestItemInfo = function(kind) return "n", "t", kind == "reward" and 2 or 1 end
    C_QuestLog = { GetTitleForQuestID = function(id) return id == 7 and "Wanted: Kobolds" or nil end }
    local ns = load()
    local function line()
        for _, l in ipairs(ns.Lines(ns.db, ns.result)) do
            if l.label == "Last loot" then return strip(ns.LineValue(l)) end
        end
    end
    eq(line(), nil)                                         -- nothing looted yet
    -- a kill: its coin and both stacks, one total
    lootWindow({ { coin = 250, from = { KOBOLD, 250 } }, { item = 2318, count = 3, from = { KOBOLD, 3 } } })
    ns.fire("LOOT_OPENED") ns.fire("LOOT_SLOT_CLEARED", 2) pay(ns, 250) ns.fire("LOOT_SLOT_CLEARED", 1) ns.fire("LOOT_CLOSED")
    eq(ns.LastLoot().total, 250 + 114) eq(ns.LastLoot().source, "Kobold Miner")
    eq(line(), "+3s 64c")
    ns.frame.scripts.OnEnter(ns.frame)
    local tip = strip(table.concat(GameTooltip.lines, "|"))
    assert(tip:find("Last loot  Kobold Miner, just now = 3s 64c|    Coin = 2s 50c|", 1, true), tip)
    assert(tip:find("x3 = 1s 14c", 1, true), tip)
    -- a loot of no worth (a quest item) leaves it standing
    define(61, "Torn Letter", 12, 0, 0)
    lootWindow({ { item = 61, count = 1, from = { KOBOLD2, 1 } } })
    ns.fire("LOOT_OPENED") ns.fire("LOOT_SLOT_CLEARED", 1) ns.fire("LOOT_CLOSED")
    eq(ns.LastLoot().total, 364)
    -- two of them at once, the coin late (auto loot)
    clock = clock + 60
    lootWindow({ { coin = 400, from = { KOBOLD, 100, KOBOLD2, 300 } }, { item = 2318, count = 1, from = { KOBOLD2, 1 } } })
    ns.fire("LOOT_OPENED") ns.fire("LOOT_SLOT_CLEARED", 2) ns.fire("LOOT_CLOSED")
    ns.fire("CHAT_MSG_MONEY") pay(ns, 400)
    eq(ns.LastLoot().total, 438) eq(ns.LastLoot().source, "2 corpses")
    -- a node, named by the cast aimed at it
    clock = clock + 60
    ns.fire("UNIT_SPELLCAST_SENT", "player", "Copper Vein", "cast", 2575)
    lootWindow({ { item = 2447, count = 2, from = { VEIN, 2 } } })
    ns.fire("LOOT_OPENED") ns.fire("LOOT_SLOT_CLEARED", 1) ns.fire("LOOT_CLOSED")
    eq(ns.LastLoot().source, "Copper Vein") eq(ns.LastLoot().total, ns.LootValue(link(2447), 2))
    -- a quest: its gold, what it gives, and the reward picked
    clock = clock + 60
    GetQuestReward(2)
    ns.fire("QUEST_TURNED_IN", 7, 500, 1000) pay(ns, 1000)
    eq(ns.LastLoot().source, "Wanted: Kobolds")
    eq(ns.LastLoot().total, 1000 + ns.LootValue(link(6450), 2) + ns.LootValue(link(2447), 1))
    eq(#ns.LastLoot().items, 2) eq(ns.LastLoot().coin, 1000)
    -- coin by itself (a group's share), counted with history off too
    clock = clock + 60
    ns.db.record = false
    ns.fire("CHAT_MSG_MONEY") pay(ns, 77)
    eq(ns.LastLoot().total, 77) eq(ns.LastLoot().source, "Coin")
    -- kept through a reload, and off when switched off
    local saved = ns.char
    ns.db.panelLastLoot = false
    eq(line(), nil)
    ns.db.panelLastLoot = true
    eq(load(nil, saved).LastLoot().total, 77)
    eq(load(nil, { lastLoot = { total = "x" } }).LastLoot(), nil)
    clock = nil
end)

test("the last loot: each is its own, and a skin says whose it is", function()
    farmWorld(KOBOLD, "Kobold Miner")
    C_Spell = { GetSpellName = function(id) return (id == 8613 or id == 10768) and "Skinning" or "Sinister Strike" end }
    local ns = load()
    local function open(slots)
        lootWindow(slots)
        ns.fire("LOOT_OPENED")
        for i, slot in ipairs(slots) do
            if slot.coin then pay(ns, slot.coin) end
            ns.fire("LOOT_SLOT_CLEARED", i)
        end
        ns.fire("LOOT_CLOSED")
    end
    local skin = ns.LootValue(link(2318), 1)
    open({ { coin = 250, from = { KOBOLD, 250 } } })
    eq(ns.LastLoot().total, 250) eq(ns.LastLoot().source, "Kobold Miner")
    clock = clock + 5
    ns.fire("UNIT_SPELLCAST_SENT", "player", "Kobold Miner", "cast", 10768)   -- a higher rank of Skinning
    open({ { item = 2318, count = 1, from = { KOBOLD, 1 } } })
    eq(ns.LastLoot().total, skin)                           -- the skin alone
    eq(ns.LastLoot().source, "Skinned: Kobold Miner")
    -- the next loot is no skin, even with no cast in between (melee)
    open({ { coin = 40, from = { KOBOLD2, 40 } } })
    assert(not ns.LastLoot().source:find("Skinned"), ns.LastLoot().source)
    -- another spell cast last: not a skin
    ns.fire("UNIT_SPELLCAST_SENT", "player", "Kobold Miner", "cast", 1752)
    open({ { item = 2447, count = 1, from = { KOBOLD, 1 } } })
    eq(ns.LastLoot().source, "Kobold Miner")
    C_Spell = nil
    clock = nil
end)

test("the panel's changes: today, this session, then the last loot, and no hourly rate", function()
    farmWorld(KOBOLD, "Kobold Miner")
    local ns = load()
    local function budget()
        local out = {}
        for _, l in ipairs(ns.Lines(ns.db, ns.result)) do
            if l.budget then out[#out + 1] = l.label .. " " .. strip(ns.LineValue(l)) .. " " .. l.status end
        end
        return table.concat(out, "; ")
    end
    clock = clock + 30
    ns.Refresh()                                            -- the session starts here
    clock = clock + 600
    purse = purse + 500 ns.fire("PLAYER_MONEY")
    ns.Refresh()
    lootWindow({ { coin = 100, from = { KOBOLD, 100 } } })
    ns.fire("LOOT_OPENED") pay(ns, 100) ns.fire("LOOT_CLOSED")
    ns.Refresh()
    eq(budget(), "Today +6s good; This session +6s good; Last loot +1s good")
    eq(ns.SessionRate, nil)
    clock = nil
end)

-- A stand-in for the running RestedXP addon: its guide, its step, and the game's quest log
local function restedxp(steps, current, done, on)
    local rxp = { currentGuide = { steps = steps } }
    LibStub = function(name)
        if name == "AceAddon-3.0" then
            return { GetAddon = function(_, addonName) return addonName == "RXPGuides" and rxp or nil end }
        end
    end
    RXPCData = { currentStep = current }
    C_QuestLog = { IsQuestFlaggedCompleted = function(id) return done and done[id] or false end,
        IsOnQuest = function(id) return on and on[id] or false end }
    return rxp
end

local function step(...) return { elements = { ... } } end

test("RestedXP: what the guide still needs", function()
    world() haul()
    local ns = load()
    eq(next(ns.GuideNeeds()), nil)                          -- no RestedXP
    restedxp({
        step({ tag = "collect", id = 100, qty = 5, questId = 11 }),     -- gone by, quest still open: needed
        step({ tag = "collect", id = 101, qty = 5, questId = 12 }),     -- gone by, quest handed in
        step({ tag = "collect", id = 102, qty = 5, questId = 13 }),     -- gone by, a quest skipped: not on it
        step({ tag = "use", activeItems = { [103] = "" } }),            -- gone by: used already
        step({ tag = "collect", id = 104, qty = 8, questId = 14 }, { tag = "collect", id = 104, qty = 3, questId = 15 }),
        step({ tag = "collect", id = 104, qty = 6, questId = 14 }, { tag = "equip", id = 105 }, { tag = "destroy", id = 106 }),
        step({ tag = "use", activeItems = { [107] = "" } }, { tag = "bankdeposit", items = { 108, "x" } }),
        step({ tag = "turnin", questId = 11 }, { tag = "collect", id = 109, qty = 2, questId = 12 }),
    }, 5, { [12] = true }, {})
    local n = ns.GuideNeeds()
    local function need(id) return n[id] and (n[id].qty .. "@" .. n[id].step) or "-" end
    eq(need(100), "5@5") eq(need(101), "-") eq(need(102), "-") eq(need(103), "-")
    eq(need(104), "11@5")                                   -- two quests: 8 and 3, the same quest named twice once
    eq(need(105), "1@6") eq(need(106), "-") eq(need(107), "1@7") eq(n[108].qty, math.huge)
    eq(need(109), "-")                                      -- its quest is done
    -- a step that stays active beside the current one still counts
    local rxp = restedxp({ { active = true, elements = { { tag = "use", activeItems = { [103] = "" } } } }, step() }, 2)
    eq(ns.GuideNeeds()[103].step, 2)
    ns.db.guideHold = false
    eq(next(ns.GuideNeeds()), nil)
    ns.db.guideHold = true
    rxp.currentGuide = { steps = { { elements = 5 } } }     -- RestedXP changed: nothing held, nothing broken
    eq(next(ns.GuideNeeds()), nil)
    rxp.currentGuide = nil
    eq(next(ns.GuideNeeds()), nil)
    LibStub, RXPCData, C_QuestLog = nil, nil, nil
end)

test("RestedXP: held stacks are not counted, sold or sorted, and can be released", function()
    world() haul()
    -- bandages: stacks of 4 (haul), 10 and 2; the guide wants 3
    put(0, 5, 6450, 10) put(0, 6, 6450, 2)
    restedxp({ step({ tag = "collect", id = 6450, qty = 3, questId = 20 }) }, 1)
    local ns = load()
    local held = ns.GuideSlots()
    local keys = {}
    for k in pairs(held) do keys[#keys + 1] = k end
    eq(table.concat(keys, ","), "101")                      -- one stack: the smallest that covers 3 (the 4)
    eq(shown(ns):match("To vendor=[^,]*"), "To vendor=24s 56c")        -- 12 bandages and the junk, not the 4
    eq(#ns.result.kept, 1) eq(ns.result.kept[1].where, "guide") eq(ns.result.kept[1].count, 4) eq(ns.result.kept[1].step, 1)
    local sections, slots = ns.Sections(), {}
    for _, row in ipairs(sections.vendor) do slots[#slots + 1] = row.key end
    table.sort(slots)
    eq(table.concat(slots, ","), "5,6,102")                 -- the held stack is not among those to vendor
    eq(#sections.keep, 1) eq(sections.keep[1].key, 101) eq(sections.keep[1].step, 1)
    eq(MilkMoney.Where(link(6450), 6450, 10), nil)          -- the bags plugin leaves them all
    assert(MilkMoney.Where(link(50), 50, 2))
    -- more than one stack holds: the biggest first
    RXPCData.currentStep = 1
    restedxp({ step({ tag = "collect", id = 6450, qty = 13, questId = 20 }) }, 1)
    keys = {}
    for k in pairs(ns.GuideSlots()) do keys[#keys + 1] = k end
    table.sort(keys)
    eq(table.concat(keys, ","), "5,101")                    -- 10, then the smallest that covers the other 3
    ns.Refresh()
    -- the Items page says which step; dragging it out of Keep releases it
    ns.OpenWindow("sell")
    local column = {}
    for _, f in ipairs(frames) do
        if f.info and f.view and not f.view.sell then column[f.section] = f end
    end
    local function move(from, to)
        for _, r in ipairs(column[from].rows) do
            if r.shown and r.row.itemID == 6450 then
                r.scripts.OnDragStart(r)
                column[to].mouseOver = true
                r.scripts.OnDragStop(r)
                column[to].mouseOver = false
                return r
            end
        end
        error("no bandage in " .. from)
    end
    local held = column.keep.rows[1]
    eq(held.row.itemID, 6450) eq(held.value.text, "Step 1")
    move("keep", "vendor")
    eq(next(ns.GuideSlots()), nil) eq(ns.char.guideSell[6450], true) eq(#ns.result.kept, 0)
    -- keeping it takes that back
    move("vendor", "keep")
    eq(ns.db.ignored[6450], "Silk Bandage") eq(ns.char.guideSell[6450], nil)
    ns.db.ignored[6450] = nil
    ns.Refresh()
    -- the guide moving on is noticed without any bag changing
    for _, tick in ipairs(tickers) do tick() end
    runTimers() runTimers()
    timers = {}
    for _, tick in ipairs(tickers) do tick() end
    eq(#timers, 0)                                          -- nothing moved
    RXPCData.currentStep = 2
    for _, tick in ipairs(tickers) do tick() end
    eq(#timers, 1)
    LibStub, RXPCData, C_QuestLog = nil, nil, nil
end)

-- The menu's tables: their headings, search boxes, filter menus and rows
local function heading(key, shownOn)
    for _, f in ipairs(frames) do
        if f.arrow and f.column and f.column.key == key and (not shownOn or f.column.label == shownOn) then return f end
    end
    error("no heading " .. key)
end
local function click(f) f.scripts.OnClick(f) end
local function search(key, text)
    for _, f in ipairs(frames) do
        if f.kind == "EditBox" and f.search == key then
            f:SetText(text) f.scripts.OnTextChanged(f)
            return f
        end
    end
    error("no search box " .. key)
end
local function clearOf(key)
    for _, f in ipairs(frames) do if f.clears == key then return f end end
end
-- the filter menu's lines now on show, by label
local function menuLines()
    local out, byLabel = {}, {}
    for _, f in ipairs(frames) do
        if f.option and f.shown and f.parent.shown then
            out[#out + 1] = f.option.label
            byLabel[f.option.label] = f
        end
    end
    return table.concat(out, ","), byLabel
end
local function pick(column, label)
    local funnel = heading(column).funnel
    click(funnel)
    local _, lines = menuLines()
    assert(lines[label], "no choice " .. label .. " in " .. menuLines())
    click(lines[label])
end

test("tables: sort both ways with an arrow, a filter's menu, search and clear", function()
    world() haul()
    clock = 100 * 86400
    local ns = load()
    ns.RecordSale("a", "Beta", 20, 500, clock)
    ns.RecordSale("a", "alpha", 3, 900, clock)
    ns.RecordSale("a", "Gamma", 7, 100, clock)
    ns.OpenWindow("sellers")
    local function listed()
        local out = {}
        for _, f in ipairs(frames) do
            if f.row and f.shown and f.cells and f.parent.kind == "Frame" and f.row.earned then out[#out + 1] = f.row.name end
        end
        return table.concat(out, ",")
    end
    local function arrows()
        local out = {}
        for _, f in ipairs(frames) do
            if f.arrow and f.arrow.shown then out[#out + 1] = f.column.key .. (f.arrow.down and " down" or " up") end
        end
        return table.concat(out, ",")
    end
    click(heading("earned"))
    eq(listed(), "alpha,Beta,Gamma") eq(arrows(), "earned down")
    click(heading("earned"))
    eq(listed(), "Gamma,Beta,alpha") eq(arrows(), "earned up")
    eq(ns.db.chart.sort, "earned") eq(ns.db.chart.sortDir.sellers, "asc")
    click(heading("name", "Item"))                          -- text starts A to Z
    eq(listed(), "alpha,Beta,Gamma") eq(arrows(), "name up")
    click(heading("name", "Item"))
    eq(listed(), "Gamma,Beta,alpha") eq(arrows(), "name down")
    click(heading("qty", "Sold"))                           -- another column starts its own way again
    eq(arrows(), "qty down") eq(listed(), "Beta,Gamma,alpha")
    eq(clearOf("sellers").shown, false)
    search("sellers", "ALPH")
    eq(listed(), "alpha") eq(clearOf("sellers").shown, true)
    search("sellers", "%")                                  -- plain text, not a pattern
    eq(listed(), "")
    assert(texts():find(ns.NOTHING_MATCHES, 1, true))
    click(clearOf("sellers"))
    eq(listed(), "Beta,Gamma,alpha") eq(search("sellers", "").text, "")
    click(heading("qty", "Sold").funnel)
    assert(menuLines():find("^All,"), menuLines())
    click(heading("qty", "Sold").funnel)                    -- the same button closes it
    eq(menuLines(), "")
    pick("qty", "5 or more")
    eq(listed(), "Beta,Gamma") eq(heading("qty", "Sold").funnel.on, true)
    pick("earned", "100g or more")                          -- filters add up
    eq(listed(), "")
    click(clearOf("sellers"))
    eq(heading("qty", "Sold").funnel.on, false)
    click(heading("qty", "Sold").funnel)
    assert(menuLines() ~= "")
    ns.ui.closeMenu()
    eq(menuLines(), "")
    clock = nil
end)

test("tables: what is unknown sorts last either way, and the saved choice holds", function()
    world()
    local ns = load()
    local changed = 0
    local tbl = ns.ui.table("t", { columns = { { key = "name", label = "Name", textual = true }, { key = "n", label = "N", filter = "count" } },
        setting = "tSort", default = "n", search = function(row) return row.name end, changed = function() changed = changed + 1 end })
    local rows = { { name = "b", n = 2 }, { name = "C" }, { name = "a", n = 7 }, { name = "d", n = 2 } }
    local function order()
        local out = {}
        for _, row in ipairs(tbl:apply(rows)) do out[#out + 1] = row.name end
        return table.concat(out)
    end
    eq(order(), "abdC")                                     -- equals stay as they came
    tbl:clickSort("n")
    eq(order(), "bdaC")
    tbl:clickSort("name")
    eq(order(), "abCd")                                     -- capitals make no difference
    tbl:clickSort("name")
    eq(order(), "dCba")
    eq(rows[1].name, "b")                                   -- the list given is not reordered
    tbl:setFilter("n", 5)
    eq(order(), "a")                                        -- unknown is not 5 or more
    eq(changed, 4)
    ns.db.chart.tSort = "gone"                              -- a column no longer there
    eq(tbl:sortKey(), "n")
end)

test("tables: best sellers, mobs, zones and characters have them too", function()
    world() haul()
    clock = 100 * 86400
    local ns = load()
    for i = 1, 30 do ns.RecordSale("a", ("Thing %02d"):format(i), i, i * 100, clock) end
    ns.OpenWindow("sellers")
    local function first()
        for _, f in ipairs(frames) do
            if f.row and f.shown and f.cells and not f.cells.keep then return f.row.name end
        end
    end
    click(heading("qty", "Sold"))
    eq(first(), "Thing 30")
    click(heading("qty", "Sold"))
    eq(first(), "Thing 01")
    search("sellers", "thing 2")
    eq(first(), "Thing 20")
    assert(texts():find("10 of 30 items", 1, true), texts())
    click(clearOf("sellers"))
    pick("qty", "10 or more")
    eq(first(), "Thing 10")
    click(clearOf("sellers"))
    clock = nil

    world() haul()
    ns = load(nil, nil, others())
    ns.OpenWindow("characters")
    local function names()
        local out = {}
        for _, f in ipairs(frames) do
            if f.char and f.shown then out[#out + 1] = f.char.name end
        end
        return table.concat(out, ",")
    end
    local all = names()
    assert(all:find("Alt", 1, true) and all:find("Bank", 1, true), all)
    search("characters", "ban")
    eq(names(), "Bank")
    click(clearOf("characters"))
    eq(names(), all)
    click(heading("name", "Character"))
    assert(names():find("^Alt,Bank"), names())
    pick("gold", "1g or more")
    assert(names():find("Alt", 1, true), names())
    pick("gold", "100g or more")
    eq(names(), "")
    assert(texts():find(ns.NOTHING_MATCHES, 1, true))

    farmWorld(KOBOLD, "Kobold Miner")
    ns = load()
    lootWindow({ { coin = 250, from = { KOBOLD, 250 } } })
    ns.fire("LOOT_OPENED") pay(ns, 250) ns.fire("LOOT_CLOSED")
    GetRealZoneText = function() return "The Deadmines" end
    UnitGUID = function(unit) if unit == "target" then return "Creature-0-1-2-3-99-00007" end return guid end
    UnitName = function(unit) if unit == "target" then return "Defias Thug" end return "Tester" end
    lootWindow({ { coin = 900, from = { "Creature-0-1-2-3-99-00007", 900 } } })
    ns.fire("LOOT_OPENED") pay(ns, 900) ns.fire("LOOT_CLOSED")
    ns.OpenWindow("mobs")
    local function mobs()
        local out = {}
        for _, f in ipairs(frames) do
            if f.row and f.shown and f.rank then out[#out + 1] = f.row.name end
        end
        return table.concat(out, ",")
    end
    eq(mobs(), "Defias Thug,Kobold Miner")
    click(heading("each"))
    eq(mobs(), "Kobold Miner,Defias Thug")
    search("mobs", "deadmines")                             -- by zone as well as by name
    eq(mobs(), "Defias Thug")
    assert(texts():find("1 of 2 mobs and nodes", 1, true), texts())
    search("mobs", "")
    pick("zone", "Elwynn Forest")
    eq(mobs(), "Kobold Miner")
    search("mobs", "defias")
    eq(mobs(), "")
    assert(texts():find(ns.NOTHING_MATCHES, 1, true))
    click(clearOf("mobs"))
    eq(mobs(), "Kobold Miner,Defias Thug")
    -- which mobs make the list goes by their worth, whatever the order shown
    ns.TOP_MOBS = 1
    ns.RefreshWindow()
    eq(mobs(), "Defias Thug")
    ns.TOP_MOBS = 50
    ns.OpenWindow("farm")
    search("zones", "dead")
    assert(texts():find("1 of ", 1, true), texts())
    click(clearOf("zones"))
end)

local failed = 0
for _, name in ipairs(names) do
    local ok, err = xpcall(tests[name], debug.traceback)
    if not ok then
        failed = failed + 1
        io.write("FAILED ", name, "\n", err, "\n")
    end
end
io.write(("%d tests, %d failed\n"):format(#names, failed))
io.flush()
if failed > 0 then
    error(failed .. " tests failed", 0)
end
