# Session discovery and command transport remain in Optimus-Terminal.ps1.
$script:LogReaders = @{}
$script:LogErrors = @{}
$script:LogMode = 'all'
$script:LogSessions = @()
$script:NextLogDiscovery = [datetime]::MinValue

function Initialize-OptimusLogs {
    if ($null -eq ('OptimusTerminal.LogTail' -as [type])) {
        Add-Type -Path (Join-Path $PSScriptRoot 'LogTail.cs')
    }
}

function Get-OptimusLogRecords([string]$Selection) {
    Initialize-OptimusLogs
    if ([datetime]::UtcNow -ge $script:NextLogDiscovery) {
        $script:LogSessions = @(Get-OptimusBots)
        $script:NextLogDiscovery = [datetime]::UtcNow.AddSeconds(2)
        $active = @{}
        foreach ($session in $script:LogSessions) { $active[$session.gameDirectory] = $true }
        foreach ($directory in @($script:LogReaders.Keys)) {
            if (-not $active.ContainsKey($directory)) {
                $script:LogReaders[$directory].Dispose()
                $script:LogReaders.Remove($directory)
                $script:LogErrors.Remove($directory)
            }
        }
    }
    foreach ($session in $script:LogSessions) {
        if ($Selection -ne 'all' -and $session.bot -ne $Selection) { continue }
        $directory = [string]$session.gameDirectory
        if ([string]::IsNullOrWhiteSpace($directory)) { continue }
        try {
            if (-not $script:LogReaders.ContainsKey($directory)) {
                $path = Join-Path $directory 'logs/latest.log'
                $script:LogReaders[$directory] = New-Object OptimusTerminal.LogTail($path)
            }
            foreach ($record in $script:LogReaders[$directory].Read()) {
                if ($script:LogMode -eq 'off' -or
                    ($script:LogMode -ne 'all' -and $script:LogMode -ne $record.Kind)) { continue }
                [pscustomobject]@{ Bot = $session.bot; Kind = $record.Kind; Text = $record.Text }
            }
            $script:LogErrors.Remove($directory)
        } catch {
            if (-not $script:LogErrors.ContainsKey($directory)) {
                $script:LogErrors[$directory] = $true
                if ($script:LogMode -in @('all', 'debug')) {
                    [pscustomobject]@{ Bot = $session.bot; Kind = 'debug'; Text = 'Log unavailable: ' + $_.Exception.Message }
                }
            }
        }
    }
}

function Write-OptimusLogRecords($Records) {
    foreach ($record in $Records) {
        $color = if ($record.Kind -eq 'chat') { 'Gray' } else { 'DarkGray' }
        if ($record.Text -match '/(WARN|ERROR|FATAL)\]') { $color = 'Yellow' }
        Write-Host ('[' + $record.Bot + '][' + $record.Kind + '] ' + $record.Text) -ForegroundColor $color
    }
}

function Invoke-OptimusLogControl([string]$Text, [string]$Selection, [bool]$Interactive) {
    if ($Text -notmatch '^(?i)(logs|watch)(?: +(.*))?$') { return $false }
    $follow = $Matches[1] -eq 'watch'
    $mode = if ([string]::IsNullOrWhiteSpace($Matches[2])) { 'all' } else { $Matches[2].ToLowerInvariant() }
    if ($mode -notin @('all', 'chat', 'debug', 'off')) {
        Write-Host 'Usage: logs all|chat|debug|off; watch all|chat|debug follows output without a prompt.' -ForegroundColor Yellow
        return $true
    }
    $script:LogMode = $mode
    Write-Host ('Log output: ' + $mode + '. Chat and debug output follow the selected bot.')
    do {
        Write-OptimusLogRecords @(Get-OptimusLogRecords $Selection)
        if (-not $follow -or $Interactive -or $mode -eq 'off') { break }
        Start-Sleep -Milliseconds 250
    } while ($true)
    return $true
}

function Close-OptimusLogs {
    foreach ($reader in $script:LogReaders.Values) { $reader.Dispose() }
    $script:LogReaders.Clear()
}