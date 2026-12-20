<p align="center">
  <img src="AppRetro/Resources/Assets.xcassets/AppIcon.appiconset/icon.png" width="120" alt="AppRetro icon">
</p>

<h1 align="center">AppRetro</h1>

<p align="center">
  Reinstall, downgrade, or pin any past version of your own App Store apps —
  on-device, through Apple's own download pipeline.
</p>

<p align="center">
  <a href="https://github.com/Evil0ctal/AppRetro/releases/latest"><img src="https://img.shields.io/github/v/release/Evil0ctal/AppRetro?sort=semver" alt="Release"></a>
  <img src="https://img.shields.io/badge/platform-iOS%2015--17-blue" alt="Platform">
  <img src="https://img.shields.io/badge/requires-TrollStore-orange" alt="TrollStore">
  <a href="./LICENSE"><img src="https://img.shields.io/github/license/Evil0ctal/AppRetro" alt="License"></a>
</p>

A TrollStore utility, written in Swift / SwiftUI and packaged as a `.tipa`,
that lets you downgrade, upgrade, or reinstall arbitrary past versions of
your own App Store purchases directly on an iPhone or iPad — with **no
password prompt and no "Install" confirmation sheet**, because it drives
Apple's own `ASDPurchaseManager` pipeline. The reinstalled app stays a
genuine App Store copy (FairPlay-encrypted, Apple-signed — no decryption,
no re-signing).

