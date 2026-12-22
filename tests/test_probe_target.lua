-- ChatProbe's /target procedure (/fp steps chat target, #165): walked end to
-- end on the real GlassChat. Each attempt waits for a cleared target, then
-- records "ran" (you became the target) or "refused" (the client fired
-- ADDON_ACTION_FORBIDDEN), and the owner's arrows setting comes back at the
-- end, also after a stopped run (/fp chat targetrestore). Needs a ForeverProbe
-- checkout ($FOREVERPROBE, else ..\ForeverProbe).
dofile("tests/wow_stubs.lua")
dofile("tests/harness.lua")

-- Beyond the shared stub, in the 71346 dump. The target is you or nobody.
local me = false
rawset(_G, "UnitIsUnit", function(a, b) return a == "target" and b == "player" and me end)
local clock = 1759500000
rawset(_G, "time", function() clock = clock + 1; return clock end)

local GC = loadAddon({ db = { plainArrows = false } })   -- the owner turned GlassChat's arrows off
local FP = loadForeverProbe()
local S = FP.Steps
ChatProbeDB = nil
local ns = {}
for _, file in ipairs({ "ChatProbe.lua", "Audit.lua", "Target.lua" }) do
    assert(loadfile("Tools/ChatProbe/" .. file))("ChatProbe", ns)
end
WoW.fire("ADDON_LOADED", "ChatProbe")
local function fp(msg) SlashCmdList.FOREVERPROBE(msg) end
local function settle() for _ = 1, 3 do WoW.tick(2) end end
local function logHas(pattern)
    for _, line in ipairs(ChatProbeDB.log) do if line:find(pattern, 1, true) then return true end end
    return false
end
WoW.stack = "[Interface/AddOns/ChatProbe/Target.lua]:1: in function <Interface/AddOns/ChatProbe/Target.lua:1>\n"

fp("steps chat target")
local rec = ForeverProbeDB.steps.records["ChatProbe/target"]
local steps = FP.procedures["ChatProbe/target"].steps
check(rec and rec.status == "active", "/fp steps chat target starts the procedure")
eq(ChatProbeDB.target.saved.arrows, false, "the owner's arrows setting is kept to put back")
eq(GC.db.plainArrows, true, "  and GlassChat's Up/Down is on for the run")

-- What the client does with each attempt, in this walk.
local PLAN = { typed = "ran", recalled = "refused", typedAfterRefusal = "ran", typedAfterRecall = "refused",
    altUpArrowsOn = "none", altUpArrowsOff = "ran", altUpReplayed = "refused" }
local ORDER = { "typed", "recalled", "typedAfterRefusal", "typedAfterRecall", "altUpArrowsOn", "altUpArrowsOff",
    "altUpReplayed" }
local n, seen, reloads = 0, {}, 0
while rec.status == "active" do
    local i = rec.at
    local step = steps[i]
    if seen[i] then error("stuck at step " .. i .. ": " .. tostring(rec.results[i] and rec.results[i].lastError)) end
    seen[i] = true
    if step.reload == true then
        reloads = reloads + 1
        if reloads == 2 then break end
        S.Next()
    elseif step.auto then
        -- ran on arrival
    elseif step.wait then
        n = n + 1
        local key = ORDER[n]
        -- Still targeting yourself from the last attempt: the step waits.
        S.Poll()
        check(rec.at == i, key .. ": waits while you are still the target")
        me = false; S.Poll()
        -- Another addon's refusal, or another action of ours, isn't this attempt's.
        WoW.fire("ADDON_ACTION_FORBIDDEN", "OtherAddon", "TargetUnit()"); S.Poll()
        WoW.fire("ADDON_ACTION_FORBIDDEN", "GlassChat", "CopyToClipboard()"); S.Poll()
        WoW.fire("ADDON_ACTION_BLOCKED", "OtherAddon", "Frame:Show()"); S.Poll()
        check(rec.at == i, key .. ": an unrelated refusal doesn't end the step")
        if PLAN[key] == "ran" then me = true; S.Poll()
        elseif PLAN[key] == "refused" then
            WoW.fire("ADDON_ACTION_FORBIDDEN", "GlassChat", "TargetUnit()"); S.Poll()
        else S.Next() end   -- Alt+Up brought nothing back: Done by hand
        check(rec.at ~= i, key .. ": the step ended")
    else
        S.Next()
    end
    settle()
    if step.check then eq(rec.results[i].check, "PASS", i .. ": " .. step.text:sub(1, 50)) end
end
eq(reloads, 2, "the walk went through the mid-run reload to the last one")
eq(n, #ORDER, "every attempt was walked")

local R = ChatProbeDB.target.results
for _, key in ipairs(ORDER) do
    eq(R[key], PLAN[key] ~= "none" and PLAN[key] or nil, "16: " .. key .. " recorded as " .. PLAN[key])
end
check(logHas("16 recalled: refused (ADDON_ACTION_FORBIDDEN GlassChat TargetUnit())"), "  the refusal is logged with the addon")
check(logHas("16 refused: ADDON_ACTION_FORBIDDEN OtherAddon TargetUnit() (not this check's)"), "  an unrelated one is still logged")
for _, step in ipairs(steps) do
    if step.wait and step.text:find("Up", 1, true) and not step.text:find("no Up", 1, true) then
        check(step.text:find("Press Enter ONLY if the box shows exactly /target player", 1, true),
            "a recall step sends only the exact command: " .. step.text:sub(75, 120))
    end
end
check(logHas("16 typed=ran recalled=refused"), "  and the summary")
eq(rawget(GC.db, "plainArrows"), false, "the owner's arrows setting is back")
eq(ChatProbeDB.target.saved, nil, "  and the kept value cleared")

-- A stopped run: /fp chat targetrestore puts the setting back, once.
fp("steps chat target")
fp("steps stop")
eq(GC.db.plainArrows, true, "a stopped run leaves the arrows on")
fp("chat targetrestore")
eq(rawget(GC.db, "plainArrows"), false, "/fp chat targetrestore puts them back")
fp("chat targetrestore")
check(logHas("16 nothing to put back"), "  a second restore has nothing to do")

local chat = 0
for _, line in ipairs(WoW.chat) do if line:find("^16") then chat = chat + 1 end end
eq(chat, 0, "the probe's own lines never go to chat")

done("test_probe_target")
