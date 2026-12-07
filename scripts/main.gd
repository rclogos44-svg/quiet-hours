extends Node3D
## Flow: title -> prep (skills) -> mission -> result. Builds Pier 9, spawns the player and guards.
## Brawl mode swaps Pier 9 for a bare baseplate and sends waves of unarmed fighters.

static var skip_title := false
static var mode := "job"         # "job" (Pier 9) or "brawl" (the arena)

var level: Level
var player: Player
var hud: Hud
var ui: CanvasLayer
var menu: Control
var font: Font
var has_ledger := false
var mission_on := false
var done := false
var t_mission := 0.0
var title_cam: Camera3D
var rain_player: AudioStreamPlayer
var _orbit := 0.0
var _thunder_t := 14.0
var _lightning := 0.0
var _moon: DirectionalLight3D
var wave := 0
var _wave_wait := -1.0
var auto_waves := true


func _ready() -> void:
	font = load("res://assets/fonts/Inter.ttf")
	Level.arena = mode == "brawl"
	Guard.max_attackers = 2
	level = Level.new()
	add_child(level)
	for c in level.get_children():
		if c is DirectionalLight3D:
			_moon = c
	ui = CanvasLayer.new()
	add_child(ui)
	var rs: AudioStreamWAV = Game.stream("rain") if mode == "job" else null
	if rs:
		rs.loop_mode = AudioStreamWAV.LOOP_FORWARD
		rs.loop_end = rs.data.size() / 2
		rain_player = AudioStreamPlayer.new()
		rain_player.stream = rs
		rain_player.volume_db = -10.0
		add_child(rain_player)
		rain_player.play()
	title_cam = Camera3D.new()
	title_cam.fov = 55
	add_child(title_cam)
	title_cam.current = true
	await get_tree().physics_frame
	level.bake_nav()
	if Game.test_mode:
		return
	if mode == "brawl":
		start_brawl()
	elif skip_title:
		_show_prep()
	else:
		_show_title()


func _process(delta: float) -> void:
	if not mission_on and title_cam and title_cam.current:
		_orbit += delta * 0.04
		var p := Vector3(-30 + sin(_orbit) * 6.0, 7.5, 34 + cos(_orbit) * 3.0)
		title_cam.look_at_from_position(p, Vector3(-8, 2.0, -6))
		level.follow_rain(p)
	if mission_on and not done:
		t_mission += delta
	_weather(delta)
	if rain_player:
		var target := -22.0 if level.inside else -10.0
		rain_player.volume_db = lerpf(rain_player.volume_db, target, clampf(delta * 3.0, 0, 1))


func _weather(delta: float) -> void:
	if mode == "brawl":
		return
	_thunder_t -= delta
	if _thunder_t <= 0.0:
		_thunder_t = randf_range(25.0, 50.0)
		_lightning = 1.0
		get_tree().create_timer(randf_range(0.8, 2.2), false).timeout.connect(func(): Game.play2d("thunder", -6.0))
	if _moon:
		_lightning = maxf(0.0, _lightning - delta * 3.0)
		var flick := _lightning * (0.6 + 0.4 * sin(Time.get_ticks_msec() * 0.06))
		_moon.light_energy = Level.MOON + flick * 2.5


func _unhandled_input(e: InputEvent) -> void:
	if not mission_on or done:
		return
	if e.is_action_pressed("pause"):
		_toggle_pause()
	if e is InputEventMouseButton and e.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and not get_tree().paused:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and mission_on and not done and not get_tree().paused:
		_toggle_pause()


# ---------------------------------------------------------------- mission

func start_mission() -> void:
	_clear_menu()
	Game.data.runs += 1
	player = Player.new()
	player.main = self
	add_child(player)
	player.setup(level)
	player.global_position = level.player_start
	player.cam_yaw = level.player_start_yaw
	player.rotation.y = level.player_start_yaw
	player.cam.current = true
	var n: int = Game.data.notoriety
	for k in level.patrols:
		var cfg: Dictionary = level.patrols[k]
		if cfg.get("extra", false) and n < 4:
			continue
		var g := Guard.new()
		g.name = "Guard_" + k
		add_child(g)
		g.global_position = cfg.pts[0]
		g.setup(level, player, cfg, n)
	hud = Hud.new()
	hud.player = player
	hud.main = self
	ui.add_child(hud)
	mission_on = true
	if not Game.test_mode:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		hud.toast("Copy the ledger in the warehouse office. Leave by boat.", 5.0)


