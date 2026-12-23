extends RefCounted
## Tekstur prosedural kecil (64x64) untuk kulit, rambut, dan kain. Dibuat di CPU, di-cache per
## kombinasi parameter, dan memakai mipmap agar tetap halus pada jarak jauh.

const SIZE := 64

static var _cache: Dictionary = {}


## Nilai acak deterministik 0..1 dari koordinat (tanpa state global, hasil selalu sama).
static func _h(x: int, y: int, seed: int) -> float:
	var n: int = (x * 374761393 + y * 668265263 + seed * 2147483647) & 0x7fffffff
	n = ((n ^ (n >> 13)) * 1274126177) & 0x7fffffff
	return float((n ^ (n >> 16)) & 0xffff) / 65535.0


static func fabric(pattern: String, base: Color) -> ImageTexture:
	var key := "fabric|%s|%s" % [pattern, base.to_html()]
	if _cache.has(key):
		return _cache[key]
	var img := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	var alt := base.lightened(0.38) if base.get_luminance() < 0.6 else base.darkened(0.3)
	for y in SIZE:
		for x in SIZE:
			var c := base
			match pattern:
				"stripes":
					c = alt if (y / 8) % 2 == 1 else base
				"checker":
					c = alt if ((x / 16) + (y / 16)) % 2 == 1 else base
				"dots":
					var dx := (x % 16) - 8
					var dy := (y % 16) - 8
					c = alt if dx * dx + dy * dy < 14 else base
				"denim":
					# Benang diagonal halus + variasi acak, seperti kain denim.
					var diag := 0.5 + 0.5 * sin(float(x + y) * 1.6)
					var n := _h(x, y, 7)
					c = base.lightened(0.10 * diag + 0.10 * (n - 0.5))
				"weave":
					var wx := 0.5 + 0.5 * sin(float(x) * PI / 2.0)
					var wy := 0.5 + 0.5 * sin(float(y) * PI / 2.0)
					c = base.darkened(0.12 * wx * wy)
				_:
					c = base.lightened(0.05 * (_h(x, y, 3) - 0.5))
			img.set_pixel(x, y, Color(c.r, c.g, c.b, 1.0))
	return _finish(key, img)


## Kulit: variasi nada halus agar tidak terlihat seperti plastik rata.
static func skin(base: Color) -> ImageTexture:
	var key := "skin|%s" % base.to_html()
	if _cache.has(key):
		return _cache[key]
	var img := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	for y in SIZE:
		for x in SIZE:
			var n := _h(x, y, 11) - 0.5
			var blotch := _h(x / 8, y / 8, 5) - 0.5
			var c := base.lightened(0.04 * n + 0.05 * blotch)
			img.set_pixel(x, y, Color(c.r, c.g, c.b, 1.0))
	return _finish(key, img)


## Rambut: garis helai vertikal (sumbu V mengikuti panjang helai pada tabung rambut).
static func hair(base: Color) -> ImageTexture:
	var key := "hair|%s" % base.to_html()
	if _cache.has(key):
		return _cache[key]
	var img := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	for y in SIZE:
		for x in SIZE:
			var strand := _h(x, 0, 13) - 0.5
			var c := base.lightened(0.18 * strand + 0.04 * (_h(x, y, 17) - 0.5))
			img.set_pixel(x, y, Color(c.r, c.g, c.b, 1.0))
	return _finish(key, img)


static func clear_cache() -> void:
	_cache.clear()


static func _finish(key: String, img: Image) -> ImageTexture:
	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	_cache[key] = tex
	return tex
