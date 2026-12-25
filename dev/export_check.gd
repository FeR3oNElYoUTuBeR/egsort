extends Node
var shots := ["splash", "signin", "home", "tasks", "levels", "roster", "board", "referrals", "gems", "coins", "settings"]
var files := ["splash", "signin", "home", "tasks", "levels", "roster", "board", "ref", "gems", "coins", "settings"]
var m
func _ready() -> void:
	App.lang = "ar"
	m = load("res://main.tscn").instantiate()
	add_child(m)
	await get_tree().process_frame
	for i in shots.size():
		m.show_screen(shots[i])
		for k in 14:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("/downloads/exp_%s.png" % files[i])
		print("shot ", files[i])
	print("EXPORT_OK")
	get_tree().quit()
