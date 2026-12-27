-- Core: namespace, saved variables, event dispatch, shared helpers, slash commands.
local addonName, ns = ...
local L = ns.L

TaurenOfTheLake = ns   -- for /dump and macros
ns.name = addonName
ns.title = "Tauren of the Lake"
local log = ns.Logger("Core")

-- Languages. A request's words pick the language of the answer ("wisdom" English, "sabiduría" Spanish, "sabedoria"
-- Portuguese), and each language has its own quotes: proverbs and writers of that language, never translations.
ns.LANGS = { "en", "es", "pt" }
ns.LANG = {
    en = {
        name = "English",
        ask = { "wisdom", "proverb" },
        give = { "gimme", "gimmie", "giveme", "give", "gib", "want", "tell", "more", "another" },
        filler = { "me", "i", "you", "u", "your", "ur", "ya", "it", "that", "this", "some", "one", "a", "an", "the", "to",
            "can", "could", "would", "please", "pls", "plz", "plis", "yes", "yeah", "yep", "sure", "ok", "okay", "then", "now",
            "hi", "hello", "hey", "oh", "o", "great", "wise", "tauren", "of", "lake", "totl" },
        greeting = 'Hello, I am your Tauren of the Lake. Feel free to ask for my wisdom at any moment. '
            .. 'Just reply with "Give me your wisdom".',
        prefix = "The Tauren of the Lake speaks: ",
        signatures = { "Tauren proverb", "Tauren of the Lake" },
    },
    es = {
        name = "Spanish",
        ask = { "sabiduria", "proverbio", "refran" },
        give = { "dame", "damela", "damelo", "deme", "das", "dime", "dimela", "dimelo", "manda", "mandame", "quiero",
            "otra", "otro", "mas" },
        filler = { "me", "tu", "su", "la", "lo", "el", "un", "una", "uno", "eso", "esa", "por", "favor", "porfa", "porfavor",
            "porfis", "plis", "pls", "puedes", "si", "sip", "ya", "vale", "dale", "ok", "ahora", "hola", "oh", "gran", "sabio",
            "tauren", "del", "lago", "totl" },
        greeting = 'Hola, soy tu Tauren del Lago. Pídeme sabiduría cuando quieras: solo responde "Dame tu sabiduría".',
        prefix = "El Tauren del Lago dice: ",
        signatures = { "Proverbio tauren", "El Tauren del Lago" },
    },
    pt = {
        name = "Portuguese",
        ask = { "sabedoria", "proverbio", "ditado" },
        give = { "da", "de", "manda", "mande", "diga", "diz", "fala", "fale", "quero", "outra", "outro", "mais" },
        filler = { "me", "a", "o", "tua", "sua", "teu", "seu", "um", "uma", "isso", "essa", "ai", "pra", "mim", "por", "favor",
            "pfv", "pf", "pls", "pode", "voce", "vc", "sim", "ta", "ok", "agora", "oi", "ola", "oh", "grande", "sabio",
            "tauren", "do", "lago", "totl" },
        greeting = 'Olá, eu sou o seu Tauren do Lago. Peça a minha sabedoria quando quiser: é só responder "Me dê sua sabedoria".',
        prefix = "O Tauren do Lago diz: ",
        signatures = { "Provérbio tauren", "O Tauren do Lago" },
    },
}
-- /tol greet <lang> also takes these names.
ns.LANG_ALIASES = { english = "en", eng = "en", ingles = "en", spanish = "es", espanol = "es", esp = "es",
    castellano = "es", portuguese = "pt", portugues = "pt", por = "pt", br = "pt", ptbr = "pt", ["pt-br"] = "pt" }

