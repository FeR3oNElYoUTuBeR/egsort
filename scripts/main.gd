extends Control

# ==============================================================
#  VORTX - app shell. Screens, i18n, display-currency formatting.
#  All balances are demo data. Ad layer lives in scripts/ads.gd.
# ==============================================================

const SHOT_DIR := "/downloads/vortx-shots"
const Sim = preload("res://scripts/fight_sim.gd")
const Anim = preload("res://scripts/anim_icon.gd")

var _sel_fighter := 0

var _frame_root: Control = null
var _bg: ColorRect = null
var _holder: Control = null
var _current := ""
var _sel := {}                      # per-screen selection state

# ---- cloud identity (Firebase plugin, Android only) ----
var _cloud_ref = null               # Engine singleton, or null off-device
var _acct_state := "out"            # out | busy | ok | err
var _acct_error := ""               # verbatim from the plugin, never translated
var _acct_sync := ""                # technical line: the document round trip
var _acct_btn: Button = null
var _acct_note: Label = null
var _acct_uid: Label = null
var _acct_err: Label = null
var _acct_sync_lbl: Label = null

# ---- connectivity and the credit queue ----
var _net_probe: HTTPRequest = null
var _force_offline := false         # dev switch, so the offline path can be seen
var _flushing := false
var _flush_rid := ""
var _flush_blocked := false         # one failure stops the queue for this session
# set when the player cancels his own claim: a hold that disappears after a
# cancel keeps the earned days, one that disappears without it was paid
var _cancel_requested := false
var _strip_on := false

func _boot(msg: String) -> void:
	var f := FileAccess.open("user://boot.log", FileAccess.READ_WRITE)
	if f == null:
		f = FileAccess.open("user://boot.log", FileAccess.WRITE)
	if f == null:
		return
	f.seek_end()
	f.store_line("t=%.2f %s" % [Time.get_ticks_msec() / 1000.0, msg])
	f.close()


func _ready() -> void:
	_boot("main._ready enter")
	App.load_build()
	Ads.load_config()
	theme = UI.build_theme()
	_boot("theme built")
	_apply_direction()
	# the signature check runs once the tree is up, so a bad build lands on the
	# tamper screen instead of the game
	_check_signature.call_deferred()
	# and the account comes back by itself: Credential Manager remembers the
	# Google account on the phone, so a fresh install lands in the same account
	# with no tap. No sign-out button exists anywhere, so this is the only way in.
	_silent_restore.call_deferred()
	var bg := ColorRect.new()
	bg.color = UI.BG
	_bg = bg
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)

	_boot("background added")
	_holder = Control.new()
	_holder.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_holder)
	# the gradient field is built once and stays at the bottom of the holder, under
	# every screen, so no screen ever rebuilds it
	_bg_field = CargoUI.field()
	_bg_field.set_anchors_preset(Control.PRESET_FULL_RECT)
	_bg_field.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_holder.add_child(_bg_field)

	_boot("holder added")
	if FileAccess.file_exists("user://vortx.cfg"):
		App.load_prefs()
	else:
		App.phone_defaults()
		App.save_prefs()
	# the day rolls at launch as well as when the tasks screen opens
	App.tasks_roll()
	App.cloud_pay = _cloud_credit
	# the withdrawal counter writes the account on the day it qualifies, which is
	# the only moment it moves without a claim
	App.progress_push = Callable(self, "_push_progress")
	_force_offline = OS.get_cmdline_user_args().has("--offline")
	if _force_offline:
		App.net = false
	_net_poll()

	# the account comes back by itself: if this phone already signed in, the
	# session is restored without a dialog. The button is only for a device that
	# has never signed in (a fresh install), because Google requires one consent
	# per install and no app can skip that.
	var restored := _restore_session()

	if OS.get_cmdline_user_args().has("--shots"):
		await _capture_all()
	elif OS.get_cmdline_user_args().has("--fight"):
		await _capture_fight()
	elif OS.get_cmdline_user_args().has("--fight-clip"):
		await _capture_clip()
	else:
		_boot("prefs ready, showing splash")
		show_screen("splash")
		_boot("splash shown")
		await get_tree().create_timer(1.8).timeout
		if _current == "splash":
			show_screen("home" if restored else "signin")

func _notification(what: int) -> void:
	# a player already inside when he flips the switch should not keep playing
	if what == NOTIFICATION_APPLICATION_FOCUS_IN:
		_attach_pending_invite()
		# the connection is checked again on the way back in, so a queue that
		# built up in a tunnel goes out by itself
		_net_poll()
		var p = _cloud()
		if p != null:
			p.loadConfig()
			if App.maintenance and _current != "maintenance":
				show_screen("maintenance")
			elif not App.maintenance and _current == "maintenance":
				show_screen("home")


func _apply_direction() -> void:
	var d := Control.LAYOUT_DIRECTION_RTL if App.is_rtl() else Control.LAYOUT_DIRECTION_LTR
	layout_direction = d
	if _holder != null:
		_holder.layout_direction = d

func show_screen(key: String) -> void:
	# maintenance halts the whole game: nothing else can be shown while it is on
	if App.maintenance and key != "maintenance":
		key = "maintenance"
	_current = key
	var _t_dir := Time.get_ticks_usec()
	_apply_direction()
	_dir_us = Time.get_ticks_usec() - _t_dir
	if _bg != null:
		_bg.visible = key != "fight"
	var _t_old := Time.get_ticks_usec()
	# screens built at launch live in the holder for good: only the throwaway ones
	# (splash, maintenance) and the previous live build are cleared here
	var keep := _cache.values()
	for c in _holder.get_children():
		if c == _bg_field or keep.has(c):
			continue
		_holder.remove_child(c)
		c.queue_free()
	_old_us = Time.get_ticks_usec() - _t_old
	# nothing heavy runs before the first frame: the tap draws the background at
	# once and the screen itself is built on the next frame, so opening a screen is
	# never a stall. The sequence number drops a build whose screen has been replaced.
	_open_seq += 1
	var seq := _open_seq
	if _bg_field != null:
		_bg_field.visible = key != "fight"
	if _cache.has(key) and key != "fight":
		# already built at launch: show it at once, then refresh what changes per visit
		for k in _cache:
			(_cache[k] as Control).visible = (k == key)
		_refresh_async(seq, key)
		return
	_realize(seq, key)


# a screen that shows live data is rebuilt after it is visible, so the player sees a
# full screen immediately and the numbers are one frame behind rather than a stall
func _refresh_async(seq: int, key: String) -> void:
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	if seq != _open_seq or _current != key:
		return
	var fresh := _build_screen(key)
	fresh.set_anchors_preset(Control.PRESET_FULL_RECT)
	fresh.visible = false
	_holder.add_child(fresh)
	UI.scale_type(fresh)
	var old: Control = _cache.get(key, null)
	_cache[key] = fresh
	fresh.visible = true
	if old != null:
		_holder.remove_child(old)
		old.queue_free()


# the screen on top of the holder: the last visible child that is not the shared
# background field (cached screens and the field all live in the holder now)
func _top_screen() -> Control:
	for i in range(_holder.get_child_count() - 1, -1, -1):
		var c: Control = _holder.get_child(i)
		if c != _bg_field and c.visible:
			return c
	return null


func _realize(seq: int, key: String) -> void:
	# the frame that follows the tap is drawn first: the player sees the screen open
	# at once, and the content arrives on the frame after
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	if seq != _open_seq or _current != key:
		return
	var _tb := Time.get_ticks_usec()
	var s: Control = _build_screen(key)
	_build_us = Time.get_ticks_usec() - _tb
	if s == null:
		# a screen that failed to build (the unrouted arena scene does) must not
		# take the whole frame path down with it
		push_warning("screen failed to build: " + key)
		return
	s.set_anchors_preset(Control.PRESET_FULL_RECT)
	var _t_add := Time.get_ticks_usec()
	_holder.add_child(s)
	_add_us = Time.get_ticks_usec() - _t_add
	_nodes = _count_nodes(s)
	_holder.remove_meta("ts_done")
	var _t0 := Time.get_ticks_usec()
	UI.scale_type(_holder)
	_last_pass_us = Time.get_ticks_usec() - _t0
	# the home screen is one of the three ad placements
	if key == "home":
		Ads.maybe_show("home")


const SCREEN_KEYS := ["home", "tasks", "board", "gems", "coins", "referrals", "levels",
	"settings", "history_gems", "history_coins", "roster", "signin"]


# The screens the player can reach first are built behind the splash, with a count
# so it never looks frozen; the rest are built one per idle frame afterwards, so the
# splash is short and a screen is ready by the time anyone taps it.
const SPLASH_KEYS := ["home", "signin", "tasks"]


func _prebuild_all() -> void:
	_cache_ready = true
	var t0 := Time.get_ticks_usec()
	for i in range(SPLASH_KEYS.size()):
		if _splash_note != null:
			_splash_note.text = "%d / %d" % [i + 1, SCREEN_KEYS.size()]
		_build_into_cache(SPLASH_KEYS[i])
		await get_tree().process_frame
	_launch_build_us = Time.get_ticks_usec() - t0
	print("LAUNCH splash build %.0f ms" % (_launch_build_us / 1000.0))
	if _splash_note != null:
		_splash_note.text = ""
	_prebuild_rest()


func _prebuild_rest() -> void:
	for k in SCREEN_KEYS:
		if _cache.has(k):
			continue
		await get_tree().process_frame
		_build_into_cache(k)


func _build_into_cache(k: String) -> void:
	if _cache.has(k):
		return
	var c := _build_screen(k)
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	_holder.add_child(c)
	c.visible = false
	UI.scale_type(c)
	_cache[k] = c


func _build_screen(key: String) -> Control:
	var s: Control = null
	match key:
		"splash": s = _splash()
		"signin": s = _signin()
		"home": s = _home()
		"tasks": s = _tasks_screen()
		"board": s = _board_screen()
		"gems": s = _withdraw_gems()
		"coins": s = _withdraw_coins()
		"referrals": s = _referrals()
		"levels": s = _levels()
		"settings": s = _settings()
		"history_gems": s = _history_screen("gems")
		"history_coins": s = _history_screen("coins")
		"roster": s = _roster_screen()
		"maintenance": s = _maintenance_screen()
		"offline": s = _offline_screen()
		"tamper": s = _tamper_screen()
		"fight": s = _fight_screen()
		_: s = _home()
	return s


# ---------------- capture ----------------
func _count_nodes(n: Node) -> int:
	var c := 1
	for k in n.get_children():
		c += _count_nodes(k)
	return c


func _capture_all() -> void:
	DirAccess.make_dir_recursive_absolute(SHOT_DIR)
	var list := [
		["splash", "ar", "EGP", "EG", "01-splash"],
		["signin", "ar", "EGP", "EG", "02-signin"],
		["home", "ar", "EGP", "EG", "03-home"],
		["tasks", "ar", "EGP", "EG", "04-tasks"],
		["board", "ar", "EGP", "EG", "05-leaderboard"],
		["gems", "ar", "EGP", "EG", "06-withdraw-gems"],
		["coins", "ar", "EGP", "EG", "07-withdraw-coins"],
		["referrals", "ar", "EGP", "EG", "08-referrals"],
		["levels", "ar", "EGP", "EG", "09-levels"],
		["settings", "ar", "EGP", "EG", "10-settings"],
		["home", "en", "USD", "US", "11-home-en-usd"],
		["tasks", "hi", "INR", "IN", "12-tasks-hi-inr"],
		["gems", "zh", "USD", "CN", "13-withdraw-gems-zh"],
		["settings", "zh", "EGP", "CN", "14-settings-zh"],
		["gems", "en", "USD", "US", "15-withdraw-gems-en-usd"],
		["coins", "en", "SAR", "SA", "16-withdraw-coins-en-sar"],
		["gems", "en", "EGP", "EG", "17-withdraw-gems-en-egp"],
		["settings", "en", "USD", "EG", "18-settings-en-usd-country-eg"],
		["gems", "en", "USD", "EG", "19-gems-usd-display-country-eg"],
		["gems", "en", "TRY", "TR", "20-gems-try-tr-bank"],
		["gems", "en", "USD", "LB", "21-gems-usd-lb-binance"],
	]
	for item in list:
		App.lang = item[1]
		App.currency = item[2]
		App.country = item[3]
		_sel.clear()
		show_screen(item[0])
		await get_tree().process_frame
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var img: Image = get_viewport().get_texture().get_image()
		var path := "%s/%s.png" % [SHOT_DIR, item[4]]
		img.save_png(path)
		print("SHOT ", path)
	App.lang = "ar"
	App.currency = "EGP"
	App.country = "EG"
	get_tree().quit()

func _snap(name: String) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img: Image = get_viewport().get_texture().get_image()
	img.save_png("%s/%s.png" % [SHOT_DIR, name])
	print("SHOT ", name)

func _policy(sm, dt: float) -> Dictionary:
	# a decent human: reads the opponent late, blocks swings, punishes recovery
	var d: float = absf(sm.a.x - sm.p.x)
	var inp := {"move": 0.0, "light": false, "heavy": false, "kick": false, "block": false}
	if sm.a.state == "attack" and sm.a.t < 0.30 and d <= 1.45 and sm.p.stam > 20.0:
		inp["block"] = true
		return inp
	var opening: bool = sm.a.state == "hit" or sm.a.state == "guardbreak" or (sm.a.state == "attack" and sm.a.t > 0.45)
	if opening and d <= float(Sim.ATK["heavy"]["range"]) and sm.p.stam >= float(Sim.ATK["heavy"]["stam"]) and sm.p.cd <= 0.0:
		inp["heavy"] = true
		return inp
	if d > 1.02:
		inp["move"] = signf(sm.a.x - sm.p.x)
	elif sm.p.cd <= 0.0:
		if sm.a.state == "block":
			inp["kick"] = true
		else:
			inp["light"] = true
	return inp


func _capture_fight() -> void:
	DirAccess.make_dir_recursive_absolute(SHOT_DIR)
	App.lang = "ar"
	App.currency = "EGP"
	App.country = "EG"
	_sel_fighter = 0
	show_screen("roster")
	await _snap("25-roster")
	show_screen("fight")
	await get_tree().process_frame
	var f: Control = _top_screen()
	f.set_process(false)
	var d := 1.0 / 60.0
	for i in range(20):
		f.drive(d, {})
	await _snap("26-fight-ready")

	var got := {"block": false, "heavy": false, "guardbreak": false}
	var steps := 0
	while not f.sim.over and steps < 3700:
		f.drive(d, _policy(f.sim, d))
		steps += 1
		if not got["block"] and f.sim.a.blocked >= 1:
			got["block"] = true
			await _snap("27-fight-block")
		if not got["heavy"] and f.sim.p.heavies >= 1 and f.sim.p.kind == "heavy" and f.sim.p.t < 0.34:
			got["heavy"] = true
			await _snap("28-fight-heavy")
	for i in range(40):
		f.drive(d, {})
	await _snap("29-fight-ko")
	print("MATCH sec=%.1f won=%s reason=%s p_hits=%d a_hits=%d p_hp=%.0f a_hp=%.0f p_blocks=%d a_blocks=%d p_whiffs=%d a_whiffs=%d p_dodges=%d a_dodges=%d combo=%d" % [
		f.sim.sim_t, f.sim.won, f.sim.end_reason, f.sim.p.hits, f.sim.a.hits, f.sim.p.hp, f.sim.a.hp,
		f.sim.p.blocked, f.sim.a.blocked, f.sim.p.whiffs, f.sim.a.whiffs, f.sim.p.dodges, f.sim.a.dodges, f.sim.best_combo])
	# a second, harder read: pure mash, to show it does not win
	show_screen("fight")
	await get_tree().process_frame
	var g: Control = _top_screen()
	g.set_process(false)
	var mash_steps := 0
	while not g.sim.over and mash_steps < 3700:
		var dd: float = absf(g.sim.a.x - g.sim.p.x)
		var mi := {"move": 0.0, "light": false, "heavy": false, "kick": false, "block": false}
		if dd > 1.02:
			mi["move"] = signf(g.sim.a.x - g.sim.p.x)
		else:
			mi["light"] = true
		g.drive(d, mi)
		mash_steps += 1
	print("MASH sec=%.1f won=%s reason=%s p_hits=%d a_hits=%d p_hp=%.0f a_hp=%.0f" % [
		g.sim.sim_t, g.sim.won, g.sim.end_reason, g.sim.p.hits, g.sim.a.hits, g.sim.p.hp, g.sim.a.hp])
	await _snap("30-fight-mash-end")
	get_tree().quit()


func _capture_clip() -> void:
	var dir := "/downloads/vortx-fight-frames"
	DirAccess.make_dir_recursive_absolute(dir)
	App.lang = "ar"
	App.currency = "EGP"
	App.country = "EG"
	_sel_fighter = 0
	show_screen("fight")
	await get_tree().process_frame
	var f: Control = _top_screen()
	f.set_process(false)
	var d := 1.0 / 20.0
	var frames := 260
	var n := 0
	for i in range(frames):
		f.drive(d, _policy(f.sim, d))
		await RenderingServer.frame_post_draw
		var img: Image = get_viewport().get_texture().get_image()
		img.resize(540, 960, Image.INTERPOLATE_BILINEAR)
		img.save_jpg("%s/f%03d.jpg" % [dir, n], 0.72)
		n += 1
		if f.sim.over:
			break
	print("CLIP frames=", n, " sec=%.1f over=%s won=%s" % [f.sim.sim_t, f.sim.over, f.sim.won])
	get_tree().quit()


# ---------------- shared pieces ----------------
func _frame(top: int = 34, side: int = 18, sep: int = 14, scrollable: bool = false) -> VBoxContainer:
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", side)
	m.add_theme_constant_override("margin_right", side)
	m.add_theme_constant_override("margin_top", top)
	m.add_theme_constant_override("margin_bottom", 12)
	var v := UI.vbox(sep)
	m.add_child(v)
	if scrollable:
		# a page whose height depends on state - the claim panel grows when a
		# condition is revealed - scrolls rather than pushing its own controls off
		# the bottom of the screen
		var sc := ScrollContainer.new()
		sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		m.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sc.add_child(m)
		_frame_root = sc
	else:
		m.set_anchors_preset(Control.PRESET_FULL_RECT)
		_frame_root = m
	return v

func _demo_note(txt: String) -> Control:
	var s := txt
	return UI.wrap_lab(s, 12, Color(UI.MUTED.r, UI.MUTED.g, UI.MUTED.b, 0.8))

func _header(title: String, back: String = "home", sub: String = "") -> Control:
	var h := UI.hbox(10)
	h.add_child(_c_icon_button("back", CargoUI.INK, func(): show_screen(back)))
	var v := UI.vbox(0)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(UI.lab(title, 23, UI.TXT, true))
	if sub != "":
		v.add_child(UI.lab(sub, 12, UI.MUTED))
	h.add_child(v)
	return h

func _pill_button(icon_kind: String, txt: String, bg: Color, fg: Color, min_w: float) -> Button:
	var b := UI.button("", bg, fg, 15, 40, 14, true)
	b.custom_minimum_size = Vector2(min_w, 40)
	var c := CenterContainer.new()
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var h := UI.hbox(6)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(UI.Icon.new(icon_kind, 16.0, Color(1, 1, 1, 0.9) if icon_kind != "gem" and icon_kind != "coin" else UI.MUTED))
	var l := UI.lab(txt, 15, fg, true)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(l)
	c.add_child(h)
	b.add_child(c)
	return b

