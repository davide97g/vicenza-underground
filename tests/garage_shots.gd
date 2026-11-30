extends SceneTree
## Visual check of the garage: `godot --path . -s tests/garage_shots.gd -- <out_dir>`
## Saves shots of the showcase roll and a few tuning views.

var g: Node3D
var t := 0.0
var plan := [[3.0, "default", "a"], [9.0, "default", "b"], [14.0, "hero", "c"], [18.0, "wheel", "d"], [21.0, "rear", "e"]]
var out := "."

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	g = load("res://scripts/garage/garage_scene.gd").new()
	root.add_child(g)
	g.show_car.call_deferred(load("res://scripts/car/car_stats.gd").default_config("kaze"))
	g.focus("default")

func _process(delta: float) -> bool:
	t += delta
	while not plan.is_empty() and t >= plan[0][0]:
		var p: Array = plan.pop_front()
		root.get_viewport().get_texture().get_image().save_png("%s/garage_%s.png" % [out, p[2]])
		print("[shot] ", p[2], " car_z=", g.get("_car_z"))
		g.focus(p[1])
	return plan.is_empty()
