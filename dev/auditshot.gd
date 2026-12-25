extends SceneTree

# Walks every routed screen at two sizes in two languages and saves one frame
# each, so the layout pass is judged from pixels rather than from the code.

const SCREENS := ["splash", "signin", "home", "tasks", "board", "gems", "coins",
	"referrals", "levels", "settings", "roster"]

func _init() -> void:
	_run()

func _run() -> void:
	DirAccess.make_dir_recursive_absolute("/downloads/audit")
	Ads.enabled = false
	for lang in ["ar", "en"]:
		for size in [Vector2i(720, 1280), Vector2i(720, 1024)]:
			var scn: PackedScene = load("res://main.tscn")
			var m: Node = scn.instantiate()
			get_root().add_child(m)
			get_root().size = size
			await process_frame
			Ads._loaded = true
			Ads.enabled = false
			if Ads._surface != null:
				Ads._surface.queue_free()
				Ads._surface = null
			App.lang = lang
			App.currency = "EGP"
			App.country = "EG"
			m._apply_direction()
			for s in SCREENS:
				if Ads._surface != null:
					Ads._surface.queue_free()
					Ads._surface = null
				m.show_screen(s)
				await process_frame
				await process_frame
				await RenderingServer.frame_post_draw
				var img: Image = get_root().get_texture().get_image()
				img.save_png("/downloads/audit/%s_%s_%dx%d.png" % [s, lang, size.x, size.y])
			print("done %s %dx%d" % [lang, size.x, size.y])
			m.queue_free()
			await process_frame
	quit()
