# Releasing a version

Do these steps for **every** release. A new build is a new file to Windows and to antivirus vendors, so the antivirus steps are not optional.

## 1. Build

1. Change what you need in the source folder, test it on your PC.
2. Run `tools\export-public.ps1` there. It copies the program source into this repository and stops if anything personal is found.
3. Commit, then push a tag: `git tag v1.0.1; git push origin v1.0.1`. GitHub Actions builds the installer on a clean machine and creates the GitHub Release with `DeskStudio-Setup-1.0.1.exe` and `SHA256SUMS.txt`.
   - To build locally instead: `powershell -ExecutionPolicy Bypass -File build.ps1 -Version 1.0.1`.
4. If the Actions build fails on a step that needs a screen (the compiled-parts step in `build.ps1`), the installer still works; the parts are then compiled on the user's first start. Check the log either way.

## 2. Test the installer on a clean machine (not your own PC)

Use **Windows Sandbox** (Windows Pro/Enterprise: turn it on in "Windows features") or a virtual machine.

- [ ] Install runs without administrator rights; the app opens from the Start menu.
- [ ] Switch on each part (taskbar, Dock, animations, glass, wallpaper) and look at it.
- [ ] Reboot or sign out and in: the chosen parts start by themselves.
- [ ] **Uninstall**: taskbar, icons and animations are back to normal, the sign-in task is gone, the install folder is gone.
- [ ] Upgrade over the previous version keeps the settings.

## 3. Antivirus checks

1. **VirusTotal.** Upload the installer at <https://www.virustotal.com>. Write down the result. A few "generic" or "heuristic" hits from small engines are common for unsigned installers; a hit from a major engine means you must submit it (step 4).
2. **Microsoft Defender (most users have it).** Submit at <https://www.microsoft.com/en-us/wdsi/filesubmission> as **Software developer**, choose "Incorrectly detected as malware" if it was flagged, or "Not detected" otherwise, attach the installer, and write a short note that links to this repository and to `docs/IS-IT-SAFE.md`. Keep the submission ID.
3. **Any other vendor that flagged it.** Use that vendor's false-positive form. Include the SHA-256 and the repository link. Common ones: Avast/AVG, Kaspersky, ESET, Bitdefender, McAfee, Norton, Sophos, Malwarebytes, Trend Micro, Emsisoft.
4. **Wait, then check again.** Reviews often take a few days. Re-scan on VirusTotal before announcing the release.

## 4. Publish

- [ ] The release page shows the SHA-256 from `SHA256SUMS.txt`.
- [ ] Release notes say what changed and mention the SmartScreen "Run anyway" step if the file is still unsigned.
- [ ] The website's download button points to the release asset (HTTPS, same address every time).

## Things that help the file's reputation

- Keep the same file name pattern and the same download address.
- Don't re-upload a different file under an existing version number.
- Once code signing is approved (see [CODE_SIGNING_POLICY.md](../CODE_SIGNING_POLICY.md)), always sign with the same certificate.
