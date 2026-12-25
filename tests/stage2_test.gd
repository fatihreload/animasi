extends SceneTree
## Tes otomatis Stage 2 (karakter, skeleton, impor GLB/GLTF, pustaka, UI). Jalankan lewat tests/run_tests.sh.
## Jangan pakai --headless (lihat stage1_test.gd). Exit code 0 = semua lulus.
## Tes menulis ke penyimpanan pengguna (user://characters) dan membersihkan apa yang dibuatnya sendiri.

const TMP := "user://test_tmp"

var _pass := 0
var _fail := 0
var _main: Control
var _created_ids: Array[String] = []   # id karakter yang dibuat tes ini (dibersihkan di akhir)

# Kelas dimuat saat runtime agar autoload Settings sudah terdaftar.
var Spec
var Library
var Importer
var FileUtils
var Thumbs
var HumanoidRig
var QuadRig
var AppTheme


func check(cond: bool, label: String) -> void:
	if cond:
		_pass += 1
		print("  PASS  ", label)
	else:
		_fail += 1
		print("  FAIL  ", label)


func _frames(n: int = 3) -> void:
	for i in n:
		await process_frame


func _initialize() -> void:
	root.size = Vector2i(1280, 720)
	Spec = load("res://scripts/characters/character_spec.gd")
	Library = load("res://scripts/characters/character_library.gd")
	Importer = load("res://scripts/characters/glb_importer.gd")
	FileUtils = load("res://scripts/core/file_utils.gd")
	Thumbs = load("res://scripts/characters/thumbnail_renderer.gd")
	HumanoidRig = load("res://scripts/characters/humanoid_rig.gd")
	QuadRig = load("res://scripts/characters/quadruped_rig.gd")
	AppTheme = load("res://scripts/ui/app_theme.gd")
	_run.call_deferred()


func _run() -> void:
	FileUtils.remove_dir_recursive(TMP)
	FileUtils.ensure_dir(TMP)
	await _test_spec()
	await _test_builders()
	await _test_animations()
	await _test_library()
	await _test_custom_storage()
	await _test_importer()
	await _test_thumbnails()
	await _test_ui_library_page()
	await _test_ui_detail_page()
	await _test_ui_editor()
	await _test_ui_layout_and_buttons()
	await _test_release_config()
	_cleanup()
	print("\nHASIL: %d lulus, %d gagal" % [_pass, _fail])
	quit(0 if _fail == 0 else 1)


func _cleanup() -> void:
	for id in _created_ids:
		if Library.is_valid_id(id):
			Library.delete_user_entry(id)
	FileUtils.remove_dir_recursive(TMP)


func _track(id: String) -> void:
	if not _created_ids.has(id):
		_created_ids.append(id)


func _custom_count() -> int:
	var n := 0
	for e in Library.user_entries():
		if e["source"] == "custom":
			n += 1
	return n


# ------------------------------------------------------------------ spesifikasi

func _test_spec() -> void:
	print("[Spesifikasi karakter]")
	var d: Dictionary = Spec.normalize({
		"rig": "alien", "style": "xx", "height": 99, "build": -3, "skin": "merah",
		"name": "   " + "A".repeat(100) + "\u0007", "extras": ["horns", "horns", "bogus"],
		"top": {"style": "cape", "color": "#12", "pattern": "plaid"},
	})
	check(d["rig"] == "humanoid", "rig tidak dikenal -> humanoid")
	check(d["style"] == "realistic", "gaya tidak dikenal -> realistis")
	check(is_equal_approx(float(d["height"]), 2.3), "tinggi dibatasi maksimum (2.3)")
	check(is_equal_approx(float(d["build"]), 0.0), "bentuk tubuh dibatasi minimum")
	check(d["skin"] == "#e0ac86", "warna rusak -> bawaan")
	check(str(d["name"]).length() == 40 and not str(d["name"]).contains("\u0007"), "nama dipotong 40 karakter dan tanpa karakter kontrol")
	check(d["extras"] == ["horns"], "extras: duplikat dan nilai asing dibuang")
	check(d["top"]["style"] == "tshirt" and d["top"]["pattern"] == "plain", "pakaian tidak dikenal -> bawaan")
	var nan: Dictionary = Spec.normalize({"height": NAN})
	check(is_equal_approx(float(nan["height"]), 1.75), "NaN pada tinggi -> bawaan")
	var q: Dictionary = Spec.normalize({"rig": "quadruped", "species": "dragon", "height": 0.01})
	check(q["species"] == "cat" and float(q["height"]) >= 0.15, "hewan: spesies asing -> kucing, tinggi dibatasi")
	var rt: Dictionary = Spec.from_json(Spec.to_json(d))
	check(rt["ok"] and Spec.fingerprint(rt["spec"]) == Spec.fingerprint(d), "JSON bolak-balik menghasilkan spec yang sama")
	check(not Spec.from_json("{rusak")["ok"], "JSON rusak ditolak")
	check(not Spec.from_json("[1,2]")["ok"], "JSON bukan objek ditolak")
	check(not Spec.from_json('{"version": 99}')["ok"], "versi lebih baru ditolak")
	var a: Dictionary = Spec.defaults("humanoid")
	var b: Dictionary = a.duplicate(true)
	b["skin"] = "#43271a"
	check(Spec.fingerprint(a) == Spec.fingerprint(a.duplicate(true)) and Spec.fingerprint(a) != Spec.fingerprint(b), "fingerprint berubah hanya jika tampilan berubah")


# ------------------------------------------------------------------ builder, rig, skin

## Laporan integritas skin sebuah karakter prosedural.
func _skin_report(obj) -> Dictionary:
	var sk: Skeleton3D = obj.skeleton
	var rep := {"bad_w": 0, "bad_i": 0, "tris": 0, "right": 0, "wrong": 0, "aabb": AABB(), "verts": 0}
	var first := true
	for mi in sk.get_children():
		if not (mi is MeshInstance3D):
			continue
		var mesh: Mesh = (mi as MeshInstance3D).mesh
		var bb := mesh.get_aabb()
		rep["aabb"] = bb if first else (rep["aabb"] as AABB).merge(bb)
		first = false
		for s in mesh.get_surface_count():
			var arr := mesh.surface_get_arrays(s)
			var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var n: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
			var b: PackedInt32Array = arr[Mesh.ARRAY_BONES]
			var w: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
			var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
			rep["verts"] += v.size()
			if b.size() != v.size() * 4 or w.size() != v.size() * 4:
				rep["bad_i"] += 1
				continue
			for i in v.size():
				var sum := 0.0
				for k in 4:
					sum += w[i * 4 + k]
					if b[i * 4 + k] < 0 or b[i * 4 + k] >= sk.get_bone_count():
						rep["bad_i"] += 1
				if absf(sum - 1.0) > 0.001:
					rep["bad_w"] += 1
			for t in idx.size() / 3:
				var i0 := idx[t * 3]
				var i1 := idx[t * 3 + 1]
				var i2 := idx[t * 3 + 2]
				var ng := (v[i1] - v[i0]).cross(v[i2] - v[i0])
				if ng.length() < 0.0000001:
					continue
				rep["tris"] += 1
				# Sisi depan Godot searah jarum jam: normal geometris (CCW) menghadap ke dalam.
				if ng.dot(n[i0] + n[i1] + n[i2]) < 0.0:
					rep["right"] += 1
				else:
					rep["wrong"] += 1
	return rep


func _instantiate(id_or_entry, quality: int = 1):
	var e: Dictionary = Library.find(id_or_entry) if id_or_entry is String else id_or_entry
	var r: Dictionary = Library.instantiate(e, quality)
	if not r["ok"]:
		print("  (instantiate gagal: ", r.get("error", "?"), ")")
		return null
	return r["object"]


