# Detailed notes in Codex on Windows. This does what codex-notes.sh does on a Mac and Linux: that file says why. memoryhq.ps1 runs it
# after it saved the answer of a turn, and gives it $message, $Matches[1] with the session, and Send.

# Seconds.
$longest = 60
$model = 'gpt-6-luna'
# Windows PowerShell 5.1 can tell of its progress on the way for errors, and a hook is silent.
$ProgressPreference = 'SilentlyContinue'
# In a terminal with PowerShell 7 this names the modules of that one first, and Windows PowerShell 5.1 cannot load them.
$env:PSModulePath = "$PSHOME/Modules"

function Cut([string]$text, [int]$most, [int]$end = 0) {
  if ($text.Length -le $most) { return $text }
  # At a space, so that no letter of two halves is broken.
  $start = $text.Substring(0, $most - $end) -replace '[^ ]*\z', ''
  $start + '...' + $(if ($end) { $text.Substring($text.Length - $end) -replace '\A[^ ]*', '' })
}
function Hides([string]$text) { $text -match '<\s*/?\s*private(?![\w-])' }
# A place for secrets, or a program that prints one.
function Secret([string]$text) { $text -match '(?<!\w)\.env|\.ssh|\.(pem|key)(?![\w-])|id_(rsa|dsa|ecdsa|ed25519)|secret|credential|keychain|printenv|auth token|(internet|generic|login)-password|authorization-token|with-decryption|keyvault|vault (read|kv)|\b(op|doppler) .*(read|get|secrets)|bw get|pass show|heroku config' }
# Takes out the secrets that have a usual form. The server looks again, with all the forms that it knows.
function Clean([string]$text) {
  foreach ($rule in @(
    @('(?s)-----BEGIN [A-Z ]*PRIVATE KEY.*?(-----END [A-Z ]*PRIVATE KEY-----|\z)', '[removed]'),
    @('(?s)\A.*-----END [A-Z ]*PRIVATE KEY-----', '[removed]'),
    @('(?-i)(sk-|[spr]k_(live|test)_|whsec_|gh[oprsu]_|github_pat_|gl[a-z]{2,5}-|xox[a-z]-|xapp-|AKIA|ASIA|AIza|ya29\.|GOCSPX-|hf_|pscale_|npm_|pypi-|dckr_|lin_api_|ntn_|secret_|SG\.|do[opr]_v1_|shp[a-z]{2}_|dapi|hv[sb]\.|nvapi-|rc_live_|cf(k|ut|at)_|tskey-|gsk_|xai-|pplx-|sbp_|sb_secret_|sntry[us]_|glsa_|glc_|PMAK-|NRAK-|figd_|pul-|HRKU-|ATATT3|mhq_|memoryhq_cloud_|cmem_|cm_|eyJ)[A-Za-z0-9_.+/=-]{16,}', '[removed]'),
    @('[0-9]{6,16}:A[A-Za-z0-9_-]{34}', '[removed]'),
    @('(://[^\s/:@"\\]*:)[^\s/"\\]+@', '$1[removed]@'),
    @('(cookie\\*["'']?\s*[:=]\s*\\*["'']?)[^"\\\r\n]{4,}', '$1[removed]'),
    @('((password|passwd|_pwd|secret|token|api[_-]?key|access[_-]?key|authorization)[\w-]*\\*["'']?\s*[:=]\s*\\*["'']?((bearer|basic)\s+)?)[^\s\]"''\\,;]{6,}', '$1[removed]'),
    @('(--[a-z-]*(password|secret|token|key)\s+\\*["'']?)[^\s\]"''\\]{6,}', '$1[removed]')
  )) { $text = $text -replace $rule[0], $rule[1] }
  $text
}
function Json($value) { ConvertTo-Json -InputObject $value -Compress -Depth 20 }
function Bytes([string]$text) { [Text.Encoding]::UTF8.GetByteCount($text) }

