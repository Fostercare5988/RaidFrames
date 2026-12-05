-- Icons inside each member: the buffs you cast (top left; your heals over time
-- and shields first), debuffs (bottom right; the ones you can remove first),
-- a corner for a heal over time someone else cast, and the dispel border's
-- colour. Read with ClassicAPI's C_UnitAuras (the UnitAuras section); kept
-- current by UNIT_AURA_DELTA.
local _, R = ...

local db = RaidFramesDB
local GAP, DARK = 2, { r = 0.15, g = 0.15, b = 0.15 } -- the gap between icons; a buff's border
local INSET = R.EDGE + 1 -- from the bar's edge: the icons keep clear of the dispel border

-- A heal over time or an absorb shield, by the spell's own effects: aura code 8
-- (periodic heal) or 69 (absorb) (### C_Spell.GetSpellEffectInfo). Asked once
-- per spell. UNVERIFIED: the two codes are the 1.12 client's aura list; the
-- docs give no names for the codes (NamPower's EVENTS.md uses the same list).
local heals = {}
local function Heal(id)
    if heals[id] == nil then
        local fx = C_Spell.GetSpellEffectInfo(id)
        heals[id] = false
        for i = 1, fx and 3 or 0 do
            if fx[i].auraName == 8 or fx[i].auraName == 69 then heals[id] = true end
        end
    end
    return heals[id]
end

-- The debuffs you can remove, as Grid2 and VuhDo put them first: the spells of
-- those that pass the RAID filter ("only debuffs that you can dispel", ###
-- Filter parsing). Returns the first one's dispel type, for the border.
local slots, yours = {}, {}
local function LearnYours(unit)
    table.wipe(yours)
    local kind
    local _, count = C_UnitAuras.GetAuraSlots(unit, "HARMFUL|RAID", nil, nil, slots)
    for i = 1, count do
        local _, _, _, dispel, _, _, _, _, _, id = C_UnitAuras.UnitAuraBySlot(unit, slots[i])
        if id then yours[id] = true; kind = kind or dispel end
    end
    return kind
end

-- `instance`: the aura's auraInstanceID (### C_UnitAuras.UnitAura, position 16),
-- which tells two copies of one spell apart; nil for a member out of range.
local function Keep(list, n, icon, stacks, dispel, duration, expires, id, instance)
    local a = list[n] or {}
    list[n] = a
    a.icon, a.stacks, a.dispel, a.duration, a.expires, a.id, a.instance =
        icon, stacks, dispel, duration, expires, id, instance
end

-- Your buffs on the member into b.buffs (records reused), heals over time and
-- shields first, then the game's order; and the first heal over time someone
-- else cast, for the corner. One GetAuraSlots call (### C_UnitAuras.GetAuraSlots).
local function ReadBuffs(b)
    local list, n, hot, unit = b.buffs, 0, nil, b.unit
    local _, count = C_UnitAuras.GetAuraSlots(unit, "HELPFUL", nil, nil, slots)
    for pass = 1, db.buffs and 2 or 1 do
        for i = 1, count do
            local _, icon, stacks, dispel, duration, expires, source, _, _, id, _, _, _, _, _, instance =
                C_UnitAuras.UnitAuraBySlot(unit, slots[i])
            if not icon then
            elseif source == "player" then
                if db.buffs and Heal(id) == (pass == 1) then
                    n = n + 1
                    Keep(list, n, icon, stacks, dispel, duration, expires, id, instance)
                end
            elseif pass == 1 and not hot and db.hots and Heal(id) then
                hot = icon
            end
        end
    end
    list.n = n
    b.hotIcon = hot
end

-- The member's debuffs into b.debuffs: yours to remove first (LearnYours just
-- ran for this member), then the game's order.
local function ReadDebuffs(b)
    local list, n, unit = b.debuffs, 0, b.unit
    local _, count = C_UnitAuras.GetAuraSlots(unit, "HARMFUL", nil, nil, slots)
    for pass = 1, 2 do
        for i = 1, count do
            local _, icon, stacks, dispel, duration, expires, _, _, _, id, _, _, _, _, _, instance =
                C_UnitAuras.UnitAuraBySlot(unit, slots[i])
            if icon and (yours[id] == true) == (pass == 1) then
                n = n + 1
                Keep(list, n, icon, stacks, dispel, duration, expires, id, instance)
            end
        end
    end
    list.n = n
end

local function NewIcon(b)
    local icon = CreateFrame("Frame", nil, b.health)
    icon:SetFrameLevel(b.health:GetFrameLevel() + 2)
    icon.border = icon:CreateTexture(nil, "BACKGROUND")
    icon.border:SetPoint("TOPLEFT", icon, "TOPLEFT", -1, 1)
    icon.border:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", 1, -1)
    icon.border:SetTexture("Interface\\Buttons\\WHITE8X8")
    icon.tex = icon:CreateTexture(nil, "ARTWORK")
    icon.tex:SetAllPoints(icon)
    icon.tex:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    -- The client counts down (### CreateFrame("Cooldown"...): no template needed;
    -- 1.12's is a Model's, Cooldown.xml).
    icon.cd = CreateFrame("Cooldown", nil, icon)
    icon.cd:SetAllPoints(icon)
    icon.cd:SetReverse(true)
    icon.cd:SetDrawBling(false)
    icon.count = icon:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
    icon.count:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", 1, 0)
    b.icons[#b.icons + 1] = icon
    return icon
end

-- The pool of icons (made as auras need them), the two lists and the corner.
function R.NewIcons(b)
    b.icons, b.buffs, b.debuffs = {}, { n = 0 }, { n = 0 }
    b.hot = b.health:CreateTexture(nil, "OVERLAY")
    b.hot:SetWidth(7); b.hot:SetHeight(7)
    b.hot:SetPoint("BOTTOMLEFT", b.health, "BOTTOMLEFT", INSET, INSET)
    b.hot:SetTexCoord(0.1, 0.9, 0.1, 0.9)
    b.hot:Hide()
    b.more = b.health:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
end

-- Icon `i` showing record `a` at `size`, at `x`, `y` from the bar's `point`.
local function Show(b, i, a, size, point, x, y, debuff)
    local icon = b.icons[i] or NewIcon(b)
    if icon.size ~= size or icon.x ~= x or icon.point ~= point then
        icon.size, icon.x, icon.point = size, x, point
        icon:SetWidth(size); icon:SetHeight(size)
        icon:ClearAllPoints()
        icon:SetPoint(point, b.health, point, x, y)
        icon.cd:GetCountdownFontString():SetFont(STANDARD_TEXT_FONT, math.max(6, math.min(9, size - 3)), "OUTLINE")
    end
    if icon.path ~= a.icon then icon.path = a.icon; icon.tex:SetTexture(a.icon) end
    local c = debuff and DebuffTypeColor[a.dispel or "none"] or DARK
    if icon.c ~= c then icon.c = c; icon.border:SetVertexColor(c.r, c.g, c.b) end
    local stacks = a.stacks and a.stacks > 1 and a.stacks or nil
    if icon.stacks ~= stacks then icon.stacks = stacks; icon.count:SetText(stacks or "") end
    -- Small icons keep the stack count and the sweep; the numbers would not fit.
    local hide = size < 8 or stacks ~= nil and size < 14
    if icon.hideNumbers ~= hide then icon.hideNumbers = hide; icon.cd:SetHideCountdownNumbers(hide) end
    if icon.expires ~= a.expires or icon.duration ~= a.duration then
        icon.expires, icon.duration = a.expires, a.duration
        if a.duration > 0 then icon.cd:SetCooldown(a.expires - a.duration, a.duration) else icon.cd:Clear() end
    end
    icon:Show()
end

-- Your buffs along the top from the left, debuffs along the bottom from the
-- right, each row up to the page's number and the room there is; "+N" counts
-- the debuffs that do not show.
function R.Place(b)
    local buffs, debuffs = b.buffs, b.debuffs
    local hot = b.hotIcon
    if hot and b.hotPath ~= hot then b.hotPath = hot; b.hot:SetTexture(hot) end
    if b.hotOn ~= (hot ~= nil) then b.hotOn = hot ~= nil; b.hot:SetShown(b.hotOn) end
    local cap = math.max(4, b.health:GetHeight() - 4)
    local bs, ds = math.min(db.buffIcon, cap), math.min(db.debuffSize, cap)
    local room = db.width - 2 * INSET
    local sb = math.min(buffs.n, db.buffMax, math.floor((room + GAP) / (bs + GAP)))
    local sd = math.min(debuffs.n, db.debuffMax, math.floor((room - (hot and 8 or 0) + GAP) / (ds + GAP)))
    for i = 1, sb do Show(b, i, buffs[i], bs, "TOPLEFT", INSET + (i - 1) * (bs + GAP), -INSET) end
    for i = 1, sd do Show(b, sb + i, debuffs[i], ds, "BOTTOMRIGHT", -INSET - (i - 1) * (ds + GAP), INSET, true) end
    for i = sb + sd + 1, #b.icons do
        local icon = b.icons[i]
        if icon:IsShown() then icon:Hide(); icon.expires = nil; icon.cd:Clear() end
    end
    local more, at = debuffs.n - sd, -INSET - sd * (ds + GAP)
    if b.moreAt ~= at then
        b.moreAt = at
        b.more:ClearAllPoints()
        b.more:SetPoint("BOTTOMRIGHT", b.health, "BOTTOMRIGHT", at, INSET)
    end
    if b.moreN ~= more then b.moreN = more; b.more:SetText(more > 0 and "+" .. more or "") end
end

-- Read the member's auras again and lay them out.
function R.Auras(b)
    if db.buffs or db.hots then ReadBuffs(b) else b.buffs.n, b.hotIcon = 0, nil end
    local kind = (db.debuffs or db.dispel) and LearnYours(b.unit) or nil
    if db.debuffs then ReadDebuffs(b) else b.debuffs.n = 0 end
    R.Dispel(b, kind)
    R.Place(b)
end

-- A refresh or a new stack count rewrites its own record, found by its
-- auraInstanceID (it keeps its place in the order); a new or lost aura reads
-- the member again (### UNIT_AURA_DELTA event). Both lists are searched: a
-- debuff the game parks in a buff slot is in the buffs, but its AuraData says
-- harmful (### AuraData table shape, isHarmful).
local buf = {}
local function Update(list, d)
    for j = 1, list.n do
        local a = list[j]
        if a.instance == d.auraInstanceID then
            a.stacks, a.duration, a.expires = d.applications, d.duration, d.expirationTime
            return true
        end
    end
end
function R.AuraDelta(b, info)
    local ids = info.updatedAuraInstanceIDs
    if info.isFullUpdate or info.addedAuraInstanceIDs or info.removedAuraInstanceIDs or not ids then
        return R.Auras(b)
    end
    for i = 1, #ids do
        local d = C_UnitAuras.GetAuraDataByAuraInstanceID(b.unit, ids[i], buf)
        -- One the lists would show but do not hold by that ID (read while the
        -- member was out of range, with none): the member is read again.
        if d and not Update(b.buffs, d) and not Update(b.debuffs, d)
            and (d.isHarmful and db.debuffs or d.sourceUnit == "player" and db.buffs) then
            return R.Auras(b)
        end
    end
    R.Place(b)
end

-- The preview: your two heals on the first two members, a Magic debuff you can
-- remove on the second, two debuffs on the third, someone's heal on the third.
local SAMPLES = { "Interface\\Icons\\Spell_Holy_Renew", "Interface\\Icons\\Spell_Holy_PowerWordShield",
    "Interface\\Icons\\Spell_Nature_Rejuvenation" }
local function Sample(list, n, dispel)
    for i = 1, n do
        list[i] = list[i] or {}
        local a = list[i]
        a.icon, a.stacks, a.dispel, a.duration, a.expires, a.id, a.instance = SAMPLES[(i - 1) % 2 + 1], 1,
            dispel, 0, 0, 0, nil
    end
    list.n = n
end
function R.SampleAuras(b, m)
    Sample(b.buffs, db.buffs and m <= 2 and 2 or 0)
    Sample(b.debuffs, db.debuffs and (m == 2 and 1 or m == 3 and 2) or 0, "Magic")
    b.hotIcon = db.hots and m == 3 and SAMPLES[3] or nil
    R.Dispel(b, m == 2 and "Magic" or nil)
    R.Place(b)
end
