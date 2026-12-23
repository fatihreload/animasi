extends RefCounted
## Pembangun mesh berkulit (skinned) dari tabung, kotak, dan ellipsoid.
##
## Semua posisi dalam ruang model pose istirahat. Indeks bone = urutan bone di Skeleton3D.
## Setiap bentuk menulis ke "surface" bernama (satu surface = satu material), sehingga pakaian,
## kulit, dan rambut bisa berbeda material tanpa menggandakan mesh.
##
## Pembobotan: segmen berbobot penuh pada bone-nya, dan dekat sendi dicampur 50/50 dengan
## bone induk/anak sehingga tekukan siku dan lutut tidak terlihat patah.

class Surf:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uvs := PackedVector2Array()
	var bones := PackedInt32Array()
	var weights := PackedFloat32Array()
	var idx := PackedInt32Array()

var segs: int = 12          # segmen radial tabung/ellipsoid
var cap_rings: int = 3      # cincin per tutup setengah bola
var surfaces: Dictionary = {}  # nama surface -> Surf


func _surf(key: String) -> Surf:
	if not surfaces.has(key):
		surfaces[key] = Surf.new()
	return surfaces[key]


func _push(s: Surf, p: Vector3, n: Vector3, uv: Vector2, infl: Array) -> int:
	var i := s.verts.size()
	s.verts.append(p)
	s.norms.append(n)
	s.uvs.append(uv)
	var total := 0.0
	for e in infl:
		total += float(e[1])
	for k in 4:
		if k < infl.size() and total > 0.0:
			s.bones.append(int(infl[k][0]))
			s.weights.append(float(infl[k][1]) / total)
		else:
			s.bones.append(0)
			s.weights.append(0.0)
	return i


func _infl(bone: int, parent: int, child: int, t: float, blend: float) -> Array:
	var wp := 0.0
	var wc := 0.0
	if parent >= 0 and blend > 0.0 and t < blend:
		wp = 0.5 * (1.0 - smoothstep(0.0, blend, t))
	if child >= 0 and blend > 0.0 and t > 1.0 - blend:
		wc = 0.5 * smoothstep(1.0 - blend, 1.0, t)
	var out: Array = [[bone, 1.0 - wp - wc]]
	if wp > 0.001:
		out.append([parent, wp])
	if wc > 0.001:
		out.append([child, wc])
	return out


static func _v2(v) -> Vector2:
	if v is Vector2:
		return v
	return Vector2(float(v), float(v))


static func _frame(d: Vector3, hint: Vector3) -> Array:
	var sv := hint - d * hint.dot(d)
	if sv.length() < 0.2:
		sv = Vector3.BACK - d * Vector3.BACK.dot(d)
		if sv.length() < 0.2:
			sv = Vector3.UP - d * Vector3.UP.dot(d)
	sv = sv.normalized()
	return [sv, d.cross(sv).normalized()]  # (sv, uv, d) membentuk sistem tangan-kanan


# ------------------------------------------------------------------ tabung

