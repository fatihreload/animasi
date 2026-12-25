extends SceneTree
## Tes otomatis Stage 3 (pustaka gerakan, data pose, IK, penyimpanan, campuran gerakan, editor pose, halaman Animation Library).
## Jalankan lewat tests/run_tests.sh stage3. Jangan pakai --headless. Exit code 0 = semua lulus.
## Tes menulis ke folder sementara user://test_tmp dan membersihkan yang dibuatnya.

const TMP := "user://test_tmp/s3"

var _pass := 0
var _fail := 0
var _main: Control

const FileUtils = preload("res://scripts/core/file_utils.gd")
const BasicAnimations = preload("res://scripts/characters/basic_animations.gd")
const RigInfo = preload("res://scripts/animation/rig_info.gd")
const PoseData = preload("res://scripts/animation/pose_data.gd")
const JointLimits = preload("res://scripts/animation/joint_limits.gd")
const TwoBoneIK = preload("res://scripts/animation/two_bone_ik.gd")
const PoseStore = preload("res://scripts/animation/pose_store.gd")
const CustomClip = preload("res://scripts/animation/custom_clip.gd")
const ClipMixer = preload("res://scripts/animation/clip_mixer.gd")

var Library  # dimuat saat runtime (bergantung pada autoload)


func check(cond: bool, label: String) -> void:
	if cond:
		_pass += 1
		print("  PASS  ", label)
	else:
		_fail += 1
		print("  FAIL  ", label)


func _frames(n: int = 3) -> void:
	for i in n:
		await process_frame


func _initialize() -> void:
	root.size = Vector2i(1280, 720)
	Library = load("res://scripts/characters/character_library.gd")
	_run.call_deferred()


func _run() -> void:
	FileUtils.remove_dir_recursive("user://test_tmp/s3")
	FileUtils.ensure_dir(TMP)
	PoseStore.base_dir = TMP
	await _test_movement_library()
	await _test_pose_data()
	await _test_limits()
	await _test_ik()
	await _test_store_and_clips()
	await _test_mixer()
	await _test_pose_mode_ui()
	await _test_animations_page()
	_cleanup()
	print("\nHASIL: %d lulus, %d gagal" % [_pass, _fail])
	quit(0 if _fail == 0 else 1)


func _cleanup() -> void:
	FileUtils.remove_dir_recursive("user://test_tmp/s3")


func _make(id: String):
	var e: Dictionary = Library.find(id)
	var r: Dictionary = Library.instantiate(e, 1)
	if not r["ok"]:
		print("  (instantiate gagal: ", r.get("error", "?"), ")")
		return null
	root.add_child(r["object"])
	return r["object"]


## Pose karakter pada waktu t klip `clip` (skeleton di-update).
func _seek(obj, clip: String, t: float) -> void:
	obj.anim_player.play(clip)
	obj.anim_player.seek(t, true)
	obj.anim_player.pause()
	obj.skeleton.force_update_all_bone_transforms()


func _gpos(obj, bone: String) -> Vector3:
	return obj.skeleton.get_bone_global_pose(obj.skeleton.find_bone(bone)).origin


## Titik kontak telapak terendah (m) pada pose sekarang.
func _sole_low(obj) -> float:
	var sk: Skeleton3D = obj.skeleton
	var lay: Dictionary = obj.layout
	var low := 1000.0
	if lay["rig"] == "quadruped":
		for c in lay["contacts"]:
			low = minf(low, (sk.get_bone_global_pose(sk.find_bone(c[0])) * (c[1] as Vector3)).y)
	else:
		for side in ["Left", "Right"]:
			for pair in [["Foot", "sole_heel"], ["Toes", "sole_ball"], ["Toes", "sole_tip"]]:
				var g := sk.get_bone_global_pose(sk.find_bone(side + pair[0]))
				low = minf(low, (g * (lay[pair[1]] as Vector3)).y)
	return low


func _anim_rot_at(anim: Animation, bone: String, t: float) -> Quaternion:
	var ti := anim.find_track(NodePath("Skeleton3D:" + bone), Animation.TYPE_ROTATION_3D)
	return anim.rotation_track_interpolate(ti, t)


# ------------------------------------------------------------------ pustaka gerakan

func _test_movement_library() -> void:
	print("[Pustaka gerakan]")
	var all_ids: Array = ["idle", "walk", "run", "jump", "sit", "stand", "dance", "wave", "turn", "talk"]
	check(BasicAnimations.ORDER == all_ids, "urutan klip bawaan: %s" % str(BasicAnimations.ORDER))
	check(BasicAnimations.clip_ids_for("humanoid").size() == 10, "humanoid memiliki 10 klip")
	check(BasicAnimations.clip_ids_for("quadruped") == ["idle", "walk", "run", "jump", "sit", "stand", "turn"], "hewan memiliki 7 klip: %s" % str(BasicAnimations.clip_ids_for("quadruped")))
	var labels_ok := true
	for id in all_ids:
		if not BasicAnimations.LABELS.has(id) or not BasicAnimations.META.has(id):
			labels_ok = false
	check(labels_ok, "semua klip punya label dan metadata")

	for cid in ["real_man", "real_boy", "cart_man", "robot_mini", "film_woman"]:
		var obj = _make(cid)
		await _frames(1)
		var names: Array = obj.animation_names()
		check(names.size() == 10, "%s: 10 klip tersedia" % cid)
		var loop_ok := true
		var len_ok := true
		var ground_ok := true
		var worst_pen := 0.0
		var worst_float := 0.0
		for id in all_ids:
			var a: Animation = obj.anim_player.get_animation(id)
			var want_loop: bool = BasicAnimations.META[id]["loop"]
			if (a.loop_mode == Animation.LOOP_LINEAR) != want_loop:
				loop_ok = false
			if not is_equal_approx(a.length, float(BasicAnimations.META[id]["length"])):
				len_ok = false
			var n := 40
			var touched := false
			for k in n + 1:
				_seek(obj, id, a.length * float(k) / n)
				var low := _sole_low(obj)
				worst_pen = minf(worst_pen, low)
				if id in ["idle", "walk", "sit", "stand", "dance", "wave", "turn", "talk"]:
					worst_float = maxf(worst_float, absf(low))
				if low < 0.01:
					touched = true
			if not touched:
				ground_ok = false
		var h: float = obj.layout["height"]
		check(loop_ok, "%s: bendera loop sesuai metadata" % cid)
		check(len_ok, "%s: durasi sesuai metadata" % cid)
		check(worst_pen > -0.008, "%s: tidak ada klip yang menembus lantai (terdalam %.4f m; galat interpolasi antar-sampel)" % [cid, worst_pen])
		check(worst_float < 0.008, "%s: klip menapak selalu menyentuh lantai (selisih maks %.4f m)" % [cid, worst_float])
		check(ground_ok, "%s: setiap klip menyentuh lantai di suatu saat" % cid)
		# kontinuitas loop & kelancaran
		var cont_ok := true
		var smooth_ok := true
		var worst_step := 0.0
		for id in all_ids:
			var a2: Animation = obj.anim_player.get_animation(id)
			var step_max := 0.0
			for t in a2.get_track_count():
				if a2.track_get_type(t) != Animation.TYPE_ROTATION_3D:
					continue
				var kc := a2.track_get_key_count(t)
				var q0: Quaternion = a2.track_get_key_value(t, 0)
				var ql: Quaternion = a2.track_get_key_value(t, kc - 1)
				if BasicAnimations.META[id]["loop"] and q0.angle_to(ql) > 1e-3:
					cont_ok = false
				for k in range(1, kc):
					var qa: Quaternion = a2.track_get_key_value(t, k - 1)
					var qb: Quaternion = a2.track_get_key_value(t, k)
					step_max = maxf(step_max, qa.angle_to(qb))
			worst_step = maxf(worst_step, step_max)
		check(cont_ok, "%s: klip loop berawal dan berakhir di pose yang sama" % cid)
		check(worst_step < 1.2, "%s: lompatan rotasi antar-sampel wajar (maks %.2f rad; ayunan lengan saat tolak lompat sengaja cepat)" % [cid, worst_step])

		# karakteristik tiap gerakan
		var sit_a: Animation = obj.anim_player.get_animation("sit")
		_seek(obj, "sit", 0.0)
		var hip_stand := _gpos(obj, "Hips").y
		var feet_start := (_gpos(obj, "LeftFoot") + _gpos(obj, "RightFoot")) * 0.5
		_seek(obj, "sit", sit_a.length)
		var hip_sit := _gpos(obj, "Hips").y
		var feet_end := (_gpos(obj, "LeftFoot") + _gpos(obj, "RightFoot")) * 0.5
		check(hip_sit < hip_stand * 0.62, "%s: duduk menurunkan pinggul (%.2f -> %.2f)" % [cid, hip_stand, hip_sit])
		check(Vector2(feet_start.x - feet_end.x, feet_start.z - feet_end.z).length() < 0.01, "%s: telapak kaki tidak bergeser saat duduk" % cid)
		var thigh_x := Basis(obj.skeleton.get_bone_pose_rotation(obj.skeleton.find_bone("LeftUpperLeg"))).get_euler().x
		check(thigh_x < -1.2, "%s: paha mendatar saat duduk (X=%.2f)" % [cid, thigh_x])
		check(_gpos(obj, "Hips").z < feet_end.z - 0.1 * h, "%s: pinggul di belakang telapak kaki saat duduk (selisih %.2f m)" % [cid, feet_end.z - _gpos(obj, "Hips").z])
		var stand_a: Animation = obj.anim_player.get_animation("stand")
		check(_anim_rot_at(stand_a, "LeftUpperLeg", 0.0).angle_to(_anim_rot_at(sit_a, "LeftUpperLeg", sit_a.length)) < 1e-3
			and _anim_rot_at(stand_a, "LeftUpperLeg", stand_a.length).angle_to(_anim_rot_at(sit_a, "LeftUpperLeg", 0.0)) < 1e-3, "%s: berdiri adalah kebalikan duduk" % cid)

		_seek(obj, "jump", 0.0)
		var hip0 := _gpos(obj, "Hips").y
		var peak := hip0
		for k in 41:
			_seek(obj, "jump", 1.2 * float(k) / 40.0)
			peak = maxf(peak, _gpos(obj, "Hips").y)
		var jump_h := peak - hip0
		check(jump_h > 0.12 * h and jump_h < 0.4 * h, "%s: lompatan mengangkat badan %.2f m (%.0f%% tinggi)" % [cid, jump_h, jump_h / h * 100.0])
		# saat di udara kedua kaki lepas dari lantai
		_seek(obj, "jump", 1.2 * 0.55)
		check(_sole_low(obj) > 0.08 * h, "%s: kedua kaki terangkat saat melayang (%.2f m)" % [cid, _sole_low(obj)])

		_seek(obj, "run", 0.0)
		var r0: float = Basis(obj.skeleton.get_bone_pose_rotation(obj.skeleton.find_bone("LeftUpperLeg"))).get_euler().x
		_seek(obj, "run", 0.35)
		var r1: float = Basis(obj.skeleton.get_bone_pose_rotation(obj.skeleton.find_bone("LeftUpperLeg"))).get_euler().x
		_seek(obj, "walk", 0.0)
		var w0: float = Basis(obj.skeleton.get_bone_pose_rotation(obj.skeleton.find_bone("LeftUpperLeg"))).get_euler().x
		_seek(obj, "walk", 0.5)
		var w1: float = Basis(obj.skeleton.get_bone_pose_rotation(obj.skeleton.find_bone("LeftUpperLeg"))).get_euler().x
		check(absf(r1 - r0) > absf(w1 - w0) * 1.4, "%s: lari mengayun kaki lebih lebar dari jalan (%.2f vs %.2f rad)" % [cid, absf(r1 - r0), absf(w1 - w0)])
		check(obj.anim_player.get_animation("run").length < obj.anim_player.get_animation("walk").length, "%s: lari lebih cepat dari jalan" % cid)

		var wave_up := false
		var rs := _gpos(obj, "RightUpperArm").y
		for k in 20:
			_seek(obj, "wave", 2.0 * float(k) / 20.0)
			if _gpos(obj, "RightHand").y > _gpos(obj, "RightUpperArm").y + 0.1 * h:
				wave_up = true
		check(wave_up and rs > 0.0, "%s: tangan kanan terangkat di atas bahu saat melambai" % cid)
		var hand_lo := 1000.0
		var hand_hi := -1000.0
		for k in 20:
			_seek(obj, "dance", 2.0 * float(k) / 20.0)
			hand_lo = minf(hand_lo, _gpos(obj, "LeftHand").y)
			hand_hi = maxf(hand_hi, _gpos(obj, "LeftHand").y)
		check(hand_hi - hand_lo > 0.4 * h, "%s: menari menggerakkan lengan naik-turun (%.2f m)" % [cid, hand_hi - hand_lo])
		_seek(obj, "turn", 0.0)
		var yaw0: Quaternion = obj.skeleton.get_bone_pose_rotation(obj.skeleton.find_bone("Hips"))
		_seek(obj, "turn", 1.2)
		var yaw_mid: Quaternion = obj.skeleton.get_bone_pose_rotation(obj.skeleton.find_bone("Hips"))
		check(absf(yaw0.angle_to(yaw_mid) - PI) < 0.3, "%s: berputar 180 derajat di tengah klip (%.2f rad)" % [cid, yaw0.angle_to(yaw_mid)])
		var head_move := 0.0
		_seek(obj, "talk", 0.0)
		var hq0: Quaternion = obj.skeleton.get_bone_pose_rotation(obj.skeleton.find_bone("Head"))
		for k in 24:
			_seek(obj, "talk", 2.4 * float(k) / 24.0)
			head_move = maxf(head_move, hq0.angle_to(obj.skeleton.get_bone_pose_rotation(obj.skeleton.find_bone("Head"))))
		check(head_move > 0.1, "%s: berbicara menggerakkan kepala (%.2f rad)" % [cid, head_move])
		obj.free()

	# hewan
	for pair in [["quad_cat", 0.27], ["quad_dog", 0.55], ["quad_horse", 1.5]]:
		var q = _make(pair[0])
		await _frames(1)
		var qn: Array = q.animation_names()
		check(qn.size() == 7 and not qn.has("dance") and not qn.has("wave"), "%s: 7 klip hewan (tanpa dance/wave/talk)" % pair[0])
		var h2: float = pair[1]
		var low_all := 1000.0
		var float_ground := 0.0
		for id in ["idle", "walk", "run", "jump", "sit", "stand", "turn"]:
			var a3: Animation = q.anim_player.get_animation(id)
			for k in 41:
				_seek(q, id, a3.length * float(k) / 40.0)
				var lo := _sole_low(q)
				if id == "sit" or id == "stand":
					continue
				low_all = minf(low_all, lo)
				if id in ["idle", "walk", "turn"]:
					float_ground = maxf(float_ground, absf(lo))
		check(low_all > -0.006 * h2 / 0.27 - 0.003, "%s: tapak tidak menembus lantai (%.4f)" % [pair[0], low_all])
		check(float_ground < 0.01, "%s: idle/jalan/putar tetap menapak (%.4f)" % [pair[0], float_ground])
		_seek(q, "sit", 0.0)
		var hy0 := _gpos(q, "Hips").y
		var chest0 := _gpos(q, "Head").y
		_seek(q, "sit", q.anim_player.get_animation("sit").length)
		check(_gpos(q, "Hips").y < hy0 * 0.85, "%s: pinggul turun saat duduk (%.3f -> %.3f)" % [pair[0], hy0, _gpos(q, "Hips").y])
		check(_gpos(q, "Head").y > chest0 * 0.9, "%s: kepala tetap tegak saat duduk" % pair[0])
		var back_paw_y := _gpos(q, "BackLeftUpper").y
		check(back_paw_y > 0.0 and back_paw_y < hy0, "%s: paha belakang menyentuh lantai saat duduk" % pair[0])
		q.free()

	# klip non-loop berhenti di pose akhir
	var m = _make("real_man")
	await _frames(1)
	check(m.play_animation("sit"), "play_animation('sit') berhasil")
	m.anim_player.advance(5.0)
	await _frames(1)
	check(not m.is_animation_playing(), "klip duduk berhenti sendiri di akhir (tidak berulang)")
	m.skeleton.force_update_all_bone_transforms()
	check(Basis(m.skeleton.get_bone_pose_rotation(m.skeleton.find_bone("LeftUpperLeg"))).get_euler().x < -1.2, "pose akhir duduk dipertahankan")
	m.free()


