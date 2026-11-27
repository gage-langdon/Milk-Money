-- Sorts items into types the player can turn on or off. Uses the client's item class and subclass
-- numbers, which are the same in every language.

local _, ns = ...

-- count = false: never counted (quest items and keys).
ns.categories = {
    { key = "leather",    label = "Leather" },
    { key = "herb",       label = "Herbs" },
    { key = "ore",        label = "Ore, bars and stone" },
    { key = "cloth",      label = "Cloth" },
    { key = "meat",       label = "Meat, fish and cooking" },
    { key = "enchanting", label = "Enchanting" },
    { key = "elemental",  label = "Elemental" },
    { key = "gem",        label = "Gems" },
    { key = "parts",      label = "Engineering parts" },
    { key = "trade",      label = "Other trade goods" },
    { key = "potion",     label = "Potions, elixirs and flasks" },
    { key = "food",       label = "Food and drink" },
    { key = "bandage",    label = "Bandages" },
    { key = "consumable", label = "Other consumables" },
    { key = "weapon",     label = "Weapons" },
    { key = "armor",      label = "Armor" },
    { key = "recipe",     label = "Recipes" },
    { key = "bag",        label = "Bags and quivers" },
    { key = "ammo",       label = "Ammunition" },
    { key = "reagent",    label = "Reagents" },
    { key = "junk",       label = "Junk (grey items)" },
    { key = "misc",       label = "Miscellaneous" },
    { key = "quest",      label = "Quest items and keys", count = false },
}

ns.categoryByKey = {}
for _, cat in ipairs(ns.categories) do
    ns.categoryByKey[cat.key] = cat
end

local byClass = {
    [0] = "consumable", [1] = "bag", [2] = "weapon", [3] = "gem", [4] = "armor", [5] = "reagent", [6] = "ammo",
    [7] = "trade", [8] = "consumable", [9] = "recipe", [11] = "bag", [12] = "quest", [13] = "quest", [15] = "misc",
    [16] = "consumable", [17] = "misc", [19] = "armor",
}

local bySubclass = {
    [0] = { [1] = "potion", [2] = "potion", [3] = "potion", [5] = "food", [7] = "bandage" },
    [7] = { [1] = "parts", [2] = "parts", [3] = "parts", [4] = "gem", [5] = "cloth", [6] = "leather", [7] = "ore",
            [8] = "meat", [9] = "herb", [10] = "elemental", [12] = "enchanting" },
}

function ns.CategoryOf(classID, subclassID, quality)
    local key = byClass[classID] or "misc"
    if quality == 0 and key ~= "quest" then
        return "junk"
    end
    local sub = bySubclass[classID]
    return sub and sub[subclassID] or key
end