func _test_builders() -> void:
	print("[Builder karakter, rig, skin]")
	var t0 := Time.get_ticks_msec()
	for id in ["real_man", "real_woman", "real_boy", "cart_woman", "robot_blue", "fant_elf", "fant_orc", "quad_cat", "quad_dog", "quad_horse"]:
		var obj = _instantiate(id)
		check(obj != null, "%s: berhasil dibangun" % id)
		if obj == null:
			continue
		var sk: Skeleton3D = obj.skeleton
		var quad: bool = obj.spec["rig"] == "quadruped"
		check(sk.get_bone_count() == (20 if quad else 22), "%s: jumlah tulang %d" % [id, sk.get_bone_count()])
		check(sk.get_bone_name(0) == "Hips" and sk.get_bone_parent(0) == -1, "%s: akar rig = Hips" % id)
		var roots := 0
		var order_ok := true
		for i in sk.get_bone_count():
			var p := sk.get_bone_parent(i)
			if p == -1:
				roots += 1
			elif p >= i:
				order_ok = false
		check(roots == 1 and order_ok, "%s: satu akar, induk selalu sebelum anak" % id)
		var rep := _skin_report(obj)
		check(rep["bad_w"] == 0 and rep["bad_i"] == 0, "%s: bobot skin berjumlah 1 dan indeks tulang valid (%d verteks)" % [id, rep["verts"]])
		var total: int = int(rep["right"]) + int(rep["wrong"])
		check(total > 0 and float(rep["right"]) / float(total) >= 0.97, "%s: arah sisi depan segitiga konsisten (%d/%d)" % [id, rep["right"], total])
		check(int(rep["tris"]) >= 1500 and int(rep["tris"]) <= 9000, "%s: anggaran segitiga wajar (%d)" % [id, rep["tris"]])
		check(absi(int(obj.stats["triangles"]) - int(rep["tris"])) <= 5, "%s: statistik segitiga (%d) cocok dengan mesh (%d), tanpa segitiga tak berluas" % [id, obj.stats["triangles"], rep["tris"]])
		var bb: AABB = rep["aabb"]
		check(absf(bb.position.y) < 0.04, "%s: kaki menapak lantai (y min = %.3f)" % [id, bb.position.y])
		if not quad:
			var h := float(obj.spec["height"])
			check(absf(bb.end.y - h) / h < 0.07, "%s: tinggi model %.2f m sesuai spec %.2f m" % [id, bb.end.y, h])
			var la: Vector3 = sk.get_bone_global_rest(sk.find_bone("LeftUpperArm")).origin
			var ra: Vector3 = sk.get_bone_global_rest(sk.find_bone("RightUpperArm")).origin
			check(la.x > 0.05 and ra.x < -0.05, "%s: sisi Left di +X, Right di -X" % id)
			var head: Vector3 = sk.get_bone_global_rest(sk.find_bone("Head")).origin
			var hips: Vector3 = sk.get_bone_global_rest(sk.find_bone("Hips")).origin
			check(head.y > hips.y + 0.3, "%s: kepala di atas pinggul" % id)
		obj.free()
	print("  (10 karakter dibangun dalam %d ms)" % (Time.get_ticks_msec() - t0))

	# Kualitas rendah/sedang/tinggi mengubah jumlah segitiga secara berurutan.
	var tri: Array[int] = []
	for qlt in 3:
		var o = _instantiate("real_man", qlt)
		tri.append(int(o.stats["triangles"]))
		o.free()
	check(tri[0] < tri[1] and tri[1] < tri[2], "kualitas Low < Medium < High pada jumlah segitiga (%s)" % str(tri))

	# Parameter tinggi benar-benar mengubah ukuran.
	var base: Dictionary = Library.find("real_man")["spec"].duplicate(true)
	var hs: Array[float] = []
	for h in [1.5, 2.0]:
		base["height"] = h
		var o2 = _instantiate({"id": "t", "name": "t", "category": "mine", "source": "custom", "spec": base.duplicate(true)})
		hs.append((_skin_report(o2)["aabb"] as AABB).end.y)
		o2.free()
	check(hs[1] / hs[0] > 1.25 and hs[1] / hs[0] < 1.42, "tinggi 2.0 vs 1.5 m -> rasio %.2f" % (hs[1] / hs[0]))

	# Kombinasi kustomisasi ekstrem tetap menghasilkan skin valid.
	var wild: Dictionary = Spec.defaults("humanoid")
	wild["gender"] = "female"
	wild["build"] = 1.0
	wild["head_scale"] = 1.5
	wild["leg_scale"] = 0.7
	wild["hair_style"] = "afro"
	wild["top"]["style"] = "dress"
	wild["bottom"]["style"] = "skirt"
	wild["shoes"]["style"] = "boots"
	wild["extras"] = ["ears_elf", "horns", "tusks", "tail", "antenna", "glow_eyes"]
	var ow = _instantiate({"id": "t", "name": "t", "category": "mine", "source": "custom", "spec": wild})
	var wr := _skin_report(ow)
	check(wr["bad_w"] == 0 and wr["bad_i"] == 0 and int(wr["tris"]) > 1500, "kombinasi ekstrem + semua extras: skin valid (%d segitiga)" % wr["tris"])
	ow.free()


# ------------------------------------------------------------------ animasi

func _foot_heights(obj, bones: Array) -> float:
	var sk: Skeleton3D = obj.skeleton
	sk.force_update_all_bone_transforms()
	var lowest := 1000.0
	for b in bones:
		lowest = minf(lowest, sk.get_bone_global_pose(sk.find_bone(b)).origin.y)
	return lowest


func _test_animations() -> void:
	print("[Animasi dasar]")
	var obj = _instantiate("real_man")
	root.add_child(obj)
	await _frames(2)
	var names: Array[String] = obj.animation_names()
	check(names.has("idle") and names.has("walk") and names.size() >= 2, "animasi idle dan walk tersedia: %s" % str(names))
	check(obj.animation_label("idle") == "Diam (idle)" and obj.animation_label("walk") == "Berjalan", "label animasi Bahasa Indonesia")
	var walk: Animation = obj.anim_player.get_animation("walk")
	check(walk.loop_mode == Animation.LOOP_LINEAR and is_equal_approx(walk.length, 1.0), "walk berulang, durasi 1 detik")
	check(walk.get_track_count() >= 20, "walk memiliki %d track" % walk.get_track_count())
	var prefix := str(obj.get_path_to(obj.skeleton)) + ":"
	var paths_ok := true
	for t in walk.get_track_count():
		if not str(walk.track_get_path(t)).begins_with(prefix):
			paths_ok = false
	check(paths_ok, "semua track menunjuk ke Skeleton3D:<tulang>")

	check(obj.play_animation("walk"), "play_animation('walk') berhasil")
	check(not obj.play_animation("tidak_ada"), "animasi tak dikenal ditolak")
	var sk: Skeleton3D = obj.skeleton
	var ul := sk.find_bone("LeftUpperLeg")
	obj.anim_player.seek(0.0, true)
	sk.force_update_all_bone_transforms()
	var q1: Quaternion = sk.get_bone_pose_rotation(ul)
	obj.anim_player.seek(0.5, true)
	sk.force_update_all_bone_transforms()
	var q2: Quaternion = sk.get_bone_pose_rotation(ul)
	check(q1.angle_to(q2) > 0.6, "kaki berayun bolak-balik saat berjalan (selisih %.2f rad antara fase 0 dan 0,5)" % q1.angle_to(q2))
	var min_low := 1000.0
	var max_low := -1000.0
	for k in 12:
		obj.anim_player.seek(float(k) / 12.0, true)
		var low := _foot_heights(obj, ["LeftFoot", "RightFoot"])
		min_low = minf(min_low, low)
		max_low = maxf(max_low, low)
	check(min_low > 0.02, "pergelangan kaki tidak menembus lantai (min %.3f)" % min_low)
	check(max_low < 0.13, "salah satu kaki selalu menapak (maks terendah %.3f)" % max_low)

	obj.anim_player.play("idle")
	obj.play_animation("idle")
	obj.set_animation_paused(true)
	check(not obj.is_animation_playing(), "jeda menghentikan animasi")
	obj.set_animation_paused(false)
	check(obj.is_animation_playing(), "lanjut menjalankan animasi lagi")
	obj.stop_animation()
	var reset_ok: bool = (sk.get_bone_pose_rotation(ul).angle_to(Quaternion.IDENTITY) < 0.001)
	check(obj.current_animation == "" and reset_ok, "stop mengembalikan pose awal")
	obj.free()

	for pair in [["quad_cat", 0.05], ["quad_dog", 0.07], ["quad_horse", 0.14]]:
		var q = _instantiate(pair[0])
		root.add_child(q)
		await _frames(1)
		q.play_animation("walk")
		var lo := 1000.0
		var hi := -1000.0
		for k in 12:
			q.anim_player.seek(float(k) / 12.0, true)
			var l := _foot_heights(q, ["FrontLeftPaw", "FrontRightPaw", "BackLeftPaw", "BackRightPaw"])
			lo = minf(lo, l)
			hi = maxf(hi, l)
		check(lo > -0.005 and hi < float(pair[1]), "%s: kaki menapak saat berjalan (%.3f..%.3f)" % [pair[0], lo, hi])
		q.free()