## Tabung meruncing dengan penampang elips. Kunci `o`:
##   p0, p1      titik awal/akhir sumbu (wajib)       r0, r1   radius (float atau Vector2(a,b))
##   bone        indeks bone (wajib)                   parent, child   bone tetangga untuk blending (-1 = tidak ada)
##   mat         nama surface (wajib kecuali `regions`)   hint   arah sumbu "a" penampang (default +X)
##   rings       cincin sepanjang sumbu (3)            bulge   tonjolan di tengah (0)    blend   lebar zona blend (0.3)
##   cap0, cap1  tutup setengah bola (true)            regions [{t0,t1,mat,off}] untuk membagi material (pakaian)
##   prof        [[t, a, b], ...] profil radius mulus (menggantikan r0/r1/bulge) -> bentuk badan tanpa pita
##   infl_fn     Callable(posisi, t) -> [[bone, bobot], ...] pembobotan per titik (rok, torso)
func tube(o: Dictionary) -> void:
	var p0: Vector3 = o["p0"]
	var p1: Vector3 = o["p1"]
	var axis := p1 - p0
	var length := axis.length()
	if length < 0.0001:
		return
	var d := axis / length
	var fr := _frame(d, o.get("hint", Vector3.RIGHT))
	var sv: Vector3 = fr[0]
	var uv_axis: Vector3 = fr[1]
	var profile: Array = o.get("prof", [])
	var r0: Vector2
	var r1: Vector2
	if profile.is_empty():
		r0 = _v2(o["r0"])
		r1 = _v2(o.get("r1", o["r0"]))
	else:
		r0 = Vector2(profile[0][1], profile[0][2])
		r1 = Vector2(profile[profile.size() - 1][1], profile[profile.size() - 1][2])
	var bone: int = o["bone"]
	var parent: int = o.get("parent", -1)
	var child: int = o.get("child", -1)
	var blend: float = o.get("blend", 0.3)
	var bulge: float = o.get("bulge", 0.0)
	var n_axial: int = o.get("rings", 3)
	var cap0: bool = o.get("cap0", true)
	var cap1: bool = o.get("cap1", true)
	var cap0_k: float = o.get("cap0_k", 1.0)  # skala kedalaman tutup (selangkangan lebih datar)
	var regions: Array = o.get("regions", [{"t0": 0.0, "t1": 1.0, "mat": o.get("mat", "skin"), "off": 0.0}])
	var infl_fn: Callable = o.get("infl_fn", Callable())  # (posisi: Vector3, t: float) -> [[bone, bobot], ...]

	# --- daftar cincin ---
	var rings: Array = []
	var first: Dictionary = regions[0]
	var last: Dictionary = regions[regions.size() - 1]
	if cap0:
		for i in cap_rings:
			rings.append({"t": 0.0, "cap": -1, "phi": float(i) / cap_rings * PI * 0.5, "mat": first["mat"], "off": first["off"]})
	for r in regions:
		var span: float = float(r["t1"]) - float(r["t0"])
		var n := maxi(1, int(round(n_axial * span)))
		for k in n + 1:
			rings.append({"t": float(r["t0"]) + span * float(k) / n, "cap": 0, "phi": 0.0, "mat": r["mat"], "off": r["off"]})
	if cap1:
		for i in range(cap_rings - 1, -1, -1):
			rings.append({"t": 1.0, "cap": 1, "phi": float(i) / cap_rings * PI * 0.5, "mat": last["mat"], "off": last["off"]})

	# --- geometri tiap cincin ---
	var slope := ((r1.x + r1.y) - (r0.x + r0.y)) * 0.5 / length
	var ring_geo: Array = []
	for r in rings:
		var g := {}
		var off: float = r["off"]
		if r["cap"] == 0:
			var t: float = r["t"]
			g["c"] = p0 + d * (t * length)
			if profile.is_empty():
				var bl := 1.0 + bulge * sin(PI * t)
				g["a"] = lerpf(r0.x, r1.x, t) * bl + off
				g["b"] = lerpf(r0.y, r1.y, t) * bl + off
				g["axial"] = -slope
			else:
				var pv := _prof_eval(profile, t)
				var eps := 0.01
				var t_lo := maxf(t - eps, 0.0)
				var t_hi := minf(t + eps, 1.0)
				var pa := _prof_eval(profile, t_lo)
				var pb := _prof_eval(profile, t_hi)
				var dr := ((pb.x + pb.y) - (pa.x + pa.y)) * 0.5 / (maxf(t_hi - t_lo, 0.0001) * length)
				g["a"] = pv.x + off
				g["b"] = pv.y + off
				g["axial"] = -dr
			g["radial"] = 1.0
			g["t_eff"] = t
		elif r["cap"] < 0:
			var phi: float = r["phi"]
			var ravg := (r0.x + r0.y) * 0.5
			g["c"] = p0 - d * (cos(phi) * ravg * cap0_k)
			g["a"] = (r0.x + off) * sin(phi)
			g["b"] = (r0.y + off) * sin(phi)
			g["radial"] = sin(phi)
			g["axial"] = -cos(phi)
			g["t_eff"] = 0.0
		else:
			var phi2: float = r["phi"]
			var ravg2 := (r1.x + r1.y) * 0.5
			g["c"] = p1 + d * (cos(phi2) * ravg2)
			g["a"] = (r1.x + off) * sin(phi2)
			g["b"] = (r1.y + off) * sin(phi2)
			g["radial"] = sin(phi2)
			g["axial"] = cos(phi2)
			g["t_eff"] = 1.0
		ring_geo.append(g)

	# --- strip antar cincin ---
	var cache := {}
	var count := rings.size()
	for i in count - 1:
		var ra: Dictionary = rings[i]
		var rb: Dictionary = rings[i + 1]
		var key: String = ra["mat"]
		if ra["mat"] != rb["mat"] or ra["off"] != rb["off"]:
			key = ra["mat"] if float(ra["off"]) >= float(rb["off"]) else rb["mat"]
		var s := _surf(key)
		var base_a := _ring_verts(s, key, i, count, ring_geo[i], sv, uv_axis, d, bone, parent, child, blend, cache, infl_fn)
		var base_b := _ring_verts(s, key, i + 1, count, ring_geo[i + 1], sv, uv_axis, d, bone, parent, child, blend, cache, infl_fn)
		for j in segs:
			var a := base_a + j
			var b := base_a + j + 1
			var c := base_b + j
			var dd := base_b + j + 1
			s.idx.append_array([a, c, b, b, c, dd])


