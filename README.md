# Fati-X 3D Animator

Studio animasi 3D untuk Android, dibangun dengan **Godot 4.3** (GDScript, renderer GL Compatibility).
Mode utama: **Offline** (tanpa login/internet) dan **Online** (aset tambahan lewat backend API, Stage 5).

## Status

| Tahap | Isi | Status |
|---|---|---|
| **Stage 1** | Proyek Godot + Android, UI utama, viewport 3D, objek dasar, kontrol kamera | **Kode selesai, 120 tes otomatis lulus.** APK debug dibangun oleh CI; sudah dicoba pengguna di perangkat |
| **Stage 2** | Character Library, import GLB/GLTF, skeleton | **Kode selesai, 357 tes otomatis lulus.** Sudah dicoba pengguna di perangkat |
| **Stage 3** | AnimationPlayer, Movement Library, Pose Editor, IK, Animation Library, blending | **Kode selesai, 432 tes otomatis lulus** (Stage 1: 120, Stage 2: 357). APK dibangun oleh CI; **belum diuji di perangkat** |
| Stage 4 | Timeline, keyframe, blending, track editor | Belum dimulai |
| Stage 5 | Penyimpanan proyek, Offline/Online, unduh aset | Belum dimulai |
| Stage 6 | Animasi kamera, lighting, environment, audio | Belum dimulai |
| Stage 7 | Rendering, ekspor MP4/PNG, backup proyek | Belum dimulai |
| Stage 8 | Optimasi, uji perangkat, rilis | Belum dimulai |

Halaman yang fiturnya belum ada (Proyek Saya, Background Library, Downloads) membuka
halaman status yang menjelaskan stage rencananya. Tidak ada tombol palsu.

### Yang berfungsi di Stage 1

- Home dengan navigasi ke 8 halaman, tema gelap, responsif portrait dan landscape, mendukung notch/safe area.
- Proyek Baru (validasi nama) dan Settings (kualitas grafis Low/Medium/High, skala UI, grid; tersimpan ke `user://settings.cfg`).
- Editor 3D: viewport dengan grid, sumbu XYZ, gizmo orientasi, bayangan.
- Objek dasar: kubus, bola, silinder, kerucut, kapsul, torus, bidang. Tambah, pilih, ganti nama, gandakan, hapus (dengan konfirmasi).
- Panel properti: posisi, rotasi, skala (tombol − / + dan input angka), warna, kekasaran, metalik. Bisa dibuka/ditutup.
- Kamera: orbit (1 jari), zoom (cubit), pan (2 jari), view Perspektif/Depan/Samping/Atas, mode ortografis, fokus ke objek.
- Pilih objek dengan ketukan (uji sinar-segitiga, bukan kotak pembatas).
- Tombol Back Android: kembali satu halaman, dan konfirmasi sebelum meninggalkan editor yang berisi objek.

### Yang berfungsi di Stage 2

- **Character Library** (tab Realistis / Kartun / Milik saya): 23 karakter bawaan dengan thumbnail yang dirender dan di-cache.
  - Manusia: pria, wanita, anak laki-laki/perempuan, atletis, langsing, bertubuh besar, berjas, formal.
  - Kartun/fantasi: kartun pria/wanita/anak, gaya film 3D, robot, elf, ork, imp.
  - Hewan berkaki empat dengan rig sendiri: kucing, anjing, kuda.
  - Satu model GLB berlisensi CC0 (Robot Ekspresif, 14 animasi bawaan model).
- **Skeleton dan rig**: rig humanoid 22 tulang (nama mengikuti profil humanoid Godot) dan rig hewan 20 tulang; kulit berbobot
  (Skeleton3D + MeshInstance3D berskin) dan `AnimationPlayer` dengan animasi dasar **Diam (idle)** dan **Berjalan** yang
  dibuat dari kode (kaki menapak lantai). Skeleton bisa ditampilkan sebagai garis tulang dan daftar tulang hierarkis.
- **Kustomisasi karakter prosedural**: jenis kelamin, usia, gaya, tinggi, bentuk tubuh, ukuran kepala/kaki/lengan, warna kulit/mata/rambut,
  gaya rambut, atasan/bawahan/sepatu (gaya, warna, motif), dan tambahan (telinga elf, tanduk, taring, ekor, antena, mata menyala).
  Simpan ke **Milik saya**, timpa, simpan sebagai baru, atur ulang, hapus (dengan konfirmasi).
- **Impor GLB/GLTF**: dialog berkas atau jalur yang diketik. Divalidasi dulu (header, versi, ukuran ≤ 64 MB, ≤ 600 ribu segitiga,
  ≤ 20 ribu node, URI aman: tanpa `..`, jalur absolut, atau jaringan; GLB tidak boleh merujuk berkas luar), diuji muat, lalu
  **disalin** ke penyimpanan aplikasi. Berkas asli tidak pernah diubah. `.gltf` + `.bin` dikonversi menjadi GLB mandiri.
- **Editor**: menu **+ Objek → Karakter…** membuka pemilih karakter; panel properti karakter memuat pilihan animasi, jeda,
  skeleton, info, dan daftar tulang. Objek baru ditaruh di tempat kosong (tidak menumpuk). Menggandakan karakter ikut menyalin animasinya.
