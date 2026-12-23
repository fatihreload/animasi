extends RefCounted
## Pembangun karakter humanoid prosedural: spec -> Skeleton3D + MeshInstance3D berkulit.
##
## Semua geometri dibuat dari kode (tabung, kotak, ellipsoid) sehingga 100% orisinal dan legal.
## "Realistis" berarti PROPORSI realistis dalam gaya low-poly; model foto-realistis datang dari impor GLB.

const Spec = preload("res://scripts/characters/character_spec.gd")
const Rig = preload("res://scripts/characters/humanoid_rig.gd")
const Kit = preload("res://scripts/characters/mesh_kit.gd")
const Mats = preload("res://scripts/characters/character_materials.gd")

## Tingkat kualitas -> segmen radial, cincin tutup bola, garis lintang ellipsoid.
const QUALITY := [
	{"segs": 8, "cap": 2, "lat": 6},
	{"segs": 12, "cap": 3, "lat": 8},
	{"segs": 16, "cap": 3, "lat": 10},
]

var spec: Dictionary
var kit: Kit
var q: Dictionary
var bi := {}  # nama bone -> indeks

# --- tata letak (meter, ruang model) ---
var H := 1.75
var style := "realistic"
var child := false
var female := false
var male := false
var cartoonish := false
var bw := 1.0          # faktor lebar sesuai bentuk badan
var lf := 1.0          # faktor ketebalan anggota badan
var tt := 1.0          # faktor ketebalan badan (gaya)
var hh := 0.23         # tinggi kepala
var hip_y := 0.9
var spine_y := 1.0
var chest_y := 1.2
var uc_y := 1.35
var neck_base := 1.45
var head_j := 1.52
var neck_r := 0.05
var shoulder_y := 1.4
var sh_x := 0.2
var hip_x := 0.09
var knee_y := 0.48
var ankle_y := 0.08
var foot_len := 0.26
var foot_w := 0.05
var rf := 0.05         # setengah tinggi kaki
var so := 0.0          # tebal sepatu
var upper_len := 0.3
var lower_len := 0.28
var hand_len := 0.18
var arm_a := 0.3
var belt_y := 1.0
var prof: Array = []
var joints := {}
# kepala
var cy := 1.64
var rx := 0.08
var ry := 0.115
var rz := 0.09


## Bangun karakter. Mengembalikan {skeleton: Skeleton3D, layout: Dictionary, stats: Dictionary}.
static func build(spec_in: Dictionary, quality: int = 1) -> Dictionary:
	var b = new()
	return b._build(Spec.normalize(spec_in), quality)


## Hanya tata letak (posisi sendi, titik telapak) tanpa membuat mesh.
static func layout_of(spec_in: Dictionary) -> Dictionary:
	var b = new()
	b.spec = Spec.normalize(spec_in)
	b._layout()
	return b._layout_info()


func _build(sp: Dictionary, quality: int) -> Dictionary:
	spec = sp
	_layout()
	q = QUALITY[clampi(quality, 0, QUALITY.size() - 1)]
	kit = Kit.new()
	kit.segs = int(q["segs"])
	kit.cap_rings = int(q["cap"])
	for n in Rig.BONES:
		bi[n] = Rig.index_of(n)
	var sk := Rig.create_skeleton(joints)
	if style == "robot":
		_robot()
	else:
		_organic()
	var mesh := kit.build_mesh(Mats.humanoid(spec))
	var mi := MeshInstance3D.new()
	mi.name = "Body"
	mi.mesh = mesh
	sk.add_child(mi)
	mi.skin = sk.create_skin_from_rest_transforms()
	var info := _layout_info()
	return {
		"skeleton": sk,
		"layout": info,
		"stats": {"triangles": kit.triangle_count(), "vertices": kit.vertex_count(), "bones": Rig.BONES.size(), "surfaces": mesh.get_surface_count()},
	}


func _layout_info() -> Dictionary:
	return {
		"height": H, "rig": "humanoid", "joints": joints, "hip_y": hip_y, "knee_y": knee_y, "ankle_y": ankle_y,
		"foot_len": foot_len, "head_center": Vector3(0, cy, 0), "head_radii": Vector3(rx, ry, rz),
		# titik telapak (ruang lokal bone) untuk menempelkan kaki ke lantai pada animasi
		"sole_heel": Vector3(0, -ankle_y, -0.12 * foot_len),
		"sole_ball": Vector3(0, -(rf + so), 0.2 * foot_len),
		"sole_tip": Vector3(0, -(rf + so) * 0.85, 0.3 * foot_len),
	}


# ------------------------------------------------------------------ tata letak

