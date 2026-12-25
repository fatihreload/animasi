extends RefCounted
## Pose prosedural hewan berkaki empat untuk pustaka gerakan (Stage 3).
## Format kembalian sama dengan human_motions.gd. Rotasi X negatif pada kaki menggantung = mengayun maju;
## rotasi X negatif pada Hips (root) = hidung naik, positif = hidung turun.

const Human = preload("res://scripts/characters/human_motions.gd")

const LEGS := ["FrontLeft", "FrontRight", "BackLeft", "BackRight"]


static func _e(x: float, y: float = 0.0, z: float = 0.0) -> Vector3:
	return Vector3(x, y, z)


static func _ss(x: float) -> float:
	return Human._ss(x)


static func neutral() -> Dictionary:
	var rot := {"Head": _e(-0.04)}
	for leg in LEGS:
		rot[leg + "Lower"] = _e(0.03)
		rot[leg + "Paw"] = _e(-0.02)
	return rot


static func idle(phase: float, _layout: Dictionary, _arm_a: float) -> Dictionary:
	var w := phase * TAU
	var b := sin(w)
	var rot := {
		"Hips": _e(0.0, 0.02 * b, 0.0), "Spine": _e(0.012 * b, 0.0, 0.0), "Chest": _e(0.02 * b, 0.0, 0.0),
		"Neck": _e(0.03 * b, 0.1 * sin(w + 1.2), 0.0), "Head": _e(0.03 * b - 0.04, 0.18 * sin(w + 1.2), 0.03 * sin(w)),
		"Tail1": _e(0.0, 0.22 * sin(w), 0.0), "Tail2": _e(0.0, 0.3 * sin(w - 0.7), 0.0), "Tail3": _e(0.0, 0.35 * sin(w - 1.4), 0.0),
	}
	for leg in LEGS:
		rot[leg + "Lower"] = _e(0.03, 0.0, 0.0)
		rot[leg + "Paw"] = _e(-0.02, 0.0, 0.0)
	return {"rot": rot}


static func walk(phase: float, _layout: Dictionary, _arm_a: float) -> Dictionary:
	var w := phase * TAU
	var rot := {}
	# jalan diagonal: depan-kiri bersama belakang-kanan, depan-kanan bersama belakang-kiri
	var legs := {"FrontLeft": 0.0, "BackRight": 0.0, "FrontRight": PI, "BackLeft": PI}
	for leg in legs:
		var ph: float = w + float(legs[leg])
		var front: bool = String(leg).begins_with("Front")
		var amp := 0.5 if front else 0.45
		var thigh := -amp * cos(ph)
		var swing := maxf(0.0, sin(ph - PI))
		var lower := (0.8 if front else 0.7) * swing + 0.05
		rot[leg + "Upper"] = _e(thigh)
		rot[leg + "Lower"] = _e(lower)
		rot[leg + "Paw"] = _e(-0.5 * (thigh + lower))
	rot["Hips"] = _e(0.0, 0.06 * cos(w), 0.02 * sin(w))
	rot["Spine"] = _e(0.0, -0.05 * cos(w), 0.0)
	rot["Chest"] = _e(0.0, -0.06 * cos(w), 0.0)
	rot["Neck"] = _e(0.03 * sin(2.0 * w), 0.08 * cos(w), 0.0)
	rot["Head"] = _e(-0.03 + 0.04 * sin(2.0 * w), 0.0, 0.0)
	rot["Tail1"] = _e(0.0, 0.25 * sin(w), 0.0)
	rot["Tail2"] = _e(0.0, 0.3 * sin(w - 0.7), 0.0)
	rot["Tail3"] = _e(0.0, 0.35 * sin(w - 1.4), 0.0)
	return {"rot": rot}


