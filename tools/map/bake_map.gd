extends SceneTree
## Bake the corridor map: data/raw/corridor-osm.json.gz (Overpass dump, tools/map/README.md)
## -> data/map/tiles/<tx>_<tz>.json.gz + data/map/manifest.json, using ciamioncino's converter
## (scripts/geo/osm_convert.gd) in tile mode, for the tiles listed in data/map/routes.json.
##
##   godot --headless --path . -s tools/map/bake_map.gd

const OsmConvert := preload("res://scripts/geo/osm_convert.gd")
const OsmTiles := preload("res://scripts/geo/osm_tiles.gd")
const RAW := "res://data/raw/corridor-osm.json.gz"
const ROUTES := "res://data/map/routes.json"
const OUT := "res://data/map/"


func _initialize() -> void:
	var t0 := Time.get_ticks_msec()
	var routes: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ROUTES))
	var keys: Array = []
	for k: String in routes.tiles:
		keys.append(OsmTiles.parse_key(k))
	var gz := FileAccess.get_file_as_bytes(RAW)
	var body := gz.decompress_dynamic(-1, FileAccess.COMPRESSION_GZIP)
	if body.is_empty():
		push_error("cannot read %s (%d bytes gz)" % [RAW, gz.size()])
		quit(1)
		return
	var place := {"name": "Vicenza Underground", "displayName": "Montecchio Maggiore — Vicenza",
		"lat": float(routes.origin.lat), "lon": float(routes.origin.lon), "radius": 0.0,
		"tiles": keys, "tile": OsmTiles.SIZE, "world_id": "corridoio"}
	var c := OsmConvert.new(body, place)
	c.run()
	if not c.error.is_empty():
		push_error("convert: " + c.error)
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT + "tiles"))
	var written: Array = []
	for key: String in c.tiles:
		var w := FileAccess.open(OUT + "tiles/%s.json.gz" % key, FileAccess.WRITE)
		w.store_buffer(c.tiles[key].gz)
		w.close()
		written.append(key)
	written.sort()
	var man: Dictionary = c.doc.duplicate()
	man.merge({"version": 2, "id": "corridoio", "kind": "osm", "tiled": true, "tile": OsmTiles.SIZE,
		"center": {"lat": place.lat, "lon": place.lon}, "tiles": written,
		"attribution": "© OpenStreetMap contributors (ODbL)"}, true)
	var m := FileAccess.open(OUT + "manifest.json", FileAccess.WRITE)
	m.store_string(JSON.stringify(man))
	m.close()
	print("bake: %d tiles in %d ms, stats %s" % [written.size(), Time.get_ticks_msec() - t0, c.stats])
	quit(0)
