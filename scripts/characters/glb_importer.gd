extends RefCounted
## Impor model 3D (GLB / GLTF) dengan validasi ketat sebelum disimpan atau dimuat.
##
## Prinsip keamanan (Prompt Master):
##  - hanya .glb dan .gltf; ukuran maksimum 64 MB; jumlah segitiga dibatasi
##  - header GLB diperiksa (magic, versi, panjang), JSON glTF diparse dan diperiksa
##  - GLB tidak boleh merujuk berkas luar; GLTF hanya boleh merujuk berkas relatif di folder yang sama
##    (tanpa "..", jalur absolut, URL jaringan, atau backslash)
##  - tidak ada yang dikirim ke jaringan; model disalin ke penyimpanan privat aplikasi
##  - berkas asli pengguna tidak pernah diubah atau dihapus

const FileUtils = preload("res://scripts/core/file_utils.gd")

const MAX_BYTES := 64 * 1024 * 1024
const MAX_TRIANGLES := 600000
const MAX_NODES := 20000
const GLB_MAGIC := 0x46546C67
const CHUNK_JSON := 0x4E4F534A
const TARGET_HEIGHT := 1.8
const MAX_FOOTPRINT := 2.5
const IMPORT_DIR := "user://characters/imported"
const SUPPORTED := ["glb", "gltf"]


# ------------------------------------------------------------------ validasi

static func _fail(msg: String) -> Dictionary:
	return {"ok": false, "error": msg}


## Periksa isi byte sebuah GLB. Hasil: {ok, bytes (dipotong sesuai header), json} atau {ok:false, error}.
static func inspect_glb(bytes: PackedByteArray) -> Dictionary:
	if bytes.size() < 20:
		return _fail("Berkas terlalu kecil untuk berformat GLB.")
	if bytes.size() > MAX_BYTES:
		return _fail("Ukuran berkas melebihi batas 64 MB.")
	if bytes.decode_u32(0) != GLB_MAGIC:
		return _fail("Bukan berkas GLB yang valid (header tidak cocok).")
	if bytes.decode_u32(4) != 2:
		return _fail("Versi GLB tidak didukung (hanya versi 2).")
	var total := bytes.decode_u32(8)
	if total > bytes.size():
		return _fail("Berkas GLB terpotong atau rusak (ukuran di header lebih besar dari isi berkas).")
	if total < 20:
		return _fail("Header GLB rusak.")
	var trimmed := bytes.slice(0, total) if total < bytes.size() else bytes
	var clen := trimmed.decode_u32(12)
	if trimmed.decode_u32(16) != CHUNK_JSON:
		return _fail("Struktur GLB tidak valid (bagian JSON tidak ditemukan).")
	if clen == 0 or 20 + clen > trimmed.size():
		return _fail("Bagian JSON pada GLB rusak atau terpotong.")
	var chunk := trimmed.slice(20, 20 + clen)
	var end := chunk.size()
	while end > 0 and (chunk[end - 1] == 0 or chunk[end - 1] == 32):  # padding chunk (spasi/NUL)
		end -= 1
	var text := chunk.slice(0, end).get_string_from_utf8()
	var json := JSON.new()
	if json.parse(text) != OK or not (json.data is Dictionary):
		return _fail("Data JSON di dalam GLB tidak bisa dibaca.")
	var v := validate_json(json.data, true, "")
	if not v["ok"]:
		return v
	return {"ok": true, "bytes": trimmed, "json": json.data}


