# Is Desk Studio safe?

Desk Studio changes how Windows looks, so it touches things most programs don't. This page lists everything it does, so you can judge for yourself. The source is all in this repository, and you can build the installer yourself (see the README).

## Why Windows or your antivirus may warn you

- **"Windows protected your PC" (SmartScreen).** Windows warns about any download that few people have downloaded yet. It says nothing about what the file does. Click **More info**, then **Run anyway**.
- **The installer is not code-signed yet.** Until it is, Windows shows "Unknown publisher". We are applying for free signing for open-source projects (see [CODE_SIGNING_POLICY.md](../CODE_SIGNING_POLICY.md)).
- **Antivirus tools can be suspicious** of any app that starts PowerShell scripts without showing a window. Desk Studio does that, because it is written in PowerShell and WPF. If your antivirus flags a release, please check the SHA-256 below, then report it so we can send the file to the vendor as a false positive.

## Check your download

Every release lists a SHA-256 fingerprint (the `SHA256SUMS.txt` file next to the installer). To check yours:

```powershell
Get-FileHash .\DeskStudio-Setup-1.0.0.exe -Algorithm SHA256
```

The hash must match the one on the release page. If it doesn't, don't run the file.

## What it does on your PC

| Area | What happens |
|---|---|
| **Administrator rights** | Never asked for. Everything is for your Windows user only. |
| **Install location** | `%LOCALAPPDATA%\Programs\Desk Studio` |
| **Your settings** | `%APPDATA%\Desk Studio` (settings, layouts, notes, to-do, dock pins, logs). Nothing is uploaded. |
| **Start at sign-in** | One scheduled task named "Desk Studio" that runs as you, not as an administrator. You can switch it off in the app (About) or delete it in Task Scheduler. |
| **Start menu and Settings > Apps** | A Start menu shortcut and an Uninstall entry under `HKCU\Software\Microsoft\Windows\CurrentVersion\Uninstall\DeskStudio`. |
| **Icon theme (optional)** | Per-user registry keys under `HKCU` for folders, drives, This PC, Recycle Bin and a few Windows-owned file types, plus the icon line in `desktop.ini` of six personal folders. The first time you apply it, every original value is saved in `icon-theme-backup.json`. **Restore** and **Uninstall** put them back. Icons of other apps are not touched. |
| **Taskbar (optional)** | Per-user taskbar options under `HKCU\...\Explorer\Advanced` and `...\Search` (alignment, size, search box, and so on). The look (clear, tinted, frosted, acrylic) is drawn by a small background part that you can stop at any time. Stopping it brings the normal taskbar back. |
| **Window effects (optional)** | Glass for chosen apps and window animations use standard Windows APIs, including out-of-context `SetWinEventHook` listeners that only watch which window is in front, shown or minimized. It does not inject code into other programs. |
| **Clipboard history (widget)** | Kept in memory only, never written to disk, and copies from password managers are skipped. Closing the widgets erases it. You can switch the widget off in the dashboard. |
| **Dynamic Island (optional)** | Reads what Windows already knows: the current media session (title, artist, cover, play and pause), the main volume, battery, whether the network is up, and *that* something was copied (never what). Its **Volume** screen lists the apps that are playing sound and lets you set each app's volume or mute it. For that it uses the local Windows Core Audio session interface (`IAudioSessionManager2`, the same one the Windows Volume Mixer uses) and the name and icon of each app's program file. It reads volume numbers only: it never records, hears or analyses sound, needs no administrator rights, sends nothing anywhere, and writes nothing to disk. You can switch the Volume screen off, or any other screen, in the dashboard (Style and island). |
| **Voice (Jarvis, optional)** | Uses the speech engine built into Windows. The microphone is only used if you switch listening on. |
| **Internet** | Only the weather widget, which asks [Open-Meteo](https://open-meteo.com) for the weather and for city search. It sends the city name you search for and the coordinates of the city you picked. No account, no tracking, no analytics, no crash reports. |
| **What it never does** | Install drivers, change the firewall or Windows Defender, run as administrator, upload your files or settings, or phone home. |
| **What it reads** | Basic system information for the widgets (processor name, memory and disk use, running processes, current wallpaper path) and the files you choose in the app, such as a wallpaper video or a logo. |

## How to remove it completely

Settings > Apps > Installed apps > Desk Studio > Uninstall. This stops every part, puts back the taskbar, animations, app glass and icon theme, removes the sign-in task, the shortcuts and the install folder. It asks before deleting your settings folder.

A running program cannot delete its own folder, so, like most installers, Uninstall first copies a small helper (a copy of `DeskStudio.exe`, about 36 KB) into `%TEMP%\DeskStudioUninstall-<random>` and runs it. When the uninstall has finished, the helper deletes the install folder. It deletes nothing if you cancel, if something fails, or if the folder is not a Desk Studio install. Windows clears the helper with your other temporary files.

## Found something wrong?

Please report it, privately for security problems. See [SECURITY.md](../SECURITY.md).
