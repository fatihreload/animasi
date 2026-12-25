extends RefCounted
## Batas gerak sendi untuk editor pose (Stage 3), dalam derajat euler (urutan YXZ seperti klip: X ayun, Y putar, Z buka/tutup).
## Nilai tabel untuk sisi KIRI; sisi kanan dicerminkan otomatis (rentang Y dan Z dibalik tandanya).
## Batas bersifat pedoman anatomi sederhana (bukan simulasi medis); pengguna dapat mematikannya di panel pose.

const RigInfo = preload("res://scripts/animation/rig_info.gd")

# bone: [minX, maxX, minY, maxY, minZ, maxZ]
const HUMANOID := {
	"Hips": [-45, 60, -180, 180, -45, 45],
	"Spine": [-35, 60, -45, 45, -30, 30],
	"Chest": [-25, 35, -40, 40, -20, 20],
	"UpperChest": [-20, 25, -30, 30, -15, 15],
	"Neck": [-45, 50, -70, 70, -35, 35],
	"Head": [-45, 55, -80, 80, -40, 40],
	"LeftShoulder": [-20, 20, -20, 20, -15, 30],
	"LeftUpperArm": [-180, 70, -100, 100, -40, 180],
	"LeftLowerArm": [-150, 10, -90, 90, -110, 110],
	"LeftHand": [-80, 80, -30, 30, -40, 40],
	"LeftUpperLeg": [-125, 25, -45, 45, -25, 50],
	"LeftLowerLeg": [0, 155, -10, 10, -5, 5],
	"LeftFoot": [-60, 60, -25, 25, -25, 25],
	"LeftToes": [-45, 70, -10, 10, -10, 10],
}
const QUADRUPED := {
	"Hips": [-60, 60, -60, 60, -40, 40],
	"Spine": [-40, 40, -35, 35, -25, 25],
	"Chest": [-40, 40, -35, 35, -25, 25],
	"Neck": [-60, 70, -70, 70, -40, 40],
	"Head": [-60, 60, -80, 80, -45, 45],
	"Tail1": [-80, 80, -90, 90, -60, 60],
	"Tail2": [-80, 80, -90, 90, -60, 60],
	"Tail3": [-80, 80, -90, 90, -60, 60],
	"FrontLeftUpper": [-100, 70, -30, 30, -40, 40],
	"FrontLeftLower": [0, 150, -5, 5, -5, 5],
	"FrontLeftPaw": [-70, 70, -15, 15, -15, 15],
	"BackLeftUpper": [-95, 60, -30, 30, -40, 40],
	"BackLeftLower": [0, 150, -5, 5, -5, 5],
	"BackLeftPaw": [-70, 70, -15, 15, -15, 15],
}


## {"min": Vector3, "max": Vector3} dalam radian, atau {} bila bone tidak punya batas (mis. bone model impor).
static func limits(rig: String, bone: String) -> Dictionary:
	var table: Dictionary = HUMANOID if rig == "humanoid" else (QUADRUPED if rig == "quadruped" else {})
	var right := false
	var key := bone
	if not table.has(key):
		key = RigInfo.mirror_name(bone)
		right = true
	if not table.has(key):
		return {}
	var t: Array = table[key]
	var lo := Vector3(deg_to_rad(t[0]), deg_to_rad(t[2]), deg_to_rad(t[4]))
	var hi := Vector3(deg_to_rad(t[1]), deg_to_rad(t[3]), deg_to_rad(t[5]))
	if right and key != bone:
		var nlo := Vector3(lo.x, -hi.y, -hi.z)
		var nhi := Vector3(hi.x, -lo.y, -lo.z)
		lo = nlo
		hi = nhi
	return {"min": lo, "max": hi}


static func has_limits(rig: String, bone: String) -> bool:
	return not limits(rig, bone).is_empty()


static func clamp_euler(rig: String, bone: String, e: Vector3) -> Vector3:
	var l := limits(rig, bone)
	if l.is_empty():
		return e
	var lo: Vector3 = l["min"]
	var hi: Vector3 = l["max"]
	return Vector3(clampf(e.x, lo.x, hi.x), clampf(e.y, lo.y, hi.y), clampf(e.z, lo.z, hi.z))


static func violation(rig: String, bone: String, e: Vector3) -> float:
	var l := limits(rig, bone)
	if l.is_empty():
		return 0.0
	var lo: Vector3 = l["min"]
	var hi: Vector3 = l["max"]
	return maxf(0.0, lo.x - e.x) + maxf(0.0, e.x - hi.x) + maxf(0.0, lo.y - e.y) + maxf(0.0, e.y - hi.y) \
		+ maxf(0.0, lo.z - e.z) + maxf(0.0, e.z - hi.z)


static func is_within(rig: String, bone: String, e: Vector3) -> bool:
	return violation(rig, bone, e) < 1e-5


static func _wrap(a: float) -> float:
	return wrapf(a, -PI, PI)


## Uraikan quaternion menjadi euler YXZ. Karena satu rotasi punya dua triple euler yang setara
## ((x, y, z) == (PI - x, y + PI, z + PI)), pilih yang paling sesuai dengan batas sendi (dan nilai Y/Z kecil).
## Ini mencegah slider menampilkan nilai aneh ~180 derajat untuk lengan yang terangkat melewati 90 derajat.
static func best_euler(rig: String, bone: String, q: Quaternion) -> Vector3:
	var a := Basis(q).get_euler()
	var b := Vector3(_wrap(PI - a.x), _wrap(a.y + PI), _wrap(a.z + PI))
	var sa := violation(rig, bone, a) * 10.0 + (absf(a.y) + absf(a.z)) * 0.01
	var sb := violation(rig, bone, b) * 10.0 + (absf(b.y) + absf(b.z)) * 0.01
	return a if sa <= sb else b
