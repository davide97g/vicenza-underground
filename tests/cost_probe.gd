extends SceneTree
## What costs frame time in a race (window needed): phases of 6 s, each switching one thing off,
## with a baseline between them. `godot --path . -s tests/cost_probe.gd -- --race route:<id> --autodrive --no-radio`
var t := 0.0
var race: Node
var phase := -1
var pt := 0.0
var n := 0
var acc := 0.0
var rcpu := 0.0
const PHASES := ["base", "no_hud", "base", "no_minimap", "base", "no_world_meshes", "base", "no_cars_visual", "base", "no_traffic", "base", "no_fence_guides", "base"]

func _initialize() -> void:
	root.add_child(load("res://scenes/main.tscn").instantiate())
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)

func _toggle(name: String, on: bool) -> void:
	match name:
		"no_hud":
			race.hud.visible = not on
		"no_minimap":
			(race.hud.get("_map") as CanvasItem).visible = not on
		"no_world_meshes":
			(race.track.get("world") as Node3D).visible = not on
		"no_cars_visual":
			for v in race.visuals:
				(v as Node3D).visible = not on
		"no_traffic":
			var tr: Node = race.track.get("traffic")
			if tr:
				(tr as Node3D).visible = not on
				tr.set_physics_process(not on)
		"no_fence_guides":
			for c in race.track.get_children():
				if c is MultiMeshInstance3D or (c is MeshInstance3D):
					(c as Node3D).visible = not on

func _process(d: float) -> bool:
	t += d
	if race == null:
		race = root.find_child("Race", true, false)
		return false
	if str(race.state) != "racing":
		return false
	if phase < 0:
		phase = 0
		pt = t
	n += 1
	acc += d
	rcpu += RenderingServer.viewport_get_measured_render_time_cpu(root.get_viewport_rid())
	if t - pt >= 6.0:
		print("[cost] %-16s fps=%5.1f  frame=%5.1f ms  render_cpu=%5.1f ms" % [PHASES[phase], n / acc, acc / n * 1000.0, rcpu / n])
		_toggle(PHASES[phase], false)
		phase += 1
		if phase >= PHASES.size():
			return true
		_toggle(PHASES[phase], true)
		n = 0; acc = 0.0; rcpu = 0.0
		pt = t
	return false
