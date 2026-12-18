class_name Hud
extends Control
## The baseplate HUD, kept small and quiet: thin health and guard lines and the knives
## bottom left; a thin guard line over the enemy you're fighting once it has been touched;
## the white bolt over anyone about to strike (two for a blow that can't be blocked); the
## blade-lock meter; a dim line of spawn keys bottom right.

const HELP := "1 swordsman   2 spearman   3 samurai   4 archer   ·   0 clear   ·   R heal"
const LINE_W := 200.0
const ENEMY_W := 64.0
const LOCK_Y := 0.8          # the lock meter's height on screen, below the fighters

var player: Player
var main: Node
var font: Font
var prompt_label: Label
var toast_label: Label
var big_label: Label
var lock_label: Label
var help_label: Label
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
	prompt_label = _label(17, Color(1, 1, 1, 0.95))
	prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast_label = _label(15, Color(1, 1, 1, 0.9))
	toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	big_label = _label(44, Color(1, 1, 1, 0.95))
	big_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lock_label = _label(15, Color(1, 1, 1, 0.9))
	lock_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lock_label.text = "Spam left click"
	lock_label.visible = false
	help_label = _label(12, Color(1, 1, 1, 0.4))
	help_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	help_label.text = HELP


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


## The big centred line ("You fell"); "" hides it.
func big(t: String) -> void:
	big_label.text = t


func big_text() -> String:
	return big_label.text


func lock_shown() -> bool:
	return lock_label.visible


func _process(delta: float) -> void:
	if player == null:
		return
	var vs := get_viewport_rect().size
	_hurt = maxf(0.0, _hurt - delta * 0.8)
	var low := 0.0
	if player.hp < player.max_hp * 0.35 and not player.dead:
		low = 0.25 + 0.1 * sin(Time.get_ticks_msec() / 220.0)
	(hurt_rect.material as ShaderMaterial).set_shader_parameter("amount", maxf(_hurt, low))
	_flash = maxf(0.0, _flash - delta * 2.5)
	flash_rect.color.a = _flash
	prompt_label.text = player.prompt
	prompt_label.position = Vector2(vs.x / 2 - 200, vs.y - 120)
	prompt_label.size = Vector2(400, 30)
	_toast_t -= delta
	toast_label.visible = _toast_t > 0.0
	toast_label.position = Vector2(vs.x / 2 - 420, vs.y * 0.2)
	toast_label.size = Vector2(840, 30)
	big_label.position = Vector2(vs.x / 2 - 300, vs.y * 0.36)
	big_label.size = Vector2(600, 60)
	lock_label.visible = not player.lock.is_empty()
	lock_label.position = Vector2(vs.x / 2 - 150, vs.y * LOCK_Y - 30)
	lock_label.size = Vector2(300, 24)
	help_label.position = Vector2(vs.x - 628, vs.y - 40)
	help_label.size = Vector2(600, 20)
	queue_redraw()


func _draw() -> void:
	if player == null:
		return
	var vs := get_viewport_rect().size
	var c := vs / 2
	# health, guard and knives, bottom left
	var x := 28.0
	var y := vs.y - 52.0
	draw_rect(Rect2(x, y, LINE_W, 4), Color(1, 1, 1, 0.18))
	var hc := Color(1, 1, 1, 0.92) if player.hp > player.max_hp * 0.35 else Color(0.95, 0.3, 0.25)
	draw_rect(Rect2(x, y, LINE_W * clampf(player.hp / player.max_hp, 0, 1), 4), hc)
	draw_rect(Rect2(x, y + 9, LINE_W, 2), Color(1, 1, 1, 0.1))
	var broken: bool = player.broken_t > 0.0
	var ga := 0.25 + 0.2 * sin(Time.get_ticks_msec() / 60.0) if broken else 0.55
	draw_rect(Rect2(x, y + 9, LINE_W * clampf(player.guard / player.max_guard, 0, 1), 2), Color(1, 1, 1, ga))
	for i in Player.KNIVES:
		var on: bool = i < player.knives
		draw_rect(Rect2(x + LINE_W + 16 + i * 7, y - 2, 2, 12), Color(1, 1, 1, 0.85 if on else 0.15))
	# a faint dot where a knife goes with nobody to aim at
	if not player.dead:
		draw_circle(c, 2.0, Color(1, 1, 1, 0.3))
	var cam := player.cam
	for g in get_tree().get_nodes_in_group("guards"):
		if not (g is Guard) or g.dead:
			continue
		var top: Vector3 = g.head_pos() + Vector3(0, 0.38, 0)
		if cam.is_position_behind(top):
			continue
		var sp := cam.unproject_position(top)
		# the bolt: a blow is coming; two of them: one that can't be blocked
		var w: int = g.warn()
		if w == 1:
			_bolt(sp, 11.0)
		elif w == 2:
			_bolt(sp + Vector2(-7, 0), 11.0)
			_bolt(sp + Vector2(7, 0), 11.0)
		# the guard of the one you're fighting, once it has been touched
		if g == player.lock_target and (g.guard < g.max_guard or g.hp < g.max_hp or g.armour < g.max_armour):
			var ly := sp.y + 18.0
			draw_rect(Rect2(sp.x - ENEMY_W / 2, ly, ENEMY_W, 2), Color(1, 1, 1, 0.15))
			var ea := 0.9 if g.broken_t <= 0.0 else 0.35
			draw_rect(Rect2(sp.x - ENEMY_W / 2, ly, ENEMY_W * clampf(g.guard / g.max_guard, 0, 1), 2), Color(1, 1, 1, ea))
	# the blade lock: push the marker to the right end
	if not player.lock.is_empty():
		var mw := 280.0
		var my := vs.y * LOCK_Y
		var k: float = clampf(player.lock.meter, 0, 1)
		draw_rect(Rect2(c.x - mw / 2, my, mw, 4), Color(1, 1, 1, 0.18))
		draw_rect(Rect2(c.x - mw / 2, my, mw * k, 4), Color(1, 1, 1, 0.92))
		draw_rect(Rect2(c.x - 1, my - 4, 2, 12), Color(1, 1, 1, 0.5))


## The warning: a small lightning bolt, white with a dark edge so it reads on any background.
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
