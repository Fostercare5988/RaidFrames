-- Heals on their way: a lighter stretch past a member's health while a heal is
-- cast at them, as Grid2 and VuhDo draw it. NamPower reports every cast with a
-- cast time and its target (EVENTS.md ### SPELL_START_SELF and SPELL_START_OTHER),
-- its end (### SPELL_GO_SELF and SPELL_GO_OTHER, ### SPELL_FAILED_SELF and
-- SPELL_FAILED_OTHER) and what each heal healed (### SPELL_HEAL_BY_SELF,
-- SPELL_HEAL_BY_OTHER). How much a healer's spell heals is learned from what it
-- healed last; until then the spell's own numbers say it.
local _, R = ...

local HEAL = 10 -- SPELL_EFFECT_HEAL (vmangos SpellDefines.h, the effect list NamPower's EVENTS.md links)
local SLACK = 2 -- seconds past its cast time before a cast with no end is dropped: no event tells another's pushback
local EVENTS = { "SPELL_START_SELF", "SPELL_START_OTHER", "SPELL_GO_SELF", "SPELL_GO_OTHER",
    "SPELL_FAILED_SELF", "SPELL_FAILED_OTHER", "SPELL_HEAL_BY_SELF", "SPELL_HEAL_BY_OTHER" }
local frame = CreateFrame("Frame")
local casts = {}    -- caster GUID -> { target, spell, amount, ends } while a heal is cast (records reused)
local incoming = {} -- target GUID -> the heals on their way
local spells = {}   -- spell -> what its own numbers heal (0: no heal), asked once
local learned = {}  -- spell -> caster GUID -> what it healed a member last without a crit
local sweep, me     -- a sweep for casts with no end is set; your GUID

-- The heal effects' middle value: base points, dice and half the random range.
local function Own(id)
    local v = spells[id]
    if v == nil then
        v = 0
        local fx = C_Spell.GetSpellEffectInfo(id)
        for i = 1, fx and 3 or 0 do
            local e = fx[i]
            if e.effect == HEAL then v = v + e.basePoints + e.baseDice + e.dieSides / 2 end
        end
        spells[id] = v
    end
    return v
end

function R.Incoming(guid) return incoming[guid] or 0 end

local function Add(target, amount)
    local n = (incoming[target] or 0) + amount
    incoming[target] = n > 0.5 and n or nil
    local b = R.Member(target)
    if b then R.Predict(b) end
end

-- The caster's heal ends; `spell` nil: whatever it was.
local function Stop(caster, spell)
    local c = casts[caster]
    if not c or not c.target or spell and c.spell ~= spell then return end
    local target = c.target
    c.target = nil
    Add(target, -c.amount)
end

-- Drops the casts whose end never came, then waits for the next one's time.
local later -- Sweep's container, made once (Auras.lua R.MissingSoon)
local function Sweep()
    sweep = nil
    local now, next = GetTime(), nil
    for caster, c in pairs(casts) do
        if c.target then
            if c.ends <= now then Stop(caster) elseif not next or c.ends < next then next = c.ends end
        end
    end
    if next then sweep = true; C_Timer.After(next - now, later) end
end
later = C_FunctionContainers.CreateCallback(Sweep)

local function Start(caster, target, spell, castTime)
    Stop(caster) -- one cast at a time
    if not R.Member(target) then return end
    local amount = learned[spell] and learned[spell][caster] or Own(spell)
    if amount <= 0 then return end
    local c = casts[caster]
    if not c then c = {}; casts[caster] = c end
    c.target, c.spell, c.amount, c.ends = target, spell, amount, GetTime() + castTime / 1000 + SLACK
    Add(target, amount)
    if not sweep then sweep = true; C_Timer.After(c.ends - GetTime(), later) end
end

frame:SetScript("OnEvent", function(_, e, a1, a2, a3, a4, a5, a6)
    if e == "SPELL_START_SELF" or e == "SPELL_START_OTHER" then
        Start(a3, a4, a2, a6) -- itemId, spellId, caster, target, castFlags, castTime
    elseif e == "SPELL_HEAL_BY_SELF" or e == "SPELL_HEAL_BY_OTHER" then
        -- target, caster, spellId, amount, critical, periodic. Only heals on a member:
        -- an enemy healer's numbers would fill the table all battleground for nothing.
        if a5 == 0 and a6 == 0 and R.Member(a1) then
            if not learned[a3] then learned[a3] = {} end -- vanillaforge-ignore: D2 (once per spell)
            learned[a3][a2] = a4
        end
    elseif e == "SPELL_FAILED_OTHER" then
        Stop(a1, a2) -- caster, spellId
    elseif e == "SPELL_FAILED_SELF" then
        me = me or UnitGUID("player")
        Stop(me, a1) -- spellId, result, failedByServer
    else
        Stop(a3, a2) -- SPELL_GO: itemId, spellId, caster
    end
end)

-- Grid.lua: listening while the grid shows a group.
function R.HealsListen(on)
    for _, e in ipairs(EVENTS) do
        if on then frame:RegisterEvent(e) else frame:UnregisterEvent(e) end
    end
    if not on then
        for _, c in pairs(casts) do c.target = nil end
        table.wipe(incoming)
    end
end
