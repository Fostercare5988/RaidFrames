-- One member: a solid box with a one-pixel edge, health over a thin power bar, the name at
-- the top with its health or state under it, icons along the bottom (Auras.lua). Then heals
-- on their way, range, raid mark, leader crown, the ready check's mark, the attackers (a
-- strip or their count), your target's outline and the dispel border. Sizes are screen
-- pixels (R.px, Core.lua), and each part has its own room: nothing covers a name. Each is
-- written only when it changes, and shows as the place's page says (R.here).
local _, R = ...

local Text = R.Text
local WHITE = "Interface\\Buttons\\WHITE8X8"
R.FONT = "Fonts\\ARIALN.TTF" -- the game's narrow font: more of a long name fits
local EASE = Enum.StatusBarInterpolation.ExponentialEaseOut -- a bar glides to its value (Frame.md, statusBar:SetValue)
local TONE = 0.85 -- of the class colour: a white name reads on a priest and a rogue too
local GREEN = { r = 0.2, g = 0.9, b = 0.2 }
local MANA = { r = 0.2, g = 0.55, b = 1 } -- the game's own blue is too dark for a thin bar (Cell says so too)
local CROWNS = { "Interface\\GroupFrame\\UI-Group-AssistantIcon", "Interface\\GroupFrame\\UI-Group-LeaderIcon" }
-- Health states other than a number.
local OFF, GHOST, DEAD, RES = -1, -2, -3, -4
local NUMBERS = {} -- the attackers' count as text, made once
for i = 1, 151 do NUMBERS[i] = tostring(i) end
-- The health texts, each made the first time it shows and kept: a member's health
-- changes many times a second, and a new string each time is garbage.
local PERCENT, MISSING = {}, {}
local STATES = { [OFF] = "|cff8c8c8cOff|r", [GHOST] = "|cffabababGhost|r", [DEAD] = "|cffff4d4dDead|r",
    [RES] = "|cff40ff40Res|r" }

local function Bar(parent, a, b, y)
    local bar = CreateFrame("StatusBar", nil, parent)
    bar:SetPoint(a, parent, a, 1, y)
    bar:SetPoint(b, parent, b, -1, y)
    bar:SetStatusBarTexture(WHITE)
    bar.bg = bar:CreateTexture(nil, "BACKGROUND")
    bar.bg:SetAllPoints(bar)
    return bar
end

-- A bar in colour `c` (a table that stays), `tone` as bright; its empty part a fifth.
local function Paint(bar, c, tone)
    if bar.c == c then return end
    bar.c = c
    bar:SetStatusBarColor(c.r * tone, c.g * tone, c.b * tone)
    bar.bg:SetTexture(c.r * 0.2, c.g * 0.2, c.b * 0.2)
end

-- `ease`: EASE, or nil to show the value at once.
local function Fill(bar, value, max, ease)
    if bar.max ~= max then bar.max = max; bar:SetMinMaxValues(0, max)
    elseif bar.value == value then return end
    bar.value = value
    bar:SetValue(value, ease)
end

local function Square(parent)
    local t = parent:CreateTexture(nil, "OVERLAY")
    t:Hide()
    return t
end
local function Side(t, size) t:SetWidth(size); t:SetHeight(size) end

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
    b:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
    b:SetBackdropColor(0.06, 0.06, 0.06)
    b:SetBackdropBorderColor(0, 0, 0)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:SetAttribute("type1", "target")
    b:SetAttribute("type2", "menu")
    b:SetScript("OnEnter", Enter)
    b:SetScript("OnLeave", Leave)
    b.health, b.power = Bar(b, "TOPLEFT", "TOPRIGHT", -1), Bar(b, "BOTTOMLEFT", "BOTTOMRIGHT", 1)
    b.predict = b.health:CreateTexture(nil, "BORDER") -- over the bar's background, under its fill
    b.predict:SetTexture(0.3, 1, 0.3, 0.5)
    b.predict:Hide()
    -- All but the bars: it fades less than they do out of range (Look).
    local top = CreateFrame("Frame", nil, b)
    top:SetAllPoints(b)
    top:SetFrameLevel(b:GetFrameLevel() + 2)
    b.top = top
    b.nameText, b.hp, b.attackers = top:CreateFontString(nil, "OVERLAY"), top:CreateFontString(nil, "OVERLAY"),
        top:CreateFontString(nil, "OVERLAY")
    b.attackers:SetTextColor(1, 0.15, 0.1)
    b.mark, b.crown, b.ready = Square(top), Square(top), Square(top)
    b.mark:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcons")
    b.mark:SetPoint("RIGHT", b.nameText, "LEFT", -1, 0)
    b.crown:SetPoint("BOTTOMLEFT", b, "TOPLEFT", 1, -2)
    b.aggro = Square(top)
    b.aggro:SetTexture(1, 0, 0, 1)
    b.aggro:SetPoint("TOPLEFT", b.health, "TOPLEFT", 0, 0)
    b.aggro:SetPoint("BOTTOMLEFT", b.health, "BOTTOMLEFT", 0, 0)
    b.border = CreateFrame("Frame", nil, top)
    b.border:SetAllPoints(b)
    b.border:SetFrameLevel(top:GetFrameLevel() + 3)
    b.border:SetBackdrop({ edgeFile = WHITE, edgeSize = 2 })
    b.border:Hide()
    R.NewIcons(b)
    R.Size(b)
    b:Hide()
    return b