> 💡 **Need TrollStore itself first?** For a fast, reliable, batch-capable
> way to install TrollStore on your devices, use my companion project
> [**TrollDeploy**](https://github.com/Evil0ctal/TrollDeploy).

---

## Features

- **Silent reinstall & downgrade** — re-download any version you own through
  Apple's App Store pipeline. No password, no Install sheet; the download
  runs in the background and the app returns to the Home Screen.
- **Reinstall current version** — one tap reinstalls the exact installed
  build (fresh install, same App Store source) for a clean re-provision
  without changing version.
- **Full version history** — pick any past version by its
  `external_identifier`.
- **One-tap revert** — an optional local backup of the pre-downgrade version
  lets you roll back from the Backups screen.
- **Keeps App Store provenance** — the installed app stays FairPlay-encrypted
  and Apple-signed (no decryption / dumping), so it still presents as an App
  Store download.
- **Headless automation** — drive reinstalls from a script or a daemon via a
  URL scheme or a command file (see [Automation](#automation)).
- **In-app update check** — Settings → About checks GitHub Releases for a
  newer build.

## How it works

1. Lists every user app via `LSApplicationWorkspace` and reads each app's
   `iTunesMetadata.plist` for its currently-installed `external_identifier`.
2. Looks the app up on the iTunes Store (`itunes.apple.com/lookup`) to
   recover its `trackId` and native metadata.
3. Queries a version-history service for the list of past
   `external_identifier` values for that `trackId`.
4. When you pick a version, synthesises an `ASDPurchase` (AppStoreDaemon),
   points `buyParameters` at the chosen `appExtVrsId`, flags it as a silent
   re-download (`isRedownload=1`, `createsJobs=1`), and submits it via
   `ASDPurchaseManager.startPurchase:withResultHandler:`.
5. `appstored` downloads that exact version and installs it in place — the
   app stays a genuine, FairPlay-encrypted App Store copy.
6. Before each downgrade an optional `DowngradeBackup` is stashed so the
   previous version can be restored with one tap.

## Automation

AppRetro exposes two headless entry points; both run the same
reinstall / downgrade. `version` is optional — omit it (or use
`latest` / `current` / `0`) to reinstall the **currently-installed** version
(a clean reinstall: new install UUID, App Store source kept), or pass a
specific `external_identifier` to pin a past version.

### 1. URL scheme (deeplink)

```
appretro://reinstall?bundle=<bundle-id>&version=<latest|external_identifier>
```

iOS shows its own **"Open in AppRetro?"** confirmation before opening the
app — that prompt is the consent gate, so this entry is for manual or
internal triggering (Safari, the Shortcuts app, another app's `openURL`, or
`uiopen` on a jailbroken device):

```bash
uiopen "appretro://reinstall?bundle=com.example.app&version=latest"
```

### 2. Command file (modal-free)

Write a JSON command, then launch AppRetro with no URL (so there is no
confirmation dialog). On launch, or when it comes back to the foreground, it
reads and consumes the command, runs it, writes the outcome, and returns to
the Home Screen while the download proceeds in the background. This is the
path for unattended automation (a daemon, a test harness, a device-automation
host):

```bash
echo '{"bundle":"com.example.app","version":"latest"}' > /var/tmp/appretro_command.json
# then launch org.evil0ctal.appretro by any means that is NOT a URL scheme
# (so no "Open in?" modal) — e.g. your automation host's launch-app call.
```

**Parameters**

| Field     | Required | Meaning |
|-----------|----------|---------|
| `bundle`  | yes      | Target app's bundle identifier, e.g. `com.example.app`. |
| `version` | no       | `latest` / `current` / `0` / absent → reinstall the installed version. A positive integer → that version's `external_identifier` (`appExtVrsId`). Any other string, such as `9.58` → the version with that version string. In the command file it may be a JSON string or number. |

**One reinstall at a time**

- A command file written while a reinstall is running stays on disk and runs
  as soon as the current one finishes.
- A deeplink that arrives while a reinstall is running is not queued: it gets
  an `"ok": false` result with the message `busy: another reinstall is running`.
- AppRetro returns to the Home Screen only if it stayed in the foreground for
  the whole run. If it is moved to the background mid-run, it finishes the run
  there (the result is still written) and leaves the screen alone.

**Result** — written to `/var/tmp/appretro_last_result.json`:

```json
{
  "ok": true,
  "message": "purchase dispatched",
  "source": "file",
  "bundle": "com.example.app",
  "version": "latest",
  "trackId": 1234567890,
  "externalIdentifier": 987654321,
  "startedAt": "2026-12-20T12:00:00Z",
  "finishedAt": "2026-12-20T12:00:01Z"
}
```

Poll that file for `"ok": true` to confirm the purchase was dispatched; the
download then runs in the background via `appstored` (watch the Home Screen
icon for its progress ring). On failure `"ok"` is `false` and `message` says
why, for example `missing bundle`, `invalid command file: expected a JSON
object`, or the busy message above. A marker at
`/var/tmp/appretro_task_marker.txt` is written on every launch and foreground,
which is handy for confirming the hook fired and `/var/tmp` is writable.

## Requirements

- **iOS 15 – 17** on an arm64 device
- [**TrollStore**](https://github.com/opa334/TrollStore) — AppRetro uses
  private frameworks and needs TrollStore's `platform-application`
  entitlement injection
- For local builds: Xcode 15+,
  [XcodeGen](https://github.com/yonaskolb/XcodeGen) and
  [`ldid`](https://github.com/ProcursusTeam/ldid) (`brew install xcodegen ldid`)

## Install

Download `AppRetro-<version>.tipa` from the
[latest release](https://github.com/Evil0ctal/AppRetro/releases/latest) and
open it with TrollStore. Or build it yourself:

```bash
Scripts/bootstrap.sh      # installs XcodeGen if needed, generates .xcodeproj
Scripts/build_tipa.sh     # → build/AppRetro.tipa
```

### GitHub Actions

The repo ships `.github/workflows/build-tipa.yml`, which runs the same build
on `macos-latest` and uploads the `.tipa` as an artifact for every push. Tag
a commit `vX.Y.Z` and it also publishes a GitHub Release with the attached
`.tipa` and `SHA256SUMS.txt`.

```bash
Scripts/pull-artifact.sh   # fetch the latest CI-built .tipa into ./build/
```

## Project layout

```
AppRetro/
├── App/                       # @main entry, Info.plist, bridging header
├── Core/
│   ├── PrivateAPIs/           # ObjC headers declaring the private classes
│   ├── Models/                # InstalledApp, ITunesApp, AppVersion, …
│   └── Services/              # Business logic (one service per responsibility)
└── Features/
    ├── AppList/               # Home screen (installed app list + search)
    ├── Detail/                # Per-app detail + version picker
    ├── Account/               # Active Apple ID + backup list
    └── Settings/              # Options + update check
```

The service layer uses protocol-based dependency injection; every service
has a protocol so previews and tests can swap in in-memory fakes.

## Notes

- You can only re-download versions of apps **you already own under the
  signed-in Apple ID** — the App Store server enforces the entitlement check.
- Running AppRetro requires TrollStore, which itself relies on a
  signature-verification bug; keep that in mind for your threat model.
- The version-history endpoint is configurable in
  `VersionHistoryService.swift`; swap in a self-hosted alternative if needed.

## Related projects

- [**TrollDeploy**](https://github.com/Evil0ctal/TrollDeploy) — companion
  tooling for installing TrollStore itself at scale.
- [**TrollStore**](https://github.com/opa334/TrollStore) — the signature
  bypass that makes AppRetro's entitlements honoured at runtime.

## License

Licensed under the [Apache License, Version 2.0](./LICENSE). You may use,
modify, and redistribute this project under its terms.

## Attribution

© [Evil0ctal](https://github.com/Evil0ctal).
