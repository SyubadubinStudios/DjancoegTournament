# Captures store screenshots on a connected Android device using the game's own screenshot mode
# (the same scenes as the desktop --shot switch, rendered at the device's native resolution with touch controls).
#   powershell -File installer/android/capture-screens.ps1 [-Langs en,id] [-Serial XXXX]
# Output: distribution/playstore/captures/<lang>/<scene>.png, then run: python tools/android/make_playstore.py
param(
    [string[]]$Langs = @("en", "id"),
    [string]$Serial = ""
)
$ErrorActionPreference = "Stop"
$root = Resolve-Path "$PSScriptRoot/../.."
$package = "com.syubadubin.djancoegtournament"
$sdk = if ($env:ANDROID_HOME) { $env:ANDROID_HOME } elseif ($env:ANDROID_SDK_ROOT) { $env:ANDROID_SDK_ROOT } else { Join-Path $env:LOCALAPPDATA "Android/Sdk" }
$adb = Join-Path $sdk "platform-tools/adb.exe"
$dev = if ($Serial) { @("-s", $Serial) } else { @() }
if (((& $adb @dev get-state 2>$null) -join "").Trim() -ne "device") { throw "No Android device connected." }

# scene name -> extra intent arguments
$scenes = [ordered]@{
    "menu"     = @("--es", "shot", "menu")
    "game"     = @("--es", "shot", "game", "--es", "arena", "pasar-malam")
    "game-tps" = @("--es", "shot", "game-tps", "--es", "arena", "atap-kampung")
    "campaign" = @("--es", "shot", "campaign")
    "fighters" = @("--es", "shot", "fighters")
    "setup"    = @("--es", "shot", "setup")
    "browser"  = @("--es", "shot", "browser")
    "cutscene" = @("--es", "shot", "cutscene")
}
$remoteDir = "/sdcard/Android/data/$package/files"
& $adb @dev shell mkdir -p $remoteDir | Out-Null
& $adb @dev shell input keyevent KEYCODE_WAKEUP | Out-Null

foreach ($lang in $Langs) {
    $local = Join-Path $root "distribution/playstore/captures/$lang"
    New-Item -ItemType Directory -Force $local | Out-Null
    foreach ($name in $scenes.Keys) {
        $remote = "$remoteDir/shot-$name.png"
        & $adb @dev shell rm -f $remote | Out-Null
        $extra = $scenes[$name] + @("--es", "lang", $lang, "--es", "out", $remote)
        & $adb @dev shell am start -S -W -n "$package/.GameActivity" @extra 2>$null | Out-Null
        $ok = $false
        for ($i = 0; $i -lt 120 -and -not $ok; $i++) {
            Start-Sleep -Seconds 1
            $ok = ((& $adb @dev shell "ls $remote 2>/dev/null") -join "") -match "shot-$name"
        }
        if (-not $ok) { Write-Warning "${lang}/${name}: no screenshot after 120 s"; continue }
        Start-Sleep -Seconds 1
        & $adb @dev pull $remote (Join-Path $local "$name.png") | Out-Null
        Write-Host "captured $lang/$name"
    }
}
& $adb @dev shell am force-stop $package | Out-Null
