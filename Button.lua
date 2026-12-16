-- One member: health over a thin power bar, the name with its health under it,
-- heals on their way, range, raid mark, leader crown, the ready check's mark, the
-- attackers (a strip or their count), your target's outline and the dispel border.
-- Each part is written only when it changes, and shows as the place's page says (R.here).
local _, R = ...

local Text = R.Text
local BAR, WHITE = "Interface\\AddOns\\RaidFrames\\img\\bar.tga", "Interface\\Buttons\\WHITE8X8"
local BACKDROP = { bgFile = WHITE, edgeFile = WHITE, edgeSize = 1, insets = { left = 0, right = 0, top = 0, bottom = 0 } }
local GREEN = { r = 0.2, g = 0.9, b = 0.2 }
local CROWNS = { "Interface\\GroupFrame\\UI-Group-AssistantIcon", "Interface\\GroupFrame\\UI-Group-LeaderIcon" }
R.EDGE = 2 -- the dispel border's width; the icons keep inside it
-- Health states other than a number.
local OFF, GHOST, DEAD, RES = -1, -2, -3, -4
local NUMBERS = {} -- the attackers' count as text, made once
for i = 1, 151 do NUMBERS[i] = tostring(i) end
-- The health texts, each made the first time it shows and kept: a member's health
-- changes many times a second, and a new string each time is garbage.
local PERCENT, MISSING = {}, {}
local STATES = { [OFF] = "|cff888888Off|r", [GHOST] = "|cffaaaaaaGhost|r", [DEAD] = "|cffff2020Dead|r",
    [RES] = "|cff40ff40Res|r" }

local function Bar(parent, a, b, y)
    local bar = CreateFrame("StatusBar", nil, parent)
    bar:SetPoint(a, parent, a, 1, y)
    bar:SetPoint(b, parent, b, -1, y)
    bar:SetStatusBarTexture(BAR)
    bar.bg = bar:CreateTexture(nil, "BACKGROUND")
    bar.bg:SetAllPoints(bar)
    bar.bg:SetTexture(BAR)
    return bar
end

-- A bar and its background, a fifth as bright, in colour `c` (a table that stays).
local function Paint(bar, c)
    if bar.c == c then return end
    bar.c = c
    bar:SetStatusBarColor(c.r, c.g, c.b)
    bar.bg:SetVertexColor(c.r * 0.2, c.g * 0.2, c.b * 0.2)
end

local function Fill(bar, value, max)
    if bar.max ~= max then bar.max = max; bar:SetMinMaxValues(0, max)
    elseif bar.value == value then return end
    bar.value = value
    bar:SetValue(value)
end

local function Font(parent)
    local fs = parent:CreateFontString(nil, "OVERLAY")
    fs:SetTextColor(1, 1, 1)
    fs:SetShadowOffset(0.8, -0.8)
    return fs
end

local function Square(parent, size, point, x, y)
    local t = parent:CreateTexture(nil, "OVERLAY")
    t:SetWidth(size); t:SetHeight(size)
    t:SetPoint(point, parent, point, x, y)
    t:Hide()
    return t
end

-- The unit attributes make a click target the member (or cast the spell on the
-- cursor on it), a right-click open its menu, and hovering it the mouseover
-- (Frame section, "Click actions"). This only shows the tooltip.
local function Enter(self)
    if not self.unit then return end
    GameTooltip_SetDefaultAnchor(GameTooltip, self)
    GameTooltip:SetUnit(self.unit)
    GameTooltip:Show()
end
local function Leave() GameTooltip:Hide() end

