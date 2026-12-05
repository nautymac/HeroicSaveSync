#requires -Version 5.1
# Heroic Save Sync logic tests (headless via -NoDialog; real saves and Heroic settings are not touched)
#   powershell -ExecutionPolicy Bypass -File Run-Tests.ps1 [-Lang ko|en]
param([ValidateSet('ko', 'en')][string]$Lang = 'ko')
$ErrorActionPreference = 'Stop'
$env:HSS_LANG = $Lang
$Script = Join-Path (Split-Path $PSScriptRoot -Parent) 'HeroicSaveSync.ps1'
$ToolDir = Split-Path $PSScriptRoot -Parent
. (Join-Path $ToolDir 'HeroicSaveSync.Strings.ps1')
Write-Host "language: $Lang"
$T = Join-Path $env:TEMP 'HeroicSaveSync-tests'
if (Test-Path $T) { Remove-Item $T -Recurse -Force }
New-Item -ItemType Directory -Force "$T\cloud", "$T\A", "$T\B", "$T\C", "$T\install", "$T\install-empty" | Out-Null
@{ overrides = @{ 'Fake Game: Test' = @{ paths = @('%USERPROFILE%\Saves') } } } | ConvertTo-Json -Depth 5 | Set-Content "$T\settings.json" -Encoding UTF8
$game = Join-Path "$T\cloud" 'Fake Game_ Test'
$base = [datetime]'2026-11-01T10:00:00'
$fail = 0
$origUser = $env:USERPROFILE

function Run($pc, $stage, $choice = '', $title = 'Fake Game: Test', $app = 'fake-1') {
    $env:COMPUTERNAME = $pc; $env:USERPROFILE = "$T\" + $pc.Replace('PC-', '')
    $env:HEROIC_GAME_SCRIPT_STAGE = $stage; $env:HEROIC_GAME_TITLE = $title; $env:HEROIC_GAME_APP_NAME = $app; $env:HEROIC_GAME_RUNNER = 'nile'
    $env:HEROIC_GAME_INFO = (@{ title = $title; install = @{ install_path = $(if ($app -eq 'fake-1') { "$T\install" } else { "$T\install-empty" }) } } | ConvertTo-Json)
    $env:HSS_TEST_CHOICE = $choice; $env:HSS_WAIT_SEC = '1'
    & powershell -NoProfile -ExecutionPolicy Bypass -File $Script -SavesRoot "$T\cloud" -SettingsFile "$T\settings.json" -NoDialog | Out-Null
    $env:USERPROFILE = $origUser
}
function Put($pc, $name, $content, $minutes) {
    $f = Join-Path "$T\$($pc.Replace('PC-',''))\Saves" $name
    New-Item -ItemType Directory -Force (Split-Path $f) | Out-Null
    Set-Content $f $content -NoNewline
    (Get-Item $f).LastWriteTime = $base.AddMinutes($minutes)
}
function Get-C($pc, $name) { $f = Join-Path "$T\$($pc.Replace('PC-',''))\Saves" $name; if (Test-Path $f) { Get-Content $f -Raw } else { '<none>' } }
function Meta { Get-Content "$game\_sync.json" -Raw -Encoding UTF8 | ConvertFrom-Json }
function Hist { @(Get-ChildItem "$game\_history" -Directory -ErrorAction SilentlyContinue | ForEach-Object Name) }
function Check($label, $cond) { if ($cond) { Write-Host "PASS  $label" -ForegroundColor Green } else { Write-Host "FAIL  $label" -ForegroundColor Red; $script:fail++ } }
function LogHas($pc, $text) { (Get-Content (Join-Path $ToolDir "logs\$pc.log") -Raw -Encoding UTF8) -match [regex]::Escape($text) }

# 1. A uploads the first copy
Put 'PC-A' 'save1.dat' 'A-v1' 0; Put 'PC-A' 'sub\save2.dat' 'A-v1b' 0
Run 'PC-A' 'after'
Check '1 A uploads first copy' ((Meta).updatedBy -eq 'PC-A')
$cf = Get-ChildItem $game -Recurse -Filter save1.dat | Where-Object FullName -notmatch '_history' | Select-Object -First 1
Check '1 cloud file keeps mtime' ($cf.LastWriteTime -eq $base)

# 2. A starts: nothing changed -> "up to date"
Run 'PC-A' 'before'
Check '2 A before: up to date' ((Get-C 'PC-A' 'save1.dat') -eq 'A-v1' -and (LogHas 'PC-A' (L 'pull.upToDate')))

# 3. B starts with no local save: downloaded automatically
Run 'PC-B' 'before'
Check '3 B restored automatically' ((Get-C 'PC-B' 'save1.dat') -eq 'A-v1' -and (Get-C 'PC-B' 'sub\save2.dat') -eq 'A-v1b')
Check '3 restored mtime preserved' ((Get-Item "$T\B\Saves\save1.dat").LastWriteTime -eq $base)

# 4. B plays, then uploads
Put 'PC-B' 'save1.dat' 'B-v2' 30
Run 'PC-B' 'after'
Check '4 B uploaded' ((Meta).updatedBy -eq 'PC-B')
Check '4 previous cloud archived' (@(Hist | Where-Object { $_ -match 'cloud-previous' }).Count -ge 1)