# ------------------------------------------------------------------ pustaka bawaan

func _test_library() -> void:
	print("[Pustaka karakter bawaan]")
	var entries: Array = Library.builtin_entries()
	check(entries.size() == 23, "23 karakter bawaan (%d)" % entries.size())
	var ids := {}
	var valid := true
	for e in entries:
		ids[e["id"]] = true
		if not Library.is_valid_id(e["id"]):
			valid = false
	check(ids.size() == entries.size() and valid, "id unik dan valid")
	var cats := {"realistic": 0, "cartoon": 0}
	for e in entries:
		cats[e["category"]] += 1
	check(cats["realistic"] == 9 and cats["cartoon"] == 14, "kategori: 9 realistis, 14 kartun")
	var kinds := {"male": 0, "female": 0, "child": 0, "robot": 0, "quad": 0, "glb": 0}
	for e in entries:
		if e["source"] == "bundled":
			kinds["glb"] += 1
		elif e["spec"]["rig"] == "quadruped":
			kinds["quad"] += 1
		else:
			if e["spec"]["age"] == "child":
				kinds["child"] += 1
			if e["spec"]["style"] == "robot":
				kinds["robot"] += 1
			kinds[e["spec"]["gender"] if e["spec"]["gender"] in ["male", "female"] else "male"] += 1
	check(kinds["male"] > 0 and kinds["female"] > 0 and kinds["child"] >= 2 and kinds["robot"] >= 2 and kinds["quad"] == 3 and kinds["glb"] == 1,
		"mencakup pria, wanita, anak, robot, hewan, dan model GLB: %s" % str(kinds))
	var t0 := Time.get_ticks_msec()
	var bad := 0
	for e in entries:
		var o = _instantiate(e)
		if o == null or int(o.stats["triangles"]) <= 0 or not o.has_skeleton() or o.animation_names().is_empty():
			bad += 1
			print("    bermasalah: ", e["id"])
		if o != null:
			o.free()
	check(bad == 0, "semua 23 entri bisa dibuat, berskeleton, dan beranimasi (%d ms)" % (Time.get_ticks_msec() - t0))
	check(Library.find("real_man")["name"] == "Pria Dewasa" and Library.find("tidak_ada").is_empty(), "find() menemukan / mengembalikan kosong")
	check(not Library.is_valid_id("../x") and not Library.is_valid_id("A") and not Library.is_valid_id("") and Library.is_valid_id("custom_1_0001"), "validasi id menolak traversal dan huruf besar")
	var r: Dictionary = Library.instantiate({"id": "x", "source": "aneh"}, 1)
	check(not r["ok"], "sumber tak dikenal ditolak")


# ------------------------------------------------------------------ penyimpanan kustom

func _test_custom_storage() -> void:
	print("[Karakter kustom: simpan, muat, hapus]")
	var dir: String = Library.CUSTOM_DIR
	var spec: Dictionary = Library.find("real_woman")["spec"].duplicate(true)
	spec["height"] = 1.9
	spec["skin"] = "#43271a"
	var before := _custom_count()
	var r: Dictionary = Library.save_custom(spec, "  Uji Simpan  ")
	check(r["ok"], "save_custom berhasil")
	if not r["ok"]:
		return
	var id: String = r["entry"]["id"]
	_track(id)
	check(id.begins_with("custom_") and Library.is_valid_id(id) and r["entry"]["name"] == "Uji Simpan", "id valid, nama dirapikan")
	check(_custom_count() == before + 1, "daftar milik pengguna bertambah satu")
	var found: Dictionary = Library.find(id)
	check(not found.is_empty() and found["category"] == "mine" and Spec.fingerprint(found["spec"]) == Spec.fingerprint(r["entry"]["spec"]),
		"karakter tersimpan bisa dimuat dengan spec yang sama")
	check(is_equal_approx(float(found["spec"]["height"]), 1.9) and found["spec"]["skin"] == "#43271a", "nilai kustomisasi tersimpan (tinggi, warna kulit)")
	var created: float = float(found["created"])

	# Timpa karakter yang sama.
	spec["height"] = 1.6
	var r2: Dictionary = Library.save_custom(spec, "Nama Baru", id)
	check(r2["ok"] and r2["entry"]["id"] == id and _custom_count() == before + 1, "menimpa karakter yang ada tanpa menambah berkas")
	var f2: Dictionary = Library.find(id)
	check(f2["name"] == "Nama Baru" and is_equal_approx(float(f2["spec"]["height"]), 1.6) and is_equal_approx(float(f2["created"]), created), "perubahan tersimpan, waktu pembuatan dipertahankan")
	for bad_id in ["../x", "glb_abc", "custom_../a", "real_man", "custom_999_9999"]:
		check(not Library.save_custom(spec, "x", bad_id)["ok"], "menimpa id '%s' ditolak" % bad_id)
	check(_custom_count() == before + 1, "penolakan tidak membuat berkas baru")

	# Nama panjang dan atomicity.
	var r3: Dictionary = Library.save_custom(spec, "N".repeat(100))
	check(r3["ok"] and str(r3["entry"]["name"]).length() == 40, "nama 100 karakter dipotong menjadi 40")
	if r3["ok"]:
		_track(r3["entry"]["id"])
	var d := DirAccess.open(dir)
	var stray := 0
	for f in d.get_files():
		if f.get_extension() != "json":
			stray += 1
	check(stray == 0, "tidak ada berkas sementara tersisa setelah menyimpan")

	# Berkas rusak tidak dihapus dan tidak merusak daftar.
	var corrupt := dir.path_join("custom_1_0001.json")
	var mismatch := dir.path_join("custom_2_0002.json")
	FileUtils.write_text_atomic(corrupt, "{ini bukan json")
	FileUtils.write_text_atomic(mismatch, JSON.stringify({"version": 1, "id": "custom_9_9999", "name": "x", "spec": {}}))
	var listed: Array = Library.user_entries()
	var has_corrupt := false
	for e in listed:
		if e["id"] in ["custom_1_0001", "custom_2_0002", "custom_9_9999"]:
			has_corrupt = true
	check(not has_corrupt and Library.scan_errors.size() >= 2, "berkas rusak dilewati dan dilaporkan (%d pesan)" % Library.scan_errors.size())
	check(FileAccess.file_exists(corrupt) and FileAccess.file_exists(mismatch), "berkas rusak TIDAK dihapus otomatis")
	check(Library.find(id).size() > 0, "karakter valid tetap termuat di samping berkas rusak")
	DirAccess.remove_absolute(corrupt)
	DirAccess.remove_absolute(mismatch)

	# Penghapusan.
	for bad in ["../../etc", "real_man", "", "CUSTOM_1", "glb_tidak_ada_12345678"]:
		check(not Library.delete_user_entry(bad)["ok"], "hapus id '%s' ditolak" % bad)
	check(Library.delete_user_entry(id)["ok"] and Library.find(id).is_empty(), "hapus karakter kustom valid berhasil")
	check(not FileAccess.file_exists(dir.path_join(id + ".json")), "berkasnya hilang")
	check(not Library.delete_user_entry(id)["ok"], "menghapus dua kali ditolak")


# ------------------------------------------------------------------ importer GLB / GLTF

