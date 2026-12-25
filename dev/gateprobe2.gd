extends SceneTree
const STEP := 1.0 / 60.0
var run: Node3D
var t := 0.0
func _init() -> void:
	_run()
func _run() -> void:
	Ads._loaded = true
	Ads.enabled = false
	App.lang = "ar"
	var scn: PackedScene = load("res://run/run.tscn")
	run = scn.instantiate()
	get_root().add_child(run)
	await process_frame
	run.set_process(false)
	while t < 6.8:
		for i in range(12):
			run._step(STEP)
			t += STEP
		await process_frame
	print("PROBE t=%.2f travel=%.1f phase=%s wave=%d" % [t, run.conv.travel, run.phase, run.wave_i + 1])
	for g in run.gates:
		var nd: Node3D = g["nodes"][0]
		print("GATE d=%.1f done=%s gone=%s side=%s vis=%s pos=%s" % [g["d"], g["done"], g.get("gone", false), g.get("side_set", false), nd.visible, nd.position])
	quit()