# 5. A starts: cloud changed, local unchanged -> downloaded automatically (local copy archived)
Run 'PC-A' 'before'
Check '5 A received B-v2' ((Get-C 'PC-A' 'save1.dat') -eq 'B-v2')
Check '5 A local archived before restore' (@(Hist | Where-Object { $_ -match 'PC-A_local-before-restore' }).Count -ge 1)

# 6. Conflict: A plays (40); meanwhile B plays (50) and uploads first -> A's upload is refused
Put 'PC-A' 'save1.dat' 'A-v3' 40
Run 'PC-B' 'before'
Put 'PC-B' 'save1.dat' 'B-v3' 50
Run 'PC-B' 'after'
Run 'PC-A' 'after'
Check '6 cloud still B (newer)' ((Meta).updatedBy -eq 'PC-B')
Check '6 A copy kept in history' (@(Hist | Where-Object { $_ -match 'PC-A_conflict-local' }).Count -ge 1)
Check '6 A local untouched' ((Get-C 'PC-A' 'save1.dat') -eq 'A-v3')

# 7. A starts: the saves differ -> no choice (default 'this PC') -> local kept
Run 'PC-A' 'before'
Check '7 default choice keeps local' ((Get-C 'PC-A' 'save1.dat') -eq 'A-v3')

# 8. Because 'this PC' was chosen in 7, A (40) is uploaded after exit even though the cloud (50) is newer; B's copy archived
Run 'PC-A' 'after'
Check '8 chosen local uploaded' ((Meta).updatedBy -eq 'PC-A')
Check '8 replaced B copy archived' (@(Hist | Where-Object { $_ -match 'cloud-from-PC-B-replaced' }).Count -ge 1)

# 9. B starts: the cloud (A 40) is older than B's local (50) -> never overwritten automatically; asks (cancel here)
Run 'PC-B' 'before' 'cancel'
Check '9 older cloud never auto-restored' ((Get-C 'PC-B' 'save1.dat') -eq 'B-v3')
# 9b. The user picks the cloud save -> downloaded (B's local copy archived)
Run 'PC-B' 'before' 'cloud'
Check '9b chose cloud -> received A-v3' ((Get-C 'PC-B' 'save1.dat') -eq 'A-v3')
Check '9b B local archived' (@(Hist | Where-Object { $_ -match 'PC-B_local-before-restore' }).Count -ge 1)

# 10. Cancel launch while the saves differ -> marker file, nothing uploaded after exit
Put 'PC-B' 'save1.dat' 'B-v4' 70; Run 'PC-B' 'after'
Put 'PC-A' 'save1.dat' 'A-v5' 65
Run 'PC-A' 'before' 'cancel'
Check '10 cancel marker created' (Test-Path "$game\_state\PC-A.cancel")
Run 'PC-A' 'after'
Check '10 cancelled run uploads nothing' ((Meta).updatedBy -eq 'PC-B' -and -not (Test-Path "$game\_state\PC-A.cancel"))
Check '10 A local untouched' ((Get-C 'PC-A' 'save1.dat') -eq 'A-v5')

# 11. Cloud client hasn't finished downloading (file missing): waits, then starts with this PC's save; nothing overwritten
$missing = Get-ChildItem $game -Recurse -Filter save2.dat | Where-Object FullName -notmatch '_history' | Select-Object -First 1
$bak = "$T\save2.bak"; Move-Item $missing.FullName $bak
Run 'PC-C' 'before'
Check '11 incomplete cloud -> nothing restored' ((Get-C 'PC-C' 'save1.dat') -eq '<none>')
Move-Item $bak $missing.FullName
Run 'PC-C' 'before'
Check '11b after download completes -> restored' ((Get-C 'PC-C' 'save1.dat') -eq 'B-v4')

# 12. Notices: game without a known save location -> queued -> shown at the next launch and cleared; not queued again
Run 'PC-A' 'after' '' 'Zzq NoSave Game' 'fake-nosave'
$nf = Join-Path $ToolDir 'notices\PC-A.json'
$n = Get-Content $nf -Raw -Encoding UTF8 | ConvertFrom-Json
Check '12 notice queued' (@($n.pending | Where-Object { $_.key -eq 'nopath:fake-nosave' }).Count -eq 1)
Run 'PC-A' 'before'
$n = Get-Content $nf -Raw -Encoding UTF8 | ConvertFrom-Json
Check '12 shown at next launch and cleared' (@($n.pending).Count -eq 0 -and (LogHas 'PC-A' (L 'notice.header')))
Run 'PC-A' 'after' '' 'Zzq NoSave Game' 'fake-nosave'
$n = Get-Content $nf -Raw -Encoding UTF8 | ConvertFrom-Json
Check '12 acknowledged problem not re-queued' (@($n.pending).Count -eq 0)

# Clean up (logs / notices / configs of the test PC names)
Remove-Item (Join-Path $ToolDir 'logs\PC-*.log'), (Join-Path $ToolDir 'notices\PC-*.json') -Force -ErrorAction SilentlyContinue
Get-ChildItem (Join-Path (Split-Path (Split-Path $ToolDir -Parent) -Parent) 'Tools\ludusavi') -Directory -Filter 'config-PC-*' -ErrorAction SilentlyContinue | Remove-Item -Recurse -Force
Remove-Item $T -Recurse -Force
Write-Host ''
Write-Host "FAILURES: $fail"
