extends "res://scripts/ui/pages/page_base.gd"
## Halaman untuk fitur yang dijadwalkan di stage berikutnya.
## Tidak ada tombol palsu: halaman hanya menjelaskan status dan rencana isi.
##
## args: {title, stage, summary, planned: Array[String], empty_note (opsional)}


func _ready() -> void:
	var content := build_frame(str(args.get("title", "")))

	var status := add_card(content)
	var stage_label := Label.new()
	stage_label.text = "Belum tersedia — dijadwalkan di %s" % str(args.get("stage", "stage berikutnya"))
	stage_label.add_theme_color_override("font_color", Color("ffb020"))
	status.add_child(stage_label)
	status.add_child(make_label(str(args.get("summary", "")), "SubtleLabel"))

	var note := str(args.get("empty_note", ""))
	if note != "":
		var empty := add_card(content)
		empty.add_child(make_label(note))

	var planned: Array = args.get("planned", [])
	if not planned.is_empty():
		var plan := add_card(content)
		var h := Label.new()
		h.text = "Rencana isi halaman ini"
		h.add_theme_font_size_override("font_size", 20)
		plan.add_child(h)
		for item in planned:
			plan.add_child(make_label("•  " + str(item), "SubtleLabel"))
