extends SceneTree
## Garage trailer: a scripted camera over the garage studio, cuts on a beat grid, the car
## changes look on the cuts. Renders deterministic frames with Godot's Movie Maker:
##
##   godot --path . -t --resolution 480x270 --fixed-fps 30 --write-movie <dir>/f.png \
##         -s tools/trailer/garage_trailer.gd -- --bpm 97.04 --downbeat 1.797
##
## then mux the frames with your own music (tools/trailer/make_trailer.sh does both).
## No overlays, no text: the shop and the car only. The window must stay visible while it
## renders (macOS skips drawing occluded windows): -t keeps a small window always on top,
## the frames are still 1920x1080.

const CarStats := preload("res://scripts/car/car_stats.gd")

var BPM := 97.04
var DOWNBEAT := 1.797           ## s into the song of the first bar the cuts follow
var beat := 0.0

var g: Node3D                   ## garage_scene.gd
var cam: Camera3D
var t := 0.0
var shots: Array = []           ## {start, end, kind, ...}
var _cur := -1
var _done_t := 0.0
var _noise := FastNoiseLite.new()

## Looks (applied on cuts).
var LOOKS := {}


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	for i in a.size():
		if a[i] == "--bpm" and i + 1 < a.size():
			BPM = float(a[i + 1])
		elif a[i] == "--downbeat" and i + 1 < a.size():
			DOWNBEAT = float(a[i + 1])
	beat = 60.0 / BPM
	_noise.seed = 7
	_noise.frequency = 0.6
	_make_looks()
	# Render 3D at a fixed 1920x1080 whatever the window size: the window can stay small.
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
	root.content_scale_size = Vector2i(1920, 1080)
	g = load("res://scripts/garage/garage_scene.gd").new()
	root.add_child(g)
	_plan()


func _cfg(car: String, mods: Dictionary) -> Dictionary:
	var c := CarStats.default_config(car)
	for k in mods:
		if k == "vis":
			for v in mods["vis"]:
				c["vis"][v] = mods["vis"][v]
		else:
			c[k] = mods[k]
	return c


func _make_looks() -> void:
	LOOKS["a"] = _cfg("kaze", {"paint": "#ff2a2a", "finish": 1, "neon": 1, "neon_color": "#00e5ff", "vis": {"rim": 1}})
	LOOKS["b"] = _cfg("kaze", {"paint": "#ff2bb4", "finish": 2, "neon": 1, "neon_color": "#00e5ff", "neon_mode": 1,
		"smoke": "#ff4fd8", "camber": 2, "offset": 2, "ride": -0.04, "rim_color": "#101014",
		"vis": {"widebody": 2, "spoiler": 3, "rim": 4, "bumper_f": 2, "skirt": 2, "hood": 1}})
	var swaps := [["#d4ff1f", 1], ["#00b4ff", 4], ["#101014", 3], ["#ff6a00", 2]]
	for i in swaps.size():
		var c: Dictionary = LOOKS["b"].duplicate(true)
		c["paint"] = swaps[i][0]
		c["finish"] = swaps[i][1]
		c["vis"]["rim"] = [2, 5, 3, 4][i]
		c["rim_color"] = ["#101014", "#c8ccd2", "#c8a24a", "#f2f2f4"][i]
		c["vinyl"] = [0, 15, 0, 1][i]
		LOOKS["s%d" % i] = c
	LOOKS["c"] = _cfg("shiden", {"paint": "#f2f2f4", "finish": 2, "vinyl": 1, "vinyl_color": "#1e4dff", "vinyl_color2": "#00e5ff",
		"neon": 1, "neon_color": "#7b2bff", "neon_mode": 1, "camber": 1, "offset": 1, "ride": -0.03,
		"headlight": 1, "vis": {"widebody": 1, "spoiler": 4, "rim": 5, "bumper_f": 1, "skirt": 1}})
	LOOKS["d"] = _cfg("tsurugi", {"paint": "#101014", "finish": 3, "rim_color": "#c8a24a", "neon": 1, "neon_color": "#ff3a1f",
		"neon_mode": 2, "smoke": "#ff6a00", "camber": 2, "offset": 3, "ride": -0.05, "headlight": 2, "taillight": 1,
		"vis": {"widebody": 2, "spoiler": 2, "rim": 3, "bumper_f": 3, "bumper_r": 2, "skirt": 3, "hood": 2, "exhaust_tip": 2}})


