-- Short pop-ups near the top of the screen: a celebration for a valuable pickup, and reminders.
-- One shows at a time; others wait their turn. Click one to close it, shift-drag to move them all.

local _, ns = ...

local HOLD, FADE = 5, 1               -- seconds shown, then fading
local WIDTH, HEIGHT = 320, 58
local KINDS = {
    celebrate = { border = { 1, 0.82, 0 }, title = { 1, 0.82, 0 } },
    info = { border = { 0.4, 0.4, 0.4 }, title = { 0.94, 0.94, 0.93 } },
}

local frame, queue, showing = nil, {}, false

local function build()
    frame = CreateFrame("Button", "MilkMoneyToast", UIParent, "BackdropTemplate")
    frame:SetSize(WIDTH, HEIGHT)
    frame:SetFrameStrata("HIGH")
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
    frame:SetBackdropColor(0.102, 0.102, 0.098, 0.94)
    frame.icon = frame:CreateTexture(nil, "ARTWORK")
    frame.icon:SetSize(38, 38)
    frame.icon:SetPoint("LEFT", 10, 0)
    frame.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    frame.title = frame:CreateFontString(nil, "OVERLAY")
    frame.title:SetFont(STANDARD_TEXT_FONT, 14, "")
    frame.title:SetPoint("TOPLEFT", frame.icon, "TOPRIGHT", 10, -1)
    frame.title:SetPoint("RIGHT", -10, 0)
    frame.title:SetJustifyH("LEFT")
    frame.text = frame:CreateFontString(nil, "OVERLAY")
    frame.text:SetFont(STANDARD_TEXT_FONT, 12, "")
    frame.text:SetTextColor(0.94, 0.94, 0.93)
    frame.text:SetPoint("TOPLEFT", frame.title, "BOTTOMLEFT", 0, -4)
    frame.text:SetPoint("RIGHT", -10, 0)
    frame.text:SetJustifyH("LEFT")
    frame:SetScript("OnDragStart", function(self)
        if IsShiftKeyDown() then
            self:StartMoving()
        end
    end)
    frame:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, relative, x, y = self:GetPoint(1)
        ns.db.toastPoint = { point, relative, math.floor(x + 0.5), math.floor(y + 0.5) }
    end)
    frame:SetScript("OnClick", function() ns.NextToast() end)
    frame:Hide()
end

local function place()
    local p = ns.db.toastPoint
    frame:ClearAllPoints()
    frame:SetPoint(p[1], UIParent, p[2], p[3], p[4])
end

function ns.NextToast()
    if frame then
        frame:Hide()
        frame:SetScript("OnUpdate", nil)
    end
    showing = false
    local toast = table.remove(queue, 1)
    if not toast then
        return
    end
    if not frame then
        build()
    end
    showing = true
    local look = KINDS[toast.kind] or KINDS.info
    place()
    frame:SetBackdropBorderColor(look.border[1], look.border[2], look.border[3], 1)
    frame.icon:SetTexture(toast.icon or "Interface\\Icons\\INV_Misc_Coin_02")
    frame.title:SetText(toast.title)
    frame.title:SetTextColor(look.title[1], look.title[2], look.title[3])
    frame.text:SetText(toast.text or "")
    frame:SetAlpha(1)
    frame:Show()
    if toast.sound and ns.db.toastSound and PlaySound then
        pcall(PlaySound, toast.sound)
    end
    local shown = 0
    frame:SetScript("OnUpdate", function(self, elapsed)
        if self:IsMouseOver() then
            return  -- held while the pointer is on it
        end
        shown = shown + elapsed
        if shown > HOLD then
            self:SetAlpha(math.max(0, 1 - (shown - HOLD) / FADE))
        end
        if shown > HOLD + FADE then
            ns.NextToast()
        end
    end)
end

-- toast: title, text, icon, kind ("celebrate" or "info"), sound (a sound kit id).
function ns.Toast(toast)
    queue[#queue + 1] = toast
    if not showing then
        ns.NextToast()
    end
end

function ns.ToastQueue()
    return queue, showing
end
