extends RefCounted
## Sesi edit pose (Stage 3) untuk satu karakter di editor: FK (rotasi sendi per sumbu), IK dua tulang untuk
## lengan/kaki (rig Fati-X), geser Hips, cermin, urungkan/ulangi, simpan/muat pose.
## Semua perubahan langsung ditulis ke pose Skeleton3D karakter. Model GLB impor mendukung FK saja
## (IK dan batas sendi hanya untuk rig Fati-X karena memerlukan nama bone dan rotasi rest identitas).

const PoseData = preload("res://scripts/animation/pose_data.gd")
const RigInfo = preload("res://scripts/animation/rig_info.gd")
const JointLimits = preload("res://scripts/animation/joint_limits.gd")
const TwoBoneIK = preload("res://scripts/animation/two_bone_ik.gd")

signal changed                       # pose berubah (slider perlu disegarkan)
signal selection_changed(bone: String)
signal pins_changed
signal history_changed

const MAX_UNDO := 40
const UNDO_MERGE_MS := 700
const SKIP_MARKER := ["LeftHand", "RightHand", "LeftToes", "RightToes", "FrontLeftPaw", "FrontRightPaw", "BackLeftPaw", "BackRightPaw"]

var character: Node3D
var skeleton: Skeleton3D
var rig := ""
var selected := ""
var mirror := false
var limits_enabled := true
var pins := {}       # id anggota gerak -> target (ruang skeleton)
var swivel := {}     # id anggota gerak -> sudut putar (rad)

var _euler := {}     # cache euler per bone (agar slider stabil, lihat get_euler)
var _undo: Array = []
var _redo: Array = []
var _last_tag := ""
var _last_push_ms := 0
var _active := false


func start(ch: Node3D) -> bool:
	if ch == null or not ch.has_method("has_skeleton") or not ch.has_skeleton():
		return false
	character = ch
	skeleton = ch.skeleton
	rig = RigInfo.rig_of(skeleton)
	limits_enabled = rig != ""
	if ch.anim_player != null:
		ch.anim_player.pause()  # pose sekarang dipertahankan; animasi tidak menimpa suntingan
	pins.clear()
	swivel.clear()
	_undo.clear()
	_redo.clear()
	_euler.clear()
	_active = true
	selected = ""
	var bones := bone_names()
	if not bones.is_empty():
		select_bone(bones[0])
	return true


func is_active() -> bool:
	return _active and skeleton != null and is_instance_valid(skeleton)


func finish() -> void:
	_active = false
	pins.clear()
	pins_changed.emit()


func supports_ik() -> bool:
	return rig != ""


# ------------------------------------------------------------------ bone

func bone_names() -> Array[String]:
	var out: Array[String] = []
	if skeleton != null:
		for i in skeleton.get_bone_count():
			out.append(skeleton.get_bone_name(i))
	return out


func select_bone(bone: String) -> void:
	if skeleton == null or skeleton.find_bone(bone) < 0:
		return
	selected = bone
	selection_changed.emit(bone)


## Euler YXZ bone (rad). Memakai cache bila masih cocok dengan rotasi pose, supaya nilai slider tidak "melompat"
## akibat penguraian euler yang ambigu pada sudut > 90 derajat.
func get_euler(bone: String) -> Vector3:
	var bi := skeleton.find_bone(bone)
	if bi < 0:
		return Vector3.ZERO
	var q := skeleton.get_bone_pose_rotation(bi)
	if _euler.has(bone) and Quaternion.from_euler(_euler[bone]).angle_to(q) < 1e-4:
		return _euler[bone]
	var e := JointLimits.best_euler(rig, bone, q)
	_euler[bone] = e
	return e


## Atur rotasi sendi (euler, rad). Hasil dijepit batas sendi bila aktif; mode cermin ikut mengatur sendi lawan sisi.
## Mengembalikan euler yang benar-benar dipakai.
func set_euler(bone: String, e: Vector3, tag: String = "") -> Vector3:
	var bi := skeleton.find_bone(bone)
	if bi < 0:
		return e
	_maybe_push(tag if tag != "" else "euler:" + bone)
	var used := _apply_euler(bone, e)
	if mirror:
		var other := RigInfo.mirror_name(bone)
		if other != bone and skeleton.find_bone(other) >= 0:
			_apply_euler(other, Vector3(used.x, -used.y, -used.z))
	resolve_pins()
	changed.emit()
	return used


func _apply_euler(bone: String, e: Vector3) -> Vector3:
	var bi := skeleton.find_bone(bone)
	var used := JointLimits.clamp_euler(rig, bone, e) if limits_enabled else e
	skeleton.set_bone_pose_rotation(bi, Quaternion.from_euler(used))
	_euler[bone] = used
	return used