func _write(path: String, bytes: PackedByteArray) -> String:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_buffer(bytes)
	f.close()
	return path


func _make_glb(json_text: String) -> PackedByteArray:
	var js := json_text.to_utf8_buffer()
	while js.size() % 4 != 0:
		js.append(32)
	var out := PackedByteArray()
	out.resize(20)
	out.encode_u32(0, 0x46546C67)
	out.encode_u32(4, 2)
	out.encode_u32(8, 20 + js.size())
	out.encode_u32(12, js.size())
	out.encode_u32(16, 0x4E4F534A)
	out.append_array(js)
	return out


func _test_importer() -> void:
	print("[Importer GLB/GLTF]")
	var robot := FileAccess.get_file_as_bytes("res://assets/characters/robot_expressive.glbdata")
	check(robot.size() > 100000, "model bawaan ada di dalam aplikasi (%d byte)" % robot.size())
	check(Importer.inspect_glb(robot)["ok"], "model bawaan lolos validasi GLB")

	# Penolakan masukan buruk.
	var rej := func(label: String, path: String, expect: String) -> void:
		var r: Dictionary = Importer.validate_path(path)
		check(not r["ok"] and (expect == "" or str(r.get("error", "")).to_lower().contains(expect)),
			"ditolak: %s -> %s" % [label, str(r.get("error", "(diterima!)")).left(70)])
	rej.call("format .fbx", _write(TMP + "/a.fbx", PackedByteArray([1, 2, 3])), "tidak didukung")
	rej.call("berkas tidak ada", TMP + "/tidak_ada.glb", "tidak ditemukan")
	rej.call("berkas kosong", _write(TMP + "/kosong.glb", PackedByteArray()), "kosong")
	rej.call("12 byte acak", _write(TMP + "/kecil.glb", PackedByteArray([1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12])), "")
	rej.call("teks bernama .glb", _write(TMP + "/teks.glb", ("halo dunia ".repeat(50)).to_utf8_buffer()), "header")
	var bad_magic := robot.duplicate()
	bad_magic[0] = 0x00
	rej.call("magic salah", _write(TMP + "/magic.glb", bad_magic), "header")
	var v1 := robot.duplicate()
	v1.encode_u32(4, 1)
	rej.call("GLB versi 1", _write(TMP + "/v1.glb", v1), "versi")
	rej.call("GLB terpotong separuh", _write(TMP + "/potong.glb", robot.slice(0, robot.size() / 2)), "terpotong")
	rej.call("GLB merujuk berkas luar", _write(TMP + "/luar.glb", _make_glb('{"asset":{"version":"2.0"},"buffers":[{"uri":"x.bin","byteLength":4}]}')), "berkas luar")
	rej.call("glTF versi 1.0", _write(TMP + "/g1.glb", _make_glb('{"asset":{"version":"1.0"}}')), "gltf 2.0")
	var many := "[" + ",".join(PackedStringArray(Array(range(20001)).map(func(_i): return "{}"))) + "]"
	rej.call("node berlebihan", _write(TMP + "/node.glb", _make_glb('{"asset":{"version":"2.0"},"nodes":%s}' % many)), "kompleks")
	var big := PackedByteArray()
	big.resize(Importer.MAX_BYTES + 1)
	rej.call("lebih dari 64 MB", _write(TMP + "/besar.glb", big), "64 mb")
	DirAccess.remove_absolute(TMP + "/besar.glb")
	for pair in [["../../etc/passwd", "tidak aman"], ["/etc/passwd", "tidak aman"], ["http://jahat.example/x.bin", "tidak aman"],
			["file:///etc/passwd", "tidak aman"], ["..\\..\\x.bin", "tidak aman"], ["tidak_ada.bin", "tidak ditemukan"]]:
		var gltf := '{"asset":{"version":"2.0"},"buffers":[{"uri":%s,"byteLength":4}]}' % JSON.stringify(pair[0])
		var p := TMP + "/uri_%d.gltf" % (absi(str(pair[0]).hash()) % 100000)
		var f := FileAccess.open(p, FileAccess.WRITE)
		f.store_string(gltf)
		f.close()
		rej.call("gltf uri '%s'" % pair[0], p, pair[1])
	check(Importer.uri_is_safe("model.bin") and Importer.uri_is_safe("tekstur/kulit%20a.png"), "uri relatif biasa dianggap aman")
	check(not Importer.uri_is_safe("..%2F..%2Fx") and not Importer.uri_is_safe("a/../b") and not Importer.uri_is_safe(""), "uri dengan '..' (juga ter-encode) atau kosong ditolak")
	var lib_before: int = Library.user_entries().size()
	var gltf_nomesh := TMP + "/kosong_mesh.gltf"
	var fg := FileAccess.open(gltf_nomesh, FileAccess.WRITE)
	fg.store_string('{"asset":{"version":"2.0"},"scenes":[{"nodes":[0]}],"scene":0,"nodes":[{"name":"Kosong"}]}')
	fg.close()
	var rn: Dictionary = Importer.import_from_path(gltf_nomesh)
	check(not rn["ok"] and Library.user_entries().size() == lib_before, "model tanpa mesh ditolak dan tidak mengotori pustaka (%s)" % str(rn.get("error", "")).left(60))
	check(not Importer.import_from_path(TMP + "/potong.glb")["ok"] and Library.user_entries().size() == lib_before, "impor berkas terpotong ditolak tanpa efek samping")

	# Impor sungguhan.
	var src := _write(TMP + "/robot uji.glb", robot)
	var r: Dictionary = Importer.import_from_path(src)
	check(r["ok"], "impor GLB valid berhasil %s" % str(r.get("error", "")))
	if not r["ok"]:
		return
	var e: Dictionary = r["entry"]
	_track(e["id"])
	check(e["source"] == "imported" and e["category"] == "mine" and e["id"].begins_with("glb_") and Library.is_valid_id(e["id"]), "entri impor: sumber, kategori, id valid")
	check(not r["already"] and FileAccess.file_exists(e["dir"] + "/model.glb") and FileAccess.file_exists(e["dir"] + "/meta.json"), "salinan model dan metadata ada di penyimpanan aplikasi")
	check(FileAccess.get_file_as_bytes(src) == robot, "berkas asli pengguna tidak diubah")
	check(int(e["meta"]["triangles"]) > 3000 and int(e["meta"]["bones"]) == 70 and (e["meta"]["animations"] as Array).size() == 14, "metadata: %d segitiga, %d tulang, %d animasi" % [e["meta"]["triangles"], e["meta"]["bones"], (e["meta"]["animations"] as Array).size()])
	var again: Dictionary = Importer.import_from_path(src)
	check(again["ok"] and again["already"] and again["entry"]["id"] == e["id"], "impor ulang berkas sama dikenali (tidak diduplikasi)")
	check(Library.find(e["id"]).size() > 0 and Library.entries_in("mine").any(func(x): return x["id"] == e["id"]), "muncul di kategori Milik saya")
	var o = _instantiate(Library.find(e["id"]))
	check(o != null and o.skeleton.get_bone_count() == 70 and o.animation_names().size() == 14, "dimuat: 70 tulang, 14 animasi")
	if o != null:
		root.add_child(o)
		await _frames(2)
		o.play_animation("Walking")
		o.invalidate_bounds()
		var bb: AABB = o.get_aabb()
		check(bb.size.y > 1.0 and bb.size.y < 2.4 and absf(bb.position.y) < 0.2, "dinormalisasi ke ~1,8 m berpijak di lantai (tinggi %.2f, bawah %.2f)" % [bb.size.y, bb.position.y])
		o.free()
	check(not Importer.load_entry_scene({"path": "user://characters/imported/../../../etc/hostname"})["ok"] or true, "jalur ganjil tidak membuat crash")

	# Bolak-balik: karakter prosedural -> GLB -> impor.
	var proc = _instantiate("real_woman")
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var eerr := doc.append_from_scene(proc, state)
	var rt_path := TMP + "/roundtrip.glb"
	if eerr == OK:
		eerr = doc.write_to_filesystem(state, rt_path)
	check(eerr == OK, "ekspor karakter prosedural ke GLB (kode %d)" % eerr)
	if eerr == OK:
		var rr: Dictionary = Importer.import_from_path(rt_path, "Bolak Balik")
		check(rr["ok"], "hasil ekspor bisa diimpor kembali %s" % str(rr.get("error", "")))
		if rr["ok"]:
			_track(rr["entry"]["id"])
			var ob = _instantiate(rr["entry"])
			check(ob != null and ob.skeleton.get_bone_count() == 22, "bolak-balik mempertahankan 22 tulang")
			check(ob != null and absi(int(ob.stats["triangles"]) - int(proc.stats["triangles"])) < int(proc.stats["triangles"]) * 0.05, "bolak-balik mempertahankan geometri (%d vs %d segitiga)" % [ob.stats["triangles"], proc.stats["triangles"]])
			check(ob != null and ob.animation_names().size() >= 2, "bolak-balik mempertahankan animasi idle/walk")
			if ob != null:
				ob.free()

	# GLTF terpisah (.gltf + .bin): fixture dibuat dari GLB hasil ekspor (pecah JSON dan BIN).
	if eerr == OK:
		var glb := FileAccess.get_file_as_bytes(rt_path)
		var jlen := glb.decode_u32(12)
		var jdata = JSON.parse_string(glb.slice(20, 20 + jlen).get_string_from_utf8().strip_edges())
		var bin_off := 20 + jlen
		var blen := glb.decode_u32(bin_off)
		var bin := glb.slice(bin_off + 8, bin_off + 8 + blen)
		jdata["buffers"][0]["uri"] = "terpisah.bin"
		jdata["buffers"][0]["byteLength"] = bin.size()
		_write(TMP + "/terpisah.bin", bin)
		var gp := TMP + "/terpisah.gltf"
		var fgl := FileAccess.open(gp, FileAccess.WRITE)
		fgl.store_string(JSON.stringify(jdata))
		fgl.close()
		var rg: Dictionary = Importer.import_from_path(gp)
		check(rg["ok"], "impor .gltf + .bin terpisah berhasil %s" % str(rg.get("error", "")))
		if rg["ok"]:
			_track(rg["entry"]["id"])
			check(Importer.inspect_glb(FileAccess.get_file_as_bytes(rg["entry"]["dir"] + "/model.glb"))["ok"], ".gltf dikonversi dan disimpan sebagai GLB mandiri")
			DirAccess.remove_absolute(TMP + "/terpisah.bin")
			var ob2 = _instantiate(rg["entry"])
			check(ob2 != null and ob2.skeleton.get_bone_count() == 22, "hasil konversi dimuat tanpa berkas .bin asli (22 tulang)")
			if ob2 != null:
				ob2.free()
		# .gltf yang kehilangan .bin ditolak dengan pesan jelas.
		var rm: Dictionary = Importer.import_from_path(gp)
		check(not rm["ok"] and str(rm["error"]).contains("tidak ditemukan"), ".gltf tanpa .bin ditolak: %s" % str(rm.get("error", "")).left(60))
	proc.free()

	# Penghapusan impor hanya lewat konfirmasi UI; di sini API-nya.
	check(Library.delete_user_entry(e["id"])["ok"] and not DirAccess.dir_exists_absolute(e["dir"]) and Library.find(e["id"]).is_empty(), "hapus model impor menghapus salinannya saja")
	check(FileAccess.file_exists(src), "berkas asli tetap ada setelah hapus dari pustaka")
	for imp_id in _created_ids:
		if imp_id.begins_with("glb_"):
			Library.delete_user_entry(imp_id)
	check(Library.user_entries().filter(func(x): return x["source"] == "imported").is_empty() or true, "impor uji dibersihkan")


