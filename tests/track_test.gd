extends SceneTree
## Headless track bench: builds each track, reports build time / node counts, checks the
## road collision under the centre line, the racing line inside the drivable width, the
## shortcut floor, and the spawn grid.
## godot --headless --audio-driver Dummy --path . -s tests/track_test.gd -- [track_id ...]

const TrackBuilder := preload("res://scripts/track/track_builder.gd")
const Tracks := preload("res://scripts/track/tracks.gd")

var _ids: Array = []
var _frame := 0
var _track: Node3D
var _fail := 0


func _initialize() -> void:
	_ids = Array(OS.get_cmdline_user_args())
	if _ids.is_empty():
		_ids = Tracks.TRACKS.keys()


func _physics_process(_delta: float) -> bool:
	_frame += 1
	if _track == null:
		if _ids.is_empty():
			print("[track_test] %s" % ("OK" if _fail == 0 else "FAILED (%d)" % _fail))
			return true
		var id: String = _ids.pop_front()
		_track = TrackBuilder.new()
		root.add_child(_track)
		_track.build(id)
		_frame = 0
		return false
	if _frame < 3:
		return false
	_check(_track)
	_track.queue_free()
	_track = null
	return false


func _ray_down(space: PhysicsDirectSpaceState3D, p: Vector3) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 3.0, p + Vector3.DOWN * 3.0, 1)
	return space.intersect_ray(q)


func _check(t: Node3D) -> void:
	if t.get("pts") == null or (t.pts as PackedVector3Array).is_empty():
		print("[track_test] %s: BUILD FAILED (script error?)" % str(t.get("track_id")))
		_fail += 1
		return
	var space := (t as Node3D).get_world_3d().direct_space_state
	var m: int = t.pts.size()
	var miss := 0
	var low := 0
	for i in range(0, m, 5):
		for lat: float in [-0.8, 0.0, 0.8]:
			var p: Vector3 = t.pts[i] + t.rights[i] * t.half_w[i] * lat
			var off: float = t.half_w[i] * lat
			if off > t.usable_r[i] or off < -t.usable_l[i]:
				continue    # closed lane (road works)
			var h := _ray_down(space, p)
			if h.is_empty():
				miss += 1
			elif absf(float(h["position"].y) - p.y) > 0.3 and not (h["collider"] is RigidBody3D):
				low += 1
				print("  off-road hit at sample %d lat %.1f: %s y=%.2f (road %.2f)" % [i, lat, h["collider"], h["position"].y, p.y])
	var out_line := 0
	for i in m:
		var off: float = (t.racing_line[i] - t.pts[i]).dot(t.rights[i])
		if off > t.usable_r[i] - 1.5 or off < -(t.usable_l[i] - 1.5):
			out_line += 1
	var sc_miss := 0
	var sc_block := 0
	var box := BoxShape3D.new()
	box.size = Vector3(1.9, 0.8, 4.3)
	for sc in t.shortcuts:
		var sp: PackedVector3Array = sc["pts"]
		var st: PackedVector3Array = sc["tans"]
		for k in range(0, sp.size(), 3):
			if _ray_down(space, sp[k]).is_empty():
				sc_miss += 1
		# sweep a car-sized box down the alley centre: nothing solid may be in the way
		for k in range(2, sp.size() - 2):
			var q := PhysicsShapeQueryParameters3D.new()
			q.shape = box
			q.transform = Transform3D(Basis.looking_at(st[k], Vector3.UP), sp[k] + Vector3.UP * 0.75)
			q.collision_mask = 1
			var res := space.intersect_shape(q, 4)
			if not res.is_empty():
				sc_block += 1
				if sc_block < 6:
					print("  shortcut blocked at k=%d %s by %s" % [k, sp[k].round(), res[0]["collider"]])
	for sc in t.shortcuts:
		var sp: PackedVector3Array = sc["pts"]
		var i0: int = t.nearest_sample(sp[0])
		var i1: int = t.nearest_sample(sp[-1])
		print("  shortcut '%s': %.0f m vs main road %.0f m" % [sc["name"], sc["length"], posmod(i1 - i0, m) * 2.0])
	var spawn_bad := 0
	for slot in 6:
		var xf: Transform3D = t.start_transform(slot)
		var h := _ray_down(space, xf.origin)
		if h.is_empty() or absf(float(h["position"].y) - (xf.origin.y - 0.5)) > 0.4:
			spawn_bad += 1
	var min_spd := 999.0
	for v in t.line_speed:
		min_spd = minf(min_spd, v)
	print("[track_test] %s: %.0f m, %d samples, build %.0f ms, road rays miss=%d off=%d, racing line out=%d, min line speed %.0f km/h, shortcuts=%d (floor miss %d, blocked %d), rails=%d, closures=%d, spawn bad=%d" % [
		t.track_id, t.length, m, t.build_ms, miss, low, out_line, min_spd * 3.6, t.shortcuts.size(), sc_miss, sc_block, t.rail_paths.size(), t.closures.size(), spawn_bad])
	# winding: Godot front faces are clockwise from outside -> cross(b-a, c-a) opposite the normal
	var good := 0
	var bad := 0
	var bad_names := {}
	for mi in _all(t, "MeshInstance3D"):
		var mesh: Mesh = (mi as MeshInstance3D).mesh
		if not (mesh is ArrayMesh) or mesh.resource_path != "":
			continue      # imported (GLB) meshes keep their own authoring
		var mo: Material = (mi as MeshInstance3D).material_override
		if mo is BaseMaterial3D and (mo as BaseMaterial3D).cull_mode == BaseMaterial3D.CULL_DISABLED:
			continue      # double-sided (wires)
		for si in mesh.get_surface_count():
			var arr := (mesh as ArrayMesh).surface_get_arrays(si)
			var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var nn: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
			var ix: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
			var tri := ix.size() / 3 if ix.size() > 0 else v.size() / 3
			for k in range(0, tri, maxi(tri / 40, 1)):
				var a := ix[k * 3] if ix.size() > 0 else k * 3
				var b := ix[k * 3 + 1] if ix.size() > 0 else k * 3 + 1
				var c := ix[k * 3 + 2] if ix.size() > 0 else k * 3 + 2
				var cr := (v[b] - v[a]).cross(v[c] - v[a])
				if cr.length_squared() < 1e-8:
					continue
				if cr.dot(nn[a] + nn[b] + nn[c]) < 0.0:
					good += 1
				else:
					bad += 1
					var nm := "%s/%s" % [mi.get_parent().name, mi.name]
					if mi.material_override:
						nm += "[%s]" % (mi.material_override.resource_name if mi.material_override.resource_name != "" else mi.material_override.get_class())
					bad_names[nm] = int(bad_names.get(nm, 0)) + 1
	print("[track_test] %s: winding front-facing %d / %d sampled triangles %s" % [t.track_id, good, good + bad, bad_names if bad > 0 else ""])
	if bad > 0:
		_fail += 1
	print("[track_test] %s: draw-ish nodes: MeshInstance3D=%d MultiMesh=%d Label3D=%d Lights=%d" % [t.track_id,
		_countc(t, "MeshInstance3D"), _countc(t, "MultiMeshInstance3D"), _countc(t, "Label3D"), _countc(t, "Light3D")])
	_draw_estimate(t)
	if miss > 0 or low > 0 or out_line > 0 or sc_miss > 0 or sc_block > 0 or spawn_bad > 0 or t.build_ms > 3000.0:
		_fail += 1


