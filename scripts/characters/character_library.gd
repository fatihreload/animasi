extends RefCounted
## Pustaka karakter: bawaan + kustom (spec JSON) + impor (GLB). Semua disimpan di penyimpanan privat aplikasi
## (user://characters/...) sehingga bekerja offline. Tidak ada yang dihapus otomatis: penghapusan hanya lewat
## delete_user_entry() yang dipanggil setelah konfirmasi pengguna.

const Spec = preload("res://scripts/characters/character_spec.gd")
const Builtin = preload("res://scripts/characters/builtin_characters.gd")
const Importer = preload("res://scripts/characters/glb_importer.gd")
const FileUtils = preload("res://scripts/core/file_utils.gd")
const CharacterObject = preload("res://scripts/characters/character_object.gd")

const CUSTOM_DIR := "user://characters/custom"

## Pesan berkas rusak dari pemindaian terakhir (berkas dibiarkan apa adanya, tidak dihapus).
static var scan_errors: Array[String] = []


# ------------------------------------------------------------------ daftar

static func builtin_entries() -> Array:
	return Builtin.entries()


static func user_entries() -> Array:
	scan_errors.clear()
	var out: Array = []
	var customs: Array = []
	var d := DirAccess.open(CUSTOM_DIR)
	if d != null:
		for f in d.get_files():
			if f.get_extension().to_lower() != "json":
				continue
			var r := FileUtils.read_json(CUSTOM_DIR.path_join(f))
			if not r["ok"] or not (r["json"] is Dictionary):
				scan_errors.append("%s: %s" % [f, r.get("error", "isi tidak valid")])
				continue
			var j: Dictionary = r["json"]
			var id := str(j.get("id", ""))
			if not is_valid_id(id) or id != f.get_basename() or not (j.get("spec") is Dictionary):
				scan_errors.append("%s: data karakter tidak valid" % f)
				continue
			var sp := Spec.normalize(j["spec"])
			customs.append({
				"id": id, "name": str(j.get("name", sp["name"])).substr(0, Spec.MAX_NAME_LENGTH), "category": "mine", "source": "custom",
				"spec": sp, "created": float(j.get("created", 0.0)), "description": "Karakter kustom",
			})
	customs.sort_custom(func(a, b): return a["created"] > b["created"])
	out.append_array(customs)
	var imp := DirAccess.open(Importer.IMPORT_DIR)
	if imp != null:
		var imported: Array = []
		for sub in imp.get_directories():
			var e := Importer.entry_from_dir(Importer.IMPORT_DIR.path_join(sub))
			if e["ok"]:
				imported.append(e["entry"])
			else:
				scan_errors.append("%s: %s" % [sub, e["error"]])
		imported.sort_custom(func(a, b): return str(a["meta"].get("imported_at", "")) > str(b["meta"].get("imported_at", "")))
		out.append_array(imported)
	return out


static func all_entries() -> Array:
	var out := builtin_entries()
	out.append_array(user_entries())
	return out


static func entries_in(category: String) -> Array:
	var out: Array = []
	for e in all_entries():
		if e["category"] == category:
			out.append(e)
	return out


static func find(id: String) -> Dictionary:
	for e in all_entries():
		if e["id"] == id:
			return e
	return {}


## Id hanya boleh huruf kecil, angka, _ dan - (mencegah traversal jalur).
static func is_valid_id(id: String) -> bool:
	if id.is_empty() or id.length() > 80:
		return false
	for i in id.length():
		var c := id.unicode_at(i)
		if not ((c >= 48 and c <= 57) or (c >= 97 and c <= 122) or c == 95 or c == 45):
			return false
	return true


# ------------------------------------------------------------------ simpan / hapus

