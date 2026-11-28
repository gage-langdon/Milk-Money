-- What a stack is worth. No game calls in here, so it can be tested on its own.

local _, ns = ...

-- item: count, vendor (per unit), auction (per unit or nil), noAuction (bound, quest, damaged...), quality
-- Returns copper, and "auction" or "vendor" for where it would be sold (nil when worthless or left out).
-- An auction must earn the whole stack s.minGain more than a vendor, or it isn't worth the trouble. Items no
-- vendor buys are always for the auction house.
function ns.StackValue(item, s)
    local vendor = (item.vendor or 0) * item.count
    if item.noAuction and s.bound == "ignore" then
        return 0, nil
    end
    local auction
    -- grey junk doesn't sell at auction, whatever price was once seen: only the player's own choice lists it
    local junk = item.quality == 0 and item.forced ~= "auction"
    if s.mode ~= "vendor" and not item.noAuction and not junk and item.auction then
        local tooHigh = s.maxMultiple > 0 and (item.vendor or 0) > 0 and item.auction > item.vendor * s.maxMultiple
        if not tooHigh then
            auction = math.floor(item.auction * item.count * (100 - s.reduction) / 100)
        end
    end
    -- where the player put it wins over what the prices say
    if item.forced == "vendor" and vendor > 0 then
        return vendor, "vendor"
    elseif item.forced == "auction" and not item.noAuction then
        local listed = auction or vendor
        if listed > 0 then
            return listed, "auction"
        end
    end
    local value, where = vendor, "vendor"
    local worth = auction and (s.mode == "auction" or auction > vendor)
    if worth and vendor > 0 and s.minGain > 0 and auction - vendor < s.minGain then
        worth = false
    end
    if worth then
        value, where = auction, "auction"
    end
    if value <= 0 or value < s.minValue then
        return 0, nil
    end
    return value, where
end

-- "1g 20s 5c", coloured unless plain. Copper is shown only on sums under 10 silver: above that it is noise.
-- hideCopper (compact) leaves it out from 1 silver. "plain" is exact, for checks.
local COLORS = { g = "ffffd700", s = "ffc7c7cf", c = "ffeda55f" }
local ICONS = { g = "UI-GoldIcon", s = "UI-SilverIcon", c = "UI-CopperIcon" }

-- The player's choice: coin icons (the default) or letters.
function ns.MoneyStyle()
    return ns.db and ns.db.moneyStyle == "letters" and "letters" or "icons"
end

function ns.FormatMoney(copper, style, hideCopper)
    copper = math.max(0, math.floor(copper + 0.5))
    if (hideCopper and copper >= 100) or (style ~= "plain" and copper >= 1000) then
        copper = math.floor(copper / 100) * 100
    end
    local amounts = { g = math.floor(copper / 10000), s = math.floor(copper / 100) % 100, c = copper % 100 }
    local parts = {}
    for _, unit in ipairs({ "g", "s", "c" }) do
        local n = amounts[unit]
        if n > 0 or unit == "c" and #parts == 0 then
            if style == "icons" then
                parts[#parts + 1] = n .. "|TInterface\\MoneyFrame\\" .. ICONS[unit] .. ":0|t"
            elseif style == "plain" then
                parts[#parts + 1] = n .. unit
            else
                parts[#parts + 1] = n .. "|c" .. COLORS[unit] .. unit .. "|r"
            end
        end
    end
    return table.concat(parts, " ")
end
