class_name TouchControls
extends Control
## Phone controls. Left thumb: a stick that appears where the thumb lands anywhere in the left
## part of the screen; pushed past its ring it sprints. A drag anywhere else looks around.
## Right thumb: round buttons bottom right (Cut, Block, Dodge, Knife, Crouch, and Finish only
## when there is someone to finish). Spawn and pause top right; Spawn opens a row of enemies.
## Every button presses the same action as its key, so the player reads a touch as it reads
## the keyboard: tap Cut for a light cut, hold it for a heavy one, and so on.
## A finger belongs to what it first touched until it lifts.

const ROUND := ["cut", "block", "dodge", "knife", "crouch", "finish"]
const LABEL := {"cut": "Cut", "block": "Block", "dodge": "Dodge", "knife": "Knife", "crouch": "Crouch",
	"finish": "Finish", "spawn": "Spawn", "sp_swordsman": "Swordsman", "sp_spearman": "Spearman",
	"sp_samurai": "Samurai", "sp_archer": "Archer", "sp_clear": "Clear", "sp_heal": "Heal"}
const ACTION := {"cut": "fire", "block": "aim", "dodge": "jump", "knife": "knife", "crouch": "crouch", "finish": "finish"}
const SPAWNS := ["sp_swordsman", "sp_spearman", "sp_samurai", "sp_archer", "sp_clear", "sp_heal"]
## Everything a finger here can hold down.
const HELD := ["fwd", "back", "left", "right", "sprint", "fire", "aim", "jump", "knife", "finish", "crouch"]
const MIN_TAP := 44.0          # the smallest a button may be, in points (Apple's guide)
const SPRINT_PAST := 1.35      # the stick pushed this far past its ring sprints
const LOOK := 2.6              # radians turned by a drag the height of the screen
const HOLD_FRAMES := 2         # a tap holds its action down at least this many physics frames
const HIT_SLACK := 1.12        # a round button takes touches a little outside its ring

var player: Node
var main: Node
var font: Font
var spawn_open := false
var sprinting := false
var _fingers := {}             # touch index -> {"on": "stick" | "look" | a button name}
var _base := Vector2.INF       # the stick's base while a thumb holds it
var _thumb := Vector2.ZERO
var _down_at := {}             # action -> the physics frame it went down
var _late: Array[String] = []  # released too soon: let go once HOLD_FRAMES have passed


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	font = load("res://assets/fonts/Inter.ttf")


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and not is_visible_in_tree():
		release_all()


# ---------------------------------------------------------------- where things go

