extends RefCounted
## Pembangun hewan berkaki empat prosedural (kucing, anjing, kuda). Orisinal, 100% dari kode.
## spec["height"] = tinggi bahu (m).

const Spec = preload("res://scripts/characters/character_spec.gd")
const Rig = preload("res://scripts/characters/quadruped_rig.gd")
const Kit = preload("res://scripts/characters/mesh_kit.gd")
const Mats = preload("res://scripts/characters/character_materials.gd")
const Humanoid = preload("res://scripts/characters/humanoid_builder.gd")

## Parameter per spesies (kelipatan tinggi bahu S).
const SPECIES := {
	"cat": {
		"len": 1.05, "body": Vector2(0.27, 0.30), "leg_r": 0.105, "paw_len": 0.22, "neck_len": 0.42, "neck_up": 55.0,
		"head_r": 0.36, "snout": 0.45, "head_pitch": 15.0, "tail_len": 1.5, "tail_r": 0.05, "ear": "tri", "front_x": 0.7, "back_x": 0.72,
	},
	"dog": {
		"len": 0.8, "body": Vector2(0.24, 0.28), "leg_r": 0.1, "paw_len": 0.24, "neck_len": 0.5, "neck_up": 48.0,
		"head_r": 0.30, "snout": 0.85, "head_pitch": 20.0, "tail_len": 0.75, "tail_r": 0.06, "ear": "floppy", "front_x": 0.68, "back_x": 0.7,
	},
	"horse": {
		"len": 0.85, "body": Vector2(0.21, 0.26), "leg_r": 0.085, "paw_len": 0.16, "neck_len": 0.62, "neck_up": 50.0,
		"head_r": 0.19, "snout": 1.8, "head_pitch": 38.0, "tail_len": 0.8, "tail_r": 0.04, "ear": "point", "front_x": 0.62, "back_x": 0.66,
	},
}

var spec: Dictionary
var kit: Kit
var q: Dictionary
var bi := {}
var S := 0.3
var P: Dictionary
var joints := {}
var yb := 0.2
var bl := 0.3
var paw_y := 0.03
var head_basis := Basis.IDENTITY
var head_c := Vector3.ZERO
var head_r := 0.1


static func build(spec_in: Dictionary, quality: int = 1) -> Dictionary:
	var b = new()
	return b._build(Spec.normalize(spec_in), quality)


static func layout_of(spec_in: Dictionary) -> Dictionary:
	var b = new()
	b.spec = Spec.normalize(spec_in)
	b._layout()
	return b._layout_info()


func _build(sp: Dictionary, quality: int) -> Dictionary:
	spec = sp
	_layout()
	q = Humanoid.QUALITY[clampi(quality, 0, Humanoid.QUALITY.size() - 1)]
	kit = Kit.new()
	kit.segs = int(q["segs"])
	kit.cap_rings = int(q["cap"])
	for n in Rig.BONES:
		bi[n] = Rig.index_of(n)
	var sk := Rig.create_skeleton(joints)
	_body()
	_legs()
	_head()
	_tail()
	var mesh := kit.build_mesh(Mats.quadruped(spec))
	var mi := MeshInstance3D.new()
	mi.name = "Body"
	mi.mesh = mesh
	sk.add_child(mi)
	mi.skin = sk.create_skin_from_rest_transforms()
	return {
		"skeleton": sk, "layout": _layout_info(),
		"stats": {"triangles": kit.triangle_count(), "vertices": kit.vertex_count(), "bones": Rig.BONES.size(), "surfaces": mesh.get_surface_count()},
	}


func _layout_info() -> Dictionary:
	var contacts: Array = []
	for n in ["FrontLeftPaw", "FrontRightPaw", "BackLeftPaw", "BackRightPaw"]:
		contacts.append([n, Vector3(0, -paw_y, 0.2 * float(P["paw_len"]) * S)])
	return {
		"height": S, "rig": "quadruped", "joints": joints, "contacts": contacts,
		"head_center": head_c, "head_radius": head_r, "body_length": bl * 2.0,
	}


