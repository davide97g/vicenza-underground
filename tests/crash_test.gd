extends SceneTree
## Physical crash into traffic: `godot --headless --path . -s tests/crash_test.gd -- --race route:montecchio-vicenza --no-radio [--crash rear|head|side] [--speed 30]`
## Puts the player behind / in front of a traffic vehicle at --speed m/s and logs both bodies.
var t := 0.0
var race: Node
var phase := 0
var tv: Dictionary
var t0 := 0.0
var mode := "rear"
var spd := 30.0

func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	for k in a.size() - 1:
		if a[k] == "--crash": mode = a[k + 1]
		if a[k] == "--speed": spd = float(a[k + 1])
	root.add_child(load("res://scenes/main.tscn").instantiate())

func _physics_process(delta: float) -> bool:
	t += delta
	if race == null:
		race = root.find_child("Race", true, false)
		return false
	if phase == 0 and str(race.state) == "racing" and race.t_state > 1.0:
		var tr: Node = race.track.traffic
		var p: RigidBody3D = race.player
		var list: Array = tr.oncoming if mode == "head" else tr.vehicles
		var best := INF
		for v in list:
			var b: Node3D = v["node"] if mode == "head" else v["body"]
			if not b.visible: continue
			var d := b.global_position.distance_to(p.global_position)
			if d < best: best = d; tv = v
		if tv.is_empty(): print("no traffic"); return true
		var b: Node3D = tv["node"] if mode == "head" else tv["body"]
		var fwd := -b.global_basis.z
		var xf := b.global_transform
		p.controls_enabled = false
		if mode == "rear":
			xf.origin -= fwd * 14.0
			p.global_transform = xf
			p.linear_velocity = fwd * (spd + float(tv["v"]))
		elif mode == "head":
			xf.origin += fwd * 30.0
			xf.basis = xf.basis.rotated(Vector3.UP, PI)
			p.global_transform = xf
			p.linear_velocity = -fwd * spd
		else:
			var r := b.global_basis.x
			xf.origin += -r * 9.0 + fwd * (float(tv["v"]) * 0.3)
			xf.basis = Basis.looking_at(r, Vector3.UP)
			p.global_transform = xf
			p.linear_velocity = r * spd + fwd * float(tv["v"])
		p.global_position.y += 0.4
		p.angular_velocity = Vector3.ZERO
		phase = 1
		t0 = t
		print("[crash] mode=%s kind=%s mass=%.0f car_mass=%.0f v_traffic=%.1f v_car=%.1f" % [mode, tv["kind"], KINDS_mass(tv["kind"]), p.mass, float(tv["v"]), p.linear_velocity.length()])
	elif phase == 1:
		var p: RigidBody3D = race.player
		if int((t - t0) * 10.0) != int((t - t0 - delta) * 10.0):
			var w: Variant = tv.get("wreck")
			var ws := "kinematic v=%.1f" % float(tv["v"])
			if w != null and is_instance_valid(w):
				var rb := w as RigidBody3D
				ws = "WRECK v=%.1f vy=%.1f y=%.1f spin=%.1f up=%.2f" % [rb.linear_velocity.length(), rb.linear_velocity.y, rb.global_position.y, rb.angular_velocity.length(), rb.global_basis.y.y]
			print("t=%.1f car v=%.1f vy=%.1f | %s" % [t - t0, p.linear_velocity.length(), p.linear_velocity.y, ws])
		if t - t0 > float(OS.get_environment("CRASH_T") if OS.get_environment("CRASH_T") != "" else "4"):
			return true
	return false

func KINDS_mass(k: String) -> float:
	return float(load("res://scripts/world/traffic.gd").KINDS[k]["mass"])
