extends RefCounted
## Daftar karakter bawaan. Semua dibuat dari kode (spec prosedural) sehingga orisinal dan bebas hak cipta,
## kecuali "Robot Ekspresif" yang berupa model GLB berlisensi CC0 (lihat docs/LICENSES.md).
##
## Catatan jujur: "Realistis" = proporsi tubuh manusia yang realistis dalam gaya low-poly,
## bukan foto-realistis. Untuk model foto-realistis, impor berkas GLB/GLTF milik Anda.

const Spec = preload("res://scripts/characters/character_spec.gd")

const CATEGORIES := [
	{"id": "realistic", "label": "Realistis"},
	{"id": "cartoon", "label": "Kartun"},
	{"id": "mine", "label": "Milik saya"},
]

const BUNDLED_GLB := "res://assets/characters/robot_expressive.glbdata"


static func _h(over: Dictionary) -> Dictionary:
	var s := Spec.defaults("humanoid")
	for k in over:
		if over[k] is Dictionary and s.has(k) and s[k] is Dictionary:
			(s[k] as Dictionary).merge(over[k], true)
		else:
			s[k] = over[k]
	return Spec.normalize(s)


static func _q(over: Dictionary) -> Dictionary:
	var s := Spec.defaults("quadruped")
	for k in over:
		s[k] = over[k]
	return Spec.normalize(s)


static func _e(id: String, name: String, category: String, spec: Dictionary, desc: String) -> Dictionary:
	var sp := spec.duplicate(true)
	sp["name"] = name
	return {"id": id, "name": name, "category": category, "source": "builtin", "spec": Spec.normalize(sp), "description": desc}