## Shot list in beats after the opener. Each: [beats, kind, look, car z at start, rolling].
func _plan() -> void:
	var list := [
		[4, "front_low", "a", 1.5, true],
		[4, "wheel_track", "a", 3.0, true],
		[4, "side_dolly", "a", 2.0, true],
		[4, "orbit_rear", "b", 4.0, true],
		[4, "crane_top", "b", 2.0, true],
		[4, "tail_low", "b", 0.0, false],
		[2, "swap", "s0", 0.0, false],
		[2, "swap", "s1", 0.0, false],
		[2, "swap", "s2", 0.0, false],
		[2, "swap", "s3", 0.0, false],
		[4, "lift_pan", "s3", 1.0, true],
		[6, "hero_push", "c", 4.0, true],
		[4, "props_fg", "c", 6.5, true],
		[4, "under_low", "d", 3.0, true],
		[4, "glass_top", "d", 1.0, true],
		[8, "door_chase", "d", -0.5, true],
		[8, "final_hero", "d", 0.0, false],
	]
	var t0 := DOWNBEAT + 4.0 * beat          # opener: from black to the end of the first bar + 1
	shots.append({"start": 0.0, "end": t0, "kind": "establish", "look": "a", "z": 5.5, "roll": true})
	for s in list:
		var t1: float = t0 + float(s[0]) * beat
		shots.append({"start": t0, "end": t1, "kind": s[1], "look": s[2], "z": s[3], "roll": s[4]})
		t0 = t1
	_done_t = t0
	print("[trailer] %d shots, %.2f s" % [shots.size(), _done_t])


func _process(delta: float) -> bool:
	if cam == null:
		cam = g.get("camera")
		g.set("cinematic", true)
		cam.attributes = CameraAttributesPractical.new()
	var i := 0
	while i < shots.size() - 1 and t >= float(shots[i]["end"]):
		i += 1
	if i != _cur:
		_cut(i)
	var s: Dictionary = shots[i]
	var u := clampf((t - float(s["start"])) / (float(s["end"]) - float(s["start"])), 0.0, 1.0)
	_shot(s, u, t - float(s["start"]))
	# fades: in from black over the first 2 s, out over the last 3 beats
	var fade: ColorRect = g.get("_fade")
	var a := 1.0 - clampf(t / 2.0, 0.0, 1.0)
	a = maxf(a, clampf((t - (_done_t - 3.0 * beat)) / (3.0 * beat), 0.0, 1.0))
	fade.color.a = a
	if OS.has_environment("TRAILER_DEBUG") and int(t * 2.0) != int((t + delta) * 2.0):
		print("t=%.1f shot=%s cam=%s carz=%.2f" % [t, s["kind"], cam.global_position, float(g.get("_car_z"))])
	t += delta
	return t > _done_t + 0.5


func _cut(i: int) -> void:
	_cur = i
	var s: Dictionary = shots[i]
	var look: Dictionary = LOOKS[s["look"]]
	if str(g.get("visual").get("config").get("car", "")) != look["car"] or g.get("visual").get("config") != look:
		g.show_car(look)
	g.set("_car_z", float(s["z"]))
	g.set("_blink", -1.0)
	g.set("auto_spin", bool(s["roll"]))
	g.set("_speed", 0.55 if s["roll"] else 0.0)
	g.get("visual").set("lights_on", s["kind"] not in ["establish"])
	if s["kind"] == "tail_low":
		g.preview_smoke()
	cam.fov = {"wheel_track": 48.0, "under_low": 52.0, "establish": 50.0, "crane_top": 46.0, "hero_push": 34.0,
		"final_hero": 32.0, "swap": 36.0, "props_fg": 40.0}.get(s["kind"], 40.0)


