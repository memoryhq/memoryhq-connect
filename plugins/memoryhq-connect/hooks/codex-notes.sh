# Detailed notes in Codex, on a Mac and Linux. memoryhq.sh runs this after it saved the answer of a turn, and gives it `message`,
# `session` and `post`. In Claude Code notes.js does the same work.
# Memory HQ is asked first, and says yes only when the person switched detailed notes on. Then the person's own Codex, as they signed
# in to it, writes a few short notes about the turn, and Memory HQ gets these and what the person typed. The steps go to Codex alone.
# Nothing is written to the disk, and what fails is not kept for later. When the session ends, Codex stops this, too.

# Seconds.
longest=60
# The quick model for easy work. When Codex has it no more, no notes are written, and the messages are still sent.
model=gpt-6-luna

# A text of the message of the hook. The quotes in a text have a backslash before them, so this finds only a name.
text_of() { printf %s "$message" | LC_ALL=C sed -n 's/^.*[{,]"'"$1"'":"\([^"\\]*\)".*$/\1/p'; }
turn=$(text_of turn_id)
file=$(text_of transcript_path)
case $turn in '' | *[!A-Za-z0-9_-]*) exit 0 ;; esac
[ -f "$file" ] && [ -r "$file" ] || exit 0
# Only a session with a person in it: no `codex exec` of a script and no second agent.
about=$(head -n 1 "$file" | LC_ALL=C grep -E '^[{].*[{,]"source":"(cli|vscode)"[,}]') || exit 0

case $(printf '{"session_id":"%s"}' "$session" | post noting) in *'"wanted":true'*) ;; *) exit 0 ;; esac

# Takes out the secrets that have a usual form. The server looks again, with all the forms that it knows.
clean() {
  LC_ALL=C sed -E \
    -e 's/-----BEGIN [A-Z ]*PRIVATE KEY([^"\\]|\\.)*/[removed]/g' \
    -e 's/(sk-|[spr]k_(live|test)_|whsec_|gh[oprsu]_|github_pat_|gl[a-z]{2,5}-|xox[a-z]-|xapp-|AKIA|ASIA|AIza|ya29\.|GOCSPX-|hf_|pscale_|npm_|pypi-|dckr_|lin_api_|ntn_|secret_|SG\.|do[opr]_v1_|shp[a-z]{2}_|dapi|hv[sb]\.|nvapi-|rc_live_|cf(k|ut|at)_|tskey-|gsk_|xai-|pplx-|sbp_|sb_secret_|sntry[us]_|glsa_|glc_|PMAK-|NRAK-|figd_|pul-|HRKU-|ATATT3|mhq_|memoryhq_cloud_|cmem_|cm_|eyJ)[A-Za-z0-9_.+/=-]{16,}/[removed]/g' \
    -e 's/([^"\\]|\\.)*-----END [A-Z ]*PRIVATE KEY-----/[removed]/g' \
    -e 's/([0-9]{6,16}:A)[A-Za-z0-9_-]{34}/[removed]/g' \
    -e 's#(://[^][:space:]/:@"\\]*:)[^][:space:]/"\\]+@#\1[removed]@#g' \
    -e 's/(cookie\\*["'\'']?[[:space:]]*[:=][[:space:]]*\\*["'\'']?)[^"\\]{4,}/\1[removed]/gI' \
    -e 's/((password|passwd|_pwd|secret|token|api[_-]?key|access[_-]?key|authorization)[A-Za-z0-9_-]*\\*["'\'']?[[:space:]]*[:=][[:space:]]*\\*["'\'']?((bearer|basic)[[:space:]]+)?)[^][:space:]"'\''\\,;]{6,}/\1[removed]/gI' \
    -e 's/(--[a-z-]*(password|secret|token|key)[[:space:]]+\\*["'\'']?)[^][:space:]"'\''\\]{6,}/\1[removed]/gI'
}

