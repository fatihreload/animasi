extends RefCounted
## Klip animasi kustom (Stage 3). Dua jenis, keduanya disimpan sebagai JSON:
##   "keys": daftar kunci pose [{t, pose}] yang di-"bakar" menjadi Animation (interpolasi antar pose).
##   "mix" : resep campuran dua klip per bagian tubuh {a, b, mask} (lihat clip_mixer.gd).
## Editor timeline penuh (kurva, track per properti) menyusul di Stage 4; di sini cukup kunci pose sederhana.

const PoseData = preload("res://scripts/animation/pose_data.gd")
const RigInfo = preload("res://scripts/animation/rig_info.gd")

const VERSION := 1
const MAX_KEYS := 64
const MAX_LENGTH := 60.0
const MIN_LENGTH := 0.2
const KEY_MERGE_EPS := 0.01
const DEFAULT_LOOP_GAP := 0.5
const ROOT_SKELETON := "Skeleton3D"


static func new_keys_doc(rig: String, clip_name: String) -> Dictionary:
	return {"version": VERSION, "kind": "keys", "name": clip_name, "rig": rig, "loop": false, "smooth": true,
		"loop_gap": DEFAULT_LOOP_GAP, "keys": []}


static func new_mix_doc(rig: String, clip_name: String, a: String, b: String, mask: String) -> Dictionary:
	return {"version": VERSION, "kind": "mix", "name": clip_name, "rig": rig, "loop": true, "a": a, "b": b, "mask": mask}


## Tambah/ganti kunci pada waktu t (kunci yang berjarak < 0,01 dtk diganti). Mengembalikan indeks kunci.
static func add_key(doc: Dictionary, t: float, pose: Dictionary) -> int:
	var keys: Array = doc["keys"]
	t = clampf(t, 0.0, MAX_LENGTH)
	for i in keys.size():
		if absf(float(keys[i]["t"]) - t) < KEY_MERGE_EPS:
			keys[i]["pose"] = pose.duplicate(true)
			return i
	if keys.size() >= MAX_KEYS:
		return -1
	keys.append({"t": t, "pose": pose.duplicate(true)})
	_sort(keys)
	for i in keys.size():
		if absf(float(keys[i]["t"]) - t) < KEY_MERGE_EPS:
			return i
	return -1


static func remove_key(doc: Dictionary, index: int) -> bool:
	var keys: Array = doc["keys"]
	if index < 0 or index >= keys.size():
		return false
	keys.remove_at(index)
	return true


## Ubah waktu kunci; mengembalikan indeks baru (urutan dipertahankan) atau -1 bila bertabrakan dengan kunci lain.
static func set_key_time(doc: Dictionary, index: int, t: float) -> int:
	var keys: Array = doc["keys"]
	if index < 0 or index >= keys.size():
		return -1
	t = clampf(t, 0.0, MAX_LENGTH)
	for i in keys.size():
		if i != index and absf(float(keys[i]["t"]) - t) < KEY_MERGE_EPS:
			return -1
	keys[index]["t"] = t
	var marker = keys[index]
	_sort(keys)
	return keys.find(marker)


static func _sort(keys: Array) -> void:
	keys.sort_custom(func(a, b): return float(a["t"]) < float(b["t"]))


## Panjang klip (detik). Klip loop menambah jeda penutup setelah kunci terakhir agar pose akhir kembali ke pose awal.
static func length_of(doc: Dictionary) -> float:
	var keys: Array = doc.get("keys", [])
	if keys.is_empty():
		return MIN_LENGTH
	var last := float(keys[keys.size() - 1]["t"])
	if bool(doc.get("loop", false)) and keys.size() > 1:
		last += clampf(float(doc.get("loop_gap", DEFAULT_LOOP_GAP)), 0.05, 10.0)
	return clampf(maxf(last, MIN_LENGTH), MIN_LENGTH, MAX_LENGTH + 10.0)


