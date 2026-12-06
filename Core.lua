-- RaidFrames: one grid for party and raid, its settings kept per place.
-- Doc headings are ClassicAPI's docs/api; "FrameXML" is the client's own code.
if not CLASSIC_API_VERSION then error("RaidFrames needs ClassicAPI.", 0) end
if not GetNampowerVersion then error("RaidFrames needs NamPower.", 0) end

local _, R = ...
RaidFramesDB = RaidFramesDB or {} -- restored first: LoadSavedVariablesFirst
local db = RaidFramesDB

-- What is the same everywhere.
R.DEFAULTS = { enabled = true, minimap = true, minimapAngle = 23 } -- the button and the angle it was dragged to

-- What each place keeps (the player, 2026-12-06: "settings per situation, like
-- AutoPVP's page per place"). Switches a page shows as ticks are plain booleans here.
-- The aura rules follow Cell's (enderneko/Cell, Defaults): no row of every buff you
-- cast, but your heals over time, and the rest by kind.
local function Defaults(...)
    local d = { grid = true, outline = true, predict = true, marks = true, crown = true, ready = true, dispel = true,
        hots = true, range = true, healthText = "MISSING", powerBar = "MANA", aggro = "STRIP",
        buffs = true, buffMax = 3, debuffs = true, debuffMax = 3, debuffKind = "ALL",
        cc = true, defensives = true, missing = true, long = false,
        width = 58, height = 35, scale = 1.05, gap = 3, columns = 8, textSize = 10,
        buffIcon = 9, buffSpot = "TOPLEFT", debuffSize = 12, debuffSpot = "BOTTOMRIGHT" }
    for _, own in ipairs({ ... }) do
        for key, value in pairs(own) do d[key] = value end
    end
    return d
end
-- In the pages' order. `groups`: how many groups of five the place's preview shows.
local PVP = { buffMax = 2, debuffMax = 2, debuffKind = "ANYONE", missing = false }
R.PLACES = {
    { key = "party", name = "Party", groups = 1, defaults = Defaults() },
    { key = "raid", name = "Raid", groups = 8, defaults = Defaults() },
    { key = "bg", name = "Battlegrounds", groups = 2, defaults = Defaults(PVP) },
    { key = "av", name = "Alterac Valley", groups = 8, defaults = Defaults(PVP, { width = 50, height = 30, columns = 4 }) },
    { key = "arena", name = "Arenas", groups = 1, defaults = Defaults({ missing = false }) },
}

-- 1.4 kept one set of settings: at the first login of 1.5 every place starts from
-- it, so nothing the player set moves. Its aggro switch becomes the strip or none,
-- its two gaps one gap. How many icons show is each place's own from the start (the
-- design of 2026-12-06: two in battlegrounds); every character had 1.4's three.
local OLD = { "healthText", "powerBar", "textSize", "width", "height", "scale", "buffIcon", "debuffSize",
    "buffs", "debuffs", "dispel", "hots" }
if db.places == nil and db.width ~= nil then
    db.places = {}
    for _, place in ipairs(R.PLACES) do
        local t = {}
        for _, key in ipairs(OLD) do t[key] = db[key] end
        if type(db.aggro) == "boolean" then t.aggro = db.aggro and "STRIP" or "OFF" end
        if db.gapX or db.gapY then t.gap = math.max(db.gapX or 0, db.gapY or 0) end
        db.places[place.key] = t
    end
end

-- One sweep clears every saved key nothing owns (KNOWN_PATTERNS KP-64): 1.4's flat
-- keys go once they are copied. `keep`: the one table key the defaults do not name.
local function Fill(t, defaults, keep)
    for key in pairs(t) do
        if defaults[key] == nil and key ~= keep then t[key] = nil end
    end
    for key, value in pairs(defaults) do
        if type(t[key]) ~= type(value) then t[key] = value end
    end
end
Fill(db, R.DEFAULTS, "places")
if type(db.places) ~= "table" then db.places = {} end
local known = {}
for _, place in ipairs(R.PLACES) do known[place.key] = true end
for key in pairs(db.places) do
    if not known[key] then db.places[key] = nil end
end
for _, place in ipairs(R.PLACES) do
    local t = db.places[place.key]
    if type(t) ~= "table" then t = {}; db.places[place.key] = t end
    Fill(t, place.defaults, "at") -- at: the grid's spot here, { x, y } from UIParent's bottom left
    if type(t.at) ~= "table" then t.at = nil end
end

-- The settings in use: the place you are in, or the one being previewed (Grid.lua picks).
R.place, R.here = "party", db.places.party
function R.Use(key) R.place, R.here = key, db.places[key] end

-- What a page row runs when its value changes: R.apply[key](place).
R.apply = {}

-- A font string's text, written only when it changes.
function R.Text(fs, text)
    if fs.written ~= text then fs.written = text; fs:SetText(text) end
end
