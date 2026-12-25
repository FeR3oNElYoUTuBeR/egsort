extends SceneTree
func _init() -> void:
	App.coins = 1234.5
	App.gems = 777
	App.gold = 42
	App.save_prefs()
	var c := App.coins
	var g := App.gems
	var gl := App.gold
	App.coins = 0.0
	App.gems = 0
	App.gold = 0
	App.load_prefs()
	print("PROBE persist: coins=", App.coins, " (wrote ", c, ") gems=", App.gems, " (wrote ", g, ") gold=", App.gold, " (wrote ", gl, ")")
	print("PROBE persist_ok=", App.coins == c and App.gems == g and App.gold == gl)
	quit()
