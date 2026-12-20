# AppRetro

A TrollStore utility that lets you downgrade, upgrade, or reinstall arbitrary
past versions of your own App Store purchases directly on an iPhone or iPad.

Written in Swift / SwiftUI, packaged as a `.tipa` for sideloading via
[TrollStore](https://github.com/opa334/TrollStore).

> 💡 **Need TrollStore itself first?** For a fast, reliable, batch-capable
> way to install TrollStore on your devices, use my companion project
> [**TrollDeploy**](https://github.com/Evil0ctal/TrollDeploy).

---

## What it does

1. Lists every user app installed on the device via `LSApplicationWorkspace`
   and reads each app's `iTunesMetadata.plist` to find its currently-installed
   `external_identifier`.
2. Looks up the app on the iTunes Store (`itunes.apple.com/lookup`) to
   recover its `trackId` and native lookup metadata.
3. Queries a version-history service for the list of past
   `external_identifier` values for that `trackId`.
4. When the user picks a version, wraps the iTunes lookup result in an
   `SKUIItemOffer`, synthesises an `ASDPurchase`, sets `buyParameters`
   to target the chosen `appExtVrsId`, and calls
   `ASDPurchaseManager.startPurchase:withResultHandler:`.
5. The App Store returns a signed IPA for that specific version; iOS
   installs it in place of the current one.
6. Before each downgrade, a `DowngradeBackup` is stashed in `NSUserDefaults`
   so the previous version can be restored with one tap.

## Requirements

- **iOS 14 – 17** on an arm64 device (same range TrollStore supports)
- [**TrollStore**](https://github.com/opa334/TrollStore) installed on the
  device — this app uses private frameworks and needs TrollStore's
  `platform-application` entitlement injection
- To build locally: Xcode **15.x** (Xcode 16+ bumps the deployment target
  floor above iOS 14) and [XcodeGen](https://github.com/yonaskolb/XcodeGen)

## Build

### Preferred: GitHub Actions

The repo ships a `.github/workflows/build-tipa.yml` workflow that pins
Xcode 15.4 on a `macos-14` runner, so the deployment target stays at
iOS 14.0 regardless of your local Xcode version.

```bash
# Push a commit (or re-run the workflow), then fetch the artifact:
Scripts/pull-artifact.sh         # downloads the latest .tipa into ./build/
```

Tag a commit `vX.Y.Z` and the workflow also publishes a GitHub Release
with the attached `.tipa` and `SHA256SUMS.txt`.

### Local build (only on Xcode ≤ 15.x)

```bash
Scripts/bootstrap.sh      # installs XcodeGen if needed, generates .xcodeproj
Scripts/build_tipa.sh     # → build/AppRetro.tipa
```

Transfer `build/AppRetro.tipa` to the device (AirDrop, Files app, `scp` to
`/var/mobile/Media/`, etc.) and open it with TrollStore to install.

> **Xcode 16+/27 note**: later Xcode versions only accept
> `IPHONEOS_DEPLOYMENT_TARGET >= 15.0`. If that's all you have, either
> edit `project.yml` to set `IPHONEOS_DEPLOYMENT_TARGET: 15.0` or use the
> CI path above.

## Project layout

```
AppRetro/
├── App/                       # @main entry, Info.plist, bridging header
├── Core/
│   ├── PrivateAPIs/           # ObjC headers declaring the private classes
│   ├── Models/                # InstalledApp, ITunesApp, AppVersion, …
│   └── Services/              # Business logic (one service per responsibility)
└── Features/
    ├── AppList/               # Home screen (installed app grid + search)
    ├── Detail/                # Per-app detail + version picker
    ├── Account/               # Active Apple ID + backup list
    └── Settings/              # User options
```

The service layer uses protocol-based dependency injection; every service
has a `Servicing` protocol so previews and tests can swap in in-memory fakes.

## Notes

- You can only re-download versions of apps **you already own under the
  signed-in Apple ID**. The App Store server performs the entitlement
  check.
- Running this app requires TrollStore, which itself exploits a
  signature-verification bug. Keep that in mind for your threat model.
- The version-history endpoint is configurable in
  `VersionHistoryService.swift`; swap in a self-hosted alternative if
  needed.

## Related projects

- [**TrollDeploy**](https://github.com/Evil0ctal/TrollDeploy) — companion
  tooling for installing TrollStore itself at scale (my other project).
- [**TrollStore**](https://github.com/opa334/TrollStore) — the signature
  bypass that makes this app's entitlements honor at runtime.
- [**MuffinStore**](https://github.com/mineek/MuffinStore) — another
  open-source App Store version manager; good prior art for the StoreKit
  purchase flow.

## License

Licensed under the [Apache License, Version 2.0](./LICENSE). You may use,
modify, and redistribute this project under its terms.

## Attribution

© [Evil0ctal](https://github.com/Evil0ctal).