static func validate(d) -> String:
	if not (d is Dictionary):
		return "Data gerakan bukan objek JSON."
	var v = (d as Dictionary).get("version", null)
	if typeof(v) != TYPE_FLOAT and typeof(v) != TYPE_INT or int(v) != VERSION:
		return "Versi data gerakan tidak didukung."
	var nm = d.get("name", "")
	if not (nm is String) or (nm as String).length() > PoseData.MAX_NAME:
		return "Nama gerakan tidak valid."
	var rig = d.get("rig", "")
	if not (rig is String) or not ["humanoid", "quadruped"].has(rig):
		return "Rig gerakan tidak dikenal."
	var kind = d.get("kind", "")
	if kind == "keys":
		var keys = d.get("keys", null)
		if not (keys is Array) or (keys as Array).is_empty():
			return "Gerakan belum punya kunci pose."
		if (keys as Array).size() > MAX_KEYS:
			return "Terlalu banyak kunci."
		var prev := -1.0
		for k in keys:
			if not (k is Dictionary):
				return "Kunci tidak valid."
			var t = k.get("t", null)
			if (typeof(t) != TYPE_FLOAT and typeof(t) != TYPE_INT) or not is_finite(float(t)) or float(t) < 0.0 or float(t) > MAX_LENGTH:
				return "Waktu kunci tidak valid."
			if float(t) <= prev:
				return "Waktu kunci harus berurutan menaik."
			prev = float(t)
			var err := PoseData.validate(k.get("pose", null))
			if err != "":
				return err
		return ""
	if kind == "mix":
		for f in ["a", "b", "mask"]:
			var s = d.get(f, null)
			if not (s is String) or (s as String).is_empty() or (s as String).length() > 80:
				return "Resep campuran tidak lengkap."
		if not RigInfo.masks(str(rig)).has(str(d["mask"])):
			return "Bagian tubuh campuran tidak dikenal."
		return ""
	return "Jenis gerakan tidak dikenal."


## Bakar dokumen jenis "keys" menjadi Animation (track rotasi per bone + posisi Hips).
static func bake(doc: Dictionary) -> Animation:
	if str(doc.get("kind", "")) != "keys":
		return null
	var keys: Array = doc.get("keys", [])
	if keys.is_empty():
		return null
	var looping := bool(doc.get("loop", false)) and keys.size() > 1
	var length := length_of(doc)
	var anim := Animation.new()
	anim.length = length
	anim.loop_mode = Animation.LOOP_LINEAR if looping else Animation.LOOP_NONE
	var interp := Animation.INTERPOLATION_CUBIC if bool(doc.get("smooth", true)) and keys.size() >= 3 else Animation.INTERPOLATION_LINEAR
	# gabungan semua bone yang muncul di kunci mana pun
	var names := {}
	var has_hips := false
	for k in keys:
		for b in (k["pose"]["bones"] as Dictionary):
			names[b] = true
		if (k["pose"] as Dictionary).has("hips"):
			has_hips = true
	var tracks := {}
	for b in names:
		var ti := anim.add_track(Animation.TYPE_ROTATION_3D)
		anim.track_set_path(ti, NodePath("%s:%s" % [ROOT_SKELETON, b]))
		anim.track_set_interpolation_type(ti, interp)
		tracks[b] = ti
	var hips_track := -1
	if has_hips:
		hips_track = anim.add_track(Animation.TYPE_POSITION_3D)
		anim.track_set_path(hips_track, NodePath("%s:Hips" % ROOT_SKELETON))
		anim.track_set_interpolation_type(hips_track, interp)
	var first_pose: Dictionary = keys[0]["pose"]
	for k in keys:
		var t := float(k["t"])
		_insert(anim, tracks, hips_track, t, k["pose"])
	if looping:
		_insert(anim, tracks, hips_track, length, first_pose)
	return anim


static func _insert(anim: Animation, tracks: Dictionary, hips_track: int, t: float, pose: Dictionary) -> void:
	for b in tracks:
		anim.rotation_track_insert_key(tracks[b], t, PoseData.quat_of(pose, str(b)))
	if hips_track >= 0:
		anim.position_track_insert_key(hips_track, t, PoseData.hips_of(pose))