end

-- The power bar takes room only while it shows. `floor`: where the icons stand, from the
-- box's bottom; `tall` and `under`: the room from there up to the name and to the number.
local function Heights(b)
    local p = R.px
    local ph = b.powerShown and math.max(2, math.floor(p.height / 16)) or 0
    b.health:SetHeight(p.height - 2 - (ph > 0 and ph + 1 or 0))
    b.power:SetHeight(math.max(1, ph))
    b.power:SetShown(ph > 0)
    b.floor = ph > 0 and ph + 3 or p.pad
    b.tall = math.max(6, p.height - b.floor - p.name - p.pad - 1)
    b.under = p.height - b.floor - p.line - p.number
    b.ready:SetPoint("BOTTOM", b, "BOTTOM", 0, b.floor)
    Side(b.ready, math.min(p.digits, b.tall))
end

-- The place's sizes. The name and the icons follow when the member is drawn.
function R.Size(b)
    local p = R.px
    b:SetWidth(p.width); b:SetHeight(p.height)
    b.nameText:SetFont(R.FONT, p.name, "OUTLINE")
    b.hp:SetFont(R.FONT, p.number, "OUTLINE")
    b.hp:SetPoint("TOP", b, "TOP", 0, -p.line)
    b.attackers:SetFont(R.FONT, p.number, "OUTLINE")
    b.attackers:SetPoint("TOPLEFT", b, "TOPLEFT", p.pad, -p.line)
    b.aggro:SetWidth(p.pad - 1)
    Side(b.mark, p.name)
    Side(b.crown, p.small)
    Heights(b)
end

-- The name on one line, a raid mark before it: without its realm (a battleground names
-- players "Name-NZ"), cut to the letters that fit, as Cell does.
local function Name(b)
    local p, fs = R.px, b.nameText
    local lead = b.markIndex and p.name + 1 or 0
    local name = string.gsub(b.full or "", "%-.*", "")
    fs:SetPoint("TOP", b, "TOP", math.floor(lead / 2), 1 - p.pad)
    fs:SetText(name)
    while #name > 1 and fs:GetStringWidth() > p.width - 2 * p.pad - lead do
        name = string.sub(name, 1, -2)
        fs:SetText(name)
    end
end

-- Class colour and name. The raid roster knows both for every member;
-- UnitName says "Unknown" until the client has loaded that player, and the
-- player cache knows the class of a party member out of range.
function R.Identity(b)
    local class = b.class or select(2, UnitClass(b.unit))
    if not class and b.name then class = select(2, C_PlayerCache.GetPlayerInfoByName(b.name)) end
    Paint(b.health, class and C_ClassColor.GetClassColor(class) or GREEN, TONE)
    b.full = b.name
    if not b.full or b.full == UNKNOWNOBJECT then b.full = UnitName(b.unit) end
    Name(b)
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

-- The number shows while no icon needs its room (R.Place says so), a state always; a
-- ready check's mark takes the place of both.
function R.Number(b)
    local on = not b.readyMark and (b.state ~= nil or b.clear == true)
    if b.numberOn ~= on then b.numberOn = on; b.hp:SetShown(on) end
end

-- Out of range the bars fade into the box, which stays solid, and the name stays
-- readable; dead, a ghost or offline there are no bars and the name is grey.
local function Look(b)
    local bars, rest, shade = b.state and 0 or b.near and 1 or 0.38, b.near and 1 or 0.7, b.state and 0.65 or 1
    if b.bars ~= bars then b.bars = bars; b.health:SetAlpha(bars); b.power:SetAlpha(bars) end
    if b.rest ~= rest then b.rest = rest; b.top:SetAlpha(rest) end
    if b.shade ~= shade then b.shade = shade; b.nameText:SetTextColor(shade, shade, shade) end
end

