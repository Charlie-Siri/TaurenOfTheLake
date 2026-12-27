-- Reply: hear the phrase, pick a quote, answer in the same channel.
--
-- What the client allows (and why it is built this way):
--   * Party, raid, instance, guild, officer chat and whispers: addons may send these any time, so the answer goes
--     out by itself.
--   * /say and /yell outside instances, and numbered channels (General, Trade, custom ones) everywhere, need a key
--     press or a click. The answer waits on a button ("Speak the wisdom"), a key binding or /tol speak.
--   * Several people in a group may run this addon. When the phrase is heard, each copy sends a hidden addon
--     message with a random roll to the group (or guild); after a second only the highest roll answers.
local addonName, ns = ...
local log = ns.Logger("Reply")
local L = ns.L

local R = { pending = nil, lastAnswer = -math.huge, claims = {}, waiting = {} }
ns.Reply = R

local PREFIX = "TotL"        -- addon message prefix
local CLAIM_WINDOW = 1.0     -- seconds to wait for other copies' rolls
local CLAIM_TTL = 6          -- rolls older than this belong to an earlier request
local PENDING_TTL = 60       -- a waiting /say answer is dropped after this
local MAX_BYTES = 255        -- one chat message
local MAX_ROLL = 1000000

-- Chat event -> kind of chat (the setting name)
local EVENTS = {
    CHAT_MSG_SAY = "say", CHAT_MSG_YELL = "yell",
    CHAT_MSG_PARTY = "party", CHAT_MSG_PARTY_LEADER = "party",
    CHAT_MSG_RAID = "raid", CHAT_MSG_RAID_LEADER = "raid", CHAT_MSG_RAID_WARNING = "raid",
    CHAT_MSG_INSTANCE_CHAT = "instance", CHAT_MSG_INSTANCE_CHAT_LEADER = "instance",
    CHAT_MSG_GUILD = "guild", CHAT_MSG_OFFICER = "officer",
    CHAT_MSG_WHISPER = "whisper", CHAT_MSG_BN_WHISPER = "whisper",
    CHAT_MSG_CHANNEL = "channel",
}
local CHAT_TYPE = { say = "SAY", yell = "YELL", party = "PARTY", raid = "RAID", instance = "INSTANCE_CHAT",
    guild = "GUILD", officer = "OFFICER", whisper = "WHISPER", channel = "CHANNEL" }
local LABEL = { say = "/say", yell = "/yell", party = L["party chat"], raid = L["raid chat"], instance = L["instance chat"],
    guild = L["guild chat"], officer = L["officer chat"], whisper = L["a whisper"] }

local SendChat = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
local SendAddon = (C_ChatInfo and C_ChatInfo.SendAddonMessage) or SendAddonMessage
local SendBNet = (C_BattleNet and C_BattleNet.SendWhisper) or BNSendWhisper

-- It's a game: every quote is signed by the lake (ns.LANG[lang].signatures), never by its real author (kept in the
-- Quotes files for credit only).

---------------------------------------------------------------------------
-- Requests
---------------------------------------------------------------------------
-- Typing the exact phrase is slow, so a request only needs the right words, in any order, with typos:
--   * in a whisper to you: an ask word of any language ("wisdom pls", "give me ur wisdon?", "dame tu sabiduría")
--   * in a whisper from someone you greeted in the last ns.GREET_WINDOW seconds: also a line made only of the
--     language's give and filler words ("gimme", "dame una", "me dá"), so "give me a sec" isn't one
--   * elsewhere: an ask word, plus a word from ns.CALL_WORDS or your character's name ("lake, wisdom!", "Moonhoof, wisdom?")
-- Not requests: lines longer than ns.MAX_WORDS, thanks ("thx for the wisdom"), and the addon's own greeting
-- and answers (otherwise two copies of the addon could keep answering each other).

