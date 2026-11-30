extends SceneTree
## Frame cost during a race: `godot --path . -s tests/hitch_probe.gd -- --race route:<id> --autodrive --no-radio [--slow-log]`
## Every 5 s: average / worst frame, render CPU / GPU ms, draw calls, objects; spikes > 50 ms listed.
## HIDE=<group,...> hides world parts to compare (props, trees, buildings, roads, ground, fences, guides).
var t := 0.0
var race: Node
var acc := {"n": 0, "dt": 0.0, "worst": 0.0, "cpu": 0.0, "gpu": 0.0, "proc": 0.0, "phys": 0.0}
var mark := 0.0
var total := {"n": 0, "dt": 0.0, "gpu": 0.0, "cpu": 0.0}

func _initialize() -> void:
	root.add_child(load("res://scenes/main.tscn").instantiate())
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)

func _hide() -> void:
	var h := OS.get_environment("HIDE")
	if h == "":
		return
	var w: Node = race.track.get("world")
	for n in w.find_children("*", "GeometryInstance3D", true, false):
		var nm := str(n.name).to_lower() + " " + str(n.get_parent().name).to_lower()
		for g in h.split(","):
			if nm.contains(g):
				(n as Node3D).visible = false

func _process(d: float) -> bool:
	t += d
	if race == null:
		race = root.find_child("Race", true, false)
		return false
	if str(race.state) != "racing":
		mark = t
		if not has_meta("cfg"):
			set_meta("cfg", true)
			# A/B knobs: SUN_SHADOW=0, MSAA=0, SCALE=0.75
			if OS.get_environment("SUN_SHADOW") == "0":
				for l in race.find_children("*", "DirectionalLight3D", true, false):
					(l as DirectionalLight3D).shadow_enabled = false
			if OS.get_environment("MSAA") == "0":
				root.msaa_3d = Viewport.MSAA_DISABLED
				root.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
			if OS.get_environment("SCALE") != "":
				root.scaling_3d_scale = float(OS.get_environment("SCALE"))
		return false
	if OS.get_environment("HIDE") != "" and int(t * 2.0) != int((t - d) * 2.0):
		_hide()
	var vp := root.get_viewport_rid()
	var cpu := RenderingServer.viewport_get_measured_render_time_cpu(vp) + RenderingServer.get_frame_setup_time_cpu()
	var gpu := RenderingServer.viewport_get_measured_render_time_gpu(vp)
	acc.n += 1; acc.dt += d; acc.worst = maxf(acc.worst, d); acc.cpu += cpu; acc.gpu += gpu
	acc.proc += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
	acc.phys += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
	if t - mark > 3.0:
		total.n += acc.n; total.dt += acc.dt; total.gpu += acc.gpu; total.cpu += acc.cpu
	if d > 0.05 and t - mark > 0.5:
		print("[spike] t=%.1f clock=%.1f %.0f ms" % [t, Time.get_ticks_msec() / 1000.0, d * 1000.0])
	if t - mark >= 5.0:
		var n: float = acc.n
		print("[frame] t=%.0f fps=%.0f avg=%.1fms worst=%.0fms render_cpu=%.1f gpu=%.1f proc=%.1f phys=%.1f draws=%d objs=%d" % [t, n / acc.dt, acc.dt / n * 1000.0, acc.worst * 1000.0,
			acc.cpu / n, acc.gpu / n, acc.proc / n, acc.phys / n,
			Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)])
		acc = {"n": 0, "dt": 0.0, "worst": 0.0, "cpu": 0.0, "gpu": 0.0, "proc": 0.0, "phys": 0.0}
		mark = t
	if t > float(OS.get_environment("PROBE_T") if OS.get_environment("PROBE_T") != "" else "60"):
		print("[total] fps=%.0f render_cpu=%.1f gpu=%.1f" % [total.n / maxf(total.dt, 0.001), total.cpu / maxf(total.n, 1), total.gpu / maxf(total.n, 1)])
		return true
	return false
