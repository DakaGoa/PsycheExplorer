# Builds keyless release packages into dist\:
#   Windows installer + zip, Android APK zip, iOS Xcode-project zip.
# Usage (from the project root):  powershell -File tool\package_release.ps1
# Never pass API keys here: these files are published.
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
Set-Location $root
$version = ((Select-String pubspec.yaml -Pattern '^version:\s*([0-9.]+)').Matches[0].Groups[1].Value)
$dist = Join-Path $root 'dist'
# Earlier packages are kept (installers are never deleted); this run overwrites its own files.
New-Item -ItemType Directory $dist -Force | Out-Null
$stageRoot = Join-Path $dist 'stage'
if (Test-Path $stageRoot) { Remove-Item -Recurse -Force $stageRoot }  # temp copies only

# Zips are made with tar.exe: Compress-Archive on PowerShell 5.1 writes "\" paths that break on macOS.
# --- Windows: stage the Release folder plus the MSVC runtime (app-local) ---
$stage = Join-Path $dist 'stage\PsycheExplorer'
New-Item -ItemType Directory $stage -Force | Out-Null
Copy-Item build\windows\x64\runner\Release\* $stage -Recurse
foreach ($dll in 'msvcp140.dll', 'vcruntime140.dll', 'vcruntime140_1.dll') {
  Copy-Item "$env:WINDIR\System32\$dll" $stage
}
tar -a -cf "$dist\PsycheExplorer-$version-Windows-x64.zip" -C (Split-Path $stage) PsycheExplorer
& 'C:\Program Files\Inno Setup 7\ISCC.exe' /Qp "/DAppVersion=$version" "/DSourceDir=$stage" installer\PsycheExplorer.iss
if ($LASTEXITCODE -ne 0) { throw 'Inno Setup failed' }

# --- Android: all APKs + which-one-to-install note ---
$apk = Join-Path $dist 'stage\PsycheExplorer-Android'
New-Item -ItemType Directory $apk -Force | Out-Null
Copy-Item build\app\outputs\flutter-apk\app-arm64-v8a-release.apk "$apk\PsycheExplorer-$version-arm64.apk"
Copy-Item build\app\outputs\flutter-apk\app-armeabi-v7a-release.apk "$apk\PsycheExplorer-$version-armv7.apk"
Copy-Item build\app\outputs\flutter-apk\app-x86_64-release.apk "$apk\PsycheExplorer-$version-x86_64.apk"
Copy-Item build\app\outputs\flutter-apk\app-release.apk "$apk\PsycheExplorer-$version-universal.apk"
@"
PsycheExplorer $version for Android (7.0 or newer)

Which file to install:
  arm64      - almost every phone from the last ~7 years (start here)
  armv7      - older 32-bit phones
  x86_64     - emulators and Chromebooks
  universal  - works everywhere, larger download

Open the APK on your phone and allow installing from this source when asked.
"@ | Set-Content "$apk\INSTALL.txt" -Encoding utf8
tar -a -cf "$dist\PsycheExplorer-$version-Android.zip" -C (Split-Path $apk) PsycheExplorer-Android

# --- iOS: Apple's tools only run on macOS, so ship the Xcode-ready project ---
$ios = Join-Path $dist 'stage\PsycheExplorer-iOS'
New-Item -ItemType Directory $ios -Force | Out-Null
git archive --format=zip -o "$dist\stage\src.zip" HEAD
Expand-Archive "$dist\stage\src.zip" $ios
@"
PsycheExplorer $version for iOS / iPadOS

An installable iOS app must be built and signed on a Mac with Xcode.
This folder is the complete project, ready for that:

  1. Install Flutter (https://docs.flutter.dev/get-started/install/macos) and Xcode.
  2. In this folder run:  flutter pub get
  3. Open ios/Runner.xcworkspace in Xcode, choose your Apple team under
     Signing & Capabilities, connect your iPhone and press Run,
     or run:  flutter build ipa
"@ | Set-Content "$ios\BUILD-ON-MAC.txt" -Encoding utf8
tar -a -cf "$dist\PsycheExplorer-$version-iOS-Xcode-project.zip" -C (Split-Path $ios) PsycheExplorer-iOS

Remove-Item -Recurse -Force (Join-Path $dist 'stage')
Get-ChildItem $dist | Select-Object Name, @{n = 'MB'; e = { [math]::Round($_.Length / 1MB, 1) } }