# ------------------------------------------------------------------ data pose

func _test_pose_data() -> void:
	print("[Data pose]")
	var obj = _make("real_man")
	await _frames(1)
	var sk: Skeleton3D = obj.skeleton
	check(RigInfo.rig_of(sk) == "humanoid", "rig humanoid terdeteksi")
	var dog = _make("quad_dog")
	check(RigInfo.rig_of(dog.skeleton) == "quadruped", "rig berkaki empat terdeteksi")
	dog.free()
	var robot = _make("glb_robot_expressive")
	await _frames(2)
	check(RigInfo.rig_of(robot.skeleton) == "", "model GLB impor bukan rig Fati-X (IK/batas sendi dimatikan)")
	robot.free()

	var ua := sk.find_bone("LeftUpperArm")
	var hi := sk.find_bone("Hips")
	sk.set_bone_pose_rotation(ua, Quaternion.from_euler(Vector3(-0.8, 0.2, 0.6)))
	sk.set_bone_pose_position(hi, sk.get_bone_pose_position(hi) + Vector3(0.1, -0.2, 0.05))
	var p := PoseData.capture(sk, "Uji")
	check(PoseData.validate(p) == "", "pose hasil capture valid")
	check((p["bones"] as Dictionary).size() == 22 and p["rig"] == "humanoid", "capture memuat 22 bone dan rig")
	sk.reset_bone_poses()
	check(Basis(sk.get_bone_pose_rotation(ua)).get_euler().is_zero_approx(), "reset mengembalikan pose istirahat")
	var n := PoseData.apply(sk, p)
	check(n == 22, "apply menerapkan 22 bone")
	check(sk.get_bone_pose_rotation(ua).angle_to(Quaternion.from_euler(Vector3(-0.8, 0.2, 0.6))) < 1e-4, "rotasi pulih persis setelah apply")
	check(sk.get_bone_pose_position(hi).distance_to(PoseData.hips_of(p)) < 1e-5, "posisi Hips pulih")

	var ident := PoseData.create("humanoid")
	for b in (p["bones"] as Dictionary):
		PoseData.set_quat(ident, b, Quaternion.IDENTITY)
	var mid := PoseData.lerp_pose(ident, p, 0.5)
	var full := PoseData.quat_of(p, "LeftUpperArm").angle_to(Quaternion.IDENTITY)
	check(absf(PoseData.quat_of(mid, "LeftUpperArm").angle_to(Quaternion.IDENTITY) - full * 0.5) < 1e-3, "lerp pada 0,5 = setengah sudut")
	check(PoseData.max_angle_between(PoseData.lerp_pose(p, p, 0.3), p) < 1e-4, "lerp pose dengan dirinya sendiri tidak berubah")

	var mir := PoseData.mirror(p)
	var back := PoseData.mirror(mir)
	check(PoseData.max_angle_between(back, p) < 1e-4, "cermin dua kali = pose asli")
	var qa := PoseData.quat_of(p, "LeftUpperArm")
	var qb := PoseData.quat_of(mir, "RightUpperArm")
	var ea := Basis(qa).get_euler()
	var eb := Basis(qb).get_euler()
	check(absf(ea.x - eb.x) < 1e-4 and absf(ea.y + eb.y) < 1e-4 and absf(ea.z + eb.z) < 1e-4, "cermin: X sama, Y dan Z berlawanan tanda")
	check(PoseData.hips_of(mir).x == -PoseData.hips_of(p).x, "cermin membalik geser Hips di sumbu X")
	check(RigInfo.mirror_name("LeftHand") == "RightHand" and RigInfo.mirror_name("BackRightPaw") == "BackLeftPaw" and RigInfo.mirror_name("Head") == "Head", "nama cermin bone")

	# cermin secara visual: pergelangan kiri pose asli = pergelangan kanan pose cermin (x dibalik)
	PoseData.apply(sk, p)
	sk.force_update_all_bone_transforms()
	var lh := sk.get_bone_global_pose(sk.find_bone("LeftHand")).origin
	PoseData.apply(sk, mir)
	sk.force_update_all_bone_transforms()
	var rh := sk.get_bone_global_pose(sk.find_bone("RightHand")).origin
	check(absf(lh.x + rh.x) < 0.01 and absf(lh.y - rh.y) < 0.01 and absf(lh.z - rh.z) < 0.01, "tangan hasil cermin berada di posisi cermin (%s vs %s)" % [lh, rh])

	# validasi
	check(PoseData.validate({}) != "", "pose kosong ditolak")
	check(PoseData.validate("x") != "", "bukan objek ditolak")
	var bad := p.duplicate(true)
	bad["version"] = 99
	check(PoseData.validate(bad) != "", "versi tak dikenal ditolak")
	bad = p.duplicate(true)
	bad["bones"]["Head"] = [0, 0, 0]
	check(PoseData.validate(bad) != "", "rotasi dengan 3 komponen ditolak")
	bad = p.duplicate(true)
	bad["bones"]["Head"] = [0, 0, 0, 0]
	check(PoseData.validate(bad) != "", "rotasi nol ditolak")
	bad = p.duplicate(true)
	bad["bones"]["Head"] = [NAN, 0, 0, 1]
	check(PoseData.validate(bad) != "", "NaN ditolak")
	bad = p.duplicate(true)
	bad["bones"]["../../etc"] = [0, 0, 0, 1]
	check(PoseData.validate(bad) != "", "nama bone berisi '/' ditolak")
	bad = p.duplicate(true)
	bad["hips"] = [1e9, 0, 0]
	check(PoseData.validate(bad) != "", "posisi Hips terlalu besar ditolak")
	bad = p.duplicate(true)
	bad["name"] = "x".repeat(200)
	check(PoseData.validate(bad) != "", "nama pose terlalu panjang ditolak")
	check(PoseData.validate(JSON.parse_string(JSON.stringify(p))) == "", "pose lolos pulang-pergi JSON")
	obj.free()


# ------------------------------------------------------------------ batas sendi

func _test_limits() -> void:
	print("[Batas sendi]")
	var deg := func(v: float) -> float: return rad_to_deg(v)
	var knee := JointLimits.clamp_euler("humanoid", "LeftLowerLeg", Vector3(-1.0, 0.5, 0.5))
	check(knee.x == 0.0 and absf(knee.y) < 0.18 and absf(knee.z) < 0.09, "lutut tidak bisa menekuk ke belakang dan hampir tanpa putaran samping")
	check(JointLimits.clamp_euler("humanoid", "RightLowerLeg", Vector3(5.0, 0, 0)).x < deg_to_rad(156.0), "lutut kanan dibatasi tekukan maksimum")
	var lz := JointLimits.limits("humanoid", "LeftUpperArm")
	var rz := JointLimits.limits("humanoid", "RightUpperArm")
	check(is_equal_approx((lz["max"] as Vector3).z, -(rz["min"] as Vector3).z) and is_equal_approx((lz["min"] as Vector3).z, -(rz["max"] as Vector3).z), "batas lengan kanan = cermin lengan kiri")
	check(is_equal_approx((lz["min"] as Vector3).x, (rz["min"] as Vector3).x), "batas X tidak dibalik pada sisi kanan")
	check(JointLimits.has_limits("quadruped", "BackRightLower") and JointLimits.has_limits("quadruped", "Tail2"), "hewan: batas untuk kaki belakang kanan dan ekor")
	check(not JointLimits.has_limits("", "Bone_001") and JointLimits.clamp_euler("", "Bone_001", Vector3(9, 9, 9)) == Vector3(9, 9, 9), "bone tak dikenal tidak dibatasi")
	check(JointLimits.is_within("humanoid", "Head", Vector3(0.1, 0.2, 0.0)) and not JointLimits.is_within("humanoid", "Head", Vector3(2.0, 0.0, 0.0)), "is_within")
	# penguraian euler yang setara
	var q := Quaternion.from_euler(Vector3(-2.6, 0.1, 0.4))
	var e := JointLimits.best_euler("humanoid", "LeftUpperArm", q)
	check(Quaternion.from_euler(e).angle_to(q) < 1e-4, "best_euler tetap merepresentasikan rotasi yang sama")
	check(absf(e.x + 2.6) < 0.01 and absf(e.y - 0.1) < 0.01 and absf(e.z - 0.4) < 0.01, "lengan terangkat >90 derajat: slider tetap (-2.60, 0.10, 0.40) bukan nilai ~180 derajat (%s)" % e)
	var naive := Basis(q).get_euler()
	check(absf(naive.y) > 1.5, "(pembanding) penguraian biasa memang memberi Y ~180 derajat: %.2f" % naive.y)
	for bone in ["Hips", "Spine", "Neck", "LeftUpperLeg", "RightFoot", "LeftLowerArm"]:
		var ok := true
		for i in 30:
			var rnd := Vector3(randf_range(-1.4, 1.4), randf_range(-1.4, 1.4), randf_range(-1.4, 1.4))
			var c := JointLimits.clamp_euler("humanoid", bone, rnd)
			if not JointLimits.is_within("humanoid", bone, c):
				ok = false
		check(ok, "hasil clamp selalu berada dalam batas: %s" % bone)