function R.NewButton(parent, name)
    local b = CreateFrame("Button", name, parent)
    b:SetBackdrop(BACKDROP)
    b:SetBackdropColor(0, 0, 0, 0.9)
    b:SetBackdropBorderColor(0, 0, 0, 1)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:SetAttribute("type1", "target")
    b:SetAttribute("type2", "menu")
    b:SetScript("OnEnter", Enter)
    b:SetScript("OnLeave", Leave)
    b.health, b.power = Bar(b, "TOPLEFT", "TOPRIGHT", -1), Bar(b, "BOTTOMLEFT", "BOTTOMRIGHT", 1)
    b.predict = b.health:CreateTexture(nil, "BORDER") -- over the bar's background, beside its fill
    b.predict:SetTexture(BAR)
    b.predict:SetVertexColor(0.3, 1, 0.3, 0.5)
    b.predict:Hide()
    -- The texts, marks and the aggro strip sit above the icons, so a debuff never hides a name.
    local top = CreateFrame("Frame", nil, b)
    top:SetAllPoints(b)
    top:SetFrameLevel(b:GetFrameLevel() + 5)
    b.nameText, b.hp = Font(top), Font(top)
    b.nameText:SetPoint("BOTTOM", b.health, "CENTER", 0, 0)
    b.hp:SetPoint("TOP", b.health, "CENTER", 0, -1)
    b.mark = Square(top, 12, "TOPRIGHT", 3, 5)
    b.mark:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcons")
    b.crown = Square(top, 8, "TOPLEFT", -3, 4)
    b.ready = Square(top, 14, "LEFT", 3, 0)
    b.aggro = top:CreateTexture(nil, "OVERLAY")
    b.aggro:SetTexture(1, 0, 0, 1)
    b.aggro:SetPoint("TOPLEFT", b.health, "TOPLEFT", 0, 0)
    b.aggro:SetPoint("BOTTOMLEFT", b.health, "BOTTOMLEFT", 0, 0)
    b.aggro:SetWidth(2)
    b.aggro:Hide()
    b.attackers = top:CreateFontString(nil, "OVERLAY")
    b.attackers:SetPoint("LEFT", b.health, "LEFT", 3, 0)
    b.attackers:SetTextColor(1, 0.15, 0.1)
    b.border = CreateFrame("Frame", nil, b)
    b.border:SetAllPoints(b)
    b.border:SetFrameLevel(b:GetFrameLevel() + 6)
    b.border:SetBackdrop({ edgeFile = WHITE, edgeSize = R.EDGE })
    b.border:Hide()
    R.NewIcons(b)
    R.Size(b)
    b:Hide()
    return b
end

-- The place's sizes; the power bar takes room only while it shows. The icons
-- follow at their next layout.
function R.Size(b)
    local w, h, s = R.here.width, R.here.height, R.here.textSize
    local ph = b.powerShown and math.max(2, math.floor(h / 10)) or 0
    b:SetWidth(w); b:SetHeight(h)
    b.health:SetHeight(h - 2 - (ph > 0 and ph + 1 or 0))
    b.power:SetHeight(math.max(1, ph))
    b.power:SetShown(ph > 0)
    b.nameText:SetFont(STANDARD_TEXT_FONT, s)
    b.hp:SetFont(STANDARD_TEXT_FONT, math.max(6, s - 1))
    b.nameText:SetWidth(w - 8)
    b.hp:SetWidth(w - 8)
    b.attackers:SetFont(STANDARD_TEXT_FONT, s, "OUTLINE")
end

-- Class colour and name. The raid roster knows both for every member;
-- UnitName says "Unknown" until the client has loaded that player, and the
-- player cache knows the class of a party member out of range.
function R.Identity(b)
    local class = b.class or select(2, UnitClass(b.unit))
    if not class and b.name then class = select(2, C_PlayerCache.GetPlayerInfoByName(b.name)) end
    Paint(b.health, class and C_ClassColor.GetClassColor(class) or GREEN)
    local name = b.name
    if not name or name == UNKNOWNOBJECT then name = UnitName(b.unit) end
    Text(b.nameText, name or "")
end