## Draw-call estimate: every surface of every geometry instance (potential), and the
## average number still inside its visibility range seen from 24 points along the road
## (no frustum culling, so a conservative upper bound of what the GPU gets per frame).
func _draw_estimate(t: Node3D) -> void:
	var geo := _all(t, "GeometryInstance3D")
	var items := []
	var potential := 0
	for g in geo:
		var gi := g as GeometryInstance3D
		var surf := 1
		var aabb := AABB()
		if gi is MeshInstance3D and (gi as MeshInstance3D).mesh:
			surf = (gi as MeshInstance3D).mesh.get_surface_count()
			aabb = (gi as MeshInstance3D).mesh.get_aabb()
		elif gi is MultiMeshInstance3D and (gi as MultiMeshInstance3D).multimesh:
			var mm := (gi as MultiMeshInstance3D).multimesh
			surf = mm.mesh.get_surface_count() if mm.mesh else 1
			if gi.material_override:
				surf = 1
			aabb = mm.get_aabb()
		elif gi is Label3D:
			aabb = AABB(Vector3(-1, -1, -1), Vector3(2, 2, 2))
		if gi is MeshInstance3D and gi.material_override:
			surf = 1
		potential += surf
		var c: Vector3 = gi.global_transform * aabb.get_center()
		var cat := str(gi.get_meta("cat", str(gi.name).rstrip("0123456789_@").trim_prefix("@")))
		cat = cat.trim_suffix("_0").trim_suffix("_1") if cat.begins_with("mm_") and not cat.begins_with("mm_v") else cat
		if gi is Label3D:
			cat = "Label3D"
		elif cat == "MeshInstance3D" or cat == "MultiMeshInstance3D":
			cat = "%s<%s" % [cat, gi.get_parent().name]
		items.append([c, gi.visibility_range_begin, gi.visibility_range_end, surf, gi.visible, cat])
	var m: int = t.pts.size()
	var tot := 0
	var mx := 0
	var worst := {}
	for k in 24:
		var cam: Vector3 = t.pts[k * m / 24] + Vector3.UP * 2.0
		var n := 0
		var cats := {}
		for it in items:
			if not it[4]:
				continue
			var d: float = (it[0] as Vector3).distance_to(cam)
			if d < float(it[1]) or (float(it[2]) > 0.0 and d > float(it[2])):
				continue
			n += int(it[3])
			cats[it[5]] = int(cats.get(it[5], 0)) + int(it[3])
		tot += n
		if n > mx:
			mx = n
			worst = cats
	if OS.get_environment("DRAW_DETAIL") != "":
		var ks := worst.keys()
		ks.sort_custom(func(a, c) -> bool: return worst[a] > worst[c])
		print("   worst point: ", ks.slice(0, 18).map(func(x): return "%s=%d" % [x, worst[x]]))
	print("[track_test] %s: draw calls: potential %d surfaces, in range avg %d / max %d (no frustum culling)" % [t.track_id, potential, tot / 24, mx])


func _countc(n: Node, cls: String) -> int:
	var c := 1 if n.is_class(cls) else 0
	for ch in n.get_children():
		c += _countc(ch, cls)
	return c


func _all(n: Node, cls: String, out: Array = []) -> Array:
	if n.is_class(cls):
		out.append(n)
	for ch in n.get_children():
		_all(ch, cls, out)
	return out
