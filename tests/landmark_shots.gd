extends SceneTree
## Screenshots of the landmarks from chosen viewpoints (window needed):
## godot --path . -s tests/landmark_shots.gd -- --race route:<id> --no-radio [--time giorno] --shots <out_dir> [--only key,key]
## The player car is parked next to each viewpoint (so the town streams in), a free camera frames the view.
const VIEWS := {
	"piazza": [Vector3(5521, 1.7, -2440), Vector3(5625, 14, -2468)],
	"basilica_air": [Vector3(5500, 60, -2350), Vector3(5590, 15, -2440)],
	"capitaniato": [Vector3(5575, 1.7, -2440), Vector3(5543, 10, -2466)],
	"berico": [Vector3(5440, 3, -1200), Vector3(5497, 22, -1104)],
	"porta_castello": [Vector3(5080, 1.7, -2275), Vector3(5131, 20, -2330)],
	"duomo": [Vector3(5300, 2, -2300), Vector3(5377, 18, -2360)],
	"castelli": [Vector3(-5000, 3, 2050), Vector3(-5100, 40, 1500)],
	"san_vitale": [Vector3(-5090, 1.7, 2240), Vector3(-5145, 20, 2173)],
}
var t := 0.0
var race: Node
var keys: Array = []
var out := "."
var phase := 0
var cam: Camera3D
var t0 := 0.0

func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	for i in a.size() - 1:
		if a[i] == "--shots": out = a[i + 1]
		if a[i] == "--only": keys = Array(a[i + 1].split(","))
	if keys.is_empty():
		keys = VIEWS.keys()
	root.add_child(load("res://scenes/main.tscn").instantiate())

func _process(d: float) -> bool:
	t += d
	if race == null:
		race = root.find_child("Race", true, false)
		return false
	if str(race.state) in ["loading", "intro"]:
		return false
	var w: Node = race.track.get("world")
	if phase == 0:
		if keys.is_empty():
			return true
		var v: Array = VIEWS[keys[0]]
		var p: Vector3 = v[0]
		var gy: float = w.elev.height(p.x, p.z)
		var car: RigidBody3D = race.player
		car.freeze = true
		var tg0: Vector3 = v[1]
		var back := Vector3(p.x - tg0.x, 0, p.z - tg0.z).normalized() * 25.0   # parked behind the camera
		car.global_position = Vector3(p.x + back.x, w.elev.height(p.x + back.x, p.z + back.z) + 0.5, p.z + back.z)
		if cam == null:
			cam = Camera3D.new()
			cam.far = 3000.0
			cam.fov = 70.0
			race.add_child(cam)
		cam.global_position = Vector3(p.x, gy + p.y, p.z)
		var tg: Vector3 = v[1]
		cam.look_at(Vector3(tg.x, w.elev.height(tg.x, tg.z) + tg.y, tg.z), Vector3.UP)
		cam.make_current()
		race.hud.visible = false
		phase = 1
		t0 = t
	elif phase == 1 and t - t0 > 16.0:
		phase = 2
	elif phase == 2:
		var path := "%s/lm_%s.png" % [out, keys[0]]
		root.get_viewport().get_texture().get_image().save_png(path)
		print("[shot] ", path)
		keys.pop_front()
		phase = 0
	return false
