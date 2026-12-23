extends RefCounted
## Rig humanoid standar Fati-X. Nama bone mengikuti profil humanoid Godot (SkeletonProfileHumanoid)
## sehingga animasi dan model dari luar bisa dipetakan lewat BoneMap.
##
## Konvensi ruang model (rest pose):
##   - Karakter menghadap +Z, atas = +Y, telapak kaki di y = 0, tengah badan di x = 0.
##   - Sisi "Left" berada di +X (kiri karakter, terlihat di kanan layar dari depan).
##   - Semua rotasi rest = identitas (A-pose). Rotasi bone lokal karenanya searah sumbu dunia:
##       rotasi di sumbu X  -> mengayun maju/mundur (nilai negatif = maju)
##       rotasi di sumbu Z  -> membuka/menutup ke samping
##       rotasi di sumbu Y  -> memutar badan/kepala

const BONES: Array[String] = [
	"Hips", "Spine", "Chest", "UpperChest", "Neck", "Head",
	"LeftShoulder", "LeftUpperArm", "LeftLowerArm", "LeftHand",
	"RightShoulder", "RightUpperArm", "RightLowerArm", "RightHand",
	"LeftUpperLeg", "LeftLowerLeg", "LeftFoot", "LeftToes",
	"RightUpperLeg", "RightLowerLeg", "RightFoot", "RightToes",
]

const PARENTS := {
	"Spine": "Hips", "Chest": "Spine", "UpperChest": "Chest", "Neck": "UpperChest", "Head": "Neck",
	"LeftShoulder": "UpperChest", "LeftUpperArm": "LeftShoulder", "LeftLowerArm": "LeftUpperArm", "LeftHand": "LeftLowerArm",
	"RightShoulder": "UpperChest", "RightUpperArm": "RightShoulder", "RightLowerArm": "RightUpperArm", "RightHand": "RightLowerArm",
	"LeftUpperLeg": "Hips", "LeftLowerLeg": "LeftUpperLeg", "LeftFoot": "LeftLowerLeg", "LeftToes": "LeftFoot",
	"RightUpperLeg": "Hips", "RightLowerLeg": "RightUpperLeg", "RightFoot": "RightLowerLeg", "RightToes": "RightFoot",
}

## Kelompok kontrol untuk editor pose (Stage 3): kepala, leher, bahu, lengan, siku, pergelangan, pinggang, kaki, lutut, pergelangan kaki.
const CONTROL_GROUPS := {
	"Kepala": ["Head"], "Leher": ["Neck"], "Bahu": ["LeftShoulder", "RightShoulder"],
	"Lengan": ["LeftUpperArm", "RightUpperArm"], "Siku": ["LeftLowerArm", "RightLowerArm"],
	"Pergelangan tangan": ["LeftHand", "RightHand"], "Pinggang": ["Hips", "Spine", "Chest", "UpperChest"],
	"Kaki": ["LeftUpperLeg", "RightUpperLeg"], "Lutut": ["LeftLowerLeg", "RightLowerLeg"],
	"Pergelangan kaki": ["LeftFoot", "RightFoot", "LeftToes", "RightToes"],
}


static func index_of(bone: String) -> int:
	return BONES.find(bone)


## Buat Skeleton3D dari posisi sendi (ruang model). `joints[nama_bone]` = posisi asal bone.
## Transform rest lokal hanya translasi = posisi sendi - posisi sendi induk.
static func create_skeleton(joints: Dictionary) -> Skeleton3D:
	var sk := Skeleton3D.new()
	sk.name = "Skeleton3D"
	for name in BONES:
		assert(joints.has(name), "Posisi sendi hilang: %s" % name)
		sk.add_bone(name)
	for name in BONES:
		var i := sk.find_bone(name)
		var parent_name: String = PARENTS.get(name, "")
		var local: Vector3 = joints[name]
		if parent_name != "":
			sk.set_bone_parent(i, sk.find_bone(parent_name))
			local = joints[name] - joints[parent_name]
		sk.set_bone_rest(i, Transform3D(Basis.IDENTITY, local))
	sk.reset_bone_poses()
	return sk
