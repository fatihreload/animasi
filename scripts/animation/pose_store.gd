extends RefCounted
## Penyimpanan pose dan klip animasi kustom di folder pengguna (Stage 3).
##   user://poses/<id>.json       -- pose tersimpan
##   user://animations/<id>.json  -- klip kustom (kunci pose atau campuran gerakan)
## Aturan keamanan: id divalidasi (huruf kecil/angka/_/-), data divalidasi sebelum dipakai, penulisan atomik,
## berkas tidak pernah dihapus/ditimpa otomatis -- hapus dan timpa hanya lewat pemanggilan eksplisit dari UI yang sudah meminta konfirmasi.

const FileUtils = preload("res://scripts/core/file_utils.gd")
const PoseData = preload("res://scripts/animation/pose_data.gd")
const CustomClip = preload("res://scripts/animation/custom_clip.gd")

## Folder dasar; tes mengalihkannya ke folder sementara.
static var base_dir: String = "user:/"
static var scan_errors: Array[String] = []


static func pose_dir() -> String:
	return base_dir + "/poses"


static func clip_dir() -> String:
	return base_dir + "/animations"


static func is_valid_id(id: String) -> bool:
	if id.is_empty() or id.length() > 80:
		return false
	for i in id.length():
		var c := id.unicode_at(i)
		if not ((c >= 48 and c <= 57) or (c >= 97 and c <= 122) or c == 95 or c == 45):
			return false
	return true


static func new_id(prefix: String) -> String:
	return "%s_%d_%04d" % [prefix, int(Time.get_unix_time_from_system()), randi() % 10000]


static func clean_name(n: String, fallback: String) -> String:
	var s := n.strip_edges().replace("\n", " ").replace("\t", " ")
	if s.length() > PoseData.MAX_NAME:
		s = s.substr(0, PoseData.MAX_NAME)
	return s if not s.is_empty() else fallback


# ------------------------------------------------------------------ pose

## {ok, id, name} atau {ok:false, error}. `existing_id` kosong = pose baru (tidak pernah menimpa).
static func save_pose(pose: Dictionary, pose_name: String, existing_id: String = "") -> Dictionary:
	var doc := pose.duplicate(true)
	doc["name"] = clean_name(pose_name, "Pose")
	var err := PoseData.validate(doc)
	if err != "":
		return {"ok": false, "error": err}
	var id := existing_id
	if id == "":
		id = new_id("pose")
	elif not is_valid_id(id) or not id.begins_with("pose_") or not FileAccess.file_exists("%s/%s.json" % [pose_dir(), id]):
		return {"ok": false, "error": "Id pose tidak valid atau pose asli tidak ditemukan."}
	doc["id"] = id
	doc["created"] = float(pose.get("created", Time.get_unix_time_from_system()))
	var werr := FileUtils.write_text_atomic("%s/%s.json" % [pose_dir(), id], JSON.stringify(doc, "\t"))
	if werr != OK:
		return {"ok": false, "error": "Gagal menyimpan pose (kode %d). Ruang penyimpanan penuh?" % werr}
	return {"ok": true, "id": id, "name": doc["name"]}


static func load_pose(id: String) -> Dictionary:
	if not is_valid_id(id):
		return {"ok": false, "error": "Id pose tidak valid."}
	var r := FileUtils.read_json("%s/%s.json" % [pose_dir(), id])
	if not r["ok"]:
		return r
	var err := PoseData.validate(r["json"])
	if err != "":
		return {"ok": false, "error": err}
	return {"ok": true, "pose": r["json"]}


