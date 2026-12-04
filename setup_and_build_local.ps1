$ErrorActionPreference = "Stop"

Write-Host "============================================"
Write-Host "  Zeit App - Local Android APK Builder"
Write-Host "============================================"

# 1. Verify Flutter is installed
$flutterCmd = Get-Command flutter -ErrorAction SilentlyContinue
if (-not $flutterCmd) {
    Write-Host ""
    Write-Host "[ERROR] Flutter SDK was not found in PATH." -ForegroundColor Red
    Write-Host "Install the prerequisites first:"
    Write-Host "  1. Flutter SDK:  winget install --id Google.Flutter -e"
    Write-Host "     (or extract Flutter to C:\src\flutter and add C:\src\flutter\bin to PATH)"
    Write-Host "  2. Android Studio (includes Android SDK + Java 17):"
    Write-Host "     winget install --id Google.AndroidStudio -e"
    Write-Host "  3. Then run: flutter doctor --android-licenses"
    exit 1
}

# 2. Generate Android platform folder if missing (mirrors .github/workflows/build_apk.yml)
if (-not (Test-Path "android")) {
    Write-Host "[1/4] Generating Android platform files..."
    flutter create . --org com.dr_mohamed_hamada --project-name zeit_app --platforms=android
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
} else {
    Write-Host "[1/4] android/ folder already exists, skipping flutter create."
}

# 3. Configure Arabic app label and permissions in AndroidManifest.xml
$manifestPath = "android\app\src\main\AndroidManifest.xml"
if (Test-Path $manifestPath) {
    Write-Host "[2/4] Configuring AndroidManifest.xml (app name & permissions)..."
    $txt = Get-Content -Path $manifestPath -Raw -Encoding UTF8
    $appNameAr = ([char]0x0632 + [char]0x064A + [char]0x062A)
    $txt = [regex]::Replace($txt, 'android:label="[^"]*"', "android:label=`"$appNameAr`"")

    $perms = @"
    <uses-permission android:name="android.permission.CAMERA" />
    <uses-permission android:name="android.permission.POST_NOTIFICATIONS" />
    <uses-permission android:name="android.permission.READ_EXTERNAL_STORAGE" />
    <uses-permission android:name="android.permission.WRITE_EXTERNAL_STORAGE" android:maxSdkVersion="29" />
"@

    if ($txt -notmatch 'android\.permission\.CAMERA') {
        $idx = $txt.IndexOf("<application")
        if ($idx -ge 0) {
            $txt = $txt.Insert($idx, $perms + "`r`n    ")
        }
    }

    $utf8NoBom = New-Object System.Text.UTF8Encoding($false)
    [System.IO.File]::WriteAllText((Resolve-Path $manifestPath), $txt, $utf8NoBom)
}

# 4. Install dependencies & build Release APK
Write-Host "[3/4] Running flutter pub get..."
flutter pub get
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

Write-Host "[4/4] Building Release APK (arm64 only, recent phones)..."
flutter build apk --release --target-platform android-arm64
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

Write-Host ""
Write-Host "[SUCCESS] APK built at: build\app\outputs\flutter-apk\app-release.apk" -ForegroundColor Green
