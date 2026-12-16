-- The grid: the place you are in, the roster, the events, who enemies attack,
-- the previews, moving it, and the game's own party frames and group grid kept
-- out of the way while it is on.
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
-- UNIT_TARGET says when one changes (### UNIT_TARGET event). A plate's slot runs
-- to 150 (### frame:RegisterUnitEvent), as Nameplates reads them.
local ENEMIES, TARGET_OF = { "target" }, { target = "targettarget" }
for i = 1, 150 do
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
-- The shown members' tokens in order; token -> button; GUID -> button. A pass changes
-- only the entries whose member moved, and a new place draws each member again where
-- it is. 1.5.2 emptied the lookups and every button at each new place: its roster pass
-- made 0.74 KB/s of garbage, 85% of all our addons' (/lag, 2026-12-08).
local units, byUnit, byGUID = {}, {}, {}
local aims, hits = {}, {} -- an enemy token -> the GUID it attacks; a GUID -> how many enemies attack it
local plated = {} -- the enemies with a nameplate up, by GUID: your target counts by its plate then
local preview, held, owned, pending, targeted -- preview: the place previewed; targeted: your target's button
local zone -- the place the zone decides ("bg", "av" or "arena"), or nil: then the group decides
-- What the last pass registered and laid out. A roster pass (many a second in
-- a battleground) does both again only when they change; a page row and a new
-- place forget them, and draw every member again (redraw).
local listened, heard, fitted, fittedAt, redraw

-- Every button made so far, as fn(button, group, member).
local function Each(fn)
    for g, list in pairs(buttons) do
        for m, b in pairs(list) do fn(b, g, m) end
    end
end

-- Groups side by side, the place's Groups per row in a row; the next groups in a row below.
local function Spot(b, g, m)
    local s = R.here
    local column, row = (g - 1) % s.columns, math.floor((g - 1) / s.columns)
    b:ClearAllPoints()
    b:SetPoint("TOPLEFT", grid, "TOPLEFT", column * (s.width + s.gap), -(row * 5 + m - 1) * (s.height + s.gap))
end
-- A button laid out again by the place's sizes, as Each calls it.
local function Reshape(b, g, m) R.Size(b); Spot(b, g, m) end

local function Get(g, m)
    buttons[g] = buttons[g] or {}
    if not buttons[g][m] then
        buttons[g][m] = R.NewButton(grid, "RaidFramesG" .. g .. "M" .. m)
        Spot(buttons[g][m], g, m)
    end
    return buttons[g][m]
end

-- The button gives up its token and GUID, unless another button took them first.
local function Unbind(b)
    if b.unit and byUnit[b.unit] == b then byUnit[b.unit] = nil end
    if b.guid and byGUID[b.guid] == b then byGUID[b.guid] = nil end
end

local function Clear(b)
    if not b.unit and not b:IsShown() then return end
    Unbind(b)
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

-- How many enemies in view attack the member, or nil.
local function Attacked(b) return b.guid ~= nil and hits[b.guid] or nil end

-- What enemy `token` attacks now: its target, while you can attack it. `gone`:
-- its nameplate is leaving (the token still names it during the event). Your target
-- with a nameplate up is one enemy, not two: its plate counts.
local function Aim(token, gone)
    local old, new = aims[token], nil
    if not gone and UnitCanAttack("player", token) and not (token == "target" and plated[UnitGUID(token)]) then
        new = UnitGUID(TARGET_OF[token])
    end
    if old == new then return end
    aims[token] = new
    if old then
        local n = hits[old] - 1
        hits[old] = n > 0 and n or nil
        if byGUID[old] then R.Aggro(byGUID[old], hits[old]) end
    end
    if new then
        hits[new] = (hits[new] or 0) + 1
        if byGUID[new] then R.Aggro(byGUID[new], hits[new]) end
    end
end

-- A nameplate comes or goes: its enemy, and your target if it is the same one.
local function Plate(token, up)
    local guid = UnitGUID(token)
    if guid then plated[guid] = up end
    Aim(token, not up)
    if guid and guid == UnitGUID("target") then Aim("target") end
end

local function Calm()
    table.wipe(aims)
    table.wipe(hits)
    table.wipe(plated)
    for _, b in pairs(byUnit) do R.Aggro(b, nil) end
end

-- A member's button changes only when its member, name, rank or online state did,
-- or the pass draws every member again. Each token is given out once a pass, so a
-- button that keeps its token and GUID is still the one the lookups name.
local function Assign(g, unit, name, class, rank, online)
    local m = count[g] + 1
    if m > 5 then return end
    count[g] = m
    local b = Get(g, m)
    local guid = UnitGUID(unit)
    units[#units + 1] = unit
    if b.unit ~= unit or b.guid ~= guid then
        Unbind(b)
        byUnit[unit] = b
        if guid then byGUID[guid] = b end
    elseif not redraw and b.name == name and b.rank == rank and b.online == online and b:IsShown() then
        return
    end
    b.unit, b.name, b.class, b.rank, b.online, b.guid = unit, name, class, rank, online, guid
    b:SetAttribute("unit", unit)
    b:Show()
    R.Refresh(b, Attacked(b))
end

-- Unit events for exactly the shown members. `key` names the set of tokens: the
-- raid's are raid1 to raidN, the party's player and party1 to partyN. Only in a
-- group, and asked again only when that changes: the group's own events, heals
-- and the ready check, the enemies' targets while the place shows attackers, and
-- combat while it shows missing buffs (### PLAYER_IN_COMBAT_CHANGED event).
local function Listen(key)
    local on = #units > 0
    if key ~= listened then
        listened = key
        for _, e in ipairs(UNIT_EVENTS) do
            if on then grid:RegisterUnitEvent(e, unpack(units)) else grid:UnregisterEvent(e) end
        end
    end
    if on == heard then return end
    heard = on
    for _, e in ipairs(GROUP_EVENTS) do
        if on then grid:RegisterEvent(e) else grid:UnregisterEvent(e) end
    end
    R.HealsListen(on)
    R.ReadyListen(on)
    if on and R.here.missing then grid:RegisterEvent("PLAYER_IN_COMBAT_CHANGED")
    else grid:UnregisterEvent("PLAYER_IN_COMBAT_CHANGED") end
    local aggro = on and R.here.aggro ~= "OFF"
    for _, e in ipairs(AGGRO_EVENTS) do
        if aggro then grid:RegisterEvent(e) else grid:UnregisterEvent(e) end
    end
    if not aggro then
        grid:UnregisterEvent("UNIT_TARGET")
        return Calm()
    end
    grid:RegisterUnitEvent("UNIT_TARGET", unpack(ENEMIES))
    table.wipe(plated)
    for i = 2, #ENEMIES do Plate(ENEMIES[i], true) end
    Aim("target")
end

-- 1.4 left the grid's spot to the client (layout-cache.txt), which puts it back
-- after the first PLAYER_ENTERING_WORLD of a login (KNOWN_PATTERNS KP-66). That spot
-- becomes the spot of every place that has none; from then on the client keeps none.
local function Seed()
    if not grid:IsUserPlaced() then return end
    local left, top = grid:GetLeft(), grid:GetTop()
    if not left then return end
    local scale = grid:GetScale()
    for _, place in ipairs(R.PLACES) do
        local t = db.places[place.key]
        t.at = t.at or { left * scale, top * scale }
    end
    grid:SetUserPlaced(false)
    grid:SetDontSavePosition(true) -- ### frame:SetDontSavePosition
    fitted = nil
end

-- The holder's size and scale, at the place's own spot (its top left, from UIParent's
-- bottom left), or the first spot until the grid is dragged there. While the client
-- still holds 1.4's spot, the spot is the client's until Seed takes it.
local function Fit(columns, rows)
    if fitted == columns * 100 + rows and fittedAt == R.here.at then return end
    fitted, fittedAt = columns * 100 + rows, R.here.at
    local s, at = R.here, R.here.at
    grid:SetScale(s.scale)
    if not grid:IsUserPlaced() then
        grid:ClearAllPoints()
        if at then
            grid:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", at[1] / s.scale, at[2] / s.scale)
        else
            grid:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 20, -180)
        end
    end
    grid:SetWidth(math.max(1, columns * (s.width + s.gap) - s.gap))
    grid:SetHeight(math.max(1, rows * (s.height + s.gap) - s.gap))
end

-- The place the zone decides: an arena by the game's flag or its name (OctoWoW's
-- arenas are no instance: AutoPVP's finding, 2026-11-24); a battleground by the
-- instance's type, Warsong Gulch, Arathi Basin and OctoWoW's Thorn Gorge by name
-- (### GetInstanceInfo), any other Alterac Valley, as AutoPVP reads them.
local ARENAS = { ["lordaeron arena"] = true, ["sunstrider court"] = true, ["blood ring"] = true }
local SMALL = { ["Warsong Gulch"] = true, ["Arathi Basin"] = true, ["Thorn Gorge"] = true }
local function Zone()
    local name, kind = GetInstanceInfo()
    local inside, text = IsInInstance(), GetRealZoneText() or ""
    if inside and IsActiveBattlefieldArena() or ARENAS[string.lower(text)] then
        zone = "arena"
    elseif inside and kind == "pvp" then
        zone = (SMALL[name] or SMALL[text]) and "bg" or "av"
    else
        zone = nil
    end
end

-- Everyone in the group, raid groups as columns, the party as one.
local function Roster()
    pending = nil
    if preview then return end
    if not db.enabled then return grid:Hide() end -- a Layout page preview ended with the grid off
    local raid = GetNumRaidMembers()
    -- The place: the zone's, else a raid or a party. A new one lays every button out again.
    local key = zone or raid > 0 and "raid" or "party"
    if key ~= R.place then
        R.Use(key)
        listened, heard, fitted, redraw = nil, nil, nil, true
        Each(Reshape)
    end
    for g = 1, 8 do count[g] = 0 end
    table.wipe(units) -- a list: its slots stay
    -- The place's Use the grid here off: no member, so no button, event or grid.
    if not R.here.grid then
    elseif raid > 0 then
        for i = 1, raid do
            local name, rank, group, _, _, class, _, online = GetRaidRosterInfo(i)
            Assign(group, RAID[i], name, class, rank, online and true or false)
        end
    elseif IsInGroup() then -- a party: the raid is above
        Assign(1, "player", UnitName("player"), nil, UnitIsPartyLeader("player") and 2 or 0, true)
        for i = 1, GetNumPartyMembers() do
            local unit = PARTY[i]
            Assign(1, unit, UnitName(unit), nil, UnitIsPartyLeader(unit) and 2 or 0, UnitIsConnected(unit) and true or false)
        end
    end
    redraw = nil
    for g, list in pairs(buttons) do
        for m, b in pairs(list) do if m > count[g] then Clear(b) end end
    end
    -- As many columns as the last group in use, up to Groups per row; as many rows
    -- as the lowest member.
    local per, last, rows = R.here.columns, 1, 0
    for g = 1, 8 do
        if count[g] > 0 then last, rows = g, math.max(rows, math.floor((g - 1) / per) * 5 + count[g]) end
    end
    Target()
    Listen(raid > 0 and #units or -#units)
    Seed()
    Fit(math.min(last, per), rows)
    grid:SetShown(rows > 0)
    R.Missing()
end

-- The leader and a loading screen have no roster event of their own: one pass, next frame.
local roster = C_FunctionContainers.CreateCallback(Roster) -- made once, as R.MissingSoon's
local function Soon()
    if not pending then pending = true; C_Timer.After(0, roster) end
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
    elseif e == "UNIT_TARGET" then
        Aim(unit)
    elseif e == "NAME_PLATE_UNIT_ADDED" then
        Plate(unit, true)
    elseif e == "NAME_PLATE_UNIT_REMOVED" then
        Plate(unit, nil)
    elseif e == "PLAYER_TARGET_CHANGED" then
        Target()
        if R.here.aggro ~= "OFF" then Aim("target") end
    elseif e == "PLAYER_IN_COMBAT_CHANGED" then
        R.Missing() -- UnitAffectingCombat already says the new state
    elseif e == "PLAYER_ENTERING_WORLD" or e == "ZONE_CHANGED_NEW_AREA" then
        Zone()
        Soon()
    elseif e == "RAID_TARGET_UPDATE" then
        for token, member in pairs(byUnit) do R.Mark(member, GetRaidTargetIndex(token)) end
    elseif e == "GROUP_ROSTER_UPDATE" then
        -- Once in each frame with a roster event of the client's, a subgroup move and a
        -- promotion too (CLASSICAPI_MASTER_REFERENCE, "What catches people out").
        Roster()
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
    local old = this -- vanillaforge-ignore: this-global (the stock OnLoads read it)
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
            local old = this -- vanillaforge-ignore: this-global (the stock OnLoads read it)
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

-- The preview's samples: as many groups of five as the place has.
local GROUPS = {}
for _, place in ipairs(R.PLACES) do GROUPS[place.key] = place.groups end
local function Samples()
    local groups = GROUPS[preview]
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
    local per = R.here.columns
    Fit(math.min(groups, per), math.ceil(groups / per) * 5)
    grid:Show()
end

-- A place's key: its sample members, in its settings, to size the grid by, with the
-- handle to drag it to its spot there; the same place again, or the Settings window
-- closing, ends it, and the place you are in comes back.
function R.Preview(key)
    if preview == key then key = nil end
    preview = key
    Each(Clear)
    table.wipe(units)
    ShowHandle()
    if not preview then
        grid:StopMovingOrSizing()
        fitted, R.place = nil, nil -- the next pass picks the place again
        return Roster()
    end
    R.Use(preview)
    Each(Reshape)
    Listen(0)
    Samples()
end
function R.Previewing() return preview end
if SettingsPanel then SettingsPanel:HookScript("OnHide", function() if preview then R.Preview(preview) end end) end

-- A drag ends: the spot is the place's (the one in use, or the one previewed).
local function Drop()
    grid:StopMovingOrSizing()
    grid:SetUserPlaced(false)
    grid:SetDontSavePosition(true)
    local left, top = grid:GetLeft(), grid:GetTop()
    if not left then return end
    local scale = grid:GetScale()
    R.here.at = { left * scale, top * scale }
    fittedAt = R.here.at
end
-- Seed first: a drag before any roster pass must not lose 1.4's spot for the other places.
handle:SetScript("OnMouseDown", function() Seed(); grid:StartMoving(); handle.moving = true end)
handle:SetScript("OnMouseUp", function() if handle.moving then handle.moving = nil; Drop() end end)
handle:SetScript("OnEvent", function()
    -- The left and right reads: the merged IsShiftKeyDown lags this event.
    held = (IsLeftShiftKeyDown() or IsRightShiftKeyDown())
        and (IsLeftControlKeyDown() or IsRightControlKeyDown()) and true or false
    if not held and not preview and handle.moving then handle.moving = nil; Drop() end -- the keys let go while dragging
    ShowHandle()
end)
grid:SetScript("OnShow", function() handle:RegisterEvent("MODIFIER_STATE_CHANGED") end)
grid:SetScript("OnHide", function() handle:UnregisterEvent("MODIFIER_STATE_CHANGED"); held = nil; handle:Hide() end)

-- The page ---------------------------------------------------------------------

function R.apply.enabled()
    Own(db.enabled)
    if db.enabled then
        grid:RegisterEvent("PLAYER_ENTERING_WORLD")
        grid:RegisterEvent("ZONE_CHANGED_NEW_AREA")
        grid:RegisterEvent("GROUP_ROSTER_UPDATE")
        Zone()
        return Roster()
    end
    preview, fitted = nil, nil
    Each(Clear)
    table.wipe(units)
    Listen(0) -- heals and the ready check stop listening too
    listened, heard = nil, nil
    grid:UnregisterAllEvents()
    grid:Hide()
end

-- A row of place `key`'s pages changed. If that place is in use, each button is
-- laid out and drawn again and every member read anew; Copy from holds this until
-- its last row (R.hold), then asks once.
function R.Changed(key)
    if key ~= R.place or R.hold then return end
    listened, heard, fitted = nil, nil, nil
    Each(Reshape)
    if preview then return Samples() end
    redraw = true
    Roster()
end

R.apply.enabled()
