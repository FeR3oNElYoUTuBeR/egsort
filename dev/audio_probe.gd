extends SceneTree
func _init():
	var a: AudioStream = load("res://assets/audio/applause_real.ogg")
	var c: AudioStream = load("res://assets/audio/crowd_murmur.ogg")
	print("APPLAUSE ", a, " len=", a.get_length() if a != null else -1)
	print("CROWD ", c, " len=", c.get_length() if c != null else -1)
	if c is AudioStreamOggVorbis:
		c.loop = true
		print("CROWD loop set = ", c.loop)
	quit()
