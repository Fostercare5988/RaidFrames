-- RaidFrames: the minimap button (1.2.0). Click: a menu (the grid on or off, the
-- preview of the place you are in, a ready check when you lead or assist a raid);
-- right-click: the page; drag: round the minimap, the angle saved. AutoLazy's tray
-- takes it in like any other minimap button.
local _, R = ...
local db = RaidFramesDB
local RADIUS = 80 -- UNVERIFIED with a square minimap (Tweaks): there the tray holds it

local button = CreateFrame("Button", "RaidFrames_Minimap", Minimap)

local function Place()
    local angle = math.rad(db.minimapAngle)
    button:ClearAllPoints()
    button:SetPoint("CENTER", Minimap, "CENTER", RADIUS * math.cos(angle), RADIUS * math.sin(angle))
end

-- While dragged only: the angle from the minimap's centre to the pointer.
local function Drag()
    local x, y = GetCursorPosition()
    local scale, cx, cy = Minimap:GetEffectiveScale(), Minimap:GetCenter()
    db.minimapAngle = math.floor(math.deg(math.atan2(y / scale - cy, x / scale - cx)) + 0.5)
    Place()
end

-- The menu (XMLUtil.md, Menus and dropdowns). The grid's switch goes through the page's
-- setting; a preview is the page's button, pressed again to end it.
local function Enabled() return db.enabled end
local function Previewing(key) return R.Previewing() == key end
local function Menu(_, root)
    root:CreateTitle("RaidFrames")
    root:CreateCheckbox("Use the grid", Enabled, function() Settings.SetValue("RaidFrames_enabled", not db.enabled) end)
    if db.enabled then
        -- The place in use, or the one previewed (pressed again, the preview ends).
        local key = R.Previewing() or R.place
        for _, place in ipairs(R.PLACES) do
            if place.key == key then root:CreateCheckbox(place.name .. " preview", Previewing, R.Preview, key) end
        end
    end
    -- The client's ready check: a raid's leader and assistants only (stock 1.12).
    if GetNumRaidMembers() > 0 and (IsRaidLeader() or IsRaidOfficer()) then
        root:CreateButton("Ready check", DoReadyCheck)
    end
    root:CreateDivider()
    root:CreateButton("Settings", R.OpenPage)
end

button:SetSize(32, 32)
button:SetFrameStrata("MEDIUM")
button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
button:RegisterForDrag("LeftButton")
local icon = button:CreateTexture(nil, "BACKGROUND")
icon:SetSize(20, 20)
icon:SetPoint("CENTER", button, "CENTER", 0, 1)
icon:SetTexture("Interface\\AddOns\\RaidFrames\\media\\RaidFrames-Icon") -- the healer's cross, one arm hurt
local border = button:CreateTexture(nil, "OVERLAY")
border:SetSize(54, 54)
border:SetPoint("TOPLEFT", button, "TOPLEFT", 0, 0)
border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
-- The button by GetMouseButtonClicked: ClassicAPI's chained OnClick may call the
-- handler with no arguments (seen in play, 2026-11-23).
button:SetScript("OnClick", function()
    GameTooltip:Hide()
    if GetMouseButtonClicked() == "RightButton" then R.OpenPage() else MenuUtil.CreateContextMenu(button, Menu) end
end)
button:SetScript("OnEnter", function()
    GameTooltip:SetOwner(this, "ANCHOR_LEFT")
    GameTooltip:SetText("RaidFrames")
    GameTooltip:AddLine("Click: the grid, this place's preview, ready check. Right-click: settings. Drag: move.", 1, 1, 1)
    GameTooltip:Show()
end)
button:SetScript("OnLeave", function() GameTooltip:Hide() end)
button:SetScript("OnDragStart", function() GameTooltip:Hide(); this:SetScript("OnUpdate", Drag) end)
button:SetScript("OnDragStop", function() this:SetScript("OnUpdate", nil) end)
button:SetScript("OnHide", function() this:SetScript("OnUpdate", nil) end)
Place()

-- The page's switch.
function R.apply.minimap() button:SetShown(db.minimap) end
R.apply.minimap()
