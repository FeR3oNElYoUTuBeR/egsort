extends Node

# ==============================================================
#  The one lighting rig. The run builds it and the card pictures
#  are rendered with it, so a picture on a card is lit by the same
#  lights and shot from the same angle as the thing it describes.
#  Change a value here and both move together.
# ==============================================================

static func apply(world: Node3D) -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("05070c")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("6d7f9e")
	env.ambient_light_energy = 0.34
	env.fog_enabled = false
	env.fog_light_color = Color("070a12")
	env.fog_density = 0.012
	var we := WorldEnvironment.new()
	we.environment = env
	world.add_child(we)

	# key light from the ring's own rig; this is the one that casts the shadows
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-58), deg_to_rad(24), 0)
	sun.light_energy = 1.35
	sun.light_color = Color("ffe6c2")
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 14.0
	sun.shadow_bias = 0.04
	world.add_child(sun)

	var rim := DirectionalLight3D.new()
	rim.rotation = Vector3(deg_to_rad(-24), deg_to_rad(-145), 0)
	rim.light_energy = 1.05
	rim.light_color = Color("6f8cff")
	rim.shadow_enabled = false
	world.add_child(rim)

	# soft spot hanging over the ring so the mat reads as lit, not flat
	var spot := SpotLight3D.new()
	spot.position = Vector3(0, 5.4, 1.0)
	spot.rotation = Vector3(deg_to_rad(-90), 0, 0)
	spot.spot_range = 15.0
	spot.spot_angle = 36.0
	spot.light_energy = 1.8
	spot.light_color = Color("fff3d8")
	spot.shadow_enabled = false
	world.add_child(spot)
