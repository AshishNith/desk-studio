# Code signing policy

> **Status: not signed yet.** Releases are currently unsigned, and Windows may show "Unknown publisher" and a SmartScreen warning. We are preparing an application to the [SignPath Foundation](https://signpath.org) for free code signing of open-source projects. This page describes how signing will work once it is approved. Do not treat anything below as active until this status line says so.
>
> **Before applying:** the repository must be public, and everyone listed below must have two-factor authentication on GitHub.

When active, the line to put on the website and the README is:

> Free code signing provided by [SignPath.io](https://signpath.io), certificate by [SignPath Foundation](https://signpath.org).

## What gets signed

Only artifacts built by this repository's GitHub Actions workflow (`.github/workflows/build.yml`) from the source in this repository: `DeskStudio-Setup-<version>.exe`. Nothing is signed from a developer's own PC, and no third-party binary is signed.

## Roles

| Role | Who |
|---|---|
| Authors and committers | [@AshishNith](https://github.com/AshishNith) |
| Reviewers | [@AshishNith](https://github.com/AshishNith) (add a second person when contributors join) |
| Approvers (release signing) | [@AshishNith](https://github.com/AshishNith) |

Everyone with access to the repository or to SignPath uses multi-factor authentication.

## How a release is signed

1. A version tag (for example `v1.0.1`) is pushed and the workflow builds the installer from the tagged source.
2. The built file is sent to SignPath for signing.
3. An approver confirms the release, then the signed installer and its SHA-256 file are attached to the GitHub Release.

## Privacy

Desk Studio does not collect, store or send personal data to the project's authors. It makes one kind of internet request: the weather widget asks open-meteo.com for the weather of the city you pick. See [docs/IS-IT-SAFE.md](docs/IS-IT-SAFE.md) for the full list of what the program does on your PC.

## Malware policy

This project contains no malware or potentially unwanted software. If an antivirus reports otherwise, please follow the steps in [SECURITY.md](SECURITY.md).
