extends Node
## Neon Run entry: garage studio + menus, then races. The Cassette radio (Ciamioncino's
## radio_ui over a local network stub) lives for the whole session; garage music plays
## when the radio is off.
##
## Test flags (after `--`): --race <event_id|quick|freedrift>  start a race directly
##   --menu <tracks:race|tracks:drift|career>  open a menu page
##   --autodrive  AI drives the player car   --quit-after <s>  --shot <path.png>

const GarageScene := preload("res://scripts/garage/garage_scene.gd")
const Menus := preload("res://scripts/ui/menus.gd")
const Race := preload("res://scripts/race/race.gd")
const Network := preload("res://scripts/net/network.gd")
const RadioUi := preload("res://scripts/ui/radio_ui.gd")
const Sfx := preload("res://scripts/audio/sfx.gd")
const SoundLib := preload("res://scripts/audio/sound_lib.gd")
const AiDriver := preload("res://scripts/race/ai_driver.gd")
const Playlist := preload("res://scripts/audio/playlist.gd")
const UiTheme := preload("res://scripts/ui/ui_theme.gd")

var garage: Node3D
var menus: CanvasLayer
var race: Node3D
var net: Node
var radio: Node
var music: AudioStreamPlayer        ## Playlist: your own files in ~/Music/NeonRun, else the loop
var _np_layer: CanvasLayer
var _np: Label
var _np_t := 0.0
var _args := {}
var _t := 0.0


func _ready() -> void:
	_args = Network.parse_args()
	SoundLib.ensure_buses()
	net = Network.new()
	net.name = "Network"
	add_child(net)
	music = Playlist.new()
	music.name = "GarageMusic"
	add_child(music)
	music.track_changed.connect(_on_track_changed)
	print("[music] %d brani in %s" % [music.files.size(), Playlist.music_dir()])
	_np_layer = CanvasLayer.new()
	_np_layer.layer = 20
	add_child(_np_layer)
	_np = Label.new()
	_np.add_theme_font_override("font", UiTheme.title_font())
	_np.add_theme_font_size_override("font_size", 18)
	_np.add_theme_color_override("font_color", UiTheme.CYAN)
	_np.add_theme_constant_override("outline_size", 5)
	_np.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.6))
	_np.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_np.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_np.position = Vector2(-940, -44)
	_np.size = Vector2(900, 30)
	_np.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_np.modulate.a = 0.0
	_np_layer.add_child(_np)
	_open_garage()
	if not _args.has("no-radio"):
		radio = RadioUi.new()
		radio.name = "Radio"
		radio.setup(net, menus)
		add_child(radio)
	if _args.has("race"):
		var id := str(_args["race"])
		var ev := {"id": "quick", "name": "Gara rapida", "type": "circuit", "laps": 2, "ai": 3, "skill": 0.9, "reward": 800, "unlock": 0}
		for e in Game.EVENTS:
			if e["id"] == id:
				ev = e
		if id.begins_with("track:"):   # --race track:<id>  quick race (or free drift on a drift venue)
			var tid := id.substr(6)
			ev = {"id": "quick", "name": "Gara rapida", "type": "circuit", "track": tid, "laps": 1, "ai": 3, "skill": 0.9, "reward": 800, "unlock": 0}
		if id.begins_with("drift:"):   # --race drift:<id>  free drift on any track
			ev = {"id": "freedrift", "name": "Drift libero", "type": "drift", "track": id.substr(6), "laps": 2, "ai": 0, "target": 50000, "reward": 500, "unlock": 0}
		if id.begins_with("time:"):    # --race time:<id>  two-lap time trial (ghost)
			ev = {"id": "quick", "name": "Crono", "type": "time", "track": id.substr(5), "laps": 2, "ai": 0, "target_time": 9999.0, "reward": 0, "unlock": 0}
		if id.begins_with("route:"):   # --race route:<id>  real roads (data/map/routes.json); type from the route kind
			ev = preload("res://scripts/race/events.gd").quick(id.substr(6), str(_args.get("time", "notte")), _args.has("wet"))
		if id == "freedrift":
			ev = {"id": "freedrift", "name": "Drift libero", "type": "drift", "track": "kaigan", "laps": 5, "ai": 0, "target": 50000, "reward": 500, "unlock": 0}
		_start_race.call_deferred(ev)
	elif _args.has("menu"):   # --menu routes:<kind>|modes|cars  (screenshots)
		var m := str(_args["menu"])
		if m.begins_with("routes:"):   # --menu routes:sprint|circuit|drag|drift
			menus.show_routes(m.substr(7))
		elif m == "modes":
			menus.show_modes()
		elif m == "cars":
			menus.show_dealer()
		else:
			menus.show_main()
	else:
		menus.show_title()


