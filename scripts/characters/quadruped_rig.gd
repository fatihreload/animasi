extends RefCounted
## Rig berkaki empat Fati-X (kucing, anjing, kuda). 20 bone.
## Konvensi ruang model sama dengan humanoid: menghadap +Z, atas +Y, telapak di y = 0, sisi "Left" di +X.
## Rotasi bone lokal searah sumbu dunia (rest = identitas); rotasi X negatif = kaki mengayun maju.

const BONES: Array[String] = [
	"Hips", "Spine", "Chest", "Neck", "Head", "Tail1", "Tail2", "Tail3",
	"FrontLeftUpper", "FrontLeftLower", "FrontLeftPaw",
	"FrontRightUpper", "FrontRightLower", "FrontRightPaw",
	"BackLeftUpper", "BackLeftLower", "BackLeftPaw",
	"BackRightUpper", "BackRightLower", "BackRightPaw",
]

const PARENTS := {
	"Spine": "Hips", "Chest": "Spine", "Neck": "Chest", "Head": "Neck",
	"Tail1": "Hips", "Tail2": "Tail1", "Tail3": "Tail2",
	"FrontLeftUpper": "Chest", "FrontLeftLower": "FrontLeftUpper", "FrontLeftPaw": "FrontLeftLower",
	"FrontRightUpper": "Chest", "FrontRightLower": "FrontRightUpper", "FrontRightPaw": "FrontRightLower",
	"BackLeftUpper": "Hips", "BackLeftLower": "BackLeftUpper", "BackLeftPaw": "BackLeftLower",
	"BackRightUpper": "Hips", "BackRightLower": "BackRightUpper", "BackRightPaw": "BackRightLower",
}

const CONTROL_GROUPS := {
	"Kepala": ["Head"], "Leher": ["Neck"], "Badan": ["Hips", "Spine", "Chest"],
	"Ekor": ["Tail1", "Tail2", "Tail3"],
	"Kaki depan": ["FrontLeftUpper", "FrontLeftLower", "FrontLeftPaw", "FrontRightUpper", "FrontRightLower", "FrontRightPaw"],
	"Kaki belakang": ["BackLeftUpper", "BackLeftLower", "BackLeftPaw", "BackRightUpper", "BackRightLower", "BackRightPaw"],
}


static func index_of(bone: String) -> int:
	return BONES.find(bone)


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
