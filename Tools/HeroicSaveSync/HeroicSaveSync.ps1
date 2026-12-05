#requires -Version 5.1
<#
  Heroic Save Sync
  ----------------
  Called from Heroic Games Launcher's "before launch" / "after exit" script hooks.
  Syncs saves of games without store cloud saves (all Amazon games, Epic/GOG games without
  cloud support) with <cloud folder>\GameSaves\Heroic\<game title>\ (paths are relative to this script).

  A sync window (HeroicSaveSync.UI.ps1) shows progress when a game starts/exits and, when a
  decision is needed, asks with large cards (mouse, touch or gamepad; no keyboard needed).
  Text is Korean or English (HeroicSaveSync.Strings.ps1).

  Safety rules (by file modification time):
   * Before launch: download automatically only when the cloud copy changed on another PC, this PC's
     save is unchanged since the last sync, and the cloud copy isn't older. If the two saves differ
     (both changed / cloud is older) show both times and let the user pick.
     If the cloud client hasn't finished downloading the files yet, wait (start anyway / cancel possible).
   * After exit: upload only if the local save is newer than the cloud copy (unless the user picked
     "this PC's save" at launch). If the cloud copy is newer, never overwrite it; keep the local copy
     in _history and tell the user.
   * Before any overwrite the previous copy is kept in _history (10 per game by default).
   * Original modification times are preserved when uploading/restoring.

  Manual run:  powershell -ExecutionPolicy Bypass -File HeroicSaveSync.ps1 -Init
#>
[CmdletBinding()]
param(
    [ValidateSet('before', 'after', 'init', '')]
    [string]$Stage = $env:HEROIC_GAME_SCRIPT_STAGE,
    [switch]$Init,
    [string]$SavesRoot,
    [string]$LudusaviExe,
    [string]$SettingsFile,
    [switch]$NoDialog
)

$ErrorActionPreference = 'Stop'
try { [Console]::OutputEncoding = [Text.Encoding]::UTF8 } catch {}

$ToolDir       = $PSScriptRoot
$GameSavesRoot = Split-Path (Split-Path $ToolDir -Parent) -Parent
if (-not $SavesRoot)   { $SavesRoot   = Join-Path $GameSavesRoot 'Heroic' }
if (-not $LudusaviExe) { $LudusaviExe = Join-Path $GameSavesRoot 'Tools\ludusavi\ludusavi.exe' }
$PC          = $env:COMPUTERNAME
$LogDir      = Join-Path $ToolDir 'logs'
$CacheDir    = Join-Path $ToolDir 'cache'
if (-not $SettingsFile) { $SettingsFile = Join-Path $ToolDir 'settings.json' }
$LudCfgDir   = Join-Path $GameSavesRoot "Tools\ludusavi\config-$PC"
$TolTicks    = [long](2 * 10000000)   # 2 s tolerance (cloud / file system rounding)
$Utf8NoBom   = New-Object Text.UTF8Encoding $false

foreach ($d in @($LogDir, $CacheDir)) { if (-not (Test-Path $d)) { New-Item -ItemType Directory -Force $d | Out-Null } }

. (Join-Path $ToolDir 'HeroicSaveSync.Strings.ps1')

# ------------------------------------------------------------------ utils
function Write-Log([string]$msg, [string]$level = 'INFO') {
    $line = '{0} [{1}] [{2}] {3}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $PC, $level, $msg
    try { [Console]::Out.WriteLine("[HeroicSaveSync] $msg") } catch {}
    try { [IO.File]::AppendAllText((Join-Path $LogDir "$PC.log"), $line + "`r`n", $Utf8NoBom) } catch {}
}

function Format-Ticks([long]$t) {
    if ($t -le 0) { return (L 'none') }
    return ([DateTime]::new($t, [DateTimeKind]::Utc)).ToLocalTime().ToString('yyyy-MM-dd HH:mm')
}

function Read-Json([string]$path) {
    if (-not (Test-Path -LiteralPath $path)) { return $null }
    $txt = [IO.File]::ReadAllText($path, [Text.Encoding]::UTF8)
    if (-not $txt.Trim()) { return $null }
    return $txt | ConvertFrom-Json
}

function Write-JsonAtomic([string]$path, $obj) {
    $dir = Split-Path $path -Parent
    if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Force $dir | Out-Null }
    $tmp = "$path.tmp-$PC"
    [IO.File]::WriteAllText($tmp, ($obj | ConvertTo-Json -Depth 10), $Utf8NoBom)
    Move-Item -LiteralPath $tmp -Destination $path -Force
}

. (Join-Path $ToolDir 'HeroicSaveSync.UI.ps1')

# ------------------------------------------------------------------ notices
# Warnings are queued in notices\<PC>.json and shown in the sync window the next time any game starts.
#  With a key, the same problem is reported once (not again after it's acknowledged); without a key, every time.
$NoticeFile = Join-Path $ToolDir "notices\$PC.json"
$script:CurTitle = ''

function Read-Notices {
    $n = Read-Json $NoticeFile
    if (-not $n) { $n = [pscustomobject]@{ pending = @(); acknowledged = @() } }
    return [pscustomobject]@{ pending = @($n.pending | Where-Object { $_ }); acknowledged = @($n.acknowledged | Where-Object { $_ }) }
}

function Add-Notice([string]$msg, [string]$key = '', [string]$level = 'WARN') {
    Write-Log $msg $level
    try {
        $n = Read-Notices
        if ($key -and (($n.acknowledged -contains $key) -or @($n.pending | Where-Object { $_.key -eq $key }).Count)) { return }
        $item = [pscustomobject]@{ time = (Get-Date).ToString('yyyy-MM-dd HH:mm'); game = $script:CurTitle; level = $level; msg = $msg; key = $key }
        $n.pending = @(@($n.pending) + $item | Select-Object -Last 50)
        Write-JsonAtomic $NoticeFile $n
    } catch { Write-Log (L 'notice.saveFail' $_) 'ERROR' }
}