func reset_bone(bone: String) -> void:
	var bi := skeleton.find_bone(bone)
	if bi < 0:
		return
	_push("reset_bone")
	skeleton.set_bone_pose_rotation(bi, Quaternion.IDENTITY)  # pose bersifat relatif terhadap rest
	_euler.erase(bone)
	resolve_pins()
	changed.emit()


func reset_all() -> void:
	_push("reset_all")
	skeleton.reset_bone_poses()
	_euler.clear()
	pins.clear()
	pins_changed.emit()
	changed.emit()


# ------------------------------------------------------------------ Hips

func hips_offset() -> Vector3:
	var hi := skeleton.find_bone("Hips")
	if hi < 0:
		return Vector3.ZERO
	return skeleton.get_bone_pose_position(hi) - skeleton.get_bone_rest(hi).origin


func has_hips() -> bool:
	return skeleton != null and skeleton.find_bone("Hips") >= 0


func character_height() -> float:
	return float(character.layout.get("height", 1.7)) if character != null and "layout" in character and not character.layout.is_empty() else 1.7


func set_hips_offset(v: Vector3, tag: String = "hips") -> void:
	var hi := skeleton.find_bone("Hips")
	if hi < 0:
		return
	_maybe_push(tag)
	var h := character_height()
	var c := Vector3(clampf(v.x, -2.0 * h, 2.0 * h), clampf(v.y, -0.9 * h, 1.0 * h), clampf(v.z, -2.0 * h, 2.0 * h))
	skeleton.set_bone_pose_position(hi, skeleton.get_bone_rest(hi).origin + c)
	resolve_pins()
	changed.emit()


# ------------------------------------------------------------------ geometri bantu

func bone_global(bone: String) -> Transform3D:
	var bi := skeleton.find_bone(bone)
	return skeleton.get_bone_global_pose(bi) if bi >= 0 else Transform3D.IDENTITY


## Segmen tulang di ruang skeleton: {a: asal, b: ujung}. Ujung = asal anak pertama; tulang daun memakai tonjolan pendek
## searah tulang induknya.
func segment(bone: String) -> Dictionary:
	var bi := skeleton.find_bone(bone)
	var a := skeleton.get_bone_global_pose(bi).origin
	var kids := skeleton.get_bone_children(bi)
	if kids.size() > 0:
		return {"a": a, "b": skeleton.get_bone_global_pose(kids[0]).origin}
	var p := skeleton.get_bone_parent(bi)
	var dir := Vector3.UP
	if p >= 0:
		var pd := a - skeleton.get_bone_global_pose(p).origin
		if pd.length_squared() > 1e-8:
			dir = pd.normalized()
	return {"a": a, "b": a + dir * 0.09 * character_height()}


func has_marker(bone: String) -> bool:
	return not SKIP_MARKER.has(bone) and bone != "Hips"


## Putar `bone` (FK) sehingga arah tulangnya (asal -> ujung) menunjuk ke `dir` (ruang skeleton).
func aim_bone(bone: String, dir: Vector3, tag: String = "") -> void:
	var bi := skeleton.find_bone(bone)
	if bi < 0 or dir.length_squared() < 1e-10:
		return
	var seg := segment(bone)
	var cur: Vector3 = ((seg["b"] as Vector3) - (seg["a"] as Vector3)).normalized()
	var delta := TwoBoneIK.arc(cur, dir.normalized())
	var g := skeleton.get_bone_global_pose(bi).basis.get_rotation_quaternion()
	var parent := skeleton.get_bone_parent(bi)
	var pq := skeleton.get_bone_global_pose(parent).basis.get_rotation_quaternion() if parent >= 0 else Quaternion.IDENTITY
	var rest_q := skeleton.get_bone_rest(bi).basis.get_rotation_quaternion()
	var local_full := pq.inverse() * (delta * g)
	var pose_q := (rest_q.inverse() * local_full).normalized()
	set_euler(bone, JointLimits.best_euler(rig, bone, pose_q), tag)


# ------------------------------------------------------------------ IK

func limbs() -> Array:
	return RigInfo.limbs(rig)


func limb_of_end(bone: String) -> String:
	return RigInfo.limb_for_end(rig, bone)


func is_pinned(limb_id: String) -> bool:
	return pins.has(limb_id)


func limb_end_position(limb_id: String) -> Vector3:
	var l := RigInfo.limb(rig, limb_id)
	if l.is_empty():
		return Vector3.ZERO
	return bone_global((l["chain"] as Array)[2]).origin


## Kunci/lepas IK anggota gerak. Saat dikunci, target = posisi ujung sekarang.
func set_pinned(limb_id: String, on: bool) -> void:
	if RigInfo.limb(rig, limb_id).is_empty():
		return
	if on and not pins.has(limb_id):
		pins[limb_id] = limb_end_position(limb_id)
	elif not on:
		pins.erase(limb_id)
	pins_changed.emit()


