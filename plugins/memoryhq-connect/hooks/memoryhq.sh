# Runs at the start of a session (load) and after each turn (save), in Claude Code and in Codex.
# It hands what the app gives a hook to Memory HQ. On "load" it prints the notes that come back, and on "save" nothing.
# Whatever goes wrong, it is silent and successful, so no session fails because of it. The start of a session waits for the
# notes at most 2 seconds. Saving runs in the background, and nobody waits for it.

key=${CLAUDE_PLUGIN_OPTION_KEY:-}
unset CLAUDE_PLUGIN_OPTION_KEY
# Codex has no place for a secret of a plugin, so there the key stands in a file. Claude Code can use the same one.
[ -n "$key" ] || key=$(cat "$HOME/.config/memoryhq/key" 2>/dev/null)
case $key in
  *[!A-Za-z0-9_-]*) exit 0 ;;
  mhq_*) ;;
  *) exit 0 ;;
esac

# Only Codex sets PLUGIN_ROOT.
app=claude-code
[ -z "${PLUGIN_ROOT:-}" ] || app=codex

most=5
[ "$1" != load ] || most=2

# The address stands here and in no setting, so that no project can have the key sent somewhere else.
# curl reads the key and the message from its input: what stands in its command, every program on the computer can see.
answer=$(
  {
    printf 'header = "Authorization: Bearer %s"\ndata-binary = "' "$key"
    tr -d '\r\n' | LC_ALL=C sed 's/\\/\\\\/g; s/"/\\"/g' | tr -d '\r\n'
    printf '"\n'
  } | curl -q -s -f --max-time "$most" -A "$app/memoryhq-connect" -H 'Content-Type: application/json' -K - "https://app.memoryhq.io/api/hooks/$1" 2>/dev/null
) && [ "$1" = load ] && [ -n "$answer" ] && printf '%s\n' "$answer"
exit 0
