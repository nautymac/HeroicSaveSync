<p align="center"><img src="docs/icon.png" width="96" alt="Heroic Save Sync 아이콘"></p>

<p align="center"><a href="README.md">English</a> · <b>한국어</b></p>

# Heroic Save Sync

[Heroic Games Launcher](https://heroicgameslauncher.com/)(Windows)에서 **스토어 클라우드 세이브를 지원하지 않는 게임**의 세이브를
이미 쓰고 있는 클라우드 폴더(OneDrive, Dropbox, Google Drive, NAS 등)를 통해 여러 PC 사이에 자동으로 동기화하는 도구입니다.

- Heroic 에는 플러그인 기능이 없어서, Heroic 의 **"실행 전 / 종료 후 스크립트"** 설정에 작은 훅 프로그램을 연결해 동작합니다.
- 스토어 클라우드 세이브가 없는 게임만 동기화합니다: Amazon 게임 전체, 그리고 클라우드 세이브를 지원하지 않는 Epic/GOG 게임.
  지원하는 게임은 Heroic 자체 동기화에 맡깁니다.
- 화면은 **한국어와 영어**를 지원합니다. Windows 표시 언어를 따르고, 설정 프로그램 오른쪽 위에서 바꿀 수 있습니다.
- Heroic Games Launcher 와 관련 없는 개인 프로젝트입니다.

## 화면

게임을 시작하거나 종료할 때 작은 창이 잠깐 떠서 상태를 보여주고, 판단이 필요하면 큰 카드로 묻습니다.
마우스나 터치로 카드를 클릭하거나, 게임패드 ↑↓ + A 로 고릅니다. 키보드는 필요 없고, 실수로 누른 키는 무시합니다.

| 두 PC 세이브가 다를 때 | 클라우드에서 아직 받는 중 |
|---|---|
| ![](docs/ko/sync-choose.png) | ![](docs/ko/sync-downloading.png) |
| **더 최신 세이브를 받음** | **종료 후 업로드** |
| ![](docs/ko/sync-received.png) | ![](docs/ko/sync-uploaded.png) |

## 시작하기

1. Heroic Games Launcher 를 설치하고 한 번 실행해 로그인합니다.
2. [Releases](../../releases) 에서 `HeroicSaveSync-Setup.exe` 를 받아 **클라우드 폴더 안**(예: `OneDrive\GameSaves`)에 두고 실행합니다.
3. 세이브를 저장할 곳을 클릭해서 고르고 **[설치 / 업데이트]** 를 누릅니다.
   - 이 PC의 OneDrive, Dropbox, Google Drive, iCloud Drive 를 자동으로 찾아 보여줍니다. NAS·USB 등 다른 폴더도 고를 수 있습니다.
   - 처음 설정한 뒤에는 `HeroicSaveSync-Setup.exe` 가 클라우드 폴더에 복사됩니다.
4. **다른 PC에서는:** 클라우드 동기화가 끝난 뒤 클라우드 폴더의 `HeroicSaveSync-Setup.exe` 를 실행하면,
   저장해 둔 설정을 찾아 이 PC에 맞는 위치(드라이브 문자가 달라도)로 미리 골라 줍니다. 맞으면 **[설치 / 업데이트]** 만 누르면 됩니다.

설치하면 다음도 함께 처리합니다.
- Heroic 기본 설정에 동기화 훅을 등록해 모든 게임에 적용합니다 (기존 Heroic 설정은 먼저 백업).
- [Ludusavi](https://github.com/mtkennerly/ludusavi) 최신 버전을 내려받습니다 (게임별 세이브 위치 데이터베이스).
- 로그온 작업 `HeroicSaveSync-AutoSetup` 을 등록합니다: 훅이 빠지면 다시 등록하고, Ludusavi 업데이트를 7일마다 확인합니다.

> 코드 서명되지 않은 exe 라서 Windows SmartScreen 이 "알 수 없는 게시자" 경고를 띄울 수 있습니다.
> **추가 정보 → 실행** 을 누르거나, 아래 방법으로 직접 빌드하세요.

## 동작 방식

클라우드 폴더 구조:

```
<클라우드>\GameSaves\
  HeroicSaveSync-Setup.exe        설정 프로그램
  HeroicSaveSync.config.json      고른 클라우드/폴더 (다른 PC가 참고)
  Heroic\<게임 이름>\             게임별 세이브 사본 (+ _sync.json, _state, _history)
  Tools\HeroicSaveSync\           동기화 스크립트, 훅, 로그, settings.json
  Tools\ludusavi\                 Ludusavi
```

**게임 시작 전**
- 다른 PC가 올린 세이브가 있고 이 PC 세이브가 마지막 동기화 이후 그대로면 → 새 세이브를 받고 게임 시작
- 두 세이브가 다르면(두 PC에서 모두 플레이했거나 클라우드 쪽이 더 오래됨) → 양쪽 저장 시각을 보여주고 **어느 쪽으로 할지** 선택
- 클라우드 앱이 아직 파일을 다 받지 못했으면 → 다 받을 때까지 기다림 (그냥 시작하거나 취소 가능)

**게임 종료 후**
- 이 PC 세이브가 클라우드 사본보다 최신일 때만 올립니다.
- 클라우드 사본이 더 최신이면 절대 덮어쓰지 않고, 이 PC 세이브를 `_history` 에 따로 보관한 뒤 알려줍니다.

**안전 규칙**
- 세이브 비교는 **수정시간** 기준입니다 (생성시간은 복사할 때마다 바뀌므로 쓰지 않음). 원래 수정시간은 그대로 유지합니다.
- 무엇이든 덮어쓰기 전에 이전 사본을 `_history` 에 보관합니다 (게임별 기본 10개).
- 경고는 모아 두었다가 다음에 게임을 실행할 때 동기화 창에 함께 보여줍니다 (같은 문제는 한 번만).

**세이브 위치 찾기:** Ludusavi 데이터베이스 → 없으면 Unity 게임 자동 감지(`*_Data\app.info`) →
그래도 없으면 `Tools\HeroicSaveSync\settings.json` 의 `overrides` 에 직접 지정:

```json
{
  "overrides": {
    "게임 제목": { "paths": ["%USERPROFILE%\\AppData\\LocalLow\\Developer\\Game"], "exclude": ["*.log"] }
  },
  "exclude": [],
  "forceInclude": [],
  "historyKeep": 10
}
```

## 제한 사항

- 게임은 **Heroic 에서 실행**해야 동기화됩니다 (바탕화면 바로가기나 게임 exe 직접 실행은 동기화되지 않음).
- Windows 레지스트리에 저장하는 세이브는 동기화하지 않습니다 (파일만).
- Heroic 은 실행 전 스크립트로 게임 실행을 멈출 수 없어서, **[시작 취소]** 는 곧 뜨는 게임 프로세스를 바로 종료하는 방식입니다.
- 클라우드 *업로드*가 끝났는지는 확인하지 않습니다. PC를 바꿀 때는 클라우드 동기화가 끝난 뒤 실행하세요
  (파일이 아직 덜 왔으면 동기화 창이 기다리거나 알려줍니다).
- Google Drive 는 "파일 미러링" 모드를 권장합니다.

## 제거

`HeroicSaveSync-Setup.exe` → **[이 PC에서 제거]**: Heroic 훅과 로그온 작업만 지웁니다. 클라우드의 세이브는 그대로 남습니다.

## 소스에서 빌드

Windows 10/11 에 기본으로 들어 있는 것(.NET Framework 4.x 의 `csc.exe`, Windows PowerShell 5.1)만 있으면 됩니다.

```powershell
powershell -ExecutionPolicy Bypass -File Tools\HeroicSaveSync\setup\Build-Setup.ps1    # -> HeroicSaveSync-Setup.exe
powershell -ExecutionPolicy Bypass -File Tools\HeroicSaveSync\tests\Run-Tests.ps1 -Lang ko   # 동기화 로직 테스트 (화면 없이, -Lang ko|en)
powershell -ExecutionPolicy Bypass -File Tools\HeroicSaveSync\setup\Make-Icon.ps1      # 아이콘 다시 그리기
```

| 파일 | 역할 |
|---|---|
| `Tools/HeroicSaveSync/HeroicSaveSync.ps1` | 동기화 본체 (Heroic 훅에서 실행) |
| `Tools/HeroicSaveSync/HeroicSaveSync.UI.ps1` | 동기화 창 (WinForms, 카드 선택, 게임패드) |
| `Tools/HeroicSaveSync/HeroicSaveSync.Strings.ps1` | 한국어 / 영어 문구 |
| `Tools/HeroicSaveSync/HeroicSaveSyncHook.cs` | Heroic 이 실행하는 훅 exe (Heroic 은 스크립트를 셸 없이 실행하므로 exe 필요) |
| `Tools/HeroicSaveSync/Install-HeroicSaveSync.ps1` | 훅 등록, Ludusavi 설치/업데이트, 로그온 작업 |
| `Tools/HeroicSaveSync/setup/Setup.cs` | 설정 프로그램 (클라우드 선택, 설정 저장/공유, 언어 전환) |

**언어:** Windows 표시 언어가 한국어면 한국어, 그 외에는 영어로 표시합니다. 설정 프로그램에서 고른 언어는
`%APPDATA%\HeroicSaveSync\config.json` 에 저장됩니다 (`"language": "ko"` 또는 `"en"`).

## 감사의 말

- [Ludusavi](https://github.com/mtkennerly/ludusavi) (MIT) — 게임 세이브 위치 데이터. 설치할 때 공식 릴리스에서 내려받으며 이 저장소에는 포함하지 않습니다.
- [Heroic Games Launcher](https://github.com/Heroic-Games-Launcher/HeroicGamesLauncher) — 실행 전 / 종료 후 스크립트 기능.

## 라이선스

[MIT](LICENSE)
