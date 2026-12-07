# Sankaku Fiz — APK dari nol (Flutter)

Penampil post Sankaku versi Fiz, dibangun dari nol di Flutter.
Bukan edit APK Sankaku ori (v4.29 rc103, React Native) dan tidak
memakai kodenya. API yang dipakai adalah API publik
`sankakuapi.com` (tamu anonim, tanpa kunci API).

## Fitur v0.2.0 (baru)

9. **Jalur fallback API** — masalah yang terbukti di HP Fiz
   (2026-12-08): APK gagal memuat, `SocketException: Failed host
   lookup: 'sankakuapi.com'` walau VPN sudah nyala (DNS sistem HP
   ke-blok ISP, sedangkan browser Brave di HP yang sama bisa
   resolve host itu karena pakai DNS sendiri). Sekarang `SankakuApi`
   mencoba host berurutan: `sankakuapi.com` → `i.sankakuapi.com`
   → `capi-v2.sankakucomplex.com` (yang terakhir ini belum
   terverifikasi dari VM — di sini balas 403, jadi hanya dicoba
   dan dilewati kalau gagal) → proxy Cloudflare Worker kalau URL-nya
   diisi di Pengaturan. Pesan error membedakan gagal DNS (tampil
   saran VPN / isi URL Proxy + daftar host yang sudah dicoba)
   dari gagal lain. Media (preview/sample/video) juga dilewatkan
   proxy yang sama kalau proxy diisi; unduhan file asli tetap
   dibuka di browser (browser punya DNS sendiri).

10. **Panel Filter** seperti APK ori — dibuka dari tombol corong
    di header Browse, header oranye dengan CLEAR / APPLY.
    - Order By (Date / Skor tertinggi / Acak), Date (All time /
      Hari ini / Minggu ini / Bulan ini / Tahun ini), Rating,
      Threshold (skor minimum), Hide posts in books, Size
      (Kecil <1000px / Sedang 1000–2000px / Besar >2000px),
      File Type (Gambar/Video/GIF), Favorited by, Uploader.
    - Semua itu disaring **client-side** dari post yang sudah
      dimuat — KECUALI Favorited by yang dikirim **server-side**
      sebagai tag `fav:<username>` (sintaks terverifikasi: server
      membalas error `snackbar_account_is_private` untuk akun
      privat, bukan "tag tidak dikenal").
    - Recommended dan Voted by tampil **nonaktif** dengan label
      "butuh login" — tidak dipalsukan, karena butuh data server.
    - Filter tersimpan di HP dan dipakai saat feed dimuat ulang;
      CLEAR mengembalikan semua ke default (rating kembali "Aman").

## Fitur v0.1.0

1. **Tanpa AI Companion, Plus, dan Premium** — tidak dibuat sama sekali.
2. **Menu utama 3 tab**: Untuk Kamu, Jelajahi, Mengikuti.
   Mengikuti isinya post dari tag yang diikuti. Login DITUNDA,
   jadi untuk sekarang daftar tag disimpan di HP (lokal).
   Struktur kode (`FollowStore` + kerangka `AccountFollowStore`)
   sudah siap nyambung ke akun saat login ditambahkan nanti.
3. **Grid bisa diatur 2–6 kolom** (chip "Kolom" + drawer Pengaturan).
4. **Badge di preview**: video ada badge VIDEO + durasi kecil
   (hanya kalau API mengirim durasi — tidak pernah dikarang),
   GIF ada badge GIF.
5. **Viewer geser kiri/kanan**: foto tampil preview dulu, foto
   besar baru dimuat saat sudah digeser ke foto itu. Video tidak
   dimuat sama sekali sampai tombol Play ditekan.
6. **Tekan lama video di grid**: jendela preview diperbesar yang
   memutar potongan videonya (muted, loop).
7. **Cek Pembaruan** (drawer): cek `version.json` di GitHub,
   fallback ke GitHub Releases API. Sama polanya seperti Suara ASMR.
8. Tampilan Browse meniru APK ori: header oranye, background gelap,
   kolom cari "Enter tags...", Trending tags, grid 2 kolom default,
   UI Bahasa Indonesia.

## Yang belum ada (sengaja ditunda)

- Login Sankaku (access_token + refresh_token + MFA/OTP).
  Setelah login masuk: favorit, vote, dan tab Mengikuti narik
  dari akun (bukan lokal lagi). Recommended / Voted by di panel
  Filter juga baru bisa jalan setelah login.
