extends RefCounted
## Pustaka gerakan bawaan karakter prosedural (Stage 2: idle/walk, Stage 3: run, jump, sit, stand, wave, dance, turn, talk).
## Pose dihitung per frame (human_motions.gd / quad_motions.gd), lalu "dibakar" ke Animation (track rotasi per bone).
## Posisi Hips dikoreksi lewat FK agar titik telapak terendah selalu menyentuh lantai (tidak melayang/menembus);
## klip duduk/berdiri juga menjaga telapak kaki tetap di tempat (Hips bergeser ke belakang saat duduk).
## Catatan jujur: ini gerakan prosedural "in place" (tanpa gerak akar), bukan hasil AI atau motion capture.

const HumanoidRig = preload("res://scripts/characters/humanoid_rig.gd")
const QuadRig = preload("res://scripts/characters/quadruped_rig.gd")
const HumanMotions = preload("res://scripts/characters/human_motions.gd")
const QuadMotions = preload("res://scripts/characters/quad_motions.gd")

## Label tampilan tiap klip bawaan.
const LABELS := {
	"idle": "Diam (idle)", "walk": "Berjalan", "run": "Berlari", "jump": "Melompat",
	"sit": "Duduk", "stand": "Berdiri (dari duduk)", "dance": "Menari", "wave": "Melambai",
	"turn": "Berputar", "talk": "Berbicara",
}
## Urutan tampil.
const ORDER: Array[String] = ["idle", "walk", "run", "jump", "sit", "stand", "dance", "wave", "turn", "talk"]
## Metadata: panjang (detik), loop bawaan, rig yang didukung, kategori.
const META := {
	"idle": {"length": 3.2, "loop": true, "rigs": ["humanoid", "quadruped"], "cat": "Dasar"},
	"walk": {"length": 1.0, "loop": true, "rigs": ["humanoid", "quadruped"], "cat": "Gerak"},
	"run": {"length": 0.7, "loop": true, "rigs": ["humanoid", "quadruped"], "cat": "Gerak"},
	"jump": {"length": 1.2, "loop": true, "rigs": ["humanoid", "quadruped"], "cat": "Gerak"},
	"sit": {"length": 1.4, "loop": false, "rigs": ["humanoid", "quadruped"], "cat": "Postur"},
	"stand": {"length": 1.4, "loop": false, "rigs": ["humanoid", "quadruped"], "cat": "Postur"},
	"dance": {"length": 2.0, "loop": true, "rigs": ["humanoid"], "cat": "Ekspresi"},
	"wave": {"length": 2.0, "loop": true, "rigs": ["humanoid"], "cat": "Ekspresi"},
	"turn": {"length": 2.4, "loop": true, "rigs": ["humanoid", "quadruped"], "cat": "Gerak"},
	"talk": {"length": 2.4, "loop": true, "rigs": ["humanoid"], "cat": "Ekspresi"},
}
const ROOT_SKELETON := "Skeleton3D"
const SAMPLES := 36


static func is_builtin(anim_name: String) -> bool:
	return LABELS.has(anim_name)


static func clip_ids_for(rig: String) -> Array[String]:
	var out: Array[String] = []
	for id in ORDER:
		if (META[id]["rigs"] as Array).has(rig):
			out.append(id)
	return out


static func default_loop(anim_name: String) -> bool:
	return bool(META[anim_name]["loop"]) if META.has(anim_name) else true


## Buat AnimationLibrary berisi semua klip bawaan untuk rig skeleton ini.
## layout = hasil builder (berisi "rig", "joints", "contacts"/"sole_*", "height").
static func create_library(skeleton: Skeleton3D, layout: Dictionary) -> AnimationLibrary:
	var lib := AnimationLibrary.new()
	var rig: String = layout.get("rig", "humanoid")
	for id in clip_ids_for(rig):
		lib.add_animation(id, bake_clip(skeleton, layout, id))
	return lib


