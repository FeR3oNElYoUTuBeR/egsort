class_name Ads
extends RefCounted

# ==============================================================
#  The one ad switch.
#
#  Every ad in the game goes through this file. Three placements
#  call it: the lose screen, the back action that leaves a run,
#  and the home screen. They all open the same surface, so
#  changing network, URL or behaviour is a change here and in
#  the manifest, never at the call sites.
#
#  What this is NOT: a rewarded ad. Nothing here pays a balance
#  and no reward path may depend on it. The rewarded-video task
#  is a separate module with server verification.
#
#  Config lives in the manifest, not in the build:
#      "ads": { "enabled": true, "url": "https://..." }
#  enabled false means no ad opens anywhere, whatever the URL.
# ==============================================================

const CONFIG_PATH := "res://assets/new/squad_manifest.json"

# No ad twice in a row on the same screen, and nothing within a minute of the
# last one. A lose screen that loops an ad is how a player deletes the app.
const COOLDOWN_SECONDS := 60.0

static var enabled := false
static var url := ""
static var _channel := ""
static var _last_at := -1.0e9
static var _last_placement := ""
static var _surface: Node = null
static var _loaded := false

static func load_config() -> void:
	if _loaded:
		return
	_loaded = true
	var f := FileAccess.open(CONFIG_PATH, FileAccess.READ)
	if f == null:
		return
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	if not (parsed is Dictionary):
		return
	var block: Variant = (parsed as Dictionary).get("ads", {})
	if not (block is Dictionary):
		return
	var b: Dictionary = block
	enabled = bool(b.get("enabled", false))
	url = String(b.get("url", "")).strip_edges()
	_channel = String(b.get("channel_url", "")).strip_edges()

# "" when the ad may open, otherwise why not. Kept separate from maybe_show so a
# probe can ask the same question the game asks without firing anything.
# the WhatsApp channel the task asks the player to join; empty until it is set
static func channel_url() -> String:
	load_config()
	return _channel


static func blocked_reason(placement: String) -> String:
	load_config()
	if not enabled:
		return "switch off"
	if url == "":
		return "no url"
	if placement == _last_placement:
		return "same screen as last time"
	var now := Time.get_ticks_msec() / 1000.0
	if now - _last_at < COOLDOWN_SECONDS:
		return "inside the minute"
	return ""

# the placement that is on screen, so the close handler knows what to pay.
# "task" never pays here: that ad pays gems through its own callback.
static var _shown_placement := ""

static func maybe_show(placement: String) -> bool:
	if blocked_reason(placement) != "":
		return false
	_last_at = Time.get_ticks_msec() / 1000.0
	_last_placement = placement
	var s := surface()
	if s == null:
		return false
	s.open(url, placement)
	_shown_placement = placement
	if not s.closed.is_connected(_placement_closed):
		s.closed.connect(_placement_closed)
	return true

# The surface is parented to the scene tree root, not to a screen, so it survives
# the scene change that follows the back action.
static func surface() -> Node:
	if _surface != null and is_instance_valid(_surface):
		return _surface
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return null
	_surface = load("res://scripts/ad_surface.gd").new()
	_surface.name = "AdSurface"
	tree.root.add_child(_surface)
	return _surface

# A user-started ad, from a task card rather than a placement. It skips the
# placement guards, because the player chose it, but it keeps the switch and the
# URL from the manifest. on_closed runs only when the surface actually closes,
# so a player cannot tap Start, back out immediately and still be credited.
static var _on_task_close: Callable = Callable()

static func show_task_ad(on_closed: Callable) -> bool:
	load_config()
	if not enabled or url == "":
		return false
	var s := surface()
	if s == null:
		return false
	_shown_placement = "task"
	_on_task_close = on_closed
	if not s.closed.is_connected(_task_surface_closed):
		s.closed.connect(_task_surface_closed)
	s.open(url, "task")
	return true

# A placement ad paid its coins when the surface closed. The amount and the
# first-ten rule live in App, not here.
static func _placement_closed() -> void:
	var p := _shown_placement
	_shown_placement = ""
	if p == "" or p == "task":
		return
	App.ad_watch_paid(p)


static func _task_surface_closed() -> void:
	var cb := _on_task_close
	_on_task_close = Callable()
	if cb.is_valid():
		cb.call()

# The in-app browser bridge. One instance for the whole game.
static func browser() -> Node:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return null
	var n: Node = tree.root.get_node_or_null("InAppBrowser")
	if n == null:
		n = load("res://scripts/browser.gd").new()
		n.name = "InAppBrowser"
		tree.root.add_child(n)
	return n
