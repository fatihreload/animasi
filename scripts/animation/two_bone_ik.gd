extends RefCounted
## IK analitik dua tulang (lengan: UpperArm-LowerArm-Hand; kaki: UpperLeg-LowerLeg-Foot) untuk rig Fati-X.
## Rig Fati-X memakai rotasi rest = identitas, sehingga rotasi lokal tulang = rotasi pose.
## `solve()` murni (tanpa node) agar bisa diuji numerik; `solve_limb()` membaca/menulis Skeleton3D.
## Target yang tak terjangkau dijepit ke jangkauan maksimum (tungkai lurus penuh); IK tidak menerapkan batas sendi,
## tetapi arah tekukan (pole) memastikan lutut/siku menekuk ke arah yang wajar.

const EPS := 1e-6


## Rotasi terpendek yang memutar arah `from` ke `to` (keduanya ternormalisasi).
static func arc(from: Vector3, to: Vector3) -> Quaternion:
	var d := from.dot(to)
	if d > 0.999999:
		return Quaternion.IDENTITY
	if d < -0.999999:
		var axis := from.cross(Vector3.UP)
		if axis.length_squared() < 1e-6:
			axis = from.cross(Vector3.RIGHT)
		return Quaternion(axis.normalized(), PI)
	var c := from.cross(to)
	return Quaternion(c.x, c.y, c.z, 1.0 + d).normalized()


## Geometri rantai:
##   parent_basis : orientasi global induk bone akar,  root_pos : posisi global sendi akar (bahu/pinggul)
##   root_rot/mid_rot : rotasi lokal saat ini,  mid_off/end_off : offset rest tulang tengah/ujung terhadap induknya (ruang lokal induk)
## `pole` = arah tekukan yang diinginkan (Vector3.ZERO = pertahankan bidang tekuk saat ini); `fallback_pole` dipakai bila bidang tekuk tak terdefinisi (tungkai lurus).
## Hasil: {root: Quaternion, mid: Quaternion, end_pos: Vector3, mid_pos: Vector3, reached: bool}
static func solve(parent_basis: Basis, root_pos: Vector3, root_rot: Quaternion, mid_off: Vector3, mid_rot: Quaternion, end_off: Vector3,
		target: Vector3, pole: Vector3, fallback_pole: Vector3, swivel: float = 0.0) -> Dictionary:
	var pq := parent_basis.get_rotation_quaternion()
	var g1 := pq * root_rot
	var g2 := g1 * mid_rot
	var d1 := g1 * mid_off
	var d2 := g2 * end_off
	var a := root_pos
	var b := a + d1
	var c := b + d2
	var l1 := mid_off.length()
	var l2 := end_off.length()
	if l1 < EPS or l2 < EPS:
		return {"root": root_rot, "mid": mid_rot, "end_pos": c, "mid_pos": b, "reached": false}

	var to_t := target - a
	var dist := to_t.length()
	var u := to_t / dist if dist > EPS else (c - a).normalized()
	var min_d := absf(l1 - l2) + 0.001 * (l1 + l2)
	var max_d := (l1 + l2) * 0.9999
	var reached := dist >= min_d and dist <= max_d
	var d := clampf(dist, min_d, max_d)

	# arah tekukan, diproyeksikan ke bidang tegak lurus sumbu pangkal->target
	var bend := pole
	if bend.length_squared() < EPS:
		var ac := (c - a)
		var ac_dir := ac.normalized() if ac.length_squared() > EPS else u
		bend = (b - a) - ac_dir * (b - a).dot(ac_dir)
	var pn := bend - u * bend.dot(u)
	if pn.length_squared() < 1e-8:
		pn = fallback_pole - u * fallback_pole.dot(u)
	if pn.length_squared() < 1e-8:
		pn = u.cross(Vector3.UP)
		if pn.length_squared() < 1e-8:
			pn = u.cross(Vector3.RIGHT)
	pn = pn.normalized()
	if swivel != 0.0:
		pn = pn.rotated(u, swivel)

	var cos_a := clampf((l1 * l1 + d * d - l2 * l2) / (2.0 * l1 * d), -1.0, 1.0)
	var sin_a := sqrt(maxf(0.0, 1.0 - cos_a * cos_a))
	var nb := a + (u * cos_a + pn * sin_a) * l1
	var nc := a + u * d

	var a1 := arc(d1.normalized(), (nb - a).normalized())
	var g1n := a1 * g1
	var d2_after := (a1 * d2).normalized()
	var a2 := arc(d2_after, (nc - nb).normalized())
	var g2n := a2 * a1 * g2
	return {
		"root": (pq.inverse() * g1n).normalized(), "mid": (g1n.inverse() * g2n).normalized(),
		"end_pos": nc, "mid_pos": nb, "reached": reached,
	}


## Selesaikan IK untuk satu anggota gerak pada skeleton dan terapkan ke pose.
## chain = [akar, tengah, ujung]; target dalam ruang skeleton. Bila keep_end, orientasi global ujung dipertahankan.
## Mengembalikan hasil solve() ditambah "applied".
static func solve_limb(skeleton: Skeleton3D, chain: Array, target: Vector3, pole: Vector3, fallback_pole: Vector3, swivel: float = 0.0, keep_end: bool = false) -> Dictionary:
	var ri := skeleton.find_bone(chain[0])
	var mi := skeleton.find_bone(chain[1])
	var ei := skeleton.find_bone(chain[2])
	if ri < 0 or mi < 0 or ei < 0:
		return {"applied": false, "reached": false}
	var parent := skeleton.get_bone_parent(ri)
	var pb := skeleton.get_bone_global_pose(parent).basis if parent >= 0 else Basis.IDENTITY
	var root_pos := skeleton.get_bone_global_pose(ri).origin
	var end_global_rot := skeleton.get_bone_global_pose(ei).basis.get_rotation_quaternion()
	var r := solve(pb, root_pos, skeleton.get_bone_pose_rotation(ri), skeleton.get_bone_pose_position(mi),
		skeleton.get_bone_pose_rotation(mi), skeleton.get_bone_pose_position(ei), target, pole, fallback_pole, swivel)
	skeleton.set_bone_pose_rotation(ri, r["root"])
	skeleton.set_bone_pose_rotation(mi, r["mid"])
	if keep_end:
		var g2 := pb.get_rotation_quaternion() * (r["root"] as Quaternion) * (r["mid"] as Quaternion)
		skeleton.set_bone_pose_rotation(ei, (g2.inverse() * end_global_rot).normalized())
	r["applied"] = true
	return r