func objective_text() -> String:
	if mode == "brawl":
		var best := player.best_combo if player else 0
		return "Wave %d     Down  %d     Best combo  %d" % [wave, player.stats.ko if player else 0, best]
	return "Get to the boat on the north quay" if has_ledger else "Copy the ledger in the warehouse office"


func objective_world() -> Vector3:
	if player == null or mode == "brawl":
		return Vector3.ZERO
	return level.exit_pos + Vector3(0, 1.0, 0) if has_ledger else level.objective_pos + Vector3(0, 0.3, 0)


func got_ledger() -> void:
	if has_ledger:
		return
	has_ledger = true
	Game.play2d("pickup")
	if hud:
		hud.toast("Ledger copied. Get to the boat.", 3.5)


func extract() -> void:
	if done:
		return
	done = true
	var s := player.stats
	var rating := "Loud"
	var pts := 1
	if s.spotted == 0 and s.kills == 0:
		rating = "Ghost"
		pts += 2
	elif s.spotted == 0:
		rating = "Silent"
		pts += 1
	elif s.kills == 0:
		rating = "Professional"
		pts += 1
	Game.data.points += pts
	Game.data.best = rating
	Game.save()
	_finish(true, rating, pts)


func player_died() -> void:
	if done:
		return
	done = true
	if mode == "brawl":
		Game.data.brawl_best = maxi(int(Game.data.get("brawl_best", 0)), wave)
		Game.save()
		get_tree().create_timer(2.2, false).timeout.connect(_finish_brawl)
		return
	get_tree().create_timer(2.2, false).timeout.connect(func(): _finish(false, "", 0))


# ---------------------------------------------------------------- brawl

func start_brawl() -> void:
	_clear_menu()
	player = Player.new()
	player.main = self
	player.no_guns = true
	player.arena = true
	add_child(player)
	player.setup(level)
	player.global_position = level.player_start
	player.cam_yaw = level.player_start_yaw
	player.rotation.y = level.player_start_yaw
	player.cam.current = true
	hud = Hud.new()
	hud.player = player
	hud.main = self
	ui.add_child(hud)
	mission_on = true
	wave = 0
	next_wave()
	if not Game.test_mode:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		hud.toast("LMB strike   ·   RMB on the bolt to counter, hold to block   ·   Space dodge   ·   F takedown", 6.0)


## Clear the last wave's bodies and send in the next, a little bigger and tougher.
func next_wave() -> void:
	for g in get_tree().get_nodes_in_group("guards"):
		if g.is_down:
			g.remove_from_group("guards")
			g.queue_free()
	wave += 1
	# from the third wave, three of them can come at you at once
	Guard.max_attackers = 2 if wave < 3 else 3
	if wave > 1:
		player.hp = minf(player.max_hp, player.hp + 35.0)
	var n := mini(wave + 1, 7)
	var spin := randf() * TAU
	for i in n:
		# a ring around the player, never on top of them, kept on the plate
		var ang := spin + TAU * i / n + randf_range(-0.2, 0.2)
		var pos := player.global_position + Vector3(sin(ang), 0, cos(ang)) * randf_range(11.0, 13.0)
		var lim := Level.ARENA_R - 2.0
		pos = Vector3(clampf(pos.x, -lim, lim), 0, clampf(pos.z, -lim, lim))
		var female := randf() < 0.3
		var outfit: String = "guard_f" if female else ["contractor", "guard_m"][randi() % 2]
		var g := Guard.new()
		g.name = "Thug_%d_%d" % [wave, i]
		add_child(g)
		g.global_position = pos
		g.setup(level, player, {"pts": [pos], "body": "Female" if female else "Male", "outfit": outfit, "brawl": true}, 0)
		g.max_hp = minf(40.0 + 8.0 * wave, 100.0)
		g.hp = g.max_hp
		g.face_dir(-pos, 1.0, 100.0)
	if hud and wave > 1:
		hud.toast("Wave %d" % wave, 2.0)