- Autocomplete tag (API publik tidak menyediakannya).
- Fallback proxy hanya jalan kalau Fiz men-deploy Worker-nya
  (lihat di bawah) dan menempel URL-nya di Pengaturan APK.
  Tanpa Worker, fallback berhenti di 3 host langsung.

## Proxy Cloudflare Worker (opsional, untuk DNS ke-blok)

File `proxy/worker.js` adalah Worker yang meneruskan `/posts`
dan `/media?u=...` ke host Sankaku (gratis, tanpa wrangler):

1. Buka https://dash.cloudflare.com → Workers & Pages →
   Create → Worker.
2. Hapus kode contoh, tempel seluruh isi `proxy/worker.js`, Deploy.
3. Salin URL Worker-nya, mis.
   `https://sankaku-proxy.NAMA.workers.dev`.
4. Di APK: buka drawer (menu hamburger) → "URL Proxy" → tempel
   URL itu → Simpan. APK akan memakai proxy ini sebagai fallback
   terakhir (setelah 3 host langsung gagal), untuk API dan media.

Catatan: Worker tidak punya kunci/token. Yang lewat Worker hanya
request GET publik (tamu anonim) — tidak ada data akun.

## Build & rilis (GitHub Actions)

Build lokal di VM biasanya gagal (Gradle daemon tidak bisa
komunikasi loopback), jadi build lewat GitHub Actions.

### Langkah Fiz (sekali saja)

1. Buat repo baru di GitHub: **`Hafiz543/sankaku-app`**
   (boleh privat; tapi kalau mau Cek Pembaruan jalan tanpa login,
   repo harus PUBLIK seperti Suara ASMR — `version.json` dan
   Releases API harus bisa dibaca tanpa login).
2. Push kode ini ke repo (Muse yang mengurus upload lewat API).
3. File `.github/workflows/build-apk.yml` TIDAK bisa dibuat/diubah
   lewat API (403) — tambah file itu lewat web GitHub, isinya ada
   di `~/workspace/sankaku-app/.github/workflows/build-apk.yml`
   (juga disiapkan salinannya di `~/workspace/sankaku-build-apk-workflow.yml`).
4. Tiap push ke `main` → Actions build APK release (arm64) →
   unduh artifact `sankaku-fiz-release-apk` → install di HP.

### Kunci release — supaya update tanpa uninstall

Supaya update bisa install di atas versi lama tanpa uninstall,
SEMUA build release harus ditandatangani keystore yang SAMA.
Sekali saja di awal (di laptop/VM, butuh JDK):

```sh
keytool -genkeypair -v -keystore sankaku-release.keystore \
  -alias sankaku-fiz -keyalg RSA -keysize 2048 -validity 10000
base64 -w0 sankaku-release.keystore  # simpan hasilnya
```

Lalu di repo GitHub → Settings → Secrets → Actions, buat 4 secret:

- `SANKAKU_KEYSTORE_BASE64` = hasil base64 di atas
- `SANKAKU_KEYSTORE_PASSWORD` = password keystore
- `SANKAKU_KEY_ALIAS` = `sankaku-fiz`
- `SANKAKU_KEY_PASSWORD` = password key

File keystore TIDAK PERNAH masuk repo (sudah di `.gitignore`).
Kalau secret belum ada, build tetap jalan memakai kunci debug —
tapi update berikutnya bisa "nabrak" (Android menolak install)
dan Fiz harus uninstall dulu. Jadi buat keystore SEBELUM install
pertama yang mau dipakai jangka panjang.

### Rilis versi baru

1. Naikkan `version:` di `pubspec.yaml` (mis. `0.2.0+2`).
2. Samakan `kAppVersion`/`kAppBuildNumber` di
   `lib/services/update_checker.dart`.
3. Perbarui `version.json` di root repo (field `version`, `build`,
   `changelog`).
4. Push → Actions build → buat Release dengan tag `v0.2.0` →
   APK baru bisa diunduh; aplikasi lama mendeteksinya lewat
   Cek Pembaruan.

## Tes lokal

```sh
flutter pub get
flutter analyze   # harus 0 masalah
flutter test      # harus lolos semua
```

Build APK lokal (`flutter build apk --release`) biasanya gagal di
VM ini (Gradle daemon loopback) — itu keterbatasan VM, bukan kode;
build yang sah adalah lewat GitHub Actions di atas.