## Interpolasi Hermite mulus (tangen beda-hingga) atas profil [[t, a, b], ...].
static func _prof_eval(prof: Array, t: float) -> Vector2:
	var n := prof.size()
	if t <= float(prof[0][0]):
		return Vector2(prof[0][1], prof[0][2])
	if t >= float(prof[n - 1][0]):
		return Vector2(prof[n - 1][1], prof[n - 1][2])
	var i := 0
	while i < n - 2 and t > float(prof[i + 1][0]):
		i += 1
	var t0: float = prof[i][0]
	var t1: float = prof[i + 1][0]
	var p0 := Vector2(prof[i][1], prof[i][2])
	var p1 := Vector2(prof[i + 1][1], prof[i + 1][2])
	var m0 := _prof_tangent(prof, i)
	var m1 := _prof_tangent(prof, i + 1)
	var h := t1 - t0
	var u := (t - t0) / h
	var u2 := u * u
	var u3 := u2 * u
	var r := p0 * (2.0 * u3 - 3.0 * u2 + 1.0) + m0 * h * (u3 - 2.0 * u2 + u) + p1 * (-2.0 * u3 + 3.0 * u2) + m1 * h * (u3 - u2)
	return Vector2(maxf(r.x, 0.0005), maxf(r.y, 0.0005))


static func _prof_tangent(prof: Array, i: int) -> Vector2:
	var n := prof.size()
	var a := maxi(i - 1, 0)
	var b := mini(i + 1, n - 1)
	var dt := float(prof[b][0]) - float(prof[a][0])
	if dt < 0.00001:
		return Vector2.ZERO
	return (Vector2(prof[b][1], prof[b][2]) - Vector2(prof[a][1], prof[a][2])) / dt


