extends Node3D
## The test baseplate: a title with one button, then the plate with the ronin on it. Number
## keys spawn enemies to fight (1 swordsman, 2 spearman, 3 samurai, 4 archer), 0 clears the
## plate, R heals. Falling is not the end here: after a moment you get back up.

const KEYS := {"spawn1": "swordsman", "spawn2": "spearman", "spawn3": "samurai", "spawn4": "archer"}
## A spawn lands this far from the player, on the plate, and this far from anyone else.
const SPAWN_NEAR := 9.0
const SPAWN_FAR := 12.0
const SPAWN_GAP := 1.5
const BACK_UP := 2.0         # seconds on the ground before you get back up

var level: Level
var player: Player
var hud: Hud
var ui: CanvasLayer
var menu: Control
var font: Font
var playing := false
var title_cam: Camera3D
## Phone controls: on when the screen takes touches (or the first touch comes in).
var touch_on := false
var touch: TouchControls
var _orbit := 0.0
var _spawned := 0


func _ready() -> void:
	font = load("res://assets/fonts/Inter.ttf")
	Guard.max_attackers = 2
	touch_on = touch_on or DisplayServer.is_touchscreen_available()
	if OS.has_feature("web"):
		# the browser's canvas is in device pixels: draw text and buttons at their real size
		get_window().content_scale_factor = clampf(DisplayServer.screen_get_scale(), 1.0, 4.0)
	get_viewport().size_changed.connect(_fit_3d)
	_fit_3d()
	if OS.has_feature("web"):
		# reported four times a second, paused or not
		var t := Timer.new()
		t.wait_time = 0.25
		t.process_mode = Node.PROCESS_MODE_ALWAYS
		t.timeout.connect(_web_state)
		add_child(t)
		t.start()
	level = Level.new()
	add_child(level)
	ui = CanvasLayer.new()
	add_child(ui)
	title_cam = Camera3D.new()
	title_cam.fov = 55
	add_child(title_cam)
	title_cam.current = true
	if Game.test_mode:
		return
	_show_title()


func _process(delta: float) -> void:
	if not playing and title_cam and title_cam.current:
		_orbit += delta * 0.05
		var at := Vector3(sin(_orbit) * 15.0, 6.0, cos(_orbit) * 15.0)
		title_cam.look_at_from_position(at, Vector3(0, 0.8, 0))


## The plate with the player on it.
func start() -> void:
	_clear_menu()
	player = Player.new()
	player.main = self
	player.position = level.player_start
	add_child(player)
	player.setup(level)
	player.cam_yaw = level.player_start_yaw
	player.rotation.y = level.player_start_yaw
	player.cam.current = true
	hud = Hud.new()
	hud.player = player
	hud.main = self
	ui.add_child(hud)
	if touch_on:
		_add_touch()
	playing = true
	if Game.test_mode:
		return
	if touch_on:
		hud.toast("Left thumb moves  ·  drag to look  ·  tap Cut, hold it for a heavy cut", 7.0)
	else:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		hud.toast("LMB cut, hold for a heavy cut  ·  RMB parry, hold to block  ·  Space dodge  ·  Q knife  ·  F finish", 7.0)


func _add_touch() -> void:
	if touch:
		return
	touch = TouchControls.new()
	touch.player = player
	touch.main = self
	ui.add_child(touch)
	hud.touch = true
	# a touch is only a touch while playing: not also a mouse click that cuts
	Input.emulate_mouse_from_touch = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


## On a phone the 3D draws at about 760 lines on the short side and is scaled up: a phone's
## full pixel count is more than its GPU can keep smooth. Text and buttons stay sharp.
func _fit_3d() -> void:
	if not touch_on:
		return
	var ws := get_window().size
	get_viewport().scaling_3d_scale = clampf(760.0 / maxf(minf(ws.x, ws.y), 1.0), 0.5, 1.0)


func _input(e: InputEvent) -> void:
	if e is InputEventScreenTouch and e.pressed and not touch_on:
		touch_on = true
		_fit_3d()
		if playing:
			_add_touch()


func _unhandled_input(e: InputEvent) -> void:
	if not playing:
		return
	if e.is_action_pressed("pause"):
		_toggle_pause()
		return
	if get_tree().paused:
		return
	for a in KEYS:
		if e.is_action_pressed(a):
			spawn(KEYS[a])
			return
	if e.is_action_pressed("spawn0"):
		clear()
		return
	if e.is_action_pressed("heal"):
		heal()
		return
	if e is InputEventMouseButton and e.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and playing and not get_tree().paused:
		_toggle_pause()


# ---------------------------------------------------------------- the plate

## An enemy of this kind, at a point or (by default) 9-12 m from the player, on the plate and
## clear of everyone else.
func spawn(kind: String, at := Vector3.INF) -> Guard:
	var pos := at if at != Vector3.INF else _spawn_spot()
	var g := Guard.new()
	_spawned += 1
	g.name = "%s_%d" % [kind.capitalize(), _spawned]
	g.position = Vector3(pos.x, 0.0, pos.z)
	add_child(g)
	g.setup_enemy(level, player, kind)
	var to := player.global_position - g.global_position
	g.rotation.y = atan2(-to.x, -to.z)
	return g