func _layout() -> void:
	style = spec["style"]
	H = float(spec["height"])
	child = spec["age"] == "child"
	female = spec["gender"] == "female" and not child
	male = spec["gender"] == "male" and not child
	var build_f: float = spec["build"]
	cartoonish = style in ["cartoon", "film3d"]

	var hh_f := 0.13
	var leg_f := 0.515
	var arm_f := 0.335
	var neck_f := 0.045
	var lt := 1.0
	tt = 1.0
	match style:
		"cartoon":
			hh_f = 0.27; leg_f = 0.34; arm_f = 0.30; neck_f = 0.03; lt = 1.35; tt = 1.15
		"film3d":
			hh_f = 0.20; leg_f = 0.42; arm_f = 0.32; neck_f = 0.035; lt = 1.15; tt = 1.05
		"robot":
			hh_f = 0.16; leg_f = 0.44; arm_f = 0.32; neck_f = 0.03; lt = 1.2; tt = 1.25
		"fantasy":
			hh_f = 0.15; leg_f = 0.48; arm_f = 0.335; neck_f = 0.04; lt = 1.1; tt = 1.05
	if child:
		var ca := 1.0 if style in ["realistic", "fantasy"] else 0.5
		hh_f += 0.04 * ca
		leg_f -= 0.065 * ca
	bw = 0.9 + 0.26 * build_f
	lf = (0.85 + 0.45 * build_f) * lt

	hh = H * hh_f * float(spec["head_scale"])
	hip_y = minf(H * leg_f * float(spec["leg_scale"]), H * 0.62)
	head_j = H - hh
	neck_base = head_j - H * neck_f
	if neck_base - hip_y < 0.2 * H:
		hip_y = neck_base - 0.2 * H
	uc_y = neck_base - 0.045 * H
	spine_y = hip_y + 0.28 * (uc_y - hip_y)
	chest_y = hip_y + 0.62 * (uc_y - hip_y)
	belt_y = hip_y + 0.2 * (uc_y - hip_y)
	shoulder_y = neck_base - 0.038 * H
	neck_r = H * 0.03 * (0.9 + 0.25 * build_f) * (1.3 if cartoonish else 1.0)
	if child:
		neck_r *= 0.9

	# kaki
	ankle_y = H * (0.04 if cartoonish else 0.045)
	knee_y = ankle_y + 0.52 * (hip_y - ankle_y)
	hip_x = H * 0.046 * (0.92 + 0.2 * build_f) * (1.06 if female else 1.0)
	foot_len = H * (0.17 if cartoonish else 0.15)
	foot_w = H * (0.033 if cartoonish else 0.029)
	var shoe_style: String = spec["shoes"]["style"]
	so = 0.0 if (shoe_style == "none" or style == "robot") else 0.0045 * H
	rf = ankle_y * 0.62

	# badan (profil cincin)
	var sf := 1.06 if male else (0.9 if female else 1.0)
	var hf := 0.97 if male else (1.1 if female else 1.03)
	var wf := 1.0 if male else (0.84 if female else 0.92)
	var belly := maxf(0.0, build_f - 0.4) * 0.95
	var k := H * bw * tt
	var thigh_out := hip_x + 0.047 * H * lf  # tepi luar paha
	prof = [
		{"y": hip_y - 0.028 * H, "a": maxf(0.082 * k * hf, thigh_out + 0.006 * H), "b": maxf(0.055 * k, 0.047 * H * lf + 0.007 * H)},
		{"y": hip_y + 0.035 * H, "a": maxf(0.098 * k * hf, thigh_out + 0.01 * H), "b": maxf(0.063 * k * (1.0 + belly * 0.5), 0.047 * H * lf + 0.009 * H)},
		{"y": spine_y, "a": 0.080 * k * wf * (1.0 + belly * 0.8), "b": 0.056 * k * (1.0 + belly * 1.2)},
		{"y": chest_y, "a": 0.094 * k * sf, "b": 0.064 * k},
		{"y": shoulder_y - 0.012 * H, "a": 0.100 * k * sf, "b": 0.056 * k},
		{"y": neck_base + 0.012 * H, "a": neck_r * 1.3, "b": neck_r * 1.2},
	]
	arm_a = 0.42 if cartoonish else (0.35 if style == "robot" else 0.30)
	sh_x = float((prof[4] as Dictionary)["a"]) + 0.006 * H

	# lengan
	var arm_len := H * arm_f * float(spec["arm_scale"])
	upper_len = arm_len * 0.52
	lower_len = arm_len * 0.48
	hand_len = H * (0.09 if cartoonish else 0.1)

	# kepala
	cy = head_j + hh * 0.5
	ry = hh * 0.5
	match style:
		"cartoon":
			rx = hh * 0.46; rz = hh * 0.45
		"film3d":
			rx = hh * 0.40; rz = hh * 0.43
		"fantasy":
			rx = hh * 0.34; rz = hh * 0.39
		_:
			rx = hh * 0.33; rz = hh * 0.39
	if child and style in ["realistic", "fantasy"]:
		rx = hh * 0.38; rz = hh * 0.42

	# sendi
	joints = {
		"Hips": Vector3(0, hip_y, 0), "Spine": Vector3(0, spine_y, 0), "Chest": Vector3(0, chest_y, 0),
		"UpperChest": Vector3(0, uc_y, 0), "Neck": Vector3(0, neck_base, 0), "Head": Vector3(0, head_j, 0),
	}
	for sd in [1.0, -1.0]:
		var pre := "Left" if sd > 0.0 else "Right"
		var dir := Vector3(sd * sin(arm_a), -cos(arm_a), 0.0)
		var sh := Vector3(sd * sh_x, shoulder_y, 0.0)
		joints[pre + "Shoulder"] = Vector3(sd * sh_x * 0.3, shoulder_y + 0.006 * H, 0.0)
		joints[pre + "UpperArm"] = sh
		joints[pre + "LowerArm"] = sh + dir * upper_len
		joints[pre + "Hand"] = sh + dir * (upper_len + lower_len)
		joints[pre + "UpperLeg"] = Vector3(sd * hip_x, hip_y, 0.0)
		joints[pre + "LowerLeg"] = Vector3(sd * hip_x, knee_y, 0.0)
		joints[pre + "Foot"] = Vector3(sd * hip_x, ankle_y, 0.0)
		joints[pre + "Toes"] = Vector3(sd * hip_x, rf + so, 0.55 * foot_len)


