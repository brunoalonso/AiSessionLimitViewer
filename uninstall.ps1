# Removes AiSessionLimitViewer from Windows, for the current user.
#
#   irm https://raw.githubusercontent.com/brunoalonso/AiSessionLimitViewer/main/uninstall.ps1 | iex

& {
    $ErrorActionPreference = 'Stop'
    $ProgressPreference = 'SilentlyContinue'
    $name = 'AiSessionLimitViewer'
    $folder = Join-Path $env:LOCALAPPDATA $name
    $data = Join-Path $env:USERPROFILE '.ai-session-limit-viewer'
    $collector = Join-Path $env:TEMP "$name-$PID.py"

    # The collector knows how to disconnect itself. This takes the latest one, because older
    # installed versions cannot.
    $python = 'python', 'py' | Where-Object {
        (Get-Command $_ -ErrorAction SilentlyContinue) -and "$(& $_ -c 'print(3)' 2>$null)" -eq '3'
    } | Select-Object -First 1
    if (-not $python) {
        Write-Host 'Python 3 is missing, and removing the status line of Claude Code needs it. Nothing was removed.'
        return
    }
    try {
        Invoke-WebRequest 'https://raw.githubusercontent.com/brunoalonso/AiSessionLimitViewer/main/collector/collector.py' -OutFile $collector -UseBasicParsing
        & $python $collector --disconnect
        if ($LASTEXITCODE) {
            Write-Host 'Nothing was removed.'
            return
        }
    }
    finally {
        if (Test-Path $collector) { Remove-Item $collector }
    }

    $running = Get-Process $name -ErrorAction SilentlyContinue
    if ($running) {
        $other = $running.Path | Where-Object { $_ -and (Split-Path $_) -ne $folder } | Split-Path
        $running | Stop-Process -Force
        $running | Wait-Process -Timeout 10
        Write-Host 'Closed the overlay.'
    }
    Remove-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run' $name -ErrorAction SilentlyContinue

    # Switch the tray icon off in the taskbar settings. The entry itself has to stay, because
    # Windows would not add it again on a new install.
    Get-ChildItem 'HKCU:\Control Panel\NotifyIconSettings' -ErrorAction SilentlyContinue |
        Where-Object { $_.GetValue('ExecutablePath') -eq "$folder\$name.exe" } |
        ForEach-Object { Remove-ItemProperty $_.PSPath IsPromoted -ErrorAction SilentlyContinue }

    if (Test-Path $folder) {
        # Windows keeps the program locked for a moment after it closes
        for ($i = 0; $i -lt 50 -and (Test-Path $folder); $i++) {
            if ($i) { Start-Sleep -Milliseconds 200 }
            Remove-Item $folder -Recurse -Force -ErrorAction SilentlyContinue
        }
        if (Test-Path $folder) { Write-Host "Could not delete $folder because it is in use. Delete it yourself later." }
        else { Write-Host "Deleted $folder" }
    }
    if ($other) { Write-Host "The overlay ran from another folder, which you can delete: $other" }

    if (Test-Path $data) {
        if ((Read-Host 'Delete your saved readings and settings too? [y/N]') -in 'y', 'yes') {
            Remove-Item $data -Recurse -Force
            Write-Host "Deleted $data"
        }
        else {
            Write-Host "Kept your readings and settings in $data"
        }
    }
    Write-Host 'Done.'
}
