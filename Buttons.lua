-- A way to open the menu from the minimap. The panel has its own shortcuts along its foot.

local _, ns = ...

local ICON = "Interface\\Icons\\INV_Misc_Coin_02"
local minimapButton

local function click(_, button)
    if button == "RightButton" then
        ns.OpenOptions()
    else
        ns.ToggleWindow()
    end
end

local function tip(button, anchor, extra)
    button:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, anchor)
        GameTooltip:AddLine("Milk Money")
        GameTooltip:AddLine("Click for the menu, right-click for settings." .. extra, 0.8, 0.8, 0.8)
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)
end

-- Where on the minimap's edge an angle in degrees is.
function ns.MinimapPoint(angle, width)
    local radius = width / 2 + 5
    return radius * math.cos(math.rad(angle)), radius * math.sin(math.rad(angle))
end

-- The angle from the minimap's middle to the cursor.
function ns.MinimapAngle(x, y, centerX, centerY)
    return math.floor(math.deg(math.atan2(y - centerY, x - centerX)) % 360 + 0.5)
end

local function placeMinimapButton()
    minimapButton:ClearAllPoints()
    minimapButton:SetPoint("CENTER", Minimap, "CENTER", ns.MinimapPoint(ns.db.minimapAngle, Minimap:GetWidth()))
end

local function followCursor()
    local scale = Minimap:GetEffectiveScale()
    local x, y = GetCursorPosition()
    local centerX, centerY = Minimap:GetCenter()
    ns.db.minimapAngle = ns.MinimapAngle(x / scale, y / scale, centerX, centerY)
    placeMinimapButton()
end

local function createMinimapButton()
    local b = CreateFrame("Button", "MilkMoneyMinimapButton", Minimap)
    b:SetSize(31, 31)
    b:SetFrameStrata("MEDIUM")
    b:SetFrameLevel(8)
    b:SetMovable(true)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:RegisterForDrag("LeftButton")
    b:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
    local icon = b:CreateTexture(nil, "BACKGROUND")
    icon:SetSize(20, 20)
    icon:SetPoint("CENTER")
    icon:SetTexture(ICON)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    local border = b:CreateTexture(nil, "OVERLAY")
    border:SetSize(53, 53)
    border:SetPoint("TOPLEFT")
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    b:SetScript("OnClick", click)
    b:SetScript("OnDragStart", function(self) self:SetScript("OnUpdate", followCursor) end)
    b:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
    tip(b, "ANCHOR_LEFT", " Drag to move.")
    minimapButton = b
end

function ns.CreateButtons()
    if Minimap then
        createMinimapButton()
    end
end

function ns.UpdateButtons()
    if minimapButton then
        minimapButton:SetShown(ns.db.minimapButton)
        placeMinimapButton()
    end
end
