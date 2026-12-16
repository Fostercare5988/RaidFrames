-- Icons inside each member, chosen by kind as Cell does (enderneko/Cell,
-- Defaults): your heals over time and shields in one row, debuffs in another
-- (the ones you can remove first), crowd control large in the centre, a big
-- defensive, a corner for a heal over time someone else cast, your missing buffs
-- out of combat, and the dispel border's colour. Each row sits in the corner the
-- place's Layout page names. Read with ClassicAPI's C_UnitAuras (the UnitAuras
-- section); kept current by UNIT_AURA_DELTA.
local _, R = ...

local GAP, DARK = 2, { r = 0.15, g = 0.15, b = 0.15 } -- the gap between icons; a buff's border
local INSET = R.EDGE + 1 -- from the bar's edge: the icons keep clear of the dispel border
local LONG = 300 -- seconds: a buff of yours this long or longer is a long buff (blessings last 5 minutes)

-- What a spell's own effects say it is (### C_Spell.GetSpellEffectInfo; the aura codes:
-- vmangos SpellAuraDefines.h, the core NamPower's EVENTS.md links; the spells named here
-- read in OctoWoW's Spell.dbc, 2026-12-16). Asked once per spell.
--   heal: a heal over time or an absorb shield (8 SPELL_AURA_PERIODIC_HEAL, 69 SCHOOL_ABSORB)
--   defensive: an immunity (39 SCHOOL_IMMUNITY, 40 DAMAGE_IMMUNITY) or a fifth less damage
--     taken or better (87 MOD_DAMAGE_PERCENT_TAKEN: Shield Wall -75, Bulwark of the
--     Righteous -30; Shadowform's -15 and Dampen Magic's -3 are not), not a passive
--   control: it possesses, confuses, charms, frightens, stuns, pacifies, roots, silences or
--     disarms. ClassicAPI's CROWD_CONTROL filter counts these (src/spell/CrowdControl.cpp)
--     and every slow (33), which stays among the small debuffs: Chilled, Mind Flay
--   kind: the first effect's aura and value, so ranks and group forms of one buff
--     (Fortitude and Prayer of Fortitude) count as one missing buff; a paladin's
--     blessings are all one, since a member holds only one of yours
--   self: a buff you can cast only on yourself (### C_Spell.IsSelfBuff)
local CONTROL = { [2] = true, [5] = true, [6] = true, [7] = true, [12] = true, [25] = true, [26] = true,
    [27] = true, [60] = true, [67] = true }
local info = {}
local function Info(id)
    local t = info[id or 0]
    if t then return t end
    t = { kind = -(id or 0) }
    info[id or 0] = t
    local fx = id and C_Spell.GetSpellEffectInfo(id)
    if not fx then return t end
    for i = 1, 3 do
        local code, value = fx[i].auraName, fx[i].basePoints + fx[i].baseDice
        if code == 8 or code == 69 then t.heal = true end
        if code == 39 or code == 40 or code == 87 and value <= -20 then t.defensive = true end
        if CONTROL[code] then t.control = true end
    end
    if fx[1].auraName ~= 0 then t.kind = fx[1].auraName * 10000 + fx[1].miscValue end
    if string.find(GetSpellInfo(id) or "", "Blessing of ", 1, true) then t.kind = 1 end
    if t.defensive and C_Spell.IsSpellPassive(id) then t.defensive = nil end
    t.self = C_Spell.IsSelfBuff(id) and true or nil
    return t
end

-- The debuffs you can remove, put first as Grid2 and VuhDo do: the spells of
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
    return a
end

-- Your buffs on the member into b.buffs: heals over time and shields, then (the
-- page's Your long buffs) the rest you cast. In the same pass: the first heal over
-- time someone else cast, for the corner; the first big defensive; and the kinds of
-- your long buffs the member has, for Missing. One GetAuraSlots call (###
-- C_UnitAuras.GetAuraSlots).
local kinds, dirty = {}, nil -- dirty: a member's kinds changed since Missing last asked
local function ReadBuffs(b, s)
    local list, n, hot, unit = b.buffs, 0, nil, b.unit
    b.def.n = 0
    table.wipe(kinds)
    local _, count = C_UnitAuras.GetAuraSlots(unit, "HELPFUL", nil, nil, slots)
    for pass = 1, s.long and 2 or 1 do
        for i = 1, count do
            local _, icon, stacks, dispel, duration, expires, source, _, _, id, _, _, _, _, _, instance =
                C_UnitAuras.UnitAuraBySlot(unit, slots[i])
            local t = icon and Info(id)
            if not t then
            elseif pass == 2 then
                if source == "player" and not t.heal and not t.defensive then
                    n = n + 1
                    Keep(list, n, icon, stacks, dispel, duration, expires, id, instance)
                end
            else
                if source == "player" and t.heal and s.buffs then
                    n = n + 1
                    Keep(list, n, icon, stacks, dispel, duration, expires, id, instance)
                elseif t.heal and source ~= "player" and not hot and s.hots then
                    hot = icon
                end
                if t.defensive and b.def.n == 0 and s.defensives then
                    Keep(b.def, 1, icon, stacks, dispel, duration, expires, id, instance)
                    b.def.n = 1
                end
                if s.missing and source == "player" and duration >= LONG and not t.heal and not t.self then
                    kinds[t.kind] = icon
                end
            end
        end
    end
    list.n = n
    b.hotIcon = hot
    -- The kinds changed: Missing asks the group again (Grid.lua's roster pass, or a
    -- delta's pass in the next frame).
    local old, changed = b.kinds, false
    for kind in pairs(old) do
        if not kinds[kind] then changed = true end
    end
    for kind in pairs(kinds) do
        if not old[kind] then changed = true end
    end
    if changed then b.kinds, kinds, dirty = kinds, old, true end
end

-- Which debuffs the place shows (### Filter parsing): those you can remove, those
-- anyone can remove, or all.
local FILTER = { YOURS = "HARMFUL|RAID", ANYONE = "HARMFUL|DISPELLABLE", ALL = "HARMFUL" }

-- The member's crowd control into b.cc (### Filter parsing, CROWD_CONTROL; slows
-- left out), then its debuffs into b.debuffs: yours to remove first (LearnYours just
-- ran for this member), then the game's order. The crowd control is not counted twice.
local function ReadDebuffs(b, s)
    local unit, skip = b.unit, nil
    b.cc.n = 0
    if s.cc then
        local _, count = C_UnitAuras.GetAuraSlots(unit, "HARMFUL|CROWD_CONTROL", nil, nil, slots)
        for i = 1, count do
            local _, icon, stacks, dispel, duration, expires, _, _, _, id, _, _, _, _, _, instance =
                C_UnitAuras.UnitAuraBySlot(unit, slots[i])
            if icon and Info(id).control then
                Keep(b.cc, 1, icon, stacks, dispel, duration, expires, id, instance)
                b.cc.n, skip = 1, slots[i]
                break
            end
        end
    end
    local list, n = b.debuffs, 0
    if s.debuffs then
        local _, count = C_UnitAuras.GetAuraSlots(unit, FILTER[s.debuffKind] or "HARMFUL", nil, nil, slots)
        for pass = 1, 2 do
            for i = 1, count do
                local _, icon, stacks, dispel, duration, expires, _, _, _, id, _, _, _, _, _, instance =
                    C_UnitAuras.UnitAuraBySlot(unit, slots[i])
                if icon and slots[i] ~= skip and (yours[id] == true) == (pass == 1) then
                    n = n + 1
                    Keep(list, n, icon, stacks, dispel, duration, expires, id, instance)
                end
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
    icon:Hide()
    return icon
end

-- The rows' pool of icons (made as auras need them), the lists, the corner, and
-- the three single icons: crowd control, defensive, missing buff.
function R.NewIcons(b)
    b.icons, b.buffs, b.debuffs, b.cc, b.def, b.kinds = {}, { n = 0 }, { n = 0 }, { n = 0 }, { n = 0 }, {}
    b.missing = { stacks = 1, duration = 0, expires = 0 } -- the missing buff's record; icon nil: none
    b.hot = b.health:CreateTexture(nil, "OVERLAY")
    b.hot:SetWidth(7); b.hot:SetHeight(7)
    b.hot:SetPoint("BOTTOMLEFT", b.health, "BOTTOMLEFT", INSET, INSET)
    b.hot:SetTexCoord(0.1, 0.9, 0.1, 0.9)
    b.hot:Hide()
    b.more = b.health:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
    b.ccIcon, b.defIcon, b.missIcon = NewIcon(b), NewIcon(b), NewIcon(b)
    b.ccIcon:SetFrameLevel(b.health:GetFrameLevel() + 3)
    b.missIcon:SetAlpha(0.5)
end

-- `icon` showing record `a` at `size`, at `x`, `y` from the bar's `point`.
local function Show(b, icon, a, size, point, x, y, debuff)
    if icon.size ~= size or icon.x ~= x or icon.y ~= y or icon.point ~= point then
        icon.size, icon.x, icon.y, icon.point = size, x, y, point
        icon:SetWidth(size); icon:SetHeight(size)
        icon:ClearAllPoints()
        icon:SetPoint(point, b.health, point, x, y)
        icon.cd:GetCountdownFontString():SetFont(STANDARD_TEXT_FONT, math.max(6, math.min(11, size - 3)), "OUTLINE")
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
local function Hide(icon)
    if icon:IsShown() then icon:Hide(); icon.expires = nil; icon.cd:Clear() end
end

-- A row in a corner: the pixels each corner holds so far, and the corner beside it
-- on the same edge, which shares the edge's room.
local taken = {}
local BESIDE = { TOPLEFT = "TOPRIGHT", TOPRIGHT = "TOPLEFT", BOTTOMLEFT = "BOTTOMRIGHT", BOTTOMRIGHT = "BOTTOMLEFT" }
local LEFT = { TOPLEFT = true, BOTTOMLEFT = true }
local TOP = { TOPLEFT = true, TOPRIGHT = true }
local function At(spot, along) return LEFT[spot] and along or -along, TOP[spot] and -INSET or INSET end
local function Row(b, list, from, most, size, spot, room, debuff)
    local n = math.min(list.n, most, math.floor((room - taken[spot] - taken[BESIDE[spot]] + GAP) / (size + GAP)))
    for i = 1, math.max(n, 0) do
        local icon = b.icons[from + i]
        if not icon then icon = NewIcon(b); b.icons[from + i] = icon end
        local x, y = At(spot, INSET + taken[spot])
        Show(b, icon, list[i], size, spot, x, y, debuff)
        taken[spot] = taken[spot] + size + GAP
    end
    return math.max(n, 0)
end

-- The free corner of the top edge for the defensive: the one no row names.
local function DefensiveSpot(s)
    for _, spot in ipairs({ "TOPRIGHT", "TOPLEFT", "BOTTOMRIGHT", "BOTTOMLEFT" }) do
        if spot ~= s.buffSpot and spot ~= s.debuffSpot then return spot end
    end
end

-- Lay out the member's auras: the corner and the missing buff at the bottom left,
-- the defensive in a free corner, your buffs and the debuffs in their corners as far
-- as the page's numbers and the room allow ("+N" counts the debuffs that do not
-- show), crowd control in the centre.
function R.Place(b)
    local s = R.here
    local hot, miss = b.hotIcon, b.missing.icon and b.missing
    if hot and b.hotPath ~= hot then b.hotPath = hot; b.hot:SetTexture(hot) end
    if b.hotOn ~= (hot ~= nil) then b.hotOn = hot ~= nil; b.hot:SetShown(b.hotOn) end
    local hh = b.health:GetHeight()
    local cap = math.max(4, hh - 4)
    local room = s.width - 2 * INSET
    taken.TOPLEFT, taken.TOPRIGHT, taken.BOTTOMLEFT, taken.BOTTOMRIGHT = 0, 0, hot and 8 or 0, 0
    if miss then
        Show(b, b.missIcon, miss, 7, "BOTTOMLEFT", INSET + taken.BOTTOMLEFT, INSET)
        taken.BOTTOMLEFT = taken.BOTTOMLEFT + 8
    else
        Hide(b.missIcon)
    end
    local ds = math.min(s.debuffSize, cap)
    if b.def.n > 0 then
        local spot = DefensiveSpot(s)
        local x, y = At(spot, INSET + taken[spot])
        Show(b, b.defIcon, b.def[1], ds, spot, x, y)
        taken[spot] = taken[spot] + ds + GAP
    else
        Hide(b.defIcon)
    end
    local sb = Row(b, b.buffs, 0, s.buffMax, math.min(s.buffIcon, cap), s.buffSpot, room)
    local sd = Row(b, b.debuffs, sb, s.debuffMax, ds, s.debuffSpot, room, true)
    for i = sb + sd + 1, #b.icons do Hide(b.icons[i]) end
    local more, spot = b.debuffs.n - sd, s.debuffSpot
    local x, y = At(spot, INSET + taken[spot])
    if b.moreAt ~= x or b.moreSpot ~= spot then
        b.moreAt, b.moreSpot = x, spot
        b.more:ClearAllPoints()
        b.more:SetPoint(spot, b.health, spot, x, y)
    end
    if b.moreN ~= more then b.moreN = more; b.more:SetText(more > 0 and "+" .. more or "") end
    if b.cc.n > 0 then
        local size = math.min(cap, math.max(ds, math.floor(hh * 0.65)))
        Show(b, b.ccIcon, b.cc[1], size, "CENTER", 0, 0, true)
    else
        Hide(b.ccIcon)
    end
end

-- Read the member's auras again and lay them out.
function R.Auras(b)
    local s = R.here
    ReadBuffs(b, s)
    local kind = (s.debuffs or s.dispel) and LearnYours(b.unit) or nil
    ReadDebuffs(b, s)
    R.Dispel(b, kind)
    R.Place(b)
end

-- A refresh or a new stack count rewrites its own record, found by its
-- auraInstanceID (it keeps its place in the order); a new or lost aura reads
-- the member again (### UNIT_AURA_DELTA event). Every list is searched: a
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
local function Held(b, d)
    return Update(b.buffs, d) or Update(b.debuffs, d) or Update(b.cc, d) or Update(b.def, d)
end
-- Whether the place would show an aura it does not hold by that ID (one read
-- while the member was out of range, with none): a debuff, a heal over time or
-- (Long buffs) another buff of yours, a defensive.
local function Wanted(s, d)
    if d.isHarmful then return s.debuffs or s.cc end
    local t = Info(d.spellId)
    if t.defensive then return s.defensives end
    return d.sourceUnit == "player" and (t.heal and s.buffs or s.long and not t.heal)
end
local function Read(b)
    R.Auras(b)
    if dirty then R.MissingSoon() end
end
function R.AuraDelta(b, info)
    local ids = info.updatedAuraInstanceIDs
    if info.isFullUpdate or info.addedAuraInstanceIDs or info.removedAuraInstanceIDs or not ids then
        return Read(b)
    end
    local s = R.here
    for i = 1, #ids do
        local d = C_UnitAuras.GetAuraDataByAuraInstanceID(b.unit, ids[i], buf)
        if d and not Held(b, d) and Wanted(s, d) then return Read(b) end
    end
    R.Place(b)
end

-- Missing buffs (the page's Also show): a long buff of yours that at least half of
-- the members shown have, on a member without it who lives and is online; only out of
-- combat, when you rebuff. Asked at the end of every roster pass, and one frame
-- after a member's kinds change or combat starts or ends.
local count, icons, pending = {}, {}, nil
local function Tally(b)
    for kind, icon in pairs(b.kinds) do count[kind] = (count[kind] or 0) + 1; icons[kind] = icon end
    count.n = count.n + 1
end
local function Mark(b)
    local unit, found = b.unit, nil
    if R.here.missing and not UnitAffectingCombat("player") and UnitIsConnected(unit)
        and not UnitIsDead(unit) and not UnitIsGhost(unit) then
        for kind, n in pairs(count) do
            if kind ~= "n" and n * 2 >= count.n and not b.kinds[kind] and (not found or kind < found) then found = kind end
        end
    end
    local icon = found and icons[found] or nil
    if b.missing.icon == icon then return end
    b.missing.icon = icon
    R.Place(b)
end
local function Clean(b)
    if b.missing.icon then b.missing.icon = nil; R.Place(b) end
end
function R.Missing()
    pending, dirty = nil, nil
    if not R.here.missing then return R.EachMember(Clean) end
    table.wipe(count)
    count.n = 0
    R.EachMember(Tally)
    R.EachMember(Mark)
end
-- A container made once: a Lua function makes a new one per timer (garbage;
-- ### C_FunctionContainers.CreateCallback).
local missing = C_FunctionContainers.CreateCallback(R.Missing)
function R.MissingSoon()
    if not pending then pending = true; C_Timer.After(0, missing) end
end

-- The preview: your heals on the first two members, a defensive on the first, a
-- Magic debuff you can remove on the second and a sheep in its centre, two debuffs
-- and someone's heal on the third, a missing buff on the fifth.
local SAMPLES = { "Interface\\Icons\\Spell_Holy_Renew", "Interface\\Icons\\Spell_Holy_PowerWordShield",
    "Interface\\Icons\\Spell_Nature_Rejuvenation", "Interface\\Icons\\Ability_Warrior_ShieldWall",
    "Interface\\Icons\\Spell_Nature_Polymorph", "Interface\\Icons\\Spell_Holy_WordFortitude" }
local function Sample(list, n, dispel, first)
    for i = 1, n do
        list[i] = list[i] or {}
        local a = list[i]
        a.icon, a.stacks, a.dispel, a.duration, a.expires, a.id, a.instance = SAMPLES[first or (i - 1) % 2 + 1], 1,
            dispel, 0, 0, 0, nil
    end
    list.n = n
end
function R.SampleAuras(b, m)
    local s = R.here
    Sample(b.buffs, s.buffs and m <= 2 and 2 or 0)
    Sample(b.debuffs, s.debuffs and (m == 2 and 1 or m == 3 and 2) or 0, "Magic")
    Sample(b.def, s.defensives and m == 1 and 1 or 0, nil, 4)
    Sample(b.cc, s.cc and m == 2 and 1 or 0, "Magic", 5)
    b.hotIcon = s.hots and m == 3 and SAMPLES[3] or nil
    b.missing.icon = s.missing and m == 5 and SAMPLES[6] or nil
    R.Dispel(b, m == 2 and "Magic" or nil)
    R.Place(b)
end
