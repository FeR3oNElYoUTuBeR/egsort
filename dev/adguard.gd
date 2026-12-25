extends SceneTree
func _init() -> void:
	_run()
func _run() -> void:
	await process_frame
	Ads.load_config()
	print("enabled=%s url=%s" % [str(Ads.enabled), Ads.url])
	print("lose first:      %s" % Ads.blocked_reason("lose"))
	print("fire lose:       %s" % str(Ads.maybe_show("lose")))
	print("lose again:      %s" % Ads.blocked_reason("lose"))
	print("home right after:%s" % Ads.blocked_reason("home"))
	Ads._last_at -= 61.0
	print("home a minute on:%s" % Ads.blocked_reason("home"))
	print("fire home:       %s" % str(Ads.maybe_show("home")))
	Ads._last_at -= 61.0
	print("back a minute on:%s" % Ads.blocked_reason("back"))
	print("fire back:       %s" % str(Ads.maybe_show("back")))
	Ads._last_at -= 61.0
	print("home again:      %s" % Ads.blocked_reason("home"))
	quit()
