-- A short card shown once: what's new after an update, or where things are after a first install. The menu's
-- "What's new" link and /milk news open it again.
--
-- Change NEWS only for releases worth telling players about: fixes alone don't show the card again.

local _, ns = ...

local ui = ns.ui
local C = ui.C
local WIDTH, ROW_H = 440, 50
local DELAY = 6             -- seconds after login, so it doesn't land on the loading screen

ns.NEWS_VERSION = "0.10"

-- Each: icon, title, text, and the menu page "Show me" opens (none: nothing to show there).
ns.NEWS = {
    news = {
        heading = "What's new in Milk Money 0.10",
        { icon = "Interface\\Icons\\INV_Misc_Coin_06", title = "Last loot: what you just made",
          text = "The panel shows what your last kill, chest, node or quest was worth. Hover it for details." },
        { icon = "Interface\\Icons\\INV_Misc_Coin_01", title = "Sell it all with one click",
          text = "At a vendor, Sell sells everything best sold there. What you keep stays.", page = "sell" },
        { icon = "Interface\\Icons\\INV_Misc_Coin_02", title = "Watch your net worth grow",
          text = "The Overview charts it hour by hour or day by day. Hover to see what it was made of.", page = "overview" },
        { icon = "Interface\\Icons\\INV_Misc_Map_01", title = "Farm where it pays",
          text = "Zones and Mobs show gold an hour, and what each kill or node is worth.", page = "farm" },
        { icon = "Interface\\Icons\\INV_Misc_Bag_08", title = "A new panel",
          text = "Shortcuts to every page along its foot, and a button that folds it to your total." },
    },
    welcome = {
        heading = "Welcome to Milk Money",
        { icon = "Interface\\Icons\\INV_Misc_Coin_02", title = "Your net worth, always on screen",
          text = "The panel adds up gold, bags, auctions and mail. Click it for the menu.", page = "overview" },
        { icon = "Interface\\Icons\\INV_Misc_Coin_01", title = "Sell it all with one click",
          text = "At a vendor, Sell sells everything best sold there. Keep what you use.", page = "sell" },
        { icon = "Interface\\Icons\\INV_Misc_Map_01", title = "Farm where it pays",
          text = "Zones and Mobs fill up as you play: gold an hour, and what each kill is worth.", page = "farm" },
        { icon = "Interface\\Icons\\INV_Misc_Note_01", title = "Get auction prices",
          text = "Add Auctionator, TradeSkillMaster, Auctioneer or Daylight UI, then scan the auction house." },
    },
}

local card

local function text(parent, size, c)
    local t = ui.fontString(parent, size, c[1], c[2], c[3])
    t:SetJustifyH("LEFT")
    return t
end

local function build()
    card = CreateFrame("Frame", "MilkMoneyNews", UIParent)
    card:SetPoint("CENTER", 0, 60)
    card:SetFrameStrata("DIALOG")
    card:SetClampedToScreen(true)
    card:SetMovable(true)
    card:EnableMouse(true)
    card:RegisterForDrag("LeftButton")
    card:SetScript("OnDragStart", card.StartMoving)
    card:SetScript("OnDragStop", card.StopMovingOrSizing)
    local bg = card:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    ui.fill(bg, C.bg, 0.98)
    ui.outline(card, { 0.29, 0.259, 0.192 })
    local band = card:CreateTexture(nil, "BACKGROUND", nil, 1)
    band:SetPoint("TOPLEFT", 1, -1)
    band:SetPoint("TOPRIGHT", -1, -1)
    band:SetHeight(30)
    ui.fill(band, C.head)
    card.heading = text(card, 13, C.gold)
    card.heading:SetPoint("TOPLEFT", 12, -9)
    local close = CreateFrame("Button", nil, card, "UIPanelCloseButton")
    close:SetSize(24, 24)
    close:SetPoint("TOPRIGHT", -3, -3)
    table.insert(UISpecialFrames, "MilkMoneyNews")  -- Escape closes it
    card.rows = {}
    for i = 1, math.max(#ns.NEWS.news, #ns.NEWS.welcome) do
        local row = CreateFrame("Frame", nil, card)
        row:SetSize(WIDTH - 24, ROW_H)
        row:SetPoint("TOPLEFT", 12, -40 - (i - 1) * ROW_H)
        row.icon = row:CreateTexture(nil, "ARTWORK")
        row.icon:SetSize(28, 28)
        row.icon:SetPoint("TOPLEFT", 0, -4)
        row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        row.title = text(row, 12, C.value)
        row.title:SetPoint("TOPLEFT", 38, -3)
        row.text = text(row, 10.5, C.sub)
        row.text:SetPoint("TOPLEFT", 38, -19)
        row.text:SetWidth(WIDTH - 24 - 38 - 72)
        row.text:SetJustifyV("TOP")
        row.text:SetWordWrap(true)
        row.show = ui.chip(row, "Show me", 62, 20)
        row.show:SetPoint("TOPRIGHT", 0, -8)
        row.show.label:SetTextColor(C.gold[1], C.gold[2], C.gold[3])
        row.show:SetScript("OnClick", function()
            card:Hide()
            ns.OpenWindow(row.page)
        end)
        card.rows[i] = row
    end
    card.foot = text(card, 9.5, C.sub)
    card.foot:SetPoint("BOTTOMLEFT", 12, 17)
    card.foot:SetText("See this again with What's new in the menu.")
    local done = ui.chip(card, "Got it", 90, 24)
    done:SetPoint("BOTTOMRIGHT", -12, 10)
    ui.choose(done, true)
    done:SetScript("OnClick", function() card:Hide() end)
end

-- kind: "news" or "welcome". Showing it counts as seen.
function ns.ShowNews(kind)
    if not card then
        build()
    end
    local news = ns.NEWS[kind] or ns.NEWS.news
    card.heading:SetText(news.heading)
    for i, row in ipairs(card.rows) do
        local item = news[i]
        row:SetShown(item ~= nil)
        if item then
            row.icon:SetTexture(item.icon)
            row.title:SetText(item.title)
            row.text:SetText(item.text)
            row.page = item.page
            row.show:SetShown(item.page ~= nil)
        end
    end
    card:SetSize(WIDTH, 40 + #news * ROW_H + 46)
    card:Show()
    ns.db.seenNews = ns.NEWS_VERSION
end

-- A while after login: the card, if this version's hasn't been seen. Not in a fight.
function ns.CheckNews()
    if not ns.db.whatsNew or ns.db.seenNews == ns.NEWS_VERSION then
        return
    end
    if InCombatLockdown() then
        C_Timer.After(10, ns.CheckNews)
        return
    end
    ns.ShowNews(ns.db.seenNews == "new" and "welcome" or "news")
end

function ns.StartNews()
    C_Timer.After(DELAY, ns.CheckNews)
end