func _top_bar() -> Control:
	var h := UI.hbox(8)
	var g := _c_pill("gem", App.int_gems(), func(): show_screen("gems"))
	h.add_child(g)
	var c := _c_pill("coin", App.count(App.coins), func(): show_screen("coins"), Color("4fae2e"))
	h.add_child(c)
	var gd := _c_pill("chest", App.count(App.gold), func(): show_screen("levels"), Color("b8860b"))
	h.add_child(gd)
	h.add_child(UI.grow())
	h.add_child(_c_icon_button("trophy", Color("e08c14"), func(): show_screen("board")))
	h.add_child(_c_icon_button("gear", CargoUI.INK, func(): show_screen("settings")))
	return h

func _bottom_bar(active: String) -> Control:
	var p := CargoUI.panel(Color("efe7f4"), 26, 8, Color("ffffff"), 3)
	var h := UI.hbox(6)
	for it in [["tasks", "tasks"], ["referrals", "referrals"], ["levels", "levels"]]:
		var cell := CenterContainer.new()
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var k: String = it[0]
		var on: bool = k == active
		var disc := UI.circle(Color("ffd75e") if on else Color("ded3ea"), 46, UI.Icon.new(it[1], 28, CargoUI.INK))
		var btn := Button.new()
		btn.flat = true
		btn.custom_minimum_size = Vector2(52, 52)
		btn.pressed.connect(func(): show_screen(k))
		disc.add_child(btn)
		cell.add_child(disc)
		h.add_child(cell)
	CargoUI.body(p).add_child(h)
	return p

func _splash() -> Control:
	var v := _frame(0, 26, 10)
	v.add_child(UI.spacer(180))
	var box := UI.vbox(10)
	var halo := CargoUI.disc(128, Color(1, 1, 1, 0.12), "", Color.WHITE, 0)
	var ch := CenterContainer.new()
	ch.add_child(CargoUI.chest("gold", 96))
	halo.add_child(ch)
	var mh := CenterContainer.new()
	mh.add_child(halo)
	box.add_child(mh)
	var word := UI.lab("EG SORT", 54, CargoUI.WHITE, true)
	word.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(word)
	var tag := CargoUI.label(App.t("tagline"), 17, Color(1, 1, 1, 0.85), true)
	tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(tag)
	# progress, so a second of building behind the splash never looks like a freeze
	_splash_note = CargoUI.label("", 15, Color(1, 1, 1, 0.85), true)
	_splash_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_splash_note)
	v.add_child(box)
	v.add_child(UI.grow())
	if not _cache_ready:
		_prebuild_all()
	return _frame_root


func _signin() -> Control:
	var v := _frame(56, 22, 12)

	# brand mark, same halo + wordmark as home so the first screen feels like the app
	var halo := CargoUI.disc(112, Color(1, 1, 1, 0.12), "", Color.WHITE, 0)
	var ch := CenterContainer.new()
	ch.add_child(CargoUI.chest("gold", 84))
	halo.add_child(ch)
	var mh := CenterContainer.new()
	mh.add_child(halo)
	v.add_child(mh)
	var word := UI.lab("EG SORT", 44, CargoUI.WHITE, true)
	word.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(word)
	v.add_child(UI.spacer(10))

	var card := CargoUI.panel(CargoUI.CREAM, 28, 18)
	var cv := UI.vbox(12)
	var title := CargoUI.label(App.t("create_account"), 26, CargoUI.INK, true)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cv.add_child(title)
	var sub := CargoUI.wrap(App.t("signin_sub"), 13, Color("6b5a7d"))
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cv.add_child(sub)

	# Google stays white: that is the platform convention for this button
	var gb := Button.new()
	gb.text = App.t("google_btn")
	gb.custom_minimum_size = Vector2(0, 58)
	gb.add_theme_font_size_override("font_size", 18)
	gb.add_theme_color_override("font_color", Color("1f2430"))
	gb.add_theme_color_override("font_hover_color", Color("1f2430"))
	gb.add_theme_color_override("font_pressed_color", Color("1f2430"))
	var f := UI.font_bold()
	if f != null:
		gb.add_theme_font_override("font", f)
	var gsb := StyleBoxFlat.new()
	gsb.bg_color = Color("ffffff")
	gsb.set_corner_radius_all(16)
	gsb.set_border_width_all(2)
	gsb.border_color = Color("e2d8ef")
	gsb.shadow_color = Color(0, 0, 0, 0.14)
	gsb.shadow_size = 5
	gsb.shadow_offset = Vector2(0, 3)
	gb.add_theme_stylebox_override("normal", gsb)
	var gh := gsb.duplicate()
	gh.bg_color = Color("f6f1fb")
	gb.add_theme_stylebox_override("hover", gh)
	gb.add_theme_stylebox_override("pressed", gh)
	gb.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	# disabled is the "signing in" state: keep it legible, not greyed out
	var gd := gsb.duplicate()
	gd.bg_color = Color("f6f1fb")
	gb.add_theme_stylebox_override("disabled", gd)
	gb.add_theme_color_override("font_disabled_color", Color("1f2430"))
	gb.pressed.connect(_google_pressed)
	_acct_btn = gb
	cv.add_child(gb)

	# the fallback for a link that did not carry: the invite code can be typed
	# here, before the account exists, and it attaches once the account does
	cv.add_child(CargoUI.label(App.t("ref_code_field"), 12, Color("6b5a7d"), true))
	_invite_le = _c_field("EGS-0000", App.pending_invite_code, 15)
	# the code is Latin and has to be read back character by character: the theme's
	# handwriting face turns it into a scrawl
	var cfont := load("res://fonts/Signage-Bold.ttf")
	if cfont != null:
		_invite_le.add_theme_font_override("font", cfont)
		_invite_le.add_theme_font_override("font_placeholder", cfont)
	_invite_le.layout_direction = Control.LAYOUT_DIRECTION_LTR
	cv.add_child(_invite_le)
	# an invite that is typed but not attached says so, rather than looking as if
	# it had been counted
	# the line right under the field: the same face and size as the other helper
	# text on this screen, red only when the code is actually malformed
	_invite_status_lbl = CargoUI.wrap("", 13, Color("6b5a7d"))
	_invite_status_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_invite_le.text_changed.connect(_on_invite_typed)
	_invite_validate()
	cv.add_child(_invite_status_lbl)

	# the three states live here: nothing else on this card moves
	_acct_note = CargoUI.wrap("", 13, Color("6b5a7d"))
	_acct_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cv.add_child(_acct_note)
	_acct_uid = CargoUI.wrap("", 11, Color("8a7a9c"))
	_acct_uid.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cv.add_child(_acct_uid)
	_acct_err = CargoUI.wrap("", 10, Color("b03030"))
	_acct_err.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cv.add_child(_acct_err)
	_acct_sync_lbl = CargoUI.wrap("", 10, Color("8a7a9c"))
	_acct_sync_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cv.add_child(_acct_sync_lbl)
	if App.cloud_uid != "":
		_acct_state = "ok"
	_acct_refresh()

	var fine := CargoUI.wrap(App.t("terms"), 11, Color("8a7a9c"))
	fine.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cv.add_child(fine)
	CargoUI.body(card).add_child(cv)
	v.add_child(card)

	var c := CargoUI.panel(Color("ffffff"), 22, 12, Color("e2d8ef"), 2)
	var cv2 := UI.vbox(6)
	var hh := UI.hbox(8)
	hh.add_child(CargoUI.disc(36, Color("f6ecff"), "key", Color("6b3fb0"), 24))
	var ot := CargoUI.label(App.t("one_account_title"), 15, CargoUI.INK, true)
	ot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hh.add_child(ot)
	cv2.add_child(hh)
	cv2.add_child(CargoUI.wrap(App.t("one_account_body"), 12, Color("6b5a7d")))
	CargoUI.body(c).add_child(cv2)
	v.add_child(c)
	v.add_child(UI.grow())
	return _frame_root


# ---------------- cloud identity ----------------
# The account card is the only place in the app that talks to Firebase.
# One control starts sign-in; the card reports the three states and, on
# failure, the plugin's own error text untranslated.

func _restore_session() -> bool:
	var p = _cloud()
	if p == null:
		return false
	var uid: String = str(p.currentUid())
	if uid == "":
		return false
	App.cloud_uid = uid
	App.cloud_email = str(p.currentEmail())
	App.save_prefs()
	p.loadBalance()
	p.loadConfig()
	return true


func _cloud():
	if _cloud_ref != null:
		return _cloud_ref
	if not Engine.has_singleton("VortxCloud"):
		return null
	_cloud_ref = Engine.get_singleton("VortxCloud")
	_cloud_ref.connect("signed_in", Callable(self, "_on_signed_in"))
	_cloud_ref.connect("sign_in_failed", Callable(self, "_on_sign_in_failed"))
	_cloud_ref.connect("self_written", Callable(self, "_on_self_written"))
	_cloud_ref.connect("self_read", Callable(self, "_on_self_read"))
	_cloud_ref.connect("cloud_error", Callable(self, "_on_cloud_error"))
	_cloud_ref.connect("balance_loaded", Callable(self, "_on_balance_loaded"))
	_cloud_ref.connect("credit_done", Callable(self, "_on_credit_done"))
	_cloud_ref.connect("config_loaded", Callable(self, "_on_config_loaded"))
	_cloud_ref.connect("board_loaded", Callable(self, "_on_board_loaded"))
	_cloud_ref.connect("board_written", Callable(self, "_on_board_written"))
	_cloud_ref.connect("withdrawal_sent", Callable(self, "_on_withdrawal_sent"))
	_cloud_ref.connect("withdrawal_cancelled", Callable(self, "_on_withdrawal_cancelled"))
	_cloud_ref.connect("hold_loaded", Callable(self, "_on_hold_loaded"))
	_cloud_ref.connect("signature_checked", Callable(self, "_on_signature_checked"))
	_cloud_ref.connect("progress_loaded", Callable(self, "_on_progress_loaded"))
	_cloud_ref.connect("progress_written", Callable(self, "_on_progress_written"))
	# a build whose plugin predates the withdrawal history simply has no signal
	# to give: the logs then stay empty rather than the app erroring on connect
	if _cloud_ref.has_signal("withdrawals_loaded"):
		_cloud_ref.connect("withdrawals_loaded", Callable(self, "_on_withdrawals_loaded"))
	if _cloud_ref.has_signal("referrals_loaded"):
		_cloud_ref.connect("referrals_loaded", Callable(self, "_on_referrals_loaded"))
	if _cloud_ref.has_signal("invite_attached"):
		_cloud_ref.connect("invite_attached", Callable(self, "_on_invite_attached"))
	if _cloud_ref.has_signal("my_invite_loaded"):
		_cloud_ref.connect("my_invite_loaded", Callable(self, "_on_my_invite_loaded"))
	return _cloud_ref


# a silent restore attempt at launch. If it finds nothing the player picks an
# account on the sign-in screen; it never blocks the app from opening.
func _silent_restore() -> void:
	if App.cloud_uid != "":
		return
	var p = _cloud()
	if p == null:
		return
	_acct_state = "busy"
	p.signIn()


func _google_pressed() -> void:
	var p = _cloud()
	if p == null:
		_acct_state = "err"
		_acct_error = "VortxCloud plugin not available in this build"
		_acct_refresh()
		return
	_acct_state = "busy"
	_acct_error = ""
	_acct_sync = ""
	_acct_refresh()
	p.signIn()


func _on_signed_in(uid: String, email: String) -> void:
	# my own code goes up as soon as there is an account, so a friend who signs up
	# later always finds a code document to reference
	var pc = _cloud()
	if pc != null and pc.has_method("writeCode") and not _code_published:
		_code_published = true
		pc.writeCode(App.referral_code_get())
	_attach_pending_invite()
	_acct_state = "ok"
	_acct_error = ""
	App.cloud_uid = uid
	App.cloud_email = email
	App.save_prefs()
	if _cloud() != null:
		_cloud().loadProgress()
	_acct_refresh()
	_cloud_sync()
	var p = _cloud()
	if p != null:
		p.loadBalance()
		p.loadConfig()


# an invite is attached exactly once, by the invited player. The rules make the
# referral document's id the player's own uid, so a retry can only ever succeed
# once and can never attribute a person twice.
#
# The retry exists for the launch case: a friend signs up before the inviter's
# device has published a code, the lookup finds nothing, and the invite would be
# lost for ever. The code is kept on the device and the attach is tried again on
# every open, for a week, until a referral document exists for this player.
# A code we can judge: two groups of letters and digits with a dash between them,
# which is the shape the app issues (VORTX-XXXX). Anything else is malformed and
# can be called wrong. A well-formed code that the database does not have yet is
# NOT wrong - the inviter's device may simply not have published it - so that one
# says we cannot find it and that we will keep trying.
func _invite_code_well_formed(code: String) -> bool:
	var re := RegEx.new()
	re.compile("^[A-Z0-9]{3,8}-[A-Z0-9]{3,8}$")
	return re.search(code.strip_edges().to_upper()) != null


func _on_invite_typed(_txt: String) -> void:
	_invite_validate()


func _invite_validate() -> void:
	if _invite_status_lbl == null:
		return
	var code := ""
	if _invite_le != null:
		code = _invite_le.text.strip_edges().to_upper()
	if App.invite_attached:
		_invite_status_lbl.text = App.t("invite_done")
		_invite_status_lbl.add_theme_color_override("font_color", Color("1f7a3d"))
	elif code == "":
		# optional, and it has to look optional: this field must never read as a gate
		_invite_status_lbl.text = App.t("invite_optional")
		_invite_status_lbl.add_theme_color_override("font_color", Color("6b5a7d"))
	elif not _invite_code_well_formed(code):
		_invite_status_lbl.text = App.t("invite_bad_format")
		_invite_status_lbl.add_theme_color_override("font_color", Color("c0392b"))
	else:
		_invite_status_lbl.text = App.t("invite_not_found")
		_invite_status_lbl.add_theme_color_override("font_color", Color("6b5a7d"))


func _attach_pending_invite() -> void:
	# a code can arrive from the link (vortx://invite?code=XXXX) as well as from the
	# field. Either way it is saved and then attached exactly once.
	var pc0 = _cloud()
	if pc0 != null and pc0.has_method("initialInvite"):
		var from_link := str(pc0.initialInvite()).strip_edges()
		if from_link != "":
			App.invite_save_code(from_link)
	if _invite_le != null and _invite_le.text.strip_edges() != "":
		App.invite_save_code(_invite_le.text)
	if App.pending_invite_code == "" or App.invite_attached:
		return
	if not App.invite_retry_due():
		return
	var p = _cloud()
	if p == null:
		return
	# is there already a referral for me? then it landed on an earlier open and
	# there is nothing left to do
	if p.has_method("loadMyInvite"):
		p.loadMyInvite()
		return
	if p.has_method("attachInvite"):
		p.attachInvite(App.pending_invite_code, App.user_name())


# the invited player's welcome, once: the receipt name is fixed per player, and a
# receipt that already exists is refused by the rules, so a reinstall cannot pay
# it twice.
# the answer to "do I already have a referral?" - if yes, stop trying for ever
func _on_my_invite_loaded(status: String) -> void:
	if status != "":
		App.invite_attached = true
		App.save_prefs()
		_invite_validate()
		return
	var p = _cloud()
	if p != null and p.has_method("attachInvite") and App.invite_retry_due():
		p.attachInvite(App.pending_invite_code, App.user_name())


func _on_invite_attached(status: String) -> void:
	if status != "":
		App.invite_attached = true
		App.save_prefs()
		_invite_validate()
	if status == "" or App.welcome_paid or App.cloud_uid == "":
		return
	var p = _cloud()
	if p == null or not p.has_method("credit"):
		return
	App.welcome_paid = true
	App.save_prefs()
	p.credit(App.INVITE_WELCOME, 0.0, 0, "%s_welcome" % App.cloud_uid)


func _on_sign_in_failed(msg: String) -> void:
	_acct_state = "err"
	_acct_error = msg
	_acct_refresh()


func _on_self_written(path: String) -> void:
	_acct_sync = "wrote " + path
	_acct_refresh()
	var p = _cloud()
	if p != null:
		p.readSelf()


func _on_self_read(payload: String) -> void:
	_acct_sync = "read back " + payload
	_acct_refresh()


func _on_cloud_error(msg: String) -> void:
	_acct_state = "err"
	_acct_error = msg
	_acct_refresh()
	var low := msg.to_lower()
	var transport := low.contains("unavailable") or low.contains("network") \
		or low.contains("timeout") or low.contains("resolve") \
		or low.contains("connect") or low.contains("offline")
	if transport:
		App.net = false
	if _flushing:
		var rid := _flush_rid
		_flushing = false
		_flush_rid = ""
		if low.contains("exists"):
			# the server already has this receipt: it landed, it is not lost
			_take_pending(rid)
			_flush_queue()
		else:
			# anything else waits for the next launch or the retry button
			# rather than looping against a server that will keep saying no
			_flush_blocked = true
	_refresh_offline_strip()


func _cloud_sync() -> void:
	var p = _cloud()
	if p == null:
		return
	_acct_sync = "writing game/" + App.cloud_uid
	_acct_refresh()
	p.writeSelf(App.cloud_state())


func _on_balance_loaded(gems: int, coins: float, gold_amt: int, path: String) -> void:
	# the server is the truth: the local file is only a cache of this
	App.gems = gems
	App.coins = coins
	App.gold = gold_amt
	App.save_prefs()
	_acct_sync = "balance from " + path
	_publish_board()
	if _acct_sync_lbl != null:
		_acct_sync_lbl.text = _acct_sync
	if _current == "home" or _current == "tasks":
		show_screen(_current)


func _on_config_loaded(payload: String) -> void:
	var parsed: Variant = JSON.parse_string(payload)
	if parsed is Dictionary:
		var d: Dictionary = parsed
		var link := str(d.get("channel_url", "")).strip_edges()
		if link != "":
			App.channel_url = link
		var dl := str(d.get("download_url", "")).strip_edges()
		if dl != "":
			App.download_url = dl
		App.maintenance = str(d.get("maintenance", "false")).to_lower() == "true"
		App.maintenance_msg = str(d.get("maintenance_message", "")).strip_edges()
		var sid := str(d.get("season_id", App.season_id)).strip_edges()
		if sid != "":
			App.season_id = sid
		var se := _config_unix(d.get("season_end_at", null))
		if se > 0.0:
			App.season_end = se
		var raw_pt: Variant = d.get("prize_table", null)
		var pt := _config_list(raw_pt)
		if not pt.is_empty():
			App.prize_table = pt
		var pp := _config_num(d.get("prize_pool", null))
		if pp > 0.0:
			App.prize_pool_declared = pp
		# the withdrawal condition: one switch and one number, both his to change
		# from the config document. Absent means on at 30, never silently off.
		App.withdraw_condition = str(d.get("withdraw_condition", "true")).to_lower() != "false"
		var dpb := _config_num(d.get("withdraw_days_per_band", null))
		if dpb >= 1.0:
			App.withdraw_days_per_band = int(dpb)
		# what arrived, in what shape: an empty config and a misread one look the
		# same on screen, so they must not look the same in the log
		var pt_shape := "missing"
		if raw_pt is Array:
			pt_shape = "array"
		elif raw_pt is String:
			pt_shape = "json string"
		elif raw_pt is Dictionary:
			pt_shape = "wrapped"
		print("CFG prize_table: %d entries from %s; prize_pool %.2f; season_end_at %.0f" %
			[App.prize_table.size(), pt_shape, App.prize_pool_declared, App.season_end])
		if not App.prize_table.is_empty() and not App.prize_table_ok():
			_boot("prize table does not add up to the pool; not showing per-rank amounts")
		App.save_prefs()


