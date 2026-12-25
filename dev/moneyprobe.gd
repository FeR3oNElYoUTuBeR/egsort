extends SceneTree
# The money path, headlessly: a credit must land in the queue once per receipt,
# survive a save and a reload, and a repeated receipt must not double up.
func _init() -> void:
	App.pending.clear()
	App.gems = 0
	App.queue_credit(500, 0.0, 0, "r1", "test one")
	App.queue_credit(50, 0.0, 0, "r2", "test two")
	App.queue_credit(100, 0.0, 0, "r1", "test one again")
	print("PROBE queued=", App.pending.size(), " (expect 2: the repeat rid is refused)")
	App.save_prefs()
	App.pending.clear()
	App.load_prefs()
	print("PROBE after reload=", App.pending.size(), " (expect 2: the queue persists)")
	var sum := 0
	for e in App.pending:
		sum += int(e.get("gems", 0))
	print("PROBE queued_gems=", sum, " (expect 550: one receipt per event, no double)")
	# the invite retry window
	App.pending_invite_code = "VORTX-ZZZZ"
	App.invite_code_at = Time.get_unix_time_from_system() - 8.0 * 86400.0
	App.invite_attached = false
	print("PROBE retry_after_8_days=", App.invite_retry_due(), " (expect false)")
	App.invite_code_at = Time.get_unix_time_from_system() - 2.0 * 86400.0
	print("PROBE retry_after_2_days=", App.invite_retry_due(), " (expect true)")
	App.invite_attached = true
	print("PROBE retry_when_attached=", App.invite_retry_due(), " (expect false)")
	quit()
