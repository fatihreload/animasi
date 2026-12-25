extends RefCounted
## Gizmo editor pose (Stage 3), digambar sebagai overlay 2D di atas viewport 3D.
##   - Titik biru di tengah tiap tulang: seret = putar tulang itu (FK) agar mengarah ke jari.
##   - Belah ketupat oranye di pergelangan tangan/kaki: seret = IK (tangan/kaki mengikuti jari; merah = dikunci).
##   - Kotak hijau di pinggul: seret = geser badan (anggota gerak yang dikunci IK tetap di tempatnya).
## Antarmuka alat ViewportPanel: try_grab / drag_to / release / draw_overlay.

signal redraw_requested

const GRAB_RADIUS := 30.0
const BONE_COLOR := Color(0.55, 0.7, 1.0, 0.85)
const LINE_COLOR := Color(0.7, 0.8, 1.0, 0.45)
const SELECT_COLOR := Color("ffd166")
const IK_COLOR := Color("ff9f43")
const PIN_COLOR := Color("ff5566")
const HIPS_COLOR := Color("5be37d")
const OUTLINE := Color(0.05, 0.06, 0.09, 0.9)

var session   # PoseSession
var viewport  # ViewportPanel
var enabled := true:
	set(v):
		enabled = v
		redraw_requested.emit()

var _drag := {}


func _init(vp_: Control, session_) -> void:
	viewport = vp_
	session = session_
	session.changed.connect(func(): redraw_requested.emit())
	session.selection_changed.connect(func(_b): redraw_requested.emit())
	session.pins_changed.connect(func(): redraw_requested.emit())


func is_dragging() -> bool:
	return not _drag.is_empty()


# ------------------------------------------------------------------ penanda

func _to_world(p: Vector3) -> Vector3:
	return session.skeleton.global_transform * p


## Daftar penanda: [{kind: "bone"|"ik"|"hips", bone, limb, world: Vector3, local: Vector2}] (hanya yang terlihat di layar).
func markers() -> Array:
	var out: Array = []
	if session == null or not session.is_active():
		return out
	session.skeleton.force_update_all_bone_transforms()
	for bone in session.bone_names():
		if bone == "Hips":
			var hp: Vector3 = _to_world(session.bone_global(bone).origin)
			_add(out, {"kind": "hips", "bone": bone, "limb": "", "world": hp})
			continue
		if session.has_marker(bone):
			var seg: Dictionary = session.segment(bone)
			var mid := _to_world(((seg["a"] as Vector3) + (seg["b"] as Vector3)) * 0.5)
			_add(out, {"kind": "bone", "bone": bone, "limb": "", "world": mid})
		var limb: String = session.limb_of_end(bone) if session.supports_ik() else ""
		if limb != "":
			_add(out, {"kind": "ik", "bone": bone, "limb": limb, "world": _to_world(session.bone_global(bone).origin)})
	return out


func _add(out: Array, m: Dictionary) -> void:
	var lp: Vector2 = viewport.world_to_local(m["world"])
	if is_inf(lp.x):
		return
	m["local"] = lp
	out.append(m)


# ------------------------------------------------------------------ antarmuka alat

func try_grab(pos: Vector2) -> bool:
	if not enabled or session == null or not session.is_active():
		return false
	var best := {}
	var best_score := GRAB_RADIUS
	for m in markers():
		var d: float = (m["local"] as Vector2).distance_to(pos)
		var bonus := 10.0 if m["kind"] == "ik" else (5.0 if m["kind"] == "hips" else 0.0)
		var score := d - bonus
		if d <= GRAB_RADIUS and score < best_score + 0.001:
			best_score = score
			best = m
	if best.is_empty():
		return false
	session.select_bone(best["bone"])
	var ray: Dictionary = viewport.ray_from_local(pos)
	var cam_back: Vector3 = viewport.cam.global_transform.basis.z
	var hit: Variant = _plane_hit(ray, best["world"], cam_back)
	if hit == null:
		return true  # tetap terpilih, tapi tidak bisa diseret
	_drag = {"kind": best["kind"], "bone": best["bone"], "limb": best["limb"], "p0": best["world"], "n": cam_back, "h0": hit}
	match best["kind"]:
		"hips":
			_drag["base"] = session.hips_offset()
		"bone":
			var seg: Dictionary = session.segment(best["bone"])
			_drag["origin"] = _to_world(seg["a"])
	redraw_requested.emit()
	return true


