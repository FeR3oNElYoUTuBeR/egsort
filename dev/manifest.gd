extends SceneTree
func _init() -> void:
	_run()
func _run() -> void:
	var scn: PackedScene = load("res://run/run.tscn")
	var run = scn.instantiate()
	get_root().add_child(run)
	await process_frame
	print("keep=%s scale=%.4f" % [str(run.squad_keep), run.squad_scale])
	quit()
