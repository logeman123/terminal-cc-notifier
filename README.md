# terminal-cc-notifier

A macOS menu-bar board for keeping track of **multiple Claude Code sessions** running in terminal windows. See at a glance which session is working, which is done, and — crucially — **which one is blocked waiting for your answer**. Click a row to jump straight to that terminal window.

Built for the workflow of running several Claude Code sessions side-by-side (e.g. one per git worktree). It rides on [SwiftBar](https://github.com/swiftbar/SwiftBar) + Claude Code hooks — there's no app to build, just a few scripts.

## Screenshot

The menu bar shows a live count by state; the dropdown lists each session (click a row to focus its window):

<p align="center">
  <img src="docs/board-menubar.png" alt="menu-bar count" width="200"><br><br>
  <img src="docs/board-dropdown.png" alt="session dropdown" width="430">
</p>

## What it shows

A SwiftBar menu-bar item with one row per session:

| | state | meaning |
|---|---|---|
| 🟡 | working / busy | actively generating or running a tool — *or* idle but still running a background shell (e.g. a `run_in_background` job) |
| 🔴 | **awaiting your answer** | blocked on an `AskUserQuestion` / plan approval — needs you |
| 🔵 | just finished | flipped to idle in the last minute (so a fresh finish doesn't blend in) |
| 🟢 | ready | idle / done |

Rows are prefixed with a ticket id (e.g. `[ABC-123]`) pulled from the task title or git branch, and **clicking a row raises that terminal window**.

## How it works

Claude Code already titles each session's terminal window with a status glyph + the task (`✳` idle, an animated spinner glyph while working — Claude Code has changed spinner sets between releases, so the plugin treats any non-`✳` symbol glyph as working). The SwiftBar plugin enumerates your terminal app's windows via macOS Accessibility, reads those titles, and renders the board. The one thing the title *can't* tell you — "is this session waiting on a question right now?" — is supplied by a `PreToolUse` hook, because a pending `AskUserQuestion` isn't written to the transcript until it's answered. The board also keeps a session **yellow while a background shell is still running** even after the turn ends, by matching live `shell-snapshots/snapshot-*` processes back to their session via `~/.claude/sessions/`. Clicking a row uses Accessibility (`AXRaise`) to focus the matching window.

## Requirements

- **macOS**
- **[Claude Code](https://docs.claude.com/en/docs/claude-code)**
- A terminal you run Claude Code in — **Ghostty, iTerm2, Terminal.app, Alacritty, kitty, WezTerm**, etc. (set `TERM_APP`)
- **[SwiftBar](https://github.com/swiftbar/SwiftBar)**, `jq`, and optionally `terminal-notifier` — the installer brings these in via Homebrew
- **Accessibility permission** for SwiftBar **and** your terminal app

> **One session per window.** The board treats each terminal *window* as one session. Terminals that default to *tabs* (iTerm2, Terminal.app) only expose the active tab's title per window — use separate windows for per-session tracking.

## Install

```bash
git clone https://github.com/<you>/terminal-cc-notifier.git
cd terminal-cc-notifier
./install.sh
```

Then:
1. Launch SwiftBar and grant it **Accessibility** (System Settings → Privacy & Security → Accessibility) — enable **SwiftBar** and your **terminal**.
2. Edit `~/.claude/cc-notifier.conf` → set `TERM_APP` to your terminal (default `Ghostty`).
3. Start each Claude session in its own window. New sessions pick up the hooks automatically.

The installer **merges** into your `~/.claude/settings.json` (it appends hook entries, never overwrites existing ones) and is safe to re-run.

## Configure

`~/.claude/cc-notifier.conf`:

| key | default | meaning |
|---|---|---|
| `TERM_APP` | `Ghostty` | macOS process name of your terminal |
| `TICKET_REGEX` | `[A-Z][A-Z0-9]+-[0-9]+` | ticket id to show as a row prefix; empty = none |
| `NEW_SECS` | `60` | how long "just finished" stays blue |
| `SOUND_PACK` | `""` | a folder under `~/.claude/sounds/<pack>/` with `<event>.wav`; empty = silent |
| `SOUND_VOLUME` | `0.5` | |
| `DESKTOP_NOTIFY` | `1` | terminal-notifier alert on finish |

### Sounds (optional)

No sound packs are bundled. To add some, drop a folder of `stop.wav` / `session-start.wav` files into `~/.claude/sounds/<pack>/` and set `SOUND_PACK`. Compatible packs (WAV, named by event) are available in [BMayhew/claude-sound-hooks](https://github.com/BMayhew/claude-sound-hooks) (check its license).

## Uninstall

```bash
./uninstall.sh
```

Removes the scripts and its hook entries from `settings.json`; leaves SwiftBar, Homebrew deps, your config, and sound packs untouched.

## Notes / limitations

- The terminal must expose its window title via Accessibility (`AXTitle`) — nearly all macOS terminals do.
- The ticket-from-branch fallback needs the terminal to expose its cwd via `AXDocument` (OSC-7); Ghostty does, others may not — it degrades gracefully (ticket then comes only from the title).
- iTerm2 / Terminal.app in *tab* mode need separate windows (see above) or a native-AppleScript variant (not included).