function Get-PendingNoticeText {
    $n = Read-Notices
    if (@($n.pending).Count -eq 0) { return '' }
    $lines = @($n.pending | Select-Object -Last 6 | ForEach-Object {
        $g = if ($_.game) { "[$($_.game)] " } else { '' }
        "• $($_.time)  $g$($_.msg)"
    })
    $more = @($n.pending).Count - $lines.Count
    return (L 'notice.header') + "`n" + ($lines -join "`n") + $(if ($more -gt 0) { "`n" + (L 'notice.more' $more) } else { '' })
}

function Confirm-Notices {
    $n = Read-Notices
    if (@($n.pending).Count -eq 0) { return }
    $n.acknowledged = @(@($n.acknowledged) + @($n.pending | Where-Object { $_.key } | ForEach-Object { $_.key }) | Select-Object -Unique -Last 500)
    $n.pending = @()
    Write-JsonAtomic $NoticeFile $n
}

# Last step of the window. Before launch, queued notices are shown too and must be acknowledged.
#  With -NeedOk or pending notices the user clicks OK; otherwise the window closes by itself.
function Complete-Window([string]$status, [string]$detail = '', [string]$kind = 'ok', [int]$autoCloseMs = 1200, [switch]$NeedOk, [string]$OpenDir = '') {
    $noticeText = if ($Stage -eq 'before') { Get-PendingNoticeText } else { '' }
    if ($noticeText) { $detail = (($detail, $noticeText) | Where-Object { $_ }) -join "`n`n"; $NeedOk = $true }
    Set-SyncStatus $status $detail $kind
    if ($NeedOk) {
        $okText = if ($Stage -eq 'before') { L 'ok.start' } else { L 'ok' }
        $opts = @(@{ id = 'ok'; text = $okText; primary = $true })
        if ($OpenDir) { $opts += @{ id = 'open'; text = (L 'open.backup'); sub = (L 'open.backup.sub') } }
        elseif ($noticeText) { $opts += @{ id = 'log'; text = (L 'open.log'); sub = (L 'open.log.sub') } }
        $c = Wait-SyncChoice $opts 'ok'
        if ($noticeText) { Confirm-Notices }
        if ($c -eq 'log' -and -not $NoDialog) { Start-Process explorer.exe $LogDir }
        if ($c -eq 'open' -and -not $NoDialog) { Start-Process explorer.exe $OpenDir }
        Close-SyncWindow 0
    } else {
        Close-SyncWindow $autoCloseMs
    }
}

# Before launch, show queued notices even for games that aren't synced.
function Show-NoticesIfAny {
    if ($Stage -ne 'before') { return }
    if (Get-PendingNoticeText) { Complete-Window (L 'notice.title') '' 'warn' }
}

function Invoke-Native([string]$exe, [string[]]$argList, [int]$timeoutSec = 120) {
    $psi = New-Object Diagnostics.ProcessStartInfo
    $psi.FileName = $exe
    $psi.Arguments = ($argList | ForEach-Object {
        if ($_ -match '[\s"]') { '"' + ($_ -replace '(\\*)"', '$1$1\"' -replace '(\\+)$', '$1$1') + '"' } else { $_ }
    }) -join ' '
    $psi.UseShellExecute = $false
    $psi.CreateNoWindow = $true
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.StandardOutputEncoding = [Text.Encoding]::UTF8
    $psi.StandardErrorEncoding = [Text.Encoding]::UTF8
    $p = [Diagnostics.Process]::Start($psi)
    $errTask = $p.StandardError.ReadToEndAsync()
    $out = $p.StandardOutput.ReadToEnd()
    if (-not $p.WaitForExit($timeoutSec * 1000)) { try { $p.Kill() } catch {}; throw (L 'err.timeout' $exe) }
    return [pscustomobject]@{ Code = $p.ExitCode; Out = $out; Err = $errTask.Result }
}

function Get-SafeName([string]$name) {
    $n = ($name -replace '[\\/:*?"<>|\x00-\x1f]', '_').Trim().TrimEnd('.')
    if (-not $n) { $n = 'Unknown' }
    return $n
}

