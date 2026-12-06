-- The RaidFrames pages in ClassicAPI's Settings window (AddOn Options, or /fraid).
-- The first page: what is the same everywhere. Then a page per place (the player,
-- 2026-12-06: "settings per situation, like AutoPVP's page per place"), with its
-- sizes on a Layout page under it. No page scrolls: the list shows about 552
-- pixels, a row is 26 and a heading 45, with 9 between them (ClassicAPI
-- Settings/Blizzard_SettingsList.lua:54, Blizzard_SettingControls.xml:18).
local _, R = ...

local db = RaidFramesDB
local category, pages = nil, {}

local HEALTH = {
    { "MISSING", "Missing", "-1.2K: the health a member is missing." },
    { "PERCENT", "Percent", "85%: the health a member has left." },
    { "NONE", "None", "Only Dead, Ghost and Off." },
}
local POWER = {
    { "MANA", "Mana users", "A thin mana bar on priests, mages, druids and the rest; none on warriors and rogues." },
    { "ALL", "Everyone", "Mana, rage and energy." },
    { "NONE", "None", "No power bars: health takes the room." },
}
local ATTACKERS = {
    { "STRIP", "Strip", "A red strip on the left of a member an enemy attacks." },
    { "COUNT", "Count", "How many enemies attack the member, in red on the left." },
    { "OFF", "None" },
}
local KINDS = {
    { "YOURS", "Removable by you", "Only the debuffs you can remove." },
    { "ANYONE", "Removable by anyone", "Magic, curses, poisons and diseases." },
    { "ALL", "All", "Every debuff; the ones you can remove first." },
}
local CORNERS = { { "TOPLEFT", "Top left" }, { "TOPRIGHT", "Top right" }, { "BOTTOMLEFT", "Bottom left" },
    { "BOTTOMRIGHT", "Bottom right" } }
-- The switches each tick dropdown holds: { key, label, tooltip }.
local SHOW = {
    { "outline", "Your target's outline", "A white edge on the member you target." },
    { "predict", "Heals on the way", "A light stretch past the health while someone casts a heal at the member." },
    { "marks", "Raid marks" }, { "crown", "Leader crown" },
    { "ready", "Ready check", "A tick, cross or question mark while a ready check runs." },
    { "dispel", "Dispel border", "The border in the debuff's colour when you can remove it." },
    { "hots", "Others' heals over time", "A small icon at the bottom left: a heal over time or a shield someone else cast." },
    { "range", "Range fade", "Members out of range are dimmed." },
}
local ALSO = {
    { "cc", "Crowd control", "Polymorph, fear, stuns and the like, large in the centre. Slows stay small." },
    { "defensives", "Big defensives", "Shield Wall, Divine Shield, Ice Block and the like, in a free corner." },
    { "missing", "Missing buffs", "Out of combat, a faded icon of your buff on a member without it, when at least "
        .. "half the group has it." },
    { "long", "Your long buffs", "Fortitude, Mark of the Wild, blessings and the rest of your buffs, after your "
        .. "heals over time." },
}

local function Numbers(low, high, step)
    local options = Settings.CreateSliderOptions(low, high, step)
    options:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right)
    return options
end
local function Choices(list)
    return function()
        local container = Settings.CreateControlTextContainer()
        for _, c in ipairs(list) do container:Add(c[1], c[2], c[3]) end
        return container:GetData()
    end
end

-- A dropdown of ticks over switches of `t`. The window keeps it as one number, a bit
-- for each option, value 1 the first (ClassicAPI Settings/Blizzard_Settings.lua:545);
-- the number is made from the switches whenever it is read, so each stays a plain
-- true or false in the saved table.
local BIT = { 1, 2, 4, 8, 16, 32, 64, 128 }
local function Ticks(page, variable, label, t, list, defaults)
    local options, default = Settings.CreateControlTextContainer(), 0
    for i, o in ipairs(list) do
        options:AddCheckbox(i, o[2], o[3])
        if defaults[o[1]] then default = default + BIT[i] end
    end
    local setting = Settings.RegisterProxySetting(page, variable, Settings.VarType.Number, label, default,
        function()
            local n = 0
            for i, o in ipairs(list) do if t[o[1]] then n = n + BIT[i] end end
            return n
        end,
        function(n)
            for i, o in ipairs(list) do t[o[1]] = math.floor(n / BIT[i]) % 2 == 1 end
        end)
    local data = options:GetData()
    return setting, function() return data end