# ------------------------------------------------------------------ utilitas

## Bobot bone berdasarkan tinggi y. stops = [[y, bone], ...] menurun; di antara dua stop dicampur linear.
static func _y_infl(y: float, stops: Array) -> Array:
	if y >= float(stops[0][0]):
		return [[stops[0][1], 1.0]]
	for i in range(1, stops.size()):
		if y >= float(stops[i][0]):
			var y0: float = stops[i - 1][0]
			var y1: float = stops[i][0]
			var w := (y0 - y) / maxf(y0 - y1, 0.00001)
			return [[stops[i - 1][1], 1.0 - w], [stops[i][1], w]]
	return [[stops[stops.size() - 1][1], 1.0]]


## Susun region material sepanjang sumbu u in [ua, ub]. layers = [[u0, u1, mat, off], ...];
## layer belakangan menimpa yang sebelumnya; dasar = kulit.
static func compose(layers: Array, ua: float, ub: float, base: String = "skin") -> Array:
	if ub - ua < 0.00001:
		return [{"t0": 0.0, "t1": 1.0, "mat": base, "off": 0.0}]
	var bps: Array = [ua, ub]
	for l in layers:
		for v in [l[0], l[1]]:
			var f := float(v)
			if f > ua + 0.00001 and f < ub - 0.00001:
				bps.append(f)
	bps.sort()
	var out: Array = []
	for i in bps.size() - 1:
		var a: float = bps[i]
		var b: float = bps[i + 1]
		if b - a < 0.00001:
			continue
		var mid := (a + b) * 0.5
		var mat := base
		var off := 0.0
		for l in layers:
			if mid >= float(l[0]) and mid <= float(l[1]):
				mat = l[2]
				off = float(l[3])
		var t0 := (a - ua) / (ub - ua)
		var t1 := (b - ua) / (ub - ua)
		if not out.is_empty() and out[out.size() - 1]["mat"] == mat and is_equal_approx(float(out[out.size() - 1]["off"]), off):
			out[out.size() - 1]["t1"] = t1
		else:
			out.append({"t0": t0, "t1": t1, "mat": mat, "off": off})
	return out


func _head_z(x: float, y: float) -> float:
	var u := x / rx
	var v := (y - cy) / ry
	return rz * sqrt(maxf(0.0, 1.0 - u * u - v * v))


func _sphere(center: Vector3, r: float, bone: int, mat: String) -> void:
	kit.ellipsoid({"center": center, "radii": Vector3(r, r, r), "bone": bone, "mat": mat, "lat": int(q["lat"])})


# ------------------------------------------------------------------ tubuh organik