func drag_to(pos: Vector2) -> void:
	if _drag.is_empty():
		return
	var ray: Dictionary = viewport.ray_from_local(pos)
	var hit: Variant = _plane_hit(ray, _drag["p0"], _drag["n"])
	if hit == null:
		return
	var delta: Vector3 = (hit as Vector3) - (_drag["h0"] as Vector3)
	var inv: Transform3D = session.skeleton.global_transform.affine_inverse()
	match _drag["kind"]:
		"ik":
			var target_world: Vector3 = (_drag["p0"] as Vector3) + delta
			session.drag_ik(_drag["limb"], inv * target_world, "gizmo")
		"hips":
			session.set_hips_offset((_drag["base"] as Vector3) + inv.basis * delta, "gizmo")
		"bone":
			var point: Vector3 = (_drag["p0"] as Vector3) + delta
			session.aim_bone(_drag["bone"], inv.basis * (point - (_drag["origin"] as Vector3)), "gizmo")


func release() -> void:
	_drag.clear()
	if session != null:
		session.end_gesture()
	redraw_requested.emit()


## Titik potong ray dengan bidang (titik p, normal n); null bila sejajar.
func _plane_hit(ray: Dictionary, p: Vector3, n: Vector3) -> Variant:
	var plane := Plane(n.normalized(), p)
	return plane.intersects_ray(ray["origin"], ray["dir"])


# ------------------------------------------------------------------ gambar

func draw_overlay(canvas: Control) -> void:
	if not enabled or session == null or not session.is_active():
		return
	session.skeleton.force_update_all_bone_transforms()
	# garis tulang
	for bone in session.bone_names():
		if bone == "Hips":
			continue
		var seg: Dictionary = session.segment(bone)
		var a: Vector2 = viewport.world_to_local(_to_world(seg["a"]))
		var b: Vector2 = viewport.world_to_local(_to_world(seg["b"]))
		if is_inf(a.x) or is_inf(b.x):
			continue
		var sel: bool = bone == session.selected
		canvas.draw_line(a, b, SELECT_COLOR if sel else LINE_COLOR, 4.0 if sel else 2.0, true)
	for m in markers():
		var p: Vector2 = m["local"]
		var sel: bool = m["bone"] == session.selected
		match m["kind"]:
			"bone":
				canvas.draw_circle(p, 11.0 if sel else 8.0, OUTLINE)
				canvas.draw_circle(p, 9.0 if sel else 6.5, SELECT_COLOR if sel else BONE_COLOR)
			"hips":
				var r := 12.0 if sel else 10.0
				canvas.draw_rect(Rect2(p - Vector2(r, r), Vector2(r, r) * 2.0), OUTLINE)
				canvas.draw_rect(Rect2(p - Vector2(r - 2.0, r - 2.0), Vector2(r - 2.0, r - 2.0) * 2.0), SELECT_COLOR if sel else HIPS_COLOR)
			"ik":
				var pinned: bool = session.is_pinned(m["limb"])
				var rr := 15.0 if sel else 13.0
				var pts := PackedVector2Array([p + Vector2(0, -rr), p + Vector2(rr, 0), p + Vector2(0, rr), p + Vector2(-rr, 0)])
				canvas.draw_colored_polygon(pts, OUTLINE)
				var inner := PackedVector2Array([p + Vector2(0, -rr + 3), p + Vector2(rr - 3, 0), p + Vector2(0, rr - 3), p + Vector2(-rr + 3, 0)])
				canvas.draw_colored_polygon(inner, PIN_COLOR if pinned else (SELECT_COLOR if sel else IK_COLOR))
