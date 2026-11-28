-- /milkmoney

local _, ns = ...

local function itemFrom(text)
    local id = tonumber(text:match("item:(%d+)") or text:match("^%s*(%d+)%s*$"))
    return id, text:match("|h%[(.-)%]|h")
end

function ns.Ignore(itemID, link)
    local name = link and link:match("|h%[(.-)%]|h")
    if not name and C_Item and C_Item.GetItemNameByID then
        name = C_Item.GetItemNameByID(itemID)
    end
    name = name or ("item " .. itemID)
    ns.SetKept(itemID, name)
    ns.Print(("Keeping %s: it is not counted anywhere."):format(name))
    ns.ApplySettings()
end

local commands = {}

function commands.show() ns.db.shown = true end
function commands.hide() ns.db.shown = false end
function commands.toggle() ns.db.shown = not ns.db.shown end
function commands.lock() ns.db.locked = true end
function commands.unlock() ns.db.locked = false end
function commands.center() ns.db.point = ns.Copy(ns.defaults.point) end

function commands.ignore(rest)
    local id = itemFrom(rest)
    if id then
        ns.Ignore(id, rest)
    else
        ns.Print("Shift-click an item after the command: /milk keep [item]")
    end
end

function commands.unignore(rest)
    local id, name = itemFrom(rest)
    if id and ns.IsKept(id) then
        ns.Print(("Counting %s again."):format(name or ns.db.ignored[id] or "that item"))
        ns.SetKept(id, nil)
    else
        ns.Print("That item isn't kept.")
    end
end

function commands.menu() ns.ToggleWindow() end
function commands.chart() ns.OpenWindow("overview") end
function commands.sales() ns.OpenWindow("sellers") end
function commands.news() ns.ShowNews("news") end
function commands.sort() ns.ToggleSorter() end

commands.keep, commands.count = commands.ignore, commands.unignore

function commands.total()
    ns.Refresh()
    for _, line in ipairs(ns.Lines(ns.db, ns.result)) do
        ns.Print(line.label .. ": " .. ns.FormatMoney(line.value, ns.MoneyStyle(), ns.Look().hideCopper))
    end
end

local HELP = {
    "/milkmoney - settings",
    "/milkmoney menu - the menu",
    "/milkmoney sort - the sorting window",
    "/milkmoney chart or sales - value over time, best sellers",
    "/milkmoney news - what's new",
    "/milkmoney show, hide or toggle",
    "/milkmoney lock, unlock or center",
    "/milkmoney total - print the total",
    "/milkmoney keep [item] and count [item] - leave an item out, or count it again",
}

SLASH_MILKMONEY1 = "/milkmoney"
SLASH_MILKMONEY2 = "/milk"
SlashCmdList.MILKMONEY = function(input)
    local command, rest = (input or ""):match("^%s*(%S*)%s*(.-)%s*$")
    command = command:lower()
    if command == "" then
        ns.OpenOptions()
    elseif commands[command] then
        commands[command](rest)
        ns.ApplySettings()
        ns.RefreshOptions()
    else
        for _, line in ipairs(HELP) do
            ns.Print(line)
        end
    end
end
