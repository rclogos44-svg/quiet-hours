extends SceneTree
## Screenshots of the phone controls on the baseplate, for a look at the layout.
## xvfb-run -a -s "-screen 0 2600x1300x24" godot --rendering-driver opengl3 --resolution 844x390 \
##   -s tools/render_touch.gd -- OUT_DIR [content_scale]
## content_scale: the phone's pixel ratio (3 for most phones); the window is that many times
## the 844x390 points.

var out := "/tmp"
var k := 1.0


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	if args.size() > 1:
		k = float(args[1])
	_run.call_deferred()


func shot(name: String) -> void:
	await process_frame
	await process_frame
	var img := root.get_texture().get_image()
	img.save_png("%s/touch_%s.png" % [out, name])
	print("saved ", name, " ", img.get_size())


func secs(s: float) -> void:
	for i in int(s * 60.0):
		await physics_frame


func _run() -> void:
	await process_frame
	root.get_node("Game").test_mode = true
	DisplayServer.window_set_size(Vector2i(int(844 * k), int(390 * k)))
	root.content_scale_factor = k
	await process_frame
	var main = load("res://scripts/main.gd").new()
	main.set("touch_on", true)
	root.add_child(main)
	current_scene = main
	await secs(0.2)
	main.start()
	await secs(1.0)
	print("3d scale ", root.scaling_3d_scale, " visible ", root.get_visible_rect().size)
	var p = main.player
	var tc = main.touch
	await shot("idle")

	# a fight: thumb on the stick, Block held, the spawn row open
	tc.spawn_open = true
	var g1 = main.spawn("swordsman", p.global_position + Vector3(-1.2, 0, -3.0))
	main.spawn("samurai", p.global_position + Vector3(1.8, 0, -4.5))
	p.set_drawn(true)
	var s: Rect2 = tc.rect("stick")
	tc._finger_down(0, s.get_center() + Vector2(10, -8))
	tc._finger_moved(0, s.get_center() + Vector2(10 + s.size.x * 0.3, -8 - s.size.y * 0.25), Vector2.ZERO)
	tc._finger_down(1, tc.rect("block").get_center())
	await secs(1.2)
	await shot("fight")
	tc.release_all()
	tc.spawn_open = false

	# someone to finish: the Finish button
	await secs(0.3)
	g1.broken_t = 4.0
	g1.global_position = p.global_position + Vector3(0, 0, -1.8)
	await secs(0.3)
	await shot("finish")
	main.clear()
	await secs(0.5)

	# a blade lock
	var g2 = main.spawn("swordsman", p.global_position + Vector3(0, 0, -2.2))
	await secs(0.2)
	p.begin_lock(g2)
	await secs(0.6)
	await shot("lock")
	main.clear()
	await secs(0.3)

	# held upright
	DisplayServer.window_set_size(Vector2i(int(390 * k), int(844 * k)))
	await secs(0.5)
	await shot("portrait")
	quit()
