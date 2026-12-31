# Runs at the start of a session (load) and after each turn (save), in Claude Code and in Codex.
# It hands what the app gives a hook to Memory HQ. On "load" it prints the notes that come back, and on "save" nothing.
# Whatever goes wrong, it is silent and successful, so no session fails because of it. The start of a session waits for the
# notes at most 2 seconds. Saving runs in the background, and nobody waits for it. It first asks if Memory HQ wants the answer,
# with the ID of the session alone. The answer itself goes out only after a yes, and is kept nowhere for later.

# The run that writes detailed notes (notes.js) is no session of the person: it loads nothing, and its answer is not saved.
[ -z "${MEMORYHQ_NOTE_RUN:-}" ] || exit 0
setting=${CLAUDE_PLUGIN_OPTION_KEY:-}
# Variables of these names from outside would hand what is in them on to every program.
unset CLAUDE_PLUGIN_OPTION_KEY key message session
# Claude Code on Windows runs this in Git Bash. Its home can be another folder than the one where the installer put the key.
# Git Bash calls itself msys in older versions, and cygwin in newer ones.
home=$HOME
case ${OSTYPE:-} in msys | cygwin) home=${USERPROFILE:-$HOME} ;; esac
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

# Sends its input to one of our addresses, and prints the answer.
# The address stands here and in no setting, so that no project can have the key sent somewhere else.
# curl reads the key and the message from its input: what stands in its command, every program on the computer can see.
post() {
  what=$1
  shift
  {
    printf 'header = "Authorization: Bearer %s"\ndata-binary = "' "$key"
    tr -d '\r\n' | LC_ALL=C sed 's/\\/\\\\/g; s/"/\\"/g' | tr -d '\r\n'
    printf '"\n'
  } | curl -q -s -f --max-time "$most" -A "$app/memoryhq-connect" -H 'Content-Type: application/json' "$@" -K - "https://app.memoryhq.io/api/hooks/$what" 2>/dev/null
}

if [ "$1" = load ]; then
  # How far the clock of the computer is from UTC, for the times in the list that the person sees. Without an answer curl leaves it out.
  answer=$(post load -H "UTC-Offset: $(date +%z 2>/dev/null)") && [ -n "$answer" ] && printf '%s\n' "$answer"
  exit 0
fi

message=$(tr -d '\r\n')
# The session_id of the message itself, not one in a text or further in. First the escaped letters go. Then each quote ends a
# line, so that every second line is a text, and the brackets in those go. Then all that stands in inner brackets goes.
session=$(
  printf %s "$message" | LC_ALL=C sed 's/\\./#/g' | tr '"' '\n' | LC_ALL=C sed -e n -e 's/[][{}]/#/g' | tr '\n' '"' |
    LC_ALL=C sed -e 's/^[[:space:]]*{/,/' -e :a -e 's/[[{][^][{}]*[]}]//' -e ta \
      -e 's/.*,[[:space:]]*"session_id"[[:space:]]*:[[:space:]]*"\([A-Za-z0-9_-]\{1,200\}\)"[[:space:]]*[,}].*/\1/' -e t -e d
)
[ -n "$session" ] || exit 0
# With the status behind it, so that only a whole and plain yes counts.
answer=$(printf '{"session_id":"%s"}' "$session" | post saving -w '%{http_code}') && [ "$answer" = yes200 ] || exit 0
printf %s "$message" | post save >/dev/null
# Detailed notes, if the person wants them. In Claude Code notes.js writes them.
[ "$app" != codex ] || [ ! -f "$PLUGIN_ROOT/hooks/codex-notes.sh" ] || . "$PLUGIN_ROOT/hooks/codex-notes.sh"
exit 0
