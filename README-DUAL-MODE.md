# InvenTree TC51 — dual-mode experimental build

Based on the original InvenTree mobile release 1.1.0 (commit prefix 7c0d684), with the previously working Android 6 compatibility patches (Flutter 3.32.8, API 23, ARM32/ARM64). No external server is required for the new standalone inventory screens. The existing server-mode screens, APIs and original server features are retained; the standalone screens are newly written, not the original screens backed by a full InvenTree server. Uses the existing Sembast local database dependency rather than adding a new SQLite native plugin.

## Install the build kit in GitHub

1. Extract the ZIP. In your existing `GTnik3005/inventree-tc51` repository, upload the contents of `offline/`, `test/`, `scripts/`, and `.github/workflows/` to the same paths in the repository. Do not upload just the ZIP. Keep your existing `.github/workflows/build-zebra.yml` unchanged. The included `scripts/patch_android6.py` is the original compatibility script.
2. If GitHub's web upload does not show the hidden `.github` folder, open **Add file > Create new file**, type `.github/workflows/build-dual-mode.yml` as the path, and paste the complete file contents. The `offline` folder must be at the repository root, not inside `scripts`.
3. Go to Actions > **InvenTree Dual Mode - Zebra Android 6** > Run workflow. The new workflow is manual only. It will download upstream, apply the known fixes, install the new module, run offline database tests, build an APK and check minSdk/ABI/signature and artifact upload.
4. Download `InvenTree-DualMode-APK` and extract `InvenTree-DualMode-Zebra-Android6-test.apk`. On failure download `InvenTree-DualMode-diagnostics`.

## Install (Windows CMD)

```
cd /d "%LOCALAPPDATA%\Android\Sdk\platform-tools"
adb devices
adb install -r "C:\path\to\InvenTree-DualMode-Zebra-Android6-test.apk"
adb shell monkey -p inventree.inventree_app.dualtest -c android.intent.category.LAUNCHER 1
```

This APK uses a **separate package ID** `inventree.inventree_app.dualtest` and label **InvenTree Dual Test**, so the original working installation and its private database are not replaced. It is a test app signed with the CI runner's debug key. Subsequent CI builds may have different signing keys and cannot necessarily update in place. Do not uninstall either app with valuable data. Export and copy an offline backup to another device before changing builds. Set up a persistent signing key before real deployment. Server profiles in the separate install must be configured anew.

## DataWedge (one-time, separate profile)

Create `InvenTree Dual Test` profile, associated app `inventree.inventree_app.dualtest`, all activities (*). Barcode input on, internal scanner/auto, keystroke output off, intent output on, action `inventree.inventree_app.SCAN`, category empty, broadcast intent. Keep the existing app's profile unchanged. Automatic profile configuration is deliberately suppressed in this test build to avoid overwriting the old profile. Set InvenTree's Scanner Input to Intent Wedge to use its original scan dialog. The standalone product list also listens for DataWedge broadcasts directly; it stops handling them when other routes are open. The original global server scanner is suppressed while standalone mode is open, to avoid sending local barcodes to the server.

## Using the application

- Tap **Standalone inventory** on the unconnected home screen or in the navigation drawer, with or without a server configured. The Back button exits local mode to the regular app. Server profiles and local inventory are independent; switching does not copy or synchronize data.
- Physical scan on the local product list: known barcode opens the corresponding product; unknown barcode offers to create it. Use Scan or New product to create a record manually. Scanner settings must be correct for the explicit Scan screen.
- Edit name, barcode, category, supplier text, expiry date, low stock threshold, notes, image. Quantities are whole units. Each product can have stock in several named locations. Use Receive, Remove, Count or Transfer to adjust inventory, with an atomic movement history and protection against negative balances. Product metadata is editable; product deletion is deliberately not included in this trial to preserve history.
- Categories, suppliers and locations in this version are text fields, not complete relational InvenTree models. Expiry is per product, not per lot. No advanced BOM/manufacturing, purchase or sales orders, serial/batch management, multi-user roles, sync, automated external backup, automatic startup mode preference or CSV import in standalone mode. They require a separate implementation. The original server mode remains available for advanced features.
- Menu > Export backup saves JSON (including photos and movement history). Menu > Export CSV exports stock balances. Copy backups to your PC or SD card. Restore replaces local products/history only after validation and confirmation. Backup is unencrypted; store securely. Restore file size is limited to 32 MB in this trial. Photos are limited to 250 KB each. Use a small test inventory first. CSV barcode values may need Excel's text import format to preserve leading zeroes.

## Acceptance test (use sample data, not live stock)

1. Verify original app still opens. Launch new test app, turn off Wi-Fi and mobile data, and select Standalone inventory without logging in.
2. Scan an unknown barcode, create a sample product, set a threshold, and take a photo. Return to local list and scan the same barcode; it should open that product, without a network request from the local scan handler.
3. Receive 10 in Shop; transfer 4 to Shelf; remove 1 from Shelf; count Shop to 5. Expect Shop=5, Shelf=3, total=8, four movement records. Try to remove 10 from Shelf; it should fail with no new movement.
4. Force-stop the trial app and reopen in airplane mode; verify quantities, image and history persist. Export JSON and CSV to user-accessible storage, copy them to a PC and check the files. Restore the JSON after adding a test movement; verify the original quantities/history return.
5. Turn Wi-Fi on, exit standalone mode, connect to the demo server and verify original server-mode screens and scanner. Return to standalone and check local records are unchanged.

## Validation and limitations

Python patch scripts and workflow YAML/bash syntax were checked locally; the patch script was exercised against a fixture using the expected anchors. Flutter/Dart, Android build tools and direct GitHub clone access were unavailable in the preparation environment. The Dart tests are included but have not yet executed here. The APK has not been built or tested on a device. This is a source/build kit, not a production-ready standalone application and not full feature parity. Use a test device/data first.

Upstream: https://github.com/inventree/inventree-app/tree/1.1.0 (MIT). This kit downloads the original app, retaining its license and source notices; it does not redistribute the upstream repository itself.
