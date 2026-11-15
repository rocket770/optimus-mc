# A single-row editor lets output arrive while commands are being typed.
$script:CommandHistory = New-Object 'Collections.Generic.List[string]'

function Test-OptimusInteractiveConsole {
    try { return -not ([Console]::IsInputRedirected -or [Console]::IsOutputRedirected) }
    catch { return $false }
}

function Write-OptimusInput([string]$Prompt, [string]$Text, [int]$Cursor) {
    $width = [Math]::Max(1, [Console]::BufferWidth - 1)
    if ($Prompt.Length -ge $width) { $Prompt = $Prompt.Substring(0, [Math]::Max(0, $width - 1)) }
    $available = $width - $Prompt.Length
    $start = [Math]::Max(0, $Cursor - $available + 1)
    $visible = $Text.Substring($start, [Math]::Min($available, $Text.Length - $start))
    [Console]::Write("`r" + ($Prompt + $visible).PadRight($width))
    [Console]::CursorLeft = [Math]::Min($width - 1, $Prompt.Length + $Cursor - $start)
}

function Read-OptimusCommand([string]$Selection) {
    if (-not (Test-OptimusInteractiveConsole)) { return Read-Host ('o[' + $Selection + ']') }
    $prompt = 'o[' + $Selection + ']: '
    $text = ''
    $cursor = 0
    $historyIndex = $script:CommandHistory.Count
    $draft = ''
    $nextPoll = [datetime]::MinValue
    Write-OptimusInput $prompt $text $cursor
    while ($true) {
        if ([datetime]::UtcNow -ge $nextPoll) {
            $records = @(Get-OptimusLogRecords $Selection)
            if ($records.Count -gt 0) {
                [Console]::Write("`r" + (' ' * [Math]::Max(1, [Console]::BufferWidth - 1)) + "`r")
                Write-OptimusLogRecords $records
                Write-OptimusInput $prompt $text $cursor
            }
            $nextPoll = [datetime]::UtcNow.AddMilliseconds(250)
        }
        if (-not [Console]::KeyAvailable) { Start-Sleep -Milliseconds 20; continue }
        $key = [Console]::ReadKey($true)
        switch ($key.Key) {
            'Enter' {
                [Console]::WriteLine()
                if ($text.Trim().Length -gt 0) {
                    $script:CommandHistory.Add($text)
                    if ($script:CommandHistory.Count -gt 100) { $script:CommandHistory.RemoveAt(0) }
                }
                return $text
            }
            'Escape' { $text = ''; $cursor = 0 }
            'Backspace' { if ($cursor -gt 0) { $text = $text.Remove($cursor - 1, 1); $cursor-- } }
            'Delete' { if ($cursor -lt $text.Length) { $text = $text.Remove($cursor, 1) } }
            'LeftArrow' { if ($cursor -gt 0) { $cursor-- } }
            'RightArrow' { if ($cursor -lt $text.Length) { $cursor++ } }
            'Home' { $cursor = 0 }
            'End' { $cursor = $text.Length }
            'UpArrow' {
                if ($historyIndex -eq $script:CommandHistory.Count) { $draft = $text }
                if ($historyIndex -gt 0) { $historyIndex--; $text = $script:CommandHistory[$historyIndex]; $cursor = $text.Length }
            }
            'DownArrow' {
                if ($historyIndex -lt $script:CommandHistory.Count) {
                    $historyIndex++
                    $text = if ($historyIndex -eq $script:CommandHistory.Count) { $draft } else { $script:CommandHistory[$historyIndex] }
                    $cursor = $text.Length
                }
            }
            default {
                if (-not [char]::IsControl($key.KeyChar) -and $text.Length -lt 256) {
                    $text = $text.Insert($cursor, [string]$key.KeyChar)
                    $cursor++
                }
            }
        }
        Write-OptimusInput $prompt $text $cursor
    }
}