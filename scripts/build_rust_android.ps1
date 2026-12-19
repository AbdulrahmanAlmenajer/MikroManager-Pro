$ErrorActionPreference = "Stop"
$env:PATH = "$env:USERPROFILE\.cargo\bin;$env:PATH"

$root = Split-Path -Parent $PSScriptRoot
$rustDir = Join-Path $root "rust\mikromanager_core"
$jniDir = Join-Path $root "android\app\src\main\jniLibs"

$targets = @(
    @{ Triple = "aarch64-linux-android"; Abi = "arm64-v8a" },
    @{ Triple = "armv7-linux-androideabi"; Abi = "armeabi-v7a" },
    @{ Triple = "x86_64-linux-android"; Abi = "x86_64" }
)

Push-Location $rustDir
try {
    foreach ($t in $targets) {
        Write-Host "Building Rust core for $($t.Triple) ($($t.Abi))..."
        cargo build --release --target $t.Triple
        if ($LASTEXITCODE -ne 0) {
            throw "cargo build failed for $($t.Triple)"
        }
        $src = Join-Path $rustDir "target\$($t.Triple)\release\libmikromanager_core.so"
        $dstDir = Join-Path $jniDir $t.Abi
        New-Item -ItemType Directory -Path $dstDir -Force | Out-Null
        Copy-Item $src (Join-Path $dstDir "libmikromanager_core.so") -Force
    }
} finally {
    Pop-Location
}

Write-Host "Built all 3 Android libmikromanager_core.so libraries cleanly!"
Get-ChildItem -Path $jniDir -Recurse -Filter "libmikromanager_core.so" | Select-Object FullName, Length, LastWriteTime
