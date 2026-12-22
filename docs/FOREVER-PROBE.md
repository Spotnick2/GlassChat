# ChatProbe results

Measured with `Tools/ChatProbe` on **1.60.1.70205** (2026-10-03), open world, Prat disabled from item 2 on.
The raw log is `WTF\Account\<account>\SavedVariables\ChatProbe.lua`. Item numbers match
`docs/PLAN.md`.

**Running it (since ForeverProbe):** ChatProbe is a ForeverProbe module (`..\ForeverProbe`,
`docs/GUIDE.md`; the cross-project entry point is `C:\Projects\WoW\References\Docs\PROBES.md`).
`/cprobe` is gone: the commands are `/fp chat <item>` (`/fp chat` lists them).
1. `pwsh Tools\deploy.ps1 -Probe` deploys ForeverProbe and ChatProbe, through ForeverProbe's
   `deploy.ps1 -Module` (it lints the module and stamps `## X-FP-Commit`). `/reload`.
2. `/fp` opens the console **before** an experiment. The diagnostics land there and in
   `ChatProbeDB.log`, never in chat. Only the chat stimuli (item 4's link, item 8's routed line)
   are written to chat, on purpose. Blocked actions are ForeverProbe's baseline lines, in the same
   console.
3. To hand lines over: **Freeze**, then **Select all** and Ctrl+C. The log survives a `/reload`
   (chat history doesn't); read the file after a reload or an exit.

| # | Question | Result |
|---|---|---|
| 1 | Stock chat state | `chatClassColorOverride = "0"` (always colour by class), so `ShouldColorChatByClass` is true even though every `ChatTypeInfo[t].colorNameByClass` reads false. `MaxLines = 128` on all 10 frames, and General was full. Every `ChatFrameUtil` filter API, `CopyToClipboard`, `C_StringUtil.StripHyperlinks`, `EventRegistry` and `GetPlayerInfoByGUID` are present. `ChatFrame_MessageEventHandler` and `ChatFrame_OnHyperlinkShow` are absent. |
| 2 | `CopyToClipboard` from addon code | **Forbidden.** The game raises `ADDON_ACTION_FORBIDDEN … 'UNKNOWN()'`, blamed on ChatProbe, and the `pcall` still returns ok with nil. Nothing reaches the clipboard. |
| 3 | Drag-select copy (`SetTextCopyable`) | Chat frames are created with `enableMouse="false"` (FloatingChatFrame.xml:443), so nothing can be selected. With `ChatFrame1:EnableMouse(true)` (from `/run`), selecting works, but Blizzard's own `CopyToClipboard` call (ScrollingMessageFrame.lua:403) is **forbidden**, blamed on GlassPanel (the taint holder of that path). |
| 4 | Addon link click | **Works.** A `|Haddon:chatprobe:hello|h` click reaches `EventRegistry "SetItemRef"` with the button (`LeftButton` / `RightButton`), and a `hooksecurefunc("SetItemRef")` sees it too. No error, no tooltip. |
| 5 | Payload secrecy, filters | Open world, in and out of combat (SAY, LOOT): text, sender, lineID and GUID are **plain**, and `InChatMessagingLockdown()` is false. `GetPlayerInfoByGUID` gives the class. The message filter ran once per event (4/4), and the sender-name filter ran (6 calls). **Dungeon: pending.** |
| 6 | Scrollback reads | `GetMessageInfo` works on every frame; 0 secret lines, and `HasSecretValues` is false. **`/reload` empties chat history** (General dropped from 128 to 21 lines). |
| 7 | Who writes to chat | **Attribution works** (after two parser fixes: a frame line names its file twice, `[Interface/AddOns/X/f.lua]:12: in function <Interface/AddOns/X/f.lua:10>`, and `debugstack(2, …)` still lists the caller, so our own frames come first, two deep). **ASProbe doesn't use `print`:** 197 lines came from `DEFAULT_CHAT_FRAME:AddMessage` (`AltStableProbe/Probe.lua:40`), and the whole AltStable family does the same. A print handler alone misses the owner's main case. |
| 8 | Route print output to a tab | **Works.** `FCF_OpenNewWindow("Probe", true)` opened ChatFrame5 with 0 message groups, and the print handler's lines landed there with no blocked action. **Chat tabs are per character:** after switching characters there was no Probe tab. Whether it survives a relog on the *same* character: *pending*. |
| 9 | Move direct `AddMessage` lines | **Works:** 197/197 AltStableProbe lines were moved and removed, with no error or blocked action. A post-hook copies the line to the tab, then removes one copy from the frame it landed in with the public `RemoveMessagesByPredicate` (ScrollingMessageFrame.lua:45). |

## Consequences for the plan

- **Copy goes through a pre-selected edit box + Ctrl+C**, always (Prat's way). Direct clipboard and
  native drag-select are both closed to addons.
- **Class colours:** the client already colours names by class. M1 only has to keep the CVar at
  `"0"`.
- **Smart tabs** must handle direct `AddMessage` too (item 7), and item 9 tests the move. They use `FCF_OpenNewWindow`, plus `setprinthandler` for `print` lines. Tabs are per character, so an "Always" rule is saved account-wide (`GlassChatDB.routes`), and each character opens (or finds, by name) its own tab the first time that addon prints.
- **Keeping lines across `/reload`** matters more than the plan assumed, because a reload is
  exactly when the owner wants the probe output back.

Addon-agnostic findings are also in the porting guide, under "Chat frames: copy, links, filters
and addon output".

Still open: payload secrecy inside a dungeon (item 5), and whether a tab survives a relog on the
character that made it (item 8; its `chat-cache.txt` lists `WINDOW 5 / NAME Probe`).

## Spam & Ignore S0 (items 10-12, 2026-10-03)

| # | Question | Result |
|---|---|---|
| 10 | Line identity per chat type | **Usable.** SAY, WHISPER, WHISPER_INFORM and PARTY_LEADER, with chat shown in two tabs: every line had a plain positive lineID and a `Player-` GUID, and each reached a filter **exactly twice** (once per window). No lineID was reused for a different text. One decision per (event, lineID) is sound. The probe's trace now survives a `/reload` (the first two runs were lost that way). Channel and emote events weren't covered in this run. |
| 11 | Sender names | arg2 is **"First Surname" (2 words, no realm dash)** for SAY, WHISPER, WHISPER_INFORM and PARTY_LEADER (same realm). |
| 11 | Server ignore with surnames | **Works with "First Surname".** On the target, `UnitName` = "Zoruka" / "Mortalis", `GetUnitName("target", true)` = **"Zoruka Mortalis"**, and `RegionalUniqueNamesEnabled()` = true. `AddIgnore("Zoruka Mortalis")` returned true, `GetIgnoreName` read back the exact "Zoruka Mortalis", `IsIgnoredByGuid` was true, and `DelIgnore` removed it. `IGNORELIST_UPDATE` fired on each change, twice per change. |
| 12 | Ignore-list readiness | `GetNumIgnores()` answered **nil at `ADDON_LOADED`** on 3 of 6 loads, and 0 from `PLAYER_LOGIN` on. **Never read the list before `PLAYER_LOGIN`.** |
| 12 | What the server ignore blocks | The ignorer, Karuzo Elegia, ignored the alt (Zoruka Mortalis, on another account).<br>**Whispers: blocked.** The alt gets `CHAT_MSG_IGNORED` ("... is ignoring you"). The first probe logged that event's text instead of its sender (arg2), so its name format is unmeasured (fixed after Codex's review of #16).<br>**Invites: never reach the ignorer.** The alt sent two invites, the ignorer's probe logged no `PARTY_INVITE_REQUEST` after the ignore, and no group formed (owner). The alt's "Looting set to..." lines were its own pending party.<br>**Duels: blocked** (owner, same layer: no duel arrives, and grouping doesn't work either).<br>**Say: not seen** (owner, same layer as the duel test).<br>Before the ignore, invites and a duel did arrive. `PARTY_INVITE_REQUEST`'s name is "First Surname" (2 words), but **`DUEL_REQUESTED`'s is one word with a dash**, so never match by name there. So the server ignore blocks whispers, say, invites and duels, the last two being what a chat filter can't, which makes S2b (mirroring) worth building later. |
| 13 | Atlases for the chat-menu bubble and the friends button (#7) | **Done:** the owner picked `socialqueuing-icon-group` for the friends button; no frameless bubble exists, so the chat menu's is drawn from fills (`Buttons.lua`). How it was asked: `/fp chat atlases` asks the client which candidate frameless symbols exist (`chatframe-button-icon-*`, `socialqueuing-icon-group`, `groupfinder-icon-friend`, ...) and shows each one found, numbered, in gold, to choose from by eye. |

## The Pearl look (item 14, 2026-10-18)

`/fp steps chat pearl`, the in-game checks of `docs/PEARL-HANDOFF.md` (#101) as a guided procedure,
run #151 on **1.60.1.70450**, with LibGlass r11 and the
`pearl` preset. The procedure saves the owner's opacities, tune values and spam icon first, and
puts them back at the end (`/fp chat pearlrestore` after a stopped run).

| Check | Result |
|---|---|
| Library | LibGlass **11**, preset **pearl**. |
| Readability | Clean on bright and dark ground, at shell 0 and 1 and reading 0 and 1. Class colours, item links and the timestamps stay legible. |
| Header and reading area seam | Owner unsure. The screenshots show the tab strip and the reading area meeting at the separator, with no gap, overlap or darker band. |
| The pills | All five on Pearl. They were **not on one vertical line** (owner): the `!` and the spam icon about 2.5 px left of the voice pills, the friends pill 1.5 px right. `ChatAlertFrame` justifies its stack `LEFT` at the column's width (ChatAlertFrameMixin.lua:5-7, FloatingChatFrame.xml:504), while the voice buttons (27 px) and the chat menu are centred. Fixed in `Buttons.lua` (`Buttons.ColumnOffset`): the side buttons are as wide as the stack with a centred pill, and the friends pill, symbol and count move onto the column's centre. Confirmed aligned in game (within a pixel). |
| Waiting lines | The `!` and the spam icon turn green, pulse and count; a click on each clears it. |
| Glass off / on | Off brings Blizzard's tabs, frames and buttons back. The `!` and the spam icon have no stock look, so they keep a plain tan box. On restores the Pearl look. |
| Copy, focus mode, address box | All three open on Pearl. **The address box draws under the copy window** when both are open (owner): a strata issue, older than Pearl. |
| Combat | No GlassChat failure, and no blocked or forbidden action. |
| Failures | `GlassChat.failures` empty for the whole run. |

## Release audit (section 15, #132; pending, from 2026-11-04)

`/fp steps chat audit` (`Tools/ChatProbe/Audit.lua`), the release audit's in-game questions as one
procedure. Desk findings rest on Blizzard's UI source for **1.60.1.70532**; each item below says
what it decides. The procedure saves the owner's scrollback, timestamps, kept chat, spam icon and
saved tab rule for ChatProbe (Always or Never) first, and puts them back at the end (`/fp chat auditrestore` after a stopped run). It logs counts,
types and times, never what anyone said.

| # | Question | Decides | Result |
|---|---|---|---|
| 15.9 | Blizzard's buffer at exactly its maximum, on the probe's own hidden frame: after a shrink to 128 while full, and after a removal that removes nothing, do five new lines land where an index reaches them? A control does nothing. | Whether F3b is real on the client (source says: a stranded line and a count of max + 1). GlassChat's guards avoid the state either way. | *Pending.* |
| 15.1 | The `AddMessage` hook's cost per line: General filled to its maximum, then 200 plain and 200 stamped lines timed; one buffer walk, on General and on the combat log; `debugstack` attribution. At the owner's scrollback and at 5000. Routing is off for the run. | PR 3: the single-walk fast path and the `debugstack` shortcut are built only if this shows a cost. | *Pending.* |
| 15.3 | The `!` and the spam icon, lit, while Blizzard shows a toast in the same stack. | Whether our side buttons in `ChatAlertFrame` lay out cleanly and draw no blocked action. | *Pending.* |
| 15.5 | `GetGuildRosterInfo(1)`'s returns, by type only. | Whether `Levels.lua`'s Retail order (level 4th, GUID 17th) holds here. | *Pending.* |
| 15.10 | History browsing in combat with an unfinished whisper: `InChatMessagingLockdown()` while browsing, the destination seen, the draft's destination after, a recalled slash command sent. | Whether the attribute writes of the draft restore (`History.lua:77-85`) draw a blocked action or change the destination. | *Pending.* |
| 15.2 | Chat payload secrecy inside a dungeon, in and out of combat (item 5's watcher), and the lowest frame rate in the fight. | Item 5's open half. | *Pending.* |
| 15.4 | After a real logout: the Battle.net friend count at `PLAYER_LOGIN` and 5 s later; does the kept Battle.net name open a whisper? | Keep's two unmeasured claims (CLAUDE.md, Keep.lua). | *Pending.* |
| 15.6 | A tab of the probe's own, after a logout on the same character: does it come back, and does it catch the probe's line? | Item 8's open half, and `tabsCatch`. | *Pending.* |
| 15.7 | Optional, two accounts: settings and layout sent from the other account, received, applied by the offer's link. | The layout ranges (#132 F3) accept what the client really saves. | *Pending.* |
| 15.8 | `/gchat failures` over the session: counts, and any `blocked` or `forbidden` key. | #132 F2's record, in game. | *Pending.* |

## Secure commands from the sent history (section 16, #165; 2026-12-21, 71542)

`/fp steps chat target` (`Tools/ChatProbe/Target.lua`), then the client's own taint log
(`/console taintLog 1`, `Logs\taint.log`). Each attempt is `/target player`, out of combat; "refused"
means `ADDON_ACTION_FORBIDDEN` naming GlassChat and `TargetUnit()`. Reproducing 16.2 needs a
GlassChat from before the fix: since it, Up brings back another line or nothing, so the step is
ended by hand and recorded as `none`, the expected result. 16.7 is the same.

| # | Question | Result |
|---|---|---|
| 16.1 | A typed `/target player` in a fresh session. | **Runs** (session #965-967, no refusal). One earlier run (#962) recorded a refusal, but the owner may have used Up or targeted an NPC first in it: not counted. |
| 16.2 | The same, brought back with GlassChat's Up (`History.lua`, `edit:SetText`). | **Refused.** `taint.log`: "An action was blocked because of taint from GlassChat - TargetUnit()", with `ChatFrame1EditBox:GetText()` as the source: the box's text carries the taint of the code that set it. Also out of combat (2026-12-14, in a dungeon) and in combat (2026-12-12). |
| 16.3 | Typed again right after a refused one. | **Runs** (one refusal logged in session #967 for the sequence typed, Up, typed). Typing the text makes it the player's again: nothing sticks. |
| 16.5 | Typed, then brought back with Blizzard's own Alt+Up, GlassChat's arrows on (the default). | **Runs** (owner, by hand, 2026-12-22, with the fix): the client puts that text back, not an addon. |
| 16.4, 16.6, 16.7 | A recalled emote before a typed `/target`; Alt+Up with GlassChat's arrows off, and after a reload (only replayed lines). | Not measured cleanly (#962's run was mixed up). Not needed for the fix: secure commands are no longer recalled or replayed. |

**What GlassChat does:** a secure command (Blizzard's `IsSecureCmd`) is never recorded, recalled
or replayed into the native history, and Up leaves a typed one alone (#165). Alt+Up repeats one typed since the last login or `/reload`.