# a timestamp arrives as an epoch number, an ISO string, or a Firestore
# timestampValue map, depending on how the field was written
func _config_unix(v: Variant) -> float:
	if v == null:
		return 0.0
	if v is float or v is int:
		return float(str(v))
	if v is Dictionary:
		var dd: Dictionary = v
		return _config_unix(dd.get("timestampValue", dd.get("integerValue", null)))
	var txt := str(v).strip_edges()
	if txt == "":
		return 0.0
	if txt.is_valid_float():
		return txt.to_float()
	if txt.contains("T"):
		var iso := txt.replace("Z", "")
		if iso.length() > 19:
			iso = iso.substr(0, 19)
		return Time.get_unix_time_from_datetime_string(iso)
	return 0.0


# The prize table as the database might have written it: a real array of
# numbers, an array of Firestore wrappers, or a string holding the JSON array
# (which is what an older build of the plugin produced, and what a console paste
# produces). All three are accepted.
func _config_list(v: Variant) -> Array:
	if v == null:
		return []
	if v is Array:
		var out0: Array = []
		for e in (v as Array):
			out0.append(_config_scalar(e))
		return out0
	if v is Dictionary:
		var dd: Dictionary = v
		if dd.has("arrayValue"):
			var av: Dictionary = dd["arrayValue"]
			return _config_list(av.get("values", []))
		if dd.has("values"):
			var out: Array = []
			for e in (dd["values"] as Array):
				out.append(_config_scalar(e))
			return out
		return []
	var txt := str(v).strip_edges()
	var parsed: Variant = JSON.parse_string(txt)
	if parsed is Array:
		var out1: Array = []
		for e in (parsed as Array):
			out1.append(_config_scalar(e))
		return out1
	# a bare list of numbers without brackets, which is what a copy-paste of the
	# console's array sometimes looks like
	if txt.contains(",") and not txt.begins_with("{"):
		var out2: Array = []
		for part in txt.replace("[", "").replace("]", "").split(","):
			var p := part.strip_edges()
			if p.is_valid_float():
				out2.append(p.to_float())
		if not out2.is_empty():
			return out2
	return []


# one element of a Firestore array: {"integerValue": "1000"} is 1000
# A number as the database might have written it: int64, double, a numeric
# string, or a Firestore REST wrapper around either. The distinction between an
# int and a double is the thing most likely to break this quietly, so both are
# accepted everywhere a number is read.
func _config_num(v: Variant) -> float:
	if v == null:
		return 0.0
	if v is float or v is int:
		return float(v)
	if v is bool:
		return 1.0 if v else 0.0
	if v is Dictionary:
		var dd: Dictionary = v
		for k in ["integerValue", "doubleValue", "timestampValue", "value"]:
			if dd.has(k):
				return _config_num(dd[k])
		return 0.0
	var txt := str(v).strip_edges()
	if txt.is_valid_float():
		return txt.to_float()
	if txt.is_valid_int():
		return float(txt.to_int())
	return 0.0


func _config_scalar(e: Variant) -> Variant:
	if e is Dictionary:
		var dd: Dictionary = e
		if dd.has("integerValue"):
			return int(str(dd["integerValue"]))
		if dd.has("doubleValue"):
			return float(str(dd["doubleValue"]))
		if dd.has("stringValue"):
			return str(dd["stringValue"])
	return e


# ---- the live board ----
# The rows are whatever the database returned in star order. Nothing here
# invents a name or a number, and an empty board says it is empty.
func _load_board() -> void:
	var p = _cloud()
	if p == null or App.cloud_uid == "" or not App.net:
		return
	p.loadBoard(App.season_id if App.season_id != "" else "s1")


func _on_board_loaded(season: String, payload: String) -> void:
	var parsed: Variant = JSON.parse_string(payload)
	if parsed is Array:
		App.board_rows = parsed
		_boot("board %s rows %d" % [season, (parsed as Array).size()])
		if _current == "board":
			show_screen("board")


func _on_board_written(season: String) -> void:
	_boot("board entry written for " + season)


func _on_withdrawal_sent(id: String) -> void:
	# the claim and its hold landed together, or the rules refused both
	App.hold_id = id
	App.hold_amount = _pending_amount
	App.hold_kind = _pending_kind
	show_screen(_route())
	_toast(App.t("request_ok"))



func _on_hold_loaded(id: String, amount: float) -> void:
	# the server is the truth about the lock, not this app
	var had := App.hold_id
	App.hold_id = id
	App.hold_amount = amount
	if had != "" and id == "":
		# the claim was settled or cancelled. A cancel is the player's own action
		# and keeps the days he earned; anything else means it was paid, and the
		# days it took are spent. Recording that here is what stops a device that
		# still holds an old count from pushing it back afterwards.
		if not _cancel_requested:
			App.act_paid_reset()
			App.save_prefs()
			_push_progress()
		_cancel_requested = false
		_flush_blocked = false
		_flush_queue()
	if had != id and (_route() == "gems" or _route() == "coins"):
		show_screen(_route())


# the account's copy of task progress and the referral code. Loaded once after
# sign-in; an empty answer means the account has none yet, so the local file is
# pushed up rather than overwritten.
func _on_progress_loaded(payload: String) -> void:
	if App.apply_progress(payload):
		_boot("progress came back from the account")
		show_screen(_route())
		return
	_push_progress()


func _on_progress_written(_uid: String) -> void:
	_boot("progress written to the account")


func _push_progress() -> void:
	if App.cloud_uid == "":
		return
	var p = _cloud()
	if p == null or not App.net:
		return
	p.writeProgress(App.progress_json())


func _on_withdrawal_cancelled(_id: String) -> void:
	App.hold_id = ""
	App.hold_amount = 0.0
	_cancel_requested = false
	_flush_blocked = false
	show_screen(_route())
	_toast(App.t("hold_cancelled"))


func _cancel_hold() -> void:
	var p = _cloud()
	if p == null or App.hold_id == "":
		return
	_cancel_requested = true
	p.cancelWithdrawal(App.hold_id)
	_toast(App.t("wd_sent"))


var _published_stars := -1

# the player's own row, published when his star count actually changes rather
# than on every balance read
func _publish_board() -> void:
	var p = _cloud()
	if p == null or App.cloud_uid == "" or not App.net:
		return
	var st := App.stars_now()
	if st == _published_stars:
		return
	_published_stars = st
	p.writeBoardEntry(App.season_id if App.season_id != "" else "s1", App.user_name(), st)


func _on_credit_done(receipt: String, gems: int, coins: float) -> void:
	_boot("credit %s %d gems %.2f coins" % [receipt, gems, coins])
	var waited := _take_pending(receipt)
	_flushing = false
	_flush_rid = ""
	var p = _cloud()
	if p != null:
		p.loadBalance()
	# a reward that had to wait for a connection says so when it lands, instead
	# of quietly changing a number the player is not watching
	if waited:
		_toast(App.t("net_landed"))
	_refresh_offline_strip()
	# a credit means a task or a chest moved: the account's copy follows
	_push_progress()
	_flush_queue()


# every payout and every spend goes through here, one receipt per action.
# A payout is queued first and sent from the queue: the receipt name is fixed at
# this line, so a payout that waited for a connection still carries the name it
# was born with, and the server refuses the second copy of it.
func _cloud_credit(gems: int, coins: float, gold_amt: int, slot: String) -> bool:
	var p = _cloud()
	if p == null or App.cloud_uid == "":
		return false
	App.queue_credit(gems, coins, gold_amt, _receipt_id(slot), slot)
	_flush_queue()
	return true


# a spend is never queued: it either happens now or it is refused out loud.
# An open claim no longer freezes the balance - the rules protect the claimed
# amount, not the whole account - so spending is not blocked by one.
func _cloud_spend(gems: int, coins: float, gold_amt: int, slot: String) -> bool:
	var p = _cloud()
	if p == null or App.cloud_uid == "":
		return false
	if not App.net:
		return false
	var rid := _receipt_id(slot)
	p.spend(gems, coins, gold_amt, rid)
	return true


# a purchase is once and for all, so it carries no day; a daily action does
func _receipt_id(slot: String) -> String:
	if slot.begins_with("upg_"):
		return "%s_%s" % [App.cloud_uid, slot]
	return "%s_%s_%s" % [App.cloud_uid, App.today_key(), slot]


# the four chests on the daily track pay 100 gems each, once per day
func _claim_chests(pct: int) -> void:
	var dirty := false
	for m in [25, 50, 75, 100]:
		if pct < m:
			continue
		var key := "%s_chest%d" % [App.today_key(), m]
		if App.chest_claimed.has(key):
			continue
		if _cloud_credit(100, 0.0, 0, "chest%d" % m):
			App.chest_claimed[key] = true
			# the chest at the end of the bar is the one that carries a star
			if m == 100:
				App.chest_stars += 1
			dirty = true
	if dirty:
		App.save_prefs()


func _buy_upgrade(id: String) -> void:
	for u in App.UPGRADES:
		if str(u["id"]) != id:
			continue
		if App.owns(id) or App.gold < int(u["price"]):
			return
		var paid := _cloud_spend(0, 0.0, int(u["price"]), "upg_" + id)
		if not paid:
			# with an account the server has to take the gold. A spend that the
			# rules refused - no connection - never turns into a free upgrade
			# taken off a local number
			if App.cloud_uid != "":
				_toast(App.t("net_spend_refused"))
				return
			App.gold -= int(u["price"])
		App.upgrades[id] = true
		App.save_prefs()
		show_screen("levels")
		return


func _acct_refresh() -> void:
	if _acct_btn == null or _acct_note == null:
		return
	match _acct_state:
		"busy":
			_acct_btn.visible = true
			_acct_btn.disabled = true
			_acct_btn.text = App.t("signing_in")
			_acct_note.text = ""
			_acct_uid.text = ""
		"ok":
			_acct_btn.visible = false
			_acct_note.text = App.t("signed_in_as") + " " + App.cloud_email
			# never print a placeholder where the id should be
			_acct_uid.text = (App.t("player_id") + ": " + App.cloud_uid) if App.cloud_uid != "" else ""
		_:
			_acct_btn.visible = true
			_acct_btn.disabled = false
			_acct_btn.text = App.t("google_btn")
			_acct_note.text = ""
			_acct_uid.text = ""
	_acct_note.visible = _acct_state == "ok"
	_acct_uid.visible = _acct_state == "ok"
	_acct_err.text = _acct_error
	_acct_err.visible = _acct_error != ""
	_acct_sync_lbl.text = _acct_sync
	_acct_sync_lbl.visible = _acct_sync != ""


func _c_icon_button(kind: String, col: Color, cb: Callable) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(42, 42)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("ffffff")
	sb.set_corner_radius_all(21)
	sb.set_border_width_all(2)
	sb.border_color = Color("e2d8ef")
	sb.shadow_color = Color(0, 0, 0, 0.18)
	sb.shadow_size = 4
	sb.shadow_offset = Vector2(0, 2)
	b.add_theme_stylebox_override("normal", sb)
	var hov := sb.duplicate()
	hov.bg_color = Color("f6f1fb")
	b.add_theme_stylebox_override("hover", hov)
	b.add_theme_stylebox_override("pressed", hov)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	var dis := sb.duplicate()
	dis.bg_color = Color("e7ddf2")
	dis.border_color = Color("d9cdea")
	dis.shadow_size = 0
	b.add_theme_stylebox_override("disabled", dis)
	var c := CenterContainer.new()
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.add_child(UI.Icon.new(kind, 20.0, col))
	b.add_child(c)
	b.pressed.connect(cb)
	return b


func _c_pill(icon: String, text: String, cb: Callable = Callable(), icon_col: Color = CargoUI.INK) -> Control:
	var p := CargoUI.panel(Color("ffffff"), 18, 7, Color("e2d8ef"), 2)
	var h := UI.hbox(6)
	h.add_child(UI.Icon.new(icon, 18, icon_col))
	h.add_child(CargoUI.label(text, 15, CargoUI.INK, true))
	CargoUI.body(p).add_child(h)
	if cb.is_valid():
		p.mouse_filter = Control.MOUSE_FILTER_STOP
		p.gui_input.connect(func(e: InputEvent):
			if e is InputEventMouseButton and e.pressed:
				cb.call())
	return p


func _home() -> Control:
	var v := _frame(12, 14, 10)
	v.add_child(_top_bar())
	if not App.net or not App.pending.is_empty():
		v.add_child(_offline_strip())

	# weekly prize banner - real content, tappable, opens the leaderboard
	var hero := CargoUI.panel(CargoUI.CREAM, 26, 14)
	hero.mouse_filter = Control.MOUSE_FILTER_STOP
	hero.gui_input.connect(func(e: InputEvent):
		if e is InputEventMouseButton and e.pressed:
			show_screen("board"))
	var hv := UI.vbox(6)
	var hh := UI.hbox(8)
	hh.add_child(UI.Icon.new("trophy", 20.0, Color("e08c14")))
	hh.add_child(CargoUI.label(App.t("hero_title"), 15, CargoUI.INK, true))
	hh.add_child(UI.grow())
	# the pill is a countdown only while a season is actually running. With no
	# end time in the config there is nothing to count, and a pill reading "ends
	# in 0 hours" - or a stand-in "4 days" nobody set - is a date the config
	# never gave. No clock, no pill.
	var season_running := App.season_left_secs() > 0
	if season_running:
		var cy := CargoUI.panel(Color("efe4cf"), 12, 5, Color("dccbaa"), 2)
		CargoUI.body(cy).add_child(CargoUI.label(App.t("cycle_pill_live") % App.season_left_text(), 11, Color("8a5a10"), true))
		hh.add_child(cy)
	hv.add_child(hh)
	hv.add_child(CargoUI.label(App.fmt(App.prize_pool()), 30, CargoUI.INK, true))
	# the sentence and the pill must say the same thing: once there is a season
	# clock, the length stops being a number written in the copy
	hv.add_child(CargoUI.wrap(App.t("hero_sub_live" if season_running else "hero_sub"), 12, Color("6b5a7d")))
	var prev := CargoUI.label(App.t("home_preview"), 10, Color("8a7a9c"), true)
	hv.add_child(prev)
	CargoUI.body(hero).add_child(hv)
	v.add_child(hero)

	var stats := CargoUI.panel(Color("f6f1fb"), 22, 12)
	var sh := UI.hbox(10)
	# only what is true: tasks come from today's finished set, invites from the
	# counter that a real invite would move, and there is no ranking server yet
	# the tasks figure has to agree with the tasks bar one screen away: both
	# count only the tasks that can finish today, so 1 of 3 is 1 of 3 here too
	var live_total := 0
	var live_done := 0
	for r in _tasks_data():
		if App.task_state(String(r["id"])) == "retired":
			continue
		if not _task_live(r):
			continue
		live_total += 1
		if App.task_state(String(r["id"])) == "done":
			live_done += 1
	var cols := [
		[App.t("tasks"), "%d / %d" % [live_done, live_total]],
		[App.t("referrals"), "%d / %d" % [App.invites_done, App.invites_goal]],
		[App.t("leaderboard"), "—"],
	]
	for i in range(cols.size()):
		var cell := UI.vbox(3)
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var a := CargoUI.label(str(cols[i][1]), 21, CargoUI.INK, true)
		a.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var b2 := CargoUI.label(str(cols[i][0]), 12, Color("6b5a7d"), true)
		b2.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cell.add_child(a)
		cell.add_child(b2)
		sh.add_child(cell)
		if i < cols.size() - 1:
			var sepv := ColorRect.new()
			sepv.color = Color("e2d8ef")
			sepv.custom_minimum_size = Vector2(2, 34)
			sepv.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			sh.add_child(sepv)
	CargoUI.body(stats).add_child(sh)
	v.add_child(stats)

	var ft := CargoUI.panel(Color("ffffff"), 18, 10, Color("e2d8ef"), 2)
	ft.mouse_filter = Control.MOUSE_FILTER_STOP
	ft.gui_input.connect(func(e: InputEvent):
		if e is InputEventMouseButton and e.pressed:
			show_screen("tasks"))
	var fh := UI.hbox(10)
	fh.add_child(CargoUI.disc(38, Color("f6ecff"), "chest", Color("6b3fb0"), 20))
	var fv := UI.vbox(2)
	fv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fv.add_child(CargoUI.label(App.t("task_invite"), 15, CargoUI.INK, true))
	fv.add_child(CargoUI.label(App.t("invite_reward_note"), 11, Color("6b5a7d")))
	fh.add_child(fv)
	var gem_chip := CargoUI.panel(Color("fff6e0"), 12, 6, Color("efd9a8"), 2)
	var gch := UI.hbox(4)
	gch.add_child(UI.Icon.new("gem", 15, UI.GEM))
	gch.add_child(CargoUI.label("500", 14, Color("b8630a"), true))
	CargoUI.body(gem_chip).add_child(gch)
	fh.add_child(gem_chip)
	CargoUI.body(ft).add_child(fh)
	v.add_child(ft)

	v.add_child(UI.grow())

	var mark := UI.vbox(6)
	var chest_row := CenterContainer.new()
	var halo := CargoUI.panel(Color(1, 1, 1, 0.12), 68, 10, Color(1, 1, 1, 0.22), 2)
	var inner := CenterContainer.new()
	inner.add_child(CargoUI.chest("gold", 104))
	CargoUI.body(halo).add_child(inner)
	chest_row.add_child(halo)
	mark.add_child(chest_row)
	var word := CargoUI.label("VORTX", 46, Color("ffd75e"), true, true)
	word.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mark.add_child(word)
	var tag := CargoUI.label(App.t("tagline"), 16, Color("e6d6ff"), true)
	tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mark.add_child(tag)
	v.add_child(mark)

	v.add_child(UI.grow())

	var mid := UI.vbox(10)
	var greet := CargoUI.label(App.t("greeting") + App.user_name(), 17, Color("efe0ff"), true)
	# start edge in both directions: Godot mirrors alignment under RTL
	greet.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	mid.add_child(greet)
	# the primary action is the app's own flat purple, not a gold texture: the
	# biggest button on the screen has to speak the same language as share and
	# collect, same radius, white label
	var start := UI.button(App.t("start_play"), Color("6b3fb0"), CargoUI.WHITE, 30, 96, 16, true)
	start.pressed.connect(func(): get_tree().change_scene_to_file("res://run/run.tscn"))
	mid.add_child(start)
	v.add_child(mid)

	v.add_child(UI.grow())
	v.add_child(_bottom_bar(""))
	return _frame_root


