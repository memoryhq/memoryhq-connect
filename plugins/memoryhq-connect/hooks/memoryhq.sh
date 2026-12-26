# Runs at the start of a session (load) and after each turn (save), in Claude Code and in Codex.
# It hands what the app gives a hook to Memory HQ. On "load" it prints the notes that come back, and on "save" nothing.
# Whatever goes wrong, it is silent and successful, so no session fails because of it. The start of a session waits for the
# notes at most 2 seconds. Saving runs in the background, and nobody waits for it.

setting=${CLAUDE_PLUGIN_OPTION_KEY:-}
unset CLAUDE_PLUGIN_OPTION_KEY
# Claude Code on Windows runs this in Git Bash. Its home can be another folder than the one where the installer put the key.
home=$HOME
[ "${OSTYPE:-}" != msys ] || home=${USERPROFILE:-$HOME}
# The file comes first, as in .mcp.json, so that a new key in it counts for the hooks and the connection. Codex has only the
# file: it keeps no secret of a plugin. Claude Code can keep the key itself.
for key in "$(cat "$home/.config/memoryhq/key" 2>/dev/null)" "$setting" ''; do
  case $key in
    *[!A-Za-z0-9_-]*) ;;
    mhq_*) break ;;
  esac
done
[ -n "$key" ] || exit 0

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
