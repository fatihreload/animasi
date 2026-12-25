# Stage 3: Movement Library, Pose Editor, IK, Animation Library

Dokumen ini menjelaskan cara kerja Stage 3 dan batasannya. Ringkasan status ada di `README.md`.

## Yang ditambahkan

| Bagian | Berkas utama |
|---|---|
| 10 gerakan bawaan (humanoid) dan 7 (hewan) | `scripts/characters/basic_animations.gd`, `human_motions.gd`, `quad_motions.gd` |
| Data pose, batas sendi, IK dua tulang | `scripts/animation/pose_data.gd`, `joint_limits.gd`, `two_bone_ik.gd`, `rig_info.gd` |
| Penyimpanan pose dan gerakan kustom | `scripts/animation/pose_store.gd`, `custom_clip.gd` |
| Campuran gerakan per bagian tubuh | `scripts/animation/clip_mixer.gd` |
| Mode Pose di editor (sesi, gizmo, panel) | `scripts/pose/pose_session.gd`, `pose_gizmo.gd`, `scripts/ui/pose_panel.gd` |
| Halaman Animation Library | `scripts/ui/pages/animations_page.gd` |
| Blending antar gerakan | `CharacterObject.play_animation(name, blend)` dan `blend_time` |

## Gerakan bawaan

Humanoid: Diam, Berjalan, Berlari, Melompat, Duduk, Berdiri (dari duduk), Menari, Melambai, Berputar, Berbicara.
Hewan berkaki empat: Diam, Berjalan, Berlari, Melompat, Duduk, Berdiri, Berputar.

Semua klip **dibuat dari kode** (fungsi pose per fase waktu lalu dibakar menjadi `Animation` dengan 36 sampel per siklus).
Bukan hasil AI dan bukan motion capture. Klip dijalankan di tempat (tidak memindahkan karakter); kaki menapak lantai
(ketinggian pinggul dikoreksi dari posisi telapak). "Duduk" tidak memakai kursi: karakter jongkok/duduk di udara dengan pinggul
turun, dan kaki tetap di tempat.

## Mode Pose

Masuk dari panel properti karakter: **Mode Pose (edit sendi dan IK)**. Selama mode ini animasi dijeda dan seleksi objek dikunci.

- **Sendi (FK)**: ketuk titik biru di viewport atau pilih sendi dari daftar; atur rotasi X/Y/Z dengan slider. Batas gerak anatomi
  bisa dimatikan. Opsi cermin kiri-kanan. Pinggul bisa digeser (titik hijau).
- **IK**: belah ketupat oranye di pergelangan tangan/kaki bisa diseret; tombol *Kunci* menahan ujung anggota gerak di tempat saat
  badan digeser; slider swivel memutar arah siku/lutut.
- **Pose**: simpan, terapkan, cermin, hapus pose (hapus meminta konfirmasi).
- **Gerakan**: susun klip dari beberapa pose kunci (waktu per kunci), pratinjau, simpan sebagai gerakan kustom. Timeline lengkap
  (kurva, trek, blending lanjutan) adalah Stage 4.
- Undo/redo (maks. 40 langkah; gerakan beruntun dari satu seretan digabung).

### Batas gerak dan IK

`joint_limits.gd` berisi tabel derajat per tulang (sisi kiri; sisi kanan dicerminkan). Batas itu pedoman anatomi sederhana,
bukan simulasi medis. IK analitik dua tulang (hukum kosinus) menjepit target yang tak terjangkau ke jangkauan maksimum dan
**tidak memaksakan batas sendi**; arah tekukan ditentukan dari titik pole supaya siku/lutut menekuk ke arah wajar.

## Format data

Pose, `user://poses/<id>.json`:

```json
{"version": 1, "name": "Tangan terangkat", "rig": "humanoid",
 "bones": {"RightUpperArm": [x, y, z, w]}, "hips": [x, y, z]}
```

Gerakan kustom, `user://animations/<id>.json`:

```json
{"version": 1, "kind": "keys", "name": "...", "rig": "humanoid", "loop": true, "smooth": true, "loop_gap": 0.5,
 "keys": [{"t": 0.0, "pose": {...}}, {"t": 0.8, "pose": {...}}]}
{"version": 1, "kind": "mix", "name": "...", "rig": "humanoid", "loop": true, "a": "walk", "b": "wave", "mask": "right_arm"}
```

Campuran menyimpan **resep** (dua id klip dan bagian tubuh), bukan hasil bakar, sehingga bisa memakai klip kustom lain
(campuran dari campuran). Saat karakter dimuat, campuran diselesaikan berulang sampai semua dependensi tersedia.

### Keamanan data

- Id divalidasi (huruf kecil, angka, `_`, `-`; maks. 80 karakter), tidak pernah dipakai sebagai jalur bebas.
- Isi berkas divalidasi sebelum dipakai: versi, panjang nama, angka berhingga, kuaternion tidak nol, nama tulang, batas jumlah kunci.
- Penulisan atomik (berkas sementara lalu rename).
- Aplikasi **tidak pernah menghapus atau menimpa otomatis**. Hapus hanya lewat tombol yang menampilkan konfirmasi; menimpa
  hanya dengan id eksplisit ("Simpan ulang" gerakan yang sedang diedit). Berkas rusak dilewati dan dilaporkan, tidak dihapus.
- Tidak ada pengiriman data ke internet.

## Animation Library

Halaman dari Home. Pratinjau karakter bawaan atau buatan sendiri (rig Fati-X), dengan:

- daftar gerakan bawaan per kategori, dan gerakan kustom milik pengguna (hapus dengan konfirmasi);
- jeda, ulangi (loop), kecepatan 0,25x sampai 2x, geser waktu;
- **blend**: durasi transisi (0 sampai 1 dtk) saat berpindah gerakan sementara satu gerakan berjalan;
- **campuran**: ambil bagian tubuh (lengan kanan/kiri, kedua lengan, kepala, badan atas, kaki; hewan: kepala, kepala+ekor, kaki
  depan/belakang/semua) dari gerakan kedua dan sisanya dari gerakan pertama. Contoh: berjalan sambil melambai.
- **Gunakan di editor 3D** membuka editor dengan karakter itu dan memutar gerakan yang dipilih.

## Batasan yang diketahui

- Gerakan bawaan prosedural dan di tempat; kualitasnya bukan setara animasi tangan atau mocap. Tidak ada AI yang membuat
  animasi tulang otomatis.
- Tidak ada animasi wajah/bibir (rig tidak punya tulang wajah).
- Model GLB impor: hanya FK di Mode Pose (tanpa IK, tanpa batas sendi), dan tidak bisa memakai klip pustaka (belum ada
  retargeting). Animasi bawaan filenya tetap bisa diputar dari Character Library.
- Pose/gerakan kustom tersimpan di penyimpanan aplikasi per rig (humanoid atau hewan), belum menjadi bagian dari file proyek:
  penyimpanan proyek baru ada di Stage 5. Isi editor 3D belum tersimpan (sama seperti Stage 1).
- Belum diuji di perangkat Android sungguhan: yang terverifikasi adalah tes otomatis (Godot + OpenGL software) dan
  pengukuran tata letak pada ukuran ponsel (360x780 dan 889x400 satuan UI). Sentuhan nyata pada titik sendi di layar kecil
  dan performa ponsel kelas bawah perlu diuji manual.

## Menjalankan tes

```bash
GODOT=/path/ke/godot bash tests/run_tests.sh stage3        # sekitar 90-120 detik
GODOT=/path/ke/godot SHOTS_ONLY=3 bash tests/run_screenshots.sh build/screenshots   # hanya tangkapan layar Stage 3
```

`tests/clip_sheet.gd` adalah alat bantu pengembangan yang merender strip gambar tiap klip (tampak samping dan 3/4) untuk
memeriksa gerakan secara visual; lihat komentar di berkasnya.
