-- The RaidFrames pages in ClassicAPI's Settings window (AddOn Options, or
-- /fraid): what each member shows, in play order, and a Layout page for the sizes.
local _, R = ...
if not R.apply then return end

local db = RaidFramesDB
local category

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

-- In play order: a section header, then its rows. A row is { key, name, tip }, a
-- slider with low, high, step, a dropdown with `choices`.
local MAIN = {
    "On each member",
    { "healthText", "Health text", "What shows under the name.", choices = HEALTH },
    { "powerBar", "Power bar", "Who has a thin power bar under the health.", choices = POWER },
    { "dispel", "Dispel border", "The border lights up in the debuff's colour when you can remove it: "
        .. "Magic blue, Curse purple, Poison green, Disease brown." },
    { "aggro", "Aggro strip", "A red strip on the left of a member an enemy in view attacks: your target's "
        .. "target, and every enemy nameplate's while nameplates show (V)." },
    { "hots", "Others' heals over time", "A small icon at the bottom left: a heal over time or a shield "
        .. "someone else put on the member." },
}
local MINIMAP = {
    "Minimap",
    { "minimap", "Minimap button", "A button on the minimap: click it for the grid, the previews and a ready check; "
        .. "right-click it for this page." },
}
local LAYOUT = {
    "Size",
    { "width", "Width", "How wide each member is.", 40, 120, 1 },
    { "height", "Height", "How tall each member is.", 20, 60, 1 },
    { "scale", "Scale", "How large the whole grid is.", 0.5, 2, 0.05 },
    { "gapX", "Gap across", "The space between groups.", 0, 20, 1 },
    { "gapY", "Gap down", "The space between members of a group.", 0, 20, 1 },
    "Text and icons",
    { "textSize", "Text size", "The name; the health text under it is one size smaller.", 7, 16, 1 },
    { "buffIcon", "Buff size", "The icons of your buffs.", 6, 16, 1 },
    { "debuffSize", "Debuff size", "The debuff icons.", 8, 18, 1 },
}

local function Setting(cat, key, name, kind)
    local setting = Settings.RegisterAddOnSetting(cat, "RaidFrames_" .. key, key, db, kind, name, R.DEFAULTS[key])
    setting:SetValueChangedCallback(R.apply[key])
    return setting
end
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

-- The rows of `list` on `cat`; `parent` (the grid's switch, on the same page) greys them.
local function Rows(cat, layout, list, parent)
    for _, row in ipairs(list) do
        if type(row) == "string" then
            layout:AddInitializer(CreateSettingsListSectionHeaderInitializer(row))
        else
            local key, name, tip, low, high, step = row[1], row[2], row[3], row[4], row[5], row[6]
            local init
            if row.choices then
                init = Settings.CreateDropdown(cat, Setting(cat, key, name, Settings.VarType.String), Choices(row.choices), tip)
            elseif low then
                init = Settings.CreateSlider(cat, Setting(cat, key, name, Settings.VarType.Number), Numbers(low, high, step), tip)
            else
                init = Settings.CreateCheckbox(cat, Setting(cat, key, name, Settings.VarType.Boolean), tip)
            end
            if parent then init:SetParentInitializer(parent, function() return db.enabled end) end
        end
    end
end

-- The two previews, on both pages: each shows its samples and the handle to drag the grid.
local function Previews(layout, parent)
    for _, p in ipairs({
        { "party", "Party preview", "Five sample members to set the look by, and a handle to drag the grid. "
            .. "Press again or close this window to end it. The live grid moves with Ctrl+Shift held." },
        { "raid", "Raid preview", "Forty sample members, eight groups of five, with the handle to drag the grid. "
            .. "Press again or close this window to end it." },
    }) do
        local kind = p[1]
        local row = CreateSettingsButtonInitializer(p[2], "Show", function() R.Preview(kind) end, p[3], true)
        if parent then row:SetParentInitializer(parent, function() return db.enabled end) end
        layout:AddInitializer(row)
    end
end

SettingsRegistrar:AddRegistrant(function()
    local layout
    category, layout = Settings.RegisterVerticalLayoutCategory("RaidFrames")
    local enabled = Settings.CreateCheckbox(category, Setting(category, "enabled", "Use the grid", Settings.VarType.Boolean),
        "One grid for party and raid, in place of the party frames and the game's group frames.")
    Previews(layout, enabled)
    Rows(category, layout, MAIN, enabled)
    -- A switch and its number on one row (the window greys the number while the switch is off).
    for _, row in ipairs({
        { "buffs", "Your buffs", "The buffs you cast, along the top: your heals over time and shields first.",
            "buffMax", "How many of your buffs show at most." },
        { "debuffs", "Debuffs", "Along the bottom, the ones you can remove first; +N counts the rest.",
            "debuffMax", "How many debuffs show at most." },
    }) do
        local init = CreateSettingsCheckboxSliderInitializer(
            Setting(category, row[1], row[2], Settings.VarType.Boolean), row[2], row[3],
            Setting(category, row[4], "Shown", Settings.VarType.Number), Numbers(1, 8, 1), "Shown", row[5])
        init:SetParentInitializer(enabled, function() return db.enabled end)
        layout:AddInitializer(init)
    end
    Rows(category, layout, MINIMAP)
    Settings.RegisterAddOnCategory(category)

    -- The sizes. No switch of the main page greys these: a row greys only with a switch on its own page.
    local sub, rows = Settings.RegisterVerticalLayoutSubcategory(category, "Layout")
    Previews(rows)
    Rows(sub, rows, LAYOUT)
end)

function R.OpenPage()
    if category then Settings.OpenToCategory(category:GetID()) end
end

SLASH_RAIDFRAMES1, SLASH_RAIDFRAMES2 = "/fraid", "/raidframes"
SlashCmdList.RAIDFRAMES = R.OpenPage
