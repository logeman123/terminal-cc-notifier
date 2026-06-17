#!/bin/bash
# Tracks the "awaiting your answer" state per Claude Code session for the board.
#
# A pending AskUserQuestion/ExitPlanMode is NOT written to the transcript until
# it's answered, so the transcript can't reveal it — this hook is the only
# signal. Wired (by install.sh) to:
#   PreToolUse  (AskUserQuestion|ExitPlanMode) -> raise awaiting
#   PostToolUse (AskUserQuestion|ExitPlanMode) -> clear (answered)
#   UserPromptSubmit                           -> clear (belt + suspenders)
#
# The board correlates by hashing the window TITLE; we key the flag by a sha1 of
# the session's aiTitle (the transcript's ai-title record), which equals the
# terminal window title Claude Code sets. So the board hashes the window title
# and checks for the flag file.
#
# Resilient: never `set -e`, always exit 0, degrades if jq is missing.

input=$(cat)
JQ="$(command -v jq)"
[ -z "$JQ" ] && exit 0

event=$("$JQ" -r '.hook_event_name // empty' <<<"$input" 2>/dev/null)
tool=$("$JQ" -r '.tool_name // empty' <<<"$input" 2>/dev/null)
transcript=$("$JQ" -r '.transcript_path // empty' <<<"$input" 2>/dev/null)

dir="$HOME/.claude/agent-status/awaiting"
mkdir -p "$dir"

# aiTitle from the transcript (last ai-title record; field is "aiTitle") ==
# the terminal window title.
aititle=""
if [ -n "$transcript" ] && [ -f "$transcript" ]; then
    aititle=$(grep '"type":"ai-title"' "$transcript" 2>/dev/null | tail -1 | "$JQ" -r '.aiTitle // .title // empty' 2>/dev/null)
fi
[ -z "$aititle" ] && exit 0

slug=$(printf '%s' "$aititle" | shasum 2>/dev/null | cut -c1-16)
[ -z "$slug" ] && exit 0
flag="$dir/$slug.flag"

case "$event" in
    PreToolUse)
        case "$tool" in
            AskUserQuestion|ExitPlanMode) date +%s > "$flag" 2>/dev/null ;;
        esac
        ;;
    PostToolUse)
        case "$tool" in
            AskUserQuestion|ExitPlanMode) rm -f "$flag" 2>/dev/null ;;
        esac
        ;;
    UserPromptSubmit)
        rm -f "$flag" 2>/dev/null
        ;;
esac
exit 0
