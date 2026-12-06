# Launch posts and listings (drafts)

Text you paste yourself. Nothing here has been posted. Re-read each site's rules before you post, because self-promotion rules change and differ per community.

Facts used below (keep them true if you edit): free, MIT, Windows 11, per-user install, no admin rights, no account, no telemetry, installer not code-signed yet, beta, written in PowerShell + WPF with a small .NET launcher.

---

## 1. winget (Windows Package Manager)

Manifests for 1.0.1 are in `docs/winget/manifests/a/AshishNith/DeskStudio/1.0.1/` (version, installer, locale; schema 1.6.0). Silent install uses the installer's own `/silent /nolaunch` switches.

To submit:

1. Fork <https://github.com/microsoft/winget-pkgs>.
2. Copy the `AshishNith` folder from `docs/winget/manifests/a/` into `manifests/a/` of your fork (same path).
3. Optional check on Windows: `winget validate --manifest <folder>` and `winget install --manifest <folder>`.
4. Open a pull request. Title: `New package: AshishNith.DeskStudio version 1.0.1`.
5. Fix whatever the validation bot reports.

Expect friction: the winget pipeline scans every installer, and the file is currently not code-signed and has a few generic machine-learning detections on VirusTotal. A reviewer may ask for those to clear first. Submit after the antivirus follow-ups (see `FALSE-POSITIVE-REPORTS.md`) have had time to land, or after signing is in place.

For each new release, `wingetcreate update AshishNith.DeskStudio --version <x.y.z> --urls <release asset url> --submit` does the update.

---

## 2. AlternativeTo listing

Add at <https://alternativeto.net/software/new/> (free account needed).

- **Name:** Desk Studio
- **Website:** https://ashishnith.github.io/desk-studio/
- **Platform:** Windows
- **License:** Open Source (MIT), Free
- **Tagline (short):** Free, open-source Windows 11 customizer: widgets, live wallpaper, taskbar styles, Dock and Dynamic Island.
- **Description:**

  > Desk Studio is a free, open-source customizer for Windows 11. It brings desktop widgets, live wallpaper, transparent and acrylic taskbar styles, a macOS-style Dock and a Dynamic Island into one app, so you do not need a separate tool for each. It installs per user without administrator rights, has no account and no telemetry, and Uninstall puts back the Windows settings it changed. The project is in beta; source code and build instructions are on GitHub.

- **Tags:** customization, desktop widgets, live wallpaper, taskbar, dock, dynamic island, windows 11
- **Mark as an alternative to:** Rainmeter, TranslucentTB, Wallpaper Engine, RocketDock (add the ones you honestly think fit; the site compares it to Rainmeter on <https://ashishnith.github.io/desk-studio/rainmeter-alternative.html>).
- **Source code link:** https://github.com/AshishNith/desk-studio
- **Screenshots:** use the photos of the real app from the repository's `site/img/` and `assets/` folders. Upload your own screenshots of the running app if you have them; real ones convert better than mock-ups.

---

## 3. Reddit

Rules to respect before posting anything:

- Most customization communities limit self-promotion: read each sidebar and pinned rules, check whether a flair such as "Showcase", "Release" or "Tool" is required, and look at whether new accounts or links are restricted.
- Post a different, honest text per community; do not copy-paste the same post everywhere on the same day.
- Say you are the author. Answer questions in the comments. Do not ask for upvotes.
- Do not post in a community where it is not allowed. When unsure, message the moderators first.

Candidate communities (check each one's current rules): r/Windows11, r/Rainmeter (only if their rules allow alternatives), r/desktops or a Windows customization community, r/opensource, r/PowerShell (for the technical angle).

### Post A: showcase (customization communities)

Title: **I made a free, open-source Windows 11 customizer: widgets, live wallpaper, taskbar styles, a Dock and a Dynamic Island**

```
I have been building Desk Studio, a customizer for Windows 11 that puts the usual add-ons in one app: desktop widgets, live wallpaper, taskbar styles (clear, tinted, frosted, acrylic), a macOS-style Dock and a Dynamic Island.

What I cared about:
- Per-user install, no administrator rights, no drivers.
- No account, no telemetry. The only network use is an optional weather widget.
- Everything it changes in Windows is saved first, and Uninstall restores it.
- Free and MIT licensed.

It is a beta (1.0.1). The installer is not code-signed yet and a few antivirus engines flag it with generic machine-learning verdicts; I wrote down exactly what it does and does not do here: https://ashishnith.github.io/desk-studio/safe.html. I have sent false-positive reports and I am applying for free open-source code signing.

Site: https://ashishnith.github.io/desk-studio/
Source and releases: https://github.com/AshishNith/desk-studio

I would like feedback on what feels missing or broken, especially on different screen sizes and Windows 11 builds.
```

### Post B: technical (r/PowerShell or similar)

Title: **Desk Studio: a Windows 11 customizer written in PowerShell 5.1 + WPF with inline C#**

```
I built a desktop customizer (widgets, live wallpaper, taskbar styling, Dock, Dynamic Island) mostly in PowerShell 5.1 with WPF and a little inline C# for the native parts (window styling and similar). A small .NET launcher starts the scripts without a console window.

Some things that turned out to be interesting:
- Keeping WPF windows light enough to run all day.
- Saving and restoring every Windows setting the app touches so Uninstall is clean.
- The antivirus side: PowerShell + a hidden launcher + an unsigned installer looks like malware to some machine-learning engines, so I documented behavior and built the installer in public CI from the source.

Source (MIT): https://github.com/AshishNith/desk-studio
Overview: https://ashishnith.github.io/desk-studio/

Happy to answer questions about the approach or take criticism of the code.
```

### Post C: short, for r/opensource

Title: **Desk Studio: free, MIT-licensed Windows 11 customizer (beta), looking for contributors and testers**

```
Desk Studio combines desktop widgets, live wallpaper, taskbar styles, a Dock and a Dynamic Island in one free app for Windows 11. No account, no telemetry, per-user install, and the installer is built in public CI from the source.

It is in beta and I would like testers and contributors. Good first areas: new widgets, translations, themes, and testing on more Windows 11 builds.

https://github.com/AshishNith/desk-studio
```

---

## After posting

- Write the date, the link and the community next to each post in this file.
- Reply to comments within a day or two; early replies decide how long a post stays visible.
- If a post is removed, read the removal reason, do not repost it, and ask the moderators what would be acceptable.
