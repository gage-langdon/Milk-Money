-- What happened that a figure alone doesn't tell: value that moved without being gained or lost, actions the game
-- blocked, errors of Milk Money's own, and what could not be sold or mailed. The latest few hundred are kept, for
-- the Logs page and for a report that can be pasted where help is asked for.

local ADDON, ns = ...

local MOST = 300
local REPORTED = 25

ns.LOG_KINDS = {
    value = "Value change", blocked = "Blocked action", error = "Error", selling = "Selling", mail = "Mail",
    trade = "Trade",
}

function ns.LoadLog(saved)
    local out = {}
    for _, e in ipairs(type(saved) == "table" and saved or {}) do
        if type(e) == "table" and type(e.t) == "number" and type(e.kind) == "string" and type(e.text) == "string" then
            out[#out + 1] = e
        end
    end
    return out
end

-- The same thing again, straight after, is counted on its line rather than filling the list.
function ns.Log(kind, text, copper)
    local log = ns.history and ns.history.log
    if not log then
        return
    end
    local last = log[#log]
    if last and last.kind == kind and last.text == text and last.copper == copper then
        last.count, last.t = (last.count or 1) + 1, time()
        return
    end
    log[#log + 1] = { t = time(), kind = kind, text = text, copper = copper, who = ns.charKey }
    while #log > MOST do
        table.remove(log, 1)
    end
end

-- A function whose errors are noted here, and then handed to the game's error handler just as before.
function ns.Guard(func)
    return function(...)
        local count, args = select("#", ...), { ... }
        local ok, problem = xpcall(function()
            return func(unpack(args, 1, count))
        end, function(message)
            ns.Log("error", tostring(message))
            local handler = geterrorhandler and geterrorhandler()
            if handler then
                handler(message)
            end
            return message
        end)
        if not ok and not geterrorhandler then
            error(problem, 0)
        end
    end
end

-- The game says which addon it blames when it blocks an action, and which action it was.
local frame = CreateFrame("Frame")
ns.logFrame = frame
frame:SetScript("OnEvent", function(_, _, blamed, action)
    if blamed == ADDON then
        ns.Log("blocked", "The game blocked an action and named Milk Money: " .. tostring(action))
    end
end)
pcall(frame.RegisterEvent, frame, "ADDON_ACTION_BLOCKED")
pcall(frame.RegisterEvent, frame, "ADDON_ACTION_FORBIDDEN")

-- Characters' names stay out of what is meant to be shared.
local function withoutNames(text)
    local names = {}
    for key, char in pairs(ns.history.chars) do
        names[#names + 1] = key
        if type(char.name) == "string" then
            names[#names + 1] = char.name
            for part in char.name:gmatch("%S+") do
                names[#names + 1] = part
            end
        end
    end
    table.sort(names, function(a, b) return #a > #b end)
    for _, name in ipairs(names) do
        if #name > 2 then
            local pattern = name:gsub("%W", "%%%0")
            text = text:gsub("%f[%w]" .. pattern .. "%f[%W]", "(character)")
        end
    end
    return text
end

-- Plain text: the versions, the price addons, and the latest entries, newest first.
function ns.LogReport()
    local metadata = C_AddOns and C_AddOns.GetAddOnMetadata or GetAddOnMetadata
    local lines = { "Milk Money " .. tostring(metadata and metadata(ADDON, "Version") or "?") }
    if GetBuildInfo then
        local version, build, _, interface = GetBuildInfo()
        lines[#lines + 1] = ("Game %s (%s), interface %s"):format(tostring(version), tostring(build), tostring(interface))
    end
    local installed = {}
    for _, source in ipairs(ns.sources) do
        if source.available() then
            installed[#installed + 1] = source.key
        end
    end
    local using = ns.SourceInUse()
    lines[#lines + 1] = ("Price source: %s, using %s. Found: %s"):format(tostring(ns.db.source),
        using and using.key or "none",
        #installed > 0 and table.concat(installed, ", ") or "none")
    local log = ns.history.log
    for i = #log, math.max(1, #log - REPORTED + 1), -1 do
        local e = log[i]
        lines[#lines + 1] = ("%s [%s] %s%s%s"):format(date("%m-%d %H:%M", e.t), ns.LOG_KINDS[e.kind] or e.kind,
            (e.text:gsub("|", "/")), e.copper and (" (" .. ns.FormatMoney(e.copper, "plain") .. ")") or "",
            e.count and (" x" .. e.count .. " times") or "")
    end
    if #log == 0 then
        lines[#lines + 1] = "Nothing logged."
    end
    return withoutNames(table.concat(lines, "\n"))
end