func _process(delta: float) -> void:
	_t += delta
	var radio_on: bool = net.radio_state.get("on", false)
	var want_music := race == null and not radio_on
	if want_music and not music.playing:
		music.start()
	elif not want_music and music.playing:
		music.halt()
	if want_music and Input.is_action_just_pressed("radio_skip") and not music.files.is_empty():
		music.next()
	_np_t -= delta
	_np.modulate.a = clampf(_np_t, 0.0, 1.0) if race == null else 0.0
	if _args.has("shot") and _t > float(_args.get("shot-at", 6.0)) and not has_meta("shot_done"):
		set_meta("shot_done", true)
		var img := get_viewport().get_texture().get_image()
		img.save_png(str(_args["shot"]))
		print("[shot] ", _args["shot"])
	if _args.has("telemetry") and race and race.player and int(_t * 2.0) != int((_t - delta) * 2.0):
		var c: RigidBody3D = race.player
		print("[tel] t=%.1f st=%s pos=(%.0f,%.1f,%.0f) v=%.0f g=%d rpm=%.0f thr=%.2f brk=%.2f steer=%.2f gnd=%d drift=%.2f idx=%d" % [_t, race.state,
			c.global_position.x, c.global_position.y, c.global_position.z, c.speed_kmh, c.gear, c.rpm, c.throttle, c.brake, c.steer,
			c.grounded_count, c.drift_angle, race.progress[0]["idx"]])
	if _args.has("quit-after") and _t > float(_args["quit-after"]):
		if race and race.player:
			print("[race] t=%.1f near=%d speed=%.0f km/h gear=%d pos=%s lap=%s dist=%.3f" % [race.race_time, race.near_misses, race.player.speed_kmh,
				race.player.gear, race.hud.race_info.get("pos"), race.hud.race_info.get("lap"), race.progress[0]["dist"]])
		get_tree().quit()


func _on_track_changed(title: String) -> void:
	_np.text = "♪  " + title.to_upper()
	_np_t = 6.0


func _open_garage() -> void:
	garage = GarageScene.new()
	garage.name = "Garage"
	add_child(garage)
	if menus == null:
		menus = Menus.new()
		menus.name = "Menus"
		menus.garage = garage
		add_child(menus)
		menus.start_event.connect(_start_race)
		menus.quit_game.connect(func() -> void: get_tree().quit())
	else:
		menus.garage = garage
	menus.visible = true
	garage.show_car(Game.car_config())


func _start_race(ev: Dictionary) -> void:
	Sfx.ui("whoosh")
	if garage:
		garage.queue_free()
		garage = null
	menus.visible = false
	race = Race.new()
	race.name = "Race"
	add_child(race)
	await race.setup(ev, Game.car_config())
	race.finished.connect(_on_race_finished)
	race.quit_requested.connect(_on_race_quit)
	if _args.has("autodrive"):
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


func _end_race() -> void:
	if race:
		race.queue_free()
		race = null
	_open_garage()


func _on_race_finished(r: Dictionary) -> void:
	var ev: Dictionary = r["event"]
	if r["won"] or not Game.wins.has(ev["id"]):
		var prev := int(Game.wins.get(ev["id"], 99))
		Game.wins[ev["id"]] = mini(prev, int(r["place"]))
	Game.save_game()
	_end_race()
	menus.show_results(r)


func _on_race_quit() -> void:
	_end_race()
	menus.show_main()