# ------------------------------------------------------------------ IK

func _bend_dir(sk: Skeleton3D, chain: Array) -> Vector3:
	var a := sk.get_bone_global_pose(sk.find_bone(chain[0])).origin
	var b := sk.get_bone_global_pose(sk.find_bone(chain[1])).origin
	var c := sk.get_bone_global_pose(sk.find_bone(chain[2])).origin
	var ac := (c - a).normalized()
	return ((b - a) - ac * (b - a).dot(ac)).normalized()


func _test_ik() -> void:
	print("[IK dua tulang]")
	var obj = _make("real_man")
	await _frames(1)
	var sk: Skeleton3D = obj.skeleton
	sk.reset_bone_poses()
	sk.force_update_all_bone_transforms()
	var rig := "humanoid"
	for l in RigInfo.limbs(rig):
		var chain: Array = l["chain"]
		var a := sk.get_bone_global_pose(sk.find_bone(chain[0])).origin
		var b0 := sk.get_bone_global_pose(sk.find_bone(chain[1])).origin
		var c0 := sk.get_bone_global_pose(sk.find_bone(chain[2])).origin
		var l1 := a.distance_to(b0)
		var l2 := b0.distance_to(c0)
		# target terjangkau
		var tgt := a + Vector3(0.0, -0.5 * (l1 + l2), 0.55 * (l1 + l2))
		if "Arm" in str(l["id"]):
			tgt = a + Vector3(0.3 if str(l["id"]).begins_with("Left") else -0.3, 0.1, 0.5) * (l1 + l2)
		var foot_rot_before := sk.get_bone_global_pose(sk.find_bone(chain[2])).basis.get_rotation_quaternion()
		var r := TwoBoneIK.solve_limb(sk, chain, tgt, Vector3.ZERO, l["pole"], 0.0, l["keep_end"])
		sk.force_update_all_bone_transforms()
		var b := sk.get_bone_global_pose(sk.find_bone(chain[1])).origin
		var c := sk.get_bone_global_pose(sk.find_bone(chain[2])).origin
		check(r["reached"] and c.distance_to(tgt) < 0.003, "%s: ujung mencapai target (jarak %.4f m)" % [l["id"], c.distance_to(tgt)])
		check(absf(a.distance_to(b) - l1) < 1e-4 and absf(b.distance_to(c) - l2) < 1e-4, "%s: panjang tulang terjaga" % l["id"])
		var bd := _bend_dir(sk, chain)
		var pole: Vector3 = (l["pole"] as Vector3).normalized()
		check(bd.dot(pole) > 0.3, "%s: sendi tengah menekuk ke arah pole (cos %.2f)" % [l["id"], bd.dot(pole)])
		if l["keep_end"]:
			var foot_after := sk.get_bone_global_pose(sk.find_bone(chain[2])).basis.get_rotation_quaternion()
			check(foot_rot_before.angle_to(foot_after) < 0.01, "%s: orientasi telapak kaki dipertahankan" % l["id"])
		# target jauh (tak terjangkau)
		var far := a + (tgt - a).normalized() * (l1 + l2) * 3.0
		var r2 := TwoBoneIK.solve_limb(sk, chain, far, Vector3.ZERO, l["pole"], 0.0, l["keep_end"])
		sk.force_update_all_bone_transforms()
		var c2 := sk.get_bone_global_pose(sk.find_bone(chain[2])).origin
		check(not r2["reached"] and absf(a.distance_to(c2) - (l1 + l2)) < 0.003 * (l1 + l2) + 0.002, "%s: target jauh dijepit ke jangkauan maksimum (%.3f dari %.3f)" % [l["id"], a.distance_to(c2), l1 + l2])
		var dir_err := ((c2 - a).normalized()).dot((far - a).normalized())
		check(dir_err > 0.999, "%s: tungkai lurus menunjuk ke target" % l["id"])
		# target di atas sendi akar & tepat di akar: tidak menghasilkan NaN
		var finite := true
		for tt in [a, a + Vector3(0, 0.001, 0), a + Vector3(0, l1 + l2 - 0.0005, 0), a + (c0 - a) * 0.05]:
			TwoBoneIK.solve_limb(sk, chain, tt, Vector3.ZERO, l["pole"], 0.0, l["keep_end"])
			for ch in chain:
				var q := sk.get_bone_pose_rotation(sk.find_bone(ch))
				if not (is_finite(q.x) and is_finite(q.y) and is_finite(q.z) and is_finite(q.w)) or absf(q.length() - 1.0) > 1e-3:
					finite = false
		check(finite, "%s: kasus tepi (target di akar / terlalu dekat) tanpa NaN" % l["id"])
		sk.reset_bone_poses()
		sk.force_update_all_bone_transforms()

	# bidang tekuk dipertahankan saat target digeser sedikit (tanpa pole eksplisit)
	var chain_a: Array = RigInfo.limb(rig, "RightArm")["chain"]
	var root_a := _gpos(obj, chain_a[0])
	var t1 := root_a + Vector3(-0.15, -0.05, 0.3)
	TwoBoneIK.solve_limb(sk, chain_a, t1, Vector3.ZERO, Vector3(-0.3, 0, -1))
	sk.force_update_all_bone_transforms()
	var bend1 := _bend_dir(sk, chain_a)
	var flips := 0
	var last := bend1
	for i in 12:
		var tt := t1 + Vector3(0.02 * i, 0.03 * i, -0.01 * i)
		TwoBoneIK.solve_limb(sk, chain_a, tt, Vector3.ZERO, Vector3(-0.3, 0, -1))
		sk.force_update_all_bone_transforms()
		var bdn := _bend_dir(sk, chain_a)
		if bdn.dot(last) < 0.7:
			flips += 1
		last = bdn
	check(flips == 0, "menyeret target pelan-pelan tidak membalik arah tekukan siku")
	# swivel memutar sendi tengah mengelilingi sumbu pangkal-target
	var t2 := root_a + Vector3(-0.2, -0.1, 0.35)
	TwoBoneIK.solve_limb(sk, chain_a, t2, Vector3(0, 0, -1), Vector3.ZERO, 0.0)
	sk.force_update_all_bone_transforms()
	var e0 := _gpos(obj, chain_a[1])
	TwoBoneIK.solve_limb(sk, chain_a, t2, Vector3(0, 0, -1), Vector3.ZERO, 0.8)
	sk.force_update_all_bone_transforms()
	var e1 := _gpos(obj, chain_a[1])
	check(e0.distance_to(e1) > 0.03 and _gpos(obj, chain_a[2]).distance_to(t2) < 0.003, "swivel menggeser siku (%.3f m) sambil tangan tetap di target" % e0.distance_to(e1))

	# hewan
	var dog = _make("quad_dog")
	await _frames(1)
	var dsk: Skeleton3D = dog.skeleton
	check(RigInfo.limbs("quadruped").size() == 4, "hewan: 4 anggota gerak IK")
	var ok_dog := true
	for l in RigInfo.limbs("quadruped"):
		var ch: Array = l["chain"]
		var ar := dsk.get_bone_global_pose(dsk.find_bone(ch[0])).origin
		var tg := ar + Vector3(0.0, -0.12, 0.12)
		var rr := TwoBoneIK.solve_limb(dsk, ch, tg, Vector3.ZERO, l["pole"], 0.0, true)
		dsk.force_update_all_bone_transforms()
		var cc := dsk.get_bone_global_pose(dsk.find_bone(ch[2])).origin
		if cc.distance_to(tg) > 0.004 or not rr["applied"]:
			ok_dog = false
	check(ok_dog, "hewan: keempat kaki mencapai target IK")
	dog.free()
	obj.free()


# ------------------------------------------------------------------ penyimpanan pose & klip kustom