func _organic() -> void:
	var top_s: String = spec["top"]["style"]
	var bot_s: String = spec["bottom"]["style"]
	var shoe_s: String = spec["shoes"]["style"]
	var goff := 0.0035 * H
	var top_off := 0.007 * H if top_s in ["jacket", "hoodie"] else goff
	var B: Dictionary = bi

	# ---- torso ----
	var hem_y := 1000.0
	var top_hi := 1000.0
	match top_s:
		"tshirt", "longsleeve":
			hem_y = hip_y + 0.02 * H
			top_hi = neck_base - 0.014 * H
		"tank":
			hem_y = hip_y + 0.02 * H
			top_hi = float((prof[4] as Dictionary)["y"]) - 0.01 * H
		"jacket":
			hem_y = hip_y + 0.0
		"hoodie":
			hem_y = hip_y + 0.0
		"dress":
			hem_y = -1000.0
			top_hi = neck_base - 0.014 * H
	var torso_layers: Array = []
	if bot_s != "none":
		torso_layers.append([-1000.0, belt_y, "bottom", goff])
	if top_s != "none":
		torso_layers.append([hem_y, top_hi, "top", top_off])
	var t_stops: Array = [[uc_y, B["UpperChest"]], [chest_y, B["Chest"]], [spine_y, B["Spine"]], [hip_y, B["Hips"]]]
	var torso_fn := func(p: Vector3, _t: float) -> Array:
		return _y_infl(p.y, t_stops)
	var y0: float = (prof[0] as Dictionary)["y"]
	var y1: float = (prof[prof.size() - 1] as Dictionary)["y"]
	var keys: Array = []
	for pk in prof:
		keys.append([(float(pk["y"]) - y0) / (y1 - y0), pk["a"], pk["b"]])
	kit.tube({
		"p0": Vector3(0, y0, 0), "p1": Vector3(0, y1, 0), "prof": keys,
		"bone": B["Hips"], "infl_fn": torso_fn, "rings": 14, "cap0": true, "cap1": true, "cap0_k": 0.5,
		"regions": compose(torso_layers, y0, y1),
	})
	# dada wanita
	if female and style != "robot" and not child:
		var pch: Dictionary = prof[3]
		var bust_mat := "top" if top_s != "none" else "skin"
		var br := 0.026 * H * (0.8 if style == "cartoon" else 1.0)
		for sd in [1.0, -1.0]:
			kit.ellipsoid({
				"center": Vector3(sd * 0.036 * H * bw, chest_y + 0.012 * H, float(pch["b"]) - 0.014 * H),
				"radii": Vector3(br, br * 0.92, br * 0.8), "bone": B["Chest"], "mat": bust_mat, "lat": int(q["lat"]),
			})
	# leher
	kit.tube({
		"p0": Vector3(0, neck_base - 0.012 * H, 0), "p1": Vector3(0, head_j + 0.025 * H, 0),
		"r0": Vector2(neck_r, neck_r), "r1": Vector2(neck_r * 0.92, neck_r * 0.92),
		"bone": B["Neck"], "parent": B["UpperChest"], "child": B["Head"], "blend": 0.35,
		"rings": 2, "cap0": false, "cap1": false, "mat": "skin",
	})

	# ---- lengan ----
	var su := 0.0
	var sl := 0.0
	match top_s:
		"tshirt":
			su = 0.62
		"longsleeve", "jacket", "hoodie":
			su = 1.0
			sl = 0.95
	var sleeve_off := top_off
	for sd in [1.0, -1.0]:
		var pre := "Left" if sd > 0.0 else "Right"
		var dir := Vector3(sd * sin(arm_a), -cos(arm_a), 0.0)
		var sh: Vector3 = joints[pre + "UpperArm"]
		var el: Vector3 = joints[pre + "LowerArm"]
		var wr: Vector3 = joints[pre + "Hand"]
		var ua_layers: Array = []
		if su > 0.0:
			ua_layers.append([0.0, su, "top", sleeve_off])
		var la_layers: Array = []
		if sl > 0.0:
			la_layers.append([0.0, sl, "top", sleeve_off])
		kit.tube({
			"p0": sh, "p1": el, "r0": Vector2(0.027 * H * lf, 0.027 * H * lf), "r1": Vector2(0.0215 * H * lf, 0.0215 * H * lf),
			"bone": B[pre + "UpperArm"], "parent": B[pre + "Shoulder"], "child": B[pre + "LowerArm"], "blend": 0.25,
			"hint": Vector3.BACK, "rings": 3, "bulge": 0.05, "cap0": true, "cap1": false,
			"regions": compose(ua_layers, 0.0, 1.0),
		})
		kit.tube({
			"p0": el, "p1": wr, "r0": Vector2(0.0215 * H * lf, 0.0215 * H * lf), "r1": Vector2(0.016 * H * lf, 0.016 * H * lf),
			"bone": B[pre + "LowerArm"], "parent": B[pre + "UpperArm"], "child": B[pre + "Hand"], "blend": 0.25,
			"hint": Vector3.BACK, "rings": 3, "bulge": 0.08, "cap0": true, "cap1": false,
			"regions": compose(la_layers, 0.0, 1.0),
		})
		var hand_r0 := Vector2(0.028 * H, 0.024 * H) if cartoonish else Vector2(0.022 * H, 0.012 * H) * Vector2(sqrt(lf), 1.0)
		var hand_r1 := Vector2(0.018 * H, 0.016 * H) if cartoonish else Vector2(0.014 * H, 0.009 * H)
		kit.tube({
			"p0": wr, "p1": wr + dir * hand_len, "r0": hand_r0, "r1": hand_r1, "bone": B[pre + "Hand"],
			"parent": B[pre + "LowerArm"], "blend": 0.2, "hint": Vector3.BACK, "rings": 2,
			"bulge": 0.4 if cartoonish else 0.3, "cap0": true, "cap1": true, "mat": "skin",
		})
		# bahu/deltoid
		var dm := "top" if su > 0.0 else "skin"
		var dr := 0.026 * H * lf + (sleeve_off if su > 0.0 else 0.0)
		kit.ellipsoid({
			"center": sh, "radii": Vector3(dr, dr, dr), "bone": B[pre + "UpperArm"],
			"infl": [[B[pre + "UpperArm"], 0.7], [B[pre + "Shoulder"], 0.3]], "mat": dm, "lat": int(q["lat"]),
		})

	# ---- kaki ----
	for sd in [1.0, -1.0]:
		var pre2 := "Left" if sd > 0.0 else "Right"
		var hp: Vector3 = joints[pre2 + "UpperLeg"]
		var kn: Vector3 = joints[pre2 + "LowerLeg"]
		var an: Vector3 = joints[pre2 + "Foot"]
		var th_layers: Array = []
		var sh_layers: Array = []
		if bot_s == "pants":
			th_layers.append([0.0, 1.0, "bottom", goff])
			sh_layers.append([0.0, 0.95, "bottom", goff])
		elif bot_s == "shorts":
			th_layers.append([0.0, 0.55, "bottom", goff])
		if shoe_s == "boots":
			sh_layers.append([0.5, 1.0, "shoes", so])
		elif shoe_s == "sneakers":
			sh_layers.append([0.94, 1.0, "shoes", so])
		kit.tube({
			"p0": hp, "p1": kn, "r0": Vector2(0.046 * H * lf, 0.047 * H * lf), "r1": Vector2(0.034 * H * lf, 0.034 * H * lf),
			"bone": B[pre2 + "UpperLeg"], "parent": B["Hips"], "child": B[pre2 + "LowerLeg"], "blend": 0.25,
			"hint": Vector3.RIGHT, "rings": 3, "bulge": 0.04, "cap0": true, "cap1": false,
			"regions": compose(th_layers, 0.0, 1.0),
		})
		kit.tube({
			"p0": kn, "p1": an, "r0": Vector2(0.034 * H * lf, 0.034 * H * lf), "r1": Vector2(0.02 * H * lf, 0.02 * H * lf),
			"bone": B[pre2 + "LowerLeg"], "parent": B[pre2 + "UpperLeg"], "child": B[pre2 + "Foot"], "blend": 0.25,
			"hint": Vector3.RIGHT, "rings": 3, "bulge": 0.16, "cap0": true, "cap1": false,
			"regions": compose(sh_layers, 0.0, 1.0),
		})
		var fm := "shoes" if shoe_s != "none" else "skin"
		var fx: float = sd * hip_x
		kit.tube({
			"p0": Vector3(fx, rf + so, -0.14 * foot_len), "p1": Vector3(fx, rf + so, 0.56 * foot_len),
			"r0": Vector2(foot_w * 0.85 + so, rf + so), "r1": Vector2(foot_w + so, (rf + so) * 0.95),
			"bone": B[pre2 + "Foot"], "parent": B[pre2 + "LowerLeg"], "child": B[pre2 + "Toes"], "blend": 0.15,
			"hint": Vector3.RIGHT, "rings": 2, "mat": fm,
		})
		kit.tube({
			"p0": Vector3(fx, rf + so, 0.5 * foot_len), "p1": Vector3(fx, (rf + so) * 0.85, 0.87 * foot_len),
			"r0": Vector2(foot_w + so, (rf + so) * 0.95), "r1": Vector2(foot_w * 0.7 + so, (rf + so) * 0.6),
			"bone": B[pre2 + "Toes"], "parent": B[pre2 + "Foot"], "blend": 0.3,
			"hint": Vector3.RIGHT, "rings": 2, "mat": fm,
		})

	# ---- rok / gaun ----
	if bot_s == "skirt" or top_s == "dress":
		_skirt("top" if top_s == "dress" else "bottom", top_s == "dress", goff)

	_head_and_face()
	_hair()
	_extras()