## Simpan spec sebagai karakter kustom. Tanpa `existing_id` dibuat karakter baru; dengan `existing_id`
## (milik pengguna, awalan "custom_") berkas yang sama ditimpa dan waktu pembuatannya dipertahankan.
## {ok, entry} atau {ok:false, error}.
static func save_custom(spec: Dictionary, display_name: String, existing_id: String = "") -> Dictionary:
	var sp := Spec.normalize(spec)
	var nm := display_name.strip_edges()
	if nm.is_empty():
		nm = str(sp["name"])
	nm = nm.substr(0, Spec.MAX_NAME_LENGTH)
	sp["name"] = nm
	var id := "custom_%d_%04d" % [int(Time.get_unix_time_from_system()), randi() % 10000]
	var created := Time.get_unix_time_from_system()
	if existing_id != "":
		if not is_valid_id(existing_id) or not existing_id.begins_with("custom_"):
			return {"ok": false, "error": "Id karakter tidak valid."}
		var old := FileUtils.read_json(CUSTOM_DIR.path_join(existing_id + ".json"))
		if not old["ok"] or not (old["json"] is Dictionary):
			return {"ok": false, "error": "Karakter asli tidak ditemukan, perubahan tidak disimpan."}
		id = existing_id
		created = float((old["json"] as Dictionary).get("created", created))
	var doc := {"version": 1, "id": id, "name": nm, "created": created, "spec": sp}
	var err := FileUtils.write_text_atomic(CUSTOM_DIR.path_join(id + ".json"), JSON.stringify(doc, "\t"))
	if err != OK:
		return {"ok": false, "error": "Gagal menyimpan karakter (kode %d). Ruang penyimpanan penuh?" % err}
	return {"ok": true, "entry": {
		"id": id, "name": nm, "category": "mine", "source": "custom", "spec": sp, "created": created, "description": "Karakter kustom",
	}}


## Hapus karakter milik pengguna (kustom/impor). Hanya dipanggil setelah konfirmasi eksplisit di UI.
static func delete_user_entry(id: String) -> Dictionary:
	if not is_valid_id(id):
		return {"ok": false, "error": "Id tidak valid."}
	if id.begins_with("custom_"):
		var p := CUSTOM_DIR.path_join(id + ".json")
		if not FileAccess.file_exists(p):
			return {"ok": false, "error": "Karakter tidak ditemukan."}
		var err := DirAccess.remove_absolute(p)
		if err != OK:
			return {"ok": false, "error": "Gagal menghapus (kode %d)." % err}
		return {"ok": true}
	if id.begins_with("glb_"):
		var dir := Importer.IMPORT_DIR.path_join(id)
		if not DirAccess.dir_exists_absolute(dir):
			return {"ok": false, "error": "Model tidak ditemukan."}
		var err2 := FileUtils.remove_dir_recursive(dir)
		if err2 != OK:
			return {"ok": false, "error": "Gagal menghapus (kode %d)." % err2}
		return {"ok": true}
	return {"ok": false, "error": "Karakter bawaan tidak bisa dihapus."}


# ------------------------------------------------------------------ pembuatan objek

## Buat CharacterObject dari entri. {ok, object} atau {ok:false, error}.
static func instantiate(entry: Dictionary, quality: int = 1) -> Dictionary:
	var src: String = entry.get("source", "")
	var obj := CharacterObject.new()
	if src == "builtin" or src == "custom":
		if not (entry.get("spec") is Dictionary):
			obj.free()
			return {"ok": false, "error": "Data karakter tidak lengkap."}
		obj.setup_procedural(entry["spec"], quality)
		obj.display_name = str(entry.get("name", obj.display_name))
	elif src == "imported" or src == "bundled":
		var r := Importer.load_entry_scene(entry)
		if not r["ok"]:
			obj.free()
			return r
		obj.setup_imported(r["scene"], r["norm"], str(entry.get("name", "Model")))
	else:
		obj.free()
		return {"ok": false, "error": "Jenis karakter tidak dikenal."}
	obj.entry = entry
	obj.name = "Character"
	return {"ok": true, "object": obj}


## Kunci cache thumbnail: berubah bila tampilan karakter berubah.
static func thumbnail_key(entry: Dictionary) -> String:
	match str(entry.get("source", "")):
		"builtin", "custom":
			return "%s_%s_v2" % [entry["id"], Spec.fingerprint(entry["spec"])]
		_:
			return "%s_v2" % entry["id"]