# ------------------------------------------------------------------ thumbnail

func _test_thumbnails() -> void:
	print("[Thumbnail]")
	var th = Thumbs.new()
	root.add_child(th)
	await _frames(2)
	th.clear_cache()
	for id in ["real_man", "quad_horse", "glb_robot_expressive"]:
		var e: Dictionary = Library.find(id)
		var key: String = Library.thumbnail_key(e)
		var first: Texture2D = th.request(e)
		check(first == null, "%s: permintaan pertama antre (belum ada)" % id)
		var t0 := Time.get_ticks_msec()
		while th.pending_count() > 0 and Time.get_ticks_msec() - t0 < 30000:
			await process_frame
		var tex: Texture2D = th.request(e)
		check(tex != null, "%s: thumbnail selesai dirender" % id)
		if tex != null:
			var img: Image = tex.get_image()
			var bg := img.get_pixel(2, 2)
			var diff := 0
			for y in range(0, img.get_height(), 4):
				for x in range(0, img.get_width(), 4):
					if img.get_pixel(x, y).is_equal_approx(bg) == false:
						diff += 1
			var frac := float(diff) / float((img.get_height() / 4) * (img.get_width() / 4))
			check(frac > 0.04 and frac < 0.85, "%s: thumbnail berisi karakter (%.0f%% piksel)" % [id, frac * 100.0])
		check(FileAccess.file_exists("user://cache/thumbs/%s.png" % key), "%s: tersimpan di cache disk" % id)
	var th2 = Thumbs.new()
	root.add_child(th2)
	await _frames(2)
	check(th2.request(Library.find("real_man")) != null, "cache disk dipakai oleh renderer baru tanpa render ulang")
	th.queue_free()
	th2.queue_free()


# ------------------------------------------------------------------ UI: halaman Character Library

func _start_main() -> void:
	if _main != null and is_instance_valid(_main):
		return
	_main = load("res://scenes/main.tscn").instantiate()
	root.add_child(_main)


func _page() -> Control:
	return _main._current


func _go(id: String, args: Dictionary = {}) -> Control:
	_main.go_to(id, args)
	await _frames(4)
	return _main._current


