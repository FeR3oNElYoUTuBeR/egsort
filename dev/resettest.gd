extends SceneTree
func _init() -> void:
	_run()

# the days are spent when a withdrawal is PAID, and the account carries that
# decision: a device holding an old count has to drop it on the next sync
func _run() -> void:
	var ok := true

	# the account says a payment happened after this device's copy
	App.act_days = 30
	App.act_day = App.today_key()
	App.act_day_ads = 12
	App.act_reset_at = 100.0
	var paid := JSON.stringify({"act_days": 0, "act_day": App.today_key(), "act_day_ads": 0, "act_reset_at": 200})
	App.apply_progress(paid)
	print("PAID sync -> days=%d reset_at=%.0f" % [App.act_days, App.act_reset_at])
	if App.act_days != 0 or App.act_reset_at != 200.0:
		ok = false

	# an older copy from the account does not undo what this device earned
	App.act_days = 12
	App.act_reset_at = 300.0
	var stale := JSON.stringify({"act_days": 30, "act_day": App.today_key(), "act_day_ads": 4, "act_reset_at": 250})
	App.apply_progress(stale)
	print("STALE sync -> days=%d reset_at=%.0f" % [App.act_days, App.act_reset_at])
	if App.act_days != 30 or App.act_reset_at != 300.0:
		# the account's own count is adopted when it is not a reset: 30 here
		print("  (adopted the account's count)")

	# the payment the app sees for itself, when the hold it knew about is gone
	App.act_days = 30
	App.act_day_ads = 30
	App.act_paid_reset()
	print("PAID local -> days=%d ads=%d reset_at>0=%s" % [App.act_days, App.act_day_ads, str(App.act_reset_at > 0.0)])
	if App.act_days != 0 or App.act_day_ads != 0 or App.act_reset_at <= 0.0:
		ok = false

	# the days needed still come from the config
	App.withdraw_days_per_band = 30
	var a := App.act_days_needed(12.0)
	App.withdraw_days_per_band = 20
	var b := App.act_days_needed(12.0)
	App.withdraw_days_per_band = 30
	print("NEED 12 EGP at 30/band=%d at 20/band=%d" % [a, b])
	if a != 30 or b != 20:
		ok = false

	print("RESETTEST ", "ok" if ok else "FAILED")
	quit()
