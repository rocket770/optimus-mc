$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '../lib/Logs.ps1')
. (Join-Path $PSScriptRoot '../lib/Console.ps1')
Initialize-OptimusLogs
$script:Checks = 0
function Assert-Log([bool]$Condition, [string]$Message) {
    $script:Checks++
    if (-not $Condition) { throw $Message }
}
$directory = Join-Path ([IO.Path]::GetTempPath()) ('optimus-log-test-' + [guid]::NewGuid())
[IO.Directory]::CreateDirectory($directory) | Out-Null
$path = Join-Path $directory 'latest.log'
$utf8 = New-Object Text.UTF8Encoding($false)
$tail = New-Object OptimusTerminal.LogTail($path)
try {
    Assert-Log ($tail.Read().Count -eq 0) 'A missing log can appear after terminal startup.'
    [IO.File]::WriteAllText($path, "[12:00:00] [Client thread/INFO]: [CHAT] hello`n[12:00:01] [Client thread/ERROR]: failed`n  at example.Stack`n", $utf8)
    $records = @($tail.Read())
    Assert-Log ($records.Count -eq 3) 'Initial history includes messages and stack frames.'
    Assert-Log ($records[0].Kind -eq 'chat' -and $records[1].Kind -eq 'debug' -and $records[2].Kind -eq 'debug') 'Chat and multiline diagnostics are separate.'
    Assert-Log ($tail.Read().Count -eq 0) 'Idle polling never repeats a line.'
    [IO.File]::AppendAllText($path, '[12:00:02] [Client thread/INFO]: [CHAT] partial', $utf8)
    Assert-Log ($tail.Read().Count -eq 0) 'Incomplete lines wait for a newline.'
    [IO.File]::AppendAllText($path, " finished`n", $utf8)
    Assert-Log ($tail.Read()[0].Text.EndsWith('partial finished')) 'A partial line resumes across polls.'
    $prefix = $utf8.GetBytes('[12:00:03] [Client thread/INFO]: [CHAT] ')
    $unicode = $utf8.GetBytes([string][char]0x732b)
    $writer = New-Object IO.FileStream($path, [IO.FileMode]::Append, [IO.FileAccess]::Write, [IO.FileShare]::ReadWrite)
    try {
        $writer.Write($prefix, 0, $prefix.Length)
        $writer.Write($unicode, 0, 1)
        $writer.Flush()
        Assert-Log ($tail.Read().Count -eq 0) 'A split UTF-8 character is retained.'
        $writer.Write($unicode, 1, $unicode.Length - 1)
        $writer.WriteByte(10)
        $writer.Flush()
        Assert-Log ($tail.Read()[0].Text.EndsWith([string][char]0x732b)) 'UTF-8 survives byte boundaries.'
    } finally { $writer.Dispose() }
    [IO.File]::WriteAllText($path, "[12:00:04] [Client thread/INFO]: new log`n", $utf8)
    Assert-Log ($tail.Read()[0].Text.EndsWith('new log')) 'Truncation resets the follower.'
    [IO.File]::Move($path, (Join-Path $directory 'old.log'))
    [IO.File]::WriteAllText($path, "[12:00:05] [Client thread/INFO]: rotated`n", $utf8)
    Assert-Log ($tail.Read()[0].Text.EndsWith('rotated')) 'File replacement resets the follower.'
    $clean = [OptimusTerminal.LogTail]::Clean(([char]0x1b + '[31m' + [char]0xa7 + 'aHello' + [char]0x1b + ']0;title' + [char]7))
    Assert-Log ($clean -eq 'Hello') 'Minecraft formatting and terminal escape sequences cannot alter the console.'
    [IO.File]::AppendAllText($path, ((1..300 | ForEach-Object { "[12:00:06] [Client thread/INFO]: burst $_`n" }) -join ''), $utf8)
    $records = @($tail.Read())
    Assert-Log ($records.Count -eq 129 -and $records[0].Text -match 'Skipped 172') 'Burst output is bounded and reports dropped lines.'
    Assert-Log ($records[-1].Text.EndsWith('burst 300')) 'Burst protection keeps the newest lines.'
    $tail.Dispose()
    $tail = New-Object OptimusTerminal.LogTail($path)
    Assert-Log ($tail.Read().Count -eq 30) 'Opening a long existing log shows a bounded recent history.'
    if ([Text.Encoding]::Default.CodePage -ne 65001) {
        $tail.Dispose()
        [IO.File]::WriteAllText($path, "[12:00:07] [Client thread/INFO]: [CHAT] $([char]0xa7)aLegacy`n", [Text.Encoding]::Default)
        $tail = New-Object OptimusTerminal.LogTail($path)
        Assert-Log ($tail.Read()[0].Text.EndsWith('Legacy') -and -not $tail.Read().Count) 'Legacy Windows logs remain readable and formatting is stripped.'
    }

    # Test the same discovery and filtering functions used by the interactive prompt.
    $game = Join-Path $directory 'game'
    [IO.Directory]::CreateDirectory((Join-Path $game 'logs')) | Out-Null
    [IO.File]::WriteAllText((Join-Path $game 'logs/latest.log'), "[12:00:00] [Client thread/INFO]: [CHAT] selected chat`n[12:00:01] [Client thread/INFO]: [Optimus debug] selected debug`n", $utf8)
    $script:FixtureGame = $game
    function Get-OptimusBots { [pscustomobject]@{ bot = 'TestBot'; gameDirectory = $script:FixtureGame } }
    Assert-Log (@(Get-OptimusLogRecords 'OtherBot').Count -eq 0) 'Only selected bots are read.'
    $script:LogMode = 'chat'
    $records = @(Get-OptimusLogRecords 'TestBot')
    Assert-Log ($records.Count -eq 1 -and $records[0].Kind -eq 'chat') 'Chat filter hides debug output.'
    $script:LogMode = 'off'
    [IO.File]::AppendAllText((Join-Path $game 'logs/latest.log'), "[12:00:02] [Client thread/INFO]: [CHAT] hidden`n", $utf8)
    Assert-Log (@(Get-OptimusLogRecords 'TestBot').Count -eq 0) 'Off consumes hidden lines without replaying them later.'
    $script:LogMode = 'debug'
    [IO.File]::AppendAllText((Join-Path $game 'logs/latest.log'), "[12:00:03] [Client thread/INFO]: [Optimus debug] visible`n", $utf8)
    $records = @(Get-OptimusLogRecords 'all')
    Assert-Log ($records.Count -eq 1 -and $records[0].Bot -eq 'TestBot' -and $records[0].Text.EndsWith('visible')) 'Debug filter and all-bot identity work.'
    Assert-Log (-not (Invoke-OptimusLogControl 'status' 'TestBot' $false)) 'Log controls do not intercept normal bot commands.'
    Write-Host ('PASS: ' + $script:Checks + ' terminal log, encoding, rotation, filtering and output-safety checks')
} finally {
    $tail.Dispose()
    Close-OptimusLogs
    $resolved = [IO.Path]::GetFullPath($directory)
    $temporary = [IO.Path]::GetFullPath([IO.Path]::GetTempPath())
    if (-not $resolved.StartsWith($temporary, [StringComparison]::OrdinalIgnoreCase) -or
        [IO.Path]::GetFileName($resolved) -notlike 'optimus-log-test-*') { throw 'Unsafe test cleanup path.' }
    Remove-Item -LiteralPath $resolved -Recurse -Force
}