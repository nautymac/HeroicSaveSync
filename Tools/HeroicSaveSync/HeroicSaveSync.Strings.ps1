# Heroic Save Sync - UI / log / notice strings (Korean + English)
#
# Language: $env:HSS_LANG -> "language" in %APPDATA%\HeroicSaveSync\config.json (set by the setup app)
#           -> Korean if the Windows display language, region format or non-Unicode (system) locale is Korean; else English
# Usage:    L 'key' arg0 arg1 ...   (arguments fill {0}, {1}, ...)

function Get-HssLanguage {
    $l = $env:HSS_LANG
    if (-not $l) {
        try {
            $f = Join-Path $env:APPDATA 'HeroicSaveSync\config.json'
            if (Test-Path -LiteralPath $f) { $l = ([IO.File]::ReadAllText($f, [Text.Encoding]::UTF8) | ConvertFrom-Json).language }
        } catch {}
    }
    if ($l -eq 'ko' -or $l -eq 'en') { return $l }
    $ci = [Globalization.CultureInfo]
    foreach ($c in @($ci::CurrentUICulture, $ci::CurrentCulture, $ci::InstalledUICulture)) { if ($c.TwoLetterISOLanguageName -eq 'ko') { return 'ko' } }
    try { if ([Text.Encoding]::Default.CodePage -eq 949) { return 'ko' } } catch {}
    return 'en'
}

$script:HssLang = Get-HssLanguage

