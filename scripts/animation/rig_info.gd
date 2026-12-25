extends RefCounted
## Informasi rig Fati-X untuk editor pose: deteksi rig, definisi anggota gerak (IK), nama cermin, dan topeng bagian tubuh.

const HumanoidRig = preload("res://scripts/characters/humanoid_rig.gd")
const QuadRig = preload("res://scripts/characters/quadruped_rig.gd")

## Topeng bagian tubuh untuk mencampur dua gerakan (id -> {label, bones}).
const HUMANOID_MASKS := {
	"right_arm": {"label": "Lengan kanan", "bones": ["RightShoulder", "RightUpperArm", "RightLowerArm", "RightHand"]},
	"left_arm": {"label": "Lengan kiri", "bones": ["LeftShoulder", "LeftUpperArm", "LeftLowerArm", "LeftHand"]},
	"arms": {"label": "Kedua lengan", "bones": ["LeftShoulder", "LeftUpperArm", "LeftLowerArm", "LeftHand", "RightShoulder", "RightUpperArm", "RightLowerArm", "RightHand"]},
	"head": {"label": "Kepala dan leher", "bones": ["Neck", "Head"]},
	"upper_body": {"label": "Badan atas (tanpa kaki)", "bones": ["Spine", "Chest", "UpperChest", "Neck", "Head", "LeftShoulder", "LeftUpperArm", "LeftLowerArm", "LeftHand", "RightShoulder", "RightUpperArm", "RightLowerArm", "RightHand"]},
	"legs": {"label": "Kaki", "bones": ["LeftUpperLeg", "LeftLowerLeg", "LeftFoot", "LeftToes", "RightUpperLeg", "RightLowerLeg", "RightFoot", "RightToes"], "drives_hips": true},
}
const QUAD_MASKS := {
	"head": {"label": "Kepala dan leher", "bones": ["Neck", "Head"]},
	"head_tail": {"label": "Kepala dan ekor", "bones": ["Neck", "Head", "Tail1", "Tail2", "Tail3"]},
	"front_legs": {"label": "Kaki depan", "bones": ["FrontLeftUpper", "FrontLeftLower", "FrontLeftPaw", "FrontRightUpper", "FrontRightLower", "FrontRightPaw"]},
	"back_legs": {"label": "Kaki belakang", "bones": ["BackLeftUpper", "BackLeftLower", "BackLeftPaw", "BackRightUpper", "BackRightLower", "BackRightPaw"]},
	"legs": {"label": "Semua kaki", "bones": ["FrontLeftUpper", "FrontLeftLower", "FrontLeftPaw", "FrontRightUpper", "FrontRightLower", "FrontRightPaw", "BackLeftUpper", "BackLeftLower", "BackLeftPaw", "BackRightUpper", "BackRightLower", "BackRightPaw"], "drives_hips": true},
}


## "humanoid", "quadruped", atau "" bila skeleton bukan rig Fati-X (mis. model GLB impor).
static func rig_of(skeleton: Skeleton3D) -> String:
	if skeleton == null:
		return ""
	if _has_all(skeleton, HumanoidRig.BONES):
		return "humanoid"
	if _has_all(skeleton, QuadRig.BONES):
		return "quadruped"
	return ""


static func _has_all(sk: Skeleton3D, names: Array) -> bool:
	for n in names:
		if sk.find_bone(n) < 0:
			return false
	return sk.get_bone_count() == names.size()


static func bones_of(rig: String) -> Array[String]:
	return HumanoidRig.BONES if rig == "humanoid" else (QuadRig.BONES if rig == "quadruped" else ([] as Array[String]))


static func parent_of(rig: String, bone: String) -> String:
	var table: Dictionary = HumanoidRig.PARENTS if rig == "humanoid" else QuadRig.PARENTS
	return str(table.get(bone, ""))


## Anggota gerak yang bisa di-IK: [{id, label, chain: [akar, tengah, ujung], pole, keep_end}].
## `pole` = arah tekukan sendi tengah (lutut ke depan, siku ke belakang). `keep_end` = orientasi ujung dipertahankan (telapak kaki rata).
static func limbs(rig: String) -> Array:
	if rig == "humanoid":
		return [
			{"id": "LeftArm", "label": "Tangan kiri", "chain": ["LeftUpperArm", "LeftLowerArm", "LeftHand"], "pole": Vector3(0.3, 0.0, -1.0), "keep_end": false},
			{"id": "RightArm", "label": "Tangan kanan", "chain": ["RightUpperArm", "RightLowerArm", "RightHand"], "pole": Vector3(-0.3, 0.0, -1.0), "keep_end": false},
			{"id": "LeftLeg", "label": "Kaki kiri", "chain": ["LeftUpperLeg", "LeftLowerLeg", "LeftFoot"], "pole": Vector3(0.0, 0.0, 1.0), "keep_end": true},
			{"id": "RightLeg", "label": "Kaki kanan", "chain": ["RightUpperLeg", "RightLowerLeg", "RightFoot"], "pole": Vector3(0.0, 0.0, 1.0), "keep_end": true},
		]
	if rig == "quadruped":
		var out: Array = []
		for fb in ["Front", "Back"]:
			for side in ["Left", "Right"]:
				out.append({
					"id": fb + side, "label": "Kaki %s %s" % ["depan" if fb == "Front" else "belakang", "kiri" if side == "Left" else "kanan"],
					"chain": [fb + side + "Upper", fb + side + "Lower", fb + side + "Paw"], "pole": Vector3(0.0, 0.0, 1.0), "keep_end": true,
				})
		return out
	return []


static func limb(rig: String, limb_id: String) -> Dictionary:
	for l in limbs(rig):
		if l["id"] == limb_id:
			return l
	return {}


## Nama bone lawan sisi kiri/kanan ("LeftHand" <-> "RightHand", "FrontLeftPaw" <-> "FrontRightPaw"); bone tengah tetap.
static func mirror_name(bone: String) -> String:
	if bone.contains("Left"):
		return bone.replace("Left", "Right")
	if bone.contains("Right"):
		return bone.replace("Right", "Left")
	return bone


static func masks(rig: String) -> Dictionary:
	return HUMANOID_MASKS if rig == "humanoid" else (QUAD_MASKS if rig == "quadruped" else {})


static func mask_bones(rig: String, mask_id: String) -> Array:
	var m: Dictionary = masks(rig)
	return (m[mask_id]["bones"] as Array) if m.has(mask_id) else []


## Nama bone yang ujungnya menjadi pegangan IK (pergelangan/telapak) -> id anggota gerak.
static func limb_for_end(rig: String, bone: String) -> String:
	for l in limbs(rig):
		if (l["chain"] as Array)[2] == bone:
			return l["id"]
	return ""
