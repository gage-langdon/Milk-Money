-- Saved settings, events and the refresh timer.

local ADDON, ns = ...
ns.name = ADDON

ns.defaults = {
    version = 4,
    -- pricing
    source = "auto",          -- auto, or a key from ns.sources
    mode = "best",            -- best, auction, vendor
    reduction = 5,            -- percent taken off auction prices
    minGain = 0,              -- copper a whole stack must earn over a vendor to be worth auctioning
    maxAge = 0,               -- days; 0 = any age (only for sources that know the age)
    maxMultiple = 0,          -- ignore auction prices above this many times vendor value; 0 = off
    tsmPrice = "DBMarket",
    -- what counts
    bound = "vendor",         -- vendor, ignore
    minValue = 0,             -- copper; a stack worth less is left out
    qualities = { [0] = true, [1] = true, [2] = true, [3] = true, [4] = true, [5] = true },
    ignored = {},             -- itemID -> name
    -- gold on its way
    askAuctions = true,       -- ask for your auctions when the auction house opens
    record = true,            -- keep value and sales over time
    chart = {
        tab = "overview", range = "month", all = false,   -- the last choices are kept
        sort = "extra", source = "all", types = "all",
        farmSort = "perHour", mobSort = "each", overview = "worth",
        itemSort = "value", charSort = "total",
        lootSort = "when", lootItemSort = "value", lootView = "every", statsChart = "gold", statsRange = "all",
        zoneQuests = false,   -- quest gold counted in the Zones page's figures
        spendSort = "when",
        sortDir = {},         -- table -> "asc" or "desc", once turned
    },
    panelToday = true,        -- the panel shows today's gain or loss
    toastPickup = true,       -- a pop-up for a valuable pickup ...
    pickupMin = 10000,        -- ... worth at least this much
    toastSound = true,
    addonHint = true,         -- a pop-up when no price addon is installed
    scanReminder = true,      -- a pop-up when auction prices are missing or grow old ...
    scanAge = 1,              -- ... this many days
    remindEvery = 2,          -- hours between reminders
    toastPoint = { "TOP", "TOP", 0, -160 },
    guideHold = true,         -- hold back items a RestedXP guide still needs
    panelLastLoot = true,     -- the panel shows what the last loot was worth
    panelSession = true,      -- the panel shows what this character earned since logging in
    panelDungeon = true,      -- the panel shows the gain or loss of the dungeon you are in, or just left
    -- display
    parts = { gold = true, vendor = true, pending = true, mail = true, auction = true },
    shown = true,
    locked = false,
    layout = "vertical",      -- vertical, or horizontal: one line
    moneyStyle = "icons",     -- icons: coins; letters: 1g 20s
    size = "normal",          -- normal, compact: the panel's text, and copper hidden above a silver when compact
    collapsed = false,        -- the panel shows only its heading and the total
    hideInCombat = false,
    panelButton = true,
    minimapButton = true,
    whatsNew = true,          -- show the What's new card after an update
    seenNews = "",            -- the version whose card was shown; "new": a first install, not yet welcomed
    minimapAngle = 200,
    point = { "CENTER", "CENTER", 0, 200 },
    sorted = {},              -- itemID -> "vendor" or "auction": placed there by the player
    keptAt = {},              -- itemID -> a number that grows: the order things were put in their section by hand
    keptCount = 0,            -- that number, also used for the order things came into the bags
    sortBy = "recent",        -- the sorting window's order: recent (last added), name or value
    -- where the sorting window opens by itself
    autoSort = { vendor = true, auction = true, trade = true, mail = true, bags = true },
    sortPoint = { "CENTER", "CENTER", 40, 40 },   -- clear of the bags, which open on the right
}

local function copy(value)
    if type(value) ~= "table" then
        return value
    end
    local out = {}
    for k, v in pairs(value) do
        out[k] = copy(v)
    end
    return out
end
ns.Copy = copy

-- Adds what is missing and replaces values of the wrong type, so an old or damaged file cannot break the addon.
local function fill(target, defaults)
    for k, v in pairs(defaults) do
        if type(target[k]) ~= type(v) then
            target[k] = copy(v)
        elseif type(v) == "table" and k ~= "ignored" and k ~= "point" and k ~= "toastPoint" and k ~= "sortPoint" and k ~= "sorted" and k ~= "keptAt" then
            fill(target[k], v)
        end
    end
    return target
end
ns.Fill = fill

local OLD = { "view", "categories", "hideCopper", "hideEmpty", "showTitle", "heading", "showOther", "scale",
    "fontSize", "background", "panelRate",
    "sellButton", "sellAttached", "sellPoint", "sortWindow" }

