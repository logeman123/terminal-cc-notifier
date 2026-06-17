#!/bin/bash
# Remove terminal-cc-notifier: strips its hook entries from settings.json and
# deletes the copied scripts. Leaves SwiftBar, brew deps, your cc-notifier.conf,
# and any sound packs in place (remove those manually if you want).
set -eo pipefail

CLAUDE="$HOME/.claude"
SETTINGS="$CLAUDE/settings.json"
HOOKS="$CLAUDE/hooks"

if [ -f "$SETTINGS" ] && command -v jq >/dev/null 2>&1; then
    echo "==> Removing our hook entries from $SETTINGS"
    jq '
      if .hooks then
        .hooks |= with_entries(
          .value |= map(select(
            ([.hooks[]?.command] | any(test("/\\.claude/hooks/(awaiting-state|notify)\\.sh")) | not)
          ))
        )
        | .hooks |= with_entries(select((.value | length) > 0))
      else . end
    ' "$SETTINGS" > "$SETTINGS.tmp" && mv "$SETTINGS.tmp" "$SETTINGS"
    jq . "$SETTINGS" >/dev/null && echo "  settings.json valid ✓"
fi

echo "==> Removing copied scripts"
rm -f "$HOOKS/awaiting-state.sh" "$HOOKS/notify.sh" "$HOOKS/focus-window.sh"
rm -f "$CLAUDE/swiftbar-plugins/cc-notifier.2s.sh"

echo "==> Done. (Left in place: SwiftBar, brew deps, ~/.claude/cc-notifier.conf, sounds.)"
echo "    Refresh SwiftBar:  open \"swiftbar://refreshallplugins\""