func _physics_process(delta: float) -> void:
	if mode != "brawl" or not mission_on or done or not auto_waves:
		return
	for g in get_tree().get_nodes_in_group("guards"):
		if not g.is_down:
			_wave_wait = -1.0
			return
	if _wave_wait < 0.0:
		_wave_wait = 2.5
	_wave_wait -= delta
	if _wave_wait <= 0.0:
		_wave_wait = -1.0
		next_wave()


func _finish_brawl() -> void:
	Engine.time_scale = 1.0
	var v := _base_menu(0.72)
	_text(v, "You went down", 48, Color(1, 1, 1), 800)
	_text(v, "Wave  %d     Knocked out  %d     Best combo  %d" % [wave, player.stats.ko, player.best_combo], 17, Color(1, 1, 1, 0.8))
	_text(v, "Watch for the bolt over a head: RMB right then turns their swing into your hit.", 14, Color(1, 1, 1, 0.55))
	_button(v, "Fight again", _restart, true)
	_button(v, "Back to the title", _to_title)


func _to_title() -> void:
	get_tree().paused = false
	Engine.time_scale = 1.0
	mode = "job"
	skip_title = false
	get_tree().reload_current_scene()


func _to_brawl() -> void:
	mode = "brawl"
	skip_title = true
	get_tree().reload_current_scene()


func flash(a: float) -> void:
	if hud:
		hud.flash(a)


func hurt_flash(a: float, _from: Vector3) -> void:
	if hud:
		hud.hurt(a)


# ---------------------------------------------------------------- menus

func _clear_menu() -> void:
	if menu:
		menu.queue_free()
		menu = null


func _base_menu(dim := 0.55) -> VBoxContainer:
	_clear_menu()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	menu = Control.new()
	menu.set_anchors_preset(Control.PRESET_FULL_RECT)
	menu.process_mode = Node.PROCESS_MODE_ALWAYS
	ui.add_child(menu)
	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.02, 0.025, 0.03, dim)
	menu.add_child(bg)
	var m := MarginContainer.new()
	m.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right"]:
		m.add_theme_constant_override("margin_" + side, 72)
	m.add_theme_constant_override("margin_top", 64)
	m.add_theme_constant_override("margin_bottom", 48)
	menu.add_child(m)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	m.add_child(v)
	return v


func _text(parent: Node, t: String, size: int, c := Color(1, 1, 1, 0.92), weight := 400) -> Label:
	var l := Label.new()
	l.text = t
	var fv := FontVariation.new()
	fv.base_font = font
	fv.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): weight}
	l.add_theme_font_override("font", fv)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", c)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(l)
	return l


func _button(parent: Node, t: String, cb: Callable, primary := false) -> Button:
	var b := Button.new()
	b.text = t
	b.custom_minimum_size = Vector2(220, 46)
	b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	b.add_theme_font_override("font", font)
	b.add_theme_font_size_override("font_size", 16)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(1, 1, 1, 0.95) if primary else Color(1, 1, 1, 0.06)
	sb.border_color = Color(1, 1, 1, 0.35)
	sb.set_border_width_all(0 if primary else 1)
	sb.set_corner_radius_all(2)
	sb.content_margin_left = 18
	sb.content_margin_right = 18
	var hv: StyleBoxFlat = sb.duplicate()
	hv.bg_color = Color(1, 1, 1, 1.0) if primary else Color(1, 1, 1, 0.16)
	b.add_theme_stylebox_override("normal", sb)
	b.add_theme_stylebox_override("hover", hv)
	b.add_theme_stylebox_override("pressed", hv)
	b.add_theme_stylebox_override("focus", hv)
	var fc := Color(0.05, 0.05, 0.06) if primary else Color(1, 1, 1, 0.92)
	b.add_theme_color_override("font_color", fc)
	b.add_theme_color_override("font_hover_color", fc)
	b.add_theme_color_override("font_pressed_color", fc)
	b.add_theme_color_override("font_focus_color", fc)
	b.pressed.connect(cb)
	parent.add_child(b)
	return b


