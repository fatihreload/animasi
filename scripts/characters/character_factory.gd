extends RefCounted
## Pintu masuk pembuatan karakter prosedural dari spec (memilih builder sesuai rig).

const Spec = preload("res://scripts/characters/character_spec.gd")
const HumanoidBuilder = preload("res://scripts/characters/humanoid_builder.gd")
const QuadrupedBuilder = preload("res://scripts/characters/quadruped_builder.gd")


## Mengembalikan {skeleton, layout, stats}. Spec selalu dinormalkan lebih dulu.
static func build(spec: Dictionary, quality: int = 1) -> Dictionary:
	var s := Spec.normalize(spec)
	if s["rig"] == "quadruped":
		return QuadrupedBuilder.build(s, quality)
	return HumanoidBuilder.build(s, quality)