-- What the text under the name shows while the member lives: missing points,
-- the percent left, or nothing (the page's Health text); 0 at full health.
local function Shown(hp, max)
    local mode = R.here.healthText
    if mode == "MISSING" then return max - hp end
    if mode == "PERCENT" and max > 0 and hp < max then return math.max(1, math.floor(hp / max * 100)) end
    return 0
end

-- `key`: OFF, GHOST, DEAD or Shown's number. The text is built only when it changes.
local function HealthText(b, key)
    if b.hpKey == key then return end
    b.hpKey = key
    local text = STATES[key]
    if not text then
        if key <= 0 then text = ""
        elseif R.here.healthText == "PERCENT" then
            text = PERCENT[key]
            if not text then text = key .. "%"; PERCENT[key] = text end
        else
            local short = AbbreviateNumbers(key) -- "1.2K": many numbers, few texts
            text = MISSING[short]
            if not text then text = "-" .. short; MISSING[short] = text end
        end
    end
    Text(b.hp, text)
end

-- Off, or dead or a ghost with a resurrection on its way (Res; ###
-- UnitHasIncomingResurrection: true from the cast's start to its end), or nil.
local function State(unit)
    if not UnitIsConnected(unit) then return OFF end
    local ghost, dead = UnitIsGhost(unit), UnitIsDead(unit)
    if (ghost or dead) and UnitHasIncomingResurrection(unit) then return RES end
    return ghost and GHOST or dead and DEAD or nil
end

function R.Health(b)
    local unit = b.unit
    local hp, max = UnitHealth(unit), UnitHealthMax(unit)
    Fill(b.health, hp, max)
    HealthText(b, State(unit) or Shown(hp, max))
    R.Predict(b)
end

-- The heals on their way (Heals.lua) past the health, up to full: a lighter
-- stretch of the bar, moved only when its place or width in pixels changes.
function R.Predict(b)
    local bar = b.health
    local hp, max = bar.value or 0, bar.max or 0
    local inc = R.here.predict and b.guid and max > 0 and math.min(R.Incoming(b.guid), max - hp) or 0
    local x, width = 0, 0
    if inc > 0 then
        local w = R.here.width - 2
        x, width = math.floor(w * hp / max + 0.5), math.floor(w * inc / max + 0.5)
    end
    if b.predictX == x and b.predictW == width then return end
    b.predictX, b.predictW = x, width
    if width < 1 then return b.predict:Hide() end
    b.predict:ClearAllPoints()
    b.predict:SetPoint("TOPLEFT", bar, "TOPLEFT", x, 0)
    b.predict:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", x, 0)
    b.predict:SetWidth(width)
    b.predict:Show()
end

-- Who has a power bar: mana users, everyone or no one (the page's Power bar).
local function WantsPower(kind)
    local mode = R.here.powerBar
    return mode == "ALL" or mode == "MANA" and kind == 0
end

-- `token`: the event's powerType; the bar shows the unit's own power, so another
-- one (the player's combo points, ### UNIT_POWER_UPDATE) changes nothing here.
-- A druid's form changes the kind (UNIT_DISPLAYPOWER), and with it the bar.
function R.Power(b, token)
    local kind, shown = UnitPowerType(b.unit)
    if token and token ~= shown then return end
    local want = WantsPower(kind)
    if b.powerShown ~= want then b.powerShown = want; R.Size(b) end
    if not want then return end
    local max = UnitManaMax(b.unit) -- vanillaforge-ignore: power-polled (on UNIT_POWER_UPDATE)
    Fill(b.power, UnitMana(b.unit), max > 0 and max or 1)
    Paint(b.power, ManaBarColor[kind] or ManaBarColor[0])
end

-- `inRange`: UNIT_IN_RANGE_UPDATE's, or UnitInRange's when the member shows.
local function Alpha(b, alpha)
    if b.alpha ~= alpha then b.alpha = alpha; b:SetAlpha(alpha) end
end
function R.Range(b, inRange)
    Alpha(b, not UnitIsConnected(b.unit) and 0.4 or (inRange or b.me or not R.here.range) and 1 or 0.45)
end

function R.Mark(b, index)
    if not R.here.marks then index = nil end
    if b.markIndex == index then return end
    b.markIndex = index
    if index then SetRaidTargetIconTexture(b.mark, index) end
    b.mark:SetShown(index ~= nil)
end

-- rank: 2 the leader, 1 an assistant.
function R.Crown(b, rank)
    local path = R.here.crown and CROWNS[rank] or nil
    if b.crownPath == path then return end
    b.crownPath = path
    if path then b.crown:SetTexture(path) end
    b.crown:SetShown(path ~= nil)
end

-- The ready check's mark (ReadyCheck.lua): a texture path, or nil.
function R.Ready(b, mark)
    if not R.here.ready then mark = nil end
    if b.readyMark == mark then return end
    b.readyMark = mark
    if mark then b.ready:SetTexture(mark) end
    b.ready:SetShown(mark ~= nil)
end

-- `n`: how many enemies in view attack the member, or nil (Grid.lua counts them).
-- The place's Attackers: a red strip, the count in red at the left, or nothing.
function R.Aggro(b, n)
    local mode = R.here.aggro
    local on = mode == "STRIP" and n ~= nil
    if b.aggroOn ~= on then b.aggroOn = on; b.aggro:SetShown(on) end
    Text(b.attackers, mode == "COUNT" and n and NUMBERS[n] or "")
end

-- Your target: the member's 1 px edge white, not black (Grid.lua finds it by
-- GUID). The dispel border lies over it while it shows.
function R.Target(b, on)
    on = on and R.here.outline and true or false
    if b.targetOn == on then return end
    b.targetOn = on
    local c = on and 1 or 0
    b:SetBackdropBorderColor(c, c, c, 1)
end

-- `kind`: the dispel type of a debuff you can remove, or nil. The border takes its colour.
function R.Dispel(b, kind)
    local c = R.here.dispel and kind and DebuffTypeColor[kind] or nil
    if b.dispelC == c then return end
    b.dispelC = c
    if c then b.border:SetBackdropBorderColor(c.r, c.g, c.b, 1) end
    b.border:SetShown(c and true or false)
end

-- Everything, when a member takes the button. The power bar first: it sets the heights.
-- `aggro`: how many enemies in view attack the member, or nil.
function R.Refresh(b, aggro)
    b.hpKey, b.alpha, b.aggroOn, b.powerShown = nil, nil, nil, nil
    b.me = UnitIsUnit(b.unit, "player") and true or false
    R.Identity(b)
    R.Power(b)
    R.Health(b)
    R.Range(b, UnitInRange(b.unit)) -- vanillaforge-ignore: range-poll-ticker (once as a member takes the button)
    R.Mark(b, GetRaidTargetIndex(b.unit))
    R.Crown(b, b.rank)
    R.Ready(b, R.Answer(b.name))
    R.Aggro(b, aggro)
    R.Auras(b)
end

-- The preview's member `m` of group `g`: the fourth is dead, the last of the
-- last group offline, the fifth of each out of range, the third attacked.
local CLASSES = { "WARRIOR", "PRIEST", "MAGE", "ROGUE", "DRUID", "HUNTER", "WARLOCK", "SHAMAN" }
local POWER = { WARRIOR = 1, ROGUE = 3 } -- the rest use mana
local SAMPLE = { 0, 1500, 600, DEAD, 0 }
function R.Sample(b, g, m)
    local class = CLASSES[(g + m) % 8 + 1]
    Paint(b.health, C_ClassColor.GetClassColor(class))
    Text(b.nameText, string.sub(class, 1, 1) .. string.lower(string.sub(class, 2)) .. m)
    local kind = POWER[class] or 0
    local want = WantsPower(kind)
    if b.powerShown ~= want then b.powerShown = want; R.Size(b) end
    Fill(b.power, 2100, 3000)
    Paint(b.power, ManaBarColor[kind] or ManaBarColor[0])
    local state = g == 8 and m == 5 and OFF or SAMPLE[m]
    local hp = state < 0 and 0 or 4000 - state
    Fill(b.health, hp, 4000)
    b.hpKey = nil -- the Health text choice may have changed
    HealthText(b, state < 0 and state or Shown(hp, 4000))
    R.Predict(b)
    R.Ready(b, nil)
    Alpha(b, m == 5 and 0.45 or 1)
    R.Mark(b, m == 1 and g or nil)
    R.Crown(b, g == 1 and m == 1 and 2 or 0)
    R.Aggro(b, m == 3 and 2 or nil)
    R.SampleAuras(b, m)
end