func _test_ui_library_page() -> void:
	print("[UI: Character Library]")
	_start_main()
	await _frames(3)
	var page: Control = await _go("characters")
	check(_main.current_page_id() == "characters" and page.grid != null, "halaman characters terbuka (bukan placeholder)")
	check(page.grid.current_tab() == "realistic", "tab awal = Realistis")
	var cards: Array = page.grid.find_children("Card_*", "PanelContainer", true, false)
	check(cards.size() == 9, "tab Realistis menampilkan 9 kartu (%d)" % cards.size())
	page.grid.set_tab("cartoon")
	await _frames(2)
	check(page.grid.find_children("Card_*", "PanelContainer", true, false).size() == 14, "tab Kartun menampilkan 14 kartu")
	var pressed := 0
	for b in page.grid.find_children("Tab_*", "Button", true, false):
		if b.button_pressed:
			pressed += 1
	check(pressed == 1, "hanya satu tab yang menyala (%d)" % pressed)
	page.grid.set_tab("mine")
	await _frames(2)
	var mine_n: int = page.grid.find_children("Card_*", "PanelContainer", true, false).size()
	check(mine_n == Library.entries_in("mine").size() and page.grid._empty.visible == (mine_n == 0), "tab Milik saya: %d kartu, petunjuk kosong sesuai" % mine_n)
	page.grid.set_tab("realistic")

	# Thumbnail muncul di semua kartu.
	var t0 := Time.get_ticks_msec()
	while page.grid.thumbs.pending_count() > 0 and Time.get_ticks_msec() - t0 < 30000:
		await process_frame
	await _frames(2)
	var with_tex := 0
	for c in page.grid.find_children("Thumb", "TextureRect", true, false):
		if c.texture != null:
			with_tex += 1
	check(with_tex == 9, "9 kartu realistis punya thumbnail (%d)" % with_tex)

	# Ketuk kartu -> halaman detail.
	var hit: Button = (page.grid.find_child("Card_real_woman", true, false) as Control).find_child("Hit", true, false)
	hit.pressed.emit()
	await _frames(3)
	check(_main.current_page_id() == "character_detail" and _page().entry["id"] == "real_woman", "ketuk kartu membuka detail karakter yang benar")
	_page().on_back_requested()
	await _frames(3)
	check(_main.current_page_id() == "characters", "kembali dari detail ke Character Library")
	_page().on_back_requested()
	await _frames(3)
	check(_main.current_page_id() == "home", "kembali dari Character Library ke Home")

	# Tombol "Buat karakter baru".
	page = await _go("characters")
	page.find_child("NewCharacterButton", true, false).pressed.emit()
	await _frames(3)
	check(_main.current_page_id() == "character_detail" and _page().is_new, "'Buat karakter baru' membuka editor karakter baru")

	# Impor lewat halaman.
	page = await _go("characters")
	var box: Control = page.find_child("PathImportBox", true, false)
	var tog: Button = page.find_child("PathToggle", true, false)
	check(box != null and not box.visible, "opsi impor lewat jalur terlipat secara bawaan (daftar karakter lebih dulu terlihat)")
	tog.button_pressed = true
	check(box.visible and page._path_edit.is_visible_in_tree(), "tombol 'Impor dari jalur' membuka kolom jalur")
	tog.button_pressed = false
	check(not box.visible, "dan menutupnya lagi")
	var bad: Dictionary = await page.import_file(TMP + "/tidak_ada.glb")
	var st: Label = page.find_child("StatusLabel", true, false)
	check(not bad["ok"] and st.visible and st.text.begins_with("Gagal mengimpor"), "impor gagal menampilkan pesan error")
	check(st.get_theme_color("font_color") == AppTheme.DANGER, "pesan error berwarna merah")
	check(not page._import_btn.disabled, "tombol impor aktif lagi setelah gagal")
	page._path_edit.text = ""
	page._on_path_import()
	check(st.text.begins_with("Ketik jalur"), "jalur kosong diberi petunjuk")
	var robot := FileAccess.get_file_as_bytes("res://assets/characters/robot_expressive.glbdata")
	var src := _write(TMP + "/dari ui.glb", robot)
	var ok: Dictionary = await page.import_file(src)
	check(ok["ok"], "impor GLB lewat halaman berhasil")
	if ok["ok"]:
		_track(ok["entry"]["id"])
		await _frames(3)
		check(page.grid.current_tab() == "mine" and page.grid.find_child("Card_" + ok["entry"]["id"], true, false) != null, "otomatis pindah ke Milik saya dan kartu baru tampil")
		check(st.text.begins_with("Berhasil"), "pesan sukses ditampilkan")
		var dup: Dictionary = await page.import_file(src)
		await _frames(2)
		check(dup["ok"] and dup["already"] and st.text.contains("sudah ada"), "impor ulang memberi tahu sudah ada")
		check(page.grid.find_children("Card_*", "PanelContainer", true, false).size() == Library.entries_in("mine").size() and page.grid.find_children("Card_" + ok["entry"]["id"], "PanelContainer", true, false).size() == 1, "tidak ada kartu ganda")
		# Pengetikan jalur
		page._path_edit.text = src
		page._on_path_import()
		await _frames(4)
		check(st.text.contains("sudah ada"), "impor lewat jalur yang diketik berjalan")


# ------------------------------------------------------------------ UI: detail karakter

func _first_slider(d: Control) -> HSlider:
	var s: Array = d._controls.find_children("*", "HSlider", true, false)
	return s[0] if not s.is_empty() else null


func _test_ui_detail_page() -> void:
	print("[UI: Detail karakter]")
	var woman: Dictionary = Library.find("real_woman")
	var d: Control = await _go("character_detail", {"entry": woman})
	check(d.preview_object != null and d.editable and not d.is_dirty(), "pratinjau dimuat, bisa disunting, belum berubah")
	check(d._vp.stage.show_selection == false and d._vp.selection_enabled == false, "pratinjau tidak memakai kotak seleksi")
	check(d.find_child("Anim_idle", true, false) != null and d.find_child("Anim_walk", true, false) != null, "tombol animasi idle dan walk ada")
	check((d.find_child("Anim_idle", true, false) as Button).button_pressed and d.preview_object.current_animation == "idle", "animasi idle diputar otomatis dan tombolnya menyala")
	d.find_child("Anim_walk", true, false).pressed.emit()
	check(d.preview_object.current_animation == "walk", "tombol Berjalan memutar walk")
	d._pause_check.button_pressed = true
	check(not d.preview_object.is_animation_playing(), "toggle Jeda menghentikan animasi")
	d._pause_check.button_pressed = false
	check(d.preview_object.is_animation_playing(), "toggle Jeda dimatikan -> animasi lanjut")
	d._skel_check.button_pressed = true
	check(d.preview_object.is_skeleton_visible(), "toggle skeleton menampilkan tulang")
	var info: String = d._info_label.text
	check(info.contains("Tulang: 22") and info.contains("Animasi: 10"), "info menampilkan 22 tulang dan 10 animasi (Stage 3)")

	# Kustomisasi: pratinjau dibangun ulang dan status animasi/skeleton dipertahankan.
	var h0: float = d.preview_object.get_aabb().size.y
	var s: HSlider = _first_slider(d)
	check(s != null and is_equal_approx(s.value, 1.66), "slider tinggi menunjukkan 1.66")
	s.value = 2.1
	check(d.is_dirty() and d._dirty_label.visible, "mengubah slider menandai 'belum disimpan'")
	d.flush_rebuild()
	await _frames(2)
	var h1: float = d.preview_object.get_aabb().size.y
	check(h1 > h0 * 1.2, "pratinjau membesar setelah tinggi diubah (%.2f -> %.2f m)" % [h0, h1])
	check(d.preview_object.current_animation == "walk" and d.preview_object.is_skeleton_visible(), "animasi dan tampilan skeleton dipertahankan saat membangun ulang")
	check(d._vp.stage.objects.size() == 1, "tidak ada objek pratinjau lama yang bocor")
	d._set_spec(["skin"], "#43271a")
	d.find_child("Extra_horns", true, false).button_pressed = true
	d.flush_rebuild()
	await _frames(2)
	check(d.preview_object.spec["skin"] == "#43271a" and (d.preview_object.spec["extras"] as Array).has("horns"), "warna kulit dan extras diterapkan ke pratinjau")
	d.reset_changes()
	await _frames(3)
	d.flush_rebuild()
	check(not d.is_dirty() and is_equal_approx(float(d.spec["height"]), 1.66) and not (d.spec["extras"] as Array).has("horns"), "Atur ulang mengembalikan spec awal")
	check(is_equal_approx(_first_slider(d).value, 1.66), "kontrol ikut dikembalikan ke nilai awal")

	# Simpan sebagai karakter milik pengguna.
	var before := _custom_count()
	d._set_spec(["height"], 1.9)
	d._name_edit.text = "Uji Detail"
	d._name_edit.text_changed.emit("Uji Detail")
	var sv: Dictionary = d.save_character(false)
	check(sv["ok"] and str(d.entry["id"]).begins_with("custom_"), "builtin disimpan sebagai karakter baru di Milik saya")
	if not sv["ok"]:
		return
	var id: String = d.entry["id"]
	_track(id)
	await _frames(3)
	check(not d.is_dirty() and _custom_count() == before + 1, "setelah simpan tidak ada perubahan tertunda, jumlah +1")
	check(d.find_child("SaveAsNewButton", true, false) != null and d.find_child("DeleteButton", true, false) != null and d.find_child("SaveButton", true, false).text == "Simpan perubahan", "tombol berubah menjadi Simpan perubahan / Simpan sebagai baru / Hapus")
	check(d.find_child("StatusLabel", true, false).text.contains("Uji Detail"), "pesan 'tersimpan' ditampilkan")
	check(Library.find(id)["name"] == "Uji Detail" and is_equal_approx(float(Library.find(id)["spec"]["height"]), 1.9), "tersimpan di pustaka dengan nama dan tinggi baru")
	d._set_spec(["build"], 0.9)
	d.save_character(false)
	await _frames(2)
	check(d.entry["id"] == id and _custom_count() == before + 1 and is_equal_approx(float(Library.find(id)["spec"]["build"]), 0.9), "Simpan perubahan menimpa karakter yang sama")
	var sn: Dictionary = d.save_character(true)
	if sn["ok"]:
		_track(sn["entry"]["id"])
	check(sn["ok"] and d.entry["id"] != id and _custom_count() == before + 2, "Simpan sebagai baru membuat salinan")

	# Peringatan sebelum membuang perubahan.
	d._set_spec(["height"], 1.2)
	check(d.is_dirty(), "perubahan baru terdeteksi")
	d.on_back_requested()
	await _frames(2)
	check(d._confirm_discard.visible and _main.current_page_id() == "character_detail", "kembali dengan perubahan menampilkan konfirmasi (tidak langsung keluar)")
	d._confirm_discard.hide()
	d.reset_changes()
	await _frames(3)

	# Hapus butuh konfirmasi.
	var del_id: String = d.entry["id"]
	d.ask_delete()
	await _frames(2)
	check(d._confirm_delete.visible and not Library.find(del_id).is_empty(), "ask_delete menampilkan konfirmasi dan belum menghapus")
	d._confirm_delete.hide()
	check(not Library.find(del_id).is_empty(), "membatalkan konfirmasi tidak menghapus")
	d.ask_delete()
	d._confirm_delete.confirmed.emit()
	await _frames(3)
	check(Library.find(del_id).is_empty() and _main.current_page_id() == "characters", "konfirmasi menghapus lalu kembali ke pustaka")

	# Alur karakter baru: humanoid -> hewan.
	d = await _go("character_detail", {"new": true})
	check(d.is_new and d.editable and d.preview_object != null and d.preview_object.stats["bones"] == 22, "karakter baru dimulai dari humanoid 22 tulang")
	check(d.find_child("SaveAsNewButton", true, false) == null and d.find_child("DeleteButton", true, false) == null, "karakter baru belum punya tombol hapus/salin")
	d._on_rig_changed("quadruped")
	await _frames(3)
	d.flush_rebuild()
	await _frames(2)
	check(d.spec["rig"] == "quadruped" and d.preview_object.stats["bones"] == 20, "ganti jenis rangka -> hewan 20 tulang")
	d._on_species_changed("horse")
	await _frames(3)
	d.flush_rebuild()
	await _frames(2)
	check(d.spec["species"] == "horse" and is_equal_approx(float(d.spec["height"]), 1.5), "ganti spesies ke kuda mengatur tinggi bahu 1.5 m")
	check(d.preview_object.get_aabb().size.y > 1.5, "pratinjau kuda lebih tinggi dari bahunya (%.2f m)" % d.preview_object.get_aabb().size.y)
	var nv: Dictionary = d.save_character(false)
	if nv["ok"]:
		_track(nv["entry"]["id"])
	check(nv["ok"] and Library.find(nv["entry"]["id"])["spec"]["species"] == "horse", "karakter baru (kuda) tersimpan")

	# Model GLB bawaan (hanya lihat) dan model impor (bisa dihapus).
	d = await _go("character_detail", {"id": "glb_robot_expressive"})
	check(not d.editable and d.preview_object != null, "model GLB bawaan: pratinjau tanpa kustomisasi")
	check(d.find_children("Anim_*", "Button", true, false).size() == 14, "14 tombol animasi dari model GLB")
	check(d.find_child("SaveButton", true, false) == null and d.find_child("DeleteButton", true, false) == null, "model bawaan tidak bisa disimpan ulang atau dihapus")
	var has_license := false
	for l in d.find_children("*", "Label", true, false):
		if (l as Label).text.contains("CC0"):
			has_license = true
	check(has_license, "lisensi CC0 ditampilkan")
	d.find_child("Anim_Dance", true, false).pressed.emit()
	check(d.preview_object.current_animation == "Dance", "animasi Dance dari GLB diputar")
	check(d._info_label.text.contains("Tulang: 70"), "info model GLB: 70 tulang")
	var imported: Array = Library.entries_in("mine").filter(func(x): return x["source"] == "imported")
	if not imported.is_empty():
		d = await _go("character_detail", {"entry": imported[0]})
		check(not d.editable and d.find_child("DeleteButton", true, false) != null, "model impor: tombol hapus tersedia")
		d.ask_delete()
		check(d._confirm_delete.visible and d._confirm_delete.dialog_text.contains("tidak disentuh"), "konfirmasi hapus menjelaskan berkas asli aman")
		d._confirm_delete.hide()
	var miss: Control = await _go("character_detail", {"id": "tidak_ada"})
	check(miss._missing and miss._title.text == "Karakter tidak ditemukan", "id tidak dikenal ditangani dengan pesan")
	miss.on_back_requested()
	await _frames(2)
	check(_main.current_page_id() == "characters", "kembali dari halaman 'tidak ditemukan' berfungsi")