func _skirt(mat: String, is_dress: bool, off: float) -> void:
	var B: Dictionary = bi
	var pw: Dictionary = prof[2]
	var top_y := spine_y
	var hem := lerpf(hip_y, knee_y, 0.95 if is_dress else 0.62)
	var spread := 0.085 if is_dress else 0.065
	var a_hip := hip_x + 0.048 * H * lf + 0.016 * H
	var b_hip := 0.072 * H
	var a_hem := a_hip + spread * H * (0.9 + 0.2 * float(spec["build"]))
	var b_hem := b_hip + spread * H * 0.6
	var t_hip := clampf((top_y - (hip_y + 0.03 * H)) / (top_y - hem), 0.05, 0.9)
	var hx := hip_x
	var hip_idx: int = B["Hips"]
	var ll: int = B["LeftUpperLeg"]
	var rl: int = B["RightUpperLeg"]
	var fn := func(p: Vector3, t: float) -> Array:
		var w := smoothstep(0.3, 1.0, t) * 0.8 * clampf(absf(p.x) / maxf(hx * 1.1, 0.001), 0.0, 1.0)
		var leg := ll if p.x >= 0.0 else rl
		return [[hip_idx, 1.0 - w], [leg, w]]
	kit.tube({
		"p0": Vector3(0, top_y, 0), "p1": Vector3(0, hem, 0),
		"prof": [[0.0, float(pw["a"]) + off, float(pw["b"]) + off], [t_hip, a_hip, b_hip], [1.0, a_hem, b_hem]],
		"bone": hip_idx, "infl_fn": fn, "rings": 6, "cap0": false, "cap1": false, "mat": mat,
	})


# ------------------------------------------------------------------ kepala, wajah, rambut