## Bakar satu klip bawaan. Mengembalikan null bila id tidak dikenal / tak didukung rig.
static func bake_clip(skeleton: Skeleton3D, layout: Dictionary, id: String) -> Animation:
	if not META.has(id):
		return null
	var rig: String = layout.get("rig", "humanoid")
	if not (META[id]["rigs"] as Array).has(rig):
		return null
	var pose: Callable = _pose_fn(rig, id)
	var looping: bool = META[id]["loop"]
	var anim := _bake(skeleton, _contacts(layout), float(META[id]["length"]), pose, layout, _arm_angle(layout), looping)
	anim.loop_mode = Animation.LOOP_LINEAR if looping else Animation.LOOP_NONE
	return anim


static func _pose_fn(rig: String, id: String) -> Callable:
	var cls = QuadMotions if rig == "quadruped" else HumanMotions
	return Callable(cls, id)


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


## Titik pusat telapak kaki (bidang XZ) pada pose dasar; dipakai sebagai jangkar duduk/berdiri.
static func _feet_center(skeleton: Skeleton3D, g: Array[Transform3D], rig: String) -> Vector2:
	var names: Array = ["LeftFoot", "RightFoot"] if rig != "quadruped" else ["FrontLeftPaw", "FrontRightPaw", "BackLeftPaw", "BackRightPaw"]
	var sum := Vector2.ZERO
	var n := 0
	for nm in names:
		var bi := skeleton.find_bone(nm)
		if bi >= 0:
			sum += Vector2(g[bi].origin.x, g[bi].origin.z)
			n += 1
	return sum / maxf(1.0, float(n))


static func _bake(skeleton: Skeleton3D, contacts: Array, length: float, pose: Callable, layout: Dictionary, arm_a: float, looping: bool = true) -> Animation:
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
	var rig: String = layout.get("rig", "humanoid")
	var anchor_xz := _feet_center(skeleton, global_transforms(skeleton, {}, hips_rest), rig)

	for s in SAMPLES + 1:
		# Klip loop: sampel terakhir = sampel pertama (loop mulus). Klip sekali jalan: fase 0..1 penuh.
		var phase := float(s % SAMPLES) / SAMPLES if looping else float(s) / SAMPLES
		var time := length * float(s) / SAMPLES
		var p: Dictionary = pose.call(phase, layout, arm_a)
		var rot: Dictionary = p["rot"]
		var hips_extra: Vector3 = p.get("hips", Vector3.ZERO)
		var quats := {}
		for b in bones:
			var e: Vector3 = rot.get(b, Vector3.ZERO)
			quats[b] = Quaternion.from_euler(e)
			anim.rotation_track_insert_key(rot_tracks[b], time, quats[b])
		var pos := hips_rest + hips_extra
		if p.get("anchor", false):
			# jaga telapak kaki di tempat: geser Hips di bidang XZ
			var gt := global_transforms(skeleton, quats, pos)
			var c := _feet_center(skeleton, gt, rig)
			pos += Vector3(anchor_xz.x - c.x, 0.0, anchor_xz.y - c.y)
		var cts := contacts
		if p.get("sit", false):
			cts = contacts + _sit_contacts(layout)
		var drop := ground_offset(skeleton, quats, pos, cts)
		pos.y += drop + float(p.get("air", 0.0))
		anim.position_track_insert_key(hips_track, time, pos)
	return anim


## Titik kontak tambahan saat hewan duduk: bagian bawah paha belakang menyentuh lantai.
static func _sit_contacts(layout: Dictionary) -> Array:
	var out: Array = []
	var j: Dictionary = layout.get("joints", {})
	if not j.has("BackLeftUpper"):
		return out
	var leg_len: float = ((j["BackLeftUpper"] as Vector3) - (j["BackLeftPaw"] as Vector3)).length()
	for side in ["Left", "Right"]:
		out.append(["Back" + side + "Upper", Vector3(0.0, -0.25 * leg_len, -0.12 * leg_len)])
	return out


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
