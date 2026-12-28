<#
.SYNOPSIS
    Fast local Android Release APK builder (and optional ADB installer) for DictBund.

.EXAMPLE
    .\tool\build_android.ps1
    Build arm64 Release APK (about a minute after the first build).

.EXAMPLE
    .\tool\build_android.ps1 -Install
    Build arm64 Release APK and overwrite-install onto the connected Android device via ADB.

.EXAMPLE
    .\tool\build_android.ps1 -Open
    Build arm64 Release APK and reveal it in File Explorer.
#>
[CmdletBinding()]
param(
    [Alias('i')]
    [switch]$Install,

    [Alias('o')]
    [switch]$Open,

    [switch]$AllAbi,

    [switch]$Clean,

    [string]$Device
)

$ErrorActionPreference = 'Stop'

$repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$flutter  = 'D:\soft\flutter\bin\flutter.bat'
$adb      = 'D:\soft\android-sdk\platform-tools\adb.exe'

# Ensure local D:\soft Android toolchain is active regardless of shell session
$env:JAVA_HOME        = 'D:\soft\jdk-17'
$env:ANDROID_HOME     = 'D:\soft\android-sdk'
$env:ANDROID_SDK_ROOT = 'D:\soft\android-sdk'
$env:GRADLE_USER_HOME = 'D:\soft\gradle-cache'
$env:PATH             = "D:\soft\jdk-17\bin;D:\soft\android-sdk\platform-tools;D:\soft\flutter\bin;$env:PATH"

# Load local signing credentials if present (gitignored)
$signingFile = Join-Path $repoRoot 'android\signing.local.ps1'
if (Test-Path $signingFile) {
    . $signingFile
}

$hasReleaseKey = -not [string]::IsNullOrWhiteSpace($env:ANDROID_KEYSTORE_PATH) -and (Test-Path $env:ANDROID_KEYSTORE_PATH)
if ($hasReleaseKey) {
    Write-Host "[Sign] Using release keystore: $($env:ANDROID_KEYSTORE_PATH) (alias: $($env:ANDROID_KEY_ALIAS))" -ForegroundColor Green
} else {
    Write-Host "[Sign] No release keystore configured -> using debug signature." -ForegroundColor Yellow
    Write-Host "       To overwrite GitHub Actions APKs without uninstalling, fill in: android\signing.local.ps1" -ForegroundColor DarkYellow
}

Push-Location $repoRoot
try {
    if ($Clean) {
        Write-Host "[Clean] Running flutter clean..." -ForegroundColor Cyan
        & $flutter clean
        if ($LASTEXITCODE -ne 0) { throw "flutter clean failed ($LASTEXITCODE)" }
    }

    $buildArgs = @('build', 'apk', '--release')
    if (-not $AllAbi) {
        $buildArgs += @('--target-platform', 'android-arm64')
    }

    Write-Host "[Build] flutter $($buildArgs -join ' ')" -ForegroundColor Cyan
    $sw = [System.Diagnostics.Stopwatch]::StartNew()
    & $flutter @buildArgs
    $code = $LASTEXITCODE
    $sw.Stop()
    if ($code -ne 0) {
        throw "APK build failed with exit code $code"
    }

    $apk = Join-Path $repoRoot 'build\app\outputs\flutter-apk\app-release.apk'
    if (-not (Test-Path $apk)) {
        throw "Expected APK not found at $apk"
    }
    $sizeMb = [math]::Round((Get-Item $apk).Length / 1MB, 2)
    Write-Host ("[Done] {0} ({1} MB) in {2:F1}s" -f $apk, $sizeMb, $sw.Elapsed.TotalSeconds) -ForegroundColor Green

    if ($Install) {
        $adbArgs = @()
        if ($Device) {
            $adbArgs += @('-s', $Device)
        }
        $devicesOut = & $adb devices
        $online = $devicesOut | Where-Object { $_ -match "\tdevice$" }
        if (-not $online) {
            Write-Host "[ADB] No online Android device detected. Connect USB or run 'adb connect <ip:port>', then retry with -Install." -ForegroundColor Yellow
            Write-Host ($devicesOut -join "`n")
        } else {
            Write-Host "[ADB] Installing APK to device..." -ForegroundColor Cyan
            & $adb @adbArgs install -r $apk
            if ($LASTEXITCODE -ne 0) {
                throw "adb install failed ($LASTEXITCODE). If signature differs from installed app, uninstall first or configure android\signing.local.ps1."
            }
            Write-Host "[ADB] Installed successfully!" -ForegroundColor Green
        }
    }

    if ($Open) {
        Start-Process explorer.exe -ArgumentList "/select,`"$apk`""
    }
} finally {
    Pop-Location
}