## Periksa isi JSON glTF. `is_glb`: GLB tidak boleh merujuk berkas luar.
static func validate_json(data: Dictionary, is_glb: bool, base_dir: String) -> Dictionary:
	var asset = data.get("asset")
	if not (asset is Dictionary) or not str(asset.get("version", "")).begins_with("2"):
		return _fail("Berkas bukan glTF 2.0.")
	var nodes = data.get("nodes", [])
	if nodes is Array and nodes.size() > MAX_NODES:
		return _fail("Model terlalu kompleks (lebih dari %d node)." % MAX_NODES)
	var external_bytes := 0
	for key in ["buffers", "images"]:
		var arr = data.get(key, [])
		if not (arr is Array):
			return _fail("Struktur glTF tidak valid (%s)." % key)
		for item in arr:
			if not (item is Dictionary):
				return _fail("Struktur glTF tidak valid (%s)." % key)
			if not item.has("uri"):
				continue
			var uri := str(item["uri"])
			if uri.begins_with("data:"):
				continue
			if is_glb:
				return _fail("GLB ini merujuk berkas luar (%s). Ekspor ulang sebagai GLB mandiri." % uri.get_file())
			if not uri_is_safe(uri):
				return _fail("GLTF merujuk lokasi yang tidak aman: %s" % uri.left(60))
			var full := base_dir.path_join(uri.uri_decode())
			if not FileAccess.file_exists(full):
				return _fail("Berkas pendukung tidak ditemukan: %s. Pastikan .bin dan tekstur berada di folder yang sama." % uri.get_file())
			var f := FileAccess.open(full, FileAccess.READ)
			if f != null:
				external_bytes += f.get_length()
				f.close()
			if external_bytes > MAX_BYTES:
				return _fail("Total ukuran berkas pendukung melebihi 64 MB.")
	return {"ok": true}


## URI relatif yang aman: bukan jaringan, bukan absolut, tanpa ".." dan tanpa backslash/drive.
static func uri_is_safe(uri: String) -> bool:
	if uri.is_empty():
		return false
	for u in [uri, uri.uri_decode()]:
		var s: String = u
		if s.contains("://") or s.begins_with("/") or s.begins_with("\\") or s.contains("..") or s.contains(":") or s.contains("\\") or s.contains("\u0000"):
			return false
	return true


## Validasi cepat sebuah berkas di disk tanpa memuat modelnya. {ok, kind, size} atau {ok:false, error}.
static func validate_path(path: String) -> Dictionary:
	var ext := path.get_extension().to_lower()
	if not (ext in SUPPORTED):
		return _fail("Format .%s tidak didukung. Pilih berkas .glb atau .gltf." % ext)
	if not FileAccess.file_exists(path):
		return _fail("Berkas tidak ditemukan.")
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return _fail("Berkas tidak bisa dibuka (izin akses ditolak?).")
	var size := f.get_length()
	f.close()
	if size == 0:
		return _fail("Berkas kosong.")
	if size > MAX_BYTES:
		return _fail("Ukuran berkas %.1f MB melebihi batas 64 MB." % (size / 1048576.0))
	if ext == "glb":
		var head := FileAccess.get_file_as_bytes(path)
		var r := inspect_glb(head)
		if not r["ok"]:
			return r
	else:
		var t := FileUtils.read_json(path)
		if not t["ok"]:
			return t
		if not (t["json"] is Dictionary):
			return _fail("Isi GLTF tidak valid.")
		var v := validate_json(t["json"], false, path.get_base_dir())
		if not v["ok"]:
			return v
	return {"ok": true, "kind": ext, "size": size}


# ------------------------------------------------------------------ pemuatan scene

## Muat byte GLB menjadi scene. {ok, scene} atau {ok:false, error}. Pemanggil bertanggung jawab atas `scene`.
static func load_scene_from_bytes(bytes: PackedByteArray) -> Dictionary:
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var err := doc.append_from_buffer(bytes, "", state)
	if err != OK:
		return _fail("Model tidak bisa dibaca (kode %d). Berkas mungkin rusak atau memakai fitur yang belum didukung." % err)
	var scene := doc.generate_scene(state)
	if scene == null or not (scene is Node3D):
		if scene != null:
			scene.free()
		return _fail("Model tidak menghasilkan scene 3D yang valid.")
	return {"ok": true, "scene": scene}


static func load_scene_from_gltf_file(path: String) -> Dictionary:
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var err := doc.append_from_file(path, state)
	if err != OK:
		return _fail("GLTF tidak bisa dibaca (kode %d)." % err)
	var scene := doc.generate_scene(state)
	if scene == null or not (scene is Node3D):
		if scene != null:
			scene.free()
		return _fail("GLTF tidak menghasilkan scene 3D yang valid.")
	return {"ok": true, "scene": scene}