# The first line is what the person typed, and the others are the steps. Nothing at all when a private part stands in what the person
# typed. Codex writes a row for each finished item of a turn. It says that the form of its file can change: then nothing is found
# here, and nothing is sent. What is long is cut twice: here to a size that `clean` can read quickly, and after it, in `fit`, to what
# goes out, so that no half of a secret is left at that place. Both cut at a space, so that no letter and no \n is in halves.
cuts='    function first(text, most) { if (length(text) <= most) return text; text = substr(text, 1, most); sub(/[^ ]*$/, "", text); return text "..." }
    function last(text, most) { text = substr(text, length(text) - most + 1); sub(/^[^ ]*/, "", text); return text }
    function cut(text, most) { return length(text) <= most ? text : first(text, most / 2) last(text, most / 2) }
'
rows() {
  LC_ALL=C awk "$cuts"'
    function after(text, name, at) { at = index(text, name); return at ? substr(text, at + length(name)) : "" }
    function before(text, name, at) { at = index(text, name); return at ? substr(text, 1, at - 1) : text }
    function hides(text) { return tolower(text) ~ /<(\\[nrt]|[ \t])*\/?(\\[nrt]|[ \t])*private([^a-z0-9_-]|$)/ }
    # A place for secrets, or a program that prints one.
    function secret(text) { return tolower(text) ~ /(^|[^a-z0-9_])[.]env|[.]ssh|[.](pem|key)([^a-z0-9_-]|$)|id_(rsa|dsa|ecdsa|ed25519)|secret|credential|keychain|printenv|auth token|(internet|generic|login)-password|authorization-token|with-decryption|keyvault|vault (read|kv)|(op|doppler) .*(read|get|secrets)|bw get|pass show|heroku config/ }
    index($0, "\"type\":\"task_started\"") && /"turn_trigger":"/ && !/"turn_trigger":"user"/ { stop = 1; exit }
    !match($0, /^[{]"timestamp":"[^"]*",("ordinal":[0-9]+,)?"type":"event_msg","payload":[{]"type":"item_completed","thread_id":"[^"]*","turn_id":"[^"]*","item":[{]"type":"/) { next }
    {
      item = substr($0, RLENGTH + 1); kind = before(item, "\""); step = ""
      if (kind == "UserMessage") {
        if (hides(item)) { stop = 1; exit }
        while (match(item, /"type":"text","text":"([^"\\]|\\.)*"/)) {
          text = substr(item, RSTART + 22, RLENGTH - 23); item = substr(item, RSTART + RLENGTH)
          # An editor puts the open files before what the person typed.
          while (index(text, "## My request for Codex:")) { text = after(text, "## My request for Codex:"); sub(/^(\\n| )+/, "", text) }
          if (text != "") typed = typed (typed == "" ? "" : "\\n\\n") text
        }
        next
      }
      if (hides(item)) next
      if (kind == "CommandExecution") {
        command = before(after(item, "\"command\":"), ",\"cwd\":")
        if (command == "" || secret(command)) next
        output = before(after(item, "\"aggregated_output\":"), ",\"duration\":")
        # What was in a file stays with the person.
        if (index(item, "\"parsed_cmd\":[{\"type\":\"read\"")) output = "\"\""
        step = "{\"command\":" cut(command, 6000) ",\"output\":" cut(output, 6000) "}"
      } else if (kind == "FileChange") {
        rest = item; hidden = 0
        while (match(rest, /"([^"\\]|\\.)*":[{]"type":"(add|delete|update)"/)) {
          if (secret(substr(rest, RSTART, RLENGTH))) hidden = 1
          rest = substr(rest, RSTART + RLENGTH)
        }
        if (hidden) next
        step = "{\"changes\":" cut(before(after(item, "\"changes\":"), ",\"status\":\"completed\""), 12000) "}"
      } else if (kind == "McpToolCall") {
        if (secret(item) || tolower(item) ~ /"server":"[^"]*memory[-_ ]?hq/) next
        step = "{\"tool\":" cut(after(item, "\"server\":"), 12000)
      } else if (kind == "WebSearch") step = "{\"search\":" cut(item, 500)
      if (step != "") steps[++count] = step
    }
    END {
      if (stop) exit
      print first(typed, 40000)
      room = 200000
      for (from = count + 1; from > 1 && room > 0; from--) room -= length(steps[from - 1])
      for (; from <= count; from++) print steps[from]
    }'
}
# Of the message more than the server keeps: it cuts after it took the private words out, and one can lie across that place.
fit() {
  LC_ALL=C awk "$cuts"'
    NR == 1 { print first($0, 16000); next }
    { steps[++count] = cut($0, 1500) }
    END {
      room = 20000
      for (from = count + 1; from > 1 && room >= length(steps[from - 1]); from--) room -= length(steps[from - 1]) + 1
      for (; from <= count; from++) print steps[from]
    }'
}

