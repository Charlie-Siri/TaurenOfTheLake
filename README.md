# Tauren of the Lake

When anyone says **"Oh Tauren of the Lake, Give me your wisdom"** in chat, Tauren of the Lake answers in the same channel with a wisdom quote:

> [Moonhoof]: oh tauren of the lake, give me your wisdom
> [You]: The Tauren of the Lake speaks: "The deepest lakes are the quietest." - Tauren proverb

Nobody has to type the exact phrase. A line counts as a request when it:

- asks for **wisdom** (or a **proverb**), and
- calls **the lake**: the word "lake", "TotL", or your character's name.

So "lake, wisdom pls", "totl wisdom?", "Thunderhorn, give me your wisdom" and "tauren of the lake, wisdon plz" all work. Capital letters, punctuation and word order don't matter. A word of 5 or more letters can have one typo ("wisdon", "wsidom", "wizdom", "wisdoms").

**In a whisper to you**, the lake is already being called, so asking is enough: "Give me your wisdom", "wisdom?" or "give me ur wisdom" gets a quote whispered back.

**Right after you greet someone** (30 minutes, `/tol greet` or `/tol whisper`), they don't even need the word: whispering back "gimme", "give it to me", "another one", "dame", "otra más" or "me dá" gets a quote in that language. The whole line has to be about that, so "give me a sec" or "dame un minuto" is just chat. It only works in whispers, and only for people you greeted.

## Spanish and Portuguese

Ask in Spanish or Portuguese and the answer comes in that language, from quotes **written** in it (never translated):

| Language | Ask with | Calls the lake | Answer |
| --- | --- | --- | --- |
| English | wisdom, proverb | lake, TotL, your name | The Tauren of the Lake speaks: "..." - Tauren proverb |
| Spanish | sabiduría, proverbio, refrán | lago, TotL, your name | El Tauren del Lago dice: "..." - Proverbio tauren |
| Portuguese | sabedoria, provérbio, ditado | lago, TotL, your name | O Tauren do Lago diz: "..." - Provérbio tauren |

So "Dame tu sabiduría" (whisper), "¿Lago, sabiduría?" and "lago, sabedoria!" all work. Accents are optional ("sabiduria") and one typo is fine. "Gracias", "obrigado" and "valeu" count as thanks, not requests. "Proverbio" is the same word in Spanish and Portuguese: it gets the language you last greeted that player in (`/tol greet es|pt`), Spanish otherwise.

These don't count as requests, so normal chat doesn't set the lake off:

- lines longer than 15 words (12 in whispers), since those are conversation
- thanks ("thanks for the wisdom!", "ty lake")
- the addon's own greeting and answers, so two players who both run it don't keep answering each other

The word lists and limits are at the top of `Core.lua` (`ask`, `give` and `filler` per language in `ns.LANG`, then `ns.CALL_WORDS`, `ns.THANKS_WORDS`, `ns.MAX_WORDS`, `ns.GREET_WINDOW`).

## Greeting a player

Target a player and type `/tol greet` (or `/tol hello`). They get this whisper:

> Hello, I am your Tauren of the Lake. Feel free to ask for my wisdom at any moment. Just reply with "Give me your wisdom".

Add a language for players who speak Spanish or Portuguese. Without one it's English.

- `/tol greet es`: Hola, soy tu Tauren del Lago. Pídeme sabiduría cuando quieras: solo responde "Dame tu sabiduría".
- `/tol greet pt`: Olá, eu sou o seu Tauren do Lago. Peça a minha sabedoria quando quiser: é só responder "Me dê sua sabedoria".

Names work too (`/tol greet spanish`, `/tol greet português`).

It works from a macro too. It won't whisper NPCs, yourself, or players of the other faction (the game can't deliver those whispers).

## Greeting someone by name

`/tol whisper <name>` sends the same greeting as `/tol greet`, without having to target them: they get "Hello, I am
your Tauren of the Lake... Just reply with "Give me your wisdom"" and ask for a quote when they want one. Add `es` or `pt`
for the Spanish or Portuguese greeting (`/tol whisper Moonhoof es`). The name can be:

- **a Battle.net friend**: their BattleTag (`Rivermane#1842`, or just `Rivermane` when only one friend has that name),
  their Real ID name, or the character they're playing right now. It goes as a Battle.net whisper, so it reaches them in
  any game or the Battle.net app, on any realm and either faction.
- **a character**: a friend on your WoW friends list, or anyone else who's online (if nobody by that name is, the game
  says so).

Offline friends are skipped with a chat line, and two friends with the same BattleTag name get a "which one?" line
listing both. The greeting's language is remembered for their reply, as with `/tol greet`. It works from a macro too.

## Use

- `./install.sh` links this folder into WoW Forever's AddOns folder (once).
- **Party, raid, instance, guild and officer chat, and whispers** are answered by themselves, about a second after the question.
- **/say, /yell (outside instances) and numbered channels (General, Trade, ...)**: the game only lets an addon speak there after a click or a key press. A small window pops up ("Moonhoof asks for wisdom in /say") with a **Speak the wisdom** button. Click it, press its key (Key Bindings > AddOns > "Speak the waiting wisdom"), or type `/tol speak`. Right-click the window to dismiss it. It goes away by itself after 60 s.
- You can ask yourself: your own messages count too.

| Command | What it does |
| --- | --- |
| `/tol` | Status: on or off, channels, cooldown, prefix, how many quotes were used |
| `/tol on\|off` | Listen for requests (default on) |
| `/tol greet [en\|es\|pt]` | Whisper your target how to ask you for wisdom, in English (default), Spanish or Portuguese (alias `/tol hello`) |
| `/tol whisper <name> [en\|es\|pt]` | Send the greeting to a character or a Battle.net friend (BattleTag, or the character they're on), no target needed; alias `/tol w` |
| `/tol test [en\|es\|pt]` | Show a quote to you only (English by default) |
| `/tol speak` | Send the answer waiting for a click |
| `/tol channel <name> on\|off` | Answer in `say`, `yell`, `party`, `raid`, `instance`, `guild`, `officer`, `whisper`, `channel` (all on by default) |
| `/tol cooldown <0-120>` | Seconds between two answers (default 8), so nobody can spam you into a chat mute |
| `/tol prefix <text>\|off\|default` | Text before each quote. Default: "The Tauren of the Lake speaks: " (and the Spanish and Portuguese versions for those answers). A custom prefix is used for every language |
| `/tol log [n]`, `level`, `echo`, `clear` | The action log (also in `WTF/Account/<ACCOUNT>/SavedVariables/TaurenOfTheLake.lua`) |

## Several copies in one group

If others in your group or guild run the addon too, only one of you answers. When the phrase is heard, each copy sends a hidden addon message with a random roll to the group (or guild), and after one second only the highest roll answers. Strangers in /say who aren't in your group can't be reached that way, so two of you might both get the Speak button.

## The quotes

Each language has its own shuffled deck, saved between sessions: no quote repeats until all of that language's quotes were used.

**English:** 1,758 short quotes in `Quotes.lua` (at most 120 characters and 2 sentences, so every answer is one easy-to-read chat line), shuffled into a deck that is saved between sessions, so none repeats until all have been used.

- 88 original proverbs written for this addon (`tools/proverbs.txt`).
- 1,670 from the [Quotable](https://github.com/quotable-io/data) collection (sourced from Wikiquote), cleaned for WoW chat. Quotes tagged Politics, Religion, Social Justice or War are left out.

**Spanish:** 388 quotes in `Quotes_es.lua`, from `tools/quotes_es.txt`:

- 216 well-known refranes ("Más vale tarde que nunca", "Camarón que se duerme, se lo lleva la corriente"). Each one was checked against [Spanish Wikiquote's refranes pages](https://es.wikiquote.org/wiki/Refranes_en_espa%C3%B1ol).
- 172 short sayings from Spanish-language writers' Wikiquote pages (Cervantes, Quevedo, Lope de Vega, Calderón, Gracián, Machado, Unamuno, Concepción Arenal, Rubén Darío, Amado Nervo, Ramón y Cajal and others), shortened to the lake's style: one idea, plain words, 80 characters at most. The lake signs every quote, so the author isn't kept.

**Portuguese:** 165 quotes in `Quotes_pt.lua`, from `tools/quotes_pt.txt`:

- 133 well-known provérbios ("Água mole em pedra dura, tanto bate até que fura", "Devagar se vai ao longe"). Each one was checked against Portuguese Wikiquote's [Provérbios portugueses](https://pt.wikiquote.org/wiki/Prov%C3%A9rbios_portugueses), [Provérbios em Português](https://pt.wikiquote.org/wiki/Prov%C3%A9rbios_em_Portugu%C3%AAs) and [Provérbios brasileiros](https://pt.wikiquote.org/wiki/Prov%C3%A9rbios_brasileiros) pages.
- 32 short quotes by Portuguese-language writers (all public domain): Fernando Pessoa, Machado de Assis, Luís de Camões, Eça de Queirós, Rui Barbosa.

As in English, religious, political, crude and violent sayings were left out.

In chat every quote is signed by the lake in its own language ("Tauren proverb" / "Tauren of the Lake", "Proverbio tauren" / "El Tauren del Lago", "Provérbio tauren" / "O Tauren do Lago"), never by its real author: it's the lake speaking. The real authors stay in the Quotes files, for credit.

Add your own: add lines to `tools/proverbs.txt` (English) or `tools/quotes_es.txt` / `tools/quotes_pt.txt` (`text | author`), then rebuild:

```sh
python3 tools/build_quotes.py                    # Spanish and Portuguese
curl -sSLo /tmp/quotes.json https://raw.githubusercontent.com/quotable-io/data/master/data/quotes.json
python3 tools/build_quotes.py /tmp/quotes.json   # all three
```

The build script drops quotes that are longer than 120 characters or 2 sentences. A very long custom prefix could still push a reply past 255 bytes; it is then split into two chat messages at a space.

## Status

v0.5.0, 2026-12-21: "gimme" / "dame" / "me dá" whispered back within 30 minutes of a greeting gets a quote. Tested offline (`luajit tests/languages.lua`, 72 checks) and in the addon sandbox (new use case `TaurenOfTheLake/gimme`).

v0.3.0, 2026-12-02: Spanish and Portuguese (`/tol greet es|pt`, requests and quotes in those languages). Tested offline (`luajit tests/languages.lua`, 47 checks with stand-ins for the WoW API) and in the addon sandbox (use cases `TaurenOfTheLake/languages`, `party-wisdom`, `click-to-speak`, `one-answer`).

v0.2.0, 2026-11-29: `/tol greet`, and requests match loosely instead of exactly.

**Not tested in game yet.** Check these first:

1. Does a party member's question get an answer in party chat?
2. Does the Speak button send in /say? (If the client blocks it, `/tol log` shows the attempt.)
3. With two copies in a group, does only one answer?
4. Does `/tol greet` reach your target, including a player from another realm?
5. Do accented letters (á, ç, ã) show correctly in whispers sent and received, and does "sabiduría" typed in game get a Spanish answer?

## Languages

The addon's own messages come in English, Spanish (Spain and Latin America) and Brazilian Portuguese, picked from the game's own language. Terms follow Blizzard's official translations. Slash commands stay the same in every language, and log lines are in English. The quotes follow the language of the request instead (see above).

To add or fix one, edit the files in `Locales/`: each line is the English text and its translation, and anything missing shows in English.

## License

MIT No Attribution (see [LICENSE](LICENSE)): use it, change it, share it, sell it. No credit needed.

That covers the code and the original Tauren proverbs. The other quotes belong to their authors and were collected from [Quotable](https://github.com/lukePeavey/quotable) (MIT) and [Wikiquote](https://www.wikiquote.org) (CC BY-SA 4.0).