## Statistik model: {triangles, vertices, meshes, bones, animations, aabb}.
static func scene_stats(scene: Node3D) -> Dictionary:
	var tris := 0
	var verts := 0
	var meshes := 0
	var box := AABB()
	var first := true
	for mi in scene.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if m.mesh == null:
			continue
		meshes += 1
		for s in m.mesh.get_surface_count():
			var arr := m.mesh.surface_get_arrays(s)
			var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			verts += v.size()
			var idx = arr[Mesh.ARRAY_INDEX]
			tris += (idx as PackedInt32Array).size() / 3 if idx != null else v.size() / 3
		var b := relative_transform(m, scene) * m.get_aabb()
		if first:
			box = b
			first = false
		else:
			box = box.merge(b)
	var bones := 0
	for sk in scene.find_children("*", "Skeleton3D", true, false):
		bones += (sk as Skeleton3D).get_bone_count()
	var anims: Array[String] = []
	for ap in scene.find_children("*", "AnimationPlayer", true, false):
		for n in (ap as AnimationPlayer).get_animation_list():
			if String(n) != "RESET" and not anims.has(String(n)):
				anims.append(String(n))
	return {"triangles": tris, "vertices": verts, "meshes": meshes, "bones": bones, "animations": anims, "aabb": box, "empty": first}


## Transform `n` relatif terhadap `root` tanpa perlu berada di dalam tree. BoneAttachment3D (mesh kaku yang
## menempel pada tulang) memakai pose global tulangnya, bukan transform lokalnya yang baru diperbarui saat di tree.
static func relative_transform(n: Node3D, root: Node) -> Transform3D:
	var t := Transform3D.IDENTITY
	var cur: Node = n
	while cur != null and cur != root:
		if cur is BoneAttachment3D and cur.get_parent() is Skeleton3D:
			var sk := cur.get_parent() as Skeleton3D
			var bi := sk.find_bone((cur as BoneAttachment3D).bone_name)
			if bi < 0 and (cur as BoneAttachment3D).bone_idx >= 0:
				bi = (cur as BoneAttachment3D).bone_idx
			if bi >= 0:
				t = sk.get_bone_global_pose(bi) * t
			else:
				t = (cur as Node3D).transform * t
		elif cur is Node3D:
			t = (cur as Node3D).transform * t
		cur = cur.get_parent()
	return t


## Skala + geser agar model berdiri di lantai (y=0), terpusat di XZ, tingginya ~1,8 m
## (dan tidak lebih lebar dari 2,5 m).
static func normalization_for(aabb: AABB) -> Dictionary:
	var size := aabb.size
	var s := 1.0
	if size.y > 0.0001:
		s = TARGET_HEIGHT / size.y
	var wide := maxf(size.x, size.z)
	if wide > 0.0001:
		s = minf(s, MAX_FOOTPRINT / wide)
	var c := aabb.get_center()
	return {"scale": s, "offset": Vector3(-c.x * s, -aabb.position.y * s, -c.z * s)}


# ------------------------------------------------------------------ impor ke penyimpanan aplikasi