func _task_row(title: String, done: int, goal: int, reward: int, unit: String, state: String) -> Control:
	var c := UI.card(UI.CARD, 16, Color(0, 0, 0, 0), 0, 12)
	var h := UI.hbox(12)
	h.add_child(UI.circle(Color("1b2440"), 34.0, UI.Icon.new("check", 14.0, UI.GEM if state == "done" else Color("3d4759"))))

	var mid := UI.vbox(3)
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid.add_child(UI.lab(title, 16, UI.TXT, true))
	var prog := "%d / %d" % [done, goal]
	if unit != "":
		prog += " " + unit
	mid.add_child(UI.lab(prog, 12, UI.MUTED))
	h.add_child(mid)

	var chip_txt := "-" if reward < 0 else str(reward)
	var chip := UI.pill(chip_txt, Color("1b2440") if reward >= 0 else Color("22262e"), UI.TXT if reward >= 0 else UI.MUTED, 13, "gem" if reward >= 0 else "")
	h.add_child(chip)

	if state == "done":
		h.add_child(UI.pill(App.t("done"), Color("12291f"), UI.COIN, 12))
	else:
		var b := UI.button(App.t("start"), UI.COIN, Color("04120b"), 14, 34, 10, true)
		b.custom_minimum_size = Vector2(74, 34)
		h.add_child(b)
	UI.card_body(c).add_child(h)
	return c

class ChestTrack extends Control:
	# the daily track: a dark inset rail, gold fill, four chest milestones and a
	# bolt at zero, drawn rather than assembled from nodes so it stays crisp
	var pct := 45.0

	func _init() -> void:
		custom_minimum_size = Vector2(0, 92)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var rtl: bool = App.is_rtl()
		var w := size.x
		var by := 52.0
		var bh := 16.0
		var x0 := 18.0
		var span := w - 36.0
		draw_rect(Rect2(Vector2(x0, by), Vector2(span, bh)), Color("1a120e"), true)
		draw_rect(Rect2(Vector2(x0, by), Vector2(span, bh)), UI.ARENA_LINE, false, 2.0)
		var fw: float = span * clampf(pct / 100.0, 0.0, 1.0)
		if fw > 0.0:
			var fx: float = (x0 + span - fw) if rtl else x0
			draw_rect(Rect2(Vector2(fx, by + 2.0), Vector2(fw, bh - 4.0)), UI.ARENA_GOLD, true)
			draw_rect(Rect2(Vector2(fx, by + 2.0), Vector2(fw, 4.0)), Color("ffd97a"), true)
		var bp := Vector2((x0 + span + 6.0) if rtl else (x0 - 6.0), by + bh * 0.5)
		draw_colored_polygon(PackedVector2Array([bp + Vector2(7, -13), bp + Vector2(-4, 2), bp + Vector2(2, 2), bp + Vector2(-2, 13), bp + Vector2(9, -2), bp + Vector2(3, -2)]), UI.ARENA_GOLD)
		for i in 4:
			var frac: float = 0.25 * float(i + 1)
			var cx: float = (x0 + span * (1.0 - frac)) if rtl else (x0 + span * frac)
			var on: bool = pct >= frac * 100.0 - 0.01
			var body: Color = Color("c98a3a") if on else Color("3a2a20")
			var lid: Color = Color("e8b25c") if on else Color("4a3227")
			draw_rect(Rect2(Vector2(cx - 16, by - 22), Vector2(32, 20)), body, true)
			draw_rect(Rect2(Vector2(cx - 18, by - 27), Vector2(36, 7)), lid, true)
			draw_rect(Rect2(Vector2(cx - 3, by - 18), Vector2(6, 9)), Color("f2d38a") if on else Color("2a1a12"), true)
			var f: Font = ThemeDB.fallback_font
			draw_string(f, Vector2(cx - 16, by + bh + 24), str(int(frac * 100)), HORIZONTAL_ALIGNMENT_CENTER, 32, 14, Color("c8b6a6"))


func _arena_panel(fill: Color, radius: int = 20, border: Color = UI.ARENA_LINE, pad: int = 14) -> PanelContainer:
	var pc := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = fill
	sb.set_corner_radius_all(radius)
	sb.set_border_width_all(2)
	sb.border_color = border
	sb.shadow_color = Color(0, 0, 0, 0.45)
	sb.shadow_size = 10
	sb.shadow_offset = Vector2(0, 4)
	sb.content_margin_left = pad
	sb.content_margin_right = pad
	sb.content_margin_top = pad
	sb.content_margin_bottom = pad
	pc.add_theme_stylebox_override("panel", sb)
	return pc


func _reset_pill() -> Control:
	# time to midnight, in its own pill, the way the reference does it
	var now := Time.get_time_dict_from_system()
	var left: int = 24 * 3600 - (int(now["hour"]) * 3600 + int(now["minute"]) * 60 + int(now["second"]))
	var txt := "%02d:%02d:%02d" % [left / 3600, (left % 3600) / 60, left % 60]
	var pill := _arena_panel(UI.ARENA_CARD2, 16, UI.ARENA_LINE, 8)
	var row := UI.hbox(8)
	row.add_child(UI.Icon.new("clock", 20, UI.ARENA_GOLD))
	row.add_child(UI.lab(txt, 17, UI.ARENA_GOLD, true))
	pill.add_child(row)
	return pill


func _task_card(icon_kind: String, title: String, cur: int, total: int, reward: int, action_txt: String, claimable: bool) -> Control:
	var card := _arena_panel(UI.ARENA_CARD, 18, UI.ARENA_LINE, 12)
	var row := UI.hbox(12)
	var disc := UI.circle(UI.ARENA_CARD2, 56, UI.Icon.new(icon_kind, 28, UI.ARENA_GOLD))
	row.add_child(disc)
	var mid := UI.vbox(7)
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid.add_child(UI.lab(title, 15, UI.TXT, true))
	mid.add_child(UI.progress(float(cur), float(total), UI.ARENA_GOLD, 10))
	var meta := UI.hbox(8)
	meta.add_child(UI.lab("%d/%d" % [cur, total], 12, UI.MUTED, true))
	meta.add_child(UI.grow())
	meta.add_child(UI.Icon.new("coin", 15, UI.GOLD))
	meta.add_child(UI.lab("+%d" % reward, 13, UI.ARENA_GOLD, true))
	mid.add_child(meta)
	row.add_child(mid)
	var b := UI.button(action_txt, UI.ARENA_CLAIM if claimable else UI.ARENA_GO, Color("1a1405") if claimable else UI.WHITE, 14, 52, 14, true)
	b.custom_minimum_size = Vector2(96, 52)
	if claimable:
		# the one that pays out now carries the warm glow, the rest stay flat
		var gs := StyleBoxFlat.new()
		gs.bg_color = UI.ARENA_CLAIM
		gs.set_corner_radius_all(14)
		gs.set_border_width_all(2)
		gs.border_color = Color("ffd97a")
		gs.shadow_color = Color(0.95, 0.62, 0.16, 0.55)
		gs.shadow_size = 14
		b.add_theme_stylebox_override("normal", gs)
		var gs2 := gs.duplicate() as StyleBoxFlat
		gs2.bg_color = UI.ARENA_CLAIM.darkened(0.12)
		gs2.shadow_size = 6
		b.add_theme_stylebox_override("pressed", gs2)
	row.add_child(b)
	card.add_child(row)
	return card


func _tasks_screen() -> Control:
	App.tasks_roll()
	App.cloud_pay = _cloud_credit
	var v := _frame(14, 12, 10)
	v.add_child(_c_header(App.t("tasks_title"), "home", App.t("tasks_sub")))

	# reset strip: the countdown sits in its own cream badge
	var head := CargoUI.panel(CargoUI.CARD, 24, 12)
	var hrow := UI.hbox(10)
	var hcol := UI.vbox(2)
	# the handwriting face collapses at this size in Arabic and read as gibberish
	# at the app's real size, so this line uses the same bold face as every label
	# the screen title already says these are today's tasks; this card carries
	# the clock, so it says what the clock is for and nothing else
	var htitle := UI.lab(App.t("time_left"), 15, CargoUI.INK, true)
	hcol.add_child(htitle)
	var hsub := CargoUI.label(App.t("tasks_sub"), 12, CargoUI.INK, false)
	hsub.modulate = Color(1, 1, 1, 0.75)
	hcol.add_child(hsub)
	hrow.add_child(hcol)
	hrow.add_child(UI.grow())
	hrow.add_child(_c_reset_pill())
	CargoUI.body(head).add_child(hrow)
	v.add_child(head)

	# the daily track with its chests
	var rows := _tasks_data()
	var pct_val := _tasks_progress(rows)
	var pc := CargoUI.panel(CargoUI.CREAM, 24, 10)
	var pv := UI.vbox(4)
	var top := UI.hbox(8)
	top.add_child(CargoUI.label(App.t("progress_title"), 15, CargoUI.INK, true))
	top.add_child(UI.grow())
	# the chests pay when the bar reaches them, through the account
	_claim_chests(pct_val)
	var pct := CargoUI.label("%d / 100" % pct_val, 17, Color("b8630a"), true, true)
	top.add_child(pct)
	pv.add_child(top)
	var track := CargoUI.ChestTrack2.new(float(pct_val))
	pv.add_child(track)
	CargoUI.body(pc).add_child(pv)
	v.add_child(pc)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var list := UI.vbox(10)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for r in rows:
		var st := App.task_state(String(r["id"]))
		if st == "retired":
			continue
		# a task whose counter is full but which has not been claimed offers the
		# claim, not a start: pressing start on a finished task would do nothing
		var full: bool = int(r["cur"]) >= int(r["goal"])
		var cta := App.t("claim") if full and st == "open" else App.t("start")
		list.add_child(_c_task_card(String(r["icon"]), String(r["title"]), int(r["cur"]), int(r["goal"]), int(r["reward"]), cta, String(r["id"]) == "ads", r.get("cb", Callable()), st == "done", bool(r.get("unavailable", false))))
	list.add_child(CargoUI.wrap(App.t("one_time_note"), 12, Color(1, 1, 1, 0.72)))
	# bottom padding so the last card can be scrolled clear of the toolbar instead
	# of stopping under it
	list.add_child(UI.spacer(110))
	scroll.add_child(list)
	v.add_child(scroll)
	v.add_child(_bottom_bar("tasks"))
	return _frame_root


func _c_header(title: String, back: String = "home", sub: String = "") -> Control:
	var h := UI.hbox(10)
	var b := _c_icon_button("back", CargoUI.INK, func(): show_screen(back))
	h.add_child(b)
	var v := UI.vbox(0)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var t := CargoUI.label(title, 25, CargoUI.WHITE, true, true)
	v.add_child(t)
	if sub != "":
		v.add_child(CargoUI.label(sub, 12, Color(1, 1, 1, 0.8), false))
	h.add_child(v)
	return h


func _c_reset_pill() -> Control:
	var now := Time.get_time_dict_from_system()
	var left: int = 24 * 3600 - (int(now["hour"]) * 3600 + int(now["minute"]) * 60 + int(now["second"]))
	var p := CargoUI.panel(Color("fffdf6"), 16, 8, Color("e3d7ef"), 3)
	var h := UI.hbox(6)
	h.add_child(UI.Icon.new("clock", 16, Color("e8a13a")))
	var cd := CargoUI.label("%02d:%02d:%02d" % [left / 3600, (left % 3600) / 60, left % 60], 16, CargoUI.INK, true)
	h.add_child(cd)
	CargoUI.body(p).add_child(h)
	return p


# The WhatsApp task opens its own channel link in the in-app browser. The link
# lives in the manifest, not in the build, so changing it needs no rebuild.
func _open_channel() -> void:
	# the link comes from config/app in the database; the manifest is only a
	# local fallback, and an empty link says so instead of opening nothing
	var url: String = App.channel_url
	if url == "":
		url = Ads.channel_url()
	if url == "":
		_demo_note(App.t("channel_missing"))
		return
	var br := _browser()
	if br == null or not br.available():
		_demo_note(App.t("browser_unavailable"))
		return
	# coming back from the channel is the completion: the same shape as the ads
	# task, which pays when the surface closes
	if not br.closed.is_connected(_channel_closed):
		br.closed.connect(_channel_closed)
	br.open(url, 0)


func _channel_closed() -> void:
	if App.task_state("whatsapp") != "open":
		return
	_claim_task("whatsapp", 10)


# ---------------- connectivity and the queue ----------------
# The network is up if anything answers at all. This endpoint returns an empty
# 204 and needs no account, which makes it the cheapest honest proof.
func _net_check() -> bool:
	if _force_offline:
		App.net = false
		return false
	if _net_probe == null:
		_net_probe = HTTPRequest.new()
		_net_probe.timeout = 5.0
		add_child(_net_probe)
	if _net_probe.get_http_client_status() != HTTPClient.STATUS_DISCONNECTED:
		_net_probe.cancel_request()
	if _net_probe.request("https://www.gstatic.com/generate_204") != OK:
		App.net = false
		return false
	var res: Array = await _net_probe.request_completed
	var code := int(res[1])
	App.net = code >= 200 and code < 500
	if App.net:
		# the answer carries Google's own clock in its Date header, which is a
		# better clock than the one on the phone and costs nothing to read
		for h in (res[2] as PackedStringArray):
			if h.to_lower().begins_with("date:"):
				var t := _http_date_unix(h.substr(5).strip_edges())
				if t > 0.0:
					App.sync_clock(t)
				break
	return App.net


# "Wed, 18 Dec 2026 01:23:00 GMT" -> unix seconds
func _http_date_unix(s: String) -> float:
	var parts := s.replace(",", "").split(" ", false)
	if parts.size() < 5:
		return 0.0
	var months := ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
	var mi := months.find(parts[2])
	if mi < 0:
		return 0.0
	var iso := "%s-%02d-%02dT%s" % [parts[3], mi + 1, int(parts[1]), parts[4]]
	return Time.get_unix_time_from_datetime_string(iso)


func _net_poll() -> void:
	var was: bool = App.net
	var ok: bool = await _net_check()
	if ok:
		_flush_blocked = false
		_flush_queue()
		# the day key follows the corrected clock, so the day is re-read here
		App.tasks_roll()
	if was != App.net:
		_refresh_offline_strip()


# one receipt in flight at a time: the plugin reports one answer per call, so
# sending a batch would leave the failures unattributable
func _flush_queue() -> void:
	if _flushing or _flush_blocked or App.pending.is_empty():
		return
	var p = _cloud()
	if p == null or App.cloud_uid == "" or not App.net:
		return
	_flushing = true
	var head: Dictionary = App.pending[0]
	_flush_rid = str(head.get("rid", ""))
	_boot("flush " + _flush_rid)
	p.credit(int(head.get("gems", 0)), float(head.get("coins", 0.0)), int(head.get("gold", 0)), _flush_rid)


# returns true when the receipt had been waiting for a connection, which is what
# decides whether the player is told it landed
func _take_pending(rid: String) -> bool:
	for i in range(App.pending.size()):
		if str(App.pending[i].get("rid", "")) == rid:
			var waited := bool(App.pending[i].get("waited", false))
			App.pending.remove_at(i)
			App.save_prefs()
			return waited
	return false


func _refresh_offline_strip() -> void:
	var on: bool = (not App.net) or not App.pending.is_empty()
	if on == _strip_on:
		return
	_strip_on = on
	if _current == "home":
		show_screen("home")


func _offline_strip() -> Control:
	var sp := CargoUI.panel(Color("3a2350"), 18, 10, Color(1, 1, 1, 0.16), 2)
	sp.mouse_filter = Control.MOUSE_FILTER_STOP
	sp.gui_input.connect(func(e: InputEvent):
		if e is InputEventMouseButton and e.pressed:
			show_screen("offline"))
	var sh := UI.hbox(8)
	sh.add_child(Anim.NetSignal.new(24.0, Color.WHITE))
	var txt := App.t("net_title")
	if not App.pending.is_empty():
		txt = App.t("net_strip") % App.pending.size()
	sh.add_child(CargoUI.label(txt, 13, Color.WHITE, true))
	sh.add_child(UI.grow())
	CargoUI.body(sp).add_child(sh)
	return sp


func _pending_row(e: Dictionary) -> Control:
	var h := UI.hbox(8)
	var k := String(e.get("label", ""))
	var key := "earn_other"
	if k.begins_with("ad"):
		key = "earn_ad"
	elif k.begins_with("chest"):
		key = "earn_chest"
	elif k.begins_with("task"):
		key = "earn_task"
	elif k.begins_with("run"):
		key = "earn_run"
	h.add_child(CargoUI.label(App.t(key), 13, CargoUI.INK, true))
	h.add_child(UI.grow())
	# the amount carries its own currency mark, because "+100" and "+100" are
	# not the same reward and the player has to be able to tell at a glance
	var amt := ""
	var mark := ""
	var mark_col := CargoUI.INK
	if int(e.get("gems", 0)) > 0:
		amt = "+%d" % int(e.get("gems", 0))
		mark = "gem"
		mark_col = Color("6f8dff")
	elif float(e.get("coins", 0.0)) > 0.0:
		amt = "+" + App.count(float(e.get("coins", 0.0)))
		mark = "coin"
		mark_col = Color("4fae2e")
	elif int(e.get("gold", 0)) > 0:
		amt = "+" + App.count(float(e.get("gold", 0)))
		mark = "chest"
		mark_col = Color("b8860b")
	if mark != "":
		h.add_child(UI.Icon.new(mark, 16, mark_col))
	h.add_child(CargoUI.label(amt, 14, Color("b8630a"), true))
	return h


func _offline_screen() -> Control:
	var v := _frame(16, 14, 12)
	v.add_child(_c_header(App.t("net_title"), "home"))
	v.add_child(UI.grow())
	var halo := CargoUI.disc(112, Color(1, 1, 1, 0.12), "", Color.WHITE, 0)
	halo.add_child(Anim.NetSignal.new(58.0, Color.WHITE))
	var ch := CenterContainer.new()
	ch.add_child(halo)
	v.add_child(ch)
	var b := CargoUI.wrap(App.t("net_body"), 14, Color(1, 1, 1, 0.9))
	b.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(b)

	# what is waiting, by name and amount, so nobody has to wonder whether it is lost
	var p := CargoUI.panel(CargoUI.CARD, 22, 12)
	var pv := UI.vbox(8)
	pv.add_child(CargoUI.label(App.t("net_pending"), 15, CargoUI.INK, true))
	if App.pending.is_empty():
		pv.add_child(CargoUI.wrap(App.t("net_none"), 13, Color("6b5a7d")))
	else:
		for e in App.pending:
			pv.add_child(_pending_row(e))
	CargoUI.body(p).add_child(pv)
	v.add_child(p)

	v.add_child(UI.spacer(14))
	var retry := CargoUI.green_button(App.t("net_retry"), 16, 52, _retry_net)
	v.add_child(retry)
	v.add_child(UI.grow())
	v.add_child(CargoUI.wrap(App.t("net_last_balance"), 12, Color(1, 1, 1, 0.72)))
	return _frame_root


func _retry_net() -> void:
	var ok: bool = await _net_check()
	if ok:
		_flush_blocked = false
		_flush_queue()
		show_screen("home")
		_toast(App.t("net_sent"))
	else:
		show_screen("offline")
		_toast(App.t("net_still_off"))



func _maintenance_screen() -> Control:
	var v := _frame(40, 24, 12)
	v.add_child(UI.grow())
	var halo := CargoUI.disc(112, Color(1, 1, 1, 0.12), "", Color.WHITE, 0)
	halo.add_child(Anim.GearSpin.new(58.0, Color.WHITE))
	var ch := CenterContainer.new()
	ch.add_child(halo)
	v.add_child(ch)
	v.add_child(UI.spacer(10))
	var t := CargoUI.label(App.t("maint_title"), 26, CargoUI.WHITE, true, true)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	var body := App.maintenance_msg if App.maintenance_msg != "" else App.t("maint_body")
	var b := CargoUI.wrap(body, 15, Color(1, 1, 1, 0.9))
	b.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(b)
	v.add_child(UI.spacer(14))
	var retry := CargoUI.green_button(App.t("maint_retry"), 16, 52, _recheck_config)
	v.add_child(retry)
	v.add_child(UI.grow())
	return _frame_root


