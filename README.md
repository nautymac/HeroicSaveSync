<p align="center"><img src="docs/icon.png" width="96" alt="Heroic Save Sync icon"></p>

<p align="center"><b>English</b> · <a href="README.ko.md">한국어</a></p>

# Heroic Save Sync

Keep your game saves in sync across PCs for games in [Heroic Games Launcher](https://heroicgameslauncher.com/) (Windows)
that **don't have store cloud saves** – using a cloud folder you already have: OneDrive, Dropbox, Google Drive, a NAS, and so on.

- Heroic has no plugin system, so this hooks into Heroic's own **"script before launch / after exit"** settings with a small helper.
- Only games without store cloud saves are synced: every Amazon game, plus Epic and GOG games without cloud support.
  Games that do have cloud saves are left to Heroic.
- The app is available in **English and Korean**. It follows your Windows display language, and you can switch at the top right of the setup app.
- An independent project; not affiliated with Heroic Games Launcher.

## How it looks

A small window appears briefly when a game starts or exits. When there's a decision to make, it asks with large cards –
click or tap a card, or use ↑↓ and A on a gamepad. No keyboard needed, and stray key presses are ignored.

| Saves differ between PCs | Still downloading from the cloud |
|---|---|
| ![](docs/en/sync-choose.png) | ![](docs/en/sync-downloading.png) |
| **Got the newer save** | **Uploaded after quitting** |
| ![](docs/en/sync-received.png) | ![](docs/en/sync-uploaded.png) |

## Getting started

1. Install Heroic Games Launcher and run it once to sign in.
2. Download `HeroicSaveSync-Setup.exe` from [Releases](../../releases), put it **inside your cloud folder**
   (for example `OneDrive\GameSaves`) and run it.
3. Click where you want to keep your saves, then click **Install / Update**.
   - OneDrive, Dropbox, Google Drive and iCloud Drive on this PC are detected automatically. You can also pick any other folder (NAS, USB drive…).
   - After the first setup, a copy of `HeroicSaveSync-Setup.exe` is kept in the cloud folder.
4. **On your other PCs:** once your cloud has finished syncing, run `HeroicSaveSync-Setup.exe` from the cloud folder.
   It finds the settings you saved and maps them to this PC (even if the drive letter is different). If it looks right, just click **Install / Update**.

Setup also takes care of the following:
- Adds the sync hook to Heroic's default settings, so it applies to every game (your existing Heroic settings are backed up first).
- Downloads the latest [Ludusavi](https://github.com/mtkennerly/ludusavi), which provides the database of where games keep their saves.
- Registers a sign-in task, `HeroicSaveSync-AutoSetup`, that puts the hook back if it goes missing and checks for Ludusavi updates every 7 days.

> The exe isn't code-signed, so Windows SmartScreen may say "Unknown publisher". Click **More info → Run anyway**,
> or build it yourself from source (see below).

## How it works

Folder layout in the cloud:

```
<cloud>\GameSaves\
  HeroicSaveSync-Setup.exe        setup app
  HeroicSaveSync.config.json      which cloud/folder you chose (read by your other PCs)
  Heroic\<game title>\            each game's save copy (+ _sync.json, _state, _history)
  Tools\HeroicSaveSync\           sync scripts, hook, logs, settings.json
  Tools\ludusavi\                 Ludusavi
```

**Before a game starts**
- If another PC uploaded a save and this PC's save hasn't changed since the last sync, the new save is downloaded and the game starts.
- If the saves differ (the game was played on both PCs, or the cloud copy is older), you see both save times and choose **which one to play**.
- If your cloud app hasn't finished downloading the files yet, it waits until they arrive (you can start anyway or cancel).

**After you quit**
- This PC's save is uploaded only if it's newer than the cloud copy.
- If the cloud copy is newer, it's never overwritten – this PC's save is kept separately in `_history` and you're told about it.

**Safety rules**
- Saves are compared by **modification time** (creation time changes every time a file is copied, so it isn't used), and original modification times are preserved.
- Before anything is overwritten, the previous copy is kept in `_history` (10 per game by default).
- Warnings are collected and shown in the sync window the next time you play (each problem only once).

**Finding save locations:** Ludusavi's database → if not listed, Unity games are detected automatically (`*_Data\app.info`) →
otherwise add the path yourself under `overrides` in `Tools\HeroicSaveSync\settings.json`:

```json
{
  "overrides": {
    "Game title": { "paths": ["%USERPROFILE%\\AppData\\LocalLow\\Developer\\Game"], "exclude": ["*.log"] }
  },
  "exclude": [],
  "forceInclude": [],
  "historyKeep": 10
}
```

## Limitations

- Games must be **launched from Heroic** to be synced (desktop shortcuts or running the game's exe directly skip the sync).
- Saves stored in the Windows registry aren't synced – files only.
- Heroic can't abort a launch from a before-launch script, so **Cancel launch** closes the game process as soon as it appears.
- The app doesn't check whether your cloud has finished *uploading*. When switching PCs, let your cloud finish syncing first
  (if files are still missing, the sync window waits or tells you).
- For Google Drive, "Mirror files" mode is recommended.

## Uninstall

Run `HeroicSaveSync-Setup.exe` → **Remove from this PC**. This only removes the Heroic hook and the sign-in task; your saves in the cloud stay put.

## Building from source

Everything needed ships with Windows 10/11 (`csc.exe` from .NET Framework 4.x, and Windows PowerShell 5.1).

```powershell
powershell -ExecutionPolicy Bypass -File Tools\HeroicSaveSync\setup\Build-Setup.ps1    # -> HeroicSaveSync-Setup.exe
powershell -ExecutionPolicy Bypass -File Tools\HeroicSaveSync\tests\Run-Tests.ps1 -Lang en   # headless sync logic tests (-Lang ko|en)
powershell -ExecutionPolicy Bypass -File Tools\HeroicSaveSync\setup\Make-Icon.ps1      # redraw the icon
```

| File | Purpose |
|---|---|
| `Tools/HeroicSaveSync/HeroicSaveSync.ps1` | Sync logic (run by the Heroic hook) |
| `Tools/HeroicSaveSync/HeroicSaveSync.UI.ps1` | Sync window (WinForms, cards, gamepad) |
| `Tools/HeroicSaveSync/HeroicSaveSync.Strings.ps1` | Korean / English text |
| `Tools/HeroicSaveSync/HeroicSaveSyncHook.cs` | Hook exe that Heroic runs (Heroic starts scripts without a shell, so it has to be an exe) |
| `Tools/HeroicSaveSync/Install-HeroicSaveSync.ps1` | Registers the hook, installs/updates Ludusavi, sign-in task |
| `Tools/HeroicSaveSync/setup/Setup.cs` | Setup app (cloud choice, saved/shared settings, language switch) |

**Language:** the app uses Korean if Windows is set to Korean and English otherwise. The choice made in the setup app is
stored in `%APPDATA%\HeroicSaveSync\config.json` (`"language": "ko"` or `"en"`).

## Credits

- [Ludusavi](https://github.com/mtkennerly/ludusavi) (MIT) – game save location data. Downloaded from its official releases during setup; not included in this repository.
- [Heroic Games Launcher](https://github.com/Heroic-Games-Launcher/HeroicGamesLauncher) – the before-launch / after-exit script hooks.

## License

[MIT](LICENSE)
