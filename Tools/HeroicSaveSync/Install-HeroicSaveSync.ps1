#requires -Version 5.1
<#
  Heroic Save Sync - install / update / uninstall

  On a new PC, run HeroicSaveSync-Setup.exe from the cloud folder (e.g. OneDrive\GameSaves) and pick the location;
  the setup app runs this script. (setup\Build-Setup.ps1 rebuilds the exe.)
  After that a logon task (HeroicSaveSync-AutoSetup) runs this script quietly at every sign-in to
    - re-register the Heroic hook if it went missing (waiting for Heroic to close if it's running)
    - check for a newer Ludusavi (every 7 days)

    Install / update : Install-HeroicSaveSync.ps1
    Quiet mode       : Install-HeroicSaveSync.ps1 -Quiet        (used by the logon task)
    Uninstall        : Install-HeroicSaveSync.ps1 -Uninstall
#>
[CmdletBinding()]
param([switch]$Uninstall, [switch]$Quiet, [switch]$NoTask, [int]$WaitHours = 12)

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'   # the PS 5.1 progress bar slows downloads down a lot
# When the setup app captures our output, write UTF-8: with the console's code page (e.g. 437 on PCs whose
# non-Unicode language is English) Korean text would be turned into '?' before it ever leaves PowerShell.
if ([Console]::IsOutputRedirected) { try { [Console]::OutputEncoding = New-Object Text.UTF8Encoding $false } catch {} }
$ToolDir   = $PSScriptRoot
$Root      = Split-Path (Split-Path $ToolDir -Parent) -Parent        # <cloud>\GameSaves
$LudDir    = Join-Path $Root 'Tools\ludusavi'
$LudExe    = Join-Path $LudDir 'ludusavi.exe'
$HookExe   = Join-Path $ToolDir 'HeroicSaveSyncHook.exe'
$HookSrc   = Join-Path $ToolDir 'HeroicSaveSyncHook.cs'
$HeroicDir = Join-Path $env:APPDATA 'heroic'
$TaskName  = 'HeroicSaveSync-AutoSetup'
$PC        = $env:COMPUTERNAME
$LogDir    = Join-Path $ToolDir 'logs'
$Utf8NoBom = New-Object Text.UTF8Encoding $false
New-Item -ItemType Directory -Force $LogDir | Out-Null

. (Join-Path $ToolDir 'HeroicSaveSync.Strings.ps1')

function Say([string]$m, [string]$c = 'Gray') {
    if (-not $Quiet) { Write-Host $m -ForegroundColor $c }
    try { [IO.File]::AppendAllText((Join-Path $LogDir "$PC-install.log"), ('{0} {1}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $m) + "`r`n", $Utf8NoBom) } catch {}
}

# Queue a warning in the same notice file the sync script uses, so it shows up at the next game launch.
function Add-InstallNotice([string]$msg, [string]$key = '', [string]$level = 'WARN') {
    Say $msg 'Yellow'
    try {
        $f = Join-Path $ToolDir "notices\$PC.json"
        $n = $null
        if (Test-Path $f) { $n = [IO.File]::ReadAllText($f, [Text.Encoding]::UTF8) | ConvertFrom-Json }
        $pending = @($n.pending | Where-Object { $_ }); $ack = @($n.acknowledged | Where-Object { $_ })
        if ($key -and (($ack -contains $key) -or @($pending | Where-Object { $_.key -eq $key }).Count)) { return }
        $pending = @($pending + [pscustomobject]@{ time = (Get-Date).ToString('yyyy-MM-dd HH:mm'); game = (L 'inst.noticeGame'); level = $level; msg = $msg; key = $key } | Select-Object -Last 50)
        New-Item -ItemType Directory -Force (Split-Path $f) | Out-Null
        [IO.File]::WriteAllText($f, ([pscustomobject]@{ pending = $pending; acknowledged = $ack } | ConvertTo-Json -Depth 5), $Utf8NoBom)
    } catch { Say (L 'inst.noticeFail' $_) 'Red' }
}

function Ask([string]$text) {
    if ($Quiet) { return $false }
    Add-Type -AssemblyName System.Windows.Forms
    return ([System.Windows.Forms.MessageBox]::Show($text, (L 'inst.dialogTitle'), 'YesNo', 'Question',
            'Button1', 'DefaultDesktopOnly') -eq 'Yes')
}

# ---------------------------------------------------------------- Heroic settings
function Get-HeroicConfigFiles {
    $f = @()
    $main = Join-Path $HeroicDir 'config.json'
    if (Test-Path $main) { $f += $main }
    $f += @(Get-ChildItem (Join-Path $HeroicDir 'GamesConfig') -Filter *.json -ErrorAction SilentlyContinue | ForEach-Object FullName)
    return $f
}

# $value = '' removes only our hook. With -dryRun, only reports whether a change is needed.
function Set-HeroicHook([string]$value, [switch]$dryRun) {
    $esc = $value -replace '\\', '\\'
    $needed = $false
    $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
    $backupDir = Join-Path $ToolDir "backup\$PC"
    foreach ($f in Get-HeroicConfigFiles) {
        $txt = [IO.File]::ReadAllText($f, [Text.Encoding]::UTF8)
        $new = $txt
        foreach ($key in 'beforeLaunchScriptPath', 'afterLaunchScriptPath') {
            $rx = [regex]('("' + $key + '"\s*:\s*)"((?:[^"\\]|\\.)*)"')
            $m = $rx.Match($new)
            if (-not $m.Success) { continue }
            $cur = $m.Groups[2].Value -replace '\\\\', '\'
            $isOurs = $cur -match 'HeroicSaveSyncHook\.exe$'
            $repl = $null
            if ($value) {
                if ($cur -eq $value) { continue }
                if ($cur -eq '' -or $isOurs) { $repl = $m.Groups[1].Value + '"' + $esc + '"' }
                else { if (-not $dryRun) { Add-InstallNotice (L 'inst.otherScript' (Split-Path $f -Leaf) $key $cur) "install:other:$(Split-Path $f -Leaf):$key" }; continue }
            } elseif ($isOurs) { $repl = $m.Groups[1].Value + '""' }
            if ($repl) { $new = $new.Substring(0, $m.Index) + $repl + $new.Substring($m.Index + $m.Length) }
        }
        if ($new -ne $txt) {
            $needed = $true
            if ($dryRun) { continue }
            New-Item -ItemType Directory -Force $backupDir | Out-Null
            Copy-Item $f (Join-Path $backupDir ("{0}.{1}.bak" -f (Split-Path $f -Leaf), $stamp)) -Force
            [IO.File]::WriteAllText($f, $new, $Utf8NoBom)
            Say (L 'inst.modified' $f)
        }
    }
    return $needed
}

function Get-HeroicProcs { @(Get-Process -Name 'heroic' -ErrorAction SilentlyContinue) }

# Change Heroic's settings only while it's closed. If it's running: ask to restart it (interactive)
# or wait for it to close (quiet mode).
function Invoke-WithHeroicClosed([scriptblock]$action) {
    $procs = Get-HeroicProcs
    if ($procs.Count -eq 0) { & $action | Out-Null; return $true }
    $exe = ($procs | Where-Object { $_.Path } | Select-Object -First 1).Path
    if (-not $Quiet) {
        if (-not (Ask (L 'inst.heroicRunning'))) {
            Say (L 'inst.applyLater') 'Yellow'
            if (-not $NoTask) { Start-Process powershell -WindowStyle Hidden -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`" -Quiet" }
            return $false
        }
        $procs | ForEach-Object { try { $_.CloseMainWindow() | Out-Null } catch {} }
        $t = 0; while ((Get-HeroicProcs).Count -and $t -lt 15) { Start-Sleep 1; $t++ }
        Get-HeroicProcs | Stop-Process -Force -ErrorAction SilentlyContinue
        Start-Sleep 2
        & $action | Out-Null
        if ($exe) { Start-Process $exe; Say (L 'inst.heroicRestarted') }
        return $true
    }
    Say (L 'inst.waiting' $WaitHours)
    $deadline = (Get-Date).AddHours($WaitHours)
    while ((Get-HeroicProcs).Count) {
        if ((Get-Date) -gt $deadline) { Say (L 'inst.waitTimeout'); return $false }
        Start-Sleep 30
    }
    Start-Sleep 3
    & $action | Out-Null
    return $true
}

# ---------------------------------------------------------------- logon task
function Register-AutoTask {
    $arg = "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$PSCommandPath`" -Quiet"
    $action  = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument $arg
    $trigger = New-ScheduledTaskTrigger -AtLogOn -User "$env:USERDOMAIN\$env:USERNAME"
    $trigger.Delay = 'PT1M'
    $set = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -StartWhenAvailable -ExecutionTimeLimit (New-TimeSpan -Hours ($WaitHours + 1))
    $principal = New-ScheduledTaskPrincipal -UserId "$env:USERDOMAIN\$env:USERNAME" -LogonType Interactive -RunLevel Limited
    Register-ScheduledTask -TaskName $TaskName -Action $action -Trigger $trigger -Settings $set -Principal $principal `
        -Description "$(L 'inst.taskDesc') ($Root)" -Force | Out-Null
    Say (L 'inst.task' $TaskName)
}

# ================================================================ uninstall
if ($Uninstall) {
    Say (L 'inst.removing') 'Cyan'
    Unregister-ScheduledTask -TaskName $TaskName -Confirm:$false -ErrorAction SilentlyContinue
    Invoke-WithHeroicClosed { Set-HeroicHook '' | Out-Null } | Out-Null
    Say (L 'inst.removed') 'Green'
    exit 0
}

try {
    if (-not $Quiet) { Say (L 'inst.title' $PC) 'Cyan' }
    if (-not (Test-Path $HeroicDir)) { Say (L 'inst.noHeroic' $HeroicDir) 'Yellow'; exit 1 }

    # ------------------------------------------------------------ Ludusavi install/update (every 7 days in quiet mode)
    New-Item -ItemType Directory -Force $LudDir | Out-Null
    $verFile   = Join-Path $LudDir 'version.txt'
    $checkFile = Join-Path $LudDir "lastcheck-$PC.txt"
    $curVer = if (Test-Path $verFile) { (Get-Content $verFile -Raw).Trim() } else { '' }
    $due = -not (Test-Path $LudExe) -or -not $Quiet -or -not (Test-Path $checkFile) -or
           ((Get-Date) - (Get-Item $checkFile).LastWriteTime).TotalDays -ge 7
    if ($due) {
        try {
            [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
            $rel = Invoke-RestMethod 'https://api.github.com/repos/mtkennerly/ludusavi/releases/latest' -Headers @{ 'User-Agent' = 'heroic-save-sync' } -TimeoutSec 30
            $asset = @($rel.assets | Where-Object { $_.name -like '*-win64.zip' })[0]
            if (-not $asset) { throw (L 'inst.noWin64') }
            if ($curVer -eq $rel.tag_name -and (Test-Path $LudExe)) {
                Say (L 'inst.ludUpToDate' $curVer)
            } else {
                $tmp = Join-Path $env:TEMP ('ludusavi-' + [guid]::NewGuid())
                New-Item -ItemType Directory -Force $tmp | Out-Null
                $zip = Join-Path $tmp $asset.name
                Say (L 'inst.ludDownload' $asset.name ([math]::Round($asset.size / 1MB, 1)))
                Invoke-WebRequest $asset.browser_download_url -OutFile $zip -UseBasicParsing
                Expand-Archive $zip -DestinationPath (Join-Path $tmp 'x') -Force
                $exe = Get-ChildItem (Join-Path $tmp 'x') -Recurse -Filter 'ludusavi.exe' | Select-Object -First 1
                if (-not $exe) { throw (L 'inst.noExeInZip') }
                Copy-Item $exe.FullName $LudExe -Force
                Set-Content $verFile $rel.tag_name -Encoding ASCII
                Remove-Item $tmp -Recurse -Force
                Say (L 'inst.ludInstalled' $rel.tag_name $(if ($curVer) { $curVer } else { L 'none' })) 'Green'
            }
            Set-Content $checkFile (Get-Date -Format 'o') -Encoding ASCII
        } catch {
            if (Test-Path $LudExe) { Say (L 'inst.ludCheckFail' $_.Exception.Message) 'Yellow' } else { throw }
        }
    }

    # ------------------------------------------------------------ hook exe
    if (-not (Test-Path $HookExe) -or (Get-Item $HookSrc).LastWriteTimeUtc -gt (Get-Item $HookExe).LastWriteTimeUtc) {
        $csc = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
        if (-not (Test-Path $csc)) { $csc = Join-Path $env:WINDIR 'Microsoft.NET\Framework\v4.0.30319\csc.exe' }
        $ico = Join-Path $ToolDir 'HeroicSaveSync.ico'
        $icoArg = if (Test-Path $ico) { "/win32icon:$ico" } else { '/nologo' }
        & $csc /nologo /target:winexe /optimize+ $icoArg "/out:$HookExe" $HookSrc | Out-Null
        if ($LASTEXITCODE -ne 0) { throw (L 'inst.hookBuildFail') }
        Say (L 'inst.hookBuilt' $HookExe)
    }

    # ------------------------------------------------------------ Ludusavi config for this PC + manifest update
    $syncArgs = "-NoProfile -ExecutionPolicy Bypass -File `"$(Join-Path $ToolDir 'HeroicSaveSync.ps1')`" -Init"
    Start-Process powershell -ArgumentList $syncArgs -WindowStyle Hidden -Wait

    # ------------------------------------------------------------ logon task (re-register if missing or pointing elsewhere)
    $task = Get-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue
    $taskOk = $task -and @($task.Actions | Where-Object { $_.Arguments -and $_.Arguments.Contains($PSCommandPath) }).Count -gt 0
    if (-not $NoTask -and -not $taskOk) { Register-AutoTask }

    # ------------------------------------------------------------ Heroic hook
    if (Set-HeroicHook $HookExe -dryRun) {
        Say (L 'inst.registering') 'Cyan'
        if ($Quiet -and (Get-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue)) {
            Add-InstallNotice (L 'inst.reRegistered') '' 'INFO'
        }
        if (Invoke-WithHeroicClosed { Set-HeroicHook $HookExe | Out-Null }) { Say (L 'inst.registered') 'Green' }
    } else {
        Say (L 'inst.alreadyRegistered')
    }

    if (-not $Quiet) {
        Say ''
        Say (L 'inst.done') 'Green'
        Say (L 'inst.doneSaves' ((Join-Path $Root 'Heroic') + '\' + (L 'inst.gameTitle')))
        Say (L 'inst.doneLog' "$LogDir\$PC.log")
        Say (L 'inst.doneSettings' (Join-Path $ToolDir 'settings.json'))
        Say (L 'inst.doneSkip')
    }
} catch {
    if ($Quiet) { Add-InstallNotice (L 'inst.autoError' $_.Exception.Message) '' 'ERROR' } else { Say (L 'inst.error' $_.Exception.Message) 'Red' }
    exit 1
}
