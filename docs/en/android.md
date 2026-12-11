# Android

*Made by Ariana Mischa Fadhila of Syubadubin Studios.* · [Bahasa Indonesia](../id/android.md)

Djancoeg Tournament runs on Android 7.0+ phones and tablets (64-bit ARM or x86_64, OpenGL ES 3.0) with the full game: campaign,
bosses, co-op, bots, LAN and online multiplayer, Workshop downloads. Android and desktop players can join each other's games.

## Playing

| Touch control | What it does |
|---|---|
| Left half of the screen | Floating move stick: put your thumb down anywhere and drag |
| Right half of the screen | Drag to look and aim |
| **Fire** (big red button) | Fire; keep holding and slide your thumb to aim while shooting |
| Jump / Crouch / Ability / Weapon | Crouch is a toggle (jumping stands you up); Weapon cycles to the next weapon |
| Top-left: Pause, Scores, Camera, Taunt | Camera switches first/third person |
| Android Back button | Back in menus, pause in a match |

Settings > General has *Touch controls* (turn them off when you play with a gamepad; they also hide automatically when one is
connected), *Touch look speed*, *Touch button size* and *Touch button opacity*. Text fields (player name, server address) open the
system keyboard in a dialog. The graphics defaults on Android are Low quality, 60 % render scale and no MSAA; raise them in
Settings > Graphics on fast devices.

The arena editor works but is built for mouse and keyboard; use the desktop version for serious arena building.

## Building

```powershell
powershell -File installer/android/build-native.ps1     # raylib 5.5 -> src/Djancoeg.Android/native/<abi>/libraylib.so
powershell -File installer/android/build-android.ps1    # signed .aab + .apk -> artifacts/android/   (-Deploy to install)
powershell -File installer/android/deploy-device.ps1    # install the newest .apk on a USB device and start it
powershell -File installer/android/capture-screens.ps1  # Play Store screenshots from the device
```

Needs the .NET 10 SDK with the `android` workload (`dotnet workload install android`), the Android SDK (platform 36) with
NDK r29 (`sdkmanager "ndk;29.0.14206865"`) and JDK 17+. The Android project (`src/Djancoeg.Android`) is not part of
`DjancoegTournament.sln`, so desktop builds and CI don't need the workload.

`deploy-device.ps1` confirms the "Install via USB?" dialog that some ROMs (Huawei/HarmonyOS, Xiaomi, Oppo, Vivo) show: it reads
the screen with uiautomator and taps only the system installer's confirm button. On Huawei, AppGallery then scans the APK and may
report "threat detected" for any self-signed build it doesn't know; the script presses only that screen's continue button
(resource id `hidden_card_install_button_continue`), never the app recommendations on the same page, then leaves with Home.

Publishing to Google Play (store listing, screenshots, data safety, content rating, signing): see
[distribution/playstore/README.md](../../distribution/playstore/README.md).

## How it works

- `src/Djancoeg.Android` compiles the desktop client sources (`src/Djancoeg.Client/**`) for `net10.0-android`; there is no
  separate Android UI. `GameActivity` is a `NativeActivity`: Android loads `libraylib.so`, whose `android_main` runs on the
  native-app-glue thread and calls `main()` in `installer/android/djancoeg_android.c`, which calls back into the managed
  `GameActivity.GameMain` registered before the native activity starts. From there `App.Run()` is the same as on desktop.
- raylib is built from the 5.5 sources (the version Raylib-cs 7.0 binds) for OpenGL ES 3.0. `ShaderSource.Adapt` turns the
  GLSL 330 shaders into GLSL ES 300. `android_fopen` is patched to accept absolute paths, and the libraries are linked with
  16 KB page alignment (a Play requirement for Android 15+ devices).
- Game data (assets + bundled mods) ships as one stored `gamedata.zip` inside the package and is unpacked to internal storage on
  the first launch of each installed version; `ModLoader.BaseDirectory` points the game at it. Player mods live in app data, as
  in installed desktop builds.
- `Touch` (`src/Djancoeg.Client/Touch.cs`) tracks fingers by pointer id and feeds `Controls` and `Session`; menus use raylib's
  touch-as-mouse mapping. `Gui.TextPrompt` lets the host show a native text dialog.
