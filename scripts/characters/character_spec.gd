extends RefCounted
## Spesifikasi karakter prosedural: data murni (Dictionary yang aman untuk JSON).
## Semua karakter bawaan, karakter kustom, dan (nanti) isi proyek tersimpan sebagai spec ini.

const VERSION := 1

const RIGS: Array[String] = ["humanoid", "quadruped"]
const STYLES: Array[String] = ["realistic", "cartoon", "film3d", "robot", "fantasy"]
const GENDERS: Array[String] = ["male", "female", "neutral"]
const AGES: Array[String] = ["adult", "child"]
const HAIR_STYLES: Array[String] = ["none", "short", "long", "ponytail", "spiky", "afro"]
const TOP_STYLES: Array[String] = ["none", "tshirt", "longsleeve", "tank", "jacket", "hoodie", "dress"]
const BOTTOM_STYLES: Array[String] = ["none", "pants", "shorts", "skirt"]
const SHOE_STYLES: Array[String] = ["none", "sneakers", "boots"]
const PATTERNS: Array[String] = ["plain", "stripes", "checker", "denim", "dots", "weave"]
const EXTRAS: Array[String] = ["ears_elf", "horns", "tusks", "tail", "antenna", "glow_eyes"]
const SPECIES: Array[String] = ["cat", "dog", "horse"]

const HEIGHT_RANGE_HUMANOID := Vector2(0.6, 2.3)
const HEIGHT_RANGE_QUADRUPED := Vector2(0.15, 2.0)
const MAX_NAME_LENGTH := 40

## Label tampilan (Bahasa Indonesia) untuk nilai enum.
const LABELS := {
	"hair_style": {"none": "Tanpa rambut", "short": "Pendek", "long": "Panjang", "ponytail": "Kuncir", "spiky": "Runcing", "afro": "Keriting besar"},
	"top": {"none": "Tanpa atasan", "tshirt": "Kaos", "longsleeve": "Lengan panjang", "tank": "Tanpa lengan", "jacket": "Jaket", "hoodie": "Hoodie", "dress": "Gaun"},
	"bottom": {"none": "Tanpa bawahan", "pants": "Celana panjang", "shorts": "Celana pendek", "skirt": "Rok"},
	"shoes": {"none": "Tanpa alas kaki", "sneakers": "Sepatu kets", "boots": "Sepatu bot"},
	"pattern": {"plain": "Polos", "stripes": "Garis", "checker": "Kotak-kotak", "denim": "Denim", "dots": "Bintik", "weave": "Tenun"},
}

## Warna kulit siap pilih untuk antarmuka kustomisasi.
const SKIN_TONES: Array[String] = ["#f2d0b5", "#e0ac86", "#c68a5e", "#9a6339", "#6b4226", "#43271a"]
const HAIR_COLORS: Array[String] = ["#1c1411", "#3b2a1e", "#6b4423", "#b5651d", "#d9b24c", "#9aa0a6", "#c2410c", "#6d28d9"]


static func defaults(rig: String = "humanoid") -> Dictionary:
	if rig == "quadruped":
		return {
			"version": VERSION, "name": "Hewan", "rig": "quadruped", "style": "cartoon",
			"species": "cat", "height": 0.3,
			"coat": "#c9803a", "accent": "#f3e6d0", "eyes": "#3d7a3a",
		}
	return {
		"version": VERSION, "name": "Karakter", "rig": "humanoid", "style": "realistic",
		"gender": "male", "age": "adult", "height": 1.75, "build": 0.5,
		"head_scale": 1.0, "leg_scale": 1.0, "arm_scale": 1.0,
		"skin": "#e0ac86", "eyes": "#3b2a1e",
		"hair_style": "short", "hair": "#3b2a1e",
		"top": {"style": "tshirt", "color": "#3f6fd8", "pattern": "plain"},
		"bottom": {"style": "pants", "color": "#2f3a55", "pattern": "denim"},
		"shoes": {"style": "sneakers", "color": "#f1f1f1"},
		"extras": [],
	}


