#requires -Version 5.1
# Builds HeroicSaveSync-Setup.exe: embeds the sync tools and writes <GameSaves>\HeroicSaveSync-Setup.exe
#   powershell -ExecutionPolicy Bypass -File Build-Setup.ps1
$ErrorActionPreference = 'Stop'
$SetupDir = $PSScriptRoot
$ToolDir  = Split-Path $SetupDir -Parent                       # ...\Tools\HeroicSaveSync
$Root     = Split-Path (Split-Path $ToolDir -Parent) -Parent    # ...\GameSaves (repo root)
$Out      = Join-Path $Root 'HeroicSaveSync-Setup.exe'
$csc      = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
if (-not (Test-Path $csc)) { $csc = Join-Path $env:WINDIR 'Microsoft.NET\Framework\v4.0.30319\csc.exe' }

# The hook exe is built from source (if missing, or older than its source / the icon)
$hookExe  = Join-Path $ToolDir 'HeroicSaveSyncHook.exe'
$hookSrc  = Join-Path $ToolDir 'HeroicSaveSyncHook.cs'
$iconFile = Join-Path $ToolDir 'HeroicSaveSync.ico'
if (-not (Test-Path $hookExe) -or (Get-Item $hookSrc).LastWriteTimeUtc -gt (Get-Item $hookExe).LastWriteTimeUtc -or
    (Get-Item $iconFile).LastWriteTimeUtc -gt (Get-Item $hookExe).LastWriteTimeUtc) {
    & $csc /nologo /target:winexe /optimize+ "/win32icon:$iconFile" "/out:$hookExe" $hookSrc
    if ($LASTEXITCODE -ne 0) { throw 'Hook build failed' }
    Write-Host "Built hook: $hookExe"
}

# Sync tools embedded in the exe (paths relative to Tools\HeroicSaveSync)
$payload = @('HeroicSaveSync.ps1', 'HeroicSaveSync.UI.ps1', 'HeroicSaveSync.Strings.ps1', 'Install-HeroicSaveSync.ps1',
             'HeroicSaveSyncHook.cs', 'HeroicSaveSyncHook.exe', 'HeroicSaveSync.ico', 'tests\Run-Tests.ps1')
$files = $payload | ForEach-Object { Get-Item (Join-Path $ToolDir $_) }
$version = (($files | ForEach-Object LastWriteTimeUtc | Measure-Object -Maximum).Maximum).ToString('yyyyMMddHHmmss')

$tmp = Join-Path $env:TEMP ('hss-build-' + [guid]::NewGuid())
New-Item -ItemType Directory $tmp | Out-Null
$verFile = Join-Path $tmp 'payload.version'
Set-Content $verFile $version -Encoding ASCII -NoNewline

$resArgs = @("/resource:$verFile,payload.version")
foreach ($p in $payload) { $resArgs += "/resource:$(Join-Path $ToolDir $p),payload/$($p -replace '\\', '/')" }

$fw = Split-Path $csc
& $csc /nologo /target:winexe /optimize+ /codepage:65001 "/out:$Out" "/win32icon:$iconFile" `
    "/r:$fw\System.Windows.Forms.dll" "/r:$fw\System.Drawing.dll" "/r:$fw\System.Web.Extensions.dll" `
    @resArgs (Join-Path $SetupDir 'Setup.cs')
$code = $LASTEXITCODE
Remove-Item $tmp -Recurse -Force
if ($code -ne 0) { throw "Build failed ($code)" }

# Record that the tools in this folder match the ones embedded in the exe
Set-Content (Join-Path $ToolDir 'payload.version') $version -Encoding ASCII -NoNewline
Write-Host "Built: $Out  (tools version $version, $([int]((Get-Item $Out).Length / 1KB)) KB)"
