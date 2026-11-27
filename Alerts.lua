-- When to show a pop-up: a valuable pickup, and auction prices that have grown old.

local _, ns = ...

local CHECK_EVERY = 300       -- seconds between checks of how old the prices are
local SETTLE = 20             -- seconds after login before pickups count: the bags are still being read
local HOUR, DAY = 3600, 86400
local LOOT_SOUND = SOUNDKIT and (SOUNDKIT.UI_EPICLOOT_TOAST or SOUNDKIT.LOOT_WINDOW_COIN_SOUND) or 8959

local last              -- itemID -> units, from the previous scan
local loginAt

-- Pickups -----------------------------------------------------------------------------------------

-- Units and value per item of a scan, by item ID.
local function tally(result)
    local out = {}
    for _, row in ipairs(result.items) do
        local entry = out[row.itemID] or { count = 0, value = 0, link = row.link, name = row.name }
        out[row.itemID] = entry
        entry.count, entry.value = entry.count + row.count, entry.value + row.value
    end
    return out
end

-- New units worth at least the chosen amount, since the last scan. Not while trading, buying, crafting or at
-- the bank or mailbox, where items arrive that were not found.
function ns.CheckPickups(result)
    local now = tally(result)
    local before = last
    last = now
    if not before or not ns.db.toastPickup or ns.Busy() or not loginAt or time() - loginAt < SETTLE then
        return
    end
    for id, entry in pairs(now) do
        local had = before[id] and before[id].count or 0
        if entry.count > had and not result.pendingIDs[id] and (before[id] or not result.wasPending[id]) then
            local gained = math.floor(entry.value / entry.count * (entry.count - had))
            if gained >= ns.db.pickupMin then
                local units = entry.count - had
                ns.Toast({
                    kind = "celebrate", sound = LOOT_SOUND,
                    icon = GetItemIcon and GetItemIcon(id) or nil,
                    title = "Nice find! " .. ns.FormatMoney(gained, ns.MoneyStyle(), false),
                    text = (units > 1 and (units .. " x ") or "") .. entry.link,
                })
            end
        end
    end
end

-- Gold looted straight from a body or a chest.
function ns.CheckLootedGold(copper)
    if ns.db.toastPickup and copper >= ns.db.pickupMin then
        ns.Toast({ kind = "celebrate", sound = LOOT_SOUND, icon = "Interface\\Icons\\INV_Misc_Coin_01",
            title = "Nice find! " .. ns.FormatMoney(copper, ns.MoneyStyle(), false), text = "Gold looted" })
    end
end

-- Old or missing prices -------------------------------------------------------------------------

-- No price addon at all: auction values can't be known. Once a day per character, a little after login.
function ns.CheckPriceAddon(now)
    now = now or time()
    local s = ns.db
    if not s.addonHint or s.mode == "vendor" or #ns.AvailableSources() > 0 or now - (ns.char.addonHintAt or 0) < DAY then
        return
    end
    ns.char.addonHintAt = now
    ns.Toast({
        kind = "info", icon = "Interface\\Icons\\INV_Misc_QuestionMark",
        title = "Milk Money needs a price addon",
        text = "Install Auctionator, TradeSkillMaster, Auctioneer or Daylight UI for auction values. Using vendor prices for now.",
    })
end

-- A price addon that knows almost none of the counted items: it has not scanned yet.
function ns.NoScanYet()
    local r = ns.result
    return r ~= nil and ns.db.mode ~= "vendor" and #ns.AvailableSources() > 0 and r.asked >= 3 and r.priced * 4 < r.asked
end

-- How old, in days, the auction prices of the counted items in the bags are: the middle one. nil when there is
-- nothing to go on, or no price addon keeps ages. Prices the addon hasn't seen, or not for 21 days, count as 21.
function ns.PriceAge()
    if not (ns.AgeSource() and ns.result) then
        return nil
    end
    local ages = {}
    for _, row in ipairs(ns.result.items) do
        local days = ns.ItemAge(row.link, row.itemID)
        ages[#ages + 1] = type(days) == "number" and math.min(days, 21) or 21
    end
    if #ages < 3 then
        return nil
    end
    table.sort(ages)
    return ages[math.floor((#ages + 1) / 2)]
end

function ns.CheckPriceAge(now)
    now = now or time()
    local s = ns.db
    if not s.scanReminder or ns.Busy() or now - (ns.char.remindedAt or 0) < s.remindEvery * HOUR then
        return
    end
    if ns.NoScanYet() then
        ns.char.remindedAt = now
        ns.Toast({
            kind = "info", icon = "Interface\\Icons\\INV_Misc_Note_01",
            title = "No auction prices yet",
            text = "Open the auction house and run a full scan with your price addon.",
        })
        return
    end
    local age = ns.PriceAge()
    if age and age >= s.scanAge then
        ns.char.remindedAt = now
        ns.Toast({
            kind = "info", icon = "Interface\\Icons\\INV_Misc_Note_01",
            title = ("Your auction prices are %d day%s old"):format(age, age == 1 and "" or "s"),
            text = "Run a full scan at the auction house, so your totals stay right.",
        })
    end
end

function ns.StartAlerts()
    loginAt = time()
    if C_Timer.NewTicker then
        C_Timer.NewTicker(CHECK_EVERY, function() ns.CheckPriceAge() end)
    end
    C_Timer.After(SETTLE + 10, function()
        ns.CheckPriceAddon()
        ns.CheckPriceAge()
    end)
end

-- Opening the auction house counts as a reminder: no need to be told again soon after.
local frame = CreateFrame("Frame")
ns.alertsFrame = frame
frame:SetScript("OnEvent", function()
    if ns.char then
        ns.char.remindedAt = time()
    end
end)
pcall(frame.RegisterEvent, frame, "AUCTION_HOUSE_SHOW")
