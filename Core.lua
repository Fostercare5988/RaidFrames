-- RaidFrames: one grid for party and raid.
-- Doc headings are ClassicAPI's docs/API.md; "FrameXML" is the client's own code.
if not CLASSIC_API_VERSION then error("RaidFrames needs ClassicAPI.", 0) end
if not GetNampowerVersion then error("RaidFrames needs NamPower.", 0) end

local _, R = ...
RaidFramesDB = RaidFramesDB or {} -- restored first: LoadSavedVariablesFirst
local db = RaidFramesDB

-- The page's rows, filled in here: the grid starts before the Settings window
-- registers the page. 1.1.0 is the clean grid (the user's choice, 2026-11-29):
-- up to three of your own buffs and three debuffs, a thin bar for mana only.
R.DEFAULTS = { enabled = true, aggro = true, hots = true, dispel = true, buffs = true, debuffs = true,
    healthText = "MISSING", powerBar = "MANA", textSize = 10,
    width = 58, height = 35, scale = 1.05, gapX = 2, gapY = 3,
    buffMax = 3, buffIcon = 9, debuffMax = 3, debuffSize = 12,
    minimap = true, minimapAngle = 23 } -- 1.2.0: the minimap button and the angle it was dragged to
-- One sweep clears every saved key nothing owns (KNOWN_PATTERNS KP-64); so 1.0's
-- buffCount, debuffCount and buffSize go, and the clean grid's numbers apply.
for key in pairs(db) do
    if R.DEFAULTS[key] == nil then db[key] = nil end
end
for key, value in pairs(R.DEFAULTS) do
    if type(db[key]) ~= type(value) then db[key] = value end
end

-- What a page row runs when its value changes: R.apply[key]().
R.apply = {}

-- A font string's text, written only when it changes.
function R.Text(fs, text)
    if fs.written ~= text then fs.written = text; fs:SetText(text) end
end