-- What counts as a request (see R.IsTrigger in Reply.lua). Chat lines are lower-cased, accents and punctuation
-- dropped, then split into words. Words of 5+ letters also match with one typo ("wisdon", "wsidom", "sabiduira").
ns.CALL_WORDS = { "lake", "lago", "totl" }   -- outside whispers a request also calls the lake (or your character's name)
ns.THANKS_WORDS = { "thanks", "thank", "thx", "thnx", "thanx", "ty", "tyvm", "tysm", "thankyou",   -- "thanks for the
    "gracias", "grax", "obrigado", "obrigada", "brigado", "valeu", "vlw" }                       -- wisdom" isn't a request
ns.MAX_WORDS = { whisper = 12, public = 15 }   -- longer lines are conversation, not a request
ns.GREET_WINDOW = 30 * 60   -- seconds after a greeting in which a whispered "gimme" or "dame" is enough
ns.GREETING = ns.LANG.en.greeting
ns.DEFAULT_PREFIX = ns.LANG.en.prefix   -- the setting's default; with it, each language uses its own prefix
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
    decks = {},      -- [lang] = { order = {...}, pos, size }: shuffled quotes, none repeats until all were used
    greeted = {},    -- [short name] = language they were greeted in (breaks ties like "proverbio", es or pt)
    greetedAt = {},  -- [short name] = time() of that greeting (see ns.GREET_WINDOW)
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

-- "en", "es", "pt" from a code or a name ("es", "spanish", "Español"), or nil.
function ns.ParseLang(text)
    local t = ns.Fold(strtrim(text or ""):lower())
    if ns.LANG[t] then return t end
    return ns.LANG_ALIASES[t]
end

-- "en 1758, es 412, pt 390"
function ns.QuoteCounts()
    local parts = {}
    for _, lang in ipairs(ns.LANGS) do parts[#parts + 1] = ("%s %d"):format(lang, #(ns.QuoteSets[lang] or {})) end
    return table.concat(parts, ", ")
end

-- Lower-case accented letters (UTF-8) as plain ones, and drop the Spanish opening marks, so "Sabiduría" and
-- "sabiduria" are the same word. Upper-case accented letters are lowered first.
local FOLD = {
    ["á"] = "a", ["à"] = "a", ["â"] = "a", ["ã"] = "a", ["ä"] = "a", ["é"] = "e", ["ê"] = "e", ["è"] = "e", ["ë"] = "e",
    ["í"] = "i", ["ì"] = "i", ["î"] = "i", ["ï"] = "i", ["ó"] = "o", ["ò"] = "o", ["ô"] = "o", ["õ"] = "o", ["ö"] = "o",
    ["ú"] = "u", ["ù"] = "u", ["û"] = "u", ["ü"] = "u", ["ñ"] = "n", ["ç"] = "c",
    ["Á"] = "a", ["À"] = "a", ["Â"] = "a", ["Ã"] = "a", ["Ä"] = "a", ["É"] = "e", ["Ê"] = "e", ["È"] = "e", ["Ë"] = "e",
    ["Í"] = "i", ["Ì"] = "i", ["Î"] = "i", ["Ï"] = "i", ["Ó"] = "o", ["Ò"] = "o", ["Ô"] = "o", ["Õ"] = "o", ["Ö"] = "o",
    ["Ú"] = "u", ["Ù"] = "u", ["Û"] = "u", ["Ü"] = "u", ["Ñ"] = "n", ["Ç"] = "c",
    ["¿"] = " ", ["¡"] = " ", ["«"] = " ", ["»"] = " ",
}
function ns.Fold(text)
    return (text:gsub("[\195\194][\128-\191]", FOLD))
end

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
    if ns.db.deck then   -- v0.2 kept one English deck
        ns.db.decks.en = { order = ns.db.deck, pos = ns.db.deckPos or 0, size = ns.db.deckSize or 0 }
        ns.db.deck, ns.db.deckPos, ns.db.deckSize = nil, nil, nil
        log.info("Moved the saved quote deck to decks.en")
    end
    local s = ns.db.settings
    log.info("Loaded %s %s: %s quotes, enabled %s, cooldown %ds, client %s", addonName,
        tostring(C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata(addonName, "Version") or "?"),
        ns.QuoteCounts(), tostring(s.enabled), s.cooldown, tostring((select(1, GetBuildInfo()))))
    ns.Fire("LOADED")
end)

---------------------------------------------------------------------------
-- Slash commands
---------------------------------------------------------------------------
local function OnOff(v) return v and L["on"] or L["off"] end
local function ChannelList()
    local parts = {}
    for _, k in ipairs(ns.KINDS) do
        parts[#parts + 1] = (ns.db.settings.channels[k] and "|cff40ff40" or "|cff808080") .. k .. "|r"
    end
    return table.concat(parts, " ")
end

local function Status()
    local s, db = ns.db.settings, ns.db
    ns.Print(L["%s. Quotes: %s. Answered %d of %d requests."],
        s.enabled and "|cff40ff40" .. L["Listening"] .. "|r" or "|cffff4040" .. L["Off"] .. "|r", ns.QuoteCounts(), db.stats.answers, db.stats.asked)
    print((L["  Channels: %s"]):format(ChannelList()))
    print((L["  Cooldown: %d s. Prefix: %s"]):format(s.cooldown, s.prefix == "" and L["(none)"] or ('"' .. s.prefix .. '"')))
    if ns.Reply.pending then print((L["  Waiting for your click to answer in %s (/tol speak)."]):format(ns.Reply.pending.label)) end
    print("  " .. L["/tol help for commands."])
end

SLASH_TAURENOFTHELAKE1, SLASH_TAURENOFTHELAKE2 = "/tol", "/taurenofthelake"
SlashCmdList.TAURENOFTHELAKE = function(msg)
    ns.SafeCall("Slash", function()
        local cmd, rest = (msg or ""):match("^%s*(%S*)%s*(.-)%s*$")
        cmd = cmd:lower()
        local s = ns.db.settings
        log.info("Command: /tol %s", msg or "")
        local lang = ns.ParseLang(rest)
        if cmd == "" or cmd == "status" then
            Status()
        elseif cmd == "help" then
            ns.Print(L["Ask for \"wisdom\" and name the lake (\"Oh Tauren of the Lake, give me your wisdom\", \"lake, wisdom pls\") to get a quote back in the same channel. In a whisper to you, \"wisdom\" alone is enough. \"Sabiduría\" gets a Spanish quote, \"sabedoria\" a Portuguese one."])
            ns.Print((L["For %d minutes after you greet someone, whispering back \"gimme\" or \"dame\" works too."]):format(ns.GREET_WINDOW / 60))
            for _, line in ipairs({
                L["/tol - status"],
                (L["/tol on|off - listen for requests (now %s)"]):format(OnOff(s.enabled)),
                L["/tol greet [en|es|pt] - whisper your target how to ask you for wisdom, in English (default), Spanish or Portuguese"],
                L["/tol whisper <name> [en|es|pt] - send the greeting to a character, or a Battle.net friend (BattleTag, or the character they're on)"],
                L["/tol test [en|es|pt] - show a quote to you only"],
                L["/tol speak - send the answer that is waiting for a click (/say, /yell, numbered channels)"],
                "/tol channel <name> on|off - " .. table.concat(ns.KINDS, ", "),
                (L["/tol cooldown <0-120> - seconds between two answers (now %d)"]):format(s.cooldown),
                L["/tol prefix <text>|off|default - text before every quote"],
                "/tol log [n] | level <debug|info|warn|error> | echo | clear",
            }) do print("  " .. line) end
        elseif cmd == "on" or cmd == "off" then
            s.enabled = cmd == "on"
            ns.Print(L["Listening for requests: %s."], OnOff(s.enabled))
        elseif cmd == "greet" or cmd == "hello" or cmd == "test" then
            if rest ~= "" and not lang then
                ns.Print(L["Unknown language \"%s\". Use /tol %s en, es or pt (English if you leave it out)."], rest, cmd)
            elseif cmd == "test" then
                ns.Reply.Preview(lang or "en")
            else
                ns.Reply.Greet(lang or "en")
            end
        elseif cmd == "whisper" or cmd == "w" then
            -- The last word may be a language: /tol whisper Moonhoof es
            local who, last = rest:match("^(.-)%s+(%S+)$")
            local wl = last and ns.ParseLang(last)
            if wl then ns.Reply.Whisper(who, wl) else ns.Reply.Whisper(rest, "en") end
        elseif cmd == "speak" then
            ns.Reply.SpeakPending()
        elseif cmd == "channel" or cmd == "channels" then
            local kind, value = rest:lower():match("^(%S*)%s*(%S*)$")
            if s.channels[kind] ~= nil then
                s.channels[kind] = value == "on" or (value == "" and not s.channels[kind])
                ns.Print(L["Answer in %s: %s."], kind, OnOff(s.channels[kind]))
            else
                ns.Print(L["Channels: %s. Use /tol channel <name> on|off."], ChannelList())
            end
        elseif cmd == "cooldown" then
            local n = tonumber(rest)
            if n and n >= 0 and n <= 120 then s.cooldown = n; ns.Print(L["At most one answer every %d s."], n)
            else ns.Print(L["Use /tol cooldown <0-120> (now %d s)."], s.cooldown) end
        elseif cmd == "prefix" then
            if rest == "" then ns.Print(L["Prefix: \"%s\". Use /tol prefix <text>, off or default."], s.prefix)
            elseif rest:lower() == "off" then s.prefix = ""; ns.Print(L["No prefix: quotes are sent as they are."])
            elseif rest:lower() == "default" then s.prefix = ns.DEFAULT_PREFIX; ns.Print(L["Prefix: \"%s\"."], s.prefix)
            else s.prefix = rest .. " "; ns.Print(L["Prefix: \"%s\"."], s.prefix) end
        elseif cmd == "log" then
            ns.LogCommand(rest)
        else
            ns.Print(L["Unknown command. /tol help"])
        end
    end)
end
