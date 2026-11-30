extends Node
## Headless race harness for the track/world systems (no window, no audio):
## godot --headless --audio-driver Dummy --path . res://tests/world_race_test.tscn -- \
##   --track kaigan --type drift --ai 0 --laps 2 --quit-after 120 [--traffic 0]
## The player car is driven by the AI. Logs laps, solid contacts (what was hit), lowest y,
## traffic counts / hits, and every racer's progress.

const Race := preload("res://scripts/race/race.gd")
const AiDriver := preload("res://scripts/race/ai_driver.gd")

var race: Node3D
var _t := 0.0
var _args := {}
var _min_y := INF
var _hits: Array = []
var _last_print := 0.0


func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	for i in a.size():
		if a[i].begins_with("--"):
			_args[a[i].substr(2)] = a[i + 1] if i + 1 < a.size() and not a[i + 1].begins_with("--") else "1"
	var ev := {"id": "test", "name": "Test", "type": _args.get("type", "circuit"), "laps": int(_args.get("laps", 2)),
		"ai": int(_args.get("ai", 3)), "skill": 0.9, "reward": 0, "unlock": 0, "target": 1000, "target_time": 999.0,
		"track": _args.get("track", "shinkai")}
	if _args.has("traffic"):
		Game.settings["traffic"] = _args["traffic"] != "0"
	race = Race.new()
	add_child(race)
	race.setup(ev, Game.car_config())
	race.finished.connect(func(r: Dictionary) -> void:
		print("[test] FINISHED place=%s time=%.1f best=%.1f score=%s" % [r.get("place"), r.get("time", 0.0), r.get("best", 0.0), r.get("score", 0)])
		_report()
		get_tree().quit())
	for c in race.player.get_children():
		if c.get_script() == preload("res://scripts/car/player_input.gd"):
			c.enabled = false
	var ai := AiDriver.new()
	ai.car = race.player
	ai.track = race.track
	ai.skill = 1.0
	ai.enabled = false
	race.player.add_child(ai)
	race.ais.append(ai)
	race.player.body_entered.connect(func(b: Node) -> void:
		var v: float = race.player.linear_velocity.length() * 3.6
		if v > 15.0 or _hits.size() < 40:
			_hits.append("t=%.1f %s (%s) at %s v=%.0f" % [_t, b.name, b.get_class(), race.player.global_position.round(), v]))


func _physics_process(delta: float) -> void:
	_t += delta
	if race == null or race.player == null:
		return
	_min_y = minf(_min_y, race.player.global_position.y)
	_debug_slow(delta)
	if _t - _last_print >= 10.0:
		_last_print = _t
		var tr: Node = race.get_node_or_null("Traffic")
		var stopped := 0
		var at_red := 0
		var knocked := 0
		if tr:
			for v in tr.vehicles:
				if v["stop_t"] > 0.0:
					stopped += 1
				if v.get("red", false) and float(v["v"]) < 0.5:
					at_red += 1
				if v.get("knocked", false):
					knocked += 1
		var prog := []
		for k in race.progress.size():
			var c: Node3D = race.cars[k] if k < race.cars.size() and is_instance_valid(race.cars[k]) else null
			prog.append("%.2f%s" % [race.progress[k]["dist"], ("@" + str(c.global_position.round())) if c and k > 0 else ""])
		print("[test] t=%.0f state=%s lap=%d prog=%s v=%.0f km/h y=%.1f traffic=%d oncoming=%d stopped=%d at_red=%d knocked=%d near=%d stats=%s" % [_t, race.state,
			race.progress[0]["lap"], ",".join(prog), race.player.speed_kmh, race.player.global_position.y,
			tr.vehicles.size() if tr else 0, (tr.get("oncoming") as Array).size() if tr and tr.get("oncoming") != null else 0,
			stopped, at_red, knocked, race.near_misses, tr.get("stats") if tr else {}])
	if _t > float(_args.get("quit-after", 120)):
		_report()
		get_tree().quit()


func _report() -> void:
	print("[test] min y=%.2f, contacts=%d" % [_min_y, _hits.size()])
	for h in _hits:
		print("   hit ", h)


var _slow_t := 0.0


## When the player crawls for 2 s mid-race, dump the civilian vehicles around it (blocking diagnosis).
func _debug_slow(delta: float) -> void:
	if race.state != "racing" or race.player.speed_kmh > 12.0:
		_slow_t = 0.0
		return
	_slow_t += delta
	if absf(_slow_t - 2.0) > delta * 0.5:
		return
	var tr: Node = race.get_node_or_null("Traffic")
	var pp: Vector3 = race.player.global_position
	print("[test] SLOW at %s t=%.1f" % [pp.round(), _t])
	if tr == null:
		return
	for v in tr.vehicles:
		var b: Node3D = v["body"]
		if b.global_position.distance_to(pp) < 35.0:
			print("    %s lat=%.1f tlat=%.1f v=%.1f yaw=%.2f stop=%.1f knocked=%s red=%s d=%.1f" % [v["kind"], v["lat"], v["tlat"], v["v"],
				v["yaw"], v["stop_t"], v["knocked"], v["red"], b.global_position.distance_to(pp)])
	for c in race.cars:
		if is_instance_valid(c) and c != race.player and (c as Node3D).global_position.distance_to(pp) < 20.0:
			print("    racer %s at %s v=%.0f" % [c.name, (c as Node3D).global_position.round(), (c as RigidBody3D).linear_velocity.length() * 3.6])
