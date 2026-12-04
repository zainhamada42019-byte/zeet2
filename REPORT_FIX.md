# Report save fix — Zeit app

## The bug
When you made a report (PDF / HTML / CSV) and tapped "حفظ وتصدير", no
save-file option appeared, and nothing happened at all.

## Root cause (found in the code you sent)
`lib/services/report_service.dart` used `FilePicker.platform.saveFile()`
(file_picker 8.3.7). On Android that call goes through
`ACTION_CREATE_DOCUMENT`, and in this app it never surfaced a save dialog —
it returned `null` with no error.

Two things made it look like "no save option":
1. The save dialog never appeared on Android.
2. `home_screen.dart` only showed a message when `savedPath != null`.
   A `null` result (cancelled *or* failed picker) was silently ignored,
   so the dialog just closed and nothing happened.
3. The old helper only wrote the bytes itself on Windows/macOS/Linux
   (`_saveFileBytes`), so even a path returned on mobile would not
   have been a real save.

I verified this against the file_picker 8.3.7 Android source
(`FilePickerDelegate.saveFile` / `FilePickerPlugin`): the Dart side passes
`FileType.custom` + `allowedExtensions: ['pdf'|'csv'|'html']`, the native
side launches `ACTION_CREATE_DOCUMENT` with `setType("*/*")` +
`EXTRA_MIME_TYPES`, and a cancelled / no-activity result just returns
`null` to Dart.

## The fix (no new package — share_plus + path_provider were already in pubspec.yaml)
New file: `lib/services/file_save_service.dart`
- **Android / iOS:** write the report bytes to a temp file with
  `path_provider` (`getTemporaryDirectory()`), then open the native
  share sheet with `Share.shareXFiles()` (share_plus 10.1.4).
  The share sheet **always** appears, and it contains the real save
  options: **"Save to Files" / "حفظ في الملفات"**, Google Drive,
  WhatsApp, Gmail, ...
- **Desktop:** keep the old `FilePicker.saveFile()` dialog, because it
  works there.

Changed:
- `lib/services/report_service.dart` — report export (PDF/HTML/CSV) now
  goes through `FileSaveService`, with the correct MIME type
  (`application/pdf`, `text/csv`, `text/html`). The old
  `_saveFileBytes` / direct `FilePicker.saveFile` code is gone.
- `lib/services/backup_service.dart` — the backup export had the exact
  same bug (`FilePicker.saveFile`), so it uses `FileSaveService` too.
  Restoring a backup still uses `FilePicker.pickFiles`, because picking
  works on Android.
- `lib/screens/home_screen.dart` — the report dialog now says
  "مشاركة / حفظ عبر قائمة المشاركة" instead of "اختيار مكان الحفظ في
  الجهاز", and the HTML/CSV note says to pick "حفظ في الملفات" or Drive
  from the share sheet. If the user cancels, it now shows
  "لم يتم حفظ التقرير — تم إلغاء الحفظ" instead of showing nothing.

## How to use it (after rebuilding)
1. Rebuild the APK (see below).
2. In the app: Report → choose format → "حفظ وتصدير".
3. A share sheet opens. Tap **Files / حفظ في الملفات** (or Drive) and
   choose the folder — that is where the file is saved.
   You can also send it straight to WhatsApp / Gmail from the same sheet.

## How to rebuild the APK on your PC
Double-click `Build_Local_APK.bat`, or in PowerShell in this folder:
```powershell
flutter pub get
flutter build apk --release
```
The APK will be at `build\app\outputs\flutter-apk\app-release.apk`.
No `pubspec.yaml` change was needed, so `flutter pub get` should work
offline from your existing pub cache.

## What I could NOT verify here
I do not have Flutter / Android SDK on this machine, so I could not run
`flutter analyze` or build the APK here. I checked the fix by hand
against the actual APIs in your locked versions:
- `Share.shareXFiles()` returns `Future<ShareResult>` in share_plus 10.1.4
- `ShareResultStatus.dismissed` exists in share_plus_platform_interface 5.0.2
- `XFile(path, mimeType: ..., name: ...)` exists in cross_file 0.3.5+5
- `getTemporaryDirectory()` exists in path_provider 2.1.6

Please build it and try one PDF report — if the share sheet still does
not appear, tell me the exact Android version / phone model and the
message shown, and I will look at the next layer (e.g. the
`Printing.convertHtml` step for PDF).

## Small APK — recent phones only (added 2026-12-04)
- `android/app/build.gradle.kts`: `minSdk = 26` (Android 8.0+) and
  `ndk { abiFilters += "arm64-v8a" }` — only 64-bit ARM native libraries
  are bundled. A normal universal APK bundles the Flutter engine / ML Kit
  native code 3x (armeabi-v7a + arm64-v8a + x86_64).
- Workflow (`.github/workflows/build_apk.yml`) and
  `setup_and_build_local.ps1` now build with:
  `flutter build apk --release --target-platform android-arm64`
- Result: one small `app-release.apk`, for recent 64-bit phones only.
  It will NOT install on old 32-bit phones or Android 7 and below.
  To support old phones again, remove the `abiFilters` block, set
  `minSdk` back to `flutter.minSdkVersion`, and build with
  `flutter build apk --release --split-per-abi` instead.
