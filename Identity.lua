-- Who this character is, and which characters it can share gold and items with.
--
-- A group is one auction house and mail network: a ruleset (or realm) and a faction, such as "US PvE Horde".

local _, ns = ...

local REGIONS = { [1] = "US", [2] = "KR", [3] = "EU", [4] = "TW", [5] = "CN" }

-- A usable text: some clients hide values from addons at times, and names can be empty.
local function text(value)
    if issecretvalue and issecretvalue(value) then
        return nil
    end
    return type(value) == "string" and value ~= "" and value or nil
end

-- On clients without realms the game's rules say which ruleset this is. Nil when it can't tell.
local function ruleset()
    if not (RegionalUniqueNamesEnabled and RegionalUniqueNamesEnabled()) then
        return nil
    end
    local rules = Enum and Enum.GameRule
    if not (rules and rules.PvPRuleset and C_GameRules and C_GameRules.IsGameRuleActive) then
        return nil
    end
    local function on(rule)
        return rule ~= nil and C_GameRules.IsGameRuleActive(rule) == true
    end
    if on(rules.HardcoreRuleset) then
        return "Hardcore"
    end
    local kind = (on(rules.RPRuleset) and "RP " or "") .. (on(rules.PvPRuleset) and "PvP" or "")
    return kind == "" and "PvE" or (kind:gsub(" $", ""))
end

function ns.GroupName()
    local region = REGIONS[GetCurrentRegion and GetCurrentRegion()]
    local server = ruleset() or text(GetRealmName())
    local faction = text(UnitFactionGroup("player"))
    if not server or not faction then
        return nil  -- not known yet
    end
    return (region and region .. " " or "") .. server .. " " .. faction
end

-- Called at login and again when the world is entered, because the answers can come late.
function ns.Identify()
    local name = text(UnitName("player")) or "?"
    local oldKey = name .. "-" .. (text(GetRealmName()) or "")
    ns.charKey = ns.charKey or text(UnitGUID and UnitGUID("player")) or oldKey
    local chars = ns.history.chars
    if chars[oldKey] and oldKey ~= ns.charKey then
        -- Before 0.6 characters were kept by name, and logging out could save them without their gold.
        local old = chars[oldKey]
        chars[oldKey] = nil
        if not chars[ns.charKey] then
            local samples = {}
            for _, s in ipairs(old.samples) do
                if s[2] > 0 or s[3] > 0 then
                    samples[#samples + 1] = s
                end
            end
            chars[ns.charKey] = { samples = samples, sales = old.sales, ledger = old.ledger, include = old.include }
        end
    end
    local char = ns.CharData()
    -- Without realms a character has a last name, and mail is addressed to both.
    if RegionalUniqueNamesEnabled and RegionalUniqueNamesEnabled() and UnitFullName then
        local first, last = UnitFullName("player")
        if text(first) and text(last) then
            name = first .. " " .. last
        end
    end
    char.name = name
    char.group = ns.GroupName() or char.group
end

function ns.CharKey()
    return ns.charKey
end

-- The group of this character, or the one picked in the menu.
function ns.ViewedGroup()
    return ns.pickedGroup or ns.CharData().group
end

-- All known groups in order.
function ns.Groups()
    local seen, list = {}, {}
    for _, char in pairs(ns.history.chars) do
        if type(char.group) == "string" and not seen[char.group] then
            seen[char.group] = true
            list[#list + 1] = char.group
        end
    end
    table.sort(list)
    return list
end

function ns.PickNextGroup()
    local list, current = ns.Groups(), ns.ViewedGroup()
    for i, group in ipairs(list) do
        if group == current then
            ns.pickedGroup = list[i % #list + 1]
            return
        end
    end
    ns.pickedGroup = list[1]
end
