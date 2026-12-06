-- The RaidFrames pages in ClassicAPI's Settings window (AddOn Options, or /fraid).
-- The first page: what is the same everywhere. Then a page per place (the player,
-- 2026-12-06: "settings per situation, like AutoPVP's page per place"), with its
-- sizes on a Layout page under it. No page scrolls: the list shows about 552
-- pixels, a row is 26 and a heading 45, with 9 between them (ClassicAPI
-- Settings/Blizzard_SettingsList.lua:54, Blizzard_SettingControls.xml:18).
local _, R = ...

local db = RaidFramesDB
local category, pages = nil, {}

local HEALTH = { { "MISSING", "Missing" }, { "PERCENT", "Percent" }, { "NONE", "None" } }
local POWER = { { "MANA", "Mana" }, { "ALL", "All" }, { "NONE", "None" } }
local ATTACKERS = { { "STRIP", "Strip" }, { "COUNT", "Count" }, { "OFF", "None" } }
local KINDS = { { "YOURS", "Yours" }, { "ANYONE", "Dispellable" }, { "ALL", "All" } }
local CORNERS = { { "TOPLEFT", "Top left" }, { "TOPRIGHT", "Top right" }, { "BOTTOMLEFT", "Bottom left" },
    { "BOTTOMRIGHT", "Bottom right" } }
-- The switches each tick dropdown holds: { key, label }.
local SHOW = {
    { "outline", "Target outline" }, { "predict", "Incoming heals" }, { "marks", "Raid marks" },
    { "crown", "Leader crown" }, { "ready", "Ready check" }, { "dispel", "Dispel border" },
    { "hots", "Other HoTs" }, { "range", "Range fade" },
}
local ALSO = {
    { "cc", "Crowd control" }, { "defensives", "Defensives" }, { "missing", "Missing buffs" },
    { "long", "Long buffs" },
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
    local function Dropdown(on, name, label, list)
        return Settings.CreateDropdown(on, Setting(on, name, label), Choices(list))
    end
    local function Slider(on, name, label, low, high, step)
        return Settings.CreateSlider(on, Setting(on, name, label), Numbers(low, high, step))
    end
    local function Choose(name, label, list)
        local setting, options = Ticks(page, "RaidFrames_" .. key .. "_" .. name, label, set, list, defaults)
        Keep(setting)
        local row = Settings.CreateDropdown(page, setting, options)
        row.getSelectionTextFunc = Summary(set, list)
        return row
    end
    local function Switch(name, label, count)
        local init = CreateSettingsCheckboxSliderInitializer(Setting(page, name, label), label, nil,
            Setting(page, count, "Shown"), Numbers(1, 8, 1), "Shown")
        layout:AddInitializer(init)
        return init
    end
    local function Preview(l)
        l:AddInitializer(CreateSettingsButtonInitializer("Preview", "Show",
            function() R.Preview(key) end, "Drag the handle to move it here.", true))
    end

    -- The place's own switch, then its preview and Copy from: no heading, so the page
    -- still fits without scrolling.
    Settings.CreateCheckbox(page, Setting(page, "grid", "Enable"))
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
    Settings.CreateDropdown(page, copy, Choices(others), "Not the spot or Enable.")
    Header(layout, "Frames")
    Choose("show", "Show", SHOW)
    Dropdown(page, "healthText", "Health text", HEALTH)
    Dropdown(page, "powerBar", "Power bar", POWER)
    Dropdown(page, "aggro", "Attackers", ATTACKERS)
    Header(layout, "Auras")
    Switch("buffs", "Your HoTs", "buffMax")
    local debuffs = Switch("debuffs", "Debuffs", "debuffMax")
    Dropdown(page, "debuffKind", "Debuff filter", KINDS)
        :SetParentInitializer(debuffs, function() return set.debuffs end)
    Choose("also", "Extras", ALSO)

    local sub, rows = Settings.RegisterVerticalLayoutSubcategory(page, "Layout")
    Header(rows, "Size")
    Slider(sub, "width", "Width", 40, 120, 1)
    Slider(sub, "height", "Height", 20, 60, 1)
    Slider(sub, "scale", "Scale", 0.5, 2, 0.05)
    Slider(sub, "gap", "Gap", 0, 20, 1)
    Slider(sub, "columns", "Groups per row", 1, 8, 1)
    Slider(sub, "textSize", "Text size", 7, 16, 1)
    Header(rows, "Icons")
    Slider(sub, "buffIcon", "HoT size", 6, 16, 1)
    Dropdown(sub, "buffSpot", "HoT corner", CORNERS)
    Slider(sub, "debuffSize", "Debuff size", 8, 18, 1)
    Dropdown(sub, "debuffSpot", "Debuff corner", CORNERS)
    Preview(rows)
end

SettingsRegistrar:AddRegistrant(function()
    category = Settings.RegisterVerticalLayoutCategory("RaidFrames")
    for _, row in ipairs({
        { "enabled", "Enable" },
        { "minimap", "Minimap button" },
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