## Lengkapi nilai yang hilang, paksa nilai ke rentang/enum yang valid, dan buang kunci asing.
## Selalu mengembalikan spec yang aman dipakai builder, apa pun isi masukan.
static func normalize(input: Dictionary) -> Dictionary:
	var rig: String = _pick(input.get("rig", "humanoid"), RIGS, "humanoid")
	var out := defaults(rig)
	out["name"] = _clean_name(input.get("name", out["name"]), out["name"])
	out["style"] = _pick(input.get("style", out["style"]), STYLES, out["style"])
	if rig == "quadruped":
		out["species"] = _pick(input.get("species", out["species"]), SPECIES, out["species"])
		out["height"] = _num(input.get("height", out["height"]), HEIGHT_RANGE_QUADRUPED.x, HEIGHT_RANGE_QUADRUPED.y, out["height"])
		for k in ["coat", "accent", "eyes"]:
			out[k] = _color(input.get(k, out[k]), out[k])
		return out

	out["gender"] = _pick(input.get("gender", out["gender"]), GENDERS, out["gender"])
	out["age"] = _pick(input.get("age", out["age"]), AGES, out["age"])
	out["height"] = _num(input.get("height", out["height"]), HEIGHT_RANGE_HUMANOID.x, HEIGHT_RANGE_HUMANOID.y, out["height"])
	out["build"] = _num(input.get("build", out["build"]), 0.0, 1.0, out["build"])
	for k in ["head_scale", "leg_scale", "arm_scale"]:
		out[k] = _num(input.get(k, out[k]), 0.7, 1.5, 1.0)
	out["skin"] = _color(input.get("skin", out["skin"]), out["skin"])
	out["eyes"] = _color(input.get("eyes", out["eyes"]), out["eyes"])
	out["hair_style"] = _pick(input.get("hair_style", out["hair_style"]), HAIR_STYLES, out["hair_style"])
	out["hair"] = _color(input.get("hair", out["hair"]), out["hair"])

	var top_in: Dictionary = input.get("top", {}) if input.get("top") is Dictionary else {}
	out["top"] = {
		"style": _pick(top_in.get("style", out["top"]["style"]), TOP_STYLES, out["top"]["style"]),
		"color": _color(top_in.get("color", out["top"]["color"]), out["top"]["color"]),
		"pattern": _pick(top_in.get("pattern", out["top"]["pattern"]), PATTERNS, "plain"),
	}
	var bot_in: Dictionary = input.get("bottom", {}) if input.get("bottom") is Dictionary else {}
	out["bottom"] = {
		"style": _pick(bot_in.get("style", out["bottom"]["style"]), BOTTOM_STYLES, out["bottom"]["style"]),
		"color": _color(bot_in.get("color", out["bottom"]["color"]), out["bottom"]["color"]),
		"pattern": _pick(bot_in.get("pattern", out["bottom"]["pattern"]), PATTERNS, "plain"),
	}
	var shoe_in: Dictionary = input.get("shoes", {}) if input.get("shoes") is Dictionary else {}
	out["shoes"] = {
		"style": _pick(shoe_in.get("style", out["shoes"]["style"]), SHOE_STYLES, out["shoes"]["style"]),
		"color": _color(shoe_in.get("color", out["shoes"]["color"]), out["shoes"]["color"]),
	}
	var extras: Array = []
	if input.get("extras") is Array:
		for e in input["extras"]:
			if str(e) in EXTRAS and not extras.has(str(e)):
				extras.append(str(e))
	out["extras"] = extras
	return out


static func to_json(spec: Dictionary) -> String:
	return JSON.stringify(normalize(spec), "\t")


## Parse JSON mentah (mis. dari berkas pengguna). Tidak pernah melempar; hasilnya selalu valid atau ok=false.
static func from_json(text: String) -> Dictionary:
	var json := JSON.new()
	if json.parse(text) != OK:
		return {"ok": false, "error": "JSON tidak valid: %s" % json.get_error_message()}
	if not (json.data is Dictionary):
		return {"ok": false, "error": "Isi berkas bukan objek karakter."}
	var data: Dictionary = json.data
	if int(data.get("version", VERSION)) > VERSION:
		return {"ok": false, "error": "Versi berkas lebih baru dari aplikasi ini."}
	return {"ok": true, "spec": normalize(data)}


## Kunci singkat yang berubah jika tampilan karakter berubah (untuk cache thumbnail).
static func fingerprint(spec: Dictionary) -> String:
	return JSON.stringify(normalize(spec), "", true).sha256_text().substr(0, 16)


static func color_of(hex: String) -> Color:
	return Color.html(hex) if Color.html_is_valid(hex) else Color.MAGENTA


static func hex_of(c: Color) -> String:
	return "#" + c.to_html(false)


# ------------------------------------------------------------------ internal

static func _pick(v, options: Array, fallback) -> String:
	var s := str(v)
	return s if s in options else str(fallback)


static func _num(v, lo: float, hi: float, fallback) -> float:
	if typeof(v) != TYPE_FLOAT and typeof(v) != TYPE_INT:
		return float(fallback)
	var f := float(v)
	if is_nan(f) or is_inf(f):
		return float(fallback)
	return clampf(f, lo, hi)


static func _color(v, fallback) -> String:
	var s := str(v)
	if s.begins_with("#") and Color.html_is_valid(s):
		return "#" + Color.html(s).to_html(false)
	return str(fallback)


static func _clean_name(v, fallback) -> String:
	var s := str(v).strip_edges()
	# Buang karakter kontrol; batasi panjang.
	var clean := ""
	for i in s.length():
		if s.unicode_at(i) >= 32:
			clean += s[i]
	clean = clean.substr(0, MAX_NAME_LENGTH).strip_edges()
	return clean if not clean.is_empty() else str(fallback)
