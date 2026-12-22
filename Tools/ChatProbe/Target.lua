-- Target.lua (ChatProbe, #165): a secure slash command brought back into the
-- chat box, /fp steps chat target (docs/FOREVER-PROBE.md, section 16).
-- Loads after Audit.lua, and takes its helpers from the namespace.
--
-- On 2026-12-12 the client refused /target, sent with Enter, and named
-- GlassChat (ADDON_ACTION_FORBIDDEN, TargetUnit()). Both lines had been
-- brought back with GlassChat's Up (History.lua, edit:SetText). What it
-- measures, each with /target player (your own character, so nothing else is
-- touched) and whether your target became you or the client refused:
--   16.1  typed: the baseline;
--   16.2  brought back with GlassChat's Up: refused?
--   16.3  typed right after a refused one: does the refusal outlive the send?
--   16.4  typed after sending an emote brought back with Up: does any line
--         GlassChat put in the box leave it tainted for the next one?
--   16.5  Blizzard's own history (Alt+Up), GlassChat's plain arrows on;
--   16.6  the same with them off (SetAltArrowKeyMode back to Blizzard's);
--   16.7  after a /reload, where the native history holds only the lines
--         GlassChat replayed into it (AddHistoryLine from addon code).
-- 16.2 needs a GlassChat from before the fix (#165). Since it, Up never brings
-- /target back: the step ends by hand with nothing recorded, the expected
-- result, and so does 16.7. A recall step says to press Enter only on the exact
-- text, so no older line of the owner's is ever sent.
-- It never logs what anyone said: only which attempt ran or was refused, and
-- the names of the addons the client refused.
-- The owner's arrows setting is saved first and put back at the end
-- (/fp chat targetrestore after a stopped run).

local _, NS = ...
local S = NS.shared
local Probe, say = S.Probe, S.say

local function need()
    local G = S.glassChat()
    if not G then error("GlassChat isn't loaded", 0) end
    return G
end

local function store()
    if type(ChatProbeDB.target) ~= "table" then ChatProbeDB.target = {} end
    return ChatProbeDB.target
end

--------------------------------------------------------------------------------
-- The client's refusals: any addon's is logged, with the addon and function.
-- Only the one an attempt can cause is counted: GlassChat's TargetUnit()
--------------------------------------------------------------------------------

local refusals = 0
local watcher = CreateFrame("Frame")
Probe:RegisterEvents(watcher, { "ADDON_ACTION_FORBIDDEN", "ADDON_ACTION_BLOCKED" })
watcher:SetScript("OnEvent", function(_, event, addon, fn)
    local plain = function(v)
        if issecretvalue and issecretvalue(v) then return "?" end
        return type(v) == "string" and v or "?"
    end
    addon, fn = plain(addon), plain(fn)
    local ours = event == "ADDON_ACTION_FORBIDDEN" and addon == "GlassChat" and fn == "TargetUnit()"
    if ours then refusals = refusals + 1 end
    if type(ChatProbeDB) ~= "table" then return end
    local line = event .. " " .. addon .. " " .. fn
    if ours then store().last = line end
    say("16 refused: " .. line .. (ours and "" or " (not this check's)"))
end)

--------------------------------------------------------------------------------
-- One attempt: the target is first cleared, then it ran (you are the target)
-- or the client refused it
--------------------------------------------------------------------------------

local function targetIsMe()
    local ok, v = pcall(UnitIsUnit, "target", "player")
    return ok and v == true and not (issecretvalue and issecretvalue(v))
end

local pending = {}

local function attempt(key)
    return function()
        local p = pending[key]
        if not p then
            p = { base = refusals, cleared = false }
            pending[key] = p
        end
        if not p.cleared then
            if targetIsMe() then return false, "clear your target first (Escape)" end
            p.cleared, p.base = true, refusals
        end
        local outcome
        if refusals > p.base then outcome = "refused"
        elseif targetIsMe() then outcome = "ran" end
        if not outcome then return false, "waiting for the command" end
        pending[key] = nil
        local t = store()
        t.results = t.results or {}
        t.results[key] = outcome
        say("16 " .. key .. ": " .. outcome .. (outcome == "refused" and (" (" .. tostring(t.last) .. ")") or ""))
        return true, outcome
    end
end

local function outcome(key) return (store().results or {})[key] end

--------------------------------------------------------------------------------
-- The owner's arrows setting: kept once, put back at the end
--------------------------------------------------------------------------------

local function keepOwn()
    local G, t = S.glassChat(), store()
    if not G or t.saved ~= nil then return end
    t.saved = { arrows = rawget(G.db, "plainArrows") }
end

local function restoreOwn()
    local G, t = S.glassChat(), store()
    if not (G and type(t.saved) == "table") then say("16 nothing to put back"); return false end
    local own = t.saved.arrows
    G.Settings.SetPlainArrows(own == nil and G.DEFAULTS.plainArrows or own)
    G.db.plainArrows = own
    t.saved = nil
    say("16 your arrows setting is back")
    return true
end

local function summary()
    local r = store().results or {}
    local keys = { "typed", "recalled", "typedAfterRefusal", "typedAfterRecall", "altUpArrowsOn", "altUpArrowsOff",
        "altUpReplayed" }
    local out = {}
    for _, k in ipairs(keys) do out[#out + 1] = k .. "=" .. tostring(r[k] or "none") end
    local line = table.concat(out, " ")
    say("16 " .. line)
    return line
end

--------------------------------------------------------------------------------
-- The procedure
--------------------------------------------------------------------------------

local ONLY = "Press Enter ONLY if the box shows exactly /target player. Anything else, or nothing: press Escape twice, then Done"
local CLEAR = "Press Escape to clear your target (out of combat, away from others is easiest). "

Probe:Steps("target", {
    title = "GlassChat: /target brought back into the chat box (#165)",
    rev = 2,
    { text = "Saving your arrows setting and turning GlassChat's Up/Down on for the run.", auto = true,
      run = function()
          local G = need()
          keepOwn()
          store().results, store().last = {}, nil
          pending = {}
          G.Settings.SetPlainArrows(true)
          return "arrows were " .. tostring(store().saved and store().saved.arrows)
      end },
    -- 16.1
    { text = CLEAR .. "Then open the chat box, type /target player and press Enter. The step ends by itself.",
      wait = attempt("typed"), timeout = 600,
      check = function() return outcome("typed") == "ran", "a typed /target player ran" end },
    -- 16.2
    { text = CLEAR .. "Open the chat box, press Up once. " .. ONLY .. " (expected since the #165 fix: GlassChat no longer brings it back).",
      wait = attempt("recalled"), timeout = 600 },
    -- 16.3
    { text = CLEAR .. "Open the chat box, TYPE /target player again (no Up) and press Enter.",
      wait = attempt("typedAfterRefusal"), timeout = 600 },
    -- 16.4
    { text = "Open the chat box, type /dance and press Enter. Then open it again, press Up, and press Enter only if the box shows exactly /dance (else Escape). Then Next." },
    { text = CLEAR .. "Open the chat box, TYPE /target player (no Up) and press Enter.",
      wait = attempt("typedAfterRecall"), timeout = 600 },
    -- 16.5
    { text = CLEAR .. "Open the chat box and press Alt+Up (Blizzard's own history) until /target player is back. " .. ONLY .. ".",
      wait = attempt("altUpArrowsOn"), timeout = 600 },
    -- 16.6
    { text = "Turning GlassChat's Up/Down off (Blizzard's arrows back).", auto = true,
      run = function() need().Settings.SetPlainArrows(false); return "arrows off" end },
    { text = CLEAR .. "Open the chat box and press Alt+Up until /target player is back. " .. ONLY .. ".",
      wait = attempt("altUpArrowsOff"), timeout = 600 },
    -- 16.7
    { text = "Press Reload now (or type /reload). Blizzard's own history then holds only the lines GlassChat put back into it.",
      reload = true },
    { text = CLEAR .. "Open the chat box and press Alt+Up until /target player is back. " .. ONLY .. " (expected since the #165 fix: it is no longer replayed).",
      wait = attempt("altUpReplayed"), timeout = 600 },
    { text = "The results, and your arrows setting put back.", auto = true,
      run = function()
          local line = summary()
          restoreOwn()
          return line
      end,
      check = function() return store().saved == nil, "put back" end },
    { text = "That's all. Press Reload now (or type /reload) so the results are saved.", reload = true },
})

Probe:Command("targetrestore", function() restoreOwn() end, "16 put back the arrows setting a stopped target run changed")

NS._test.target = { attempt = attempt, restoreOwn = restoreOwn, summary = summary }