-- Words, lower-cased, accents folded ("Sabiduría" -> "sabiduria"), without punctuation.
local function Words(text)
    local words = {}
    for w in (ns.Fold(ns.StripColors(text):lower()):gsub("[%p%c]", " ")):gmatch("%S+") do words[#words + 1] = w end
    return words
end
R.Words = Words

-- Edit distance (optimal string alignment: a swap of two neighbouring letters counts as one edit).
local function Distance(a, b)
    local la, lb = #a, #b
    if math.abs(la - lb) > 1 then return 2 end
    local before, prev = nil, {}
    for j = 0, lb do prev[j] = j end
    for i = 1, la do
        local cur, ca = { [0] = i }, a:byte(i)
        for j = 1, lb do
            local cb = b:byte(j)
            local d = math.min(prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + (ca == cb and 0 or 1))
            if before and j > 1 and ca == b:byte(j - 1) and a:byte(i - 1) == cb then d = math.min(d, before[j - 2] + 1) end
            cur[j] = d
        end
        before, prev = prev, cur
    end
    return prev[lb]
end

-- Short words must match exactly; 5+ letters allow one typo.
local function Like(word, list)
    for _, key in ipairs(list) do
        if word == key or (#key >= 5 and Distance(word, key) <= 1) then return true end
    end
    return false
end

local function EndsWith(s, tail) return tail ~= "" and s:sub(-#tail) == tail end

-- The addon's own greeting or answer, in any language, as sent by this copy or another one.
local function IsOwnText(text)
    local t = ns.Fold(strtrim(ns.StripColors(text)):lower())
    local prefixes = { ns.db and ns.db.settings.prefix or "" }
    for _, lang in ipairs(ns.LANGS) do
        local L = ns.LANG[lang]
        if t == ns.Fold(L.greeting:lower()) then return true end
        for _, sig in ipairs(L.signatures) do
            if EndsWith(t, ns.Fold(('" - ' .. sig):lower())) then return true end
        end
        prefixes[#prefixes + 1] = L.prefix
    end
    for _, prefix in ipairs(prefixes) do
        prefix = ns.Fold(strtrim(prefix):lower())
        if prefix ~= "" and t:sub(1, #prefix) == prefix then return true end
    end
    return false
end

-- [lang] = 1 for each language in which the whole line reads as "give me (it)".
local function GiveLangs(words)
    local langs = {}
    for _, lang in ipairs(ns.LANGS) do
        local L, give, all = ns.LANG[lang], false, true
        for _, w in ipairs(words) do
            if Like(w, L.give) then give = true
            elseif not Like(w, L.filler) then all = false break end
        end
        if give and all then langs[lang] = 1 end
    end
    return langs
end

-- A Battle.net whisper's sender can be a protected name, so those are also remembered by account ID.
local function GreetKey(sender, bnID)
    local byID = bnID and not ns.IsSecret(bnID) and "bn:" .. tostring(bnID)
    if byID and ns.db.greeted[byID] then return byID end
    return ns.ShortName(sender)
end

local function GreetedRecently(key)
    local at = ns.db.greetedAt[key]
    return at ~= nil and time() - at <= ns.GREET_WINDOW
end

-- Is this line a request, and in which language? Returns true and "en"/"es"/"pt", or false.
-- An ask word shared by two languages ("proverbio": es and pt) goes to the language the sender was greeted in,
-- else to the first of them in ns.LANGS.
function R.IsTrigger(text, kind, sender, bnID)
    if type(text) ~= "string" or ns.IsSecret(text) or IsOwnText(text) then return false end
    local words = Words(text)
    local limit = kind == "whisper" and ns.MAX_WORDS.whisper or ns.MAX_WORDS.public
    if #words == 0 or #words > limit then return false end
    local me = ns.ShortName(UnitName("player"))
    local langs, called = {}, kind == "whisper"
    for _, w in ipairs(words) do
        if Like(w, ns.THANKS_WORDS) then return false end
        for _, lang in ipairs(ns.LANGS) do
            if Like(w, ns.LANG[lang].ask) then langs[lang] = (langs[lang] or 0) + 1 end
        end
        called = called or Like(w, ns.CALL_WORDS) or (me ~= "" and w == me)
    end
    local key = GreetKey(sender, bnID)
    if not next(langs) and kind == "whisper" and GreetedRecently(key) then langs = GiveLangs(words) end
    if not called or not next(langs) then return false end
    local best, greeted = nil, ns.db.greeted[key]
    for _, lang in ipairs(ns.LANGS) do
        if langs[lang] and (not best or langs[lang] > langs[best] or (langs[lang] == langs[best] and lang == greeted)) then
            best = lang
        end
    end
    return true, best
end

---------------------------------------------------------------------------
-- Quotes: a shuffled deck saved between sessions, so none repeats until all were used
---------------------------------------------------------------------------
local function Shuffle(n)
    local deck = {}
    for i = 1, n do deck[i] = i end
    for i = n, 2, -1 do
        local j = math.random(i)
        deck[i], deck[j] = deck[j], deck[i]
    end
    return deck
end

-- Each language has its own deck.
function R.NextQuote(lang)
    lang = ns.QuoteSets[lang] and lang or "en"
    local quotes = ns.QuoteSets[lang]
    local n = #quotes
    local d = ns.db.decks[lang]
    if not d or d.size ~= n or #d.order ~= n or d.pos >= n then
        d = { order = Shuffle(n), pos = 0, size = n }
        ns.db.decks[lang] = d
        log.info("Shuffled %d %s quotes", n, ns.LANG[lang].name)
    end
    d.pos = d.pos + 1
    local index = d.order[d.pos]
    return quotes[index], index
end

-- The default prefix setting means "each language's own prefix"; a custom prefix (or none) is used as it is.
function R.Format(entry, lang)
    local L = ns.LANG[lang] or ns.LANG.en
    local prefix = ns.db.settings.prefix or ""
    if prefix == ns.DEFAULT_PREFIX then prefix = L.prefix end
    return ("%s\"%s\" - %s"):format(prefix, entry[1], L.signatures[math.random(#L.signatures)])
end

-- Split into chat messages of at most 255 bytes, at spaces (never inside a UTF-8 character).
function R.Split(text)
    text = text:gsub("|", "||")   -- a lone | is an escape code in chat and gets the message rejected
    local lines = {}
    while #text > MAX_BYTES do
        local cut = text:sub(1, MAX_BYTES + 1):match("^.*()%s")
        if not cut or cut < 2 then
            cut = MAX_BYTES + 1
            while cut > 2 and text:byte(cut) >= 0x80 and text:byte(cut) < 0xC0 do cut = cut - 1 end
        end
        lines[#lines + 1] = strtrim(text:sub(1, cut - 1))
        text = strtrim(text:sub(cut))
    end
    if text ~= "" then lines[#lines + 1] = text end
    return lines
end

---------------------------------------------------------------------------
-- Sending
---------------------------------------------------------------------------
local function NeedsClick(kind)
    if kind == "channel" then return true end
    if kind == "say" or kind == "yell" then return not (IsInInstance and IsInInstance()) end
    return false
end

local function Send(req, lines)
    for _, line in ipairs(lines) do
        if req.bnID then
            if SendBNet then SendBNet(req.bnID, line) else log.warn("No Battle.net whisper API on this client") end
        elseif req.kind == "whisper" then
            SendChat(line, "WHISPER", nil, req.sender)
        elseif req.kind == "channel" then
            SendChat(line, "CHANNEL", nil, req.channelIndex)
        else
            SendChat(line, CHAT_TYPE[req.kind])
        end
    end
    ns.db.stats.answers = ns.db.stats.answers + 1
    log.info("Answered %s in %s (%d message%s)", tostring(req.sender), req.label, #lines, #lines == 1 and "" or "s")
end

---------------------------------------------------------------------------
-- The "Speak the wisdom" button for answers that need a click
---------------------------------------------------------------------------
local panel, speak

local function BuildPanel()
    panel = CreateFrame("Frame", "TaurenOfTheLakePanel", UIParent, "BackdropTemplate")
    panel:SetSize(320, 86)
    panel:SetFrameStrata("HIGH")
    panel:SetClampedToScreen(true)
    if panel.SetBackdrop then
        panel:SetBackdrop({ bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
            edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 14,
            insets = { left = 3, right = 3, top = 3, bottom = 3 } })
        panel:SetBackdropColor(0.05, 0.1, 0.15, 0.92)
        panel:SetBackdropBorderColor(0.3, 0.7, 0.9, 1)
    end
    panel:SetMovable(true)
    panel:EnableMouse(true)
    panel:RegisterForDrag("LeftButton")
    panel:SetScript("OnDragStart", panel.StartMoving)
    panel:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, rel, x, y = self:GetPoint()
        ns.db.settings.point = { point, rel, x, y }
    end)
    panel:SetScript("OnMouseUp", function(_, button) if button == "RightButton" then R.ClearPending("dismissed") end end)

    panel.title = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    panel.title:SetPoint("TOP", 0, -10)
    panel.title:SetWidth(300)

    speak = CreateFrame("Button", "TaurenOfTheLakeSpeakButton", panel, "UIPanelButtonTemplate")
    speak:SetSize(200, 26)
    speak:SetPoint("TOP", panel.title, "BOTTOM", 0, -8)
    speak:SetText(L["Speak the wisdom"])
    speak:SetScript("OnClick", function() R.SpeakPending() end)

    panel.hint = panel:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    panel.hint:SetPoint("TOP", speak, "BOTTOM", 0, -6)
    panel.hint:SetText(L["Right-click to dismiss. Drag to move."])
    panel:Hide()
end

local function PlacePanel()
    local p = ns.db.settings.point
    panel:ClearAllPoints()
    panel:SetPoint(p[1], UIParent, p[2], p[3], p[4])
end

function R.SetPending(req, lines)
    if not panel then BuildPanel() end
    local token = {}
    R.pending = { req = req, lines = lines, label = req.label, token = token }
    panel.title:SetText((L["%s asks for wisdom in %s"]):format(ns.ShortName(req.sender):gsub("^%l", string.upper), req.label))
    PlacePanel()
    panel:Show()
    if PlaySound and SOUNDKIT and SOUNDKIT.TELL_MESSAGE then pcall(PlaySound, SOUNDKIT.TELL_MESSAGE) end
    log.info("Answer for %s in %s waits for a click", tostring(req.sender), req.label)
    ns.After(PENDING_TTL, "PendingTimeout", function()
        if R.pending and R.pending.token == token then R.ClearPending("timed out") end
    end)
end

function R.ClearPending(why)
    if R.pending then log.info("Waiting answer %s", why) end
    R.pending = nil
    if panel then panel:Hide() end
end

function R.SpeakPending()
    local p = R.pending
    if not p then ns.Print(L["No answer is waiting."]) return end
    R.ClearPending("sent")
    Send(p.req, p.lines)
end

---------------------------------------------------------------------------
-- Answering
---------------------------------------------------------------------------
function R.Answer(req)
    local entry = R.NextQuote(req.lang)
    local lines = R.Split(R.Format(entry, req.lang))
    if NeedsClick(req.kind) then R.SetPending(req, lines) else Send(req, lines) end
end

-- Several copies of the addon heard the same request: the highest roll answers (ties: alphabetical name).
local function Beats(a, b) return a.roll > b.roll or (a.roll == b.roll and a.name < b.name) end

local function PruneClaims(now)
    for key, list in pairs(R.claims) do
        for i = #list, 1, -1 do if now - list[i].at > CLAIM_TTL then table.remove(list, i) end end
        if #list == 0 then R.claims[key] = nil end
    end
end

local function CoordChannel(kind)
    if kind == "party" then return "PARTY" end
    if kind == "raid" then return "RAID" end
    if kind == "instance" then return "INSTANCE_CHAT" end
    if kind == "guild" or kind == "officer" then return "GUILD" end
    if kind == "say" or kind == "yell" then
        if LE_PARTY_CATEGORY_INSTANCE and IsInGroup and IsInGroup(LE_PARTY_CATEGORY_INSTANCE) then return "INSTANCE_CHAT" end
        if IsInRaid and IsInRaid() then return "RAID" end
        if IsInGroup and IsInGroup() then return "PARTY" end
    end
end

function R.Decide(req)
    R.waiting[req.key] = nil
    PruneClaims(GetTime())
    local mine = { roll = req.roll, name = ns.ShortName(UnitName("player")) }
    for _, c in ipairs(R.claims[req.key] or {}) do
        if Beats(c, mine) then
            log.info("%s rolled %d over our %d: they answer %s", c.name, c.roll, mine.roll, req.key)
            return
        end
    end
    R.Answer(req)
end

local function OnChat(event, text, sender, _, _, _, _, _, channelIndex, channelBaseName, _, _, _, bnID)
    local kind = EVENTS[event]
    if not ns.db then return end
    local isRequest, lang = R.IsTrigger(text, kind, sender, event == "CHAT_MSG_BN_WHISPER" and bnID or nil)
    if not isRequest then return end
    local s = ns.db.settings
    ns.db.stats.asked = ns.db.stats.asked + 1
    log.info("%s asked in %s (%s), %s", tostring(sender), kind, event, ns.LANG[lang].name)
    if not s.enabled then log.info("Not answering: turned off") return end
    if not s.channels[kind] then log.info("Not answering: %s is turned off", kind) return end
    local now = GetTime()
    if now - R.lastAnswer < s.cooldown then
        log.info("Not answering: cooldown (%.1f s left)", s.cooldown - (now - R.lastAnswer))
        return
    end
    R.lastAnswer = now

    local req = { kind = kind, sender = sender, at = now, label = LABEL[kind], lang = lang }
    if kind == "channel" then
        req.channelIndex = channelIndex
        req.label = (L["channel %s (%s)"]):format(tostring(channelIndex), tostring(channelBaseName or "?"))
    elseif event == "CHAT_MSG_BN_WHISPER" then
        req.bnID = bnID
    end

    local coord = CoordChannel(kind)
    if not coord then R.Answer(req) return end
    req.key = kind .. ":" .. ns.ShortName(sender)
    req.roll = math.random(MAX_ROLL)
    R.waiting[req.key] = req
    local ok, err = pcall(SendAddon, PREFIX, ("C:%s:%d"):format(req.key, req.roll), coord)
    if not ok then log.warn("Addon message on %s failed: %s", coord, tostring(err)) end
    ns.After(CLAIM_WINDOW, "Decide", function() R.Decide(req) end)
end

for event in pairs(EVENTS) do ns.On(event, OnChat) end

ns.On("CHAT_MSG_ADDON", function(_, prefix, msg, _, sender)
    if prefix ~= PREFIX or ns.IsMe(sender) or type(msg) ~= "string" then return end
    local key, roll = msg:match("^C:(.+):(%d+)$")
    if not key then return end
    local now = GetTime()
    PruneClaims(now)
    R.claims[key] = R.claims[key] or {}
    table.insert(R.claims[key], { roll = tonumber(roll), name = ns.ShortName(sender), at = now })
    log.debug("Claim from %s for %s: %s", tostring(sender), key, roll)
end)

---------------------------------------------------------------------------
-- Loading, preview
---------------------------------------------------------------------------
ns.Listen("LOADED", function()
    local register = (C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix) or RegisterAddonMessagePrefix
    if register then register(PREFIX) end
    BINDING_HEADER_TAURENOFTHELAKE = ns.title
    _G["BINDING_NAME_CLICK TaurenOfTheLakeSpeakButton:LeftButton"] = L["Speak the waiting wisdom"]
    if not panel then BuildPanel() end
end)

-- /tol greet [lang]: whisper the current target how to ask for wisdom, in that language. Whispers need no click, so
-- this works from a macro too. The language is remembered for that player (it settles words shared by two languages).
local MAX_GREETED = 300
-- The language each name was greeted in (a reply's sender is matched by its short name).
function R.RememberGreeted(names, lang)
    local greeted = ns.db.greeted
    local n = 0
    for _ in pairs(greeted) do n = n + 1 end
    if n + 6 > MAX_GREETED then wipe(greeted); wipe(ns.db.greetedAt); log.info("Greeted list was full: cleared") end
    for _, name in pairs(names) do   -- pairs: the list can have holes (nil entries)
        if name and name ~= "" and not name:find("|K", 1, true) then
            greeted[ns.ShortName(name)] = lang
            ns.db.greetedAt[ns.ShortName(name)] = time()
        end
    end
end
function R.Greet(lang)
    lang = ns.LANG[lang] and lang or "en"
    if not UnitExists("target") then ns.Print(L["Target a player first, then /tol greet."]) return end
    local name, realm = UnitName("target")
    if not UnitIsPlayer("target") then ns.Print(L["%s is not a player."], tostring(name)) return end
    if UnitIsUnit("target", "player") then ns.Print(L["The lake already knows its own wisdom."]) return end
    local theirs, mine = UnitFactionGroup("target"), UnitFactionGroup("player")
    if theirs and mine and theirs ~= mine then ns.Print(L["%s is %s: whispers can't reach the other faction."], name, theirs) return end
    if realm and realm ~= "" then name = name .. "-" .. realm end
    SendChat(ns.LANG[lang].greeting, "WHISPER", nil, name)
    R.RememberGreeted({ name }, lang)
    log.info("Greeted %s in %s", name, ns.LANG[lang].name)
    ns.Print(L["Whispered %s how to ask for your wisdom, in %s."], name, L[ns.LANG[lang].name])
end

-- /tol whisper <name> [lang]: whisper the greeting (like /tol greet) to someone you don't have targeted. <name> is any of:
--   * a Battle.net friend: their BattleTag ("Moonhoof#1234", or just "Moonhoof" when only one friend has that name),
--     their Real ID name, or the character they're playing right now. Sent as a Battle.net whisper, so it reaches
--     them in any game or the app, on any realm and either faction.
--   * a character: a friend on your WoW friends list, or anyone else online (the game says so if they aren't).
local function Lower(text) return (tostring(text or ""):lower()) end

local function BNetFriends()
    local out = {}
    local count = BNGetNumFriends and BNGetNumFriends() or 0
    for i = 1, count do
        local info = C_BattleNet and C_BattleNet.GetFriendAccountInfo and C_BattleNet.GetFriendAccountInfo(i)
        if info then
            local game = info.gameAccountInfo or {}
            out[#out + 1] = { id = info.bnetAccountID, tag = info.battleTag, account = info.accountName,
                online = game.isOnline and true or false, character = game.characterName, client = game.clientProgram }
        elseif BNGetFriendInfo then
            local id, account, tag, _, character, _, client, online = BNGetFriendInfo(i)
            out[#out + 1] = { id = id, tag = tag, account = account, online = online, character = character, client = client }
        end
    end
    return out
end

-- Returns how = "bnet" | "character", and the account ID or character name; or nil and why not.
function R.ResolveWhisper(name)
    local want = Lower(name)
    local friends = BNetFriends()
    -- A full BattleTag.
    for _, f in ipairs(friends) do
        if Lower(f.tag) == want then
            if not f.online then return nil, (L["%s is offline."]):format(f.tag or name) end
            return "bnet", f.id, f.tag or name, f
        end
    end
    if want:find("#", 1, true) then return nil, (L["No Battle.net friend with the BattleTag %s."]):format(name) end
    -- A WoW friend by character name.
    local numFriends = C_FriendList and C_FriendList.GetNumFriends and C_FriendList.GetNumFriends() or 0
    for i = 1, numFriends do
        local f = C_FriendList.GetFriendInfoByIndex(i)
        if f and f.name and (Lower(f.name) == want or Lower(ns.ShortName(f.name)) == want) then
            if not f.connected then return nil, (L["%s is offline."]):format(f.name) end
            return "character", f.name, f.name
        end
    end
    -- The character a Battle.net friend is playing.
    for _, f in ipairs(friends) do
        if f.online and f.character and Lower(f.character) == want then return "bnet", f.id, ("%s (%s)"):format(f.character, f.tag or "?"), f end
    end
    -- A BattleTag without its #number, or an account name (a Real ID name is hidden from addons when protected:
    -- "|K...|k"): fine when only one friend has that name.
    local matches = {}
    for _, f in ipairs(friends) do
        local account = f.account and not f.account:find("|K", 1, true) and Lower(f.account)
        if (f.tag and Lower(f.tag:match("^[^#]+")) == want) or account == want then matches[#matches + 1] = f end
    end
    if #matches == 1 then
        local f = matches[1]
        if not f.online then return nil, (L["%s is offline."]):format(f.tag) end
        return "bnet", f.id, f.tag, f
    elseif #matches > 1 then
        local tags = {}
        for _, f in ipairs(matches) do tags[#tags + 1] = f.tag or f.account end
        return nil, (L["Several Battle.net friends are called %s: %s. Add the #number."]):format(name, table.concat(tags, ", "))
    end
    -- Anyone else: a character name (the game answers if nobody by that name is online).
    return "character", name, name
end

function R.Whisper(name, lang)
    lang = ns.LANG[lang] and lang or "en"
    if not name or name == "" then ns.Print(L["Use /tol whisper <character, BattleTag or friend> [en|es|pt]."]) return end
    if ns.IsMe(name) then ns.Print(L["The lake already knows its own wisdom."]) return end
    local how, who, label, friend = R.ResolveWhisper(name)
    if not how then ns.Print(who) log.info("Greeting to %s not sent: %s", name, who) return end
    if how == "bnet" and not SendBNet then ns.Print(L["This client can't send Battle.net whispers."]) return end
    local greeting = ns.LANG[lang].greeting
    if how == "bnet" then SendBNet(who, greeting) else SendChat(greeting, "WHISPER", nil, who) end
    -- Their reply may come from the character or (Battle.net) the account: remember the language for each.
    R.RememberGreeted({ name, how == "character" and who or "bn:" .. tostring(who), friend and friend.character, friend and friend.account,
        friend and friend.tag and friend.tag:match("^[^#]+") }, lang)
    log.info("Greeted %s in %s (%s)", label, ns.LANG[lang].name, how)
    ns.Print(L["Whispered %s how to ask for your wisdom, in %s%s."], label, L[ns.LANG[lang].name], how == "bnet" and " (Battle.net)" or "")
end

function R.Preview(lang)
    lang = ns.LANG[lang] and lang or "en"
    local lines = R.Split(R.Format(R.NextQuote(lang), lang))
    ns.Print(L["A %s quote from the lake (only you see this):"], L[ns.LANG[lang].name])
    for _, line in ipairs(lines) do print("  " .. line) end
end