func set_swivel(limb_id: String, angle: float) -> void:
	_maybe_push("swivel:" + limb_id)
	swivel[limb_id] = clampf(angle, -PI, PI)
	if pins.has(limb_id):
		_solve(limb_id)
	changed.emit()


func get_swivel(limb_id: String) -> float:
	return float(swivel.get(limb_id, 0.0))


## Geser ujung anggota gerak ke `target` (ruang skeleton). Bila anggota gerak dikunci, target kunci ikut berubah.
func drag_ik(limb_id: String, target: Vector3, tag: String = "") -> Dictionary:
	var l := RigInfo.limb(rig, limb_id)
	if l.is_empty():
		return {}
	_maybe_push(tag if tag != "" else "ik:" + limb_id)
	if pins.has(limb_id):
		pins[limb_id] = target
	var r := _solve(limb_id, target)
	_invalidate_chain(l)
	changed.emit()
	return r


func _solve(limb_id: String, target_override: Variant = null) -> Dictionary:
	var l := RigInfo.limb(rig, limb_id)
	var target: Vector3 = target_override if target_override is Vector3 else pins[limb_id]
	return TwoBoneIK.solve_limb(skeleton, l["chain"], target, Vector3.ZERO, l["pole"], get_swivel(limb_id), l["keep_end"])


func _invalidate_chain(l: Dictionary) -> void:
	for b in (l["chain"] as Array):
		_euler.erase(b)


## Selesaikan ulang semua anggota gerak yang dikunci (dipanggil setelah FK/Hips berubah).
func resolve_pins() -> void:
	if pins.is_empty():
		return
	for id in pins:
		_solve(id)
		_invalidate_chain(RigInfo.limb(rig, id))


# ------------------------------------------------------------------ pose

func capture(pose_name: String = "") -> Dictionary:
	return PoseData.capture(skeleton, pose_name)


func apply_pose(pose: Dictionary, tag: String = "apply_pose") -> int:
	_push(tag)
	var n := PoseData.apply(skeleton, pose)
	_euler.clear()
	resolve_pins()
	changed.emit()
	return n


## Cerminkan seluruh pose saat ini (kiri <-> kanan).
func mirror_current() -> void:
	_push("mirror")
	var m := PoseData.mirror(capture())
	PoseData.apply(skeleton, m)
	_euler.clear()
	# target kunci IK ikut dicerminkan (tukar sisi, x dibalik)
	var np := {}
	for id in pins:
		var other := RigInfo.mirror_name(str(id))
		var t: Vector3 = pins[id]
		np[other] = Vector3(-t.x, t.y, t.z)
	pins = np
	var ns := {}
	for id in swivel:
		ns[RigInfo.mirror_name(str(id))] = -float(swivel[id])
	swivel = ns
	resolve_pins()
	pins_changed.emit()
	changed.emit()


# ------------------------------------------------------------------ urungkan / ulangi

func _snapshot() -> Dictionary:
	return {"pose": PoseData.capture(skeleton), "pins": pins.duplicate(), "swivel": swivel.duplicate()}


func _push(tag: String) -> void:
	_undo.append(_snapshot())
	if _undo.size() > MAX_UNDO:
		_undo.pop_front()
	_redo.clear()
	_last_tag = tag
	_last_push_ms = Time.get_ticks_msec()
	history_changed.emit()


## Rekam riwayat hanya bila ini aksi baru atau sudah lama sejak rekaman terakhir
## (menggeser slider terus-menerus = satu langkah urungkan).
func _maybe_push(tag: String) -> void:
	var now := Time.get_ticks_msec()
	if tag != _last_tag or now - _last_push_ms > UNDO_MERGE_MS:
		_push(tag)
	else:
		_last_push_ms = now


## Akhiri penggabungan riwayat (mis. saat jari dilepas dari gizmo) sehingga aksi berikutnya menjadi langkah baru.
func end_gesture() -> void:
	_last_tag = ""


func can_undo() -> bool:
	return not _undo.is_empty()


func can_redo() -> bool:
	return not _redo.is_empty()


func undo() -> bool:
	if _undo.is_empty():
		return false
	_redo.append(_snapshot())
	_restore(_undo.pop_back())
	return true


func redo() -> bool:
	if _redo.is_empty():
		return false
	_undo.append(_snapshot())
	_restore(_redo.pop_back())
	return true


func _restore(s: Dictionary) -> void:
	PoseData.apply(skeleton, s["pose"])
	pins = (s["pins"] as Dictionary).duplicate()
	swivel = (s["swivel"] as Dictionary).duplicate()
	_euler.clear()
	_last_tag = ""
	history_changed.emit()
	pins_changed.emit()
	changed.emit()