func _head_and_face() -> void:
	var B: Dictionary = bi
	var hb: int = B["Head"]
	kit.ellipsoid({"center": Vector3(0, cy, 0), "radii": Vector3(rx, ry, rz), "bone": hb, "mat": "skin", "lat": int(q["lat"]) + 4})

	var er := hh * (0.11 if style == "cartoon" else (0.125 if style == "film3d" else 0.08))
	var eh := 1.1 if style == "cartoon" else (1.05 if style == "film3d" else 0.62)
	if child and not cartoonish:
		er *= 1.25
		eh = 0.7
	var ex := rx * (0.42 if cartoonish else 0.44)
	var ey := cy + ry * (-0.05 if cartoonish else 0.05)
	var zs := _head_z(ex, ey)
	var ir := er * (0.6 if cartoonish else 0.5)
	for sd in [1.0, -1.0]:
		var zc := zs - er * 0.25
		kit.ellipsoid({"center": Vector3(sd * ex, ey, zc), "radii": Vector3(er, er * eh, er * 0.55), "bone": hb, "mat": "eye_white", "lat": 6})
		var zi := zc + er * 0.55 - ir * 0.25
		kit.ellipsoid({"center": Vector3(sd * ex, ey, zi), "radii": Vector3(ir, ir, ir * 0.5), "bone": hb, "mat": "iris", "lat": 6})
		var pr := ir * 0.5
		kit.ellipsoid({"center": Vector3(sd * ex, ey, zi + ir * 0.4), "radii": Vector3(pr, pr, pr * 0.5), "bone": hb, "mat": "pupil", "lat": 4})
		# alis
		if style != "robot":
			var by := ey + er * eh * 1.7
			var zb := _head_z(ex, by)
			kit.ellipsoid({
				"center": Vector3(sd * ex, by, zb + er * 0.02), "radii": Vector3(er * 1.05, er * 0.17, er * 0.22),
				"bone": hb, "mat": "hair", "lat": 4, "lon": 8,
			})
		# telinga
		kit.ellipsoid({
			"center": Vector3(sd * rx * 0.97, cy - ry * 0.02, -rz * 0.05), "radii": Vector3(hh * 0.02, hh * 0.06, hh * 0.045),
			"bone": hb, "mat": "skin", "lat": 5, "lon": 8,
		})
	# hidung
	var ny := cy - ry * (0.2 if cartoonish else 0.17)
	var zn := _head_z(0.0, ny)
	if cartoonish:
		kit.ellipsoid({"center": Vector3(0, ny, zn + hh * 0.03), "radii": Vector3(hh * 0.055, hh * 0.05, hh * 0.05), "bone": hb, "mat": "skin", "lat": 5, "lon": 8})
	else:
		kit.ellipsoid({"center": Vector3(0, ny, zn + hh * 0.025), "radii": Vector3(hh * 0.045, hh * 0.075, hh * 0.06), "bone": hb, "mat": "skin", "lat": 5, "lon": 8})
	# mulut
	var my := cy - ry * (0.5 if cartoonish else 0.52)
	var zm := _head_z(0.0, my)
	var mw := hh * (0.11 if style == "film3d" else 0.085)
	kit.ellipsoid({"center": Vector3(0, my, zm - hh * 0.004), "radii": Vector3(mw, hh * 0.016, hh * 0.02), "bone": hb, "mat": "mouth", "lat": 4, "lon": 8})


func _hair() -> void:
	var hs: String = spec["hair_style"]
	if hs == "none":
		return
	var B: Dictionary = bi
	var hb: int = B["Head"]
	var hc := Vector3(0, cy, 0)
	var lat := int(q["lat"]) + 6
	var lon := int(q["segs"]) * 2
	if hs == "afro":
		kit.ellipsoid({
			"center": hc + Vector3(0, ry * 0.35, -rz * 0.1), "radii": Vector3(rx * 1.55, ry * 0.95, rz * 1.5),
			"bone": hb, "mat": "hair", "lat": lat, "lon": lon,
			"skip": func(d: Vector3) -> bool: return (d.z > 0.45 and d.y < 0.5) or d.y < -0.35,
		})
		return
	# tutup rambut dasar
	kit.ellipsoid({
		"center": hc + Vector3(0, ry * 0.04, -rz * 0.04), "radii": Vector3(rx * 1.07, ry * 1.06, rz * 1.07),
		"bone": hb, "mat": "hair", "lat": lat, "lon": lon,
		"skip": func(d: Vector3) -> bool:
			var keep := d.y > 0.62 or (d.z < -0.1 and d.y > -0.05) or (absf(d.x) > 0.6 and d.y > 0.3)
			return not keep,
	})
	match hs:
		"long":
			var stops: Array = [[head_j, B["Head"]], [neck_base, B["UpperChest"]]]
			var fn := func(p: Vector3, _t: float) -> Array:
				return _y_infl(p.y, stops)
			var back := float((prof[3] as Dictionary)["b"]) + 0.02 * H
			kit.tube({
				"p0": Vector3(0, cy + ry * 0.45, -rz * 0.8), "p1": Vector3(0, chest_y + 0.03 * H, -maxf(back, rz * 0.85)),
				"r0": Vector2(rx * 0.95, rz * 0.26), "r1": Vector2(rx * 0.85, rz * 0.2),
				"bone": hb, "infl_fn": fn, "rings": 5, "cap0": false, "cap1": true, "mat": "hair",
			})
		"ponytail":
			_sphere(hc + Vector3(0, ry * 0.3, -rz * 0.98), hh * 0.085, hb, "hair")
			kit.tube({
				"p0": hc + Vector3(0, ry * 0.3, -rz * 1.0), "p1": hc + Vector3(0, -ry * 1.1, -rz * 1.35),
				"r0": Vector2(hh * 0.075, hh * 0.075), "r1": Vector2(hh * 0.02, hh * 0.02),
				"bone": hb, "rings": 3, "bulge": 0.25, "mat": "hair",
			})
		"spiky":
			var dirs: Array[Vector3] = [
				Vector3(0, 1, 0), Vector3(0, 0.8, 0.6), Vector3(0, 0.8, -0.6), Vector3(0.7, 0.7, 0),
				Vector3(-0.7, 0.7, 0), Vector3(0.6, 0.7, -0.4), Vector3(-0.6, 0.7, -0.4),
			]
			for d in dirs:
				var dn := d.normalized()
				var base := hc + Vector3(dn.x * rx, dn.y * ry, dn.z * rz) * 0.92
				kit.tube({
					"p0": base, "p1": base + dn * hh * 0.4, "r0": Vector2(hh * 0.1, hh * 0.1), "r1": Vector2(hh * 0.006, hh * 0.006),
					"bone": hb, "rings": 2, "cap0": false, "cap1": false, "blend": 0.0, "mat": "hair",
				})