function ns.LoadSettings(saved)
    local db = type(saved) == "table" and saved or {}
    if next(db) == nil then
        db.seenNews = "new"  -- nothing saved: welcome them instead of telling what changed
    end
    local defaults = copy(ns.defaults)
    -- settings of the one-line panel, the item-type view, the value page and the old look, now gone
    for _, key in ipairs(OLD) do
        db[key] = nil
    end
    if type(db.chart) == "table" then
        db.chart.liquid, db.chart.predicted, db.chart.gains = nil, nil, nil
        if db.chart.tab == "value" then
            db.chart.tab = "overview"
        end
    end
    fill(db, defaults)
    -- the sorting window's first place was over the bags: moved, unless the player had moved it
    local p = db.sortPoint
    if p[1] == "RIGHT" and p[2] == "RIGHT" and p[3] == -60 and p[4] == 0 then
        db.sortPoint = copy(ns.defaults.sortPoint)
    end
    -- version 2: the menu opens on 30 days; after that the last choice is kept
    if db.version < 2 then
        db.chart.range = "month"
    end
    if db.chart.tab == "items" then
        db.chart.tab = "sell"  -- the old Items page is gone; its name went to what was To sell
    end
    -- version 3: the overview's chart opens on net worth
    if db.version < 3 then
        db.chart.overview = "worth"
    end
    -- version 4: prices are old after a day, not two, unless the player chose otherwise; coins by default
    if db.version < 4 then
        if db.scanAge == 2 then
            db.scanAge = 1
        end
        db.moneyStyle = "icons"
        db.version = 4
    end
    return db
end

function ns.ResetSettings()
    local seen = ns.db.seenNews
    for k in pairs(MilkMoneyDB) do
        MilkMoneyDB[k] = nil
    end
    ns.db = ns.LoadSettings(MilkMoneyDB)
    ns.db.seenNews = seen  -- resetting is no reason to show the card again
    ns.ApplySettings()
end

-- Called after any setting changes.
function ns.ApplySettings()
    if ns.UpdateDisplaySettings then
        ns.UpdateDisplaySettings()
        ns.UpdateButtons()
    end
    ns.Refresh()
end

-- Many bag events arrive together; one scan covers them.
local queued = false
function ns.QueueRefresh(delay)
    if queued or not ns.db then
        return
    end
    queued = true
    C_Timer.After(delay or 0.2, ns.Guard(function()
        queued = false
        ns.Refresh()
    end))
end

function ns.Refresh()
    if not ns.db then
        return
    end
    local before = ns.result
    ns.result = ns.ScanBags()
    ns.result.wasPending = before and before.pendingIDs or {}
    ns.CheckPickups(ns.result)
    ns.Sample()
    if ns.UpdateDisplay then
        ns.UpdateDisplay(ns.result)
        ns.RefreshWindow()
    end
    if ns.TrackAdded then
        ns.TrackAdded()
    end
    if ns.UpdateSorter then
        ns.UpdateSorter()
    end
    if ns.Changed then
        ns.Changed()
    end
end

function ns.Print(text)
    DEFAULT_CHAT_FRAME:AddMessage("|cffffd100Milk Money|r: " .. text)
end

local frame = CreateFrame("Frame")
ns.eventFrame = frame
local handlers = {}

function handlers.ADDON_LOADED(name)
    if name ~= ADDON then
        return
    end
    MilkMoneyDB = type(MilkMoneyDB) == "table" and MilkMoneyDB or {}
    MilkMoneyCharDB = ns.LoadPending(MilkMoneyCharDB)
    ns.char = MilkMoneyCharDB
    MilkMoneyHistory = ns.LoadHistory(MilkMoneyHistory)
    ns.history = MilkMoneyHistory
    ns.db = ns.LoadSettings(MilkMoneyDB)
    frame:UnregisterEvent("ADDON_LOADED")
end

function handlers.PLAYER_LOGIN()
    ns.Identify()
    ns.CreateDisplay()
    ns.CreateButtons()
    ns.CreateOptions()
    ns.CreateBroker()
    ns.StartHistory()
    ns.StartLedger()
    ns.StartAlerts()
    ns.StartLoot()
    ns.StartGuide()
    ns.StartSorter()
    ns.WatchPrices()
    ns.ApplySettings()
    ns.StartNews()
end

local function worldChanged()
    ns.Identify()
    ns.QueueRefresh(1)
end
function handlers.PLAYER_ENTERING_WORLD(isLogin, isReload)
    ns.EnterSession(isLogin, isReload)
    ns.CheckDungeon()
    worldChanged()
end
handlers.GAME_RULES_CHANGED = worldChanged
-- Nothing is saved at logout: by then the game reports no gold.
function handlers.BAG_UPDATE_DELAYED() ns.QueueRefresh() end
function handlers.PLAYER_MONEY() ns.QueueRefresh() end
function handlers.AUCTION_HOUSE_CLOSED() ns.QueueRefresh(1) end  -- prices may have changed
function handlers.PLAYER_REGEN_DISABLED() ns.UpdateVisibility(true) end
function handlers.PLAYER_REGEN_ENABLED() ns.UpdateVisibility(false) end

function handlers.ITEM_DATA_LOAD_RESULT(itemID)
    if ns.waiting and ns.waiting[itemID] then
        ns.waiting[itemID] = nil
        ns.QueueRefresh(0.5)
    end
end
handlers.GET_ITEM_INFO_RECEIVED = handlers.ITEM_DATA_LOAD_RESULT

frame:SetScript("OnEvent", ns.Guard(function(_, event, ...)
    handlers[event](...)
end))
for event in pairs(handlers) do
    pcall(frame.RegisterEvent, frame, event)  -- not every client knows every event
end