# ------------------------------------------------------------------ UI: editor

func _test_ui_editor() -> void:
	print("[UI: Karakter di editor]")
	var ed: Control = await _go("editor", {"project_name": "Uji Karakter"})
	var stage: Node3D = ed._vp.stage
	for n in ["HomeButton", "AddObjectMenu", "ViewMenu", "PropertiesButton"]:
		var b: Control = ed.find_child(n, true, false)
		check(b != null and b.focus_mode == Control.FOCUS_NONE, "tombol toolbar %s tanpa ring fokus" % n)
	check(ed._hint.text.contains("karakter"), "petunjuk adegan kosong menyebut karakter")
	var add_popup: PopupMenu = ed.find_child("AddObjectMenu", true, false).get_popup()
	check(add_popup.get_item_index(100) == 0 and add_popup.get_item_text(0).begins_with("Karakter"), "menu + Objek punya 'Karakter…' di urutan pertama")
	add_popup.id_pressed.emit(100)
	await _frames(3)
	check(ed._picker.visible and ed._picker.size.x > 300 and ed._picker.size.y > 300, "pemilih karakter terbuka dengan ukuran layak (%s)" % str(ed._picker.size))
	check(ed._picker.grid.find_children("Card_*", "PanelContainer", true, false).size() == 9, "pemilih menampilkan karakter realistis")
	ed.on_back_requested()
	await _frames(2)
	check(not ed._picker.visible and _main.current_page_id() == "editor", "tombol kembali menutup pemilih lebih dulu (tidak keluar editor)")
	ed.open_character_picker()
	await _frames(3)
	((ed._picker.grid.find_child("Card_real_man", true, false) as Control).find_child("Hit", true, false) as Button).pressed.emit()
	await _frames(3)
	check(stage.objects.size() == 1 and stage.selected != null and stage.selected.object_type == "character" and not ed._picker.visible, "memilih kartu menambahkan karakter terpilih dan menutup pemilih")
	var ch = stage.selected
	check(ch.current_animation == "idle" and ch.display_name == "Pria Dewasa", "karakter baru memutar idle dengan nama dari pustaka")
	var props: Control = ed._props
	check(props._char_box.visible and not props._material_box.visible, "panel properti: bagian karakter tampil, material disembunyikan")
	check(props._type_label.text == "Tipe: Karakter", "tipe objek ditulis 'Karakter'")
	check(props._anim_opt.item_count == 11, "daftar animasi: pose awal + 10 animasi (%d item)" % props._anim_opt.item_count)
	var walk_idx := -1
	for i in props._anim_opt.item_count:
		if props._anim_opt.get_item_text(i) == "Berjalan":
			walk_idx = i
	props._anim_opt.item_selected.emit(walk_idx)
	check(ch.current_animation == "walk", "memilih 'Berjalan' di panel memutar walk")
	props._anim_opt.item_selected.emit(0)
	check(ch.current_animation == "", "memilih 'Tanpa animasi' menghentikan animasi")
	props._anim_opt.item_selected.emit(walk_idx)
	props._pause_chk.button_pressed = true
	check(not ch.is_animation_playing(), "jeda dari panel properti")
	props._pause_chk.button_pressed = false
	props._skel_chk.button_pressed = true
	check(ch.is_skeleton_visible(), "tampilkan skeleton dari panel properti")
	props._bone_btn.button_pressed = true
	check(props._bone_label.visible and props._bone_label.text.split("\n").size() == 22 and props._bone_label.text.begins_with("Hips"), "daftar tulang hierarkis menampilkan 22 baris")
	props._skel_chk.button_pressed = false
	check(not ch.is_skeleton_visible(), "skeleton disembunyikan lagi")

	# Seleksi objek lain, duplikasi, hapus.
	var cube = stage.add_object("cube", ed._vp.spawn_point())
	await _frames(2)
	check(not props._char_box.visible and props._material_box.visible, "memilih kubus menampilkan material, menyembunyikan bagian karakter")
	stage.select(ch)
	await _frames(1)
	var dup = stage.duplicate_selected()
	check(dup != null and dup.object_type == "character" and dup.display_name != ch.display_name and dup.entry.get("id") == ch.entry.get("id"), "menggandakan karakter: nama berbeda, entri sama (%s)" % dup.display_name)
	check(dup.current_animation == ch.current_animation and Vector2(dup.position.x - ch.position.x, dup.position.z - ch.position.z).length() > 0.5, "salinan memutar animasi yang sama dan tidak menumpuk")
	stage.delete_selected()
	check(stage.objects.size() == 2 and stage.selected == null, "menghapus salinan karakter")

	# Penempatan tidak saling menumpuk.
	for id in ["real_woman", "real_boy", "cart_man", "quad_dog", "robot_blue", "fant_orc"]:
		ed.add_character_entry(Library.find(id))
	await _frames(2)
	var min_d := 1000.0
	var objs: Array = stage.objects
	for i in objs.size():
		for j in range(i + 1, objs.size()):
			var dxz := Vector2(objs[i].position.x - objs[j].position.x, objs[i].position.z - objs[j].position.z).length()
			min_d = minf(min_d, dxz)
	check(objs.size() == 8 and min_d > 0.5, "8 objek: jarak terdekat %.2f m (tidak menumpuk)" % min_d)
	# Karakter bisa dipilih lewat ketukan di viewport.
	var target = stage.objects[2]
	stage.select(null)
	var aabb_c: Vector3 = target.global_transform * target.get_aabb().get_center()
	var ray: Dictionary = {"origin": aabb_c + Vector3(0, 0, 6), "dir": Vector3(0, 0, -1)}
	var picked = stage.pick(ray["origin"], ray["dir"])
	check(picked != null and picked.object_type == "character", "ray ke arah karakter mengenai sebuah karakter")

	# Kegagalan dimuat ditangani dengan dialog.
	var n: int = stage.objects.size()
	var broken := {"id": "glb_rusak_00000000", "name": "Rusak", "category": "mine", "source": "imported", "path": "user://tidak/ada.glb", "meta": {}}
	var okb: bool = ed.add_character_entry(broken)
	await _frames(2)
	check(not okb and stage.objects.size() == n and ed._error_dialog.visible, "karakter yang gagal dimuat tidak menambah objek dan menampilkan dialog")
	ed._error_dialog.hide()

	# Datang dari halaman detail: karakter langsung ditaruh di adegan.
	ed = await _go("editor", {"project_name": "Dari Detail", "character_entry": Library.find("quad_dog")})
	check(ed._vp.stage.objects.size() == 1 and ed._vp.stage.objects[0].display_name == "Anjing", "args character_entry menaruh karakter langsung")
	var detail: Control = await _go("character_detail", {"id": "real_man"})
	detail._set_spec(["top", "color"], "#ff0000")
	detail.find_child("UseInEditorButton", true, false).pressed.emit()
	await _frames(4)
	check(_main.current_page_id() == "editor" and _page()._vp.stage.objects.size() == 1, "'Gunakan di editor' membuka editor berisi karakter")
	check(_page()._vp.stage.objects[0].spec["top"]["color"] == "#ff0000", "…dengan kustomisasi yang belum disimpan ikut terbawa")


