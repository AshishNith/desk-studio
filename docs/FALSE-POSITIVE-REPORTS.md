# Antivirus false-positive reports: v1.0.0

VirusTotal scan of `DeskStudio-Setup-1.0.0.exe` (SHA-256 `c62d38c2b40fe51ad59d1510181d94930d9d0d4d656f9f6c57c9cf2450f82df4`): 8 of 68 engines flag it, all with generic machine-learning or heuristic verdicts and none with a named malware family. Microsoft, Kaspersky, ESET, Avast, AVG, BitDefender, McAfee, Sophos, Symantec and Trend Micro report it clean.

Report: <https://www.virustotal.com/gui/file/c62d38c2b40fe51ad59d1510181d94930d9d0d4d656f9f6c57c9cf2450f82df4>

Contacts below are the vendor contacts published by VirusTotal (<https://docs.virustotal.com/docs/false-positive-contacts>). Vendors often ignore reports with no file attached, so attach the installer (or send the link to the GitHub release asset) and keep the message short and factual.

> **For a newer version** (for example 1.0.1): scan it on VirusTotal first, then replace the file name, the SHA-256, the release link and the VirusTotal link in the text below.

| Vendor | Verdict on VirusTotal | Where to send it |
|---|---|---|
| CrowdStrike Falcon | Win/malicious_confidence_70% | email `VTscanner@crowdstrike.com` |
| SentinelOne (Static ML) | Static AI - Suspicious PE | email `report@sentinelone.com` |
| Malwarebytes | MachineLearning/Anomalous.100% | post in <https://forums.malwarebytes.com/forum/122-false-positives/> (free forum account needed) |
| Elastic | Malicious (high Confidence) | <https://discuss.elastic.co/t/submitting-false-positives/232322> has the link to the False Positive Submission Form; use the form, forum posts are not official support. Reviews are batched, expect weeks. |
| Bkav Pro | W32.Malware.68A97C39 | email `fpreport@bkav.com` |
| Arctic Wolf (Aurora) | Unsafe | email `virustotal@arcticwolf.com` |
| SecureAge | Malicious | contact form <https://www.secureage.com/contact-us> |
| Trapmine | Suspicious.low.ml.score | email `fp@trapmine.com` |

## Text to send (email or form)

Subject: **False positive: DeskStudio-Setup-1.0.0.exe (open-source Windows customizer)**

```
Hello,

Your engine flags a file from our open-source project as malicious. We believe this is a false positive and ask you to review it.

Product: Desk Studio, a free customizer for Windows 11 (widgets, live wallpaper, taskbar styling, Dock). MIT licensed.
File: DeskStudio-Setup-1.0.0.exe (1,418,752 bytes)
SHA-256: c62d38c2b40fe51ad59d1510181d94930d9d0d4d656f9f6c57c9cf2450f82df4
Your detection on VirusTotal: <PASTE THE VERDICT FROM THE TABLE ABOVE>
VirusTotal report: https://www.virustotal.com/gui/file/c62d38c2b40fe51ad59d1510181d94930d9d0d4d656f9f6c57c9cf2450f82df4
Download: https://github.com/AshishNith/desk-studio/releases/download/v1.0.0/DeskStudio-Setup-1.0.0.exe
Source code: https://github.com/AshishNith/desk-studio
Build: the installer is built from that source by a public GitHub Actions workflow ("build"), so the build can be reproduced and compared.

Why a model may find it suspicious: the application is written in PowerShell and WPF (a small .NET launcher plus scripts), the installer is not code-signed yet, and the app starts its own PowerShell scripts without a console window. That is typical for this kind of tool but also looks like some malware.

What it does and does not do, in detail: https://github.com/AshishNith/desk-studio/blob/main/docs/IS-IT-SAFE.md and https://ashishnith.github.io/desk-studio/safe.html. In short: installs per user without administrator rights, no drivers, no changes to the firewall or to Windows Defender, no telemetry or network use except an optional weather lookup, no injection into other processes, and every change it makes to Windows settings is saved first and restored by Uninstall.

Please review the file and, if you agree it is clean, correct the detection or add the file to your clean set. If you see a specific behavior you consider malicious, please tell us which one so we can change it. We will also sign future releases as soon as our free open-source code-signing application is approved.

Thank you,
The Desk Studio project
https://github.com/AshishNith/desk-studio/issues
```

Reply-to: use an address you are comfortable sharing publicly, or the GitHub issue tracker if the form allows a link instead of an email.

## Malwarebytes forum post (different format)

Title: `False positive: DeskStudio-Setup-1.0.0.exe (MachineLearning/Anomalous.100%)`

Use the text above, plus the detection name, and attach the installer in the forum's upload field if it asks for one. Their false-positives section expects the file's SHA-256, where it was downloaded from and what the program does.

## Log

- 2026-12-06: emailed CrowdStrike, SentinelOne, Bkav, Arctic Wolf and Trapmine (no ticket IDs yet). Still to do by hand: Malwarebytes forum, Elastic form, SecureAge contact form.
- 2026-12-06: Arctic Wolf replied with an automatic message asking for the developer name and a contact email; resubmitted with both. SentinelOne's address rejected the mail (policy bounce), so it needs another route.

## After sending

- Note the date and any ticket or submission ID next to each vendor in this file.
- Re-scan on VirusTotal after a few days (use the **Reanalyze** button) and update the table.
- Do not upload a different file under the same version number; send a new version number instead.
- Do not reply to or reuse the text for vendors that did not flag the file.
