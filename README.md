# InvenTree 1.1.0 — Zebra TC51 / Android 6.0.1 compatibility build

Experimental build kit for the official MIT-licensed InvenTree mobile app. It is not a replacement app, a compiled APK, or a tested fork. It downloads the upstream release tag 1.1.0 (commit prefix 7c0d684) in CI. The upstream UI, branding, translations, business logic, native scanner code and server API remain untouched. No original app feature is intentionally disabled.

## Build on GitHub (no local Flutter installation)

1. Make a new GitHub repository, e.g. `inventree-tc51`, with a `main` branch (initializing with a README is fine).
2. Extract this ZIP. Copy **the contents** of the extracted folder into your local repository, including `.github` and `scripts`. Commit and push (or use GitHub's file editor to create the two files at their exact paths). Do not upload the ZIP itself as the only repository file.
3. Go to Actions > InvenTree 1.1.0 - Zebra Android 6 > Run workflow. A push to main changing either build file also triggers the build.
4. If successful, download `InvenTree-Zebra-Android6-APK` from the run's Artifacts section and extract the APK. The workflow checks min SDK = 23, official application ID, both ARM ABIs and APK signing before publishing it. These are build checks, not a physical-device compatibility test.
5. If unsuccessful, download `InvenTree-build-diagnostics` or copy the first actual error in the failed step. Do not force min SDK overrides in the merged manifest or ignore compile failures. Further dependency or framework compatibility changes may be necessary.

## Install on your Zebra

Enable USB debugging, attach the device, accept the prompt. In PowerShell:

```powershell
cd "$env:LOCALAPPDATA\Android\Sdk\platform-tools"
.\adb.exe devices
.\adb.exe shell getprop ro.build.version.sdk
.\adb.exe shell getprop ro.product.cpu.abilist
.\adb.exe install -r "C:\path\to\InvenTree-1.1.0-Zebra-Android6-test.apk"
.\adb.exe shell am start -n inventree.inventree_app/.MainActivity
```

Expected SDK: 23. If there is a signature mismatch, an existing installed app is signed with a different key. This kit uses a temporary test signing key generated on the runner; future test builds may also have different signatures. Back up any local app data before uninstalling anything. Do not uninstall a working installation just to test without a backup. A permanent private signing key should be configured for production updates.

## Zebra DataWedge

The official app already handles `inventree.inventree_app.SCAN` broadcasts and reads `com.symbol.datawedge.data_string`. First try its original automatic setup and select the intent wedge barcode mode in the app settings. Older DataWedge releases may not understand the original app's multi-plugin configuration command. If automatic setup does not work:

- Open DataWedge, create or edit an **InvenTree** profile; associate only `inventree.inventree_app` (all activities).
- Enable barcode input and the internal scanner; disable keystroke output in this profile to avoid duplicate scans.
- Enable Intent output. Intent action: `inventree.inventree_app.SCAN`. Intent category: leave empty. Intent delivery: Broadcast intent.
- Open InvenTree, connect to your server, open an actual barcode scan screen using intent wedge mode, then press a physical scan key.
- If available, use the built-in keyboard wedge mode as a fallback, enabling keystroke output with Enter and disabling intent output for that profile. Do not enable both at once.

Optional diagnostic (only while the original barcode scan screen is open):

```powershell
.\adb.exe shell am broadcast -a inventree.inventree_app.SCAN --es com.symbol.datawedge.data_string 1234567890128
.\adb.exe shell dumpsys package com.symbol.datawedge | Select-String versionName
```

A synthetic barcode tests the receiving path, not the physical scanner. Use a test barcode and a test server/stock record.

## Scope and limitations

- Flutter 3.32.8, minimum Android SDK 23; retain the upstream compile/target SDK 36. Java 17 and original Gradle configuration.
- Pin image_picker 1.2.1 rather than 1.2.2 (requires Flutter 3.35), plus pin mobile_scanner 7.2.0, flutter_secure_storage 10.3.1 and file_picker 11.0.2. The package resolver may need to select earlier transitive versions. The lockfile and patch are provided in diagnostics.
- No Flutter/Gradle toolchain or GitHub network access was available when preparing the kit; only the patch script and workflow structure were checked locally. A build may fail due to additional dependencies or newer Dart/Flutter APIs. No APK is included and no successful build or hardware test is claimed.
- Test login, stock lookup, physical scanning, create/adjust/count/transfer stock, camera photos, attachments, purchase/sales/build/transfer orders and other workflows with a non-production database first. Use a supported InvenTree server and HTTPS; do not disable certificate validation. Android 6 and the legacy Flutter toolchain are no longer maintained; prefer a restricted network and least-privilege app account.

## Sources
- https://github.com/inventree/inventree-app/releases/tag/1.1.0
- https://github.com/inventree/inventree-app/blob/1.1.0/pubspec.yaml
- https://github.com/inventree/inventree-app/pull/863
- https://flutter.dev/blog/whats-new-in-flutter-3-35
- https://techdocs.zebra.com/datawedge/8-0/guide/api/setconfig/

All original app source and licensing are obtained directly from the official repository at build time.
