# Lisensi aset dan pihak ketiga

Dokumen ini mencatat asal dan lisensi semua aset yang disertakan di dalam aplikasi. Aplikasi tidak menyertakan
aset berhak cipta tanpa izin.

## Karakter prosedural (bawaan)

Semua karakter "Realistis" dan "Kartun" kecuali satu model GLB di bawah (manusia, anak, robot biru dan robot mungil,
elf, ork, imp, kucing, anjing, kuda) **dibuat oleh kode aplikasi ini sendiri** (`scripts/characters/*_builder.gd`).
Mesh, rig, material, dan tekstur (dibuat dari noise di `procedural_textures.gd`) semuanya orisinal; tidak ada
model, tekstur, atau gambar luar yang dipakai. Lisensinya mengikuti lisensi kode proyek ini.

Catatan: "Realistis" berarti proporsi tubuh manusia yang realistis dalam gaya low-poly buatan kode, bukan
foto-realistis.

## Model GLB bawaan: Robot Ekspresif

| | |
|---|---|
| Berkas | `assets/characters/robot_expressive.glbdata` (GLB asli, hanya diganti ekstensinya agar ikut terekspor sebagai data mentah) |
| Nama | RobotExpressive |
| Pembuat | Tomás Laulhé, dimodifikasi oleh Don McCurdy; sumber koleksi model Quaternius |
| Lisensi | **CC0 1.0 Universal (Domain Publik)**: https://creativecommons.org/publicdomain/zero/1.0/ |
| Isi | 3.237 segitiga, 70 tulang, 14 animasi (Dance, Death, Idle, Jump, No, Punch, Running, Sitting, Standing, ThumbsUp, WalkJump, Walking, Wave, Yes) |

CC0 tidak mewajibkan atribusi; atribusi tetap diberikan sebagai bentuk terima kasih kepada pembuatnya.

## Model yang diimpor pengguna

Model GLB/GLTF yang Anda impor tetap milik Anda atau pemilik aslinya. Aplikasi hanya menyalinnya ke penyimpanan
privat aplikasi (`user://characters/imported/`) tanpa mengubah berkas asli. Anda bertanggung jawab memastikan
Anda berhak memakai model tersebut. Aplikasi tidak mengunggah model ke mana pun.

## Mesin dan perangkat

- **Godot Engine 4.3** — MIT License, © Godot Engine contributors, https://godotengine.org/license
- **Font bawaan Godot (Open Sans)** — Apache License 2.0 (disertakan oleh Godot untuk antarmuka).