# shown when this copy of the app is not the one that was signed. The message
# is always here; the download button only exists when config carries a link,
# so a missing link leaves a sentence rather than a dead button.
func _tamper_screen() -> Control:
	var v := _frame(40, 24, 12)
	v.add_child(UI.grow())
	var halo := CargoUI.disc(112, Color(1, 1, 1, 0.12), "lock", Color.WHITE, 54)
	var ch := CenterContainer.new()
	ch.add_child(halo)
	v.add_child(ch)
	v.add_child(UI.spacer(10))
	var t := CargoUI.label(App.t("tamper_title"), 25, CargoUI.WHITE, true, true)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	var b := CargoUI.wrap(App.t("tamper_body"), 15, Color(1, 1, 1, 0.9))
	b.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(b)
	v.add_child(UI.spacer(14))
	if App.download_url != "":
		v.add_child(CargoUI.green_button(App.t("tamper_download"), 16, 54, _open_download))
	v.add_child(UI.grow())
	return _frame_root


func _open_download() -> void:
	if App.download_url != "":
		OS.shell_open(App.download_url)


# the signature check: the plugin hands back the sha-256 of the certificate this
# build was signed with, and config/build.json holds the one it should be. No
# expected value means a dev build with nothing to compare, so no screen.
func _check_signature() -> void:
	if App.SIG_HASHES.is_empty():
		return
	var p = _cloud()
	if p == null:
		print("SIGCHECK off: no plugin in this build")
		return
	# the plugin takes the whole list: any one of them is enough
	p.checkSignature(",".join(App.SIG_HASHES))


func _on_signature_checked(result: String) -> void:
	if App.SIG_HASHES.is_empty():
		return
	if result != "ok":
		print("SIGCHECK failed: this build is signed with ", result)
		show_screen("tamper")


# ask the server again: if the switch is off, the next screen is the game
func _recheck_config() -> void:
	var p = _cloud()
	if p != null:
		p.loadConfig()
	if not App.maintenance:
		show_screen("home")


func _c_task_card(icon: String, title: String, cur: int, goal: int, reward: int, cta: String, highlight: bool, cb: Callable = Callable(), done: bool = false, unavailable: bool = false) -> Control:
	var p := CargoUI.panel(CargoUI.CARD2 if not highlight else Color("f6e7c8"), 22, 10)
	var h := UI.hbox(10)
	# illustrated slot: a soft cream disc holding the task's picture
	var disc := CargoUI.disc(44, Color("f6ecff"), icon, Color("6b3fb0"), 26)
	h.add_child(disc)
	var mid := UI.vbox(5)
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid.add_child(CargoUI.label(title, 15, CargoUI.INK, true))
	var tr := UI.hbox(6)
	var bar := CargoUI.track(float(cur) / maxf(1.0, float(goal)), 20)
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.custom_minimum_size = Vector2(0, 22)
	tr.add_child(bar)
	var cnt := CargoUI.label("%d/%d" % [cur, goal], 14, CargoUI.WHITE, true, true)
	tr.add_child(cnt)
	mid.add_child(tr)
	# a task with no reward gets no reward line: -1 means none and must never
	# render as a number
	# every card that pays says what it pays, including one that cannot be
	# started yet: a silent reward looks like no reward
	if reward > 0:
		var rw := UI.hbox(5)
		rw.add_child(UI.Icon.new("gem", 16, Color("4f86e8")))
		var rt := CargoUI.label("+%d" % reward, 15, Color("2f5fb0"), true, true)
		rw.add_child(rt)
		rw.add_child(CargoUI.label(App.t("gems_unit"), 12, Color("5d7aa8"), true))
		rw.add_child(UI.grow())
		mid.add_child(rw)
	h.add_child(mid)
	if unavailable:
		var np := CargoUI.panel(Color("efe9f5"), 14, 8, Color("d8cde6"), 2)
		np.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		np.custom_minimum_size = Vector2(76, 0)
		var soon := CargoUI.label(App.t("task_soon"), 13, Color("8a7a9c"), true)
		soon.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		CargoUI.body(np).add_child(soon)
		h.add_child(np)
	elif done:
		# a finished task reads as done and has nothing left to press: one-time only
		var dp := CargoUI.panel(Color("cfe8c4"), 14, 8, Color("a9cf9b"), 2)
		dp.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		dp.custom_minimum_size = Vector2(78, 0)
		var dl := CargoUI.label(App.t("done"), 14, Color("2f6b22"), true)
		dl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		CargoUI.body(dp).add_child(dl)
		h.add_child(dp)
	else:
		var gb := CargoUI.tex_button(cta, "res://assets/wenrexa/btn_green.png", 40, Color("123a06"), 14, cb)
		gb.custom_minimum_size = Vector2(78, 44)
		h.add_child(gb)
	CargoUI.body(p).add_child(h)
	return p


func _tasks_data() -> Array:
	return [
		{"id": "ads", "icon": "play", "title": App.t("task_ads"), "cur": App.ads_watched, "goal": 10, "reward": 10, "cb": Callable(self, "_start_ad_task")},
		# twenty gems is his number for the video task, and one the balance rule
		# accepts; the 25 that used to be here could never have been paid
		{"id": "videos20", "icon": "camera", "title": App.t("task_videos20"), "cur": 0, "goal": 20, "reward": 20, "unavailable": true},
		{"id": "online", "icon": "clock", "title": App.t("task_online"), "cur": App.online_minutes(), "goal": 30, "reward": 10, "cb": Callable(self, "_claim_online")},
		# invites pay 500 and claim at three, but nothing counts a redemption yet,
		# so the card is honest about its progress and stays out of the bar
		{"id": "invites", "icon": "referrals", "title": App.t("task_invite"), "cur": App.invites_done, "goal": App.invites_goal, "reward": 500, "cb": Callable(self, "_claim_invites"), "live": false, "unavailable": true},
		{"id": "videos", "icon": "camera", "title": App.t("task_videos"), "cur": 0, "goal": 15, "reward": 20, "unavailable": true},
		# ten gems, claimed when the player comes back from the channel. A tap
		# through is not proof of subscribing and this does not pretend it is; it
		# is a real action worth a tenth of a pound, and it is the only way the
		# card is worth having
		# cur follows the task's own state: a card that reads 0 of 1 after it has
		# been paid would hold the bar below its last chest forever
		{"id": "whatsapp", "icon": "chat", "title": App.t("task_whatsapp"),
		 "cur": (1 if App.task_state("whatsapp") == "done" else 0), "goal": 1, "reward": 10, "cb": _open_channel},
	]

# a task is live when completing it today is possible: it is available, it pays
# something, and it is not marked as having no counter behind it. The bar's
# denominator comes from this, so adding or finishing a task changes the bar
# without anyone editing a number.
func _task_live(r: Dictionary) -> bool:
	if bool(r.get("unavailable", false)):
		return false
	if int(r["reward"]) <= 0:
		return false
	if r.has("live") and not bool(r["live"]):
		return false
	return true


# the bar is the mean of the live task cards, so it can only say what the cards
# say: a task at 3 of 10 is 30 per cent of itself and nothing more
func _tasks_progress(rows: Array) -> int:
	var acc := 0.0
	var n := 0
	for r in rows:
		if App.task_state(String(r["id"])) == "retired":
			continue
		# the denominator is whatever can actually finish today: a task that is
		# not wired yet, pays nothing, or has no counter that can move must not
		# hold the bar below its own chests
		if not _task_live(r):
			continue
		n += 1
		acc += clampf(float(r["cur"]) / maxf(1.0, float(r["goal"])), 0.0, 1.0)
	if n == 0:
		return 0
	return int(round(acc / float(n) * 100.0))

# The ads task: Start opens the same smart link every other placement uses, and the
# credit lands only when the surface closes. Tapping Start and backing out
# immediately therefore earns nothing.
# A task pays when it is claimed, through the account, with one receipt per task
# per day. A receipt that already exists means it was paid before a retry or a
# relaunch, which is not a failure. The credit goes into the queue at the moment
# the player taps, so closing the app between the tap and the server does not lose
# it: the queue sends it on the next launch.
func _claim_task(slot: String, gems: int) -> void:
	if App.task_state(slot) != "open":
		return
	if not _cloud_credit(gems, 0.0, 0, slot):
		# no account on this device: the local file is the whole truth
		App.gems += gems
	App.task_finish(slot)
	App.save_prefs()
	_push_progress()
	if _current != "":
		show_screen(_current)


func _claim_online() -> void:
	if App.online_minutes() < 30:
		return
	_claim_task("online", 10)


func _claim_invites() -> void:
	if App.invites_done < App.invites_goal:
		return
	_claim_task("invites", 500)


func _start_ad_task() -> void:
	if App.ads_watched >= 10:
		return
	Ads.show_task_ad(_ad_task_closed)

func _ad_task_closed() -> void:
	App.ads_watched = mini(App.ads_watched + 1, 10)
	if App.ads_watched >= 10 and not App.ads_task_paid:
		App.ads_task_paid = true
		# paid through the account, not the local file: one receipt per day
		if not _cloud_credit(10, 0.0, 0, "ads"):
			App.gems += 10
		App.task_finish("ads")
	App.save_prefs()
	# whatever screen is on top redraws, so the card and the balance move without a
	# restart even if the ad closed while the player was somewhere else
	if _current != "":
		show_screen(_current)

func _browser() -> Node:
	# one bridge for the whole game, owned by the ad layer
	return Ads.browser()


# one source of truth for prize money: the config table, the same one the
# settlement pays from. A second hardcoded table here would promise amounts the
# settlement never pays.
func _prize_for_rank(r: int) -> int:
	return App.prize_for(r)


func _prize_for_rank_old(r: int) -> int:
	if r == 1: return 10000
	if r == 2: return 5000
	if r == 3: return 3000
	if r <= 5: return 2000
	if r <= 10: return 1000
	if r <= 20: return 500
	if r <= 50: return 200
	if r <= 100: return 50
	return 0

func _board_row(rank: int, name: String, invites: int, me: bool) -> Control:
	var c := UI.card(Color("1b2440") if me else UI.CARD, 14, UI.GEM if me else Color(0, 0, 0, 0), 1 if me else 0, 10)
	var h := UI.hbox(10)
	var rl := UI.lab(str(rank), 16, UI.GOLD if rank <= 3 else UI.MUTED, true)
	rl.custom_minimum_size = Vector2(30, 0)
	h.add_child(rl)
	h.add_child(UI.circle(Color("2f4270") if me else Color("2a3450"), 32.0, UI.lab(name.substr(0, 1), 14, UI.TXT, true)))
	var mid := UI.vbox(1)
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid.add_child(UI.lab(name, 15, UI.TXT, true))
	mid.add_child(UI.lab(App.t("invites_count") % invites, 12, UI.MUTED))
	h.add_child(mid)
	h.add_child(UI.pill(App.fmt(float(_prize_for_rank(rank))), Color("2a2340"), UI.GOLD, 13))
	UI.card_body(c).add_child(h)
	return c

func _board_screen() -> Control:
	var v := _frame(10, 12, 8)
	v.add_child(_c_header(App.t("leaderboard"), "home", App.t("board_sub")))

	var sb := CargoUI.panel(CargoUI.CREAM, 26, 14)
	var sh := UI.hbox(12)
	var chest_col := CenterContainer.new()
	chest_col.custom_minimum_size = Vector2(88, 0)
	chest_col.add_child(CargoUI.chest("gold", 84))
	sh.add_child(chest_col)
	var scol := UI.vbox(8)
	scol.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scol.add_child(CargoUI.label(App.t("lb_season"), 22, CargoUI.INK, true))
	scol.add_child(CargoUI.label(App.t("lb_payout"), 13, Color("6b5a7d"), true))
	var left_txt := _countdown_text()
	if left_txt != "":
		var chip := CargoUI.panel(Color("efe4cf"), 14, 8, Color("dccbaa"), 2)
		var chrow := UI.hbox(6)
		chrow.add_child(UI.Icon.new("clock", 18, Color("e8a13a")))
		chrow.add_child(CargoUI.label(left_txt, 20, CargoUI.INK, true))
		CargoUI.body(chip).add_child(chrow)
		scol.add_child(chip)
	else:
		scol.add_child(CargoUI.label(App.t("lb_not_started"), 13, Color("6b5a7d"), true))
	sh.add_child(scol)
	CargoUI.body(sb).add_child(sh)
	v.add_child(sb)

	var tb := CargoUI.panel(Color("f6f1fb"), 26, 10)
	var tv := UI.vbox(6)
	var head := UI.hbox(8)
	head.layout_direction = Control.LAYOUT_DIRECTION_LTR
	var c1 := CargoUI.label(App.t("lb_col_reward"), 14, Color("3a2352"), true)
	c1.custom_minimum_size = Vector2(96, 0)
	c1.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var c2 := CargoUI.label(App.t("lb_col_stars"), 14, Color("3a2352"), true)
	c2.custom_minimum_size = Vector2(96, 0)
	c2.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var c3 := CargoUI.label(App.t("lb_col_player"), 14, Color("3a2352"), true)
	c3.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(c3)
	head.add_child(c2)
	head.add_child(c1)
	tv.add_child(head)
	_load_board()
	# no "nobody on the board yet" line: his own row is always underneath it, so
	# the line would contradict what it sits above
	if not App.board_rows.is_empty():
		for r in App.board_rows:
			var d: Dictionary = r
			tv.add_child(_lb_row(int(d.get("rank", 0)), str(d.get("name", "")),
				int(d.get("stars", 0)), str(d.get("uid", "")) == App.cloud_uid))
	tv.add_child(_lb_row(0, App.user_name(), App.stars_now(), true))
	CargoUI.body(tb).add_child(tv)
	v.add_child(tb)
	# there was a "المزيد" button here that did nothing: it had no page to load and
	# no handler behind it. A control that looks pressable with nothing behind it is
	# a promise the screen cannot keep, so it is gone until the board pages.

	var cb := CargoUI.panel(Color("f6f1fb"), 26, 12)
	var cv := UI.vbox(8)
	if left_txt != "":
		var cr := UI.hbox(8)
		cr.add_child(UI.grow())
		var rchip := CargoUI.panel(Color("efe4cf"), 12, 6, Color("dccbaa"), 2)
		var rr := UI.hbox(6)
		rr.add_child(CargoUI.label(App.t("lb_reset_by"), 12, Color("6b5a7d"), true))
		rr.add_child(CargoUI.label(left_txt, 14, Color("b03a6a"), true))
		CargoUI.body(rchip).add_child(rr)
		cr.add_child(rchip)
		cv.add_child(cr)
	cv.add_child(_lb_convert("levels", App.t("lb_convert_points"), App.t("lb_convert_points_note"), 0, 100))
	cv.add_child(_lb_convert("referrals", App.t("lb_convert_invites"), App.t("lb_convert_invites_note"), 0, 3))
	CargoUI.body(cb).add_child(cv)
	v.add_child(cb)

	var fb := CargoUI.panel(CargoUI.CREAM, 26, 14)
	var fh := UI.hbox(12)
	var fcol := UI.vbox(6)
	fcol.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fcol.add_child(CargoUI.label(App.t("lb_last_season"), 14, CargoUI.INK, true))
	# no season has been played yet, so there is no total and nothing to claim.
	# The buttons exist only when there is an amount behind them: a control that
	# looks pressable with nothing to claim is a promise the screen cannot keep.
	var last_total := -1.0
	# no dash standing in for a number: say there is nothing yet, and let the line
	# wrap inside the card's own column
	if last_total < 0.0:
		fcol.add_child(CargoUI.wrap(App.t("lb_last_season_none"), 14, Color("6b5a7d")))
	else:
		var far := UI.hbox(8)
		far.add_child(CargoUI.label(App.fmt(last_total), 26, Color("4f8c1a"), true, true))
		far.add_child(CargoUI.label(App.currency, 13, Color("4f8c1a"), true))
		far.add_child(UI.grow())
		fcol.add_child(far)
	fh.add_child(fcol)
	CargoUI.body(fb).add_child(fh)
	v.add_child(fb)
	v.add_child(_bottom_bar("levels"))
	return _frame_root


# on the board this is the season, not the day: a board that counts to midnight
# would be counting to a reset that does not exist, and with no season date there
# is nothing to count at all, so there is no timer rather than an empty one
func _countdown_text() -> String:
	if App.season_end > 0.0:
		return App.season_left_text()
	return ""


func _lb_row(rank: int, name: String, stars: int, me: bool) -> Control:
	var p := CargoUI.panel(Color("fff6d8") if me else Color("ffffff"), 14, 6, Color("e2d8ef") if not me else Color("e6c98a"), 2)
	var h := UI.hbox(8)
	h.layout_direction = Control.LAYOUT_DIRECTION_LTR
	# the reward column is the table's own number, and a table that does not add
	# up to the pool shows a dash rather than a figure that might be wrong
	var rew_txt := App.t("lb_no_prize")
	if rank > 0 and App.prize_table_ok():
		rew_txt = App.fmt(App.prize_for(rank))
	var rew := CargoUI.label(rew_txt, 14 if not me else 12, Color("6b5a7d"), true)
	rew.custom_minimum_size = Vector2(96, 0)
	rew.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var st := UI.hbox(4)
	st.custom_minimum_size = Vector2(96, 0)
	st.alignment = BoxContainer.ALIGNMENT_CENTER
	st.add_child(UI.Icon.new("star", 18, Color("ffb020")))
	st.add_child(CargoUI.label(str(stars), 16, CargoUI.INK, true, true))
	var nm := UI.hbox(6)
	nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if rank > 0:
		var badge := CargoUI.panel(Color("1f6b3a") if rank == 1 else Color("ded3ea"), 8, 6, Color("ffffff"), 0)
		badge.custom_minimum_size = Vector2(28, 0)
		CargoUI.body(badge).add_child(CargoUI.label(str(rank), 13, CargoUI.WHITE if rank == 1 else CargoUI.INK, true))
		nm.add_child(badge)
	# unranked: no badge at all, rather than two dashes standing in for one
	var nl := CargoUI.label(name, 15, CargoUI.INK, true)
	nl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nm.add_child(nl)
	h.add_child(nm)
	h.add_child(st)
	h.add_child(rew)
	CargoUI.body(p).add_child(h)
	return p


func _lb_convert(icon: String, title: String, note: String, cur: int, goal: int) -> Control:
	var p := CargoUI.panel(Color("ffffff"), 18, 10, Color("e2d8ef"), 2)
	var h := UI.hbox(10)
	h.add_child(CargoUI.disc(40, Color("f6ecff"), icon, Color("6b3fb0"), 21))
	var mid := UI.vbox(5)
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid.add_child(CargoUI.label(title, 14, CargoUI.INK, true))
	var tr := UI.hbox(6)
	# the number comes first so RTL puts it at the start edge, where the eye reads it
	tr.add_child(CargoUI.label("%d/%d" % [cur, goal], 13, CargoUI.INK, true, true))
	var bar := CargoUI.track(float(cur) / maxf(1.0, float(goal)), 20)
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tr.add_child(bar)
	mid.add_child(tr)
	mid.add_child(CargoUI.wrap(note, 11, Color("6b5a7d")))
	h.add_child(mid)
	CargoUI.body(p).add_child(h)
	return p


