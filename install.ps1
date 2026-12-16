#Requires -Version 5.1
<#
.SYNOPSIS
  Install or uninstall the "Apple Firefox" userChrome.css theme.

.DESCRIPTION
  Copies the theme in ./chrome into one or more Firefox profiles, backs up the
  existing chrome folder, enables toolkit.legacyUserProfileCustomizations.stylesheets
  through a marked block in user.js (only if it is not already enabled), and
  writes an uninstall manifest. No browsing data, bookmarks, passwords,
  extensions or Firefox installation files are touched.

.PARAMETER Uninstall
  Restore the backups and remove the files that this installer created.

.PARAMETER ProfilePath
  One or more profile directories (the folder that contains prefs.js).
  Default: the default profile from profiles.ini.

.PARAMETER AllProfiles
  Install into every profile listed in profiles.ini.

.PARAMETER Force
  Continue even if Firefox appears to be running.

.PARAMETER SkipPref
  Do not touch user.js. You must enable the stylesheet pref yourself.

.PARAMETER DryRun
  Show what would happen without writing anything.

.PARAMETER ProfilesIni
  Override the profiles.ini path (useful for portable installs and testing).

.EXAMPLE
  .\install.ps1
.EXAMPLE
  .\install.ps1 -AllProfiles
.EXAMPLE
  .\install.ps1 -Uninstall
#>
[CmdletBinding()]
param(
    [switch]$Uninstall,
    [string[]]$ProfilePath,
    [switch]$AllProfiles,
    [switch]$Force,
    [switch]$SkipPref,
    [switch]$DryRun,
    [string]$ProfilesIni
)

$ErrorActionPreference = 'Stop'

$ThemeName   = 'Apple Firefox'
$ThemeVersion = '1.0.0'
$MarkerName  = '.apple-firefox'
$PrefName    = 'toolkit.legacyUserProfileCustomizations.stylesheets'
$BlockStart  = '// >>> apple-firefox'
$BlockEnd    = '// <<< apple-firefox'

$RepoRoot      = $PSScriptRoot
$SourceChrome  = Join-Path $RepoRoot 'chrome'

function Write-Step  { param($Message) Write-Host "  $Message" }
function Write-Ok    { param($Message) Write-Host "  [ok] $Message" -ForegroundColor Green }
function Write-Warn  { param($Message) Write-Host "  [!!] $Message" -ForegroundColor Yellow }

# ---------------------------------------------------------------- profiles.ini

function Get-DefaultProfilesIni {
    if ($env:OS -eq 'Windows_NT' -or $env:APPDATA) {
        return (Join-Path $env:APPDATA 'Mozilla\Firefox\profiles.ini')
    }
    $isMac = ($PSVersionTable.PSVersion.Major -ge 6) -and $IsMacOS
    if ($isMac) { return (Join-Path $HOME 'Library/Application Support/Firefox/profiles.ini') }
    return (Join-Path $HOME '.mozilla/firefox/profiles.ini')
}

