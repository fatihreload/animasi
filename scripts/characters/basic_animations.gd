extends RefCounted
## Animasi dasar karakter prosedural (Stage 2): "idle" dan "walk".
## Dibuat dengan menghitung pose per frame, lalu "dibakar" ke Animation (track rotasi per bone).
## Posisi Hips dikoreksi lewat FK agar titik telapak terendah selalu menyentuh lantai (tidak melayang/menembus).
## Pustaka gerakan lengkap (lari, lompat, duduk, menari, dll.) menyusul di Stage 3.

const HumanoidRig = preload("res://scripts/characters/humanoid_rig.gd")
const QuadRig = preload("res://scripts/characters/quadruped_rig.gd")

const LABELS := {"idle": "Diam (idle)", "walk": "Berjalan"}
const ROOT_SKELETON := "Skeleton3D"
const SAMPLES := 24


## Buat AnimationLibrary berisi animasi dasar untuk skeleton yang sudah dibangun.
## layout = hasil builder (berisi "rig", "joints", "contacts"/"sole_*", "height").
static func create_library(skeleton: Skeleton3D, layout: Dictionary) -> AnimationLibrary:
	var lib := AnimationLibrary.new()
	var rig: String = layout.get("rig", "humanoid")
	var contacts := _contacts(layout)
	var arm_a: float = _arm_angle(layout)
	for anim_name in LABELS:
		var length := 3.2 if anim_name == "idle" else 1.0
		var pose: Callable
		if rig == "quadruped":
			pose = QuadPose.idle if anim_name == "idle" else QuadPose.walk
		else:
			pose = HumanPose.idle if anim_name == "idle" else HumanPose.walk
		var anim := _bake(skeleton, contacts, length, pose, layout, arm_a)
		anim.loop_mode = Animation.LOOP_LINEAR
		lib.add_animation(anim_name, anim)
	return lib


static func _arm_angle(layout: Dictionary) -> float:
	if layout.get("rig", "humanoid") != "humanoid":
		return 0.0
	var j: Dictionary = layout["joints"]
	var d: Vector3 = (j["LeftLowerArm"] as Vector3) - (j["LeftUpperArm"] as Vector3)
	return atan2(d.x, -d.y)


static func _contacts(layout: Dictionary) -> Array:
	if layout.get("rig", "humanoid") == "quadruped":
		return layout["contacts"]
	var out: Array = []
	for side in ["Left", "Right"]:
		out.append([side + "Foot", layout["sole_heel"]])
		out.append([side + "Toes", layout["sole_ball"]])
		out.append([side + "Toes", layout["sole_tip"]])
	return out


static func _bake(skeleton: Skeleton3D, contacts: Array, length: float, pose: Callable, layout: Dictionary, arm_a: float) -> Animation:
	var anim := Animation.new()
	anim.length = length
	var bones: Array[String] = []
	for i in skeleton.get_bone_count():
		bones.append(skeleton.get_bone_name(i))
	var rot_tracks := {}
	for b in bones:
		var t := anim.add_track(Animation.TYPE_ROTATION_3D)
		anim.track_set_path(t, NodePath("%s:%s" % [ROOT_SKELETON, b]))
		anim.track_set_interpolation_type(t, Animation.INTERPOLATION_LINEAR)
		rot_tracks[b] = t
	var hips_track := anim.add_track(Animation.TYPE_POSITION_3D)
	anim.track_set_path(hips_track, NodePath("%s:Hips" % ROOT_SKELETON))
	anim.track_set_interpolation_type(hips_track, Animation.INTERPOLATION_LINEAR)
	var hips_rest: Vector3 = skeleton.get_bone_rest(skeleton.find_bone("Hips")).origin

	for s in SAMPLES + 1:
		var phase := float(s % SAMPLES) / SAMPLES  # sampel terakhir = sampel pertama (loop mulus)
		var time := length * float(s) / SAMPLES
		var p: Dictionary = pose.call(phase, layout, arm_a)
		var rot: Dictionary = p["rot"]
		var hips_extra: Vector3 = p.get("hips", Vector3.ZERO)
		var quats := {}
		for b in bones:
			var e: Vector3 = rot.get(b, Vector3.ZERO)
			quats[b] = Quaternion.from_euler(e)
			anim.rotation_track_insert_key(rot_tracks[b], time, quats[b])
		var drop := ground_offset(skeleton, quats, hips_rest + hips_extra, contacts)
		anim.position_track_insert_key(hips_track, time, hips_rest + hips_extra + Vector3(0, drop, 0))
	return anim


## Hitung FK global tiap bone untuk rotasi yang diberikan (tanpa menyentuh node, aman di luar tree).
static func global_transforms(skeleton: Skeleton3D, quats: Dictionary, hips_pos: Vector3) -> Array[Transform3D]:
	var n := skeleton.get_bone_count()
	var g: Array[Transform3D] = []
	g.resize(n)
	for i in n:
		var name := skeleton.get_bone_name(i)
		var q: Quaternion = quats.get(name, Quaternion.IDENTITY)
		var origin := skeleton.get_bone_rest(i).origin
		if name == "Hips":
			origin = hips_pos
		var local := Transform3D(Basis(q), origin)
		var parent := skeleton.get_bone_parent(i)
		g[i] = local if parent < 0 else g[parent] * local
	return g


## Perpindahan vertikal Hips agar titik kontak terendah tepat di y = 0.
static func ground_offset(skeleton: Skeleton3D, quats: Dictionary, hips_pos: Vector3, contacts: Array) -> float:
	var g := global_transforms(skeleton, quats, hips_pos)
	var lowest := INF
	for c in contacts:
		var bi := skeleton.find_bone(c[0])
		if bi < 0:
			continue
		var wp: Vector3 = g[bi] * (c[1] as Vector3)
		lowest = minf(lowest, wp.y)
	return 0.0 if lowest == INF else -lowest


# ------------------------------------------------------------------ pose humanoid

class HumanPose:
	static func _e(x: float, y: float = 0.0, z: float = 0.0) -> Vector3:
		return Vector3(x, y, z)

	## Konvensi: rotasi X negatif pada tulang yang menggantung = mengayun maju.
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
			rot[pre + "Foot"] = _e(-0.55 * (thigh + knee) - 0.1 * maxf(0.0, -sin(ph - PI)) , 0.0, 0.0)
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


# ------------------------------------------------------------------ pose berkaki empat

class QuadPose:
	static func _e(x: float, y: float = 0.0, z: float = 0.0) -> Vector3:
		return Vector3(x, y, z)

	static func idle(phase: float, _layout: Dictionary, _arm_a: float) -> Dictionary:
		var w := phase * TAU
		var b := sin(w)
		var rot := {
			"Hips": _e(0.0, 0.02 * b, 0.0), "Spine": _e(0.012 * b, 0.0, 0.0), "Chest": _e(0.02 * b, 0.0, 0.0),
			"Neck": _e(0.03 * b, 0.1 * sin(w + 1.2), 0.0), "Head": _e(0.03 * b - 0.04, 0.18 * sin(w + 1.2), 0.03 * sin(w)),
			"Tail1": _e(0.0, 0.22 * sin(w), 0.0), "Tail2": _e(0.0, 0.3 * sin(w - 0.7), 0.0), "Tail3": _e(0.0, 0.35 * sin(w - 1.4), 0.0),
		}
		for leg in ["FrontLeft", "FrontRight", "BackLeft", "BackRight"]:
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
