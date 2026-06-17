#!/bin/bash
# terminal-cc-notifier installer.
# Copies the board + hooks into ~/.claude/, MERGES the hook entries into
# ~/.claude/settings.json (append, never clobber), points SwiftBar at the
# plugin, and installs missing deps. Safe to re-run (idempotent).
set -eo pipefail

[ "$(uname)" = "Darwin" ] || { echo "macOS only (uses afplay / System Events)." >&2; exit 1; }

REPO="$(cd "$(dirname "$0")" && pwd)"
CLAUDE="$HOME/.claude"
SETTINGS="$CLAUDE/settings.json"
PLUGINS="$CLAUDE/swiftbar-plugins"
HOOKS="$CLAUDE/hooks"

echo "==> Installing dependencies (skips any already present)"
if ! command -v brew >/dev/null 2>&1; then
    echo "  Homebrew not found — install it from https://brew.sh, then re-run." >&2; exit 1
fi
[ -d "/Applications/SwiftBar.app" ] || brew install --cask swiftbar
command -v terminal-notifier >/dev/null 2>&1 || brew install terminal-notifier
command -v jq >/dev/null 2>&1 || brew install jq
command -v jq >/dev/null 2>&1 || { echo "jq is required." >&2; exit 1; }

echo "==> Copying scripts into ~/.claude"
mkdir -p "$HOOKS" "$PLUGINS" "$CLAUDE/agent-status/awaiting" "$CLAUDE/sounds"
cp "$REPO"/claude/hooks/*.sh "$HOOKS"/ && chmod +x "$HOOKS"/awaiting-state.sh "$HOOKS"/focus-window.sh "$HOOKS"/notify.sh
cp "$REPO"/claude/swiftbar-plugins/*.sh "$PLUGINS"/ && chmod +x "$PLUGINS"/*.sh
if [ -f "$CLAUDE/cc-notifier.conf" ]; then
    echo "  kept existing ~/.claude/cc-notifier.conf (your settings preserved)"
else
    cp "$REPO/claude/cc-notifier.conf" "$CLAUDE/cc-notifier.conf"
    echo "  wrote ~/.claude/cc-notifier.conf (edit TERM_APP for your terminal)"
fi

echo "==> Merging hooks into $SETTINGS (append, idempotent)"
[ -f "$SETTINGS" ] || echo '{}' > "$SETTINGS"
add_hook() {  # event  command  [matcher]
    local event="$1" cmd="$2" matcher="${3:-}" entry
    if [ -n "$matcher" ]; then
        entry=$(jq -n --arg m "$matcher" --arg c "$cmd" '{matcher:$m, hooks:[{type:"command", command:$c}]}')
    else
        entry=$(jq -n --arg c "$cmd" '{hooks:[{type:"command", command:$c}]}')
    fi
    jq --arg event "$event" --argjson entry "$entry" '
        .hooks //= {} |
        .hooks[$event] = ((.hooks[$event] // []) | map(select(. != $entry)) + [$entry])
    ' "$SETTINGS" > "$SETTINGS.tmp" && mv "$SETTINGS.tmp" "$SETTINGS"
}
add_hook PreToolUse      "bash $HOOKS/awaiting-state.sh" "AskUserQuestion|ExitPlanMode"
add_hook PostToolUse     "bash $HOOKS/awaiting-state.sh" "AskUserQuestion|ExitPlanMode"
add_hook UserPromptSubmit "bash $HOOKS/awaiting-state.sh"
add_hook Stop            "bash $HOOKS/notify.sh stop"
jq . "$SETTINGS" >/dev/null && echo "  settings.json valid ✓"

echo "==> Pointing SwiftBar at the plugin folder"
CUR="$(defaults read com.ameba.SwiftBar PluginDirectory 2>/dev/null || true)"
if [ -z "$CUR" ]; then
    defaults write com.ameba.SwiftBar PluginDirectory "$PLUGINS"
    echo "  set SwiftBar PluginDirectory -> $PLUGINS"
elif [ "$CUR" = "$PLUGINS" ]; then
    echo "  SwiftBar already pointed at $PLUGINS ✓"
else
    echo "  ! SwiftBar already uses a plugin folder: $CUR"
    echo "    Either repoint it to $PLUGINS, or copy the plugin in:"
    echo "      cp \"$PLUGINS/cc-notifier.2s.sh\" \"$CUR/\""
fi

cat <<EOF

==> Done. Final steps:
  1. Open SwiftBar (first launch) and grant it Accessibility:
       System Settings → Privacy & Security → Accessibility → enable SwiftBar AND your terminal.
  2. Edit ~/.claude/cc-notifier.conf — set TERM_APP to your terminal (default: Ghostty).
  3. Run each Claude Code session in its OWN window (not tabs) so the board can
     track them per-session.
  4. New Claude sessions pick up the hooks automatically.

Refresh SwiftBar:  open "swiftbar://refreshallplugins"
EOF