# the tier that is selected when the screen opens, or the largest one the
# balance reaches. A stored pick that is no longer affordable, or none at all,
# falls back to that instead of leaving a selection the submit button refuses.
func _affordable(stored: Variant, opts: Array, ok: Callable, floor_egp: float) -> float:
	var want := float(stored) if stored != null else 0.0
	if want > 0.0 and bool(ok.call(want)):
		return want
	var best := 0.0
	for o in opts:
		if bool(ok.call(float(o))) and float(o) > best:
			best = float(o)
	return best if best > 0.0 else floor_egp


func _opt_card(title: String, sub: String, selected: bool, enabled: bool, badge: String, on_press: Callable) -> Control:
	var b := Button.new()
	b.custom_minimum_size = Vector2(0, 74)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.disabled = not enabled
	b.pressed.connect(on_press)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("f6ecff") if selected else (Color("ffffff") if enabled else Color("eee7f3"))
	sb.set_corner_radius_all(16)
	sb.set_border_width_all(3 if selected else 2)
	sb.border_color = Color("6b3fb0") if selected else Color("e2d8ef")
	b.add_theme_stylebox_override("normal", sb)
	var hov := sb.duplicate()
	hov.bg_color = Color("f6ecff") if selected else Color("faf7fd")
	b.add_theme_stylebox_override("hover", hov)
	b.add_theme_stylebox_override("pressed", hov)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	var dis := sb.duplicate()
	dis.bg_color = Color("eee7f3")
	dis.border_color = Color("e6dff0")
	b.add_theme_stylebox_override("disabled", dis)
	var cv := CenterContainer.new()
	cv.set_anchors_preset(Control.PRESET_FULL_RECT)
	cv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box := UI.vbox(2)
	var l1 := CargoUI.label(title, 17, CargoUI.INK if enabled else Color("a99cb8"), true)
	l1.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	# a badge rides on the line under the amount rather than adding a third line:
	# a third line pushed the card taller than its neighbour and the two rows in
	# the grid stopped lining up
	var sub_line := sub if badge == "" else "%s · %s" % [sub, badge]
	var l2 := CargoUI.label(sub_line, 11, Color("6b5a7d") if enabled else Color("a99cb8"), true)
	l2.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(l1)
	box.add_child(l2)
	cv.add_child(box)
	b.add_child(cv)
	return b

func _c_field(placeholder: String, text: String = "", size: int = 15) -> LineEdit:
	var le := LineEdit.new()
	le.placeholder_text = placeholder
	le.text = text
	le.custom_minimum_size = Vector2(0, 46)
	le.add_theme_font_size_override("font_size", size)
	le.add_theme_color_override("font_color", CargoUI.INK)
	le.add_theme_color_override("font_placeholder_color", Color("9a8aa8"))
	le.add_theme_color_override("caret_color", Color("6b3fb0"))
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("ffffff")
	sb.set_corner_radius_all(12)
	sb.set_border_width_all(2)
	sb.border_color = Color("e2d8ef")
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	le.add_theme_stylebox_override("normal", sb)
	var foc := sb.duplicate()
	foc.border_color = Color("6b3fb0")
	le.add_theme_stylebox_override("focus", foc)
	return le


func _balance_card(icon_kind: String, amount_txt: String, egp: float, accent: Color) -> Control:
	var bal := CargoUI.panel(CargoUI.CREAM, 26, 16)
	var bv := UI.vbox(6)
	var hh := UI.hbox(8)
	hh.add_child(UI.Icon.new(icon_kind, 24.0, accent))
	hh.add_child(CargoUI.label(App.t("balance"), 15, CargoUI.INK, true))
	bv.add_child(hh)
	bv.add_child(CargoUI.label(amount_txt, 32, CargoUI.INK, true))
	bv.add_child(CargoUI.label(App.fmt(egp), 18, Color("b8630a"), true))
	bv.add_child(CargoUI.wrap(App.t("base_note") % App.BASE, 11, Color("6b5a7d")))
	CargoUI.body(bal).add_child(bv)
	return bal


func _route() -> String:
	# payout rail follows the COUNTRY; the display currency only formats amounts
	return App.rail_for(App.country)

func _gems_floor_egp() -> float:
	if _route() == "egypt":
		return App.GEMS_FLOOR_EGP
	return App.GEMS_FLOOR_USD / Rates.rate("USD")

func _demo_iban() -> String:
	# obviously-fake sample in the right shape for the country: a zeroed IBAN
	# with that country's prefix, or a plain account number where IBAN is not used
	if ["US", "IN", "CN"].has(App.country):
		return "0000 0000 0000"
	return "%s00 0000 0000 0000 0000 00" % App.country

var _wallet_le: LineEdit = null
var _wallet_err: Control = null
var _req_note: Label = null
var _pending_amount := 0.0            # the claim being sent, kept for the hold
var _pending_kind := ""               # gems or coins, so the right screen opens
var _add_us := 0
var _nodes := 0
var _open_seq := 0                   # which screen open is current
var _bg_field: Control = null       # the gradient behind every screen, built once
var _cache := {}                     # screen key -> a built screen, kept alive
var _cache_ready := false
var _splash_note: Label = null
var _launch_build_us := 0
var _dir_us := 0
var _old_us := 0
var _build_us := 0                    # cost of building the screen tree
var _last_pass_us := 0                # cost of the type pass, for the profiler
var _invite_status_lbl: Label = null   # the "where does my invite stand" line
var _code_published := false          # this session already published my code
var _invite_le = null                  # the invite code typed at sign-up
var _details_le = null                # the payout details field on this screen


# BEP20 (BNB Smart Chain) addresses are EVM addresses: 0x + 40 hex characters.
static func valid_bep20(addr: String) -> bool:
	var a := addr.strip_edges()
	if a.length() != 42:
		return false
	if not (a.begins_with("0x") or a.begins_with("0X")):
		return false
	for i in range(2, a.length()):
		var c := a[i]
		var hex: bool = (c >= "0" and c <= "9") or (c >= "a" and c <= "f") or (c >= "A" and c <= "F")
		if not hex:
			return false
	return true


# picking an amount redraws the screen so the chosen card is the chosen card
var _online_save := 0.0

# the online task counts time in the app, saved every half minute rather than
# every frame: a killed app loses at most the last half minute
func _process(dt: float) -> void:
	App.online_tick(dt)
	_online_save += dt
	if _online_save >= 30.0:
		_online_save = 0.0
		App.save_prefs()


func _pick(kind: String, val: float) -> void:
	_sel[kind] = val
	show_screen(kind)


func _pick_method(name: String) -> void:
	_sel["method"] = name
	show_screen(_route())


func _on_request(kind: String) -> void:
	var details: String = _details_le.text.strip_edges() if _details_le != null else ""
	var bad: bool = details == ""
	if _route() == "binance":
		bad = not valid_bep20(details)
	if _wallet_err != null:
		_wallet_err.visible = bad
		_wallet_err.text = App.t("req_details") if details == "" else App.t("addr_invalid")
		if _wallet_le != null:
			var sb: StyleBoxFlat = _wallet_le.get_theme_stylebox("normal").duplicate()
			sb.border_color = Color("c0392b") if bad else Color("e2d8ef")
			_wallet_le.add_theme_stylebox_override("normal", sb)
	if bad:
		if _req_note != null:
			_req_note.visible = false
		if _wallet_err == null:
			_toast(App.t("req_details"))
		return
	# one claim at a time: there is nothing to ask for until the open one is
	# settled or cancelled. This is about claims, not about earning - a player
	# with a claim open keeps every coin and gem he earns.
	if App.hold_open():
		_toast(App.t("claim_open"))
		show_screen(kind)
		return
	var amount := 0.0
	var balance := 0.0
	if kind == "gems":
		var egp: float = float(_sel.get("gems", _gems_floor_egp()))
		amount = float(int(round(egp * float(App.GEMS_PER_EGP))))
		balance = float(App.gems)
	else:
		amount = float(_sel.get("coins", 500.0))
		balance = float(App.coins)
	if amount <= 0.0:
		return
	var method := str(_sel.get("method", "Vodafone Cash"))
	var p = _cloud()
	if p == null:
		# no plugin off-device: say so rather than pretend a request was sent
		if _req_note != null:
			_req_note.visible = true
		return
	_pending_amount = amount
	_pending_kind = kind
	# the claim is always in EGP. The amount is a coin count or a gem count whose
	# worth is defined in EGP, and App.currency is only what the player sees on
	# screen - sending that would tell the admin "500 USD" for a claim of 500 EGP
	p.requestWithdrawal(kind, amount, "EGP", method, details, balance)
	if _req_note != null:
		_req_note.visible = true


# a secondary action: no fill, no gradient, just an outline and the words. The
# claim is the important thing on this screen; cancelling is available, not urged.
func _quiet_button(txt: String, cb: Callable) -> Control:
	var b := Button.new()
	b.text = txt
	b.custom_minimum_size = Vector2(0, 46)
	b.add_theme_font_size_override("font_size", 15)
	b.add_theme_color_override("font_color", Color("6b4a00"))
	b.add_theme_color_override("font_hover_color", Color("6b4a00"))
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("fffaf0")
	sb.set_corner_radius_all(14)
	sb.set_border_width_all(2)
	sb.border_color = Color("e0cfa4")
	b.add_theme_stylebox_override("normal", sb)
	b.add_theme_stylebox_override("hover", sb)
	b.add_theme_stylebox_override("pressed", sb)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.pressed.connect(cb)
	return b


# what a player sees while his claim is open: the balance is locked, and the
# one thing he can do about it is take the request back
func _hold_card() -> Control:
	var card := CargoUI.panel(Color("fff3d6"), 18, 12, Color("e6c98a"), 2)
	var v := UI.vbox(9)
	v.add_child(CargoUI.label(App.t("hold_pending"), 13, Color("6b4a00"), true))
	v.add_child(CargoUI.label(App.fmt(App.hold_amount), 16, CargoUI.INK, true, true))
	# the condition, and nothing else about why: this panel only exists once a
	# claim has been submitted, so nothing before that point can hint at it. The
	# number of days is computed from the amount, never typed. With the switch off
	# the panel is the claim and nothing else - no counter, no ad surface.
	if not App.condition_on():
		v.add_child(_quiet_button(App.t("hold_cancel"), func(): _cancel_hold()))
		CargoUI.body(card).add_child(v)
		return card
	var need := App.act_days_needed(App.hold_amount)
	v.add_child(CargoUI.wrap(App.t("act_rule") % [App.ACT_ADS_PER_DAY, App.count_unit(need, "d")], 12, Color("6b4a00")))
	if App.act_ready(App.hold_amount):
		v.add_child(CargoUI.label(App.t("act_ready"), 13, Color("2f7a18"), true))
	else:
		v.add_child(CargoUI.label(App.t("act_progress") % [App.act_days, App.count_unit(need, "d")], 13, Color("b8630a"), true))
		v.add_child(CargoUI.label(App.t("act_today") % [App.act_today_ads(), App.ACT_ADS_PER_DAY], 12, Color("6b4a00"), true))
		# these ads pay nothing and are not the rewarded ones: a separate surface,
		# counted here and credited nowhere
		var wb := UI.button(App.t("act_watch"), Color("e9a13a"), Color("3a2200"), 15, 44, 12, true)
		wb.pressed.connect(func(): _watch_condition_ad())
		v.add_child(wb)
	v.add_child(_quiet_button(App.t("hold_cancel"), func(): _cancel_hold()))
	CargoUI.body(card).add_child(v)
	return card


# the withdrawal-page ad: it exists to be counted and pays nothing. It goes
# through the surface that credits no balance, so it cannot reach the rewarded
# path, the ad task or the daily ad counter.
func _watch_condition_ad() -> void:
	if not Ads.show_task_ad(func(): _condition_ad_closed()):
		_toast(App.t("act_ad_unavailable"))
		return


func _condition_ad_closed() -> void:
	# one counted ad, no credit anywhere. The day qualifies on the thirtieth, and
	# the count is written to the account on every one of them so a reinstall in
	# the middle of a day does not lose the day's work.
	App.act_count_ad()
	App.save_prefs()
	_push_progress()
	if _current != "":
		show_screen(_current)


# everything under a locked account is dimmed and untappable: the rules would
# refuse a second claim, and a control that looks live and then fails reads as a
# broken app rather than a locked account
func _lock_controls(n: Node) -> void:
	# modulate only on the root: children inherit it, and setting it at every level
	# multiplies it down to nothing
	if n is Control:
		(n as Control).modulate = Color(1, 1, 1, 0.5)
	_disable_inside(n)


func _disable_inside(n: Node) -> void:
	if n is BaseButton:
		(n as BaseButton).disabled = true
		(n as BaseButton).mouse_filter = Control.MOUSE_FILTER_IGNORE
	for c in n.get_children():
		_disable_inside(c)


func _method_card() -> Control:
	var card := CargoUI.panel(Color("ffffff"), 20, 12, Color("e2d8ef"), 2)
	var v := UI.vbox(9)
	_details_le = null
	v.add_child(CargoUI.label(App.t("method_title"), 15, CargoUI.INK, true))
	if _route() == "egypt":
		var grid := GridContainer.new()
		grid.columns = 3
		grid.add_theme_constant_override("h_separation", 8)
		grid.add_theme_constant_override("v_separation", 8)
		var methods := ["Vodafone Cash", "Etisalat Cash", "InstaPay", "Fawry", "Orange Cash", "WE"]
		var chosen := str(_sel.get("method", methods[0]))
		for i in range(methods.size()):
			var on: bool = chosen == methods[i]
			var b := Button.new()
			b.text = methods[i]
			b.custom_minimum_size = Vector2(0, 42)
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			b.add_theme_font_size_override("font_size", 12)
			b.add_theme_color_override("font_color", CargoUI.WHITE if on else CargoUI.INK)
			var sb := StyleBoxFlat.new()
			sb.bg_color = Color("6b3fb0") if on else Color("f6f1fb")
			sb.set_corner_radius_all(12)
			sb.set_border_width_all(2)
			sb.border_color = Color("4a2a7a") if on else Color("e2d8ef")
			b.add_theme_stylebox_override("normal", sb)
			b.add_theme_stylebox_override("hover", sb)
			b.add_theme_stylebox_override("pressed", sb)
			b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
			var pick_name: String = methods[i]
			b.pressed.connect(func(): _pick_method(pick_name))
			grid.add_child(b)
		v.add_child(grid)
		v.add_child(CargoUI.label(App.t("method_phone"), 12, Color("6b5a7d"), true))
		_details_le = _c_field("010 1234 5678", "", 15)
		v.add_child(_details_le)
		v.add_child(CargoUI.label(App.t("method_name"), 12, Color("6b5a7d"), true))
		v.add_child(_c_field(App.t("method_name"), App.user_name(), 15))
	elif _route() == "bank":
		var hb := UI.hbox(8)
		var rp := CargoUI.panel(Color("f6ecff"), 12, 5, Color("d9c6f2"), 2)
		CargoUI.body(rp).add_child(CargoUI.label(App.t("rail_bank"), 12, Color("6b3fb0"), true))
		hb.add_child(rp)
		hb.add_child(UI.grow())
		v.add_child(hb)
		v.add_child(CargoUI.label(App.t("method_iban"), 12, Color("6b5a7d"), true))
		_details_le = _c_field("EG38 0019 0005 0000 0002 1234 5678 9", "", 13)
		v.add_child(_details_le)
		v.add_child(CargoUI.label(App.t("method_holder"), 12, Color("6b5a7d"), true))
		v.add_child(_c_field(App.t("method_holder"), App.user_name(), 15))
	else:
		var h := UI.hbox(8)
		var rp2 := CargoUI.panel(Color("f6ecff"), 12, 5, Color("d9c6f2"), 2)
		CargoUI.body(rp2).add_child(CargoUI.label(App.t("route_binance"), 12, Color("6b3fb0"), true))
		h.add_child(rp2)
		h.add_child(UI.grow())
		v.add_child(h)
		v.add_child(CargoUI.label(App.t("method_addr"), 12, Color("6b5a7d"), true))
		_wallet_le = _c_field(App.t("addr_placeholder"), "", 13)
		_details_le = _wallet_le
		v.add_child(_wallet_le)
		_wallet_err = CargoUI.wrap(App.t("addr_invalid"), 12, Color("c0392b"))
		_wallet_err.visible = false
		v.add_child(_wallet_err)
	CargoUI.body(card).add_child(v)
	return card


func _withdraw_gems() -> Control:
	var v := _frame(30, 18, 12, true)
	v.add_child(_header(App.t("withdraw_gems"), "home", App.t("withdraw_sub")))
	v.add_child(_balance_card("gem", "%s %s" % [App.int_gems(), App.t("gems_unit")], App.gems_egp(), UI.GEM))

	var floor_egp := _gems_floor_egp()
	var floor_gems := int(round(floor_egp * float(App.GEMS_PER_EGP)))
	var can: bool = App.gems >= floor_gems

	var rate_txt := App.t("rate_line") % App.fmt(1.0)
	if App.currency != "EGP":
		var per_unit := int(round(100.0 / Rates.rate(App.currency)))
		rate_txt = "%s %s = 1 %s" % [App.count(per_unit), App.t("gems_unit"), App.currency]
	var rate := CargoUI.panel(Color("f6f1fb"), 16, 10, Color("e2d8ef"), 2)
	var rh := UI.hbox(8)
	rh.add_child(UI.Icon.new("gem", 15.0, UI.GEM))
	rh.add_child(CargoUI.label(rate_txt, 13, CargoUI.INK, true))
	CargoUI.body(rate).add_child(rh)
	v.add_child(rate)

	var amt := CargoUI.panel(Color("ffffff"), 20, 12, Color("e2d8ef"), 2)
	var av := UI.vbox(10)
	av.add_child(CargoUI.label(App.t("amount_title"), 15, CargoUI.INK, true))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	var opts: Array = []
	for o in [floor_egp, floor_egp * 2.0, floor_egp * 5.0, App.gems_egp()]:
		# the top multiple and the whole balance can be the same number, and two
		# cards saying the same thing look like a bug
		var dup := false
		for have in opts:
			if is_equal_approx(float(have), float(o)):
				dup = true
		if not dup:
			opts.append(o)
	var cards: Array = []
	var sel: float = _affordable(_sel.get("gems", 0.0), opts, func(o): return App.gems >= int(round(float(o) * float(App.GEMS_PER_EGP))), floor_egp)
	for o in opts:
		var label_txt := App.t("all") if is_equal_approx(o, App.gems_egp()) else App.fmt(o)
		var sub := "%s %s" % [App.count(round(o * float(App.GEMS_PER_EGP))), App.t("gems_unit")]
		var enabled: bool = can and App.gems_egp() >= o
		cards.append(_opt_card(label_txt, sub, is_equal_approx(o, sel), enabled, "", func(): _pick("gems", o)))
	# three cards in two columns leaves a hole at the bottom left, which reads as
	# a missing option rather than a short list: the odd card takes the full
	# width under the pairs
	var gv := UI.vbox(10)
	var pair_n: int = cards.size() / 2
	for i in range(pair_n * 2):
		grid.add_child(cards[i])
	gv.add_child(grid)
	if cards.size() % 2 == 1:
		gv.add_child(cards[cards.size() - 1])
	av.add_child(gv)
	av.add_child(CargoUI.wrap(App.t("min_note") % [App.fmt(floor_egp), App.count(floor_gems)], 12, Color("b8630a") if can else Color("c0392b")))
	if not can:
		av.add_child(CargoUI.wrap(App.t("below_min"), 12, Color("c0392b")))
	CargoUI.body(amt).add_child(av)
	v.add_child(amt)
	if App.hold_open():
		_lock_controls(amt)

	if App.hold_open():
		v.add_child(_hold_card())
	var methods := _method_card()
	if App.hold_open():
		_lock_controls(methods)
	v.add_child(methods)

	var btn := CargoUI.tex_button(App.t("request_btn"), "res://assets/wenrexa/btn_gold.png", 62, Color("5a3200"), 20,
		func(): _on_request("gems"))
	btn.disabled = not can or App.hold_open()
	# the textured button keeps its gold face when disabled, so a locked account
	# would still show the brightest control on the page inviting a tap that
	# cannot work
	if App.hold_open():
		_lock_controls(btn)
	v.add_child(btn)
	_req_note = CargoUI.label(App.t("request_ok"), 13, Color("2f7a18"), true)
	_req_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_req_note.visible = false
	v.add_child(_req_note)
	v.add_child(UI.grow())
	return _frame_root

