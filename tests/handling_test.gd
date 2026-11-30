extends SceneTree
## Headless handling bench on a flat plane: 0-100, top speed, 100-0 braking distance,
## steady-state cornering, handbrake drift (max angle, does it spin?), power-oversteer.
## godot --headless --audio-driver Dummy --path . -s tests/handling_test.gd -- [car_id] [perf_level]

const Car := preload("res://scripts/car/car.gd")
const CarStats := preload("res://scripts/car/car_stats.gd")

var car: RigidBody3D
var t := 0.0
var phase := 0
var log := {}
var marks := {}
var car_id := "kaze"
var lvl := 0


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	if a.size() > 0:
		car_id = a[0]
	if a.size() > 1:
		lvl = int(a[1])
	var root3d := Node3D.new()
	root.add_child(root3d)
	var ground := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var gb := BoxShape3D.new()   # Jolt's WorldBoundary is only ~2 km wide
	gb.size = Vector3(40000, 2, 40000)
	cs.shape = gb
	cs.position.y = -1.0
	ground.add_child(cs)
	root3d.add_child(ground)
	car = Car.new()
	var cfg := CarStats.default_config(car_id)
	for k in CarStats.PERF_ORDER:
		cfg["perf"][k] = lvl
	car.apply_stats(CarStats.compute(cfg))
	var shape := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(1.76, 0.75, 4.25)
	shape.shape = bs
	shape.position = Vector3(0, 0.68, 0)
	car.add_child(shape)
	root3d.add_child(car)
	car.position = Vector3(0, 0.6, 0)
	car.set("offroad", OS.get_environment("OFFROAD") == "1")   # OFFROAD=1: off-tarmac malus
	car.set("handbrake_drift_only", OS.get_environment("GRIP") == "1")   # GRIP=1: non-drift races


func _physics_process(delta: float) -> bool:
	t += delta
	var kmh: float = car.speed_kmh
	if t > 90.0 and phase != 7:
		marks["TIMEOUT_phase"] = phase
		marks["state"] = "kmh=%.0f pos=%s g=%d gnd=%d up=%s" % [kmh, car.global_position, car.gear, car.grounded_count, car.global_basis.y]
		phase = 7
	match phase:
		0:  # settle
			if t > 1.0:
				phase = 1
				marks["t0"] = t
		1:  # full throttle
			car.throttle = 1.0
			car.steer = 0.0
			if kmh >= 100.0 and not marks.has("0-100"):
				marks["0-100"] = t - marks["t0"]
			if t - marks["t0"] > 30.0:
				marks["top_kmh"] = kmh
				phase = 2
		2:  # slow to 100 then brake
			car.throttle = 0.0
			car.brake = 0.6 if kmh > 101.0 else 0.0
			if kmh <= 101.0:
				car.brake = 1.0
				marks["bstart"] = car.global_position
				phase = 3
		3:
			car.brake = 1.0
			if kmh < 1.0:
				marks["100-0 m"] = car.global_position.distance_to(marks["bstart"])
				car.brake = 0.0
				phase = 4
				marks["t4"] = t
		4:  # get to 80 and corner at constant throttle, full lock
			car.throttle = 1.0 if kmh < 80.0 else 0.35
			if kmh >= 80.0 and not marks.has("t4b"):
				marks["t4b"] = t
			if marks.has("t4b"):
				car.steer = 1.0
				var lat := car.linear_velocity.length() * absf(car.angular_velocity.y)
				marks["lat_g"] = maxf(marks.get("lat_g", 0.0), lat / 9.8)
				marks["corner_drift"] = maxf(marks.get("corner_drift", 0.0), absf(car.drift_angle))
				if t - marks["t4b"] > 6.0:
					marks["corner_kmh_end"] = kmh
					phase = 5
					marks["t5"] = t
		5:  # straighten, get to 110, handbrake flick, then hold countersteer + throttle
			car.steer = 0.0
			car.throttle = 1.0
			if kmh >= 110.0:
				phase = 6
				marks["t6"] = t
		6:
			var dt: float = t - marks["t6"]
			car.handbrake = dt < 0.6
			car.steer = 1.0 if dt < 0.8 else -0.35
			car.throttle = 0.3 if dt < 0.6 else 0.85
			marks["hb_max_angle_deg"] = maxf(marks.get("hb_max_angle_deg", 0.0), rad_to_deg(absf(car.drift_angle)))
			if car.drifting:
				marks["drift_time"] = marks.get("drift_time", 0.0) + delta
			if absf(car.drift_angle) > deg_to_rad(100):
				marks["SPUN"] = true
			if dt > 5.0:
				marks["kmh_after_drift"] = kmh
				phase = 7
		7:
			for k in marks:
				if k.begins_with("t") and k.length() <= 3:
					continue
				var v = marks[k]
				print("  %-18s %s" % [k, ("%.2f" % v) if v is float else str(v)])
			quit()
	return false
