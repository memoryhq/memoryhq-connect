# On Windows this does what memoryhq.sh does on a Mac or Linux: at the start of a session (load) and after each turn (save) it
# hands what the app gives a hook to Memory HQ. On "load" it prints the notes that come back, and on "save" nothing.
# Whatever goes wrong, it is silent and successful. A session waits for the notes at most 2 seconds, and for PowerShell to start.

param($what)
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

    # The bytes go on as they come. As text they would pass through the old alphabet of the console, which loses letters.
    $message = [IO.MemoryStream]::new()
    [Console]::OpenStandardInput().CopyTo($message)

    # Windows PowerShell 5.1 has to load this first, and on an old Windows 10 it does not offer TLS 1.2 by itself.
    [void][Reflection.Assembly]::LoadWithPartialName('System.Net.Http')
    if ([int][Net.ServicePointManager]::SecurityProtocol) { [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12 }
    $handler = [Net.Http.HttpClientHandler]::new()
    $handler.UseProxy = $false
    $handler.AllowAutoRedirect = $false
    # The address stands here and in no setting, so that no project can have the key sent somewhere else.
    $request = [Net.Http.HttpRequestMessage]::new([Net.Http.HttpMethod]::Post, "https://app.memoryhq.io/api/hooks/$what")
    [void]$request.Headers.TryAddWithoutValidation('Authorization', "Bearer $key")
    [void]$request.Headers.TryAddWithoutValidation('User-Agent', "$app/memoryhq-connect")
    $request.Headers.ExpectContinue = $false
    $request.Content = [Net.Http.ByteArrayContent]::new($message.ToArray())
    $request.Content.Headers.ContentType = [Net.Http.Headers.MediaTypeHeaderValue]::new('application/json')

    $most = if ($what -eq 'load') { 2000 } else { 5000 }
    $answer = [Net.Http.HttpClient]::new($handler).SendAsync($request)
    if ($answer.Wait($most) -and [int]$answer.Result.StatusCode -eq 200 -and $what -eq 'load') {
      $notes = [Text.Encoding]::UTF8.GetString($answer.Result.Content.ReadAsByteArrayAsync().Result)
      # As JSON in plain ASCII, which every alphabet of a console leaves as it is. Both apps read the notes out of it.
      $notes = [regex]::Replace($notes, '[^ !#-\[\]-~]', { param($letter) '\u{0:x4}' -f [int][char]$letter.Value })
      if ($notes) { [Console]::Out.Write('{"hookSpecificOutput":{"hookEventName":"SessionStart","additionalContext":"' + $notes + '"}}') }
    }
  }
} catch { }
exit 0
