param(
    [Parameter(Mandatory = $true)]
    [ValidateSet('Check', 'Apply', 'Remove', 'Inspect', 'Repair', 'RestoreSettings')]
    [string]$Action,
    [Parameter(Mandatory = $true)]
    [string]$AppDirectory,
    [string]$LarpDirectory,
    [string]$VodkaDirectory,
    [string]$LmbDirectory,
    [string]$TequilaDirectory
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

function Read-Bytes([string]$Path) {
    try {
        $attributes = [IO.File]::GetAttributes($Path)
    } catch [IO.FileNotFoundException], [IO.DirectoryNotFoundException] {
        return $null
    }
    if ($attributes -band ([IO.FileAttributes]::Directory -bor [IO.FileAttributes]::ReparsePoint)) {
        throw "Expected an ordinary file at $Path."
    }
    return ,([IO.File]::ReadAllBytes($Path))
}

function Test-SameBytes([byte[]]$First, [byte[]]$Second) {
    if ($null -eq $First -or $null -eq $Second) {
        return ($null -eq $First -and $null -eq $Second)
    }
    return [Convert]::ToBase64String($First) -ceq [Convert]::ToBase64String($Second)
}

function Read-EditableText([byte[]]$Bytes) {
    if ($null -eq $Bytes) {
        return @{ Text = ''; Encoding = [Text.Encoding]::Default; Preamble = [byte[]]@() }
    }

    $stream = [IO.MemoryStream]::new($Bytes, $false)
    $reader = [IO.StreamReader]::new($stream, [Text.Encoding]::Default, $true)
    try {
        $content = $reader.ReadToEnd()
        $encoding = $reader.CurrentEncoding
        $preamble = $encoding.GetPreamble()
        if ($content.Contains([char]0) -or
            -not (Test-SameBytes $Bytes ($preamble + $encoding.GetBytes($content)))) {
            throw 'The encoding cannot be preserved safely.'
        }
        return @{ Text = $content; Encoding = $encoding; Preamble = $preamble }
    } finally {
        $reader.Dispose()
    }
}

function Get-ScriptTokens([string]$Text) {
    $tokens = $null
    $parseErrors = $null
    $null = [Management.Automation.Language.Parser]::ParseInput($Text, [ref]$tokens, [ref]$parseErrors)
    if ($parseErrors.Count -gt 0) {
        throw ('PowerShell syntax error on line {0}: {1}' -f
            $parseErrors[0].Extent.StartLineNumber, $parseErrors[0].Message)
    }
    return $tokens
}

function Remove-ManagedBlocks([string]$Text) {
    $tokens = Get-ScriptTokens $Text
    $ranges = [Collections.Generic.List[object]]::new()
    $start = -1
    $signature = $false
    foreach ($token in $tokens) {
        if ($token.Kind -ne 'Comment' -or $token.Extent.StartColumnNumber -ne 1) { continue }
        $marker = $token.Text.TrimEnd()
        switch -CaseSensitive ($marker) {
            '# SIG # Begin signature block' { $signature = $true }
            { $_ -cin '# BEGIN LEONIDACORD', '# BEGIN LEONIDACORD (setup)' } {
                if ($start -ge 0) { throw 'The LeonidaCord startup markers are nested.' }
                $start = $token.Extent.StartOffset
                if ($marker -ceq '# BEGIN LEONIDACORD (setup)' -and $start -gt 0) {
                    $left = [regex]::Match($Text.Substring(0, $start), '(?:\r\n|\n|\r)\z')
                    $start -= $left.Length
                }
            }
            '# END LEONIDACORD' {
                if ($start -lt 0) { throw 'The LeonidaCord startup block has no opening marker.' }
                $end = $token.Extent.EndOffset
                $right = [regex]::Match($Text.Substring($end), '\A(?:\r\n|\n|\r)')
                $end += $right.Length
                $previous = if ($ranges.Count -gt 0) { $ranges[$ranges.Count - 1] }
                if ($null -ne $previous -and $start -lt ($previous.Start + $previous.Length)) {
                    $previous.Length = $end - $previous.Start
                } else {
                    $ranges.Add(@{ Start = $start; Length = $end - $start })
                }
                $start = -1
            }
        }
    }
    if ($start -ge 0) { throw 'The LeonidaCord startup block has no closing marker.' }

    for ($index = $ranges.Count - 1; $index -ge 0; $index--) {
        $range = $ranges[$index]
        $Text = $Text.Remove($range.Start, $range.Length)
    }
    return @{ Text = $Text; Count = $ranges.Count; Signed = $signature }
}

function Test-LarpFolder([string]$Directory) {
    if (-not [IO.Path]::IsPathRooted($Directory) -or -not [IO.Directory]::Exists($Directory)) {
        throw 'Select the Larp folder containing series-x.cmd and series-s.cmd.'
    }
    $launcher = Join-Path $Directory 'bin\launch.ps1'
    foreach ($requiredPath in 'series-x.cmd', 'series-s.cmd', 'bin\launch.ps1', 'bin\larp.exe') {
        if (-not [IO.File]::Exists((Join-Path $Directory $requiredPath))) {
            throw "The Larp folder is missing $requiredPath. Select the folder with both stock launchers."
        }
    }

    $seriesX = [IO.File]::ReadAllText((Join-Path $Directory 'series-x.cmd'))
    $seriesS = [IO.File]::ReadAllText((Join-Path $Directory 'series-s.cmd'))
    $script = [IO.File]::ReadAllText($launcher)
    $launchCommand = '(?im)^\s*powershell(?:\.exe)?\s+[^\r\n]*-File\s+"%~dp0bin\\launch\.ps1"'
    $hook = [regex]::Match($script, '(?m)^\s*\.\s+\$userPs1\s*$')
    $runner = [regex]::Match($script, '(?m)^\s*\$p\s*=\s*Start-Process\s+[^\r\n]*larp\.exe')
    if ($seriesX -notmatch ($launchCommand + '\s+%\*') -or
        $seriesS -notmatch ($launchCommand + '\s+-SeriesS\s+%\*') -or
        $script -notmatch '(?m)^\$userPs1\s*=\s*Join-Path\s+\$here\s+''user\.ps1''' -or
        -not $hook.Success -or -not $runner.Success -or $hook.Index -ge $runner.Index) {
        throw 'These Larp launchers do not use the expected user.ps1 hook. Use the stock LarpCity v1.3.1-rc.1 Windows NVIDIA launchers.'
    }
}

function Get-HookEdit([string]$Directory, [string]$Block, [bool]$Created) {
    $path = Join-Path $Directory 'user.ps1'
    try {
        $before = Read-Bytes $path
        $source = Read-EditableText $before
        if (-not $Block -and $source.Text -cnotmatch '(?m)^# (?:BEGIN|END) LEONIDACORD') {
            return
        }
        $clean = Remove-ManagedBlocks $source.Text
        if (-not $Block -and $clean.Count -eq 0) { return }
        if ($clean.Signed) { throw 'A signed script cannot be edited without invalidating its signature.' }

        $text = $clean.Text
        if ($Block) {
            $newline = [regex]::Match($text, '\r\n|\n|\r').Value
            if (-not $newline -or $text.EndsWith("`r")) { $newline = "`r`n" }
            $text += $newline + ($Block -replace '\r\n|\n|\r', $newline) + $newline
            $rendered = Remove-ManagedBlocks $text
            if ($rendered.Count -ne 1 -or $rendered.Text -cne $clean.Text) {
                throw 'The startup block cannot be apended safely.'
            }
            $legacyOnly = $clean.Text -ceq '' -and $source.Text -cmatch '^# BEGIN LEONIDACORD[\r\n]'
            $Created = $Created -or $null -eq $before -or $legacyOnly
        } else {
            $null = Get-ScriptTokens $text
        }

        $after = $null
        if ($Block -or -not $Created -or $text -cne '' -or $source.Preamble.Length -gt 0) {
            $after = [byte[]]($source.Preamble + $source.Encoding.GetBytes($text))
        }
        return @{ Path = $path; Before = $before; After = $after; Created = $Created }
    } catch {
        throw ('Could not update {0}. {1}' -f $path, $_.Exception.Message)
    }
}

function Get-SettingsEdit([string]$Directory) {
    $path = Join-Path $Directory 'leonidacord.ini'
    $before = Read-Bytes $path
    $templatePath = Join-Path $PSScriptRoot 'leonidacord.example.ini'
    if ($null -eq $before) {
        return @{ Path = $path; Before = $null; After = [IO.File]::ReadAllBytes($templatePath) }
    }

    $source = Read-EditableText $before
    $lineBreak = '\r\n|\n|\r'
    $setting = '^[ \t]*(?<comment>[;#][ \t]*)?(?<key>[a-z][a-z0-9_]*)[ \t]*='
    $documented = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    $active = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    foreach ($line in ($source.Text -split $lineBreak)) {
        if ($line -cmatch $setting) {
            $null = $documented.Add($Matches['key'])
            if (-not $Matches['comment']) { $null = $active.Add($Matches['key']) }
        }
    }

    $newline = [regex]::Match($source.Text, $lineBreak).Value
    if (-not $newline) { $newline = "`r`n" }
    $template = ([IO.File]::ReadAllText($templatePath) -replace $lineBreak, "`n").TrimEnd([char]10)
    $additions = foreach ($section in ($template -split '\n{2,}')) {
        $hasMissingSettings = $false
        $lines = foreach ($line in ($section -split '\n')) {
            if ($line -cmatch $setting) {
                $key = $Matches['key']
                if ($Matches['comment']) {
                    if (-not $documented.Add($key)) { continue }
                } else {
                    if (-not $active.Add($key)) { continue }
                    $null = $documented.Add($key)
                }
                $hasMissingSettings = $true
            }
            $line
        }
        if ($hasMissingSettings) { $lines -join $newline }
    }
    if (-not $additions) { return }

    $suffix = '; LeonidaCord settings added by Setup' + $newline +
        '; Remove the leading semicolon to customize an option.' +
        $newline + $newline + ($additions -join ($newline + $newline)) + $newline
    if ($source.Text.Length -gt 0) {
        $suffix = $newline + $suffix
        if ($source.Text -notmatch '[\r\n]\z') { $suffix = $newline + $suffix }
    }
    $after = [byte[]]($before + $source.Encoding.GetBytes($suffix))
    return @{ Path = $path; Before = $before; After = $after }
}

function Get-ContentHash([byte[]]$Bytes) {
    if ($null -eq $Bytes) { return '' }
    $sha = [Security.Cryptography.SHA256]::Create()
    try { return [Convert]::ToBase64String($sha.ComputeHash($Bytes)) }
    finally { $sha.Dispose() }
}

function Get-OwnedFileEdit([string]$Path, [byte[]]$Payload, [string]$OwnedHash) {
    if ($null -eq $Payload -and -not $OwnedHash) { return }
    $before = Read-Bytes $Path
    $afterHash = Get-ContentHash $Payload
    $beforeHash = Get-ContentHash $before
    if ($beforeHash -and $beforeHash -cne $OwnedHash -and $beforeHash -cne $afterHash) {
        Write-Warning "Kept the existing file at $Path."
        return
    }
    return @{ Path = $Path; Before = $before; After = $Payload; Hash = $afterHash }
}

function Get-ModFileEdit([string]$Path, [byte[]]$Payload, [string]$OwnedHash) {
    if ($null -eq $Payload -and -not $OwnedHash) { return }
    $parent = [IO.Path]::GetDirectoryName($Path)
    try {
        $attributes = [IO.File]::GetAttributes($parent)
    } catch [IO.FileNotFoundException], [IO.DirectoryNotFoundException] {
        $attributes = $null
    }
    if ($null -ne $attributes -and
        ((-not ($attributes -band [IO.FileAttributes]::Directory)) -or
         ($attributes -band [IO.FileAttributes]::ReparsePoint))) {
        throw "Expected an ordinary mod directory at $parent."
    }
    $edit = Get-OwnedFileEdit $Path $Payload $OwnedHash
    if ($null -ne $edit) {
        $edit.CreateParent = $null -ne $Payload -and $null -eq $attributes
        return $edit
    }
}

function Get-FullFolder([string]$Directory) {
    $path = [IO.Path]::GetFullPath($Directory)
    if ($path.Length -gt [IO.Path]::GetPathRoot($path).Length) { $path = $path.TrimEnd('\', '/') }
    return $path
}

$vodkaLauncher = @{
    Name = 'Vodka'; StateFile = 'vodka-install.json'; Executables = 'vodka.exe', 'vodka-launcher.exe'
    Mod = 'mods\LeonidaCordVodka'; Plugins = 'plugins'; ModsPage = 'Vodka Mods'
    DisabledMods = 'mods\LeonidaCordVodka.dll.disabled', 'mods\LeonidaCordVodka.dll.off'
}
$lmbLauncher = @{
    Name = 'LarpMoreBetter'; StateFile = 'lmb-install.json'; Executables = 'larp-launcher.exe', 'bin\larp.exe'
    Mod = 'mods\LeonidaCord'; Plugins = 'bin\plugins'; ModsPage = "LarpMoreBetter's Mods tab"
    DisabledMods = 'mods\LeonidaCord.dll.disabled', 'mods\LeonidaCord.dll.off'
}
$tequilaLauncher = @{
    Name = 'Tequila'; StateFile = 'tequila-install.json'; Executables = 'tequila.exe', 'tequila-launcher.exe'
    Mod = 'mods\LeonidaCord'; Plugins = 'plugins'; ModsPage = "Tequila's Mods page"
    DisabledMods = @('mods\disabled\LeonidaCord.dll')
}

function Test-ModLauncherFolder($Launcher, [string]$Directory) {
    $name = $Launcher.Name
    $executables = $Launcher.Executables -join ' and '
    if (-not [IO.Path]::IsPathRooted($Directory) -or -not [IO.Directory]::Exists($Directory)) {
        throw "Select the $name folder containing $executables."
    }
    foreach ($file in $Launcher.Executables) {
        if (-not [IO.File]::Exists((Join-Path $Directory $file))) {
            throw "The $name folder is missing $file. Select the folder containing $executables."
        }
    }
}

function Get-ModConfig {
    $companion = Join-Path (Get-FullFolder $AppDirectory) 'LeonidaCord.exe'
    $encoding = [Text.Encoding]::Unicode
    return ,([byte[]]($encoding.GetPreamble() + $encoding.GetBytes("[LeonidaCord]`r`nCompanion=$companion`r`n")))
}

function Get-ModCopies($Launcher, [string]$Directory) {
    foreach ($file in @($Launcher.Mod + '.dll') + $Launcher.DisabledMods) {
        $candidate = Join-Path $Directory $file
        if ($null -ne (Read-Bytes $candidate)) { $candidate }
    }
}

function Get-PluginPath($Launcher, [string]$Directory) {
    $plugins = Join-Path $Directory $Launcher.Plugins
    $disabled = Join-Path $plugins '.disabled\LeonidaCordVise.asi'
    if ($null -ne (Read-Bytes $disabled)) { return $disabled }
    return Join-Path $plugins 'LeonidaCordVise.asi'
}

function Get-ModLauncherChanges($Launcher, [string]$Target, [string]$PayloadDirectory = $PSScriptRoot, [switch]$Repair) {
    $name = $Launcher.Name
    $statePath = Join-Path $AppDirectory $Launcher.StateFile
    $stateBytes = Read-Bytes $statePath
    $previous = @{ Folder = ''; ModHash = ''; ConfigHash = ''; ModsDirectoryCreated = $false }
    $previousPluginHash = ''
    $previousPluginDirectoryCreated = $false
    $previousDoctorHash = ''
    if ($null -ne $stateBytes) {
        $previous = [Text.Encoding]::UTF8.GetString($stateBytes) | ConvertFrom-Json
        if ($previous.Folder -isnot [string] -or -not [IO.Path]::IsPathRooted($previous.Folder) -or
            $previous.ModHash -isnot [string] -or $previous.ConfigHash -isnot [string] -or
            $previous.ModsDirectoryCreated -isnot [bool]) {
            throw "The saved $name integration settings could not be read safely."
        }
        if ($null -ne $previous.PSObject.Properties['PluginHash']) {
            $previousPluginHash = [string]$previous.PluginHash
            $previousPluginDirectoryCreated = $previous.PluginDirectoryCreated -eq $true
        }
        if ($null -ne $previous.PSObject.Properties['DoctorHash']) {
            $previousDoctorHash = [string]$previous.DoctorHash
        }
    }

    $edits = @()
    $newState = $null
    $oldDirectories = @()
    if ($Target) {
        Test-ModLauncherFolder $Launcher $Target
        if ($Repair -and $Target -ine $previous.Folder) {
            throw "Run LeonidaCord Setup to install or move the $name integration to this folder."
        }
        $payload = Read-Bytes (Join-Path $PayloadDirectory 'LeonidaCordVodka.dll')
        if ($null -eq $payload) { throw 'The LeonidaCord startup mod payload is missing. Run Setup again.' }
        $config = Get-ModConfig
        $sameFolder = $Target -ieq $previous.Folder
        $modHash = if ($sameFolder) { $previous.ModHash } else { '' }
        $configHash = if ($sameFolder) { $previous.ConfigHash } else { '' }
        $configPath = Join-Path $Target ($Launcher.Mod + '.ini')
        $modPath = Join-Path $Target ($Launcher.Mod + '.dll')
        $configEdit = Get-ModFileEdit $configPath $config $configHash
        $modCopies = @(Get-ModCopies $Launcher $Target)
        if ($modCopies.Count -gt 1) {
            throw "The $name mods folder contains multiple copies of the LeonidaCord mod. Keep one copy before running setup again."
        }
        if ($modCopies.Count -eq 1) { $modPath = $modCopies[0] }
        $modEdit = Get-ModFileEdit $modPath $payload $modHash
        if ($null -eq $configEdit -or $null -eq $modEdit) {
            $modName = [IO.Path]::GetFileName($Launcher.Mod)
            throw "The $name mods folder contains a conflicting $modName.dll or $modName.ini. Move the conflicting file before running setup again."
        }
        $edits += $configEdit, $modEdit

        $pluginHash = if ($sameFolder) { $previousPluginHash } else { '' }
        $pluginDirectoryCreated = $sameFolder -and $previousPluginDirectoryCreated
        $pluginPayload = Read-Bytes (Join-Path $PayloadDirectory 'LeonidaCordVise.asi')
        if ($null -ne $pluginPayload) {
            $plugin = Get-ModFileEdit (Get-PluginPath $Launcher $Target) $pluginPayload $pluginHash
            if ($null -ne $plugin) {
                $edits += $plugin
                $pluginHash = $plugin.Hash
                $pluginDirectoryCreated = $pluginDirectoryCreated -or $plugin.CreateParent
            }
        }
        $settings = Get-SettingsEdit $Target
        if ($null -ne $settings) { $edits += $settings }
        $doctorHash = if ($sameFolder) { $previousDoctorHash } else { '' }
        $doctorPayload = Read-Bytes (Join-Path $PayloadDirectory 'leonidacord-doctor.exe')
        if ($null -ne $doctorPayload) {
            $doctor = Get-OwnedFileEdit (Join-Path $Target 'leonidacord-doctor.exe') $doctorPayload $doctorHash
            if ($null -ne $doctor) {
                $edits += $doctor
                $doctorHash = $doctor.Hash
            }
        }
        $newState = [Text.Encoding]::UTF8.GetBytes((@{
            Folder = $Target; ModHash = $modEdit.Hash; ConfigHash = $configEdit.Hash
            ModsDirectoryCreated = $modEdit.CreateParent -or ($sameFolder -and $previous.ModsDirectoryCreated)
            PluginHash = $pluginHash; PluginDirectoryCreated = $pluginDirectoryCreated; DoctorHash = $doctorHash
        } | ConvertTo-Json -Compress))
    }

    if ($previous.Folder -and $Target -ine $previous.Folder) {
        foreach ($file in @($Launcher.Mod + '.dll') + $Launcher.DisabledMods) {
            $oldMod = Get-ModFileEdit (Join-Path $previous.Folder $file) $null $previous.ModHash
            if ($null -ne $oldMod) { $edits += $oldMod }
        }
        $oldConfig = Get-ModFileEdit (Join-Path $previous.Folder ($Launcher.Mod + '.ini')) $null $previous.ConfigHash
        if ($null -ne $oldConfig) { $edits += $oldConfig }
        $oldPlugin = Get-ModFileEdit (Get-PluginPath $Launcher $previous.Folder) $null $previousPluginHash
        if ($null -ne $oldPlugin) { $edits += $oldPlugin }
        $oldDoctor = Get-OwnedFileEdit (Join-Path $previous.Folder 'leonidacord-doctor.exe') $null $previousDoctorHash
        if ($null -ne $oldDoctor) { $edits += $oldDoctor }
        if ($previous.ModsDirectoryCreated) { $oldDirectories += Join-Path $previous.Folder 'mods' }
        if ($previousPluginDirectoryCreated) { $oldDirectories += Join-Path $previous.Folder $Launcher.Plugins }
    }
    $edits += @{ Path = $statePath; Before = $stateBytes; After = $newState }
    return @{ Edits = $edits; OldDirectories = $oldDirectories }
}

function Get-DoctorEdit([string]$Directory, [byte[]]$Payload, [string]$OwnedHash) {
    if ($null -eq $Payload -and -not $OwnedHash) { return }
    $bin = Join-Path $Directory 'bin'
    if ([IO.Directory]::Exists($bin) -and
        ([IO.File]::GetAttributes($bin) -band [IO.FileAttributes]::ReparsePoint)) {
        throw 'Expected an ordinary Larp bin directory for LeonidaCord Doctor.'
    }
    Get-OwnedFileEdit (Join-Path $bin 'leonidacord-doctor.exe') $Payload $OwnedHash
}

function Get-StartupBlock {
    $encoded = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($AppDirectory))
    $template = [IO.File]::ReadAllText((Join-Path $PSScriptRoot 'larp-user.ps1')).TrimEnd()
    $template.Replace('__LEONIDACORD_INSTALL_DIRECTORY__', $encoded)
}

function Get-Inspection {
    try {
        Test-LarpFolder $LarpDirectory
        [pscustomobject]@{ Status = 'PASS'; Name = 'Larp launchers'; Detail = 'Both profiles use the stock user.ps1 hook.' }
    } catch {
        [pscustomobject]@{ Status = 'FAIL'; Name = 'Larp launchers'; Detail = 'Check that this folder has both stock launchers, bin\launch.ps1 and bin\larp.exe.' }
    }
    try {
        $hook = Get-HookEdit $LarpDirectory (Get-StartupBlock) $false
        if (Test-SameBytes $hook.Before $hook.After) {
            [pscustomobject]@{ Status = 'PASS'; Name = 'Startup hook'; Detail = 'user.ps1 starts the installed companion.' }
        } else {
            [pscustomobject]@{ Status = 'FAIL'; Name = 'Startup hook'; Detail = 'The managed block in user.ps1 is missing or outdated. Run Repair.' }
        }
    } catch {
        [pscustomobject]@{ Status = 'FAIL'; Name = 'Startup hook'; Detail = 'The hook or its installed template could not be read safely. Check user.ps1 and rerun setup if needed.' }
    }
}

function Get-ModLauncherInspection($Launcher, [string]$Directory) {
    $name = $Launcher.Name
    try {
        Test-ModLauncherFolder $Launcher $Directory
        [pscustomobject]@{ Status = 'PASS'; Name = "$name executables"; Detail = ($Launcher.Executables -join ' and ') + ' are present.' }
    } catch {
        [pscustomobject]@{ Status = 'FAIL'; Name = "$name executables"; Detail = $_.Exception.Message }
        return
    }
    try {
        $mods = @(Get-ModCopies $Launcher $Directory)
        if ($mods.Count -ne 1) {
            throw "Expected one copy of the LeonidaCord $name mod. Check the mods folder and run Repair."
        }
        if (-not (Test-SameBytes (Read-Bytes (Join-Path $Directory ($Launcher.Mod + '.ini'))) (Get-ModConfig))) {
            throw "The $name mod configuration is missing or points to a different companion. Run Repair."
        }
        if ($mods[0] -ieq (Join-Path $Directory ($Launcher.Mod + '.dll'))) {
            [pscustomobject]@{ Status = 'PASS'; Name = "$name mod"; Detail = 'The startup mod is present and points to the installed companion.' }
        } else {
            [pscustomobject]@{ Status = 'WARN'; Name = "$name mod"; Detail = "The startup mod is disabled. Enable LeonidaCord in $($Launcher.ModsPage) to share your activity." }
        }
    } catch {
        [pscustomobject]@{ Status = 'FAIL'; Name = "$name mod"; Detail = $_.Exception.Message }
    }
}

function Get-RepairCompanionEdit([string]$PayloadDirectory) {
    $path = Join-Path $AppDirectory 'LeonidaCord.exe'
    $installed = Read-Bytes $path
    $backup = Read-Bytes (Join-Path $PayloadDirectory 'LeonidaCord.exe')
    if ($null -ne $backup) {
        return @{ Path = $path; Before = $installed; After = $backup }
    }
    if ($null -eq $installed) {
        throw 'The companion and its repair copy are missing. Run LeonidaCord Setup again.'
    }
}

function Restore-DefaultSettings([string]$Directory, [string]$StateFile) {
    $stateBytes = Read-Bytes (Join-Path $AppDirectory $StateFile)
    if ($null -eq $stateBytes) { throw 'Run LeonidaCord Setup for this launcher before restoring its settings.' }
    $state = [Text.Encoding]::UTF8.GetString($stateBytes) | ConvertFrom-Json
    $target = Get-FullFolder $Directory
    if ($state.Folder -ine $target) { throw 'LeonidaCord is installed for a different launcher folder.' }

    $path = Join-Path $target 'leonidacord.ini'
    $before = Read-Bytes $path
    $defaults = Read-Bytes (Join-Path $PSScriptRoot 'leonidacord.example.ini')
    if (-not $defaults) { throw 'The default settings file is missing or empty. Run LeonidaCord Setup again.' }
    if (Test-SameBytes $before $defaults) { return 'Settings already match the defaults.' }

    $edits = @()
    if ($null -ne $before) {
        $suffix = [Guid]::NewGuid().ToString('N').Substring(0, 8)
        $name = 'leonidacord.ini.{0}-{1}.bak' -f [DateTime]::UtcNow.ToString('yyyyMMdd-HHmmss'), $suffix
        $backupPath = Join-Path $target $name
        $edits += @{ Path = $backupPath; Before = $null; After = $before }
    }
    $edits += @{ Path = $path; Before = $before; After = $defaults }
    Invoke-Edits $edits $false
    if ($null -ne $before) { "Previous settings saved to $backupPath" }
    'Default settings restored.'
}

function Remove-EmptyModDirectory([string]$Path) {
    try {
        if (-not ([IO.File]::GetAttributes($Path) -band [IO.FileAttributes]::ReparsePoint)) {
            [IO.Directory]::Delete($Path, $false)
        }
    } catch [IO.IOException], [UnauthorizedAccessException] {

    }
}

function Invoke-Edits($Edits, [bool]$CheckOnly) {
    $applied = [Collections.Generic.List[object]]::new()
    $staged = [Collections.Generic.List[object]]::new()
    $createdModDirectories = [Collections.Generic.List[string]]::new()
    $succeeded = $false
    try {
        foreach ($edit in $Edits) {
            if (Test-SameBytes $edit.Before $edit.After) { continue }
            $parent = [IO.Path]::GetDirectoryName($edit.Path)
            if ($edit.ContainsKey('CreateParent') -and $edit.CreateParent) {
                if ($CheckOnly) {
                    $parent = [IO.Path]::GetDirectoryName($parent)
                } elseif (-not [IO.Directory]::Exists($parent)) {
                    $null = [IO.Directory]::CreateDirectory($parent)
                    $createdModDirectories.Add($parent)
                }
            }
            if ($CheckOnly -and -not [IO.Directory]::Exists($parent)) {
                continue
            }
            if ($null -ne $edit.Before) {
                $file = [IO.File]::Open($edit.Path, 'Open', 'ReadWrite', 'ReadWrite, Delete')
                $file.Dispose()
            }
            $sidecar = Join-Path $parent ('.leonidacord-' + [Guid]::NewGuid().ToString('N'))
            $edit.Stage = $sidecar + '.tmp'
            $edit.Backup = $sidecar + '.bak'
            $staged.Add($edit)
            $bytes = [byte[]]::new(0)
            if ($null -ne $edit.After) { $bytes = $edit.After }
            [IO.File]::WriteAllBytes($edit.Stage, $bytes)
        }
        if ($CheckOnly) { return }

        foreach ($edit in $staged) {
            if (-not (Test-SameBytes (Read-Bytes $edit.Path) $edit.Before)) {
                throw "The file changed during setup. Close its editor and try again: $($edit.Path)"
            }
            if ($null -eq $edit.After) {
                [IO.File]::Move($edit.Path, $edit.Backup)
            } elseif ($null -eq $edit.Before) {
                [IO.File]::Move($edit.Stage, $edit.Path)
            } else {
                [IO.File]::Replace($edit.Stage, $edit.Path, $edit.Backup)
            }
            $applied.Add($edit)
        }
        $succeeded = $true
    } catch {
        $failure = $_.Exception.Message
        for ($index = $applied.Count - 1; $index -ge 0; $index--) {
            $edit = $applied[$index]
            try {
                if (-not (Test-SameBytes (Read-Bytes $edit.Path) $edit.After)) {
                    throw 'The file was edited while setup was running.'
                }
                if ($null -eq $edit.Before) {
                    [IO.File]::Delete($edit.Path)
                } elseif ($null -eq $edit.After) {
                    [IO.File]::Move($edit.Backup, $edit.Path)
                } else {
                    [IO.File]::Replace($edit.Backup, $edit.Path, [NullString]::Value)
                }
            } catch {
                $edit.KeepBackup = $true
                $failure += " Rollback needs attention at $($edit.Path). Backup path: $($edit.Backup)."
            }
        }
        throw $failure
    } finally {
        foreach ($edit in $staged) {
            Remove-Item -LiteralPath $edit.Stage -Force -ErrorAction SilentlyContinue
            if (-not $edit.ContainsKey('KeepBackup')) {
                Remove-Item -LiteralPath $edit.Backup -Force -ErrorAction SilentlyContinue
            }
        }
        if (-not $succeeded) {
            foreach ($directory in $createdModDirectories) { Remove-EmptyModDirectory $directory }
        }
    }
}

$modLauncher = $vodkaLauncher
$modDirectory = $VodkaDirectory
if ($LmbDirectory) {
    $modLauncher = $lmbLauncher
    $modDirectory = $LmbDirectory
} elseif ($TequilaDirectory) {
    $modLauncher = $tequilaLauncher
    $modDirectory = $TequilaDirectory
}

if ($Action -eq 'Inspect') {
    if ($modDirectory) { Get-ModLauncherInspection $modLauncher $modDirectory } else { Get-Inspection }
    return
}

$operationLock = $null
try {
    if ($Action -in 'Repair', 'RestoreSettings') {
        if (@($LarpDirectory, $VodkaDirectory, $LmbDirectory, $TequilaDirectory | Where-Object { $_ }).Count -ne 1) {
            throw 'Choose one launcher folder.'
        }
        $newLock = $false
        $operationLock = [Threading.Mutex]::new($false, 'LeonidaCordSetup', [ref]$newLock)
        if (-not $newLock) { throw 'Close LeonidaCord Setup or the other Doctor operation before trying again.' }
    }
    if ($Action -eq 'RestoreSettings') {
        if ($modDirectory) {
            Restore-DefaultSettings $modDirectory $modLauncher.StateFile
        } else {
            Restore-DefaultSettings $LarpDirectory 'larp-install.json'
        }
        exit 0
    }
    if ($Action -eq 'Repair') {
        if (Get-Process -Name 'larp', 'larp-znver5', 'larp-alderlake', 'vodka', 'tequila', 'LeonidaCord', 'LeonidaCordPresence' -ErrorAction SilentlyContinue) {
            throw 'Close the game and wait for LeonidaCord to exit before repairing.'
        }
        $repairPayload = Join-Path $AppDirectory 'repair'
        if ($modDirectory) {
            Test-ModLauncherFolder $modLauncher $modDirectory
            $changes = Get-ModLauncherChanges $modLauncher (Get-FullFolder $modDirectory) $repairPayload -Repair
            $companionEdit = Get-RepairCompanionEdit $repairPayload
            $edits = @($changes.Edits)
            if ($null -ne $companionEdit) { $edits += $companionEdit }
            Invoke-Edits $edits $false
            exit 0
        }
    }
    $statePath = Join-Path $AppDirectory 'larp-install.json'
    $stateBytes = Read-Bytes $statePath
    $previousFolder = ''
    $created = $false
    $previousPluginHash = ''
    $previousPluginDirectoryCreated = $false
    $previousDoctorHash = ''
    if ($null -ne $stateBytes) {
        $state = [Text.Encoding]::UTF8.GetString($stateBytes) | ConvertFrom-Json
        if ($state.Folder -isnot [string] -or -not [IO.Path]::IsPathRooted($state.Folder) -or
            $state.Created -isnot [bool]) {
            throw 'The saved Larp integration settings could not be read safely.'
        }
        $previousFolder = $state.Folder
        $created = $state.Created
        if ($null -ne $state.PSObject.Properties['PluginHash']) {
            $previousPluginHash = [string]$state.PluginHash
            $previousPluginDirectoryCreated = $state.PluginDirectoryCreated -eq $true
        }
        if ($null -ne $state.PSObject.Properties['DoctorHash']) {
            $previousDoctorHash = [string]$state.DoctorHash
        }
    }

    $edits = @()
    $newState = $null
    $oldPluginDirectory = ''
    $target = ''
    $modTargets = @{ Vodka = ''; LarpMoreBetter = ''; Tequila = '' }
    if ($Action -in 'Check', 'Apply') {
        if (-not ($LarpDirectory -or $VodkaDirectory -or $LmbDirectory -or $TequilaDirectory)) { throw 'Choose at least one launcher folder.' }
        if ($VodkaDirectory) {
            Test-ModLauncherFolder $vodkaLauncher $VodkaDirectory
            $modTargets.Vodka = Get-FullFolder $VodkaDirectory
        }
        if ($LmbDirectory) {
            Test-ModLauncherFolder $lmbLauncher $LmbDirectory
            $modTargets.LarpMoreBetter = Get-FullFolder $LmbDirectory
        }
        if ($TequilaDirectory) {
            Test-ModLauncherFolder $tequilaLauncher $TequilaDirectory
            $modTargets.Tequila = Get-FullFolder $TequilaDirectory
        }
        $folders = @($modTargets.Values | Where-Object { $_ })
        if (@($folders | Sort-Object -Unique).Count -ne $folders.Count) { throw 'Select a separate folder for each launcher.' }
    }
    if ($Action -eq 'Repair' -or ($Action -ne 'Remove' -and $LarpDirectory)) {
        Test-LarpFolder $LarpDirectory
        $target = Get-FullFolder $LarpDirectory
        if ($target -in $modTargets.Values) { throw 'Select a separate folder for each launcher.' }
        $sameFolder = $target -ieq $previousFolder
        if ($Action -eq 'Repair' -and $previousFolder -and -not $sameFolder) {
            throw 'LeonidaCord is installed for a different Larp folder. Run setup to change folders.'
        }
        $block = Get-StartupBlock
        $newHook = Get-HookEdit $target $block ($sameFolder -and $created)
        $edits += $newHook
        $settings = Get-SettingsEdit $target
        if ($null -ne $settings) { $edits += $settings }

        $pluginHash = ''
        $pluginDirectoryCreated = $false
        $doctorHash = ''
        if ($sameFolder) {
            $pluginHash = $previousPluginHash
            $pluginDirectoryCreated = $previousPluginDirectoryCreated
            $doctorHash = $previousDoctorHash
        }
        $payloadDirectory = $PSScriptRoot
        if ($Action -eq 'Repair') {
            $payloadDirectory = $repairPayload
            $companionEdit = Get-RepairCompanionEdit $payloadDirectory
            if ($null -ne $companionEdit) { $edits += $companionEdit }
        }
        $doctorPayload = Read-Bytes (Join-Path $payloadDirectory 'leonidacord-doctor.exe')
        if ($null -ne $doctorPayload) {
            $doctor = Get-DoctorEdit $target $doctorPayload $doctorHash
            if ($null -ne $doctor) {
                $edits += $doctor
                $doctorHash = $doctor.Hash
            }
        }
        $payload = Read-Bytes (Join-Path $payloadDirectory 'LeonidaCordVise.asi')
        if ($null -ne $payload) {
            $plugin = Get-ModFileEdit (Join-Path $target 'bin\plugins\LeonidaCordVise.asi') $payload $pluginHash
            if ($null -ne $plugin) {
                $edits += $plugin
                $pluginHash = $plugin.Hash
                $pluginDirectoryCreated = $pluginDirectoryCreated -or $plugin.CreateParent
            }
        }
        $newState = [Text.Encoding]::UTF8.GetBytes((@{
            Folder = $target; Created = $newHook.Created
            PluginHash = $pluginHash; PluginDirectoryCreated = $pluginDirectoryCreated; DoctorHash = $doctorHash
        } | ConvertTo-Json -Compress))
    }

    if ($previousFolder -and ($Action -eq 'Remove' -or $target -ine $previousFolder)) {
        $oldHook = Get-HookEdit $previousFolder '' $created
        if ($null -ne $oldHook) { $edits += $oldHook }
        $oldPlugin = Get-ModFileEdit (Join-Path $previousFolder 'bin\plugins\LeonidaCordVise.asi') $null $previousPluginHash
        if ($null -ne $oldPlugin) { $edits += $oldPlugin }
        $oldDoctor = Get-DoctorEdit $previousFolder $null $previousDoctorHash
        if ($null -ne $oldDoctor) { $edits += $oldDoctor }
        if ($previousPluginDirectoryCreated) {
            $oldPluginDirectory = Join-Path $previousFolder 'bin\plugins'
        }
    }
    $edits += @{ Path = $statePath; Before = $stateBytes; After = $newState }
    $oldModDirectories = @()
    if ($Action -ne 'Repair') {
        foreach ($launcher in $vodkaLauncher, $lmbLauncher, $tequilaLauncher) {
            $changes = Get-ModLauncherChanges $launcher $modTargets[$launcher.Name]
            $edits += $changes.Edits
            $oldModDirectories += $changes.OldDirectories
        }
    }
    Invoke-Edits $edits ($Action -eq 'Check')
    if ($Action -ne 'Check' -and $oldPluginDirectory) {
        Remove-EmptyModDirectory $oldPluginDirectory
    }
    if ($Action -ne 'Check') {
        foreach ($directory in $oldModDirectories) { Remove-EmptyModDirectory $directory }
    }
    exit 0
} catch {
    [Console]::Error.WriteLine($_.Exception.Message -replace '\r?\n', ' ')
    exit 1
} finally {
    if ($null -ne $operationLock) { $operationLock.Dispose() }
}
