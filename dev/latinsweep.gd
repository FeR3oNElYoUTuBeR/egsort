extends SceneTree
var m: Node
var bad := 0

func _init() -> void:
	_run()

func _walk(n: Node, screen: String) -> void:
	var txt := ""
	if n is Label:
		txt = (n as Label).text
	elif n is Button:
		txt = (n as Button).text
	elif n is LineEdit:
		txt = (n as LineEdit).text
	elif n is RichTextLabel:
		txt = (n as RichTextLabel).text
	if txt.strip_edges() != "":
		var re := RegEx.new()
		re.compile("[A-Za-z]{2,}")
		if re.search(txt) != null:
			print("LATIN | ", screen, " | ", txt.replace("\n", " "))
			bad += 1
	for c in n.get_children():
		_walk(c, screen)

func _run() -> void:
	Ads._loaded = true
	Ads.enabled = false
	m = load("res://main.tscn").instantiate()
	get_root().add_child(m)
	get_root().size = Vector2i(720, 1280)
	await process_frame
	App.lang = "ar"
	App.currency = "EGP"
	App.country = "EG"
	App.maintenance = false
	App.cloud_uid = "uid-1234567890abcdef"
	App.cloud_email = "foron57@gmail.com"
	App.pending_invite_code = ""
	App.invite_attached = false
	m._apply_direction()
	var keys := ["splash", "signin", "home", "tasks", "board", "gems", "coins", "referrals", "levels", "settings", "history_gems", "history_coins", "roster", "maintenance", "offline", "tamper"]
	for k in keys:
		m.show_screen(k)
		await process_frame
		await process_frame
		_walk(m, k)
	print("LATIN TOTAL ", bad)
	quit()
