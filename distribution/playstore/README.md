# Google Play

*Djancoeg Tournament · Dibuat oleh Ariana Mischa Fadhila dari Syubadubin Studios.*

[English](#english) · [Bahasa Indonesia](#bahasa-indonesia)

Everything Play Console asks for, ready to paste or upload. / Semua yang diminta Play Console, siap ditempel atau diunggah.

```
distribution/playstore/
  README.md                         this guide (forms: listing, data safety, content rating, release)
  captures/<lang>/*.png             raw device screenshots (installer/android/capture-screens.ps1)
  metadata/android/<locale>/        fastlane "supply" layout, locales en-US and id
    title.txt  short_description.txt  full_description.txt  changelogs/<versionCode>.txt
    images/icon.png                 512x512
    images/featureGraphic.png       1024x500
    images/phoneScreenshots/        1920x1350 (full 16:10 capture + caption band), also copied to sevenInch/tenInchScreenshots
docs/privacy/index.html             privacy policy (EN + ID), publish it at a public URL
artifacts/android/*.aab|*.apk       built by installer/android/build-android.ps1
```

---

## English

### 1. Build

```powershell
powershell -File installer/android/build-native.ps1     # once: raylib for arm64-v8a + x86_64 (needs the NDK)
powershell -File installer/android/build-android.ps1    # signed .aab (upload) + .apk (testing) -> artifacts/android/
powershell -File installer/android/deploy-device.ps1    # install the .apk on a USB device and start it
powershell -File installer/android/capture-screens.ps1  # store screenshots from the device (EN + ID)
python tools/android/make_playstore.py                  # feature graphic + captioned screenshots
```

Requirements: .NET 10 SDK with the `android` workload, Android SDK (platform 36, build-tools), NDK r29, JDK 17+.

**Upload key.** The first build creates `~/.djancoeg/djancoeg-upload.keystore` and its password in
`~/.djancoeg/upload-key.properties`. It is never written into the repository. **Back both up.** On CI set
`DJANCOEG_KEYSTORE`, `DJANCOEG_KEYSTORE_PASS` and optionally `DJANCOEG_KEY_ALIAS`. Enrol in **Play App Signing**
(default for new apps): Google keeps the app signing key, and you upload `.aab` files signed with this upload key.

**Version code.** `major*10000 + minor*100 + patch` from `Directory.Build.props` (2.3.0 = 20300). Every upload needs a
higher one; for a re-spin of the same version pass `-VersionCode 20301`.

**Technical requirements already met:** target API 36 (Android 16), min API 24 (Android 7.0), 64-bit (arm64-v8a, x86_64),
16 KB page-size aligned native libraries, OpenGL ES 3.0, `android:appCategory="game"`, AAB format, no Google Play services.

### 2. App details (Play Console > Create app)

| Field | Value |
|---|---|
| App name | Djancoeg Tournament |
| Default language | Indonesian (id) — English (en-US) as a translation, or the other way round |
| App or game | Game |
| Free or paid | Free |
| Category | Action (secondary tags: Shooter, Arena, Multiplayer, Offline, Stylized) |
| Package name | `com.syubadubin.djancoegtournament` (permanent) |
| Contact email | the studio's public support address (required, shown on the listing) |
| Website | https://github.com/SyubadubinStudios/DjancoegTournament |
| Privacy policy | publish `docs/privacy/index.html`, e.g. GitHub Pages: https://syubadubinstudios.github.io/DjancoegTournament/privacy/ |

### 3. App content

**Ads:** No ads. **In-app purchases:** none. **Target audience:** 13+ (choose "13-15, 16-17, 18 and over"; not "Designed for children").
**News app:** no. **Government app:** no. **Financial features:** none. **Health:** none. **Account deletion:** the app has no accounts.

**Data safety** (answers match the privacy policy):

| Question | Answer |
|---|---|
| Does your app collect or share any of the required user data types? | **No.** Nothing is sent to the developer. Player name and a random player key go only to game servers the player chooses (run by players); Google's guidance treats data sent to servers the user directs as not collected by you when you don't receive it. |
| Is all user data encrypted in transit? | Game traffic: yes (ECDH + AES-GCM). Workshop downloads can use plain HTTP when a player sets an http:// address. If asked, answer **No** to stay accurate. |
| Do you provide a way to request data deletion? | Data lives only on the device; uninstalling or clearing storage deletes it. |

If you later run an official master server, Workshop or leaderboard yourself, update this form: you would then *collect*
"App activity > Other actions" (stats) and "Device or other IDs" (player key), purpose "App functionality", not shared.

**Content rating (IARC questionnaire)** — category *Game*. Truthful answers for the current content:

| Topic | Answer |
|---|---|
| Violence | Yes: fantasy/cartoon violence against human-like characters; blood is shown (option to replace it with confetti); no gore dismemberment beyond ragdolls breaking apart at limbs — answer "realistic blood: no, cartoon blood: yes" |
| Fear | Mild: ghost characters and monster bosses (cartoon) |
| Sexuality / nudity | No |
| Language | **Yes, crude language**: the title "Djancoeg" is a Javanese swear word used as slang; in-game humour is crude but not hateful |
| Controlled substances | No (jamu herbal drink power-up only) |
| Gambling | No |
| User interaction | **Yes**: players can interact online (player names, text chat in multiplayer); no moderation by the developer; no sharing of location |
| Shares location / personal info | No |
| Digital purchases | No |

Expected result: around PEGI 12 / ESRB Teen / IARC 12+ (Indonesia: 13+).

### 4. Store listing

Upload from `metadata/android/<locale>/`: title, short and full description, `images/icon.png`, `images/featureGraphic.png`,
phone screenshots (2-8) and the same images for 7-inch and 10-inch tablets. Chromebook screenshots are optional. A YouTube
trailer URL can go into `video.txt`.

### 5. Release

1. **Personal developer accounts created after Nov 2023** must first run a **closed test with at least 12 testers for 14
   days** before production access. Organisation accounts can go straight to production. Start with *Internal testing*
   (up to 100 testers, available within minutes) to check the build.
2. Upload `artifacts/android/DjancoegTournament-android.aab`, paste the release notes from `changelogs/<versionCode>.txt`.
3. Countries: all, or start with Indonesia + Malaysia + Singapore.
4. Review the pre-launch report (Firebase Test Lab robo runs; the game ignores the robot's random taps safely).

### Policy notes

- **Name.** "Djancoeg" is a well-known Javanese swear word. Play allows mild profanity in titles of rated games, but
  reviewers can flag it under the *Inappropriate content* / metadata policy. Declare crude language in the rating, keep
  the description free of further profanity (it is), and have a fallback title ready (e.g. "DJCG Tournament").
- No real people or brands appear in content or art (project rule), which also keeps the listing clear of IP complaints.
- Cleartext HTTP is allowed (`usesCleartextTraffic`) because LAN/community Workshop servers often run without TLS.

---

## Bahasa Indonesia

### 1. Build

```powershell
powershell -File installer/android/build-native.ps1     # sekali saja: raylib untuk arm64-v8a + x86_64 (butuh NDK)
powershell -File installer/android/build-android.ps1    # .aab (unggah) + .apk (uji) bertanda tangan -> artifacts/android/
powershell -File installer/android/deploy-device.ps1    # pasang .apk ke perangkat USB lalu jalankan
powershell -File installer/android/capture-screens.ps1  # screenshot toko dari perangkat (EN + ID)
python tools/android/make_playstore.py                  # feature graphic + screenshot berketerangan
```

Kebutuhan: .NET 10 SDK dengan workload `android`, Android SDK (platform 36, build-tools), NDK r29, JDK 17+.

**Kunci unggah (upload key).** Build pertama membuat `~/.djancoeg/djancoeg-upload.keystore` beserta kata sandinya di
`~/.djancoeg/upload-key.properties`, tidak pernah masuk repositori. **Cadangkan keduanya.** Di CI isi
`DJANCOEG_KEYSTORE`, `DJANCOEG_KEYSTORE_PASS`, dan opsional `DJANCOEG_KEY_ALIAS`. Ikuti **Play App Signing** (bawaan untuk
aplikasi baru): Google menyimpan kunci penandatanganan aplikasi, kamu mengunggah `.aab` yang ditandatangani kunci unggah ini.

**Version code.** `mayor*10000 + minor*100 + patch` dari `Directory.Build.props` (2.3.0 = 20300). Tiap unggahan wajib lebih
tinggi; untuk build ulang versi yang sama pakai `-VersionCode 20301`.

**Syarat teknis yang sudah terpenuhi:** target API 36 (Android 16), minimal API 24 (Android 7.0), 64-bit (arm64-v8a, x86_64),
library native rata 16 KB, OpenGL ES 3.0, `android:appCategory="game"`, format AAB, tanpa Google Play services.

### 2. Detail aplikasi (Play Console > Buat aplikasi)

| Isian | Nilai |
|---|---|
| Nama aplikasi | Djancoeg Tournament |
| Bahasa default | Indonesia (id), dengan terjemahan Inggris (en-US), atau sebaliknya |
| Aplikasi atau game | Game |
| Gratis atau berbayar | Gratis |
| Kategori | Aksi (tag: Shooter, Arena, Multiplayer, Offline, Bergaya) |
| Nama paket | `com.syubadubin.djancoegtournament` (permanen) |
| Email kontak | alamat dukungan publik studio (wajib, tampil di halaman toko) |
| Situs web | https://github.com/SyubadubinStudios/DjancoegTournament |
| Kebijakan privasi | terbitkan `docs/privacy/index.html`, misalnya GitHub Pages: https://syubadubinstudios.github.io/DjancoegTournament/privacy/ |

### 3. Konten aplikasi

**Iklan:** tidak ada. **Pembelian dalam aplikasi:** tidak ada. **Target audiens:** 13+ (pilih "13-15, 16-17, 18 ke atas";
bukan "Dirancang untuk anak-anak"). **Aplikasi berita/pemerintah/keuangan/kesehatan:** tidak. **Penghapusan akun:** tidak ada akun.

**Keamanan data (Data safety)**, sesuai kebijakan privasi:

| Pertanyaan | Jawaban |
|---|---|
| Apakah aplikasi mengumpulkan atau membagikan jenis data pengguna? | **Tidak.** Tidak ada yang dikirim ke pengembang. Nama pemain dan kunci pemain acak hanya dikirim ke server game pilihan pemain (dijalankan pemain); data yang dikirim ke server pilihan pengguna dan tidak kamu terima tidak dihitung sebagai dikumpulkan. |
| Apakah semua data dienkripsi saat dikirim? | Lalu lintas game: ya (ECDH + AES-GCM). Unduhan Workshop bisa lewat HTTP biasa bila pemain mengisi alamat http://. Agar akurat, jawab **Tidak**. |
| Cara meminta penghapusan data? | Data hanya ada di perangkat; uninstall atau hapus penyimpanan akan menghapusnya. |

Jika kelak kamu menjalankan master server, Workshop, atau papan peringkat resmi sendiri, perbarui formulir ini: kamu akan
*mengumpulkan* "Aktivitas aplikasi > Tindakan lain" (statistik) dan "ID perangkat atau ID lain" (kunci pemain), tujuan
"Fungsi aplikasi", tidak dibagikan.

**Rating konten (kuesioner IARC)**, kategori *Game*:

| Topik | Jawaban |
|---|---|
| Kekerasan | Ya: kekerasan fantasi/kartun terhadap karakter mirip manusia; ada darah (bisa diganti konfeti); ragdoll bisa terlepas per anggota tubuh; jawab "darah realistis: tidak, darah kartun: ya" |
| Seram | Ringan: karakter hantu dan bos monster (kartun) |
| Seksualitas / ketelanjangan | Tidak |
| Bahasa | **Ya, bahasa kasar**: judul "Djancoeg" adalah umpatan Jawa yang dipakai sebagai slang; humornya kasar tapi tidak bernada kebencian |
| Zat terlarang | Tidak (hanya power-up jamu) |
| Judi | Tidak |
| Interaksi pengguna | **Ya**: pemain bisa berinteraksi online (nama pemain, obrolan teks di multiplayer); tanpa moderasi pengembang; tanpa berbagi lokasi |
| Berbagi lokasi / info pribadi | Tidak |
| Pembelian digital | Tidak |

Perkiraan hasil: sekitar PEGI 12 / ESRB Teen / IARC 12+ (Indonesia: 13+).

### 4. Listingan toko

Unggah dari `metadata/android/<locale>/`: judul, deskripsi singkat dan lengkap, `images/icon.png`, `images/featureGraphic.png`,
screenshot ponsel (2-8), dan gambar yang sama untuk tablet 7 inci dan 10 inci. Screenshot Chromebook opsional. URL trailer
YouTube bisa dimasukkan ke `video.txt`.

### 5. Rilis

1. **Akun developer pribadi yang dibuat setelah Nov 2023** wajib menjalankan **pengujian tertutup dengan minimal 12 penguji
   selama 14 hari** sebelum bisa rilis produksi. Akun organisasi bisa langsung ke produksi. Mulai dari *Pengujian internal*
   (sampai 100 penguji, siap dalam hitungan menit) untuk mengecek build.
2. Unggah `artifacts/android/DjancoegTournament-android.aab`, tempel catatan rilis dari `changelogs/<versionCode>.txt`.
3. Negara: semua, atau mulai dari Indonesia + Malaysia + Singapura.
4. Periksa laporan pra-peluncuran (robot Firebase Test Lab; ketukan acak robot aman untuk game ini).

### Catatan kebijakan

- **Nama.** "Djancoeg" adalah umpatan Jawa yang terkenal. Play mengizinkan kata kasar ringan pada judul game yang sudah
  dirating, tapi peninjau bisa menandainya lewat kebijakan *Konten tidak pantas* / metadata. Nyatakan bahasa kasar di rating,
  jaga deskripsi tetap bersih (sudah), dan siapkan judul cadangan (misalnya "DJCG Tournament").
- Tidak ada orang atau merek nyata di konten maupun gambar (aturan proyek), sehingga listingan aman dari keluhan HKI.
- HTTP tanpa enkripsi diizinkan (`usesCleartextTraffic`) karena server Workshop LAN/komunitas sering tanpa TLS.
