extends RefCounted
## Data pose (Stage 3): rotasi seluruh bone + posisi Hips pada satu saat.
## Bentuk (sama dengan JSON di disk, sehingga gampang disimpan):
##   {"version": 1, "name": "...", "rig": "humanoid|quadruped|", "bones": {Bone: [x, y, z, w]}, "hips": [x, y, z]}
## Semua fungsi statis dan tidak bergantung pada node (kecuali capture/apply yang memakai Skeleton3D).

const RigInfo = preload("res://scripts/animation/rig_info.gd")
const VERSION := 1
const MAX_BONES := 256
const MAX_NAME := 60


static func create(rig: String = "", name: String = "") -> Dictionary:
	return {"version": VERSION, "name": name, "rig": rig, "bones": {}}


static func capture(skeleton: Skeleton3D, name: String = "") -> Dictionary:
	var pose := create(RigInfo.rig_of(skeleton), name)
	var bones: Dictionary = pose["bones"]
	for i in skeleton.get_bone_count():
		var q := skeleton.get_bone_pose_rotation(i)
		bones[skeleton.get_bone_name(i)] = [q.x, q.y, q.z, q.w]
	var hi := skeleton.find_bone("Hips")
	if hi >= 0:
		var p := skeleton.get_bone_pose_position(hi)
		pose["hips"] = [p.x, p.y, p.z]
	return pose


## Terapkan pose ke skeleton. Bone yang tidak ada di skeleton dilewati; mengembalikan jumlah bone yang diterapkan.
static func apply(skeleton: Skeleton3D, pose: Dictionary) -> int:
	var n := 0
	var bones: Dictionary = pose.get("bones", {})
	for b in bones:
		var i := skeleton.find_bone(str(b))
		if i >= 0:
			skeleton.set_bone_pose_rotation(i, quat_of(pose, str(b)))
			n += 1
	var hi := skeleton.find_bone("Hips")
	if hi >= 0 and pose.has("hips"):
		skeleton.set_bone_pose_position(hi, vec_of(pose["hips"]))
	return n


static func quat_of(pose: Dictionary, bone: String) -> Quaternion:
	var a = (pose.get("bones", {}) as Dictionary).get(bone, null)
	if a is Array and (a as Array).size() == 4:
		var q := Quaternion(float(a[0]), float(a[1]), float(a[2]), float(a[3]))
		return q.normalized() if q.length_squared() > 1e-12 else Quaternion.IDENTITY
	return Quaternion.IDENTITY


static func set_quat(pose: Dictionary, bone: String, q: Quaternion) -> void:
	(pose["bones"] as Dictionary)[bone] = [q.x, q.y, q.z, q.w]


static func vec_of(a) -> Vector3:
	if a is Array and (a as Array).size() == 3:
		return Vector3(float(a[0]), float(a[1]), float(a[2]))
	return Vector3.ZERO


static func hips_of(pose: Dictionary, fallback: Vector3 = Vector3.ZERO) -> Vector3:
	return vec_of(pose["hips"]) if pose.has("hips") else fallback


## Interpolasi antara dua pose (slerp tiap bone). Bone yang hanya ada di satu pose dibandingkan dengan identitas.
static func lerp_pose(a: Dictionary, b: Dictionary, t: float) -> Dictionary:
	var out := create(str(a.get("rig", "")), str(a.get("name", "")))
	var names := {}
	for n in (a.get("bones", {}) as Dictionary):
		names[n] = true
	for n in (b.get("bones", {}) as Dictionary):
		names[n] = true
	for n in names:
		set_quat(out, str(n), quat_of(a, str(n)).slerp(quat_of(b, str(n)), t))
	if a.has("hips") or b.has("hips"):
		var ha := hips_of(a, hips_of(b))
		var hb := hips_of(b, ha)
		var h := ha.lerp(hb, t)
		out["hips"] = [h.x, h.y, h.z]
	return out


## Cerminkan pose kiri-kanan: tukar bone kiri/kanan dan pantulkan rotasi (q' = (x, -y, -z, w)); posisi Hips x dibalik.
static func mirror(pose: Dictionary) -> Dictionary:
	var out := create(str(pose.get("rig", "")), str(pose.get("name", "")))
	for n in (pose.get("bones", {}) as Dictionary):
		var q := quat_of(pose, str(n))
		set_quat(out, RigInfo.mirror_name(str(n)), mirror_quat(q))
	if pose.has("hips"):
		var h := hips_of(pose)
		out["hips"] = [-h.x, h.y, h.z]
	return out


static func mirror_quat(q: Quaternion) -> Quaternion:
	return Quaternion(q.x, -q.y, -q.z, q.w)


## Kosong bila valid; selain itu pesan kesalahan (untuk berkas dari luar / hasil edit).
static func validate(d) -> String:
	if not (d is Dictionary):
		return "Data pose bukan objek JSON."
	var v = (d as Dictionary).get("version", null)
	if typeof(v) != TYPE_FLOAT and typeof(v) != TYPE_INT:
		return "Versi data pose tidak ada."
	if int(v) != VERSION:
		return "Versi data pose %d tidak didukung." % int(v)
	var nm = d.get("name", "")
	if not (nm is String) or (nm as String).length() > MAX_NAME:
		return "Nama pose tidak valid."
	var bones = d.get("bones", null)
	if not (bones is Dictionary) or (bones as Dictionary).is_empty():
		return "Pose tidak berisi data bone."
	if (bones as Dictionary).size() > MAX_BONES:
		return "Terlalu banyak bone dalam pose."
	for b in bones:
		if not (b is String) or not valid_bone_name(b):
			return "Nama bone tidak valid."
		var a = bones[b]
		if not (a is Array) or (a as Array).size() != 4:
			return "Rotasi bone '%s' tidak valid." % b
		var sum := 0.0
		for c in a:
			if typeof(c) != TYPE_FLOAT and typeof(c) != TYPE_INT:
				return "Rotasi bone '%s' bukan angka." % b
			if not is_finite(float(c)):
				return "Rotasi bone '%s' mengandung nilai tak hingga." % b
			sum += float(c) * float(c)
		if sum < 1e-9:
			return "Rotasi bone '%s' nol." % b
	if d.has("hips"):
		var h = d["hips"]
		if not (h is Array) or (h as Array).size() != 3:
			return "Posisi Hips tidak valid."
		for c in h:
			if (typeof(c) != TYPE_FLOAT and typeof(c) != TYPE_INT) or not is_finite(float(c)) or absf(float(c)) > 1000.0:
				return "Posisi Hips tidak valid."
	return ""


static func valid_bone_name(s: String) -> bool:
	if s.is_empty() or s.length() > 64:
		return false
	for i in s.length():
		var c := s.unicode_at(i)
		var ok := (c >= 48 and c <= 57) or (c >= 65 and c <= 90) or (c >= 97 and c <= 122) or c == 95 or c == 45 or c == 46 or c == 58 or c == 32
		if not ok:
			return false
	return true


## Jarak rotasi terbesar antar dua pose (radian) -- dipakai tes dan deteksi "pose berubah".
static func max_angle_between(a: Dictionary, b: Dictionary) -> float:
	var m := 0.0
	var names := {}
	for n in (a.get("bones", {}) as Dictionary):
		names[n] = true
	for n in (b.get("bones", {}) as Dictionary):
		names[n] = true
	for n in names:
		m = maxf(m, quat_of(a, str(n)).angle_to(quat_of(b, str(n))))
	return m
