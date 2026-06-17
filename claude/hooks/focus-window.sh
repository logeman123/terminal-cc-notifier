#!/bin/bash
# Focus the terminal window whose title contains the given task text, via macOS
# Accessibility (System Events: bring the app frontmost + AXRaise the window).
# Invoked by the SwiftBar board when you click a session row. The match string
# is passed as $1 and handed to AppleScript via an env var so spaces/punctuation
# need no escaping. Works for any terminal app (no static app reference) — set
# TERM_APP in ~/.claude/cc-notifier.conf.
#
# Requires: SwiftBar (whoever runs this) granted Accessibility in
# System Settings → Privacy & Security → Accessibility.

CONF="$HOME/.claude/cc-notifier.conf"; [ -f "$CONF" ] && . "$CONF"
TERM_APP="${TERM_APP:-Ghostty}"

stub="$1"
[ -z "$stub" ] && exit 0

STUB="$stub" TERM_APP="$TERM_APP" osascript <<'OSA' >/dev/null 2>&1
set theStub to (system attribute "STUB")
set termApp to (system attribute "TERM_APP")
tell application "System Events"
    if exists (process termApp) then
        tell process termApp
            set frontmost to true
            try
                set w to (first window whose name contains theStub)
                perform action "AXRaise" of w
            end try
        end tell
    end if
end tell
OSA
exit 0