func _show_title() -> void:
	var v := _base_menu(0.25)
	var sp := Control.new()
	sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(sp)
	_text(v, "QUIET HOURS", 64, Color(1, 1, 1), 800)
	_text(v, "Pier 9. Rain, sodium lights, eight guards and one ledger. In and out without a sound, or not.", 17, Color(1, 1, 1, 0.75))
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 10)
	v.add_child(gap)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	v.add_child(row)
	_button(row, "Play", _show_prep, true)
	_button(row, "Brawl", _to_brawl)
	var best := int(Game.data.get("brawl_best", 0))
	if best > 0:
		_text(v, "Brawl: fists only, wave after wave on a bare plate. Best wave  %d" % best, 13, Color(1, 1, 1, 0.55))
	else:
		_text(v, "Brawl: fists only, wave after wave on a bare plate.", 13, Color(1, 1, 1, 0.55))
	var keys := _text(v, "WASD move · Shift sprint · C crouch · F takedown · LMB strike / fire · RMB counter, block / aim · Space dodge · R reload · 1 2 weapons · E use · P pause", 13, Color(1, 1, 1, 0.5))
	keys.custom_minimum_size = Vector2(0, 40)


func _show_prep() -> void:
	var v := _base_menu(0.7)
	_text(v, "Before the job", 34, Color(1, 1, 1), 700)
	var info := "Skill points  %d" % Game.data.points
	if Game.data.notoriety > 0:
		info += "     Notoriety  %d  (guards are warier" % Game.data.notoriety + (", one more on the fence)" if Game.data.notoriety >= 4 else ")")
	_text(v, info, 15, Color(1, 1, 1, 0.7))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 28)
	v.add_child(row)
	for tree in ["ghost", "brawler", "operator"]:
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 8)
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(col)
		_text(col, tree.capitalize(), 18, Color(1, 1, 1), 700)
		for p in Game.PERKS[tree]:
			var owned := Game.has_perk(p[0])
			var b := _button(col, ("✓  " if owned else "") + p[1], func(): _buy(p[0]))
			b.size_flags_horizontal = Control.SIZE_FILL
			b.disabled = owned or Game.data.points <= 0
			_text(col, p[2], 13, Color(1, 1, 1, 0.55))
	var gap := Control.new()
	gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(gap)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	v.add_child(h)
	_button(h, "Start the job", start_mission, true)
	_button(h, "Reset progress", func(): Game.reset_save(); _show_prep())


func _buy(p: String) -> void:
	Game.buy(p)
	_show_prep()


func _toggle_pause() -> void:
	if get_tree().paused:
		get_tree().paused = false
		_clear_menu()
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		return
	get_tree().paused = true
	var v := _base_menu(0.6)
	_text(v, "Paused", 34, Color(1, 1, 1), 700)
	_button(v, "Resume", _toggle_pause, true)
	if mode == "brawl":
		_button(v, "Restart the brawl", _restart)
		_button(v, "Back to the title", _to_title)
		return
	_button(v, "Restart the job", _restart)
	_button(v, "Skills", func(): get_tree().paused = false; skip_title = true; get_tree().reload_current_scene())


func _restart() -> void:
	get_tree().paused = false
	Engine.time_scale = 1.0
	skip_title = true
	get_tree().reload_current_scene()


func _finish(won: bool, rating: String, pts: int) -> void:
	Engine.time_scale = 1.0
	var v := _base_menu(0.72)
	if won:
		_text(v, rating, 56, Color(1, 1, 1), 800)
		var s := player.stats
		var lines := "Time  %d:%02d\nTakedowns  %d     Knocked out  %d     Killed  %d\nTimes spotted  %d     Shots  %d" % [
			int(t_mission) / 60, int(t_mission) % 60, s.takedowns, s.ko, s.kills, s.spotted, s.shots]
		_text(v, lines, 17, Color(1, 1, 1, 0.8))
		_text(v, "+%d skill point%s" % [pts, "" if pts == 1 else "s"], 17, Color(1, 1, 1, 0.95), 600)
		if s.kills > 0:
			_text(v, "Every body raises your notoriety. Guards on the next job will be warier.", 14, Color(1, 1, 1, 0.55))
	else:
		_text(v, "You went down", 48, Color(1, 1, 1), 800)
		_text(v, "Stay in the dark, crouch past lit gaps, and take guards from behind.", 16, Color(1, 1, 1, 0.7))
	_button(v, "Next job" if won else "Try again", _restart, true)