## Validasi, uji-muat, lalu salin model ke penyimpanan privat. Berkas asli tidak diubah.
## Hasil: {ok, entry, already(bool)} atau {ok:false, error}.
static func import_from_path(path: String, display_name: String = "") -> Dictionary:
	var v := validate_path(path)
	if not v["ok"]:
		return v
	var ext: String = v["kind"]
	var bytes := PackedByteArray()
	var scene: Node3D
	if ext == "glb":
		bytes = (inspect_glb(FileAccess.get_file_as_bytes(path)))["bytes"]
		var r := load_scene_from_bytes(bytes)
		if not r["ok"]:
			return r
		scene = r["scene"]
	else:
		var r2 := load_scene_from_gltf_file(path)
		if not r2["ok"]:
			return r2
		scene = r2["scene"]
		var conv := _scene_to_glb_bytes(scene)
		if not conv["ok"]:
			scene.free()
			return conv
		bytes = conv["bytes"]
		if bytes.size() > MAX_BYTES:
			scene.free()
			return _fail("Hasil konversi GLTF melebihi batas 64 MB.")
	var st := scene_stats(scene)
	scene.free()
	if st["empty"] or int(st["triangles"]) == 0:
		return _fail("Model tidak memiliki geometri (mesh) yang bisa ditampilkan.")
	if int(st["triangles"]) > MAX_TRIANGLES:
		return _fail("Model terlalu berat: %d segitiga (batas %d). Sederhanakan model di aplikasi 3D lalu impor lagi." % [st["triangles"], MAX_TRIANGLES])
	var name_clean := display_name.strip_edges()
	if name_clean.is_empty():
		name_clean = path.get_file().get_basename().replace("_", " ").strip_edges()
	if name_clean.is_empty():
		name_clean = "Model impor"
	name_clean = name_clean.substr(0, 40)
	var id := "glb_%s_%s" % [FileUtils.slug(name_clean), _short_hash(bytes)]
	var dir := IMPORT_DIR.path_join(id)
	if FileAccess.file_exists(dir.path_join("meta.json")):
		var ex := entry_from_dir(dir)
		if ex["ok"]:
			return {"ok": true, "entry": ex["entry"], "already": true}
	var werr := FileUtils.write_bytes_atomic(dir.path_join("model.glb"), bytes)
	if werr != OK:
		return _fail("Gagal menyimpan model (kode %d). Ruang penyimpanan penuh?" % werr)
	var norm := normalization_for(st["aabb"])
	var meta := {
		"version": 1, "id": id, "name": name_clean, "source_file": path.get_file(),
		"imported_at": Time.get_datetime_string_from_system(true),
		"size_bytes": bytes.size(), "triangles": st["triangles"], "vertices": st["vertices"],
		"bones": st["bones"], "animations": st["animations"], "scale": norm["scale"],
	}
	var merr := FileUtils.write_text_atomic(dir.path_join("meta.json"), JSON.stringify(meta, "\t"))
	if merr != OK:
		FileUtils.remove_dir_recursive(dir)
		return _fail("Gagal menyimpan metadata model (kode %d)." % merr)
	var e := entry_from_dir(dir)
	if not e["ok"]:
		return e
	return {"ok": true, "entry": e["entry"], "already": false}


static func _short_hash(bytes: PackedByteArray) -> String:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(bytes)
	return ctx.finish().hex_encode().substr(0, 8)


static func _scene_to_glb_bytes(scene: Node3D) -> Dictionary:
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var err := doc.append_from_scene(scene, state)
	if err != OK:
		return _fail("Konversi GLTF ke GLB gagal (kode %d)." % err)
	var tmp := "user://cache/convert_tmp.glb"
	FileUtils.ensure_dir(tmp.get_base_dir())
	err = doc.write_to_filesystem(state, tmp)
	if err != OK:
		return _fail("Konversi GLTF ke GLB gagal saat menulis (kode %d)." % err)
	var b := FileAccess.get_file_as_bytes(tmp)
	DirAccess.remove_absolute(tmp)
	var ins := inspect_glb(b)
	if not ins["ok"]:
		return ins
	return {"ok": true, "bytes": ins["bytes"]}


## Entri pustaka dari folder impor. {ok, entry} atau {ok:false, error}.
static func entry_from_dir(dir: String) -> Dictionary:
	var r := FileUtils.read_json(dir.path_join("meta.json"))
	if not r["ok"]:
		return r
	if not (r["json"] is Dictionary):
		return _fail("Metadata model rusak.")
	var meta: Dictionary = r["json"]
	var id := str(meta.get("id", ""))
	if id.is_empty() or id != dir.get_file():
		return _fail("Metadata model tidak cocok dengan foldernya.")
	var anims: Array = meta.get("animations", []) if meta.get("animations") is Array else []
	return {"ok": true, "entry": {
		"id": id, "name": str(meta.get("name", "Model impor")).substr(0, 40), "category": "mine", "source": "imported",
		"path": dir.path_join("model.glb"), "dir": dir, "meta": meta,
		"description": "Model impor · %d segitiga · %d animasi" % [int(meta.get("triangles", 0)), anims.size()],
	}}


## Muat scene untuk sebuah entri bertipe imported/bundled. {ok, scene, norm} atau {ok:false, error}.
static func load_entry_scene(entry: Dictionary) -> Dictionary:
	var path: String = entry.get("path", "")
	if path.is_empty() or not FileAccess.file_exists(path):
		return _fail("Berkas model tidak ditemukan.")
	var ins := inspect_glb(FileAccess.get_file_as_bytes(path))
	if not ins["ok"]:
		return ins
	var r := load_scene_from_bytes(ins["bytes"])
	if not r["ok"]:
		return r
	var scene: Node3D = r["scene"]
	var st := scene_stats(scene)
	return {"ok": true, "scene": scene, "norm": normalization_for(st["aabb"]), "stats": st}
