extends RefCounted
## Utilitas berkas yang aman: tulis atomik (tulis ke .tmp lalu ganti nama) supaya berkas lama
## tidak rusak jika aplikasi berhenti di tengah penyimpanan.


static func ensure_dir(path: String) -> Error:
	if DirAccess.dir_exists_absolute(path):
		return OK
	return DirAccess.make_dir_recursive_absolute(path)


static func write_bytes_atomic(path: String, bytes: PackedByteArray) -> Error:
	var err := ensure_dir(path.get_base_dir())
	if err != OK:
		return err
	var tmp := path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	f.store_buffer(bytes)
	var werr := f.get_error()
	f.close()
	if werr != OK:
		DirAccess.remove_absolute(tmp)
		return werr
	return DirAccess.rename_absolute(tmp, path)


static func write_text_atomic(path: String, text: String) -> Error:
	return write_bytes_atomic(path, text.to_utf8_buffer())


## {ok, text|error}
static func read_text(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {"ok": false, "error": "Berkas tidak ditemukan."}
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {"ok": false, "error": "Tidak bisa membuka berkas (kode %d)." % FileAccess.get_open_error()}
	var t := f.get_as_text()
	f.close()
	return {"ok": true, "text": t}


## {ok, json(Variant)|error}
static func read_json(path: String) -> Dictionary:
	var r := read_text(path)
	if not r["ok"]:
		return r
	var j := JSON.new()
	if j.parse(r["text"]) != OK:
		return {"ok": false, "error": "JSON rusak: %s" % j.get_error_message()}
	return {"ok": true, "json": j.data}


## Nama berkas aman: huruf/angka/_/- saja, huruf kecil, maks 32 karakter.
static func slug(s: String) -> String:
	var out := ""
	for i in s.length():
		var ch := s[i]
		var c := ch.unicode_at(0)
		var ok := (c >= 48 and c <= 57) or (c >= 97 and c <= 122) or ch == "_" or ch == "-"
		if c >= 65 and c <= 90:
			ch = ch.to_lower()
			ok = true
		if ok:
			out += ch
		elif ch == " " and not out.ends_with("_"):
			out += "_"
	out = out.strip_edges().substr(0, 32)
	return out if not out.is_empty() else "model"


## Hapus folder beserta isinya (hanya dipanggil atas permintaan eksplisit pengguna).
static func remove_dir_recursive(path: String) -> Error:
	var d := DirAccess.open(path)
	if d == null:
		return ERR_FILE_CANT_OPEN
	for f in d.get_files():
		DirAccess.remove_absolute(path.path_join(f))
	for sub in d.get_directories():
		remove_dir_recursive(path.path_join(sub))
	return DirAccess.remove_absolute(path)
