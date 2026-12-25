extends RefCounted
## Campur dua klip per bagian tubuh (Stage 3): klip A menggerakkan seluruh tubuh, klip B menimpa bone pada topeng.
## Contoh: A = berjalan, B = melambai, topeng = lengan kanan -> berjalan sambil melambai.
## Panjang hasil = kelipatan persekutuan terkecil kedua klip (dibulatkan 0,1 dtk, maks 12 dtk); bila terlalu panjang,
## klip yang lebih pendek diregangkan agar pas. Hanya untuk rig Fati-X (nama bone harus sama); model GLB impor tidak didukung.

const RigInfo = preload("res://scripts/animation/rig_info.gd")
const ROOT_SKELETON := "Skeleton3D"
const MAX_LENGTH := 12.0
const SAMPLES_PER_SEC := 24


static func mix_length(la: float, lb: float) -> float:
	var ia := maxi(1, roundi(la * 10.0))
	var ib := maxi(1, roundi(lb * 10.0))
	var g := _gcd(ia, ib)
	var l := float(ia / g * ib) / 10.0
	if l > MAX_LENGTH:
		return maxf(la, lb)
	return l


static func _gcd(a: int, b: int) -> int:
	while b != 0:
		var t := b
		b = a % b
		a = t
	return a


## Waktu pemutaran klip `x` (panjang lx) untuk waktu hasil `t` pada klip hasil (panjang `length`).
static func _local_time(t: float, lx: float, length: float, looping: bool) -> float:
	if lx <= 0.0:
		return 0.0
	var ratio := length / lx
	if absf(ratio - roundf(ratio)) < 0.02:
		return fposmod(t, lx) if looping else minf(t, lx)
	return t * lx / length  # diregangkan


static func _rot_at(anim: Animation, bone: String, t: float) -> Quaternion:
	var ti := anim.find_track(NodePath("%s:%s" % [ROOT_SKELETON, bone]), Animation.TYPE_ROTATION_3D)
	return anim.rotation_track_interpolate(ti, t) if ti >= 0 else Quaternion.IDENTITY


static func _pos_at(anim: Animation, bone: String, t: float, fallback: Vector3) -> Vector3:
	var ti := anim.find_track(NodePath("%s:%s" % [ROOT_SKELETON, bone]), Animation.TYPE_POSITION_3D)
	return anim.position_track_interpolate(ti, t) if ti >= 0 else fallback


## Hasilkan klip campuran, atau null bila masukan/topeng tidak valid.
static func mix(rig: String, a: Animation, b: Animation, mask_id: String) -> Animation:
	if a == null or b == null:
		return null
	var m: Dictionary = RigInfo.masks(rig)
	if not m.has(mask_id):
		return null
	var mask: Array = m[mask_id]["bones"]
	var drives_hips: bool = bool(m[mask_id].get("drives_hips", false))
	var looping := a.loop_mode != Animation.LOOP_NONE and b.loop_mode != Animation.LOOP_NONE
	var length := mix_length(a.length, b.length) if looping else maxf(a.length, b.length)
	var out := Animation.new()
	out.length = length
	out.loop_mode = Animation.LOOP_LINEAR if looping else Animation.LOOP_NONE
	var bones: Array[String] = []
	for i in a.get_track_count():
		if a.track_get_type(i) == Animation.TYPE_ROTATION_3D:
			bones.append(str(a.track_get_path(i)).get_slice(":", 1))
	for bn in mask:
		if not bones.has(bn):
			bones.append(bn)
	var rot_tracks := {}
	for bn in bones:
		var ti := out.add_track(Animation.TYPE_ROTATION_3D)
		out.track_set_path(ti, NodePath("%s:%s" % [ROOT_SKELETON, bn]))
		out.track_set_interpolation_type(ti, Animation.INTERPOLATION_LINEAR)
		rot_tracks[bn] = ti
	var hips_a := a.find_track(NodePath("%s:Hips" % ROOT_SKELETON), Animation.TYPE_POSITION_3D)
	var hips_b := b.find_track(NodePath("%s:Hips" % ROOT_SKELETON), Animation.TYPE_POSITION_3D)
	var hips_track := -1
	if hips_a >= 0 or hips_b >= 0:
		hips_track = out.add_track(Animation.TYPE_POSITION_3D)
		out.track_set_path(hips_track, NodePath("%s:Hips" % ROOT_SKELETON))
		out.track_set_interpolation_type(hips_track, Animation.INTERPOLATION_LINEAR)
	var n := clampi(roundi(length * SAMPLES_PER_SEC), 12, 360)
	for s in n + 1:
		var t := length * float(s) / float(n)
		var ta := _local_time(t, a.length, length, looping)
		var tb := _local_time(t, b.length, length, looping)
		for bn in bones:
			var use_b: bool = mask.has(bn)
			var q: Quaternion = _rot_at(b, bn, tb) if use_b else _rot_at(a, bn, ta)
			out.rotation_track_insert_key(rot_tracks[bn], t, q)
		if hips_track >= 0:
			var src_b: bool = drives_hips and hips_b >= 0
			var p: Vector3 = _pos_at(b, "Hips", tb, Vector3.ZERO) if src_b else _pos_at(a, "Hips", ta, Vector3.ZERO)
			out.position_track_insert_key(hips_track, t, p)
	return out