func _car() -> Vector3:
	return Vector3(0, 0, float(g.get("_car_z")))


func _orbit(c: Vector3, yaw: float, pitch: float, dist: float) -> Vector3:
	return c + Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch)) * dist


func _shot(s: Dictionary, u: float, lt: float) -> void:
	var c := _car()
	var e := u * u * (3.0 - 2.0 * u)       # smoothstep
	var pos := Vector3.ZERO
	var look := c + Vector3(0, 0.55, 0)
	match s["kind"]:
		"establish":
			pos = Vector3(8.6, 6.4, 15.5).lerp(Vector3(5.6, 4.0, 11.5), e)
			look = c + Vector3(0, 0.6, -1.0)
			if lt > 2.6:
				g.get("visual").set("lights_on", true)
		"front_low":
			pos = Vector3(1.9, 0.55, float(s["z"]) - 7.4)
			look = c + Vector3(0, 0.6, 0)
		"wheel_track":
			pos = c + Vector3(1.95, 0.34, -2.2 + 1.3 * e)
			look = c + Vector3(0.85, 0.34, -1.25)
		"side_dolly":
			pos = Vector3(4.3, 0.85, float(s["z"]) + 1.2 - 1.2 * e)
			look = c + Vector3(0, 0.55, 0)
		"orbit_rear":
			pos = _orbit(c, 0.25 + 0.7 * e, 0.12, 4.9)
			look = c + Vector3(0, 0.6, 0.3)
		"crane_top":
			pos = c + Vector3(0.4 + 1.2 * e, 2.4 + 3.2 * e, 3.6 - 1.2 * e)
			look = c + Vector3(0, 0.4, -0.4)
		"tail_low":
			pos = c + Vector3(-1.0 + 0.4 * e, 0.28, 4.6 - 0.6 * e)
			look = c + Vector3(0, 0.55, 1.4)
		"swap":
			pos = _orbit(c, 2.45, 0.08, 6.4 - 0.4 * e)
			look = c + Vector3(0, 0.55, -0.2)
		"lift_pan":
			pos = Vector3(-3.9, 0.55 + 0.4 * e, -1.6)
			look = Vector3(-6.3, 2.0, -4.5).lerp(c + Vector3(0, 0.6, 0), e)
		"hero_push":
			pos = _orbit(c, 2.62, 0.02, 5.8 - 1.6 * e)
			look = c + Vector3(0, 0.5, -0.4)
		"props_fg":
			pos = Vector3(8.7, 1.15, 6.6)
			look = c + Vector3(0, 0.7, 0)
		"under_low":
			pos = c + Vector3(2.4, 0.13, -2.6 + 1.2 * e)
			look = c + Vector3(0, 0.25, 0.3)
		"glass_top":
			pos = c + Vector3(0.7 - 0.5 * e, 2.7, -3.6 + 0.9 * e)
			look = c + Vector3(0, 0.95, 0.1)
		"door_chase":
			pos = c + Vector3(0.9 - 1.5 * e, 0.85 + 0.25 * e, 5.4 - 0.8 * e)
			look = c + Vector3(0, 0.7, -7.0)
		"final_hero":
			pos = _orbit(c, 2.58 + 0.2 * e, 0.035, 5.4 - 0.7 * e)
			look = c + Vector3(0, 0.5, -0.3)
	# a breath of handheld drift so locked-off shots don't feel frozen
	var n := Vector3(_noise.get_noise_2d(t * 10.0, 0.0), _noise.get_noise_2d(0.0, t * 10.0), 0.0) * 0.025
	cam.global_position = pos + n
	cam.look_at(look, Vector3.UP)
	var attr := cam.attributes as CameraAttributesPractical
	var d := pos.distance_to(look)
	attr.dof_blur_far_enabled = true
	attr.dof_blur_far_distance = d + 2.5
	attr.dof_blur_far_transition = 6.0
	attr.dof_blur_amount = 0.06
