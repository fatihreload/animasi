extends RefCounted
## Pose prosedural humanoid untuk pustaka gerakan (Stage 3).
## Setiap fungsi menerima (phase 0..1, layout, arm_a) dan mengembalikan
##   {"rot": {Bone: Vector3 euler}, "hips": Vector3 (geser tambahan), "air": float (tinggi melayang, m)}
## Konvensi sumbu (lihat humanoid_rig.gd): rotasi X negatif pada tulang menggantung = mengayun maju,
## lutut menekuk = X positif, siku menekuk = X negatif, lengan terangkat ke samping: kiri Z positif, kanan Z negatif.
## Urutan euler Godot = YXZ (Z dipakai paling dulu).


static func _e(x: float, y: float = 0.0, z: float = 0.0) -> Vector3:
	return Vector3(x, y, z)


static func _ss(x: float) -> float:
	var t := clampf(x, 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


## Gabungkan dua pose rotasi: hasil = a + (b - a) * k (per bone, bone yang tidak ada dianggap nol).
static func blend(a: Dictionary, b: Dictionary, k: float) -> Dictionary:
	var out := {}
	for n in a:
		out[n] = (a[n] as Vector3).lerp(b.get(n, Vector3.ZERO), k)
	for n in b:
		if not out.has(n):
			out[n] = Vector3.ZERO.lerp(b[n], k)
	return out


## Tambahkan `delta * k` ke pose `a`.
static func add(a: Dictionary, delta: Dictionary, k: float = 1.0) -> Dictionary:
	var out := a.duplicate()
	for n in delta:
		out[n] = (out.get(n, Vector3.ZERO) as Vector3) + (delta[n] as Vector3) * k
	return out


## Berdiri diam tanpa goyangan (dasar untuk klip yang memakai interpolasi).
static func neutral(arm_a: float) -> Dictionary:
	return {
		"LeftUpperArm": _e(0.0, 0.0, -arm_a * 0.85), "RightUpperArm": _e(0.0, 0.0, arm_a * 0.85),
		"LeftLowerArm": _e(-0.18), "RightLowerArm": _e(-0.18),
		"LeftHand": _e(0.05), "RightHand": _e(0.05),
		"LeftUpperLeg": _e(-0.02, 0.0, 0.01), "RightUpperLeg": _e(-0.02, 0.0, -0.01),
		"LeftLowerLeg": _e(0.05), "RightLowerLeg": _e(0.05),
		"LeftFoot": _e(-0.03), "RightFoot": _e(-0.03),
	}


# ------------------------------------------------------------------ idle & walk (Stage 2)

static func idle(phase: float, _layout: Dictionary, arm_a: float) -> Dictionary:
	var w := phase * TAU
	var breathe := sin(w)
	var sway := sin(w)
	var rot := {
		"Hips": _e(0.0, 0.03 * sway, 0.015 * sway),
		"Spine": _e(0.012 * breathe, -0.02 * sway, -0.01 * sway),
		"Chest": _e(0.02 * breathe, -0.015 * sway, 0.0),
		"UpperChest": _e(0.015 * breathe, 0.0, 0.0),
		"Neck": _e(-0.01 * breathe, 0.0, 0.0),
		"Head": _e(0.015 * breathe, 0.14 * sin(w + 0.8), 0.02 * sway),
		"LeftShoulder": _e(0.0, 0.0, 0.02 * breathe),
		"RightShoulder": _e(0.0, 0.0, -0.02 * breathe),
		"LeftUpperArm": _e(0.04 * sway, 0.0, -arm_a * 0.85 + 0.012 * breathe),
		"RightUpperArm": _e(-0.04 * sway, 0.0, arm_a * 0.85 - 0.012 * breathe),
		"LeftLowerArm": _e(-0.18 - 0.03 * breathe, 0.0, 0.0),
		"RightLowerArm": _e(-0.18 + 0.03 * breathe, 0.0, 0.0),
		"LeftHand": _e(0.05, 0.0, 0.0), "RightHand": _e(0.05, 0.0, 0.0),
		"LeftUpperLeg": _e(-0.02 * sway, 0.0, 0.01),
		"RightUpperLeg": _e(0.02 * sway, 0.0, -0.01),
		"LeftLowerLeg": _e(0.05, 0.0, 0.0), "RightLowerLeg": _e(0.05, 0.0, 0.0),
		"LeftFoot": _e(-0.03, 0.0, 0.0), "RightFoot": _e(-0.03, 0.0, 0.0),
	}
	return {"rot": rot, "hips": Vector3(0.006 * sway, 0, 0)}


static func walk(phase: float, _layout: Dictionary, arm_a: float) -> Dictionary:
	var w := phase * TAU
	var A := 0.46      # ayunan paha
	var K := 0.95      # tekukan lutut saat melangkah
	var rot := {}
	for side in [1.0, -1.0]:
		var pre := "Left" if side > 0.0 else "Right"
		var ph := w + (0.0 if side > 0.0 else PI)   # kaki kanan terlambat setengah siklus
		var thigh := -A * cos(ph)
		var swing := maxf(0.0, sin(ph - PI))         # fase mengayun maju
		var knee := K * swing + 0.07
		rot[pre + "UpperLeg"] = _e(thigh, 0.0, 0.015 * side)
		rot[pre + "LowerLeg"] = _e(knee, 0.0, 0.0)
		rot[pre + "Foot"] = _e(-0.55 * (thigh + knee) - 0.1 * maxf(0.0, -sin(ph - PI)), 0.0, 0.0)
		rot[pre + "Toes"] = _e(0.12 * maxf(0.0, -sin(ph - PI)), 0.0, 0.0)
		rot[pre + "UpperArm"] = _e(0.5 * A * cos(ph), 0.0, -side * arm_a * 0.8)
		rot[pre + "LowerArm"] = _e(-0.35 - 0.25 * maxf(0.0, -cos(ph)), 0.0, 0.0)
		rot[pre + "Hand"] = _e(0.05, 0.0, 0.0)
		rot[pre + "Shoulder"] = _e(0.0, 0.0, 0.0)
	rot["Hips"] = _e(0.0, 0.1 * cos(w), 0.03 * sin(w))
	rot["Spine"] = _e(0.05, -0.07 * cos(w), -0.02 * sin(w))
	rot["Chest"] = _e(0.0, -0.08 * cos(w), 0.0)
	rot["UpperChest"] = _e(0.0, -0.03 * cos(w), 0.0)
	rot["Neck"] = _e(-0.02, 0.0, 0.0)
	rot["Head"] = _e(-0.03, 0.12 * cos(w), 0.0)
	return {"rot": rot, "hips": Vector3(0.012 * sin(w), 0, 0)}


# ------------------------------------------------------------------ run

static func run(phase: float, layout: Dictionary, arm_a: float) -> Dictionary:
	var w := phase * TAU
	var h: float = layout.get("height", 1.7)
	var A := 0.8
	var rot := {}
	for side in [1.0, -1.0]:
		var pre := "Left" if side > 0.0 else "Right"
		var ph := w + (0.0 if side > 0.0 else PI)
		var s := sin(ph)
		var stance := maxf(0.0, s)       # ph 0..PI: kaki menapak (bergerak ke belakang)
		var swing := maxf(0.0, -s)       # ph PI..2PI: kaki diayun ke depan
		var thigh := -A * cos(ph) - 0.3 * swing
		var knee := 0.18 + 0.4 * stance + 1.5 * swing
		var pitch_target := 0.3 - 0.4 * cos(ph - 0.5)
		rot[pre + "UpperLeg"] = _e(thigh, 0.0, 0.03 * side)
		rot[pre + "LowerLeg"] = _e(knee)
		rot[pre + "Foot"] = _e(pitch_target - (thigh + knee))
		rot[pre + "UpperArm"] = _e(0.95 * cos(ph), 0.0, -side * arm_a * 0.7)
		rot[pre + "LowerArm"] = _e(-1.45 + 0.25 * cos(ph))
		rot[pre + "Hand"] = _e(0.05)
	rot["Hips"] = _e(0.07, 0.2 * cos(w), 0.04 * sin(w))
	rot["Spine"] = _e(0.08, -0.14 * cos(w), -0.03 * sin(w))
	rot["Chest"] = _e(0.05, -0.14 * cos(w), 0.0)
	rot["UpperChest"] = _e(0.02, -0.05 * cos(w), 0.0)
	rot["Neck"] = _e(-0.14)
	rot["Head"] = _e(-0.05, 0.14 * cos(w), 0.0)
	var air := 0.04 * h * (0.5 + 0.5 * cos(2.0 * w))   # melayang saat kaki merentang
	return {"rot": rot, "hips": Vector3(0.01 * sin(w), 0, 0), "air": air}


# ------------------------------------------------------------------ jump

## Fraksi jongkok (0..1) dan fraksi melayang (0..1) untuk fase lompat 0..1.
static func jump_amounts(p: float) -> Dictionary:
	var crouch := 0.0
	var air := 0.0   # 0..1 sepanjang waktu di udara (bentuk parabola)
	var tuck := 0.0  # 0..1 ke arah pose di udara
	if p < 0.28:
		crouch = _ss(p / 0.28)
	elif p < 0.38:
		crouch = 1.0 - _ss((p - 0.28) / 0.10)
		tuck = _ss((p - 0.28) / 0.10) * 0.6
	elif p < 0.72:
		var u := (p - 0.38) / 0.34
		air = 4.0 * u * (1.0 - u)
		tuck = 0.6 + 0.4 * sin(u * PI)
	elif p < 0.84:
		var u2 := (p - 0.72) / 0.12
		crouch = 0.85 * _ss(u2)
		tuck = 0.6 * (1.0 - _ss(minf(1.0, u2 * 2.5)))
	else:
		crouch = 0.85 * (1.0 - _ss((p - 0.84) / 0.16))
	return {"crouch": crouch, "air": air, "tuck": tuck}


static func jump(phase: float, layout: Dictionary, arm_a: float) -> Dictionary:
	var h: float = layout.get("height", 1.7)
	var m := jump_amounts(phase)
	var c: float = m["crouch"]
	var tk: float = m["tuck"]
	var rot := neutral(arm_a)
	var crouch_delta := {
		"Hips": _e(0.22), "Spine": _e(0.18), "Chest": _e(0.08), "Head": _e(-0.2),
		"LeftUpperLeg": _e(-1.0), "RightUpperLeg": _e(-1.0),
		"LeftLowerLeg": _e(1.9), "RightLowerLeg": _e(1.9),
		"LeftFoot": _e(-0.9), "RightFoot": _e(-0.9),
		"LeftUpperArm": _e(0.9), "RightUpperArm": _e(0.9),
		"LeftLowerArm": _e(-0.4), "RightLowerArm": _e(-0.4),
	}
	var air_delta := {
		"Spine": _e(-0.05), "Head": _e(-0.1),
		"LeftUpperLeg": _e(-0.5, 0.0, 0.05), "RightUpperLeg": _e(-0.35, 0.0, -0.05),
		"LeftLowerLeg": _e(0.95), "RightLowerLeg": _e(0.75),
		"LeftFoot": _e(0.45), "RightFoot": _e(0.35),
		"LeftUpperArm": _e(-2.3, 0.0, 0.25), "RightUpperArm": _e(-2.3, 0.0, -0.25),
		"LeftLowerArm": _e(-0.3), "RightLowerArm": _e(-0.3),
	}
	rot = add(rot, crouch_delta, c)
	rot = add(rot, air_delta, tk)
	return {"rot": rot, "air": 0.26 * h * float(m["air"])}


# ------------------------------------------------------------------ sit / stand

static func seated(arm_a: float) -> Dictionary:
	var rot := neutral(arm_a)
	rot["Hips"] = _e(-0.05)
	rot["Spine"] = _e(0.03)
	rot["Head"] = _e(0.03)
	for side in [1.0, -1.0]:
		var pre := "Left" if side > 0.0 else "Right"
		rot[pre + "UpperLeg"] = _e(-1.5, 0.0, 0.07 * side)
		rot[pre + "LowerLeg"] = _e(1.5)
		rot[pre + "Foot"] = _e(0.0)
		rot[pre + "UpperArm"] = _e(-0.12, 0.0, -side * arm_a * 0.6)
		rot[pre + "LowerArm"] = _e(-0.75)
		rot[pre + "Hand"] = _e(0.1)
	return rot


## Duduk (phase 0 = berdiri, 1 = duduk). Klip "stand" memakai fase terbalik.
static func sit(phase: float, layout: Dictionary, arm_a: float) -> Dictionary:
	var k := _ss(phase)
	var lean := sin(clampf(phase, 0.0, 1.0) * PI)
	var rot := blend(neutral(arm_a), seated(arm_a), k)
	rot = add(rot, {
		"Spine": _e(0.4), "Chest": _e(0.1), "Head": _e(-0.3),
		"LeftUpperArm": _e(-0.7), "RightUpperArm": _e(-0.7),
	}, lean)
	return {"rot": rot, "anchor": true}


static func stand(phase: float, layout: Dictionary, arm_a: float) -> Dictionary:
	return sit(1.0 - phase, layout, arm_a)


# ------------------------------------------------------------------ wave

static func wave(phase: float, layout: Dictionary, arm_a: float) -> Dictionary:
	var w := phase * TAU
	var p := idle(phase, layout, arm_a)
	var rot: Dictionary = p["rot"]
	# lengan kanan terangkat ke samping (sudut ~100 derajat dari bawah), lengan bawah tegak lalu melambai
	rot["RightUpperArm"] = _e(-0.1, 0.0, arm_a - 1.8)
	rot["RightLowerArm"] = _e(0.0, 0.0, -1.25 + 0.5 * sin(3.0 * w))
	rot["RightHand"] = _e(0.0, 0.0, -0.35 * sin(3.0 * w - 0.6))
	rot["RightShoulder"] = _e(0.0, 0.0, -0.12)
	rot["Head"] = _e(0.0, -0.15, -0.06)
	rot["Spine"] = _e(0.0, 0.0, 0.05)
	return {"rot": rot, "hips": p["hips"]}


# ------------------------------------------------------------------ dance

static func dance(phase: float, _layout: Dictionary, arm_a: float) -> Dictionary:
	var w := phase * TAU
	var bounce := cos(2.0 * w)       # dua pantulan per siklus
	var sway := sin(w)
	var rot := neutral(arm_a)
	for side in [1.0, -1.0]:
		var pre := "Left" if side > 0.0 else "Right"
		var thigh := -0.32 - 0.14 * bounce
		var knee := 0.6 + 0.28 * bounce
		rot[pre + "UpperLeg"] = _e(thigh, 0.0, 0.16 * side + 0.14 * sway)
		rot[pre + "LowerLeg"] = _e(knee)
		rot[pre + "Foot"] = _e(-(thigh + knee))
		# lengan bergantian terangkat (Z positif kiri / negatif kanan = naik ke samping)
		var up: float = 0.5 + 0.5 * sway * side            # kiri naik saat sway>0, kanan saat sway<0
		rot[pre + "UpperArm"] = _e(-0.35, 0.0, side * (-arm_a * 0.5 + 2.35 * up))
		rot[pre + "LowerArm"] = _e(-0.9 - 0.4 * bounce)
		rot[pre + "Hand"] = _e(0.1, 0.0, 0.3 * side * sin(2.0 * w))
	rot["Hips"] = _e(0.04 * bounce, 0.28 * sway, 0.13 * sway)
	rot["Spine"] = _e(0.05, -0.18 * sway, -0.1 * sway)
	rot["Chest"] = _e(0.05 * bounce, -0.1 * sway, 0.0)
	rot["Neck"] = _e(0.05 * bounce)
	rot["Head"] = _e(0.1 * bounce, 0.18 * sway, 0.08 * sway)
	return {"rot": rot}


# ------------------------------------------------------------------ turn

## Berputar 360 derajat di tempat sambil melangkah kecil.
static func turn(phase: float, layout: Dictionary, arm_a: float) -> Dictionary:
	var p := walk(fposmod(phase * 2.0, 1.0), layout, arm_a)
	var rot: Dictionary = p["rot"]
	for b in ["LeftUpperLeg", "RightUpperLeg", "LeftLowerLeg", "RightLowerLeg", "LeftFoot", "RightFoot", "LeftToes", "RightToes"]:
		rot[b] = (rot[b] as Vector3) * 0.55
	for b in ["LeftUpperArm", "RightUpperArm"]:
		var v: Vector3 = rot[b]
		rot[b] = Vector3(v.x * 0.5, v.y, v.z)
	var hips: Vector3 = rot["Hips"]
	rot["Hips"] = Vector3(hips.x, phase * TAU, hips.z)  # putaran penuh; goyangan yaw jalan dibuang agar akhir = awal
	return {"rot": rot, "hips": Vector3.ZERO}


# ------------------------------------------------------------------ talk

static func talk(phase: float, layout: Dictionary, arm_a: float) -> Dictionary:
	var w := phase * TAU
	var p := idle(phase, layout, arm_a)
	var rot: Dictionary = p["rot"]
	var beat := sin(3.0 * w)
	var beat2 := sin(3.0 * w + 1.6)
	rot["Head"] = _e(0.07 * beat, 0.16 * sin(w + 0.4), 0.04 * sin(2.0 * w))
	rot["Neck"] = _e(0.03 * beat2)
	rot["Spine"] = _e(0.02 + 0.015 * beat, 0.05 * sin(w), 0.0)
	# lengan bergestur bergantian
	var gl := 0.5 + 0.5 * sin(w)         # tangan kiri lebih aktif di paruh pertama
	var gr := 0.5 - 0.5 * sin(w)
	rot["LeftUpperArm"] = _e(-0.25 - 0.25 * gl, 0.0, -arm_a * 0.3 + 0.2 * gl)
	rot["LeftLowerArm"] = _e(-1.0 - 0.3 * gl + 0.18 * beat * gl)
	rot["LeftHand"] = _e(0.1 * beat * gl, 0.0, 0.2 * beat2 * gl)
	rot["RightUpperArm"] = _e(-0.2 - 0.3 * gr, 0.0, arm_a * 0.3 - 0.2 * gr)
	rot["RightLowerArm"] = _e(-0.95 - 0.35 * gr + 0.18 * beat2 * gr)
	rot["RightHand"] = _e(0.1 * beat2 * gr, 0.0, -0.2 * beat * gr)
	return {"rot": rot, "hips": p["hips"]}