## Lari melompat-lompat (galop sederhana): pasangan kaki depan dan belakang bergantian, tulang belakang melentur.
static func run(phase: float, layout: Dictionary, _arm_a: float) -> Dictionary:
	var w := phase * TAU
	var h: float = layout.get("height", 0.6)
	var rot := {}
	var offs := {"FrontLeft": 0.0, "FrontRight": 0.45, "BackLeft": PI + 0.3, "BackRight": PI + 0.75}
	for leg in offs:
		var ph: float = w + float(offs[leg])
		var front: bool = String(leg).begins_with("Front")
		var s := sin(ph)
		var stance := maxf(0.0, s)
		var swing := maxf(0.0, -s)
		var amp := 0.85 if front else 0.8
		var thigh := -amp * cos(ph) - 0.15 * swing
		var lower := 0.1 + 0.25 * stance + (1.3 if front else 1.1) * swing
		rot[leg + "Upper"] = _e(thigh)
		rot[leg + "Lower"] = _e(lower)
		rot[leg + "Paw"] = _e(0.3 - 0.4 * cos(ph - 0.5) - (thigh + lower))
	rot["Hips"] = _e(0.14 * sin(w + 0.4), 0.0, 0.0)
	rot["Spine"] = _e(0.16 * sin(w + 0.9), 0.0, 0.0)
	rot["Chest"] = _e(0.1 * sin(w + 1.4), 0.0, 0.0)
	rot["Neck"] = _e(-0.05 + 0.12 * sin(w + 2.0))
	rot["Head"] = _e(-0.1 + 0.08 * sin(w + 2.4))
	rot["Tail1"] = _e(-0.25 + 0.2 * sin(w), 0.0, 0.0)
	rot["Tail2"] = _e(0.15 * sin(w - 0.7), 0.0, 0.0)
	rot["Tail3"] = _e(0.2 * sin(w - 1.4), 0.0, 0.0)
	return {"rot": rot, "air": 0.07 * h * (0.5 + 0.5 * cos(w + 0.4))}


static func jump(phase: float, layout: Dictionary, _arm_a: float) -> Dictionary:
	var h: float = layout.get("height", 0.6)
	var m := Human.jump_amounts(phase)
	var c: float = m["crouch"]
	var tk: float = m["tuck"]
	var rot := neutral()
	var crouch_delta := {
		"Hips": _e(0.12), "Chest": _e(0.1), "Head": _e(-0.1),
		"BackLeftUpper": _e(-0.7), "BackRightUpper": _e(-0.7),
		"BackLeftLower": _e(1.5), "BackRightLower": _e(1.5),
		"BackLeftPaw": _e(-0.8), "BackRightPaw": _e(-0.8),
		"FrontLeftUpper": _e(0.35), "FrontRightUpper": _e(0.35),
		"FrontLeftLower": _e(0.2), "FrontRightLower": _e(0.2),
		"Tail1": _e(-0.2),
	}
	var air_delta := {
		"Hips": _e(-0.2), "Spine": _e(-0.05), "Head": _e(0.1),
		"FrontLeftUpper": _e(-1.0), "FrontRightUpper": _e(-1.0),
		"FrontLeftLower": _e(0.5), "FrontRightLower": _e(0.5),
		"FrontLeftPaw": _e(0.3), "FrontRightPaw": _e(0.3),
		"BackLeftUpper": _e(0.9), "BackRightUpper": _e(0.9),
		"BackLeftLower": _e(0.3), "BackRightLower": _e(0.3),
		"BackLeftPaw": _e(0.5), "BackRightPaw": _e(0.5),
		"Tail1": _e(-0.3),
	}
	rot = Human.add(rot, crouch_delta, c)
	rot = Human.add(rot, air_delta, tk)
	return {"rot": rot, "air": 0.3 * h * float(m["air"])}


static func sitting() -> Dictionary:
	var rot := neutral()
	# punggung diangkat (hidung naik), kaki depan tegak, kaki belakang terlipat
	rot["Hips"] = _e(-0.6)
	rot["Neck"] = _e(0.35)
	rot["Head"] = _e(0.2)
	for side in ["Left", "Right"]:
		rot["Front" + side + "Upper"] = _e(0.6)
		rot["Front" + side + "Lower"] = _e(0.0)
		rot["Front" + side + "Paw"] = _e(0.0)
		rot["Back" + side + "Upper"] = _e(-0.85)
		rot["Back" + side + "Lower"] = _e(2.45)
		rot["Back" + side + "Paw"] = _e(-1.0)
	rot["Tail1"] = _e(0.3)
	rot["Tail2"] = _e(0.2)
	return rot


static func sit(phase: float, _layout: Dictionary, _arm_a: float) -> Dictionary:
	var k := _ss(phase)
	var rot := Human.blend(neutral(), sitting(), k)
	return {"rot": rot, "anchor": true, "sit": true}


static func stand(phase: float, layout: Dictionary, arm_a: float) -> Dictionary:
	return sit(1.0 - phase, layout, arm_a)


## Berputar 360 derajat di tempat sambil melangkah kecil.
static func turn(phase: float, layout: Dictionary, arm_a: float) -> Dictionary:
	var p := walk(fposmod(phase * 2.0, 1.0), layout, arm_a)
	var rot: Dictionary = p["rot"]
	for leg in LEGS:
		for part in ["Upper", "Lower", "Paw"]:
			rot[leg + part] = (rot[leg + part] as Vector3) * 0.6
	var hips: Vector3 = rot["Hips"]
	rot["Hips"] = Vector3(hips.x, phase * TAU, hips.z)
	return {"rot": rot}