## Every button's rectangle for a screen of this size (round buttons: the square round the
## ring), plus "stick" (the stick at rest) and "stick_zone" (where a touch becomes the stick).
## open: lay out the spawn row too.
func layout(vs: Vector2, open := spawn_open) -> Dictionary:
	# sized by the short side: the same size held sideways or upright
	var u := minf(vs.x, vs.y) / 100.0
	var m := maxf(3.0 * u, 10.0)
	var gap := maxf(1.6 * u, 6.0)
	var out := {}
	# the thumb cluster round Cut, bottom right
	var cut_r := maxf(13.5 * u, 40.0)
	var cut := Vector2(vs.x - m - cut_r, vs.y - m - cut_r)
	out["cut"] = _sq(cut, cut_r)
	var rings := {"block": [maxf(9.5 * u, 24.0), 190.0, 1], "dodge": [maxf(9.0 * u, 24.0), 140.0, 1],
		"knife": [maxf(8.5 * u, 24.0), 90.0, 1], "crouch": [maxf(7.0 * u, 24.0), 180.0, 2],
		"finish": [maxf(10.0 * u, 24.0), 113.0, 2]}
	for n in rings:
		var r: float = rings[n][0]
		var ang := deg_to_rad(rings[n][1])
		var d := cut_r + gap + r
		if rings[n][2] == 2:
			# the second ring sits outside the first: past Block, or past Dodge and Knife
			var inner: float = rings["block"][0] if n == "crouch" else maxf(rings["dodge"][0], rings["knife"][0])
			d = cut_r + gap + inner * 2.0 + gap + r
		out[n] = _sq(cut + Vector2(cos(ang), -sin(ang)) * d, r)
	# pause and Spawn, top right
	var th := maxf(12.5 * u, MIN_TAP)
	var pause := Rect2(vs.x - m - th, m, th, th)
	out["pause"] = pause
	var fs := _font_size(vs)
	var sw := maxf(font.get_string_size(LABEL["spawn"], HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 2.0 * th * 0.4, th * 1.8)
	out["spawn"] = Rect2(pause.position.x - gap - sw, m, sw, th)
	if open:
		# a row under the top buttons, against the right edge, reading in key order (1-4, 0,
		# R); it wraps onto a second row if the screen is narrow
		var rows := [[]]
		var widths := {}
		var row_w := 0.0
		for n in SPAWNS:
			var w := maxf(font.get_string_size(LABEL[n], HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + th * 0.6, th)
			widths[n] = w
			if not rows.back().is_empty() and row_w + gap + w > vs.x - 2.0 * m:
				rows.append([])
				row_w = 0.0
			row_w += (gap if not rows.back().is_empty() else 0.0) + w
			rows.back().append(n)
		var y := m + th + gap
		for row in rows:
			var total: float = gap * (row.size() - 1)
			for n in row:
				total += widths[n]
			var x: float = vs.x - m - total
			for n in row:
				out[n] = Rect2(x, y, widths[n], th)
				x += widths[n] + gap
			y += th + gap
	# the stick: at rest bottom left; a touch anywhere in the zone puts it there
	var sr := stick_radius(vs)
	var top := m + th + gap
	out["stick"] = _sq(Vector2(m + sr + 4.0 * u, vs.y - m - sr - 4.0 * u), sr)
	out["stick_zone"] = Rect2(0, top, vs.x * 0.42, vs.y - top)
	return out


func stick_radius(vs: Vector2) -> float:
	return maxf(11.0 * minf(vs.x, vs.y) / 100.0, 36.0)


func rect(name: String) -> Rect2:
	return layout(get_viewport_rect().size).get(name, Rect2())


## Whether a button is on screen now.
func shown(name: String) -> bool:
	if name == "finish":
		return player != null and not player.dead and player.can_finish()
	if name in SPAWNS:
		return spawn_open
	return true


## Whether two laid-out things overlap: round ones as circles, the rest as rectangles.
func overlaps(a: Rect2, b: Rect2, na: String, nb: String) -> bool:
	var ra := na in ROUND or na == "stick"
	var rb := nb in ROUND or nb == "stick"
	if ra and rb:
		return a.get_center().distance_to(b.get_center()) < a.size.x / 2 + b.size.x / 2
	if ra or rb:
		var c := a.get_center() if ra else b.get_center()
		var r := (a.size.x if ra else b.size.x) / 2
		var box := b if ra else a
		var near := Vector2(clampf(c.x, box.position.x, box.end.x), clampf(c.y, box.position.y, box.end.y))
		return c.distance_to(near) < r
	return a.intersects(b)


## What to say on screen for this shape of screen: held upright, turn it sideways.
func hint(vs: Vector2) -> String:
	return "Turn your phone sideways" if vs.y > vs.x else ""


func _sq(c: Vector2, r: float) -> Rect2:
	return Rect2(c - Vector2(r, r), Vector2(r, r) * 2.0)


func _font_size(vs: Vector2) -> int:
	return int(clampf(minf(vs.x, vs.y) * 0.04, 13.0, 20.0))


## The button under a point, or "" (the nearest, when slack lets two take it).
func _button_at(at: Vector2) -> String:
	var lay := layout(get_viewport_rect().size)
	var best := ""
	var bd := INF
	for n in lay:
		if n == "stick" or n == "stick_zone" or not shown(n):
			continue
		var r: Rect2 = lay[n]
		var d := at.distance_to(r.get_center())
		var hit := d <= r.size.x / 2 * HIT_SLACK if n in ROUND else r.grow(4.0).has_point(at)
		if hit and d < bd:
			bd = d
			best = n
	return best


# ---------------------------------------------------------------- fingers

func _input(e: InputEvent) -> void:
	if not is_visible_in_tree() or get_tree().paused:
		return
	if e is InputEventScreenTouch:
		if e.pressed:
			_finger_down(e.index, e.position)
		else:
			_finger_up(e.index)
		get_viewport().set_input_as_handled()
	elif e is InputEventScreenDrag:
		_finger_moved(e.index, e.position, e.relative)
		get_viewport().set_input_as_handled()


func _finger_down(i: int, at: Vector2) -> void:
	if _fingers.has(i):
		_finger_up(i)
	var vs := get_viewport_rect().size
	var b := _button_at(at)
	if b != "":
		_fingers[i] = {"on": b}
		_button(b)
	elif layout(vs)["stick_zone"].has_point(at) and _base == Vector2.INF:
		_fingers[i] = {"on": "stick"}
		_base = at
		_thumb = at
		_stick()
	else:
		_fingers[i] = {"on": "look"}
	queue_redraw()


func _finger_moved(i: int, at: Vector2, rel: Vector2) -> void:
	if not _fingers.has(i):
		return
	match _fingers[i].on:
		"stick":
			_thumb = at
			_stick()
		"look":
			var vs := get_viewport_rect().size
			var h := minf(vs.x, vs.y)
			if player:
				player.turn(rel.x * LOOK / h, rel.y * LOOK * 0.8 / h)
	queue_redraw()


func _finger_up(i: int) -> void:
	if not _fingers.has(i):
		return
	var on: String = _fingers[i].on
	_fingers.erase(i)
	if on == "stick":
		_base = Vector2.INF
		_stick()
	elif ACTION.has(on):
		_let_go(ACTION[on])
	queue_redraw()


func _button(b: String) -> void:
	if ACTION.has(b):
		_press(ACTION[b])
		return
	match b:
		"pause":
			if main:
				main._toggle_pause()
		"spawn":
			spawn_open = not spawn_open
		"sp_clear":
			if main:
				main.clear()
		"sp_heal":
			if main:
				main.heal()
		_:
			if main and b in SPAWNS:
				main.spawn(b.trim_prefix("sp_"))


## The stick's push as the four move actions (Input.get_vector takes off the dead zone), and
## sprint once it goes past the ring.
func _stick() -> void:
	var v := Vector2.ZERO
	sprinting = false
	if _base != Vector2.INF:
		var off := (_thumb - _base) / stick_radius(get_viewport_rect().size)
		sprinting = off.length() > SPRINT_PAST
		v = off.limit_length(1.0)
	_strength("right", maxf(v.x, 0.0))
	_strength("left", maxf(-v.x, 0.0))
	_strength("fwd", maxf(-v.y, 0.0))
	_strength("back", maxf(v.y, 0.0))
	if sprinting and not Input.is_action_pressed("sprint"):
		_press("sprint")
	elif not sprinting and Input.is_action_pressed("sprint"):
		_let_go("sprint")


func _strength(a: String, s: float) -> void:
	if s > 0.001:
		Input.action_press(a, s)
	elif Input.is_action_pressed(a):
		Input.action_release(a)


func _press(a: String) -> void:
	_late.erase(a)
	_down_at[a] = Engine.get_physics_frames()
	Input.action_press(a)


## Let go, but not before the player has seen it down: a tap inside one frame still counts.
func _let_go(a: String) -> void:
	if Engine.get_physics_frames() - int(_down_at.get(a, -99)) >= HOLD_FRAMES:
		Input.action_release(a)
	elif not a in _late:
		_late.append(a)


func _physics_process(_delta: float) -> void:
	for a in _late.duplicate():
		if Engine.get_physics_frames() - int(_down_at.get(a, -99)) >= HOLD_FRAMES:
			_late.erase(a)
			Input.action_release(a)
	queue_redraw()


## Every finger off and every action up: pausing, hiding, losing focus.
func release_all() -> void:
	_fingers.clear()
	_late.clear()
	_base = Vector2.INF
	sprinting = false
	for a in HELD:
		if Input.is_action_pressed(a):
			Input.action_release(a)
	queue_redraw()


# ---------------------------------------------------------------- drawing

func _draw() -> void:
	var vs := get_viewport_rect().size
	var lay := layout(vs)
	var fs := _font_size(vs)
	var held := {}
	for i in _fingers:
		held[_fingers[i].on] = true
	var locked: bool = player != null and not player.lock.is_empty()
	for n in ROUND:
		if not shown(n):
			continue
		var r: Rect2 = lay[n]
		var on: bool = held.has(n)
		var ring := 0.9 if on else 0.45
		if n == "cut":
			ring = 0.9 if on else 0.6
		if (n == "finish") or (n == "cut" and locked):
			ring = 0.65 + 0.3 * sin(Time.get_ticks_msec() / 90.0)
		_round(r, ring, on, LABEL[n], fs if n != "cut" else int(fs * 1.15))
	for n in ["pause", "spawn"] + (SPAWNS if spawn_open else []):
		var r: Rect2 = lay[n]
		var on: bool = held.has(n) or (n == "spawn" and spawn_open)
		draw_rect(r, Color(0, 0, 0, 0.32))
		draw_rect(r, Color(1, 1, 1, 0.8 if on else 0.4), false, 1.5)
		if n == "pause":
			var c := r.get_center()
			var bh := r.size.y * 0.36
			for dx in [-r.size.x * 0.1, r.size.x * 0.1]:
				draw_rect(Rect2(c.x + dx - 2.0, c.y - bh / 2, 4.0, bh), Color(1, 1, 1, 0.85))
		else:
			_text(r, LABEL[n], fs)
	# the stick: where the thumb is, or faint where it rests
	var sr := stick_radius(vs)
	if _base != Vector2.INF:
		draw_arc(_base, sr, 0, TAU, 48, Color(1, 1, 1, 0.45), 1.5, true)
		if sprinting:
			draw_arc(_base, sr * SPRINT_PAST, 0, TAU, 56, Color(1, 1, 1, 0.3), 1.5, true)
		var k := _base + (_thumb - _base).limit_length(sr)
		draw_circle(k, sr * 0.42, Color(1, 1, 1, 0.55))
	else:
		var rest: Vector2 = lay["stick"].get_center()
		draw_arc(rest, sr, 0, TAU, 48, Color(1, 1, 1, 0.2), 1.5, true)
		draw_circle(rest, sr * 0.42, Color(1, 1, 1, 0.14))
	var h := hint(vs)
	if h != "":
		var hr := Rect2(0, vs.y * 0.3, vs.x, 40)
		_text(hr, h, fs + 4)


func _round(r: Rect2, ring: float, on: bool, label: String, fs: int) -> void:
	var c := r.get_center()
	var rad := r.size.x / 2
	draw_circle(c, rad, Color(1, 1, 1, 0.22) if on else Color(0, 0, 0, 0.3))
	draw_arc(c, rad, 0, TAU, 56, Color(1, 1, 1, ring), 1.5, true)
	# the word fits inside the ring with room to spare
	while fs > 9 and font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > rad * 1.5:
		fs -= 1
	_text(r, label, fs)


func _text(r: Rect2, t: String, fs: int) -> void:
	var w := font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var asc := font.get_ascent(fs)
	var desc := font.get_descent(fs)
	var at := Vector2(r.get_center().x - w / 2, r.get_center().y + (asc - desc) / 2)
	draw_string(font, at + Vector2(0, 1), t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0, 0, 0, 0.55))
	draw_string(font, at, t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 1, 1, 0.92))
