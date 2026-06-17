#!/bin/bash
# Optional desktop notification + sound for a Claude Code event.
# Usage (from a hook): notify.sh <stop|session-start|notification>
#
# Config (~/.claude/cc-notifier.conf):
#   DESKTOP_NOTIFY=1            # 1 = terminal-notifier alert on Stop, 0 = off
#   SOUND_PACK="claude-created" # dir under ~/.claude/sounds/<pack>/ with <event>.wav; "" = no sound
#   SOUND_VOLUME="0.5"
#
# Resilient: backgrounds afplay/terminal-notifier, never blocks, always exits 0.

CONF="$HOME/.claude/cc-notifier.conf"; [ -f "$CONF" ] && . "$CONF"
DESKTOP_NOTIFY="${DESKTOP_NOTIFY:-1}"
SOUND_PACK="${SOUND_PACK:-}"
SOUND_VOLUME="${SOUND_VOLUME:-0.5}"

EVENT="$1"
input="$(cat 2>/dev/null)"

# sound (if a pack with this event's file is configured)
if [ -n "$SOUND_PACK" ]; then
    f="$HOME/.claude/sounds/$SOUND_PACK/$EVENT.wav"
    [ -f "$f" ] && ( afplay -v "$SOUND_VOLUME" "$f" >/dev/null 2>&1 & )
fi

# desktop notification on the "done" ping
if [ "$EVENT" = "stop" ] && [ "$DESKTOP_NOTIFY" = "1" ]; then
    tn="$(command -v terminal-notifier)"
    if [ -n "$tn" ]; then
        name="done"
        JQ="$(command -v jq)"
        if [ -n "$JQ" ]; then
            cwd="$(printf '%s' "$input" | "$JQ" -r '.cwd // empty' 2>/dev/null)"
            [ -n "$cwd" ] && name="$(basename "$cwd")"
        fi
        ( "$tn" -title "Claude · $name" -message "finished" -group "cc-$name" >/dev/null 2>&1 & )
    fi
fi
exit 0
