extends RefCounted
## Material karakter. Satu Dictionary: nama surface -> StandardMaterial3D.
## Setiap material memakai tekstur prosedural (kulit, rambut, kain) kecuali permukaan mengilap seperti mata.

const Spec = preload("res://scripts/characters/character_spec.gd")
const Tex = preload("res://scripts/characters/procedural_textures.gd")


static func _mat(color: Color, rough: float, metallic: float = 0.0, tex: Texture2D = null) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color.WHITE if tex != null else color
	m.albedo_texture = tex
	m.roughness = rough
	m.metallic = metallic
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	return m


static func _glow(color: Color, energy: float = 1.6) -> StandardMaterial3D:
	var m := _mat(color, 0.3)
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	return m


static func humanoid(spec: Dictionary) -> Dictionary:
	var style: String = spec["style"]
	var skin_c := Spec.color_of(spec["skin"])
	var hair_c := Spec.color_of(spec["hair"])
	var eye_c := Spec.color_of(spec["eyes"])
	var top: Dictionary = spec["top"]
	var bottom: Dictionary = spec["bottom"]
	var shoes: Dictionary = spec["shoes"]
	var top_c := Spec.color_of(top["color"])
	var bot_c := Spec.color_of(bottom["color"])
	var shoe_c := Spec.color_of(shoes["color"])
	var out := {}

	if style == "robot":
		# Robot: kulit = badan logam, atasan = panel aksen, bawahan = sendi gelap.
		out["skin"] = _mat(skin_c, 0.32, 0.85)
		out["top"] = _mat(top_c, 0.4, 0.7)
		out["bottom"] = _mat(bot_c, 0.5, 0.8)
		out["shoes"] = _mat(shoe_c, 0.5, 0.75)
		out["hair"] = _mat(hair_c, 0.4, 0.7)
		out["eye_white"] = _glow(eye_c.lightened(0.35), 2.2)
		out["iris"] = _glow(eye_c, 2.0)
		out["pupil"] = _mat(Color(0.02, 0.02, 0.03), 0.5)
		out["mouth"] = _mat(Color(0.05, 0.05, 0.06), 0.6)
		out["accent"] = _mat(top_c, 0.35, 0.8)
		out["tusk"] = _mat(Color("e9e4d4"), 0.5)
		out["glow"] = _glow(eye_c, 2.4)
		return out

	var glossy := 0.42 if style == "film3d" else (0.58 if style == "cartoon" else 0.74)
	out["skin"] = _mat(skin_c, glossy, 0.0, Tex.skin(skin_c))
	out["hair"] = _mat(hair_c, 0.55, 0.0, Tex.hair(hair_c))
	out["top"] = _mat(top_c, 0.88, 0.0, Tex.fabric(top["pattern"], top_c))
	out["bottom"] = _mat(bot_c, 0.9, 0.0, Tex.fabric(bottom["pattern"], bot_c))
	out["shoes"] = _mat(shoe_c, 0.62, 0.0, Tex.fabric("plain", shoe_c))
	var eye_rough := 0.12 if style in ["cartoon", "film3d"] else 0.25
	out["eye_white"] = _mat(Color(0.97, 0.97, 0.96), eye_rough)
	out["iris"] = _mat(eye_c, 0.2)
	out["pupil"] = _mat(Color(0.02, 0.02, 0.03), 0.15)
	out["mouth"] = _mat(skin_c.darkened(0.45).lerp(Color("a3342f"), 0.5), 0.5)
	out["accent"] = _mat(top_c.lightened(0.15), 0.5)
	out["tusk"] = _mat(Color("e9e4d4"), 0.5)
	out["glow"] = _glow(eye_c, 1.8)
	if "glow_eyes" in spec["extras"]:
		out["iris"] = _glow(eye_c, 2.0)
	return out


static func quadruped(spec: Dictionary) -> Dictionary:
	var coat := Spec.color_of(spec["coat"])
	var accent := Spec.color_of(spec["accent"])
	var eye_c := Spec.color_of(spec["eyes"])
	var rough := 0.8 if spec["style"] == "realistic" else 0.62
	return {
		"coat": _mat(coat, rough, 0.0, Tex.hair(coat)),
		"accent": _mat(accent, rough, 0.0, Tex.hair(accent)),
		"inner": _mat(Color("e8a9a4"), 0.7),
		"nose": _mat(Color("2b1b1b"), 0.4),
		"eye_white": _mat(Color(0.97, 0.97, 0.94), 0.15),
		"iris": _mat(eye_c, 0.2),
		"pupil": _mat(Color(0.02, 0.02, 0.03), 0.15),
	}
