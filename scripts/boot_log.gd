extends Node
# Writes a boot header to user://boot.log before the main scene runs, so a
# device that shows nothing still leaves a record of what the engine chose.

func _ready() -> void:
	var f := FileAccess.open("user://boot.log", FileAccess.WRITE)
	if f == null:
		return
	var vi: Dictionary = Engine.get_version_info()
	f.store_line("VORTX boot log")
	f.store_line("engine=" + str(vi.get("string", "?")) + " build=" + str(vi.get("build", "?")))
	f.store_line("os=" + OS.get_name() + " model=" + OS.get_model_name())
	f.store_line("screen=" + str(DisplayServer.screen_get_size()) + " window=" + str(DisplayServer.window_get_size()))
	f.store_line("driver=" + RenderingServer.get_current_rendering_driver_name())
	f.store_line("method=" + RenderingServer.get_current_rendering_method())
	f.store_line("adapter=" + RenderingServer.get_video_adapter_name())
	f.store_line("vendor=" + RenderingServer.get_video_adapter_vendor())
	f.store_line("gl_version=" + RenderingServer.get_video_adapter_api_version())
	f.store_line("main_scene=" + str(ProjectSettings.get_setting("application/run/main_scene")))
	for p in ["res://main.tscn", "res://scripts/main.gd", "res://fonts/Hand-Arabic.ttf",
			"res://assets/fight/clips/Punching.glb", "res://data/fighters.json"]:
		f.store_line("exists " + p + "=" + str(ResourceLoader.exists(p)))
	f.store_line("--- header end ---")
	f.close()
	print("BOOTLOG header written")