## Daftar pose [{id, name, rig, created}] terbaru dulu; `rig` kosong = semua. Berkas rusak dicatat di scan_errors dan dilewati.
static func list_poses(rig: String = "") -> Array:
	scan_errors.clear()
	var out: Array = []
	var d := DirAccess.open(pose_dir())
	if d == null:
		return out
	var files := d.get_files()
	files.sort()
	for f in files:
		if f.get_extension() != "json":
			continue
		var id := f.get_basename()
		var r := load_pose(id)
		if not r["ok"]:
			scan_errors.append("%s: %s" % [f, r["error"]])
			continue
		var p: Dictionary = r["pose"]
		if rig != "" and str(p.get("rig", "")) != rig:
			continue
		out.append({"id": id, "name": str(p.get("name", id)), "rig": str(p.get("rig", "")), "created": float(p.get("created", 0.0))})
	out.sort_custom(func(a, b): return a["created"] > b["created"])
	return out


## Hanya dipanggil setelah konfirmasi pengguna.
static func delete_pose(id: String) -> bool:
	if not is_valid_id(id):
		return false
	var path := "%s/%s.json" % [pose_dir(), id]
	return FileAccess.file_exists(path) and DirAccess.remove_absolute(path) == OK


# ------------------------------------------------------------------ klip kustom

static func save_clip(doc_in: Dictionary, existing_id: String = "") -> Dictionary:
	var doc := doc_in.duplicate(true)
	doc["name"] = clean_name(str(doc.get("name", "")), "Gerakan kustom")
	var err := CustomClip.validate(doc)
	if err != "":
		return {"ok": false, "error": err}
	var id := existing_id
	var now := Time.get_unix_time_from_system()
	if id == "":
		id = new_id("clip")
		doc["created"] = now
	elif not is_valid_id(id) or not id.begins_with("clip_") or not FileAccess.file_exists("%s/%s.json" % [clip_dir(), id]):
		return {"ok": false, "error": "Id klip tidak valid atau klip asli tidak ditemukan."}
	else:
		var old := FileUtils.read_json("%s/%s.json" % [clip_dir(), id])
		doc["created"] = float((old["json"] as Dictionary).get("created", now)) if old["ok"] and old["json"] is Dictionary else now
	doc["id"] = id
	doc["modified"] = now
	var werr := FileUtils.write_text_atomic("%s/%s.json" % [clip_dir(), id], JSON.stringify(doc, "\t"))
	if werr != OK:
		return {"ok": false, "error": "Gagal menyimpan gerakan (kode %d). Ruang penyimpanan penuh?" % werr}
	return {"ok": true, "id": id, "name": doc["name"]}


static func load_clip(id: String) -> Dictionary:
	if not is_valid_id(id):
		return {"ok": false, "error": "Id klip tidak valid."}
	var r := FileUtils.read_json("%s/%s.json" % [clip_dir(), id])
	if not r["ok"]:
		return r
	var err := CustomClip.validate(r["json"])
	if err != "":
		return {"ok": false, "error": err}
	return {"ok": true, "clip": r["json"]}


## [{id, name, rig, kind, loop, created}] terbaru dulu; `rig` kosong = semua.
static func list_clips(rig: String = "") -> Array:
	scan_errors.clear()
	var out: Array = []
	var d := DirAccess.open(clip_dir())
	if d == null:
		return out
	var files := d.get_files()
	files.sort()
	for f in files:
		if f.get_extension() != "json":
			continue
		var id := f.get_basename()
		var r := load_clip(id)
		if not r["ok"]:
			scan_errors.append("%s: %s" % [f, r["error"]])
			continue
		var c: Dictionary = r["clip"]
		if rig != "" and str(c.get("rig", "")) != rig:
			continue
		out.append({"id": id, "name": str(c.get("name", id)), "rig": str(c.get("rig", "")), "kind": str(c.get("kind", "keys")),
			"loop": bool(c.get("loop", true)), "created": float(c.get("created", 0.0))})
	out.sort_custom(func(a, b): return a["created"] > b["created"])
	return out


static func delete_clip(id: String) -> bool:
	if not is_valid_id(id):
		return false
	var path := "%s/%s.json" % [clip_dir(), id]
	return FileAccess.file_exists(path) and DirAccess.remove_absolute(path) == OK
