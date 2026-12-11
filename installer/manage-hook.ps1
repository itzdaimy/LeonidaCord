param(
    [Parameter(Mandatory = $true)]
    [ValidateSet('Check', 'Apply', 'Remove')]
    [string]$Action,
    [Parameter(Mandatory = $true)]
    [string]$AppDirectory,
    [string]$LarpDirectory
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
    $gameplay = @(
        '; Gameplay text in Discord. Set to on when VISE is installed.'
        '; Relaunch Larp to apply this setting.'
        'text = off'
        ''
    )
    if ($null -eq $before) {
        $defaults = @(
            '; LeonidaCord'
            ''
            '; Discord Rich Presence image'
            '; To switch images, move the leading semicolon to the other image line and relaunch Larp.'
            'image = cover'
            '; image = cover2'
            ''
        )
        $after = [Text.Encoding]::UTF8.GetBytes((($defaults + $gameplay) -join "`r`n"))
    } else {
        $source = Read-EditableText $before
        if ($source.Text -cmatch '(?m)(?:^|\r)[ \t]*text[ \t]*=') { return }
        $newline = [regex]::Match($source.Text, '\r\n|\n|\r').Value
        if (-not $newline) { $newline = "`r`n" }
        $suffix = $gameplay -join $newline
        if ($source.Text.Length -gt 0) {
            $suffix = $newline + $suffix
            if ($source.Text -notmatch '[\r\n]\z') { $suffix = $newline + $suffix }
        }
        $after = [byte[]]($before + $source.Encoding.GetBytes($suffix))
    }
    return @{ Path = $path; Before = $before; After = $after }
}

function Get-ContentHash([byte[]]$Bytes) {
    if ($null -eq $Bytes) { return '' }
    $sha = [Security.Cryptography.SHA256]::Create()
    try { return [Convert]::ToBase64String($sha.ComputeHash($Bytes)) }
    finally { $sha.Dispose() }
}

function Get-PluginEdit([string]$Directory, [byte[]]$Payload, [string]$OwnedHash) {
    if ($null -eq $Payload -and -not $OwnedHash) { return }
    $pluginDirectory = Join-Path $Directory 'bin\plugins'
    $path = Join-Path $pluginDirectory 'LeonidaCordVise.asi'
    if ([IO.File]::Exists($pluginDirectory) -or
        ([IO.Directory]::Exists($pluginDirectory) -and
         ([IO.File]::GetAttributes($pluginDirectory) -band [IO.FileAttributes]::ReparsePoint))) {
        throw "Expected an ordinary plugin directory at $pluginDirectory."
    }
    $before = Read-Bytes $path
    $afterHash = Get-ContentHash $Payload
    $beforeHash = Get-ContentHash $before
    if ($beforeHash -and $beforeHash -cne $OwnedHash -and $beforeHash -cne $afterHash) {
        Write-Warning "Kept the existing plugin at $path."
        return
    }
    return @{
        Path = $path; Before = $before; After = $Payload; Hash = $afterHash
        CreateParent = $null -ne $Payload -and -not [IO.Directory]::Exists($pluginDirectory)
    }
}

function Remove-EmptyPluginDirectory([string]$Path) {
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
    $createdPluginDirectory = $null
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
                    $createdPluginDirectory = $parent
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
        if (-not $succeeded -and $createdPluginDirectory) {
            Remove-EmptyPluginDirectory $createdPluginDirectory
        }
    }
}

try {
    $statePath = Join-Path $AppDirectory 'larp-install.json'
    $stateBytes = Read-Bytes $statePath
    $previousFolder = ''
    $created = $false
    $previousPluginHash = ''
    $previousPluginDirectoryCreated = $false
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
    }

    $edits = @()
    $newState = $null
    $oldPluginDirectory = ''
    $target = ''
    if ($Action -ne 'Remove') {
        Test-LarpFolder $LarpDirectory
        $target = [IO.Path]::GetFullPath($LarpDirectory)
        if ($target.Length -gt [IO.Path]::GetPathRoot($target).Length) {
            $target = $target.TrimEnd('\')
        }
        $encodedDirectory = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($AppDirectory))
        $template = [IO.File]::ReadAllText((Join-Path $PSScriptRoot 'larp-user.ps1')).TrimEnd()
        $block = $template.Replace('__LEONIDACORD_INSTALL_DIRECTORY__', $encodedDirectory)
        $sameFolder = $target -ieq $previousFolder
        $newHook = Get-HookEdit $target $block ($sameFolder -and $created)
        $edits += $newHook
        $settings = Get-SettingsEdit $target
        if ($null -ne $settings) { $edits += $settings }

        $pluginHash = ''
        $pluginDirectoryCreated = $false
        if ($sameFolder) {
            $pluginHash = $previousPluginHash
            $pluginDirectoryCreated = $previousPluginDirectoryCreated
        }
        $payload = Read-Bytes (Join-Path $PSScriptRoot 'LeonidaCordVise.asi')
        if ($null -ne $payload) {
            $plugin = Get-PluginEdit $target $payload $pluginHash
            if ($null -ne $plugin) {
                $edits += $plugin
                $pluginHash = $plugin.Hash
                $pluginDirectoryCreated = $pluginDirectoryCreated -or $plugin.CreateParent
            }
        }
        $newState = [Text.Encoding]::UTF8.GetBytes((@{
            Folder = $target; Created = $newHook.Created
            PluginHash = $pluginHash; PluginDirectoryCreated = $pluginDirectoryCreated
        } | ConvertTo-Json -Compress))
    }

    if ($previousFolder -and ($Action -eq 'Remove' -or $target -ine $previousFolder)) {
        $oldHook = Get-HookEdit $previousFolder '' $created
        if ($null -ne $oldHook) { $edits += $oldHook }
        $oldPlugin = Get-PluginEdit $previousFolder $null $previousPluginHash
        if ($null -ne $oldPlugin) { $edits += $oldPlugin }
        if ($previousPluginDirectoryCreated) {
            $oldPluginDirectory = Join-Path $previousFolder 'bin\plugins'
        }
    }
    $edits += @{ Path = $statePath; Before = $stateBytes; After = $newState }
    Invoke-Edits $edits ($Action -eq 'Check')
    if ($Action -ne 'Check' -and $oldPluginDirectory) {
        Remove-EmptyPluginDirectory $oldPluginDirectory
    }
    exit 0
} catch {
    [Console]::Error.WriteLine($_.Exception.Message -replace '\r?\n', ' ')
    exit 1
}
