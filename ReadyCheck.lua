-- Ready check: a mark on each member while one runs, as Grid2 and the client's
-- own grid show it. It starts with READY_CHECK for the members (UIParent.lua 584)
-- and with DoReadyCheck for the one who asks. Each answer is the client's own
-- message to the raid (Blizzard_RaidUI.xml 722-743: TW_RF "Name;Ready" or
-- "Name;NotReady"); yours is your click (ConfirmReadyCheck). No answer when the
-- popup gives up (30 s, Blizzard_RaidUI.lua ReadyCheck_OnUpdate) is not ready;
-- the marks go 5 s after the check ends.
local _, R = ...

local PATH = "Interface\\FrameXML\\LFT\\images\\readycheck-" -- the client's own (Turtle_GroupUI.lua 207)
local READY, NOT, WAIT = PATH .. "ready", PATH .. "notready", PATH .. "waiting"
local frame = CreateFrame("Frame")
local answers, asking, check, asker = {}, false, 0, nil -- name -> mark; a check runs; its number; who asked

function R.Answer(name) return name and answers[name] end

local function Draw(b) R.Ready(b, R.Answer(b.name)) end

local function Hide(n)
    if n ~= check then return end
    table.wipe(answers)
    R.EachMember(Draw)
end

local function Finish(n)
    if n ~= check or not asking then return end
    asking = false
    frame:UnregisterEvent("CHAT_MSG_ADDON")
    for name, mark in pairs(answers) do
        if mark == WAIT then answers[name] = NOT end
    end
    R.EachMember(Draw)
    C_Timer.After(5, function() Hide(n) end)
end

local function Ask(b)
    if not b.name then return end
    local mark = WAIT
    if b.name == asker or not asker and b.rank == 2 then mark = READY
    elseif not b.online then mark = NOT end
    answers[b.name] = mark
    Draw(b)
end

-- `who`: your name when you asked; nil for the leader's check.
local function Start(who)
    if asking then return end
    check, asking, asker = check + 1, true, who
    local n = check
    table.wipe(answers)
    R.EachMember(Ask)
    frame:RegisterEvent("CHAT_MSG_ADDON")
    C_Timer.After(30, function() Finish(n) end)
end

local function Answer(name, mark)
    if not asking or not answers[name] then return end
    answers[name] = mark
    R.EachMember(Draw)
    for _, m in pairs(answers) do
        if m == WAIT then return end
    end
    Finish(check)
end

frame:SetScript("OnEvent", function(_, e, prefix, message)
    if e == "READY_CHECK" then return Start() end
    if prefix ~= "TW_RF" then return end
    local name, state = string.match(message, "^(.+);(%a+)$")
    if name then Answer(name, state == "Ready" and READY or NOT) end
end)

hooksecurefunc("DoReadyCheck", function()
    if GetNumRaidMembers() > 0 and (IsRaidLeader() or IsRaidOfficer()) then Start(UnitName("player")) end
end)
hooksecurefunc("ConfirmReadyCheck", function(ready) Answer(UnitName("player"), ready and READY or NOT) end)

-- Grid.lua: listening while the grid shows a group.
function R.ReadyListen(on)
    if on then return frame:RegisterEvent("READY_CHECK") end
    frame:UnregisterAllEvents()
    check, asking = check + 1, false
    table.wipe(answers)
end