func _layout() -> void:
	P = SPECIES[spec["species"]]
	S = float(spec["height"])
	var body: Vector2 = P["body"]
	bl = float(P["len"]) * S * 0.5
	yb = S - body.y * S
	paw_y = 0.06 * S
	var hx_f: float = body.x * S * float(P["front_x"])
	var hx_b: float = body.x * S * float(P["back_x"])
	var z_front := bl * 0.9
	var z_back := -bl * 0.9
	var leg_top := yb - 0.35 * body.y * S
	var knee_y := lerpf(leg_top, paw_y, 0.5)
	joints = {
		"Hips": Vector3(0, yb, z_back), "Spine": Vector3(0, yb, 0.0), "Chest": Vector3(0, yb, z_front),
	}
	var up := deg_to_rad(float(P["neck_up"]))
	var neck_j := Vector3(0, yb + body.y * S * 0.35, bl * 1.05)
	joints["Neck"] = neck_j
	var neck_end := neck_j + Vector3(0, sin(up), cos(up)) * float(P["neck_len"]) * S
	joints["Head"] = neck_end
	var tl := float(P["tail_len"]) * S
	var t1 := Vector3(0, yb + 0.05 * S, -bl * 1.15)
	joints["Tail1"] = t1
	joints["Tail2"] = t1 + Vector3(0, 0.0, -tl * 0.4)
	joints["Tail3"] = t1 + Vector3(0, 0.0, -tl * 0.75)
	for sd in [1.0, -1.0]:
		var side := "Left" if sd > 0.0 else "Right"
		for fb in ["Front", "Back"]:
			var x: float = sd * (hx_f if fb == "Front" else hx_b)
			var z: float = z_front if fb == "Front" else z_back
			joints[fb + side + "Upper"] = Vector3(x, leg_top, z)
			joints[fb + side + "Lower"] = Vector3(x, knee_y, z)
			joints[fb + side + "Paw"] = Vector3(x, paw_y, z)
	# kepala
	var pitch := deg_to_rad(float(P["head_pitch"]))
	head_basis = Basis(Vector3.RIGHT, pitch)
	head_r = float(P["head_r"]) * S
	head_c = neck_end + head_basis * Vector3(0, 0, head_r * 0.35)


func _body() -> void:
	var B: Dictionary = bi
	var body: Vector2 = P["body"]
	var a := body.x * S
	var b := body.y * S
	var stops: Array = [[bl * 0.9, B["Chest"]], [0.0, B["Spine"]], [-bl * 0.9, B["Hips"]]]
	var fn := func(p: Vector3, _t: float) -> Array:
		return Humanoid._y_infl(p.z, stops)
	kit.tube({
		"p0": Vector3(0, yb, -bl), "p1": Vector3(0, yb, bl),
		"prof": [[0.0, a * 0.82, b * 0.85], [0.18, a * 1.0, b * 1.0], [0.5, a * 0.94, b * 0.97], [0.8, a * 1.06, b * 1.08], [1.0, a * 0.85, b * 0.9]],
		"bone": B["Spine"], "infl_fn": fn, "rings": 10, "cap0": true, "cap1": true, "mat": "coat", "hint": Vector3.RIGHT,
	})
	# leher
	var jn: Vector3 = joints["Neck"]
	var jh: Vector3 = joints["Head"]
	var nr := a * 0.78
	kit.tube({
		"p0": jn - (jh - jn).normalized() * a * 0.3, "p1": jh, "r0": Vector2(nr * 1.1, nr * 1.1), "r1": Vector2(nr * 0.75, nr * 0.8),
		"bone": B["Neck"], "parent": B["Chest"], "child": B["Head"], "blend": 0.3, "rings": 3, "cap0": true, "cap1": false, "mat": "coat",
	})
	if spec["species"] == "horse":
		# surai: ellipsoid sepanjang punggung leher
		var dir := (jh - jn).normalized()
		for i in 6:
			var t := float(i) / 5.0
			var c := jn + dir * (t * (jh - jn).length()) + Vector3(0, nr * 0.95, -nr * 0.15)
			kit.ellipsoid({"center": c, "radii": Vector3(nr * 0.28, nr * 0.55, nr * 0.38), "bone": B["Neck"], "mat": "accent", "lat": 5, "lon": 8})