func _test_store_and_clips() -> void:
	print("[Penyimpanan pose dan klip kustom]")
	var obj = _make("real_man")
	await _frames(1)
	var sk: Skeleton3D = obj.skeleton
	var ua := sk.find_bone("LeftUpperArm")
	sk.set_bone_pose_rotation(ua, Quaternion.from_euler(Vector3(-0.5, 0.0, 0.9)))
	var pose := PoseData.capture(sk)
	check(PoseStore.list_poses().is_empty(), "awalnya tidak ada pose tersimpan")
	var r := PoseStore.save_pose(pose, "  Pose angkat tangan  ")
	check(r["ok"] and PoseStore.is_valid_id(r["id"]) and str(r["id"]).begins_with("pose_"), "simpan pose baru: %s" % str(r.get("id", r)))
	var id: String = r["id"]
	check(r["name"] == "Pose angkat tangan", "nama dirapikan (spasi dibuang)")
	var l := PoseStore.load_pose(id)
	check(l["ok"] and PoseData.max_angle_between(l["pose"], pose) < 1e-5, "muat ulang pose identik")
	var r2 := PoseStore.save_pose(pose, "Pose kedua")
	check(r2["ok"] and r2["id"] != id and PoseStore.list_poses().size() == 2, "pose kedua tidak menimpa pose pertama")
	var over := PoseStore.save_pose(pose, "Diganti", id)
	check(over["ok"] and over["id"] == id and PoseStore.list_poses().size() == 2 and PoseStore.load_pose(id)["pose"]["name"] == "Diganti", "menimpa hanya bila id eksplisit")
	check(not PoseStore.save_pose(pose, "x", "pose_tidak_ada")["ok"], "menimpa id yang tidak ada ditolak")
	check(not PoseStore.save_pose(pose, "x", "../luar")["ok"], "id berisi '..' ditolak")
	check(not PoseStore.load_pose("../etc/passwd")["ok"] and not PoseStore.load_pose("")["ok"], "memuat id tak valid ditolak")
	check(not PoseStore.delete_pose("../x"), "menghapus id tak valid ditolak")
	var bad := pose.duplicate(true)
	bad["bones"]["Head"] = [0, 0, 0, 0]
	check(not PoseStore.save_pose(bad, "rusak")["ok"] and PoseStore.list_poses().size() == 2, "pose tak valid tidak disimpan")
	check(PoseStore.list_poses("quadruped").is_empty() and PoseStore.list_poses("humanoid").size() == 2, "filter rig pada daftar pose")
	# berkas rusak dilewati dan dilaporkan
	FileUtils.write_text_atomic(PoseStore.pose_dir() + "/pose_rusak.json", "{ bukan json")
	FileUtils.write_text_atomic(PoseStore.pose_dir() + "/pose_kosong.json", "{\"version\":1,\"name\":\"x\",\"bones\":{}}")
	var lst := PoseStore.list_poses()
	check(lst.size() == 2 and PoseStore.scan_errors.size() == 2, "dua berkas rusak dilewati dan dilaporkan: %s" % str(PoseStore.scan_errors))
	check(FileAccess.file_exists(PoseStore.pose_dir() + "/pose_rusak.json"), "berkas rusak tidak dihapus otomatis")
	check(PoseStore.delete_pose(id) and not FileAccess.file_exists("%s/%s.json" % [PoseStore.pose_dir(), id]) and FileAccess.file_exists("%s/%s.json" % [PoseStore.pose_dir(), r2["id"]]), "hapus eksplisit hanya menghapus pose itu")
	check(not PoseStore.delete_pose(id), "hapus dua kali mengembalikan false")
	check(PoseStore.clean_name("x".repeat(200), "d").length() == 60 and PoseStore.clean_name("   ", "Cadangan") == "Cadangan", "nama dipotong 60 karakter / pakai cadangan")

	# ---- klip kunci pose
	var doc := CustomClip.new_keys_doc("humanoid", "Angkat tangan")
	var pa := PoseData.capture(sk)
	sk.set_bone_pose_rotation(ua, Quaternion.from_euler(Vector3(-1.2, 0.0, 0.2)))
	var pb := PoseData.capture(sk)
	sk.set_bone_pose_rotation(ua, Quaternion.from_euler(Vector3(0.3, 0.0, 0.1)))
	var pc := PoseData.capture(sk)
	check(CustomClip.add_key(doc, 1.0, pb) == 0, "kunci pertama (t=1.0) di indeks 0")
	check(CustomClip.add_key(doc, 0.0, pa) == 0 and (doc["keys"] as Array).size() == 2, "kunci t=0 disisipkan di depan (urut menaik)")
	check(CustomClip.add_key(doc, 2.0, pc) == 2, "kunci t=2.0 di indeks 2")
	check(CustomClip.add_key(doc, 1.004, pa) == 1 and (doc["keys"] as Array).size() == 3, "kunci berjarak <0,01 dtk menggantikan kunci yang ada")
	CustomClip.add_key(doc, 1.0, pb)
	check(CustomClip.length_of(doc) == 2.0, "panjang klip = waktu kunci terakhir")
	doc["loop"] = true
	check(is_equal_approx(CustomClip.length_of(doc), 2.5), "loop menambah jeda penutup 0,5 dtk")
	doc["loop"] = false
	check(CustomClip.validate(doc) == "", "dokumen klip valid")
	var anim := CustomClip.bake(doc)
	check(anim != null and anim.loop_mode == Animation.LOOP_NONE and is_equal_approx(anim.length, 2.0), "bake: tidak berulang, panjang 2 dtk")
	check(_anim_rot_at(anim, "LeftUpperArm", 0.0).angle_to(PoseData.quat_of(pa, "LeftUpperArm")) < 1e-3
		and _anim_rot_at(anim, "LeftUpperArm", 1.0).angle_to(PoseData.quat_of(pb, "LeftUpperArm")) < 1e-3
		and _anim_rot_at(anim, "LeftUpperArm", 2.0).angle_to(PoseData.quat_of(pc, "LeftUpperArm")) < 1e-3, "rotasi pada waktu kunci = pose kunci")
	var between := _anim_rot_at(anim, "LeftUpperArm", 0.5)
	check(between.angle_to(PoseData.quat_of(pa, "LeftUpperArm")) > 0.1 and between.angle_to(PoseData.quat_of(pb, "LeftUpperArm")) > 0.1, "di antara dua kunci rotasi terinterpolasi")
	doc["loop"] = true
	var la := CustomClip.bake(doc)
	check(la.loop_mode == Animation.LOOP_LINEAR and _anim_rot_at(la, "LeftUpperArm", la.length).angle_to(PoseData.quat_of(pa, "LeftUpperArm")) < 1e-3, "klip loop kembali ke pose awal di akhir")
	# set_key_time / remove_key
	check(CustomClip.set_key_time(doc, 0, 1.0) == -1, "memindah kunci ke waktu kunci lain ditolak")
	check(CustomClip.set_key_time(doc, 0, 3.0) == 2 and is_equal_approx(float(doc["keys"][0]["t"]), 1.0), "memindah kunci ke t=3 mengurutkan ulang (indeks baru 2)")
	check(CustomClip.remove_key(doc, 2) and (doc["keys"] as Array).size() == 2 and not CustomClip.remove_key(doc, 9), "hapus kunci")
	var d2 := doc.duplicate(true)
	d2["keys"].reverse()
	check(CustomClip.validate(d2) != "", "kunci tak berurutan ditolak")
	d2 = doc.duplicate(true)
	d2["rig"] = "naga"
	check(CustomClip.validate(d2) != "", "rig tak dikenal ditolak")
	d2 = doc.duplicate(true)
	d2["keys"].clear()
	check(CustomClip.validate(d2) != "", "klip tanpa kunci ditolak")
	# simpan / muat / daftar / hapus
	doc["loop"] = false
	var sc := PoseStore.save_clip(doc)
	check(sc["ok"] and str(sc["id"]).begins_with("clip_"), "simpan klip kustom: %s" % str(sc.get("id", sc)))
	var lc := PoseStore.load_clip(sc["id"])
	check(lc["ok"] and lc["clip"]["name"] == "Angkat tangan" and (lc["clip"]["keys"] as Array).size() == 2, "muat klip kustom")
	check(PoseStore.list_clips("humanoid").size() == 1 and PoseStore.list_clips("quadruped").is_empty(), "daftar klip per rig")
	var sc2 := PoseStore.save_clip(doc, sc["id"])
	check(sc2["ok"] and sc2["id"] == sc["id"] and PoseStore.list_clips().size() == 1, "simpan ulang dengan id yang sama memperbarui (tanpa duplikat)")
	check(not PoseStore.save_clip(doc, "clip_tidak_ada")["ok"], "memperbarui klip yang tidak ada ditolak")
	check(PoseStore.delete_clip(sc["id"]) and PoseStore.list_clips().is_empty(), "hapus klip eksplisit")

	# klip dimainkan pada karakter: pose pada waktu kunci
	var holder = _make("real_man")
	await _frames(1)
	holder.anim_player.get_animation_library("").add_animation("uji_kustom", CustomClip.bake(doc))
	check(holder.play_animation("uji_kustom"), "klip kustom bisa dimainkan karakter")
	holder.anim_player.seek(1.0, true)
	holder.skeleton.force_update_all_bone_transforms()
	check(holder.skeleton.get_bone_pose_rotation(holder.skeleton.find_bone("LeftUpperArm")).angle_to(PoseData.quat_of(pb, "LeftUpperArm")) < 1e-3, "karakter berpose kunci kedua pada t=1")
	holder.free()
	obj.free()


# ------------------------------------------------------------------ campuran gerakan

func _test_mixer() -> void:
	print("[Campuran gerakan]")
	var obj = _make("real_man")
	await _frames(1)
	var walk: Animation = obj.anim_player.get_animation("walk")
	var wave: Animation = obj.anim_player.get_animation("wave")
	var idle: Animation = obj.anim_player.get_animation("idle")
	var sit: Animation = obj.anim_player.get_animation("sit")
	check(is_equal_approx(ClipMixer.mix_length(1.0, 2.0), 2.0) and is_equal_approx(ClipMixer.mix_length(1.0, 1.4), 7.0), "mix_length = KPK (1,0 & 2,0 -> 2,0; 1,0 & 1,4 -> 7,0)")
	check(is_equal_approx(ClipMixer.mix_length(3.2, 2.0), 3.2) and is_equal_approx(ClipMixer.mix_length(3.2, 0.7), 3.2), "KPK > 12 dtk jatuh ke klip terpanjang")
	var m := ClipMixer.mix("humanoid", walk, wave, "right_arm")
	check(m != null and is_equal_approx(m.length, 2.0) and m.loop_mode == Animation.LOOP_LINEAR, "jalan + lambai: loop, 2 dtk")
	var arm_err := 0.0
	var leg_err := 0.0
	var other_err := 0.0
	for k in 16:
		var t := 2.0 * float(k) / 16.0
		arm_err = maxf(arm_err, _anim_rot_at(m, "RightLowerArm", t).angle_to(_anim_rot_at(wave, "RightLowerArm", fposmod(t, 2.0))))
		leg_err = maxf(leg_err, _anim_rot_at(m, "LeftUpperLeg", t).angle_to(_anim_rot_at(walk, "LeftUpperLeg", fposmod(t, 1.0))))
		other_err = maxf(other_err, _anim_rot_at(m, "LeftUpperArm", t).angle_to(_anim_rot_at(walk, "LeftUpperArm", fposmod(t, 1.0))))
	check(arm_err < 0.01, "lengan kanan mengikuti gerakan melambai (galat %.4f rad)" % arm_err)
	check(leg_err < 0.01, "kaki mengikuti gerakan berjalan (galat %.4f rad)" % leg_err)
	check(other_err < 0.01, "lengan kiri tetap mengikuti gerakan berjalan (galat %.4f rad)" % other_err)
	check(_anim_rot_at(m, "RightUpperArm", 0.0).angle_to(_anim_rot_at(m, "RightUpperArm", m.length)) < 1e-3, "campuran loop mulus (awal = akhir)")
	var hips_t := m.find_track(NodePath("Skeleton3D:Hips"), Animation.TYPE_POSITION_3D)
	check(hips_t >= 0, "campuran memiliki track posisi Hips")
	check(ClipMixer.mix("humanoid", walk, wave, "tidak_ada") == null and ClipMixer.mix("humanoid", null, wave, "arms") == null, "topeng/klip tak valid -> null")
	check(ClipMixer.mix("quadruped", walk, wave, "right_arm") == null, "topeng humanoid tidak berlaku pada rig hewan")
	var m2 := ClipMixer.mix("humanoid", idle, walk, "legs")
	check(m2 != null and is_equal_approx(m2.length, 3.2), "idle + jalan(kaki): klip terpanjang 3,2 dtk (diregangkan)")
	var st_err := _anim_rot_at(m2, "LeftUpperLeg", m2.length * 0.5).angle_to(_anim_rot_at(walk, "LeftUpperLeg", 0.5))
	check(st_err < 0.02, "klip pendek diregangkan sepanjang klip hasil (galat %.4f rad)" % st_err)
	var m3 := ClipMixer.mix("humanoid", sit, wave, "right_arm")
	check(m3 != null and m3.loop_mode == Animation.LOOP_NONE and m3.length >= sit.length, "klip non-loop dalam campuran -> hasil tidak berulang")
	# dimainkan di karakter dan tangan kanan benar-benar naik sambil kaki berayun
	obj.anim_player.get_animation_library("").add_animation("uji_campur", m)
	obj.play_animation("uji_campur")
	obj.anim_player.seek(0.25, true)
	obj.skeleton.force_update_all_bone_transforms()
	var hand_y := _gpos(obj, "RightHand").y
	var shoulder_y := _gpos(obj, "RightUpperArm").y
	check(hand_y > shoulder_y, "karakter berjalan sambil melambai: tangan kanan di atas bahu")
	obj.free()


# ------------------------------------------------------------------ UI: Mode Pose di editor

func _start_main() -> void:
	if _main != null and is_instance_valid(_main):
		return
	_main = load("res://scenes/main.tscn").instantiate()
	root.add_child(_main)


func _page() -> Control:
	return _main._current


func _go(id: String, args: Dictionary = {}) -> Control:
	_start_main()
	_main.go_to(id, args)
	await _frames(4)
	return _main._current


