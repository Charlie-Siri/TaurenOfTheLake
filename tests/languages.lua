-- Offline check of Tauren of the Lake's languages, with stand-ins for the WoW API.
local dir = arg[1] or "."   -- run from the addon folder: luajit tests/languages.lua
local frames = {}
local function Frame()
    local f = { scripts = {} }
    function f:SetScript(k, fn) self.scripts[k] = fn end
    function f:RegisterEvent() end
    setmetatable(f, { __index = function() return function() end end })
    frames[#frames + 1] = f
    return f
end
function CreateFrame() return Frame() end
C_Timer = { After = function(_, fn) fn() end, NewTicker = function() end }
function strtrim(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
function wipe(t) for k in pairs(t) do t[k] = nil end return t end
function date(...) return os.date(...) end
function time() return os.time() end
function GetTime() return os.clock() end
function UnitName(u) if u == "target" then return TARGET end return "Moonhoof" end
function UnitExists() return TARGET ~= nil end
function UnitIsPlayer() return true end
function UnitIsUnit() return false end
function UnitFactionGroup() return "Horde" end
function GetBuildInfo() return "1.60.1" end
function IsInGroup() return false end
function IsInRaid() return false end
function IsInInstance() return false end
SlashCmdList = {}
local printed, sent = {}, {}
function print(...) printed[#printed + 1] = table.concat({ ... }, " ") end
C_ChatInfo = { SendChatMessage = function(msg, kind, _, target) sent[#sent + 1] = { msg = msg, kind = kind, target = target } end,
    SendAddonMessage = function() end, RegisterAddonMessagePrefix = function() end }
TaurenOfTheLakeDB = { deck = { 3, 1, 2 }, deckPos = 1, deckSize = 3, settings = {} }   -- a v0.2 save
local ns = {}
for _, f in ipairs({ "Log.lua", "Locale.lua", "Core.lua", "Quotes.lua", "Quotes_es.lua", "Quotes_pt.lua", "Reply.lua" }) do
    assert(loadfile(dir .. "/" .. f))("TaurenOfTheLake", ns)
end
for _, f in ipairs(frames) do if f.scripts.OnEvent then f.scripts.OnEvent(f, "ADDON_LOADED", "TaurenOfTheLake") end end
local fails, n = 0, 0
local function check(cond, what) n = n + 1; if not cond then fails = fails + 1; io.write("FAIL: ", what, "\n") end end
local db = ns.db
check(db.decks.en and db.decks.en.pos == 1 and db.deck == nil, "v0.2 deck moved to decks.en")
check(#ns.QuoteSets.es > 150 and #ns.QuoteSets.pt > 150 and #ns.QuoteSets.en > 1000, "quote sets loaded: " .. ns.QuoteCounts())

local R = ns.Reply
local function trig(text, kind, sender)
    local ok, lang = R.IsTrigger(text, kind or "party", sender or "Ana")
    return ok and lang or false
end
local cases = {
    { "Oh Tauren of the Lake, give me your wisdom", "party", "en" },
    { "lake, wisdom pls", "party", "en" },
    { "give me your wisdom", "whisper", "en" },
    { "Dame tu sabiduría", "whisper", "es" },
    { "¿Lago, sabiduría?", "party", "es" },
    { "TAUREN DEL LAGO, DAME TU SABIDURÍA", "say", "es" },
    { "dame tu sabiduria", "whisper", "es" },
    { "sabiduira por favor", "whisper", "es" },         -- one typo
    { "Me dê sua sabedoria", "whisper", "pt" },
    { "lago, sabedoria!", "guild", "pt" },
    { "me de sua sabedoria", "whisper", "pt" },
    { "lago, un refrán", "party", "es" },
    { "lago, um ditado", "party", "pt" },
    { "dame tu sabiduría", "party", false },             -- public chat needs the lake called
    { "gracias por la sabiduría, lago", "party", false }, -- thanks
    { "valeu pela sabedoria lago", "party", false },
    { "obrigado lago, sabedoria", "party", false },
    { 'El Tauren del Lago dice: "Más vale tarde que nunca." - Proverbio tauren', "party", false },
    { 'O Tauren do Lago diz: "Devagar se vai ao longe." - O Tauren do Lago', "party", false },
    { ns.LANG.es.greeting, "whisper", false },
    { ns.LANG.pt.greeting, "whisper", false },
    { ns.LANG.en.greeting, "whisper", false },
}
for _, c in ipairs(cases) do
    local got = trig(c[1], c[2])
    check(got == c[3], ("%q in %s -> %s (want %s)"):format(c[1], c[2], tostring(got), tostring(c[3])))
end
-- shared word: "proverbio" (es and pt): greeted language decides
check(trig("lago, un proverbio", "party", "Joao") == "es", "proverbio with no greeting -> es")
db.greeted["joao"] = "pt"
check(trig("lago, um proverbio", "party", "Joao") == "pt", "proverbio from a player greeted in pt -> pt")

-- answers: language of the quote, prefix and signature
local function inSet(set, text) for _, q in ipairs(set) do if q[1] == text then return true end end end
for _, lang in ipairs({ "en", "es", "pt" }) do
    local entry = R.NextQuote(lang)
    check(inSet(ns.QuoteSets[lang], entry[1]), lang .. " quote comes from its own set")
    local line = R.Format(entry, lang)
    check(line:sub(1, #ns.LANG[lang].prefix) == ns.LANG[lang].prefix, lang .. " prefix: " .. line)
    local signed = false
    for _, sig in ipairs(ns.LANG[lang].signatures) do if line:sub(-#sig) == sig then signed = true end end
    check(signed, lang .. " signature: " .. line)
    check(#line <= 255, lang .. " one chat message")
end
db.settings.prefix = "Lake: "
check(R.Format({ "x" }, "es"):sub(1, 6) == "Lake: ", "custom prefix used for every language")
db.settings.prefix = ns.DEFAULT_PREFIX
-- each deck runs through its whole set without repeats
db.decks.pt = nil
local seen, dup = {}, false
for i = 1, #ns.QuoteSets.pt do local _, idx = R.NextQuote("pt"); if seen[idx] then dup = true end; seen[idx] = true end
check(not dup, "pt deck: no repeats in a full round")

-- /tol greet
TARGET = "Lucia"
SlashCmdList.TAURENOFTHELAKE("greet es")
check(sent[#sent].msg == ns.LANG.es.greeting and sent[#sent].target == "Lucia" and db.greeted.lucia == "es", "greet es")
SlashCmdList.TAURENOFTHELAKE("greet pt")
check(sent[#sent].msg == ns.LANG.pt.greeting and db.greeted.lucia == "pt", "greet pt")
SlashCmdList.TAURENOFTHELAKE("greet")
check(sent[#sent].msg == ns.LANG.en.greeting and db.greeted.lucia == "en", "greet with no language is English")
SlashCmdList.TAURENOFTHELAKE("greet Español")
check(sent[#sent].msg == ns.LANG.es.greeting, "greet Español")
local before = #sent
SlashCmdList.TAURENOFTHELAKE("greet fr")
check(#sent == before and printed[#printed]:find("Unknown language"), "greet fr is refused")
SlashCmdList.TAURENOFTHELAKE("test pt")
check(printed[#printed - 1]:find("Portuguese"), "test pt previews a Portuguese quote")

-- a Spanish request in a whisper gets a Spanish answer
sent = {}
for _, f in ipairs(frames) do if f.scripts.OnEvent then f.scripts.OnEvent(f, "CHAT_MSG_WHISPER", "dame tu sabiduría", "Lucia-Realm") end end
local answer = sent[1] and sent[1].msg or ""
check(answer:find("^El Tauren del Lago dice: ") ~= nil, "whispered Spanish request answered in Spanish: " .. answer)
-- shortly after a greeting, a whispered "gimme" / "dame" is enough
check(trig("gimme", "whisper", "Stranger") == false, "gimme from someone not greeted")
db.greeted.thunk, db.greetedAt.thunk = "en", time()
for _, c in ipairs({ { "gimme", "en" }, { "GIMME!!", "en" }, { "ok gimme pls", "en" }, { "give it to me", "en" }, { "another one", "en" },
    { "dame", "es" }, { "¡Dámela, porfa!", "es" }, { "otra más", "es" }, { "me dá", "pt" }, { "quero mais", "pt" },
    { "give me a sec", false }, { "gimme invite", false }, { "dame un minuto", false }, { "quiero ir a Hyjal", false },
    { "ok", false }, { "yes", false }, { "gimme, thx", false } }) do
    local got = trig(c[1], "whisper", "Thunk-Realm")
    check(got == c[2], ("after a greeting, %q -> %s (want %s)"):format(c[1], tostring(got), tostring(c[2])))
end
check(trig("gimme", "party", "Thunk") == false, "gimme in party chat is not a request")
check(trig("manda", "whisper", "Thunk") == "es", "manda (es and pt), greeted in English -> es")
db.greeted.thunk = "pt"
check(trig("manda", "whisper", "Thunk") == "pt", "manda, greeted in Portuguese -> pt")
db.greetedAt.thunk = time() - ns.GREET_WINDOW - 1
check(trig("gimme", "whisper", "Thunk") == false, "gimme long after the greeting")
check(trig("wisdom", "whisper", "Thunk") == "en", "wisdom still works any time")
R.RememberGreeted({ "bn:7" }, "es")
check(R.IsTrigger("dame", "whisper", "|Kq1|k", 7) == true, "Battle.net friend with a protected name")
check(R.IsTrigger("dame", "whisper", "|Kq2|k", 8) == false, "another Battle.net friend, not greeted")
print(("%d checks, %d failed"):format(n, fails))
io.write(printed[#printed], "\n")
os.exit(fails == 0 and 0 or 1)