func _ring_verts(s: Surf, key: String, ri: int, count: int, g: Dictionary, sv: Vector3, uv_axis: Vector3, d: Vector3,
		bone: int, parent: int, child: int, blend: float, cache: Dictionary, infl_fn: Callable) -> int:
	var ck := "%d|%s" % [ri, key]
	if cache.has(ck):
		return cache[ck]
	var c: Vector3 = g["c"]
	var a: float = g["a"]
	var b: float = g["b"]
	var an := maxf(a, 0.0005)
	var bn := maxf(b, 0.0005)
	var infl := _infl(bone, parent, child, g["t_eff"], blend)
	var v := float(ri) / float(maxi(count - 1, 1))
	var base := s.verts.size()
	for j in segs + 1:
		var th := float(j) / segs * TAU
		var cs := cos(th)
		var sn := sin(th)
		var p := c + sv * (a * cs) + uv_axis * (b * sn)
		var radial := (sv * (cs / an) + uv_axis * (sn / bn)).normalized()
		var n := (radial * float(g["radial"]) + d * float(g["axial"])).normalized()
		var vi: Array = infl
		if infl_fn.is_valid():
			vi = infl_fn.call(p, g["t_eff"])
		_push(s, p, n, Vector2(float(j) / segs, v), vi)
	cache[ck] = base
	return base


# ------------------------------------------------------------------ kotak (robot)

## Kotak bersisi datar. r0/r1 = setengah ukuran (a sepanjang hint, b tegak lurusnya).
func box(o: Dictionary) -> void:
	var p0: Vector3 = o["p0"]
	var p1: Vector3 = o["p1"]
	var axis := p1 - p0
	var length := axis.length()
	if length < 0.0001:
		return
	var d := axis / length
	var fr := _frame(d, o.get("hint", Vector3.RIGHT))
	var sv: Vector3 = fr[0]
	var uv_axis: Vector3 = fr[1]
	var r0 := _v2(o["r0"])
	var r1 := _v2(o.get("r1", o["r0"]))
	var bone: int = o["bone"]
	var parent: int = o.get("parent", -1)
	var child: int = o.get("child", -1)
	var blend: float = o.get("blend", 0.3)
	var n_axial: int = o.get("rings", 2)
	var s := _surf(o["mat"])
	var sx: Array[float] = [1.0, -1.0, -1.0, 1.0]
	var sy: Array[float] = [1.0, 1.0, -1.0, -1.0]
	var face_n: Array[Vector3] = [uv_axis, -sv, -uv_axis, sv]

	var ring_pts: Array = []
	var ring_t: Array[float] = []
	for k in n_axial + 1:
		var t := float(k) / n_axial
		var c := p0 + d * (t * length)
		var a := lerpf(r0.x, r1.x, t)
		var b := lerpf(r0.y, r1.y, t)
		var pts: Array[Vector3] = []
		for m in 4:
			pts.append(c + sv * (a * sx[m]) + uv_axis * (b * sy[m]))
		ring_pts.append(pts)
		ring_t.append(t)

	for m in 4:
		var m2 := (m + 1) % 4
		var bases: Array[int] = []
		for k in n_axial + 1:
			var infl := _infl(bone, parent, child, ring_t[k], blend)
			var pts: Array = ring_pts[k]
			var i0 := _push(s, pts[m], face_n[m], Vector2(0.0, ring_t[k]), infl)
			_push(s, pts[m2], face_n[m], Vector2(1.0, ring_t[k]), infl)
			bases.append(i0)
		for k in n_axial:
			var a := bases[k]
			var b := bases[k] + 1
			var c := bases[k + 1]
			var dd := bases[k + 1] + 1
			s.idx.append_array([a, c, b, b, c, dd])

	# tutup datar di kedua ujung
	for end in 2:
		var k := 0 if end == 0 else n_axial
		var nrm := -d if end == 0 else d
		var infl2 := _infl(bone, parent, child, ring_t[k], blend)
		var pts2: Array = ring_pts[k]
		var base := s.verts.size()
		for m in 4:
			_push(s, pts2[m], nrm, Vector2(float(sx[m] > 0.0), float(sy[m] > 0.0)), infl2)
		if end == 1:
			s.idx.append_array([base, base + 2, base + 1, base, base + 3, base + 2])
		else:
			s.idx.append_array([base, base + 1, base + 2, base, base + 2, base + 3])


# ------------------------------------------------------------------ ellipsoid

