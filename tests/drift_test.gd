extends SceneTree
## Headless drift bench: scripted input sequences on a flat slab, one fresh run each.
## godot --headless --audio-driver Dummy --path . -s tests/drift_test.gd -- [car_id] [drift_mode 0/1]
## Prints per scenario: max / mean drift angle, time drifting, final speed, side flips, spins.

const Car := preload("res://scripts/car/car.gd")
const CarStats := preload("res://scripts/car/car_stats.gd")

var car: RigidBody3D
var car_id := "raijin"
var dmode := false
var scen := 0
var t := 0.0
var m := {}
var root3d: Node3D

## Each: name, start km/h, duration, input func(t) -> [throttle, brake, steer, handbrake]
var SCEN: Array = [
	["power-over", 85.0, 5.0, func(x: float) -> Array: return [1.0, 0.0, 0.85, false]],
	["hb+neutral", 100.0, 5.0, func(x: float) -> Array: return [0.4 if x < 0.5 else 0.9, 0.0, 1.0 if x < 0.7 else 0.0, x < 0.5]],
	["hb+into", 100.0, 5.0, func(x: float) -> Array: return [0.4 if x < 0.5 else 0.9, 0.0, 1.0, x < 0.5]],
	["hb+counter", 100.0, 5.0, func(x: float) -> Array: return [0.4 if x < 0.5 else 0.9, 0.0, 1.0 if x < 0.7 else -0.5, x < 0.5]],
	["transition", 100.0, 6.0, func(x: float) -> Array: return [0.4 if x < 0.5 else 0.9, 0.0, 1.0 if x < 2.0 else (-1.0 if x < 2.6 else -0.3), x < 0.5]],
	["exit-lift", 100.0, 5.0, func(x: float) -> Array: return [0.4 if x < 0.5 else (0.9 if x < 2.0 else 0.0), 0.0, 1.0 if x < 0.7 else 0.0, x < 0.5]],
	["feint", 100.0, 5.0, func(x: float) -> Array: return [1.0, 0.0, -0.8 if x < 0.3 else 0.9, false]],
	["brake-flick", 100.0, 5.0, func(x: float) -> Array: return [0.0 if x < 0.4 else 1.0, 0.6 if x < 0.4 else 0.0, 0.9, false]],
	["grip-corner", 80.0, 5.0, func(x: float) -> Array: return [0.35, 0.0, 0.6, false]],
]


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	if a.size() > 0:
		car_id = a[0]
	if a.size() > 1:
		dmode = a[1] == "1"
	root3d = Node3D.new()
	root.add_child(root3d)
	var ground := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var gb := BoxShape3D.new()
	gb.size = Vector3(40000, 2, 40000)
	cs.shape = gb
	cs.position.y = -1.0
	ground.add_child(cs)
	root3d.add_child(ground)
	print("car=%s drift_mode=%s" % [car_id, dmode])
	print("  %-12s %7s %7s %7s %7s %6s %s" % ["scenario", "max°", "mean°", "drift_s", "end_kmh", "flips", "spun"])
	_start()


func _start() -> void:
	if car:
		car.queue_free()
	car = Car.new()
	car.apply_stats(CarStats.compute(CarStats.default_config(car_id)))
	car.drift_mode = dmode
	var shape := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(1.76, 0.75, 4.25)
	shape.shape = bs
	shape.position = Vector3(0, 0.68, 0)
	car.add_child(shape)
	car.position = Vector3(scen * 200.0, 0.55, 0)
	root3d.add_child(car)
	car.linear_velocity = Vector3(0, 0, -float(SCEN[scen][1]) / 3.6)
	car.gear = 3
	t = -0.6
	m = {"max": 0.0, "sum": 0.0, "n": 0, "dt": 0.0, "flips": 0, "spun": false, "side": 0.0}


func _physics_process(delta: float) -> bool:
	if scen >= SCEN.size():
		quit()
		return false
	t += delta
	var sc: Array = SCEN[scen]
	if t < 0.0:
		# settle on the springs at speed, coasting straight
		car.throttle = 0.3
		return false
	var inp: Array = (sc[3] as Callable).call(t)
	car.throttle = inp[0]
	car.brake = inp[1]
	car.steer = inp[2]
	car.handbrake = inp[3]
	var ang := rad_to_deg(absf(car.drift_angle))
	m["max"] = maxf(m["max"], ang)
	if car.drifting:
		m["dt"] += delta
		m["sum"] += ang
		m["n"] += 1
		var side := signf(car.drift_angle)
		if m["side"] != 0.0 and side != 0.0 and side != m["side"] and ang > 12.0:
			m["flips"] += 1
		if ang > 12.0:
			m["side"] = side
	if ang > 110.0:
		m["spun"] = true
	if t >= float(sc[2]):
		var mean: float = m["sum"] / maxf(m["n"], 1)
		print("  %-12s %7.1f %7.1f %7.2f %7.0f %6d %s" % [sc[0], m["max"], mean, m["dt"], car.speed_kmh, m["flips"], "SPUN" if m["spun"] else "-"])
		scen += 1
		if scen < SCEN.size():
			_start()
	return false
