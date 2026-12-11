# Builds libraylib.so for Android (arm64-v8a + x86_64) from raylib 5.5 sources with the Android NDK.
# Raylib-cs 7.0.x binds raylib 5.5, so the C API matches the desktop native libraries exactly.
#
#   pwsh installer/android/build-native.ps1            # -> src/Djancoeg.Android/native/<abi>/libraylib.so
#
# What is different from a stock raylib Android build:
#   * OpenGL ES 3.0 (our world/sky shaders are GLSL 330 and are rewritten to "300 es" at runtime) and an ES3 EGL context.
#   * android_fopen() accepts absolute paths (the game extracts its data to internal storage and loads it by full path).
#   * main() is provided by djancoeg_android.c and forwards to the managed entry point registered by the .NET activity.
#   * Linked with 16 KB page alignment (required by Google Play for apps targeting Android 15+).
param(
    [string]$Ndk = "",
    [string[]]$Abis = @("arm64-v8a", "x86_64"),
    [int]$Api = 24
)
$ErrorActionPreference = "Stop"
$root = Resolve-Path "$PSScriptRoot/../.."
$work = Join-Path $root "build/android"
$src = Join-Path $work "raylib-5.5/src"
$out = Join-Path $root "src/Djancoeg.Android/native"

if (-not $Ndk) {
    $sdk = if ($env:ANDROID_HOME) { $env:ANDROID_HOME } elseif ($env:ANDROID_SDK_ROOT) { $env:ANDROID_SDK_ROOT } else { Join-Path $env:LOCALAPPDATA "Android/Sdk" }
    if ($env:ANDROID_NDK_HOME) { $Ndk = $env:ANDROID_NDK_HOME }
    else { $Ndk = Get-ChildItem (Join-Path $sdk "ndk") -Directory | Sort-Object { [version]$_.Name } | Select-Object -Last 1 -ExpandProperty FullName }
}
if (-not $Ndk -or -not (Test-Path $Ndk)) { throw "Android NDK not found. Install it with: sdkmanager `"ndk;29.0.14206865`" or set ANDROID_NDK_HOME." }
$hostTag = if ($IsLinux) { "linux-x86_64" } elseif ($IsMacOS) { "darwin-x86_64" } else { "windows-x86_64" }
$bin = Join-Path $Ndk "toolchains/llvm/prebuilt/$hostTag/bin"
$exe = if ($IsLinux -or $IsMacOS) { "" } else { ".exe" }
$clang = Join-Path $bin "clang$exe"
$strip = Join-Path $bin "llvm-strip$exe"
$glue = Join-Path $Ndk "sources/android/native_app_glue"
Write-Host "NDK: $Ndk"

# ---- sources -------------------------------------------------------------------------------------------
if (-not (Test-Path $src)) {
    New-Item -ItemType Directory -Force $work | Out-Null
    $tgz = Join-Path $work "raylib-5.5.tar.gz"
    Invoke-WebRequest "https://github.com/raysan5/raylib/archive/refs/tags/5.5.tar.gz" -OutFile $tgz
    tar -xzf $tgz -C $work
}

function Edit-Source([string]$file, [string]$old, [string]$new) {
    $path = Join-Path $src $file
    $text = [IO.File]::ReadAllText($path)
    if ($text.Contains($new)) { return }
    if (-not $text.Contains($old)) { throw "Patch anchor not found in $file" }
    [IO.File]::WriteAllText($path, $text.Replace($old, $new))
}

# Absolute paths go straight to the file system (the asset manager and internalDataPath prefix only make sense for relative ones).
Edit-Source "utils.c" "    if (mode[0] == 'w')`n    {`n        // fopen() is mapped" "    if (fileName[0] == '/')`n    {`n        #undef fopen`n        return fopen(fileName, mode);`n        #define fopen(name, mode) android_fopen(name, mode)`n    }`n`n    if (mode[0] == 'w')`n    {`n        // fopen() is mapped"
# Request an ES 3 context when rlgl is built for ES 3 (stock 5.5 always asks for version 2).
Edit-Source "platforms/rcore_android.c" "        EGL_CONTEXT_CLIENT_VERSION, 2," "        EGL_CONTEXT_CLIENT_VERSION, (rlGetVersion() == RL_OPENGL_ES_30)? 3 : 2,"

$shim = Join-Path $PSScriptRoot "djancoeg_android.c"
$files = @("rcore.c", "rshapes.c", "rtextures.c", "rtext.c", "rmodels.c", "raudio.c", "utils.c") | ForEach-Object { Join-Path $src $_ }
$files += Join-Path $glue "android_native_app_glue.c"
$files += $shim

$defines = @("-DPLATFORM_ANDROID", "-DGRAPHICS_API_OPENGL_ES3", "-DSUPPORT_FILEFORMAT_JPG=1")
$triples = @{ "arm64-v8a" = "aarch64-linux-android$Api"; "x86_64" = "x86_64-linux-android$Api"; "armeabi-v7a" = "armv7a-linux-androideabi$Api"; "x86" = "i686-linux-android$Api" }

foreach ($abi in $Abis) {
    $target = $triples[$abi]
    $objDir = Join-Path $work "obj/$abi"
    New-Item -ItemType Directory -Force $objDir, (Join-Path $out $abi) | Out-Null
    $objs = @()
    foreach ($f in $files) {
        $o = Join-Path $objDir ([IO.Path]::GetFileNameWithoutExtension($f) + ".o")
        & $clang "--target=$target" -c $f -o $o -O2 -fPIC -ffunction-sections -fdata-sections -std=gnu99 `
            -Wno-unused-function -Wno-implicit-function-declaration -Wno-missing-braces `
            @defines "-I$src" "-I$glue"
        if ($LASTEXITCODE -ne 0) { throw "compile failed: $f ($abi)" }
        $objs += $o
    }
    $so = Join-Path $out "$abi/libraylib.so"
    & $clang "--target=$target" -shared -o $so @objs `
        "-Wl,-soname,libraylib.so" "-Wl,-z,max-page-size=16384" "-Wl,-z,common-page-size=16384" "-Wl,--gc-sections" `
        "-Wl,--no-undefined" "-Wl,-u,ANativeActivity_onCreate" `
        -llog -landroid -lEGL -lGLESv3 -lOpenSLES -lm -ldl
    if ($LASTEXITCODE -ne 0) { throw "link failed ($abi)" }
    & $strip --strip-unneeded $so
    Write-Host ("{0,-12} {1:N0} KB  {2}" -f $abi, ((Get-Item $so).Length / 1KB), $so)
}
