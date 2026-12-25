extends SceneTree

# Proves the coins rule without an ad: ten watches pay the maximum, the
# eleventh onward pay a whole number between the bounds, never a half.

func _init() -> void:
	var App2 = load("res://scripts/app.gd")
	App2.coins = 0.0
	App2.ad_watches = 0
	var first := []
	var later := []
	for i in range(12):
		var before: float = App2.coins
		var amt: int = App2.ad_watch_paid("lose")
		var delta: float = App2.coins - before
		if i < 10:
			first.append(amt)
		else:
			later.append(amt)
		if delta != float(amt):
			print("MISMATCH at %d: paid %d but balance moved %.2f" % [i, amt, delta])
	print("first ten: %s" % str(first))
	print("after ten: %s" % str(later))
	var bad := 0
	for v in first:
		if v != 6:
			bad += 1
	for v in later:
		if v < 3 or v > 6:
			bad += 1
	print("coins total: %.2f  out of range: %d" % [App2.coins, bad])
	quit()
