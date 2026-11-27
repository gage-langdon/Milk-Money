-- A small public interface for other addons, such as a bag sorter.
--
--   MilkMoney.Where(link, itemID, count, bound) -> "auction" | "vendor" | nil, copper, item type
--       Where Milk Money would sell a stack, by the player's own settings. nil when it doesn't count it
--       (a switched-off type or quality, an ignored item, no value) or the item is still loading.
--   MilkMoney.OnChange(func)
--       func() runs after each recount of the bags, when prices or contents may have changed.

local _, ns = ...

local listeners = {}

MilkMoney = {}

function MilkMoney.Where(link, itemID, count, bound)
    if not ns.db or type(link) ~= "string" then
        return nil
    end
    local item = ns.ItemFromLink(link, itemID, count or 1)
    if not item or not ns.Counts(item) or ns.GuideNeeds()[item.itemID] then
        return nil
    end
    item.noAuction = item.noAuction or bound == true
    if ns.db.mode ~= "vendor" and not item.noAuction then
        item.auction = ns.AuctionPrice(link, itemID)
    end
    local value, where = ns.StackValue(item, ns.db)
    return where, value, item.category
end

function MilkMoney.OnChange(func)
    if type(func) == "function" then
        listeners[#listeners + 1] = func
    end
end

function ns.Changed()
    for _, func in ipairs(listeners) do
        local ok, err = pcall(func)
        if not ok and geterrorhandler then
            geterrorhandler()(err)
        end
    end
end
