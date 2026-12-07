class_name Hud
extends Control
## In-game HUD: kept small and quiet. Health, ammo, objective, prompt, crosshair,
## detection arcs around the crosshair, objective marker, hurt and flash overlays.

var player: Player
var main: Node
var font: Font
var obj_label: Label
var prompt_label: Label
var ammo_label: Label
var weapon_label: Label
var toast_label: Label
var hurt_rect: ColorRect
var flash_rect: ColorRect
var _hurt := 0.0
var _flash := 0.0
var _toast_t := 0.0


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	font = load("res://assets/fonts/Inter.ttf")
	hurt_rect = ColorRect.new()
	hurt_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	hurt_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = """
shader_type canvas_item;
uniform float amount = 0.0;
uniform vec4 tint : source_color = vec4(0.55, 0.0, 0.0, 1.0);
void fragment() {
	vec2 d = UV - 0.5;
	float v = smoothstep(0.25, 0.75, length(d) * 1.25);
	COLOR = vec4(tint.rgb, v * amount);
}
"""
	var m := ShaderMaterial.new()
	m.shader = sh
	hurt_rect.material = m
	add_child(hurt_rect)
	flash_rect = ColorRect.new()
	flash_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	flash_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	flash_rect.color = Color(1, 1, 1, 0)
	add_child(flash_rect)
	obj_label = _label(15, Color(1, 1, 1, 0.92))
	obj_label.position = Vector2(28, 24)
	prompt_label = _label(17, Color(1, 1, 1, 0.95))
	prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	weapon_label = _label(13, Color(1, 1, 1, 0.6))
	weapon_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	ammo_label = _label(26, Color(1, 1, 1, 0.95))
	ammo_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	toast_label = _label(15, Color(1, 1, 1, 0.9))
	toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER


func _label(size: int, c: Color) -> Label:
	var l := Label.new()
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", c)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.6))
	l.add_theme_constant_override("shadow_offset_x", 0)
	l.add_theme_constant_override("shadow_offset_y", 1)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(l)
	return l


func hurt(a: float) -> void:
	_hurt = clampf(_hurt + a, 0, 0.9)


func flash(a: float) -> void:
	_flash = a


func toast(t: String, secs := 3.0) -> void:
	toast_label.text = t
	_toast_t = secs


func _process(delta: float) -> void:
	if player == null:
		return
	var vs := get_viewport_rect().size
	_hurt = maxf(0.0, _hurt - delta * 0.8)
	var low := 0.0
	if player.hp < player.max_hp * 0.35:
		low = 0.25 + 0.1 * sin(Time.get_ticks_msec() / 220.0)
	(hurt_rect.material as ShaderMaterial).set_shader_parameter("amount", maxf(_hurt, low))
	_flash = maxf(0.0, _flash - delta * 2.5)
	flash_rect.color.a = _flash
	obj_label.text = main.objective_text()
	prompt_label.text = player.prompt
	prompt_label.position = Vector2(vs.x / 2 - 200, vs.y - 120)
	prompt_label.size = Vector2(400, 30)
	_toast_t -= delta
	toast_label.visible = _toast_t > 0.0
	toast_label.position = Vector2(vs.x / 2 - 300, vs.y * 0.22)
	toast_label.size = Vector2(600, 30)
	if player.no_guns:
		weapon_label.text = "Fists"
		ammo_label.text = ""
	elif player.weapon == "pistol":
		weapon_label.text = "Pistol  ·  %s" % ("suppressor %d" % player.suppressor if player.suppressor > 0 else "suppressor worn out")
		ammo_label.text = "%d  /  %d" % [player.mag, player.reserve] if player.reloading <= 0.0 else "Reloading"
	else:
		weapon_label.text = "Fists  ·  2 pistol"
		ammo_label.text = ""
	weapon_label.position = Vector2(vs.x - 328, vs.y - 92)
	weapon_label.size = Vector2(300, 20)
	ammo_label.position = Vector2(vs.x - 328, vs.y - 68)
	ammo_label.size = Vector2(300, 36)
	queue_redraw()