- Perbaikan dari uji perangkat Stage 1: objek baru tidak lagi menumpuk di titik yang sama; ring fokus biru pada tombol toolbar dihilangkan.

### Yang berfungsi di Stage 3

Rincian lengkap, format data, dan batasan: [`docs/STAGE3.md`](docs/STAGE3.md).

- **Movement Library**: 10 gerakan untuk karakter humanoid (diam, berjalan, berlari, melompat, duduk, berdiri, menari, melambai,
  berputar, berbicara) dan 7 untuk hewan berkaki empat. Dibuat dari kode, di tempat, kaki menapak lantai; diuji pada 5 tubuh
  humanoid dan kucing/anjing/kuda (tidak menembus lantai, loop mulus, tanpa lonjakan sendi).
- **Mode Pose** (tombol di panel properti karakter): sentuh titik sendi di viewport untuk memilih, atur rotasi dengan slider
  (**FK**), batas gerak anatomi (bisa dimatikan), cermin kiri-kanan, geser pinggul, **IK dua tulang** untuk tangan dan kaki
  (seret belah ketupat oranye, kunci anggota gerak, putar arah siku/lutut), undo/redo.
- **Pose dan gerakan kustom**: simpan/terapkan/cermin/hapus pose; susun gerakan dari pose kunci dan simpan. Tersimpan di folder
  aplikasi, divalidasi, ditulis atomik, tidak pernah dihapus/ditimpa tanpa konfirmasi.
- **Animation Library** (halaman nyata menggantikan halaman status): pratinjau gerakan pada karakter pilihan, jeda, ulangi, kecepatan,
  geser waktu, **blend** antar gerakan, **campuran per bagian tubuh** (mis. berjalan sambil melambai), kelola gerakan kustom,
  dan "Gunakan di editor 3D".
- Perbaikan dari pengukuran ukuran ponsel: panel dan halaman baru diuji pada 360x780 dan 889x400 satuan UI (ukuran layar ponsel
  sebenarnya), bukan hanya pada jendela desktop.

### Batasan yang diketahui di Stage 3

- Gerakan bawaan **prosedural dan di tempat**, bukan animasi tangan/mocap. Aplikasi **tidak** membuat animasi tulang otomatis dengan AI.
  "Duduk" tanpa kursi. Tidak ada animasi wajah/bibir.
- Batas sendi dan IK hanya untuk rig Fati-X (humanoid/hewan). IK sendiri tidak memaksa batas sendi.
- Model GLB impor: hanya FK di Mode Pose; tidak bisa memakai gerakan pustaka (belum ada retargeting).
- Pose/gerakan kustom belum menjadi bagian file proyek (Stage 5); timeline lengkap dengan kurva dan track editor adalah Stage 4.
- **Belum diuji di perangkat Android.** Titik sendi berukuran sentuh (radius 30 px) tetapi akurasi sentuhan di layar kecil dan
  performa ponsel kelas bawah perlu dicoba langsung.

### Batasan yang diketahui di Stage 2

- **"Realistis" = proporsi tubuh realistis dalam gaya low-poly buatan kode**, bukan foto-realistis. Untuk model detail, impor GLB sendiri.
- Pada Stage 2 hanya ada idle dan walk; gerakan lain, editor pose, dan blending ditambahkan di Stage 3 (lihat di atas).
  Aplikasi **tidak** membuat animasi tulang otomatis dengan AI.
- Model GLB impor ditampilkan apa adanya (tidak ada kustomisasi pakaian/material per bagian). Animasinya adalah milik model.
- Memilih berkas di Android memakai `FileDialog` Godot dan izin akses penyimpanan (`READ_EXTERNAL_STORAGE` /
  `MANAGE_EXTERNAL_STORAGE`, diminta saat ketuk Impor). **Belum diuji di perangkat**; bila dialog tidak menampilkan berkas,
  ketik jalur penuh (mis. `/storage/emulated/0/Download/model.glb`). `MANAGE_EXTERNAL_STORAGE` dibatasi kebijakan Google Play:
  untuk rilis toko, pemilih berkas SAF (plugin Kotlin) dijadwalkan sebelum Stage 8.
- Performa membangun karakter di GPU/CPU ponsel belum diukur; pratinjau membangun ulang karakter 0,15 detik setelah slider berhenti.

### Batasan yang diketahui di Stage 1

- **Isi editor belum tersimpan.** Penyimpanan proyek ada di Stage 5; editor memperingatkan sebelum keluar.
- Belum ada gizmo transformasi di viewport; objek dipindah lewat panel properti.
- Pengujian otomatis memakai Godot + OpenGL software (Mesa). Stage 1 dan 2 sudah dicoba pengguna di perangkat,
  tetapi performa GPU ponsel kelas bawah dan notch belum diukur secara sistematis.

## Menjalankan tes

Butuh Godot 4.3, `xvfb`, dan Mesa (`libgl1-mesa-dri`).