$script:HssStrings = @{
    # ---- general
    'none'                 = @('(없음)', '(none)')
    'cloud.generic'        = @('클라우드', 'cloud')
    'ok'                   = @('확인', 'OK')
    'ok.start'             = @('확인 – 게임 시작', 'OK – start the game')
    'cancel'               = @('시작 취소', 'Cancel launch')
    'cancel.sub'           = @('지금은 게임을 실행하지 않습니다', "Don't launch the game now")
    'open.backup'          = @('보관 폴더 열기', 'Open the backup folder')
    'open.backup.sub'      = @('확인과 함께 폴더를 엽니다', 'Closes this window and opens the folder')
    'open.log'             = @('로그 폴더 열기', 'Open the log folder')
    'open.log.sub'         = @('확인과 함께 로그 폴더를 엽니다', 'Closes this window and opens the log folder')

    # ---- sync window chrome
    'ui.title'             = @('Heroic 세이브 동기화', 'Heroic Save Sync')
    'ui.game'              = @('{0}  ·  세이브 동기화', '{0}  ·  Save sync')
    'ui.hint'              = @('마우스로 클릭하거나, 게임패드 ↑↓ 로 고른 뒤 A 버튼', 'Click an option, or use ↑↓ and A on a gamepad')

    # ---- notices
    'notice.header'        = @('지난번에 확인이 필요한 일이 있었습니다:', 'A few things need your attention:')
    'notice.more'          = @('… 외 {0} 건 (로그 참고)', '…and {0} more (see the log)')
    'notice.title'         = @('확인이 필요한 알림이 있습니다', 'You have notices to review')
    'notice.saveFail'      = @('알림 저장 실패: {0}', 'Could not save notice: {0}')
    'notice.multi'         = @('Ludusavi 후보가 여러 개입니다({0}). settings.json 의 overrides 에 ludusaviName 을 지정하세요.', 'Ludusavi found several matching games ({0}). Set ludusaviName under overrides in settings.json.')
    'notice.registry'      = @('이 게임은 레지스트리에도 저장 데이터가 있지만 파일만 동기화합니다.', 'This game also stores data in the registry; only files are synced.')
    'notice.noLudusavi'    = @('Ludusavi 가 없어 게임 세이브 위치 데이터베이스를 쓰지 못했습니다. 설정 프로그램(HeroicSaveSync-Setup.exe)을 다시 실행하세요.', "Ludusavi isn't installed, so the save-location database couldn't be used. Run HeroicSaveSync-Setup.exe again.")
    'notice.noPath'        = @('세이브 위치를 찾지 못해 동기화하지 않습니다 (Ludusavi 데이터베이스에 없고 Unity 게임도 아님). settings.json 의 overrides 에 경로를 지정하세요.', "Couldn't find where this game saves (not in the Ludusavi database and not a Unity game), so it isn't synced. Add the path under overrides in settings.json.")
    'notice.noLocal'       = @('게임 종료 후 세이브 파일을 찾지 못해 업로드하지 않았습니다. 세이브 위치가 다르면 settings.json 의 overrides 에 경로를 지정하세요.', 'No save files were found after the game closed, so nothing was uploaded. If the game saves somewhere else, add the path under overrides in settings.json.')
    'notice.dup'           = @('{0} 충돌 사본 발견: {1} ({2}) - 확인 후 삭제하세요.', '{0} created conflict copies: {1} ({2}). Check them and delete the extras.')
    'notice.syncError'     = @('동기화 오류: {0}', 'Sync error: {0}')
    'notice.restoreFail'   = @('{0} 세이브를 가져오지 못했습니다: {1}', "Couldn't get the {0} save: {1}")
    'notice.olderCloud'    = @('다른 PC({0})가 올린 {1} 세이브({2})가 이 PC 세이브({3})보다 오래되어 가져오지 않았습니다.', 'The {1} save from {0} ({2}) is older than this PC''s save ({3}), so it was not downloaded.')

    # ---- before launch
    'pull.checking'        = @('세이브 확인 중…', 'Checking saves…')
    'pull.clientDown'      = @('{0}가 실행 중이 아닙니다', '{0} is not running')
    'pull.clientDown.d'    = @("다른 PC에서 저장한 최신 세이브를 아직 받지 못했을 수 있습니다.`n{0}를 실행하면 자동으로 이어서 확인합니다.", "This PC may not have the latest save from your other PCs yet.`nStart {0} and the check continues automatically.")
    'pull.playLocal'       = @('이 PC 세이브로 그냥 시작', "Play with this PC's save")
    'pull.localSave'       = @('이 PC 세이브: {0}', "This PC's save: {0}")
    'pull.startClient'     = @('{0}를 켠 뒤 다시 실행하세요', 'Start {0}, then launch the game again')
    'pull.startedLocal'    = @('이 PC 세이브로 시작합니다', "Starting with this PC's save")
    'pull.notChecked'      = @('{0} 세이브는 확인하지 못했습니다.', "The {0} save couldn't be checked.")
    'pull.waitClient'      = @('{0} 동기화를 기다리는 중', 'Waiting for {0} to sync')
    'pull.noCloud'         = @('{0}에 저장된 세이브가 아직 없습니다', 'No save in {0} yet')
    'pull.noCloud.d'       = @('게임을 종료하면 이 PC 세이브를 {0}에 올립니다.', "When you quit the game, this PC's save is uploaded to {0}.")
    'pull.upToDate'        = @('최신 세이브입니다', 'Your save is up to date')
    'pull.keptLocal'       = @('지난번에 이 PC 세이브를 선택했습니다. 게임을 종료하면 {0}에 올라갑니다.', "You chose this PC's save last time. It's uploaded to {0} when you quit.")
    'pull.downloading'     = @('{0}에서 세이브를 받는 중… ({1}/{2})', 'Downloading the save from {0}… ({1}/{2})')
    'pull.downloading.d'   = @("{0} 에서 {1} 에 저장한 세이브입니다.`n다 받으면 자동으로 게임이 시작됩니다.", "Saved on {0} at {1}.`nThe game starts automatically when the download finishes.")
    'pull.noWait'          = @('기다리지 않고 이 PC 세이브로 시작', "Don't wait – play with this PC's save")
    'pull.noWait.sub'      = @('이 PC 세이브: {0}  ({1} 세이브는 받지 않음)', "This PC's save: {0}  (the {1} save is not downloaded)")
    'pull.timeout'         = @('{0}에서 세이브를 다 받지 못했습니다', "Couldn't finish downloading from {0}")
    'pull.timeout.d'       = @('5분 동안 기다렸지만 완료되지 않았습니다. 작업 표시줄에서 {0} 상태를 확인하세요.', 'Waited 5 minutes without finishing. Check {0} in the taskbar.')
    'pull.notDownloaded'   = @('{0} 세이브는 받지 않았습니다. 다음 실행 때 다시 확인합니다.', "The {0} save wasn't downloaded. It's checked again next time.")
    'pull.getting'         = @('다른 PC({0})의 세이브를 받는 중…', 'Getting the save from {0}…')
    'pull.savedAt'         = @('저장 시각 {0}', 'Saved {0}')
    'pull.got'             = @('다른 PC({0})의 세이브를 받았습니다', 'Got the save from {0}')
    'pull.got.d'           = @("저장 시각 {0}`n이 PC의 이전 세이브는 _history 폴더에 보관했습니다.", "Saved {0}`nThis PC's previous save was kept in the _history folder.")
    'pull.choose'          = @('어느 세이브로 시작할까요?', 'Which save do you want to play?')
    'pull.why.both'        = @('두 PC에서 각각 플레이한 세이브가 있습니다.', 'This game was played on both PCs since the last sync.')
    'pull.why.older'       = @('{0} 세이브가 이 PC 세이브보다 오래되었습니다.', "The {0} save is older than this PC's save.")
    'pull.keepNote'        = @('고르지 않은 쪽 세이브도 _history 폴더에 보관되어 나중에 되돌릴 수 있습니다.', "The save you don't pick is kept in the _history folder, so you can restore it later.")
    'pull.useCloud'        = @('{0} 세이브로 시작', 'Use the {0} save')
    'pull.useLocal'        = @('이 PC 세이브로 시작', "Use this PC's save")
    'pull.newer'           = @('   (더 최신)', '   (newer)')
    'pull.noSave'          = @('  (세이브 없음)', '  (no save)')
    'pull.savedOn'         = @('{0} 에서 저장  ·  {1}', 'Saved on {0}  ·  {1}')
    'pull.gettingCloud'    = @('{0} 세이브를 가져오는 중…', 'Getting the {0} save…')
    'pull.startedCloud'    = @('{0} 세이브로 시작합니다', 'Starting with the {0} save')
    'pull.startedCloud.d'  = @("{0} 에서 저장  ·  {1}`n이 PC 세이브는 _history 폴더에 보관했습니다.", "Saved on {0}  ·  {1}`nThis PC's save was kept in the _history folder.")
    'pull.startedLocal.d'  = @('게임을 종료하면 이 PC 세이브가 {0}에 올라갑니다. (지금 {0} 세이브는 _history 폴더에 보관)', "When you quit, this PC's save is uploaded to {0}. (The current {0} save is kept in the _history folder.)")
    'restore.fail'         = @('{0} 세이브를 가져오지 못했습니다', "Couldn't get the {0} save")
    'restore.fail.d'       = @("{0}`n이 PC 세이브는 그대로입니다.", "{0}`nThis PC's save was not changed.")
    'restore.missing'      = @('클라우드 파일 없음: {0}', 'Missing cloud file: {0}')
    'restore.size'         = @('클라우드 파일 크기가 기록과 다름: {0}', "Cloud file size doesn't match: {0}")
    'launch.cancelled'     = @('게임 시작을 취소했습니다', 'Launch cancelled')
    'launch.cancelled.d'   = @('Heroic 에 게임이 잠깐 실행된 것처럼 보였다가 바로 종료됩니다. 세이브는 바뀌지 않습니다.', 'Heroic may briefly show the game as running before it closes. Your saves are unchanged.')

    # ---- after exit
    'push.uploading'       = @('세이브를 {0}에 올리는 중…', 'Uploading your save to {0}…')
    'push.noFiles'         = @('세이브 파일을 찾지 못했습니다', 'No save files found')
    'push.noFiles.d'       = @('게임에서 아직 저장하지 않았거나, 세이브 위치가 다를 수 있습니다.', "The game may not have saved yet, or it saves somewhere else.")
    'push.noChange'        = @('바뀐 세이브가 없습니다', 'Nothing to upload')
    'push.cloudSave'       = @('{0} 세이브: {1}', '{0} save: {1}')
    'push.noLocalChange'   = @('이 PC에서 바뀐 세이브가 없습니다', 'No changes on this PC')
    'push.noLocalChange.d' = @('{0} 에는 {1} 의 세이브({2})가 그대로 있습니다.', '{0} still has the save from {1} ({2}).')
    'push.conflict'        = @('{0} 세이브가 더 최신이라 올리지 않았습니다', 'Not uploaded – the {0} save is newer')
    'push.conflict.d'      = @("{0}: {1} 에서 저장  ·  {2}`n이 PC: {3}`n`n이 PC 세이브는 _history 폴더에 따로 보관했습니다 ({4}).", "{0}: saved on {1}  ·  {2}`nThis PC: {3}`n`nThis PC's save was kept separately in the _history folder ({4}).")
    'push.done'            = @('{0}에 세이브를 올렸습니다', 'Save uploaded to {0}')
    'push.done.d'          = @("저장 시각 {0}`n다른 PC에서는 {1} 동기화가 끝난 뒤 게임을 실행하세요.", "Saved {0}`nOn your other PCs, let {1} finish syncing before you play.")

    # ---- errors
    'err.title'            = @('세이브 동기화 중 오류가 발생했습니다', 'Something went wrong while syncing')
    'err.d'                = @("{0}`n세이브 파일은 바뀌지 않았습니다. 자세한 내용은 로그를 확인하세요.", "{0}`nYour save files were not changed. See the log for details.")
    'err.startAnyway'      = @('그래도 게임 시작', 'Start the game anyway')
    'err.startAnyway.sub'  = @('이 PC 세이브로 시작합니다', "Uses this PC's save")
    'err.timeout'          = @('{0} 시간 초과', '{0} timed out')
    'err.noLudusaviExe'    = @('Ludusavi 없음: {0} (설정 프로그램을 실행하세요)', 'Ludusavi not found: {0} (run the setup app)')
    'err.ludusaviParse'    = @('Ludusavi 결과를 읽지 못했습니다: {0}', "Couldn't read Ludusavi output: {0}")
    'err.badToken'         = @('알 수 없는 경로 토큰: {0}', 'Unknown path token: {0}')

    # ---- log lines
    'log.start'            = @('===== {0} : {1} ({2} / {3})', '===== {0} : {1} ({2} / {3})')
    'log.window'           = @('[창] {0}', '[window] {0}')
    'log.choice'           = @('[창] 선택: {0} ({1}초)', '[window] choice: {0} ({1}s)')
    'log.choiceAuto'       = @('[창] 선택(자동): {0}', '[window] choice (auto): {0}')
    'log.unknownStage'     = @("알 수 없는 단계: '{0}' (Heroic 훅에서 실행해야 합니다)", "Unknown stage: '{0}' (must be run from the Heroic hook)")
    'log.excluded'         = @('제외 목록에 있음 - 건너뜀', 'In the exclude list - skipped')
    'log.storeCloud'       = @('스토어 클라우드 세이브 지원 게임 - Heroic 자체 동기화에 맡기고 건너뜀', 'Store cloud saves supported - left to Heroic, skipped')
    'log.gogCheckFail'     = @('GOG 클라우드 지원 여부 확인 실패 - 미지원으로 간주: {0}', 'GOG cloud-save check failed - assuming unsupported: {0}')
    'log.overridePaths'    = @('settings.json 지정 경로 사용: {0}', 'Using paths from settings.json: {0}')
    'log.ludusaviName'     = @('Ludusavi 게임명: {0} (세이브 파일 {1}개)', 'Ludusavi title: {0} ({1} save files)')
    'log.unityDir'         = @('Unity 세이브 폴더 자동 감지: {0}', 'Detected Unity save folder: {0}')
    'log.ludusaviCfg'      = @('Ludusavi 설정 생성: {0}', 'Created Ludusavi config: {0}')
    'log.manifest'         = @('Ludusavi 데이터베이스 업데이트 (종료 코드 {0}) {1}', 'Ludusavi manifest update (exit {0}) {1}')
    'log.initDone'         = @('초기화 완료', 'Initialization complete')
    'log.history'          = @('보관: _history\{0}', 'Archived: _history\{0}')
    'log.localSet'         = @('로컬 세이브 {0}개, 최신 수정시간 {1}', 'Local save: {0} files, newest {1}')
    'log.cloudCopy'        = @('클라우드 사본: {0} 에서 {1} 업로드, 최신 수정시간 {2} (클라우드 변경={3}, 로컬 변경={4})', 'Cloud copy: uploaded by {0} at {1}, newest {2} (cloud changed={3}, local changed={4})')
    'log.noCloud'          = @('클라우드 사본 없음 - 게임 종료 후 업로드', 'No cloud copy - will upload after the game')
    'log.clientDown'       = @('{0} 가 실행 중이 아님', '{0} is not running')
    'log.startNoClient'    = @('클라우드 프로그램 없이 시작 (사용자 선택)', 'Started without the cloud client (user choice)')
    'log.waitFiles'        = @('클라우드 파일 대기: {0}/{1}', 'Waiting for cloud files: {0}/{1}')
    'log.startedEarly'     = @('파일을 다 받기 전에 이 PC 세이브로 시작 (사용자 선택)', "Started with this PC's save before the download finished (user choice)")
    'log.restored'         = @('복원 완료: {0}개 파일 ({1}, {2})', 'Restored {0} files ({1}, {2})')
    'log.pick'             = @('세이브 선택: {0} (클라우드 {1} / 로컬 {2})', 'Save choice: {0} (cloud {1} / local {2})')
    'log.keepLocal'        = @('사용자 선택: 이 PC 세이브 유지 (클라우드 리비전 {0} 대신)', "User choice: keep this PC's save (instead of cloud revision {0})")
    'log.cancelLaunch'     = @('게임 시작 취소 (사용자 선택)', 'Launch cancelled (user choice)')
    'log.cancelledRun'     = @('시작을 취소한 실행 - 업로드 안 함', 'Launch was cancelled - nothing uploaded')
    'log.noChange'         = @('변경 없음 - 업로드 안 함', 'No changes - nothing uploaded')
    'log.noLocalChange'    = @('로컬 변경 없음, 클라우드는 다른 PC 사본 유지 - 업로드 안 함', 'No local changes; cloud keeps the other PC''s copy - nothing uploaded')
    'log.conflict'         = @('충돌: 클라우드({0}, {1})가 로컬({2})보다 최신 - 덮어쓰지 않음. 로컬 사본: _history\{3}', 'Conflict: cloud ({0}, {1}) is newer than local ({2}) - not overwritten. Local copy: _history\{3}')
    'log.uploaded'         = @('업로드 완료: {0}개 파일 -> {1}', 'Uploaded {0} files -> {1}')

    # ---- installer
    'inst.title'           = @('Heroic Save Sync 설치/업데이트 ({0})', 'Heroic Save Sync install/update ({0})')
    'inst.noHeroic'        = @('Heroic 설정 폴더가 없습니다: {0} (Heroic 을 먼저 설치하고 실행하세요)', 'Heroic settings folder not found: {0} (install and run Heroic first)')
    'inst.ludUpToDate'     = @('Ludusavi {0} 최신 상태', 'Ludusavi {0} is up to date')
    'inst.ludDownload'     = @('Ludusavi 다운로드: {0} ({1} MB)', 'Downloading Ludusavi: {0} ({1} MB)')
    'inst.ludInstalled'    = @('Ludusavi {0} 설치됨 (이전: {1})', 'Installed Ludusavi {0} (was: {1})')
    'inst.ludCheckFail'    = @('Ludusavi 업데이트 확인 실패 (기존 버전 사용): {0}', 'Ludusavi update check failed (keeping current version): {0}')
    'inst.noWin64'         = @('win64 zip 을 찾지 못했습니다', 'win64 zip not found')
    'inst.noExeInZip'      = @('zip 안에 ludusavi.exe 가 없습니다', 'ludusavi.exe not found in the zip')
    'inst.hookBuilt'       = @('훅 실행 파일 생성: {0}', 'Built hook executable: {0}')
    'inst.hookBuildFail'   = @('훅 컴파일 실패', 'Hook build failed')
    'inst.task'            = @('로그온 작업 등록: {0}', 'Registered logon task: {0}')
    'inst.taskDesc'        = @('Heroic Save Sync: Heroic 훅 등록 유지 및 Ludusavi 자동 업데이트', 'Heroic Save Sync: keeps the Heroic hook registered and Ludusavi up to date')
    'inst.registering'     = @('Heroic 설정에 훅 등록 (모든 게임 기본값)…', 'Registering the hook in Heroic (default for all games)…')
    'inst.reRegistered'    = @('Heroic 설정에서 세이브 동기화 훅이 빠져 있어 자동으로 다시 등록했습니다.', 'The save sync hook was missing from Heroic, so it was registered again.')
    'inst.registered'      = @('Heroic 훅 등록 완료', 'Hook registered in Heroic')
    'inst.alreadyRegistered' = @('Heroic 훅 이미 등록됨', 'Hook already registered in Heroic')
    'inst.modified'        = @('  수정: {0}', '  Updated: {0}')
    'inst.otherScript'     = @('Heroic 설정 {0} 의 {1} 에 다른 스크립트({2})가 있어 세이브 동기화 훅을 등록하지 않았습니다. 해당 게임은 동기화되지 않습니다.', 'Heroic setting {1} in {0} already points to another script ({2}), so the save sync hook was not added. Those games are not synced.')
    'inst.heroicRunning'   = @("Heroic 이 실행 중입니다.`n설정을 적용하려면 Heroic 을 잠시 종료했다가 다시 실행해야 합니다.`n`n지금 Heroic 을 종료하고 다시 실행할까요?`n(게임 다운로드/플레이 중이면 '아니요' - 다음에 Heroic 을 끄면 자동 적용됩니다)", "Heroic is running.`nIt has to restart briefly to apply the settings.`n`nClose and restart Heroic now?`n(Choose No if you're downloading or playing – it's applied automatically the next time Heroic closes.)")
    'inst.applyLater'      = @('Heroic 실행 중 - 종료되면 로그온 작업이 자동으로 적용합니다', 'Heroic is running - the change is applied automatically when it closes')
    'inst.heroicRestarted' = @('Heroic 다시 실행', 'Restarted Heroic')
    'inst.waiting'         = @('Heroic 실행 중 - 종료될 때까지 최대 {0}시간 대기', 'Heroic is running - waiting up to {0} hours for it to close')
    'inst.waitTimeout'     = @('대기 시간 초과 - 다음 로그온 때 다시 시도', 'Timed out - will try again at next sign-in')
    'inst.removing'        = @('Heroic Save Sync 제거…', 'Removing Heroic Save Sync…')
    'inst.removed'         = @('완료. 클라우드 폴더의 세이브와 도구 파일은 그대로 둡니다.', 'Done. Saves and tools in the cloud folder were left in place.')
    'inst.done'            = @('설치 완료.', 'Setup complete.')
    'inst.doneSaves'       = @('  세이브 저장 위치 : {0}', '  Saves folder : {0}')
    'inst.gameTitle'       = @('<게임 이름>', '<game title>')
    'inst.doneLog'         = @('  로그            : {0}', '  Log          : {0}')
    'inst.doneSettings'    = @('  게임별 설정      : {0}', '  Game settings: {0}')
    'inst.doneSkip'        = @('  클라우드 세이브를 지원하는 Epic/GOG 게임은 자동으로 건너뜁니다.', '  Epic/GOG games with store cloud saves are skipped automatically.')
    'inst.error'           = @('설치 오류: {0}', 'Setup error: {0}')
    'inst.autoError'       = @('자동 설정 오류: {0}', 'Automatic setup error: {0}')
    'inst.noticeFail'      = @('알림 저장 실패: {0}', 'Could not save notice: {0}')
    'inst.dialogTitle'     = @('Heroic Save Sync 설치', 'Heroic Save Sync setup')
    'inst.noticeGame'      = @('설치/자동설정', 'Setup')
}

function L([string]$key) {
    $p = $script:HssStrings[$key]
    if (-not $p) { return $key }
    $t = if ($script:HssLang -eq 'ko') { $p[0] } else { $p[1] }
    if ($args.Count -gt 0) { return [string]::Format($t, [object[]]$args) }
    return $t
}
