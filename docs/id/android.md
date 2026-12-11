# Android

*Dibuat oleh Ariana Mischa Fadhila dari Syubadubin Studios.* · [English](../en/android.md)

Djancoeg Tournament berjalan di ponsel dan tablet Android 7.0+ (ARM 64-bit atau x86_64, OpenGL ES 3.0) dengan game lengkap:
kampanye, bos, co-op, bot, multiplayer LAN dan online, unduhan Workshop. Pemain Android dan desktop bisa saling bergabung.

## Cara main

| Kontrol sentuh | Fungsinya |
|---|---|
| Separuh kiri layar | Stik gerak mengambang: taruh jempol di mana saja lalu geser |
| Separuh kanan layar | Geser untuk melihat dan membidik |
| **Tembak** (tombol merah besar) | Menembak; tahan dan geser jempol untuk membidik sambil menembak |
| Lompat / Jongkok / Jurus / Senjata | Jongkok berupa sakelar (melompat membuatmu berdiri lagi); Senjata ganti ke senjata berikutnya |
| Kiri atas: Jeda, Skor, Kamera, Ejek | Kamera mengganti sudut pandang orang pertama/ketiga |
| Tombol Back Android | Kembali di menu, jeda saat bertanding |

Pengaturan > Umum berisi *Kontrol sentuh* (matikan bila main dengan gamepad; otomatis tersembunyi saat gamepad tersambung),
*Kecepatan bidik sentuh*, *Ukuran tombol sentuh*, dan *Kejelasan tombol sentuh*. Kolom teks (nama pemain, alamat server) membuka
keyboard sistem dalam dialog. Grafis bawaan di Android: kualitas Rendah, skala render 60 %, tanpa MSAA; naikkan di
Pengaturan > Grafis pada perangkat yang kencang.

Editor arena bisa dipakai, tetapi dirancang untuk mouse dan keyboard; gunakan versi desktop untuk membangun arena dengan serius.

## Build

```powershell
powershell -File installer/android/build-native.ps1     # raylib 5.5 -> src/Djancoeg.Android/native/<abi>/libraylib.so
powershell -File installer/android/build-android.ps1    # .aab + .apk bertanda tangan -> artifacts/android/   (-Deploy untuk memasang)
powershell -File installer/android/deploy-device.ps1    # pasang .apk terbaru ke perangkat USB lalu jalankan
powershell -File installer/android/capture-screens.ps1  # screenshot Play Store dari perangkat
```

Butuh .NET 10 SDK dengan workload `android` (`dotnet workload install android`), Android SDK (platform 36) dengan NDK r29
(`sdkmanager "ndk;29.0.14206865"`), dan JDK 17+. Proyek Android (`src/Djancoeg.Android`) tidak termasuk
`DjancoegTournament.sln`, jadi build desktop dan CI tidak butuh workload tersebut.

`deploy-device.ps1` menyetujui dialog "Instal via USB?" yang muncul di sebagian ROM (Huawei/HarmonyOS, Xiaomi, Oppo, Vivo): skrip
membaca layar lewat uiautomator dan hanya mengetuk tombol konfirmasi milik installer sistem. Di Huawei, AppGallery lalu memindai APK dan
bisa melaporkan "Ancaman terdeteksi" untuk build bertanda tangan sendiri yang belum dikenalnya; skrip hanya menekan tombol lanjut di
layar itu (resource id `hidden_card_install_button_continue`), tidak pernah rekomendasi aplikasi di halaman yang sama, lalu keluar dengan Home.

Menerbitkan ke Google Play (listingan toko, screenshot, keamanan data, rating konten, penandatanganan): lihat
[distribution/playstore/README.md](../../distribution/playstore/README.md).

## Cara kerjanya

- `src/Djancoeg.Android` mengompilasi sumber klien desktop (`src/Djancoeg.Client/**`) untuk `net10.0-android`; tidak ada UI
  Android terpisah. `GameActivity` adalah `NativeActivity`: Android memuat `libraylib.so`, yang `android_main`-nya berjalan di
  thread native-app-glue dan memanggil `main()` di `installer/android/djancoeg_android.c`, yang lalu memanggil
  `GameActivity.GameMain` (terkelola) yang didaftarkan sebelum activity native dimulai. Selanjutnya `App.Run()` sama persis
  dengan desktop.
- raylib dibangun dari sumber 5.5 (versi yang diikat Raylib-cs 7.0) untuk OpenGL ES 3.0. `ShaderSource.Adapt` mengubah shader
  GLSL 330 menjadi GLSL ES 300. `android_fopen` ditambal agar menerima path absolut, dan library di-link dengan perataan halaman
  16 KB (syarat Play untuk perangkat Android 15+).
- Data game (aset + mod bawaan) dikemas sebagai satu `gamedata.zip` tanpa kompresi di dalam paket dan dibongkar ke penyimpanan
  internal saat pertama kali tiap versi dibuka; `ModLoader.BaseDirectory` mengarahkan game ke sana. Mod pemain tersimpan di data
  aplikasi, sama seperti build desktop yang terpasang.
- `Touch` (`src/Djancoeg.Client/Touch.cs`) melacak jari berdasarkan id pointer dan mengisi `Controls` serta `Session`; menu memakai
  pemetaan sentuh-sebagai-mouse dari raylib. `Gui.TextPrompt` membuat host bisa menampilkan dialog teks native.
