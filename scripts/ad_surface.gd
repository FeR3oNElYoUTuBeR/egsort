extends CanvasLayer

# The one ad surface. Every placement opens this and nothing else.
#
# On the phone it hands the URL from the manifest to the in-app browser, a
# WebView over the game, unlocked from the first frame so the close control is
# there immediately instead of after a countdown.
#
# On desktop there is no WebView, so the same surface draws a stand-in panel.
# That panel exists so the placement can be seen and tested without a device;
# it is not what the player sees on the phone.

signal closed

var _panel: Control = null
var _url := ""
var _placement := ""

func _ready() -> void:
	layer = 90
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false

func open(u: String, placement: String) -> void:
	_url = u
	_placement = placement
	var br := Ads.browser()
	if br != null and br.available():
		# the native view tells us when it closes; that is the only moment a task
		# may be credited
		if not br.closed.is_connected(_browser_closed):
			br.closed.connect(_browser_closed)
		# 0 seconds of lock: the close control is there from the first moment
		if bool(br.open(u, 0)):
			visible = false
			return
	_build()
	visible = true

func _build() -> void:
	if _panel != null:
		return
	var back := ColorRect.new()
	back.color = Color(0.05, 0.04, 0.08, 0.70)
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	back.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(back)

	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	var card := CargoUI.panel(Color("f6f1fb"), 26, 18)
	card.set_anchors_preset(Control.PRESET_CENTER)
	card.custom_minimum_size = Vector2(520, 300)
	card.offset_left = -260
	card.offset_right = 260
	card.offset_top = -150
	card.offset_bottom = 150
	root.add_child(card)
	var v := UI.vbox(10)
	v.add_child(UI.grow())
	v.add_child(CargoUI.label(App.t("ad_title"), 20, CargoUI.INK, true))
	v.add_child(CargoUI.label(_url, 11, Color("6b5a7d"), false))
	v.add_child(CargoUI.wrap(App.t("ad_stand_body"), 12, Color("6b5a7d")))
	var tag := CargoUI.label(App.t("ad_stand_tag") % _placement, 11, Color("9a8fb0"), false)
	v.add_child(tag)
	v.add_child(UI.grow())
	CargoUI.body(card).add_child(v)

	# close control: built before anything else is drawn and never gated
	var close := Button.new()
	close.text = "X"
	close.focus_mode = Control.FOCUS_NONE
	close.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	close.custom_minimum_size = Vector2(56, 56)
	close.offset_left = -78
	close.offset_right = -18
	close.offset_top = 18
	close.offset_bottom = 78
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.12, 0.10, 0.16, 0.96)
	sb.set_corner_radius_all(28)
	sb.set_border_width_all(2)
	sb.border_color = Color(1, 1, 1, 0.5)
	close.add_theme_stylebox_override("normal", sb)
	close.add_theme_stylebox_override("hover", sb)
	close.add_theme_stylebox_override("pressed", sb)
	close.add_theme_color_override("font_color", Color.WHITE)
	close.add_theme_font_size_override("font_size", 24)
	close.pressed.connect(_close)
	root.add_child(close)
	_panel = root

func _browser_closed() -> void:
	closed.emit()

func _close() -> void:
	visible = false
	closed.emit()
