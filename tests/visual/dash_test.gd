extends "res://tests/visual/harness.gd"
## #456: a dash leans the body into the burst, so it reads on screen. Before, it was only a
## short speed-up in the Sprint clip. Captured at the middle of the dash (sim state, not frames).

const T := preload("res://src/sim/tuning.gd")

var game

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	game = preload("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	game.opening_kickoff = false
	game.auto_next = false
	game.auto_replay = false
	game.pov_enabled = false
	game.ai.defense_enabled = false
	game.ai.offense_enabled = false
	game.series.start(0)
	game.set_controlled(game.my_id)
	game.input_override = Vector2.ZERO
	await physics_frame
	_key(KEY_SPACE)
	var world = game.world
	var wr = world.find_role(0, game.Athlete.Role.WR)
	game.set_controlled(wr.id)
	wr.move_charge = 2.0   # a charge to spend
	game.input_override = Vector2(1, 0)
	for i in 40:
		await physics_frame
	var view = game.views[wr.id]
	var cam := Camera3D.new()
	root.add_child(cam)
	_key(KEY_R)
	check(wr.move_t > 0.0 and not wr.spin_move, "R dashes")
	var deepest := 0.0
	var shot := false
	for i in 30:
		await physics_frame
		await process_frame
		deepest = minf(deepest, view.body.rotation.x)
		if not shot and wr.move_t > 0.0 and wr.move_t <= T.DASH_TIME * 0.5:
			shot = true
			cam.global_position = view.global_position + Vector3(0.0, 1.3, 4.5)
			cam.look_at(view.global_position + Vector3.UP * 0.9)
			cam.make_current()
			check(view.body.rotation.x < -deg_to_rad(15.0), "mid-dash the body leans forward (%.0f deg)" % rad_to_deg(-view.body.rotation.x))
			await capture("dash-lean")
	check(shot, "the dash ran")
	check(deepest < -deg_to_rad(15.0), "it leans (deepest %.0f deg)" % rad_to_deg(-deepest))
	check(is_zero_approx(view.body.rotation.x), "and stands back up after it")
	finish()

func _key(code: int) -> void:
	var input := InputEventKey.new()
	input.keycode = code
	input.pressed = true
	game._unhandled_key_input(input)