func _legs() -> void:
	var B: Dictionary = bi
	var lr := float(P["leg_r"]) * S
	var pl := float(P["paw_len"]) * S
	var socks: bool = spec["species"] != "horse"
	for sd in [1.0, -1.0]:
		var side := "Left" if sd > 0.0 else "Right"
		for fb in ["Front", "Back"]:
			var up: Vector3 = joints[fb + side + "Upper"]
			var lo: Vector3 = joints[fb + side + "Lower"]
			var pw: Vector3 = joints[fb + side + "Paw"]
			var u: int = B[fb + side + "Upper"]
			var l: int = B[fb + side + "Lower"]
			var p: int = B[fb + side + "Paw"]
			var top_r := lr * (1.5 if fb == "Back" else 1.3)
			kit.tube({
				"p0": up, "p1": lo, "r0": Vector2(top_r, top_r), "r1": Vector2(lr * 0.85, lr * 0.85),
				"bone": u, "parent": B["Hips"] if fb == "Back" else B["Chest"], "child": l, "blend": 0.25,
				"rings": 3, "cap0": true, "cap1": false, "mat": "coat", "bulge": 0.05,
			})
			var layers: Array = []
			if socks:
				layers.append([0.55, 1.0, "accent", 0.0])
			kit.tube({
				"p0": lo, "p1": pw, "r0": Vector2(lr * 0.85, lr * 0.85), "r1": Vector2(lr * 0.62, lr * 0.62),
				"bone": l, "parent": u, "child": p, "blend": 0.25, "rings": 3, "cap0": true, "cap1": false,
				"regions": Humanoid.compose(layers, 0.0, 1.0, "coat"),
			})
			var mat := "accent" if socks else "coat"
			kit.tube({
				"p0": Vector3(pw.x, paw_y * 0.85, pw.z - 0.3 * pl), "p1": Vector3(pw.x, paw_y * 0.8, pw.z + 0.75 * pl),
				"r0": Vector2(lr * 0.75, paw_y * 0.85), "r1": Vector2(lr * 0.72, paw_y * 0.8),
				"bone": p, "parent": l, "blend": 0.2, "rings": 2, "mat": mat, "hint": Vector3.RIGHT,
			})