static func entries() -> Array:
	var out: Array = []
	# ---------------- realistis ----------------
	out.append(_e("real_man", "Pria Dewasa", "realistic", _h({
		"gender": "male", "height": 1.78, "build": 0.5, "hair_style": "short", "hair": "#2b1d14", "skin": "#d9a47c",
		"top": {"style": "tshirt", "color": "#4b5563", "pattern": "plain"}, "bottom": {"style": "pants", "color": "#2f3a55", "pattern": "denim"},
		"shoes": {"style": "sneakers", "color": "#e5e7eb"}}), "Proporsi pria dewasa, kaos dan jeans."))
	out.append(_e("real_woman", "Wanita Dewasa", "realistic", _h({
		"gender": "female", "height": 1.66, "build": 0.4, "hair_style": "long", "hair": "#4a2c17", "skin": "#e8b896",
		"top": {"style": "longsleeve", "color": "#0f766e", "pattern": "plain"}, "bottom": {"style": "pants", "color": "#1f2937", "pattern": "plain"},
		"shoes": {"style": "boots", "color": "#3b2a1e"}}), "Proporsi wanita dewasa, rambut panjang."))
	out.append(_e("real_boy", "Anak Laki-laki", "realistic", _h({
		"gender": "male", "age": "child", "height": 1.25, "build": 0.45, "hair_style": "short", "hair": "#1c1411", "skin": "#e0ac86",
		"top": {"style": "tshirt", "color": "#dc2626", "pattern": "stripes"}, "bottom": {"style": "shorts", "color": "#1d4ed8", "pattern": "plain"},
		"shoes": {"style": "sneakers", "color": "#f3f4f6"}}), "Anak laki-laki sekitar 8 tahun."))
	out.append(_e("real_girl", "Anak Perempuan", "realistic", _h({
		"gender": "female", "age": "child", "height": 1.2, "build": 0.4, "hair_style": "ponytail", "hair": "#6b4423", "skin": "#f2d0b5",
		"top": {"style": "dress", "color": "#f59e0b", "pattern": "dots"}, "bottom": {"style": "none", "color": "#f59e0b", "pattern": "plain"},
		"shoes": {"style": "sneakers", "color": "#f472b6"}}), "Anak perempuan sekitar 7 tahun, gaun kuning."))
	out.append(_e("real_athletic", "Pria Atletis", "realistic", _h({
		"gender": "male", "height": 1.86, "build": 0.85, "hair_style": "short", "hair": "#1c1411", "skin": "#9a6339",
		"top": {"style": "tank", "color": "#111827", "pattern": "plain"}, "bottom": {"style": "shorts", "color": "#ef4444", "pattern": "plain"},
		"shoes": {"style": "sneakers", "color": "#ffffff"}}), "Tubuh atletis dan bahu lebar."))
	out.append(_e("real_slim", "Wanita Langsing", "realistic", _h({
		"gender": "female", "height": 1.72, "build": 0.1, "hair_style": "ponytail", "hair": "#d9b24c", "skin": "#f2d0b5",
		"top": {"style": "tank", "color": "#e5e7eb", "pattern": "plain"}, "bottom": {"style": "pants", "color": "#312e81", "pattern": "plain"},
		"shoes": {"style": "sneakers", "color": "#f9a8d4"}}), "Tubuh langsing dan tinggi."))
	out.append(_e("real_heavy", "Pria Bertubuh Besar", "realistic", _h({
		"gender": "male", "height": 1.82, "build": 1.0, "hair_style": "none", "hair": "#1c1411", "skin": "#c68a5e",
		"top": {"style": "hoodie", "color": "#475569", "pattern": "plain"}, "bottom": {"style": "pants", "color": "#1f2937", "pattern": "plain"},
		"shoes": {"style": "boots", "color": "#292524"}}), "Tubuh besar dan kekar, hoodie."))
	out.append(_e("real_suit", "Pria Berjas", "realistic", _h({
		"gender": "male", "height": 1.8, "build": 0.45, "hair_style": "short", "hair": "#3b2a1e", "skin": "#e0ac86",
		"top": {"style": "jacket", "color": "#1f2937", "pattern": "plain"}, "bottom": {"style": "pants", "color": "#1f2937", "pattern": "plain"},
		"shoes": {"style": "boots", "color": "#111111"}}), "Jas gelap dan celana bahan."))
	out.append(_e("real_formal", "Wanita Formal", "realistic", _h({
		"gender": "female", "height": 1.68, "build": 0.4, "hair_style": "long", "hair": "#1c1411", "skin": "#c68a5e",
		"top": {"style": "jacket", "color": "#1e3a8a", "pattern": "plain"}, "bottom": {"style": "skirt", "color": "#1e3a8a", "pattern": "plain"},
		"shoes": {"style": "boots", "color": "#111111"}}), "Blazer dan rok formal."))
	# ---------------- kartun ----------------
	out.append(_e("cart_man", "Kartun Pria", "cartoon", _h({
		"style": "cartoon", "gender": "male", "height": 1.7, "build": 0.5, "hair_style": "spiky", "hair": "#3b2a1e", "skin": "#f2c9a4",
		"top": {"style": "hoodie", "color": "#f97316", "pattern": "plain"}, "bottom": {"style": "pants", "color": "#1e3a8a", "pattern": "plain"},
		"shoes": {"style": "sneakers", "color": "#ffffff"}}), "Karakter kartun kepala besar."))
	out.append(_e("cart_woman", "Kartun Wanita", "cartoon", _h({
		"style": "cartoon", "gender": "female", "height": 1.6, "build": 0.4, "hair_style": "ponytail", "hair": "#7c2d12", "skin": "#f2d0b5",
		"top": {"style": "dress", "color": "#ec4899", "pattern": "plain"}, "bottom": {"style": "none", "color": "#ec4899", "pattern": "plain"},
		"shoes": {"style": "sneakers", "color": "#fde68a"}}), "Gaun pink, kuncir."))
	out.append(_e("cart_kid", "Kartun Anak", "cartoon", _h({
		"style": "cartoon", "gender": "neutral", "age": "child", "height": 1.1, "build": 0.55, "hair_style": "short", "hair": "#1c1411", "skin": "#e0ac86",
		"top": {"style": "tshirt", "color": "#22c55e", "pattern": "stripes"}, "bottom": {"style": "shorts", "color": "#2563eb", "pattern": "plain"},
		"shoes": {"style": "sneakers", "color": "#ef4444"}}), "Anak kartun ceria."))
	out.append(_e("film_man", "Gaya Film 3D Pria", "cartoon", _h({
		"style": "film3d", "gender": "male", "height": 1.75, "build": 0.45, "hair_style": "short", "hair": "#5b3a1a", "skin": "#f0c29b", "eyes": "#2563eb",
		"top": {"style": "jacket", "color": "#7c3aed", "pattern": "plain"}, "bottom": {"style": "pants", "color": "#374151", "pattern": "plain"},
		"shoes": {"style": "boots", "color": "#292524"}}), "Proporsi mirip film animasi 3D."))
	out.append(_e("film_woman", "Gaya Film 3D Wanita", "cartoon", _h({
		"style": "film3d", "gender": "female", "height": 1.65, "build": 0.35, "hair_style": "long", "hair": "#c2410c", "skin": "#f2d0b5", "eyes": "#16a34a",
		"top": {"style": "longsleeve", "color": "#14b8a6", "pattern": "plain"}, "bottom": {"style": "skirt", "color": "#7c3aed", "pattern": "plain"},
		"shoes": {"style": "boots", "color": "#4c1d95"}}), "Rambut panjang oranye, mata besar."))
	out.append(_e("robot_blue", "Robot Biru", "cartoon", _h({
		"style": "robot", "gender": "neutral", "height": 1.85, "build": 0.6, "hair_style": "none", "skin": "#9aa4b2", "eyes": "#38bdf8",
		"top": {"style": "jacket", "color": "#1d4ed8", "pattern": "plain"}, "bottom": {"style": "pants", "color": "#1e293b", "pattern": "plain"},
		"shoes": {"style": "boots", "color": "#9ca3af"}, "extras": ["antenna"]}), "Robot logam dengan antena."))
	out.append(_e("robot_mini", "Robot Mungil", "cartoon", _h({
		"style": "robot", "gender": "neutral", "age": "child", "height": 1.0, "build": 0.5, "hair_style": "none", "skin": "#d1d5db", "eyes": "#f59e0b",
		"top": {"style": "jacket", "color": "#ea580c", "pattern": "plain"}, "bottom": {"style": "pants", "color": "#374151", "pattern": "plain"},
		"shoes": {"style": "boots", "color": "#6b7280"}, "extras": ["antenna"]}), "Robot kecil oranye."))
	out.append(_e("fant_elf", "Elf", "cartoon", _h({
		"style": "fantasy", "gender": "female", "height": 1.78, "build": 0.2, "hair_style": "long", "hair": "#e5e7eb", "skin": "#f3dcc7", "eyes": "#22c55e",
		"top": {"style": "longsleeve", "color": "#166534", "pattern": "weave"}, "bottom": {"style": "pants", "color": "#78350f", "pattern": "plain"},
		"shoes": {"style": "boots", "color": "#451a03"}, "extras": ["ears_elf"]}), "Telinga runcing, tunik hijau."))
	out.append(_e("fant_orc", "Ork", "cartoon", _h({
		"style": "fantasy", "gender": "male", "height": 2.05, "build": 1.0, "hair_style": "none", "skin": "#5b8c3a", "eyes": "#facc15",
		"top": {"style": "tank", "color": "#7c2d12", "pattern": "weave"}, "bottom": {"style": "pants", "color": "#44403c", "pattern": "plain"},
		"shoes": {"style": "boots", "color": "#292524"}, "extras": ["tusks"]}), "Besar, kulit hijau, taring."))
	out.append(_e("fant_imp", "Imp", "cartoon", _h({
		"style": "fantasy", "gender": "neutral", "height": 1.1, "build": 0.3, "hair_style": "none", "skin": "#b91c1c", "eyes": "#fde047",
		"top": {"style": "none", "color": "#000000", "pattern": "plain"}, "bottom": {"style": "shorts", "color": "#1c1917", "pattern": "plain"},
		"shoes": {"style": "none", "color": "#000000"}, "extras": ["horns", "tail", "glow_eyes"]}), "Makhluk kecil bertanduk dan berekor."))
	# ---------------- hewan ----------------
	out.append(_e("quad_cat", "Kucing", "cartoon", _q({"species": "cat", "height": 0.27, "coat": "#c9803a", "accent": "#f3e6d0", "eyes": "#3d7a3a"}), "Kucing oranye, rig berkaki empat."))
	out.append(_e("quad_dog", "Anjing", "cartoon", _q({"species": "dog", "height": 0.55, "coat": "#8d6e4f", "accent": "#f1e7d6", "eyes": "#3b2a1e"}), "Anjing cokelat, telinga terkulai."))
	out.append(_e("quad_horse", "Kuda", "cartoon", _q({"species": "horse", "height": 1.5, "coat": "#6b3f1d", "accent": "#1c1411", "eyes": "#1c1411"}), "Kuda dengan surai dan ekor gelap."))
	# ---------------- model GLB bawaan (CC0) ----------------
	out.append({
		"id": "glb_robot_expressive", "name": "Robot Ekspresif (GLB)", "category": "cartoon", "source": "bundled",
		"path": BUNDLED_GLB, "license": "CC0 1.0 — Tomás Laulhé (Quaternius)",
		"description": "Model GLB CC0 dengan 14 animasi bawaan (Dance, Run, Wave, dll.).",
	})
	return out