# Which cloud the saves folder lives in (name shown in the window, and the client process to check)
function Get-CloudInfo {
    $cands = @()
    foreach ($r in @($env:OneDriveConsumer, $env:OneDriveCommercial, $env:OneDrive)) { if ($r) { $cands += , @($r, 'OneDrive', 'OneDrive') } }
    foreach ($f in @("$env:APPDATA\Dropbox\info.json", "$env:LOCALAPPDATA\Dropbox\info.json")) {
        $j = $null; try { $j = Read-Json $f } catch {}
        foreach ($a in 'personal', 'business') { if ($j -and $j.$a -and $j.$a.path) { $cands += , @($j.$a.path, 'Dropbox', 'Dropbox') } }
    }
    foreach ($c in $cands) {
        if ($SavesRoot.StartsWith(([string]$c[0]).TrimEnd('\') + '\', [StringComparison]::OrdinalIgnoreCase)) { return @{ Name = $c[1]; Process = $c[2] } }
    }
    if ($SavesRoot -match '[\\/](내 드라이브|My Drive)([\\/]|$)') { return @{ Name = 'Google Drive'; Process = 'GoogleDriveFS' } }
    if ($SavesRoot -match '[\\/]iCloudDrive([\\/]|$)') { return @{ Name = 'iCloud Drive'; Process = $null } }
    $lc = Read-Json (Join-Path $env:APPDATA 'HeroicSaveSync\config.json')
    $n = if ($lc -and $lc.serviceName -and $lc.service -ne 'Custom') { [string]$lc.serviceName } else { L 'cloud.generic' }
    return @{ Name = $n; Process = $null }
}
$Cloud = Get-CloudInfo
$CloudName = $Cloud.Name

# Is the cloud client (OneDrive / Dropbox / Google Drive) running? Unknown clients pass.
function Test-CloudClientOk {
    if (-not $Cloud.Process) { return $true }
    return [bool](Get-Process -Name $Cloud.Process -ErrorAction SilentlyContinue)
}

# ------------------------------------------------------------------ settings
function Get-Settings {
    $s = Read-Json $SettingsFile
    if (-not $s) {
        $s = [pscustomobject]@{
            historyKeep  = 10
            exclude      = @()
            forceInclude = @()
            overrides    = [pscustomobject]@{}
            _help        = @(
                'exclude / forceInclude: list of game titles or Heroic app names',
                'overrides: { "Game title": { "ludusaviName": "Ludusavi title", "paths": ["%USERPROFILE%\\AppData\\LocalLow\\Dev\\Game"], "exclude": ["*.log"] } }',
                'paths: use these folders/files instead of looking the game up in Ludusavi'
            )
        }
        Write-JsonAtomic $SettingsFile $s
    }
    return $s
}

function Get-Override($settings, [string]$title, [string]$appName) {
    if (-not $settings.overrides) { return $null }
    foreach ($k in @($title, $appName)) {
        if ($k -and ($settings.overrides.PSObject.Properties.Name -contains $k)) { return $settings.overrides.$k }
    }
    return $null
}

# ------------------------------------------------------------------ ludusavi
function Initialize-LudusaviConfig {
    if (-not (Test-Path $LudCfgDir)) { New-Item -ItemType Directory -Force $LudCfgDir | Out-Null }
    $cfg = Join-Path $LudCfgDir 'config.yaml'
    if (Test-Path $cfg) { return }
    $heroic = Join-Path $env:APPDATA 'heroic'
    $install = Join-Path $env:USERPROFILE 'Games\Heroic'
    try {
        $hc = Read-Json (Join-Path $heroic 'config.json')
        if ($hc.defaultSettings.defaultInstallPath) { $install = $hc.defaultSettings.defaultInstallPath }
    } catch {}
    $dummy = Join-Path $LudCfgDir 'scan-only-backup'
    $q = { param($p) "'" + ($p -replace "'", "''") + "'" }
    $yaml = @"
manifest:
  enable: true
roots:
  - store: heroic
    path: $(& $q $heroic)
  - store: otherWindows
    path: $(& $q $install)
backup:
  path: $(& $q $dummy)
restore:
  path: $(& $q $dummy)
"@
    [IO.File]::WriteAllText($cfg, $yaml, $Utf8NoBom)
    Write-Log (L 'log.ludusaviCfg' $cfg)
}

function Invoke-Ludusavi([string[]]$a, [int]$timeoutSec = 120) {
    if (-not (Test-Path -LiteralPath $LudusaviExe)) { throw (L 'err.noLudusaviExe' $LudusaviExe) }
    return Invoke-Native $LudusaviExe (@('--config', $LudCfgDir, '--try-manifest-update') + $a) $timeoutSec
}

function Find-LudusaviName([string]$title, [string]$appName, [string]$runner) {
    if (-not (Test-Path -LiteralPath $LudusaviExe)) {
        Add-Notice (L 'notice.noLudusavi') 'noludusavi'
        return $null
    }
    $cacheFile = Join-Path $CacheDir 'ludusavi_names.json'
    $cache = Read-Json $cacheFile
    if (-not $cache) { $cache = [pscustomobject]@{} }
    if ($cache.PSObject.Properties.Name -contains $appName -and $cache.$appName) { return $cache.$appName }

    $attempts = @()
    if ($runner -eq 'gog' -and $appName -match '^\d+$') { $attempts += , @('find', '--api', '--gog-id', $appName) }
    $attempts += , @('find', '--api', $title)
    $attempts += , @('find', '--api', '--normalized', $title)
    foreach ($a in $attempts) {
        $r = Invoke-Ludusavi $a
        if (-not $r.Out.Trim()) { continue }
        try { $j = $r.Out | ConvertFrom-Json } catch { continue }
        $names = @($j.games.PSObject.Properties.Name)
        if ($names.Count -eq 1) {
            $cache | Add-Member -NotePropertyName $appName -NotePropertyValue $names[0] -Force
            Write-JsonAtomic $cacheFile $cache
            return $names[0]
        } elseif ($names.Count -gt 1) {
            Add-Notice (L 'notice.multi' ($names -join ', ')) "multi:$appName"
            return $null
        }
    }
    return $null
}

# Unity games: <install>\*_Data\app.info (company / product) -> %USERPROFILE%\AppData\LocalLow\<company>\<product>
function Find-UnitySaveDir([string]$installPath) {
    if (-not $installPath -or -not (Test-Path -LiteralPath $installPath)) { return $null }
    foreach ($info in @(Get-ChildItem -LiteralPath $installPath -Directory -Filter '*_Data' -ErrorAction SilentlyContinue |
                        ForEach-Object { Join-Path $_.FullName 'app.info' } | Where-Object { Test-Path -LiteralPath $_ })) {
        $lines = @([IO.File]::ReadAllLines($info, [Text.Encoding]::UTF8) | Where-Object { $_.Trim() })
        if ($lines.Count -ge 2) {
            return Join-Path $env:USERPROFILE ("AppData\LocalLow\{0}\{1}" -f $lines[0].Trim(), $lines[1].Trim())
        }
    }
    return $null
}

# ------------------------------------------------------------------ path tokens
function ConvertTo-Rel([string]$abs, [string]$installPath) {
    $abs = [IO.Path]::GetFullPath($abs)
    if ($installPath) {
        $ip = ([IO.Path]::GetFullPath($installPath)).TrimEnd('\') + '\'
        if ($abs.StartsWith($ip, [StringComparison]::OrdinalIgnoreCase)) { return 'GAMEDIR\' + $abs.Substring($ip.Length) }
    }
    $up = $env:USERPROFILE.TrimEnd('\') + '\'
    if ($abs.StartsWith($up, [StringComparison]::OrdinalIgnoreCase)) { return 'USERPROFILE\' + $abs.Substring($up.Length) }
    if ($abs -match '^([A-Za-z]):\\(.+)$') { return 'DRIVE_' + $Matches[1].ToUpper() + '\' + $Matches[2] }
    return $null
}

function ConvertFrom-Rel([string]$rel, [string]$installPath) {
    $i = $rel.IndexOf('\')
    $head = $rel.Substring(0, $i); $rest = $rel.Substring($i + 1)
    if ($head -eq 'GAMEDIR')     { return Join-Path $installPath $rest }
    if ($head -eq 'USERPROFILE') { return Join-Path $env:USERPROFILE $rest }
    if ($head -match '^DRIVE_([A-Z])$') { return "$($Matches[1]):\$rest" }
    throw (L 'err.badToken' $rel)
}

# ------------------------------------------------------------------ save sets
# Returns @{ rel = @{ abs; ticks; size } }
function Get-LocalSet($ctx) {
    $set = @{}
    $absList = New-Object Collections.Generic.List[string]
    if ($null -ne $ctx.Paths) {
        foreach ($p in $ctx.Paths) {
            $e = [Environment]::ExpandEnvironmentVariables($p)
            if (-not [IO.Path]::IsPathRooted($e)) { $e = Join-Path $ctx.InstallPath $e }
            if (Test-Path -LiteralPath $e -PathType Container) {
                Get-ChildItem -LiteralPath $e -Recurse -File -Force | ForEach-Object { $absList.Add($_.FullName) }
            } elseif (Test-Path -LiteralPath $e -PathType Leaf) { $absList.Add($e) }
        }
    } elseif ($ctx.LudusaviName) {
        $r = Invoke-Ludusavi @('backup', '--preview', '--api', $ctx.LudusaviName)
        try { $j = $r.Out | ConvertFrom-Json } catch { throw (L 'err.ludusaviParse' $r.Err) }
        $g = $j.games.($ctx.LudusaviName)
        if ($g) {
            foreach ($prop in $g.files.PSObject.Properties) {
                $v = $prop.Value
                if ($v.failed -or $v.ignored) { continue }
                $absList.Add(($prop.Name -replace '/', '\'))
            }
            if ($g.registry -and @($g.registry.PSObject.Properties).Count -gt 0) {
                Add-Notice (L 'notice.registry') "registry:$($ctx.AppName)"
            }
        }
    }
    foreach ($abs in $absList) {
        if (-not (Test-Path -LiteralPath $abs -PathType Leaf)) { continue }
        $leaf = Split-Path $abs -Leaf
        if (@($ctx.Exclude | Where-Object { $leaf -like $_ }).Count) { continue }
        $rel = ConvertTo-Rel $abs $ctx.InstallPath
        if (-not $rel) { continue }
        $fi = Get-Item -LiteralPath $abs -Force
        $set[$rel] = @{ abs = $fi.FullName; ticks = $fi.LastWriteTimeUtc.Ticks; size = $fi.Length }
    }
    return $set
}

function Get-Newest($set) {
    $n = [long]0
    foreach ($v in $set.Values) { if ([long]$v.ticks -gt $n) { $n = [long]$v.ticks } }
    return $n
}

function ConvertTo-FileTable($set) {
    $o = [ordered]@{}
    foreach ($k in ($set.Keys | Sort-Object)) { $o[$k] = [ordered]@{ ticks = [long]$set[$k].ticks; size = [long]$set[$k].size; time = (Format-Ticks $set[$k].ticks) } }
    return $o
}

function ConvertFrom-FileTable($obj) {
    $h = @{}
    if ($obj) { foreach ($p in $obj.PSObject.Properties) { $h[$p.Name] = @{ ticks = [long]$p.Value.ticks; size = [long]$p.Value.size } } }
    return $h
}

# Has the local save changed since the last sync (state.files)?
function Test-Changed($now, $before) {
    if ($now.Count -ne $before.Count) { return $true }
    foreach ($k in $now.Keys) {
        if (-not $before.ContainsKey($k)) { return $true }
        if ([long]$now[$k].size -ne [long]$before[$k].size) { return $true }
        if ([Math]::Abs([long]$now[$k].ticks - [long]$before[$k].ticks) -gt $TolTicks) { return $true }
    }
    return $false
}

# ------------------------------------------------------------------ history
function Get-SrcMap($set, [string]$baseDir) {
    $m = @{}
    foreach ($k in $set.Keys) { $m[$k] = if ($baseDir) { Join-Path $baseDir $k } else { $set[$k].abs } }
    return $m
}

# $relToSrc: @{ rel = source path }
function Save-History($ctx, [string]$reason, [hashtable]$relToSrc) {
    if (-not $relToSrc -or $relToSrc.Count -eq 0) { return $null }
    $stamp = (Get-Date -Format 'yyyyMMdd-HHmmss') + "_${PC}_$reason"
    $dst = Join-Path $ctx.GameDir "_history\$stamp"
    foreach ($rel in $relToSrc.Keys) {
        $src = $relToSrc[$rel]
        if (-not (Test-Path -LiteralPath $src -PathType Leaf)) { continue }
        $t = Join-Path $dst $rel
        New-Item -ItemType Directory -Force (Split-Path $t -Parent) | Out-Null
        Copy-Item -LiteralPath $src -Destination $t -Force
        (Get-Item -LiteralPath $t -Force).LastWriteTimeUtc = (Get-Item -LiteralPath $src -Force).LastWriteTimeUtc
    }
    Write-Log (L 'log.history' $stamp)
    $keep = [int]$ctx.Settings.historyKeep; if ($keep -lt 1) { $keep = 10 }
    $all = @(Get-ChildItem -LiteralPath (Join-Path $ctx.GameDir '_history') -Directory | Sort-Object Name -Descending)
    if ($all.Count -gt $keep) { $all | Select-Object -Skip $keep | ForEach-Object { Remove-Item -LiteralPath $_.FullName -Recurse -Force } }
    return $stamp
}

# ------------------------------------------------------------------ state / meta
function Get-MetaPath($ctx)   { Join-Path $ctx.GameDir '_sync.json' }
function Get-StatePath($ctx)  { Join-Path $ctx.GameDir "_state\$PC.json" }
function Get-CancelPath($ctx) { Join-Path $ctx.GameDir "_state\$PC.cancel" }

function Save-State($ctx, [string]$revision, $set, [string]$keepLocalRevision = '') {
    Write-JsonAtomic (Get-StatePath $ctx) ([ordered]@{
        computer = $PC; cloudRevision = $revision; keepLocalRevision = $keepLocalRevision
        lastSync = (Get-Date).ToString('yyyy-MM-dd HH:mm:ss')
        installPath = $ctx.InstallPath; files = (ConvertTo-FileTable $set)
    })
}

# Remember that the user picked "this PC's save" at launch: upload it after exit even if the cloud copy is newer.
function Save-KeepLocal($ctx, $state, $meta, $local) {
    $files = if ($state) { ConvertFrom-FileTable $state.files } else { $local }
    $rev = if ($state) { [string]$state.cloudRevision } else { '' }
    Save-State $ctx $rev $files ([string]$meta.revision)
    Write-Log (L 'log.keepLocal' $meta.revision)
}

# ------------------------------------------------------------------ cancel launch
# Heroic doesn't stop a launch based on the before-launch script, so cancelling closes the game
# process as soon as it appears. The watcher runs only while the marker (_state\<PC>.cancel) exists
# (max 2 minutes); the after-exit stage removes the marker.
function Invoke-CancelLaunch($ctx) {
    $marker = Get-CancelPath $ctx
    New-Item -ItemType Directory -Force (Split-Path $marker) | Out-Null
    Set-Content -LiteralPath $marker (Get-Date -Format 'o') -Encoding ASCII
    $ip = [string]$ctx.InstallPath
    $safe = $ip -and (Test-Path -LiteralPath $ip -PathType Container) -and $ip.TrimEnd('\').Length -gt 3 -and
            ($ip.TrimEnd('\') -notmatch '^[A-Za-z]:\\(Windows|Program Files|Program Files \(x86\)|Users)$')
    if ($safe -and -not $NoDialog) {
        $ipq = ($ip.TrimEnd('\') + '\') -replace "'", "''"
        $mq = $marker -replace "'", "''"
        $cmd = "`$end=(Get-Date).AddMinutes(2); while(((Get-Date) -lt `$end) -and (Test-Path -LiteralPath '$mq')){ Get-Process | Where-Object { `$_.Path -and `$_.Path.StartsWith('$ipq', [StringComparison]::OrdinalIgnoreCase) } | Stop-Process -Force -ErrorAction SilentlyContinue; Start-Sleep -Milliseconds 250 }"
        $enc = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($cmd))
        Start-Process powershell -WindowStyle Hidden -ArgumentList "-NoProfile -ExecutionPolicy Bypass -EncodedCommand $enc"
    }
    Write-Log (L 'log.cancelLaunch')
    Set-SyncStatus (L 'launch.cancelled') (L 'launch.cancelled.d') 'warn'
    Close-SyncWindow 2500
}

# ------------------------------------------------------------------ before launch
# Has the cloud client finished downloading all cloud save files? If not, wait.
# Returns: ready | local (play now with this PC's save) | cancel
function Wait-CloudFiles($ctx, $meta, $cloud, [long]$localNewest) {
    $total = $cloud.Count
    $countReady = {
        $n = 0
        foreach ($rel in $cloud.Keys) {
            $p = Join-Path $ctx.GameDir $rel
            if ((Test-Path -LiteralPath $p -PathType Leaf) -and (Get-Item -LiteralPath $p -Force).Length -eq [long]$cloud[$rel].size) { $n++ }
        }
        $n
    }
    $have = & $countReady
    if ($have -eq $total) { return 'ready' }
    Write-Log (L 'log.waitFiles' $have $total)
    $opts = @(
        @{ id = 'local';  text = (L 'pull.noWait'); sub = (L 'pull.noWait.sub' (Format-Ticks $localNewest) $CloudName) },
        @{ id = 'cancel'; text = (L 'cancel'); sub = (L 'cancel.sub') })
    Set-SyncStatus (L 'pull.downloading' $CloudName $have $total) (L 'pull.downloading.d' $meta.updatedBy $meta.updatedAt) 'busy'
    $c = Wait-SyncChoice $opts 'local' 300 {
        $h = & $countReady
        if ($h -eq $total) { return 'ready' }
        if ($script:Ui) { $script:Ui.Status.Text = (L 'pull.downloading' $CloudName $h $total) }
    }
    if ($c -eq 'timeout') {
        Set-SyncStatus (L 'pull.timeout' $CloudName) (L 'pull.timeout.d' $CloudName) 'warn'
        $c = Wait-SyncChoice $opts 'local'
    }
    if ($c -eq 'cancel') { Invoke-CancelLaunch $ctx }
    return $c
}

function Invoke-Pull($ctx) {
    $cm = Get-CancelPath $ctx; if (Test-Path -LiteralPath $cm) { Remove-Item -LiteralPath $cm -Force }
    Set-SyncStatus (L 'pull.checking') '' 'busy'
    $meta  = Read-Json (Get-MetaPath $ctx)
    $state = Read-Json (Get-StatePath $ctx)
    $local = Get-LocalSet $ctx
    $localNewest = Get-Newest $local
    Write-Log (L 'log.localSet' $local.Count (Format-Ticks $localNewest))

    if (-not (Test-CloudClientOk)) {
        Write-Log (L 'log.clientDown' $CloudName) 'WARN'
        Set-SyncStatus (L 'pull.clientDown' $CloudName) (L 'pull.clientDown.d' $CloudName) 'warn'
        $c = Wait-SyncChoice @(
                @{ id = 'start';  text = (L 'pull.playLocal'); sub = (L 'pull.localSave' (Format-Ticks $localNewest)) },
                @{ id = 'cancel'; text = (L 'cancel'); sub = (L 'pull.startClient' $CloudName) }) 'start' 0 { if (Test-CloudClientOk) { 'ready' } }
        if ($c -eq 'cancel') { Invoke-CancelLaunch $ctx; return }
        if ($c -eq 'start') { Write-Log (L 'log.startNoClient') 'WARN'; Complete-Window (L 'pull.startedLocal') (L 'pull.notChecked' $CloudName) 'warn' 1800; return }
        Set-SyncStatus (L 'pull.checking') (L 'pull.waitClient' $CloudName) 'busy'
        $w = [Diagnostics.Stopwatch]::StartNew(); while ($w.ElapsedMilliseconds -lt 8000) { Update-SyncUI; Start-Sleep -Milliseconds 100 }
        $meta = Read-Json (Get-MetaPath $ctx)
    }

    if (-not $meta) {
        Write-Log (L 'log.noCloud')
        Complete-Window (L 'pull.noCloud' $CloudName) (L 'pull.noCloud.d' $CloudName) 'ok' 1800
        return
    }
    $cloud = ConvertFrom-FileTable $meta.files
    $cloudNewest = [long]$meta.newestTicks
    $cloudChanged = (-not $state) -or ($state.cloudRevision -ne $meta.revision)
    $localChanged = if ($state) { Test-Changed $local (ConvertFrom-FileTable $state.files) } else { $local.Count -gt 0 }
    $keepLocal = $state -and $state.keepLocalRevision -and ($state.keepLocalRevision -eq $meta.revision)
    Write-Log (L 'log.cloudCopy' $meta.updatedBy $meta.updatedAt (Format-Ticks $cloudNewest) $cloudChanged $localChanged)

    if (-not $cloudChanged -or $keepLocal) {
        $d = L 'pull.localSave' (Format-Ticks $localNewest)
        if ($keepLocal) { $d += "`n" + (L 'pull.keptLocal' $CloudName) }
        Complete-Window (L 'pull.upToDate') $d 'ok' 1200
        return
    }

    $ready = Wait-CloudFiles $ctx $meta $cloud $localNewest
    if ($ready -eq 'cancel') { return }
    if ($ready -eq 'local') {
        Write-Log (L 'log.startedEarly') 'WARN'
        Complete-Window (L 'pull.startedLocal') (L 'pull.notDownloaded' $CloudName) 'warn' 1800
        return
    }

    if (-not $localChanged -and ($local.Count -eq 0 -or $cloudNewest + $TolTicks -ge $localNewest)) {
        Set-SyncStatus (L 'pull.getting' $meta.updatedBy) (L 'pull.savedAt' (Format-Ticks $cloudNewest)) 'busy'
        if (Invoke-Restore $ctx $meta $cloud $local) {
            Complete-Window (L 'pull.got' $meta.updatedBy) (L 'pull.got.d' (Format-Ticks $cloudNewest)) 'ok' 2000
        }
        return
    }

    # The two saves differ -> let the user pick
    $newer = if ($cloudNewest -gt $localNewest + $TolTicks) { 'cloud' } elseif ($localNewest -gt $cloudNewest + $TolTicks) { 'local' } else { 'same' }
    $why = if ($localChanged) { L 'pull.why.both' } else { L 'pull.why.older' $CloudName }
    Set-SyncStatus (L 'pull.choose') ($why + "`n" + (L 'pull.keepNote')) 'ask'
    $c = Wait-SyncChoice @(
        @{ id = 'cloud';  text = (L 'pull.useCloud' $CloudName) + $(if ($newer -eq 'cloud') { L 'pull.newer' }); sub = (L 'pull.savedOn' $meta.updatedBy (Format-Ticks $cloudNewest)); primary = ($newer -ne 'local') },
        @{ id = 'local';  text = (L 'pull.useLocal') + $(if ($newer -eq 'local') { L 'pull.newer' }); sub = "$PC  ·  $(Format-Ticks $localNewest)" + $(if ($local.Count -eq 0) { L 'pull.noSave' }); primary = ($newer -eq 'local') },
        @{ id = 'cancel'; text = (L 'cancel'); sub = (L 'cancel.sub') }) 'local'
    Write-Log (L 'log.pick' $c (Format-Ticks $cloudNewest) (Format-Ticks $localNewest))
    switch ($c) {
        'cloud' {
            Set-SyncStatus (L 'pull.gettingCloud' $CloudName) '' 'busy'
            if (Invoke-Restore $ctx $meta $cloud $local) {
                Complete-Window (L 'pull.startedCloud' $CloudName) (L 'pull.startedCloud.d' $meta.updatedBy (Format-Ticks $cloudNewest)) 'ok' 1800
            }
        }
        'cancel' { Invoke-CancelLaunch $ctx }
        default {
            Save-KeepLocal $ctx $state $meta $local
            Complete-Window (L 'pull.startedLocal') (L 'pull.startedLocal.d' $CloudName) 'ok' 2200
        }
    }
}

# Returns success. On failure the window lets the user play with this PC's save or cancel.
function Invoke-Restore($ctx, $meta, $cloud, $local) {
    try {
        foreach ($rel in $cloud.Keys) {
            $src = Join-Path $ctx.GameDir $rel
            if (-not (Test-Path -LiteralPath $src -PathType Leaf)) { throw (L 'restore.missing' $rel) }
            if ((Get-Item -LiteralPath $src -Force).Length -ne [long]$cloud[$rel].size) { throw (L 'restore.size' $rel) }
        }
        Save-History $ctx 'local-before-restore' (Get-SrcMap $local) | Out-Null
        foreach ($rel in $cloud.Keys) {
            $src = Join-Path $ctx.GameDir $rel
            $dst = ConvertFrom-Rel $rel $ctx.InstallPath
            New-Item -ItemType Directory -Force (Split-Path $dst -Parent) | Out-Null
            Copy-Item -LiteralPath $src -Destination $dst -Force
            (Get-Item -LiteralPath $dst -Force).LastWriteTimeUtc = [DateTime]::new([long]$cloud[$rel].ticks, [DateTimeKind]::Utc)
        }
        Write-Log (L 'log.restored' $cloud.Count $meta.updatedBy (Format-Ticks ([long]$meta.newestTicks)))
        Save-State $ctx $meta.revision (Get-LocalSet $ctx)
        return $true
    } catch {
        Add-Notice (L 'notice.restoreFail' $CloudName $_.Exception.Message) '' 'ERROR'
        Set-SyncStatus (L 'restore.fail' $CloudName) (L 'restore.fail.d' $_.Exception.Message) 'error'
        $c = Wait-SyncChoice @(
            @{ id = 'local';  text = (L 'pull.playLocal'); primary = $true },
            @{ id = 'cancel'; text = (L 'cancel') }) 'local'
        if ($c -eq 'cancel') { Invoke-CancelLaunch $ctx } else { Close-SyncWindow 0 }
        return $false
    }
}

# ------------------------------------------------------------------ after exit
function Invoke-Push($ctx) {
    $cm = Get-CancelPath $ctx
    if (Test-Path -LiteralPath $cm) {
        $age = (Get-Date) - (Get-Item -LiteralPath $cm).LastWriteTime
        Remove-Item -LiteralPath $cm -Force
        if ($age.TotalMinutes -lt 30) { Write-Log (L 'log.cancelledRun'); return }
    }
    Set-SyncStatus (L 'push.uploading' $CloudName) '' 'busy'
    $local = Get-LocalSet $ctx
    if ($local.Count -eq 0) {
        Add-Notice (L 'notice.noLocal') "nolocal:$($ctx.AppName)"
        Complete-Window (L 'push.noFiles') (L 'push.noFiles.d') 'warn' 3500
        return
    }
    $localNewest = Get-Newest $local
    $meta  = Read-Json (Get-MetaPath $ctx)
    $state = Read-Json (Get-StatePath $ctx)
    Write-Log (L 'log.localSet' $local.Count (Format-Ticks $localNewest))

    $cloud = @{}
    if ($meta) {
        $cloud = ConvertFrom-FileTable $meta.files
        $cloudNewest = [long]$meta.newestTicks
        $cloudChanged = (-not $state) -or ($state.cloudRevision -ne $meta.revision)
        $localChanged = if ($state) { Test-Changed $local (ConvertFrom-FileTable $state.files) } else { $true }
        $keepLocal = $state -and $state.keepLocalRevision -and ($state.keepLocalRevision -eq $meta.revision)

        if (-not $localChanged -and -not $cloudChanged) {
            Write-Log (L 'log.noChange')
            Complete-Window (L 'push.noChange') (L 'push.cloudSave' $CloudName (Format-Ticks $cloudNewest)) 'ok' 1200
            return
        }
        if (-not $localChanged -and -not $keepLocal) {
            Write-Log (L 'log.noLocalChange')
            Complete-Window (L 'push.noLocalChange') (L 'push.noLocalChange.d' $CloudName $meta.updatedBy (Format-Ticks $cloudNewest)) 'ok' 1800
            return
        }
        if (-not $keepLocal -and $cloudNewest -gt $localNewest + $TolTicks) {
            $stamp = Save-History $ctx 'conflict-local' (Get-SrcMap $local)
            Write-Log (L 'log.conflict' $meta.updatedBy (Format-Ticks $cloudNewest) (Format-Ticks $localNewest) $stamp) 'WARN'
            Complete-Window (L 'push.conflict' $CloudName) (L 'push.conflict.d' $CloudName $meta.updatedBy (Format-Ticks $cloudNewest) (Format-Ticks $localNewest) $stamp) 'warn' -NeedOk -OpenDir (Join-Path $ctx.GameDir '_history')
            return
        }
        $reason = if ($cloudChanged) { "cloud-from-$($meta.updatedBy)-replaced" } else { 'cloud-previous' }
        Save-History $ctx $reason (Get-SrcMap $cloud $ctx.GameDir) | Out-Null
    }

    foreach ($rel in $local.Keys) {
        $dst = Join-Path $ctx.GameDir $rel
        $src = $local[$rel].abs
        if (Test-Path -LiteralPath $dst -PathType Leaf) {
            $di = Get-Item -LiteralPath $dst -Force
            if ($di.Length -eq $local[$rel].size -and $di.LastWriteTimeUtc.Ticks -eq $local[$rel].ticks) { continue }
        }
        New-Item -ItemType Directory -Force (Split-Path $dst -Parent) | Out-Null
        Copy-Item -LiteralPath $src -Destination $dst -Force
        (Get-Item -LiteralPath $dst -Force).LastWriteTimeUtc = [DateTime]::new([long]$local[$rel].ticks, [DateTimeKind]::Utc)
    }
    foreach ($rel in $cloud.Keys) {
        if (-not $local.ContainsKey($rel)) {
            $p = Join-Path $ctx.GameDir $rel
            if (Test-Path -LiteralPath $p) { Remove-Item -LiteralPath $p -Force }
        }
    }
    $rev = [guid]::NewGuid().ToString()
    Write-JsonAtomic (Get-MetaPath $ctx) ([ordered]@{
        title = $ctx.Title; appName = $ctx.AppName; runner = $ctx.Runner; ludusaviName = $ctx.LudusaviName
        revision = $rev; updatedBy = $PC; updatedAt = (Get-Date).ToString('yyyy-MM-dd HH:mm:ss')
        newestTicks = $localNewest; newest = (Format-Ticks $localNewest)
        files = (ConvertTo-FileTable $local)
    })
    Save-State $ctx $rev $local
    Write-Log (L 'log.uploaded' $local.Count $ctx.GameDir)
    Complete-Window (L 'push.done' $CloudName) (L 'push.done.d' (Format-Ticks $localNewest) $CloudName) 'ok' 2500
}

# ------------------------------------------------------------------ store cloud-save support
function Test-StoreCloud([string]$runner, [string]$appName, $info) {
    switch ($runner) {
        'legendary' {
            if ($info -and $null -ne $info.cloud_save_enabled) { return [bool]$info.cloud_save_enabled }
            $lib = Read-Json (Join-Path $env:APPDATA 'heroic\store_cache\legendary_library.json')
            $g = @($lib.library | Where-Object { $_.app_name -eq $appName })[0]
            return [bool]$g.cloud_save_enabled
        }
        'gog' {
            if ($info -and $info.cloud_save_enabled -eq $true) { return $true }
            $cf = Join-Path $CacheDir 'gog_cloud.json'
            $c = Read-Json $cf; if (-not $c) { $c = [pscustomobject]@{} }
            if ($c.PSObject.Properties.Name -contains $appName) { return [bool]$c.$appName }
            try {
                $d = Invoke-RestMethod "https://api.gog.com/v2/games/$($appName)?locale=en-US" -TimeoutSec 10
                $v = [bool](@($d._embedded.features | ForEach-Object { $_.id }) -contains 'cloud_saves')
                $c | Add-Member -NotePropertyName $appName -NotePropertyValue $v -Force
                Write-JsonAtomic $cf $c
                return $v
            } catch { Write-Log (L 'log.gogCheckFail' $_) 'WARN'; return $false }
        }
        default { return $false }   # nile (Amazon), sideload, ...: Heroic has no cloud saves for these
    }
}

# ------------------------------------------------------------------ main
$ctx = $null
try {
    if ($Init -or $Stage -eq 'init') {
        Initialize-LudusaviConfig
        Get-Settings | Out-Null
        if (Test-Path $LudusaviExe) {
            $r = Invoke-Ludusavi @('manifest', 'update') 300
            Write-Log (L 'log.manifest' $r.Code $r.Err.Trim())
        }
        Write-Log (L 'log.initDone')
        exit 0
    }
    if ($Stage -notin @('before', 'after')) { Write-Log (L 'log.unknownStage' $Stage) 'ERROR'; exit 0 }

    $info = $null
    if ($env:HEROIC_GAME_INFO) { try { $info = $env:HEROIC_GAME_INFO | ConvertFrom-Json } catch {} }
    $appName = $env:HEROIC_GAME_APP_NAME
    $runner  = $env:HEROIC_GAME_RUNNER
    $title   = $env:HEROIC_GAME_TITLE
    if (-not $title -and $info) { $title = $info.title }
    $installPath = if ($info -and $info.install.install_path) { $info.install.install_path } else { (Get-Location).Path }

    $script:CurTitle = $title
    Write-Log (L 'log.start' $Stage $title $runner $appName)
    $settings = Get-Settings
    if (@($settings.exclude) -contains $title -or @($settings.exclude) -contains $appName) { Write-Log (L 'log.excluded'); Show-NoticesIfAny; exit 0 }
    $forced = @($settings.forceInclude) -contains $title -or @($settings.forceInclude) -contains $appName
    if (-not $forced -and (Test-StoreCloud $runner $appName $info)) {
        Write-Log (L 'log.storeCloud')
        Show-NoticesIfAny
        exit 0
    }

    Initialize-LudusaviConfig
    $override = Get-Override $settings $title $appName
    $ctx = [pscustomobject]@{
        Title = $title; AppName = $appName; Runner = $runner; InstallPath = $installPath
        LudusaviName = $null; Paths = $null; Exclude = @(); Override = $override; Settings = $settings
        GameDir = Join-Path $SavesRoot (Get-SafeName $title)
    }
    if ($override -and $override.paths) {
        $ctx.Paths = @($override.paths); $ctx.Exclude = @($override.exclude)
        Write-Log (L 'log.overridePaths' ($ctx.Paths -join '; '))
    } else {
        $ctx.LudusaviName = if ($override -and $override.ludusaviName) { $override.ludusaviName } else { Find-LudusaviName $title $appName $runner }
        $found = 0
        if ($ctx.LudusaviName) { $found = (Get-LocalSet $ctx).Count; Write-Log (L 'log.ludusaviName' $ctx.LudusaviName $found) }
        if ($found -eq 0) {
            $u = Find-UnitySaveDir $installPath
            if ($u -and (Test-Path -LiteralPath $u)) {
                $ctx.LudusaviName = $null; $ctx.Paths = @($u); $ctx.Exclude = @('*.log', '*.log.*')
                Write-Log (L 'log.unityDir' $u)
            } elseif (-not $ctx.LudusaviName -and -not (Test-Path -LiteralPath (Join-Path $ctx.GameDir '_sync.json'))) {
                Add-Notice (L 'notice.noPath') "nopath:$appName"
                Show-NoticesIfAny
                exit 0
            } elseif (-not $ctx.LudusaviName) { $ctx.Paths = @() }
        }
    }
    if (-not (Test-Path -LiteralPath $ctx.GameDir)) { New-Item -ItemType Directory -Force $ctx.GameDir | Out-Null }
    $dup = @(Get-ChildItem -LiteralPath $ctx.GameDir -Filter '_sync*.json' -File | Where-Object Name -ne '_sync.json')
    if ($dup.Count) { Add-Notice (L 'notice.dup' $CloudName ($dup.Name -join ', ') $ctx.GameDir) "dup:${appName}:$($dup.Name -join ',')" }

    if ($Stage -eq 'before') { Invoke-Pull $ctx } else { Invoke-Push $ctx }
} catch {
    $msg = "$($_.Exception.Message) (line $($_.InvocationInfo.ScriptLineNumber))"
    Add-Notice (L 'notice.syncError' $msg) '' 'ERROR'
    try {
        Set-SyncStatus (L 'err.title') (L 'err.d' $msg) 'error'
        if ($Stage -eq 'before') {
            $opts = @(@{ id = 'start'; text = (L 'err.startAnyway'); sub = (L 'err.startAnyway.sub'); primary = $true })
            if ($ctx) { $opts += @{ id = 'cancel'; text = (L 'cancel') } }
            $c = Wait-SyncChoice $opts 'start'
            if ($c -eq 'cancel' -and $ctx) { Invoke-CancelLaunch $ctx }
        } else {
            Wait-SyncChoice @(@{ id = 'ok'; text = (L 'ok'); primary = $true }) 'ok' | Out-Null
        }
    } catch {}
} finally {
    try { Close-SyncWindow 0 } catch {}
}
exit 0