func _extras() -> void:
	var extras: Array = spec["extras"]
	if extras.is_empty():
		return
	var B: Dictionary = bi
	var hb: int = B["Head"]
	var hc := Vector3(0, cy, 0)
	if "ears_elf" in extras:
		for sd in [1.0, -1.0]:
			kit.ellipsoid({
				"center": Vector3(sd * rx * 1.04, cy + ry * 0.12, -rz * 0.05), "radii": Vector3(hh * 0.016, hh * 0.17, hh * 0.05),
				"basis": Basis(Vector3.BACK, deg_to_rad(-38.0 * sd)), "bone": hb, "mat": "skin", "lat": 5, "lon": 8,
			})
	if "horns" in extras:
		for sd in [1.0, -1.0]:
			var p0 := hc + Vector3(sd * rx * 0.5, ry * 0.85, rz * 0.1)
			var mid := p0 + Vector3(sd * hh * 0.06, hh * 0.2, 0.0)
			var tip := mid + Vector3(sd * hh * 0.09, hh * 0.2, -hh * 0.06)
			kit.tube({"p0": p0, "p1": mid, "r0": Vector2(hh * 0.07, hh * 0.07), "r1": Vector2(hh * 0.05, hh * 0.05), "bone": hb, "rings": 2, "cap0": false, "cap1": false, "blend": 0.0, "mat": "tusk"})
			kit.tube({"p0": mid, "p1": tip, "r0": Vector2(hh * 0.05, hh * 0.05), "r1": Vector2(hh * 0.004, hh * 0.004), "bone": hb, "rings": 2, "cap0": false, "cap1": true, "blend": 0.0, "mat": "tusk"})
	if "tusks" in extras:
		var my := cy - ry * 0.52
		var zm := _head_z(0.0, my)
		for sd in [1.0, -1.0]:
			var p0 := Vector3(sd * hh * 0.13, my + hh * 0.005, zm * 0.97)
			kit.tube({"p0": p0, "p1": p0 + Vector3(sd * hh * 0.012, hh * 0.13, hh * 0.04), "r0": Vector2(hh * 0.03, hh * 0.03), "r1": Vector2(hh * 0.004, hh * 0.004), "bone": hb, "rings": 2, "cap0": false, "cap1": true, "blend": 0.0, "mat": "tusk"})
	if "tail" in extras:
		var hips: int = B["Hips"]
		var t0 := Vector3(0, hip_y - 0.01 * H, -float((prof[1] as Dictionary)["b"]) * 0.8)
		var t1 := Vector3(0, hip_y - 0.06 * H, -0.2 * H)
		var t2 := Vector3(0, hip_y - 0.03 * H, -0.28 * H)
		kit.tube({"p0": t0, "p1": t1, "r0": Vector2(0.016 * H, 0.016 * H), "r1": Vector2(0.011 * H, 0.011 * H), "bone": hips, "rings": 2, "cap0": false, "cap1": false, "blend": 0.0, "mat": "skin"})
		kit.tube({"p0": t1, "p1": t2, "r0": Vector2(0.011 * H, 0.011 * H), "r1": Vector2(0.003 * H, 0.003 * H), "bone": hips, "rings": 2, "cap0": false, "cap1": true, "blend": 0.0, "mat": "skin"})
	if "antenna" in extras:
		var base := hc + Vector3(0, ry * 0.98, 0)
		kit.tube({"p0": base, "p1": base + Vector3(0, hh * 0.17, 0), "r0": Vector2(hh * 0.014, hh * 0.014), "r1": Vector2(hh * 0.011, hh * 0.011), "bone": hb, "rings": 1, "cap0": false, "cap1": false, "blend": 0.0, "mat": "accent"})
		_sphere(base + Vector3(0, hh * 0.2, 0), hh * 0.04, hb, "glow")


# ------------------------------------------------------------------ robot

