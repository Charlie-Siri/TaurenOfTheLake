-- Core: namespace, saved variables, event dispatch, shared helpers, slash commands.
local addonName, ns = ...

TaurenOfTheLake = ns   -- for /dump and macros
ns.name = addonName
ns.title = "Tauren of the Lake"
local log = ns.Logger("Core")

-- What counts as a request (see R.IsTrigger in Reply.lua). Chat lines are lower-cased and their punctuation
-- dropped, then split into words. Words of 5+ letters also match with one typo ("wisdon", "wsidom", "wisdoms").
ns.ASK_WORDS = { "wisdom", "proverb" }   -- a request names one of these...
ns.CALL_WORDS = { "lake", "totl" }       -- ...and, outside whispers, also calls the lake (or your character's name)
ns.THANKS_WORDS = { "thanks", "thank", "thx", "thnx", "thanx", "ty", "tyvm", "tysm", "thankyou" }  -- "thanks for the wisdom" is not a new request
ns.MAX_WORDS = { whisper = 12, public = 15 }   -- longer lines are conversation, not a request
ns.GREETING = 'Hello, I am your Tauren of the Lake. Feel free to ask for my wisdom at any moment. '
    .. 'Just reply with "Give me your wisdom".'
ns.DEFAULT_PREFIX = "The Tauren of the Lake speaks: "
ns.KINDS = { "say", "yell", "party", "raid", "instance", "guild", "officer", "whisper", "channel" }

local DB_DEFAULTS = {
    version = 1,
    settings = {
        enabled = true,
        cooldown = 8,                  -- seconds between two answers, so a spammer can't get you muted
        prefix = ns.DEFAULT_PREFIX,    -- put before every quote ("" for none)
        channels = { say = true, yell = true, party = true, raid = true, instance = true, guild = true,
            officer = true, whisper = true, channel = true },
        point = { "TOP", "TOP", 0, -140 },
    },
    deck = {}, deckPos = 0, deckSize = 0,   -- shuffled quote order: no repeats until every quote was used
    stats = { answers = 0, asked = 0 },
}

local function ApplyDefaults(target, defaults)
    for k, v in pairs(defaults) do
        if target[k] == nil then
            if type(v) == "table" then target[k] = {}; ApplyDefaults(target[k], v) else target[k] = v end
        elseif type(v) == "table" and type(target[k]) == "table" then
            ApplyDefaults(target[k], v)
        end
    end
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
local eventFrame = CreateFrame("Frame")
local handlers = {}

-- Register a handler. Unknown or forbidden events (API differences between clients) are logged and skipped.
function ns.On(event, fn)
    if not handlers[event] then
        local ok, err = pcall(eventFrame.RegisterEvent, eventFrame, event)
        if not ok then
            log.warn("Event %s not available on this client, handler skipped: %s", event, tostring(err))
            return false
        end
        handlers[event] = {}
    end
    table.insert(handlers[event], fn)
    return true
end

eventFrame:SetScript("OnEvent", function(_, event, ...)
    local list = handlers[event]
    if not list then return end
    for i = 1, #list do ns.SafeCall("Event:" .. event, list[i], event, ...) end
end)

---------------------------------------------------------------------------
-- Helpers
---------------------------------------------------------------------------
local function StripColors(text) return (tostring(text):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
ns.StripColors = StripColors

function ns.Print(msg, ...)
    if select("#", ...) > 0 then msg = msg:format(...) end
    print("|cff4fb0e0Tauren of the Lake|r: " .. msg)
    log.info("Chat: %s", StripColors(msg))
end

function ns.After(delay, label, fn) C_Timer.After(delay, function() ns.SafeCall(label, fn) end) end

-- Secret values: recent clients can hand addons chat text Lua can't read (in some instances). Treat as unknown.
function ns.IsSecret(v) return issecretvalue ~= nil and issecretvalue(v) == true end

-- "Name-Realm" -> "name"
function ns.ShortName(name)
    if type(name) ~= "string" or ns.IsSecret(name) then return "" end
    return (name:match("^[^-]+") or name):lower()
end

function ns.IsMe(name) return ns.ShortName(name) == ns.ShortName(UnitName("player")) end

---------------------------------------------------------------------------
-- Loading
---------------------------------------------------------------------------
local listeners = {}
function ns.Listen(msg, fn) listeners[msg] = listeners[msg] or {}; table.insert(listeners[msg], fn) end
function ns.Fire(msg, ...)
    for _, fn in ipairs(listeners[msg] or {}) do ns.SafeCall("Msg:" .. msg, fn, ...) end
end

ns.On("ADDON_LOADED", function(_, name)
    if name ~= addonName then return end
    ns.InitLog()
    TaurenOfTheLakeDB = TaurenOfTheLakeDB or {}
    ApplyDefaults(TaurenOfTheLakeDB, DB_DEFAULTS)
    ns.db = TaurenOfTheLakeDB
    local s = ns.db.settings
    log.info("Loaded %s %s: %d quotes, enabled %s, cooldown %ds, client %s", addonName,
        tostring(C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata(addonName, "Version") or "?"),
        #ns.Quotes, tostring(s.enabled), s.cooldown, tostring((select(1, GetBuildInfo()))))
    ns.Fire("LOADED")
end)

---------------------------------------------------------------------------
-- Slash commands
---------------------------------------------------------------------------
local function OnOff(v) return v and "on" or "off" end
local function ChannelList()
    local parts = {}
    for _, k in ipairs(ns.KINDS) do
        parts[#parts + 1] = (ns.db.settings.channels[k] and "|cff40ff40" or "|cff808080") .. k .. "|r"
    end
    return table.concat(parts, " ")
end

local function Status()
    local s, db = ns.db.settings, ns.db
    ns.Print("%s. %d quotes (%d used this round). Answered %d of %d requests.",
        s.enabled and "|cff40ff40Listening|r" or "|cffff4040Off|r", #ns.Quotes, db.deckPos, db.stats.answers, db.stats.asked)
    print(("  Channels: %s"):format(ChannelList()))
    print(("  Cooldown: %d s. Prefix: %s"):format(s.cooldown, s.prefix == "" and "(none)" or ('"' .. s.prefix .. '"')))
    if ns.Reply.pending then print("  Waiting for your click to answer in " .. ns.Reply.pending.label .. " (/tol speak).") end
    print("  /tol help for commands.")
end

SLASH_TAURENOFTHELAKE1, SLASH_TAURENOFTHELAKE2 = "/tol", "/taurenofthelake"
SlashCmdList.TAURENOFTHELAKE = function(msg)
    ns.SafeCall("Slash", function()
        local cmd, rest = (msg or ""):match("^%s*(%S*)%s*(.-)%s*$")
        cmd = cmd:lower()
        local s = ns.db.settings
        log.info("Command: /tol %s", msg or "")
        if cmd == "" or cmd == "status" then
            Status()
        elseif cmd == "help" then
            ns.Print("Ask for \"wisdom\" and name the lake (\"Oh Tauren of the Lake, give me your wisdom\", \"lake, wisdom pls\")"
                .. " to get a quote back in the same channel. In a whisper to you, \"wisdom\" alone is enough.")
            for _, line in ipairs({
                "/tol - status",
                ("/tol on|off - listen for requests (now %s)"):format(OnOff(s.enabled)),
                "/tol greet - whisper your target how to ask you for wisdom",
                "/tol test - show a quote to you only",
                "/tol speak - send the answer that is waiting for a click (/say, /yell, numbered channels)",
                "/tol channel <name> on|off - " .. table.concat(ns.KINDS, ", "),
                ("/tol cooldown <0-120> - seconds between two answers (now %d)"):format(s.cooldown),
                "/tol prefix <text>|off|default - text before every quote",
                "/tol log [n] | level <debug|info|warn|error> | echo | clear",
            }) do print("  " .. line) end
        elseif cmd == "on" or cmd == "off" then
            s.enabled = cmd == "on"
            ns.Print("Listening for requests: %s.", OnOff(s.enabled))
        elseif cmd == "greet" or cmd == "hello" then
            ns.Reply.Greet()
        elseif cmd == "test" then
            ns.Reply.Preview()
        elseif cmd == "speak" then
            ns.Reply.SpeakPending()
        elseif cmd == "channel" or cmd == "channels" then
            local kind, value = rest:lower():match("^(%S*)%s*(%S*)$")
            if s.channels[kind] ~= nil then
                s.channels[kind] = value == "on" or (value == "" and not s.channels[kind])
                ns.Print("Answer in %s: %s.", kind, OnOff(s.channels[kind]))
            else
                ns.Print("Channels: %s. Use /tol channel <name> on|off.", ChannelList())
            end
        elseif cmd == "cooldown" then
            local n = tonumber(rest)
            if n and n >= 0 and n <= 120 then s.cooldown = n; ns.Print("At most one answer every %d s.", n)
            else ns.Print("Use /tol cooldown <0-120> (now %d s).", s.cooldown) end
        elseif cmd == "prefix" then
            if rest == "" then ns.Print("Prefix: \"%s\". Use /tol prefix <text>, off or default.", s.prefix)
            elseif rest:lower() == "off" then s.prefix = ""; ns.Print("No prefix: quotes are sent as they are.")
            elseif rest:lower() == "default" then s.prefix = ns.DEFAULT_PREFIX; ns.Print("Prefix: \"%s\".", s.prefix)
            else s.prefix = rest .. " "; ns.Print("Prefix: \"%s\".", s.prefix) end
        elseif cmd == "log" then
            ns.LogCommand(rest)
        else
            ns.Print("Unknown command. /tol help")
        end
    end)
end
