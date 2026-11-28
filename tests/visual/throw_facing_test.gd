extends "res://tests/visual/harness.gd"
## #467: a QB throwing on the run turns to face the throw. He used to throw facing the way he
## ran (back and to the side) while the ball went upfield. Capture keyed to the release.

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
	var qb = null
	for i in 120:
		qb = world.carrier()
		if qb != null:
			break
		await physics_frame
	check(qb != null, "the QB holds the snap")
	if qb == null:
		finish()
		return
	game.set_controlled(qb.id)
	game.input_override = Vector2(1, -1).normalized()   # rolling out: back and to the right
	for i in 40:
		await physics_frame
	var view = game.views[qb.id]
	var target: Vector2 = qb.position + Vector2(-4.0, 25.0)   # upfield and across
	game.aim_point = target
	game.throw_pass()
	check(world.forward_pass_thrown, "he throws on the run")
	var want := atan2(-(target - qb.position).x, (target - qb.position).y)
	var off_at_release := absf(angle_difference(view.rotation.y, want))
	for i in 4:   # 0.07 s into the release: TURN_K_THROW gets there, the general TURN_K wouldn't (38 deg off)
		await physics_frame
		await process_frame
	var off := absf(angle_difference(view.rotation.y, want))
	check(off_at_release > deg_to_rad(60.0), "he was running well away from the throw (%.0f deg off)" % rad_to_deg(off_at_release))
	check(off < deg_to_rad(20.0), "he faces the throw as he releases it (%.0f deg off)" % rad_to_deg(off))
	while view._release_t > 0.35:   # capture at a fixed point of the release clip
		await process_frame
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.global_position = view.global_position + Vector3(4.0, 1.8, 1.5)
	cam.look_at(view.global_position + Vector3.UP * 1.1)
	cam.make_current()
	await capture("throw-facing")
	finish()

func _key(code: int) -> void:
	var input := InputEventKey.new()
	input.keycode = code
	input.pressed = true
	game._unhandled_key_input(input)
