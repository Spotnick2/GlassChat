# Glass Chat

A liquid-glass chat for **World of Warcraft: Forever**: Blizzard's own chat windows on a dark,
see-through glass panel, with class-coloured names, a focus mode to search and copy what was said,
click-to-copy web addresses, and a tab of their own for addons that flood chat. Small and
streamlined on purpose.

![Glass Chat's window: guild chat with levels before the names, timestamps, and the tab strip with the search and copy icons](https://media.forgecdn.net/attachments/2233/308/chat-png.png)

Install it, then `/reload`. Every setting is under Esc > Options > AddOns > Glass Chat, or
`/gchat options`.

## New in 1.0.1

Up no longer brings back a `/target`, `/cast`, `/use` or `/focus`, which the game refused with an
error blaming Glass Chat. Use **Alt+Up**, the game's own history, for the ones you typed since your
last login or `/reload`.

## Features

**The look:** a glass panel behind each chat window, its tabs and its input box, on Glass UI's
clear glass by default (or smoked, class-coloured, or the older dark look). The selected tab is
gold or ice blue. With nothing to read, the panel fades to a faint veil. With Glass UI installed
the chat can follow its look. The voice buttons become compact glass buttons.

**Focus mode:** freeze a window in a glass window and search it, filter it by kind, source addon
and time, copy it, or export it. Click an addon's `[Name]` in chat to see only its lines.

![Focus mode: a frozen window with its search box, source and kind filters, and the Export, Select all and Close buttons](https://media.forgecdn.net/attachments/2233/309/focus-mode-png.png)

**Copy:** a Copy button on each tab strip opens the window's text without colours or link codes,
already selected for Ctrl+C.

**Smart tabs:** an addon that prints 20 lines within a minute is offered its own tab, for the
session or for good. Nothing opens while the game loads.

**Names and links:**
- class colours on player names;
- zone channels drop the zone: `[1. General]`;
- a known player's level before their name, `[60:Name]`;
- click a web address to copy it;
- a time on every line.

**History:** Up and Down recall what you sent (Alt+Up for a `/target` or `/cast`), and each window keeps 1000 lines instead of 128.
Optionally (`/gchat keep on`) what players said comes back after a `/reload` or login. Addon and
system lines are never kept.

**Alerts:** a sound and a flashing taskbar icon when chat mentions your first name, your surname
or your words, and the tell sound on every whisper. A green `!` beside the chat lists what you missed.

**One layout for every character:** `/gchat layout save`, then accept the offer on your other
characters.

**Spam & Ignore (included plugin):** ignores by character rather than name, mutes and a spam score
for public chat only (it only watches until you turn hiding on), and lists shared with your other
WoW accounts.

## The full guide

Every command and option, the known limits and troubleshooting are in the
[full guide on GitHub](https://github.com/Spotnick2/GlassChat#readme). `/gchat help` lists the
commands in game.

Found a bug, or have an idea? Open a
[GitHub issue](https://github.com/Spotnick2/GlassChat/issues).
