extends SceneTree

# Renders the account card in each state that is reachable without a phone.
# "out" and "err" are the real code paths on a desktop build (no plugin).
# "busy" is forced on the real widgets, since the desktop never starts a
# sign-in. Nothing here fabricates a signed-in session.

func _init() -> void:
	_run()

func _shot(m: Node, name: String) -> void:
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	var img: Image = get_root().get_texture().get_image()
	img.save_png("/downloads/signin_%s.png" % name)
	print("saved signin_%s.png" % name)

func _run() -> void:
	var scn: PackedScene = load("res://main.tscn")
	var m: Node = scn.instantiate()
	get_root().add_child(m)
	get_root().size = Vector2i(720, 1280)
	await process_frame
	App.lang = "ar"
	App.currency = "EGP"
	App.country = "EG"
	App.cloud_uid = ""
	App.cloud_email = ""
	m._apply_direction()

	# 1. signed out
	m.show_screen("signin")
	await _shot(m, "out")

	# 2. signing in, forced on the real widgets
	m._acct_state = "busy"
	m._acct_refresh()
	await _shot(m, "busy")

	# 3. failure: press the button for real, which is the plugin-absent path here
	m._acct_state = "out"
	m._acct_refresh()
	m._google_pressed()
	await _shot(m, "err")
	print("err_text=%s" % m._acct_error)

	m.queue_free()
	await process_frame
	quit()
