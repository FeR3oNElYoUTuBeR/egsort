extends SceneTree
func _init():
	var r = load("res://run/run.tscn").instantiate()
	get_root().add_child(r)
	await process_frame
	await process_frame
	for i in range(6):
		await process_frame
	var cam: Camera3D = r.get_node("Cam")
	print("cam=", cam.global_position, " fov=", cam.fov)
	print("squad0=", r.soldiers[0].global_position, " scale=", r.soldiers[0].scale)
	print("dist=", cam.global_position.distance_to(r.soldiers[0].global_position))
	var z = r.horde[0]
	print("z0 pos=", z["node"].global_position, " scale=", z["node"].scale, " s=", z["s"], " lat=", z["lat"])
	print("s_squad=", r.s_squad, " lat=", r.lat, " tracklen=", r.track.length)
	print("pos_at(32)=", r.track.pos_at(32), " pos_at(15)=", r.track.pos_at(15))
	quit()