func _robot() -> void:
	var B: Dictionary = bi
	var sf := 1.0
	var kbw := bw * tt
	var pa: Dictionary = prof[0]
	var pc: Dictionary = prof[3]
	# panggul
	kit.box({
		"p0": Vector3(0, hip_y - 0.04 * H, 0), "p1": Vector3(0, hip_y + 0.045 * H, 0),
		"r0": Vector2(0.075 * H * kbw, 0.052 * H * tt), "bone": B["Hips"], "mat": "bottom", "rings": 1, "blend": 0.0,
	})
	# perut (silinder)
	kit.tube({
		"p0": Vector3(0, hip_y + 0.03 * H, 0), "p1": Vector3(0, chest_y, 0), "r0": Vector2(0.045 * H, 0.045 * H),
		"bone": B["Spine"], "parent": B["Hips"], "child": B["Chest"], "blend": 0.45, "rings": 3, "cap0": false, "cap1": false, "mat": "bottom",
	})
	# dada
	kit.box({
		"p0": Vector3(0, chest_y - 0.015 * H, 0), "p1": Vector3(0, neck_base - 0.005 * H, 0),
		"r0": Vector2(0.10 * H * kbw * sf, 0.064 * H * tt), "r1": Vector2(0.115 * H * kbw * sf, 0.066 * H * tt),
		"bone": B["UpperChest"], "parent": B["Chest"], "blend": 0.15, "mat": "top", "rings": 1,
	})
	kit.ellipsoid({
		"center": Vector3(0, chest_y + 0.05 * H, 0.066 * H * tt + 0.002 * H), "radii": Vector3(0.025 * H, 0.025 * H, 0.008 * H),
		"bone": B["UpperChest"], "mat": "glow", "lat": 6,
	})
	kit.tube({
		"p0": Vector3(0, neck_base - 0.01 * H, 0), "p1": Vector3(0, head_j + 0.02 * H, 0), "r0": Vector2(neck_r * 0.8, neck_r * 0.8),
		"bone": B["Neck"], "rings": 1, "cap0": false, "cap1": false, "blend": 0.0, "mat": "bottom",
	})
	# kepala
	var hb: int = B["Head"]
	kit.box({
		"p0": Vector3(0, head_j, 0), "p1": Vector3(0, head_j + hh, 0), "r0": Vector2(hh * 0.46, hh * 0.40),
		"bone": hb, "mat": "skin", "rings": 1, "blend": 0.0,
	})
	kit.box({
		"p0": Vector3(0, cy - 0.16 * hh, hh * 0.4), "p1": Vector3(0, cy + 0.2 * hh, hh * 0.4), "r0": Vector2(hh * 0.36, hh * 0.03),
		"bone": hb, "mat": "pupil", "rings": 1, "blend": 0.0,
	})
	for sd in [1.0, -1.0]:
		kit.ellipsoid({
			"center": Vector3(sd * hh * 0.17, cy + 0.02 * hh, hh * 0.4 + hh * 0.034), "radii": Vector3(hh * 0.075, hh * 0.075, hh * 0.016),
			"bone": hb, "mat": "iris", "lat": 6,
		})
		kit.ellipsoid({
			"center": Vector3(sd * hh * 0.49, cy, 0), "radii": Vector3(hh * 0.05, hh * 0.16, hh * 0.16), "bone": hb, "mat": "bottom", "lat": 6,
		})
	# lengan
	for sd in [1.0, -1.0]:
		var pre := "Left" if sd > 0.0 else "Right"
		var dir := Vector3(sd * sin(arm_a), -cos(arm_a), 0.0)
		var sh: Vector3 = joints[pre + "UpperArm"]
		var el: Vector3 = joints[pre + "LowerArm"]
		var wr: Vector3 = joints[pre + "Hand"]
		var ra := 0.026 * H * lf
		_sphere(sh, 0.037 * H, B[pre + "UpperArm"], "bottom")
		kit.box({"p0": sh, "p1": el, "r0": Vector2(ra, ra), "r1": Vector2(ra * 0.85, ra * 0.85), "bone": B[pre + "UpperArm"], "hint": Vector3.BACK, "mat": "skin", "rings": 1, "blend": 0.0})
		_sphere(el, 0.027 * H * lf, B[pre + "LowerArm"], "bottom")
		kit.box({"p0": el, "p1": wr, "r0": Vector2(ra * 0.85, ra * 0.85), "r1": Vector2(ra * 0.7, ra * 0.7), "bone": B[pre + "LowerArm"], "hint": Vector3.BACK, "mat": "skin", "rings": 1, "blend": 0.0})
		kit.box({"p0": wr, "p1": wr + dir * hand_len, "r0": Vector2(0.022 * H, 0.014 * H), "r1": Vector2(0.016 * H, 0.012 * H), "bone": B[pre + "Hand"], "hint": Vector3.BACK, "mat": "top", "rings": 1, "blend": 0.0})
	# kaki
	for sd in [1.0, -1.0]:
		var pre2 := "Left" if sd > 0.0 else "Right"
		var hp: Vector3 = joints[pre2 + "UpperLeg"]
		var kn: Vector3 = joints[pre2 + "LowerLeg"]
		var an: Vector3 = joints[pre2 + "Foot"]
		var fx: float = sd * hip_x
		kit.box({"p0": hp, "p1": kn, "r0": Vector2(0.042 * H * lf, 0.042 * H * lf), "r1": Vector2(0.036 * H * lf, 0.036 * H * lf), "bone": B[pre2 + "UpperLeg"], "mat": "skin", "rings": 1, "blend": 0.0})
		_sphere(kn, 0.034 * H * lf, B[pre2 + "LowerLeg"], "bottom")
		kit.box({"p0": kn, "p1": an, "r0": Vector2(0.032 * H * lf, 0.032 * H * lf), "r1": Vector2(0.026 * H * lf, 0.026 * H * lf), "bone": B[pre2 + "LowerLeg"], "mat": "skin", "rings": 1, "blend": 0.0})
		kit.box({
			"p0": Vector3(fx, rf, -0.14 * foot_len), "p1": Vector3(fx, rf, 0.55 * foot_len), "r0": Vector2(foot_w * 1.05, rf),
			"bone": B[pre2 + "Foot"], "mat": "shoes", "rings": 1, "blend": 0.0,
		})
		kit.box({
			"p0": Vector3(fx, rf, 0.55 * foot_len), "p1": Vector3(fx, rf, 0.87 * foot_len), "r0": Vector2(foot_w * 1.05, rf),
			"bone": B[pre2 + "Toes"], "mat": "shoes", "rings": 1, "blend": 0.0,
		})
	_extras_robot()


func _extras_robot() -> void:
	# ekstra yang berlaku untuk robot memakai kode yang sama (antena, telinga, dsb.) kecuali yang bergantung wajah organik.
	var saved_extras: Array = spec["extras"]
	var filtered: Array = []
	for e in saved_extras:
		if e in ["antenna", "tail", "horns"]:
			filtered.append(e)
	var original := spec
	spec = spec.duplicate(true)
	spec["extras"] = filtered
	_extras()
	spec = original
