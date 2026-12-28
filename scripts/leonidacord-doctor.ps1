param(
    [string]$LarpDirectory = $env:LEONIDACORD_DOCTOR_LARP,
    [string]$AppDirectory,
    [string]$VodkaDirectory = $env:LEONIDACORD_DOCTOR_VODKA,
    [string]$LmbDirectory = $env:LEONIDACORD_DOCTOR_LMB,
    [string]$TequilaDirectory = $env:LEONIDACORD_DOCTOR_TEQUILA
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

Remove-Item Env:LEONIDACORD_DOCTOR_SCRIPT, Env:LEONIDACORD_DOCTOR_LARP, Env:LEONIDACORD_DOCTOR_VODKA, Env:LEONIDACORD_DOCTOR_LMB, Env:LEONIDACORD_DOCTOR_TEQUILA -ErrorAction SilentlyContinue

if (@($LarpDirectory, $VodkaDirectory, $LmbDirectory, $TequilaDirectory | Where-Object { $_ }).Count -ne 1) {
    throw 'Open LeonidaCord Doctor from your launcher folder.'
}
if ($VodkaDirectory) {
    $launcherName = 'Vodka'
    $launcherDirectory = $VodkaDirectory
    $runnerDirectory = $VodkaDirectory
    $stateFile = 'vodka-install.json'
    $launcherArgument = @{ VodkaDirectory = $VodkaDirectory }
} elseif ($LmbDirectory) {
    $launcherName = 'LarpMoreBetter'
    $launcherDirectory = $LmbDirectory
    $runnerDirectory = Join-Path $LmbDirectory 'bin'
    $stateFile = 'lmb-install.json'
    $launcherArgument = @{ LmbDirectory = $LmbDirectory }
} elseif ($TequilaDirectory) {
    $launcherName = 'Tequila'
    $launcherDirectory = $TequilaDirectory
    $runnerDirectory = $TequilaDirectory
    $stateFile = 'tequila-install.json'
    $launcherArgument = @{ TequilaDirectory = $TequilaDirectory }
} else {
    $launcherName = 'LarpCity'
    $launcherDirectory = $LarpDirectory
    $runnerDirectory = Join-Path $LarpDirectory 'bin'
    $stateFile = 'larp-install.json'
    $launcherArgument = @{ LarpDirectory = $LarpDirectory }
}
$doctorDirectory = if ($LarpDirectory) { $runnerDirectory } else { $launcherDirectory }
$doctor = Join-Path $doctorDirectory 'leonidacord-doctor.exe'

$uninstallKey = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\{703ECB6E-E526-4AE2-A86F-69609C146E65}_is1'
$install = Get-Item -LiteralPath $uninstallKey -ErrorAction SilentlyContinue
$version = 'unknown'
if ($null -ne $install) {
    if (-not $AppDirectory) { $AppDirectory = [string]$install.GetValue('Inno Setup: App Path') }
    if (-not $AppDirectory) { $AppDirectory = [string]$install.GetValue('InstallLocation') }
    $displayVersion = [string]$install.GetValue('DisplayVersion')
    if ($displayVersion -match '^\d{1,5}(\.\d{1,5}){1,3}$') { $version = $displayVersion }
}
if (-not $AppDirectory) { $AppDirectory = Join-Path $env:LOCALAPPDATA 'Programs\LeonidaCord' }
$integrationTool = Join-Path $AppDirectory 'manage-hook.ps1'
$testTool = Join-Path $AppDirectory 'LeonidaCordPresence.exe'
$issueUrl = 'https://github.com/itzdaimy/LeonidaCord/issues/new/choose'
$discordTest = 'Not run.'

function Check([string]$Status, [string]$Name, [string]$Detail) {
    [pscustomobject]@{ Status = $Status; Name = $Name; Detail = $Detail }
}

function Get-Settings {
    try {
        $settings = @(& $doctor --settings)
        if ($LASTEXITCODE -ne 0 -or $settings.Count -lt 6) { throw 'Settings unavailable.' }
        return @{
            Image = $settings[0]; Text = $settings[1]; GameProfile = $settings[2]; Console = $settings[3]
            ApplicationId = $settings[4]; Artwork = $settings[5]; Issue = ($settings | Select-Object -Skip 6) -join ' '
        }
    } catch {
        return @{
            Text = 'off'; ApplicationId = '1580938487501168728'; Artwork = 'cover'
            Issue = 'Could not run the native settings check. Run Repair.'
        }
    }
}

function Test-DiscordPipe {
    for ($index = 0; $index -lt 10; $index++) {
        $pipe = [IO.Pipes.NamedPipeClientStream]::new('.', "discord-ipc-$index", 'InOut')
        try {
            $pipe.Connect(50)
            return $true
        } catch [TimeoutException], [IO.IOException], [UnauthorizedAccessException] {
        } finally {
            $pipe.Dispose()
        }
    }
    return $false
}

function Test-TequilaPresence {
    try {
        $config = [IO.File]::ReadAllText((Join-Path $env:APPDATA 'app.tequila.launcher\launcher-config.json')) | ConvertFrom-Json
        return $config.discord.enabled -eq $true
    } catch {
        return $false
    }
}

function Get-RecentEvents {
    $log = Join-Path $AppDirectory 'LeonidaCord.log'
    if (-not [IO.File]::Exists($log)) { return }
    foreach ($line in (Get-Content -LiteralPath $log -Tail 100 -ErrorAction SilentlyContinue)) {
        if ($line -notmatch '^([0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z) (.*)$') { continue }
        $time = $Matches[1]
        $event = switch -Regex ($Matches[2]) {
            '^Attached to runner PID ' { 'Attached to runner.' }
            '^Matching Larp runner did not start|^Invalid launcher process identity|^The original Larp launcher process is unavailable|^Configured Larp executable is unavailable|^Invalid (Vodka|LarpMoreBetter|Tequila) runner process identity|^Configured (Vodka|LarpMoreBetter|Tequila) executable is unavailable|^The original (Vodka|LarpMoreBetter|Tequila) runner process is unavailable' { 'Could not attach to runner.' }
            '^Discord acknowledged Rich Presence\.$' { 'Discord acknowledged Rich Presence.' }
            '^Discord RPC unavailable\.' { 'Discord RPC unavailable.' }
            '^Runner session ended\.' { 'Runner session ended.' }
        }
        if ($event) { [pscustomobject]@{ Time = $time; Event = $event } }
    }
}

function Get-FileDigest([string]$Path) {
    $stream = [IO.File]::OpenRead($Path)
    try {
        $sha = [Security.Cryptography.SHA256]::Create()
        try { [Convert]::ToBase64String($sha.ComputeHash($stream)) }
        finally { $sha.Dispose() }
    } finally { $stream.Dispose() }
}

function Get-Checks($Settings, $Events) {
    try {
        if (-not [IO.File]::Exists($integrationTool)) { throw 'Missing integration tool.' }
        & $integrationTool -Action Inspect -AppDirectory $AppDirectory @launcherArgument
    } catch {
        Check FAIL 'Setup files' 'The installed integration tool could not run. Run LeonidaCord Setup again.'
    }

    $statePath = Join-Path $AppDirectory $stateFile
    try {
        $state = [IO.File]::ReadAllText($statePath) | ConvertFrom-Json
        if ($state.Folder -ieq $launcherDirectory) {
            Check PASS 'Installed folder' "Setup points to this $launcherName folder."
        } else {
            Check FAIL 'Installed folder' "Setup points to another $launcherName folder. Run Setup to switch folders."
        }
    } catch {
        Check WARN 'Installed folder' 'Setup has no readable folder record. Try Repair, or run setup again if it fails.'
    }

    if ($LmbDirectory) {
        $config = Join-Path $LmbDirectory 'lmb.toml'
        if ([IO.File]::Exists($config) -and [IO.File]::ReadAllText($config) -match '(?m)^\s*clean_launch\s*=\s*true\b') {
            Check WARN 'Clean Session' 'LarpMoreBetter skips every mod while Clean Session is on. Turn it off in the Mods tab to share your activity.'
        }
    }
    if ($TequilaDirectory) {
        if ([IO.File]::Exists((Join-Path $TequilaDirectory 'mods\all-off.txt'))) {
            Check WARN 'Mods switch' 'All mods are off in Tequila. Turn them back on in the Mods page to share your activity.'
        }
        if (Test-TequilaPresence) {
            Check WARN 'Tequila presence' "Tequila's own Discord Rich Presence is on, so Discord can show two cards. Turn it off in Settings > Game & Paths."
        }
    }

    $companion = Join-Path $AppDirectory 'LeonidaCord.exe'
    $repairCopy = Join-Path $AppDirectory 'repair\LeonidaCord.exe'
    try {
        if (-not [IO.File]::Exists($companion)) {
            Check FAIL 'Companion' 'LeonidaCord.exe is missing. Run Repair.'
        } elseif ([IO.File]::Exists($repairCopy) -and
            (Get-FileDigest $companion) -cne (Get-FileDigest $repairCopy)) {
            Check FAIL 'Companion' 'LeonidaCord.exe differs from its setup copy. Run Repair.'
        } else {
            Check PASS 'Companion' 'LeonidaCord.exe is present.'
        }
    } catch {
        Check WARN 'Companion' 'Could not verify LeonidaCord.exe. Close the game and check again.'
    }

    if ($Settings.Issue) {
        Check WARN 'Settings' $Settings.Issue
    } else {
        $artwork = if ($Settings.GameProfile -ceq 'on') { "console = $($Settings.Console)" } else { "image = $($Settings.Image)" }
        Check PASS 'Settings' ("game_profile = {0}, {1}, text = {2}" -f $Settings.GameProfile, $artwork, $Settings.Text)
    }

    $plugin = [IO.File]::Exists((Join-Path $runnerDirectory 'plugins\LeonidaCordVise.asi'))
    $disabledPlugin = [IO.File]::Exists((Join-Path $runnerDirectory 'plugins\.disabled\LeonidaCordVise.asi'))
    $pausedVise = [IO.File]::Exists((Join-Path $runnerDirectory 'xinput1_4.dll.off'))
    $core = [IO.File]::Exists((Join-Path $runnerDirectory 'vise_core.dll')) -and
        [IO.File]::Exists((Join-Path $runnerDirectory 'xinput1_4.dll'))
    if ($Settings.Text -ceq 'on' -and (-not $core -or -not $plugin)) {
        if (-not $core -and $pausedVise) {
            Check WARN 'VISE' "VISE is paused. Turn it on in the $launcherName Mods tab to share gameplay text."
        } elseif (-not $core) {
            Check WARN 'VISE' "Gameplay text is on. Install VISE in this $launcherName folder."
        }
        if (-not $plugin -and $disabledPlugin) {
            Check WARN 'Gameplay add-on' "LeonidaCordVise.asi is disabled. Enable it in the $launcherName Mods tab."
        } elseif (-not $plugin) {
            Check WARN 'Gameplay add-on' 'LeonidaCordVise.asi is missing. Try Repair or use bundled setup.'
        }
    } elseif ($Settings.Text -ceq 'on') {
        Check PASS 'VISE files' 'The VISE core, proxy and gameplay add-on are present. Verify gameplay text in a game session.'
    } elseif (-not $plugin -and -not $disabledPlugin -and [IO.File]::Exists((Join-Path $AppDirectory 'repair\LeonidaCordVise.asi'))) {
        Check WARN 'Gameplay add-on' 'Bundled setup provides the missing add-on. Run Repair to restore it.'
    } else {
        Check INFO 'Gameplay text' 'Optional gameplay text is off.'
    }

    if (Test-DiscordPipe) {
        Check PASS 'Discord connection' 'The local Discord desktop connection is reachable.'
    } else {
        Check WARN 'Discord connection' 'Open the Discord desktop app and run checks again.'
    }

    $lastActivity = ''
    foreach ($item in $Events) {
        switch ($item.Event) {
            'Attached to runner.' { $lastActivity = '' }
            'Could not attach to runner.' { $lastActivity = $item.Event }
            'Discord acknowledged Rich Presence.' { $lastActivity = $item.Event }
            'Discord RPC unavailable.' { $lastActivity = $item.Event }
        }
    }
    switch ($lastActivity) {
        'Discord acknowledged Rich Presence.' { Check PASS 'Recent session' $lastActivity }
        'Discord RPC unavailable.' { Check WARN 'Recent session' 'Discord RPC was unavailable. Run the Discord test.' }
        'Could not attach to runner.' { Check WARN 'Recent session' 'The companion could not attach. Start the game from your usual launcher.' }
        default { Check INFO 'Recent session' 'No recent Discord result. Start the game normally to record one.' }
    }
}

function Invoke-DiscordTest {
    if (-not [IO.File]::Exists($testTool)) {
        Write-Host 'The Discord test tool is missing. Run LeonidaCord Setup again.'
        return 'Test tool missing.'
    }
    $created = $false
    $guard = [Threading.Mutex]::new($false, 'Local\LeonidaCord-1580938487501168728', [ref]$created)
    try {
        if (-not $created -or (Get-Process -Name 'larp', 'larp-znver5', 'larp-alderlake', 'vodka', 'tequila' -ErrorAction SilentlyContinue)) {
            Write-Host 'Close the game and wait for LeonidaCord to exit before testing Discord.'
            return 'Skipped while the game or the companion was active.'
        }
        $settings = Get-Settings
        Write-Host 'Publishing a test card for 8 seconds. Check your Discord profile.'
        & $testTool $settings.ApplicationId $settings.Artwork 8 | Out-Host
        if ($LASTEXITCODE -eq 0) { return 'Discord acknowledged the test card.' }
        return 'The test card was not acknowledged.'
    } finally {
        $guard.Dispose()
    }
}

function New-Report($Checks, $Events) {
    Add-Type -AssemblyName System.IO.Compression
    $suffix = [Guid]::NewGuid().ToString('N').Substring(0, 8)
    $fileName = 'LeonidaCord-Report-{0}-{1}.zip' -f [DateTime]::UtcNow.ToString('yyyyMMdd-HHmmss'), $suffix
    $path = Join-Path ([IO.Path]::GetTempPath()) $fileName
    $stream = [IO.File]::Open($path, 'CreateNew', 'ReadWrite', 'None')
    try {
        $archive = [IO.Compression.ZipArchive]::new($stream, 'Create')
        try {
            $entry = $archive.CreateEntry('diagnostics.txt')
            $writer = [IO.StreamWriter]::new($entry.Open())
            try {
                $writer.WriteLine('LeonidaCord Doctor report')
                $writer.WriteLine('Created (UTC): ' + [DateTime]::UtcNow.ToString('o'))
                $writer.WriteLine('LeonidaCord version: ' + $version)
                $writer.WriteLine('Launcher: ' + $launcherName)
                $writer.WriteLine('Discord test: ' + $discordTest)
                $writer.WriteLine()
                foreach ($item in $Checks) { $writer.WriteLine((Format-Check $item)) }
                $writer.WriteLine()
                $writer.WriteLine('Recent companion events reported by this Windows installation:')
                foreach ($item in ($Events | Select-Object -Last 20)) {
                    $writer.WriteLine($item.Time + ' ' + $item.Event)
                }
                $writer.WriteLine()
                $writer.WriteLine('Describe what happened and attach this ZIP when filing an issue:')
                $writer.WriteLine($issueUrl)
            } finally { $writer.Dispose() }
        } finally { $archive.Dispose() }
    } catch {
        $stream.Dispose()
        [IO.File]::Delete($path)
        throw
    } finally { $stream.Dispose() }
    return $path
}

function Format-Check($Item) {
    '[{0}] {1} - {2}' -f $Item.Status, $Item.Name, $Item.Detail
}

function Show-Checks {
    $events = @(Get-RecentEvents)
    foreach ($item in (Get-Checks (Get-Settings) $events)) {
        Write-Host (Format-Check $item)
    }
}

Write-Host 'LeonidaCord Doctor'
Write-Host "$launcherName folder: $launcherDirectory`n"
try { Show-Checks } catch { Write-Host $_.Exception.Message }
while ($true) {
    Write-Host "`n[1] Run checks   [2] Test Discord   [3] Repair   [4] Create report ZIP   [5] Restore default settings   [Q] Quit"
    Write-Host 'Choose an option: ' -NoNewline
    $choice = [Console]::ReadLine()
    if ($null -eq $choice -or $choice.Trim() -ieq 'q') { break }
    try {
        switch ($choice.Trim()) {
            '1' { Show-Checks }
            '2' { $discordTest = Invoke-DiscordTest }
            '3' {
                if (-not [IO.File]::Exists($integrationTool)) { throw 'Run LeonidaCord Setup to restore the missing repair tool.' }
                & $integrationTool -Action Repair -AppDirectory $AppDirectory @launcherArgument
                if ($LASTEXITCODE -ne 0) { throw 'Repair stopped. Review the error above and try again.' }
                Write-Host "Repair finished. Running checks again.`n"
                Show-Checks
            }
            '4' {
                $events = @(Get-RecentEvents)
                $checks = @(Get-Checks (Get-Settings) $events)
                $path = New-Report $checks $events
                Write-Host "Report ZIP saved to $path"
                Write-Host "Open $issueUrl"
                Write-Host 'Describe what happened and attach the ZIP to the issue.'
            }
            '5' {
                if (-not [IO.File]::Exists($integrationTool)) { throw 'Run LeonidaCord Setup to restore the missing integration tool.' }
                Write-Host "Restore default LeonidaCord settings for ${launcherName}? Your current INI will be backed up. [y/N] " -NoNewline
                if ([Console]::ReadLine() -notmatch '^\s*y(es)?\s*$') {
                    Write-Host 'Settings kept.'
                    break
                }
                & $integrationTool -Action RestoreSettings -AppDirectory $AppDirectory @launcherArgument | Out-Host
                if ($LASTEXITCODE -ne 0) { throw 'Could not restore default settings. Review the error above and try again.' }
                Show-Checks
            }
            default { Write-Host 'Choose 1, 2, 3, 4, 5 or Q.' }
        }
    } catch { Write-Host $_.Exception.Message }
}
