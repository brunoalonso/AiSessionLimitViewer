# Installs the latest release on Windows, for the current user. Run it again to update.
#
#   irm https://raw.githubusercontent.com/brunoalonso/AiSessionLimitViewer/main/install.ps1 | iex

& {
    $ErrorActionPreference = 'Stop'
    $ProgressPreference = 'SilentlyContinue' # showing it slows the download down a lot
    $folder = Join-Path $env:LOCALAPPDATA 'AiSessionLimitViewer'
    $zip = Join-Path $env:TEMP "AiSessionLimitViewer-$PID.zip"

    Write-Host 'Downloading AiSessionLimitViewer...'
    try {
        Invoke-WebRequest 'https://github.com/brunoalonso/AiSessionLimitViewer/releases/latest/download/AiSessionLimitViewer.zip' -OutFile $zip -UseBasicParsing

        # Files of a running overlay cannot be replaced
        $running = Get-Process AiSessionLimitViewer -ErrorAction SilentlyContinue |
            Where-Object { $_.Path -and (Split-Path $_.Path) -eq $folder }
        if ($running) {
            $exe = Join-Path $folder 'AiSessionLimitViewer.exe'
            $running | Stop-Process -Force
            $running | Wait-Process -Timeout 10
            # Windows keeps the program locked for a moment after it closes
            for ($i = 0; $i -lt 50 -and (Test-Path $exe); $i++) {
                if ($i) { Start-Sleep -Milliseconds 200 }
                Remove-Item $exe -ErrorAction SilentlyContinue
            }
        }
        Expand-Archive $zip $folder -Force
    }
    finally {
        if (Test-Path $zip) { Remove-Item $zip }
    }
    Write-Host "Installed in $folder"

    & "$folder\install.cmd"
}