function Read-Profiles {
    param([string]$IniPath)

    $sections = [ordered]@{}
    $current = $null
    foreach ($line in [IO.File]::ReadAllLines($IniPath)) {
        $t = $line.Trim()
        if ($t -match '^\[(.+)\]$') {
            $current = @{}
            $sections[$Matches[1]] = $current
            continue
        }
        if ($null -eq $current) { continue }
        $i = $t.IndexOf('=')
        if ($i -lt 1) { continue }
        $current[$t.Substring(0, $i).Trim()] = $t.Substring($i + 1).Trim()
    }

    $baseDir = Split-Path -Parent $IniPath
    $profiles = @()
    foreach ($key in $sections.Keys) {
        if ($key -notmatch '^Profile\d+$') { continue }
        $section = $sections[$key]
        $path = $section['Path']
        if ([string]::IsNullOrWhiteSpace($path)) { continue }
        if ($section['IsRelative'] -eq '1' -or -not [IO.Path]::IsPathRooted($path)) {
            $full = Join-Path $baseDir $path
        } else {
            $full = $path
        }
        $profiles += [pscustomobject]@{
            Name      = if ($section['Name']) { $section['Name'] } else { Split-Path -Leaf $full }
            Path      = [IO.Path]::GetFullPath($full).TrimEnd('\', '/')
            IsDefault = ($section['Default'] -eq '1')
        }
    }
    return $profiles
}

function Test-ProfileDir {
    param([string]$Path)
    if (-not (Test-Path -LiteralPath $Path -PathType Container)) { return $false }
    return (Test-Path -LiteralPath (Join-Path $Path 'prefs.js') -PathType Leaf) -or
           (Test-Path -LiteralPath (Join-Path $Path 'times.json') -PathType Leaf)
}

# ------------------------------------------------------------- helpers: prefs

function Test-PrefEnabled {
    param([string]$ProfileDir)
    foreach ($fileName in @('prefs.js', 'user.js')) {
        $file = Join-Path $ProfileDir $fileName
        if (-not (Test-Path -LiteralPath $file -PathType Leaf)) { continue }
        $text = [IO.File]::ReadAllText($file)
        if ($text -match [regex]::Escape($PrefName) + '"?\s*,\s*true') { return $true }
    }
    return $false
}

function Add-PrefBlock {
    param([string]$ProfileDir)
    $userJs = Join-Path $ProfileDir 'user.js'
    $existing = if (Test-Path -LiteralPath $userJs -PathType Leaf) {
        [IO.File]::ReadAllText($userJs)
    } else { '' }
    if ($existing.Contains($BlockStart)) { return }
    $block = "$BlockStart`r`nuser_pref(`"$PrefName`", true);`r`n$BlockEnd`r`n"
    if ($existing.Length -gt 0 -and -not $existing.EndsWith("`n")) { $block = "`r`n" + $block }
    if ($DryRun) { Write-Step "would append the stylesheet pref to user.js"; return }
    [IO.File]::WriteAllText($userJs, $existing + $block, [Text.UTF8Encoding]::new($false))
    Write-Ok 'enabled the userChrome stylesheet pref in user.js'
}

function Remove-PrefBlock {
    param([string]$ProfileDir)
    $userJs = Join-Path $ProfileDir 'user.js'
    if (-not (Test-Path -LiteralPath $userJs -PathType Leaf)) { return }
    $text = [IO.File]::ReadAllText($userJs)
    $start = $text.IndexOf($BlockStart)
    $end   = $text.IndexOf($BlockEnd)
    if ($start -lt 0 -or $end -lt $start) { return }
    $end += $BlockEnd.Length
    while ($end -lt $text.Length -and ($text[$end] -eq "`r" -or $text[$end] -eq "`n")) { $end++ }
    $newText = $text.Substring(0, $start) + $text.Substring($end)
    $newText = $newText.TrimEnd("`r", "`n")
    if ($DryRun) { Write-Step 'would remove the managed pref block from user.js'; return }
    if ([string]::IsNullOrWhiteSpace($newText)) {
        Remove-Item -LiteralPath $userJs -Force
        Write-Ok 'removed the pref block (user.js deleted, it only held our block)'
    } else {
        [IO.File]::WriteAllText($userJs, $newText + "`r`n", [Text.UTF8Encoding]::new($false))
        Write-Ok 'removed the managed pref block from user.js'
    }
}

# ------------------------------------------------------ helpers: file records

function Get-FileHashString {
    param([string]$Path)
    return (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant()
}

function Get-SourceFiles {
    $files = Get-ChildItem -LiteralPath $SourceChrome -Recurse -File -Force
    foreach ($file in $files) {
        if ($file.FullName -match '[\\/]' + [regex]::Escape($MarkerName) + '[\\/]') { continue }
        $rel = $file.FullName.Substring($SourceChrome.Length).TrimStart('\', '/')
        [pscustomobject]@{
            Source = $file.FullName
            Rel    = ($rel -replace '\\', '/')
            Hash   = (Get-FileHashString $file.FullName)
        }
    }
}

function Get-ManifestPath {
    param([string]$ProfileDir)
    return (Join-Path (Join-Path $ProfileDir 'chrome') (Join-Path $MarkerName 'manifest.tsv'))
}

function Read-Manifest {
    param([string]$ProfileDir)
    $path = Get-ManifestPath $ProfileDir
    $result = [pscustomobject]@{ Backup = $null; Files = @() }
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { return $result }
    $files = @()
    foreach ($line in [IO.File]::ReadAllLines($path)) {
        if ($line.StartsWith('#') -or [string]::IsNullOrWhiteSpace($line)) {
            if ($line -match '^#\s*backup\t(.+)$') { $result.Backup = $Matches[1] }
            continue
        }
        $parts = $line.Split("`t")
        if ($parts.Count -ge 3) {
            $files += [pscustomobject]@{ Action = $parts[0]; Hash = $parts[1]; Rel = $parts[2] }
        }
    }
    $result.Files = $files
    return $result
}

function Remove-EmptyDirs {
    param([string]$ProfileDir)
    $chromeDir = Join-Path $ProfileDir 'chrome'
    foreach ($sub in @('themes', 'icons', $MarkerName)) {
        $dir = Join-Path $chromeDir $sub
        if ((Test-Path -LiteralPath $dir -PathType Container) -and
            -not (Get-ChildItem -LiteralPath $dir -Force | Select-Object -First 1)) {
            Remove-Item -LiteralPath $dir -Force
        }
    }
    if ((Test-Path -LiteralPath $chromeDir -PathType Container) -and
        -not (Get-ChildItem -LiteralPath $chromeDir -Force | Select-Object -First 1)) {
        Remove-Item -LiteralPath $chromeDir -Force
    }
}

# ------------------------------------------------------------------- installing

function Install-ToProfile {
    param([pscustomobject]$Profile)

    $profileDir = $Profile.Path
    $chromeDir  = Join-Path $profileDir 'chrome'
    $markerDir  = Join-Path $chromeDir $MarkerName

    Write-Host "`nProfile: $($Profile.Name)" -ForegroundColor Cyan
    Write-Step $profileDir

    $sourceFiles = @(Get-SourceFiles)
    if ($sourceFiles.Count -eq 0) { throw "The payload folder is missing or empty: $SourceChrome" }

    # Reinstalling must not replace the original backup with a copy of our own files.
    $previous = $null
    $previousActions = @{}
    if (Test-Path -LiteralPath $markerDir -PathType Container) {
        $previous = Read-Manifest $profileDir
        foreach ($f in $previous.Files) { $previousActions[$f.Rel] = $f.Action }
    }

    $backupDir = $null
    if ($previous -and $previous.Backup) {
        $backupDir = $previous.Backup
        Write-Step "reusing the backup from the previous install: $backupDir"
    } elseif (Test-Path -LiteralPath $chromeDir -PathType Container) {
        $stamp     = Get-Date -Format 'yyyyMMdd-HHmmss'
        $backupDir = "$chromeDir.backup.$stamp"
        if ($DryRun) {
            Write-Step "would back up the existing chrome folder to $backupDir"
        } else {
            Copy-Item -LiteralPath $chromeDir -Destination $backupDir -Recurse -Force
            Write-Ok "backed up the existing chrome folder to $(Split-Path -Leaf $backupDir)"
        }
    }

    $records = @()
    $created = 0; $overwrote = 0; $unchanged = 0
    foreach ($file in $sourceFiles) {
        $dest = Join-Path $chromeDir $file.Rel
        $destExists = Test-Path -LiteralPath $dest -PathType Leaf
        $destHash = if ($destExists) { Get-FileHashString $dest } else { $null }
        $needsCopy = (-not $destExists) -or ($destHash -ne $file.Hash)

        if ($previousActions.ContainsKey($file.Rel)) {
            # Keep the ownership recorded by the previous install so uninstall still works.
            $action = $previousActions[$file.Rel]
        } elseif (-not $destExists) {
            $action = 'create'
        } elseif ($destHash -eq $file.Hash) {
            $action = 'same'
        } else {
            $action = 'overwrite'
        }

        if ($needsCopy) {
            if ($destExists) { $overwrote++ } else { $created++ }
        } else {
            $unchanged++
        }
        $records += [pscustomobject]@{ Action = $action; Hash = $file.Hash; Rel = $file.Rel }

        if ($DryRun -or -not $needsCopy) { continue }
        $destDir = Split-Path -Parent $dest
        if (-not (Test-Path -LiteralPath $destDir -PathType Container)) {
            New-Item -ItemType Directory -Path $destDir -Force | Out-Null
        }
        Copy-Item -LiteralPath $file.Source -Destination $dest -Force
    }

    Write-Step "files: $created new, $overwrote replaced, $unchanged unchanged"

    if ($DryRun) {
        if (-not $SkipPref -and -not (Test-PrefEnabled $profileDir)) {
            Add-PrefBlock $profileDir
        }
        return
    }

    New-Item -ItemType Directory -Path $markerDir -Force | Out-Null
    $manifestLines = @("# $ThemeName install manifest v1", "# backup`t$backupDir")
    foreach ($record in $records) {
        $manifestLines += "$($record.Action)`t$($record.Hash)`t$($record.Rel)"
    }
    [IO.File]::WriteAllLines((Join-Path $markerDir 'manifest.tsv'), $manifestLines, [Text.UTF8Encoding]::new($false))

    $prefAdded = $false
    if (-not $SkipPref) {
        if (-not (Test-PrefEnabled $profileDir)) {
            Add-PrefBlock $profileDir
            $prefAdded = $true
        } else {
            Write-Ok 'userChrome stylesheet pref is already enabled'
        }
    } else {
        Write-Warn 'skipped the pref (enable it yourself in about:config)'
    }

    $meta = @{
        theme    = $ThemeName
        version  = $ThemeVersion
        installedAt = (Get-Date).ToString('o')
        backup   = $backupDir
        prefAdded = $prefAdded
    } | ConvertTo-Json
    [IO.File]::WriteAllText((Join-Path $markerDir 'install.json'), $meta, [Text.UTF8Encoding]::new($false))
}

# ------------------------------------------------------------------ uninstalling

function Uninstall-FromProfile {
    param([pscustomobject]$Profile)

    $profileDir = $Profile.Path
    $chromeDir  = Join-Path $profileDir 'chrome'
    $markerDir  = Join-Path $chromeDir $MarkerName

    Write-Host "`nProfile: $($Profile.Name)" -ForegroundColor Cyan
    Write-Step $profileDir

    $manifest = Read-Manifest $profileDir
    if (-not $manifest.Files -or $manifest.Files.Count -eq 0) {
        Write-Warn 'no install manifest found; nothing was removed. Delete chrome\themes and chrome\icons manually if needed.'
        return
    }

    $kept = 0
    foreach ($record in $manifest.Files) {
        $dest = Join-Path $chromeDir $record.Rel
        switch ($record.Action) {
            'create' {
                if (-not (Test-Path -LiteralPath $dest -PathType Leaf)) { continue }
                if ((Get-FileHashString $dest) -eq $record.Hash) {
                    if ($DryRun) { Write-Step "would delete $($record.Rel)" }
                    else { Remove-Item -LiteralPath $dest -Force }
                } else {
                    Write-Warn "kept $($record.Rel) (modified since install)"
                    $kept++
                }
            }
            'overwrite' {
                if (-not $manifest.Backup) { Write-Warn "no backup recorded for $($record.Rel)"; $kept++; continue }
                $original = Join-Path $manifest.Backup $record.Rel
                if (Test-Path -LiteralPath $original -PathType Leaf) {
                    if ($DryRun) { Write-Step "would restore $($record.Rel) from the backup" }
                    else {
                        Copy-Item -LiteralPath $original -Destination $dest -Force
                    }
                } else {
                    Write-Warn "backup copy of $($record.Rel) is missing; left in place"
                    $kept++
                }
            }
        }
    }

    # Remove our managed block even when this install reused an existing pref.
    Remove-PrefBlock $profileDir

    if ($DryRun) {
        Write-Step 'would remove the install marker and empty theme folders'
        return
    }

    Remove-Item -LiteralPath $markerDir -Recurse -Force -ErrorAction SilentlyContinue
    Remove-EmptyDirs $profileDir

    if ($kept -gt 0) {
        Write-Warn "$kept file(s) differ from what was installed and were kept."
    }
    Write-Ok 'theme removed'
    if ($manifest.Backup) {
        Write-Step "Your original chrome folder is still at: $($manifest.Backup)"
    }
}

# ------------------------------------------------------------------------ main

try {
    $running = @()
    try { $running = @(Get-Process -Name firefox, firefox-esr -ErrorAction SilentlyContinue) } catch { }
    if ($running.Count -gt 0 -and -not $Force) {
        throw "Firefox is running. Fully quit Firefox (including background windows), then run this again. Use -Force to override."
    }

    if (-not (Test-Path -LiteralPath $SourceChrome -PathType Container)) {
        throw "Cannot find the payload folder: $SourceChrome"
    }

    $targets = @()
    if ($ProfilePath) {
        foreach ($p in $ProfilePath) {
            $full = [IO.Path]::GetFullPath($p).TrimEnd('\', '/')
            if (-not (Test-ProfileDir $full)) { throw "Not a Firefox profile (no prefs.js): $full" }
            $targets += [pscustomobject]@{ Name = (Split-Path -Leaf $full); Path = $full; IsDefault = $true }
        }
    } else {
        if (-not $ProfilesIni) { $ProfilesIni = Get-DefaultProfilesIni }
        if (-not (Test-Path -LiteralPath $ProfilesIni -PathType Leaf)) {
            throw "Cannot find profiles.ini at $ProfilesIni. Pass -ProfilePath <profile folder> instead."
        }
        $all = @(Read-Profiles $ProfilesIni)
        $all = @($all | Where-Object { Test-ProfileDir $_.Path })
        if ($all.Count -eq 0) { throw "No usable Firefox profiles found in $ProfilesIni" }
        if ($AllProfiles) {
            $targets = $all
        } elseif ($all.Count -eq 1) {
            $targets = $all
        } else {
            # Never guess when several profiles exist: make the user choose.
            # Suggest the profile Firefox most recently used.
            $suggested = 0
            $newest = [datetime]::MinValue
            for ($i = 0; $i -lt $all.Count; $i++) {
                if ($all[$i].IsDefault -and $newest -eq [datetime]::MinValue) { $suggested = $i }
                foreach ($stamp in @('prefs.js', 'times.json')) {
                    $stampPath = Join-Path $all[$i].Path $stamp
                    if (Test-Path -LiteralPath $stampPath -PathType Leaf) {
                        $when = (Get-Item -LiteralPath $stampPath).LastWriteTimeUtc
                        if ($when -gt $newest) { $newest = $when; $suggested = $i }
                    }
                }
            }
            Write-Host "`nMultiple Firefox profiles found:" -ForegroundColor White
            for ($i = 0; $i -lt $all.Count; $i++) {
                $hint = if ($i -eq $suggested) { '  (suggested)' } else { '' }
                Write-Host ("  [{0}] {1}{2}" -f ($i + 1), $all[$i].Name, $hint)
                Write-Host ("      {0}" -f $all[$i].Path) -ForegroundColor DarkGray
            }
            Write-Host "  [a] all of them"

            $interactive = $true
            try { $interactive = -not [Console]::IsInputRedirected } catch { }
            if (-not $interactive) {
                throw "Multiple Firefox profiles found. Re-run with -ProfilePath <folder> or -AllProfiles."
            }
            $answer = (Read-Host ("Choose a profile [1-{0}, default {1}, or a]" -f $all.Count, ($suggested + 1))).Trim().ToLower()
            if ($answer -eq 'a' -or $answer -eq 'all') {
                $targets = $all
            } elseif ($answer -eq '') {
                $targets = @($all[$suggested])
            } else {
                $index = 0
                if (-not [int]::TryParse($answer, [ref]$index) -or $index -lt 1 -or $index -gt $all.Count) {
                    throw "Not a valid choice: $answer"
                }
                $targets = @($all[$index - 1])
            }
        }
    }

    $verb = if ($Uninstall) { 'Uninstalling' } else { 'Installing' }
    $suffix = if ($DryRun) { ' (dry run)' } else { '' }
    Write-Host "`n$verb $ThemeName $ThemeVersion$suffix" -ForegroundColor White
    Write-Step "source: $SourceChrome"

    foreach ($target in $targets) {
        if ($Uninstall) { Uninstall-FromProfile $target } else { Install-ToProfile $target }
    }

    if ($Uninstall) {
        Write-Host "`nDone. Restart Firefox to return to its default appearance.`n" -ForegroundColor White
    } else {
        Write-Host "`nDone. Fully quit Firefox and open it again to load the theme.`n" -ForegroundColor White
    }
} catch {
    Write-Host "`nError: $($_.Exception.Message)`n" -ForegroundColor Red
    exit 1
}
