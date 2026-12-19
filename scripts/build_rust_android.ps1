# Build Rust native library (libmikromanager_core.so) for Android ABIs
# Prerequisites:
#   1. Install Rustup: winget install Rustlang.Rustup
#   2. rustup target add aarch64-linux-android armv7-linux-androideabi x86_64-linux-android
#   3. cargo install cargo-ndk

$ErrorActionPreference = "Stop"
$ndkDir = "$env:LOCALAPPDATA\Android\Sdk\ndk\28.2.13676358"
if (-not (Test-Path $ndkDir)) {
    Write-Error "Android NDK not found at $ndkDir"
    exit 1
}
$env:ANDROID_NDK_HOME = $ndkDir

Push-Location "$PSScriptRoot\..\rust\mikromanager_core"
try {
    cargo ndk -t arm64-v8a -t armeabi-v7a -t x86_64 -o "..\..\android\app\src\main\jniLibs" build --release
    Write-Host "Built libmikromanager_core.so successfully into android/app/src/main/jniLibs/" -ForegroundColor Green
} finally {
    Pop-Location
}
