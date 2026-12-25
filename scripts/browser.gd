extends Node
# Bridge to the Android in-app browser plugin.
#
# The lock lives inside the native view, not here: the plugin swallows the
# back button, draws no toolbar and shows no way out until its own timer runs
# out. The game cannot close it early either, which is the point of a gate.
#
# On desktop (the editor, the test harness) there is no plugin, so available()
# returns false and the caller says so instead of pretending something opened.

signal closed

var _plugin: Object = null


func _ready() -> void:
	if Engine.has_singleton("InAppBrowser"):
		_plugin = Engine.get_singleton("InAppBrowser")
		if _plugin.has_signal("browser_closed"):
			_plugin.connect("browser_closed", Callable(self, "_on_closed"))


func available() -> bool:
	return _plugin != null


func open(url: String, lock_seconds: int = 15) -> bool:
	if _plugin == null:
		return false
	_plugin.call("open", url, lock_seconds)
	return true


func _on_closed() -> void:
	closed.emit()
