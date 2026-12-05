-- The grid: the roster, the events, who enemies attack, the previews, moving
-- it, and the game's own party frames and group grid kept out of the way while
-- it is on.
local _, R = ...

local db = RaidFramesDB
local RAID, PARTY = {}, { "party1", "party2", "party3", "party4" }
for i = 1, 40 do RAID[i] = "raid" .. i end
-- While a member shows: only its own unit events (### frame:RegisterUnitEvent).
local UNIT_EVENTS = { "UNIT_HEALTH", "UNIT_MAXHEALTH", "UNIT_POWER_UPDATE", "UNIT_MAXPOWER", "UNIT_DISPLAYPOWER",
    "UNIT_NAME_UPDATE", "UNIT_CONNECTION", "UNIT_IN_RANGE_UPDATE", "UNIT_AURA_DELTA", "INCOMING_RESURRECT_CHANGED" }
local GROUP_EVENTS = { "PARTY_LEADER_CHANGED", "RAID_TARGET_UPDATE", "PLAYER_TARGET_CHANGED" }
-- Aggro: the enemies in view are your target and every nameplate; their targets
-- are "<token>target" (### Unit tokens (nameplateN): the tokens chain), and
-- UNIT_TARGET says when one changes (### UNIT_TARGET event).
local ENEMIES, TARGET_OF = { "target" }, { target = "targettarget" }
for i = 1, 40 do
    ENEMIES[i + 1] = "nameplate" .. i
    TARGET_OF[ENEMIES[i + 1]] = ENEMIES[i + 1] .. "target"
end
local AGGRO_EVENTS = { "NAME_PLATE_UNIT_ADDED", "NAME_PLATE_UNIT_REMOVED" }

local grid = CreateFrame("Frame", "RaidFramesMain", UIParent)
grid:SetMovable(true)
grid:SetClampedToScreen(true)
grid:SetFrameStrata("LOW")
grid:Hide()

-- Ctrl+Shift, or a preview, shows a handle over the grid; dragging it moves the grid.
local handle = CreateFrame("Frame", nil, grid)
handle:SetAllPoints(grid)
handle:SetFrameStrata("DIALOG")
handle:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8" })
handle:SetBackdropColor(0.2, 0.6, 1, 0.45)
handle:EnableMouse(true)
handle:Hide()

local buttons, count = {}, {} -- buttons[g][m]; members per group in this pass
local units, byUnit, byGUID = {}, {}, {} -- the shown members' tokens; token -> button; GUID -> button
local aims, hits = {}, {} -- an enemy token -> the GUID it attacks; a GUID -> how many enemies attack it
local preview, held, owned, pending, targeted -- preview: "party" or "raid"; targeted: your target's button
-- What the last pass registered and laid out. A roster pass (many a second in
-- a battleground) does both again only when they change; a page row forgets them.
local listened, fitted

-- Every button made so far, as fn(button, group, member).
local function Each(fn)
    for g, list in pairs(buttons) do
        for m, b in pairs(list) do fn(b, g, m) end
    end
end

local function Spot(b, g, m)
    b:ClearAllPoints()
    b:SetPoint("TOPLEFT", grid, "TOPLEFT", (g - 1) * (db.width + db.gapX), -(m - 1) * (db.height + db.gapY))
end

local function Get(g, m)
    buttons[g] = buttons[g] or {}
    if not buttons[g][m] then
        buttons[g][m] = R.NewButton(grid, "RaidFramesG" .. g .. "M" .. m)
        Spot(buttons[g][m], g, m)
    end
    return buttons[g][m]
end

local function Clear(b)
    if not b.unit and not b:IsShown() then return end
    b.unit, b.name, b.guid = nil, nil, nil
    b:SetAttribute("unit", nil)
    R.Target(b, false)
    b:Hide()
end

-- The outline moves to the button of your target, if it is a member.
local function Target()
    local b = byGUID[UnitGUID("target")]
    if targeted and targeted ~= b then R.Target(targeted, false) end
    targeted = b
    if b then R.Target(b, true) end
end

-- For Heals.lua and ReadyCheck.lua: a shown member's button by GUID, and each one.
function R.Member(guid) return byGUID[guid] end
function R.EachMember(fn)
    for _, b in pairs(byUnit) do fn(b) end
end

local function Attacked(b) return b.guid ~= nil and hits[b.guid] ~= nil end

-- What enemy `token` attacks now: its target, while you can attack it. `gone`:
-- its nameplate is leaving (the token still names it during the event).
local function Aim(token, gone)
    local old, new = aims[token], nil
    if not gone and UnitCanAttack("player", token) then new = UnitGUID(TARGET_OF[token]) end
    if old == new then return end
    aims[token] = new
    if old then
        local n = hits[old] - 1
        hits[old] = n > 0 and n or nil
        if byGUID[old] then R.Aggro(byGUID[old], hits[old]) end
    end
    if new then
        hits[new] = (hits[new] or 0) + 1
        if byGUID[new] then R.Aggro(byGUID[new], true) end
    end
end

local function Calm()
    table.wipe(aims)
    table.wipe(hits)
    for _, b in pairs(byUnit) do R.Aggro(b, false) end
end

-- A member's button changes only when its member, name, rank or online state did.
local function Assign(g, unit, name, class, rank, online)
    local m = count[g] + 1
    if m > 5 then return end
    count[g] = m
    local b = Get(g, m)
    local guid = UnitGUID(unit)
    units[#units + 1], byUnit[unit] = unit, b
    if guid then byGUID[guid] = b end
    if b.unit == unit and b.name == name and b.rank == rank and b.online == online and b.guid == guid
        and b:IsShown() then return end
    b.unit, b.name, b.class, b.rank, b.online, b.guid = unit, name, class, rank, online, guid
    b:SetAttribute("unit", unit)
    b:Show()
    R.Refresh(b, Attacked(b))
end

-- Unit events for exactly the shown members; the group's own events, and the
-- enemies' targets while the aggro strip is on, only in a group. `key` names
-- the set of tokens: the raid's are raid1 to raidN, the party's player and
-- party1 to partyN.
local function Listen(key)
    if key == listened then return end
    listened = key
    local on = #units > 0
    for _, e in ipairs(UNIT_EVENTS) do
        if on then grid:RegisterUnitEvent(e, unpack(units)) else grid:UnregisterEvent(e) end
    end
    for _, e in ipairs(GROUP_EVENTS) do
        if on then grid:RegisterEvent(e) else grid:UnregisterEvent(e) end
    end
    R.HealsListen(on)
    R.ReadyListen(on)
    local aggro = on and db.aggro
    for _, e in ipairs(AGGRO_EVENTS) do
        if aggro then grid:RegisterEvent(e) else grid:UnregisterEvent(e) end
    end
    if not aggro then
        grid:UnregisterEvent("UNIT_TARGET")
        return Calm()
    end
    grid:RegisterUnitEvent("UNIT_TARGET", unpack(ENEMIES))
    for i = 1, #ENEMIES do Aim(ENEMIES[i]) end
end

-- The holder's size and scale, its top left kept on screen through a scale change.
local function Fit(columns, rows)
    if fitted == columns * 10 + rows then return end
    fitted = columns * 10 + rows
    local old, left, top = grid:GetScale(), grid:GetLeft(), grid:GetTop()
    grid:SetScale(db.scale)
    grid:ClearAllPoints()
    if left and grid:IsUserPlaced() then
        grid:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left * old / db.scale, top * old / db.scale)
    else -- until the player moves it; then the client saves it (### frame:SetDontSavePosition)
        grid:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 20, -180)
    end
    grid:SetWidth(math.max(1, columns * (db.width + db.gapX) - db.gapX))
    grid:SetHeight(math.max(1, rows * (db.height + db.gapY) - db.gapY))
end

-- Everyone in the group, raid groups as columns, the party as one.
local function Roster()
    pending = nil
    if preview then return end
    if not db.enabled then return grid:Hide() end -- a Layout page preview ended with the grid off
    for g = 1, 8 do count[g] = 0 end
    table.wipe(units)
    table.wipe(byUnit)
    table.wipe(byGUID)
    local raid = GetNumRaidMembers()
    if raid > 0 then
        for i = 1, raid do
            local name, rank, group, _, _, class, _, online = GetRaidRosterInfo(i)
            Assign(group, RAID[i], name, class, rank, online and true or false)
        end
    elseif GetNumPartyMembers() > 0 then
        Assign(1, "player", UnitName("player"), nil, UnitIsPartyLeader("player") and 2 or 0, true)
        for i = 1, GetNumPartyMembers() do
            local unit = PARTY[i]
            Assign(1, unit, UnitName(unit), nil, UnitIsPartyLeader(unit) and 2 or 0, UnitIsConnected(unit) and true or false)
        end
    end
    local columns, rows = 1, 0 -- as many columns as the last group in use
    for g, list in pairs(buttons) do
        for m, b in pairs(list) do if m > count[g] then Clear(b) end end
    end
    for g = 1, 8 do
        if count[g] > 0 then columns, rows = g, math.max(rows, count[g]) end
    end
    Target()
    Listen(raid > 0 and #units or -#units)
    Fit(columns, rows)
    grid:SetShown(rows > 0)
end

-- The leader and a loading screen have no roster event of their own: one pass, next frame.
local function Soon()
    if not pending then pending = true; C_Timer.After(0, Roster) end
end

grid:SetScript("OnEvent", function(_, e, unit, a2)
    local b = byUnit[unit]
    if b then
        if e == "UNIT_HEALTH" or e == "UNIT_MAXHEALTH" or e == "INCOMING_RESURRECT_CHANGED" then R.Health(b)
        elseif e == "UNIT_AURA_DELTA" then R.AuraDelta(b, a2)
        elseif e == "UNIT_IN_RANGE_UPDATE" then R.Range(b, a2)
        elseif e == "UNIT_NAME_UPDATE" then R.Identity(b)
        elseif e == "UNIT_CONNECTION" then R.Health(b); R.Range(b, UnitInRange(unit))
        elseif e == "UNIT_DISPLAYPOWER" then R.Power(b)
        else R.Power(b, a2) end
    elseif e == "UNIT_TARGET" or e == "NAME_PLATE_UNIT_ADDED" then
        Aim(unit)
    elseif e == "NAME_PLATE_UNIT_REMOVED" then
        Aim(unit, true)
    elseif e == "PLAYER_TARGET_CHANGED" then
        Target()
        if db.aggro then Aim("target") end
    elseif e == "RAID_TARGET_UPDATE" then
        for token, member in pairs(byUnit) do R.Mark(member, GetRaidTargetIndex(token)) end
    elseif e == "GROUP_ROSTER_UPDATE" then
        Roster() -- once in each frame the members changed (### GROUP_ROSTER_UPDATE event)
        -- UNVERIFIED: that it also fires for a subgroup move and a promotion, as
        -- RAID_ROSTER_UPDATE did (the doc says "members changed"): test in game
    else
        Soon()
    end
end)

-- The stock party frames and the client's grid (Turtle_GroupUI, FrameXML) ------

for i = 1, MAX_PARTY_MEMBERS do
    _G["PartyMemberFrame" .. i]:HookScript("OnShow", function(frame) if owned then frame:Hide() end end)
end

-- Hidden, the stock party frames would still run every unit event of the group:
-- each frame, its two bars, its pet frame and the pet's bar. Off, their own
-- OnLoad runs again (PartyFrameTemplates.xml 166-172, 411-421).
local PARTS = { "", "HealthBar", "ManaBar", "PetFrame", "PetFrameHealthBar" }
local function PartyFrames(on)
    local old = this
    for i = 1, MAX_PARTY_MEMBERS do
        local p = "PartyMemberFrame" .. i
        if on then
            for _, part in ipairs(PARTS) do _G[p .. part]:UnregisterAllEvents() end
        else
            this = _G[p .. "PetFrame"]
            UnitFrame_Initialize("partypet" .. i, _G[p .. "PetFrameName"], _G[p .. "PetFramePortrait"],
                _G[p .. "PetFrameHealthBar"], _G[p .. "PetFrameHealthBarText"])
            this = _G[p]
            UnitFrame_Initialize("party" .. i, _G[p .. "Name"], _G[p .. "Portrait"], _G[p .. "HealthBar"],
                _G[p .. "HealthBarText"], _G[p .. "ManaBar"], _G[p .. "ManaBarText"])
            PartyMemberFrame_OnLoad()
        end
    end
    this = old
end

-- Its saved choice (GROUP_ENABLED) is left alone. Its one-time setup at the
-- first PLAYER_ENTERING_WORLD still runs (Turtle_GroupUI.lua 299-330); then
-- these do nothing while ours is on. Its options call them by name (OptionsFrame.lua 111).
local nativeToggle = GroupFrame_Toggle
for _, name in ipairs({ "GroupFrame_Toggle", "GroupFrame_Update", "GroupFrame_UpdateLayout" }) do
    local native = _G[name]
    _G[name] = function(a) if not owned then return native(a) end end
end

-- Its member and pet frames' events and range OnUpdate stop (Turtle_GroupUI.lua
-- 182, 521-535, 669-678), and come back when ours goes.
local function Members(on)
    for i = 1, 80 do
        local pet = i > 40
        local frame = _G[pet and "GroupPetsClusterFramePet" .. (i - 40)
            or "GroupClusterFrame" .. math.ceil(i / 5) .. "MemberFrame" .. ((i - 1) % 5 + 1)]
        if frame and on then
            frame:UnregisterAllEvents()
            frame:SetScript("OnUpdate", nil)
            frame.unit = nil
            frame:Hide()
        elseif pet and frame then
            frame:RegisterEvent("UNIT_HEALTH") -- vanillaforge-ignore: unfiltered-unit-events (the stock pet frame's own, given back)
        elseif frame then
            local old = this
            this = frame
            GroupMemberFrame_OnLoad()
            this = old
        end
    end
end

local function Own(on)
    if owned == on then return end
    owned = on
    Members(on)
    PartyFrames(on)
    if not on then return nativeToggle() end -- its grid back as its option says, and the party frames
    GroupFrame:UnregisterAllEvents()
    GroupFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
    GroupFrame:Hide()
    for g = 1, 8 do _G["GroupClusterFrame" .. g]:Hide() end
    GroupPetsClusterFrame:Hide()
    HidePartyFrame()
end

-- The previews and the handle ---------------------------------------------------

local function ShowHandle() handle:SetShown(preview ~= nil or held) end

-- The preview's samples: one group of five, or eight.
local function Samples()
    local groups = preview == "raid" and 8 or 1
    for g = 1, 8 do
        for m = 1, 5 do
            local b = g <= groups and Get(g, m) or buttons[g] and buttons[g][m]
            if b then
                Clear(b)
                if g <= groups then b:Show(); R.Sample(b, g, m) end
            end
        end
    end
    fitted = nil
    Fit(groups, 5)
    grid:Show()
end

-- "party" or "raid": sample members to size and place the grid by, with the
-- handle to drag it; the same kind again, or the Settings window closing, ends it.
function R.Preview(kind)
    if preview == kind then kind = nil end
    preview = kind
    table.wipe(units)
    table.wipe(byUnit)
    table.wipe(byGUID)
    ShowHandle()
    if not preview then
        grid:StopMovingOrSizing()
        Each(Clear)
        fitted = nil
        return Roster()
    end
    Listen(0)
    Samples()
end
function R.Previewing() return preview end
if SettingsPanel then SettingsPanel:HookScript("OnHide", function() if preview then R.Preview(preview) end end) end

handle:SetScript("OnMouseDown", function() grid:StartMoving() end)
handle:SetScript("OnMouseUp", function() grid:StopMovingOrSizing() end)
handle:SetScript("OnEvent", function()
    -- The left and right reads: the merged IsShiftKeyDown lags this event.
    held = (IsLeftShiftKeyDown() or IsRightShiftKeyDown())
        and (IsLeftControlKeyDown() or IsRightControlKeyDown()) and true or false
    if not held and not preview then grid:StopMovingOrSizing() end -- the keys let go while dragging
    ShowHandle()
end)
grid:SetScript("OnShow", function() handle:RegisterEvent("MODIFIER_STATE_CHANGED") end)
grid:SetScript("OnHide", function() handle:UnregisterEvent("MODIFIER_STATE_CHANGED"); held = nil; handle:Hide() end)

-- The page ---------------------------------------------------------------------

function R.apply.enabled()
    Own(db.enabled)
    if db.enabled then
        grid:RegisterEvent("PLAYER_ENTERING_WORLD")
        grid:RegisterEvent("GROUP_ROSTER_UPDATE")
        return Roster()
    end
    preview, listened, fitted = nil, nil, nil
    grid:UnregisterAllEvents()
    Each(Clear)
    table.wipe(units)
    table.wipe(byUnit)
    table.wipe(byGUID)
    table.wipe(aims)
    table.wipe(hits)
    grid:Hide()
end

-- Every other row: each button laid out and drawn again, every member read anew.
local function Redraw()
    listened, fitted = nil, nil
    Each(function(b, g, m) R.Size(b); Spot(b, g, m) end)
    if preview then return Samples() end
    Each(Clear)
    Roster()
end
for key in pairs(R.DEFAULTS) do R.apply[key] = R.apply[key] or Redraw end

R.apply.enabled()
