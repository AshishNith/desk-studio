# Desk Studio: a free Windows 11 customizer

**Website and guides: <https://ashishnith.github.io/desk-studio/>**

Desk Studio is a free, open-source Windows 11 customizer. Customize your Windows desktop from one simple app: widgets, a clock, live wallpaper, an icon theme, a styled taskbar, a Dock, window animations, glass for app windows, a Jarvis-style HUD and a Dynamic Island. Each option has a live preview, and every change can be undone.

Free and open source (MIT). No account, no telemetry, no administrator rights.

> **Status: beta.** Built and tested on Windows 11. Windows 10 has not been tested yet.

## Install

1. Download `DeskStudio-Setup-<version>.exe` from the [Releases](../../releases) page.
2. Run it. If Windows says **"Windows protected your PC"**, click **More info**, then **Run anyway**. This warning appears for any download that is new or unsigned; see [docs/IS-IT-SAFE.md](docs/IS-IT-SAFE.md) for exactly what Desk Studio does and how to check the file's fingerprint.
3. Open **Desk Studio** from the Start menu.

Uninstall from Settings > Apps. That also puts back the taskbar, animations, app glass and your original icons.

## What's inside

| Page | What you can do |
|---|---|
| Home | Pick a look (Minimal, Glass, Jarvis) and switch each part on or off |
| Widgets and Clock | Weather, notes, to-do, focus timer, world clocks, countdown, clipboard, network; three clock styles |
| Wallpaper | Night Camp, Flow (five colour sets) or your own video |
| Icons | A folder icon theme in seven colours, fully restorable |
| Taskbar | Clear, tinted, frosted or acrylic; colours, strength, left or centre, search box, hide on maximize |
| Dock, Animations, App glass | A pinned-apps Dock, window open/minimize animations, Acrylic or Mica behind chosen apps |

## Build it yourself

You need Windows 10 or 11 with Windows PowerShell 5.1 (built in). The C# compiler (`csc.exe`) is part of the .NET Framework that ships with Windows.

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File build.ps1
```

This writes `dist\DeskStudio-Setup-<version>.exe` and `dist\SHA256SUMS.txt`. The same script runs in GitHub Actions for every release. Only program files go into the installer; see the checks at the end of `build.ps1`.

### Layout

| Path | What it is |
|---|---|
| `desk.ps1`, `DeskStudio.exe` (`launcher/`) | Starts, stops, installs and uninstalls everything |
| `studio.ps1`, `dashboard.ps1`, `*-page.ps1`, `theme-*.ps1` | The customizer window and the widgets |
| `desk-*.ps1` | One script per part: wallpaper, taskbar, Dock, animations, glass, Jarvis, Island |
| `island/`, `jarvis/`, `motion/`, `wallpaper/`, `icon-theme/` | The C# engines (compiled on first start and cached in `bin`) |
| `setup/Setup.cs` | The installer |
| `tools/` | Draws the app icon and wallpaper pictures |

## Contributing and reporting problems

Bug reports and ideas are welcome as issues. Security problems: see [SECURITY.md](SECURITY.md). An antivirus false alarm: see [docs/IS-IT-SAFE.md](docs/IS-IT-SAFE.md).

## License

[MIT](LICENSE). Outside services and components are listed in [THIRD-PARTY-NOTICES.md](THIRD-PARTY-NOTICES.md). Code-signing status: [CODE_SIGNING_POLICY.md](CODE_SIGNING_POLICY.md).
