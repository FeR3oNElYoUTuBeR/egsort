extends SceneTree
func _init() -> void:
	var scn: PackedScene = load("res://run/run.tscn")
	var run = scn.instantiate()
	get_root().add_child(run)
	await process_frame
	# find the -15 gate, park the player in its lane, pour fire into it
	for g in run.gates:
		var lanes: Array = g["lanes"]
		for i in range(2):
			if String(lanes[i]["kind"]) == "sub":
				run.deck = i
				g["d"] = 20.0
				print("before: ", String(lanes[i]["label"]))
				for k in range(12):
					run._fire_gate(10.0)
					print("  shot %d -> %s" % [k + 1, String(lanes[i]["label"])])
				quit()
				return
	print("no sub gate found")
	quit()
