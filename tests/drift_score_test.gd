extends SceneTree
## Headless check of drift_scorer.gd: a scripted linked drift (handbrake entry, hold,
## transition, long hold, straighten) must bank points with a multiplier; a second run
## slides into a wall and must lose the chain.
## godot --headless --audio-driver Dummy --path . -s tests/drift_score_test.gd

const Car := preload("res://scripts/car/car.gd")
const CarStats := preload("res://scripts/car/car_stats.gd")
const DriftScorer := preload("res://scripts/race/drift_scorer.gd")

var car: RigidBody3D
var sc: Node
var t := -0.6
var run := 0
var maxmult := 1
var events: Array[String] = []
var root3d: Node3D


func _initialize() -> void:
	root3d = Node3D.new()
	root.add_child(root3d)
	var ground := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var gb := BoxShape3D.new()
	gb.size = Vector3(4000, 2, 4000)
	cs.shape = gb
	cs.position.y = -1.0
	ground.add_child(cs)
	# A long wall along -Z, 9 m to the left of the start line, for the second run.
	var wcs := CollisionShape3D.new()
	var wb := BoxShape3D.new()
	wb.size = Vector3(1, 3, 600)
	wcs.shape = wb
	wcs.position = Vector3(-1009, 1.5, -300)
	ground.add_child(wcs)
	root3d.add_child(ground)
	_start()


func _start() -> void:
	if car:
		car.queue_free()
		sc.queue_free()
	car = Car.new()
	car.apply_stats(CarStats.compute(CarStats.default_config("raijin")))
	car.drift_mode = true
	var shape := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(1.76, 0.75, 4.25)
	shape.shape = bs
	shape.position = Vector3(0, 0.68, 0)
	car.add_child(shape)
	car.contact_monitor = true
	car.max_contacts_reported = 4
	car.position = Vector3(-1000.0 * run, 0.55, 0)
	root3d.add_child(car)
	car.linear_velocity = Vector3(0, 0, -100.0 / 3.6)
	car.gear = 3
	sc = DriftScorer.new()
	root3d.add_child(sc)
	sc.setup(car, null)
	sc.banked.connect(func(p: int) -> void: events.append("bank %d" % p))
	sc.lost.connect(func(p: int, r: String) -> void: events.append("lost %d %s" % [p, r]))
	t = -0.6
	maxmult = 1


func _physics_process(delta: float) -> bool:
	t += delta
	if t < 0.0:
		car.throttle = 0.3
		return false
	if run == 0:
		car.handbrake = t < 0.5
		car.throttle = 0.4 if t < 0.5 else (0.9 if t < 7.0 else 0.0)
		car.steer = 1.0 if t < 2.5 else (-1.0 if t < 3.1 else (-0.3 if t < 7.0 else 0.0))
	else:
		# Slide left toward the wall (tail swings right->left), keep throttle.
		car.handbrake = t < 0.5
		car.throttle = 0.4 if t < 0.5 else 1.0
		car.steer = -1.0
	sc.update(delta)
	maxmult = maxi(maxmult, sc.mult)
	if t > 11.0:
		print("run %d: total=%d best_chain=%d max_mult=%d events=%s" % [run, sc.total, sc.best_chain, maxmult, events])
		events.clear()
		run += 1
		if run > 1:
			quit()
		else:
			_start()
	return false
