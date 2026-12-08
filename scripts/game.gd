extends Node
## Global state: input map, perks and save, noise events, slow motion, sounds.

signal noise(pos: Vector3, radius: float, kind: String)

const SAVE := "user://quiet_hours.json"
const PERKS := {
	"ghost": [
		["soft_steps", "Soft steps", "Footsteps make half the noise. Crouch-walk 20% faster."],
		["shadow", "Shadow blend", "30% harder to see in the dark."],
		["quick_hands", "Quick hands", "Takedowns reach further and land from the side."],
	],
	"brawler": [
		["iron_fists", "Iron fists", "Punches hit 40% harder."],
		["thick_skin", "Thick skin", "40 more health."],
		["counter", "Counter", "Blocking a punch staggers the attacker."],
	],
	"operator": [
		["steady", "Steady aim", "40% less spread and recoil."],
		["fast_reload", "Fast reload", "Reload 35% faster."],
		["extra_mags", "Extra mags", "24 more rounds. Suppressor lasts longer."],
	],
}

var data := {"points": 1, "perks": [], "notoriety": 0, "runs": 0, "best": "", "brawl_best": 0}
var test_mode := false
var clock := 0.0               # game seconds, for spacing out enemy attacks
var _slow_t := 0.0
var _sounds := {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_inputs()
	load_save()
	for s in ["shot", "shot_sup", "punch", "punch_heavy", "whoosh", "step1", "step2", "step3", "reload",
			"empty", "alert", "takedown", "rain", "body", "hurt", "pickup", "thunder", "ricochet",
			"clash", "parry", "cut", "draw", "sheathe", "knife_throw", "knife_thud", "bow", "arrow", "grind", "armour"]:
		var p := "res://assets/sfx/%s.wav" % s
		if ResourceLoader.exists(p):
			_sounds[s] = load(p)


func _inputs() -> void:
	var keys := {
		"fwd": [KEY_W, KEY_UP], "back": [KEY_S, KEY_DOWN], "left": [KEY_A, KEY_LEFT], "right": [KEY_D, KEY_RIGHT],
		"sprint": [KEY_SHIFT], "crouch": [KEY_C, KEY_CTRL], "interact": [KEY_E], "finish": [KEY_F],
		"knife": [KEY_Q], "heal": [KEY_R], "pause": [KEY_P, KEY_TAB], "walk": [KEY_ALT], "jump": [KEY_SPACE],
		"spawn1": [KEY_1], "spawn2": [KEY_2], "spawn3": [KEY_3], "spawn4": [KEY_4], "spawn0": [KEY_0],
	}
	for a in keys:
		if not InputMap.has_action(a):
			InputMap.add_action(a)
		for k in keys[a]:
			var e := InputEventKey.new()
			e.physical_keycode = k
			InputMap.action_add_event(a, e)
	for pair in [["fire", MOUSE_BUTTON_LEFT], ["aim", MOUSE_BUTTON_RIGHT]]:
		if not InputMap.has_action(pair[0]):
			InputMap.add_action(pair[0])
		var m := InputEventMouseButton.new()
		m.button_index = pair[1]
		InputMap.action_add_event(pair[0], m)


func has_perk(p: String) -> bool:
	return p in data.perks


func buy(p: String) -> bool:
	if has_perk(p) or data.points <= 0:
		return false
	data.perks.append(p)
	data.points -= 1
	save()
	return true


func save() -> void:
	if test_mode:
		return
	var f := FileAccess.open(SAVE, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(data))


func load_save() -> void:
	if not FileAccess.file_exists(SAVE):
		return
	var f := FileAccess.open(SAVE, FileAccess.READ)
	if f == null:
		return
	var d = JSON.parse_string(f.get_as_text())
	if d is Dictionary:
		for k in data:
			if d.has(k):
				data[k] = d[k]


func reset_save() -> void:
	data = {"points": 1, "perks": [], "notoriety": 0, "runs": 0, "best": "", "brawl_best": 0}
	save()


## A sound a guard may hear. radius in metres.
func make_noise(pos: Vector3, radius: float, kind: String) -> void:
	noise.emit(pos, radius, kind)


## Brief slow motion for big moments. Real time, so it is never stuck.
func slowmo(scale: float, seconds: float) -> void:
	if test_mode:
		return
	Engine.time_scale = scale
	_slow_t = seconds


func _physics_process(delta: float) -> void:
	if not get_tree().paused:
		clock += delta


func _process(delta: float) -> void:
	if _slow_t > 0.0:
		_slow_t -= delta / max(Engine.time_scale, 0.05)
		if _slow_t <= 0.0:
			Engine.time_scale = 1.0


func play3d(name: String, pos: Vector3, db := 0.0, pitch_var := 0.08, max_dist := 60.0) -> void:
	if not _sounds.has(name) or test_mode:
		return
	var tree := get_tree()
	if tree == null or tree.current_scene == null:
		return
	var p := AudioStreamPlayer3D.new()
	p.stream = _sounds[name]
	p.volume_db = db
	p.max_distance = max_dist
	p.unit_size = 6.0
	p.pitch_scale = 1.0 + randf_range(-pitch_var, pitch_var)
	p.attenuation_filter_cutoff_hz = 9000
	tree.current_scene.add_child(p)
	p.global_position = pos
	p.play()
	p.finished.connect(p.queue_free)


func play2d(name: String, db := 0.0) -> void:
	if not _sounds.has(name) or test_mode:
		return
	var p := AudioStreamPlayer.new()
	p.stream = _sounds[name]
	p.volume_db = db
	add_child(p)
	p.play()
	p.finished.connect(p.queue_free)


func stream(name: String) -> AudioStream:
	return _sounds.get(name)
