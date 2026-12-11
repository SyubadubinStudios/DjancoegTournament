# Installs an APK on a USB-connected Android device and starts the game.
# Some vendor ROMs (Huawei/EMUI/HarmonyOS, Xiaomi MIUI, Oppo/Vivo) show an "Install via USB?" confirmation;
# this script watches the screen through uiautomator and taps the confirm button itself.
#
#   powershell -File installer/android/deploy-device.ps1 [-Apk path.apk] [-Serial XXXX] [-NoLaunch]
param(
    [string]$Apk = "",
    [string]$Serial = "",
    [switch]$NoLaunch,
    [int]$TimeoutSeconds = 240
)
$ErrorActionPreference = "Stop"
$root = Resolve-Path "$PSScriptRoot/../.."
$package = "com.syubadubin.djancoegtournament"
$sdk = if ($env:ANDROID_HOME) { $env:ANDROID_HOME } elseif ($env:ANDROID_SDK_ROOT) { $env:ANDROID_SDK_ROOT } else { Join-Path $env:LOCALAPPDATA "Android/Sdk" }
$adb = Join-Path $sdk "platform-tools/adb.exe"
if (-not (Test-Path $adb)) { $adb = "adb" }
$dev = if ($Serial) { @("-s", $Serial) } else { @() }

if (-not $Apk) {
    $Apk = Get-ChildItem (Join-Path $root "artifacts/android"), (Join-Path $root "src/Djancoeg.Android/bin") -Recurse -Filter "*-Signed.apk" -ErrorAction SilentlyContinue |
        Sort-Object LastWriteTime | Select-Object -Last 1 -ExpandProperty FullName
    if (-not $Apk) { $Apk = Get-ChildItem (Join-Path $root "artifacts/android") -Filter "*.apk" -ErrorAction SilentlyContinue | Sort-Object LastWriteTime | Select-Object -Last 1 -ExpandProperty FullName }
}
if (-not $Apk -or -not (Test-Path $Apk)) { throw "No APK found; build one with installer/android/build-android.ps1" }
Write-Host "APK: $Apk"

$state = (& $adb @dev get-state 2>$null) -join ""
if ($state.Trim() -ne "device") { throw "No Android device connected (adb get-state: '$state'). Plug in USB and allow USB debugging." }

# Wake and unlock-swipe so the confirmation dialog is visible to uiautomator.
& $adb @dev shell input keyevent KEYCODE_WAKEUP | Out-Null

$log = Join-Path ([IO.Path]::GetTempPath()) "djancoeg-adb-install.log"
$argList = @($dev + @("install", "-r", "-d", "`"$Apk`""))
$proc = Start-Process -FilePath $adb -ArgumentList $argList -NoNewWindow -PassThru -RedirectStandardOutput $log -RedirectStandardError "$log.err"

# Labels of confirm buttons on common ROMs (English, Indonesian, Chinese). Never matches "cancel"/"do not install".
$confirm = '^(install|instal|pasang|continue|continue installation|continue install|install anyway|tetap instal|tetap pasang|lanjutkan|lanjutkan penginstalan|lanjutkan pemasangan|allow|izinkan|继续安装|安装|允许)$'
# Only the system installer's own dialogs are touched. App stores (e.g. Huawei AppGallery's "you may also like" page
# shown after an install, full of INSTALL buttons) must never be clicked.
$installerPkgs = '^(com\.android\.packageinstaller|com\.google\.android\.packageinstaller|com\.miui\.securitycenter|com\.android\.permissioncontroller|com\.coloros\.safecenter|com\.vivo\.secime\.service|com\.huawei\.systemmanager)$'
$deadline = (Get-Date).AddSeconds($TimeoutSeconds)
$tapped = 0
while (-not $proc.HasExited -and (Get-Date) -lt $deadline -and $tapped -lt 4) {
    Start-Sleep -Milliseconds 700
    $xml = (& $adb @dev exec-out uiautomator dump /dev/tty 2>$null) -join ""
    $start = $xml.IndexOf("<?xml")
    if ($start -lt 0) { continue }
    $end = $xml.LastIndexOf("</hierarchy>")
    if ($end -lt 0) { continue }
    try { $doc = [xml]$xml.Substring($start, $end - $start + 12) } catch { continue }
    # Huawei AppGallery scans USB installs and may show "threat detected" for any APK it doesn't know (every
    # self-signed dev build). Its "install anyway" button has its own resource id; recommendation cards on the
    # same page use different ids, so this exact id is the only AppGallery node ever tapped.
    $hw = @($doc.SelectNodes("//node[@enabled='true' and @resource-id='com.huawei.appmarket:id/hidden_card_install_button_continue']"))
    if ($hw.Count -eq 1 -and $hw[0].bounds -match '\[(\d+),(\d+)\]\[(\d+),(\d+)\]') {
        $x = [int](([int]$Matches[1] + [int]$Matches[3]) / 2); $y = [int](([int]$Matches[2] + [int]$Matches[4]) / 2)
        Write-Host "Confirming AppGallery security scan: '$($hw[0].text)' at $x,$y"
        & $adb @dev shell input tap $x $y | Out-Null
        $tapped++
        Start-Sleep -Milliseconds 1500
        continue
    }
    $nodes =@($doc.SelectNodes("//node[@enabled='true']") | Where-Object { $_.'package' -match $installerPkgs })
    if ($nodes.Count -eq 0) { continue }
    # Tick "I understand the risks"-style checkboxes first, then press the confirm button.
    foreach ($box in $nodes | Where-Object { $_.checkable -eq 'true' -and $_.checked -eq 'false' }) {
        if ($box.bounds -match '\[(\d+),(\d+)\]\[(\d+),(\d+)\]') {
            & $adb @dev shell input tap ([int](([int]$Matches[1] + [int]$Matches[3]) / 2)) ([int](([int]$Matches[2] + [int]$Matches[4]) / 2)) | Out-Null
        }
    }
    $buttons = @($nodes | Where-Object { ($_.text + "").Trim().ToLowerInvariant() -match $confirm })
    if ($buttons.Count -ne 1) { continue }   # exactly one confirm button, or it is not a confirmation dialog
    $n = $buttons[0]
    if ($n.bounds -match '\[(\d+),(\d+)\]\[(\d+),(\d+)\]') {
        $x = [int](([int]$Matches[1] + [int]$Matches[3]) / 2); $y = [int](([int]$Matches[2] + [int]$Matches[4]) / 2)
        Write-Host "Confirming install dialog: '$($n.text)' at $x,$y ($($n.'package'))"
        & $adb @dev shell input tap $x $y | Out-Null
        $tapped++
        Start-Sleep -Milliseconds 1500
    }
}
while (-not $proc.HasExited -and (Get-Date) -lt $deadline) { Start-Sleep -Milliseconds 500 }
if (-not $proc.HasExited) { $proc.Kill(); throw "adb install timed out (is the device unlocked?)" }
$out = (Get-Content $log -Raw) + (Get-Content "$log.err" -Raw -ErrorAction SilentlyContinue)
Write-Host $out.Trim()
if ($out -notmatch "Success") { throw "Install failed" }

# Leave AppGallery's post-install "you may also like" page without touching it.
& $adb @dev shell input keyevent KEYCODE_HOME | Out-Null

if (-not $NoLaunch) {
    & $adb @dev shell am force-stop $package | Out-Null
    & $adb @dev shell am start -n "$package/.GameActivity" 2>$null | Out-Null
    Write-Host "Started $package"
}