func _head() -> void:
	var B: Dictionary = bi
	var hb: int = B["Head"]
	var r := head_r
	var sp: String = spec["species"]
	var cartoon: bool = spec["style"] != "realistic"
	var radii := Vector3(r * 0.92, r * 0.88, r * 1.0)
	kit.ellipsoid({"center": head_c, "radii": radii, "basis": head_basis, "bone": hb, "mat": "coat", "lat": int(q["lat"]) + 2})
	# moncong
	var sn := float(P["snout"])
	var sn_c := head_c + head_basis * Vector3(0, -r * 0.18, r * (0.55 + 0.45 * sn))
	var sn_r := Vector3(r * (0.5 if sp != "horse" else 0.55), r * (0.42 if sp != "horse" else 0.5), r * (0.5 * sn + 0.2))
	kit.ellipsoid({"center": sn_c, "radii": sn_r, "basis": head_basis, "bone": hb, "mat": "accent" if sp != "horse" else "coat", "lat": int(q["lat"]), "lon": int(q["segs"])})
	# hidung
	var nose_c := sn_c + head_basis * Vector3(0, r * 0.08, sn_r.z * 0.92)
	kit.ellipsoid({"center": nose_c, "radii": Vector3(r * 0.2, r * 0.14, r * 0.12), "basis": head_basis, "bone": hb, "mat": "nose", "lat": 5, "lon": 8})
	# mata
	var er := r * (0.2 if cartoon else 0.14)
	for sd in [1.0, -1.0]:
		var dir := Vector3(0.64 * sd, 0.28, 0.5).normalized()
		var base := head_c + head_basis * (dir * radii * 0.97)
		var out_n := (head_basis * Vector3(dir.x / radii.x, dir.y / radii.y, dir.z / radii.z)).normalized()
		var look := head_basis * Vector3(sd * 0.25, 0.0, 1.0)
		var eb := Basis.looking_at(-out_n, Vector3.UP)  # sumbu Z lokal menunjuk keluar
		kit.ellipsoid({"center": base, "radii": Vector3(er, er * 1.05, er * 0.6), "basis": eb, "bone": hb, "mat": "eye_white", "lat": 6, "lon": 8})
		kit.ellipsoid({"center": base + out_n * er * 0.38, "radii": Vector3(er * 0.62, er * 0.66, er * 0.3), "basis": eb, "bone": hb, "mat": "iris", "lat": 6, "lon": 8})
		kit.ellipsoid({"center": base + out_n * er * 0.58 + look * 0.0, "radii": Vector3(er * 0.3, er * 0.45, er * 0.2), "basis": eb, "bone": hb, "mat": "pupil", "lat": 5, "lon": 8})
	# telinga
	for sd in [1.0, -1.0]:
		match P["ear"]:
			"tri":
				var base := head_c + head_basis * Vector3(0.55 * r * sd, 0.7 * r, -0.2 * r)
				kit.tube({"p0": base, "p1": base + Vector3(0.12 * r * sd, 0.75 * r, -0.05 * r), "r0": Vector2(r * 0.32, r * 0.12), "r1": Vector2(r * 0.02, r * 0.02), "bone": hb, "rings": 2, "cap0": false, "cap1": false, "blend": 0.0, "mat": "coat", "hint": Vector3.RIGHT})
				kit.tube({"p0": base + Vector3(0, 0.02 * r, 0.05 * r), "p1": base + Vector3(0.12 * r * sd, 0.62 * r, 0.0), "r0": Vector2(r * 0.2, r * 0.06), "r1": Vector2(r * 0.015, r * 0.015), "bone": hb, "rings": 2, "cap0": false, "cap1": false, "blend": 0.0, "mat": "inner", "hint": Vector3.RIGHT})
			"floppy":
				var c := head_c + head_basis * Vector3(0.82 * r * sd, -0.05 * r, -0.2 * r)
				kit.ellipsoid({"center": c, "radii": Vector3(r * 0.13, r * 0.5, r * 0.28), "basis": Basis(Vector3.BACK, deg_to_rad(14.0 * sd)), "bone": hb, "mat": "accent", "lat": 6, "lon": 8})
			"point":
				var base2 := head_c + head_basis * Vector3(0.45 * r * sd, 0.8 * r, -0.4 * r)
				kit.tube({"p0": base2, "p1": base2 + Vector3(0.05 * r * sd, 0.9 * r, -0.1 * r), "r0": Vector2(r * 0.22, r * 0.1), "r1": Vector2(r * 0.02, r * 0.02), "bone": hb, "rings": 2, "cap0": false, "cap1": false, "blend": 0.0, "mat": "coat", "hint": Vector3.RIGHT})


func _tail() -> void:
	var B: Dictionary = bi
	var tr := float(P["tail_r"]) * S
	var j1: Vector3 = joints["Tail1"]
	var j2: Vector3 = joints["Tail2"]
	var j3: Vector3 = joints["Tail3"]
	var tl := float(P["tail_len"]) * S
	var tip := j3 + Vector3(0, 0, -tl * 0.25)
	var sp: String = spec["species"]
	if sp == "cat":
		# ekor kucing terangkat di ujungnya
		tip = j3 + Vector3(0, tl * 0.2, -tl * 0.12)
	elif sp == "dog":
		tip = j3 + Vector3(0, tl * 0.2, -tl * 0.1)
	else:
		tip = j3 + Vector3(0, -tl * 0.25, -tl * 0.05)
	var m := "accent" if sp == "horse" else "coat"
	kit.tube({"p0": j1, "p1": j2, "r0": Vector2(tr, tr), "r1": Vector2(tr * 0.9, tr * 0.9), "bone": B["Tail1"], "parent": B["Hips"], "child": B["Tail2"], "blend": 0.25, "rings": 2, "cap0": true, "cap1": false, "mat": m})
	kit.tube({"p0": j2, "p1": j3, "r0": Vector2(tr * 0.9, tr * 0.9), "r1": Vector2(tr * 0.8, tr * 0.8), "bone": B["Tail2"], "parent": B["Tail1"], "child": B["Tail3"], "blend": 0.25, "rings": 2, "cap0": true, "cap1": false, "mat": m})
	kit.tube({"p0": j3, "p1": tip, "r0": Vector2(tr * 0.8, tr * 0.8), "r1": Vector2(tr * 0.45, tr * 0.45), "bone": B["Tail3"], "parent": B["Tail2"], "blend": 0.25, "rings": 2, "cap0": true, "cap1": true, "mat": "accent" if sp != "horse" else m})