```bash
export GODOT=/path/ke/godot          # binary Godot 4.3
"$GODOT" --headless --path . --import  # sekali, untuk membuat cache import
bash tests/run_tests.sh                # Stage 1 (120: navigasi, objek, picking, kamera, gesture, pengaturan) + Stage 2 (357: karakter, skin, animasi, pustaka, impor, UI)
                                       # + Stage 3 (432: gerakan, pose, batas sendi, IK, penyimpanan, campuran, Mode Pose, Animation Library, tata letak ponsel)
bash tests/run_tests.sh stage3         # hanya tes Stage 3 (juga: stage1, stage2); sekitar 2 menit
bash tests/run_screenshots.sh build/screenshots   # tangkapan layar ukuran ponsel (landscape + portrait)
SHOTS_ONLY=3 bash tests/run_screenshots.sh build/screenshots   # hanya halaman Stage 3
```

Jangan memakai `--headless` untuk tes: jendela headless tidak bisa diubah ukurannya dan renderer-nya dummy.
Tes dijalankan di Xvfb dengan OpenGL software, sehingga mesh, viewport, dan input diuji pada renderer sungguhan.

## Build APK (GitHub Actions)

Workflow: `.github/workflows/build-android.yml`

1. **test**: memasang Godot (dengan verifikasi SHA-512), menjalankan tes, mengunggah tangkapan layar.
2. **debug-apk**: memasang export templates + Android SDK, membuat keystore debug sementara, mengekspor
   `fatix-x-3d-animator-debug.apk`, memeriksa isi APK, dan mengunggahnya sebagai artifact.
3. **release-apk**: hanya untuk tag `v*` atau dijalankan manual, **hanya jika secret keystore terisi**.
   Tanpa secret, job ini melewati langkah build dengan peringatan. APK release tidak pernah ditandatangani dengan kunci debug.

### Menyiapkan APK release

```bash
keytool -genkeypair -v -keystore fatix-release.keystore -storetype PKCS12 \
  -alias fatix -keyalg RSA -keysize 4096 -validity 36500
base64 -w0 fatix-release.keystore    # isi nilai ini ke secret RELEASE_KEYSTORE_BASE64
```

Isi tiga secret di *Settings → Secrets and variables → Actions*:

| Secret | Isi |
|---|---|
| `RELEASE_KEYSTORE_BASE64` | keluaran `base64` di atas |
| `RELEASE_KEYSTORE_USER` | alias kunci (`fatix`) |
| `RELEASE_KEYSTORE_PASSWORD` | password keystore |

**Simpan keystore di tempat aman.** Kehilangan keystore berarti pembaruan aplikasi tidak bisa lagi dipasang di atas versi lama.
Jangan commit berkas `.keystore`/`.jks` (sudah ada di `.gitignore`).

### Build lokal

Butuh Godot 4.3 + export templates, JDK 17, dan Android SDK (platform 34, build-tools 34.0.0).
Atur path SDK/JDK dan keystore di *Editor → Editor Settings → Export → Android*, lalu:

```bash
"$GODOT" --headless --path . --export-debug "Android" build/fatix-x-3d-animator-debug.apk
```

## Struktur kode

```
project.godot            konfigurasi (autoload Settings, orientasi sensor, GL Compatibility)
export_presets.cfg       preset export Android (arm64-v8a, min SDK bawaan Godot 4.3, package com.fatix.animator3d)
scenes/main.tscn         satu scene root; halaman dibuat dari kode
scripts/core/            pengaturan aplikasi (autoload), skala layar, safe area
scripts/editor/          kamera orbit, grid/sumbu, objek 3D, dunia (stage), panel viewport + gesture
scripts/characters/      rig, pembangun karakter, pustaka, impor GLB, gerakan bawaan (basic_animations, human_motions, quad_motions)
scripts/animation/       data pose, batas sendi, IK dua tulang, penyimpanan pose/klip kustom, pencampur gerakan
scripts/pose/            sesi dan gizmo Mode Pose
scripts/ui/              tema, navigasi (main.gd), panel properti, input angka
scripts/ui/pages/        Home, Proyek Baru, Settings, Editor, halaman status
scripts/ci/              pemasangan Godot/SDK dan verifikasi APK untuk CI
tests/                   tes otomatis dan tangkapan layar
```

Modul berikutnya (`timeline`, `audio`, `storage`, `online`, `render`)
akan ditambahkan sebagai folder terpisah di `scripts/` pada stage masing-masing.

## Catatan teknis untuk stage berikutnya

- Kotlin hanya bisa dipakai dengan **build Gradle** Godot (`gradle_build/use_gradle_build=true`). Stage 1
  memakai export tanpa Gradle (lebih sederhana dan cepat). Peralihan akan dilakukan saat Kotlin benar-benar
  dibutuhkan (mis. pemilih file SAF untuk impor audio, encoder MP4 berbasis MediaCodec di Stage 7).
- Aset karakter (Stage 2) harus berlisensi jelas (CC0 atau buatan sendiri) dan dicatat di `docs/LICENSES.md`.
- Kunci API pihak ketiga tidak boleh ada di APK; layanan Online (Stage 5) hanya berbicara dengan backend sendiri lewat HTTPS.