func _touch(vp: Control, index: int, pos: Vector2, pressed: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = index
	e.position = pos
	e.pressed = pressed
	vp._gui_input(e)


func _drag(vp: Control, index: int, from: Vector2, to: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = index
	e.position = to
	e.relative = to - from
	vp._gui_input(e)


func _marker(gizmo, kind: String, bone: String) -> Dictionary:
	for m in gizmo.markers():
		if m["kind"] == kind and m["bone"] == bone:
			return m
	return {}


func _dead_buttons(node: Node, out: Array) -> void:
	if node is BaseButton and node.is_visible_in_tree():
		var skip := node is OptionButton or node is MenuButton or node is ColorPickerButton
		if not skip:
			var n: int = node.get_signal_connection_list("pressed").size() + node.get_signal_connection_list("toggled").size()
			if n == 0:
				out.append(str(node.get_path()))
	for c in node.get_children():
		_dead_buttons(c, out)


func _test_pose_mode_ui() -> void:
	print("[UI: Mode Pose]")
	FileUtils.remove_dir_recursive(PoseStore.pose_dir())
	FileUtils.remove_dir_recursive(PoseStore.clip_dir())
	var ed: Control = await _go("editor", {"project_name": "Uji Pose", "character_entry": Library.find("real_man")})
	await _frames(3)
	var stage: Node3D = ed._vp.stage
	var ch = stage.selected
	check(ch != null and ch.object_type == "character", "editor memuat karakter terpilih")
	var props: Control = ed._props
	var pbtn: Button = props.find_child("PoseModeButton", true, false)
	check(pbtn != null and pbtn.visible and not pbtn.disabled, "tombol 'Mode Pose' ada di panel properti karakter")
	check(not ed.is_pose_mode(), "awalnya bukan mode pose")
	pbtn.pressed.emit()
	await _frames(3)
	check(ed.is_pose_mode() and ed._pose_panel != null and ed._pose_panel.visible and not props.visible, "masuk Mode Pose: panel pose tampil, panel properti disembunyikan")
	check(ed._vp.tool != null and not ed._vp.selection_enabled, "gizmo terpasang dan seleksi objek dikunci selama Mode Pose")
	var feet_px: Vector2 = ed._vp.world_to_local(ch.global_position)
	var head_px: Vector2 = ed._vp.world_to_local(ch.global_position + Vector3(0.0, float(ch.layout["height"]), 0.0))
	var frac: float = absf(feet_px.y - head_px.y) / ed._vp.size.y
	check(frac > 0.5 and frac < 0.98 and head_px.y > 0.0 and feet_px.y < ed._vp.size.y and head_px.x > 0.0 and head_px.x < ed._vp.size.x, "kamera membingkai karakter saat masuk Mode Pose (tinggi %.0f%% dari viewport)" % (frac * 100.0))
	var sess = ed._pose_session
	var gizmo = ed._pose_gizmo
	check(sess.rig == "humanoid" and sess.supports_ik() and sess.limits_enabled, "sesi: rig humanoid, IK dan batas sendi aktif")
	check(not ch.is_animation_playing(), "animasi dijeda saat masuk Mode Pose")
	var panel = ed._pose_panel
	for t in ["Tab_Sendi", "Tab_IK", "Tab_Pose", "Tab_Gerakan"]:
		check(panel.find_child(t, true, false) != null, "tab %s ada" % t)
	check(ed._pose_panel.position.x > ed._vp.size.x - 2 and ed._pose_panel.size.x >= 320, "landscape: panel pose di kanan (%s)" % str(ed._pose_panel.size))

	# gaya tombol dari tema proyek (bukan tema bawaan Godot) setelah bantalan dikecilkan
	var AppThemeS = load("res://scripts/ui/app_theme.gd")
	var done_btn: Button = panel.find_child("PoseDoneButton", true, false)
	var done_box: StyleBoxFlat = done_btn.get_theme_stylebox("normal") as StyleBoxFlat
	check(done_box != null and done_box.bg_color.is_equal_approx(AppThemeS.ACCENT) and is_equal_approx(done_box.content_margin_left, 8.0), "tombol Selesai tetap berwarna aksen tema dengan bantalan ringkas")
	var tab_ik: Button = panel.find_child("Tab_IK", true, false)
	var tab_box: StyleBoxFlat = tab_ik.get_theme_stylebox("pressed") as StyleBoxFlat
	var tab_sendi: Button = panel.find_child("Tab_Sendi", true, false)
	check(tab_box != null and tab_box.bg_color.is_equal_approx((tab_sendi.get_theme_stylebox("pressed") as StyleBoxFlat).bg_color) and tab_box.corner_radius_top_left > 0, "tab memakai gaya tema (sudut membulat) dan gaya tekan yang sama")

	# --- FK lewat slider
	sess.select_bone("LeftLowerLeg")
	await _frames(1)
	var sx: HSlider = panel.find_child("AxisX", true, false)
	check(is_equal_approx(sx.min_value, 0.0) and sx.max_value >= 155.0, "slider X lutut dibatasi 0..155 derajat (%s..%s)" % [sx.min_value, sx.max_value])
	sx.value = 70.0
	check(absf(sess.get_euler("LeftLowerLeg").x - deg_to_rad(70.0)) < 1e-4, "slider X mengatur rotasi lutut 70 derajat")
	ch.skeleton.force_update_all_bone_transforms()
	var knee_back: Vector3 = sess.set_euler("LeftLowerLeg", Vector3(-1.0, 0, 0))
	check(knee_back.x == 0.0, "lutut tidak bisa ditekuk ke belakang saat batas aktif")
	panel.find_child("LimitsCheck", true, false).button_pressed = false
	var free_e: Vector3 = sess.set_euler("LeftLowerLeg", Vector3(-1.0, 0, 0))
	check(is_equal_approx(free_e.x, -1.0), "batas dimatikan: rotasi bebas")
	panel.find_child("LimitsCheck", true, false).button_pressed = true
	sess.set_euler("LeftLowerLeg", Vector3(0.9, 0, 0))
	# undo / redo
	var before: float = sess.get_euler("LeftLowerLeg").x
	sess.end_gesture()
	sess.set_euler("LeftLowerLeg", Vector3(0.3, 0, 0), "uji_undo")
	check(is_equal_approx(sess.get_euler("LeftLowerLeg").x, 0.3), "set_euler 0.3")
	check(panel.find_child("UndoButton", true, false).disabled == false, "tombol urungkan aktif")
	check(sess.undo() and absf(sess.get_euler("LeftLowerLeg").x - before) < 1e-3, "urungkan mengembalikan nilai sebelumnya (%.2f)" % sess.get_euler("LeftLowerLeg").x)
	check(sess.redo() and is_equal_approx(sess.get_euler("LeftLowerLeg").x, 0.3), "ulangi menerapkan lagi")
	# slider yang digeser berkali-kali = satu langkah urungkan
	sess.end_gesture()
	var n_before: int = sess._undo.size()
	for v in [10.0, 20.0, 30.0, 40.0]:
		sx.value = v
	check(sess._undo.size() == n_before + 1, "menggeser slider beruntun digabung jadi satu langkah urungkan")
	# lengan terangkat > 90 derajat: slider tidak melompat ke nilai aneh
	sess.select_bone("LeftUpperArm")
	await _frames(1)
	sess.set_euler("LeftUpperArm", Vector3(-2.4, 0.1, 0.3))
	check(absf(panel.find_child("AxisX", true, false).value - rad_to_deg(-2.4)) < 1.5 and absf(panel.find_child("AxisY", true, false).value - rad_to_deg(0.1)) < 1.5, "lengan terangkat 137 derajat: slider tetap menunjukkan X=-137, Y=6 (bukan ~180)")
	# mode cermin
	panel.find_child("MirrorCheck", true, false).button_pressed = true
	sess.set_euler("LeftUpperArm", Vector3(-0.5, 0.2, 0.6))
	var re: Vector3 = sess.get_euler("RightUpperArm")
	check(absf(re.x + 0.5) < 1e-3 and absf(re.y + 0.2) < 1e-3 and absf(re.z + 0.6) < 1e-3, "mode cermin: lengan kanan ikut dengan Y dan Z berlawanan tanda")
	panel.find_child("MirrorCheck", true, false).button_pressed = false

	# --- reset
	panel.find_child("ResetBoneButton", true, false).pressed.emit()
	check(sess.get_euler("LeftUpperArm").is_zero_approx(), "Reset sendi ini mengembalikan rotasi nol")
	panel.find_child("ResetAllButton", true, false).pressed.emit()
	check(sess.get_euler("RightUpperArm").is_zero_approx() and sess.hips_offset().is_zero_approx(), "Reset semua mengembalikan seluruh pose istirahat")

	# --- gizmo: penanda dan seret
	var mk: Array = gizmo.markers()
	var kinds := {}
	for m in mk:
		kinds[m["kind"]] = int(kinds.get(m["kind"], 0)) + 1
	check(int(kinds.get("ik", 0)) == 4 and int(kinds.get("hips", 0)) == 1 and int(kinds.get("bone", 0)) >= 14, "gizmo: 4 pegangan IK, 1 pinggul, %d titik tulang" % int(kinds.get("bone", 0)))
	check(_marker(gizmo, "ik", "LeftHand") != {} and _marker(gizmo, "bone", "LeftHand") == {}, "pergelangan tangan hanya punya pegangan IK")
	var vp: Control = ed._vp
	var hand_before: Vector3 = sess.bone_global("LeftHand").origin
	var hm: Dictionary = _marker(gizmo, "ik", "LeftHand")
	var from: Vector2 = hm["local"]
	var to := from + Vector2(-60, -70)
	_touch(vp, 0, from, true)
	check(gizmo.is_dragging() and sess.selected == "LeftHand", "menyentuh pegangan IK menangkap gizmo dan memilih tulang")
	var cam_yaw: float = vp.cam.yaw_deg
	for i in range(1, 7):
		_drag(vp, 0, from.lerp(to, float(i - 1) / 6.0), from.lerp(to, float(i) / 6.0))
	_touch(vp, 0, to, false)
	await _frames(1)
	check(not gizmo.is_dragging() and is_equal_approx(vp.cam.yaw_deg, cam_yaw), "seret gizmo tidak memutar kamera")
	var hand_after: Vector3 = sess.bone_global("LeftHand").origin
	check(hand_before.distance_to(hand_after) > 0.1, "seret pegangan IK memindahkan tangan %.2f m" % hand_before.distance_to(hand_after))
	var hm2: Dictionary = _marker(gizmo, "ik", "LeftHand")
	check((hm2["local"] as Vector2).distance_to(to) < 14.0, "tangan berhenti di bawah jari (selisih %.1f px)" % (hm2["local"] as Vector2).distance_to(to))
	# putar tulang (FK) lewat titik tulang
	sess.reset_all()
	await _frames(1)
	var um: Dictionary = _marker(gizmo, "bone", "LeftUpperArm")
	var ufrom: Vector2 = um["local"]
	var origin_px: Vector2 = vp.world_to_local(ch.skeleton.global_transform * sess.bone_global("LeftUpperArm").origin)
	var uto := origin_px + (ufrom - origin_px).rotated(-1.1)
	_touch(vp, 0, ufrom, true)
	for i in range(1, 6):
		_drag(vp, 0, ufrom, uto)
	_touch(vp, 0, uto, false)
	await _frames(1)
	var seg: Dictionary = sess.segment("LeftUpperArm")
	var a_px: Vector2 = vp.world_to_local(ch.skeleton.global_transform * seg["a"])
	var b_px: Vector2 = vp.world_to_local(ch.skeleton.global_transform * seg["b"])
	var aimed := (b_px - a_px).normalized().dot((uto - a_px).normalized())
	check(aimed > 0.97, "seret titik tulang memutar lengan atas ke arah jari (cos %.3f)" % aimed)
	# seret pinggul
	sess.reset_all()
	await _frames(1)
	var hip: Dictionary = _marker(gizmo, "hips", "Hips")
	var hp0: Vector2 = hip["local"]
	_touch(vp, 0, hp0, true)
	for i in 4:
		_drag(vp, 0, hp0, hp0 + Vector2(0, 60))
	_touch(vp, 0, hp0 + Vector2(0, 60), false)
	check(sess.hips_offset().length() > 0.05, "seret pinggul menggeser badan %s" % str(sess.hips_offset()))
	sess.reset_all()
	# sentuh area kosong: kamera berputar, gizmo tidak menangkap
	var empty := Vector2(30, vp.size.y - 30)
	_touch(vp, 0, empty, true)
	check(not gizmo.is_dragging(), "sentuhan di area kosong tidak menangkap gizmo")
	for i in 5:
		_drag(vp, 0, empty, empty + Vector2(40, 0))
	_touch(vp, 0, empty, false)
	check(not is_equal_approx(vp.cam.yaw_deg, cam_yaw), "geser di area kosong tetap memutar kamera")
	# dua jari membatalkan seretan gizmo
	var hm3: Dictionary = _marker(gizmo, "ik", "RightFoot")
	_touch(vp, 0, hm3["local"], true)
	_touch(vp, 1, Vector2(200, 200), true)
	check(not gizmo.is_dragging(), "jari kedua membatalkan seretan gizmo (beralih ke cubit/pan)")
	_touch(vp, 1, Vector2(200, 200), false)
	_touch(vp, 0, hm3["local"], false)

	# --- IK dari panel
	panel._show_tab(1)
	await _frames(1)
	var pin: CheckButton = panel.find_child("Pin_LeftLeg", true, false)
	check(pin != null and pin.visible, "tab IK: pilihan kunci kaki kiri tampil")
	check(panel.find_child("Pin_FrontLeft", true, false).visible == false, "kunci kaki hewan disembunyikan untuk humanoid")
	var foot0: Vector3 = sess.bone_global("LeftFoot").origin
	pin.button_pressed = true
	panel.find_child("Pin_RightLeg", true, false).button_pressed = true
	check(sess.is_pinned("LeftLeg") and sess.is_pinned("RightLeg"), "kedua kaki dikunci")
	sess.set_hips_offset(Vector3(0.0, -0.18, 0.1))
	ch.skeleton.force_update_all_bone_transforms()
	var foot1: Vector3 = sess.bone_global("LeftFoot").origin
	check(foot0.distance_to(foot1) < 0.004, "kaki terkunci tetap di tempat saat badan turun (geser %.4f m)" % foot0.distance_to(foot1))
	var knee_a: Vector3 = sess.bone_global("LeftLowerLeg").origin
	var hip_y: float = sess.bone_global("Hips").origin.y
	check(hip_y < 0.9 and knee_a.z > sess.bone_global("LeftFoot").origin.z, "badan lebih rendah dan lutut menekuk ke depan")
	var sw: HSlider = panel.find_child("SwivelSlider", true, false)
	panel.find_child("LimbOption", true, false).select(2)
	panel.find_child("LimbOption", true, false).item_selected.emit(2)
	sw.value = 40.0
	ch.skeleton.force_update_all_bone_transforms()
	check(sess.bone_global("LeftLowerLeg").origin.distance_to(knee_a) > 0.01 and sess.bone_global("LeftFoot").origin.distance_to(foot0) < 0.004, "swivel menggeser lutut, kaki tetap")
	pin.button_pressed = false
	panel.find_child("Pin_RightLeg", true, false).button_pressed = false
	sess.set_hips_offset(Vector3.ZERO)
	check(sess.bone_global("LeftFoot").origin.distance_to(foot0) > 0.05 or sess.hips_offset().is_zero_approx(), "tanpa kunci kaki ikut badan")
	sess.reset_all()

	# --- pose tersimpan
	panel._show_tab(2)
	await _frames(1)
	sess.set_euler("RightUpperArm", Vector3(-1.0, 0.0, -0.8))
	(panel.find_child("PoseNameEdit", true, false) as LineEdit).text = "Angkat tangan kanan"
	panel.find_child("SavePoseButton", true, false).pressed.emit()
	await _frames(2)
	check(PoseStore.list_poses("humanoid").size() == 1, "pose tersimpan di penyimpanan")
	var row: Node = panel.find_child("PoseRow_*", true, false)
	check(row != null and (row.get_child(0) as Label).text == "Angkat tangan kanan", "daftar pose menampilkan nama")
	sess.reset_all()
	check(sess.get_euler("RightUpperArm").is_zero_approx(), "pose direset")
	row.find_child("ApplyPose", true, false).pressed.emit()
	check(absf(sess.get_euler("RightUpperArm").x + 1.0) < 1e-3 and absf(sess.get_euler("RightUpperArm").z + 0.8) < 1e-3, "tombol Terapkan memulihkan pose tersimpan")
	var before_mirror: Dictionary = sess.capture()
	panel.find_child("MirrorPoseButton", true, false).pressed.emit()
	check(absf(sess.get_euler("LeftUpperArm").z - 0.8) < 1e-3 and sess.get_euler("RightUpperArm").is_zero_approx(), "Cermin pose menukar kiri-kanan")
	check(PoseData.max_angle_between(PoseData.mirror(sess.capture()), before_mirror) < 1e-3, "cermin dua kali kembali ke asal")
	check(panel._delete_dialog != null and not panel._delete_dialog.visible, "dialog hapus belum muncul")
	row.find_child("DeletePose", true, false).pressed.emit()
	await _frames(2)
	check(panel._delete_dialog.visible and PoseStore.list_poses("humanoid").size() == 1, "hapus pose meminta konfirmasi dan belum menghapus")
	panel._delete_dialog.get_cancel_button().pressed.emit()
	await _frames(1)
	check(PoseStore.list_poses("humanoid").size() == 1, "batal = pose tetap ada")
	row.find_child("DeletePose", true, false).pressed.emit()
	await _frames(2)
	panel._delete_dialog.get_ok_button().pressed.emit()
	await _frames(2)
	check(PoseStore.list_poses("humanoid").is_empty(), "konfirmasi menghapus pose")

	# --- pembuat gerakan kustom
	panel._show_tab(3)
	await _frames(1)
	sess.reset_all()
	panel.find_child("AddKeyButton", true, false).pressed.emit()
	sess.set_euler("LeftUpperArm", Vector3(-1.4, 0.0, 0.3))
	panel.find_child("AddKeyButton", true, false).pressed.emit()
	sess.set_euler("LeftUpperArm", Vector3(0.4, 0.0, 0.5))
	panel.find_child("AddKeyButton", true, false).pressed.emit()
	await _frames(2)
	check((panel._clip_doc["keys"] as Array).size() == 3 and is_equal_approx(float(panel._clip_doc["keys"][2]["t"]), 1.0), "tiga kunci pada 0, 0,5, 1,0 dtk")
	check(panel.find_children("KeyRow_*", "HBoxContainer", true, false).size() == 3, "daftar kunci menampilkan 3 baris")
	panel.find_child("KeyRow_1", true, false).find_child("SeeKey", true, false).pressed.emit()
	check(absf(sess.get_euler("LeftUpperArm").x + 1.4) < 1e-3, "tombol Lihat menerapkan pose kunci kedua")
	sess.set_euler("LeftUpperArm", Vector3(-1.0, 0.0, 0.3))
	panel.find_child("KeyRow_1", true, false).find_child("UpdateKey", true, false).pressed.emit()
	check(absf(PoseData.quat_of(panel._clip_doc["keys"][1]["pose"], "LeftUpperArm").angle_to(Quaternion.from_euler(Vector3(-1.0, 0.0, 0.3)))) < 1e-4, "tombol Ganti memperbarui kunci dengan pose sekarang")
	panel.find_child("KeyRow_2", true, false).find_child("DeleteKey", true, false).pressed.emit()
	await _frames(1)
	check((panel._clip_doc["keys"] as Array).size() == 2, "hapus kunci ketiga")
	(panel.find_child("ClipLoopCheck", true, false) as CheckButton).button_pressed = true
	panel.find_child("PreviewClipButton", true, false).pressed.emit()
	await _frames(2)
	check(panel.is_previewing() and ch.is_animation_playing() and ch.current_animation == "_preview" and not gizmo.enabled, "pratinjau memutar klip dan menyembunyikan gizmo")
	check(not ch.animation_names().has("_preview"), "klip pratinjau internal tidak muncul di daftar animasi")
	ch.anim_player.advance(0.5)
	panel.find_child("StopPreviewButton", true, false).pressed.emit()
	await _frames(2)
	check(not panel.is_previewing() and gizmo.enabled and not ch.is_animation_playing(), "berhenti: gizmo kembali, animasi berhenti")
	check(absf(sess.get_euler("LeftUpperArm").x + 1.0) < 1e-3, "pose sebelum pratinjau dipulihkan")
	(panel.find_child("ClipNameEdit", true, false) as LineEdit).text = "Angkat dan turun"
	check(PoseStore.list_clips().is_empty(), "belum ada klip tersimpan")
	panel.find_child("SaveClipButton", true, false).pressed.emit()
	await _frames(2)
	var saved: Array = PoseStore.list_clips("humanoid")
	check(saved.size() == 1 and saved[0]["name"] == "Angkat dan turun" and saved[0]["loop"] == true, "gerakan kustom tersimpan (loop)")
	var cid: String = saved[0]["id"]
	check(ch.animation_names().has(cid) and ch.animation_label(cid) == "Angkat dan turun", "klip kustom muncul di daftar animasi karakter dengan namanya")
	check(ch.anim_player.get_animation(cid).loop_mode == Animation.LOOP_LINEAR and props._anim_opt.item_count == 12, "klip kustom berulang; daftar properti menjadi 12 item (%d)" % props._anim_opt.item_count)
	panel.find_child("SaveClipButton", true, false).pressed.emit()
	await _frames(1)
	check(PoseStore.list_clips().size() == 1, "menyimpan ulang memperbarui klip yang sama (tanpa duplikat)")
	var dead: Array = []
	_dead_buttons(panel, dead)
	for ti in [0, 1, 2]:
		panel._show_tab(ti)
		_dead_buttons(panel, dead)
	check(dead.is_empty(), "tanpa tombol mati di panel pose %s" % str(dead))

	# --- portrait
	root.size = Vector2i(540, 960)
	await _frames(6)
	var bw: float = ed._body.size.x
	var bh: float = ed._body.size.y
	check(ed._pose_panel.position.y > ed._vp.size.y - 2 and ed._pose_panel.size.x >= bw - 2 and ed._pose_panel.size.y >= 240 and ed._pose_panel.position.y + ed._pose_panel.size.y <= bh + 1, "portrait: panel pose jadi lembar bawah (%s di %sx%s)" % [str(ed._pose_panel.size), bw, bh])
	check(ed._vp.size.y >= 250, "portrait: viewport masih cukup tinggi (%.0f)" % ed._vp.size.y)
	root.size = Vector2i(1280, 720)
	await _frames(6)

	# --- ukuran ponsel sungguhan (satuan UI): portrait 360x780 dan landscape 889x400 (2400x1080 @2.7)
	for sz in [Vector2i(360, 780), Vector2i(889, 400)]:
		root.size = sz
		await _frames(6)
		var pp: Control = ed._pose_panel
		var fit := true
		var worst := 0.0
		for ti in 4:
			pp._show_tab(ti)
			await _frames(2)
			var mw: float = pp.get_combined_minimum_size().x
			worst = maxf(worst, mw)
			if mw > pp.size.x + 0.5:
				fit = false
		check(fit, "ponsel %s: keempat tab panel pose muat di lebar panel (terlebar %.0f <= %.0f)" % [str(sz), worst, pp.size.x])
		check(pp.position.x >= -0.5 and pp.position.x + pp.size.x <= ed._body.size.x + 0.5, "ponsel %s: panel pose tidak keluar layar (x=%.0f..%.0f dari %.0f)" % [str(sz), pp.position.x, pp.position.x + pp.size.x, ed._body.size.x])
		for bn in ["PoseDoneButton", "UndoButton", "RedoButton"]:
			var bt: Control = pp.find_child(bn, true, false)
			var r: Rect2 = bt.get_global_rect()
			check(bt.is_visible_in_tree() and r.end.x <= float(sz.x) + 0.5 and r.size.x >= 40.0, "ponsel %s: tombol %s terlihat penuh (%s)" % [str(sz), bn, str(r)])
		pp._show_tab(0)
	root.size = Vector2i(1280, 720)
	await _frames(6)

	# --- keluar
	var final_pose: Dictionary = sess.capture()
	panel.find_child("PoseDoneButton", true, false).pressed.emit()
	await _frames(3)
	check(not ed.is_pose_mode() and ed._vp.tool == null and ed._vp.selection_enabled and ed._pose_panel == null, "Selesai: keluar Mode Pose, gizmo dilepas, seleksi aktif lagi")
	check(props.visible and stage.objects.has(ch) and stage.selected == ch, "panel properti kembali dan karakter tetap terpilih")
	check(PoseData.max_angle_between(PoseData.capture(ch.skeleton), final_pose) < 1e-3, "pose hasil suntingan tetap ada di adegan setelah keluar")
	# pemilihan klip kustom dari properti
	var idx := -1
	for i in props._anim_opt.item_count:
		if props._anim_opt.get_item_text(i) == "Angkat dan turun":
			idx = i
	props._anim_opt.item_selected.emit(idx)
	check(ch.current_animation == cid and ch.is_animation_playing(), "klip kustom bisa dimainkan dari daftar animasi properti")
	# keluar lewat tombol kembali
	ch.stop_animation()
	check(ed.enter_pose_mode(), "masuk Mode Pose lagi")
	check(ed.on_back_requested() and not ed.is_pose_mode() and _main.current_page_id() == "editor", "tombol kembali keluar dari Mode Pose lebih dulu (tidak keluar editor)")
	# menghapus karakter saat mode pose
	check(ed.enter_pose_mode(), "masuk Mode Pose untuk uji penghapusan")
	stage.delete_selected()
	await _frames(2)
	check(not ed.is_pose_mode(), "menghapus karakter otomatis keluar dari Mode Pose")
	# model GLB impor: FK saja
	var rb: Dictionary = Library.find("glb_robot_expressive")
	check(ed.add_character_entry(rb), "menambahkan robot GLB")
	await _frames(2)
	check(ed.enter_pose_mode(), "Mode Pose untuk model GLB")
	check(not ed._pose_session.supports_ik() and not ed._pose_session.limits_enabled, "GLB: IK dan batas sendi dimatikan")
	ed._pose_panel._show_tab(1)
	check((ed._pose_panel.find_child("IkNote", true, false) as Label).text.contains("FK saja"), "GLB: catatan 'FK saja' tampil di tab IK")
	var rs: HSlider = ed._pose_panel.find_child("AxisX", true, false)
	var rbone: String = ed._pose_session.selected
	var q0: Quaternion = ed._pose_char.skeleton.get_bone_pose_rotation(ed._pose_char.skeleton.find_bone(rbone))
	rs.value = 40.0
	var q1: Quaternion = ed._pose_char.skeleton.get_bone_pose_rotation(ed._pose_char.skeleton.find_bone(rbone))
	check(q0.angle_to(q1) > 0.3, "GLB: FK lewat slider mengubah rotasi tulang '%s'" % rbone)
	ed.exit_pose_mode()
	await _frames(1)
	var dead3: Array = []
	_dead_buttons(ed, dead3)
	check(dead3.is_empty(), "tanpa tombol mati di editor setelah Mode Pose %s" % str(dead3))


# ------------------------------------------------------------------ halaman Animation Library

func _pick_option(opt: OptionButton, text_part: String, exact: bool = false) -> bool:
	for i in opt.item_count:
		var tx := opt.get_item_text(i)
		if (tx == text_part) if exact else tx.contains(text_part):
			opt.select(i)
			opt.item_selected.emit(i)
			return true
	return false


func _max_pose_diff(obj, anim: Animation, t: float, bones: Array) -> float:
	var worst := 0.0
	for b in bones:
		var q: Quaternion = obj.skeleton.get_bone_pose_rotation(obj.skeleton.find_bone(b))
		worst = maxf(worst, q.angle_to(_anim_rot_at(anim, b, t)))
	return worst


func _test_animations_page() -> void:
	print("[UI: Animation Library]")
	root.size = Vector2i(1280, 720)
	FileUtils.remove_dir_recursive(PoseStore.pose_dir())
	FileUtils.remove_dir_recursive(PoseStore.clip_dir())
	# klip kustom contoh (dua kunci, lengan kanan terangkat)
	var seed = _make("real_man")
	await _frames(1)
	var ssk: Skeleton3D = seed.skeleton
	var p0: Dictionary = PoseData.capture(ssk)
	ssk.set_bone_pose_rotation(ssk.find_bone("RightUpperArm"), Quaternion.from_euler(Vector3(0, 0, -1.2)))
	var p1: Dictionary = PoseData.capture(ssk)
	seed.queue_free()
	var kdoc: Dictionary = CustomClip.new_keys_doc("humanoid", "Tes angkat")
	CustomClip.add_key(kdoc, 0.0, p0)
	CustomClip.add_key(kdoc, 1.0, p1)
	kdoc["loop"] = true
	var ksave: Dictionary = PoseStore.save_clip(kdoc)
	check(ksave["ok"], "menyiapkan klip kustom contoh")
	var kid: String = ksave["id"]

	# --- Home -> halaman asli
	var home: Control = await _go("home")
	var badge_ok := false
	for l in home.find_children("*", "Label", true, false):
		if (l as Label).text.contains("Stage 3"):
			badge_ok = true
	check(badge_ok, "Home menampilkan lencana 'Stage 3'")
	var tile: Node = home.find_child("Tile_animations", true, false)
	check(tile != null, "tile Animation Library ada")
	(tile.get_node("Hit") as Button).pressed.emit()
	await _frames(6)
	check(_main.current_page_id() == "animations", "ketuk tile membuka halaman 'animations'")
	var pg: Control = _page()
	check(pg.has_method("play") and pg.preview_object != null, "halaman Animation Library asli (bukan placeholder)")
	var obj = pg.preview_object
	var ap: AnimationPlayer = obj.anim_player
	check(obj.entry["id"] == "real_man" and obj.rig_name() == "humanoid", "karakter pratinjau awal: real_man (humanoid)")

	# --- daftar karakter dan klip
	var copt: OptionButton = pg.find_child("CharacterOption", true, false)
	check(copt != null and copt.item_count >= 8, "daftar karakter pratinjau memuat karakter bawaan (%d)" % copt.item_count)
	var has_glb := false
	for i in copt.item_count:
		if copt.get_item_text(i).contains("Robot Expressive") or copt.get_item_text(i).contains("Expressive"):
			has_glb = true
	check(not has_glb, "model GLB impor tidak ditawarkan (tidak memakai klip pustaka)")
	var ids_h: Array = BasicAnimations.clip_ids_for("humanoid")
	var buttons: Array = pg.find_children("Clip_*", "Button", true, false)
	check(buttons.size() == ids_h.size() + 1, "humanoid: %d tombol gerakan bawaan + 1 kustom (ada %d)" % [ids_h.size(), buttons.size()])
	check(obj.current_animation == "idle" and ap.is_playing(), "pratinjau langsung memutar 'idle'")
	var bad: Array = []
	for id in ids_h:
		var b: Button = pg.find_child("Clip_%s" % id, true, false)
		if b == null:
			bad.append(id + " (tombol tidak ada)")
			continue
		b.pressed.emit()
		await _frames(2)
		if obj.current_animation != id or not ap.is_playing() or not b.button_pressed:
			bad.append(id)
	check(bad.is_empty(), "setiap tombol gerakan memutar klipnya %s" % str(bad))
	check(pg.find_child("Clip_idle", true, false).button_pressed == false and pg.find_child("Clip_talk", true, false).button_pressed, "hanya tombol gerakan aktif yang ditandai")

	# --- kontrol pemutaran
	pg.find_child("Clip_walk", true, false).pressed.emit()
	await _frames(3)
	var pause: CheckButton = pg.find_child("PauseCheck", true, false)
	pause.button_pressed = true
	var pos0: float = ap.current_animation_position
	await _frames(4)
	check(not ap.is_playing() and is_equal_approx(ap.current_animation_position, pos0), "Jeda menghentikan pemutaran di posisi yang sama")
	pause.button_pressed = false
	await _frames(3)
	check(ap.is_playing() and obj.current_animation == "walk", "melepas Jeda melanjutkan klip yang sama")
	var spd: HSlider = pg.find_child("SpeedSlider", true, false)
	spd.value = 1.5
	check(is_equal_approx(ap.speed_scale, 1.5), "slider kecepatan mengatur speed_scale (%.2f)" % ap.speed_scale)
	pg.find_child("Clip_run", true, false).pressed.emit()
	await _frames(2)
	check(is_equal_approx(ap.speed_scale, 1.5), "kecepatan dipertahankan saat berpindah gerakan")
	spd.value = 1.0
	var scrub: HSlider = pg.find_child("ScrubSlider", true, false)
	await _frames(2)
	check(is_equal_approx(scrub.max_value, ap.get_animation("run").length), "slider waktu mengikuti durasi klip (%.2f)" % scrub.max_value)
	scrub.value = 0.35
	await _frames(2)
	check(pause.button_pressed and not ap.is_playing() and absf(ap.current_animation_position - 0.35) < 0.02, "geser waktu menjeda dan melompat ke 0,35 dtk (%.3f)" % ap.current_animation_position)
	pause.button_pressed = false
	await _frames(2)
	# loop
	pg.find_child("Clip_sit", true, false).pressed.emit()
	await _frames(2)
	var loop: CheckButton = pg.find_child("LoopCheck", true, false)
	check(not loop.button_pressed and not obj.is_clip_looping("sit"), "'sit' bukan loop; kotak Ulangi tidak tercentang")
	loop.button_pressed = true
	check(obj.is_clip_looping("sit"), "mencentang Ulangi membuat 'sit' berulang")
	loop.button_pressed = false
	check(not obj.is_clip_looping("sit"), "melepas centang mengembalikan 'sit' tidak berulang")
	scrub.value = ap.get_animation("sit").length
	await _frames(3)
	check(absf(ap.current_animation_position - ap.get_animation("sit").length) < 0.05, "klip non-loop bisa digeser sampai akhir")

	# --- blend
	var bl: HSlider = pg.find_child("BlendSlider", true, false)
	var probe := ["LeftUpperLeg", "RightUpperLeg", "LeftLowerLeg", "LeftUpperArm", "RightUpperArm", "Spine"]
	bl.value = 0.0
	check(is_equal_approx(obj.blend_time, 0.0), "slider blend mengatur blend_time karakter")
	pg.find_child("Clip_walk", true, false).pressed.emit()
	await _frames(8)
	var run_anim: Animation = ap.get_animation("run")
	pg.find_child("Clip_run", true, false).pressed.emit()
	await _frames(1)
	var d_cut: float = _max_pose_diff(obj, run_anim, ap.current_animation_position, probe)
	bl.value = 1.0
	check(is_equal_approx(obj.blend_time, 1.0), "blend_time = 1,0")
	pg.find_child("Clip_walk", true, false).pressed.emit()
	await _frames(8)
	pg.find_child("Clip_run", true, false).pressed.emit()
	await _frames(1)
	var d_blend: float = _max_pose_diff(obj, run_anim, ap.current_animation_position, probe)
	check(d_cut < 0.08, "blend 0: pose langsung sama dengan klip tujuan (selisih %.3f rad)" % d_cut)
	check(d_blend > d_cut + 0.05, "blend 1,0: pose masih bercampur dengan gerakan sebelumnya (selisih %.3f rad > %.3f)" % [d_blend, d_cut])
	await _frames(1)
	bl.value = 0.25

	# --- klip kustom: daftar, putar, hapus dengan konfirmasi
	var row: Node = pg.find_child("CustomRow_%s" % kid, true, false)
	check(row != null and (row.find_child("Clip_%s" % kid, true, false) as Button).text == "Tes angkat", "klip kustom tersimpan muncul di daftar dengan namanya")
	check(obj.animation_names().has(kid), "klip kustom ada di animation player karakter pratinjau")
	(row.find_child("Clip_%s" % kid, true, false) as Button).pressed.emit()
	await _frames(3)
	check(obj.current_animation == kid and ap.is_playing() and loop.button_pressed, "klip kustom bisa diputar dan berstatus loop")
	var kclip: Animation = ap.get_animation(kid)
	var ka: float = _anim_rot_at(kclip, "RightUpperArm", 0.0).angle_to(_anim_rot_at(kclip, "RightUpperArm", 1.0))
	check(is_equal_approx(kclip.length, 1.0 + CustomClip.DEFAULT_LOOP_GAP) and ka > 1.0, "klip kustom: lengan kanan terangkat ~1,2 rad antara kunci (%.2f), panjang %.2f dtk" % [ka, kclip.length])
	var dlg: ConfirmationDialog = pg._confirm_delete
	(row.find_child("DeleteClip", true, false) as Button).pressed.emit()
	await _frames(2)
	check(dlg.visible and dlg.dialog_text.contains("Tes angkat") and PoseStore.list_clips("humanoid").size() == 1, "Hapus meminta konfirmasi dan belum menghapus apa pun")
	dlg.get_cancel_button().pressed.emit()
	await _frames(2)
	check(not dlg.visible and PoseStore.list_clips("humanoid").size() == 1 and obj.animation_names().has(kid), "Batal: klip tetap ada")

	# --- campuran gerakan
	var mix_a: OptionButton = pg.find_child("MixBase", true, false)
	var mix_b: OptionButton = pg.find_child("MixOverlay", true, false)
	var mix_m: OptionButton = pg.find_child("MixMask", true, false)
	check(_pick_option(mix_a, "Berjalan", true) and _pick_option(mix_b, "Melambai", true) and _pick_option(mix_m, "Lengan kanan", true), "memilih campuran: Berjalan + Melambai di lengan kanan")
	check(mix_a.item_count == obj.animation_names().size() and mix_m.item_count == RigInfo.masks("humanoid").size(), "pilihan campuran memuat semua klip dan semua bagian tubuh (%d, %d)" % [mix_a.item_count, mix_m.item_count])
	pg.find_child("MixPreviewButton", true, false).pressed.emit()
	await _frames(3)
	check(obj.current_animation == "_mix_preview" and ap.is_playing(), "pratinjau campuran diputar")
	check(not obj.animation_names().has("_mix_preview"), "klip pratinjau tidak muncul di daftar animasi karakter")
	var mixed: Animation = ap.get_animation("_mix_preview")
	var walk: Animation = ap.get_animation("walk")
	var wave: Animation = ap.get_animation("wave")
	var lleg_diff: float = _anim_rot_at(mixed, "LeftUpperLeg", 0.4).angle_to(_anim_rot_at(walk, "LeftUpperLeg", 0.4))
	var rarm_diff: float = _anim_rot_at(mixed, "RightUpperArm", 0.4).angle_to(_anim_rot_at(wave, "RightUpperArm", 0.4))
	check(lleg_diff < 0.02 and rarm_diff < 0.02, "campuran: kaki dari 'Berjalan', lengan kanan dari 'Melambai' (%.3f, %.3f)" % [lleg_diff, rarm_diff])
	var mstat: Label = pg.find_child("MixStatus", true, false)
	check(mstat.text.contains("Pratinjau campuran"), "status campuran informatif: %s" % mstat.text)
	# dua gerakan sama ditolak
	var keep_b := mix_b.selected
	_pick_option(mix_b, "Berjalan", true)
	pg.find_child("MixSaveButton", true, false).pressed.emit()
	await _frames(2)
	check(mstat.text.contains("berbeda") and PoseStore.list_clips("humanoid").size() == 1, "gerakan sama tidak bisa disimpan sebagai campuran")
	mix_b.select(keep_b)
	# simpan dengan nama kosong -> nama otomatis
	pg.find_child("MixSaveButton", true, false).pressed.emit()
	await _frames(3)
	var clips_after: Array = PoseStore.list_clips("humanoid")
	check(clips_after.size() == 2, "campuran tersimpan ke penyimpanan (%d klip)" % clips_after.size())
	var mix_id := ""
	for c in clips_after:
		if c["id"] != kid:
			mix_id = c["id"]
	var mdoc: Dictionary = PoseStore.load_clip(mix_id)["clip"]
	check(mdoc["kind"] == "mix" and mdoc["a"] == "walk" and mdoc["b"] == "wave" and mdoc["mask"] == "right_arm" and mdoc["name"] == "Berjalan + Melambai", "dokumen campuran: walk + wave @ right_arm, nama otomatis '%s'" % str(mdoc.get("name")))
	check(obj.animation_names().has(mix_id) and obj.current_animation == mix_id and ap.is_playing(), "campuran langsung muncul di daftar dan diputar")
	check(pg.find_child("CustomRow_%s" % mix_id, true, false) != null, "baris campuran muncul di 'Gerakan kustom saya'")
	# campuran dengan nama sendiri dan campuran dari campuran
	(pg.find_child("MixNameEdit", true, false) as LineEdit).text = "Campuran dua"
	_pick_option(mix_a, "Berjalan + Melambai", true)
	_pick_option(mix_b, "Berlari", true)
	pg.find_child("MixSaveButton", true, false).pressed.emit()
	await _frames(3)
	check(PoseStore.list_clips("humanoid").size() == 3, "campuran dari campuran dapat disimpan")
	# muat ulang di karakter baru: semua campuran terselesaikan
	var fresh = _make("real_man")
	await _frames(1)
	check(fresh.load_custom_clips() == 3 and fresh.animation_names().size() == 13, "karakter baru memuat 1 klip kunci + 2 campuran (%d klip)" % fresh.animation_names().size())
	fresh.queue_free()

	# --- hapus klip kustom (konfirmasi)
	var two_id := ""
	for c in PoseStore.list_clips("humanoid"):
		if c["name"] == "Campuran dua":
			two_id = c["id"]
	var del_row: Node = pg.find_child("CustomRow_%s" % two_id, true, false)
	(del_row.find_child("DeleteClip", true, false) as Button).pressed.emit()
	await _frames(2)
	dlg.get_ok_button().pressed.emit()
	await _frames(3)
	check(PoseStore.list_clips("humanoid").size() == 2 and not obj.animation_names().has(two_id) and pg.find_child("CustomRow_%s" % two_id, true, false) == null, "konfirmasi Hapus: klip hilang dari penyimpanan, daftar, dan pemutar")
	check(not FileAccess.file_exists("%s/%s.json" % [PoseStore.clip_dir(), two_id]) and FileAccess.file_exists("%s/%s.json" % [PoseStore.clip_dir(), kid]), "hanya berkas klip itu yang dihapus")
	check(obj.current_animation != "" and ap.is_playing(), "pemutaran tetap berjalan setelah hapus")

	# --- hewan berkaki empat
	check(_pick_option(copt, "Anjing"), "memilih Anjing")
	await _frames(5)
	obj = pg.preview_object
	ap = obj.anim_player
	check(obj.rig_name() == "quadruped" and obj.entry["id"] == "quad_dog", "pratinjau berganti ke anjing (quadruped)")
	var ids_q: Array = BasicAnimations.clip_ids_for("quadruped")
	var qb: Array = pg.find_children("Clip_*", "Button", true, false)
	check(qb.size() == ids_q.size() and ids_q.size() == 7, "anjing: 7 tombol gerakan, tanpa klip kustom manusia (%d)" % qb.size())
	check(pg.find_child("Clip_dance", true, false) == null and pg.find_child("Clip_wave", true, false) == null and pg.find_child("Clip_talk", true, false) == null, "gerakan khusus humanoid disembunyikan untuk hewan")
	check((pg.find_child("RigNote", true, false) as Label).text.contains("hewan"), "catatan rig menyebut hewan")
	var qbad: Array = []
	for id in ids_q:
		pg.find_child("Clip_%s" % id, true, false).pressed.emit()
		await _frames(2)
		if obj.current_animation != id or not ap.is_playing():
			qbad.append(id)
	check(qbad.is_empty(), "semua gerakan anjing bisa diputar %s" % str(qbad))
	mix_m = pg.find_child("MixMask", true, false)
	check(mix_m.item_count == RigInfo.masks("quadruped").size() and _pick_option(mix_m, "Kepala dan ekor", true), "pilihan bagian tubuh anjing sesuai rig (%d)" % mix_m.item_count)
	mix_a = pg.find_child("MixBase", true, false)
	mix_b = pg.find_child("MixOverlay", true, false)
	_pick_option(mix_a, "Berjalan", true)
	_pick_option(mix_b, "Duduk", true)
	pg.find_child("MixPreviewButton", true, false).pressed.emit()
	await _frames(3)
	check(obj.current_animation == "_mix_preview", "campuran anjing: pratinjau diputar")
	(pg.find_child("MixNameEdit", true, false) as LineEdit).text = "Anjing campur"
	pg.find_child("MixSaveButton", true, false).pressed.emit()
	await _frames(3)
	check(PoseStore.list_clips("quadruped").size() == 1 and PoseStore.list_clips("humanoid").size() == 2, "campuran anjing tersimpan hanya untuk rig quadruped")

	# --- kartun humanoid lain + kembali ke manusia
	check(_pick_option(copt, "Kartun Pria"), "memilih karakter kartun")
	await _frames(5)
	check(pg.preview_object.rig_name() == "humanoid" and pg.find_children("Clip_*", "Button", true, false).size() == 10 + 2, "karakter humanoid lain: 10 gerakan + 2 klip kustom (%d)" % pg.find_children("Clip_*", "Button", true, false).size())

	# --- tata letak landscape dan portrait
	var body: BoxContainer = pg.find_child("Body", true, false)
	var pv: Control = pg.find_child("PreviewPanel", true, false)
	var cs: Control = pg.find_child("ControlsScroll", true, false)
	check(not body.vertical and cs.position.x >= pv.position.x + pv.size.x - 2 and pv.size.x > 300 and cs.size.x > 300, "landscape: pratinjau kiri, kontrol kanan (%s | %s)" % [str(pv.size), str(cs.size)])
	root.size = Vector2i(540, 960)
	await _frames(6)
	check(body.vertical and cs.position.y >= pv.position.y + pv.size.y - 2 and pv.size.y >= 220 and cs.size.y >= 250 and cs.size.x >= body.size.x - 2, "portrait: pratinjau di atas, kontrol di bawah (%s | %s)" % [str(pv.size), str(cs.size)])
	var vp_aspect: float = pv.size.x / pv.size.y
	check(vp_aspect > 0.4 and pv.size.x >= 400, "portrait: pratinjau tidak gepeng (%s)" % str(pv.size))
	var dead: Array = []
	_dead_buttons(pg, dead)
	check(dead.is_empty(), "tanpa tombol mati di Animation Library %s" % str(dead))
	for sz in [Vector2i(360, 780), Vector2i(889, 400)]:
		root.size = sz
		await _frames(6)
		var sw: float = pg._shell.get_combined_minimum_size().x
		check(sw <= float(sz.x) + 0.5, "ponsel %s: halaman Animation Library muat di layar (butuh %.0f)" % [str(sz), sw])
		check(pg._controls.get_combined_minimum_size().x <= pg._scroll.size.x + 0.5, "ponsel %s: kartu kontrol muat di lebar daftar gulir (%.0f <= %.0f)" % [str(sz), pg._controls.get_combined_minimum_size().x, pg._scroll.size.x])
		check(pv.size.x >= 200 and pv.size.y >= 150, "ponsel %s: pratinjau tetap cukup besar (%s)" % [str(sz), str(pv.size)])
	root.size = Vector2i(1280, 720)
	await _frames(6)

	# --- gunakan di editor
	check(_pick_option(copt, "Pria Dewasa"), "kembali memilih karakter realistis")
	await _frames(5)
	pg.find_child("Clip_dance", true, false).pressed.emit()
	await _frames(2)
	var chosen_entry: Dictionary = pg.entry
	(pg.find_child("UseInEditorButton", true, false) as Button).pressed.emit()
	await _frames(8)
	check(_main.current_page_id() == "editor", "'Gunakan di editor 3D' membuka editor")
	var ed: Control = _page()
	var och = ed._vp.stage.selected
	check(och != null and och.object_type == "character" and och.entry["id"] == chosen_entry["id"], "editor memuat karakter yang sama")
	check(och.current_animation == "dance" and och.is_animation_playing(), "editor langsung memutar gerakan 'dance'")
	check(och.animation_names().has(kid) and och.animation_label(kid) == "Tes angkat", "klip kustom ikut tersedia di karakter editor")
	var found_custom := false
	for i in ed._props._anim_opt.item_count:
		if ed._props._anim_opt.get_item_text(i) == "Tes angkat":
			found_custom = true
	check(found_custom, "klip kustom muncul di daftar animasi panel properti editor")
	# kembali dari halaman: tombol kembali ke Home
	_main.go_to("animations")
	await _frames(5)
	pg = _page()
	var back_ok: bool = pg.on_back_requested()
	await _frames(3)
	check(back_ok, "tombol kembali diproses")
	check(_main.current_page_id() == "home", "kembali dari Animation Library menuju Home")