func _withdraw_coins() -> Control:
	var v := _frame(30, 18, 12, true)
	v.add_child(_header(App.t("withdraw_coins"), "home", App.t("withdraw_sub")))
	v.add_child(_balance_card("coin", "%s %s" % [App.count(App.coins), App.t("coins_unit")], App.coins_egp(), Color("4fae2e")))

	var note := CargoUI.panel(Color("f6f1fb"), 16, 10, Color("e2d8ef"), 2)
	CargoUI.body(note).add_child(CargoUI.wrap(App.t("coins_fixed_note"), 13, CargoUI.INK))
	v.add_child(note)

	var amt := CargoUI.panel(Color("ffffff"), 20, 12, Color("e2d8ef"), 2)
	var av := UI.vbox(10)
	av.add_child(CargoUI.label(App.t("amount_title"), 15, CargoUI.INK, true))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	# 1, 5, 10 and 50 EGP at 1,000 coins to the pound. The old 50/500/1000/1500
	# were pound-sized because a coin was a pound; at this peg they would be
	# five piastres to a pound and a half, which is not a withdrawal.
	# the coin tiers are the gem tiers: 6, 12 and 30 pounds, plus the whole
	# balance. They come from the floor and the peg rather than from a typed
	# list, so a change to either moves the grid with it. The 1 pound tier that
	# used to sit here is gone: it was below the minimum, and a tier nobody can
	# select is worse than no tier.
	var floor_egp: float = App.COINS_FLOOR_EGP
	var floor_coins: float = round(floor_egp * float(App.COINS_PER_EGP))
	var can: bool = App.coins >= floor_coins
	var opts: Array = []
	for o in [floor_egp, floor_egp * 2.0, floor_egp * 5.0, App.coins_egp()]:
		var dup := false
		for have in opts:
			if is_equal_approx(float(have), float(o)):
				dup = true
		if not dup:
			opts.append(o)
	var sel: float = _affordable(_sel.get("coins", 0.0), opts, func(o): return App.coins >= round(float(o) * float(App.COINS_PER_EGP)), floor_egp)
	var cards: Array = []
	for o in opts:
		# the tiers are coin counts, so they compare with the coin balance. Comparing
		# an EGP value against a coin count was invisible while a coin was a pound
		# and would have been wrong the moment it stopped being one.
		var coins_for: float = round(float(o) * float(App.COINS_PER_EGP))
		var enabled: bool = can and App.coins >= coins_for
		# the headline is what the tier is worth, the line under it is the coin count
		# it takes. The count is never printed with a currency symbol: 1,000 coins is
		# one pound, and "1,000 EGP" for it was wrong.
		var title_txt := App.t("all") if is_equal_approx(o, App.coins_egp()) else App.fmt(o)
		var sub_txt := "%s %s" % [App.count(coins_for), App.t("coins_unit")]
		cards.append(_opt_card(title_txt, sub_txt, is_equal_approx(o, sel), enabled, "", func(): _pick("coins", o)))
	# the odd card takes the full width, as on the gem screen: three cards in two
	# columns leaves a hole that reads as a missing option
	var gv := UI.vbox(10)
	var pair_n: int = cards.size() / 2
	for i in range(pair_n * 2):
		grid.add_child(cards[i])
	gv.add_child(grid)
	if cards.size() % 2 == 1:
		gv.add_child(cards[cards.size() - 1])
	av.add_child(gv)
	av.add_child(CargoUI.wrap(App.t("min_note_coins") % [App.fmt(floor_egp), App.count(floor_coins)], 12, Color("b8630a") if can else Color("c0392b")))
	if not can:
		av.add_child(CargoUI.wrap(App.t("below_min"), 12, Color("c0392b")))
	CargoUI.body(amt).add_child(av)
	v.add_child(amt)
	if App.hold_open():
		_lock_controls(amt)

	if App.hold_open():
		v.add_child(_hold_card())
	var methods := _method_card()
	if App.hold_open():
		_lock_controls(methods)
	v.add_child(methods)

	var btn := CargoUI.tex_button(App.t("request_btn"), "res://assets/wenrexa/btn_gold.png", 62, Color("5a3200"), 20,
		func(): _on_request("coins"))
	btn.disabled = not can or App.hold_open()
	if App.hold_open():
		_lock_controls(btn)
	v.add_child(btn)
	_req_note = CargoUI.label(App.t("request_ok"), 13, Color("2f7a18"), true)
	_req_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_req_note.visible = false
	v.add_child(_req_note)
	v.add_child(UI.grow())
	return _frame_root

func _hairline() -> Control:
	var r := ColorRect.new()
	r.color = UI.ARENA_LINE
	r.custom_minimum_size = Vector2(0, 1)
	return r


func _stage_row(label: String) -> Control:
	var row := _arena_panel(UI.ARENA_CARD, 16, UI.ARENA_LINE, 10)
	var h := UI.hbox(10)
	var col := UI.vbox(2)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_child(UI.lab(label, 13, UI.TXT, true))
	col.add_child(UI.lab(App.t("ref_stage_note"), 11, UI.MUTED))
	h.add_child(col)
	h.add_child(UI.Icon.new("coin", 16, UI.GOLD))
	h.add_child(UI.lab("—", 15, UI.ARENA_GOLD, true))
	row.add_child(h)
	return row


func _referrals() -> Control:
	_referrals_load()
	var v := _frame(12, 12, 10, true)
	v.add_child(_c_header(App.t("referrals"), "home", ""))

	# what an invite is worth, and what makes it count. The two numbers come from
	# App, never typed here.
	var hero := CargoUI.panel(CargoUI.CREAM, 26, 14)
	var hv := UI.vbox(10)
	var hrow := UI.hbox(12)
	var hcol := UI.vbox(4)
	hcol.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hcol.add_child(CargoUI.label(App.t("ref_reward_label"), 17, CargoUI.INK, true))
	var amtrow := UI.hbox(6)
	amtrow.add_child(UI.Icon.new("gem", 22, UI.GEM))
	amtrow.add_child(CargoUI.label(App.count(App.PER_INVITE_REWARD), 26, Color("b8630a"), true, true))
	amtrow.add_child(CargoUI.label(App.t("gems_unit"), 13, Color("8a6a3a"), true))
	amtrow.add_child(UI.grow())
	hcol.add_child(amtrow)
	hcol.add_child(CargoUI.wrap(App.t("ref_reward_note"), 12, Color("6b5a7d")))
	hrow.add_child(hcol)
	hrow.add_child(CargoUI.chest("gold", 76))
	hv.add_child(hrow)
	hv.add_child(CargoUI.wrap(App.t("ref_welcome_line") % App.count(App.INVITE_WELCOME), 12, Color("6b5a7d")))
	# the app's own primary, not a kit button: flat accent fill, white label, the
	# same corner language as every other primary in the app
	var share := UI.button(App.t("ref_share_link"), Color("6b3fb0"), CargoUI.WHITE, 19, 58, 16, true)
	share.pressed.connect(_share_link)
	hv.add_child(share)
	# the code, for the case where the link did not carry
	var field := CargoUI.panel(Color("ffffff"), 16, 10, Color("e2d8ef"), 2)
	var fh := UI.hbox(8)
	fh.add_child(CargoUI.label(App.t("code_title"), 12, Color("6b5a7d"), true))
	fh.add_child(UI.grow())
	var code := App.referral_code_get()
	# the code is a machine token, not prose. It is laid out left to right even on
	# an Arabic screen, and it uses the engine's own font because the app's faces
	# are an Arabic subset, a CJK face and a display face: none of them draws Latin
	# letters cleanly at this size, and the code came out smeared.
	var cl := Label.new()
	cl.text = code
	cl.add_theme_font_size_override("font_size", 20)
	cl.add_theme_color_override("font_color", CargoUI.INK)
	# the project's default theme font is the handwriting face, so a plain Label
	# draws the code in script. Signage is the one face here with clean Latin.
	var cf := load("res://fonts/Signage-Bold.ttf")
	if cf != null:
		cl.add_theme_font_override("font", cf)
	cl.layout_direction = Control.LAYOUT_DIRECTION_LTR
	cl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	fh.add_child(cl)
	var cpy := UI.icon_button("copy", 34, false, Color("6b3fb0"), 18.0)
	cpy.pressed.connect(func(): _copy_code(code))
	fh.add_child(cpy)
	CargoUI.body(field).add_child(fh)
	hv.add_child(field)
	hv.add_child(CargoUI.wrap(App.t("ref_code_hint"), 11, Color("8a7a9c")))
	CargoUI.body(hero).add_child(hv)
	v.add_child(hero)

	# counted and pending, side by side: the difference the player has to see
	var counters := UI.hbox(10)
	for pair in [["ref_counted_title", App.invites_counted(), Color("2f7a18")],
				 ["ref_pending_title", App.invites_pending(), Color("b8630a")]]:
		var cp := CargoUI.panel(CargoUI.CARD2, 20, 10)
		cp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var cv := UI.vbox(4)
		cv.add_child(CargoUI.label(App.t(str(pair[0])), 12, Color("5a4a6e"), true))
		cv.add_child(CargoUI.label(str(int(pair[1])), 24, pair[2], true, true))
		CargoUI.body(cp).add_child(cv)
		counters.add_child(cp)
	v.add_child(counters)

	# the list: one row per person, and the state is the whole point of the row
	var hc := CargoUI.panel(Color("f6f1fb"), 24, 10)
	var lv := UI.vbox(8)
	var lh := UI.hbox(8)
	lh.add_child(CargoUI.label(App.t("invite_list_title"), 14, CargoUI.INK, true))
	lh.add_child(UI.grow())
	lv.add_child(lh)
	var shown := 0
	for r in App.referrals:
		if not (r is Dictionary):
			continue
		if shown > 0:
			var sep := ColorRect.new()
			sep.color = Color("e2d8ef")
			sep.custom_minimum_size = Vector2(0, 1)
			sep.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			lv.add_child(sep)
		lv.add_child(_invite_row(r))
		shown += 1
	if shown == 0:
		lv.add_child(CargoUI.wrap(App.t("ref_list_empty"), 12, Color("6b5a7d")))
	CargoUI.body(hc).add_child(lv)
	v.add_child(hc)
	v.add_child(CargoUI.wrap(App.t("ref_counts_note"), 11, Color(1, 1, 1, 0.75)))
	v.add_child(_bottom_bar("referrals"))
	return _frame_root


# one invite. Pending and counted must not look alike: the pending row says what
# it is waiting for, and the counted row says what it paid.
func _invite_row(r: Dictionary) -> Control:
	var name := str(r.get("name", ""))
	if name == "":
		name = str(r.get("uid", "")).substr(0, 6)
	var counted := str(r.get("status", "pending")) == "counted"
	var rh := UI.hbox(10)
	var av := CargoUI.disc(36, Color("f6ecff"), "", Color("6b3fb0"), 0.0)
	var avl := CargoUI.label(name.substr(0, 1), 15, Color("6b3fb0"), true)
	avl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	avl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	avl.set_anchors_preset(Control.PRESET_FULL_RECT)
	av.add_child(avl)
	rh.add_child(av)
	var mid := UI.vbox(2)
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid.add_child(CargoUI.label(name, 14, CargoUI.INK, true))
	var sub := ""
	if counted:
		sub = App.t("ref_counted_paid") % App.count(App.PER_INVITE_REWARD)
	else:
		sub = App.t("ref_pending_wait") % name
	mid.add_child(CargoUI.label(sub, 11, Color("6b5a7d"), false))
	rh.add_child(mid)
	var col: Color = Color("2f7a18") if counted else Color("b8630a")
	var bg: Color = Color("e8f5e0") if counted else Color("fdf1dc")
	var pill := CargoUI.panel(bg, 12, 6, col, 2)
	var pl := CargoUI.label(App.t("ref_state_counted" if counted else "ref_state_pending"), 12, col, true)
	pl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	CargoUI.body(pill).add_child(pl)
	pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	rh.add_child(pill)
	return rh


func _referrals_load() -> void:
	var p = _cloud()
	if p == null:
		return
	# the code goes up first, on this device, once: a referral can only reference a
	# code document that already exists, because the rule reads it and a same-batch
	# write is invisible to that read
	if p.has_method("writeCode") and not _code_published:
		_code_published = true
		p.writeCode(App.referral_code_get())
	if p.has_method("loadReferrals"):
		p.loadReferrals()


func _on_referrals_loaded(payload: String) -> void:
	var arr = JSON.parse_string(payload)
	if not (arr is Array):
		return
	var rows: Array = []
	for r in arr:
		if r is Dictionary:
			rows.append(r)
	rows.sort_custom(func(a, b): return float(a.get("created_at", 0)) > float(b.get("created_at", 0)))
	App.referrals = rows
	if _current == "referrals":
		show_screen("referrals")


func _copy_code(code: String) -> void:
	DisplayServer.clipboard_set(code)
	_toast(App.t("code_copied"))


func _share_code() -> void:
	_share_link()


# one tap: the link carries the code, and the app attaches the invitee to it when
# they sign up. The message is in the player's language.
func _share_link() -> void:
	var link := App.invite_link()
	# no host configured yet: share the code on its own rather than a link that
	# would not open
	var msg := App.t("share_msg") % link if link != "" else App.t("share_msg") % App.referral_code_get()
	DisplayServer.clipboard_set(msg)
	var url := "https://wa.me/?text=" + msg.uri_encode()
	OS.shell_open(url)


# one line over whatever is on screen, gone by itself. It wraps, because the
# refusal line is a sentence and a clipped sentence is worse than none.
func _toast(txt: String) -> void:
	var p := CargoUI.panel(Color("1f1533"), 14, 10, Color("4a3570"), 2)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := CargoUI.wrap(txt, 13, Color("ffffff"))
	l.custom_minimum_size = Vector2(300, 0)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	CargoUI.body(p).add_child(l)
	_holder.add_child(p)
	p.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	p.position = Vector2((get_viewport_rect().size.x - 400) * 0.5, get_viewport_rect().size.y - 230)
	var tw := create_tween()
	tw.tween_interval(2.2)
	tw.tween_property(p, "modulate:a", 0.0, 0.4)
	tw.tween_callback(func(): p.queue_free())


func _c_stage_row(label: String) -> Control:
	var p := CargoUI.panel(Color("ffffff"), 16, 9, Color("e2d8ef"), 2)
	var h := UI.hbox(10)
	h.add_child(CargoUI.disc(38, Color("f6ecff"), "chest", Color("6b3fb0"), 20))
	var col := UI.vbox(3)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_child(CargoUI.label(label, 14, CargoUI.INK, true))
	col.add_child(CargoUI.label(App.t("ref_stage_note"), 11, Color("6b5a7d")))
	h.add_child(col)
	var chip := CargoUI.panel(Color("fff6e0"), 12, 6, Color("efd9a8"), 2)
	var chr := UI.hbox(4)
	chr.add_child(UI.Icon.new("gem", 15, UI.GEM))
	chr.add_child(CargoUI.label("—", 15, Color("b8630a"), true, true))
	chr.add_child(CargoUI.label(App.t("gems_unit"), 10, Color("8a6a3a"), true))
	CargoUI.body(chip).add_child(chr)
	h.add_child(chip)
	CargoUI.body(p).add_child(h)
	return p


func _gem_chip(txt: String, size: int = 14) -> Control:
	var chip := CargoUI.panel(Color("fff6e0"), 12, 6, Color("efd9a8"), 2)
	var h := UI.hbox(4)
	h.add_child(UI.Icon.new("gem", 15, UI.GEM))
	h.add_child(CargoUI.label(txt, size, Color("b8630a"), true))
	CargoUI.body(chip).add_child(h)
	return chip