-- Off, or dead or a ghost with a resurrection on its way (Res; ###
-- UnitHasIncomingResurrection: true from the cast's start to its end), or nil.
local function State(unit)
    if not UnitIsConnected(unit) then return OFF end
    local ghost, dead = UnitIsGhost(unit), UnitIsDead(unit)
    if (ghost or dead) and UnitHasIncomingResurrection(unit) then return RES end
    return ghost and GHOST or dead and DEAD or nil
end

-- `ease`: EASE when the health moved, nil when the member is new on the button.
local function Health(b, ease)
    local unit = b.unit
    local hp, max = UnitHealth(unit), UnitHealthMax(unit)
    Fill(b.health, hp, max, ease)
    HealthText(b, b.state or Shown(hp, max))
    R.Predict(b)
end
function R.Health(b)
    local state = State(b.unit)
    if b.state ~= state then
        b.state = state
        Look(b)
        R.Place(b) -- no icons on the dead
    end
    Health(b, EASE)
end

-- The heals on their way (Heals.lua) past the health, up to full: a lighter
-- stretch of the bar, moved only when its place or width changes.
function R.Predict(b)
    local bar = b.health
    local hp, max = bar.value or 0, bar.max or 0
    local inc = R.here.predict and b.guid and max > 0 and math.min(R.Incoming(b.guid), max - hp) or 0
    local x, width = 0, 0
    if inc > 0 then
        local w = R.px.width - 2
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
local function WantsPower(b, kind)
    local mode = R.here.powerBar
    local want = mode == "ALL" or mode == "MANA" and kind == 0
    if b.powerShown ~= want then b.powerShown = want; Heights(b) end
    return want
end

local function Power(b, kind, ease)
    if not WantsPower(b, kind) then return end
    local max = UnitManaMax(b.unit) -- vanillaforge-ignore: power-polled (on UNIT_POWER_UPDATE)
    Fill(b.power, UnitMana(b.unit), max > 0 and max or 1, ease)
    Paint(b.power, kind == 0 and MANA or ManaBarColor[kind] or MANA, 1)
end
-- `token`: the powerType of UNIT_POWER_UPDATE and UNIT_MAXPOWER. The bar shows the unit's
-- own power, so another one (the player's combo points) changes nothing here.
function R.Power(b, token)
    local kind, shown = UnitPowerType(b.unit)
    if token == shown then Power(b, kind, EASE) end
end
-- A druid's form changes the kind (UNIT_DISPLAYPOWER), and with it the bar and the icons' room.
function R.Form(b)
    Power(b, (UnitPowerType(b.unit)))
    R.Place(b)
end

-- `inRange`: UNIT_IN_RANGE_UPDATE's, or UnitInRange's when the member shows.
function R.Range(b, inRange)
    b.near = inRange or b.me or not R.here.range
    Look(b)
end

function R.Mark(b, index)
    if not R.here.marks then index = nil end
    if b.markIndex == index then return end
    b.markIndex = index
    if index then SetRaidTargetIconTexture(b.mark, index) end
    b.mark:SetShown(index ~= nil)
    Name(b)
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
    R.Number(b)
end

-- `n`: how many enemies in view attack the member, or nil (Grid.lua counts them).
-- The place's Attackers: a red strip, the count in red at the left, or nothing.
function R.Aggro(b, n)
    local mode = R.here.aggro
    local on = mode == "STRIP" and n ~= nil
    if b.aggroOn ~= on then b.aggroOn = on; b.aggro:SetShown(on) end
    Text(b.attackers, mode == "COUNT" and n and NUMBERS[n] or "")
end

-- Your target: the box's edge white, not black (Grid.lua finds it by GUID). The
-- dispel border lies over it while it shows.
function R.Target(b, on)
    on = on and R.here.outline and true or false
    if b.targetOn == on then return end
    b.targetOn = on
    local c = on and 1 or 0
    b:SetBackdropBorderColor(c, c, c)
end

-- `kind`: the dispel type of a debuff you can remove, or nil. The border takes its colour.
function R.Dispel(b, kind)
    local c = R.here.dispel and kind and DebuffTypeColor[kind] or nil
    if b.dispelC == c then return end
    b.dispelC = c
    if c then b.border:SetBackdropBorderColor(c.r, c.g, c.b) end
    b.border:SetShown(c and true or false)
end

-- Everything, when a member takes the button: nothing glides from the last one's values.
-- `aggro`: how many enemies in view attack the member, or nil.
function R.Refresh(b, aggro)
    local unit = b.unit
    b.hpKey = nil -- the Health text choice may have changed
    b.me = UnitIsUnit(unit, "player") and true or false
    b.state = State(unit)
    R.Identity(b)
    Power(b, (UnitPowerType(unit)))
    Health(b)
    R.Range(b, UnitInRange(unit)) -- vanillaforge-ignore: range-poll-ticker (once as a member takes the button)
    R.Mark(b, GetRaidTargetIndex(unit))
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
    Paint(b.health, C_ClassColor.GetClassColor(class), TONE)
    b.full = string.sub(class, 1, 1) .. string.lower(string.sub(class, 2)) .. m
    Name(b)
    local kind = POWER[class] or 0
    if WantsPower(b, kind) then
        Fill(b.power, 2100, 3000)
        Paint(b.power, kind == 0 and MANA or ManaBarColor[kind], 1)
    end
    local state = g == 8 and m == 5 and OFF or SAMPLE[m]
    local hp = state < 0 and 0 or 4000 - state
    b.state = state < 0 and state or nil
    Fill(b.health, hp, 4000)
    b.hpKey = nil -- the Health text choice may have changed
    HealthText(b, b.state or Shown(hp, 4000))
    R.Predict(b)
    b.near = m ~= 5
    Look(b)
    R.Mark(b, m == 1 and g or nil)
    R.Crown(b, g == 1 and m == 1 and 2 or 0)
    R.Ready(b, nil)
    R.Aggro(b, m == 3 and 2 or nil)
    R.SampleAuras(b, m)
end