## Ellipsoid (kepala, mata, sendi, ujung rambut). Kunci `o`:
##   center, radii(Vector3), bone, mat      basis (orientasi, identitas)   lat (6)   infl (opsional, menimpa bone)
##   skip  Callable(dir: Vector3) -> bool   melewati petak yang pusatnya (arah lokal ternormalisasi) memenuhi syarat
func ellipsoid(o: Dictionary) -> void:
	var center: Vector3 = o["center"]
	var radii: Vector3 = o["radii"]
	var basis_: Basis = o.get("basis", Basis.IDENTITY)
	var lat_n: int = o.get("lat", 6)
	var lon_n: int = o.get("lon", segs)
	var infl: Array = o.get("infl", [[o["bone"], 1.0]])
	var skip: Callable = o.get("skip", Callable())
	var s := _surf(o["mat"])
	var base := s.verts.size()
	var rr := Vector3(maxf(radii.x, 0.0005), maxf(radii.y, 0.0005), maxf(radii.z, 0.0005))
	for i in lat_n + 1:
		var lat := float(i) / lat_n * PI
		for j in lon_n + 1:
			var lon := float(j) / lon_n * TAU
			var dir := Vector3(sin(lat) * sin(lon), cos(lat), sin(lat) * cos(lon))
			var p := center + basis_ * (dir * rr)
			var n := (basis_ * Vector3(dir.x / rr.x, dir.y / rr.y, dir.z / rr.z)).normalized()
			_push(s, p, n, Vector2(float(j) / lon_n, float(i) / lat_n), infl)
	var stride := lon_n + 1
	for i in lat_n:
		for j in lon_n:
			if skip.is_valid():
				var mid_lat := (float(i) + 0.5) / lat_n * PI
				var mid_lon := (float(j) + 0.5) / lon_n * TAU
				var md := Vector3(sin(mid_lat) * sin(mid_lon), cos(mid_lat), sin(mid_lat) * cos(mid_lon))
				if skip.call(md):
					continue
			var a := base + i * stride + j
			var b := a + 1
			var c := a + stride
			var dd := c + 1
			s.idx.append_array([a, b, c, b, dd, c])


# ------------------------------------------------------------------ keluaran

## Buang segitiga tanpa luas (mis. di kutub bola/ujung tabung): tidak terlihat, hanya membuang tenaga GPU.
func _prune_degenerate(s: Surf) -> void:
	var kept := PackedInt32Array()
	for t in s.idx.size() / 3:
		var i0 := s.idx[t * 3]
		var i1 := s.idx[t * 3 + 1]
		var i2 := s.idx[t * 3 + 2]
		var ng := (s.verts[i1] - s.verts[i0]).cross(s.verts[i2] - s.verts[i0])
		if ng.length_squared() < 1.0e-16:
			continue
		kept.append(i0)
		kept.append(i1)
		kept.append(i2)
	s.idx = kept


func build_mesh(materials: Dictionary) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	for key in surfaces:
		var s: Surf = surfaces[key]
		_prune_degenerate(s)
		if s.idx.is_empty():
			continue
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = s.verts
		arrays[Mesh.ARRAY_NORMAL] = s.norms
		arrays[Mesh.ARRAY_TEX_UV] = s.uvs
		arrays[Mesh.ARRAY_BONES] = s.bones
		arrays[Mesh.ARRAY_WEIGHTS] = s.weights
		arrays[Mesh.ARRAY_INDEX] = s.idx
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var si := mesh.get_surface_count() - 1
		mesh.surface_set_name(si, key)
		if materials.has(key):
			mesh.surface_set_material(si, materials[key])
	return mesh


func vertex_count() -> int:
	var n := 0
	for key in surfaces:
		n += (surfaces[key] as Surf).verts.size()
	return n


func triangle_count() -> int:
	var n := 0
	for key in surfaces:
		n += (surfaces[key] as Surf).idx.size() / 3
	return n
