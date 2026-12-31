# On Windows this does what memoryhq.sh does on a Mac or Linux: at the start of a session (load) and after each turn (save) it
# hands what the app gives a hook to Memory HQ. On "load" it prints the notes that come back, and on "save" nothing.
# Saving first asks with the ID of the session alone, and sends the answer of the turn only after a yes.
# Whatever goes wrong, it is silent and successful. A session waits for the notes at most 2 seconds, and for PowerShell to start.

param($what)
# The run that writes detailed notes is no session of the person: it loads nothing, and its answer is not saved.
if ($env:MEMORYHQ_NOTE_RUN) { exit 0 }
try {
  $ErrorActionPreference = 'Stop'
  $file = "$env:USERPROFILE\.config\memoryhq\key"
  $kept = if ([IO.File]::Exists($file)) { [IO.File]::ReadAllText($file).Trim() }
  $key = $null
  foreach ($one in $kept, $env:CLAUDE_PLUGIN_OPTION_KEY) {
    if ($one -cmatch '\Amhq_[A-Za-z0-9_-]+\z') { $key = $one; break }
  }
  if ($key) {
    # Only Codex sets PLUGIN_ROOT.
    $app = if ($env:PLUGIN_ROOT) { 'codex' } else { 'claude-code' }

    # Sends these bytes to one of our addresses, and gives back the answer when all went well.
    function Send($what, [byte[]]$body) {
      $handler = [Net.Http.HttpClientHandler]::new()
      $handler.UseProxy = $false
      $handler.AllowAutoRedirect = $false
      # The address stands here and in no setting, so that no project can have the key sent somewhere else.
      $request = [Net.Http.HttpRequestMessage]::new([Net.Http.HttpMethod]::Post, "https://app.memoryhq.io/api/hooks/$what")
      [void]$request.Headers.TryAddWithoutValidation('Authorization', "Bearer $key")
      [void]$request.Headers.TryAddWithoutValidation('User-Agent', "$app/memoryhq-connect")
      # With this our server answers a load with JSON for the screen and the model. Without it, only with the notes.
      [void]$request.Headers.TryAddWithoutValidation('Accept', 'application/json, text/plain')
      # How far the clock of the computer is from UTC, for the times in the list that the person sees. It loads without it, too.
      if ($what -eq 'load') {
        try { [void]$request.Headers.TryAddWithoutValidation('UTC-Offset', [DateTimeOffset]::Now.ToString('zzz', [Globalization.CultureInfo]::InvariantCulture).Replace(':', '')) } catch { }
      }
      $request.Headers.ExpectContinue = $false
      $request.Content = [Net.Http.ByteArrayContent]::new($body)
      $request.Content.Headers.ContentType = [Net.Http.Headers.MediaTypeHeaderValue]::new('application/json')
      $most = if ($what -eq 'load') { 2000 } else { 5000 }
      $answer = [Net.Http.HttpClient]::new($handler).SendAsync($request)
      if ($answer.Wait($most) -and [int]$answer.Result.StatusCode -eq 200) { [Text.Encoding]::UTF8.GetString($answer.Result.Content.ReadAsByteArrayAsync().Result) }
    }

    # The bytes go on as they come. As text they would pass through the old alphabet of the console, which loses letters.
    $message = [IO.MemoryStream]::new()
    [Console]::OpenStandardInput().CopyTo($message)

    # Windows PowerShell 5.1 has to load this first, and on an old Windows 10 it does not offer TLS 1.2 by itself.
    [void][Reflection.Assembly]::LoadWithPartialName('System.Net.Http')
    if ([int][Net.ServicePointManager]::SecurityProtocol) { [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12 }

    if ($what -eq 'load') {
      $notes = Send 'load' $message.ToArray()
      # As JSON in plain ASCII, which every alphabet of a console leaves as it is. Both apps read it. What begins with a bracket is such
      # JSON already, for the screen and the model. An older server gives the notes alone.
      $json = $notes -and $notes[0] -eq '{'
      $odd = if ($json) { '[^\x00-\x7f]' } else { '[^ !#-\[\]-~]' }
      $notes = [regex]::Replace($notes, $odd, { param($letter) '\u{0:x4}' -f [int][char]$letter.Value })
      if ($json) { [Console]::Out.Write($notes) }
      elseif ($notes) { [Console]::Out.Write('{"hookSpecificOutput":{"hookEventName":"SessionStart","additionalContext":"' + $notes + '"}}') }
    } else {
      # The session_id of the message itself, not one in a text or further in. So first the escaped letters go, then the
      # brackets in each text, and then all that stands in inner brackets.
      $text = [Text.Encoding]::UTF8.GetString($message.ToArray()) -replace '\\.', '#'
      $text = [regex]::Replace($text, '"[^"]*"', { param($one) $one.Value -replace '[\[\]{}]', '#' }) -replace '\A\s*\{', ','
      do { $before = $text; $text = $text -replace '[\[{][^\[\]{}]*[\]}]', '' } until ($text.Length -eq $before.Length)
      # Only a whole and plain yes counts. After it the message goes out as it came, and nothing is kept for later.
      if ($text -cmatch ',\s*"session_id"\s*:\s*"([A-Za-z0-9_-]{1,200})"\s*[,}]' -and
        'yes'.Equals((Send 'saving' ([Text.Encoding]::ASCII.GetBytes('{"session_id":"' + $Matches[1] + '"}'))))) {
        [void](Send 'save' $message.ToArray())
        # Detailed notes, if the person wants them. In Claude Code notes.js writes them.
        $more = "$env:PLUGIN_ROOT/hooks/codex-notes.ps1"
        if ($app -eq 'codex' -and [IO.File]::Exists($more)) { . ([scriptblock]::Create([IO.File]::ReadAllText($more))) }
      }
    }
  }
} catch { }
exit 0