end
-- Its text: All, None, all but the few left out, or the few ticked.
local function Summary(t, list)
    return function()
        local on, off = {}, {}
        for _, o in ipairs(list) do
            if t[o[1]] then on[#on + 1] = o[2] else off[#off + 1] = o[2] end
        end
        if #off == 0 then return "All" end
        if #on == 0 then return "None" end
        if #off < #on then return "All but " .. table.concat(off, ", ") end
        return table.concat(on, ", ")
    end
end

-- A place's page and its Layout page.
local function Page(place)
    local key, set, defaults = place.key, db.places[place.key], place.defaults
    local page, layout = Settings.RegisterVerticalLayoutSubcategory(category, place.name)
    pages[key] = page
    local settings = {} -- every setting of this place, for Copy from
    local function Changed() R.Changed(key) end
    local function Keep(setting)
        setting:SetValueChangedCallback(Changed)
        settings[#settings + 1] = setting
        return setting
    end
    local function Setting(on, name, label)
        local v = defaults[name]
        local kind = type(v) == "boolean" and Settings.VarType.Boolean
            or type(v) == "number" and Settings.VarType.Number or Settings.VarType.String
        return Keep(Settings.RegisterAddOnSetting(on, "RaidFrames_" .. key .. "_" .. name, name, set, kind, label, v))
    end
    local function Header(l, text) l:AddInitializer(CreateSettingsListSectionHeaderInitializer(text)) end
    local function Dropdown(on, name, label, list, tip)
        return Settings.CreateDropdown(on, Setting(on, name, label), Choices(list), tip)
    end
    local function Slider(on, name, label, low, high, step, tip)
        return Settings.CreateSlider(on, Setting(on, name, label), Numbers(low, high, step), tip)
    end
    local function Choose(name, label, list, tip)
        local setting, options = Ticks(page, "RaidFrames_" .. key .. "_" .. name, label, set, list, defaults)
        Keep(setting)
        local row = Settings.CreateDropdown(page, setting, options, tip)
        row.getSelectionTextFunc = Summary(set, list)
        return row
    end
    local function Switch(name, label, tip, count, countTip)
        local init = CreateSettingsCheckboxSliderInitializer(Setting(page, name, label), label, tip,
            Setting(page, count, "Shown"), Numbers(1, 8, 1), "Shown", countTip)
        layout:AddInitializer(init)
        return init
    end
    local function Preview(l)
        l:AddInitializer(CreateSettingsButtonInitializer("Preview frames", "Preview",
            function() R.Preview(key) end, "This place's members with samples, and a handle to drag the grid "
                .. "where you want it here. Press again or close this window to end it.", true))
    end

    -- The place's own switch, then its preview and Copy from: no heading, so the page
    -- still fits without scrolling.
    Settings.CreateCheckbox(page, Setting(page, "grid", "Use the grid here"), "Off: no grid in this place "
        .. "(the game's party and raid frames stay hidden). The other places keep theirs.")
    Preview(layout)
    -- Copy from: this place takes another's settings, all but its spot and its switch.
    local copied = ""
    local copy = Settings.RegisterProxySetting(page, "RaidFrames_" .. key .. "_copy", Settings.VarType.String,
        "Copy from", "", function() return copied end,
        function(from)
            local source = db.places[from]
            if not source or from == key then return end
            copied = from
            for name, value in pairs(source) do
                if name ~= "at" and name ~= "grid" then set[name] = value end
            end
            R.hold = true
            for _, setting in ipairs(settings) do setting:NotifyUpdate() end
            R.hold = nil
            R.Changed(key)
        end)
    local others = {}
    for _, p in ipairs(R.PLACES) do
        if p.key ~= key then others[#others + 1] = { p.key, p.name } end
    end
    Settings.CreateDropdown(page, copy, Choices(others), "This place takes all of that place's settings and sizes; "
        .. "its spot and Use the grid here stay.")
    Header(layout, "On each member")
    Choose("show", "Show", SHOW, "What each member shows besides the name and health.")
    Dropdown(page, "healthText", "Health text", HEALTH, "What shows under the name.")
    Dropdown(page, "powerBar", "Power bar", POWER, "Who has a thin power bar under the health.")
    Dropdown(page, "aggro", "Attackers", ATTACKERS, "Enemies attacking a member: your target's target, and every "
        .. "enemy nameplate's while nameplates show (V).")
    Header(layout, "Auras")
    Switch("buffs", "Your heals over time", "Your heals over time and shields on each member, with their time.",
        "buffMax", "How many show at most.")
    local debuffs = Switch("debuffs", "Debuffs", "The debuffs on each member; +N counts the rest.",
        "debuffMax", "How many show at most.")
    Dropdown(page, "debuffKind", "Which debuffs", KINDS, "Which debuffs show.")
        :SetParentInitializer(debuffs, function() return set.debuffs end)
    Choose("also", "Also show", ALSO, "More on each member.")

    local sub, rows = Settings.RegisterVerticalLayoutSubcategory(page, "Layout")
    Header(rows, "Size")
    Slider(sub, "width", "Width", 40, 120, 1, "How wide each member is.")
    Slider(sub, "height", "Height", 20, 60, 1, "How tall each member is.")
    Slider(sub, "scale", "Scale", 0.5, 2, 0.05, "How large the whole grid is.")
    Slider(sub, "gap", "Gap", 0, 20, 1, "The space between members and between groups.")
    Slider(sub, "columns", "Groups per row", 1, 8, 1, "How many groups side by side; the rest go in a row below.")
    Header(rows, "Text and icons")
    Slider(sub, "textSize", "Text size", 7, 16, 1, "The name; the health text under it is one size smaller.")
    Slider(sub, "buffIcon", "Heals over time size", 6, 16, 1, "The icons of your heals over time.")
    Dropdown(sub, "buffSpot", "Their corner", CORNERS, "Where your heals over time start.")
    Slider(sub, "debuffSize", "Debuff size", 8, 18, 1, "The debuff icons and the big defensive.")
    Dropdown(sub, "debuffSpot", "Their corner", CORNERS, "Where the debuffs start.")
    Preview(rows)
end

SettingsRegistrar:AddRegistrant(function()
    category = Settings.RegisterVerticalLayoutCategory("RaidFrames")
    for _, row in ipairs({
        { "enabled", "Use the grid", "One grid for party and raid, in place of the party frames and the game's "
            .. "group frames. Each place has its own page below." },
        { "minimap", "Minimap button", "A button on the minimap: click it for the grid, this place's preview and a "
            .. "ready check; right-click it for these pages." },
    }) do
        local setting = Settings.RegisterAddOnSetting(category, "RaidFrames_" .. row[1], row[1], db,
            Settings.VarType.Boolean, row[2], R.DEFAULTS[row[1]])
        setting:SetValueChangedCallback(R.apply[row[1]])
        Settings.CreateCheckbox(category, setting, row[3])
    end
    Settings.RegisterAddOnCategory(category)
    for _, place in ipairs(R.PLACES) do Page(place) end
end)

-- The page of the place you are in.
function R.OpenPage()
    local page = pages[R.place] or category
    if page then Settings.OpenToCategory(page:GetID()) end
end

SLASH_RAIDFRAMES1, SLASH_RAIDFRAMES2 = "/fraid", "/raidframes"
SlashCmdList.RAIDFRAMES = R.OpenPage