function Write-DetailedNotes([string]$session) {
  $ended = ConvertFrom-Json ([Text.Encoding]::UTF8.GetString($message.ToArray()))
  $turn = $ended.turn_id
  if ("$turn" -cnotmatch '\A[A-Za-z0-9_-]+\z' -or !$ended.transcript_path -or ![IO.File]::Exists($ended.transcript_path)) { return }
  # Codex still writes to its file.
  $file = [IO.StreamReader]::new([IO.File]::Open($ended.transcript_path, 'Open', 'Read', 'ReadWrite, Delete'))
  try {
    # Only a session with a person in it: no `codex exec` of a script and no second agent.
    $about = $file.ReadLine()
    if ($about -cnotmatch '\A\{.*[{,]"source":"(cli|vscode)"[,}]') { return }
    $wanted = Send 'noting' ([Text.Encoding]::ASCII.GetBytes('{"session_id":"' + $session + '"}'))
    if (!$wanted -or !$wanted.Contains('"wanted":true')) { return }

    $typed = @(); $steps = [Collections.Generic.List[string]]::new()
    while ($null -ne ($line = $file.ReadLine())) {
      if (!$line.Contains('"turn_id":"' + $turn + '"')) { continue }
      if ($line.Contains('"type":"task_started"') -and $line -cmatch '"turn_trigger":"(?!user")') { return }
      if ($line -cnotmatch '\A\{"timestamp":"[^"]*",("ordinal":[0-9]+,)?"type":"event_msg","payload":\{"type":"item_completed","thread_id":"[^"]*","turn_id":"[^"]*","item":\{"type":"(UserMessage|CommandExecution|FileChange|McpToolCall|WebSearch)"') { continue }
      $kind = $Matches[2]
      if ($kind -ceq 'UserMessage') {
        # Nobody knows how much around such a part is private, too.
        $parts = (ConvertFrom-Json $line).payload.item.content
        if (Hides ($parts.text -join ' ')) { return }
        foreach ($part in $parts) {
          # An editor puts the open files before what the person typed.
          if ($part.type -ceq 'text') { $text = $part.text -creplace '(?s)\A.*## My request for Codex:\s*', ''; if ($text) { $typed += $text } }
        }
        continue
      }
      # A row that cannot be read is a step less.
      try {
        $item = (ConvertFrom-Json $line).payload.item
        if ((Hides $line) -or (Hides (Json $item))) { continue }
        $step = if ($kind -ceq 'CommandExecution') {
          $command = $item.command -join ' '
          if (!$command -or (Secret $command)) { continue }
          # What was in a file stays with the person.
          $output = if (@($item.parsed_cmd)[0].type -cne 'read') { $item.aggregated_output }
          @{ command = Clean (Cut $command 6000 3000); output = Clean (Cut "$output" 6000 3000); exit_code = $item.exit_code }
        } elseif ($kind -ceq 'FileChange') {
          if (Secret ($item.changes.PSObject.Properties.Name -join ' ')) { continue }
          @{ changes = Clean (Cut (Json $item.changes) 12000 6000) }
        } elseif ($kind -ceq 'McpToolCall') {
          if ((Secret $line) -or $item.server -match 'memory[-_ ]?hq') { continue }
          @{ tool = Clean (Cut (Json $item) 12000 6000) }
        } else { @{ search = Clean (Cut (Json $item) 500) } }
        $steps.Add((Cut (Json $step) 1500 750))
      } catch { }
    }
  } finally { $file.Dispose() }

  $answer = "$($ended.last_assistant_message)"
  if (Hides $answer) { return }
  $said = Cut (Clean (Cut ($typed -join "`n`n") 40000)) 16000

  $written = ''
  # A short answer without a step has nothing for a note. With another AI in Codex, the person did not choose that OpenAI sees the steps.
  if ($about.Contains('"model_provider":"openai"') -and ($steps.Count -or $answer.Length -ge 200)) {
    $room = 20000; $from = $steps.Count
    while ($from -gt 0 -and $room -ge $steps[$from - 1].Length) { $from--; $room -= $steps[$from].Length + 1 }
    $given = "The messages of the person:`n$(Json (Cut $said 4000))`n`nThe final answer:`n$(Json (Cut (Clean $answer) 8000))`n`nThe steps:`n$(($steps | Select-Object -Skip $from) -join "`n")`n"
    # Without Codex in the terminal, as with the app alone, the messages are still sent.
    try { $written = Start-Notes $given } catch { }
    if ((Bytes $written) -gt 30000) { $written = '' }
  }
  if (!$said -and !$written) { return }

  $body = [ordered]@{ session_id = $session; turn_id = $turn; cwd = "$($ended.cwd)" }
  # A long answer has no room beside them, and memoryhq.ps1 sent it before.
  if ($answer -and (Bytes $answer) -le 20000) { $body.last_assistant_message = $answer }
  $body.message = $said; $body.written = $written
  $body = [Text.Encoding]::UTF8.GetBytes((Json $body))
  if ($body.Length -ge 60000) { return }
  if (!(Send 'notes' $body)) { Start-Sleep -Seconds 5; [void](Send 'notes' $body) }
}

# What the person wrote and did goes to the input of Codex: what stands in its command, every program on the computer can see.
function Start-Notes([string]$given) {
  $hooks = "$env:PLUGIN_ROOT/hooks"; $top = if ($env:SystemDrive) { "$env:SystemDrive\" } else { '/' }
  $start = [Diagnostics.ProcessStartInfo]::new(@(Get-Command codex -CommandType Application)[0].Source)
  $start.Arguments = "exec --ephemeral --ignore-user-config --ignore-rules --skip-git-repo-check -s read-only -C $top -m $model " +
    '--disable hooks --disable shell_tool --disable apps --disable plugins -c approval_policy=never -c web_search=disabled -c agents.enabled=false ' +
    '-c model_reasoning_effort=low -c project_doc_max_bytes=0 -c skills.include_instructions=false -c include_environment_context=false ' +
    "-c `"model_instructions_file=$hooks/codex-notes.md`" --output-schema `"$hooks/codex-notes.json`" --color never -"
  # Not in the project: the codex.cmd of npm would take a program there that is called node.
  $start.WorkingDirectory = $top
  $start.UseShellExecute = $false; $start.CreateNoWindow = $true
  $start.RedirectStandardInput = $true; $start.RedirectStandardOutput = $true; $start.RedirectStandardError = $true
  $start.StandardOutputEncoding = [Text.Encoding]::UTF8
  $start.EnvironmentVariables['MEMORYHQ_NOTE_RUN'] = '1'
  $run = [Diagnostics.Process]::Start($start)
  $out = $run.StandardOutput.ReadToEndAsync(); $problems = $run.StandardError.ReadToEndAsync()
  # The bytes themselves: the writer for text could put a mark before them.
  $bytes = [Text.Encoding]::UTF8.GetBytes($given); $to = $run.StandardInput.BaseStream
  try { $to.Write($bytes, 0, $bytes.Length); $to.Close() } catch { }
  if (!$run.WaitForExit($longest * 1000)) {
    # Codex can be a script that started the real one.
    if ($env:SystemRoot) { [void](& "$env:SystemRoot\System32\taskkill.exe" /PID $run.Id /T /F 2>&1) } else { $run.Kill() }
    return ''
  }
  if ($run.ExitCode -eq 0 -and $out.Wait(5000)) { $out.Result.Trim() } else { '' }
}

Write-DetailedNotes $Matches[1]
