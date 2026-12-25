extends SceneTree
func _init() -> void:
	_run()

# the edges of the scaling rule, checked rather than trusted: 30 days for every
# 500 EGP band means 499 is 30, 500 is 60, 999 is 60, 1,000 is 90
func _run() -> void:
	var cases := [[1, 30], [499, 30], [500, 60], [999, 60], [1000, 90], [1499, 90], [1500, 120], [5000, 330]]
	var ok := true
	for c in cases:
		var got: int = App.act_days_needed(float(c[0]))
		print("NEED %.0f -> %d (want %d)" % [float(c[0]), got, int(c[1])])
		if got != int(c[1]):
			ok = false
	# a day qualifies on the thirtieth ad and not before, once
	App.act_days = 0
	App.act_day = App.today_key()
	App.act_day_ads = 0
	var qualified_at := -1
	for i in range(31):
		if App.act_count_ad():
			qualified_at = i + 1
	print("QUALIFIED at ad %d, days now %d" % [qualified_at, App.act_days])
	if qualified_at != 30 or App.act_days != 1:
		ok = false
	# a new day starts the count again without touching the days earned
	App.act_day = "2000-01-01"
	App.act_day_ads = 29
	App.act_count_ad()
	print("NEWDAY ads=%d days=%d today=%d" % [App.act_day_ads, App.act_days, App.act_today_ads()])
	if App.act_day_ads != 1 or App.act_days != 1:
		ok = false
	print("ACTTEST ", "ok" if ok else "FAILED")
	quit()