func _draw() -> void:
	if player == null:
		return
	var vs := get_viewport_rect().size
	var c := vs / 2
	# health and stamina, bottom left
	var x := 28.0
	var y := vs.y - 52.0
	draw_rect(Rect2(x, y, 200, 4), Color(1, 1, 1, 0.18))
	var hc := Color(1, 1, 1, 0.92) if player.hp > player.max_hp * 0.35 else Color(0.95, 0.3, 0.25)
	draw_rect(Rect2(x, y, 200 * player.hp / player.max_hp, 4), hc)
	draw_rect(Rect2(x, y + 9, 200, 2), Color(1, 1, 1, 0.1))
	draw_rect(Rect2(x, y + 9, 200 * player.stamina / 100.0, 2), Color(1, 1, 1, 0.45))
	# how visible you are: a small light meter (not in the arena, where nobody is hiding)
	var vis := player.visibility
	if not player.arena:
		draw_string(font, Vector2(x, y - 14), "Hidden" if vis < 0.3 else ("Exposed" if vis > 0.6 else "Dim light"), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(1, 1, 1, 0.6))
		for i in 10:
			var on := float(i) / 10.0 < vis
			draw_rect(Rect2(x + 90 + i * 11, y - 23, 8, 8), Color(1, 1, 1, 0.85 if on else 0.14))
	# combo count, right of centre
	if player.combo_hits >= 2:
		var cy := vs.y * 0.42
		draw_string(font, Vector2(vs.x - 160, cy), "%d" % player.combo_hits, HORIZONTAL_ALIGNMENT_RIGHT, 110, 34, Color(1, 1, 1, 0.95))
		draw_string(font, Vector2(vs.x - 160, cy + 20), "hits", HORIZONTAL_ALIGNMENT_RIGHT, 110, 13, Color(1, 1, 1, 0.6))
		var k := clampf(player.combo_clock / 2.5, 0.0, 1.0)
		draw_rect(Rect2(vs.x - 110, cy + 28, 60, 2), Color(1, 1, 1, 0.15))
		draw_rect(Rect2(vs.x - 110, cy + 28, 60 * k, 2), Color(1, 1, 1, 0.7))
	# crosshair
	if player.weapon == "pistol" and not player.is_down:
		var gap := 5.0 + (player.spread * 260.0) + (0.0 if player.aiming else 10.0)
		var col := Color(1, 1, 1, 0.9 if player.aiming else 0.55)
		for d in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
			draw_line(c + d * gap, c + d * (gap + 7), col, 1.5)
		draw_circle(c, 1.3, col)
	elif not player.is_down:
		draw_circle(c, 2.0, Color(1, 1, 1, 0.35))
	var cam := player.cam
	# a white bolt over anyone winding up a swing you can counter
	for g in get_tree().get_nodes_in_group("guards"):
		if not g.counterable():
			continue
		var hp3: Vector3 = g.head_pos() + Vector3(0, 0.38, 0)
		if cam.is_position_behind(hp3):
			continue
		_bolt(cam.unproject_position(hp3), 11.0)
	# detection arcs around the centre, pointing at each guard who is noticing you
	for g in get_tree().get_nodes_in_group("guards"):
		if g.is_down or g.brawl or (g.meter < 0.03 and g.state != Guard.ALERT):
			continue
		var to: Vector3 = g.global_position - player.global_position
		var local := cam.global_transform.basis.inverse() * to
		var ang := atan2(local.x, -local.z)
		var m: float = 1.0 if g.state == Guard.ALERT else g.meter
		var colr := Color(1, 1, 1, 0.35 + 0.5 * m)
		if g.state == Guard.ALERT:
			colr = Color(1.0, 0.28, 0.22, 0.95)
		elif m > 0.6 or g.state == Guard.SEARCH:
			colr = Color(1.0, 0.72, 0.3, 0.9)
		var r := 74.0
		var w := 0.32
		var a0 := ang - PI / 2 - w / 2
		draw_arc(c, r, a0, a0 + w, 12, Color(1, 1, 1, 0.12), 3.0)
		draw_arc(c, r, a0, a0 + w * clampf(m, 0.05, 1.0), 12, colr, 3.0)
	# objective marker
	var target: Vector3 = main.objective_world()
	if target != Vector3.ZERO and not cam.is_position_behind(target):
		var sp := cam.unproject_position(target)
		sp.x = clampf(sp.x, 40, vs.x - 40)
		sp.y = clampf(sp.y, 40, vs.y - 40)
		var dist := int(player.global_position.distance_to(target))
		var pts := PackedVector2Array([sp + Vector2(0, -7), sp + Vector2(7, 0), sp + Vector2(0, 7), sp + Vector2(-7, 0)])
		draw_polyline(pts + PackedVector2Array([pts[0]]), Color(1, 1, 1, 0.85), 1.5)
		draw_string(font, sp + Vector2(-30, 24), "%d m" % dist, HORIZONTAL_ALIGNMENT_CENTER, 60, 12, Color(1, 1, 1, 0.7))


## The counter cue: a small lightning bolt, white with a dark edge so it reads on any background.
func _bolt(at: Vector2, size: float) -> void:
	var shape := [Vector2(-0.15, -1.0), Vector2(0.55, -1.0), Vector2(0.12, -0.12), Vector2(0.6, -0.12),
		Vector2(-0.4, 1.15), Vector2(-0.05, 0.18), Vector2(-0.55, 0.18)]
	var pts := PackedVector2Array()
	for v in shape:
		pts.append(at + v * size)
	var edge := pts.duplicate()
	edge.append(pts[0])
	draw_polyline(edge, Color(0, 0, 0, 0.55), 3.0, true)
	draw_colored_polygon(pts, Color(1, 1, 1, 0.97))