func _spawn_spot() -> Vector3:
	var lim := Level.ARENA_R - 1.0
	var best := Vector3.INF
	var best_gap := -1.0
	for i in 80:
		var ang := randf() * TAU
		var c := player.global_position + Vector3(sin(ang), 0, cos(ang)) * randf_range(SPAWN_NEAR, SPAWN_FAR)
		if absf(c.x) > lim or absf(c.z) > lim:
			continue
		var gap := 99.0
		for f in get_tree().get_nodes_in_group("fighters"):
			if f == player or f.is_queued_for_deletion():
				continue
			gap = minf(gap, Vector2(f.global_position.x - c.x, f.global_position.z - c.z).length())
		if gap >= SPAWN_GAP:
			return Vector3(c.x, 0, c.z)
		if gap > best_gap:
			best_gap = gap
			best = c
	if best == Vector3.INF:
		# nowhere on the plate at that range (the player is in a corner): the far side then
		best = Vector3(clampf(-player.global_position.x, -lim, lim), 0, clampf(-player.global_position.z, -lim, lim))
	return Vector3(best.x, 0, best.z)


## 0: every enemy, arrow, knife, dropped sword and drop of blood goes, and any lock ends.
func clear() -> void:
	if player:
		player.abort_lock()
	for g in get_tree().get_nodes_in_group("guards"):
		g.remove_from_group("guards")
		g.remove_from_group("fighters")
		g.queue_free()
	for n in get_children():
		if n.name.begins_with("Dropped"):
			n.queue_free()
	Projectile.clear_all(self)
	Fx.clear_marks()


## R: full health and guard.
func heal() -> void:
	if player == null or player.dead:
		return
	player.hp = player.max_hp
	player.guard = player.max_guard
	player.changed.emit()


func player_died() -> void:
	if hud:
		hud.big("You fell")
	get_tree().create_timer(BACK_UP, false).timeout.connect(_back_up)


func _back_up() -> void:
	if player == null or not player.dead:
		return
	player.get_up()
	if hud:
		hud.big("")


func flash(a: float) -> void:
	if hud:
		hud.flash(a)


func hurt_flash(a: float, _from: Vector3) -> void:
	if hud:
		hud.hurt(a)


## For the saved browser playtest (tests/web_phone.js): what the game is doing, and where
## its buttons are in page points, as window.qh.
func _web_state() -> void:
	var st := {"playing": playing, "paused": get_tree().paused, "touch": touch != null and touch.visible,
		"mouse_from_touch": Input.emulate_mouse_from_touch, "screen": [get_viewport().get_visible_rect().size.x, get_viewport().get_visible_rect().size.y],
		"scale3d": get_viewport().scaling_3d_scale, "buttons": {}}
	if menu and is_instance_valid(menu):
		for b in menu.find_children("*", "Button", true, false):
			var r: Rect2 = b.get_global_rect()
			st.buttons[b.text] = [r.position.x, r.position.y, r.size.x, r.size.y]
	if player:
		st["pos"] = [player.global_position.x, player.global_position.z]
		st["yaw"] = player.cam_yaw
		st["act"] = player.act.get("kind", "")
		st["drawn"] = player.drawn
		st["guards"] = get_tree().get_nodes_in_group("guards").size()
		st["hp"] = player.hp
	if touch and touch.visible:
		var lay := touch.layout(get_viewport().get_visible_rect().size)
		for n in lay:
			if n == "stick_zone" or n == "stick" or touch.shown(n):
				var r: Rect2 = lay[n]
				st.buttons[n] = [r.position.x, r.position.y, r.size.x, r.size.y]
	JavaScriptBridge.eval("window.qh = " + JSON.stringify(st) + ";")


# ---------------------------------------------------------------- menus

func _clear_menu() -> void:
	if menu:
		menu.queue_free()
		menu = null


func _base_menu(dim := 0.55) -> VBoxContainer:
	_clear_menu()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	# menu buttons take taps; the touch controls hide (and let go of everything)
	Input.emulate_mouse_from_touch = true
	if touch:
		touch.visible = false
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
	_text(v, "A ronin and a sword. For now, a bare plate to test the fighting on: spawn enemies and fight them.", 17, Color(1, 1, 1, 0.75))
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 10)
	v.add_child(gap)
	_button(v, "Baseplate", start, true)
	var help := "WASD move · Shift sprint · LMB cut, hold for heavy · RMB parry, hold to block · Space dodge · Q knife · F finish · 1-4 spawn · 0 clear · R heal · P pause"
	if touch_on:
		help = "Left thumb moves, push past the ring to sprint · drag to look · Cut, Block, Dodge, Knife bottom right · Spawn top right · best played sideways"
	var keys := _text(v, help, 13, Color(1, 1, 1, 0.5))
	keys.custom_minimum_size = Vector2(0, 40)


func _toggle_pause() -> void:
	if get_tree().paused:
		get_tree().paused = false
		_clear_menu()
		if touch:
			Input.emulate_mouse_from_touch = false
			touch.visible = true
		else:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		return
	get_tree().paused = true
	var v := _base_menu(0.6)
	_text(v, "Paused", 34, Color(1, 1, 1), 700)
	_button(v, "Resume", _toggle_pause, true)
	_button(v, "Clear the plate", func(): clear(); _toggle_pause())
	_button(v, "Back to the title", _to_title)


func _to_title() -> void:
	get_tree().paused = false
	Engine.time_scale = 1.0
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Input.emulate_mouse_from_touch = true
	get_tree().reload_current_scene()
