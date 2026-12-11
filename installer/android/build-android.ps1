# Builds the signed Android packages:
#   artifacts/android/DjancoegTournament-android.aab     -> upload to Google Play (Play App Signing re-signs it)
#   artifacts/android/DjancoegTournament-android.apk     -> direct install / testing (adb, itch.io, sideload)
#
#   powershell -File installer/android/build-android.ps1 [-VersionCode 20300] [-Deploy]
#
# Signing uses the *upload key*. Provide it with environment variables (CI) or let the script create one locally:
#   DJANCOEG_KEYSTORE        path to the .keystore/.jks       (default: ~/.djancoeg/djancoeg-upload.keystore)
#   DJANCOEG_KEYSTORE_PASS   store + key password             (default: read from ~/.djancoeg/upload-key.properties)
#   DJANCOEG_KEY_ALIAS       key alias                        (default: djancoeg-upload)
# A generated key is NEVER written into the repository. Back it up: losing it means asking Google for an upload-key reset.
param(
    [int]$VersionCode = 0,
    [switch]$Deploy,
    [switch]$SkipNative
)
$ErrorActionPreference = "Stop"
$root = Resolve-Path "$PSScriptRoot/../.."
$proj = Join-Path $root "src/Djancoeg.Android/Djancoeg.Android.csproj"
$outDir = Join-Path $root "artifacts/android"
$sdk = if ($env:ANDROID_HOME) { $env:ANDROID_HOME } elseif ($env:ANDROID_SDK_ROOT) { $env:ANDROID_SDK_ROOT } else { Join-Path $env:LOCALAPPDATA "Android/Sdk" }
if (-not $env:JAVA_HOME) {
    $jdk = Get-ChildItem "C:/Program Files/Microsoft" -Directory -Filter "jdk-*" -ErrorAction SilentlyContinue | Sort-Object Name | Select-Object -Last 1
    if ($jdk) { $env:JAVA_HOME = $jdk.FullName }
}

# ---- native raylib --------------------------------------------------------------------------------------
$nativeOk = (Test-Path (Join-Path $root "src/Djancoeg.Android/native/arm64-v8a/libraylib.so")) -and (Test-Path (Join-Path $root "src/Djancoeg.Android/native/x86_64/libraylib.so"))
if (-not $SkipNative -and -not $nativeOk) { & (Join-Path $PSScriptRoot "build-native.ps1") }

# ---- upload key -----------------------------------------------------------------------------------------
$keyHome = Join-Path $HOME ".djancoeg"
$keystore = if ($env:DJANCOEG_KEYSTORE) { $env:DJANCOEG_KEYSTORE } else { Join-Path $keyHome "djancoeg-upload.keystore" }
$alias = if ($env:DJANCOEG_KEY_ALIAS) { $env:DJANCOEG_KEY_ALIAS } else { "djancoeg-upload" }
$props = Join-Path $keyHome "upload-key.properties"
$pass = $env:DJANCOEG_KEYSTORE_PASS
if (-not $pass -and (Test-Path $props)) { $pass = ((Get-Content $props) -match '^password=' | Select-Object -First 1) -replace '^password=', '' }
if (-not (Test-Path $keystore)) {
    if ($env:DJANCOEG_KEYSTORE) { throw "DJANCOEG_KEYSTORE points to a missing file: $keystore" }
    New-Item -ItemType Directory -Force $keyHome | Out-Null
    if (-not $pass) { $pass = -join ((48..57) + (65..90) + (97..122) | Get-Random -Count 28 | ForEach-Object { [char]$_ }) }
    $keytool = Join-Path $env:JAVA_HOME "bin/keytool.exe"
    if (-not (Test-Path $keytool)) { $keytool = "keytool" }
    & $keytool -genkeypair -v -keystore $keystore -alias $alias -keyalg RSA -keysize 4096 -validity 10000 `
        -storepass $pass -keypass $pass -dname "CN=Syubadubin Studios, O=Syubadubin Studios, C=ID" | Out-Null
    if ($LASTEXITCODE -ne 0) { throw "keytool failed" }
    Set-Content -Path $props -Value @("# Djancoeg Tournament upload key - keep private, back up together with the keystore", "keystore=$keystore", "alias=$alias", "password=$pass") -Encoding ascii
    Write-Warning "Created a new upload key: $keystore (password in $props). BACK BOTH UP somewhere safe."
}
if (-not $pass) { throw "No keystore password: set DJANCOEG_KEYSTORE_PASS or create $props" }

# ---- build ----------------------------------------------------------------------------------------------
[xml]$buildProps = Get-Content (Join-Path $root "Directory.Build.props")
$version = ($buildProps.Project.PropertyGroup | ForEach-Object { $_.Version } | Where-Object { $_ } | Select-Object -First 1)
if ($VersionCode -le 0) {
    $v = [version]$version
    $VersionCode = $v.Major * 10000 + $v.Minor * 100 + [Math]::Max(0, $v.Build)
}
Write-Host "Building Djancoeg Tournament $version (versionCode $VersionCode) for Android"
$env:DJANCOEG_SIGN_PASS = $pass
dotnet publish $proj -c Release -f net10.0-android `
    "-p:AndroidSdkDirectory=$sdk" "-p:JavaSdkDirectory=$env:JAVA_HOME" `
    "-p:ApplicationVersion=$VersionCode" `
    "-p:AndroidPackageFormats=aab%3Bapk" `
    -p:AndroidKeyStore=true "-p:AndroidSigningKeyStore=$keystore" "-p:AndroidSigningKeyAlias=$alias" `
    "-p:AndroidSigningKeyPass=env:DJANCOEG_SIGN_PASS" "-p:AndroidSigningStorePass=env:DJANCOEG_SIGN_PASS"
$code = $LASTEXITCODE
Remove-Item Env:DJANCOEG_SIGN_PASS -ErrorAction SilentlyContinue
if ($code -ne 0) { throw "dotnet publish failed" }

$pub = Join-Path $root "src/Djancoeg.Android/bin/Release/net10.0-android/publish"
New-Item -ItemType Directory -Force $outDir | Out-Null
$aab = Get-ChildItem $pub -Filter "*-Signed.aab" | Select-Object -First 1
$apk = Get-ChildItem $pub -Filter "*-Signed.apk" | Select-Object -First 1
# Stable names, so release links like .../releases/latest/download/DjancoegTournament-android.apk keep working.
Remove-Item (Join-Path $outDir "DjancoegTournament-*.a?k") -ErrorAction SilentlyContinue
Copy-Item $aab.FullName (Join-Path $outDir "DjancoegTournament-android.aab") -Force
Copy-Item $apk.FullName (Join-Path $outDir "DjancoegTournament-android.apk") -Force
Get-ChildItem $outDir -Filter "DjancoegTournament-android.*" | ForEach-Object { Write-Host ("{0,-40} {1,8:N1} MB" -f $_.Name, ($_.Length / 1MB)) }

if ($Deploy) { & (Join-Path $PSScriptRoot "deploy-device.ps1") -Apk (Join-Path $outDir "DjancoegTournament-android.apk") }
