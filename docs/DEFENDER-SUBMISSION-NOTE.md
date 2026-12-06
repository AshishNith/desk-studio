# Microsoft Defender submission: text to paste

Form: <https://www.microsoft.com/en-us/wdsi/filesubmission>

Fill in the form like this:

- **Submitter type:** Software developer
- **File to submit:** `DeskStudio-Setup-1.0.0.exe`, downloaded from the GitHub release (SHA-256 below). Add the password-free file only; do not zip it.
- **What happened:** choose "Incorrectly detected as malware" if Defender flagged it. If Defender did not flag it and you only want it reviewed in advance, choose "Not detected" and say in the note that this is a pre-release review of a clean file.
- **Detection name:** copy it from the Windows Security notification or the protection history, if there was one. Leave it empty otherwise.
- **Additional information:** paste the note below.

## Note to paste

```
Desk Studio is a free, open-source (MIT) customizer for Windows 11 (widgets, live wallpaper, taskbar styling, Dock). This is its first public beta, 1.0.0.

File: DeskStudio-Setup-1.0.0.exe
SHA-256: c62d38c2b40fe51ad59d1510181d94930d9d0d4d656f9f6c57c9cf2450f82df4
Download: https://github.com/AshishNith/desk-studio/releases/tag/v1.0.0
Source code: https://github.com/AshishNith/desk-studio
The installer is built by GitHub Actions from that source (workflow "build"), so anyone can rebuild and compare.

Why it can look suspicious: the app is written in PowerShell and WPF, and it starts its own PowerShell scripts without showing a window. The installer is not code-signed yet (a free code-signing application for open-source projects is planned; see CODE_SIGNING_POLICY.md in the repository).

What it does and does not do is documented in https://github.com/AshishNith/desk-studio/blob/main/docs/IS-IT-SAFE.md and on https://ashishnith.github.io/desk-studio/safe.html. In short: no administrator rights, installs per user, no drivers, no changes to Windows Defender or the firewall, no telemetry, no code injection into other programs. Every change it makes to Windows settings is saved first and put back by "Uninstall".

Please review this file and, if it is clean, remove the detection or build its reputation. If you find a specific behavior that you consider malicious, tell me which one so I can fix it. Thank you.
```

## After you submit

- Keep the **submission ID** the site shows you, and write it in the release checklist in `docs/RELEASING.md` or the issue tracker.
- Reviews can take a few days. Re-check the file on <https://www.virustotal.com> afterwards.
- Do not upload a different file under the same version number.