func _levels() -> Control:
	# the Upgrades screen, in his four categories: weapons, power, squad size,
	# vehicles. One concrete upgrade each, paid in gold, applied in the run.
	var v := _frame(12, 14, 10)
	v.add_child(_c_header(App.t("upgrades_title"), "home", ""))
	v.add_child(CargoUI.wrap(App.t("upg_note"), 12, Color(1, 1, 1, 0.85)))

	var gold_card := CargoUI.panel(CargoUI.CREAM, 26, 14)
	var gh := UI.hbox(10)
	gh.add_child(CargoUI.disc(44, Color("fff1cc"), "chest", Color("b8860b"), 26))
	var gcol := UI.vbox(2)
	gcol.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gcol.add_child(CargoUI.label(App.t("gold_unit"), 12, Color("6b5a7d"), true))
	gcol.add_child(CargoUI.label(App.count(App.gold), 30, CargoUI.INK, true))
	gh.add_child(gcol)
	CargoUI.body(gold_card).add_child(gh)
	v.add_child(gold_card)

	# a grid: two per row, three on the top row when the count is odd
	var n_cards: int = App.UPGRADES.size()
	var cols: int = 2 if n_cards % 2 == 0 else 3
	var grid := GridContainer.new()
	grid.columns = cols
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	for u in App.UPGRADES:
		var uid: String = str(u["id"])
		var owned: bool = App.owns(uid)
		var card := CargoUI.panel(Color("ffffff"), 18, 10, Color("e2d8ef"), 2)
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var col := UI.vbox(6)
		# the picture is a crop of the run itself, rendered by dev/cardshot.gd
		# under the game's own lights; a card without one keeps its icon
		var card_png := "res://assets/new/cards/%s.png" % uid
		if ResourceLoader.exists(card_png):
			var tr := TextureRect.new()
			tr.texture = load(card_png)
			tr.custom_minimum_size = Vector2(0, 96)
			tr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
			col.add_child(tr)
		else:
			var pic := CenterContainer.new()
			pic.custom_minimum_size = Vector2(0, 78)
			var icon_kind: String = str(u.get("icon", "bolt"))
			var icon_col: Color = Color("6b3fb0") if uid != "vehicles" else Color("8a7a9c")
			pic.add_child(CargoUI.disc(64, Color("f6ecff") if uid != "vehicles" else Color("efe9f5"), icon_kind, icon_col, 34))
			col.add_child(pic)
		col.add_child(CargoUI.label(App.t(str(u["cat"])), 10, Color("8a7a9c"), true))
		col.add_child(CargoUI.label(App.t(str(u["name"])), 14, CargoUI.INK, true))
		col.add_child(CargoUI.wrap(App.t(str(u["effect"])), 10, Color("6b5a7d")))
		var price: int = int(u["price"])
		if owned:
			var pill := CargoUI.panel(Color("cfe8c4"), 12, 7, Color("a9cf9b"), 2)
			CargoUI.body(pill).add_child(CargoUI.label(App.t("upg_owned"), 12, Color("2f6b22"), true))
			col.add_child(pill)
		else:
			var can: bool = App.gold >= price
			var b := Button.new()
			b.custom_minimum_size = Vector2(0, 40)
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			b.add_theme_font_size_override("font_size", 12)
			var f2 := UI.font_bold()
			if f2 != null:
				b.add_theme_font_override("font", f2)
			var sb2 := StyleBoxFlat.new()
			sb2.set_corner_radius_all(12)
			sb2.set_border_width_all(2)
			if can:
				b.text = "%s · %d %s" % [App.t("upg_buy"), price, App.t("gold_unit")]
				b.add_theme_color_override("font_color", Color.WHITE)
				b.add_theme_color_override("font_hover_color", Color.WHITE)
				b.add_theme_color_override("font_pressed_color", Color.WHITE)
				sb2.bg_color = Color("3f9c35")
				sb2.border_color = Color("2f7a28")
				sb2.shadow_color = Color(0, 0, 0, 0.22)
				sb2.shadow_size = 4
				sb2.shadow_offset = Vector2(0, 3)
				b.pressed.connect(func(): _buy_upgrade(uid))
			else:
				b.text = App.t("upg_short") % (price - App.gold)
				b.add_theme_color_override("font_color", Color("8a7a9c"))
				b.add_theme_color_override("font_disabled_color", Color("8a7a9c"))
				sb2.bg_color = Color("f4eff9")
				sb2.border_color = Color("d8cde6")
				b.disabled = true
			b.add_theme_stylebox_override("normal", sb2)
			var hov2 := sb2.duplicate()
			hov2.bg_color = Color("4bb040") if can else Color("f4eff9")
			b.add_theme_stylebox_override("hover", hov2)
			b.add_theme_stylebox_override("pressed", hov2)
			b.add_theme_stylebox_override("disabled", sb2)
			b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
			col.add_child(b)
		CargoUI.body(card).add_child(col)
		grid.add_child(card)
	v.add_child(grid)

	v.add_child(UI.grow())
	v.add_child(_bottom_bar("levels"))
	return _frame_root

func _level_tile(n: int, unlocked: bool) -> Control:
	var b := Button.new()
	b.custom_minimum_size = Vector2(0, 112)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.disabled = not unlocked
	var sb := StyleBoxFlat.new()
	sb.bg_color = (Color("fff4d6") if n == 6 else Color("ffffff")) if unlocked else Color("d9cdea")
	sb.set_corner_radius_all(16)
	sb.set_border_width_all(4 if n == 6 else 2)
	sb.border_color = Color("e8a13a") if n == 6 else (Color("e2d8ef") if unlocked else Color("c6b6dc"))
	b.add_theme_stylebox_override("normal", sb)
	var hov := sb.duplicate()
	hov.bg_color = Color("f6ecff") if unlocked else sb.bg_color
	b.add_theme_stylebox_override("hover", hov)
	b.add_theme_stylebox_override("pressed", hov)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.add_theme_stylebox_override("disabled", sb)
	var l := CargoUI.label(str(n), 22 if n == 6 else 20, CargoUI.INK if unlocked else Color("7f6d99"), true)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.set_anchors_preset(Control.PRESET_FULL_RECT)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(l)
	return b


func _fight_screen() -> Control:
	var f: Control = load("res://scripts/fight.gd").new()
	var pd: Dictionary = Sim.ROSTER[_sel_fighter]
	var pool: Array = []
	for i in range(Sim.ROSTER.size()):
		if i != _sel_fighter:
			pool.append(Sim.ROSTER[i])
	var ad: Dictionary = pool[randi() % pool.size()]
	f.setup(pd, ad)
	return f


func _fighter_card(i: int) -> Control:
	var d: Dictionary = Sim.ROSTER[i]
	var on: bool = i == _sel_fighter
	var card := CargoUI.panel(CargoUI.CREAM if on else CargoUI.CARD, 24, 12,
		Color("6b3fb0") if on else Color("ffffff"), 4 if on else 3)
	var h := UI.hbox(12)

	# portrait: the fighter's own colour with their initial, outlined like the rest of the kit
	var fcol: Color = Color(str(d["col"]))
	var pd := PanelContainer.new()
	pd.custom_minimum_size = Vector2(60, 60)
	pd.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var psb := StyleBoxFlat.new()
	psb.bg_color = fcol
	psb.set_corner_radius_all(30)
	psb.set_border_width_all(3)
	psb.border_color = CargoUI.OUTLINE_C
	pd.add_theme_stylebox_override("panel", psb)
	var ini := CargoUI.label(str(App.t(str(d["name_key"]))).substr(0, 1), 27, Color("ffffff"), true, true)
	ini.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ini.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	pd.add_child(ini)
	h.add_child(pd)

	var mid := UI.vbox(3)
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var nm := CargoUI.label(App.t(str(d["name_key"])), 22, CargoUI.INK, true)
	nm.add_theme_font_override("font", UI.font_hand(App.lang))
	mid.add_child(nm)
	mid.add_child(CargoUI.label(App.t(str(d["role_key"])), 12, Color("6b5a7d"), false))
	h.add_child(mid)

	var sv := UI.vbox(5)
	sv.custom_minimum_size = Vector2(228, 0)
	sv.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sv.add_child(_c_stat(App.t("stat_pow"), float(d["dmg"]) / 1.2, Color("e0562f")))
	sv.add_child(_c_stat(App.t("stat_speed"), float(d["speed"]) / 1.2, Color("3f9be0")))
	sv.add_child(_c_stat(App.t("stat_guard"), float(d["stam"]) / 120.0, Color("4fb85a")))
	h.add_child(sv)

	if on:
		h.add_child(CargoUI.disc(30, Color("6b3fb0"), "check", Color("ffffff"), 18))

	CargoUI.body(card).add_child(h)
	var btn := Button.new()
	btn.flat = true
	btn.set_anchors_preset(Control.PRESET_FULL_RECT)
	btn.pressed.connect(func():
		_sel_fighter = i
		show_screen("roster"))
	card.add_child(btn)
	return card


func _c_stat(name_txt: String, v: float, col: Color) -> Control:
	var h := UI.hbox(8)
	var l := CargoUI.label(name_txt, 11, Color("6b5a7d"), true)
	l.custom_minimum_size = Vector2(54, 0)
	h.add_child(l)
	var bar := CargoUI.track(clampf(v, 0.05, 1.0), 14.0)
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.custom_minimum_size = Vector2(0, 16)
	h.add_child(bar)
	return h


func _roster_screen() -> Control:
	var v := _frame(26, 16, 10)
	v.add_child(_c_header(App.t("roster_title"), "home", ""))
	v.add_child(CargoUI.wrap(App.t("roster_note"), 12, Color(1, 1, 1, 0.8)))
	var list := UI.vbox(9)
	for i in range(Sim.ROSTER.size()):
		list.add_child(_fighter_card(i))
	v.add_child(list)
	v.add_child(UI.grow())
	v.add_child(CargoUI.tex_button(App.t("fight_start"), "res://assets/wenrexa/btn_gold.png", 92,
		Color("5a3200"), 30, func(): get_tree().change_scene_to_file("res://run/run.tscn")))
	return _frame_root


func _scroll_to(sc: ScrollContainer, c: Control) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	if is_instance_valid(sc) and is_instance_valid(c):
		sc.ensure_control_visible(c)


func _c_choice(txt: String, on: bool, h: int = 42, fs: int = 14) -> Button:
	var b := Button.new()
	b.text = txt
	b.custom_minimum_size = Vector2(0, h)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# LEFT is the start edge in both directions: Godot mirrors alignment under RTL
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.add_theme_font_size_override("font_size", fs)
	var dsb := StyleBoxFlat.new()
	dsb.bg_color = Color("efe9f5")
	dsb.set_corner_radius_all(14)
	dsb.set_border_width_all(2)
	dsb.border_color = Color("e2d8ef")
	b.add_theme_stylebox_override("disabled", dsb)
	b.add_theme_color_override("font_disabled_color", Color("9a8fae"))
	b.add_theme_color_override("font_color", CargoUI.WHITE if on else CargoUI.INK)
	b.add_theme_color_override("font_hover_color", CargoUI.WHITE if on else CargoUI.INK)
	b.add_theme_color_override("font_pressed_color", CargoUI.WHITE if on else CargoUI.INK)
	var f := UI.font_bold()
	if f != null:
		b.add_theme_font_override("font", f)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("6b3fb0") if on else Color("ffffff")
	sb.set_corner_radius_all(14)
	sb.set_border_width_all(2)
	sb.border_color = Color("4a2a7a") if on else Color("e2d8ef")
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	b.add_theme_stylebox_override("normal", sb)
	var hov := sb.duplicate()
	hov.bg_color = Color("7a4cc0") if on else Color("f6f1fb")
	b.add_theme_stylebox_override("hover", hov)
	b.add_theme_stylebox_override("pressed", hov)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	return b


func _c_scroll(h: int) -> ScrollContainer:
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(0, h)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var vs := sc.get_v_scroll_bar()
	vs.custom_minimum_size = Vector2(6, 0)
	vs.add_theme_stylebox_override("scroll", StyleBoxEmpty.new())
	var grab := StyleBoxFlat.new()
	grab.bg_color = Color("cfc2e4")
	grab.set_corner_radius_all(3)
	for st in ["grabber", "grabber_highlight", "grabber_pressed"]:
		vs.add_theme_stylebox_override(st, grab)
	return sc


func _c_section(icon: String, title: String) -> Control:
	var h := UI.hbox(9)
	h.add_child(CargoUI.disc(34, Color("f6ecff"), icon, Color("6b3fb0"), 19))
	var l := CargoUI.label(title, 17, CargoUI.INK, true)
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(l)
	return h


# ---------------- withdrawal history ----------------
# The player's own claims, read from the same records the payout request is
# worked from: a claim he marks paid in the console shows here as paid, with the
# receipt he recorded. Read-only by construction - the only control is the back
# arrow, and nothing on this screen writes anything.
func _claims_load() -> void:
	var p = _cloud()
	if p == null:
		return
	if p.has_method("loadWithdrawals"):
		p.loadWithdrawals()


func _on_withdrawals_loaded(payload: String) -> void:
	var arr = JSON.parse_string(payload)
	if not (arr is Array):
		return
	var rows: Array = []
	for r in arr:
		if r is Dictionary:
			rows.append(r)
	# newest first, and a claim with no date sorts last rather than first
	rows.sort_custom(func(a, b): return float(a.get("requested_at", 0)) > float(b.get("requested_at", 0)))
	App.claims = rows
	if _current == "history_gems" or _current == "history_coins" or _current == "settings":
		show_screen(_current)


# the EGP worth at the current peg, in EGP because that is what the claim is in
func _egp_short(v: float) -> String:
	if is_equal_approx(v, round(v)):
		return "%d" % int(round(v))
	return "%.2f" % v


func _history_screen(kind: String) -> Control:
	_claims_load()
	var v := _frame(26, 16, 11, true)
	v.add_child(_c_header(App.t("log_gems_title" if kind == "gems" else "log_coins_title"), "settings", ""))
	var card := CargoUI.panel(CargoUI.CARD, 20, 12)
	var cv := UI.vbox(9)
	var shown := 0
	for c in App.claims:
		if c is Dictionary and str(c.get("kind", "")) == kind:
			if shown > 0:
				var sep := ColorRect.new()
				sep.color = Color("e2d8ef")
				sep.custom_minimum_size = Vector2(0, 1)
				sep.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				cv.add_child(sep)
			cv.add_child(_claim_row(c))
			shown += 1
	if shown == 0:
		# nothing to show is a real state, not a gap to fill with a dash: an icon
		# and one sentence, and nothing that looks like it could be pressed
		var pad := Control.new()
		pad.custom_minimum_size = Vector2(0, 14)
		cv.add_child(pad)
		var ic := CargoUI.disc(64, Color("f6ecff"), "gem" if kind == "gems" else "coin", Color("6b3fb0"), 32)
		ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		cv.add_child(ic)
		var el := CargoUI.label(App.t("log_empty"), 15, Color("6b5a7d"), true)
		el.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		el.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cv.add_child(el)
		var pad2 := Control.new()
		pad2.custom_minimum_size = Vector2(0, 18)
		cv.add_child(pad2)
	CargoUI.body(card).add_child(cv)
	v.add_child(card)
	v.add_child(UI.grow())
	return _frame_root


func _claim_row(c: Dictionary) -> Control:
	var kind: String = str(c.get("kind", "gems"))
	var amount: float = float(c.get("amount", 0.0))
	var status: String = str(c.get("status", "pending"))
	var receipt: String = str(c.get("receipt", ""))
	var unit: String = App.t("gems_unit") if kind == "gems" else App.t("coins_unit")
	var amt: String = App.count(amount) if kind == "gems" else App.count(amount)
	var egp: float = amount / float(App.GEMS_PER_EGP) if kind == "gems" else App.coins_egp_for(amount)

	var row := UI.hbox(10)
	var lv := UI.vbox(3)
	lv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var top := UI.hbox(6)
	var amt_l := CargoUI.label("%s %s" % [amt, unit], 16, CargoUI.INK, true)
	amt_l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(amt_l)
	top.add_child(UI.grow())
	lv.add_child(top)
	var when := ""
	var ts: float = float(c.get("requested_at", 0))
	if ts > 0.0:
		var d := Time.get_datetime_dict_from_unix_time(int(ts) + int(App.clock_offset))
		when = "%02d/%02d/%04d" % [int(d["day"]), int(d["month"]), int(d["year"])]
	var line := "%s  %s %s" % [when, App.t("log_worth"), _egp_short(egp)]
	lv.add_child(CargoUI.label(line, 12, Color("6b5a7d"), false))
	if receipt != "":
		lv.add_child(CargoUI.label("%s: %s" % [App.t("log_receipt"), receipt], 12, Color("6b5a7d"), false))
	row.add_child(lv)

	# the status, in the one word that says where the money is
	var col := Color("b8630a")
	var pill_bg := Color("fdf1dc")
	if status == "paid":
		col = Color("2f7a18")
		pill_bg = Color("e8f5e0")
	elif status == "declined" or status == "cancelled":
		col = Color("c0392b")
		pill_bg = Color("fbe9e7")
	var key := "log_pending"
	if status == "paid":
		key = "log_paid"
	elif status == "declined" or status == "cancelled":
		key = "log_declined"
	var pill := CargoUI.panel(pill_bg, 12, 6, col, 2)
	var pl := CargoUI.label(App.t(key), 12, col, true)
	pl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	CargoUI.body(pill).add_child(pl)
	pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(pill)
	return row


func _settings() -> Control:
	var v := _frame(26, 16, 11, true)
	v.add_child(_c_header(App.t("settings_title"), "home", ""))
	v.add_child(CargoUI.wrap(App.t("settings_note"), 12, Color(1, 1, 1, 0.8)))

	var lang_card := CargoUI.panel(CargoUI.CARD, 22, 10)
	var lv := UI.vbox(7)
	lv.add_child(_c_section("chat", App.t("language")))
	for code in App.LANGS:
		var on: bool = App.lang == code
		var b := _c_choice(str(App.LANG_NAMES.get(code, code)), on, 42, 15)
		var cc: String = code
		b.pressed.connect(func():
			App.lang = cc
			App.save_prefs()
			show_screen("settings"))
		lv.add_child(b)
	CargoUI.body(lang_card).add_child(lv)
	v.add_child(lang_card)

	var ctry_card := CargoUI.panel(CargoUI.CARD, 22, 10)
	var kv := UI.vbox(8)
	var kh := _c_section("flag", App.t("country"))
	kh.add_child(UI.grow())
	var cur_pill := CargoUI.panel(Color("efe4cf"), 12, 6, Color("dccbaa"), 2)
	CargoUI.body(cur_pill).add_child(CargoUI.label(App.country_name(App.country), 12, Color("8a5a10"), true))
	kh.add_child(cur_pill)
	kv.add_child(kh)
	kv.add_child(CargoUI.wrap(App.t("country_note"), 11, Color("6b5a7d")))
	var cscroll := _c_scroll(176)
	var cgrid := GridContainer.new()
	cgrid.columns = 3
	cgrid.add_theme_constant_override("h_separation", 8)
	cgrid.add_theme_constant_override("v_separation", 8)
	cgrid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sel_ctry: Button = null
	for code in App.COUNTRY_ORDER:
		var on2: bool = App.country == code
		var cb := _c_choice(App.country_name(code), on2, 40, 13)
		var kk: String = code
		cb.pressed.connect(func():
			App.country = kk
			App.save_prefs()
			show_screen("settings"))
		cgrid.add_child(cb)
		if on2:
			sel_ctry = cb
	cscroll.add_child(cgrid)
	if sel_ctry != null:
		_scroll_to(cscroll, sel_ctry)
	kv.add_child(cscroll)
	CargoUI.body(ctry_card).add_child(kv)
	v.add_child(ctry_card)

	var cur_card := CargoUI.panel(CargoUI.CARD, 22, 10)
	var cv := UI.vbox(8)
	cv.add_child(_c_section("coin", App.t("currency")))
	var scroll := _c_scroll(176)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sel_cur: Button = null
	for code in Rates.CURRENCIES:
		var on: bool = App.currency == code
		var b := _c_choice(code, on, 40, 14)
		var cc2: String = code
		b.pressed.connect(func():
			App.currency = cc2
			App.save_prefs()
			show_screen("settings"))
		grid.add_child(b)
		if on:
			sel_cur = b
	scroll.add_child(grid)
	if sel_cur != null:
		_scroll_to(scroll, sel_cur)
	cv.add_child(scroll)
	CargoUI.body(cur_card).add_child(cv)
	v.add_child(cur_card)

	# the player's own withdrawals, one log per unit. Read-only: these screens
	# cannot make, cancel or change a claim, so they carry no buttons at all.
	_claims_load()
	var hist_card := CargoUI.panel(CargoUI.CARD, 22, 10)
	var hv := UI.vbox(8)
	# a clock, not a coin: gold is never withdrawable, so a coin here would
	# promise a gold withdrawal
	hv.add_child(_c_section("clock", App.t("log_section")))
	var gems_row := _c_choice(App.t("log_gems_title"), false, 44, 15)
	gems_row.pressed.connect(func(): show_screen("history_gems"))
	hv.add_child(gems_row)
	var coins_row := _c_choice(App.t("log_coins_title"), false, 44, 15)
	coins_row.pressed.connect(func(): show_screen("history_coins"))
	hv.add_child(coins_row)
	CargoUI.body(hist_card).add_child(hv)
	v.add_child(hist_card)

	# no sign-out anywhere: the account stays, by his rule
	v.add_child(CargoUI.wrap(App.t("rates_note") % Rates.as_of_text(), 11, Color(1, 1, 1, 0.7)))
	v.add_child(UI.grow())
	return _frame_root
