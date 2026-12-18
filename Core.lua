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
        buffIcon = 9, debuffSize = 12 }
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

-- One sweep clears every saved key nothing owns (KNOWN_PATTERNS KP-64). `keep`: the one
-- table key the defaults do not name.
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
-- And R.px, its sizes in screen pixels: at the scale `one` a unit of the grid is a pixel,
-- so every edge is one sharp pixel whatever the UI scale (System.md, GetPhysicalScreenSize).
R.px = {}
function R.Use(key)
    R.place, R.here = key, db.places[key]
    local s, p = R.here, R.px
    local _, screen = GetPhysicalScreenSize()
    p.one = 768 / screen / UIParent:GetEffectiveScale()
    local function Pixels(size) return math.floor(size * s.scale / p.one + 0.5) end
    p.width, p.height, p.gap = Pixels(s.width), Pixels(s.height), Pixels(s.gap)
    p.pad = math.max(2, Pixels(2)) -- from a box's edge to what is in it
    p.name, p.number = Pixels(s.textSize), Pixels(s.textSize - 1)
    p.line = p.name + 2 * p.pad - 2 -- from the box's top to the number: the name, a gap over it and one under it
    p.buff, p.debuff, p.small = Pixels(s.buffIcon), Pixels(s.debuffSize) + 2, Pixels(8) -- their edges in them
    p.digits = Pixels(14) -- the smallest icon with room for a countdown
end
R.Use("party")

-- What a page row runs when its value changes: R.apply[key](place).
R.apply = {}

-- A font string's text, written only when it changes.
function R.Text(fs, text)
    if fs.written ~= text then fs.written = text; fs:SetText(text) end
end
