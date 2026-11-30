extends SceneTree
## Visual check of the baked corridor: builds the tiles around a point of a route and saves
## shots from a camera above the road.
##   godot --path . -s tests/map_view.gd -- <out_dir> [route_index_m=0] [radius_tiles=1]

const OsmWorld := preload("res://scripts/geo/osm_world.gd")
const OsmTiles := preload("res://scripts/geo/osm_tiles.gd")

var out := "."
var world: Node3D
var cam: Camera3D
var t := 0.0
var ready := false
var shots := 0
var pts: Array


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0] if args.size() > 0 else "."
	var at_m := float(args[1]) if args.size() > 1 else 0.0
	var rad := int(args[2]) if args.size() > 2 else 1
	var routes: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/map/routes.json"))
	var man: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/map/manifest.json"))
	pts = routes.routes["montecchio-vicenza"].pts
	var i := clampi(int(at_m / 4.0), 0, pts.size() - 2)
	var p := Vector2(pts[i][0], pts[i][1])
	var q := Vector2(pts[i + 6][0], pts[i + 6][1])
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_SKY
	env.environment.sky = Sky.new()
	env.environment.sky.sky_material = ProceduralSkyMaterial.new()
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	root.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 30, 0)
	sun.shadow_enabled = true
	root.add_child(sun)
	world = OsmWorld.new()
	root.add_child(world)
	cam = Camera3D.new()
	cam.far = 3000
	root.add_child(cam)
	var k := OsmTiles.key_at(p.x, p.y)
	var tds: Array = []
	for dx in range(-rad, rad + 1):
		for dz in range(-rad, rad + 1):
			var key := OsmTiles.key_str(k + Vector2i(dx, dz))
			var path := "res://data/map/tiles/%s.json.gz" % key
			if FileAccess.file_exists(path):
				var b := FileAccess.get_file_as_bytes(path).decompress_dynamic(-1, FileAccess.COMPRESSION_GZIP)
				tds.append(JSON.parse_string(b.get_string_from_utf8()))
	print("[map_view] %d tiles around %s" % [tds.size(), p])
	var dir := (q - p).normalized()
	_go.call_deferred(man, tds, p, dir)


func _go(man: Dictionary, tds: Array, p: Vector2, dir: Vector2) -> void:
	await world.build_tiled(man, tds)
	var h: float = world.height_at(p.x, p.y)
	var eye := Vector3(p.x - dir.x * 9.0, h + 3.2, p.y - dir.y * 9.0)
	cam.look_at_from_position(eye, Vector3(p.x + dir.x * 30.0, h + 1.0, p.y + dir.y * 30.0))
	ready = true


func _process(delta: float) -> bool:
	if not ready:
		return false
	t += delta
	if t > 1.5 and shots == 0:
		root.get_viewport().get_texture().get_image().save_png(out + "/street.png")
		shots = 1
		cam.look_at_from_position(cam.global_position + Vector3(0, 160, 0) - cam.global_basis.z * -60.0,
			cam.global_position + Vector3(0, 0, 0) - cam.global_basis.z * 120.0)
	elif t > 3.0 and shots == 1:
		root.get_viewport().get_texture().get_image().save_png(out + "/aerial.png")
		print("[map_view] shots saved")
		return true
	return false