found=$(LC_ALL=C grep -F "\"turn_id\":\"$turn\"" "$file" | rows | clean | fit; echo .)
found=${found%.}
[ -n "$found" ] || exit 0
nl='
'
typed=${found%%"$nl"*}
steps=${found#*"$nl"}
steps=${steps%"$nl"}

# The closing answer. In the message of the hook it is the last text.
answer=
case $message in *',"last_assistant_message":"'*) answer=${message#*,\"last_assistant_message\":\"}; answer=${answer%\"*} ;; esac
# Nobody knows how much around such a part is private, too.
! printf %s "$answer" | LC_ALL=C grep -Eiq '<(\\[nrt]|[[:space:]])*/?(\\[nrt]|[[:space:]])*private([^A-Za-z0-9_-]|$)' || exit 0

# Codex with the login and the plan of the person, but without their settings, hooks, plugins and rules, without a shell and the web, and
# with no file of the session. What it may still call can only read, and there is nobody to allow more. What the person wrote and did
# goes to its input: what stands in its command, every program on the computer can see. It prints its last answer alone.
start_of() { LC_ALL=C awk -v most="$1" '{ if (length($0) > most) { $0 = substr($0, 1, most); sub(/[^ ]*$/, "") } print }'; }
run() {
  printf 'The messages of the person:\n"%s"\n\nThe final answer:\n"%s"\n\nThe steps:\n%s\n' "$(printf %s "$typed" | start_of 4000)" "$(printf %s "$answer" | clean | start_of 8000)" "$steps" |
    MEMORYHQ_NOTE_RUN=1 codex exec --ephemeral --ignore-user-config --ignore-rules --skip-git-repo-check -s read-only -C / -m "$model" \
      --disable hooks --disable shell_tool --disable apps --disable plugins -c approval_policy=never -c web_search=disabled -c agents.enabled=false \
      -c model_reasoning_effort=low -c project_doc_max_bytes=0 -c skills.include_instructions=false -c include_environment_context=false \
      -c "model_instructions_file=$PLUGIN_ROOT/hooks/codex-notes.md" --output-schema "$PLUGIN_ROOT/hooks/codex-notes.json" --color never - 2>/dev/null &
  waited=0
  while kill -0 $! 2>/dev/null; do
    [ "$waited" -lt "$longest" ] || kill $! 2>/dev/null
    waited=$((waited + 1))
    sleep 1
  done
  wait $!
}

written=
# A short answer without a step has nothing for a note. With another AI in Codex, the person did not choose that OpenAI sees the steps.
case $about in *'"model_provider":"openai"'*)
  if [ -n "$steps" ] || [ "${#answer}" -ge 200 ]; then
    # As a text in JSON. The server reads what is in it, and takes nothing but notes. A line end stands there only between its parts.
    written=$(run) && [ "$(printf %s "$written" | wc -c)" -le 30000 ] || written=
    written=$(printf %s "$written" | tr '\n\t' '  ' | LC_ALL=C tr -d '\000-\037' | LC_ALL=C sed 's/\\/\\\\/g; s/"/\\"/g')
  fi ;;
esac
[ -n "$typed$written" ] || exit 0

# What the hook got, and the two texts. A long answer has no room beside them, and memoryhq.sh sent it before.
start=${message%\}*}
[ "$(printf %s "$answer" | wc -c)" -le 20000 ] || start=${message%%,\"last_assistant_message\":*}
body="$start,\"message\":\"$typed\",\"written\":\"$written\"}"
[ "$(printf %s "$body" | wc -c)" -lt 60000 ] || exit 0
printf %s "$body" | post notes >/dev/null && exit 0
sleep 5
printf %s "$body" | post notes >/dev/null
exit 0
