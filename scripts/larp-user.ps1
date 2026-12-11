# BEGIN LEONIDACORD (setup)
& {
    $companionDirectory = [Text.Encoding]::UTF8.GetString(
        [Convert]::FromBase64String('__LEONIDACORD_INSTALL_DIRECTORY__'))
    $companion = Join-Path $companionDirectory 'LeonidaCord.exe'
    if (-not (Test-Path -LiteralPath $companion -PathType Leaf)) {
        return
    }

    try {
        $runner = Join-Path $PSScriptRoot 'bin\larp.exe'
        $launcherStart = [System.Diagnostics.Process]::GetCurrentProcess().StartTime.ToFileTimeUtc()
        $companionArguments = @($PID, $launcherStart, ('"{0}"' -f $runner))
        Start-Process -FilePath $companion -ArgumentList $companionArguments `
            -WorkingDirectory $companionDirectory -WindowStyle Hidden -ErrorAction Stop
    } catch {
        Write-Warning "LeonidaCord could not start: $($_.Exception.Message)"
    }
}
# END LEONIDACORD
