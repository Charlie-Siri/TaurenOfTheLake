# Tauren of the Lake

When anyone says **"Oh Tauren of the Lake, Give me your wisdom"** in chat, Tauren of the Lake answers in the same channel with a wisdom quote:

> [Moonhoof]: oh tauren of the lake, give me your wisdom
> [You]: The Tauren of the Lake speaks: "The deepest lakes are the quietest." - Tauren proverb

Capital letters don't matter, but the words must be exactly the phrase (spaces around it are ignored).

**In a whisper to you**, the short form is enough: **"Give me your wisdom"** gets a quote whispered back. In other channels the short form is ignored, since it could be meant for anyone.

## Use

- `./install.sh` links this folder into WoW Forever's AddOns folder (once).
- **Party, raid, instance, guild and officer chat, and whispers** are answered by themselves, about a second after the question.
- **/say, /yell (outside instances) and numbered channels (General, Trade, ...)**: the game only lets an addon speak there after a click or a key press. A small window pops up ("Moonhoof asks for wisdom in /say") with a **Speak the wisdom** button. Click it, press its key (Key Bindings > AddOns > "Speak the waiting wisdom"), or type `/tol speak`. Right-click the window to dismiss it. It goes away by itself after 60 s.
- You can ask yourself: your own messages count too.

| Command | What it does |
| --- | --- |
| `/tol` | Status: on or off, channels, cooldown, prefix, how many quotes were used |
| `/tol on\|off` | Listen for the phrase (default on) |
| `/tol test` | Show a quote to you only |
| `/tol speak` | Send the answer waiting for a click |
| `/tol channel <name> on\|off` | Answer in `say`, `yell`, `party`, `raid`, `instance`, `guild`, `officer`, `whisper`, `channel` (all on by default) |
| `/tol cooldown <0-120>` | Seconds between two answers (default 8), so nobody can spam you into a chat mute |
| `/tol prefix <text>\|off\|default` | Text before each quote (default "The Tauren of the Lake speaks: ") |
| `/tol log [n]`, `level`, `echo`, `clear` | The action log (also in `WTF/Account/<ACCOUNT>/SavedVariables/TaurenOfTheLake.lua`) |

## Several copies in one group

If others in your group or guild run the addon too, only one of you answers. When the phrase is heard, each copy sends a hidden addon message with a random roll to the group (or guild), and after one second only the highest roll answers. Strangers in /say who aren't in your group can't be reached that way, so two of you might both get the Speak button.

## The quotes

1,758 short quotes in `Quotes.lua` (at most 120 characters and 2 sentences, so every answer is one easy-to-read chat line), shuffled into a deck that is saved between sessions, so none repeats until all have been used.

- 88 original proverbs written for this addon (`tools/proverbs.txt`).
- 1,670 from the [Quotable](https://github.com/quotable-io/data) collection (sourced from Wikiquote), cleaned for WoW chat. Quotes tagged Politics, Religion, Social Justice or War are left out.

In chat every quote is signed "Tauren proverb" or "Tauren of the Lake" (picked at random), never by its real author: it's the lake speaking. The real authors stay in `Quotes.lua`, for credit.

Add your own: add lines to `tools/proverbs.txt`, then rebuild:

```sh
curl -sSLo /tmp/quotes.json https://raw.githubusercontent.com/quotable-io/data/master/data/quotes.json
python3 tools/build_quotes.py /tmp/quotes.json
```

The build script drops quotes that are longer than 120 characters or 2 sentences. A very long custom prefix could still push a reply past 255 bytes; it is then split into two chat messages at a space.

## Status

v0.1.0, 2026-11-29. Passes the sandbox use cases `TaurenOfTheLake/party-wisdom`, `click-to-speak` and `one-answer`. **Not tested in game yet.** Check these first:

1. Does a party member's question get an answer in party chat?
2. Does the Speak button send in /say? (If the client blocks it, `/tol log` shows the attempt.)
3. With two copies in a group, does only one answer?