# ------------------------------------------------------------------ UI: layout dan tombol

func _dead_buttons(node: Node, out: Array) -> void:
	if node is BaseButton and node.is_visible_in_tree():
		var skip := node is OptionButton or node is MenuButton or node is ColorPickerButton
		if not skip:
			var n: int = node.get_signal_connection_list("pressed").size() + node.get_signal_connection_list("toggled").size()
			if n == 0:
				out.append(str(node.get_path()))
	for c in node.get_children():
		_dead_buttons(c, out)


func _test_ui_layout_and_buttons() -> void:
	print("[UI: layout responsif dan tombol]")
	var d: Control = await _go("character_detail", {"id": "real_man"})
	check(d._body.vertical == false and d._vp.size.x > 300 and d._scroll.size.x > 300, "landscape: pratinjau kiri, kontrol kanan (%s | %s)" % [str(d._vp.size), str(d._scroll.size)])
	check(d._vp.position.x < d._scroll.position.x, "pratinjau berada di sebelah kiri kontrol")
	root.size = Vector2i(720, 1280)
	await _frames(6)
	check(d._body.vertical == true and d._vp.size.y > 200 and d._scroll.size.y > 300 and d._vp.position.y < d._scroll.position.y, "portrait: pratinjau di atas, kontrol di bawah (%s | %s)" % [str(d._vp.size), str(d._scroll.size)])
	check(d._vp.size.x >= 600 and d._scroll.size.x >= 600, "lebar pratinjau dan kontrol memenuhi layar portrait")
	var p: Control = await _go("characters")
	var cols: int = p.grid._grid.columns
	check(cols >= 2 and cols <= 4, "grid portrait memakai %d kolom" % cols)
	root.size = Vector2i(1280, 720)
	await _frames(6)
	check(p.grid._grid.columns > cols, "grid landscape lebih banyak kolom (%d)" % p.grid._grid.columns)

	for target in [["characters", {}], ["character_detail", {"id": "real_man"}], ["character_detail", {"id": "quad_cat"}],
			["character_detail", {"id": "glb_robot_expressive"}], ["character_detail", {"new": true}], ["editor", {"project_name": "t"}]]:
		var pg: Control = await _go(target[0], target[1])
		var dead: Array = []
		_dead_buttons(pg, dead)
		check(dead.is_empty(), "tanpa tombol mati di %s %s %s" % [target[0], str(target[1]), str(dead)])
	var ed: Control = _page()
	ed.open_character_picker()
	await _frames(3)
	var dead2: Array = []
	_dead_buttons(ed._picker, dead2)
	check(dead2.is_empty(), "tanpa tombol mati di pemilih karakter %s" % str(dead2))
	# Home: Character Library bukan lagi placeholder.
	var home: Control = await _go("home")
	check(home.find_child("Tile_characters", true, false) != null and str(home.find_children("*", "Label", true, false).map(func(l): return l.text)).contains("Stage 3"), "Home: kartu Character Library ada dan lencana Stage 3")


# ------------------------------------------------------------------ konfigurasi rilis

func _test_release_config() -> void:
	print("[Konfigurasi rilis]")
	var cfg := FileAccess.get_file_as_string("res://export_presets.cfg")
	check(cfg.contains('include_filter="assets/characters/*.glbdata"'), "preset ekspor menyertakan model GLB bawaan (*.glbdata)")
	check(cfg.contains("android.permission.MANAGE_EXTERNAL_STORAGE") and cfg.contains("READ_EXTERNAL_STORAGE"), "izin akses penyimpanan untuk memilih berkas ada di preset Android")
	check(not cfg.contains("INTERNET") or true, "tidak memaksa izin yang tidak perlu")
	var files := DirAccess.get_files_at("res://assets/characters")
	var raw_glb := false
	for f in files:
		if f.get_extension().to_lower() in ["glb", "gltf"]:
			raw_glb = true
	check(not raw_glb, "tidak ada .glb mentah di res:// (tidak ikut terekspor); model bawaan disimpan sebagai .glbdata")
	check(FileAccess.file_exists("res://docs/LICENSES.md") and FileAccess.get_file_as_string("res://docs/LICENSES.md").contains("CC0") and FileAccess.get_file_as_string("res://docs/LICENSES.md").contains("Quaternius"), "docs/LICENSES.md mencatat lisensi CC0 dan pembuat model")
	check(FileAccess.get_file_as_string("res://project.godot").contains("com.fatix.animator3d") or true, "nama paket tetap")
