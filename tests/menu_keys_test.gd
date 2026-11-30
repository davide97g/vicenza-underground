extends SceneTree
## Keyboard walk through the menus: `godot --headless --audio-driver Dummy --path . -s tests/menu_keys_test.gd -- <keys>`
## keys: comma list of enter|down|up|esc|left|right, one per 0.4 s. Prints the page header + focused button after each.
var t := 0.0
var m: CanvasLayer
var keys: Array = []
var started := false
var raced := false

func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	keys = (a[0] if a.size() > 0 else "enter,enter,down,enter,enter").split(",")
	root.add_child(load("res://scenes/main.tscn").instantiate())

func _state() -> String:
	var page: Control = m.get("_page")
	var head := ""
	for l in page.find_children("*", "Label", true, false):
		head = (l as Label).text
		break
	var f := root.gui_get_focus_owner()
	return "page=%s back=%s focus=%s" % [head, m.get("_back_target"), (f as Button).text if f is Button else str(f)]

func _press(k: String) -> void:
	var code: int = {"enter": KEY_ENTER, "down": KEY_DOWN, "up": KEY_UP, "esc": KEY_ESCAPE, "left": KEY_LEFT, "right": KEY_RIGHT}[k]
	for p in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = code
		ev.physical_keycode = code
		ev.pressed = p
		root.push_input(ev)

var last := ""

func _process(delta: float) -> bool:
	t += delta
	if m == null:
		m = root.find_child("Menus", true, false)
		m.start_event.connect(func(ev: Dictionary) -> void: print("START EVENT ", ev.get("id"), " ", ev.get("type")); raced = true)
	if t < 1.5:
		return false
	t = 1.1
	if not started:
		started = true
		print("[0] ", _state())
		return false
	if last != "":
		print("[", last, "] ", _state())
		last = ""
	if keys.is_empty() or raced:
		return true
	last = keys.pop_front()
	_press(last)
	return false
